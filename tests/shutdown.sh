#!/bin/bash
# Check signal forwarding without downloading or launching a game.
set -euo pipefail
image=${1:?image required}
signal=${2:-TERM}
cid=
cleanup() { [[ -z $cid ]] || docker rm -f "$cid" >/dev/null 2>&1 || true; }
trap cleanup EXIT
# The inner shell owns the TERM handler.
# shellcheck disable=SC2016
cid=$(docker run -d --init --user 1000:1000 --cap-drop ALL --security-opt no-new-privileges \
    --tmpfs '/tmp:rw,exec,nosuid,nodev,size=100m,mode=1777' \
    --tmpfs '/home/container:rw,exec,uid=1000,gid=1000,size=2g' \
    "$image" bash -c 'trap "echo campfire-stopped; exit 0" TERM INT; echo campfire-ready; while :; do sleep 1; done')
for ((i=0; i<100; i++)); do
    if docker logs "$cid" 2>&1 | grep -q campfire-ready; then break; fi
    sleep 0.1
done
docker logs "$cid" 2>&1 | grep -q campfire-ready
docker stop --signal "$signal" --time 10 "$cid" >/dev/null
docker logs "$cid" 2>&1 | grep -q campfire-stopped
[[ $(docker inspect --format '{{.State.ExitCode}}' "$cid") == 0 ]]
