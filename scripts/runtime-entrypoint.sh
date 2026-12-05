#!/bin/bash
set -euo pipefail
# Spark supplies the shell and rendered command in direct startup mode.
# Do not eval STARTUP or update game files here.
exec "$@"
