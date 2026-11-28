#!/usr/bin/env bash
# =============================================================================
# deharden-pbs-pdm.sh - Restaure un serveur PBS/PDM a son etat anterieur au
#                       durcissement.
# -----------------------------------------------------------------------------
# Mecanisme :
#   1. apply-pbs-pdm-core.sh sauvegarde chaque fichier modifie dans
#      /root/hardening-backups/<horodatage>/ et tient deux correspondances :
#        backups.tsv  original <TAB> copie
#        modes.tsv    original <TAB> fichier .mode
#      ainsi que les manifestes created.list / modified.list.
#   2. Ce script restaure les copies, re-applique les modes, supprime les
#      fichiers crees, retire les paquets ajoutes par le durcissement et
#      reactive les services desactives.
#
# Usage :
#   bash deharden-pbs-pdm.sh                 # dernier backup
#   bash deharden-pbs-pdm.sh --dry-run       # simulation
#   bash deharden-pbs-pdm.sh --keep-packages # conserve les paquets
#   bash deharden-pbs-pdm.sh --report /tmp/x.md
#   bash deharden-pbs-pdm.sh --backup-dir /root/hardening-backups/20260101-120000
# =============================================================================

set -u
export LC_ALL=C

DRY_RUN=0
KEEP_PACKAGES=0
REPORT=""
BACKUP_DIR=""
PRODUCT="${PRODUCT:-}"
BACKUP_ROOT="/root/hardening-backups"
TS="$(date +%Y%m%d-%H%M%S)"
LOG="/var/log/deharden-$TS.log"

log()  { printf '[%s] %s\n' "$(date '+%H:%M:%S')" "$*" | tee -a "$LOG"; }
step() { printf '\n=== %s ===\n' "$*" | tee -a "$LOG"; }
run()  {
    log "EXEC: $*"
    if [ "$DRY_RUN" = "1" ]; then
        printf '    [DRY-RUN] %s\n' "$*" | tee -a "$LOG"
        return 0
    fi
    eval "$@" >>"$LOG" 2>&1 || { log "ECHEC: $*"; return 1; }
    return 0
}

usage() {
    cat <<'EOF'
Usage : deharden-pbs-pdm.sh [options]
  --dry-run            simule sans rien modifier
  --keep-packages      ne desinstalle pas les paquets ajoutes par le hardening
  --backup-dir <dir>   repertoire de sauvegarde precis
  --report <fichier>   rapport Markdown (defaut : /root/deharden-<ts>.md)
  --help               cette aide
Variables : PRODUCT=pbs|pdm (detection automatique sinon)
EOF
}

while [ $# -gt 0 ]; do
    case "$1" in
        --dry-run) DRY_RUN=1 ;;
        --keep-packages) KEEP_PACKAGES=1 ;;
        --backup-dir) BACKUP_DIR="$2"; shift ;;
        --report) REPORT="$2"; shift ;;
        --help|-h) usage; exit 0 ;;
        *) echo "option inconnue : $1" >&2; usage; exit 2 ;;
    esac
    shift
done

# ------------------------------------------------------------------ produit
if [ -z "$PRODUCT" ]; then
    if [ -d /etc/proxmox-backup ]; then PRODUCT=pbs
    elif [ -d /etc/proxmox-datacenter-manager ]; then PRODUCT=pdm
    else echo "ERREUR : ni PBS ni PDM detecte" >&2; exit 2; fi
fi
case "$PRODUCT" in
    pbs) PSHORT="PBS"; PLABEL="Proxmox Backup Server"
         SERVICES="ssh systemd-journald auditd fail2ban rsyslog proxmox-backup-proxy proxmox-backup" ;;
    pdm) PSHORT="PDM"; PLABEL="Proxmox Datacenter Manager"
         SERVICES="ssh systemd-journald auditd fail2ban rsyslog proxmox-datacenter-api proxmox-datacenter-privileged-api" ;;
    *) echo "PRODUCT doit valoir pbs ou pdm" >&2; exit 2 ;;
esac

[ -n "$REPORT" ] || REPORT="/root/deharden-$TS.md"

# --------------------------------------------------------- dernier backup
if [ -z "$BACKUP_DIR" ]; then
    BACKUP_DIR="$(ls -1d "$BACKUP_ROOT"/*/ 2>/dev/null | sort | tail -n1)"
    BACKUP_DIR="${BACKUP_DIR%/}"
fi
if [ -z "$BACKUP_DIR" ] || [ ! -d "$BACKUP_DIR" ]; then
    echo "ERREUR : aucun repertoire de sauvegarde sous $BACKUP_ROOT" >&2
    exit 1
