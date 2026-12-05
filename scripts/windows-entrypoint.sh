#!/bin/bash
set -euo pipefail
mkdir -p "$WINEPREFIX"
if [[ ${CAMPFIRE_PROTON:-0} == 1 ]]; then
    mkdir -p "$HOME/.steam" "$STEAM_COMPAT_DATA_PATH"
    if [[ ! -e $HOME/.steam/sdk64 && ! -L $HOME/.steam/sdk64 ]]; then
        ln -s "$STEAM_COMPAT_CLIENT_INSTALL_PATH/linux64" "$HOME/.steam/sdk64"
    fi
fi
# Signal the game, not xvfb-run: terminating the latter can tear down the
# display and return to Docker before the game has run its shutdown handler.
state=$(mktemp -d)
trap 'rm -rf -- "$state"' EXIT
pending=
# Called indirectly by signal traps.
# shellcheck disable=SC2329
forward() {
    pending=$1
    local pgid
    if read -r pgid < "$state/pgid" && [[ $pgid =~ ^[1-9][0-9]*$ ]]; then
        kill -"$1" -- "-$pgid" 2>/dev/null || true
    fi
}
: > "$state/pgid"
trap 'forward TERM' TERM
trap 'forward INT' INT
# Non-interactive bash ignores INT in asynchronous children. Reset the signal
# disposition before starting the game in its own process group. The shell
# snippet is constant; the command and all its arguments are passed verbatim.
# shellcheck disable=SC2016
xvfb-run --auto-servernum --server-args='-screen 0 1024x768x24 -nolisten tcp' \
    env --default-signal=INT setsid bash -c 'echo "$$" > "$0/pgid"; exec "$@"' "$state" "$@" &
child=$!
while [[ ! -s $state/pgid ]] && kill -0 "$child" 2>/dev/null; do sleep 0.05; done
if [[ -n $pending ]]; then forward "$pending"; fi
while :; do
    status=0
    wait "$child" || status=$?
    # A trapped signal interrupts wait before the child has necessarily exited.
    if ! kill -0 "$child" 2>/dev/null; then exit "$status"; fi
done
