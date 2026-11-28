"""Profils produits Proxmox : PVE, PBS et PDM.

Le lab a ete concu pour Proxmox VE. Ce module introduit une abstraction
``Product`` qui decrit, pour chaque produit Proxmox, les elements dont le
moteur de durcissement a besoin :

* les marqueurs de detection et la commande de version ;
* le repertoire de configuration, le port web et les services systemd ;
* les certificats TLS et les fichiers sensibles ;
* les scripts invites (audit, apply, tests fonctionnels, de-hardening) ;
* les plans de durcissement disponibles.

Les trois produits partagent le meme socle Debian 13 (trixie). PVE conserve
ses scripts historiques (valides sur 166 controles) ; PBS et PDM partagent des
scripts parametres par ``PRODUCT=pbs|pdm`` pour eviter toute duplication.
"""

from __future__ import annotations

from dataclasses import dataclass

from .ssh import Ssh


@dataclass(frozen=True)
class Product:
    """Description d'un produit Proxmox pris en charge."""

    key: str
    short: str
    label: str
    package: str
    version_cmd: str
    config_dir: str
    web_port: int
    services: tuple[str, ...]
    cert_files: tuple[str, ...]
    audit_script: str
    apply_script: str
    func_script: str | None
    deharden_script: str
    report_title: str
    #: Variable d'environnement a passer au script d'application (PBS/PDM).
    apply_env: str = ""
    #: Plans acceptes par ce produit (cles du dictionnaire de plans).
    plans: tuple[str, ...] = ("cis", "stack")

    def plan_targets(self, plan: str, level: int) -> list[tuple[str, int]]:
        """Traduit un plan utilisateur en etapes ``(cible, niveau)``.

        PVE expose trois durcisseurs independants (core, anssi, ceph) ; PBS et
        PDM n'ont qu'un durcisseur produit. Les plans ANSSI et Ceph restent
        specifiques a PVE (ils referencent /etc/pve et Ceph).
        """
        if plan not in self.plans:
            raise ValueError(
                "plan '{}' non disponible pour {} (plans : {})".format(
                    plan, self.label, ", ".join(self.plans)
                )
            )
        if self.key == "pve":
            if plan == "cis":
                return [("core", level)]
            if plan == "anssi":
                return [("anssi", min(max(level, 1), 4))]
            if plan == "ceph":
                return [("ceph", 1)]
            # stack
            return [
                ("core", level),
                ("anssi", min(max(level, 1), 4)),
                ("ceph", 1),
            ]
        # PBS / PDM : un seul durcisseur, quel que soit le plan retenu.
        return [("core", level)]

    def script_for_target(self, target: str) -> str:
        """Nom du script d'application pour une cible logique."""
        if self.key == "pve":
            mapping = {
                "core": "apply-homesec-core.sh",
                "anssi": "apply-anssi.sh",
                "ceph": "apply-ceph.sh",
            }
            if target not in mapping:
                raise ValueError("cible inconnue pour PVE : {}".format(target))
            return mapping[target]
        if target != "core":
            raise ValueError(
                "cible '{}' non disponible pour {} : utilisez 'core'".format(
                    target, self.label
                )
            )
        return self.apply_script

    def func_suites(self) -> list[tuple[str, str, str]]:
        """Suites de tests fonctionnels : ``(fichier, motif, etiquette)``."""
        suites: list[tuple[str, str, str]] = []
        if self.func_script:
            suites.append((self.func_script, "fonctionnel-", self.short))
        if self.key == "pve":
            suites.append(("func-test-cluster.sh", "fonctionnel-cluster-", "Cluster/Ceph"))
        suites.append(("func-test-os.sh", "fonctionnel-os-", "OS"))
        return suites


PVE = Product(
    key="pve",
    short="PVE",
    label="Proxmox VE 9",
    package="pve-manager",
    version_cmd="pveversion 2>/dev/null | head -1",
    config_dir="/etc/pve",
    web_port=8006,
    services=("pveproxy", "pvedaemon", "pvestatd", "pve-firewall", "ssh"),
    cert_files=("/etc/pve/local/pveproxy-ssl.pem",),
    audit_script="audit-pve.sh",
    apply_script="apply-homesec-core.sh",
    func_script="func-test-pve.sh",
    deharden_script="deharden-pve.sh",
    report_title="Comparatif de hardening - Proxmox VE 9",
    plans=("cis", "anssi", "ceph", "stack"),
)

