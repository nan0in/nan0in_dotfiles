"""Report physical USB devices as JSON lines; never mount or open them."""
import errno
import json
from pathlib import Path
import socket


SYSFS = Path("/sys/bus/usb/devices")
NETLINK_KOBJECT_UEVENT = 15


def attr(device, field):
    try:
        return (device / field).read_text(errors="replace").strip()
    except OSError:  # The device may have disappeared during enumeration.
        return ""


def snapshot(root=SYSFS, removing=None):
    devices = {}
    for device in sorted(root.glob("*-*")):
        if ":" in device.name or device.name == removing:
            continue  # Ignore interfaces, including those of composite devices.
        vendor, product = attr(device, "idVendor"), attr(device, "idProduct")
        number = attr(device, "devnum")
        if not (vendor and product and number) or attr(device, "removable") == "fixed":
            continue
        key = f"{device.name}/{number}"
        devices[key] = attr(device, "product") or f"USB {vendor}:{product}"
    return devices


def changes(previous, current):
    return {"devices": list(current.values()),
            "added": [name for key, name in current.items()
                      if previous is not None and key not in previous]}


def monitor():
    with socket.socket(socket.AF_NETLINK, socket.SOCK_DGRAM, NETLINK_KOBJECT_UEVENT) as events:
        events.bind((0, 1))  # Subscribe before taking the silent startup snapshot.
        previous = None
        removing = None
        while True:
            current = snapshot(removing=removing)
            if current != previous:
                print(json.dumps(changes(previous, current)), flush=True)
            previous = current
            removing = None
            while True:
                try:
                    data, (sender, _) = events.recvfrom(65536)
                except OSError as exc:
                    if exc.errno == errno.ENOBUFS:
                        break  # Resynchronize after a kernel event queue overflow.
                    raise
                fields = data.split(b"\0")
                if sender or b"SUBSYSTEM=usb" not in fields or b"DEVTYPE=usb_device" not in fields:
                    continue
                if b"ACTION=remove" in fields:
                    removing = fields[0].rsplit(b"/", 1)[-1].decode(errors="replace")
                break


if __name__ == "__main__":
    monitor()
