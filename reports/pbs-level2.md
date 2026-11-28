# Comparatif de hardening - Proxmox Backup Server 4

- **Avant** : `artifacts\cycle-pbs-final\baseline-20261128-161335`
- **Apres** : `artifacts\cycle-pbs-final\after-20261128-161544`
- **Genere le** : 2026-11-28 16:15:51

## Synthese

| Indicateur | Avant | Apres | Delta |
|---|---:|---:|---:|
| Controles conformes (PASS) | 41 | 70 | +29 |
| Controles en echec (FAIL) | 29 | 0 | (-29) |
| Regressions | - | 0 | |
| Ameliorations | - | 29 | |
| Tests fonctionnels PASS | 57 | 67 | +10 |
| Regressions fonctionnelles | - | 0 | |
| Tests fonctionnels Proxmox (PASS / total) | 16 / 20 | 20 / 20 | +4 |
| Tests fonctionnels Proxmox (FAIL) | - | 0 | |
| Tests fonctionnels OS (PASS / total) | 41 / 49 | 47 / 49 | +6 |
| Tests fonctionnels OS (FAIL) | - | 0 | |

## Ameliorations

| Controle | Avant | Apres | Detail |
|---|---|---|---|
| `OS.MOUNT._var_tmp` | FAIL | PASS | /var/tmp opts=rw,nosuid,nodev,noexec,relatime,size=524288k,inode64 |
| `OS.MOUNT._dev_shm` | FAIL | PASS | /dev/shm opts=rw,nosuid,nodev,noexec,size=524288k,inode64 |
| `OS.CRON.CRONTAB` | FAIL | PASS | /etc/crontab en 600 |
| `OS.CRON.DIR.cron.daily` | FAIL | PASS | /etc/cron.daily en 700 |
| `OS.CRON.DIR.cron.hourly` | FAIL | PASS | /etc/cron.hourly en 700 |
| `OS.CRON.DIR.cron.weekly` | FAIL | PASS | /etc/cron.weekly en 700 |
| `OS.CRON.DIR.cron.monthly` | FAIL | PASS | /etc/cron.monthly en 700 |
| `OS.CRON.DIR.cron.d` | FAIL | PASS | /etc/cron.d en 700 |
| `OS.JOURNALD.Storage` | FAIL | PASS | Storage=persistent |
| `OS.JOURNALD.Compress` | FAIL | PASS | Compress=yes |
| `OS.AUDITD.ACTIVE` | FAIL | PASS | auditd actif |
| `PBS.AUDITD.WATCH` | FAIL | PASS | regles d'audit sur /etc/proxmox-backup |
| `OS.SSHD.PERM.sshd_config` | FAIL | PASS | /etc/ssh/sshd_config en 600 |
| `OS.SSHD.PERM.sshd_config.d` | FAIL | PASS | /etc/ssh/sshd_config.d en 700 |
| `OS.SSHD.PERMITROOT` | FAIL | PASS | PermitRootLogin=no |
| `OS.SSHD.PASSWORDAUTH` | FAIL | PASS | PasswordAuthentication=no |
| `OS.SSHD.X11` | FAIL | PASS | X11Forwarding=no |
| `OS.SSHD.GRACETIME` | FAIL | PASS | LoginGraceTime=30 |
| `OS.SSHD.ALLOWLIST` | FAIL | PASS | AllowUsers=root AllowGroups=none |
| `OS.SSHD.CLIENTALIVE` | FAIL | PASS | ClientAliveInterval=300 |
| `OS.SSHD.LOGLEVEL` | FAIL | PASS | LogLevel=VERBOSE |
| `OS.PAM.FAILLOCK` | FAIL | PASS | pam_faillock configure |
| `OS.PAM.FAILLOCK.POLICY` | FAIL | PASS | deny=5 |
| `OS.PAM.PWQUALITY` | FAIL | PASS | libpam-pwquality / cracklib installe |
| `OS.PAM.MINLEN` | FAIL | PASS | minlen=14 |
| `OS.UNATTENDED.PKG` | FAIL | PASS | unattended-upgrades installe |
| `OS.UNATTENDED.ENABLED` | FAIL | PASS | mises a jour automatiques activees |
| `PBS.F2B.PKG` | FAIL | PASS | fail2ban installe |
| `PBS.F2B.JAIL` | FAIL | PASS | fail2ban protege l'interface web PBS |

