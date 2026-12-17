#!/usr/bin/env python3
"""A tiny SoftEther password-change RPC server used by the integration test.

It speaks just enough of the real protocol: TLS, the connect.cgi signature POST,
the hello pack and the password-change pack. It is not a VPN server.
"""

import hashlib
import os
import socket
import ssl
import struct
import sys

OLD_PASSWORD = "old-secret"
NEW_PASSWORD = "new-secret"
USERNAME = "alice"
HUB = "VPN"


def sha0(data: bytes) -> bytes:
    h = [0x67452301, 0xEFCDAB89, 0x98BADCFE, 0x10325476, 0xC3D2E1F0]
    bit_len = len(data) * 8
    data += b"\x80"
    while len(data) % 64 != 56:
        data += b"\x00"
    data += struct.pack(">Q", bit_len)
    for i in range(0, len(data), 64):
        w = list(struct.unpack(">16I", data[i:i + 64])) + [0] * 64
        for t in range(16, 80):
            w[t] = (w[t - 3] ^ w[t - 8] ^ w[t - 14] ^ w[t - 16]) & 0xFFFFFFFF
        a, b, c, d, e = h
        for t in range(80):
            if t < 20:
                f = (d ^ (b & (c ^ d))) + 0x5A827999
            elif t < 40:
                f = (b ^ c ^ d) + 0x6ED9EBA1
            elif t < 60:
                f = ((b & c) | (d & (b | c))) + 0x8F1BBCDC
            else:
                f = (b ^ c ^ d) + 0xCA62C1D6
            tmp = (((a << 5) | (a >> 27)) & 0xFFFFFFFF) + e + w[t] + f
            e, d, c, b, a = d, c, ((b << 30) | (b >> 2)) & 0xFFFFFFFF, a, tmp & 0xFFFFFFFF
        h = [(x + y) & 0xFFFFFFFF for x, y in zip(h, [a, b, c, d, e])]
    return b"".join(struct.pack(">I", x) for x in h)


def pack_int(name: str, value: int) -> bytes:
    return pack_value(name, 0, struct.pack(">I", value))


def pack_str(name: str, value: str) -> bytes:
    raw = value.encode()
    return pack_value(name, 2, struct.pack(">I", len(raw)) + raw)


def pack_data(name: str, value: bytes) -> bytes:
    return pack_value(name, 1, struct.pack(">I", len(value)) + value)


def pack_value(name: str, value_type: int, payload: bytes) -> bytes:
    raw_name = name.encode()
    return (
        struct.pack(">I", len(raw_name) + 1)
        + raw_name
        + struct.pack(">I", value_type)
        + struct.pack(">I", 1)
        + payload
    )


def build_pack(elements: list[bytes]) -> bytes:
    return struct.pack(">I", len(elements)) + b"".join(elements)


def encode_hello(random_bytes: bytes) -> bytes:
    return build_pack([
        pack_str("hello", "SoftEther VPN Server"),
        pack_int("version", 502),
        pack_int("build", 5192),
        pack_data("random", random_bytes),
    ])


def parse_pack(data: bytes):
    offset = 0

    def read_u32():
        nonlocal offset
        value = struct.unpack(">I", data[offset:offset + 4])[0]
        offset += 4
        return value

    count = read_u32()
    result = {}
    for _ in range(count):
        name_len = read_u32()
        name = data[offset:offset + name_len - 1].decode()
        offset += name_len - 1
        value_type = read_u32()
        value_count = read_u32()
        values = []
        for _ in range(value_count):
            if value_type == 0:
                values.append(read_u32())
            elif value_type == 1:
                size = read_u32()
                values.append(data[offset:offset + size])
                offset += size
            elif value_type == 2:
                size = read_u32()
                values.append(data[offset:offset + size].decode())
                offset += size
            elif value_type == 3:
                size = read_u32()
                values.append(data[offset:offset + size - 1].decode())
                offset += size
            elif value_type == 4:
                offset += 8
                values.append(0)
            else:
                raise ValueError(f"unknown type {value_type}")
        result[name] = values[0] if values else None
    return result


def recv_request(sock):
    data = b""
    while b"\r\n\r\n" not in data:
        chunk = sock.recv(4096)
        if not chunk:
            raise ConnectionError("client closed")
        data += chunk
    header, remainder = data.split(b"\r\n\r\n", 1)
    length = 0
    for line in header.split(b"\r\n")[1:]:
        if line.lower().startswith(b"content-length:"):
            length = int(line.split(b":", 1)[1].strip())
    while len(remainder) < length:
        remainder += sock.recv(4096)
    return header.decode(), remainder[:length], remainder[length:]


def send_pack(sock, pack: bytes):
    header = (
        "HTTP/1.1 200 OK\r\n"
        "Content-Type: application/octet-stream\r\n"
        f"Content-Length: {len(pack)}\r\n"
        "Connection: Keep-Alive\r\n\r\n"
    ).encode()
    sock.sendall(header + pack)


def main():
    cert = sys.argv[1]
    key = sys.argv[2]
    context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    context.load_cert_chain(cert, key)

    server = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    server.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    server.bind(("127.0.0.1", 0))
    server.listen(5)
    port = server.getsockname()[1]
    print(f"PORT={port}", flush=True)

    try:
        for _ in range(3):
            conn, _ = server.accept()
            try:
                tls = context.wrap_socket(conn, server_side=True)
                random_bytes = os.urandom(20)

                header, body, _ = recv_request(tls)
                if "/vpnsvc/connect.cgi" not in header or body != b"VPNCONNECT":
                    raise ValueError("bad signature request")
                send_pack(tls, encode_hello(random_bytes))

                header, body, _ = recv_request(tls)
                if "/vpnsvc/vpn.cgi" not in header:
                    raise ValueError("bad password request")
                values = parse_pack(body)
                assert values.get("method") == "password"
                assert values.get("hubname") == HUB
                assert values.get("username") == USERNAME

                hashed_old = sha0(OLD_PASSWORD.encode() + USERNAME.upper().encode())
                expected_secure = sha0(hashed_old + random_bytes)
                hashed_new = sha0(NEW_PASSWORD.encode() + USERNAME.upper().encode())
                error = 0
                if values.get("secure_old_password") != expected_secure:
                    error = 69
                elif values.get("new_password") != hashed_new:
                    error = 4
                if error == 0:
                    ntlm = hashlib.new("md4", NEW_PASSWORD.encode("utf-16le")).digest() if "md4" in hashlib.algorithms_available else None
                    if ntlm is not None and values.get("new_password_ntlm") != ntlm:
                        error = 4

                send_pack(tls, build_pack([pack_int("error", error)]))
                tls.close()
            except Exception as exc:  # noqa: BLE001 - test server
                print(f"CONNECTION_ERROR={exc}", file=sys.stderr, flush=True)
            finally:
                conn.close()
    finally:
        server.close()


if __name__ == "__main__":
    main()
