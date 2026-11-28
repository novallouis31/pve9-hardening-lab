#!/usr/bin/env bash
# =============================================================================
# audit-pbs-pdm.sh - Collecteur d'etat de securite (LECTURE SEULE)
#                    pour Proxmox Backup Server 4 et Datacenter Manager 1
# -----------------------------------------------------------------------------
# Produit un instantane reproductible de la posture de securite d'un serveur
# PBS/PDM (Debian 13) afin de comparer l'etat AVANT et APRES hardening.
#
# Contrat de sortie (identique a audit-pve.sh) :
#   ## <SECTION>                 en-tete de section
#   $ <commande>                 commande executee
#     <sortie>                   sortie brute (indentation 2 espaces)
#   @@CHECK <ID> <STATUS> <txt>  controle objectif
#                                 STATUS = PASS | FAIL | NA | INFO
#
# Le script ne modifie RIEN sur le systeme.
# Usage : PRODUCT=pbs|pdm bash audit-pbs-pdm.sh [repertoire_de_sortie]
# =============================================================================

set -u
export LC_ALL=C

OUT_DIR="${1:-/tmp/pbs-pdm-audit}"
if [ -n "$OUT_DIR" ] && [ "$OUT_DIR" != "/" ]; then
    rm -rf "$OUT_DIR" 2>/dev/null || true
fi
mkdir -p "$OUT_DIR" 2>/dev/null || OUT_DIR="/tmp/pbs-pdm-audit-$$"
mkdir -p "$OUT_DIR"

PASS_COUNT=0; FAIL_COUNT=0; NA_COUNT=0; INFO_COUNT=0
CHECK_LINES="$OUT_DIR/checks.tsv"
: > "$CHECK_LINES"

exec > >(tee "$OUT_DIR/audit.txt") 2>&1

sec()  { printf '\n## %s\n' "$*"; }
run()  { printf '$ %s\n' "$*"; eval "$@" 2>&1 | sed 's/^/  /' | head -n 200; }
chk()  {
    local id="$1" status="$2"; shift 2
    printf '@@CHECK %s %s %s\n' "$id" "$status" "$*"
    printf '%s\t%s\t%s\n' "$id" "$status" "$*" >> "$CHECK_LINES"
    case "$status" in
        PASS) PASS_COUNT=$((PASS_COUNT+1)) ;;
        FAIL) FAIL_COUNT=$((FAIL_COUNT+1)) ;;
        NA)   NA_COUNT=$((NA_COUNT+1)) ;;
        *)    INFO_COUNT=$((INFO_COUNT+1)) ;;
    esac
}
perm() { if [ -e "$1" ]; then stat -c '%a %U:%G' "$1" 2>/dev/null || echo "?"; else echo "ABSENT"; fi; }
owner() { stat -c '%U:%G' "$1" 2>/dev/null || echo "?"; }
mode() { stat -c '%a' "$1" 2>/dev/null || echo "?"; }
module_disabled() {
    local m="$1"
    if lsmod 2>/dev/null | awk '{print $1}' | grep -qx "$m"; then echo "CHARGED"; return 1; fi
    if grep -rqsE "^\s*install\s+${m}\s+/bin/false|^\s*blacklist\s+${m}" \
        /etc/modprobe.d /lib/modprobe.d 2>/dev/null; then echo "BLACKLISTED"; return 0; fi
    echo "NON-CHARGE-NON-BLOQUE"; return 2
}
sshd_val() { sshd -T 2>/dev/null | awk -v k="$1" '$1==k { $1=""; sub(/^ /,""); print; exit }'; }
sysctl_v() { sysctl -n "$1" 2>/dev/null | head -n1; }
cert_days_ok() { openssl x509 -in "$1" -noout -checkend 2592000 >/dev/null 2>&1; }
cert_key_match() {
    local c="$1" k="$2"
    [ -f "$c" ] && [ -f "$k" ] || return 1
    local a b
    a=$(openssl x509 -in "$c" -pubkey -noout 2>/dev/null | sha256sum | awk '{print $1}')
    b=$(openssl pkey -in "$k" -pubout 2>/dev/null | sha256sum | awk '{print $1}')
    [ -n "$a" ] && [ "$a" = "$b" ]
}

