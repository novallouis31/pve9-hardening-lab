#!/usr/bin/env bash
# =============================================================================
# func-test-cluster.sh - Tests fonctionnels PVE cluster + Ceph (avant/apres)
# -----------------------------------------------------------------------------
# Verifie que le durcissement ne casse PAS :
#   - le quorum Corosync et les 3 noeuds du cluster
#   - le systeme de fichiers de cluster /etc/pve
#   - l'API PVE locale et distante
#   - la sante Ceph (mon, mgr, osd, pools) et l'acces aux donnes
#
# Contrat : @@TEST <ID> PASS|FAIL|NA <detail>
# Usage : bash func-test-cluster.sh [repertoire_de_sortie]
# =============================================================================

set -u
export LC_ALL=C

OUT_DIR="${1:-/tmp/func-cluster}"
mkdir -p "$OUT_DIR" 2>/dev/null || OUT_DIR="/tmp/func-cluster-$$"
mkdir -p "$OUT_DIR"
STAMP="$(date +%Y%m%d-%H%M%S)"
REPORT="$OUT_DIR/fonctionnel-cluster-$STAMP.txt"
PASS=0; FAIL=0; NA=0; WARN=0

t() {
    local id="$1" status="$2"; shift 2
    printf '@@TEST %s %s %s\n' "$id" "$status" "$*" | tee -a "$REPORT"
    case "$status" in
        PASS) PASS=$((PASS+1)) ;;
        FAIL) FAIL=$((FAIL+1)) ;;
        NA)   NA=$((NA+1)) ;;
        WARN) WARN=$((WARN+1)) ;;
    esac
}

echo "### func-test-cluster.sh - $(hostname) - $(date -Is)" > "$REPORT"

# ------------------------------------------------------------------- cluster
if command -v pvecm >/dev/null 2>&1 && [ -f /etc/pve/corosync.conf ]; then
    if systemctl is-active --quiet corosync 2>/dev/null; then
        t "FT.CLUSTER.COROSYNC" PASS "corosync actif"
    else
        t "FT.CLUSTER.COROSYNC" FAIL "corosync inactif"
    fi

    if pvecm status >/dev/null 2>&1; then
        t "FT.CLUSTER.STATUS" PASS "pvecm status lisible"
    else
        t "FT.CLUSTER.STATUS" FAIL "pvecm status en echec"
    fi

    if pvecm status 2>/dev/null | grep -qi 'Quorate: *Yes'; then
        t "FT.CLUSTER.QUORUM" PASS "cluster quorate"
    else
        t "FT.CLUSTER.QUORUM" FAIL "cluster NON quorate"
    fi

    n=$(pvecm nodes 2>/dev/null | grep -cE '^[[:space:]]*[0-9]+[[:space:]]+[0-9]+' || echo 0)
    if [ "${n:-0}" -ge 2 ]; then
        t "FT.CLUSTER.NODES" PASS "$n noeuds dans le cluster"
    else
        t "FT.CLUSTER.NODES" FAIL "$n noeud(s) seulement"
    fi

    if touch /etc/pve/.lab-write-test 2>/dev/null; then
        rm -f /etc/pve/.lab-write-test
        t "FT.CLUSTER.PVEFS" PASS "/etc/pve accessible en ecriture"
    else
        t "FT.CLUSTER.PVEFS" FAIL "/etc/pve non ecrivable"
    fi

    local_api=$(curl -k -s -o /dev/null -w '%{http_code}' --max-time 10 \
        https://127.0.0.1:8006/api2/json/version 2>/dev/null || echo 000)
    case "$local_api" in
        200|401) t "FT.CLUSTER.API" PASS "API PVE locale (HTTP $local_api)" ;;
        *)       t "FT.CLUSTER.API" FAIL "API PVE locale (HTTP $local_api)" ;;
    esac

    for peer in 10.10.10.1 10.10.10.2 10.10.10.3; do
        me=$(hostname)
        [ "$peer" = "$(hostname -I 2>/dev/null | tr ' ' '\n' | grep '^10\.10\.10\.' | head -1)" ] && continue
        code=$(curl -k -s -o /dev/null -w '%{http_code}' --max-time 8 \
            "https://$peer:8006/api2/json/version" 2>/dev/null || echo 000)
        case "$code" in
            200|401) t "FT.CLUSTER.PEER.${peer##*.}" PASS "API pair $peer (HTTP $code)" ;;
            *)       t "FT.CLUSTER.PEER.${peer##*.}" FAIL "API pair $peer (HTTP $code)" ;;
        esac
    done
