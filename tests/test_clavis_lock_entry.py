#!/usr/bin/env python3
"""Resume locking contract: authenticate first, preserve acquired locks and fallback."""
import contextlib
import importlib.util
import os
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location(
    'clavis_lock_entry', ROOT / 'wm/clavis/.config/niri-clavis/scripts/lock.py')
entry = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(entry)
OWNER = dict(id='fixture', pid=123, token='fixture')


class ResumeTests(unittest.TestCase):
    def setUp(self):
        self.stack = contextlib.ExitStack()
        self.addCleanup(self.stack.close)
        self.owner = self.stack.enter_context(patch.object(entry, 'session_owner', return_value=OWNER))
        self.swaylock = self.stack.enter_context(patch.object(entry, 'swaylock_running', return_value=False))
        self.watch = self.stack.enter_context(patch.object(entry, 'start_watch'))
        self.stack.enter_context(patch.object(entry.time, 'sleep'))

    def test_existing_secure_lock_only_redraws_without_resetting_authentication(self):
        def ipc(method, **kwargs):
            return 'true' if method in ('isSecure', 'isPresented') else None
        with patch.object(entry, 'ipc', side_effect=ipc) as call:
            self.assertEqual(entry.resume(), 0)
        methods = [args.args[0] for args in call.call_args_list]
        self.assertNotIn('openForSleep', methods)
        self.assertNotIn('open', methods)
        self.assertEqual(methods.count('redraw'), 2)
        self.watch.assert_called_once_with(OWNER)

    def test_missing_lock_is_acquired_without_capture_before_redraw(self):
        acquired = False
        def ipc(method, **kwargs):
            nonlocal acquired
            if method == 'openForSleep':
                acquired = True
                return 'LOCKED'
            if method == 'isSecure':
                return 'true' if acquired else 'false'
            if method == 'isPresented':
                return 'true'
            if method == 'redraw':
                self.assertTrue(acquired)
            return None
        with patch.object(entry, 'ipc', side_effect=ipc) as call:
            self.assertEqual(entry.resume(), 0)
        methods = [args.args[0] for args in call.call_args_list]
        self.assertEqual(methods.count('openForSleep'), 1)
        self.assertNotIn('open', methods)

    def test_existing_fallback_is_retained_without_contacting_shell(self):
        self.swaylock.return_value = True
        with patch.object(entry, 'ipc') as ipc, patch.object(entry, 'fallback') as fallback:
            self.assertEqual(entry.resume(), 0)
        ipc.assert_not_called()
        fallback.assert_not_called()

    def test_unavailable_shell_uses_fallback_and_failure_propagates(self):
        with patch.object(entry, 'ipc', return_value=None) as ipc, \
             patch.object(entry, 'fallback', return_value=1) as fallback:
            self.assertEqual(entry.resume(), 1)
        fallback.assert_called_once_with()
        self.assertNotIn('redraw', [args.args[0] for args in ipc.call_args_list])

    def test_successful_fallback_is_not_replaced_with_another_locker(self):
        self.swaylock.side_effect = [False, True]
        with patch.object(entry, 'ipc', return_value=None) as ipc, \
             patch.object(entry, 'fallback', return_value=0) as fallback:
            self.assertEqual(entry.resume(), 0)
        fallback.assert_called_once_with()
        self.assertNotIn('redraw', [args.args[0] for args in ipc.call_args_list])

    def test_resume_uses_same_serialized_entry_as_lock(self):
        with tempfile.TemporaryFile('w+') as handle, \
             patch.object(entry, 'guard', return_value=handle) as guard, \
             patch.object(entry.fcntl, 'flock') as flock, \
             patch.object(entry, 'resume', return_value=7) as resume, \
             patch.dict(os.environ, dict(XDG_RUNTIME_DIR='/fixture', NIRI_SOCKET='/fixture/socket',
                                         WAYLAND_DISPLAY='fixture')), \
             patch.object(sys, 'argv', ['lock.py', '--resume']):
            self.assertEqual(entry.main(), 7)
            guard.assert_called_once_with('entry')
            flock.assert_called_once_with(handle, entry.fcntl.LOCK_EX)
            resume.assert_called_once_with()


if __name__ == '__main__':
    unittest.main()
