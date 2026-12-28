import importlib.util
from pathlib import Path
import unittest

spec = importlib.util.spec_from_file_location("checker", Path(__file__).with_name("check-required-packages.py"))
checker = importlib.util.module_from_spec(spec)
spec.loader.exec_module(checker)


class RequiredPackagesTest(unittest.TestCase):
    def test_selection_includes_last_package_and_excludes_removals(self):
        script = (Path(__file__).resolve().parents[1] / "diy-partX.sh").read_text(encoding="utf-8")
        required = checker.required_packages(script.split("install_oxidns_core\n", 1)[0])
        self.assertIn("honk", required)
        self.assertIn("dae", required)
        self.assertIn("luci-app-quickfile", required)
        self.assertIn("luci-i18n-clashoo-zh-cn", required)
        self.assertNotIn("luci-app-dae", required)

    def test_config_requires_builtin_not_module(self):
        self.assertEqual(checker.missing_packages({"honk", "dae"}, "CONFIG_PACKAGE_honk=y\nCONFIG_PACKAGE_dae=m\n"), {"dae"})

    def test_manifest_matches_exact_package_name(self):
        self.assertEqual(checker.missing_packages({"honk", "dae"}, "honk - 1.0\nluci-app-dae - 1.0\n", True), {"dae"})


if __name__ == "__main__":
    unittest.main()
