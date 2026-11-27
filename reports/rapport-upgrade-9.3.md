# Validation du cycle de mise a jour PVE 9.2 -> 9.3

Cycle execute le **27 novembre 2026** sur la VM de laboratoire `proxmox`
(PVE 9.2.2 / noyau 7.0.2-6-pve -> **PVE 9.3.1 / noyau 7.0.14-30-pve**).

Chaine : audit durci de reference -> **de-hardening** -> verification ->
**montee de version** -> reboot -> **re-hardening** -> validation ->
ajout de controles issus de projets communautaires -> validation finale.

## 1. Synthese des audits

| Etape | Artefact | Controles | PASS | FAIL | NA | INFO | Conformite |
|---|---|---:|---:|---:|---:|---:|---:|
| Durci - PVE 9.2.2 (reference avant cycle) | `after-20261127-080405` | 160 | 145 | 0 | 8 | 7 | 90.6 % |
| Apres de-hardening - retour a l'etat d'origine | `after-20261127-080827` | 160 | 69 | 70 | 11 | 10 | 43.1 % |
| Re-durci - PVE 9.3.1 (cycle de base) | `after-20261127-081923` | 160 | 145 | 0 | 8 | 7 | 90.6 % |
| Re-durci - PVE 9.3.1 (apres ajout des controles OVH/debian-cis + CIS 13) | `after-20261127-082438` | 166 | 151 | 0 | 8 | 7 | 91.0 % |

## 2. Tests fonctionnels (non-regression)

| Etape | Tests | PASS | FAIL |
|---|---:|---:|---:|
| Durci 9.2.2 | 72 | 71 | 0 |
| De-durci | 72 | 62 | 0 |
| Re-durci 9.3.1 | 72 | 71 | 0 |
| Re-durci 9.3.1 (ameliore) | 72 | 71 | 0 |

Aucun echec fonctionnel introduit par le de-hardening, la montee de version,
le re-hardening ou l'ajout des controles.

## 3. Comparaison des statuts de controles

Les 160 controles initiaux presentent un statut **identique** entre l'etat durci
9.2 et l'etat re-durci 9.3 : aucune regression.

**Aucun ecart de statut.**

6 nouveau(x) controle(s), tous en PASS :
- `COMM.SYSCTL.DEV_TTY_LDISC_AUTOLOAD` = PASS
- `OS.SSHD.GSSAPI` = PASS
- `OS.SSHD.HOSTBASED` = PASS
- `OS.SSHD.LOGLEVEL` = PASS
- `OS.SSHD.RHOSTS` = PASS
- `OS.SSHD.USERENV` = PASS

## 4. Incident rencontre et correction

Le premier `dist-upgrade` a installe PVE 9.3.1 mais **`grub-pc` est reste
a moitie configure** (`dpkg --audit`) : la valeur debconf
`grub-pc/install_devices` pointait sur un ID disque VirtualBox
`ata-VBOX_HARDDISK_VB1394f835-...` inexistant apres restauration du snapshot.

Correction appliquee sur le noeud puis **integree dans
`guest/upgrade-pve9.sh`** (fonction `repair_grub_devices`) :

1. lecture de `grub-pc/install_devices` via `debconf-show` ;
2. detection des ID disparus, determination du disque courant via
   `findmnt /` + `lsblk -o PKNAME` + `/dev/disk/by-id/*` ;
3. re-ecriture de la valeur debconf, `dpkg --configure -a`, `update-grub` ;
4. verification finale `dpkg --audit` (reparation automatique si besoin).

Apres correction : `grub-install` reussi sur `/dev/sda`,
`dpkg --audit` vide, noyau 7.0.14-30-pve amorce apres reboot.

## 5. Ameliorations du hardening

Source principale : **OVH/debian-cis** (1084 etoiles, Apache-2.0,
Debian 12/13 en production chez OVHcloud, commit `7e29954ff92e`).
Controles ajoutes (tous valides sur PVE 9.3) :

- SSH : `LogLevel VERBOSE`, `GSSAPIAuthentication no`,
  `PermitUserEnvironment no`, `IgnoreRhosts yes`,
  `HostbasedAuthentication no` ;
- noyau : `dev.tty.ldisc_autoload = 0` (CIS Debian 13 1.5.x).

Les cinq directives SSH sont ecrites de maniere identique dans
`apply-homesec-core.sh` et `apply-anssi.sh` pour preservee l'independance
vis-a-vis de l'ordre d'application.

Voir `docs/AMELIORATIONS-2026-11.md` pour l'analyse complete des projets
evalues et des candidats ecartes.

## 6. Commandes du cycle

```bash
# 1. etat durci de reference
python3 scripts/pve.py run --phase verify --ssh-port 2222 \
    --audit-extra anssi,ceph,cis13,communautaire --run-func

# 2. de-hardening (simulation puis application)
python3 scripts/pve.py deharden --host 127.0.0.1 --port 2222 --key ~/.ssh/id_ed25519 --dry-run
python3 scripts/pve.py deharden --host 127.0.0.1 --port 2222 --key ~/.ssh/id_ed25519

# 3. montee de version (nouvelle commande du lab)
python3 scripts/pve.py upgrade --host 127.0.0.1 --port 2222 \
    --key ~/.ssh/id_ed25519 --target 9.3 --dry-run
python3 scripts/pve.py upgrade --host 127.0.0.1 --port 2222 \
    --key ~/.ssh/id_ed25519 --target 9.3

# 4. reboot, puis re-hardening
python3 scripts/pve.py run --phase apply --target core --level 2 --ssh-port 2222
python3 scripts/pve.py run --phase apply --target anssi --level 3 --ssh-port 2222
python3 scripts/pve.py run --phase apply --target ceph --ssh-port 2222

# 5. validation finale
python3 scripts/pve.py run --phase verify --ssh-port 2222 \
    --audit-extra anssi,ceph,cis13,communautaire --run-func
python3 scripts/gen-upgrade-93-report.py .
```

## 7. Conclusion

Cycle **valide** : retour a l'etat d'origine realise par le de-hardening,
montee vers PVE 9.3.1 reussie apres correction du piège GRUB,
re-durcissement conforme et **0 regression** fonctionnelle.
La conformite passe de 145/160 a 151/166 controles PASS grâce aux six
controles supplementaires, sans aucun echec.
