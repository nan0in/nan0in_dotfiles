#!/usr/bin/env python3
"""Configure Waywallen's native display transitions through its local control API.

Wire fields follow waywallen/control.proto (v0.5.0). Unknown protobuf fields and
all plugin settings are retained verbatim. Older daemons are read-only: a
SettingsGet without GlobalSettings.transition is reported as unsupported.
No third-party Python modules or edits to a live TOML/database are required.
"""
import argparse
import base64
import hashlib
import json
import os
import socket
import struct
import subprocess
import time

BUS = ['busctl', '--user', '--timeout=2', 'get-property',
       'org.waywallen.waywallen.Daemon', '/org/waywallen/waywallen/Daemon',
       'org.waywallen.waywallen.Daemon1']
LIMIT = 8 * 1024 * 1024


def varint(value):
    result = bytearray()
    while value > 127:
        result.append((value & 127) | 128)
        value >>= 7
    result.append(value)
    return bytes(result)


def read_varint(data, offset):
    value = 0
    for shift in range(0, 70, 7):
        if offset >= len(data):
            raise ValueError('Truncated protobuf varint')
        byte = data[offset]
        offset += 1
        value |= (byte & 127) << shift
        if byte < 128:
            return value, offset
    raise ValueError('Invalid protobuf varint')


def fields(data):
    offset = 0
    while offset < len(data):
        start = offset
        tag, offset = read_varint(data, offset)
        number, wire = tag >> 3, tag & 7
        if number == 0:
            raise ValueError('Invalid protobuf field')
        if wire == 0:
            value, offset = read_varint(data, offset)
        elif wire in (1, 5):
            end = offset + (8 if wire == 1 else 4)
            value, offset = data[offset:end], end
        elif wire == 2:
            length, offset = read_varint(data, offset)
            end = offset + length
            value, offset = data[offset:end], end
        else:
            raise ValueError('Unsupported protobuf wire type')
        if offset > len(data):
            raise ValueError('Truncated protobuf field')
        yield number, wire, value, data[start:offset]


def scalar(number, value):
    return varint(number << 3) + varint(value)


def message(number, value):
    return varint((number << 3) | 2) + varint(len(value)) + value


def value(data, number, default=None):
    return next((v for n, _, v, _ in fields(data) if n == number), default)


def transition_request(settings, kind, duration):
    global_settings = value(settings, 1)
    if global_settings is None or value(global_settings, 28) is None:
        return None
    current = value(global_settings, 28)
    # Only replace the requested fields; preserve angle, origin, extensions and
    # every unrelated global field (including fields unknown to this client).
    transition = b''.join(raw for n, _, _, raw in fields(current) if n not in (1, 2))
    transition += scalar(1, kind) + scalar(2, duration)
    global_settings = b''.join(raw for n, _, _, raw in fields(global_settings) if n != 28)
    global_settings += message(28, transition)
    # SettingsGet has additional read-only fields. SettingsSet only accepts
    # global=1 and plugins=2. Never omit plugins from a full-replace operation.
    plugins = b''.join(raw for n, _, _, raw in fields(settings) if n == 2)
    return message(1, global_settings) + plugins


