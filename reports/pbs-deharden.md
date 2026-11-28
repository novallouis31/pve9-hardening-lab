# De-hardening Proxmox Backup Server

- **Hote** : pve
- **Date** : 2026-11-28T16:23:23+01:00
- **Mode** : application
- **Sauvegarde** : `/root/hardening-backups/20261128-161342`

## Synthese

| Element | Nombre |
|---|---|
| Fichiers restaures | 13 |
| Permissions restaurees | 19 |
| Fichiers supprimes | 0 |
| Paquets retires |2 |

Paquets retires : ` cracklib-runtime libpwquality-common`

Paquets conserves (pre-existants) : ` chrony libpam-modules`

## Actions

```
[16:23:19]   mode restaure : /etc/proxmox-backup/csrf.key (640 root:backup)
[16:23:19]   mode restaure : /etc/proxmox-backup/domains.cfg (640 root:backup)
[16:23:19]   mode restaure : /etc/proxmox-backup/proxy.key (640 root:backup)
[16:23:19]   mode restaure : /etc/proxmox-backup/proxy.pem (640 root:backup)
[16:23:19]   mode restaure : /var/lib/proxmox-backup (755 backup:backup)
[16:23:19]   mode restaure : /var/log/proxmox-backup (755 root:root)
[16:23:19]   mode restaure : /var/log/proxmox-backup/api (700 backup:backup)
[16:23:19]   mode restaure : /var/log/proxmox-backup/tasks (755 backup:backup)

=== 3. suppression des fichiers crees par le hardening ===

=== 4. nettoyage des artefacts de durcissement ===
[16:23:19] EXEC: nft delete table inet pbs_pdm_hardening
Error: Could not process rule: No such file or directory
delete table inet pbs_pdm_hardening
                  ^^^^^^^^^^^^^^^^^
[16:23:19] ECHEC: nft delete table inet pbs_pdm_hardening

=== 5. paquets ajoutes par le durcissement ===
[16:23:20]   desinstallation : cracklib-runtime
Reading package lists...
Building dependency tree...
Reading state information...
The following packages were automatically installed and are no longer required:
  fonts-lato javascript-common libauparse0t64 libjs-jquery libruby libruby3.3
  net-tools python3-distro-info python3-pyasyncore python3-pyinotify rake ruby
  ruby-csv ruby-did-you-mean ruby-net-telnet ruby-ruby2-keywords ruby-rubygems
  ruby-sdbm ruby-webrick ruby-xmlrpc ruby3.3 rubygems-integration unhide
  unhide.rb unzip whois zip
Use 'apt autoremove' to remove them.
The following packages will be REMOVED:
  cracklib-runtime*
0 upgraded, 0 newly installed, 1 to remove and 158 not upgraded.
After this operation, 599 kB disk space will be freed.
(Reading database ... (Reading database ... 5%(Reading database ... 10%(Reading database ... 15%(Reading database ... 20%(Reading database ... 25%(Reading database ... 30%(Reading database ... 35%(Reading database ... 40%(Reading database ... 45%(Reading database ... 50%(Reading database ... 55%(Reading database ... 60%(Reading database ... 65%(Reading database ... 70%(Reading database ... 75%(Reading database ... 80%(Reading database ... 85%(Reading database ... 90%(Reading database ... 95%(Reading database ... 100%(Reading database ... 61110 files and directories currently installed.)
Removing cracklib-runtime (2.9.6-5.2+b1) ...
Processing triggers for man-db (2.13.1-1) ...
(Reading database ... (Reading database ... 5%(Reading database ... 10%(Reading database ... 15%(Reading database ... 20%(Reading database ... 25%(Reading database ... 30%(Reading database ... 35%(Reading database ... 40%(Reading database ... 45%(Reading database ... 50%(Reading database ... 55%(Reading database ... 60%(Reading database ... 65%(Reading database ... 70%(Reading database ... 75%(Reading database ... 80%(Reading database ... 85%(Reading database ... 90%(Reading database ... 95%(Reading database ... 100%(Reading database ... 61087 files and directories currently installed.)
Purging configuration files for cracklib-runtime (2.9.6-5.2+b1) ...
[16:23:21]   desinstallation : libpwquality-common
Reading package lists...
Building dependency tree...
Reading state information...
The following packages were automatically installed and are no longer required:
  fonts-lato javascript-common libauparse0t64 libcrack2 libjs-jquery libruby
  libruby3.3 net-tools python3-distro-info python3-pyasyncore
  python3-pyinotify rake ruby ruby-csv ruby-did-you-mean ruby-net-telnet
  ruby-ruby2-keywords ruby-rubygems ruby-sdbm ruby-webrick ruby-xmlrpc ruby3.3
  rubygems-integration unhide unhide.rb unzip whois zip
Use 'apt autoremove' to remove them.
The following packages will be REMOVED:
  libpwquality-common* libpwquality1*
0 upgraded, 0 newly installed, 2 to remove and 158 not upgraded.
After this operation, 516 kB disk space will be freed.
(Reading database ... (Reading database ... 5%(Reading database ... 10%(Reading database ... 15%(Reading database ... 20%(Reading database ... 25%(Reading database ... 30%(Reading database ... 35%(Reading database ... 40%(Reading database ... 45%(Reading database ... 50%(Reading database ... 55%(Reading database ... 60%(Reading database ... 65%(Reading database ... 70%(Reading database ... 75%(Reading database ... 80%(Reading database ... 85%(Reading database ... 90%(Reading database ... 95%(Reading database ... 100%(Reading database ... 61082 files and directories currently installed.)
Removing libpwquality1:amd64 (1.4.5-5) ...
Removing libpwquality-common (1.4.5-5) ...
Processing triggers for man-db (2.13.1-1) ...
Processing triggers for libc-bin (2.41-12+deb13u3) ...
(Reading database ... (Reading database ... 5%(Reading database ... 10%(Reading database ... 15%(Reading database ... 20%(Reading database ... 25%(Reading database ... 30%(Reading database ... 35%(Reading database ... 40%(Reading database ... 45%(Reading database ... 50%(Reading database ... 55%(Reading database ... 60%(Reading database ... 65%(Reading database ... 70%(Reading database ... 75%(Reading database ... 80%(Reading database ... 85%(Reading database ... 90%(Reading database ... 95%(Reading database ... 100%(Reading database ... 61019 files and directories currently installed.)
Purging configuration files for libpwquality-common (1.4.5-5) ...
[16:23:22]   paquets retires : cracklib-runtime libpwquality-common
[16:23:22]   paquets conserves (pre-existants) : chrony libpam-modules

=== 6. reactivation des services desactives ===

=== 7. rechargement des services et du noyau ===
[16:23:22]   remonte : /tmp
[16:23:22]   remonte : /var/tmp
[16:23:22]   remonte : /dev/shm
[16:23:22] EXEC: systemctl restart ssh
[16:23:22] EXEC: systemctl restart systemd-journald
[16:23:23] EXEC: systemctl restart proxmox-backup-proxy
[16:23:23] EXEC: systemctl restart proxmox-backup
[16:23:23] EXEC: sysctl --system
* Applying /usr/lib/sysctl.d/10-coredump-debian.conf ...
* Applying /usr/lib/sysctl.d/10-pve-ct-inotify-limits.conf ...
* Applying /usr/lib/sysctl.d/10-pve.conf ...
* Applying /usr/lib/sysctl.d/50-default.conf ...
* Applying /usr/lib/sysctl.d/50-pid-max.conf ...
* Applying /usr/lib/sysctl.d/pve-firewall.conf ...
kernel.core_pattern = core
fs.inotify.max_queued_events = 8388608
fs.inotify.max_user_instances = 65536
fs.inotify.max_user_watches = 4194304
vm.max_map_count = 262144
net.ipv4.neigh.default.gc_thresh3 = 8192
net.ipv6.neigh.default.gc_thresh3 = 8192
kernel.keys.maxkeys = 2000
net.bridge.bridge-nf-call-ip6tables = 0
net.bridge.bridge-nf-call-iptables = 0
net.bridge.bridge-nf-call-arptables = 0
net.bridge.bridge-nf-filter-vlan-tagged = 0
net.ipv4.igmp_link_local_mcast_reports = 0
fs.aio-max-nr = 1048576
kernel.sysrq = 0x01b6
kernel.core_uses_pid = 1
net.ipv4.conf.default.rp_filter = 2
net.ipv4.conf.enp0s3.rp_filter = 2
net.ipv4.conf.lo.rp_filter = 2
net.ipv4.conf.vmbr0.rp_filter = 2
net.ipv4.conf.default.accept_source_route = 0
net.ipv4.conf.enp0s3.accept_source_route = 0
net.ipv4.conf.lo.accept_source_route = 0
net.ipv4.conf.vmbr0.accept_source_route = 0
net.ipv4.conf.default.promote_secondaries = 1
net.ipv4.conf.enp0s3.promote_secondaries = 1
net.ipv4.conf.lo.promote_secondaries = 1
net.ipv4.conf.vmbr0.promote_secondaries = 1
net.ipv4.ping_group_range = 0 2147483647
net.core.default_qdisc = fq_codel
fs.protected_hardlinks = 1
fs.protected_symlinks = 1
fs.protected_regular = 2
fs.protected_fifos = 1
vm.max_map_count = 1048576
kernel.pid_max = 4194304
net.ipv4.conf.all.rp_filter = 2

=== 8. rapport ===
```
