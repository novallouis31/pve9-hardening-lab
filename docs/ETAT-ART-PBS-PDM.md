# Etat de l'art du hardening - Proxmox Backup Server 4 / Proxmox Datacenter Manager 1

Ce document complète [CHOIX-PROJET.md](CHOIX-PROJET.md) (PVE) pour les deux
autres produits de la gamme Proxmox. Il décrit :

1. la surface d'attaque propre à PBS et PDM ;
2. les solutions de durcissement disponibles (officielles, guides, communauté) ;
3. la version adaptée retenue dans ce lab, et pourquoi ;
4. les résultats de validation sur de vrais déploiements.

Versions validées : **PBS 4.2.14-1** et **PDM 1.1.10**, tous deux sur Debian 13
(trixie), kernel 6.14.x. Documentation éditeur correspondante :
`pbs.proxmox.com/docs` (version 4.2.14, 18/11/2026) et
`pdm.proxmox.com/docs` (version 1.1.10, 14/11/2026).

---

## 1. Surface d'attaque et différences avec PVE

| Élément | PVE 9 | PBS 4 | PDM 1 |
|---|---|---|---|
| Port web | 8006 | **8007** | **8443** |
| Service web | `pveproxy` | `proxmox-backup-proxy` (User=`backup`) | `proxmox-datacenter-api` (User=`www-data`) |
| Service API | `pvedaemon`, `pvestatd` | `proxmox-backup` | `proxmox-datacenter-privileged-api` |
| Configuration | `/etc/pve` (_cluster FS_, FUSE) | `/etc/proxmox-backup` (local) | `/etc/proxmox-datacenter-manager` (local) |
| Données | `/var/lib/vz`, Ceph | `/var/lib/proxmox-backup` | `/var/lib/proxmox-datacenter-manager` |
| Journaux d'auth | `/var/log/pveproxy/access.log` | `/var/log/proxmox-backup/api/auth.log` | `/var/log/proxmox-datacenter-manager/api/auth.log` |
| Certificat TLS | `/etc/pve/local/pveproxy-ssl.pem` | `/etc/proxmox-backup/proxy.pem` + `proxy.key` | `/etc/proxmox-datacenter-manager/auth/api.pem` + `api.key` |
| Commande version | `pveversion` | `proxmox-backup-manager versions` | `dpkg-query -W proxmox-datacenter-manager` |
| Spécificité | cluster, Ceph, VM/LXC | **dédup, chiffrement, 3-2-1, ransomware** | **remotes, tokens d'accès, vue multi-sites** |

Conséquences directes pour le durcissement :

* **Aucun durcissement PVE ne peut être appliqué tel quel** : `apply-homesec-core.sh`
  référence `/etc/pve`, `pve-firewall`, `pveproxy` et des privilèges Ceph.
* PBS et PDM partagent le **même socle Debian 13** : CIS Debian 13 et ANSSI
  BP-028 s'appliquent sans changement. Seuls les blocs « produit » diffèrent.
* PDM peut **cohabiter avec PVE** sur le même hôte (`proxmox3` dans ce lab) :
  la détection automatique privilégie PVE, il faut donc `--product pdm`.
* PBS s'installe sur un hôte PVE uniquement en purgeant `proxmox-ve` après
  avoir créé `/please-remove-proxmox-ve` ; il reste alors des unités systemd
  orphelines (`pve-daily-update.timer`) — voir §5.

### Permissions de configuration retenues (observées sur les installations réelles)

```
PBS : /etc/proxmox-backup                0700 backup:backup
      /etc/proxmox-backup/authkey.key    0600 root:root
      /etc/proxmox-backup/{proxy.key,proxy.pem,csrf.key,domains.cfg} 0640 root:backup
PDM : /etc/proxmox-datacenter-manager    1770 root:www-data
      …/auth/authkey.key                0600 root:root
      …/auth/{api.key,api.pem}          0640 root:www-data
      …/access/domains.cfg              0640 root:www-data
      …/remotes.cfg                     0600 root:www-data
```

---

## 2. Solutions de durcissement disponibles

### 2.1 Documentation officielle Proxmox

* **PBS** — `storage.html#ransomware-protection-recovery` : protection intégrée
  (chunks immuables, namespaces, verrouillage des groupes), règle 3-2-1,
  gestion restrictive des utilisateurs, détection de ransomware, sauvegardes
  chiffrées côté client, `verify` / `prune` / GC planifiés, ACME et certificats
  personnalisés (`sysadmin.html#certificate-management`).
* **PBS** — `user-management.html` : realms PAM / pbs auth server / LDAP / AD,
  jetons API, 2FA (yubico, TOTP, WebAuthn), rôles et privilèges par namespace.
* **PDM** — `access-control.html` : mêmes primitives (utilisateurs, jetons,
  rôles, 2FA) pour l'interface multi-sites ; `remotes.html` : credentials des
  remotes PVE/PBS et vérification des empreintes de certificats.
