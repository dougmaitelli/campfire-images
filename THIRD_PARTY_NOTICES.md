# Third-party software

The repository's MIT license covers its own Dockerfiles, launchers and automation,
not every binary distributed in the built images.

- [Ubuntu](https://ubuntu.com/legal/intellectual-property-policy) and
  [Debian](https://www.debian.org/legal/licenses/): packages retain their individual
  licenses. Package copyright/license notices are under `/usr/share/doc` in the images;
  obtain corresponding package sources from the configured distribution repositories.
- [Wine](https://www.winehq.org/license): LGPL; packages come from WineHQ's signed apt
  repository. Source is available from WineHQ, including the upstream release sources.
- [GE-Proton](https://github.com/GloriousEggroll/proton-ge-custom): includes Wine,
  DXVK, VKD3D and other components with their own licenses. The upstream archive is
  extracted into `/opt/proton` without removing its license files. Consult the exact
  pinned release and its corresponding upstream source/build instructions.
- [SteamCMD](https://developer.valvesoftware.com/wiki/SteamCMD): proprietary Valve
  software, not MIT licensed. The Proton image also contains Valve's 64-bit Linux
  client libraries extracted from the official SteamCMD client bundle. Use and
  redistribution of this software remain subject to Valve's
  applicable terms. No game-server binaries or game ownership rights are included.

Before distributing images commercially, review applicable upstream redistribution
and source-availability obligations. Game artwork and Ember definition credits belong
in the separate catalog repository and are not incorporated into these images.
