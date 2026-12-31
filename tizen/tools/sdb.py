#!/usr/bin/env python3
"""Minimal Samsung TV sdb client (no Tizen Studio, no Rosetta).

sdb is Samsung's fork of the ADB wire protocol: 24-byte little-endian message headers (CNXN / OPEN / OKAY / WRTE /
CLSE) over TCP port 26101, with `shell:` and `sync:` services. This covers what Watch Tonight needs: connect, run a
shell command, push a file, install a .wgt, launch the app, and forward the web inspector port.

  sdb.py [--host IP] shell <command...>
  sdb.py [--host IP] push <local> <remote>
  sdb.py [--host IP] install <file.wgt>           # push + vd_appinstall
  sdb.py [--host IP] launch <app id>              # e.g. WTnight001.WatchTonight
  sdb.py [--host IP] debug <app id>               # launch with the web inspector; prints its port
  sdb.py [--host IP] forward <local port> <remote port>
"""
import argparse
import os
import socket
import struct
import sys
import threading
import time

A_CNXN = 0x4E584E43
A_OPEN = 0x4E45504F
A_OKAY = 0x59414B4F
A_CLSE = 0x45534C43
A_WRTE = 0x45545257
A_VERSION = 0x02000000
MAX_PAYLOAD = 4096
DEFAULT_HOST = os.environ.get("TV_HOST", "192.168.1.50")
PORT = 26101
REMOTE_TMP = "/home/owner/share/tmp/sdk_tools/tmp"


class SDB:
    def __init__(self, host, port=PORT, timeout=15):
        self.sock = socket.create_connection((host, port), timeout=timeout)
        self.local_id = 0
        self.lock = threading.Lock()
        self.max_payload = MAX_PAYLOAD
        self.send(A_CNXN, A_VERSION, MAX_PAYLOAD, b"host::\x00")
        cmd, arg0, arg1, data = self.recv()
        if cmd != A_CNXN:
            raise RuntimeError("TV refused the connection (got %s)" % self.name(cmd))
        self.max_payload = min(arg1 or MAX_PAYLOAD, MAX_PAYLOAD)
        self.banner = data.rstrip(b"\x00").decode(errors="replace")

    @staticmethod
    def name(cmd):
        return struct.pack("<I", cmd).decode(errors="replace")

    def send(self, cmd, arg0, arg1, data=b""):
        header = struct.pack("<6I", cmd, arg0, arg1, len(data), sum(data) & 0xFFFFFFFF, cmd ^ 0xFFFFFFFF)
        with self.lock:
            self.sock.sendall(header + data)

    def _read(self, n):
        buf = b""
        while len(buf) < n:
            chunk = self.sock.recv(n - len(buf))
            if not chunk:
                raise ConnectionError("TV closed the connection")
            buf += chunk
        return buf

    def recv(self):
        cmd, arg0, arg1, length, _check, _magic = struct.unpack("<6I", self._read(24))
        data = self._read(length) if length else b""
        return cmd, arg0, arg1, data

    def open(self, service):
        self.local_id += 1
        local = self.local_id
        self.send(A_OPEN, local, 0, service.encode() + b"\x00")
        while True:
            cmd, arg0, arg1, data = self.recv()
            if cmd == A_OKAY and arg1 == local:
                return Stream(self, local, arg0)
            if cmd == A_CLSE and arg1 == local:
                raise RuntimeError("TV refused service %r" % service)


class Stream:
    def __init__(self, conn, local, remote):
        self.conn, self.local, self.remote = conn, local, remote
        self.pending = b""
        self.closed = False

    def write(self, data):
        for i in range(0, len(data), self.conn.max_payload):
            self.conn.send(A_WRTE, self.local, self.remote, data[i:i + self.conn.max_payload])
            self._wait_okay()

    def _wait_okay(self):
        while True:
            cmd, arg0, arg1, data = self.conn.recv()
            if cmd == A_OKAY:
                return
            if cmd == A_WRTE:
                self.pending += data
                self.conn.send(A_OKAY, self.local, self.remote)
            elif cmd == A_CLSE:
                self.closed = True
                return

    def read_chunk(self):
        """Next WRTE payload, or None once the TV closes the stream."""
        if self.pending:
            data, self.pending = self.pending, b""
            return data
        while not self.closed:
            cmd, arg0, arg1, data = self.conn.recv()
            if cmd == A_WRTE:
                self.conn.send(A_OKAY, self.local, self.remote)
                return data
            if cmd == A_CLSE:
                self.closed = True
        return None

    def read_exact(self, n):
        buf = b""
        while len(buf) < n:
            chunk = self.read_chunk()
            if chunk is None:
                raise ConnectionError("stream closed")
            buf += chunk
        if len(buf) > n:
            self.pending = buf[n:] + self.pending
            buf = buf[:n]
        return buf

    def read_all(self):
        out = b""
        while True:
            chunk = self.read_chunk()
            if chunk is None:
                return out
            out += chunk

    def close(self):
        if not self.closed:
            self.conn.send(A_CLSE, self.local, self.remote)
            self.closed = True


