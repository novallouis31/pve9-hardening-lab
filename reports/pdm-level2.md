# Comparatif de hardening - Proxmox Datacenter Manager 1

- **Avant** : `artifacts\cycle-pdm-final\baseline-20261128-154346`
- **Apres** : `artifacts\cycle-pdm-final\after-20261128-161020`
- **Genere le** : 2026-11-28 16:10:33

## Synthese

| Indicateur | Avant | Apres | Delta |
|---|---:|---:|---:|
| Controles conformes (PASS) | 68 | 72 | +4 |
| Controles en echec (FAIL) | 4 | 0 | (-4) |
| Regressions | - | 0 | |
| Ameliorations | - | 4 | |
| Tests fonctionnels PASS | 63 | 69 | +6 |
| Regressions fonctionnelles | - | 0 | |
| Tests fonctionnels Proxmox (PASS / total) | 17 / 20 | 20 / 20 | +3 |
| Tests fonctionnels Proxmox (FAIL) | - | 0 | |
| Tests fonctionnels OS (PASS / total) | 46 / 49 | 49 / 49 | +3 |
| Tests fonctionnels OS (FAIL) | - | 0 | |

## Ameliorations

| Controle | Avant | Apres | Detail |
|---|---|---|---|
| `PDM.AUDITD.WATCH` | FAIL | PASS | regles d'audit sur /etc/proxmox-datacenter-manager |
| `OS.SSHD.LOGLEVEL` | FAIL | PASS | LogLevel=VERBOSE |
| `OS.NTP` | FAIL | PASS | service de synchronisation temps present |
| `PDM.F2B.JAIL` | FAIL | PASS | fail2ban protege l'interface web PDM |

## Conformite par perimetre de guide

| Perimetre | Controles | PASS avant | PASS apres | Delta | Echecs restants | Conformite apres |
|---|---|---|---|---|---|---|
| PDM 1 | 23 | 18 | 20 | 2 | 0 | 100 % |
| Socle OS Debian 13 | 52 | 49 | 51 | 2 | 0 | 100 % |

## Recapitulatif complet - tous les controles

