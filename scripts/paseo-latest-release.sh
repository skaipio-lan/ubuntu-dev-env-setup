#!/usr/bin/env bash
# Print the latest stable Paseo release as YAML for
# roles/applications/defaults/main.yml. Nightly pre-releases are
# skipped. Checksums are the SHA-256 digests GitHub reports for the release
# assets. Review the release notes before updating:
#   https://github.com/getpaseo/paseo/releases
set -euo pipefail
curl -fsS https://api.github.com/repos/getpaseo/paseo/releases/latest |
python3 -I -c '
import json, sys
release = json.load(sys.stdin)
version = release["tag_name"].lstrip("v")
digests = {a["name"]: (a.get("digest") or "").removeprefix("sha256:") for a in release["assets"]}
digest = digests.get(f"Paseo-{version}-amd64.deb")
if not digest:
    sys.exit(f"No x64 .deb digest found for {version}")
print(f"applications_paseo_version: \"{version}\"")
print("applications_paseo_sha256:")
print(f"  x86_64: {digest}")
'
