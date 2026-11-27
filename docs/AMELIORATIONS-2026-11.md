# Ameliorations du lab - novembre 2026 (cycle PVE 9.3)

Analyse des projets de hardening Debian / Proxmox / Ceph realises a l'occasion
de la montee de version PVE 9.2 -> 9.3. Le lab de reference reste
**HomeSecExplorer/Proxmox-Hardening-Guide** (voir `CHOIX-PROJET.md`) : aucun
candidat ci-dessous ne le remplace, mais deux apportent des controle
complementaires exploitables sans risque pour Proxmox VE 9.

## Methodologie

Recherche GitHub API (mots-cles : `proxmox hardening`, `proxmox ve 9 security`,
`debian 13 cis hardening`, `ceph hardening security`, `proxmox pve 9 audit`),
tri par etoiles, filtre sur les depots pousses apres janvier 2026, puis lecture
des README et des listes de checks pour les candidats pertinents.

## Candidats retenus

| Depot | Etoiles | Dernier push | Commit pinne | Interet | Decision |
|---|---:|---|---|---|---|
| [`ovh/debian-cis`](https://github.com/ovh/debian-cis) | 1084 | 2026-11-09 | `7e29954ff92e` | 232 checks CIS/PCI-DSS, Debian 12/13 utilise en production par OVHcloud, Apache-2.0, scripts modulaires audit/apply | **Source des 6 controles ajoutes** |
| [`alexandreravelli/Securing-SSH-Access-on-Proxmox-VE-9`](https://github.com/alexandreravelli/Securing-SSH-Access-on-Proxmox-VE-9) | 78 | 2026-08-02 | `c35a6461` | Guide SSH PVE 9 (deja reference dans `CHOIX-PROJET.md`) | Deja integre |
| [`Leox1024/homelab-ansible-ops`](https://github.com/Leox1024/homelab-ansible-ops) | 106 | 2026-11-02 | `1ddb45db7670` | Playbooks Ansible (updates, hardening, Docker, PVE) | Ecoute : plus generaliste, recouvre partiellement le lab sans apport PVE 9 specifique |
| [`namnamir/configurations-and-security-hardening`](https://github.com/namnamir/configurations-and-security-hardening) | 43 | 2026-09-12 | `94b0139e1487` | Configurations PowerShell/YAML avec volet Proxmox | Ecoute : hors perimetre noeud PVE (postes et services) |
| [`ProbablyBread/CIS-L1-Debian13-Playbook`](https://github.com/ProbablyBread/CIS-L1-Debian13-Playbook) | 0 | 2026-06-23 | `137a9ec08e78` | Playbook CIS L1 Debian 13 + audit associe | Ecoute : recouvre les controles deja couverts, projet tres recent |
| [`oluwaka1-bit/proxmox-hardening`](https://github.com/oluwaka1-bit/proxmox-hardening) | 1 | 2026-11-19 | `9854be713590` | Pipeline SCAP + remediations PVE 9 / Debian 13 | A surveiller : concept interessing mais communaute quasi inexistante et aucun recul |

Aucun projet **Ceph**_specifique pertinent n'a ete trouve : le durcissement
Ceph du lab (cephx obligatoire, msgr2 chiffre, permissions 750/600) reste
aligne sur le guide PVE 9 et les recommandations Ceph amont. Les resultats de
recherche `ceph hardening security` ramenaient surtout des labs academiques
ou le guide HomeSecExplorer deja utilise.

## Controles effectivement ajoutes

La source est `ovh/debian-cis`, notamment ses scripts
`sshd_loglevel.sh`, `disable_sshd_setenv.sh`,
`disable_sshd_hostbasedauthentication.sh`, `enable_sshd_ignorerhosts.sh`,
`configure_ssh_max_startups.sh` et `limit_ssh_max_sessions.sh`.

| Controle | Fichier modifie | Effet | Reference |
|---|---|---|---|
| `OS.SSHD.LOGLEVEL` | `apply-homesec-core.sh`, `apply-anssi.sh`, `audit-pve.sh` | `LogLevel VERBOSE` (journalisation des connexions) | CIS Debian 13 5.2.x / OVH `sshd_loglevel` |
| `OS.SSHD.GSSAPI` | idem | `GSSAPIAuthentication no` | OVH `disable_sshd_gssapi` |
| `OS.SSHD.USERENV` | idem | `PermitUserEnvironment no` (interdit `~/.ssh/environment`) | CIS Debian 13 / OVH `disable_sshd_setenv` |
| `OS.SSHD.RHOSTS` | idem | `IgnoreRhosts yes` | OVH `enable_sshd_ignorerhosts` |
| `OS.SSHD.HOSTBASED` | idem | `HostbasedAuthentication no` | OVH `disable_sshd_hostbasedauthentication` |
| `COMM.SYSCTL.DEV_TTY_LDISC_AUTOLOAD` | `apply-homesec-core.sh`, `audit-communautaire.sh` | `dev.tty.ldisc_autoload = 0` (plus de chargement de discipline TTY par un utilisateur non privilegie) | CIS Debian 13 1.5.x |

`MaxSessions 5` et `MaxStartups 10:30:60` etaient deja presents : ils sont
confirmes conformes par les scripts OVH equivalents.

Les cinq directives SSH sont ecrites **a l'identique** dans
`apply-homesec-core.sh` et `apply-anssi.sh` : ces deux scripts ecrivant le
meme fichier `/etc/ssh/sshd_config.d/00-pve-hardening.conf`, le resultat final
reste independant de l'ordre d'application.

## Validation

- 160 controles initiaux : statuts **strictement identiques** avant et apres
  montee de version (aucune regression) ;
- 6 nouveaux controles : **6 PASS**, total 151 PASS / 0 FAIL / 166 ;
- 72 tests fonctionnels : 0 echec a chaque etape du cycle ;
- detail et commandes : `reports/rapport-upgrade-9.3.md`.

## Autre amelioration : robustesse de la montee de version

Le script `guest/upgrade-pve9.sh` (nouveau, commande `pve.py upgrade`) gere
desormais le cas rencontre pendant le cycle : un ID de disque VirtualBox
perime dans `grub-pc/install_devices` apres restauration d'un snapshot. La
fonction `repair_grub_devices()` le detecte, le remplace par le disque courant
et verifie `dpkg --audit` en fin de montee. Sans cette correction, le
`dist-upgrade` se termine en code 100 alors que PVE 9.3 est deja installe.
