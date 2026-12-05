#!/bin/bash
# Shell snippets below expand inside the container, not on the test host.
# shellcheck disable=SC2016
set -euo pipefail
target=${1:?target required}
image=${2:?image required}
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
expect_invalid() {
    local status=0
    docker run --rm "$image" "$@" || status=$?
    [[ $status == 2 ]] || { echo "Invalid arguments accepted: $*" >&2; exit 1; }
}
case "$target" in
    runtime|wine|proton)
        args=(--rm --init --user 1000:1000 --cap-drop ALL --security-opt no-new-privileges
            --tmpfs '/tmp:rw,exec,nosuid,nodev,size=100m,mode=1777'
            --tmpfs '/home/container:rw,exec,uid=1000,gid=1000,size=2g')
        timeout 240 docker run "${args[@]}" "$image" bash -euc '
            test "$(id -u)" = 1000
            test "$HOME" = /home/container
            test "$PWD" = /home/container
            touch "$HOME/write-test"
            test "${1}" = "literal argument with spaces"
        ' -- 'literal argument with spaces'
        for signal in TERM INT; do
            timeout 30 bash "$root/tests/shutdown.sh" "$image" "$signal"
        done
        if [[ $target == wine ]]; then
            timeout 240 docker run "${args[@]}" "$image" bash -euc 'test -S /tmp/.X11-unix/X${DISPLAY#:}; wine cmd /c echo campfire-wine-ok'
        elif [[ $target == proton ]]; then
            # Proton can return zero even if the Windows process crashes. Check a
            # side effect of cmd.exe, not just the launcher's exit status.
            # Optional Docker Desktop emulation setting from the test host only.
            timeout 240 docker run "${args[@]}" --env ROSETTA_ADVERTISE_AVX "$image" bash -euc '
                python3 -c "import ctypes, pathlib; lib=ctypes.CDLL(str(pathlib.Path.home()/\".steam/sdk64/steamclient.so\")); assert lib.CreateInterface(b\"SteamClient023\",None)"
                proton run cmd.exe /c "echo campfire-proton-ok> Z:\\home\\container\\marker.txt"
                tr -d "\r" < "$HOME/marker.txt" | grep -Fx campfire-proton-ok
            '
        fi
        ;;
    installer)
        docker run --rm --entrypoint bash "$image" -euc 'test "$(id -u)" = 0; command -v curl; command -v jq; command -v xz; command -v unzip'
        ;;
    steamcmd)
        docker run --rm --entrypoint bash "$image" -euc 'test -s /opt/steamcmd/steamcmd.sh; command -v timeout'
        expect_invalid
        for invalid in 0 -1 4294967296 abc; do
            expect_invalid "$invalid"
        done
        expect_invalid 123 macos
        for platform in linux windows; do
            docker run --rm --env "EXPECTED_PLATFORM=$platform" \
                --mount "type=bind,source=$root/tests/fake-steamcmd.sh,target=/opt/steamcmd/steamcmd.sh,readonly" \
                "$image" 123 "$platform"
        done
        # Historical single-argument Linux invocation must remain compatible.
        docker run --rm --env EXPECTED_PLATFORM=linux \
            --mount "type=bind,source=$root/tests/fake-steamcmd.sh,target=/opt/steamcmd/steamcmd.sh,readonly" \
            "$image" 123
        status=0
        docker run --rm --env EXPECTED_PLATFORM=linux --env FAKE_RESULT=failure \
            --mount "type=bind,source=$root/tests/fake-steamcmd.sh,target=/opt/steamcmd/steamcmd.sh,readonly" \
            "$image" 123 || status=$?
        [[ $status == 1 ]] || { echo 'Missing success confirmation accepted' >&2; exit 1; }
        # No game downloads in CI. Network-dependent Steam login is deliberately excluded.
        ;;
    *) echo "Unknown target: $target" >&2; exit 1 ;;
esac
