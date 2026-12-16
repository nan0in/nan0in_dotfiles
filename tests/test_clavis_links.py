import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[1]


class ClavisServiceLinksTest(unittest.TestCase):
    def test_clean_install_and_existing_user_unit(self):
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp)
            repo = home / 'repo'
            # Only the profile and service files are needed, not the theme generators.
            shutil.copytree(ROOT / 'wm/clavis/.config', repo / 'wm/clavis/.config')
            units = home / '.config/systemd/user'
            units.mkdir(parents=True)
            existing = units / 'niri-idle.service'
            existing.write_text('personal unit\n')
            missing = units / 'niri-sleep-lock.service'

            def deploy(action):
                subprocess.run([sys.executable, ROOT / 'scripts/clavis-links.py', action, repo],
                               env={'HOME': str(home), 'PATH': os.defpath},
                               check=True, stdout=subprocess.DEVNULL)

            for _ in range(2):
                deploy('install')
                self.assertTrue(missing.is_symlink() and missing.is_file())
                self.assertEqual(existing.read_text(), 'personal unit\n')
                for unit in (existing, missing):
                    self.assertTrue((units / (unit.name + '.d/80-clavis.conf')).is_file())

            deploy('uninstall')
            self.assertFalse(os.path.lexists(missing))
            self.assertEqual(existing.read_text(), 'personal unit\n')