fi

log "==========================================================="
log " deharden-pbs-pdm.sh - $PLABEL"
log " BACKUP=$BACKUP_DIR  DRY_RUN=$DRY_RUN  KEEP_PACKAGES=$KEEP_PACKAGES"
log "==========================================================="

RESTORED=0; REMOVED=0; MODES=0; PKGS_REMOVED=""; PKGS_KEPT=""

# ------------------------------------------------------------- restauration
step "1. restauration des fichiers modifies"
if [ -f "$BACKUP_DIR/backups.tsv" ]; then
    while IFS="$(printf '\t')" read -r orig bak; do
        [ -n "$orig" ] || continue
        [ -e "$bak" ] || { log "  copie absente : $bak"; continue; }
        if [ "$DRY_RUN" = "1" ]; then
            log "  [DRY-RUN] restaurerait $orig depuis $bak"
        else
            mkdir -p "$(dirname "$orig")"
            cp -a "$bak" "$orig" && log "  restaure : $orig"
        fi
        RESTORED=$((RESTORED+1))
    done < "$BACKUP_DIR/backups.tsv"
else
    log "  backups.tsv absent : restauration par nom de fichier"
    find "$BACKUP_DIR" -type f ! -name '*.list' ! -name '*.tsv' ! -name '*.before' \
        ! -name '*.mode' ! -name 'rollback-hardening.sh' | while read -r f; do
        base="$(basename "$f")"
        orig_name="${base%.*}"
        cand="$(find /etc /root /var -name "$orig_name" -type f 2>/dev/null | head -n1)"
        if [ -n "$cand" ]; then
            if [ "$DRY_RUN" = "1" ]; then
                log "  [DRY-RUN] restaurerait $cand depuis $f"
            else
                cp -a "$f" "$cand" && log "  restaure : $cand"
            fi
        fi
    done
fi

step "2. restauration des permissions"
if [ -f "$BACKUP_DIR/modes.tsv" ]; then
    while IFS="$(printf '\t')" read -r orig mfile; do
        [ -n "$orig" ] || continue
        [ -f "$mfile" ] || continue
        read -r m o g < "$mfile"
        if [ "$DRY_RUN" = "1" ]; then
            log "  [DRY-RUN] $orig -> $m $o:$g"
        else
            chmod "$m" "$orig" 2>/dev/null || true
            chown "$o:$g" "$orig" 2>/dev/null || true
            log "  mode restaure : $orig ($m $o:$g)"
        fi
        MODES=$((MODES+1))
    done < "$BACKUP_DIR/modes.tsv"
else
    log "  modes.tsv absent"
fi

step "3. suppression des fichiers crees par le hardening"
if [ -f "$BACKUP_DIR/created.list" ]; then
    while read -r f; do
        [ -n "$f" ] || continue
        [ -e "$f" ] || continue
        if [ "$DRY_RUN" = "1" ]; then
            log "  [DRY-RUN] supprimerait $f"
        else
            rm -f "$f" && log "  supprime : $f"
        fi
        REMOVED=$((REMOVED+1))
    done < "$BACKUP_DIR/created.list"
fi

step "4. nettoyage des artefacts de durcissement"
for f in /etc/ssh/sshd_config.d/00-pbs-pdm-hardening.conf \
         /etc/modprobe.d/99-pbs-pdm-hardening.conf \
         /etc/sysctl.d/99-pbs-pdm-hardening.conf \
         /etc/systemd/journald.conf.d/99-pbs-pdm-hardening.conf \
         /etc/audit/rules.d/90-pbs-pdm.rules \
         /etc/fail2ban/jail.d/proxmox-backup.conf \
         /etc/fail2ban/jail.d/proxmox-datacenter.conf \
         /etc/fail2ban/filter.d/proxmox-backup.conf \
         /etc/fail2ban/filter.d/proxmox-datacenter.conf \
         /etc/rsyslog.d/99-pbs-pdm-remote.conf \
         /etc/profile.d/99-pbs-pdm-hardening.sh \
         /etc/security/limits.d/99-pbs-pdm-hardening.conf \
         /etc/nftables.d/99-pbs-pdm-hardening.nft \
         /etc/systemd/system/chrony.service.d/10-notify-workaround.conf; do
    if [ -e "$f" ]; then
        if [ "$DRY_RUN" = "1" ]; then
            log "  [DRY-RUN] supprimerait $f"
        else
            rm -f "$f" && log "  supprime : $f"
        fi
        REMOVED=$((REMOVED+1))
    fi
