#!/usr/bin/env python3
"""Behavior contracts for reversible session power-saving adjustments."""
import copy
import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'scripts/system'))
from power_saver_session import manage, mode_name, current_mode


class Desktop:
    def __init__(self):
        self.displays = {'eDP-1': dict(make='Panel', model='Laptop', serial='1', physical_size=[340, 220],
                                      modes=[dict(width=2560, height=1600, refresh_rate=240000),
                                             dict(width=2560, height=1600, refresh_rate=60000)], current_mode=0)}
        self.lights = {'panel': dict(value=75, maximum=100)}
        self.wall = dict(rotation=300)
        self.playing = True
        self.fail_mode = False
        self.fail_brightness = False

    def outputs(self):
        return copy.deepcopy(self.displays)

    def set_mode(self, name, value):
        if self.fail_mode:
            raise RuntimeError('Display adjustment rejected')
        output = self.displays[name]
        output['current_mode'] = next(index for index, mode in enumerate(output['modes'])
                                      if mode_name(mode) == value)

    def backlights(self):
        return copy.deepcopy(self.lights)

    def set_brightness(self, name, value):
        if self.fail_brightness:
            raise RuntimeError('Brightness adjustment rejected')
        self.lights[name]['value'] = value

    def wallpaper(self):
        return copy.deepcopy(self.wall)

    def set_rotation(self, seconds):
        self.wall['rotation'] = seconds

    def playback(self, action):
        self.playing = action == 'Resume'


class SessionPolicy(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)
        self.path = Path(self.directory.name) / 'session.json'
        self.desktop = Desktop()

    def apply(self):
        return manage('apply', self.path, system=self.desktop)

    def restore(self):
        return manage('restore', self.path, system=self.desktop)

    def test_round_trip_survives_repeated_apply_and_new_invocation(self):
        self.assertEqual(self.apply()['errors'], [])
        self.assertEqual(current_mode(self.desktop.displays['eDP-1'])['refresh_rate'], 60000)
        self.assertEqual(self.desktop.lights['panel']['value'], 40)
        self.assertFalse(self.desktop.playing)
        self.assertEqual(self.desktop.wall['rotation'], 0)
        for _ in range(3):
            self.assertEqual(self.apply()['errors'], [])
        self.assertEqual(self.restore()['errors'], [])
        self.assertEqual(current_mode(self.desktop.displays['eDP-1'])['refresh_rate'], 240000)
        self.assertEqual(self.desktop.lights['panel']['value'], 75)
        self.assertTrue(self.desktop.playing)
        self.assertEqual(self.desktop.wall['rotation'], 300)
        self.assertFalse(self.path.exists())
        self.assertEqual(self.restore()['errors'], [])

    def test_never_increases_an_already_dim_or_low_refresh_display(self):
        self.desktop.lights['panel']['value'] = 20
        self.desktop.displays['eDP-1']['modes'][0]['refresh_rate'] = 30000
        self.assertEqual(self.apply()['errors'], [])
        self.assertEqual(self.desktop.lights['panel']['value'], 20)
        self.assertEqual(current_mode(self.desktop.displays['eDP-1'])['refresh_rate'], 30000)
        self.assertEqual(self.restore()['errors'], [])

    def test_restoration_preserves_manual_overrides(self):
        self.apply()
        self.desktop.lights['panel']['value'] = 55
        self.desktop.displays['eDP-1']['modes'].append(dict(width=1920, height=1080, refresh_rate=120000))
        self.desktop.displays['eDP-1']['current_mode'] = 2
        self.desktop.wall['rotation'] = 77
        self.assertEqual(self.restore()['errors'], [])
        self.assertEqual(self.desktop.lights['panel']['value'], 55)
        self.assertEqual(current_mode(self.desktop.displays['eDP-1'])['width'], 1920)
        self.assertEqual(self.desktop.wall['rotation'], 77)

    def test_unsupported_mode_does_not_change_resolution_or_skip_other_savings(self):
        self.desktop.displays['eDP-1']['modes'].pop()
        self.assertTrue(self.apply()['errors'])
        self.assertEqual(current_mode(self.desktop.displays['eDP-1'])['refresh_rate'], 240000)
        self.assertEqual(self.desktop.lights['panel']['value'], 40)
        self.assertEqual(self.restore()['errors'], [])
        self.assertEqual(self.desktop.lights['panel']['value'], 75)

    def test_restore_failures_remain_recoverable_without_repeating_successful_steps(self):
        self.apply()
        self.desktop.fail_mode = True
        result = self.restore()
        self.assertTrue(result['errors'])
        self.assertTrue(result['pendingRestore'])
        self.assertEqual(self.desktop.lights['panel']['value'], 75)
        self.assertTrue(self.desktop.playing)
        self.desktop.fail_mode = False
        self.assertEqual(self.restore()['errors'], [])
        self.assertEqual(current_mode(self.desktop.displays['eDP-1'])['refresh_rate'], 240000)
        self.assertFalse(self.path.exists())

    def test_failed_writes_preserve_baseline_for_retry(self):
        self.desktop.fail_brightness = True
        self.assertTrue(self.apply()['errors'])
        self.assertEqual(self.desktop.lights['panel']['value'], 75)
        self.desktop.fail_brightness = False
        self.assertEqual(self.apply()['errors'], [])
        self.assertEqual(self.restore()['errors'], [])
        self.assertEqual(self.desktop.lights['panel']['value'], 75)

    def test_replaced_monitor_is_not_restored_using_another_monitors_mode(self):
        self.apply()
        self.desktop.displays['eDP-1']['serial'] = 'replacement'
        self.assertEqual(self.restore()['errors'], [])
        self.assertEqual(current_mode(self.desktop.displays['eDP-1'])['refresh_rate'], 60000)

    def test_absent_wallpaper_daemon_is_not_launched(self):
        self.desktop.wall = None
        self.assertEqual(self.apply()['errors'], [])
        self.assertEqual(self.restore()['errors'], [])

    def test_unknown_snapshot_is_preserved(self):
        original = json.dumps(dict(schemaVersion=99))
        self.path.write_text(original)
        with self.assertRaises(ValueError):
            self.apply()
        self.assertEqual(self.path.read_text(), original)

    def test_new_session_restores_persisted_rotation_but_not_old_hardware_overrides(self):
        with patch.dict('os.environ', NIRI_SOCKET='/session-one'):
            self.apply()
        with patch.dict('os.environ', NIRI_SOCKET='/session-two'):
            self.assertEqual(self.restore()['errors'], [])
        self.assertEqual(self.desktop.wall['rotation'], 300)
        self.assertEqual(self.desktop.lights['panel']['value'], 40)
        self.assertEqual(current_mode(self.desktop.displays['eDP-1'])['refresh_rate'], 60000)
        self.assertFalse(self.path.exists())


if __name__ == '__main__':
    unittest.main()
