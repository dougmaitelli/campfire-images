#!/bin/bash
set -euo pipefail
# Proton locates its distribution relative to argv[0]; a symlink in /usr/local/bin
# would incorrectly make it look for files and create locks there.
# Some dedicated servers write readiness only to their rotating log, not stdout.
# Start at EOF so an old readiness line cannot mark a restarted server ready.
if [[ -n ${CAMPFIRE_SERVER_LOG:-} ]]; then
    tail --pid="$$" -n 0 -F --sleep-interval=0.2 -- "$HOME/$CAMPFIRE_SERVER_LOG" &
fi
exec /opt/proton/proton "$@"
