#!/usr/bin/env bash
# =============================================================================
# apply-pbs-pdm-core.sh
# -----------------------------------------------------------------------------
# Durcissement de Proxmox Backup Server 4 et Proxmox Datacenter Manager 1.
#
# Les deux produits reposent sur Debian 13 (trixie) et partagent le meme socle
# de durcissement OS (CIS Debian 13 + ANSSI BP-028). Ce script est parametre
# par PRODUCT=pbs|pdm ; seuls les blocs "produit" (permissions, auditd,
# fail2ban, services) different.
#
# NIVEAUX
#   LEVEL=1 (defaut) : socle OS CIS L1 + permissions produit + auditd +
#                      fail2ban sur l'interface web + SSH/PAM
#   LEVEL=2          : + umask 027, rkhunter, pare-feu nftables optionnel
#   LEVEL=3          : + AIDE, rsyslog, cron.allow
#   LEVEL=4          : + services inutiles desactives, umask 077 root
#
# Le script est idempotent, sauvegarde chaque fichier touche dans
# /root/hardening-backups/<horodatage>/ et genere un script de rollback.
# DRY_RUN=1 simule sans modifier le systeme.
# =============================================================================

set -u
export DEBIAN_FRONTEND=noninteractive

DRY_RUN="${DRY_RUN:-0}"
LEVEL="${LEVEL:-1}"
PRODUCT="${PRODUCT:-pbs}"
ADMIN_USER="${ADMIN_USER:-proxmoxadmin}"
MGMT_CIDR="${MGMT_CIDR:-10.0.2.0/24}"
#: Liste de CIDR separes par des virgules ou espaces (management + cluster).
MGMT_CIDR="$(printf '%s' "$MGMT_CIDR" | tr ' ,' ',')"
#: Pare-feu nftables opt-in : la politique par defaut est DROP sur l'entree.
#: Activez-le apres avoir verifie que SSH et le port web sont joignables.
ENABLE_NFT_FIREWALL="${ENABLE_NFT_FIREWALL:-0}"

case "$PRODUCT" in
    pbs)
        PRODUCT_LABEL="Proxmox Backup Server"
        PRODUCT_SHORT="PBS"
        CONFIG_DIR=/etc/proxmox-backup
        DATA_DIR=/var/lib/proxmox-backup
        LOG_DIR=/var/log/proxmox-backup
        WEB_PORT=8007
        SERVICE_PROXY=proxmox-backup-proxy
        SERVICE_API=proxmox-backup
        CONFIG_OWNER=backup
        CONFIG_GROUP=backup
        ;;
    pdm)
        PRODUCT_LABEL="Proxmox Datacenter Manager"
        PRODUCT_SHORT="PDM"
        CONFIG_DIR=/etc/proxmox-datacenter-manager
        DATA_DIR=/var/lib/proxmox-datacenter-manager
        LOG_DIR=/var/log/proxmox-datacenter-manager
        WEB_PORT=8443
        SERVICE_PROXY=proxmox-datacenter-api
        SERVICE_API=proxmox-datacenter-privileged-api
        CONFIG_OWNER=root
        CONFIG_GROUP=www-data
        ;;
    *)
        echo "PRODUCT doit valoir 'pbs' ou 'pdm' (recu : $PRODUCT)" >&2
        exit 2
        ;;
esac

TS="$(date +%Y%m%d-%H%M%S)"
BACKUP_DIR="/root/hardening-backups/$TS"
LOG="/var/log/hardening-$TS.log"
NODE_NAME="$(hostname)"

if [ "$DRY_RUN" != "1" ]; then
    mkdir -p "$BACKUP_DIR"
    # Etat des paquets AVANT durcissement : le de-hardening ne retire que les
    # paquets absents de cette liste (jamais un paquet pre-existant).
    dpkg-query -W -f='${Package}\n' 2>/dev/null | sort > "$BACKUP_DIR/packages.before"
    log "SNAPSHOT: $BACKUP_DIR/packages.before ($(wc -l < "$BACKUP_DIR/packages.before") paquets)"
else
    log "DRY-RUN : snapshot packages.before saute"
fi

# Manifeste et correspondances de sauvegarde (relisibles par le de-hardening).
manifest() {
    [ "$DRY_RUN" = "1" ] && return 0
    [ -d "$BACKUP_DIR" ] || mkdir -p "$BACKUP_DIR"
    printf '%s\n' "$1" >> "$BACKUP_DIR/$2.list"
}

# ------------------------------------------------------------------- helpers
APPLIED=""; SKIPPED=""
log()  { printf '[%s] %s\n' "$(date '+%H:%M:%S')" "$*" | tee -a "$LOG"; }
step() { printf '\n=== %s ===\n' "$*" | tee -a "$LOG"; }
ref()  { printf '    (reference : %s)\n' "$*" | tee -a "$LOG"; }
mark() { APPLIED="$APPLIED $1"; }
skip() { SKIPPED="$SKIPPED $1"; }

