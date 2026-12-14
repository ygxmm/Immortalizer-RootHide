import pathlib
import plistlib
import re
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]
BUNDLE = ROOT / "layout/Library/Application Support/Immortalizer.bundle"


def read_strings(path):
    result = {}
    for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        line = line.strip()
        if not line or line.startswith("/*") or line.startswith("//"):
            continue
        match = re.fullmatch(r'"((?:\\.|[^"\\])*)"\s*=\s*"((?:\\.|[^"\\])*)";', line)
        if not match:
            raise AssertionError(f"invalid strings entry at {path}:{number}: {line}")
        key = bytes(match.group(1), "utf-8").decode("unicode_escape")
        if key in result:
            raise AssertionError(f"duplicate key {key} in {path}")
        result[key] = match.group(2)
    return result


class SourceContractTests(unittest.TestCase):
    def test_roothide_scheme_and_cli_are_in_root_aggregate(self):
        makefile = (ROOT / "Makefile").read_text()
        self.assertRegex(makefile, r"(?m)^THEOS_PACKAGE_SCHEME\s*\?=\s*roothide$")
        self.assertIn("SUBPROJECTS += ImmortalizerCLI", makefile)
        cli_make = (ROOT / "ImmortalizerCLI/Makefile").read_text()
        self.assertIn("TOOL_NAME = immortalizer", cli_make)
        self.assertIn("immortalizer_INSTALL_PATH = /usr/bin", cli_make)

    def test_resource_paths_use_roothide_api_not_legacy_rootless_macro(self):
        header = (ROOT / "Localizer.h").read_text()
        source = (ROOT / "Localizer.m").read_text()
        self.assertNotIn("rootless.h", header)
        self.assertIn("#import <roothide.h>", source)
        self.assertIn("jbroot(@\"/Library/Application Support/Immortalizer.bundle\")", source)
        self.assertNotIn("ROOT_PATH_NS", source)

    def test_target_sdk_and_package_identity(self):
        root = (ROOT / "Makefile").read_text()
        cc = (ROOT / "ImmortalizerCC/Makefile").read_text()
        target = re.search(r"(?m)^TARGET\s*:=\s*(\S+)", root).group(1)
        self.assertEqual(target, re.search(r"(?m)^TARGET\s*:=\s*(\S+)", cc).group(1))
        control = (ROOT / "control").read_text()
        self.assertIn("Package: com.sergy.immortalizer", control)
        self.assertRegex(control, r"(?m)^Version: 2\.3\.0$")

    def test_english_and_simplified_chinese_keysets_match(self):
        english = read_strings(BUNDLE / "en.lproj/Localizable.strings")
        chinese = read_strings(BUNDLE / "zh-Hans.lproj/Localizable.strings")
        self.assertEqual(set(english), set(chinese))
        self.assertIn("IMMORTALIZER_TITLE", chinese)

    def test_localizer_and_preferences_keys_exist_in_both_locales(self):
        english = read_strings(BUNDLE / "en.lproj/Localizable.strings")
        chinese = read_strings(BUNDLE / "zh-Hans.lproj/Localizable.strings")
        sources = [ROOT / "Tweak.xm", ROOT / "ImmortalizerCC/ImmortalizerCCMenu.m"]
        referenced = set()
        for path in sources:
            referenced.update(re.findall(r'localizer\(@"([^"]+)"\)', path.read_text()))
        plist = plistlib.loads((ROOT / "ImmortalizerPrefs/Resources/Root.plist").read_bytes())
        for item in plist["items"]:
            for property_name in ("label", "footerText"):
                value = item.get(property_name)
                if isinstance(value, str):
                    if value in english or value in chinese:
                        referenced.add(value)
                    else:
                        self.assertEqual(value, "© 2024 Serge Alagon (sergy)")
        self.assertTrue(referenced <= set(english), sorted(referenced - set(english)))
        self.assertTrue(referenced <= set(chinese), sorted(referenced - set(chinese)))


if __name__ == "__main__":
    unittest.main()
