#!/usr/bin/env bash
# =============================================================================
# upgrade-pve9.sh - Montee mineure PVE 9.x -> 9.y (ex. 9.2 -> 9.3)
#
# A executer SUR le noeud, apres de-hardening : le noeud doit etre revenu a son
# etat d'origine pour que la montee ne soit pas bloquee par le durcissement
# (SSH restreint, depots desactives, PAM strict, modules noyau filtres).
#
# Procedure :
#   1. controles (root, PVE 9.x, Debian trixie, aucun fichier de durcissement)
#   2. sauvegarde de l'etat (/etc/pve, apt, reseau, fstab, grub, dpkg --get-selections)
#   3. depots enterprise desactives, depot pve-no-subscription (trixie) pose
#   4. apt-get update + verification que la version cible est bien disponible
#   5. simulation apt-get -s dist-upgrade, puis dist-upgrade reel
#   6. verification (pveversion, paquets, noyau, dpkg --audit)
#
# Le redemarrage n'est PAS automatique : l'operateur arrete puis redemarre la VM.
#
# Usage : ./upgrade-pve9.sh [--target 9.3] [--dry-run] [--keep-repos]
# =============================================================================
set -u

export DEBIAN_FRONTEND=noninteractive
export LC_ALL=C

TARGET="9.3"
DRY_RUN=0
KEEP_REPOS=0
while [ $# -gt 0 ]; do
    case "$1" in
        --target) TARGET="${2:-}"; shift 2 ;;
        --dry-run|-n) DRY_RUN=1; shift ;;
        --keep-repos) KEEP_REPOS=1; shift ;;
        -h|--help) sed -n '2,24p' "$0"; exit 0 ;;
        *) echo "argument inconnu : $1" >&2; exit 2 ;;
    esac
done

TS="$(date +%Y%m%d_%H%M%S)"
BACKUP="/root/pre-upgrade9-${TS}.tar.gz"
NOSUB_LIST="/etc/apt/sources.list.d/pve9-no-subscription.list"
MAJOR_MINOR="$(printf '%s' "$TARGET" | cut -d. -f1-2)"

step() { printf '\n=== %s ===\n' "$*"; }
info() { printf '  %s\n' "$*"; }
fail() { echo "  ERREUR : $*" >&2; exit 1; }

run() {
    if [ "$DRY_RUN" -eq 1 ]; then
        printf '  [dry-run] %s\n' "$*"
        return 0
    fi
    "$@"
}