PBS = Product(
    key="pbs",
    short="PBS",
    label="Proxmox Backup Server 4",
    package="proxmox-backup-server",
    version_cmd="proxmox-backup-manager versions 2>/dev/null | head -1",
    config_dir="/etc/proxmox-backup",
    web_port=8007,
    services=("proxmox-backup-proxy", "proxmox-backup", "ssh"),
    cert_files=(
        "/etc/proxmox-backup/proxy.pem",
        "/etc/proxmox-backup/proxy.key",
    ),
    audit_script="audit-pbs-pdm.sh",
    apply_script="apply-pbs-pdm-core.sh",
    func_script="func-test-pbs-pdm.sh",
    deharden_script="deharden-pbs-pdm.sh",
    report_title="Comparatif de hardening - Proxmox Backup Server 4",
    apply_env="PRODUCT=pbs",
    plans=("cis", "stack"),
)

PDM = Product(
    key="pdm",
    short="PDM",
    label="Proxmox Datacenter Manager 1",
    package="proxmox-datacenter-manager",
    version_cmd="dpkg-query -W -f='${Version}' proxmox-datacenter-manager 2>/dev/null",
    config_dir="/etc/proxmox-datacenter-manager",
    web_port=8443,
    services=(
        "proxmox-datacenter-api",
        "proxmox-datacenter-privileged-api",
        "ssh",
    ),
    cert_files=(
        "/etc/proxmox-datacenter-manager/auth/api.pem",
        "/etc/proxmox-datacenter-manager/auth/api.key",
    ),
    audit_script="audit-pbs-pdm.sh",
    apply_script="apply-pbs-pdm-core.sh",
    func_script="func-test-pbs-pdm.sh",
    deharden_script="deharden-pbs-pdm.sh",
    report_title="Comparatif de hardening - Proxmox Datacenter Manager 1",
    apply_env="PRODUCT=pdm",
    plans=("cis", "stack"),
)

PRODUCTS: dict[str, Product] = {"pve": PVE, "pbs": PBS, "pdm": PDM}

#: Ordre de priorite de la detection automatique. PVE est teste en premier :
#: PDM peut cohabiter avec PVE sur un meme hote, et l'utilisateur doit alors
#: preciser ``--product pdm`` pour cibler le manager.
DETECTION_ORDER = ("pve", "pbs", "pdm")


def _installed_query(product: Product) -> str:
    return (
        "s=$(dpkg-query -W -f='${{Status}}' {pkg} 2>/dev/null); "
        "v=$(dpkg-query -W -f='${{Version}}' {pkg} 2>/dev/null); "
        "case \"$s\" in *'install ok installed'*) echo 'OK:{key}:'\"$v\";; esac"
    ).format(pkg=product.package, key=product.key)


def detect(ssh: Ssh) -> tuple[str, str]:
    """Detecte le produit Proxmox installe sur la cible.

    Retourne ``(cle_produit, version)``. Leve ``ValueError`` si aucun produit
    n'est reconnu.
    """
    cmd = "; ".join(_installed_query(PRODUCTS[k]) for k in DETECTION_ORDER)
    res = ssh.exec(cmd)
    found: dict[str, str] = {}
    for line in (res.out or "").splitlines():
        line = line.strip()
        if not line.startswith("OK:"):
            continue
        parts = line.split(":", 2)
        if len(parts) >= 2:
            found[parts[1]] = parts[2] if len(parts) > 2 else ""
    for key in DETECTION_ORDER:
        if key in found:
            return key, found[key]
    raise ValueError(
        "aucun produit Proxmox detecte (pve-manager, proxmox-backup-server ou "
        "proxmox-datacenter-manager)"
    )


def resolve(product: str, ssh: Ssh | None = None) -> tuple[Product, str]:
    """Resout un produit depuis ``--product`` (``auto`` ou cle explicite).

    Retourne ``(profil, version)``. Pour ``auto``, ``ssh`` doit etre connecte.
    """
    key = (product or "auto").strip().lower()
    if key == "auto":
        if ssh is None:
            raise ValueError("detection automatique impossible sans connexion SSH")
        detected, version = detect(ssh)
        return PRODUCTS[detected], version
    if key not in PRODUCTS:
        raise ValueError(
            "produit inconnu : {} (valeurs : auto, pve, pbs, pdm)".format(product)
        )
    prof = PRODUCTS[key]
    version = ""
    if ssh is not None:
        res = ssh.exec(prof.version_cmd)
        version = (res.out or "").strip().splitlines()[0] if (res.out or "").strip() else ""
    return prof, version


def all_products() -> tuple[Product, ...]:
    """Retourne les profils dans l'ordre de detection."""
    return tuple(PRODUCTS[k] for k in DETECTION_ORDER)
