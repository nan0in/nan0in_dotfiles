#!/usr/bin/env python3
"""Capture with niri/grim; save, copy, or edit a region; optional Satty/Spectacle/grabit."""
import argparse
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import time

PROFILE = Path(__file__).resolve().parents[1]
PNG_END = b'\x00\x00\x00\x00IEND\xaeB`\x82'
# Clavis returns key's compositor-logical WIDTHxHEIGHT+X+Y geometry. grim
# expects "X,Y WIDTHxHEIGHT", so the screenshot path has to translate it.
GEOMETRY = re.compile(r'^(\d+)x(\d+)\+(-?\d+)\+(-?\d+)$')
GRIM_GEOMETRY = re.compile(r'^(-?\d+),(-?\d+) (\d+)x(\d+)$')


def grim_geometry(value):
    """Translate Clavis/key geometry to grim's -g format."""
    text = str(value or '').strip()
    match = GEOMETRY.fullmatch(text)
    if match:
        width, height, x, y = (int(part) for part in match.groups())
        if width > 0 and height > 0:
            return f'{x},{y} {width}x{height}'
        return None
    match = GRIM_GEOMETRY.fullmatch(text)
    if match:
        x, y, width, height = (int(part) for part in match.groups())
        if width > 0 and height > 0:
            return f'{x},{y} {width}x{height}'
    return None


def crop_frozen_frame(frame_path, geometry, screen_geometry, output):
    """Crop the pre-selection frozen frame so the result matches the preview.

    The region selector captures every output before it becomes visible. Using
    that PNG avoids re-capturing live pixels after the overlay closes, which
    would otherwise pick up a different video frame or animation.
    """
    if not frame_path or not screen_geometry:
        return False
    match = GEOMETRY.fullmatch(str(geometry or '').strip())
    if not match:
        return False
    width, height, global_x, global_y = (int(part) for part in match.groups())
    if width <= 0 or height <= 0:
        return False
    try:
        screen_x = int(round(float(screen_geometry.get('x', 0))))
        screen_y = int(round(float(screen_geometry.get('y', 0))))
        screen_width = int(round(float(screen_geometry.get('width', 0))))
        screen_height = int(round(float(screen_geometry.get('height', 0))))
    except (AttributeError, TypeError, ValueError):
        return False
    if screen_width <= 0 or screen_height <= 0:
        return False
    local_x = global_x - screen_x
    local_y = global_y - screen_y
    if local_x < 0 or local_y < 0 or local_x + width > screen_width or local_y + height > screen_height:
        return False
    try:
        from PIL import Image
    except ImportError:
        return False
    try:
        with Image.open(frame_path) as source:
            scale_x = source.width / screen_width
            scale_y = source.height / screen_height
            left = max(0, min(source.width - 1, int(round(local_x * scale_x))))
            top = max(0, min(source.height - 1, int(round(local_y * scale_y))))
            right = max(left + 1, min(source.width, int(round((local_x + width) * scale_x))))
            bottom = max(top + 1, min(source.height, int(round((local_y + height) * scale_y))))
            source.crop((left, top, right, bottom)).save(output, 'PNG')
        return True
    except (OSError, ValueError):
        return False


def notify(text):
    try:
        subprocess.run(['notify-send', '-a', '截图', text], check=False, timeout=3)
    except (OSError, subprocess.SubprocessError):
        pass


def screenshot_directory():
    pictures = os.environ.get('XDG_PICTURES_DIR')
    if not pictures:
        try:
            pictures = subprocess.check_output(['xdg-user-dir', 'PICTURES'], text=True,
                                               timeout=5).strip()
        except (OSError, subprocess.SubprocessError):
            pictures = ''
    if not pictures:
        pictures = str(Path.home() / 'Pictures')
    return Path(pictures).expanduser() / 'Screenshots'


def save_screenshot(image):
    directory = screenshot_directory()
    directory.mkdir(parents=True, exist_ok=True)
    stem = time.strftime('Screenshot-%Y-%m-%d-%H-%M-%S')
    target = directory / f'{stem}.png'
    counter = 2
    while target.exists():
        target = directory / f'{stem}-{counter}.png'
        counter += 1
    shutil.copy2(image, target)
    return target


def copy_image(image):
    try:
        with image.open('rb') as stream:
            subprocess.run(['wl-copy', '--type', 'image/png'], stdin=stream, check=True, timeout=10)
    except (OSError, subprocess.SubprocessError) as error:
        notify('复制失败：' + str(error)[:120])
        return False
    return True


def run_grabit(args, wait=False):
    if not shutil.which('grabit'):
        notify('未安装 grabit；请从 AUR 安装 grabit-bin')
        return False
    try:
        if wait:
            subprocess.run(['grabit', *args], check=False, timeout=3600)
        else:
            subprocess.Popen(['grabit', *args], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                             stderr=subprocess.DEVNULL, start_new_session=True)
    except (OSError, subprocess.SubprocessError) as error:
        notify('grabit 启动失败：' + str(error)[:120])
        return False
    return True


