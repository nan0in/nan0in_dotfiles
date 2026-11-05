#!/usr/bin/env python3
"""Reversible, session-only display/backlight/wallpaper power-saving policy."""
import argparse
import fcntl
import json
import os
from pathlib import Path
import subprocess
import tempfile
import time

from display_preview import ipc, parse_mode


WAYWALLEN = 'org.waywallen.waywallen.Daemon'
WALLPAPER_PATH = '/org/waywallen/waywallen/Daemon'
WALLPAPER_INTERFACE = WAYWALLEN + '1'


def command(*args):
    result = subprocess.run(args, capture_output=True, text=True, timeout=5)
    if result.returncode:
        raise RuntimeError(result.stderr.strip() or f'{args[0]} exited with {result.returncode}')
    return result.stdout


def mode_name(mode):
    return '{}x{}@{:.3f}'.format(mode['width'], mode['height'], mode['refresh_rate'] / 1000)


def current_mode(output):
    index = output.get('current_mode')
    modes = output.get('modes', [])
    return modes[index] if isinstance(index, int) and 0 <= index < len(modes) else None


def saver_mode(output):
    current = current_mode(output)
    if not current or current['refresh_rate'] <= 60100:
        return None
    candidates = [mode for mode in output['modes']
                  if (mode['width'], mode['height']) == (current['width'], current['height'])
                  and abs(mode['refresh_rate'] - 60000) <= 100]
    return min(candidates, key=lambda mode: abs(mode['refresh_rate'] - 60000)) if candidates else None


def identity(output):
    return [output.get(key) for key in ('make', 'model', 'serial', 'physical_size')]


class System:
    def outputs(self):
        if not os.environ.get('NIRI_SOCKET'):
            raise RuntimeError('Niri session unavailable; display adjustment skipped')
        return ipc('Outputs')

    def set_mode(self, name, mode):
        ipc({'Output': {'output': name, 'action': {'Mode': {'mode': {'Specific': parse_mode(mode)}}}}})
        for _ in range(20):
            current = current_mode(self.outputs().get(name, {}))
            if current and mode_name(current) == mode:
                return
            time.sleep(0.1)
        raise RuntimeError(f'{name}: display did not confirm mode {mode}')

    def backlights(self):
        result = {}
        for device in sorted(Path('/sys/class/backlight').iterdir()):
            result[device.name] = dict(value=int((device / 'brightness').read_text()),
                                       maximum=int((device / 'max_brightness').read_text()))
        return result

    def set_brightness(self, name, value):
        command('brightnessctl', '--class', 'backlight', '--device', name, 'set', str(value), '--quiet')
        if self.backlights().get(name, {}).get('value') != value:
            raise RuntimeError(f'{name}: backlight did not confirm brightness {value}')

    def wallpaper(self):
        owner = json.loads(command('busctl', '--user', '--json=short', 'call',
                                  'org.freedesktop.DBus', '/org/freedesktop/DBus',
                                  'org.freedesktop.DBus', 'NameHasOwner', 's', WAYWALLEN))
        if not owner.get('data', [False])[0]:
            return None
        result = json.loads(command('busctl', '--user', '--json=short', 'get-property',
                                   WAYWALLEN, WALLPAPER_PATH, WALLPAPER_INTERFACE, 'RotationSecs'))
        return dict(rotation=result['data'])

    def set_rotation(self, seconds):
        command('busctl', '--user', 'set-property', WAYWALLEN, WALLPAPER_PATH,
                WALLPAPER_INTERFACE, 'RotationSecs', 'u', str(seconds))

    def playback(self, action):
        command('busctl', '--user', 'call', WAYWALLEN, WALLPAPER_PATH, WALLPAPER_INTERFACE, action)


def write_state(path, state):
    with tempfile.NamedTemporaryFile(mode='w', dir=path.parent, delete=False) as stream:
        temporary = Path(stream.name)
        try:
            json.dump(state, stream)
            stream.flush()
            os.fsync(stream.fileno())
            os.replace(temporary, path)
        finally:
            temporary.unlink(missing_ok=True)


