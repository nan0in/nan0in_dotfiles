#!/usr/bin/env python3
"""Serve pixel colors from one screenshot to the Clavis color picker.

The QML overlay owns the visible preview and sends "x y" queries on stdin.
Using one long-lived process keeps live sampling responsive without spawning
grim for every pointer movement.
"""
import os
import sys

try:
    from PIL import Image
except ImportError:
    # The Clavis shell PATH may resolve python3 to the key-cli venv, which
    # intentionally does not carry GUI tooling. Retry with the system Python
    # before reporting a missing dependency.
    for candidate in ("/usr/bin/python3", "/usr/local/bin/python3"):
        if os.path.abspath(candidate) != os.path.abspath(sys.executable) and os.access(candidate, os.X_OK):
            os.execv(candidate, [candidate, os.path.abspath(__file__), *sys.argv[1:]])
    print("ERR Pillow is required for the color picker", flush=True)
    raise SystemExit(1)


def main():
    if len(sys.argv) != 2:
        print("ERR expected one screenshot path", flush=True)
        raise SystemExit(2)
    try:
        image = Image.open(sys.argv[1]).convert("RGB")
    except (OSError, ValueError) as error:
        print(f"ERR {error}", flush=True)
        raise SystemExit(1)

    print(f"SIZE {image.width} {image.height}", flush=True)
    for line in sys.stdin:
        fields = line.split()
        if len(fields) < 2:
            continue
        try:
            x, y = int(fields[0]), int(fields[1])
        except ValueError:
            continue
        if 0 <= x < image.width and 0 <= y < image.height:
            red, green, blue = image.getpixel((x, y))
            print(f"RGB {red} {green} {blue}", flush=True)
        else:
            # Clamp to the nearest edge instead of failing the whole session.
            x = min(max(x, 0), image.width - 1)
            y = min(max(y, 0), image.height - 1)
            red, green, blue = image.getpixel((x, y))
            print(f"RGB {red} {green} {blue}", flush=True)


if __name__ == "__main__":
    main()