# --------------------------------------------------- repair GRUB install device
# Sur une VM VirtualBox restauree depuis un snapshot, l'ID disque enregistre par
# debconf (grub-pc/install_devices) peut ne plus exister. Le postinst de grub-pc
# echoue alors avec "does not exist, so cannot grub-install to it" et laisse le
# paquet a moitie configure (dpkg --audit). On replace l'ID perdu par le disque
# courant avant le dist-upgrade.
repair_grub_devices() {
    command -v debconf-show >/dev/null 2>&1 || return 0
    dpkg-query -W -f='${Status}' grub-pc 2>/dev/null | grep -q '^install ok installed$' || return 0

    CURRENT="$(debconf-show grub-pc 2>/dev/null | sed -n 's/^\* grub-pc\/install_devices: //p')"
    VALID=""
    LOST=0
    for dev in $CURRENT; do
        if [ -e "$dev" ]; then
            VALID="$VALID $dev"
        else
            info "ID GRUB perdu : $dev"
            LOST=1
        fi
    done
    [ "$LOST" -eq 1 ] || return 0

    ROOTDEV="$(findmnt -n -o SOURCE / 2>/dev/null | sed 's/\[.*//')"
    PKNAME="$(lsblk -n -o PKNAME "$ROOTDEV" 2>/dev/null | head -1)"
    NEWDEV=""
    if [ -n "$PKNAME" ]; then
        for link in /dev/disk/by-id/*; do
            case "$link" in *-part*) continue ;; esac
            [ -e "$link" ] || continue
            if [ "$(readlink -f "$link" 2>/dev/null)" = "/dev/${PKNAME}" ]; then
                NEWDEV="$link"
                break
            fi
        done
    fi

    if [ "$DRY_RUN" -eq 1 ]; then
        info "[dry-run] reparation de grub-pc/install_devices -> ${NEWDEV:-${VALID:-aucun}}"
        return 0
    fi
    if [ -n "$NEWDEV" ]; then
        [ -n "$VALID" ] && VALID="$VALID $NEWDEV" || VALID="$NEWDEV"
    fi
    if [ -n "$VALID" ]; then
        printf 'grub-pc grub-pc/install_devices select %s\n' "$VALID" | debconf-set-selections
        printf 'grub-pc grub-pc/install_devices_failed boolean false\n' | debconf-set-selections
        printf 'grub-pc grub-pc/install_devices_empty boolean false\n' | debconf-set-selections
        info "grub-pc/install_devices repare : $VALID"
    else
        printf 'grub-pc grub-pc/install_devices_empty boolean true\n' | debconf-set-selections
        info "grub-pc/install_devices vide (autodetection)"
    fi
}

# --------------------------------------------------------------- 0. controles
step "0. Controles prealables"
[ "$(id -u)" -eq 0 ] || fail "ce script doit etre lance en root"

PVE_VER="$(pveversion 2>/dev/null | sed -n 's|pve-manager/\([0-9][0-9.]*\)/.*|\1|p')"
info "version PVE : ${PVE_VER:-inconnue}"
case "$PVE_VER" in
    9.*) : ;;
    8.*) fail "PVE 8 detecte : utiliser d'abord upgrade-pve8to9.sh" ;;
    *)   fail "version non reconnue ou pve-manager absent" ;;
esac

DEB_CODENAME="$(. /etc/os-release 2>/dev/null; echo "${VERSION_CODENAME:-inconnu}")"
info "base Debian : ${DEB_CODENAME}"
[ "$DEB_CODENAME" = "trixie" ] || fail "base inattendue (trixie attendu) : arret"

for f in /etc/sysctl.d/97-pve-hardening.conf /etc/sysctl.d/98-anssi.conf \
         /etc/ssh/sshd_config.d/00-pve-hardening.conf /root/rollback-hardening.sh; do
    if [ -e "$f" ]; then
        fail "durcissement encore present ($f) : lancer d'abord le de-hardening"
    fi
done
info "aucun marqueur de durcissement detecte"

df -h / | tail -1 | sed 's/^/    /'

# -------------------------------------------------------------- 1. sauvegarde
step "1. Sauvegarde de l'etat avant montee de version"
if [ "$DRY_RUN" -eq 1 ]; then
    info "[dry-run] tar czf $BACKUP /etc/pve /etc/apt /etc/network/interfaces /etc/fstab /etc/default/grub ..."
else
    tar czf "$BACKUP" \
        /etc/pve /etc/apt /etc/network/interfaces /etc/fstab /etc/default/grub \
        /etc/ssh/sshd_config 2>/dev/null || true
    dpkg --get-selections > "/root/dpkg-selections-${TS}.txt" 2>/dev/null || true
    info "archive : $BACKUP ($(du -h "$BACKUP" 2>/dev/null | cut -f1))"
fi

# ------------------------------------------------------------ 2. depots apt
step "2. Depots : enterprise desactives, pve-no-subscription (trixie)"
for f in /etc/apt/sources.list.d/pve-enterprise.list /etc/apt/sources.list.d/pve-enterprise.sources \
         /etc/apt/sources.list.d/ceph.list /etc/apt/sources.list.d/ceph.sources \
         /etc/apt/sources.list.d/pve-enterprise.list.disabled \
         /etc/apt/sources.list.d/pve-enterprise.sources.disabled \
         /etc/apt/sources.list.d/ceph.list.disabled /etc/apt/sources.list.d/ceph.sources.disabled; do
    [ -e "$f" ] || continue
    case "$f" in
        *.disabled) info "depot enterprise deja desactive : $f" ;;
        *)
            if [ "$KEEP_REPOS" -eq 0 ]; then
                run mv "$f" "${f}.disabled"
                info "depot enterprise desactive : $f"
            else
                info "depot enterprise conserve (--keep-repos) : $f"
            fi
            ;;
    esac
done

if [ "$KEEP_REPOS" -eq 1 ]; then
    info "depot no-subscription non ecrit (--keep-repos)"
elif [ "$DRY_RUN" -eq 1 ]; then
    info "[dry-run] ecriture de $NOSUB_LIST (trixie pve-no-subscription)"
else
    printf 'deb http://download.proxmox.com/debian/pve trixie pve-no-subscription\n' > "$NOSUB_LIST"
    info "$NOSUB_LIST :"
    sed 's/^/    /' "$NOSUB_LIST"
fi

# -------------------------------------------------------- 3. index des paquets
step "3. Mise a jour de l'index des paquets"
if [ "$DRY_RUN" -eq 1 ]; then
    info "[dry-run] apt-get update --allow-releaseinfo-change"
else
    apt-get update --allow-releaseinfo-change 2>&1 | tail -20
    info "code de retour apt-get update : ${PIPESTATUS[0]}"
fi

# ------------------------------------------- 4. verification version cible
step "4. Verification de la disponibilite de PVE ${TARGET}"
CANDIDATE="$(apt-cache policy pve-manager 2>/dev/null | sed -n 's/^  Candidate: //p')"
CANDIDATE_VE="$(apt-cache policy proxmox-ve 2>/dev/null | sed -n 's/^  Candidate: //p')"
info "candidat pve-manager : ${CANDIDATE:-inconnu}"
info "candidat proxmox-ve  : ${CANDIDATE_VE:-inconnu}"
if [ "$DRY_RUN" -eq 0 ]; then
    case "$CANDIDATE" in
        "$MAJOR_MINOR".*) : ;;
        *) fail "pve-manager ${MAJOR_MINOR}.x n'est pas disponible dans les depots (candidat : ${CANDIDATE:-aucun})" ;;
    esac
fi

# ------------------------------------------------------------- 5. simulation
step "5. Simulation du dist-upgrade"
repair_grub_devices
apt-get -s dist-upgrade 2>&1 | tail -30

# ---------------------------------------------------------------- 6. montee
step "6. Montee de version (dist-upgrade)"
if [ "$DRY_RUN" -eq 1 ]; then
    info "[dry-run] simulation seulement, aucune modification appliquee"
else
    apt-get -y \
        -o Dpkg::Options::="--force-confdef" \
        -o Dpkg::Options::="--force-confold" \
        -o DPkg::Lock::Timeout=300 \
        dist-upgrade 2>&1 | tail -60
    RC="${PIPESTATUS[0]}"
    info "code de retour apt : $RC"
    [ "$RC" -eq 0 ] || fail "dist-upgrade a echoue (code $RC)"
fi

# -------------------------------------------------------------- 7. controles
step "7. Etat apres montee de version"
info "version active :"
pveversion 2>/dev/null | sed 's/^/    /'
info "paquets principaux :"
dpkg-query -W -f='    ${Package} ${Version}\n' proxmox-ve pve-manager proxmox-kernel-default 2>/dev/null || true
info "noyaux installes :"
ls /boot/vmlinuz-* 2>/dev/null | sed 's/^/    /'
info "noyau en cours : $(uname -r)"
if command -v dpkg >/dev/null 2>&1; then
    AUDIT="$(dpkg --audit 2>&1)"
    if [ -n "$AUDIT" ]; then
        info "paquets non configures apres dist-upgrade :"
        echo "$AUDIT" | sed 's/^/    /'
        info "tentative de reparation (debconf GRUB + dpkg --configure -a)"
        repair_grub_devices
        DEBIAN_FRONTEND=noninteractive dpkg --configure -a 2>&1 | tail -20
        AUDIT="$(dpkg --audit 2>&1)"
        if [ -n "$AUDIT" ]; then
            echo "$AUDIT" | sed 's/^/    /'
            fail "dpkg signale des paquets non configures"
        fi
    fi
    info "dpkg --audit : aucun paquet non configure"
fi

step "8. Redemarrage"
info "un arret puis un demarrage (a froid) est necessaire pour amorcer le nouveau noyau."
info "  VBoxManage controlvm <vm> acpipowerbutton"
info "  VBoxManage startvm <vm> --type headless"
info "Puis relancer le cycle : deharden n'est plus necessaire, re-durcir directement."

exit 0