block() {
    local need="$1" desc="$2"
    if [ "$LEVEL" -lt "$need" ]; then
        printf '\n=== SKIP (niveau %s, LEVEL=%s) : %s ===\n' "$need" "$LEVEL" "$desc" | tee -a "$LOG"
        skip "$desc"
        return 1
    fi
    step "$desc"
    mark "$desc"
    return 0
}

exec_cmd() {
    log "EXEC: $*"
    if [ "$DRY_RUN" = "1" ]; then
        printf '    [DRY-RUN] %s\n' "$*" | tee -a "$LOG"
        return 0
    fi
    eval "$@" >>"$LOG" 2>&1 || { log "ECHEC: $* (voir $LOG)"; return 1; }
    return 0
}

apt_install() {
    exec_cmd "apt-get -o DPkg::Lock::Timeout=300 install -y $*"
}

apt_stop_background() {
    [ "$DRY_RUN" = "1" ] && return 0
    systemctl stop unattended-upgrades.service >/dev/null 2>&1 || true
    systemctl stop apt-daily.service apt-daily-upgrade.service >/dev/null 2>&1 || true
    systemctl stop apt-daily.timer apt-daily-upgrade.timer >/dev/null 2>&1 || true
    return 0
}

backup() {
    local f="$1"
    [ "$DRY_RUN" = "1" ] && return 0
    [ -e "$f" ] || return 0
    local d="$BACKUP_DIR$(dirname "$f")"
    mkdir -p "$d"
    local b="$d/$(basename "$f").$(date +%s%N)"
    cp -a "$f" "$b"
    printf '%s\t%s\n' "$f" "$b" >> "$BACKUP_DIR/backups.tsv"
    log "BACKUP: $f -> $b"
}

backup_mode() {
    local f="$1"
    [ "$DRY_RUN" = "1" ] && return 0
    [ -e "$f" ] || return 0
    local d="$BACKUP_DIR$(dirname "$f")"
    mkdir -p "$d"
    local m="$d/$(basename "$f").mode"
    printf '%s %s %s\n' "$(stat -c %a "$f")" "$(stat -c %U "$f")" "$(stat -c %G "$f")" > "$m"
    printf '%s\t%s\n' "$f" "$m" >> "$BACKUP_DIR/modes.tsv"
    log "BACKUP-MODE: $f -> $m"
}

write_file() {
    local path="$1" mode="$2" content="$3"
    if [ -f "$path" ] && [ "$(cat "$path" 2>/dev/null)" = "$content" ]; then
        log "IDEMPOTENT: $path deja conforme"
        return 0
    fi
    if [ -e "$path" ]; then manifest "$path" modified; else manifest "$path" created; fi
    backup "$path"
    if [ "$DRY_RUN" = "1" ]; then
        printf '    [DRY-RUN] ecriture %s (mode %s)\n' "$path" "$mode" | tee -a "$LOG"
        return 0
    fi
    mkdir -p "$(dirname "$path")"
    printf '%s\n' "$content" > "$path.tmp"
    chmod "$mode" "$path.tmp"
    mv "$path.tmp" "$path"
    log "WRITE: $path (mode $mode)"
}

# set_owner_mode <chemin> <mode> <owner> <group>
set_owner_mode() {
    local f="$1" mode="$2" owner="$3" group="$4"
    [ -e "$f" ] || return 0
    backup_mode "$f"
    exec_cmd "chmod $mode '$f'"
    if getent passwd "$owner" >/dev/null 2>&1; then
        exec_cmd "chown $owner:$group '$f'"
    fi
}

log "==========================================================="
log " apply-pbs-pdm-core.sh - $PRODUCT_LABEL / node $NODE_NAME"
log " LEVEL=$LEVEL  DRY_RUN=$DRY_RUN  MGMT_CIDR=$MGMT_CIDR"
log " BACKUP=$BACKUP_DIR"
log "==========================================================="

# =============================================================================
block 1 "0. Garde-fous (acces SSH)"
# =============================================================================
KEYFILE="/root/.ssh/authorized_keys"
HAVE_KEY=0
if [ -e "$KEYFILE" ] && [ -s "$KEYFILE" ]; then
    NK=$(grep -cE '^(ssh-|ecdsa-|sk-)' "$KEYFILE" 2>/dev/null || echo 0)
    log "cles publiques root detectees : $NK"
    [ "$NK" -gt 0 ] && HAVE_KEY=1
fi
if [ "$HAVE_KEY" = "0" ] && [ "$DRY_RUN" != "1" ]; then
    log "ARRET : aucune cle publique valide. Installez une cle avant de durcir (SSH garde-fou)."
    exit 2
fi

# =============================================================================
block 1 "1. Modules noyau, core dumps, limites (CIS 1.1.1.x, 1.5.x, 3.x)"
# =============================================================================
ref "CIS Debian 13 1.1.1.x, 1.5.11-13, 3.2.x"