* **PDM** — `sysadmin.html#service-daemons` : séparation entre
  `proxmox-datacenter-api` (public) et `proxmox-datacenter-privileged-api`
  (opérations sensibles, `www-data`).
* Les deux : **SecureApt**, dépôts `no-subscription` / `enterprise`,
  `proxmox-boot-tool`, Secure Boot, ACME.

Ce que la documentation éditeur **ne fournit pas** : un profil CIS/ANSSI appliqué
au système (pam_faillock, auditd, SSH durci, umask, montages), ni un outil de
mesure avant/après, ni de tests de non-régression fonctionnelle. C'est précisément
le vide comblé par ce lab.

### 2.2 Guides et références externes

| Référence | Couverture | Limite pour PBS/PDM |
|---|---|---|
| **CIS Debian 13 Benchmark** | noyau, fichiers, SSH, PAM, journald, cron, AppArmor | générique, aucune règle produit |
| **ANSSI BP-028** (niveaux M/I/R/E) | mises à jour, intégrité, journalisation, cloisonnement | pensé pour PVE, pas de PBS/PDM |
| **Discrete/Wordpress PVE hardening guides** | SSH, firewall, 2FA | spécifiques à PVE |
| **fail2ban filter `proxmox`** (communauté) | `pveproxy` uniquement | ne reconnaît pas le format de log PBS/PDM |
| **Projects `pve-hardening` GitHub** | scripts PVE | cassent sur `/etc/pve` absent |

Le format de journal d'authentification PBS 4 / PDM 1, vérifié expérimentalement
sur les deux VM, est :

```
2026-11-28T14:00:10+01:00: authentication failure; rhost=[::ffff:127.0.0.1]:48140 user=root@pam msg=authentication error - AUTH_ERR (7)
```

Aucun filtre fail2ban communautaire ne le couvre : le lab fournit donc deux
filtres dédiés (`proxmox-backup.conf`, `proxmox-datacenter.conf`).

---

## 3. Version adaptée retenue

### 3.1 Architecture multi-produits

```
scripts/pve_hardening/products.py    profils PVE / PBS / PDM + détection
        |
        +-- --product auto|pve|pbs|pdm
        |
        +-- audit  : audit-pve.sh  |  audit-pbs-pdm.sh  (PRODUCT=pbs|pdm)
        +-- apply  : scripts PVE    |  apply-pbs-pdm-core.sh (PRODUCT=pbs|pdm)
        +-- tests  : func-test-pve.sh | func-test-pbs-pdm.sh + func-test-os.sh
        +-- rollback : deharden-pve.sh | deharden-pbs-pdm.sh
```

* **PVE conserve ses scripts historiques** (166 contrôles, 0 régression) : aucun
  risque de casser la référence validée.
* **PBS et PDM partagent un seul script paramétré** : une seule base de code à
  maintenir, les différences étant limitées aux chemins, comptes de service,
  ports, noms de jails fail2ban et règles auditd.
* `run`, `harden`, `deharden` et les rapports sont **product-aware** ; les plans
  `anssi` et `ceph` restent réservés à PVE (ils référencent Ceph et `/etc/pve`).

### 3.2 Niveaux de durcissement (PBS/PDM)

| Niveau | Contenu |
|---|---|
| **1** | socle Debian 13 CIS L1 (modules noyau, core dumps, montages, cron, journald, SSH, PAM/faillock/pwquality, auditd, fail2ban web, mises à jour auto, permissions produit) |
| **2** | + umask 027, rkhunter, **nftables optionnel** (`ENABLE_NFT_FIREWALL=1`, politique DROP, SSH + port web autorisés) |
| **3** | + AIDE (intégrité), rsyslog (centralisation), cron.allow |
| **4** | + services inutiles désactivés, umask 077 pour root |

Choix deliberately conservateurs :

* **pas de coupure de SSH** : `PermitRootLogin no` global avec une exception
  `Match Address <MGMT_CIDR>` (`10.0.2.0/24` par défaut), et vérification
  `sshd -t` avant redémarrage ;
* **pas de pare-feu par défaut** : l'activation de nftables est **opt-in**, car
  un `DROP` mal calibré couperait l'accès à la console web ;
* **pas de modification des certificats** : le script vérifie la validité
  (> 30 jours) et la correspondance certificat/clé, mais laisse ACME ou
  l'administrateur remplacer le certificat ;
* **pas de changement des droits des données PBS** : les datastores restent
  pilotés par `proxmox-backup-manager`, seul le répertoire système est durci.

### 3.3 Garde-fous

* exige au moins une clé publique root avant toute modification (évite de
  se verrouiller hors de la machine) ;
* sauvegarde de chaque fichier dans `/root/hardening-backups/<horodatage>/`
  (`backups.tsv`, `modes.tsv`, `created.list`, `packages.before`) ;
