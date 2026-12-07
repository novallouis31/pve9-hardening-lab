#!/bin/bash
# =============================================================================
# Hook de premier démarrage - lab de hardening Proxmox
# -----------------------------------------------------------------------------
# Servi par pxe/serve-answer.py sur GET /first-boot. Les placeholders __...__
# sont substitués par le serveur avant envoi a l'installateur PVE.
#
# Référence officielle :
# https://pve.proxmox.com/wiki/Automated_Installation#First_Boot_Hook_Section
# - taille max 1 MiB, shebang obligatoire, interpréteur déjà présent
# - ordering recommandé : "fully-up" (qm / pvesh / API disponibles)
# =============================================================================
set -u

LOG=/var/log/pve-lab-first-boot.log
BASE_URL="__ANSWER_SERVER__"
PUBLIC_KEY="__ROOT_SSH_PUBLIC_KEY__"
RUN_HARDENING="__RUN_HARDENING__"
HARDEN_LEVEL="__HARDEN_LEVEL__"
MGMT_CIDR="__MGMT_CIDR__"
TOKEN="__WEBHOOK_TOKEN__"

log() { printf '[%s] %s\n' "$(date '+%Y-%m-%dT%H:%M:%S%z')" "$*" >> "$LOG"; }

fetch() {
    # fetch <url> <destination> : curl d'abord, wget en repli
    if command -v curl >/dev/null 2>&1; then
        curl -fsSL "$1" -o "$2"
    elif command -v wget >/dev/null 2>&1; then
        wget -q -O "$2" "$1"
    else
        return 1
    fi
}

log "=== first-boot hook - $(hostname) ==="

# --------------------------------------------------------------- clé SSH root
if [ -n "$PUBLIC_KEY" ]; then
    mkdir -p /root/.ssh
    chmod 700 /root/.ssh
    grep -qF "$PUBLIC_KEY" /root/.ssh/authorized_keys 2>/dev/null || \
        printf '%s\n' "$PUBLIC_KEY" >> /root/.ssh/authorized_keys
    chmod 600 /root/.ssh/authorized_keys
    cp /root/.ssh/authorized_keys /etc/pve/priv/authorized_keys 2>/dev/null || true
    log "cle publique du lab installee"
else
    log "AVERTISSEMENT : aucune cle publique fournie par le serveur"
fi

# ------------------------------------------------------ durcissement optionnel
if [ "$RUN_HARDENING" = "1" ]; then
    DEST=/root/pve-lab
    mkdir -p "$DEST"
    ok=1
    for f in audit-pve.sh audit-cis13.sh audit-anssi.sh audit-ceph.sh \
             audit-communautaire.sh apply-homesec-core.sh apply-anssi.sh \
             apply-ceph.sh func-test-pve.sh func-test-cluster.sh func-test-os.sh; do
        fetch "$BASE_URL/guest/$f" "$DEST/$f" || { log "telechargement echoue : $f"; ok=0; }
        chmod 700 "$DEST/$f" 2>/dev/null || true
    done
    if [ "$ok" = "1" ]; then
        log "application du durcissement niveau $HARDEN_LEVEL (MGMT_CIDR=$MGMT_CIDR)"
        MGMT_CIDR="$MGMT_CIDR" LEVEL="$HARDEN_LEVEL" bash "$DEST/apply-homesec-core.sh" >> "$LOG" 2>&1
        rc=$?
        log "durcissement : code=$rc"
        log "pour valider : python3 scripts/pve.py run --phase baseline --run-func"
    else
        log "durcissement ignore : scripts invites indisponibles"
    fi
else
    log "durcissement non demande (RUN_HARDENING=$RUN_HARDENING)"
fi

# ------------------------------------------------------------- inventaire PVE
if command -v pveversion >/dev/null 2>&1; then
    log "version : $(pveversion 2>/dev/null | head -n1)"
fi
if command -v pvecm >/dev/null 2>&1 && [ -f /etc/pve/corosync.conf ]; then
    log "cluster : $(pvecm status 2>/dev/null | grep -ci quorate || true) (0=non quorate)"
fi

log "=== first-boot hook termine ==="
exit 0
