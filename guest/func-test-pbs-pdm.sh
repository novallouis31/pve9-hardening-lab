#!/usr/bin/env bash
# =============================================================================
# func-test-pbs-pdm.sh - Tests fonctionnels PBS 4 / PDM 1 (avant/apres)
# -----------------------------------------------------------------------------
# Verifie que le durcissement N'ALTERE PAS le fonctionnement du produit :
#   - services critiques (proxy + API)
#   - interface web HTTPS et API JSON
#   - acces SSH et validation de sshd
#   - lecture de la configuration par le compte de service
#   - ecriture dans le repertoire de donnees
#   - coherence certificat / cle privee
#   - fail2ban, auditd, journald, NTP
#   - CLI du produit
#
# Contrat : @@TEST <ID> PASS|FAIL|NA <detail>
# Usage : PRODUCT=pbs|pdm bash func-test-pbs-pdm.sh [repertoire_de_sortie]
# =============================================================================

set -u
export LC_ALL=C

OUT_DIR="${1:-/tmp/pbs-pdm-func}"
mkdir -p "$OUT_DIR" 2>/dev/null || OUT_DIR="/tmp/pbs-pdm-func-$$"
mkdir -p "$OUT_DIR"
STAMP="$(date +%Y%m%d-%H%M%S)"

PRODUCT="${PRODUCT:-}"
if [ -z "$PRODUCT" ]; then
    if [ -d /etc/proxmox-backup ]; then PRODUCT=pbs
    elif [ -d /etc/proxmox-datacenter-manager ]; then PRODUCT=pdm
    else echo "ERREUR : produit introuvable" >&2; exit 2; fi
fi
case "$PRODUCT" in
    pbs)
        PSHORT="PBS"; PLABEL="Proxmox Backup Server"
        CONFIG_DIR=/etc/proxmox-backup; DATA_DIR=/var/lib/proxmox-backup
        LOG_DIR=/var/log/proxmox-backup; WEB_PORT=8007
        SVC_PROXY=proxmox-backup-proxy; SVC_API=proxmox-backup
        SVC_USER=backup
        CERT=$CONFIG_DIR/proxy.pem; KEY=$CONFIG_DIR/proxy.key
        ;;
    pdm)
        PSHORT="PDM"; PLABEL="Proxmox Datacenter Manager"
        CONFIG_DIR=/etc/proxmox-datacenter-manager; DATA_DIR=/var/lib/proxmox-datacenter-manager
        LOG_DIR=/var/log/proxmox-datacenter-manager; WEB_PORT=8443
        SVC_PROXY=proxmox-datacenter-api; SVC_API=proxmox-datacenter-privileged-api
        SVC_USER=www-data
        CERT=$CONFIG_DIR/auth/api.pem; KEY=$CONFIG_DIR/auth/api.key
        ;;
    *) echo "PRODUCT doit valoir pbs ou pdm" >&2; exit 2 ;;
esac

REPORT="$OUT_DIR/fonctionnel-${PRODUCT}-${STAMP}.txt"
PASS=0; FAIL=0; NA=0
: > "$REPORT"

t() {
    local id="$1" status="$2"; shift 2
    printf '@@TEST %s %s %s\n' "$id" "$status" "$*" | tee -a "$REPORT"
    case "$status" in
        PASS) PASS=$((PASS+1)) ;;
        FAIL) FAIL=$((FAIL+1)) ;;
        NA)   NA=$((NA+1)) ;;
    esac
}

cert_key_match() {
    local c="$1" k="$2" a b
    [ -f "$c" ] && [ -f "$k" ] || return 1
    a=$(openssl x509 -in "$c" -pubkey -noout 2>/dev/null | sha256sum | awk '{print $1}')
    b=$(openssl pkey -in "$k" -pubout 2>/dev/null | sha256sum | awk '{print $1}')
    [ -n "$a" ] && [ "$a" = "$b" ]
}

echo "### func-test-pbs-pdm.sh - $PLABEL - $(date -Is)" | tee -a "$REPORT"

