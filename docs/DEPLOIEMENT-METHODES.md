# Méthodes de déploiement Proxmox VE supportées par l'éditeur

Ce document répond à deux questions :

1. installer PVE depuis Debian ou Ubuntu est-il supporté ?
2. quelles méthodes officielles sont plus pertinentes que l'ISO standard pour
   un lab de hardening reproductible ?

Sources : wiki Proxmox « Installation », « Automated Installation »,
« Install Proxmox VE on Debian 13 Trixie » et FAQ (tableau de support).

## 1. Debian / Ubuntu : ce que dit l'éditeur

| Base | Support officiel | Détail |
|---|---|---|
| ISO PVE (graphique ou TUI) | **Oui, méthode recommandée** | « Installing with the provided ISO is the recommended method for new and existing users. » |
| Debian 13 Trixie + paquets PVE | **Oui, mais avancé** | How-To officiel : « In some cases it makes sense to install Proxmox VE on top of a running Debian Trixie 64-bit, especially if you want a custom partition layout. » et « only recommended for advanced users ». |
| Ubuntu | **Non** | Proxmox VE est basé sur Debian. Le tableau de support du FAQ ne référence que Debian (PVE 9 ↔ Debian 13). Aucune documentation d'installation PVE sur Ubuntu n'est publiée par l'éditeur. |

La méthode Debian est donc supportée, mais ce n'est pas le chemin recommandé.
Ses contraintes explicites :