# ------------------------------------------------------------------ produit
PRODUCT="${PRODUCT:-}"
if [ -z "$PRODUCT" ]; then
    if [ -d /etc/proxmox-datacenter-manager ] && [ ! -d /etc/proxmox-backup ]; then
        PRODUCT=pdm
    elif [ -d /etc/proxmox-backup ]; then
        PRODUCT=pbs
    elif [ -d /etc/proxmox-datacenter-manager ]; then
        PRODUCT=pdm
    else
        echo "ERREUR : ni /etc/proxmox-backup ni /etc/proxmox-datacenter-manager" >&2
        exit 2
    fi
fi
case "$PRODUCT" in
    pbs)
        PLABEL="Proxmox Backup Server"; PSHORT="PBS"
        CONFIG_DIR=/etc/proxmox-backup; DATA_DIR=/var/lib/proxmox-backup
        LOG_DIR=/var/log/proxmox-backup; WEB_PORT=8007
        SVC_PROXY=proxmox-backup-proxy; SVC_API=proxmox-backup
        CFG_OWNER=backup; CFG_GROUP=backup
        CERT=$CONFIG_DIR/proxy.pem; KEY=$CONFIG_DIR/proxy.key
        VERSION_CMD="proxmox-backup-manager versions 2>/dev/null | head -1"
        ;;
    pdm)
        PLABEL="Proxmox Datacenter Manager"; PSHORT="PDM"
        CONFIG_DIR=/etc/proxmox-datacenter-manager; DATA_DIR=/var/lib/proxmox-datacenter-manager
        LOG_DIR=/var/log/proxmox-datacenter-manager; WEB_PORT=8443
        SVC_PROXY=proxmox-datacenter-api; SVC_API=proxmox-datacenter-privileged-api
        CFG_OWNER=root; CFG_GROUP=www-data
        CERT=$CONFIG_DIR/auth/api.pem; KEY=$CONFIG_DIR/auth/api.key
        VERSION_CMD="dpkg-query -W -f='\${Version}' proxmox-datacenter-manager 2>/dev/null"
        ;;
    *) echo "PRODUCT doit valoir pbs ou pdm" >&2; exit 2 ;;
esac

echo "### audit-pbs-pdm.sh - $PLABEL - debut $(date -Is)"

# =============================================================================
sec "IDENTITE DU SYSTEME"
# =============================================================================
run "cat /etc/os-release"
run "$VERSION_CMD || true"
run "uname -a"
run "uptime"
run "systemd-detect-virt 2>/dev/null; dmesg 2>/dev/null | grep -i -m3 'hypervisor' || true"
run "nproc; free -m"
run "lsblk -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINT 2>/dev/null || true"
run "df -hT -x tmpfs -x devtmpfs"
osrel="$(. /etc/os-release 2>/dev/null && echo "${VERSION_ID:-?}")"
pver="$(eval "$VERSION_CMD" 2>/dev/null | head -n1)"
chk "SYS.01" INFO "Debian=${osrel} ${PSHORT}=${pver:-unknown}"

# =============================================================================
sec "1.1 BASE OS - Modules noyau / core dumps / montages"
# =============================================================================
for m in cramfs freevxfs hfs hfsplus jffs2; do
    st=$(module_disabled "$m")
    case "$st" in
        CHARGED) chk "OS.MOD.$m" FAIL "module $m charge (CIS 1.1.1.x)" ;;
        BLACKLISTED) chk "OS.MOD.$m" PASS "module $m neutralise" ;;
        *) chk "OS.MOD.$m" PASS "module $m non charge" ;;
    esac
done
for m in dccp sctp rds tipc atm can; do
    st=$(module_disabled "$m")
    case "$st" in
        CHARGED) chk "OS.NETMOD.$m" FAIL "module $m charge (CIS 3.2.x)" ;;
        BLACKLISTED) chk "OS.NETMOD.$m" PASS "module $m neutralise" ;;
        *) chk "OS.NETMOD.$m" PASS "module $m non charge" ;;
    esac
done
v=$(sysctl_v fs.suid_dumpable)
[ "$v" = "0" ] && chk "OS.COREDUMP.SYSCALL" PASS "fs.suid_dumpable=0" \
                || chk "OS.COREDUMP.SYSCALL" FAIL "fs.suid_dumpable=${v:-inconnu} (attendu 0)"
