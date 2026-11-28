"""De-hardening d'une instance Proxmox (equivalent de scripts/deharden.sh).

Cette implementation partage la logique avec le client bash : elle copie le
script distant (``deharden-pve.sh`` pour PVE, ``deharden-pbs-pdm.sh`` pour PBS
et PDM) sur la cible, l'execute et recupere le rapport Markdown produit.

Le client bash reste la reference pour les environnements sans Python ; les
deux implementations exploitent le MEME script distant, donc le comportement
est identique.
"""

from __future__ import annotations

import os
import re
from dataclasses import dataclass, field
from datetime import datetime
from pathlib import Path

from .config import GUEST_DIR
from .console import console
from .products import Product, resolve
from .ssh import Ssh, SshError


@dataclass
class DehardenOptions:
    """Options de la commande de de-hardening."""

    host: str
    port: int = 22
    user: str = "root"
    key: str = ""
    password: str = ""
    product: str = "auto"
    dry_run: bool = False
    keep_packages: bool = False
    report: str = ""
    script: str = ""
    timeout: int = 3600
    guest_dir: Path = field(default_factory=lambda: GUEST_DIR)


def _local_script(options: DehardenOptions, product: Product) -> Path:
    """Localise le script distant a copier."""
    if options.script:
        return Path(options.script)
    return options.guest_dir / product.deharden_script


def deharden(options: DehardenOptions) -> int:
    """Execute le de-hardening sur la cible."""
    console.step("De-hardening de l'instance Proxmox")
    console.write("  cible  : {}@{}:{}".format(options.user, options.host, options.port))
    console.write("  mode   : {}".format("simulation" if options.dry_run else "application"))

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

    try:
        # ------------------------------------------------------ connectivite
        console.step("1. connectivite")
        try:
            ssh.connect()
        except SshError as exc:
            console.error("  connexion impossible : {}".format(exc))
            return 1
        console.write("  authentification : {}".format(ssh.auth_mode))

        # --------------------------------------------- verification de la cible
        console.step("2. verification de la cible")
        try:
            product, version = resolve(options.product, ssh)
        except ValueError as exc:
            console.error("  {}".format(exc))
            return 1
        console.write("  produit : {} ({})".format(
            product.label, version or "version inconnue"))
        check = ssh.exec(
            "test -d {dir} && echo PRODUCT_OK || echo PRODUCT_MISSING".format(
                dir=product.config_dir
            )
        )
        if "PRODUCT_OK" not in (check.out or ""):
            console.error(
                "  la cible ne contient pas {} : {}".format(
                    product.config_dir, product.label
                )
            )
            return 1
        console.write("  {} confirme".format(product.label), "green")

        script = _local_script(options, product)
        if not script.exists():
            console.error("Script distant introuvable : {}".format(script))
            return 1
        unique = "{}-{}".format(os.getpid(), int(datetime.now().timestamp()))
        remote_script = "/tmp/{}-{}.sh".format(product.deharden_script, unique)
        # Important : ne pas utiliser '$$' ici. Le client Python utiliserait
        # la chaine littérale alors que le shell distant developperait le PID,
        # produisant un rapport vide (chemin different).
        remote_report = "/tmp/deharden-report-{}.md".format(unique)

        # ------------------------------------------------------- transfert
        console.step("3. transfert du script distant")
        ssh.put(script, remote_script)
        console.write("  copie : {}".format(remote_script))

        # ------------------------------------------------------ execution
        console.step("4. de-hardening")
        args = []
        if options.dry_run:
            args.append("--dry-run")
        if options.keep_packages:
            args.append("--keep-packages")
        args.append("--report {}".format(remote_report))
        cmd = (
            "chmod 700 '{s}' && PRODUCT={p} bash '{s}' {a}; "
            "rc=$?; rm -f '{s}'; exit $rc"
        ).format(
            s=remote_script, a=" ".join(args), p=product.key
        )
        res = ssh.exec(cmd)
        for line in (res.out or "").splitlines():
            if line.strip():
                console.dim("  " + line)
        rc = res.code

        # ------------------------------------------------------- rapport
        console.step("5. rapport")
        local_report = options.report or "deharden-{}-{}.md".format(
            product.key, re.sub(r"[^A-Za-z0-9_.-]", "_", options.host)
        )
        try:
            Path(local_report).parent.mkdir(parents=True, exist_ok=True)
            ssh.get(remote_report, local_report)
            console.ok("  rapport local : {}".format(local_report))
        except SshError:
            console.warn("  rapport non recupere (voir la sortie ci-dessus)")
        ssh.exec("rm -f '{}'".format(remote_report))

        console.write("")
        if rc == 0:
            console.ok("=== DE-HARDENDING TERMINE ===")
            return 0
        console.error("=== DE-HARDENDING ECHOUE (code {}) ===".format(rc))
        return rc
    finally:
        ssh.close()
