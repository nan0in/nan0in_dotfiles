#!/usr/bin/env python3
"""Apply clipboard compatibility fixes with the private key-cli Python."""
import inspect
from pathlib import Path

from key_cli.clipboard import backend


def patch_function(module, function, anchor, replacement):
    source = inspect.getsource(function)
    if source.count(anchor) != 1 or module.count(source) != 1:
        raise SystemExit(f'Unknown key-cli {function.__name__}; installation left unchanged')
    return module.replace(source, source.replace(anchor, replacement, 1), 1)


def main():
    path = Path(backend.__file__)
    original = updated = path.read_text()
    if backend.select_mime(['UTF8_STRING']) != 'UTF8_STRING':
        updated = patch_function(
            updated, backend.select_mime, '    return ""\n',
            '    # X11 clients such as QQ may offer only this UTF-8 text target.\n'
            '    # Prefer real MIME offers above; preserve the target for wl-paste.\n'
            '    if "UTF8_STRING" in available:\n'
            '        return "UTF8_STRING"\n'
            '    return ""\n',
        )

    # cliphist may truncate a URL mid-host. Both list and inspect must still
    # accept arbitrary clipboard text, even if it looks like a broken URI.
    try:
        backend.parse_uri_list('file://[')
    except ValueError:
        updated = patch_function(
            updated, backend.parse_uri_list, '        parsed = urlparse(uri)\n',
            '        try:\n'
            '            parsed = urlparse(uri)\n'
            '        except ValueError:\n'
            '            return None, []\n',
        )

    if updated == original:
        print('key-cli clipboard compatibility fixes already present')
        return
    compile(updated, str(path), 'exec')
    backup = path.with_suffix('.py.before-clipboard-compat')
    if not backup.exists():
        backup.write_bytes(path.read_bytes())
    temporary = path.with_suffix('.py.tmp')
    temporary.write_text(updated)
    temporary.chmod(path.stat().st_mode & 0o777)
    temporary.replace(path)
    print('Applied clipboard compatibility fixes to private key-cli; backup:', backup)


if __name__ == '__main__':
    main()
