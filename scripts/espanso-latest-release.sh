#!/usr/bin/env bash
# Print the latest espanso release as YAML for
# roles/applications/defaults/main.yml. Checksums are the SHA-256 digests
# GitHub reports for the release assets. Review the release notes before
# updating:
#   https://github.com/espanso/espanso/releases
set -euo pipefail
curl -fsS https://api.github.com/repos/espanso/espanso/releases/latest |
python3 -I -c '
import json, sys
release = json.load(sys.stdin)
version = release["tag_name"].lstrip("v")
digests = {a["name"]: (a.get("digest") or "").removeprefix("sha256:") for a in release["assets"]}
print(f"applications_espanso_version: \"{version}\"")
print("applications_espanso_sha256:")
for variant in ("wayland", "x11"):
    digest = digests.get(f"espanso-debian-{variant}-amd64.deb")
    if not digest:
        sys.exit(f"No {variant} amd64 .deb digest found for {version}")
    print(f"  {variant}:")
    print(f"    x86_64: {digest}")
'
