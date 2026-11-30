import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / ".local/src/clavis/scripts/system"))
from usb_devices import changes, snapshot


class UsbDevicesTest(unittest.TestCase):
    def test_connect_remove_reconnect(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            for path in ["usb1", "1-2", "1-2:1.0", "1-3"]:
                device = root / path
                device.mkdir()
                for key, value in {"devnum": "4", "idVendor": "abcd", "idProduct": "1234",
                                   "removable": "fixed" if path == "1-3" else "unknown"}.items():
                    (device / key).write_text(value)
            first = snapshot(root)
            self.assertEqual(changes(None, first), {"devices": ["USB abcd:1234"], "added": []})
            self.assertEqual(changes({}, first)["added"], ["USB abcd:1234"])
            self.assertFalse(changes(first, snapshot(root))["added"])
            self.assertEqual(snapshot(root, removing="1-2"), {})
            (root / "1-2/devnum").write_text("5")
            self.assertEqual(changes(first, snapshot(root))["added"], ["USB abcd:1234"])