def complete_png(path):
    try:
        with path.open('rb') as stream:
            if stream.read(8) != b'\x89PNG\r\n\x1a\n':
                return False
            stream.seek(-12, 2)
            return stream.read() == PNG_END
    except (OSError, ValueError):
        return False


def choose():
    choices = [
        ('选取区域（Space 保存 / Ctrl+C 复制 / E 编辑）', 'region', 0, False, False),
        ('选取区域 → Satty 编辑', 'region', 0, False, True),
        ('当前窗口 → Satty 编辑', 'window', 0, False, True),
        ('当前屏幕 → Satty 编辑', 'screen', 0, False, True),
        ('全部屏幕 → Satty 编辑', 'desktop', 0, False, True),
        ('5 秒后选区（适合展开菜单）', 'region', 5, False, True),
        ('5 秒后截当前屏幕，包含鼠标', 'screen', 5, True, True),
        ('选取区域 → 备用 Spectacle 编辑', 'spectacle', 0, False, True),
        ('PixPin 风格钉图（grabit）', 'grabit-pin', 0, False, False),
        ('PixPin 风格标注（grabit）', 'grabit-edit', 0, False, False),
    ]
    result = subprocess.run(['fuzzel', '--dmenu', '--prompt', '截图: ', '--lines', str(len(choices))],
                            input='\n'.join(c[0] for c in choices), text=True, capture_output=True, check=False)
    return next((c[1:] for c in choices if c[0] == result.stdout.strip()), None)


def cancel_clavis_region():
    try:
        subprocess.run(['qs', '-c', 'clavis', 'ipc', 'call', 'region-select', 'cancel'],
                       capture_output=True, text=True, check=False, timeout=5)
    except (OSError, subprocess.TimeoutExpired):
        pass


def ack_clavis_region():
    """Tell the selector this script will call dismiss() after saving/copying."""
    try:
        subprocess.run(['qs', '-c', 'clavis', 'ipc', 'call', 'region-select', 'ack'],
                       capture_output=True, text=True, check=False, timeout=5)
    except (OSError, subprocess.TimeoutExpired):
        pass


def dismiss_clavis_region():
    """Hide the frozen selector after the crop/save/copy work is done."""
    try:
        subprocess.run(['qs', '-c', 'clavis', 'ipc', 'call', 'region-select', 'dismiss'],
                       capture_output=True, text=True, check=False, timeout=5)
    except (OSError, subprocess.TimeoutExpired):
        pass