check_mount() {
    local mp="$1" need_noexec="$2" opts bad=""
    opts=$(findmnt -n -o TARGET,OPTIONS --target "$mp" 2>/dev/null | head -n1 | awk '{print $2}')
    if [ -z "$opts" ]; then chk "OS.MOUNT.$(echo "$mp" | tr '/' '_')" NA "$mp non monte"; return; fi
    echo "$opts" | grep -qw nodev || bad="$bad nodev"
    echo "$opts" | grep -qw nosuid || bad="$bad nosuid"
    [ "$need_noexec" = "1" ] && { echo "$opts" | grep -qw noexec || bad="$bad noexec"; }
    if [ -z "$bad" ]; then chk "OS.MOUNT.$(echo "$mp" | tr '/' '_')" PASS "$mp opts=$opts"
    else chk "OS.MOUNT.$(echo "$mp" | tr '/' '_')" FAIL "$mp opts=$opts (manquant:$bad )"; fi
}
check_mount /tmp 0
check_mount /var/tmp 1
check_mount /dev/shm 1
run "cat /etc/fstab"
run "grep -rE '(hard|soft)\s+core\s+0' /etc/security/limits.d /etc/security/limits.conf 2>/dev/null || true"
if grep -rqE '(hard|soft)\s+core\s+0' /etc/security/limits.d /etc/security/limits.conf 2>/dev/null; then
    chk "OS.COREDUMP.LIMITS" PASS "limite core dumps a 0"
else
    chk "OS.COREDUMP.LIMITS" FAIL "aucune limite 'core 0' dans /etc/security/limits.d"
fi

# =============================================================================
sec "1.1 BASE OS - Cron / at"
# =============================================================================
run "stat -c '%a %U:%G %n' /etc/crontab /etc/cron.d /etc/cron.daily /etc/cron.hourly /etc/cron.weekly /etc/cron.monthly /etc/at.allow /etc/at.deny 2>/dev/null"
p=$(mode /etc/crontab)
[ "$p" = "600" ] && chk "OS.CRON.CRONTAB" PASS "/etc/crontab en 600" \
                 || chk "OS.CRON.CRONTAB" FAIL "/etc/crontab en ${p:-?} (attendu 600)"
for d in /etc/cron.daily /etc/cron.hourly /etc/cron.weekly /etc/cron.monthly /etc/cron.d; do
    p=$(mode "$d")
    [ "$p" = "700" ] && chk "OS.CRON.DIR.$(basename "$d")" PASS "$d en 700" \
                     || chk "OS.CRON.DIR.$(basename "$d")" FAIL "$d en ${p:-?} (attendu 700)"
done

# =============================================================================
sec "1.1 BASE OS - Journald / rsyslog / auditd"
# =============================================================================
run "systemctl is-active systemd-journald rsyslog auditd 2>&1"
for kv in "Storage=persistent" "Compress=yes"; do
    k="${kv%%=*}"; val="${kv#*=}"
    if systemd-analyze cat-config systemd/journald.conf 2>/dev/null | grep -qE "^${k}=${val}"; then
        chk "OS.JOURNALD.${k}" PASS "$k=$val"
    else
        chk "OS.JOURNALD.${k}" FAIL "$k != $val"
    fi
done
if systemctl is-active --quiet auditd 2>/dev/null; then
    chk "OS.AUDITD.ACTIVE" PASS "auditd actif"
else
    chk "OS.AUDITD.ACTIVE" FAIL "auditd inactif ou absent"
