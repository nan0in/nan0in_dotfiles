#!/usr/bin/env python3
"""Black-box reload policy contract, without windows or a real session lock."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import time
import unittest

ROOT = Path(__file__).resolve().parents[1]
QS = shutil.which('qs')


@unittest.skipUnless(QS, 'Quickshell required')
class ReloadGuardTests(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory(prefix='clavis-reload-guard-')
        self.addCleanup(self.directory.cleanup)
        self.root = Path(self.directory.name)
        runtime = self.root / 'runtime'
        runtime.mkdir(mode=0o700)
        self.env = dict(os.environ, QT_QPA_PLATFORM='offscreen', QS_NO_RELOAD_POPUP='1',
                        XDG_RUNTIME_DIR=str(runtime))
        for name in ['NIRI_SOCKET', 'WAYLAND_DISPLAY', 'DISPLAY', 'XDG_SESSION_ID']:
            self.env.pop(name, None)
        shutil.copy2(ROOT / 'Common/LockReloadGuard.qml', self.root / 'LockReloadGuard.qml')
        self.worker = self.root / 'Worker.qml'
        self.write_revision('initial')
        self.shell = self.root / 'shell.qml'
        self.shell.write_text('''import QtQuick
import Quickshell
import Quickshell.Io
ShellRoot {
    id: root
    property bool locked: false
    Worker { id: worker }
    LockReloadGuard { locked: root.locked }
    IpcHandler {
        target: "guard"
        function setLocked(value: bool): void { root.locked = value; }
        function setWatching(value: bool): void { Quickshell.watchFiles = value; }
        function state(): string {
            return JSON.stringify({locked: root.locked, watching: Quickshell.watchFiles,
                                   revision: worker.revision});
        }
    }
}''')
        self.log = (self.root / 'process.log').open('w+')
        self.addCleanup(self.log.close)
        self.process = subprocess.Popen([QS, '-p', str(self.shell)], env=self.env,
                                        stdout=self.log, stderr=subprocess.STDOUT)
        self.addCleanup(self.stop_process)
        self.wait_state(lambda value: value['revision'] == 'initial')

    def stop_process(self):
        if self.process.poll() is None:
            self.process.terminate()
            try:
                self.process.wait(timeout=3)
            except subprocess.TimeoutExpired:
                self.process.kill()
                self.process.wait(timeout=3)

    def write_revision(self, value):
        self.worker.write_text('import QtQuick\nQtObject { property string revision: "' + value + '" }\n')

    def call(self, method, *args):
        return subprocess.run([QS, '-p', str(self.shell), 'ipc', 'call', 'guard', method, *args],
                              env=self.env, capture_output=True, text=True, timeout=3)

    def state(self):
        result = self.call('state')
        if result.returncode:
            raise RuntimeError(result.stderr)
        return json.loads(result.stdout)

    def wait_state(self, predicate):
        deadline = time.monotonic() + 6
        last = ''
        while time.monotonic() < deadline:
            if self.process.poll() is not None:
                break
            try:
                value = self.state()
                if predicate(value):
                    return value
                last = value
            except (RuntimeError, ValueError, subprocess.TimeoutExpired) as error:
                last = str(error)
            time.sleep(.05)
        self.log.flush()
        self.fail(f'No expected state: {last}; log: {(self.root / "process.log").read_text()}')

    def test_locked_edits_do_not_reload_and_unlock_restores_watching(self):
        self.assertTrue(self.state()['watching'])
        self.assertEqual(self.call('setLocked', 'true').returncode, 0)
        self.wait_state(lambda value: value['locked'] and not value['watching'])
        self.write_revision('saved-while-locked')
        time.sleep(.4)  # Longer than the file-watch debounce; no real screen is locked.
        self.assertEqual(self.state(), dict(locked=True, watching=False, revision='initial'))
        self.assertEqual(self.call('setLocked', 'false').returncode, 0)
        self.wait_state(lambda value: not value['locked'] and value['watching'])
        self.write_revision('saved-after-unlock')
        self.wait_state(lambda value: value['revision'] == 'saved-after-unlock' and value['watching'])

    def test_unlock_preserves_previously_disabled_watching(self):
        self.assertEqual(self.call('setWatching', 'false').returncode, 0)
        self.assertEqual(self.call('setLocked', 'true').returncode, 0)
        self.wait_state(lambda value: value['locked'] and not value['watching'])
        self.assertEqual(self.call('setLocked', 'false').returncode, 0)
        self.wait_state(lambda value: not value['locked'] and not value['watching'])


if __name__ == '__main__':
    unittest.main()