class Control:
    """Bounded RFC 6455 binary client for the daemon's loopback-only API."""

    def __init__(self, port):
        if not 1 <= port <= 65535:
            raise ValueError('Invalid Waywallen control port')
        self.socket = socket.create_connection(('127.0.0.1', port), timeout=2)
        self.socket.settimeout(2)
        self.serial = 0
        self.buffer = b''
        key = base64.b64encode(os.urandom(16)).decode()
        request = (f'GET / HTTP/1.1\r\nHost: 127.0.0.1:{port}\r\nUpgrade: websocket\r\n'
                   f'Connection: Upgrade\r\nSec-WebSocket-Key: {key}\r\n'
                   'Sec-WebSocket-Version: 13\r\n\r\n')
        self.socket.sendall(request.encode())
        while b'\r\n\r\n' not in self.buffer:
            chunk = self.socket.recv(4096)
            if not chunk:
                raise ValueError('Waywallen disconnected during WebSocket handshake')
            self.buffer += chunk
            if len(self.buffer) > 65536:
                raise ValueError('Invalid WebSocket handshake')
        header, self.buffer = self.buffer.split(b'\r\n\r\n', 1)
        lines = header.decode('ascii').split('\r\n')
        headers = dict(line.split(':', 1) for line in lines[1:] if ':' in line)
        headers = {k.lower(): v.strip() for k, v in headers.items()}
        accept = base64.b64encode(hashlib.sha1(
            (key + '258EAFA5-E914-47DA-95CA-C5AB0DC85B11').encode()).digest()).decode()
        if (lines[0].split()[1] != '101' or headers.get('sec-websocket-accept') != accept
                or headers.get('upgrade', '').lower() != 'websocket'):
            raise ValueError('Waywallen WebSocket upgrade failed')

    def close(self):
        self.socket.close()

    def read(self, size):
        while len(self.buffer) < size:
            chunk = self.socket.recv(min(size - len(self.buffer), 65536))
            if not chunk:
                raise ValueError('Waywallen disconnected')
            self.buffer += chunk
        data, self.buffer = self.buffer[:size], self.buffer[size:]
        return data

    def send(self, data, opcode=2):
        mask = os.urandom(4)
        size = len(data)
        length = bytes([size]) if size < 126 else (
            b'\x7e' + struct.pack('!H', size) if size <= 65535 else b'\x7f' + struct.pack('!Q', size))
        header = bytes([128 | opcode, 128 | length[0]]) + length[1:] + mask
        self.socket.sendall(header + bytes(byte ^ mask[i % 4] for i, byte in enumerate(data)))

    def receive(self):
        data = bytearray()
        started = False
        while True:
            first, second = self.read(2)
            opcode = first & 15
            if first & 112 or second & 128:
                raise ValueError('Invalid WebSocket frame')
            size = second & 127
            if size == 126:
                size = struct.unpack('!H', self.read(2))[0]
            elif size == 127:
                size = struct.unpack('!Q', self.read(8))[0]
            if size + len(data) > LIMIT:
                raise ValueError('Waywallen control frame is too large')
            payload = self.read(size)
            if opcode in (8, 9, 10):
                if not first & 128 or size > 125:
                    raise ValueError('Invalid WebSocket control frame')
                if opcode == 8:
                    raise ValueError('Waywallen closed the control connection')
                if opcode == 9:
                    self.send(payload, 10)
                continue
            if opcode not in (0, 2) or (opcode == 0) != started:
                raise ValueError('Expected binary WebSocket message')
            started = True
            data.extend(payload)
            if first & 128:
                return bytes(data)

    def rpc(self, field, payload=b''):
        self.serial += 1
        self.send(scalar(1, self.serial) + message(field, payload))
        deadline = time.monotonic() + 4
        for _ in range(512):
            if time.monotonic() >= deadline:
                break
            response = value(self.receive(), 1)
            if response is None or value(response, 1) != self.serial:
                continue  # ServerFrame.event, not our response.
            if value(response, 2, 0) != 1 or value(response, 4, 0) != 0:
                detail = value(response, 3, b'').decode('utf-8', errors='replace')
                raise ValueError('Waywallen rejected transition settings: ' + detail)
            return value(response, field, b'')
        raise TimeoutError('Waywallen control response timed out')


def configure(kind, duration):
    port_reply = subprocess.check_output(BUS + ['WsPort'], text=True,
                                         stderr=subprocess.DEVNULL, timeout=3).split()
    if len(port_reply) != 2 or port_reply[0] != 'q':
        raise ValueError('Invalid Waywallen WsPort reply')
    client = Control(int(port_reply[1]))
    try:
        before = client.rpc(24)
        request = transition_request(before, kind, duration)
        if request is None:
            return dict(schemaVersion=1, supported=False, applied=False)
        current = value(value(before, 1), 28)
        if value(current, 1, 0) != kind or value(current, 2, 0) != duration:
            client.rpc(25, request)
        after = client.rpc(24)
        actual = value(value(after, 1), 28)
        if actual is None or value(actual, 1, 0) != kind or value(actual, 2, 0) != duration:
            raise ValueError('Waywallen did not apply transition settings')
        return dict(schemaVersion=1, supported=True, applied=True, kind=kind, durationMs=duration)
    finally:
        client.close()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--type', choices=['none', 'fade', 'disc', 'random'], required=True)
    parser.add_argument('--duration', type=int, required=True)
    args = parser.parse_args()
    try:
        kind = {'none': 0, 'fade': 1, 'disc': 3, 'random': 3}[args.type]
        result = configure(kind, max(100, min(10000, args.duration)))
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        result = dict(schemaVersion=1, supported=False, applied=False, error=str(error))
    print(json.dumps(result))


if __name__ == '__main__':
    main()