fi
run "auditctl -s 2>/dev/null || true"
if grep -qs "$CONFIG_DIR" /etc/audit/rules.d/*.rules /etc/audit/audit.rules 2>/dev/null; then
    chk "$PSHORT.AUDITD.WATCH" PASS "regles d'audit sur $CONFIG_DIR"
else
    chk "$PSHORT.AUDITD.WATCH" FAIL "aucune regle d'audit sur $CONFIG_DIR"
fi
if systemctl is-active --quiet rsyslog 2>/dev/null; then
    chk "OS.RSYSLOG" PASS "rsyslog actif"
else
    chk "OS.RSYSLOG" INFO "rsyslog inactif (logs locaux uniquement)"
fi

# =============================================================================
sec "1.1 BASE OS - SSH : permissions et configuration effective"
# =============================================================================
run "stat -c '%a %U:%G %n' /etc/ssh/sshd_config /etc/ssh/sshd_config.d 2>/dev/null"
run "stat -c '%a %U:%G %n' /etc/ssh/ssh_host_*_key 2>/dev/null"
run "stat -c '%a %U:%G %n' /root/.ssh /root/.ssh/authorized_keys 2>/dev/null"
run "sshd -T 2>/dev/null | sort"
for f in "/etc/ssh/sshd_config:600" "/etc/ssh/sshd_config.d:700"; do
    path="${f%%:*}"; want="${f##*:}"
    p=$(mode "$path")
    if [ "$p" = "$want" ]; then chk "OS.SSHD.PERM.$(basename "$path")" PASS "$path en $p"
    else chk "OS.SSHD.PERM.$(basename "$path")" FAIL "$path en ${p:-?} (attendu $want)"; fi
done
badkeys=0
for k in /etc/ssh/ssh_host_*_key; do
    [ -e "$k" ] || continue
    [ "$(mode "$k")" = "600" ] || badkeys=1
done
[ "$badkeys" = "0" ] && chk "OS.SSHD.HOSTKEYS" PASS "cles hote en 600" \
                    || chk "OS.SSHD.HOSTKEYS" FAIL "cles hote non 600"
v=$(sshd_val permitrootlogin)
case "$v" in
    no) chk "OS.SSHD.PERMITROOT" PASS "PermitRootLogin=no" ;;
    prohibit-password|without-password) chk "OS.SSHD.PERMITROOT" INFO "PermitRootLogin=$v (acces root par cle uniquement)" ;;
    *) chk "OS.SSHD.PERMITROOT" FAIL "PermitRootLogin=${v:-?}" ;;
esac
v=$(sshd_val passwordauthentication)
[ "$v" = "no" ] && chk "OS.SSHD.PASSWORDAUTH" PASS "PasswordAuthentication=no" \
                || chk "OS.SSHD.PASSWORDAUTH" FAIL "PasswordAuthentication=${v:-?}"
v=$(sshd_val pubkeyauthentication)
[ "$v" = "yes" ] && chk "OS.SSHD.PUBKEY" PASS "PubkeyAuthentication=yes" \
                || chk "OS.SSHD.PUBKEY" FAIL "PubkeyAuthentication=${v:-?}"
v=$(sshd_val permitemptypasswords)
[ "$v" = "no" ] && chk "OS.SSHD.EMPTYPASS" PASS "PermitEmptyPasswords=no" \
               || chk "OS.SSHD.EMPTYPASS" FAIL "PermitEmptyPasswords=${v:-?}"
v=$(sshd_val x11forwarding)
[ "$v" = "no" ] && chk "OS.SSHD.X11" PASS "X11Forwarding=no" \
               || chk "OS.SSHD.X11" FAIL "X11Forwarding=${v:-?}"
v=$(sshd_val maxauthtries)
[ -n "$v" ] && [ "$v" -le 6 ] 2>/dev/null && chk "OS.SSHD.MAXAUTH" PASS "MaxAuthTries=$v" \
                                  || chk "OS.SSHD.MAXAUTH" FAIL "MaxAuthTries=${v:-?} (>6)"
v=$(sshd_val logingracetime)
[ -n "$v" ] && [ "$v" -le 60 ] 2>/dev/null && chk "OS.SSHD.GRACETIME" PASS "LoginGraceTime=$v" \
                                   || chk "OS.SSHD.GRACETIME" FAIL "LoginGraceTime=${v:-?}"
v=$(sshd_val allowusers); vu=$(sshd_val allowgroups)
if [ -n "$v" ] || [ -n "$vu" ]; then
    chk "OS.SSHD.ALLOWLIST" PASS "AllowUsers=${v:-none} AllowGroups=${vu:-none}"
else
    chk "OS.SSHD.ALLOWLIST" FAIL "aucune restriction AllowUsers/AllowGroups"
fi
v=$(sshd_val clientaliveinterval)
if [ -n "$v" ] && [ "$v" != "0" ] 2>/dev/null; then
    chk "OS.SSHD.CLIENTALIVE" PASS "ClientAliveInterval=$v"
else
    chk "OS.SSHD.CLIENTALIVE" FAIL "ClientAliveInterval=${v:-0} (non configure)"
fi
ciph=$(sshd_val ciphers | tr 'A-Z' 'a-z')
if [ -n "$ciph" ]; then
    weak=$(echo "$ciph" | tr ',' '\n' | grep -E '^(cbc|3des|arcfour|blowfish|des|rc4)' | tr '\n' ' ')
    [ -z "$weak" ] && chk "OS.SSHD.CIPHERS" PASS "ciphers sans algorithme faible" \
                   || chk "OS.SSHD.CIPHERS" FAIL "ciphers faibles: $weak"
else chk "OS.SSHD.CIPHERS" NA "sshd -T indisponible"; fi
v=$(sshd_val loglevel)
case "$v" in
    VERBOSE|DEBUG*) chk "OS.SSHD.LOGLEVEL" PASS "LogLevel=$v" ;;
    *) chk "OS.SSHD.LOGLEVEL" FAIL "LogLevel=${v:-INFO} (attendu VERBOSE)" ;;
esac

# =============================================================================
sec "1.1 BASE OS - PAM : faillock, qualite de mot de passe"
# =============================================================================
run "grep -n 'pam_faillock' /etc/pam.d/common-auth /etc/pam.d/sshd /etc/pam.d/login 2>/dev/null || true"
run "cat /etc/security/faillock.conf 2>/dev/null || true"
if grep -qs 'pam_faillock' /etc/pam.d/common-auth; then
    chk "OS.PAM.FAILLOCK" PASS "pam_faillock configure"
else
    chk "OS.PAM.FAILLOCK" FAIL "pam_faillock absent de /etc/pam.d/common-auth"
fi
if [ -f /etc/security/faillock.conf ]; then
    deny=$(awk -F= '/^[[:space:]]*deny[[:space:]]*=/ {gsub(/ /,"",$2); print $2}' /etc/security/faillock.conf)
    [ -n "$deny" ] && [ "$deny" -le 10 ] 2>/dev/null \
        && chk "OS.PAM.FAILLOCK.POLICY" PASS "deny=$deny" \
        || chk "OS.PAM.FAILLOCK.POLICY" FAIL "deny=${deny:-?}"
else
    chk "OS.PAM.FAILLOCK.POLICY" FAIL "/etc/security/faillock.conf absent"
fi
if dpkg -l 2>/dev/null | grep -qE '^ii[[:space:]]+(libpam-pwquality|cracklib)'; then
    chk "OS.PAM.PWQUALITY" PASS "libpam-pwquality / cracklib installe"
else
    chk "OS.PAM.PWQUALITY" FAIL "aucun module de qualite de mot de passe installe"
fi
minlen=$(awk -F= '/^[[:space:]]*minlen[[:space:]]*=/ {gsub(/ /,"",$2); print $2}' /etc/security/pwquality.conf 2>/dev/null)
[ -n "$minlen" ] && [ "$minlen" -ge 12 ] 2>/dev/null \
    && chk "OS.PAM.MINLEN" PASS "minlen=$minlen" \
    || chk "OS.PAM.MINLEN" FAIL "minlen=${minlen:-non defini} (attendu >=12)"

# =============================================================================
sec "1.1 BASE OS - AppArmor / updates automatiques / NTP"
# =============================================================================
run "aa-status 2>/dev/null | head -n 8 || systemctl is-active apparmor 2>&1"
if systemctl is-active --quiet apparmor 2>/dev/null; then
    chk "OS.APPARMOR.ACTIVE" PASS "apparmor actif"
else
    chk "OS.APPARMOR.ACTIVE" FAIL "apparmor inactif"
fi
if dpkg -l 2>/dev/null | grep -qE '^ii[[:space:]]+unattended-upgrades'; then
    chk "OS.UNATTENDED.PKG" PASS "unattended-upgrades installe"
else
    chk "OS.UNATTENDED.PKG" FAIL "unattended-upgrades absent"
fi
if [ -f /etc/apt/apt.conf.d/20auto-upgrades ] && grep -q 'APT::Periodic::Update-Package-Lists "1"' /etc/apt/apt.conf.d/20auto-upgrades; then
    chk "OS.UNATTENDED.ENABLED" PASS "mises a jour automatiques activees"
else
    chk "OS.UNATTENDED.ENABLED" FAIL "mises a jour automatiques non activees"
fi
if systemctl is-active --quiet chrony 2>/dev/null || systemctl is-active --quiet systemd-timesyncd 2>/dev/null; then
    chk "OS.NTP" PASS "service de synchronisation temps present"
else
    chk "OS.NTP" FAIL "aucun service NTP/chrony actif"
fi

# =============================================================================
sec "2.1 UTILISATEURS / PRIVILEGES"
# =============================================================================
run "awk -F: '\$3==0 {print \$1}' /etc/passwd"
run "stat -c '%a %U:%G %n' /etc/passwd /etc/shadow /etc/group /etc/gshadow /etc/sudoers 2>/dev/null"
nroot=$(awk -F: '$3==0 {c++} END{print c+0}' /etc/passwd)
[ "$nroot" = "1" ] && chk "USR.UID0" PASS "un seul compte UID 0" \
                  || chk "USR.UID0" FAIL "$nroot comptes UID 0"
p=$(mode /etc/shadow)
[ "$p" = "640" ] || [ "$p" = "600" ] && chk "USR.SHADOW.PERM" PASS "/etc/shadow en $p" \
                                || chk "USR.SHADOW.PERM" FAIL "/etc/shadow en ${p:-?}"
nempty=$(awk -F: '$2=="" {c++} END{print c+0}' /etc/shadow)
[ "$nempty" = "0" ] && chk "USR.EMPTY.PASS" PASS "aucun compte sans mot de passe" \
                    || chk "USR.EMPTY.PASS" FAIL "$nempty comptes sans mot de passe"

# =============================================================================
sec "3. $PLABEL - configuration, permissions, services"
# =============================================================================
run "find $CONFIG_DIR -maxdepth 3 -printf '%m %u:%g %p\\n' 2>/dev/null | head -n 60"
run "ls -ld $DATA_DIR $LOG_DIR $LOG_DIR/api 2>/dev/null"
run "systemctl is-active $SVC_PROXY $SVC_API 2>&1"
run "ss -lntp 2>/dev/null | grep -E ':$WEB_PORT|127.0.0.1:82' || true"
run "openssl x509 -in $CERT -noout -subject -issuer -dates 2>/dev/null || true"

if [ "$PRODUCT" = "pbs" ]; then
    [ "$(mode "$CONFIG_DIR")" = "700" ] && chk "PBS.CONFIG.DIR" PASS "$CONFIG_DIR en 700" \
        || chk "PBS.CONFIG.DIR" FAIL "$CONFIG_DIR en $(mode "$CONFIG_DIR") (attendu 700)"
    [ "$(owner "$CONFIG_DIR")" = "backup:backup" ] && chk "PBS.CONFIG.OWNER" PASS "owner backup:backup" \
        || chk "PBS.CONFIG.OWNER" FAIL "owner $(owner "$CONFIG_DIR") (attendu backup:backup)"
    [ "$(mode "$CONFIG_DIR/authkey.key")" = "600" ] && chk "PBS.AUTHKEY.KEY" PASS "authkey.key en 600" \
        || chk "PBS.AUTHKEY.KEY" FAIL "authkey.key en $(mode "$CONFIG_DIR/authkey.key") (attendu 600)"
    for f in authkey.pub csrf.key domains.cfg proxy.key proxy.pem; do
        [ "$(mode "$CONFIG_DIR/$f")" = "640" ] && chk "PBS.FILE.$f" PASS "$f en 640" \
            || chk "PBS.FILE.$f" FAIL "$f en $(mode "$CONFIG_DIR/$f") (attendu 640)"
    done
    [ "$(mode "$CONFIG_DIR/acme")" = "700" ] && chk "PBS.ACME.DIR" PASS "acme en 700" \
        || chk "PBS.ACME.DIR" FAIL "acme en $(mode "$CONFIG_DIR/acme") (attendu 700)"
    [ "$(mode "$DATA_DIR")" = "755" ] && chk "PBS.DATA.DIR" PASS "$DATA_DIR en 755" \
        || chk "PBS.DATA.DIR" FAIL "$DATA_DIR en $(mode "$DATA_DIR") (attendu 755)"
    [ "$(mode "$LOG_DIR/api")" = "700" ] && chk "PBS.LOG.API" PASS "api en 700" \
        || chk "PBS.LOG.API" FAIL "api en $(mode "$LOG_DIR/api") (attendu 700)"
    if [ -e "$CONFIG_DIR/token.shadow" ]; then
        [ "$(mode "$CONFIG_DIR/token.shadow")" = "600" ] && chk "PBS.TOKEN.SHADOW" PASS "token.shadow en 600" \
            || chk "PBS.TOKEN.SHADOW" FAIL "token.shadow en $(mode "$CONFIG_DIR/token.shadow") (attendu 600)"
    else
        chk "PBS.TOKEN.SHADOW" NA "aucun token API"
    fi
    ntok=$(grep -c 'token' "$CONFIG_DIR/user.cfg" 2>/dev/null || echo 0)
    chk "PBS.API.TOKENS" INFO "$ntok token(s) API dans user.cfg"
else
    [ "$(mode "$CONFIG_DIR")" = "1770" ] && chk "PDM.CONFIG.DIR" PASS "$CONFIG_DIR en 1770" \
        || chk "PDM.CONFIG.DIR" FAIL "$CONFIG_DIR en $(mode "$CONFIG_DIR") (attendu 1770)"
    [ "$(owner "$CONFIG_DIR")" = "root:www-data" ] && chk "PDM.CONFIG.OWNER" PASS "owner root:www-data" \
        || chk "PDM.CONFIG.OWNER" FAIL "owner $(owner "$CONFIG_DIR") (attendu root:www-data)"
    for d in access auth; do
        [ "$(mode "$CONFIG_DIR/$d")" = "750" ] && chk "PDM.DIR.$d" PASS "$d en 750" \
            || chk "PDM.DIR.$d" FAIL "$d en $(mode "$CONFIG_DIR/$d") (attendu 750)"
    done
    [ "$(mode "$CONFIG_DIR/auth/authkey.key")" = "600" ] && chk "PDM.AUTHKEY.KEY" PASS "authkey.key en 600" \
        || chk "PDM.AUTHKEY.KEY" FAIL "authkey.key en $(mode "$CONFIG_DIR/auth/authkey.key") (attendu 600)"
    for f in auth/api.key auth/api.pem auth/authkey.pub auth/csrf.key; do
        [ "$(mode "$CONFIG_DIR/$f")" = "640" ] && chk "PDM.FILE.$f" PASS "$f en 640" \
            || chk "PDM.FILE.$f" FAIL "$f en $(mode "$CONFIG_DIR/$f") (attendu 640)"
    done
    [ "$(mode "$CONFIG_DIR/access/domains.cfg")" = "640" ] && chk "PDM.DOMAINS.CFG" PASS "domains.cfg en 640" \
        || chk "PDM.DOMAINS.CFG" FAIL "domains.cfg en $(mode "$CONFIG_DIR/access/domains.cfg") (attendu 640)"
    for f in access/acl.cfg access/shadow.json remotes.cfg; do
        if [ -e "$CONFIG_DIR/$f" ]; then
            want=640; [ "$f" = "access/shadow.json" ] && want=600; [ "$f" = "remotes.cfg" ] && want=600
            [ "$(mode "$CONFIG_DIR/$f")" = "$want" ] && chk "PDM.FILE.$f" PASS "$f en $want" \
                || chk "PDM.FILE.$f" FAIL "$f en $(mode "$CONFIG_DIR/$f") (attendu $want)"
        else
            chk "PDM.FILE.$f" NA "$f absent"
        fi
    done
    [ "$(mode "$DATA_DIR")" = "755" ] && chk "PDM.DATA.DIR" PASS "$DATA_DIR en 755" \
        || chk "PDM.DATA.DIR" FAIL "$DATA_DIR en $(mode "$DATA_DIR") (attendu 755)"
    [ "$(mode "$LOG_DIR/api")" = "700" ] && chk "PDM.LOG.API" PASS "api en 700" \
        || chk "PDM.LOG.API" FAIL "api en $(mode "$LOG_DIR/api") (attendu 700)"
fi

systemctl is-active --quiet "$SVC_PROXY" 2>/dev/null && chk "$PSHORT.SVC.PROXY" PASS "$SVC_PROXY actif" \
    || chk "$PSHORT.SVC.PROXY" FAIL "$SVC_PROXY inactif"
systemctl is-active --quiet "$SVC_API" 2>/dev/null && chk "$PSHORT.SVC.API" PASS "$SVC_API actif" \
    || chk "$PSHORT.SVC.API" FAIL "$SVC_API inactif"
if ss -lnt 2>/dev/null | awk '{print $4}' | grep -q ":$WEB_PORT\$"; then
    chk "$PSHORT.PORT" PASS "interface web en ecoute sur $WEB_PORT"
else
    chk "$PSHORT.PORT" FAIL "aucune ecoute sur $WEB_PORT"
fi
if cert_days_ok "$CERT"; then
    chk "$PSHORT.CERT" PASS "certificat valide > 30 jours"
else
    chk "$PSHORT.CERT" FAIL "certificat absent ou expire (< 30 jours)"
fi
if cert_key_match "$CERT" "$KEY"; then
    chk "$PSHORT.CERT.KEYMATCH" PASS "certificat et cle prives correspondent"
else
    chk "$PSHORT.CERT.KEYMATCH" FAIL "certificat et cle ne correspondent pas"
fi

if dpkg -l 2>/dev/null | grep -qE '^ii[[:space:]]+fail2ban'; then
    chk "$PSHORT.F2B.PKG" PASS "fail2ban installe"
    run "fail2ban-client status 2>/dev/null || true"
    if grep -qsrE "proxmox-backup|proxmox-datacenter|$CONFIG_DIR" /etc/fail2ban/jail.local /etc/fail2ban/jail.d/ 2>/dev/null; then
        chk "$PSHORT.F2B.JAIL" PASS "fail2ban protege l'interface web $PSHORT"
    else
        chk "$PSHORT.F2B.JAIL" FAIL "fail2ban ne protege pas l'interface web $PSHORT"
    fi
else
    chk "$PSHORT.F2B.PKG" FAIL "fail2ban absent"
    chk "$PSHORT.F2B.JAIL" FAIL "fail2ban absent"
fi

# =============================================================================
sec "RESEAU"
# =============================================================================
run "ip -brief address 2>/dev/null"
run "ip route 2>/dev/null"
run "ss -tulpn 2>/dev/null | head -n 40"
run "cat /etc/network/interfaces 2>/dev/null"

# =============================================================================
sec "PAQUETS INSTALLES (reference securite)"
# =============================================================================
run "dpkg -l 2>/dev/null | grep -E 'auditd|apparmor|fail2ban|unattended|libpam-pwquality|chrony|rsyslog|debsums|rkhunter|nftables|aide' | awk '{print \$1, \$2, \$3}'"

# =============================================================================
# Audits supplementaires (PVE uniquement : ANSSI, Ceph)
# =============================================================================
if [ -n "${AUDIT_EXTRA:-}" ]; then
    for extra in $(printf '%s' "$AUDIT_EXTRA" | tr ',' ' '); do
        if [ -f "/root/audit-$extra.sh" ]; then
            . "/root/audit-$extra.sh"
        fi
    done
fi

printf '\n### audit-pbs-pdm.sh - fin %s\n' "$(date -Is)"
printf '\n## SYNTHESE\n'
printf 'PASS=%d FAIL=%d NA=%d INFO=%d TOTAL=%d\n' \
    "$PASS_COUNT" "$FAIL_COUNT" "$NA_COUNT" "$INFO_COUNT" \
    "$((PASS_COUNT+FAIL_COUNT+NA_COUNT+INFO_COUNT))"
printf '@@CHECK __SUMMARY__ PASS PASS=%d FAIL=%d NA=%d INFO=%d\n' \
    "$PASS_COUNT" "$FAIL_COUNT" "$NA_COUNT" "$INFO_COUNT"