## Conformite par perimetre de guide

| Perimetre | Controles | PASS avant | PASS apres | Delta | Echecs restants | Conformite apres |
|---|---|---|---|---|---|---|
| PBS 4 | 21 | 16 | 19 | 3 | 0 | 100 % |
| Socle OS Debian 13 | 52 | 24 | 50 | 26 | 0 | 100 % |

## Recapitulatif complet - tous les controles

| # | Controle | Avant | Apres | Evolution | Detail (apres) |
|---|---|---|---|---|---|
| 1 | `OS.APPARMOR.ACTIVE` | PASS | PASS | inchange | apparmor actif |
| 2 | `OS.AUDITD.ACTIVE` | FAIL | PASS | amelioration | auditd actif |
| 3 | `OS.COREDUMP.LIMITS` | PASS | PASS | inchange | limite core dumps a 0 |
| 4 | `OS.COREDUMP.SYSCALL` | PASS | PASS | inchange | fs.suid_dumpable=0 |
| 5 | `OS.CRON.CRONTAB` | FAIL | PASS | amelioration | /etc/crontab en 600 |
| 6 | `OS.CRON.DIR.cron.d` | FAIL | PASS | amelioration | /etc/cron.d en 700 |
| 7 | `OS.CRON.DIR.cron.daily` | FAIL | PASS | amelioration | /etc/cron.daily en 700 |
| 8 | `OS.CRON.DIR.cron.hourly` | FAIL | PASS | amelioration | /etc/cron.hourly en 700 |
| 9 | `OS.CRON.DIR.cron.monthly` | FAIL | PASS | amelioration | /etc/cron.monthly en 700 |
| 10 | `OS.CRON.DIR.cron.weekly` | FAIL | PASS | amelioration | /etc/cron.weekly en 700 |
| 11 | `OS.JOURNALD.Compress` | FAIL | PASS | amelioration | Compress=yes |
| 12 | `OS.JOURNALD.Storage` | FAIL | PASS | amelioration | Storage=persistent |
| 13 | `OS.MOD.cramfs` | PASS | PASS | inchange | module cramfs neutralise |
| 14 | `OS.MOD.freevxfs` | PASS | PASS | inchange | module freevxfs neutralise |
| 15 | `OS.MOD.hfs` | PASS | PASS | inchange | module hfs neutralise |
| 16 | `OS.MOD.hfsplus` | PASS | PASS | inchange | module hfsplus neutralise |
| 17 | `OS.MOD.jffs2` | PASS | PASS | inchange | module jffs2 neutralise |
| 18 | `OS.MOUNT._dev_shm` | FAIL | PASS | amelioration | /dev/shm opts=rw,nosuid,nodev,noexec,size=524288k,inode64 |
| 19 | `OS.MOUNT._tmp` | PASS | PASS | inchange | /tmp opts=rw,nosuid,nodev,noexec,size=524288k,nr_inodes=1048576,inode64 |
| 20 | `OS.MOUNT._var_tmp` | FAIL | PASS | amelioration | /var/tmp opts=rw,nosuid,nodev,noexec,relatime,size=524288k,inode64 |
| 21 | `OS.NETMOD.atm` | PASS | PASS | inchange | module atm neutralise |
| 22 | `OS.NETMOD.can` | PASS | PASS | inchange | module can neutralise |
| 23 | `OS.NETMOD.dccp` | PASS | PASS | inchange | module dccp neutralise |
| 24 | `OS.NETMOD.rds` | PASS | PASS | inchange | module rds neutralise |
| 25 | `OS.NETMOD.sctp` | PASS | PASS | inchange | module sctp neutralise |
| 26 | `OS.NETMOD.tipc` | PASS | PASS | inchange | module tipc neutralise |
| 27 | `OS.NTP` | PASS | PASS | inchange | service de synchronisation temps present |
| 28 | `OS.PAM.FAILLOCK` | FAIL | PASS | amelioration | pam_faillock configure |
| 29 | `OS.PAM.FAILLOCK.POLICY` | FAIL | PASS | amelioration | deny=5 |
| 30 | `OS.PAM.MINLEN` | FAIL | PASS | amelioration | minlen=14 |
| 31 | `OS.PAM.PWQUALITY` | FAIL | PASS | amelioration | libpam-pwquality / cracklib installe |
| 32 | `OS.RSYSLOG` | INFO | INFO | inchange | rsyslog inactif (logs locaux uniquement) |
| 33 | `OS.SSHD.ALLOWLIST` | FAIL | PASS | amelioration | AllowUsers=root AllowGroups=none |
| 34 | `OS.SSHD.CIPHERS` | PASS | PASS | inchange | ciphers sans algorithme faible |
| 35 | `OS.SSHD.CLIENTALIVE` | FAIL | PASS | amelioration | ClientAliveInterval=300 |
| 36 | `OS.SSHD.EMPTYPASS` | PASS | PASS | inchange | PermitEmptyPasswords=no |
| 37 | `OS.SSHD.GRACETIME` | FAIL | PASS | amelioration | LoginGraceTime=30 |
| 38 | `OS.SSHD.HOSTKEYS` | PASS | PASS | inchange | cles hote en 600 |
| 39 | `OS.SSHD.LOGLEVEL` | FAIL | PASS | amelioration | LogLevel=VERBOSE |
| 40 | `OS.SSHD.MAXAUTH` | PASS | PASS | inchange | MaxAuthTries=4 |
| 41 | `OS.SSHD.PASSWORDAUTH` | FAIL | PASS | amelioration | PasswordAuthentication=no |
| 42 | `OS.SSHD.PERMITROOT` | FAIL | PASS | amelioration | PermitRootLogin=no |
| 43 | `OS.SSHD.PERM.sshd_config` | FAIL | PASS | amelioration | /etc/ssh/sshd_config en 600 |
| 44 | `OS.SSHD.PERM.sshd_config.d` | FAIL | PASS | amelioration | /etc/ssh/sshd_config.d en 700 |
| 45 | `OS.SSHD.PUBKEY` | PASS | PASS | inchange | PubkeyAuthentication=yes |
| 46 | `OS.SSHD.X11` | FAIL | PASS | amelioration | X11Forwarding=no |
| 47 | `OS.UNATTENDED.ENABLED` | FAIL | PASS | amelioration | mises a jour automatiques activees |
| 48 | `OS.UNATTENDED.PKG` | FAIL | PASS | amelioration | unattended-upgrades installe |
| 49 | `PBS.ACME.DIR` | PASS | PASS | inchange | acme en 700 |
| 50 | `PBS.API.TOKENS` | INFO | INFO | inchange | 0 token(s) API dans user.cfg |
| 51 | `PBS.AUDITD.WATCH` | FAIL | PASS | amelioration | regles d'audit sur /etc/proxmox-backup |
| 52 | `PBS.AUTHKEY.KEY` | PASS | PASS | inchange | authkey.key en 600 |
| 53 | `PBS.CERT` | PASS | PASS | inchange | certificat valide > 30 jours |
| 54 | `PBS.CERT.KEYMATCH` | PASS | PASS | inchange | certificat et cle prives correspondent |
| 55 | `PBS.CONFIG.DIR` | PASS | PASS | inchange | /etc/proxmox-backup en 700 |
| 56 | `PBS.CONFIG.OWNER` | PASS | PASS | inchange | owner backup:backup |
| 57 | `PBS.DATA.DIR` | PASS | PASS | inchange | /var/lib/proxmox-backup en 755 |
| 58 | `PBS.F2B.JAIL` | FAIL | PASS | amelioration | fail2ban protege l'interface web PBS |
| 59 | `PBS.F2B.PKG` | FAIL | PASS | amelioration | fail2ban installe |
| 60 | `PBS.FILE.authkey.pub` | PASS | PASS | inchange | authkey.pub en 640 |
| 61 | `PBS.FILE.csrf.key` | PASS | PASS | inchange | csrf.key en 640 |
| 62 | `PBS.FILE.domains.cfg` | PASS | PASS | inchange | domains.cfg en 640 |
| 63 | `PBS.FILE.proxy.key` | PASS | PASS | inchange | proxy.key en 640 |
| 64 | `PBS.FILE.proxy.pem` | PASS | PASS | inchange | proxy.pem en 640 |
| 65 | `PBS.LOG.API` | PASS | PASS | inchange | api en 700 |
| 66 | `PBS.PORT` | PASS | PASS | inchange | interface web en ecoute sur 8007 |
| 67 | `PBS.SVC.API` | PASS | PASS | inchange | proxmox-backup actif |
| 68 | `PBS.SVC.PROXY` | PASS | PASS | inchange | proxmox-backup-proxy actif |
| 69 | `PBS.TOKEN.SHADOW` | NA | NA | inchange | aucun token API |
| 70 | `SYS.01` | INFO | INFO | inchange | Debian=13 PBS=proxmox-backup-server 4.2.14-1 running version: 4.2.14 |
| 71 | `USR.EMPTY.PASS` | PASS | PASS | inchange | aucun compte sans mot de passe |
| 72 | `USR.SHADOW.PERM` | PASS | PASS | inchange | /etc/shadow en 640 |
| 73 | `USR.UID0` | PASS | PASS | inchange | un seul compte UID 0 |

