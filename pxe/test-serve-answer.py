#!/usr/bin/env python3
"""Tests du serveur d'answer files du lab (stdlib unittest, aucun réseau externe).

    python3 pxe/test-serve-answer.py
"""
from __future__ import annotations

import importlib.util
import json
import os
import sys
import tempfile
import threading
import unittest
from pathlib import Path
from urllib.error import HTTPError
from urllib.request import Request, urlopen

ROOT = Path(__file__).resolve().parent.parent
SPEC = importlib.util.spec_from_file_location("serve_answer", ROOT / "pxe" / "serve-answer.py")
assert SPEC and SPEC.loader
serve_answer = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(serve_answer)


class ServerTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.tmp = tempfile.TemporaryDirectory()
        base = Path(cls.tmp.name)
        (base / "answers").mkdir()
        (base / "default.toml").write_text(
            '[global]\nroot-password-hashed = "<HASH_MKPASSWD>"\n', encoding="utf-8"
        )
        os.environ["LAB_ROOT_PASSWORD_HASH"] = "$y$testhash"
        os.environ.pop("LAB_WEBHOOK_TOKEN", None)

        cls.server = serve_answer.LabServer(("127.0.0.1", 0), serve_answer.Handler)
        cls.server.answer_dir = str(base)
        cls.server.guest_dir = str(ROOT / "guest")
        cls.server.first_boot_file = str(ROOT / "pxe" / "first-boot.sh")
        cls.server.post_dir = str(base / "post-install")
        cls.server.lab_pubkey = "ssh-ed25519 AAAA... test@lab"
        cls.server.run_hardening = "0"
        cls.server.harden_level = "2"
        cls.server.mgmt_cidr = "10.0.2.0/24,10.10.10.0/24"
        cls.server.base_url = "http://127.0.0.1:8000"
        cls.server.webhook_token = ""
        cls.port = cls.server.server_address[1]
        cls.thread = threading.Thread(target=cls.server.serve_forever, daemon=True)
        cls.thread.start()

    @classmethod
    def tearDownClass(cls) -> None:
        cls.server.shutdown()
        cls.server.server_close()
        cls.tmp.cleanup()

    def _url(self, path: str) -> str:
        return "http://127.0.0.1:{}{}".format(self.port, path)

    def test_health(self) -> None:
        with urlopen(self._url("/health"), timeout=5) as r:
            self.assertEqual(r.status, 200)
            self.assertEqual(r.read().strip(), b"OK")

    def test_answer_injects_hash(self) -> None:
        payload = json.dumps({"network_interfaces": [{"mac": "00:11:22:aa:bb:cc"}]}).encode()
        req = Request(self._url("/answer"), data=payload, headers={"Content-Type": "application/json"})
        with urlopen(req, timeout=5) as r:
            body = r.read().decode()
        self.assertIn("$y$testhash", body)
        self.assertNotIn("<HASH_MKPASSWD>", body)

    def test_first_boot_is_substituted(self) -> None:
        with urlopen(self._url("/first-boot"), timeout=5) as r:
            body = r.read().decode()
        self.assertIn("ssh-ed25519 AAAA... test@lab", body)
        self.assertIn("10.0.2.0/24,10.10.10.0/24", body)
        for token in ("__ROOT_SSH_PUBLIC_KEY__", "__RUN_HARDENING__", "__HARDEN_LEVEL__",
                      "__MGMT_CIDR__", "__ANSWER_SERVER__"):
            self.assertNotIn(token, body)

    def test_guest_file_served(self) -> None:
        with urlopen(self._url("/guest/audit-pve.sh"), timeout=5) as r:
            body = r.read().decode()
        self.assertIn("audit-pve.sh", body)

    def test_guest_path_traversal_blocked(self) -> None:
        with self.assertRaises(HTTPError) as ctx:
            urlopen(self._url("/guest/..%2F..%2Fetc%2Fpasswd"), timeout=5)
        self.assertEqual(ctx.exception.code, 403)

    def test_webhook_archived(self) -> None:
        payload = json.dumps({"system": {"serial": "XYZ"}, "network_interfaces": []}).encode()
        req = Request(self._url("/post-install"), data=payload,
                      headers={"Content-Type": "application/json"})
        with urlopen(req, timeout=5) as r:
            self.assertEqual(json.loads(r.read())["status"], "ok")
        files = list(Path(self.server.post_dir).glob("*.json"))
        self.assertEqual(len(files), 1)
        self.assertEqual(json.loads(files[0].read_text())["system"]["serial"], "XYZ")


if __name__ == "__main__":
    sys.exit(0 if unittest.main(exit=False).result.wasSuccessful() else 1)
