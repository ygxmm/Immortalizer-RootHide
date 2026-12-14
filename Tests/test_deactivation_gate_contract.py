"""Source contract only. This test does not execute the hook at runtime."""
import re
import unittest
from pathlib import Path


class DeactivationGateContract(unittest.TestCase):
    def test_only_enabled_nonzero_skips_orig(self):
        source = (Path(__file__).resolve().parents[1] / "Tweak.xm").read_text(encoding="utf-8")
        source = re.sub(r"/\*.*?\*/|//[^\n]*", " ", source, flags=re.DOTALL)
        self.assertEqual(len(re.findall(r"\bsetDeactivationReasons\s*:", source)), 1)
        hook = re.search(r"%hook\s+UIMutableApplicationSceneSettings\b(.*?)%end", source, re.DOTALL)
        self.assertIsNotNone(hook)
        setter = re.search(
            r"-\s*\(void\)\s*setDeactivationReasons\s*:\s*"
            r"\(unsigned\s+long\s+long\)\s*arg1\s*\{([^{}]*)\}", hook[1]
        )
        self.assertIsNotNone(setter, "Missing setter or changed signature")
        # Disabled or zero reasons must fall through to exactly one unmodified %orig.
        expected = "if (immortalizerEnabled && arg1 != 0) return; %orig;"
        self.assertEqual(" ".join(setter[1].split()), expected)


if __name__ == "__main__":
    unittest.main()
