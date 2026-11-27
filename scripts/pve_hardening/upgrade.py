"""Montee mineure d'un noeud Proxmox VE 9.x (ex. 9.2 -> 9.3).

Le script distant ``guest/upgrade-pve9.sh`` effectue les controles de securite
(de-hardening prealable, version, depots), la sauvegarde, le dist-upgrade et la
verification. Ce module se contente de le deployer et de recuperer sa sortie.
"""

from __future__ import annotations

from dataclasses import dataclass, field
from pathlib import Path

from .config import GUEST_DIR
from .console import console
from .ssh import Ssh, SshError

REMOTE_SCRIPT_NAME = "upgrade-pve9.sh"


@dataclass
class UpgradeOptions:
    """Options de la commande de montee de version."""

    host: str
    port: int = 22
    user: str = "root"
    key: str = ""
    password: str = ""
    target: str = "9.3"
    dry_run: bool = False
    keep_repos: bool = False
    report: str = ""
    script: str = ""
    timeout: int = 3600
    guest_dir: Path = field(default_factory=lambda: GUEST_DIR)


def upgrade(options: UpgradeOptions) -> int:
    """Deploie et execute le script de montee de version sur la cible."""
    console.step("Montee de version Proxmox VE -> {}".format(options.target))
    console.write("  cible  : {}@{}:{}".format(options.user, options.host, options.port))
    console.write("  mode   : {}".format("simulation" if options.dry_run else "application"))

    script = Path(options.script) if options.script else options.guest_dir / REMOTE_SCRIPT_NAME
    if not script.exists():
        console.error("Script distant introuvable : {}".format(script))
        return 1

    key = options.key or None
    password = options.password or None
    if not key and not password:
        console.error("Aucun moyen d'authentification : indiquez --key ou --password.")
        return 2

    ssh = Ssh(
        host=options.host,
        port=options.port,
        user=options.user,
        key_path=key,
        password=password,
        timeout=options.timeout,
    )
    remote_script = "/tmp/{}-$$.sh".format(REMOTE_SCRIPT_NAME)

    try:
        console.step("1. connectivite et verification de la cible")
        ssh.connect()
        console.write("  authentification : {}".format(ssh.auth_mode))
        if "PROXMOX_OK" not in (ssh.exec("test -d /etc/pve && echo PROXMOX_OK").out or ""):
            console.error("  la cible ne semble pas etre un noeud Proxmox (/etc/pve absent).")
            return 1
        node = (ssh.exec("hostname").out or "").strip()
        version = (ssh.exec("pveversion 2>/dev/null || true").out or "").strip()
        console.write("  noeud {} : {}".format(node, version or "version inconnue"))

        console.step("2. transfert du script distant")
        ssh.put(script, remote_script)

        console.step("3. montee de version")
        args = ["--target {}".format(options.target)]
        if options.dry_run:
            args.append("--dry-run")
        if options.keep_repos:
            args.append("--keep-repos")
        cmd = "chmod 700 '{s}' && bash '{s}' {a}; rc=$?; rm -f '{s}'; exit $rc".format(
            s=remote_script, a=" ".join(args)
        )
        res = ssh.exec(cmd)
        output = (res.out or "") + (("\n[stderr] " + res.err) if res.err else "")
        console.write(output.rstrip())

        if options.report:
            report = Path(options.report)
            report.parent.mkdir(parents=True, exist_ok=True)
            report.write_text(output, encoding="utf-8")
            console.ok("  rapport local : {}".format(report))

        console.write("")
        if res.code == 0:
            console.ok("=== MONTEE DE VERSION TERMINEE ===")
            return 0
        console.error("=== MONTEE DE VERSION ECHOUEE (code {}) ===".format(res.code))
        return res.code
    finally:
        ssh.close()