| # | Controle | Avant | Apres | Evolution | Detail (apres) |
|---|---|---|---|---|---|
| 1 | `OS.APPARMOR.ACTIVE` | PASS | PASS | inchange | apparmor actif |
| 2 | `OS.AUDITD.ACTIVE` | PASS | PASS | inchange | auditd actif |
| 3 | `OS.COREDUMP.LIMITS` | PASS | PASS | inchange | limite core dumps a 0 |
| 4 | `OS.COREDUMP.SYSCALL` | PASS | PASS | inchange | fs.suid_dumpable=0 |
| 5 | `OS.CRON.CRONTAB` | PASS | PASS | inchange | /etc/crontab en 600 |
| 6 | `OS.CRON.DIR.cron.d` | PASS | PASS | inchange | /etc/cron.d en 700 |
| 7 | `OS.CRON.DIR.cron.daily` | PASS | PASS | inchange | /etc/cron.daily en 700 |
| 8 | `OS.CRON.DIR.cron.hourly` | PASS | PASS | inchange | /etc/cron.hourly en 700 |
| 9 | `OS.CRON.DIR.cron.monthly` | PASS | PASS | inchange | /etc/cron.monthly en 700 |
| 10 | `OS.CRON.DIR.cron.weekly` | PASS | PASS | inchange | /etc/cron.weekly en 700 |
| 11 | `OS.JOURNALD.Compress` | PASS | PASS | inchange | Compress=yes |
| 12 | `OS.JOURNALD.Storage` | PASS | PASS | inchange | Storage=persistent |
| 13 | `OS.MOD.cramfs` | PASS | PASS | inchange | module cramfs neutralise |
| 14 | `OS.MOD.freevxfs` | PASS | PASS | inchange | module freevxfs neutralise |
| 15 | `OS.MOD.hfs` | PASS | PASS | inchange | module hfs neutralise |
| 16 | `OS.MOD.hfsplus` | PASS | PASS | inchange | module hfsplus neutralise |
| 17 | `OS.MOD.jffs2` | PASS | PASS | inchange | module jffs2 neutralise |
| 18 | `OS.MOUNT._dev_shm` | PASS | PASS | inchange | /dev/shm opts=rw,nosuid,nodev,noexec,size=524288k,inode64 |
| 19 | `OS.MOUNT._tmp` | PASS | PASS | inchange | /tmp opts=rw,nosuid,nodev,noexec,relatime,size=524288k,nr_inodes=1048576,inode64 |
| 20 | `OS.MOUNT._var_tmp` | PASS | PASS | inchange | /var/tmp opts=rw,nosuid,nodev,noexec,relatime,size=524288k,inode64 |
| 21 | `OS.NETMOD.atm` | PASS | PASS | inchange | module atm neutralise |
| 22 | `OS.NETMOD.can` | PASS | PASS | inchange | module can neutralise |
| 23 | `OS.NETMOD.dccp` | PASS | PASS | inchange | module dccp neutralise |
| 24 | `OS.NETMOD.rds` | PASS | PASS | inchange | module rds neutralise |
| 25 | `OS.NETMOD.sctp` | PASS | PASS | inchange | module sctp neutralise |
| 26 | `OS.NETMOD.tipc` | PASS | PASS | inchange | module tipc neutralise |
| 27 | `OS.NTP` | FAIL | PASS | amelioration | service de synchronisation temps present |
| 28 | `OS.PAM.FAILLOCK` | PASS | PASS | inchange | pam_faillock configure |
| 29 | `OS.PAM.FAILLOCK.POLICY` | PASS | PASS | inchange | deny=5 |
| 30 | `OS.PAM.MINLEN` | PASS | PASS | inchange | minlen=14 |
| 31 | `OS.PAM.PWQUALITY` | PASS | PASS | inchange | libpam-pwquality / cracklib installe |
| 32 | `OS.RSYSLOG` | PASS | PASS | inchange | rsyslog actif |
| 33 | `OS.SSHD.ALLOWLIST` | PASS | PASS | inchange | AllowUsers=root AllowGroups=none |
| 34 | `OS.SSHD.CIPHERS` | PASS | PASS | inchange | ciphers sans algorithme faible |
| 35 | `OS.SSHD.CLIENTALIVE` | PASS | PASS | inchange | ClientAliveInterval=300 |
| 36 | `OS.SSHD.EMPTYPASS` | PASS | PASS | inchange | PermitEmptyPasswords=no |
| 37 | `OS.SSHD.GRACETIME` | PASS | PASS | inchange | LoginGraceTime=30 |
| 38 | `OS.SSHD.HOSTKEYS` | PASS | PASS | inchange | cles hote en 600 |
| 39 | `OS.SSHD.LOGLEVEL` | FAIL | PASS | amelioration | LogLevel=VERBOSE |
| 40 | `OS.SSHD.MAXAUTH` | PASS | PASS | inchange | MaxAuthTries=4 |
| 41 | `OS.SSHD.PASSWORDAUTH` | PASS | PASS | inchange | PasswordAuthentication=no |
| 42 | `OS.SSHD.PERMITROOT` | PASS | PASS | inchange | PermitRootLogin=no |
| 43 | `OS.SSHD.PERM.sshd_config` | PASS | PASS | inchange | /etc/ssh/sshd_config en 600 |
| 44 | `OS.SSHD.PERM.sshd_config.d` | PASS | PASS | inchange | /etc/ssh/sshd_config.d en 700 |
| 45 | `OS.SSHD.PUBKEY` | PASS | PASS | inchange | PubkeyAuthentication=yes |
| 46 | `OS.SSHD.X11` | PASS | PASS | inchange | X11Forwarding=no |
| 47 | `OS.UNATTENDED.ENABLED` | PASS | PASS | inchange | mises a jour automatiques activees |
| 48 | `OS.UNATTENDED.PKG` | PASS | PASS | inchange | unattended-upgrades installe |
| 49 | `PDM.AUDITD.WATCH` | FAIL | PASS | amelioration | regles d'audit sur /etc/proxmox-datacenter-manager |
| 50 | `PDM.AUTHKEY.KEY` | PASS | PASS | inchange | authkey.key en 600 |
| 51 | `PDM.CERT` | PASS | PASS | inchange | certificat valide > 30 jours |
| 52 | `PDM.CERT.KEYMATCH` | PASS | PASS | inchange | certificat et cle prives correspondent |
| 53 | `PDM.CONFIG.DIR` | PASS | PASS | inchange | /etc/proxmox-datacenter-manager en 1770 |
| 54 | `PDM.CONFIG.OWNER` | PASS | PASS | inchange | owner root:www-data |
| 55 | `PDM.DATA.DIR` | PASS | PASS | inchange | /var/lib/proxmox-datacenter-manager en 755 |
| 56 | `PDM.DIR.access` | PASS | PASS | inchange | access en 750 |
| 57 | `PDM.DIR.auth` | PASS | PASS | inchange | auth en 750 |
| 58 | `PDM.DOMAINS.CFG` | PASS | PASS | inchange | domains.cfg en 640 |
| 59 | `PDM.F2B.JAIL` | FAIL | PASS | amelioration | fail2ban protege l'interface web PDM |
| 60 | `PDM.F2B.PKG` | PASS | PASS | inchange | fail2ban installe |
| 61 | `PDM.FILE.access/acl.cfg` | NA | NA | inchange | access/acl.cfg absent |
| 62 | `PDM.FILE.access/shadow.json` | NA | NA | inchange | access/shadow.json absent |
| 63 | `PDM.FILE.auth/api.key` | PASS | PASS | inchange | auth/api.key en 640 |
| 64 | `PDM.FILE.auth/api.pem` | PASS | PASS | inchange | auth/api.pem en 640 |
| 65 | `PDM.FILE.auth/authkey.pub` | PASS | PASS | inchange | auth/authkey.pub en 640 |
| 66 | `PDM.FILE.auth/csrf.key` | PASS | PASS | inchange | auth/csrf.key en 640 |
| 67 | `PDM.FILE.remotes.cfg` | NA | NA | inchange | remotes.cfg absent |
| 68 | `PDM.LOG.API` | PASS | PASS | inchange | api en 700 |
| 69 | `PDM.PORT` | PASS | PASS | inchange | interface web en ecoute sur 8443 |
| 70 | `PDM.SVC.API` | PASS | PASS | inchange | proxmox-datacenter-privileged-api actif |
| 71 | `PDM.SVC.PROXY` | PASS | PASS | inchange | proxmox-datacenter-api actif |
| 72 | `SYS.01` | INFO | INFO | inchange | Debian=13 PDM=1.1.10 |
| 73 | `USR.EMPTY.PASS` | PASS | PASS | inchange | aucun compte sans mot de passe |
| 74 | `USR.SHADOW.PERM` | PASS | PASS | inchange | /etc/shadow en 640 |
| 75 | `USR.UID0` | PASS | PASS | inchange | un seul compte UID 0 |

