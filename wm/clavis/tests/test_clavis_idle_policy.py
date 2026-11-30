#!/usr/bin/env python3
"""Policy contract for the single session idle runner (scripts/idle-run.py)."""
import importlib.util
import json
from pathlib import Path
import tempfile
import time
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[3]
SPEC = importlib.util.spec_from_file_location(
    'clavis_idle_run', ROOT / 'wm/clavis/.config/niri-clavis/scripts/idle-run.py')
runner = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(runner)


class IdlePolicyTests(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)
        self.path = Path(self.directory.name) / 'idle-policy.json'
        patcher = patch.object(runner, 'POLICY', self.path)
        patcher.start()
        self.addCleanup(patcher.stop)

    def write(self, **values):
        self.path.write_text(json.dumps(values))

    def test_enabled_stages_are_sorted_by_timeout(self):
        self.write(policyEnabled=True, lockEnabled=True, lockTimeout=900,
                   displayOffEnabled=True, displayOffTimeout=300,
                   suspendEnabled=True, suspendTimeout=1800, dimEnabled=True, dimTimeout=60)
        state = runner.snapshot()
        self.assertEqual([name for name, _ in state['stages']], ['displayOff', 'lock', 'suspend'])
        self.assertNotIn('dim', [name for name, _ in state['stages']])

    def test_policy_switch_and_zero_timeout_disable_stages(self):
        self.write(policyEnabled=False, lockEnabled=True, lockTimeout=600,
                   displayOffEnabled=True, displayOffTimeout=900,
                   suspendEnabled=True, suspendTimeout=1800)
        self.assertEqual(runner.snapshot()['stages'], ())
        self.write(policyEnabled=True, lockEnabled=True, lockTimeout=0,
                   displayOffEnabled=False, displayOffTimeout=900,
                   suspendEnabled=True, suspendTimeout=1800)
        self.assertEqual(runner.snapshot()['stages'], (('suspend', 1800),))

    def test_snooze_deadline_pauses_every_stage(self):
        future = int((time.time() + 3600) * 1000)
        self.write(policyEnabled=True, lockEnabled=True, lockTimeout=60,
                   displayOffEnabled=True, displayOffTimeout=120,
                   suspendEnabled=True, suspendTimeout=180, snoozeUntil=future)
        state = runner.snapshot()
        self.assertTrue(state['keepAwake'])
        self.assertEqual(state['stages'], ())
        self.assertEqual(state['deadline'], future)

    def test_expired_snooze_restores_stages(self):
        past = int((time.time() - 60) * 1000)
        self.write(policyEnabled=True, lockEnabled=True, lockTimeout=60,
                   snoozeUntil=past)
        state = runner.snapshot()
        self.assertFalse(state['keepAwake'])
        self.assertEqual(state['stages'], (('lock', 60), ('displayOff', 900)))

    def test_manual_inhibit_wins_without_deadline(self):
        self.write(policyEnabled=True, lockEnabled=True, lockTimeout=60, inhibited=True)
        state = runner.snapshot()
        self.assertTrue(state['keepAwake'])
        self.assertEqual(state['stages'], ())
        self.assertEqual(state['deadline'], 0)

    def test_malformed_values_fall_back_to_upstream_defaults(self):
        self.write(policyEnabled='yes', lockEnabled=None, lockTimeout='later',
                   displayOffEnabled=True, displayOffTimeout=-5,
                   suspendEnabled=True, suspendTimeout=float('nan'), snoozeUntil='soon')
        state = runner.snapshot()
        self.assertEqual(state['stages'], (('lock', 600), ('displayOff', 900), ('suspend', 1800)))
        self.assertFalse(state['keepAwake'])

    def test_missing_file_keeps_safe_defaults(self):
        state = runner.snapshot()
        self.assertEqual(state['stages'], (('lock', 600), ('displayOff', 900)))
        self.assertFalse(state['keepAwake'])

    def test_stage_commands_are_quoted_for_the_shell(self):
        self.assertEqual(runner.shell_join(['niri', 'msg', 'action']), 'niri msg action')
        self.assertEqual(runner.shell_join(['/tmp/lock dir/lock.py']), "'/tmp/lock dir/lock.py'")

    def test_template_policy_covers_every_runner_key(self):
        template = json.loads(
            (ROOT / 'wm/clavis/.config/niri-clavis/settings/idle-policy.json').read_text())
        for key in ('inhibited', 'policyEnabled', 'snoozeUntil'):
            self.assertIn(key, template)
        for name, _, _ in runner.STAGES:
            self.assertIn(name + 'Enabled', template)
            self.assertIn(name + 'Timeout', template)
        # A fresh checkout must never inherit a keep-awake deadline.
        self.assertEqual(template['snoozeUntil'], 0)

    def test_argv_maps_stages_and_never_duplicates_sleep_lock(self):
        state = {'stages': (('lock', 60), ('displayOff', 120), ('suspend', 180)),
                'keepAwake': False, 'deadline': 0}
        argv = runner.swayidle_argv(state)
        self.assertEqual(argv[:2], ['swayidle', '-w'])
        self.assertNotIn('before-sleep', argv)
        self.assertNotIn('lock', argv)
        self.assertEqual(argv.count('timeout'), 3)
        self.assertEqual(argv[argv.index('timeout') + 2], str(runner.LOCK))


if __name__ == '__main__':
    unittest.main()
