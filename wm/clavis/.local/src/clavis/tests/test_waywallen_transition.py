#!/usr/bin/env python3
"""Control-wire contract: update only transition type/duration, retain settings."""
import importlib.util
from pathlib import Path
import unittest
from unittest.mock import patch

SPEC = importlib.util.spec_from_file_location(
    'waywallen_transition', Path(__file__).resolve().parents[1] / 'scripts/system/waywallen_transition.py')
ww = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(ww)


def global_settings(kind=0, duration=1000):
    transition = ww.scalar(1, kind) + ww.scalar(2, duration) + ww.scalar(4, 33) + ww.scalar(5, 77)
    return ww.message(28, transition) + ww.scalar(17, 500) + ww.message(40, b'future global setting')


class WireTests(unittest.TestCase):
    def test_old_daemon_has_no_write_request(self):
        self.assertIsNone(ww.transition_request(ww.message(1, ww.scalar(17, 500)), 3, 1234))

    def test_update_preserves_other_global_fields_plugin_bytes_and_origin(self):
        plugins = ww.message(2, b'opaque plugin configuration')
        settings = ww.message(1, global_settings()) + plugins + ww.message(3, b'/read-only/log')
        request = ww.transition_request(settings, 3, 1234)
        self.assertEqual([raw for n, _, _, raw in ww.fields(request) if n == 2], [plugins])
        self.assertEqual([n for n, _, _, _ in ww.fields(request)], [1, 2])
        updated = ww.value(request, 1)
        self.assertEqual(ww.value(updated, 17), 500)
        self.assertEqual(ww.value(updated, 40), b'future global setting')
        transition = ww.value(updated, 28)
        self.assertEqual(ww.value(transition, 1), 3)
        self.assertEqual(ww.value(transition, 2), 1234)
        self.assertEqual(ww.value(transition, 4), 33)
        self.assertEqual(ww.value(transition, 5), 77)

    def test_malformed_wire_is_rejected(self):
        for data in [b'\x80', b'\x0a\x05x', b'\x0d\x01', b'\x00', b'\x0f']:
            with self.subTest(data=data), self.assertRaises(ValueError):
                list(ww.fields(data))

    def test_varint_lengths_roundtrip(self):
        for number in [0, 127, 128, 65535, 2**32, 2**63 - 1]:
            encoded = ww.varint(number)
            self.assertEqual(ww.read_varint(encoded, 0), (number, len(encoded)))

    def test_configure_requires_readback_and_is_idempotent(self):
        class FakeControl:
            def __init__(self, port):
                self.settings = ww.message(1, global_settings())
                self.writes = 0

            def rpc(self, field, payload=b''):
                if field == 24:
                    return self.settings
                self.writes += 1
                self.settings = payload
                return b''

            def close(self):
                pass

        fake = FakeControl(1234)
        with patch.object(ww, 'Control', return_value=fake), patch.object(
                ww.subprocess, 'check_output', return_value='q 1234\n'):
            self.assertTrue(ww.configure(3, 1234)['applied'])
            self.assertTrue(ww.configure(3, 1234)['applied'])
        self.assertEqual(fake.writes, 1)


if __name__ == '__main__':
    unittest.main()
