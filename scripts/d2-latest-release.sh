#!/usr/bin/env bash
# Print the latest D2 release as YAML for roles/development/defaults/main.yml.
# Checksums are the SHA-256 digests GitHub reports for the release assets.
# Review the release notes before updating:
#   https://github.com/d2lang/d2/releases
set -euo pipefail
curl -fsSL https://api.github.com/repos/d2lang/d2/releases/latest |
python3 -I -c '
import json, sys
release = json.load(sys.stdin)
version = release["tag_name"].lstrip("v")
digests = {a["name"]: (a.get("digest") or "").removeprefix("sha256:") for a in release["assets"]}
print(f"development_d2_version: \"{version}\"")
print("development_d2_sha256:")
for arch in ("amd64", "arm64"):
    digest = digests.get(f"d2_{version}_{arch}.deb")
    if not digest:
        sys.exit(f"No {arch} .deb digest found for {version}")
    print(f"  {arch}: {digest}")
'