if [ "$DRY_RUN" != "1" ]; then
    mkdir -p "$BACKUP_DIR"
    sysctl -a 2>/dev/null | awk 'index($0, " = ") > 0 {
        i = index($0, " = ");
        print substr($0, 1, i - 1) "=" substr($0, i + 3)
    }' > "$BACKUP_DIR/sysctl.before"
    log "SNAPSHOT: $BACKUP_DIR/sysctl.before ($(wc -l < "$BACKUP_DIR/sysctl.before") parametres noyau)"
fi

MOD_BLACKLIST=/etc/modprobe.d/99-pbs-pdm-hardening.conf
write_file "$MOD_BLACKLIST" 0644 "\
# Genere par apply-pbs-pdm-core.sh - CIS Debian 13 1.1.1.x et 3.2.x
# Note : 'fuse' n'est PAS desactive (requis par les sauvegardes PBS/PDM).
install cramfs /bin/false
install freevxfs /bin/false
install hfs /bin/false
install hfsplus /bin/false
install jffs2 /bin/false
install udf /bin/false
install dccp /bin/false
install sctp /bin/false
install rds /bin/false
install tipc /bin/false
install atm /bin/false
install can /bin/false
"
exec_cmd "systemctl restart systemd-modules-load"

SYSCTL=/etc/sysctl.d/99-pbs-pdm-hardening.conf
write_file "$SYSCTL" 0644 "\
# Genere par apply-pbs-pdm-core.sh - CIS Debian 13 1.5.x et 3.x
fs.suid_dumpable = 0
kernel.dmesg_restrict = 1
kernel.kptr_restrict = 2
kernel.core_pattern = |/bin/false
kernel.randomize_va_space = 2
kernel.unprivileged_bpf_disabled = 1
kernel.yama.ptrace_scope = 2
net.core.bpf_jit_harden = 2
fs.protected_symlinks = 1
fs.protected_hardlinks = 1
dev.tty.ldisc_autoload = 0
net.ipv4.conf.all.accept_redirects = 0
net.ipv4.conf.default.accept_redirects = 0
net.ipv4.conf.all.send_redirects = 0
net.ipv4.conf.default.send_redirects = 0
net.ipv4.conf.all.accept_source_route = 0
net.ipv4.conf.default.accept_source_route = 0
net.ipv4.conf.all.log_martians = 1
net.ipv4.conf.all.rp_filter = 1
net.ipv4.conf.default.rp_filter = 1
net.ipv4.icmp_echo_ignore_broadcasts = 1
net.ipv4.icmp_ignore_bogus_error_responses = 1
net.ipv4.tcp_syncookies = 1
net.ipv4.tcp_rfc1337 = 1
net.ipv6.conf.all.accept_redirects = 0
net.ipv6.conf.default.accept_redirects = 0
net.ipv6.conf.all.accept_source_route = 0
net.ipv6.conf.default.accept_source_route = 0
net.ipv6.conf.all.accept_ra = 0
net.ipv6.conf.default.accept_ra = 0
"
exec_cmd "sysctl --system"

write_file /etc/security/limits.d/99-pbs-pdm-hardening.conf 0644 "\
# CIS Debian 13 1.5.11-1.5.13 : pas de core dump
*    hard   core   0
*    soft   core   0
root hard   core   0
"

# =============================================================================
block 1 "2. Systeme de fichiers : /tmp, /var/tmp, /dev/shm (CIS 1.1.2.x)"
# =============================================================================
ref "CIS Debian 13 1.1.2.1-1.1.2.4"
backup /etc/fstab
if [ "$DRY_RUN" != "1" ]; then
    python3 - <<'PY' 2>&1 | tee -a "$LOG"
path = "/etc/fstab"
lines = open(path).read().splitlines()
targets = {"/tmp": "nosuid,nodev", "/var/tmp": "nosuid,nodev,noexec", "/dev/shm": "nosuid,nodev,noexec"}
out = []
for l in lines:
    s = l.strip()
    if not s or s.startswith("#"):
        out.append(l); continue
    parts = l.split()
    tgt = parts[1] if len(parts) > 1 else ""
    if tgt in targets:
        opts = parts[3] if len(parts) > 3 else "defaults"
        have = [o for o in opts.split(",") if o]
        for o in targets[tgt].split(","):
            if o not in have:
                have.append(o)
        out.append(" ".join(parts[:3] + [",".join(have)] + parts[4:]))
    else:
        out.append(l)
open(path, "w").write("\n".join(out) + "\n")
print("fstab mis a jour")
PY
    for mp in /tmp /var/tmp /dev/shm; do
        if ! grep -qE "^[^#]*[[:space:]]$mp[[:space:]]" /etc/fstab 2>/dev/null; then
            printf 'tmpfs %s tmpfs rw,nosuid,nodev,noexec,size=524288k,mode=1777 0 0\n' "$mp" >> /etc/fstab
            echo "  [ok] $mp declare dans /etc/fstab"
        fi
    done
    for mp in /tmp /var/tmp /dev/shm; do
        mount -o remount,rw,nosuid,nodev,noexec "$mp" 2>/dev/null || true
    done