* n'utiliser **que Debian 13 amd64**, avec le profil « standard system utilities »
  et « SSH server » (pas d'environnement graphique) ;
* hostname résoluble via `/etc/hosts` ou DNS, avec une adresse non loopback ;
* **pas de systemd-boot expérimental avec Secure Boot activé** ;
* installer `proxmox-default-kernel`, redémarrer, puis `proxmox-ve postfix open-iscsi chrony` ;
* **supprimer le noyau Debian** (`linux-image-amd64`, `linux-image-6.12*`) et `os-prober` ;
* créer ensuite `vmbr0` et téléverser la clé d'abonnement.

Cette méthode reste utile quand le partitionnement doit être maîtrisé (ZFS
personnalisé, chiffrement LUKS sous-jacent, disques préparés par un
fournisseur). Elle est moins adaptée à un renouvellement rapide de VM de lab :
elle impose une installation Debian complète avant chaque cycle.

## 2. Méthodes supportées par l'éditeur

| Méthode | Officielle | Intérêt pour le lab |
|---|---|---|
| ISO graphique | oui, recommandée | déjà utilisée ; peu reproductible |
| ISO TUI / TUI série | oui | meilleure compatibilité matériel, machines headless |
| ISO + answer file intégré (`--fetch-from iso`) | oui | medium unique, reproductible |
| ISO + answer file sur partition (`--fetch-from partition`) | oui | clé USB séparée, pratique en atelier |
| ISO + answer file HTTP (`--fetch-from http`) | oui | **recommandé ici** : answer par MAC, secret injecté côté serveur, webhook |
| PXE/iPXE (`--pxe --pxe-loader ipxe`) | oui | bare-metal sans média physique |
| Debian 13 + apt | oui, avancé | partitionnement sur mesure uniquement |
| Rescue Boot / modes debug | oui | réparation, dépannage |

L'answer file est un TOML validable avec
`proxmox-auto-install-assistant validate-answer`. Il gère le nom d'hôte, le
réseau (DHCP ou statique, bond, VLAN, épinglage des noms d'interface), le
disque (ext4, xfs, ZFS, btrfs), les clés SSH root, le mot de passe haché, un
**webhook post-installation** et un **hook de premier démarrage**.

## 3. Méthode retenue : HTTP + PXE + first-boot hook

C'est la méthode qui apporte le plus au lab, sans quitter le périmètre
officiellement supporté.

```text
DHCP/TFTP (dnsmasq)  ──>  iPXE  ──>  noyau/initrd PVE préparé (--pxe)
                                         │
                                         ├─ POST /answer (JSON DMI/MAC/disques)
                                         │     └─ serve-answer.py : answer.toml
                                         │        par MAC + hash injecté
                                         │
                                         └─ premier boot  ─> /first-boot
                                                              ├─ installe la clé SSH du lab
                                                              ├─ optionnel : lance le hardening
                                                              └─ écrit /var/log/pve-lab-first-boot.log

post-installation ──> POST /post-install (JSON machine) ──> journal d'inventaire
```

Avantages par rapport à l'ISO standard :

* **aucun secret dans le dépôt** : `root-password-hashed` est injecté par le
  serveur depuis `LAB_ROOT_PASSWORD_HASH`, les clés SSH depuis
  `.keys/id_ed25519.pub` ;
* **un answer par machine** : le serveur lit les MAC du JSON envoyé par
  l'installateur et choisit `answers/<mac>.toml`, avec un `default.toml` ;
* **l'installation et le pré-hardening sont automatisés** : le hook
  `first-boot` installe la clé, puis (optionnellement) lance
  `apply-homesec-core.sh` avant même le premier cycle de lab ;
* **inventaire automatique** : le webhook reçoit disques, interfaces,
  machine-id et clés publiques des hôtes PVE ;
* fonctionne aussi bien sur VirtualBox (NAT + PXE simulé) que sur bare-metal.

Limites à connaître :

* TLS ou réseau de confiance obligatoire pour le serveur d'answer ; l'URL ne
  suit pas les redirections ; empreinte SHA256 épinglable (`--cert-fingerprint`) ;
* le jeton `--answer-auth-token` est stocké **en clair dans l'ISO préparée** ;
* hook first-boot : 1 MiB maximum, shebang obligatoire, interpréteur déjà
  présent après installation (`/bin/bash` ici) ;
* `--vlan-id` nécessite une ISO PVE ≥ 9.3-1 ;
* la formation du cluster (`pvecm create` / `pvecm add`) reste à faire après
  l'installation, le hook ne la réalise pas.

## 4. Mise en oeuvre dans le lab

```bash
# 1. préparer l'ISO (ou les fichiers PXE) avec l'assistant officiel
proxmox-auto-install-assistant prepare-iso proxmox-ve_9.3-1.iso \
  --fetch-from http --url http://192.168.1.10:8000/answer \
  --pxe --pxe-loader ipxe --output /srv/tftp/proxmox-auto/

# 2. lancer le serveur d'answer (fournit aussi /first-boot et /post-install)
LAB_ROOT_PASSWORD_HASH='$y$...' PVE_LAB_SSH_PUBKEY_FILE=.keys/id_ed25519.pub \
  python3 pxe/serve-answer.py --dir /srv/proxmox/auto-install-server

# 3. valider l'answer et déployer
proxmox-auto-install-assistant validate-answer pxe/answer.toml
VBoxManage modifyvm <vm> --nic1 intnet --intnet1 pxelab
```

Fichiers fournis :

| Fichier | Rôle |
|---|---|
| `pxe/answer.toml` | answer file avec sections first-boot et webhook |
| `pxe/serve-answer.py` | sert `/answer`, `/first-boot`, `/post-install` |
| `pxe/first-boot.sh` | hook de premier démarrage (clé SSH + hardening optionnel) |
| `pxe/dnsmasq.conf`, `pxe/ipxe-menu.ipxe` | DHCP/TFTP et menu iPXE |

Le hook est désactivé par défaut dans l'answer fourni ; positionner
`first-boot.source = "from-url"` et `url = "http://.../first-boot"` pour
l'activer. Voir [DEPLOIEMENT-PXE.md](DEPLOIEMENT-PXE.md) pour la procédure
complète et [CLUSTER-CEPH.md](CLUSTER-CEPH.md) pour l'enchaînement cluster.

## 5. Références

* <https://pve.proxmox.com/wiki/Installation>
* <https://pve.proxmox.com/wiki/Automated_Installation>
* <https://pve.proxmox.com/wiki/Install_Proxmox_VE_on_Debian_13_Trixie>
* <https://pve.proxmox.com/wiki/FAQ#faq-support-table>