## Tests fonctionnels - avant / apres durcissement

| # | Suite | Test | Statut avant | Statut apres | Evolution | Detail (apres) |
|---|---|---|---|---|---|---|
| 1 | Proxmox | `FT.API.JSON` | PASS | PASS | inchange | API JSON repond (HTTP 401) |
| 2 | Proxmox | `FT.AUDITD` | NA | PASS | amelioration | auditd actif |
| 3 | Proxmox | `FT.CERT.KEYMATCH` | PASS | PASS | inchange | certificat et cle prives correspondent |
| 4 | Proxmox | `FT.CERT.VALID` | PASS | PASS | inchange | certificat valide > 30 jours |
| 5 | Proxmox | `FT.CLI` | PASS | PASS | inchange | proxmox-backup-manager fonctionne |
| 6 | Proxmox | `FT.CLI.DATASTORE` | PASS | PASS | inchange | liste des datastores accessible |
| 7 | Proxmox | `FT.CONFIG.READ` | PASS | PASS | inchange | backup peut lire proxy.pem |
| 8 | Proxmox | `FT.DATA.WRITE` | PASS | PASS | inchange | backup peut ecrire dans /var/lib/proxmox-backup |
| 9 | Proxmox | `FT.F2B` | NA | PASS | amelioration | fail2ban actif |
| 10 | Proxmox | `FT.F2B.JAIL` | NA | PASS | amelioration | jail PBS active |
| 11 | Proxmox | `FT.JOURNALD` | PASS | PASS | inchange | journald actif |
| 12 | Proxmox | `FT.LOG.AUTH` | PASS | PASS | inchange | journal d'authentification lisible |
| 13 | Proxmox | `FT.NTP` | PASS | PASS | inchange | synchronisation temps active |
| 14 | Proxmox | `FT.SSH.CONFIG` | PASS | PASS | inchange | configuration sshd valide |
| 15 | Proxmox | `FT.SSH.KEY` | PASS | PASS | inchange | cle publique presente pour root |
| 16 | Proxmox | `FT.SSH.SERVICE` | PASS | PASS | inchange | sshd actif |
| 17 | Proxmox | `FT.SVC.API` | PASS | PASS | inchange | proxmox-backup actif |
| 18 | Proxmox | `FT.SVC.PROXY` | PASS | PASS | inchange | proxmox-backup-proxy actif |
| 19 | Proxmox | `FT.SYSTEMD.FAILED` | FAIL | PASS | amelioration | aucune unite systemd en echec |
| 20 | Proxmox | `FT.WEB.HTTPS` | PASS | PASS | inchange | interface web HTTP 200 sur 8007 |
| 21 | OS | `OS.APPARMOR.LOADED` | PASS | PASS | inchange | 119 profil(s) AppArmor charges |
| 22 | OS | `OS.APPARMOR.MODULE` | PASS | PASS | inchange | module AppArmor charge dans le noyau |
| 23 | OS | `OS.APT.CHECK` | PASS | PASS | inchange | apt-get check : dependances coherentes |
| 24 | OS | `OS.APT.UPDATE` | PASS | PASS | inchange | apt-get update operationnel (depots joignables) |
| 25 | OS | `OS.CRON.ALLOW` | PASS | PASS | inchange | aucune restriction /etc/cron.allow pour root |
| 26 | OS | `OS.CRON.CRONTAB` | PASS | PASS | inchange | commande crontab operationnelle |
| 27 | OS | `OS.CRON.DAEMON` | PASS | PASS | inchange | cron actif |
| 28 | OS | `OS.DPKG.CONSISTENT` | PASS | PASS | inchange | aucun paquet en configuration incomplete |
| 29 | OS | `OS.FS.DISK` | PASS | PASS | inchange | espace disque racine : 19% utilise |
| 30 | OS | `OS.FS.INODES` | PASS | PASS | inchange | inodes racine : 5% utilise |
| 31 | OS | `OS.FS.MOUNT` | PASS | PASS | inchange | commande mount operationnelle |
| 32 | OS | `OS.FS.OPTIONS._dev_shm` | PASS | PASS | inchange | /dev/shm options=rw,nosuid,nodev,noexec,size=524288k,inode64 |
| 33 | OS | `OS.FS.OPTIONS._tmp` | PASS | PASS | inchange | /tmp options=rw,nosuid,nodev,noexec,size=524288k,nr_inodes=1048576,inode64 |
| 34 | OS | `OS.FS.OPTIONS._var_tmp` | WARN | PASS | amelioration | /var/tmp options=rw,nosuid,nodev,noexec,relatime,size=524288k,inode64 |
| 35 | OS | `OS.FS.TMP` | PASS | PASS | inchange | /tmp accessible en ecriture |
| 36 | OS | `OS.FS.WRITABLE` | PASS | PASS | inchange | racine accessible en ecriture |
| 37 | OS | `OS.KERNEL.MODULES` | PASS | PASS | inchange | 83 module(s) charge(s) |
| 38 | OS | `OS.KERNEL.PROC` | PASS | PASS | inchange | /proc/sys accessible en lecture |
| 39 | OS | `OS.LIMITS.COREDUMP` | PASS | PASS | inchange | core dump desactive (ulimit -c = 0) |
| 40 | OS | `OS.LIMITS.NOFILE` | PASS | PASS | inchange | ulimit -n = 1024 |
| 41 | OS | `OS.LOCALE` | PASS | PASS | inchange | locale operationnelle (LANG=en_US.UTF-8) |
| 42 | OS | `OS.LOG.AUDITD` | NA | PASS | amelioration | auditd actif |
| 43 | OS | `OS.LOG.JOURNALD.READ` | PASS | PASS | inchange | journald actif et lisible |
| 44 | OS | `OS.LOG.RSYSLOG` | NA | NA | inchange | rsyslog absent |
| 45 | OS | `OS.NET.DNS` | PASS | PASS | inchange | resolution DNS operationnelle |
| 46 | OS | `OS.NET.LOOPBACK` | PASS | PASS | inchange | interface loopback active |
| 47 | OS | `OS.NET.PINGLOCAL` | PASS | PASS | inchange | 127.0.0.1 joignable |
| 48 | OS | `OS.NET.ROUTE` | PASS | PASS | inchange | default via 10.0.2.2 dev vmbr0 proto kernel onlink |
| 49 | OS | `OS.PAM.CHAINS` | PASS | PASS | inchange | chaines PAM communes presentes |
| 50 | OS | `OS.SUDO.WORK` | NA | PASS | amelioration | sudo operationnel (acces root sans mot de passe) |
| 51 | OS | `OS.SVC.systemd-journald` | PASS | PASS | inchange | systemd-journald actif |
| 52 | OS | `OS.SVC.systemd-logind` | PASS | PASS | inchange | systemd-logind actif |
| 53 | OS | `OS.SVC.TIMESYNC` | PASS | PASS | inchange | chrony actif (service de synchronisation horaire) |
| 54 | OS | `OS.SYSCTL.CONFFILES` | NA | PASS | amelioration | 1 fichier(s) de configuration sysctl |
| 55 | OS | `OS.SYSCTL.FS_PROTECTED_SYMLINKS` | PASS | PASS | inchange | fs.protected_symlinks=1 |
| 56 | OS | `OS.SYSCTL.FS_SUID_DUMPABLE` | PASS | PASS | inchange | fs.suid_dumpable=0 |
| 57 | OS | `OS.SYSCTL.KERNEL_DMESG_RESTRICT` | PASS | PASS | inchange | kernel.dmesg_restrict=1 |
| 58 | OS | `OS.SYSCTL.KERNEL_RANDOMIZE_VA_SPACE` | PASS | PASS | inchange | kernel.randomize_va_space=2 |
| 59 | OS | `OS.SYSCTL.KERNEL_YAMA_PTRACE_SCOPE` | PASS | PASS | inchange | kernel.yama.ptrace_scope=2 |
| 60 | OS | `OS.SYSCTL.NET_IPV4_CONF_ALL_ACCEPT_REDIRECTS` | WARN | PASS | amelioration | net.ipv4.conf.all.accept_redirects=0 |
| 61 | OS | `OS.SYSCTL.NET_IPV4_ICMP_ECHO_IGNORE_BROADCASTS` | PASS | PASS | inchange | net.ipv4.icmp_echo_ignore_broadcasts=1 |
| 62 | OS | `OS.SYSCTL.NET_IPV4_TCP_SYNCOOKIES` | PASS | PASS | inchange | net.ipv4.tcp_syncookies=1 |
| 63 | OS | `OS.SYSTEMD.NOFAILED` | WARN | PASS | amelioration | aucune unite systemd en echec |
| 64 | OS | `OS.SYSTEMD.STATE` | PASS | PASS | inchange | systeme en etat 'degraded' |
| 65 | OS | `OS.TIME.CLOCK` | PASS | PASS | inchange | date operationnelle (2026-11-28T16:15:50+01:00) |
| 66 | OS | `OS.TIME.SYNC` | PASS | PASS | inchange | horloge synchronisee (NTP) |
| 67 | OS | `OS.TIMEZONE` | PASS | PASS | inchange | fuseau horaire : /usr/share/zoneinfo/Europe/Paris |
| 68 | OS | `OS.USER.NONROOT` | WARN | WARN | inchange | aucun compte utilisateur avec shell interactif |
| 69 | OS | `OS.USER.ROOT` | PASS | PASS | inchange | compte root present |

