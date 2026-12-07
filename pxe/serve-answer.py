#!/usr/bin/env python3
"""Serveur PVE Auto Installer : answer files + hook first-boot + webhook.

Le serveur reçoit un POST JSON décrivant la machine (DMI, MAC, disques) et
retourne un answer.toml. Il sert également :

* ``GET  /first-boot`` : le hook de premier démarrage, avec les valeurs du lab
  substituées (clé SSH, niveau de durcissement, CIDR de management, URL) ;
* ``GET  /guest/<fichier>`` : les scripts invités du dépôt (audit, apply, tests) ;
* ``POST /post-install`` : le webhook de fin d'installation, archivé en JSON.

Aucun secret n'est versionné : le mot de passe root est lu dans
``LAB_ROOT_PASSWORD_HASH`` (valeur de ``root-password-hashed`` générée par
``mkpasswd``) et la clé publique dans ``PVE_LAB_SSH_PUBKEY_FILE``.

Usage :
    LAB_ROOT_PASSWORD_HASH='$y$...' PVE_LAB_SSH_PUBKEY_FILE=.keys/id_ed25519.pub \
        python3 pxe/serve-answer.py --dir /srv/proxmox/auto-install-server \
        --guest-dir guest --port 8000
"""
from __future__ import annotations

import argparse
import json
import logging
import os
from datetime import datetime, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import unquote, urlsplit

log = logging.getLogger("answer-server")


def _substitute(template: str, server: "LabServer") -> str:
    """Remplace les placeholders du hook first-boot."""
    values = {
        "__ROOT_SSH_PUBLIC_KEY__": server.lab_pubkey,
        "__RUN_HARDENING__": server.run_hardening,
        "__HARDEN_LEVEL__": server.harden_level,
        "__MGMT_CIDR__": server.mgmt_cidr,
        "__ANSWER_SERVER__": server.base_url,
        "__WEBHOOK_TOKEN__": server.webhook_token,
    }
    for key, value in values.items():
        template = template.replace(key, value)
    return template


class Handler(BaseHTTPRequestHandler):
    server_version = "LabAnswerServer/2.0"

    # -------------------------------------------------------------- utilitaires
    def _send(self, body: bytes, code: int = 200, ctype: str = "text/plain; charset=utf-8") -> None:
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def _server(self) -> "LabServer":
        return self.server  # type: ignore[return-value]

    # -------------------------------------------------------------------- POST
    def do_POST(self) -> None:  # noqa: N802
        length = int(self.headers.get("Content-Length", "0"))
        raw = self.rfile.read(length) if length else b""
        path = urlsplit(self.path).path

        if path.rstrip("/") in ("/post-install", "/post-installation"):
            self._handle_webhook(raw)
            return

        try:
            info = json.loads(raw or b"{}")
        except json.JSONDecodeError:
            info = {}
        macs = [n.get("mac", "") for n in info.get("network_interfaces", [])]
        log.info("POST %s from %s - MACs: %s", self.path, self.client_address[0], macs)

        root = Path(self._server().answer_dir)
        answer = root / "default.toml"
        for mac in macs:
            candidate = root / "answers" / "{}.toml".format(mac.lower().replace(":", "-"))
            if candidate.exists():
                answer = candidate
                break
        if not answer.exists():
            self._send(b"not found\n", 404)
            return
        body = answer.read_text(encoding="utf-8")
        hashed = os.environ.get("LAB_ROOT_PASSWORD_HASH", "")
        if hashed and "<HASH_MKPASSWD>" in body:
            body = body.replace("<HASH_MKPASSWD>", hashed)
        self._send(body.encode("utf-8"))

    def _handle_webhook(self, raw: bytes) -> None:
        token = self.headers.get("X-Lab-Token", "")
        expected = self._server().webhook_token
        if expected and token != expected:
            log.warning("webhook rejected: bad token from %s", self.client_address[0])
            self._send(b"forbidden\n", 403)
            return
        try:
            payload = json.loads(raw or b"{}")
        except json.JSONDecodeError:
            self._send(b"invalid json\n", 400)
            return
        out_dir = Path(self._server().post_dir)
        out_dir.mkdir(parents=True, exist_ok=True)
        stamp = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%SZ")
        out = out_dir / "{}-{}.json".format(stamp, self.client_address[0].replace(":", "-"))
        out.write_text(json.dumps(payload, indent=2, ensure_ascii=False), encoding="utf-8")
        log.info("webhook archived: %s", out)
        self._send(b'{"status":"ok"}\n', 200, "application/json")

    # --------------------------------------------------------------------- GET
    def do_GET(self) -> None:  # noqa: N802
        path = urlsplit(self.path).path.rstrip("/")
        if path in ("", "/", "/health"):
            self._send(b"OK\n")
            return
        if path == "/first-boot":
            source = Path(self._server().first_boot_file)
            if not source.exists():
                self._send(b"not found\n", 404)
                return
            body = _substitute(source.read_text(encoding="utf-8"), self._server())
            self._send(body.encode("utf-8"))
            return
        if path.startswith("/guest/"):
            name = unquote(path[len("/guest/"):])
            if name in (".", "..") or ".." in name or "/" in name:
                self._send(b"forbidden\n", 403)
                return
            source = Path(self._server().guest_dir) / name
            if not source.is_file():
                self._send(b"not found\n", 404)
                return
            self._send(source.read_bytes())
            return
        self._send(b"not found\n", 404)

    def log_message(self, fmt: str, *args) -> None:
        log.info("%s - %s", self.address_string(), fmt % args)