# ------------------------------------------------------------------ services
for pair in "$SVC_PROXY:FT.SVC.PROXY" "$SVC_API:FT.SVC.API"; do
    svc="${pair%%:*}"; id="${pair##*:}"
    if systemctl is-active --quiet "$svc" 2>/dev/null; then
        t "$id" PASS "$svc actif"
    else
        t "$id" FAIL "$svc inactif"
    fi
done

# ------------------------------------------------------------- interface web
web_code=$(curl -k -s -o /dev/null -w '%{http_code}' --max-time 15 "https://127.0.0.1:$WEB_PORT/" 2>/dev/null || echo 000)
case "$web_code" in
    200|301|302|303|401|403) t "FT.WEB.HTTPS" PASS "interface web HTTP $web_code sur $WEB_PORT" ;;
    000) t "FT.WEB.HTTPS" FAIL "aucune reponse HTTPS sur $WEB_PORT" ;;
    *) t "FT.WEB.HTTPS" FAIL "code HTTP inattendu : $web_code" ;;
esac
api_code=$(curl -k -s -o /dev/null -w '%{http_code}' --max-time 15 "https://127.0.0.1:$WEB_PORT/api2/json/version" 2>/dev/null || echo 000)
case "$api_code" in
    200|401) t "FT.API.JSON" PASS "API JSON repond (HTTP $api_code)" ;;
    000) t "FT.API.JSON" FAIL "API JSON injoignable" ;;
    *) t "FT.API.JSON" FAIL "API JSON code $api_code" ;;
esac

# ----------------------------------------------------------------------- SSH
if systemctl is-active --quiet ssh 2>/dev/null; then
    t "FT.SSH.SERVICE" PASS "sshd actif"
else
    t "FT.SSH.SERVICE" FAIL "sshd inactif"
fi
if sshd -t 2>/dev/null; then
    t "FT.SSH.CONFIG" PASS "configuration sshd valide"
else
    t "FT.SSH.CONFIG" FAIL "sshd -t invalide"
fi
if [ -s /root/.ssh/authorized_keys ] && grep -qE '^(ssh-|ecdsa-|sk-)' /root/.ssh/authorized_keys 2>/dev/null; then
    t "FT.SSH.KEY" PASS "cle publique presente pour root"
else
    t "FT.SSH.KEY" FAIL "aucune cle publique root (acces par mot de passe uniquement)"
fi

# --------------------------------------------------- permissions du service
if getent passwd "$SVC_USER" >/dev/null 2>&1; then
    if runuser -u "$SVC_USER" -- test -r "$CERT" 2>/dev/null; then
        t "FT.CONFIG.READ" PASS "$SVC_USER peut lire $(basename "$CERT")"
    else
        t "FT.CONFIG.READ" FAIL "$SVC_USER ne peut pas lire $(basename "$CERT")"
    fi
    if runuser -u "$SVC_USER" -- test -w "$DATA_DIR" 2>/dev/null; then
        t "FT.DATA.WRITE" PASS "$SVC_USER peut ecrire dans $DATA_DIR"
    else
        t "FT.DATA.WRITE" FAIL "$SVC_USER ne peut pas ecrire dans $DATA_DIR"
    fi
else
    t "FT.CONFIG.READ" FAIL "compte de service $SVC_USER absent"
    t "FT.DATA.WRITE" FAIL "compte de service $SVC_USER absent"
fi

# --------------------------------------------------------------- certificats
if cert_key_match "$CERT" "$KEY"; then
    t "FT.CERT.KEYMATCH" PASS "certificat et cle prives correspondent"
else
    t "FT.CERT.KEYMATCH" FAIL "certificat et cle ne correspondent pas"
fi
if openssl x509 -in "$CERT" -noout -checkend 2592000 >/dev/null 2>&1; then
    t "FT.CERT.VALID" PASS "certificat valide > 30 jours"
else
    t "FT.CERT.VALID" FAIL "certificat absent ou expire"
