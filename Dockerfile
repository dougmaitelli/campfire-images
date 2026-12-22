# syntax=docker/dockerfile:1
# Ubuntu's latest tag follows LTS releases; rolling includes interim releases.
FROM ubuntu:latest@sha256:a8417def3fc37c2d8cf513fe69ef871d415a45a27847779fae461c5047710edd AS runtime
RUN grep -Eq '^PRETTY_NAME="Ubuntu [0-9.]+ LTS"$' /etc/os-release || { echo 'Expected Ubuntu LTS' >&2; exit 1; }
LABEL org.opencontainers.image.source="https://github.com/dougmaitelli/campfire-images" \
      org.opencontainers.image.description="Campfire native Linux game runtime"
ENV DEBIAN_FRONTEND=noninteractive HOME=/home/container USER=container LANG=C.UTF-8
RUN apt-get update && apt-get upgrade -y \
 && apt-get install -y --no-install-recommends bash ca-certificates curl tzdata \
      libatomic1 libgcc-s1 libstdc++6 lib32gcc-s1 lib32stdc++6 \
      libcurl4t64 libssl3t64 libsdl2-2.0-0 libgomp1 libunwind8 \
 && rm -rf /var/lib/apt/lists/* \
 && userdel -r ubuntu && groupadd --gid 1000 container \
 && useradd --uid 1000 --gid 1000 --create-home --home-dir /home/container --shell /bin/bash container
COPY --chmod=755 scripts/runtime-entrypoint.sh /usr/local/bin/runtime-entrypoint
WORKDIR /home/container
USER 1000:1000
ENTRYPOINT ["/usr/local/bin/runtime-entrypoint"]
CMD ["bash"]

FROM debian:bookworm-slim@sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e AS installer
LABEL org.opencontainers.image.source="https://github.com/dougmaitelli/campfire-images"
ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get upgrade -y \
 && apt-get install -y --no-install-recommends bash ca-certificates curl tar unzip xz-utils jq \
 && rm -rf /var/lib/apt/lists/*
WORKDIR /mnt/server
CMD ["bash"]

# Keep the large verified download independent of Wine/display package changes.
FROM installer AS proton-download
ARG PROTON_VERSION=GE-Proton11-19
ARG PROTON_SHA256=84f8a906b3bf0597489050ddc709f205ba13668debeb412e26c921675b877f9f
RUN curl --fail --location --retry 3 "https://github.com/GloriousEggroll/proton-ge-custom/releases/download/${PROTON_VERSION}/${PROTON_VERSION}-x86_64.tar.gz" -o /tmp/proton.tar.gz \
 && echo "${PROTON_SHA256}  /tmp/proton.tar.gz" | sha256sum -c - \
 && mkdir -p /opt/proton && tar --no-same-owner -xzf /tmp/proton.tar.gz -C /opt/proton --strip-components=1 \
 && rm /tmp/proton.tar.gz

FROM runtime AS windows
USER root
RUN dpkg --add-architecture i386 && apt-get update \
 && apt-get install -y --no-install-recommends xvfb xauth python3 cabextract winbind dbus-bin \
      libvulkan1 libvulkan1:i386 libgl1 libgl1:i386 libgnutls30t64:i386 \
      libasound2t64 libasound2t64:i386 libpulse0 libpulse0:i386 \
      libsdl2-2.0-0:i386 libfreetype6:i386 libfontconfig1:i386 \
      libxcomposite1 libxrandr2 libxinerama1 libxcursor1 libxi6 \
      libdbus-1-3 libntlm0 fonts-liberation \
 && rm -rf /var/lib/apt/lists/*
# Official Ubuntu leaves an empty machine-id; Wine/Proton expect a valid ID.
RUN rm -f /etc/machine-id && dbus-uuidgen --ensure=/etc/machine-id
ENV WINEPREFIX=/home/container/.wine WINEDEBUG=-all WINEDLLOVERRIDES="mscoree,mshtml="
COPY --chmod=755 scripts/windows-entrypoint.sh /usr/local/bin/windows-entrypoint
ENTRYPOINT ["/usr/local/bin/windows-entrypoint"]

# WineHQ stable only. Signed apt metadata authenticates package updates; the
# bootstrap signing key is checksum-pinned and rotation requires manual review.
FROM windows AS wine
ARG WINEHQ_SIGNING_SHA256=d965d646defe94b3dfba6d5b4406900ac6c81065428bf9d9303ad7a72ee8d1b8
RUN mkdir -p /etc/apt/keyrings \
 && curl --fail --location --retry 3 https://dl.winehq.org/wine-builds/winehq.key -o /etc/apt/keyrings/winehq.asc \
 && echo "${WINEHQ_SIGNING_SHA256}  /etc/apt/keyrings/winehq.asc" | sha256sum -c - \
 && . /etc/os-release \
 && echo "deb [signed-by=/etc/apt/keyrings/winehq.asc] https://dl.winehq.org/wine-builds/ubuntu/ ${VERSION_CODENAME} main" > /etc/apt/sources.list.d/winehq.list \
 && apt-get update && apt-get install -y --install-recommends winehq-stable \
 && rm -rf /var/lib/apt/lists/*
USER 1000:1000

# Proton's Steamworks bridge needs Valve's native 64-bit client even for
# Windows depots. Extract libraries only, not SteamCMD or a game at runtime.
FROM windows AS steam-client-download
ARG STEAMCLIENT_ARCHIVE=436e41ab00db49835f88d53b537b00c3fc2856fd
ARG STEAMCLIENT_SHA256=d9ecd48d7943dbeaafcfafbdef3307a57e4f31188885c371a2e817a6b708620f
RUN curl -fLsS --retry 3 "https://steamcdn-a.akamaihd.net/client/steamcmd_bins_linux.zip.${STEAMCLIENT_ARCHIVE}" -o /tmp/steamclient.zip \
 && echo "${STEAMCLIENT_SHA256}  /tmp/steamclient.zip" | sha256sum -c - \
 && python3 -c "import zipfile; z=zipfile.ZipFile('/tmp/steamclient.zip'); [z.extract('linux64/'+n, '/opt/campfire-steam') for n in ('steamclient.so','libtier0_s.so','libvstdlib_s.so','crashhandler.so')]" \
 && rm /tmp/steamclient.zip

FROM windows AS proton
COPY --from=steam-client-download /opt/campfire-steam /opt/campfire-steam
# Proton creates a distribution lock/default prefix on first use as the runtime user.
COPY --from=proton-download --chown=1000:1000 /opt/proton /opt/proton
COPY --chmod=755 scripts/proton.sh /usr/local/bin/proton
ENV CAMPFIRE_PROTON=1 STEAM_COMPAT_CLIENT_INSTALL_PATH=/opt/campfire-steam \
    STEAM_COMPAT_DATA_PATH=/home/container/.proton
USER 1000:1000

FROM installer AS steamcmd
RUN dpkg --add-architecture i386 && apt-get update \
 && apt-get install -y --no-install-recommends libgcc-s1:i386 libc6:i386 \
 && rm -rf /var/lib/apt/lists/*
WORKDIR /opt/steamcmd
ARG STEAMCMD_SHA256=cebf0046bfd08cf45da6bc094ae47aa39ebf4155e5ede41373b579b8f1071e7c
RUN curl --fail --location --retry 3 https://steamcdn-a.akamaihd.net/client/installer/steamcmd_linux.tar.gz -o /tmp/steamcmd.tar.gz \
 && echo "${STEAMCMD_SHA256}  /tmp/steamcmd.tar.gz" | sha256sum -c - \
 && tar --no-same-owner -xzf /tmp/steamcmd.tar.gz && rm /tmp/steamcmd.tar.gz
COPY --chmod=755 scripts/install-steam-app.sh /usr/local/bin/install-steam-app
ENTRYPOINT ["/usr/local/bin/install-steam-app"]
CMD []
