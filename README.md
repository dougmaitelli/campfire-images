# Campfire images

One repository for the container images used by [Campfire](https://github.com/dougmaitelli/Campfire)
and the [official Ember catalog](https://github.com/dougmaitelli/campfire-embers).

## Published images

All images currently target **linux/amd64**, matching the catalog's game binaries.
Images are published under `ghcr.io/dougmaitelli/campfire-images/`:

| Image | Base | Purpose |
| --- | --- | --- |
| `runtime:latest` | Ubuntu LTS | Native Linux games, common runtime libraries, UID/GID 1000 |
| `wine:latest` | Same Ubuntu foundation | WineHQ **stable**, 32/64-bit libraries and a virtual X display |
| `proton:latest` | Same Ubuntu foundation | Checksum-pinned GE-Proton and a virtual X display |
| `installer:latest` | Debian Bookworm slim | Root-run custom scripts with curl, jq, unzip and xz |
| `steamcmd:latest` | Same installer foundation | Campfire's managed, anonymous SteamCMD installer |

Plain Ubuntu does not supply all game dependencies or Campfire's user/home contract,
so the native runtime is a thin image built on the official Ubuntu image.
Game installation and updates are handled separately from runtime startup.

`latest` advances only after that image's smoke tests pass. Each publication also gets
an immutable-by-convention `<git-sha>-<UTC timestamp>-<run-id>-<attempt>` tag, since a
scheduled rebuild can change packages without changing source. Use a **registry digest**
for strict reproducibility. Campfire uses `steamcmd:latest` directly, with no image
resolution or installer publishing step in the application CI. Reinstall/update
operations refresh that tag; updates fetch it before stopping a running game.

## Runtime contract

- Work directory and `HOME`: `/home/container`; default user: `1000:1000`.
- Use Ember `startup_mode: "direct"`. Spark renders placeholders and supplies
  `sh -c <command>` (or the configured shell). Entrypoints preserve argument boundaries
  and never evaluate `STARTUP`. Image-launcher mode is not supported.
- Native runtime immediately executes its arguments. Wine/Proton starts a virtual
  display, waits for readiness and forwards termination signals to the process group.
- Spark supplies Docker's `--init`; use `docker run --init` outside Spark too.
- Prefixes live on the persistent game volume: `.wine` and `.proton`, respectively.
  Proton uses the bundled 64-bit Valve Steam client libraries at `/opt/campfire-steam/linux64`
  and exposes them at `~/.steam/sdk64` on new volumes. They supply the Steamworks bridge
  for dedicated servers; the image does not install the desktop Steam client.
  For servers that log readiness to a file rather than stdout,
  set `CAMPFIRE_SERVER_LOG` to its path relative to `/home/container` in the startup command.
- No root privileges, added capabilities or game downloads are needed at runtime.
  Installer containers are separate and intentionally run as root.
- The SteamCMD entrypoint takes `<app-id> [linux|windows]`, installs into `/mnt/server`,
  checks SteamCMD's success output and validates the app manifest. `/opt/steamcmd` is
  disposable; its normal self-update is separate from the checksum-pinned bootstrap.
  Campfire's build-info query also invokes `/opt/steamcmd/steamcmd.sh` directly.

## Build and test

```sh
python3 -m unittest discover -s tests
for script in scripts/*.sh tests/*.sh; do bash -n "$script"; done
shellcheck scripts/*.sh tests/*.sh
for target in runtime wine proton installer steamcmd; do
  docker build --pull --no-cache --platform linux/amd64 --target "$target" -t "campfire-test:$target" .
  bash scripts/smoke-test.sh "$target" "campfire-test:$target"
done
```

Smoke tests require Bash, GNU `timeout` and Docker. On macOS, install GNU coreutils
and put its `gnubin` directory on PATH (or run the tests on Linux). Running amd64 Wine
and Proton under ARM emulation may not work; CI runs on native amd64 Linux. For the
Proton smoke test on Apple Silicon Docker Desktop, try `ROSETTA_ADVERTISE_AVX=0` in
the test host environment; it is not a production image default.

Tests check unprivileged execution, startup arguments, installer rejection of invalid
inputs and basic Windows commands through Wine/Proton. They do **not** download or
validate every game server. Test each Ember's installation, readiness, save persistence
and graceful shutdown before advertising a runtime migration as game-tested.

Optional live installation check (Steam access and several GB required):

```sh
docker volume create campfire-steam-test
docker run --rm -v campfire-steam-test:/mnt/server campfire-test:steamcmd 896660
docker run --rm -v campfire-steam-test:/mnt/server campfire-test:steamcmd 896660
docker volume rm campfire-steam-test
```

## Maintenance and publishing

- **Dependabot** checks Docker base tags/digests and GitHub Actions weekly. Base digests
  are pinned so changes are reviewed; merging updates does not happen automatically.
  The [official `ubuntu:latest` tag](https://github.com/docker-library/docs/blob/master/ubuntu/content.md#whats-in-this-image)
  follows the newest LTS. Dependabot proposes Ubuntu digest updates separately, including
  upgrades to new LTS releases. Builds reject non-LTS bases. Check WineHQ stable and
  32-bit library compatibility before merging a release upgrade.
- **Weekly clean rebuilds**, main pushes and manual runs refresh signed apt packages.
  WineHQ stable follows its signed apt repository. A checksum-pinned signing key
  prevents silently trusting a rotated key; review and update it manually on rotation.
- **Downloaded dependency PRs** check the latest GE-Proton x86_64 release asset and
  SteamCMD bootstrap checksum and Linux client binary bundle weekly. Proton's SHA256 comes from GitHub release metadata;
  SteamCMD's is calculated from its HTTPS download. These pins detect changes, but are
  not independent upstream signatures: review unexpected checksum changes before merging.
- **PR builds** run the same smoke tests, without publishing. Vulnerability scan output
  appears in build logs; scanning is initially advisory because distro packages can have
  unfixed findings. A successful build is not a guarantee of zero vulnerabilities.
- **Publishing** pushes the exact locally tested image, not a second rebuild. Each matrix
  target publishes independently. Watch failed scheduled runs; a cron expression alone
  is not evidence of current images. GitHub can disable scheduled workflows on inactive
  public repositories, so monitor publication dates and re-enable workflows if necessary.

### Initial GitHub setup

1. Merge the initial setup into `main` and enable Actions.
2. In Actions settings, allow workflows to create pull requests. An optional
   `DEPENDENCY_UPDATE_TOKEN` with repository contents/PR write permission lets updater
   PRs trigger ordinary PR checks. With the default bot token, manually run **Images**
   on the update branch before merging (GitHub suppresses recursive workflow triggers).
3. Run **Images** on `main`. Set **all five GHCR packages to public** after their first
   publication, so Spark can pull without registry credentials.
4. Require successful image checks before merging and enable notifications for failed
   scheduled workflows. Review dependency PRs and vulnerability findings regularly.
5. Only then merge the catalog/application changes that reference these packages.

Dockerfiles and scripts are MIT licensed; software installed in the images retains its
upstream licenses. See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