def shell(conn, command):
    return conn.open("shell:" + command).read_all().decode(errors="replace")


def push(conn, local, remote, mode=0o644):
    stream = conn.open("sync:")
    spec = ("%s,%d" % (remote, 0o100000 | mode)).encode()
    stream.write(b"SEND" + struct.pack("<I", len(spec)) + spec)
    with open(local, "rb") as f:
        while True:
            chunk = f.read(conn.max_payload - 8)
            if not chunk:
                break
            stream.write(b"DATA" + struct.pack("<I", len(chunk)) + chunk)
    stream.write(b"DONE" + struct.pack("<I", int(time.time())))
    reply = stream.read_exact(8)
    status, length = reply[:4], struct.unpack("<I", reply[4:])[0]
    if status != b"OKAY":
        message = stream.read_exact(length).decode(errors="replace") if length else ""
        raise RuntimeError("push failed: %s %s" % (status, message))
    stream.write(b"QUIT" + struct.pack("<I", 0))
    stream.close()


def forward(host, local_port, remote_port):
    server = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    server.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    server.bind(("127.0.0.1", local_port))
    server.listen(4)
    print("forwarding 127.0.0.1:%d -> TV:%d" % (local_port, remote_port), flush=True)
    while True:
        client, _ = server.accept()
        threading.Thread(target=_pipe, args=(host, client, remote_port), daemon=True).start()


def _pipe(host, client, remote_port):
    conn = SDB(host)
    conn.sock.settimeout(None)
    stream = conn.open("tcp:%d" % remote_port)

    def upstream():
        try:
            while True:
                data = client.recv(conn.max_payload)
                if not data:
                    break
                conn.send(A_WRTE, stream.local, stream.remote, data)
        except OSError:
            pass
        stream.close()

    threading.Thread(target=upstream, daemon=True).start()
    try:
        while True:
            cmd, arg0, arg1, data = conn.recv()
            if cmd == A_WRTE:
                conn.send(A_OKAY, stream.local, stream.remote)
                client.sendall(data)
            elif cmd == A_CLSE:
                break
    except OSError:
        pass
    client.close()


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--host", default=DEFAULT_HOST)
    parser.add_argument("command")
    parser.add_argument("args", nargs="*")
    opts = parser.parse_args()

    if opts.command == "forward":
        forward(opts.host, int(opts.args[0]), int(opts.args[1]))
        return

    conn = SDB(opts.host)
    if opts.command == "info":
        print(conn.banner)
    elif opts.command == "shell":
        sys.stdout.write(shell(conn, " ".join(opts.args)))
    elif opts.command == "push":
        push(conn, opts.args[0], opts.args[1])
        print("pushed", opts.args[1])
    elif opts.command == "install":
        local = opts.args[0]
        package = opts.args[1] if len(opts.args) > 1 else "WTnight001"
        remote = "%s/%s" % (REMOTE_TMP, os.path.basename(local))
        # The TV shell only runs "0 <cmd>" tools; a plain mkdir/rm resets the
        # connection, and the SDK temp folder already exists.
        push(conn, local, remote)
        conn.sock.close()
        time.sleep(2)  # the TV resets a new connection opened right after a push
        out = shell(SDB(opts.host), "0 vd_appinstall %s %s" % (package, remote))
        sys.stdout.write(out)
        if "failed" in out.lower() and "install completed" not in out.lower():
            sys.exit(1)
    elif opts.command == "launch":
        sys.stdout.write(shell(conn, "0 was_execute %s" % opts.args[0]))
    elif opts.command == "debug":
        sys.stdout.write(shell(conn, "0 debug %s" % opts.args[0]))
    elif opts.command == "kill":
        sys.stdout.write(shell(conn, "0 was_kill %s" % opts.args[0]))
    else:
        parser.error("unknown command " + opts.command)


if __name__ == "__main__":
    main()
