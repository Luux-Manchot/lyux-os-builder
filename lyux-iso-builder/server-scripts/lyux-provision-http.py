#!/usr/bin/env python3
"""HTTP lab (192.168.10.1:8091) : CA publique + identifiants SSSD bind.

Ne sert PAS le mot de passe Administrateur du domaine.
Écoute uniquement LYUX_LAB_IP (défaut 192.168.10.1).
"""
from __future__ import annotations

import os
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path

BIND = os.environ.get("LYUX_LAB_IP", "192.168.10.1")
PORT = int(os.environ.get("LYUX_PROVISION_PORT", "8091"))
CA_PATH = Path(os.environ.get("LYUX_CA_PATH", "/var/lib/lyux/provision/ca.crt"))
JOIN_PATH = Path(os.environ.get("LYUX_JOIN_PATH", "/var/lib/lyux/provision/join.env"))


class Handler(BaseHTTPRequestHandler):
    def log_message(self, fmt: str, *args: object) -> None:
        return

    def _send(self, code: int, body: bytes, content_type: str) -> None:
        self.send_response(code)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self) -> None:  # noqa: N802
        if self.path in ("/ca.crt", "/lyux-ca.crt"):
            if not CA_PATH.is_file():
                self._send(404, b"ca missing\n", "text/plain")
                return
            self._send(200, CA_PATH.read_bytes(), "application/x-pem-file")
            return
        if self.path == "/join.env":
            if not JOIN_PATH.is_file():
                self._send(404, b"join missing\n", "text/plain")
                return
            self._send(200, JOIN_PATH.read_bytes(), "text/plain")
            return
        self._send(404, b"not found\n", "text/plain")


def main() -> None:
    httpd = HTTPServer((BIND, PORT), Handler)
    httpd.serve_forever()


if __name__ == "__main__":
    main()