## Tests fonctionnels - avant / apres durcissement

| # | Suite | Test | Statut avant | Statut apres | Evolution | Detail (apres) |
|---|---|---|---|---|---|---|
| 1 | Proxmox | `FT.API.JSON` | PASS | PASS | inchange | API JSON repond (HTTP 401) |
| 2 | Proxmox | `FT.AUDITD` | PASS | PASS | inchange | auditd actif |
| 3 | Proxmox | `FT.CERT.KEYMATCH` | PASS | PASS | inchange | certificat et cle prives correspondent |
| 4 | Proxmox | `FT.CERT.VALID` | PASS | PASS | inchange | certificat valide > 30 jours |
| 5 | Proxmox | `FT.CLI` | PASS | PASS | inchange | proxmox-datacenter-manager-admin present |
| 6 | Proxmox | `FT.CLI.PKG` | PASS | PASS | inchange | paquet proxmox-datacenter-manager installe |
| 7 | Proxmox | `FT.CONFIG.READ` | PASS | PASS | inchange | www-data peut lire api.pem |
| 8 | Proxmox | `FT.DATA.WRITE` | PASS | PASS | inchange | www-data peut ecrire dans /var/lib/proxmox-datacenter-manager |
| 9 | Proxmox | `FT.F2B` | PASS | PASS | inchange | fail2ban actif |
| 10 | Proxmox | `FT.F2B.JAIL` | FAIL | PASS | amelioration | jail PDM active |
| 11 | Proxmox | `FT.JOURNALD` | PASS | PASS | inchange | journald actif |
| 12 | Proxmox | `FT.LOG.AUTH` | PASS | PASS | inchange | journal d'authentification lisible |
| 13 | Proxmox | `FT.NTP` | NA | PASS | amelioration | synchronisation temps active |
| 14 | Proxmox | `FT.SSH.CONFIG` | PASS | PASS | inchange | configuration sshd valide |
| 15 | Proxmox | `FT.SSH.KEY` | PASS | PASS | inchange | cle publique presente pour root |
| 16 | Proxmox | `FT.SSH.SERVICE` | PASS | PASS | inchange | sshd actif |
| 17 | Proxmox | `FT.SVC.API` | PASS | PASS | inchange | proxmox-datacenter-privileged-api actif |
| 18 | Proxmox | `FT.SVC.PROXY` | PASS | PASS | inchange | proxmox-datacenter-api actif |
| 19 | Proxmox | `FT.SYSTEMD.FAILED` | FAIL | PASS | amelioration | aucune unite systemd en echec |
| 20 | Proxmox | `FT.WEB.HTTPS` | PASS | PASS | inchange | interface web HTTP 200 sur 8443 |
| 21 | OS | `OS.APPARMOR.LOADED` | PASS | PASS | inchange | 119 profil(s) AppArmor charges |
| 22 | OS | `OS.APPARMOR.MODULE` | PASS | PASS | inchange | module AppArmor charge dans le noyau |
| 23 | OS | `OS.APT.CHECK` | PASS | PASS | inchange | apt-get check : dependances coherentes |
| 24 | OS | `OS.APT.UPDATE` | FAIL | PASS | amelioration | apt-get update operationnel (depots joignables) |
| 25 | OS | `OS.CRON.ALLOW` | PASS | PASS | inchange | aucune restriction /etc/cron.allow pour root |
| 26 | OS | `OS.CRON.CRONTAB` | PASS | PASS | inchange | commande crontab operationnelle |
| 27 | OS | `OS.CRON.DAEMON` | PASS | PASS | inchange | cron actif |
| 28 | OS | `OS.DPKG.CONSISTENT` | PASS | PASS | inchange | aucun paquet en configuration incomplete |
| 29 | OS | `OS.FS.DISK` | PASS | PASS | inchange | espace disque racine : 25% utilise |
| 30 | OS | `OS.FS.INODES` | PASS | PASS | inchange | inodes racine : 6% utilise |
| 31 | OS | `OS.FS.MOUNT` | PASS | PASS | inchange | commande mount operationnelle |
| 32 | OS | `OS.FS.OPTIONS._dev_shm` | PASS | PASS | inchange | /dev/shm options=rw,nosuid,nodev,noexec,size=524288k,inode64 |
| 33 | OS | `OS.FS.OPTIONS._tmp` | PASS | PASS | inchange | /tmp options=rw,nosuid,nodev,noexec,relatime,size=524288k,nr_inodes=1048576,inode64 |
| 34 | OS | `OS.FS.OPTIONS._var_tmp` | PASS | PASS | inchange | /var/tmp options=rw,nosuid,nodev,noexec,relatime,size=524288k,inode64 |
| 35 | OS | `OS.FS.TMP` | PASS | PASS | inchange | /tmp accessible en ecriture |
| 36 | OS | `OS.FS.WRITABLE` | PASS | PASS | inchange | racine accessible en ecriture |
| 37 | OS | `OS.KERNEL.MODULES` | PASS | PASS | inchange | 101 module(s) charge(s) |
| 38 | OS | `OS.KERNEL.PROC` | PASS | PASS | inchange | /proc/sys accessible en lecture |
| 39 | OS | `OS.LIMITS.COREDUMP` | PASS | PASS | inchange | core dump desactive (ulimit -c = 0) |
| 40 | OS | `OS.LIMITS.NOFILE` | PASS | PASS | inchange | ulimit -n = 1024 |
| 41 | OS | `OS.LOCALE` | PASS | PASS | inchange | locale operationnelle (LANG=en_US.UTF-8) |
| 42 | OS | `OS.LOG.AUDITD` | PASS | PASS | inchange | auditd actif |
| 43 | OS | `OS.LOG.JOURNALD.READ` | PASS | PASS | inchange | journald actif et lisible |
| 44 | OS | `OS.LOG.RSYSLOG` | PASS | PASS | inchange | rsyslog actif |
| 45 | OS | `OS.NET.DNS` | PASS | PASS | inchange | resolution DNS operationnelle |
| 46 | OS | `OS.NET.LOOPBACK` | PASS | PASS | inchange | interface loopback active |
| 47 | OS | `OS.NET.PINGLOCAL` | PASS | PASS | inchange | 127.0.0.1 joignable |
| 48 | OS | `OS.NET.ROUTE` | PASS | PASS | inchange | default via 10.0.2.2 dev vmbr0 proto kernel onlink |
| 49 | OS | `OS.PAM.CHAINS` | PASS | PASS | inchange | chaines PAM communes presentes |
| 50 | OS | `OS.SUDO.WORK` | PASS | PASS | inchange | sudo operationnel (acces root sans mot de passe) |
| 51 | OS | `OS.SVC.systemd-journald` | PASS | PASS | inchange | systemd-journald actif |
| 52 | OS | `OS.SVC.systemd-logind` | PASS | PASS | inchange | systemd-logind actif |
| 53 | OS | `OS.SVC.TIMESYNC` | WARN | PASS | amelioration | chrony actif (service de synchronisation horaire) |
| 54 | OS | `OS.SYSCTL.CONFFILES` | PASS | PASS | inchange | 4 fichier(s) de configuration sysctl |
| 55 | OS | `OS.SYSCTL.FS_PROTECTED_SYMLINKS` | PASS | PASS | inchange | fs.protected_symlinks=1 |
| 56 | OS | `OS.SYSCTL.FS_SUID_DUMPABLE` | PASS | PASS | inchange | fs.suid_dumpable=0 |
| 57 | OS | `OS.SYSCTL.KERNEL_DMESG_RESTRICT` | PASS | PASS | inchange | kernel.dmesg_restrict=1 |
| 58 | OS | `OS.SYSCTL.KERNEL_RANDOMIZE_VA_SPACE` | PASS | PASS | inchange | kernel.randomize_va_space=2 |
| 59 | OS | `OS.SYSCTL.KERNEL_YAMA_PTRACE_SCOPE` | PASS | PASS | inchange | kernel.yama.ptrace_scope=2 |
| 60 | OS | `OS.SYSCTL.NET_IPV4_CONF_ALL_ACCEPT_REDIRECTS` | PASS | PASS | inchange | net.ipv4.conf.all.accept_redirects=0 |
| 61 | OS | `OS.SYSCTL.NET_IPV4_ICMP_ECHO_IGNORE_BROADCASTS` | PASS | PASS | inchange | net.ipv4.icmp_echo_ignore_broadcasts=1 |
| 62 | OS | `OS.SYSCTL.NET_IPV4_TCP_SYNCOOKIES` | PASS | PASS | inchange | net.ipv4.tcp_syncookies=1 |
| 63 | OS | `OS.SYSTEMD.NOFAILED` | WARN | PASS | amelioration | aucune unite systemd en echec |
| 64 | OS | `OS.SYSTEMD.STATE` | PASS | PASS | inchange | systeme en etat 'running' |
| 65 | OS | `OS.TIME.CLOCK` | PASS | PASS | inchange | date operationnelle (2026-11-28T16:10:26+01:00) |
| 66 | OS | `OS.TIME.SYNC` | PASS | PASS | inchange | horloge synchronisee (NTP) |
| 67 | OS | `OS.TIMEZONE` | PASS | PASS | inchange | fuseau horaire : Europe/Paris |
| 68 | OS | `OS.USER.NONROOT` | PASS | PASS | inchange | 1 compte(s) utilisateur(s) avec shell interactif |
| 69 | OS | `OS.USER.ROOT` | PASS | PASS | inchange | compte root present |

