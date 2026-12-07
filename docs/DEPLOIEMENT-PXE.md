# Déploiement PVE 9 par PXE / iPXE (bare-metal)

Ce lab est validé sur VirtualBox, mais la chaîne de déploiement est identique sur
serveur physique : **DHCP + TFTP + iPXE**, récupération de l'`answer.toml` via HTTP,
puis rejeu du cycle `baseline → apply → verify → deharden → upgrade`.

> Support PXE natif depuis PVE 8.2 ; la méthode décrite ici utilise
> `proxmox-auto-install-assistant --pxe` (PVE 9.2+). Sources :
> <https://pve.proxmox.com/wiki/Automated_Installation>.

## 1. Principe

```
Client (PXE/UEFI)
   |  DHCP (option 66/67 ou option 250 pour l'URL de l'answer file)
   v
Serveur TFTP  ---> ipxe.efi / undionly.kpxe  --->  vmlinuz + initrd.img
   |                                                  (PVE Auto Installer)
   v
Serveur HTTP  ---> answer.toml  (POST JSON avec infos matériel)
   v
Installation automatique  --->  reboot  --->  hook first-boot
                                             (clé SSH + durcissement optionnel)
    v
Cycle du lab : baseline → apply → verify → deharden → upgrade
```

Deux modes sont possibles pour l'answer file :

| Mode | Commande | Cas d'usage |
| --- | --- | --- |
| HTTP (recommandé) | `--fetch-from http --url https://…/answer` | parc de machines, fichier par MAC |
| ISO / partition | `--fetch-from iso --answer-file answer.toml` | support physique unique, air-gapped |