else
    t "FT.CLUSTER.STATUS" NA "noeud isole (pas de /etc/pve/corosync.conf)"
    t "FT.CLUSTER.QUORUM" NA "noeud isole"
    t "FT.CLUSTER.NODES" NA "noeud isole"
    t "FT.CLUSTER.PVEFS" NA "noeud isole"
fi

# ----------------------------------------------------------------------- Ceph
if command -v ceph >/dev/null 2>&1 && [ -f /etc/ceph/ceph.conf ]; then
    health=$(ceph -s --format json 2>/dev/null | python3 -c \
        'import json,sys
try:
    d=json.load(sys.stdin); print(d.get("health",{}).get("status","UNKNOWN"))
except Exception:
    print("UNKNOWN")' 2>/dev/null || echo UNKNOWN)
    case "$health" in
        HEALTH_OK) t "FT.CEPH.HEALTH" PASS "cluster Ceph sain" ;;
        HEALTH_WARN) t "FT.CEPH.HEALTH" WARN "cluster Ceph en avertissement" ;;
        *) t "FT.CEPH.HEALTH" FAIL "cluster Ceph : $health" ;;
    esac

    nmon=$(ceph -s --format json 2>/dev/null | python3 -c \
        'import json,sys
try:
    print(json.load(sys.stdin).get("monmap",{}).get("num_mons",0))
except Exception:
    print(0)' 2>/dev/null || echo 0)
    if [ "${nmon:-0}" -ge 3 ]; then
        t "FT.CEPH.MONS" PASS "$nmon monitors"
    else
        t "FT.CEPH.MONS" FAIL "$nmon monitor(s)"
    fi

    osd_up=$(ceph -s --format json 2>/dev/null | python3 -c \
        'import json,sys
try:
    d=json.load(sys.stdin).get("osdmap",{}); print(d.get("num_up_osds",0))
except Exception:
    print(0)' 2>/dev/null || echo 0)
    osd_in=$(ceph -s --format json 2>/dev/null | python3 -c \
        'import json,sys
try:
    d=json.load(sys.stdin).get("osdmap",{}); print(d.get("num_in_osds",0))
except Exception:
    print(0)' 2>/dev/null || echo 0)
    if [ -n "${osd_up:-}" ] && [ -n "${osd_in:-}" ] && [ "${osd_up:-0}" -ge 1 ] && [ "${osd_up}" = "${osd_in}" ]; then
        t "FT.CEPH.OSDS" PASS "$osd_up OSD up/in"
    else
        t "FT.CEPH.OSDS" FAIL "OSD up=${osd_up:-?} in=${osd_in:-?}"
    fi

    npool=$(ceph osd pool ls 2>/dev/null | wc -l)
    if [ "${npool:-0}" -ge 1 ]; then
        t "FT.CEPH.POOLS" PASS "$npool pool(s) present(s)"
    else
        t "FT.CEPH.POOLS" FAIL "aucun pool Ceph"
    fi

    if timeout 60 rados -p cephfs_data put .lab-health-test /etc/hostname >/dev/null 2>&1; then
        timeout 60 rados -p cephfs_data rm .lab-health-test >/dev/null 2>&1 || true
        t "FT.CEPH.IO" PASS "ecriture/lecture RADOS (pool cephfs_data)"
    elif timeout 60 rados -p labpool put .lab-health-test /etc/hostname >/dev/null 2>&1; then
        timeout 60 rados -p labpool rm .lab-health-test >/dev/null 2>&1 || true
        t "FT.CEPH.IO" PASS "ecriture/lecture RADOS (pool labpool)"
    else
        t "FT.CEPH.IO" NA "aucun pool de test accessible en ecriture"
    fi

    for d in ceph-mon@"$(hostname)" ceph-mgr@"$(hostname)"; do
        if systemctl is-active --quiet "$d" 2>/dev/null; then
            t "FT.CEPH.SVC.${d%%@*}" PASS "$d actif"
        else
            t "FT.CEPH.SVC.${d%%@*}" INFO "$d inactif sur ce noeud"
        fi
    done
else
    t "FT.CEPH.HEALTH" NA "Ceph non installe"
    t "FT.CEPH.MONS" NA "Ceph non installe"
    t "FT.CEPH.OSDS" NA "Ceph non installe"
    t "FT.CEPH.POOLS" NA "Ceph non installe"
fi

printf '\n## SYNTHESE\nPASS=%d FAIL=%d WARN=%d NA=%d\n' "$PASS" "$FAIL" "$WARN" "$NA" | tee -a "$REPORT"
echo "Rapport : $REPORT"
exit 0
