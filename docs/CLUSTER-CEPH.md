# Cluster PVE 3 nœuds + Ceph — validation de bout en bout

Ce document décrit le banc de test cluster ajouté au lab : **3 nœuds Proxmox VE
9.3.1 en cluster Corosync, avec Ceph Squid 19.2 opérationnel**. Il remplace le
limite historique « un seul nœud, pas de Ceph » du [plan de test](PLAN-DE-TEST.md).

## 1. Topologie

| VM | Rôle | SSH hôte | Cluster (enp0s8) | Disque OSD | Snapshot |
|---|---|---|---|---|---|
| `proxmox` | `pve1` (seed) | `127.0.0.1:2222` | `10.10.10.1/24` | `/dev/sdb` 20 Go | `pristine` |
| `proxmox2` | `pve2` | `127.0.0.1:2223` | `10.10.10.2/24` | `/dev/sdb` 20 Go | `pristine` |
| `proxmox3` | `pve3` | `127.0.0.1:2224` | `10.10.10.3/24` | `/dev/sdb` 20 Go | `pristine-pve9` |

* NIC 1 : NAT (accès SSH/Web depuis l'hôte, ports 2222-2224).
* NIC 2 : **Internal Network `pvecluster`** (VirtIO) — Corosync + Ceph public/cluster.
* Pas de virtualisation imbriquée sur l'hôte : pas de VM invitée, mais LXC et
  Ceph OSD fonctionnent (les OSD utilisent des disques bruts attachés à la VM).
* Fuseau horaire et NTP synchronisés avant la formation du cluster (chrony
  `makestep`) — indispensable après restauration d'une snapshot à chaud.

## 2. Formation du cluster

```bash
# sur pve1
pvecm create labcluster --link0 10.10.10.1

# sur pve2 / pve3 (fingerprint TLS de pve1, clés root distribuées)
pvecm add 10.10.10.1 --use_ssh 1 --link0 10.10.10.2 --fingerprint <SHA256>
pvecm add 10.10.10.1 --use_ssh 1 --link0 10.10.10.3 --fingerprint <SHA256>
```

Le cluster est quorate (3 votes, quorum 2). Les nœuds utilisent le réseau
10.10.10.0/24 pour Corosync, afin de ne pas mélanger le trafic de management
NAT (10.0.2.0/24, identique sur les trois VM).

## 3. Ceph

```bash
# dépôt (sur chaque nœud)
deb http://download.proxmox.com/debian/ceph-squid trixie no-subscription
apt update && apt install -y ceph-mon ceph-mgr ceph-osd ceph-mds

# sur pve1
pveceph init --network 10.10.10.0/24
pveceph mon create          # pve1
# puis pveceph mon create sur pve2 et pve3
pveceph mgr create          # pve2 (pve1 déjà actif)

# sur chaque nœud
pveceph osd create /dev/sdb
```

 État final avant durcissement :

```
cluster:
  id:     e7608a3d-a982-404f-95c7-47aafee60876
  health: HEALTH_OK
services:
  mon: 3 daemons, quorum pve1,pve2,pve3
  mgr: pve1(active), standbys: pve2
  osd: 3 osds: 3 up, 3 in   (60 GiB)
```

## 4. Cycle de hardening sur cluster

```bash
CIDRS='10.0.2.0/24,10.10.10.0/24'

# baseline (avec les modules ANSSI/Ceph/CIS) sur chaque nœud
python3 scripts/pve.py run --phase baseline --product pve \
  --audit-extra ceph,cis13,anssi,communautaire --run-func \
  --ssh-port 2222 --key .keys/id_ed25519 --artifacts artifacts/cluster/node1

# application node par node (jamais en parallèle : redémarrage ceph.target)
python3 scripts/pve.py run --phase apply --product pve --target core --level 2 \
  --mgmt-cidr "$CIDRS" --ssh-port 2222 --key .keys/id_ed25519
python3 scripts/pve.py run --phase apply --product pve --target ceph --level 1 \
  --ssh-port 2222 --key .keys/id_ed25519
# ... répéter pour les ports 2223 et 2224, en vérifiant `ceph -s` entre deux

# vérification + tests fonctionnels cluster/Ceph
python3 scripts/pve.py run --phase verify --product pve \
  --audit-extra ceph,cis13,anssi,communautaire --run-func \
  --ssh-port 2222 --key .keys/id_ed25519 --artifacts artifacts/cluster/node1
```

## 5. Corrections apportées à l'outillage grâce à ce banc

Le premier passage a révélé trois défauts réels, désormais corrigés :

1. **CIDR de management unique** — `PermitRootLogin` et le pare-feu PVE
   n'autorisaient que `10.0.2.0/24` ; le trafic Corosync/Ceph (10.10.10.0/24)
   aurait été bloqué. `--mgmt-cidr` accepte maintenant une liste séparée par
   des virgules ; le drop-in sshd génère un `Match Address` multi-adresses et
   le `cluster.fw` une règle par CIDR.
2. **Port Ceph v2 3300 absent** — le durcissement Ceph redémarre les daemons ;
   sans règle `tcp/3300`, les MON restaient inatteignables (`authenticate
   timed out`). Les règles `tcp/6789`, `tcp/3300`, `tcp/6800:7300` et
   `udp/5404:5405` sont désormais générées pour chaque CIDR autorisé.
3. **`/etc/ceph/ceph.conf` illisible par l'utilisateur `ceph`** — le fichier
   cluster est `root:www-data` ; après `chmod 0640` les daemons (user `ceph`)
   ne pouvaient plus le lire. `apply-ceph.sh` applique désormais
   `chown root:ceph` après l'écriture.

Également corrigés suite aux tests : `audit-ceph.sh` accepte les unités
`ceph-mon@pveX` (et `ceph-mon.target`), et `func-test-cluster.sh` parse les
nombres de nœuds/OSD depuis `pvecm nodes` et `ceph -s --format json`.

## 6. Nouveaux tests fonctionnels

`guest/func-test-cluster.sh` (ajouté à la suite PVE) vérifie :

* `FT.CLUSTER.COROSYNC`, `FT.CLUSTER.STATUS`, `FT.CLUSTER.QUORUM`,
  `FT.CLUSTER.NODES`, `FT.CLUSTER.PVEFS` ;
* `FT.CLUSTER.API` (API locale) et `FT.CLUSTER.PEER.*` (API des 2 autres nœuds) ;
* `FT.CEPH.HEALTH`, `FT.CEPH.MONS`, `FT.CEPH.OSDS`, `FT.CEPH.POOLS`,
  `FT.CEPH.IO` (écriture/lecture RADOS), `FT.CEPH.SVC.*`.

Sur un nœud isolé, ces contrôles sont déclarés `NA`, pas passés sous silence.

## 7. Résultats (28-11-2026)

| Nœud | Avant | Après | Régressions | Améliorations | Tests fonctionnels |
|---|---|---|---|---|---|
| `pve1` | 74 PASS / 74 FAIL | **142 PASS / 9 FAIL** | **0** | +68 | 0 échec |
| `pve2` | 75 PASS / 73 FAIL | **142 PASS / 9 FAIL** | **0** | +67 | 0 échec |
| `pve3` | 77 PASS / 71 FAIL | **142 PASS / 9 FAIL** | **0** | +65 | 0 échec |

Rapports : [node1](../reports/cluster-node1.md),
[node2](../reports/cluster-node2.md), [node3](../reports/cluster-node3.md).
Le cluster est resté **HEALTH_OK** pendant tout le cycle (les OSD redémarrent
brièvement, un par nœud, puis repassent `up/in`).

Les 9 contrôles restants sont des mesures de niveau ANSSI supérieur non couvertes
par le niveau 2 (AIDE, rsyslog distant, cron.allow, usb-storage, TMOUT) ou des
états préexistants (module `sctp` chargé, directives sudo `NOPASSWD`). Le
de-hardening a été validé en simulation sur les 3 nœuds.

## 8. Limites

* Le passage en niveau 3 (AIDE, rsyslog) n'a pas été rejoué sur le cluster : il
  allonge les temps de redémarrage et nécessite un serveur de journaux central.
* Le chiffrement des OSD doit être décidé à la création (`--dmcrypt`) ; le
  durcisseur ne peut pas le modifier après coup (contrôle `INFO`).
* Pas de QDevice : avec 3 nœuds, la perte de 2 nœuds fait perdre le quorum.
* Redémarrer une VM après restauration de snapshot peut demander un « Entrée »
  dans la console (mode rescue systemd) ; prévoir un accès console VirtualBox.
