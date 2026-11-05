"""Keep QQ's window backend aligned with its native X11 clipboard calls."""
from pathlib import Path
import unittest


FLAGS_FILE = Path(__file__).resolve().parents[1] / 'config/.config/qq-flags.conf'


class QQFlagsTests(unittest.TestCase):
    def setUp(self):
        # linuxqq reads one flag per line and filters lines beginning with '#'.
        self.flags = [line for line in FLAGS_FILE.read_text().splitlines()
                      if line and not line.startswith('#')]

    def test_window_backend_matches_native_clipboard(self):
        backends = [flag for flag in self.flags if flag.startswith('--ozone-platform=')]
        self.assertEqual(backends, ['--ozone-platform=x11'])

    def test_no_obsolete_or_unnecessary_flags(self):
        for flag in self.flags:
            self.assertNotIn('ozone-platform-hint', flag)
            self.assertNotIn('UseOzonePlatform', flag)
            self.assertNotIn('wayland-ime', flag)


if __name__ == '__main__':
    unittest.main()
