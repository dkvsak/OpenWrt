"""Validate the upstream PR patch against its pinned base, without compiling."""
import json
from pathlib import Path
import subprocess
import tempfile
import unittest
import urllib.request


class QuickfilePatchTest(unittest.TestCase):
    def test_upstream_patch_prepares_locked_crates(self):
        root = Path(__file__).resolve().parents[1]
        url = "https://api.github.com/repos/sbwml/luci-app-quickfile/contents/quickfile/Makefile?ref=ef2ca5d16ad1156539930d8763c3069f6ac4eb12"
        request = urllib.request.Request(url, headers={"Accept": "application/vnd.github.raw+json", "User-Agent": "OpenWrt-patch-test"})
        with urllib.request.urlopen(request, timeout=30) as response:
            source = response.read()
        # Some API versions return JSON even with a raw accept header.
        if source.lstrip().startswith(b"{"):
            import base64
            source = base64.b64decode(json.loads(source)["content"])
        with tempfile.TemporaryDirectory() as temporary:
            directory = Path(temporary)
            (directory / "quickfile").mkdir()
            recipe = directory / "quickfile/Makefile"
            recipe.write_bytes(source)
            subprocess.run(["git", "apply", "--unsafe-paths", "--directory", directory.as_posix(), str(root / "patches/quickfile-core-rust.patch")], check=True)
            patched = recipe.read_text(encoding="utf-8")
            self.assertIn("$(CARGO) fetch --locked", patched)
            self.assertNotIn("fetch --locked --target", patched)
            self.assertIn("$(call Build/Prepare/Default)", patched)
            self.assertIn("$(if $(RUST_CORE),$(RUST_PKG_DEPENDS),$(RUST_ARCH_DEPENDS))", patched)
            self.assertIn("QUICKFILE_VERSION=v$(PKG_VERSION)-r$(PKG_RELEASE)", patched)


if __name__ == "__main__":
    unittest.main()