* génère `/root/rollback-hardening.sh` ;
* `DRY_RUN=1` simule sans rien écrire (vérifié sur PBS et PDM) ;
* `sshd -t`, `systemctl is-active` et contrôle des paquets en fin d'exécution.

---

## 4. Validation sur déploiements réels

Méthode identique à PVE : `baseline → dry-run → apply → verify → deharden`,
avec tests fonctionnels avant/après.

| Produit | VM | Avant | Après | Régressions | Améliorations | Tests fonctionnels |
|---|---|---|---|---|---|---|
| **PBS 4.2.14-1** | `proxmox2` (:2223) | 40 PASS / 29 FAIL / 73 | **69 PASS / 0 FAIL** | **0** | **+29** | 20 PASS / 0 FAIL |
| **PDM 1.1.10** | `proxmox3` (:2224) | 67 PASS / 4 FAIL / 75 | **71 PASS / 0 FAIL** | **0** | **+4** | 0 échec |

Rapports générés : `reports/pbs-level2.md` / `.html`,
`reports/pdm-level2.md` / `.html`, `reports/pbs-deharden.md`.

Détails des écarts corrigés :

* PBS : montages `/tmp`, `/var/tmp`, `/dev/shm` ; cron, journald, auditd et la
  règle de surveillance de `/etc/proxmox-backup` ; SSH (perms, root, password,
  X11, AllowUsers, LogLevel…) ; PAM/faillock/pwquality ; AppArmor ; MAJ auto ;
  fail2ban web ; permissions de la configuration PBS.
* PDM : règle auditd sur `/etc/proxmox-datacenter-manager`, `LogLevel VERBOSE`,
  NTP/chrony, jail fail2ban protégeant le port 8443.

### 4.1 De-hardening

Le de-hardening a été exécuté réellement sur PBS :

* restauration des fichiers et des modes, suppression des fichiers créés ;
* désinstallation des paquets ajoutés (`sudo libpam-pwquality auditd fail2ban
  unattended-upgrades rkhunter`) et conservation des paquets pré-existants
  (`chrony`, `libpam-modules`) ;
* réouverture des services, rechargement `sysctl` et `auditd` ;
* retour de 69 PASS / 0 FAIL à 43 PASS / 26 FAIL (contre 40 / 29 initialement).

Trois contrôles restent PASS après rollback : les options de montage de
`/var/tmp` et `/dev/shm` (état noyau, restauré au **redémarrage** puisque
`/etc/fstab` est revenu à l'original) et `cracklib-runtime` (dépendance ajoutée
par `libpam-pwquality`, désormais incluse dans la liste de purge). Le rapport
de rollback indique explicitement que le redémarrage est recommandé.

---

## 5. Limites et points d'attention

1. **PXE/iPXE** : le guide [DEPLOIEMENT-PXE.md](DEPLOIEMENT-PXE.md) décrit le
   déploiement bare-metal ; la validation complète nécessite du matériel dédié
   et n'a pas pu être réalisée sur les VM VirtualBox du lab.
2. **Détection ambiguë** : PDM cohabite avec PVE — toujours préciser
   `--product pdm` pour cibler le manager.
3. **Horloge après restauration de snapshot** : une snapshot à chaud restaure
   l'heure de la VM. Il faut synchroniser l'horloge (`chronyc makestep`) avant
   de lancer un cycle, sinon les horodatages des rapports sont décalés et les
   jobs de sauvegarde PBS peuvent refuser des snapshots trop futurs.
4. **Unité systemd orpheline** : après conversion PVE → PBS,
   `pve-daily-update.timer` peut rester en état `failed not-found`. Les suites
   fonctionnelles ignorent désormais ces unités `not-found` ; un
   `systemctl daemon-reload && systemctl reset-failed` nettoie l'état.
5. **Chrony 4.8 (bpo13)** : `Type=notify` échoue avec
   `Could not send notification to $NOTIFY_SOCKET` dans certaines VM. Le
   durcisseur applique alors un drop-in `Type=simple`, puis replie sur
   `systemd-timesyncd` si nécessaire ; le de-hardening le retire.
6. **Ce que le lab ne remplace pas** : la configuration applicative métier
   (comptes, rôles, namespaces PBS, remotes PDM, 2FA, chiffrement des
   sauvegardes, ACME, stratégie 3-2-1) reste à faire côté administrateur. Le
   lab durcit l'hôte et vérifie que le produit continue de fonctionner.

---

## 6. Références

* Proxmox Backup Server documentation 4.2.14 — https://pbs.proxmox.com/docs/
* Proxmox Datacenter Manager documentation 1.1.10 — https://pdm.proxmox.com/docs/
* CIS Debian Linux 13 Benchmark — https://www.cisecurity.org/benchmark/debian_linux
* ANSSI BP-028 « Recommandations de sécurité pour les systèmes Linux » —
  https://www.ssi.gouv.fr/guide/bp-028/
* Guidelines for the Selection of Security Controls (ANSSI) —
  https://www.ssi.gouv.fr/
