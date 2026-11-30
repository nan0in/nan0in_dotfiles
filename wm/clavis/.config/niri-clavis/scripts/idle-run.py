#!/usr/bin/env python3
"""Run swayidle from Clavis idle-policy.json and follow live policy changes.

One idle policy only: this process owns lock, display-off and suspend timers.
The Clavis Shell keeps those IdleMonitors disabled and only writes the JSON
policy file (its dim stage, when enabled, is cosmetic and shares this policy). A scheduled keep-awake deadline ("snoozeUntil") pauses every idle
stage and holds a logind sleep/idle inhibitor until it passes, so neither an
automatic suspend nor an idle lock can interrupt the chosen window.

The inhibitor intentionally covers sleep:idle and does not touch handle-lid-switch:
closing the lid remains the user's explicit suspend request.
"""
import json
import os
from pathlib import Path
import shlex
import signal
import subprocess
import sys
import time

HOME = Path.home()
CONFIG = Path(os.environ.get('XDG_CONFIG_HOME', HOME / '.config'))
POLICY = Path(os.environ.get('CLAVIS_IDLE_POLICY', CONFIG / 'niri-clavis' / 'settings' / 'idle-policy.json'))
LOCK = Path(os.environ.get('CLAVIS_LOCK_SCRIPT', CONFIG / 'niri-clavis' / 'scripts' / 'lock.py'))
POLL_SECONDS = 2.0

# Keep the upstream Clavis defaults when a field is missing or malformed.
STAGES = (
    ('lock', True, 600),
    ('displayOff', True, 900),
    ('suspend', False, 1800),
)


def read_policy():
    try:
        data = json.loads(POLICY.read_text())
    except (OSError, ValueError):
        return {}
    return data if isinstance(data, dict) else {}


def flag(data, key, fallback):
    value = data.get(key)
    return value if isinstance(value, bool) else fallback


def seconds(data, key, fallback):
    try:
        value = float(data.get(key, fallback))
    except (TypeError, ValueError):
        return fallback
    if value != value or value < 0:  # NaN or negative
        return fallback
    return int(min(value, 86400))


def snooze_until(data):
    try:
        value = float(data.get('snoozeUntil', 0))
    except (TypeError, ValueError):
        return 0
    if value != value or value <= 0:
        return 0
    return value


def snapshot(data=None):
    data = read_policy() if data is None else data
    deadline = snooze_until(data)
    keep_awake = flag(data, 'inhibited', False) or deadline > time.time() * 1000
    policy_enabled = flag(data, 'policyEnabled', True)
    stages = []
    if policy_enabled and not keep_awake:
        for name, enabled_default, timeout_default in STAGES:
            if flag(data, name + 'Enabled', enabled_default):
                timeout = seconds(data, name + 'Timeout', timeout_default)
                if timeout > 0:
                    stages.append((name, timeout))
    return {
        'keepAwake': keep_awake,
        'deadline': deadline,
        'stages': tuple(sorted(stages, key=lambda item: item[1])),
    }


def stage_command(name):
    if name == 'lock':
        return [str(LOCK)]
    if name == 'displayOff':
        return ['niri', 'msg', 'action', 'power-off-monitors']
    return ['systemctl', 'suspend']


def swayidle_argv(state):
    # Timeout stages only. Sleep/logind lock handling stays in
    # niri-sleep-lock.service, so a manual suspend is still locked exactly
    # once and no event is registered twice.
    argv = ['swayidle', '-w']
    for name, timeout in state['stages']:
        argv += ['timeout', str(timeout), shell_join(stage_command(name))]
        if name == 'displayOff':
            argv += ['resume', shell_join(['niri', 'msg', 'action', 'power-on-monitors'])]
    return argv


def shell_join(words):
    # swayidle runs each event through /bin/sh -c, so quote for POSIX shells.
    return ' '.join(shlex.quote(word) for word in words)


def describe(state):
    if state['keepAwake']:
        if state['deadline']:
            return 'keep awake until ' + time.strftime('%Y-%m-%d %H:%M', time.localtime(state['deadline'] / 1000))
        return 'keep awake (manual)'
    if not state['stages']:
        return 'all idle stages disabled'
    return ', '.join(f'{name} {timeout}s' for name, timeout in state['stages'])


def stop(process):
    if process is None or process.poll() is not None:
        return
    try:
        process.terminate()
        process.wait(timeout=3)
    except subprocess.TimeoutExpired:
        process.kill()
        process.wait()
    except OSError:
        pass


def start_inhibitor(state, inhibit_enabled):
    if inhibit_enabled:
        reason = describe(state)
        return subprocess.Popen(['systemd-inhibit', '--what=sleep:idle', '--mode=block',
                                 '--who=Clavis idle policy', '--why=' + reason,
                                 'sleep', '2147483647'],
                                stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                                stderr=subprocess.DEVNULL)
    return None


def main():
    if not POLICY.is_file():
        POLICY.parent.mkdir(parents=True, exist_ok=True)
        POLICY.write_text('{}\n')
    if '--print' in sys.argv[1:]:
        state = snapshot()
        print(describe(state))
        print(json.dumps(swayidle_argv(state)))
        return 0

    stopping = False

    def request_stop(_signum, _frame):
        nonlocal stopping
        stopping = True

    signal.signal(signal.SIGTERM, request_stop)
    signal.signal(signal.SIGINT, request_stop)

    current = None
    swayidle = None
    inhibitor = None
    try:
        while not stopping:
            state = snapshot()
            key = (state['stages'], state['keepAwake'], state['deadline'] if state['keepAwake'] else 0)
            if key != current:
                # Swap both children together: stop the old timers, refresh the
                # inhibitor, then start the new timers. This keeps a released
                # deadline from firing a stale lock while no blocker is held.
                stop(swayidle)
                if inhibitor is not None:
                    stop(inhibitor)
                    inhibitor = None
                if state['keepAwake']:
                    inhibitor = start_inhibitor(state, True)
                # swayidle exits immediately when it has no events; leave it
                # stopped instead of respawning an idle manager with no timers.
                swayidle = subprocess.Popen(swayidle_argv(state)) if state['stages'] else None
                current = key
                print('idle-run: ' + describe(state), file=sys.stderr, flush=True)
            elif swayidle is not None and swayidle.poll() is not None:
                # swayidle exited on its own: retry with the same policy.
                swayidle = subprocess.Popen(swayidle_argv(state))
            time.sleep(POLL_SECONDS)
    finally:
        stop(swayidle)
        stop(inhibitor)
    return 0


if __name__ == '__main__':
    sys.exit(main())