def manage(action, path, brightness=40, system=None):
    system = system or System()
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
    errors = []
    with (path.parent / (path.name + '.lock')).open('a') as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        state = json.loads(path.read_text()) if path.exists() else dict(schemaVersion=1, outputs={}, backlights={})
        if state.get('schemaVersion') != 1:
            raise ValueError('Unsupported power-saving snapshot; existing state preserved')
        if action == 'restore' and not path.exists():
            return dict(schemaVersion=1, active=False, errors=[])
        # Rotation is a persisted daemon preference, so its journal must survive
        # logout/reboot. Display/backlight overrides only belong to this Niri
        # session: never restore another session's temporary hardware settings.
        session = os.environ.get('NIRI_SOCKET', os.environ.get('XDG_SESSION_ID', ''))
        if state.get('displaySession', session) != session:
            state['outputs'] = {}
            state['backlights'] = {}
        state['displaySession'] = session

        # Persist each original value BEFORE changing it. Repeated apply calls
        # and shell reloads therefore retain the original, non-saving baseline.
        def attempt(operation):
            try:
                operation()
            except (OSError, ValueError, RuntimeError, subprocess.SubprocessError) as error:
                errors.append(str(error))

        def displays():
            outputs = system.outputs()
            for name, output in outputs.items():
                current = current_mode(output)
                if not current:
                    continue
                if action == 'apply':
                    target = saver_mode(output)
                    if not target:
                        if current['refresh_rate'] > 60100:
                            errors.append(f'{name}: no supported 60 Hz mode at the current resolution')
                        continue
                    entry = state['outputs'].get(name)
                    if not entry or entry['identity'] != identity(output):
                        entry = dict(identity=identity(output), before=mode_name(current), applied=mode_name(target))
                        state['outputs'][name] = entry
                    write_state(path, state)
                    attempt(lambda: system.set_mode(name, entry['applied']))
                else:
                    entry = state['outputs'].get(name)
                    if not entry:
                        continue
                    if entry['identity'] == identity(output) and mode_name(current) == entry['applied']:
                        # Don't replace a display, resolution or brightness the
                        # user deliberately changed while saving was enabled.
                        previous_errors = len(errors)
                        attempt(lambda: system.set_mode(name, entry['before']))
                        if len(errors) != previous_errors:
                            continue
                    else:
                        state['outputs'].pop(name, None)
                    state['outputs'].pop(name, None)
            if action == 'restore':
                for name in list(state['outputs']):
                    if name not in outputs or not current_mode(outputs[name]):
                        state['outputs'].pop(name)

        def backlights():
            devices = system.backlights()
            for name, device in devices.items():
                if action == 'apply':
                    target = max(1, round(device['maximum'] * brightness / 100))
                    if device['value'] <= target:
                        continue
                    entry = state['backlights'].get(name)
                    if not entry or entry['maximum'] != device['maximum']:
                        entry = dict(before=device['value'], applied=target, maximum=device['maximum'])
                        state['backlights'][name] = entry
                    write_state(path, state)
                    attempt(lambda: system.set_brightness(name, entry['applied']))
                else:
                    entry = state['backlights'].get(name)
                    if not entry:
                        continue
                    if device['maximum'] == entry['maximum'] and device['value'] == entry['applied']:
                        previous_errors = len(errors)
                        attempt(lambda: system.set_brightness(name, entry['before']))
                        if len(errors) != previous_errors:
                            continue
                    state['backlights'].pop(name)
            if action == 'restore':
                for name in list(state['backlights']):
                    if name not in devices:
                        state['backlights'].pop(name)

        def wallpaper():
            live = system.wallpaper()
            if action == 'apply' and live is not None:
                state.setdefault('wallpaper', dict(rotation=live['rotation']))
                write_state(path, state)
                system.set_rotation(0)
                # Pause retains the current frame as a static wallpaper,
                # rather than changing the user's library selection or image.
                system.playback('Pause')
            elif action == 'restore' and 'wallpaper' in state:
                if live is None:
                    raise RuntimeError('Wallpaper daemon unavailable; playback restoration pending')
                if live['rotation'] == 0:
                    system.set_rotation(state['wallpaper']['rotation'])
                system.playback('Resume')
                state.pop('wallpaper')

        attempt(displays)
        attempt(backlights)
        attempt(wallpaper)
        remaining = bool(state['outputs'] or state['backlights'] or 'wallpaper' in state)
        if action == 'apply' or remaining:
            write_state(path, state)
        else:
            path.unlink(missing_ok=True)
        return dict(schemaVersion=1, active=action == 'apply', pendingRestore=action == 'restore' and remaining,
                    errors=errors)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('action', choices=('apply', 'restore'))
    parser.add_argument('--state', required=True)
    parser.add_argument('--brightness', type=int, default=40, choices=range(1, 101), metavar='1..100')
    args = parser.parse_args()
    try:
        result = manage(args.action, args.state, args.brightness)
    except (OSError, ValueError, RuntimeError, subprocess.SubprocessError) as error:
        result = dict(schemaVersion=1, errors=[str(error)])
    print(json.dumps(result, ensure_ascii=False))
    return 1 if result['errors'] else 0


if __name__ == '__main__':
    raise SystemExit(main())
