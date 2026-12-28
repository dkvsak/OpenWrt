#!/usr/bin/env python3
"""Fail before compilation/publication if explicitly requested packages are missing."""
from pathlib import Path
import re
import sys


def required_packages(script):
    return set(re.findall(r"^    PACKAGE_([\w+-]+)(?: \\|; do)$", script, re.MULTILINE))


def missing_packages(required, content, manifest=False):
    if manifest:
        present = {line.split()[0] for line in content.splitlines() if line.strip()}
    else:
        present = set(re.findall(r"^CONFIG_PACKAGE_([\w+-]+)=y$", content, re.MULTILINE))
    return required - present


def main():
    root = Path(sys.argv[1])
    mode = sys.argv[2]
    if mode not in ("config", "manifest"):
        raise ValueError("mode must be config or manifest")
    script = Path(__file__).resolve().parents[1] / "diy-partX.sh"
    # Only the positive selection block, not the later explicit removals.
    selection = script.read_text(encoding="utf-8").split("install_oxidns_core\n", 1)[0]
    required = required_packages(selection)
    if not required:
        raise ValueError("No required packages found in diy-partX.sh")
    paths = [root / ".config"] if mode == "config" else sorted((root / "bin/targets/x86/64").glob("*.manifest"))
    if not paths:
        raise ValueError("No x86/64 firmware manifests found")
    for path in paths:
        missing = missing_packages(required, path.read_text(encoding="utf-8"), mode == "manifest")
        if missing:
            raise ValueError(f"{path}: missing required packages: {', '.join(sorted(missing))}")
        print(f"PASS: {path}: {len(required)} required packages present")


if __name__ == "__main__":
    main()