## Tests fonctionnels - synthese par suite (non-regression)

| Suite | Tests | PASS av. | PASS ap. | FAIL av. | FAIL ap. | WARN av. | WARN ap. | NA av. | NA ap. | Regression | Controle somme |
|---|---|---|---|---|---|---|---|---|---|---|---|
| Proxmox | 20 | 17 | 20 | 2 | 0 | 0 | 0 | 1 | 0 | 0 | OK (20/20) |
| OS | 49 | 46 | 49 | 1 | 0 | 2 | 0 | 0 | 0 | 0 | OK (49/49) |
| TOTAL | 69 | 63 | 69 | 3 | 0 | 2 | 0 | 1 | 0 | 0 | av.=69/69 ap.=69/69 OK |

## Tests fonctionnels - tests non conformes (WARN / NA) documentes

| # | Suite | Test | Statut avant | Statut apres | Detail (apres) |
|---|---|---|---|---|---|
| 1 | Proxmox | `FT.F2B.JAIL` | FAIL | PASS | jail PDM active |
| 2 | Proxmox | `FT.NTP` | NA | PASS | synchronisation temps active |
| 3 | Proxmox | `FT.SYSTEMD.FAILED` | FAIL | PASS | aucune unite systemd en echec |
| 4 | OS | `OS.APT.UPDATE` | FAIL | PASS | apt-get update operationnel (depots joignables) |
| 5 | OS | `OS.SVC.TIMESYNC` | WARN | PASS | chrony actif (service de synchronisation horaire) |
| 6 | OS | `OS.SYSTEMD.NOFAILED` | WARN | PASS | aucune unite systemd en echec |
