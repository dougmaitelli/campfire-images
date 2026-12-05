#!/usr/bin/env python3
"""Open-reviewable pins for dependencies Dependabot cannot track (stdlib only)."""
import hashlib
import json
import os
from pathlib import Path
import re
import urllib.request

ROOT = Path(__file__).resolve().parent.parent


def fetch(url, github=False):
    headers = {"User-Agent": "campfire-images-dependency-updater"}
    if github and os.environ.get("GH_TOKEN"):
        headers["Authorization"] = "Bearer " + os.environ["GH_TOKEN"]
    return urllib.request.urlopen(urllib.request.Request(url, headers=headers), timeout=60)


def update(text, name, value):
    text, count = re.subn(rf"^ARG {name}=.*$", f"ARG {name}={value}", text, flags=re.M)
    if count != 1:
        raise ValueError(f"Expected exactly one {name} pin")
    return text


def main():
    with fetch("https://api.github.com/repos/GloriousEggroll/proton-ge-custom/releases/latest", True) as response:
        release = json.load(response)
    version = release["tag_name"]
    if not re.fullmatch(r"GE-Proton[0-9]+-[0-9]+", version):
        raise ValueError("Unexpected Proton release name; review manually")
    asset = next(a for a in release["assets"] if a["name"] == f"{version}-x86_64.tar.gz")
    digest = asset.get("digest", "")
    if not re.fullmatch(r"sha256:[a-f0-9]{64}", digest):
        raise ValueError("Missing SHA256 digest for Proton release asset")
    steam = hashlib.sha256()
    with fetch("https://steamcdn-a.akamaihd.net/client/installer/steamcmd_linux.tar.gz") as response:
        while chunk := response.read(1024 * 1024):
            steam.update(chunk)
    # Valve addresses the Linux binary bundle by SHA-1 in its client manifest.
    # Check that identifier, and also pin a SHA-256 of the reviewed archive.
    cdn = "https://steamcdn-a.akamaihd.net/client/"
    with fetch(cdn + "steam_cmd_linux") as response:
        manifest = response.read().decode()
    [archive] = re.findall(r'"file"\s+"steamcmd_bins_linux\.zip\.([a-f0-9]{40})"', manifest)
    client_sha1, client_sha256 = hashlib.sha1(), hashlib.sha256()
    with fetch(cdn + "steamcmd_bins_linux.zip." + archive) as response:
        while chunk := response.read(1024 * 1024):
            client_sha1.update(chunk)
            client_sha256.update(chunk)
    if client_sha1.hexdigest() != archive:
        raise ValueError("Steam client download does not match Valve manifest")
    path = ROOT / "Dockerfile"
    text = path.read_text()
    for name, value in [("PROTON_VERSION", version), ("PROTON_SHA256", digest[7:]), ("STEAMCMD_SHA256", steam.hexdigest()),
                        ("STEAMCLIENT_ARCHIVE", archive), ("STEAMCLIENT_SHA256", client_sha256.hexdigest())]:
        text = update(text, name, value)
    path.write_text(text)


if __name__ == "__main__":
    main()