fi

# ------------------------------------------------------- journalisation/IDP
if systemctl is-active --quiet systemd-journald 2>/dev/null; then
    t "FT.JOURNALD" PASS "journald actif"
else
    t "FT.JOURNALD" FAIL "journald inactif"
fi
if systemctl is-active --quiet auditd 2>/dev/null; then
    t "FT.AUDITD" PASS "auditd actif"
else
    t "FT.AUDITD" NA "auditd non installe (niveaux 1+ l'installent)"
fi
if systemctl is-active --quiet fail2ban 2>/dev/null; then
    t "FT.F2B" PASS "fail2ban actif"
    if fail2ban-client status 2>/dev/null | grep -qiE "proxmox-backup|proxmox-datacenter"; then
        t "FT.F2B.JAIL" PASS "jail $PSHORT active"
    else
        t "FT.F2B.JAIL" FAIL "jail $PSHORT absente"
    fi
else
    t "FT.F2B" NA "fail2ban non installe"
    t "FT.F2B.JAIL" NA "fail2ban non installe"
fi
if systemctl is-active --quiet chrony 2>/dev/null || systemctl is-active --quiet systemd-timesyncd 2>/dev/null; then
    t "FT.NTP" PASS "synchronisation temps active"
else
    t "FT.NTP" NA "aucun service NTP actif"
fi

# ------------------------------------------------------------------- journaux
if [ -r "$LOG_DIR/api/auth.log" ]; then
    t "FT.LOG.AUTH" PASS "journal d'authentification lisible"
else
    t "FT.LOG.AUTH" NA "$LOG_DIR/api/auth.log absent (aucune connexion)"
fi

# ----------------------------------------------------------------------- CLI
if [ "$PRODUCT" = "pbs" ]; then
    if command -v proxmox-backup-manager >/dev/null 2>&1 \
       && proxmox-backup-manager versions >/dev/null 2>&1; then
        t "FT.CLI" PASS "proxmox-backup-manager fonctionne"
    else
        t "FT.CLI" FAIL "proxmox-backup-manager indisponible"
    fi
    if proxmox-backup-manager datastore list --output-format json >/dev/null 2>&1; then
        t "FT.CLI.DATASTORE" PASS "liste des datastores accessible"
    else
        t "FT.CLI.DATASTORE" FAIL "impossible de lister les datastores"
    fi
else
    if [ -x /usr/sbin/proxmox-datacenter-manager-admin ]; then
        t "FT.CLI" PASS "proxmox-datacenter-manager-admin present"
    else
        t "FT.CLI" FAIL "proxmox-datacenter-manager-admin absent"
    fi
    if dpkg-query -W -f='${Status}' proxmox-datacenter-manager 2>/dev/null | grep -q 'install ok installed'; then
        t "FT.CLI.PKG" PASS "paquet proxmox-datacenter-manager installe"
    else
        t "FT.CLI.PKG" FAIL "paquet proxmox-datacenter-manager absent"
    fi
fi

# ------------------------------------------------------------------ systemd
# Les unites "not-found" sont des restes de paquets desinstalles (par ex.
# pve-daily-update.timer apres conversion PVE -> PBS) : elles ne representent
# pas un service reellement en echec et ne doivent pas faire echouer le test.
failed=$(systemctl --failed --no-legend --no-pager 2>/dev/null \
    | grep -v 'not-found' | wc -l)
if [ "${failed:-0}" -eq 0 ]; then
    t "FT.SYSTEMD.FAILED" PASS "aucune unite systemd en echec"
else
    t "FT.SYSTEMD.FAILED" FAIL "$failed unite(s) systemd en echec"
fi

# ------------------------------------------------------------------ synthese
{
    printf '\n## SYNTHESE\n'
    printf 'PASS=%d FAIL=%d NA=%d\n' "$PASS" "$FAIL" "$NA"
} | tee -a "$REPORT"

echo "Rapport : $REPORT"
exit 0