Le serveur `pxe/serve-answer.py` fournit trois points d'entrée : `/answer`
(answer file par MAC), `/first-boot` (hook de premier démarrage) et
`/post-install` (webhook d'inventaire). Voir
[DEPLOIEMENT-METHODES.md](DEPLOIEMENT-METHODES.md) pour le choix de cette
méthode par rapport à l'ISO standard ou à une installation sur Debian.

## 2. Préparation des fichiers de boot (côté serveur)

Sur une machine Debian/Proxmox servant le réseau de lab :

```bash
apt update
apt install proxmox-auto-install-assistant xorriso tftpd-hpa dnsmasq

# Répertoires
mkdir -p /srv/tftp/proxmox-auto /srv/proxmox/auto-install-server/answers

# 1) Générer vmlinuz + initrd.img + snippet iPXE depuis l'ISO PVE 9
proxmox-auto-install-assistant prepare-iso \
  /iso/proxmox-ve_9.2-1.iso \
  --fetch-from http \
  --url "http://10.0.0.10:8000/answer" \
  --pxe --pxe-loader ipxe \
  --output /srv/tftp/proxmox-auto/

# 2) Valider l'answer file avant déploiement
proxmox-auto-install-assistant validate-answer answer.toml

# 3) Inspecter une image préparée (les secrets sont masqués par défaut)
proxmox-auto-install-assistant inspect-iso /iso/proxmox-ve_9.2-1-prepared.iso
```

Résultat attendu dans `/srv/tftp/proxmox-auto/` : `vmlinuz`, `initrd.img` et un
snippet de configuration iPXE.

## 3. Answer file (`pxe/answer.toml`)

Un exemple complet est fourni dans `pxe/answer.toml`. Points clés pour PVE 9 :

- clés en **kebab-case** (`root-password`, `disk-list`) — l'ancien `snake_case`
  est déprécié depuis PVE 9.0 ;
- **ne jamais committer de mot de passe** : utiliser `root-password-hashed`
  généré par `mkpasswd`, ou un serveur qui injecte le secret à la volée ;
- `filter.ID_MODEL` / `filter.ID_NET_NAME_MAC` permettent de cibler les disques
  et la NIC exacts sur du bare-metal (MAC unique) ;
- le serveur HTTP reçoit un **POST JSON** décrivant la machine (DMI, MAC, disques),
  ce qui permet de servir un `answer.toml` par MAC.

## 4. DHCP / TFTP (extrait `pxe/dnsmasq.conf`)

```
dhcp-range=10.0.0.100,10.0.0.200,12h
dhcp-option=option:router,10.0.0.1
dhcp-option=option:dns-server,10.0.0.1

# iPXE : UEFI puis legacy
dhcp-match=set:ipxe,175
dhcp-option=tag:ipxe,option:user-class,"iPXE"
pxe-service=tag:ipxe,X86PC,"iPXE",http://10.0.0.10:8000/ipxe-menu.ipxe
dhcp-boot=tag:!ipxe,tag:ipxe-uefi,ipxe.efi,,10.0.0.10
dhcp-boot=tag:!ipxe,tag:!ipxe-uefi,undionly.kpxe,,10.0.0.10
dhcp-match=set:ipxe-uefi,option:client-arch,7
enable-tftp
tftp-root=/srv/tftp
```

L'URL de l'answer file peut aussi être fournie par ** DHCP option 250** (ou par
un enregistrement DNS TXT `proxmox-auto-installer.<search-domain>`), ce qui évite
de la figer dans l'ISO.

## 5. Serveur d'answer files

Un serveur Python minimal est fourni dans `pxe/serve-answer.py`. Il sert
l'answer file (POST JSON → TOML), le hook `/first-boot` et le webhook
`/post-install` :

```bash
LAB_ROOT_PASSWORD_HASH='$y$...' \
PVE_LAB_SSH_PUBKEY_FILE=.keys/id_ed25519.pub \
python3 pxe/serve-answer.py --dir /srv/proxmox/auto-install-server \
    --guest-dir guest --first-boot pxe/first-boot.sh --port 8000

# tests unitaires du serveur (aucun réseau externe)
python3 pxe/test-serve-answer.py
```

Le hook installe la clé SSH du lab et, si `--run-hardening 1` est passé au
serveur, télécharge les scripts depuis `/guest/` puis lance
`apply-homesec-core.sh` avec le niveau et le(s) CIDR de management fournis.
Sans ce réglage, il se contente d'installer la clé et de journaliser la version.
Sa taille (3,3 Ko) respecte la limite officielle de 1 MiB.

L'answer file d'exemple contient les sections `[first-boot]` et
`[post-installation-webhook]` ; les URL sont à adapter à l'adresse du serveur.

## 6. Test sur VirtualBox (simulation)

VirtualBox ne fournit pas de PXE réel, mais deux approches permettent de valider
la chaîne avant passage au bare-metal :

1. **iPXE en EFI virtuel** : placer `ipxe.efi` dans l'ISO EFI de test ou utiliser
   une VM avec firmware EFI et un serveur `dnsmasq` sur le réseau interne
   (`VBoxManage modifyvm <vm> --nic1 intnet --intnet1 pxelab`) ;
2. **Validation de la préparation** : `proxmox-auto-install-assistant inspect-iso`
   et `validate-answer` vérifient la partie spécifique PXE sans matériel.

Le démarrage réel sur bare-metal doit être validé avec la carte réseau cible
(UEFI de préférence) et le fichier `ipxe.efi` correspondant à l'architecture.

## 7. Après installation

Une fois le nœud installé et joignable en SSH, **le cycle du lab est inchangé** :

```bash
python3 scripts/pve.py run --phase all --target core --level 2 --audit-extra anssi,ceph,cis13,communautaire --run-func
python3 scripts/pve.py report --before artifacts/<baseline> --after artifacts/<verify> \
    --report reports/mon-rapport.md --pdf reports/mon-rapport.pdf
```

### Cas PBS et PDM

Le principe PXE/iPXE est identique : utiliser le média d'installation du produit
concerné (`proxmox-backup-server_4.x.iso`, `proxmox-datacenter-manager_1.x.iso`)
et son answer file auto-install. Les points de vigilance spécifiques :

* **PBS** : pas de cluster `/etc/pve`, donc pas de `/etc/pve/priv/authorized_keys`.
  Le script `pve.py` installe la clé du lab dans `/root/.ssh/authorized_keys`
  (aphore `bootstrap` mis à jour). La détection produit se base sur
  `dpkg-query -W proxmox-backup-server`.
* **PDM** : peut être installé sur le même hôte que PVE ; dans ce cas
  `--product pdm` est obligatoire (la détection auto choisit PVE). Le port web
  est 8443.
* **Ordre de déploiement recommandé** : PVE → PBS → PDM, avec un cycle
  `baseline → apply → verify` complet pour chaque produit avant de passer au
  suivant.
* **PXE bare-metal** : la validation complète nécessite une machine physique avec
  UEFI PXE ; elle n'a pas pu être réalisée dans le lab VirtualBox. La validation
  sur VM (redirection NAT + ISO) couvre en revanche tout le cycle de hardening.

## Fichiers fournis

| Fichier | Rôle |
| --- | --- |
| `pxe/answer.toml` | answer file PVE 9 (kebab-case, filtres disque/NIC) |
| `pxe/dnsmasq.conf` | extrait DHCP + TFTP + iPXE |
| `pxe/ipxe-menu.ipxe` | menu iPXE de démarrage |
| `pxe/serve-answer.py` | serveur HTTP POST JSON → answer TOML, hook first-boot et webhook |
| `pxe/first-boot.sh` | hook de premier démarrage (clé SSH, durcissement optionnel) |
| `pxe/test-serve-answer.py` | tests unitaires du serveur |
