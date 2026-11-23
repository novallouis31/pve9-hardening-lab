#!/usr/bin/env python3
"""Serveur d'answer files PVE Auto Installer (POST JSON -> answer.toml).

Le serveur recoit un POST JSON decrivant la machine (DMI, MAC, disques) et
retourne un answer.toml. Le mot de passe root n'est jamais stocke dans le
depot : il est lu dans la variable d'environnement LAB_ROOT_PASSWORD_HASH
(valeur de root-password-hashed, generee par mkpasswd).

Usage :
    LAB_ROOT_PASSWORD_HASH='$y$...' python3 pxe/serve-answer.py \
        --dir /srv/proxmox/auto-install-server --port 8000
"""
from __future__ import annotations

import argparse
import json
import logging
import os
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

log = logging.getLogger("answer-server")


class Handler(BaseHTTPRequestHandler):
    server_version = "LabAnswerServer/1.0"

    def do_POST(self) -> None:  # noqa: N802
        length = int(self.headers.get("Content-Length", "0"))
        raw = self.rfile.read(length) if length else b""
        try:
            info = json.loads(raw or b"{}")
        except json.JSONDecodeError:
            info = {}
        macs = [n.get("mac", "") for n in info.get("network_interfaces", [])]
        log.info("POST %s from %s - MACs: %s", self.path, self.client_address[0], macs)

        root = Path(self.server.answer_dir)  # type: ignore[attr-defined]
        answer = root / "default.toml"
        for mac in macs:
            candidate = root / "answers" / "{}.toml".format(mac.lower().replace(":", "-"))
            if candidate.exists():
                answer = candidate
                break
        if not answer.exists():
            self.send_response(404)
            self.end_headers()
            return
        body = answer.read_text(encoding="utf-8")
        hashed = os.environ.get("LAB_ROOT_PASSWORD_HASH", "")
        if hashed and "<HASH_MKPASSWD>" in body:
            body = body.replace("<HASH_MKPASSWD>", hashed)
        data = body.encode("utf-8")
        self.send_response(200)
        self.send_header("Content-Type", "text/plain; charset=utf-8")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self) -> None:  # noqa: N802
        if self.path in ("/", "/health"):
            data = b"OK\n"
            self.send_response(200)
        else:
            data = b"not found\n"
            self.send_response(404)
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def log_message(self, fmt: str, *args) -> None:
        log.info("%s - %s", self.address_string(), fmt % args)


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--dir", default="/srv/proxmox/auto-install-server")
    ap.add_argument("--listen", default="0.0.0.0")
    ap.add_argument("--port", type=int, default=8000)
    args = ap.parse_args()
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(message)s")
    server = ThreadingHTTPServer((args.listen, args.port), Handler)
    server.answer_dir = args.dir  # type: ignore[attr-defined]
    log.info("Servant %s sur %s:%d", args.dir, args.listen, args.port)
    server.serve_forever()


if __name__ == "__main__":
    main()