fi

# =============================================================================
block 1 "3. Permissions cron et at (CIS 2.4.1.x)"
# =============================================================================
ref "CIS Debian 13 2.4.1.x"
backup /etc/crontab
exec_cmd "chmod 0600 /etc/crontab"
for d in /etc/cron.d /etc/cron.daily /etc/cron.hourly /etc/cron.weekly /etc/cron.monthly; do
    backup_mode "$d"
    [ -d "$d" ] && exec_cmd "chmod 0700 $d"
    [ -d "$d" ] && exec_cmd "find $d -type f -exec chmod 0600 {} +"
done

# =============================================================================
block 1 "4. Journald persistant et compresse (CIS 4.2.1.x)"
# =============================================================================
ref "CIS Debian 13 4.2.1.x"
JD=/etc/systemd/journald.conf.d/99-pbs-pdm-hardening.conf
write_file "$JD" 0644 "\
# CIS Debian 13 4.2.1.x : journald
[Journal]
Storage=persistent
Compress=yes
SystemMaxUse=512M
SystemKeepFree=1G
MaxRetentionSec=1month
ForwardToSyslog=yes
"
exec_cmd "systemctl restart systemd-journald"

# =============================================================================
block 1 "5. SSH : permissions, authentification, chiffrement (CIS 5.1.x)"
# =============================================================================
ref "CIS Debian 13 5.1.x + ANSSI BP-028"
SSHD_DROP=/etc/ssh/sshd_config.d/00-pbs-pdm-hardening.conf
ALLOW_USERS="root"
if getent passwd "$ADMIN_USER" >/dev/null 2>&1; then
    ALLOW_USERS="root $ADMIN_USER"
fi
# Sans MGMT_CIDR fiable, on ne coupe pas completement root : on exige une cle.
if [ -n "$MGMT_CIDR" ]; then
    ROOT_POLICY="PermitRootLogin no"
    MATCH_BLOCK="Match Address $MGMT_CIDR
    PermitRootLogin yes"
else
    ROOT_POLICY="PermitRootLogin prohibit-password"
    MATCH_BLOCK="# MGMT_CIDR vide : root conserve un acces par cle uniquement"
fi
SSH_CONF="\
# Genere par apply-pbs-pdm-core.sh - CIS Debian 13 5.1.x
$ROOT_POLICY
PubkeyAuthentication yes
PasswordAuthentication no
PermitEmptyPasswords no
X11Forwarding no
AllowAgentForwarding no
PermitTunnel no
MaxAuthTries 4
LoginGraceTime 30
ClientAliveInterval 300
ClientAliveCountMax 2
MaxSessions 5
MaxStartups 10:30:60
LogLevel VERBOSE
GSSAPIAuthentication no
PermitUserEnvironment no
IgnoreRhosts yes
HostbasedAuthentication no
Banner /etc/issue.net
AllowUsers $ALLOW_USERS
Ciphers chacha20-poly1305@openssh.com,aes256-gcm@openssh.com,aes128-gcm@openssh.com,aes256-ctr,aes192-ctr,aes128-ctr
MACs hmac-sha2-512-etm@openssh.com,hmac-sha2-256-etm@openssh.com,hmac-sha2-512,hmac-sha2-256
KexAlgorithms curve25519-sha256,curve25519-sha256@libssh.org,diffie-hellman-group16-sha512,diffie-hellman-group18-sha512,diffie-hellman-group-exchange-sha256
HostKeyAlgorithms ssh-ed25519,rsa-sha2-512,rsa-sha2-256
PubkeyAcceptedAlgorithms ssh-ed25519,rsa-sha2-512,rsa-sha2-256
$MATCH_BLOCK
"
write_file "$SSHD_DROP" 0600 "$SSH_CONF"
if [ "$DRY_RUN" != "1" ]; then
    if [ -e /etc/issue.net ]; then
        manifest /etc/issue.net modified
        backup /etc/issue.net
    else
        manifest /etc/issue.net created
    fi
    printf 'Acces reserve. Toute activite non autorisee est enregistree.\n' > /etc/issue.net
    chmod 0644 /etc/issue.net
fi
backup /etc/ssh/sshd_config
exec_cmd "chmod 0600 /etc/ssh/sshd_config"
backup_mode /etc/ssh/sshd_config.d
[ -d /etc/ssh/sshd_config.d ] && exec_cmd "chmod 0700 /etc/ssh/sshd_config.d"
exec_cmd "chmod 0600 /etc/ssh/ssh_host_*_key"
exec_cmd "chmod 0644 /etc/ssh/ssh_host_*_key.pub"
backup_mode /root/.ssh
exec_cmd "chmod 0700 /root/.ssh"
exec_cmd "chmod 0600 /root/.ssh/authorized_keys"

if [ "$DRY_RUN" != "1" ]; then
    if ! sshd -t 2>/dev/null; then
        log "ERREUR : sshd -t invalide. Suppression de $SSHD_DROP"
        rm -f "$SSHD_DROP"
        exit 3
    fi
