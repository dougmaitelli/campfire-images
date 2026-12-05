#!/bin/bash
set -euo pipefail
if [[ ${EXPECTED_PLATFORM:?} == windows ]]; then
    [[ $1 == +@sSteamCmdForcePlatformType && $2 == windows ]]
    shift 2
fi
[[ $# == 11 && $1 == +force_install_dir && $2 == /mnt/server && $3 == +login && $4 == anonymous ]]
[[ $5 == +app_info_update && $6 == 1 && $7 == +app_info_print && $8 == 123 ]]
[[ $9 == +app_update && ${10} == 123 && ${11} == +quit ]]
mkdir -p /mnt/server/steamapps
printf 'test manifest\n' > /mnt/server/steamapps/appmanifest_123.acf
if [[ ${FAKE_RESULT:-success} == success ]]; then
    echo "Success! App '123' fully installed"
fi