done
if command -v nft >/dev/null 2>&1; then
    run "nft delete table inet pbs_pdm_hardening"
fi

step "5. paquets ajoutes par le durcissement"
if [ "$KEEP_PACKAGES" = "1" ]; then
    log "  --keep-packages : aucun paquet desinstalle"
elif [ -f "$BACKUP_DIR/packages.before" ]; then
    ALLOW="sudo chrony libpam-pwquality libpam-modules auditd audispd-plugins fail2ban apparmor-utils unattended-upgrades rkhunter aide aide-common debsums cracklib-runtime libpwquality-common libpwquality1"
    for p in $ALLOW; do
        dpkg-query -W -f='${Status}' "$p" 2>/dev/null | grep -q 'install ok installed' || continue
        if grep -qx "$p" "$BACKUP_DIR/packages.before"; then
            PKGS_KEPT="$PKGS_KEPT $p"
            continue
        fi
        PKGS_REMOVED="$PKGS_REMOVED $p"
        if [ "$DRY_RUN" = "1" ]; then
            log "  [DRY-RUN] desinstallerait $p"
        else
            log "  desinstallation : $p"
            apt-get -o DPkg::Lock::Timeout=300 purge -y "$p" >>"$LOG" 2>&1 || true
        fi
    done
    log "  paquets retires :${PKGS_REMOVED:- aucun}"
    log "  paquets conserves (pre-existants) :${PKGS_KEPT:- aucun}"
else
    log "  packages.before absent : desinstallation ignoree (securite)"
fi

step "6. reactivation des services desactives"
if [ -f "$BACKUP_DIR/disabled.list" ]; then
    while read -r svc; do
        [ -n "$svc" ] || continue
        run "systemctl enable --now $svc"
    done < "$BACKUP_DIR/disabled.list"
fi

step "7. rechargement des services et du noyau"
# Le fichier /etc/fstab a ete restaure : il faut aussi revenir aux options
# de montage d'origine, sinon /tmp, /var/tmp et /dev/shm restent durcis en
# memoire (les controles OS.MOUNT.* resteraient PASS apres de-hardening).
for mp in /tmp /var/tmp /dev/shm; do
    if [ "$DRY_RUN" = "1" ]; then
        log "  [DRY-RUN] remonterait $mp selon /etc/fstab"
    else
        mount -o remount "$mp" >/dev/null 2>&1 || true
        log "  remonte : $mp"
    fi
done
for svc in $SERVICES; do
    if systemctl list-unit-files "$svc.service" >/dev/null 2>&1; then
        run "systemctl restart $svc"
    fi
done
run "sysctl --system"
if command -v augenrules >/dev/null 2>&1; then
    run "augenrules --load"
fi
# Le contournement chrony (Type=simple) a ete supprime : on recharge systemd
# et on laisse le gestionnaire de paquet restaurer l'unite d'origine.
if [ -d /etc/systemd/system/chrony.service.d ] && \
   [ -z "$(ls -A /etc/systemd/system/chrony.service.d 2>/dev/null)" ]; then
    run "systemctl daemon-reload"
    run "systemctl reset-failed chrony.service systemd-timesyncd.service"
fi

# ------------------------------------------------------------------- rapport
step "8. rapport"
{
    echo "# De-hardening $PLABEL"
    echo
    echo "- **Hote** : $(hostname)"
    echo "- **Date** : $(date -Is)"
    echo "- **Mode** : $([ "$DRY_RUN" = "1" ] && echo simulation || echo application)"
    echo "- **Sauvegarde** : \`$BACKUP_DIR\`"
    echo
    echo "## Synthese"
    echo
    echo "| Element | Nombre |"
    echo "|---|---|"
    echo "| Fichiers restaures | $RESTORED |"
    echo "| Permissions restaurees | $MODES |"
    echo "| Fichiers supprimes | $REMOVED |"
    echo "| Paquets retires |$(echo "$PKGS_REMOVED" | wc -w) |"
    echo
    if [ -n "$PKGS_REMOVED" ]; then
        echo "Paquets retires : \`$PKGS_REMOVED\`"
        echo
    fi
    if [ -n "$PKGS_KEPT" ]; then
        echo "Paquets conserves (pre-existants) : \`$PKGS_KEPT\`"
        echo
    fi
    echo "## Actions"
    echo
    echo '```'
    grep -vE '^(EXEC|BACKUP)' "$LOG" 2>/dev/null | tail -n 120
    echo '```'
} > "$REPORT" 2>/dev/null || true
log "rapport : $REPORT"

step "Termine"
log "De-hardening $PSHORT termine. Redemarrage recommande."
exit 0