## Tests fonctionnels - synthese par suite (non-regression)

| Suite | Tests | PASS av. | PASS ap. | FAIL av. | FAIL ap. | WARN av. | WARN ap. | NA av. | NA ap. | Regression | Controle somme |
|---|---|---|---|---|---|---|---|---|---|---|---|
| Proxmox | 20 | 16 | 20 | 1 | 0 | 0 | 0 | 3 | 0 | 0 | OK (20/20) |
| OS | 49 | 41 | 47 | 0 | 0 | 4 | 1 | 4 | 1 | 0 | OK (49/49) |
| TOTAL | 69 | 57 | 67 | 1 | 0 | 4 | 1 | 7 | 1 | 0 | av.=69/69 ap.=69/69 OK |

## Tests fonctionnels - tests non conformes (WARN / NA) documentes

| # | Suite | Test | Statut avant | Statut apres | Detail (apres) |
|---|---|---|---|---|---|
| 1 | Proxmox | `FT.AUDITD` | NA | PASS | auditd actif |
| 2 | Proxmox | `FT.F2B` | NA | PASS | fail2ban actif |
| 3 | Proxmox | `FT.F2B.JAIL` | NA | PASS | jail PBS active |
| 4 | Proxmox | `FT.SYSTEMD.FAILED` | FAIL | PASS | aucune unite systemd en echec |
| 5 | OS | `OS.FS.OPTIONS._var_tmp` | WARN | PASS | /var/tmp options=rw,nosuid,nodev,noexec,relatime,size=524288k,inode64 |
| 6 | OS | `OS.LOG.AUDITD` | NA | PASS | auditd actif |
| 7 | OS | `OS.LOG.RSYSLOG` | NA | NA | rsyslog absent |
| 8 | OS | `OS.SUDO.WORK` | NA | PASS | sudo operationnel (acces root sans mot de passe) |
| 9 | OS | `OS.SYSCTL.CONFFILES` | NA | PASS | 1 fichier(s) de configuration sysctl |
| 10 | OS | `OS.SYSCTL.NET_IPV4_CONF_ALL_ACCEPT_REDIRECTS` | WARN | PASS | net.ipv4.conf.all.accept_redirects=0 |
| 11 | OS | `OS.SYSTEMD.NOFAILED` | WARN | PASS | aucune unite systemd en echec |
| 12 | OS | `OS.USER.NONROOT` | WARN | WARN | aucun compte utilisateur avec shell interactif |