def clavis_region(auto_editor=False):
    """Return selection details, 'CANCELLED', or None to use niri's screenshot UI."""
    if not shutil.which('qs'):
        return None
    action = 'screenshot-edit' if auto_editor else 'screenshot'
    try:
        begin = subprocess.run(['qs', '-c', 'clavis', 'ipc', 'call', 'region-select', 'begin', action],
                               capture_output=True, text=True, check=False, timeout=10)
    except (OSError, subprocess.TimeoutExpired):
        return None
    if begin.returncode:
        return None
    token = begin.stdout.strip()
    if token == 'BUSY':
        notify('区域选择正在进行')
        return 'CANCELLED'
    if token != 'OK':
        return None
    deadline = time.monotonic() + 120
    while time.monotonic() < deadline:
        try:
            result = subprocess.run(['qs', '-c', 'clavis', 'ipc', 'call', 'region-select', 'status'],
                                    capture_output=True, text=True, check=False, timeout=10)
        except (OSError, subprocess.TimeoutExpired):
            cancel_clavis_region()
            return 'CANCELLED'
        if result.returncode:
            cancel_clavis_region()
            return 'CANCELLED'
        try:
            state = json.loads(result.stdout)
        except json.JSONDecodeError:
            cancel_clavis_region()
            return 'CANCELLED'
        status = state.get('status')
        if status == 'accepted':
            geometry = str(state.get('geometry') or '')
            mode = str(state.get('mode') or 'edit')
            pointer = state.get('pointer') is True
            # Keep the frozen overlay visible while this script crops and
            # saves. Older selectors ignore this and dismiss on clear.
            ack_clavis_region()
            subprocess.run(['qs', '-c', 'clavis', 'ipc', 'call', 'region-select', 'clear'],
                           capture_output=True, text=True, check=False, timeout=10)
            if mode not in ('save', 'copy', 'edit'):
                mode = 'edit'
            if not geometry:
                notify('截图未完成：区域几何为空')
                return 'CANCELLED'
            return {
                'geometry': geometry,
                'mode': mode,
                'pointer': pointer,
                'frame': str(state.get('frame') or ''),
                'screen': str(state.get('screen') or ''),
                'screenGeometry': state.get('screenGeometry') or {}
            }
        if status == 'cancelled':
            subprocess.run(['qs', '-c', 'clavis', 'ipc', 'call', 'region-select', 'clear'],
                           capture_output=True, text=True, check=False, timeout=10)
            return 'CANCELLED'
        time.sleep(.1)
    cancel_clavis_region()
    return 'CANCELLED'


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('kind', choices=['region', 'window', 'screen', 'desktop', 'menu'], nargs='?', default='region')
    parser.add_argument('--delay', type=float, default=0)
    parser.add_argument('--pointer', action='store_true')
    parser.add_argument('--editor', choices=['spectacle', 'satty'], default='satty')
    parser.add_argument('--auto-editor', action='store_true')
    args = parser.parse_args()
    if not os.environ.get('NIRI_SOCKET'):
        raise SystemExit('请在 niri 会话中使用')
    if args.kind == 'menu':
        selection = choose()
        if not selection:
            return
        args.kind, args.delay, args.pointer, args.auto_editor = selection
        if args.kind == 'spectacle':
            args.kind, args.editor = 'region', 'spectacle'
    if args.kind == 'grabit-pin':
        run_grabit(['--pin'])
        return
    if args.kind == 'grabit-edit':
        run_grabit(['-e', '-c'], wait=True)
        return
    if not 0 <= args.delay <= 60:
        raise SystemExit('延迟范围为 0…60 秒')
    if args.delay:
        notify(f'{args.delay:g} 秒后开始截图')
        time.sleep(args.delay)
    with tempfile.TemporaryDirectory(prefix='clavis-shot-', dir=os.environ['XDG_RUNTIME_DIR']) as directory:
        image = Path(directory) / 'capture.png'
        mode = 'edit'
        pointer = args.pointer
        clavis_selection = False
        if args.kind == 'region' and not args.pointer and args.delay == 0:
            selection = clavis_region(args.auto_editor)
            if selection == 'CANCELLED':
                return
            if selection:
                clavis_selection = True
                geometry = selection['geometry']
                mode = selection['mode']
                pointer = selection['pointer']
                grim_region = grim_geometry(geometry)
                if not grim_region:
                    notify('截图未完成：区域几何无效')
                    dismiss_clavis_region()
                    return
                # Crop the frozen frame the selector showed. Pointer mode has
                # to recapture live because the frozen PNG never contains the
                # cursor, and grim -c needs the real pointer.
                if not pointer and crop_frozen_frame(selection.get('frame') or '',
                                                     geometry,
                                                     selection.get('screenGeometry') or {},
                                                     image) and complete_png(image):
                    command = None
                else:
                    # A live capture would include the frozen selector, so hide
                    # it first. This is the pointer/crop-failure fallback.
                    dismiss_clavis_region()
                    command = ['grim', *(['-c'] if pointer else []), '-g', grim_region, str(image)]
            else:
                command = ['niri', 'msg', 'action', 'screenshot', '--show-pointer', 'false', '--path', str(image)]
        elif args.kind == 'desktop':
            command = ['grim', *(['-c'] if args.pointer else []), str(image)]
        else:
            action = {'region': 'screenshot', 'window': 'screenshot-window', 'screen': 'screenshot-screen'}[args.kind]
            command = ['niri', 'msg', 'action', action, '--show-pointer', str(args.pointer).lower(), '--path', str(image)]
        if command is not None:
            result = subprocess.run(command, capture_output=True, text=True, check=False, timeout=120)
            if result.returncode:
                notify('截图未完成：' + result.stderr.strip()[:160])
                if clavis_selection:
                    dismiss_clavis_region()
                return
        deadline = time.monotonic() + 120
        while not complete_png(image):
            if time.monotonic() >= deadline:
                if clavis_selection:
                    dismiss_clavis_region()
                return  # Cancelled: never open an editor with an old screenshot.
            time.sleep(.1)
        if mode == 'copy':
            try:
                if copy_image(image):
                    notify('已复制到剪贴板')
            finally:
                if clavis_selection:
                    dismiss_clavis_region()
            return
        if mode == 'save':
            try:
                target = save_screenshot(image)
            except OSError as error:
                notify('保存失败：' + str(error)[:120])
                if clavis_selection:
                    dismiss_clavis_region()
                return
            try:
                copy_image(image)
                notify('已保存到 ' + str(target))
            finally:
                if clavis_selection:
                    dismiss_clavis_region()
            return
        if clavis_selection:
            dismiss_clavis_region()
        if args.editor == 'spectacle' and shutil.which('spectacle') and os.environ.get('DISPLAY'):
            # A separate editor keeps the temporary image alive until this editor exits.
            command = ['spectacle', '--new-instance', '--edit-existing', str(image)]
        else:
            command = ['satty', '--config', str(Path.home() / '.config/niri/satty/config.toml'), '--filename', str(image)]
        editor_env = os.environ.copy()
        if args.editor == "spectacle" and command[0] == "spectacle" and editor_env.get("DISPLAY"):
            # Spectacle 6.8 checks KWin even for imported images on its Wayland backend.
            # Use only its XWayland image editor; capture remains native niri/grim.
            editor_env.update(QT_QPA_PLATFORM="xcb", XDG_SESSION_TYPE="x11")
        subprocess.run(command, check=True, env=editor_env)


if __name__ == '__main__':
    try:
        main()
    except subprocess.TimeoutExpired:
        pass
    except (OSError, subprocess.CalledProcessError) as error:
        print(error)
        notify('截图编辑异常；Super+Alt+Print 保留原生截图入口')