else
    log "DRY-RUN : sshd -t saute"
fi
exec_cmd "systemctl restart ssh"

# =============================================================================
block 1 "6. PAM : faillock + pwquality + login.defs (CIS 5.3/5.4)"
# =============================================================================
ref "CIS Debian 13 5.3.3.1.x / 5.4.1.x / 5.4.2.x"
apt_stop_background

if [ "$DRY_RUN" != "1" ]; then
    find /var/lib/apt/lists -type f -size 0 -name '*_Packages*' -delete 2>/dev/null || true
    rm -f /var/lib/apt/lists/*Partial* 2>/dev/null || true
    for f in /etc/apt/sources.list.d/pve-enterprise.sources \
             /etc/apt/sources.list.d/ceph.sources \
             /etc/apt/sources.list.d/pbs-enterprise.sources \
             /etc/apt/sources.list.d/pdm-enterprise.sources; do
        if [ -f "$f" ]; then
            mv "$f" "$f.disabled"
            echo "  [ok] depot enterprise desactive : $(basename "$f")"
        fi
    done
    if ! timeout 120 apt-get update -y >/dev/null 2>&1; then
        echo "  [warn] apt-get update a echoue : certaines installations de paquets echoueront"
    fi
fi

apt_install sudo chrony libpam-modules libpam-pwquality
if [ "$DRY_RUN" != "1" ] && command -v chronyd >/dev/null 2>&1; then
    if ! exec_cmd "systemctl enable --now chrony" && ! exec_cmd "systemctl enable --now chronyd"; then
        # Certaines versions de chrony (4.8 bpo13) echouent avec
        # 'Could not send notification to $NOTIFY_SOCKET' sous Type=notify.
        # On tente alors un simple correctif, puis un client NTP de repli.
        log "chrony ne demarre pas : tentative de contournement Type=simple"
        write_file /etc/systemd/system/chrony.service.d/10-notify-workaround.conf 0644 "\
[Service]
Type=simple
"
        exec_cmd "systemctl daemon-reload"
        exec_cmd "systemctl reset-failed chrony.service"
        if ! exec_cmd "systemctl restart chrony"; then
            log "chrony toujours en echec : repli sur systemd-timesyncd"
            exec_cmd "systemctl disable --now chrony || true"
            exec_cmd "systemctl enable --now systemd-timesyncd"
        fi
    fi
fi

write_file /etc/security/faillock.conf 0644 "\
# CIS Debian 13 5.3.3.1 - pam_faillock
deny = 5
unlock_time = 900
fail_interval = 900
dir = /var/log/faillock
"
write_file /etc/security/pwquality.conf 0644 "\
# CIS Debian 13 5.4.1 - qualite des mots de passe
minlen = 14
minclass = 4
maxrepeat = 3
dcredit = -1
ucredit = -1
lcredit = -1
ocredit = -1
dictcheck = 1
usercheck = 1
enforcing = 1
retry = 3
"

if [ "$DRY_RUN" != "1" ]; then
    backup /etc/login.defs
    python3 - <<'PYPAM'
import re
path = "/etc/login.defs"
with open(path) as fh:
    lines = fh.read().splitlines()

def set_param(lines, key, value):
    pattern = re.compile(r"^\s*" + re.escape(key) + r"\s")
    out = []
    done = False
    for l in lines:
        if pattern.match(l) and not l.strip().startswith('#'):
            out.append("{}\t{}".format(key, value))
            done = True
        else:
            out.append(l)
    if not done:
        out = [l for l in out if not re.match(r"^\s*#\s*" + re.escape(key) + r"\s", l)]
        out.append("{}\t{}".format(key, value))
    return out

lines = set_param(lines, "PASS_MAX_DAYS", "90")
lines = set_param(lines, "PASS_MIN_DAYS", "1")
lines = set_param(lines, "PASS_WARN_AGE", "7")
lines = set_param(lines, "UMASK", "027")
with open(path, "w") as fh:
    fh.write("\n".join(lines) + "\n")
print("login.defs : PASS_MAX_DAYS=90 PASS_MIN_DAYS=1 PASS_WARN_AGE=7 UMASK=027")
PYPAM
fi

if [ "$DRY_RUN" != "1" ]; then
    for pf in /etc/pam.d/common-auth /etc/pam.d/sshd /etc/pam.d/login \
              /etc/pam.d/common-password /etc/pam.d/passwd; do
        backup "$pf"
    done
    python3 - <<'PYPAM'
FL = "deny=5 unlock_time=900 even_deny_root root_unlock_time=900"
PW = "retry=3 minlen=14 minclass=4"

def patch(path, anchor, params, module, prefix):
    try:
        with open(path) as fh:
            src = fh.read().splitlines()
    except OSError:
        return False
    out = []
    done = False
    for l in src:
        stripped = l.strip()
        if module in stripped and not stripped.startswith('#'):
            head = l.split(module)[0]
            out.append(head + module + " " + params)
            done = True
            continue
        if (not done and not stripped.startswith('#') and stripped
                and anchor in stripped and stripped.startswith(prefix)):
            out.append("%s\trequisite\t%s %s" % (prefix, module, params))
            done = True
        out.append(l)
    if done:
        with open(path, "w") as fh:
            fh.write("\n".join(out) + "\n")
    return done

ok = False
for f in ("/etc/pam.d/common-auth", "/etc/pam.d/sshd", "/etc/pam.d/login"):
    ok = patch(f, "auth", FL, "pam_faillock.so", "auth") or ok
for f in ("/etc/pam.d/common-password", "/etc/pam.d/passwd"):
    ok = patch(f, "password", PW, "pam_pwquality.so", "password") or ok
print("PAM : pam_faillock / pam_pwquality patches" if ok else "PAM : aucun ancrage trouve")
PYPAM
fi

# =============================================================================
block 1 "7. auditd : journaux et surveillance de la configuration produit"
# =============================================================================
ref "CIS Debian 13 4.1.x / ANSSI - journalisation"
apt_install auditd audispd-plugins
AUDIT_RULES=/etc/audit/rules.d/90-pbs-pdm.rules
write_file "$AUDIT_RULES" 0640 "\
## Genere par apply-pbs-pdm-core.sh - surveillance $PRODUCT_LABEL
-w /etc/ssh/sshd_config -p wa -k sshd_config
-w /etc/pam.d -p wa -k pam_config
-w /etc/sudoers -p wa -k sudoers
-w /etc/passwd -p wa -k identity
-w /etc/shadow -p wa -k identity
-w $CONFIG_DIR -p wa -k ${PRODUCT}_config
-w $DATA_DIR -p wa -k ${PRODUCT}_data
"
if [ "$DRY_RUN" != "1" ]; then
    if command -v augenrules >/dev/null 2>&1; then
        augenrules --load >/dev/null 2>&1 || true
    fi
    systemctl enable --now auditd >/dev/null 2>&1 || true
    systemctl restart auditd >/dev/null 2>&1 || true
fi

# =============================================================================
block 1 "8. fail2ban : protection de l'interface web $PRODUCT_SHORT"
# =============================================================================
ref "ANSSI - limitation des tentatives d'authentification"
apt_install fail2ban
if [ "$PRODUCT" = "pbs" ]; then
    F2B_FILTER=proxmox-backup
    F2B_JAIL=proxmox-backup
    F2B_LOG=/var/log/proxmox-backup/api/auth.log
else
    F2B_FILTER=proxmox-datacenter
    F2B_JAIL=proxmox-datacenter
    F2B_LOG=/var/log/proxmox-datacenter-manager/api/auth.log
fi
write_file "/etc/fail2ban/filter.d/$F2B_FILTER.conf" 0644 "\
[Definition]
# Format commun PBS 4 / PDM 1 :
# 2026-11-28T14:00:10+01:00: authentication failure; rhost=[::ffff:1.2.3.4]:1234 user=root@pam msg=...
failregex = ^.*authentication failure; rhost=\[?(?:<HOST>)\]?:\d+ user=.*$
ignoreregex =
"
write_file "/etc/fail2ban/jail.d/$F2B_JAIL.conf" 0644 "\
[$F2B_JAIL]
enabled = true
port = $WEB_PORT,443
filter = $F2B_FILTER
logpath = $F2B_LOG
maxretry = 5
findtime = 600
bantime = 3600
backend = auto
"
if [ "$DRY_RUN" != "1" ]; then
    if fail2ban-client -t >/dev/null 2>&1; then
        systemctl enable --now fail2ban >/dev/null 2>&1 || true
        systemctl restart fail2ban >/dev/null 2>&1 || true
    else
        log "AVERTISSEMENT : configuration fail2ban invalide (fail2ban-client -t)"
    fi
fi

# =============================================================================
block 1 "9. Mises a jour automatiques et detection rootkit"
# =============================================================================
ref "CIS Debian 13 1.9.x / ANSSI"
apt_install unattended-upgrades rkhunter
write_file /etc/apt/apt.conf.d/20auto-upgrades 0644 "\
APT::Periodic::Update-Package-Lists \"1\";
APT::Periodic::Unattended-Upgrade \"1\";
APT::Periodic::AutocleanInterval \"7\";
"
if [ "$DRY_RUN" != "1" ]; then
    systemctl enable --now unattended-upgrades >/dev/null 2>&1 || true
    if command -v rkhunter >/dev/null 2>&1; then
        rkhunter --propupd >/dev/null 2>&1 || true
    fi
fi

# =============================================================================
block 1 "10. Permissions de la configuration $PRODUCT_SHORT"
# =============================================================================
ref "$PRODUCT_LABEL - separation des privileges"
if [ ! -d "$CONFIG_DIR" ]; then
    log "ERREUR : $CONFIG_DIR absent : $PRODUCT_LABEL n'est pas installe ?"
    exit 4
fi

if [ "$PRODUCT" = "pbs" ]; then
    set_owner_mode "$CONFIG_DIR" 0700 backup backup
    set_owner_mode "$CONFIG_DIR/acme" 0700 root root
    set_owner_mode "$CONFIG_DIR/authkey.key" 0600 root root
    for f in authkey.pub csrf.key domains.cfg proxy.key proxy.pem user.cfg; do
        set_owner_mode "$CONFIG_DIR/$f" 0640 root backup
    done
    set_owner_mode "$CONFIG_DIR/token.shadow" 0600 root root
    set_owner_mode "$DATA_DIR" 0755 backup backup
    set_owner_mode "$LOG_DIR" 0755 root root
    set_owner_mode "$LOG_DIR/api" 0700 backup backup
    set_owner_mode "$LOG_DIR/tasks" 0755 backup backup
else
    set_owner_mode "$CONFIG_DIR" 1770 root www-data
    set_owner_mode "$CONFIG_DIR/access" 0750 root www-data
    set_owner_mode "$CONFIG_DIR/auth" 0750 root www-data
    set_owner_mode "$CONFIG_DIR/acme" 0700 root root
    set_owner_mode "$CONFIG_DIR/auth/authkey.key" 0600 root root
    for f in auth/api.key auth/api.pem auth/authkey.pub auth/csrf.key; do
        set_owner_mode "$CONFIG_DIR/$f" 0640 root www-data
    done
    set_owner_mode "$CONFIG_DIR/access/domains.cfg" 0640 root www-data
    set_owner_mode "$CONFIG_DIR/access/acl.cfg" 0640 root www-data
    set_owner_mode "$CONFIG_DIR/access/shadow.json" 0600 root www-data
    set_owner_mode "$CONFIG_DIR/remotes.cfg" 0600 root www-data
    set_owner_mode "$DATA_DIR" 0755 www-data www-data
    set_owner_mode "$LOG_DIR" 0755 root www-data
    set_owner_mode "$LOG_DIR/api" 0700 www-data www-data
    set_owner_mode "$LOG_DIR/tasks" 0755 www-data www-data
fi

# Verification des certificats TLS (lecture seule : on ne remplace rien).
for c in "$CONFIG_DIR/proxy.pem" "$CONFIG_DIR/auth/api.pem"; do
    [ -f "$c" ] || continue
    if openssl x509 -in "$c" -noout -checkend 2592000 >/dev/null 2>&1; then
        log "CERT: $c valide > 30 jours"
    else
        log "CERT: $c absent, auto-signe ou a renouveler (interface web HTTPS)"
    fi
done

# =============================================================================
if [ "$LEVEL" -ge 2 ]; then
# =============================================================================

block 2 "11. umask 027 et durcissement complementaire (CIS 5.4.4)"
write_file /etc/profile.d/99-pbs-pdm-hardening.sh 0644 "\
umask 027
"

block 2 "12. Pare-feu nftables optionnel (ENABLE_NFT_FIREWALL=1)"
if [ "$ENABLE_NFT_FIREWALL" = "1" ] && command -v nft >/dev/null 2>&1; then
    NFT_FILE=/etc/nftables.d/99-pbs-pdm-hardening.nft
    write_file "$NFT_FILE" 0640 "\
#!/usr/sbin/nft -f
# Genere par apply-pbs-pdm-core.sh - politique DROP sur l'entree.
# SSH (22), interface web ($WEB_PORT), loopback, etabli et DHCP sont autorises.
table inet pbs_pdm_hardening {
    chain input {
        type filter hook input priority 0; policy drop;
        iif lo accept
        ct state established,related accept
        ct state invalid drop
        ip protocol icmp accept
        ip6 nexthdr icmpv6 accept
        udp sport 67 udp dport 68 accept
        tcp dport 22 accept
        tcp dport $WEB_PORT accept
    }
}
"
    if [ "$DRY_RUN" != "1" ]; then
        mkdir -p /etc/nftables.d
        if [ -f /etc/nftables.conf ] && ! grep -q 'nftables.d' /etc/nftables.conf 2>/dev/null; then
            backup /etc/nftables.conf
            printf '\ninclude "/etc/nftables.d/*.nft"\n' >> /etc/nftables.conf
        fi
        nft -f "$NFT_FILE" 2>/dev/null || log "AVERTISSEMENT : chargement nftables impossible"
        systemctl enable nftables >/dev/null 2>&1 || true
    fi
else
    log "pare-feu nftables non active (ENABLE_NFT_FIREWALL=$ENABLE_NFT_FIREWALL)"
fi

fi  # fin LEVEL >= 2

# =============================================================================
if [ "$LEVEL" -ge 3 ]; then
# =============================================================================

block 3 "13. AIDE - verification d'integrite des fichiers"
apt_install aide aide-common
if [ "$DRY_RUN" != "1" ] && command -v aideinit >/dev/null 2>&1; then
    write_file /etc/aide/aide.conf 0644 "\
database_in = file:/var/lib/aide/aide.db
database_out = file:/var/lib/aide/aide.db.new
"
    rm -f /var/lib/aide/aide.db /var/lib/aide/aide.db.new
    yes | timeout 300 aideinit >/dev/null 2>&1 || true
    yes | timeout 300 aide --init >/dev/null 2>&1 || true
    [ -f /var/lib/aide/aide.db.new ] && mv /var/lib/aide/aide.db.new /var/lib/aide/aide.db
fi

block 3 "14. rsyslog - centralisation des journaux"
write_file /etc/rsyslog.d/99-pbs-pdm-remote.conf 0644 "\
# ANSSI : transfert vers un serveur de journaux central (a adapter)
# *.* action(type=\"omfwd\" target=\"loghost\" port=\"514\" protocol=\"tcp\")
# & stop
"
exec_cmd "systemctl restart rsyslog"

block 3 "15. cron restreint via cron.allow"
if [ "$DRY_RUN" != "1" ]; then
    if [ -e /etc/cron.allow ]; then
        manifest /etc/cron.allow modified
        backup /etc/cron.allow
    else
        manifest /etc/cron.allow created
    fi
    echo root > /etc/cron.allow
    chmod 0600 /etc/cron.allow
fi

fi  # fin LEVEL >= 3

# =============================================================================
if [ "$LEVEL" -ge 4 ]; then
# =============================================================================

block 4 "16. Services non essentiels desactives"
for svc in avahi-daemon cups bluetooth; do
    if systemctl is-active "$svc" >/dev/null 2>&1; then
        manifest "$svc" disabled
        exec_cmd "systemctl disable --now $svc"
    fi
done

block 4 "17. umask 077 pour root"
if [ "$DRY_RUN" != "1" ]; then
    grep -q 'umask 077' /root/.bashrc 2>/dev/null || echo 'umask 077' >> /root/.bashrc
fi

fi  # fin LEVEL >= 4

# =============================================================================
block 1 "Verification finale"
# =============================================================================
exec_cmd "sshd -t"
exec_cmd "systemctl --failed --no-pager" || true
exec_cmd "systemctl is-active ssh $SERVICE_PROXY $SERVICE_API fail2ban auditd" || true

missing_pkgs=""
for p in sudo chrony libpam-pwquality libpam-modules auditd audispd-plugins \
         fail2ban unattended-upgrades rkhunter; do
    if ! dpkg-query -W -f='${Status}' "$p" 2>/dev/null | grep -q "^install ok installed$"; then
        missing_pkgs="$missing_pkgs $p"
    fi
done
if [ "$LEVEL" -ge 3 ]; then
    for p in aide aide-common; do
        if ! dpkg-query -W -f='${Status}' "$p" 2>/dev/null | grep -q "^install ok installed$"; then
            missing_pkgs="$missing_pkgs $p"
        fi
    done
fi
if [ "$DRY_RUN" = "1" ]; then
    log "DRY-RUN : paquets qui seraient installes/manquants :${missing_pkgs:- aucun}"
elif [ -n "$missing_pkgs" ]; then
    log "ECHEC : paquet(s) requis non installes :$missing_pkgs"
    log "         verifier le depot apt et la resolution DNS (voir /etc/resolv.conf)"
    exit 1
fi

# ------------------------------------------------------------------- rollback
if [ "$DRY_RUN" != "1" ]; then
    manifest /root/rollback-hardening.sh created
    cat > /root/rollback-hardening.sh <<'EOF'
#!/usr/bin/env bash
set -u
BACKUP_DIR="$1"
echo "Restauration depuis $BACKUP_DIR"
if [ -f "$BACKUP_DIR/backups.tsv" ]; then
    while IFS="$(printf '\t')" read -r orig bak; do
        [ -e "$bak" ] || continue
        cp -a "$bak" "$orig" && echo "restaure : $orig"
    done < "$BACKUP_DIR/backups.tsv"
fi
if [ -f "$BACKUP_DIR/modes.tsv" ]; then
    while IFS="$(printf '\t')" read -r orig mfile; do
        [ -f "$mfile" ] || continue
        read -r m o g < "$mfile"
        chmod "$m" "$orig" 2>/dev/null || true
        chown "$o:$g" "$orig" 2>/dev/null || true
        echo "mode restaure : $orig ($m $o:$g)"
    done < "$BACKUP_DIR/modes.tsv"
fi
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
    rm -f "$f"
done
nft delete table inet pbs_pdm_hardening 2>/dev/null || true
systemctl restart ssh systemd-journald auditd fail2ban rsyslog 2>/dev/null || true
sysctl --system 2>/dev/null || true
echo "Rollback termine. Redemarrage recommande."
EOF
    chmod 0700 /root/rollback-hardening.sh
fi

step "Termine"
log "APPLIQUES :$APPLIED"
log "IGNORES   :$SKIPPED"
log "Sauvegardes : $BACKUP_DIR"
