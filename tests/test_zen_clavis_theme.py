"""Dual-scheme Zen palette generation without modifying Clavis or browser data."""
import importlib.util
import json
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch


ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location("zen_clavis_theme", ROOT / "scripts/zen-clavis-theme.py")
theme = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(theme)


class PaletteTests(unittest.TestCase):
    def setUp(self):
        self.colors = dict.fromkeys(theme.KEYS, "#123456")
        self.colors.update(background="#10131a", source_color="#24437e")
        self.generated = {key: {"light": {"color": "#fafafa"},
                                "dark": {"color": "#202020"}} for key in theme.KEYS}

    def runner(self, args, **kwargs):
        self.assertIn("--dry-run", args)
        config = Path(args[args.index("--config") + 1])
        self.assertEqual(config.read_text(), "[config]\n[templates]\n")
        self.assertTrue(kwargs["check"])
        self.assertEqual(kwargs["timeout"], 15)
        return subprocess.CompletedProcess(args, 0, json.dumps({"colors": self.generated}))

    def test_exact_current_dark_palette_and_matching_light_pair(self):
        with patch.object(theme.subprocess, "run", side_effect=self.runner):
            pairs = theme.paired_colors(self.colors, {"matugenScheme": "scheme-tonal-spot"})
        self.assertEqual(pairs["primary"], {"light": "#fafafa", "dark": "#123456"})

    def test_detects_real_light_palette_even_if_setting_says_auto(self):
        self.colors["background"] = "#fefefe"
        with patch.object(theme.subprocess, "run", side_effect=self.runner):
            pairs = theme.paired_colors(self.colors, {"mode": "auto"})
        self.assertEqual(pairs["primary"], {"light": "#123456", "dark": "#202020"})

    def test_invalid_palette_never_launches_matugen(self):
        self.colors["primary"] = "red; broken: true"
        with patch.object(theme.subprocess, "run") as run:
            with self.assertRaises(ValueError):
                theme.paired_colors(self.colors, {})
        run.assert_not_called()

    def test_invalid_generated_palette_is_rejected(self):
        self.generated["primary"]["light"]["color"] = "invalid"
        with patch.object(theme.subprocess, "run", side_effect=self.runner):
            with self.assertRaises(ValueError):
                theme.paired_colors(self.colors, {})

    def test_generator_failure_preserves_previous_output(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            (root / "clavis").mkdir()
            (root / "clavis/colors.json").write_text(json.dumps(self.colors))
            (root / "config.json").write_text('{"theme": {}}')
            target = root / "profile/chrome/clavis-colors.css"
            target.parent.mkdir(parents=True)
            target.write_text("previous stylesheet")
            with patch.dict(theme.os.environ, CLAVIS_CONFIG_HOME=folder,
                            CLAVIS_GENERATED_HOME=folder), \
                 patch("sys.argv", ["theme", "--profile", str(root / "profile")]), \
                 patch.object(theme.subprocess, "run", side_effect=FileNotFoundError):
                with self.assertRaises(FileNotFoundError):
                    theme.main()
            self.assertEqual(target.read_text(), "previous stylesheet")


if __name__ == "__main__":
    unittest.main()
