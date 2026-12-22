#!/usr/bin/env python3
"""Resolve the latest stable NextTrace release before OpenWrt scans packages."""
import hashlib
import json
import os
from pathlib import Path
import re
import sys
import tarfile
import tempfile
import time
import urllib.request


def download(url, destination, token=None):
    headers = {"User-Agent": "OpenWrt-NextTrace-builder"}
    if token:
        headers["Authorization"] = f"Bearer {token}"
    for attempt in range(3):
        try:
            request = urllib.request.Request(url, headers=headers)
            with urllib.request.urlopen(request, timeout=120) as response:
                with destination.open("wb") as output:
                    while chunk := response.read(1024 * 1024):
                        output.write(chunk)
            return
        except Exception:
            if attempt == 2:
                raise
            time.sleep(2)


def main():
    if len(sys.argv) != 2:
        raise ValueError("usage: prepare-nexttrace.py OPENWRT_ROOT")
    root = Path(sys.argv[1]).resolve()
    template = Path(__file__).resolve().parents[1] / "packages/nexttrace/Makefile"
    token = os.environ.get("GH_TOKEN") or os.environ.get("GITHUB_TOKEN")
    cache = root / "dl"
    cache.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="nexttrace-") as temporary:
        metadata = Path(temporary) / "release.json"
        download("https://api.github.com/repos/nxtrace/NTrace-core/releases/latest", metadata, token)
        release = json.loads(metadata.read_text(encoding="utf-8"))
        tag = release["tag_name"]
        if release.get("draft") or release.get("prerelease") or not re.fullmatch(r"v\d+\.\d+\.\d+", tag):
            raise ValueError(f"Unsupported stable release: {tag!r}")
        version = tag[1:]
        archive = Path(temporary) / f"nexttrace-{version}.tar.gz"
        # Match PKG_SOURCE_URL in the package recipe exactly.
        download(f"https://codeload.github.com/nxtrace/NTrace-core/tar.gz/{tag}?", archive)
        with tarfile.open(archive, "r:gz") as source:
            source.getmember(f"NTrace-core-{version}/go.mod")
        digest = hashlib.sha256(archive.read_bytes()).hexdigest()
        recipe = template.read_text(encoding="utf-8")
        for key, value in (("PKG_VERSION", version), ("PKG_HASH", digest)):
            recipe, count = re.subn(rf"^{key}:=.*$", f"{key}:={value}", recipe, flags=re.MULTILINE)
            if count != 1:
                raise ValueError(f"Expected exactly one {key} in template")
        package = root / "package/custom/nexttrace"
        package.mkdir(parents=True, exist_ok=True)
        archive.replace(cache / archive.name)
        (package / "Makefile").write_text(recipe, encoding="utf-8", newline="\n")
        print(f"NextTrace release: {tag}", flush=True)
        print(f"NextTrace source SHA256: {digest}", flush=True)
        print("SHA256 records the downloaded source; it is not an upstream signature verification.", flush=True)


if __name__ == "__main__":
    main()
