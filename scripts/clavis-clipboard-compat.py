#!/usr/bin/env python3
"""Apply the UTF8_STRING compatibility fix to the private key-cli installation.

Run with the private key-cli Python. Keep the offered target unchanged: wl-paste
must request UTF8_STRING, not a synthetic text/plain name the owner never offered.
"""
import inspect
from pathlib import Path

from key_cli.clipboard import backend


def main():
    if backend.select_mime(['UTF8_STRING']) == 'UTF8_STRING':
        print('key-cli already supports UTF8_STRING')
        return
    source = inspect.getsource(backend.select_mime)
    anchor = '    return ""\n'
    if source.count(anchor) != 1:
        raise SystemExit('Unknown key-cli MIME selector; installation left unchanged')
    replacement = (
        '    # X11 clients such as QQ may offer only this UTF-8 text target.\n'
        '    # Prefer real MIME offers above; preserve the target for wl-paste.\n'
        '    if "UTF8_STRING" in available:\n'
        '        return "UTF8_STRING"\n'
        + anchor
    )
    path = Path(backend.__file__)
    original = path.read_text()
    if original.count(source) != 1:
        raise SystemExit('Ambiguous key-cli source; installation left unchanged')
    updated = original.replace(source, source.replace(anchor, replacement), 1)
    compile(updated, str(path), 'exec')
    backup = path.with_suffix('.py.before-utf8-string')
    if not backup.exists():
        backup.write_bytes(path.read_bytes())
    temporary = path.with_suffix('.py.tmp')
    temporary.write_text(updated)
    temporary.chmod(path.stat().st_mode & 0o777)
    temporary.replace(path)
    print('Added UTF8_STRING support to private key-cli; backup:', backup)


if __name__ == '__main__':
    main()