class LabServer(ThreadingHTTPServer):
    answer_dir: str
    guest_dir: str
    first_boot_file: str
    post_dir: str
    lab_pubkey: str
    run_hardening: str
    harden_level: str
    mgmt_cidr: str
    base_url: str
    webhook_token: str


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--dir", default="/srv/proxmox/auto-install-server", help="answer files")
    ap.add_argument("--listen", default="0.0.0.0")
    ap.add_argument("--port", type=int, default=8000)
    ap.add_argument("--guest-dir", default="guest", help="scripts invités à servir via /guest/")
    ap.add_argument("--first-boot", default="pxe/first-boot.sh", help="hook de premier démarrage")
    ap.add_argument("--post-dir", default="", help="archivage des webhooks (défaut : <dir>/post-install)")
    ap.add_argument("--base-url", default="", help="URL utilisée par le hook (défaut : http://<listen>:<port>)")
    ap.add_argument("--run-hardening", default="0", help="lancer le durcissement au premier boot (0/1)")
    ap.add_argument("--harden-level", default="2", help="niveau de durcissement")
    ap.add_argument("--mgmt-cidr", default="10.0.2.0/24", help="CIDR de management autorisé")
    ap.add_argument("--pubkey", default="", help="clé publique root (défaut : PVE_LAB_SSH_PUBKEY_FILE)")
    args = ap.parse_args()

    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(message)s")

    pubkey = args.pubkey or os.environ.get("PVE_LAB_SSH_PUBKEY_FILE", ".keys/id_ed25519.pub")
    key_text = ""
    key_path = Path(pubkey)
    if key_path.exists():
        key_text = key_path.read_text(encoding="utf-8").strip()
    else:
        log.warning("clé publique introuvable : %s (hook installé sans clé)", pubkey)

    server = LabServer((args.listen, args.port), Handler)
    server.answer_dir = args.dir
    server.guest_dir = args.guest_dir
    server.first_boot_file = args.first_boot
    server.post_dir = args.post_dir or str(Path(args.dir) / "post-install")
    server.lab_pubkey = key_text
    server.run_hardening = args.run_hardening
    server.harden_level = args.harden_level
    server.mgmt_cidr = args.mgmt_cidr
    server.base_url = args.base_url or "http://{}:{}".format(
        "127.0.0.1" if args.listen in ("0.0.0.0", "") else args.listen, args.port
    )
    server.webhook_token = os.environ.get("LAB_WEBHOOK_TOKEN", "")

    log.info("answer=%s guest=%s first-boot=%s post=%s", server.answer_dir, server.guest_dir,
             server.first_boot_file, server.post_dir)
    log.info("hook: hardening=%s level=%s mgmt=%s url=%s", server.run_hardening,
             server.harden_level, server.mgmt_cidr, server.base_url)
    server.serve_forever()


if __name__ == "__main__":
    main()
