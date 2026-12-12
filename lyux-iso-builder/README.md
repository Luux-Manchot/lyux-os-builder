# 💿 LyuX ISO Builder
> **Générateur d'images ISO légères d'installation pour clé USB & Démarrage Réseau PXE.**

Ce sous-projet contient les recettes et scripts pour compiler les images ISO **LyuX**. Le socle de référence est **Debian 13 Trixie** (version vérifiée dans les VM `LyuX-Server` et `LyuX-C14-PC02`). L'ISO source utilisée est `debian-13.8.0-amd64-netinst.iso`.

---

## 🎯 Philosophie de l'Image ISO LyuX (Annexe A)

Contrairement aux images disques traditionnelles de plusieurs gigaoctets qui deviennent obsolètes dès qu'un logiciel change :
1. **L'ISO LyuX est ultra-légère** (~600 Mo) : elle contient uniquement le noyau Linux, l'environnement KDE minimal, le réseau et l'assistant `enrollment`.
2. **Une seule ISO pour tout le lycée** : que ce soit pour une salle NSI, un labo de SVT ou un bureau de Vie Scolaire, c'est le **serveur central qui décide** de ce que devient le poste via Ansible.
3. **Mise à jour sans refaire la clé** : pour changer la suite logicielle d'une salle, on modifie le profil Ansible sur le serveur, jamais l'ISO.

---

## 🛠️ Comment Générer l'ISO

### Point d'entrée unifié (`build-all.sh`) sur Debian Linux :
```bash
cd os-builder/lyux-iso-builder
sudo apt install -y xorriso isolinux curl git
sudo ./build-all.sh client          # ISO client (Debian 13 + KDE + Enrôlement)
sudo ./build-all.sh server          # ISO serveur appliance (Debian 13 Headless)
sudo ./build-all.sh verify-client   # Vérifie l'ISO client (boot, payloads, zéro secret figé)
sudo ./build-all.sh all             # Enchaîne client + server + verify-client
```

### Sous-scripts disponibles :
| Script | Rôle |
| --- | --- |
| `build-all.sh` | Point d'entrée unifié (`client`, `server`, `autonomous`, `overlay`, `capture-master`, `verify-client`, `all`) |
| `build-client-iso.sh` | Compile l'ISO Client Debian 13 + KDE Plasma + assistant d'enrôlement |
| `build-server-iso.sh` | Compile l'ISO Serveur Appliance Debian 13 headless |
| `build-autonomous-iso.sh` | Compile l'ISO autonome directe (sans serveur PXE) |
| `create-overlay-iso.sh` | Crée l'overlay live et recompile l'ISO autonome |
| `capture-master.sh` | Capture l'image système Master depuis un poste référence |
| `verify-client-iso.sh` | Vérifie l'intégrité d'une ISO client (boot, zéro secret) |

> **Note (`live-build`)** : L'utilisation complète de `live-build` reste un objectif documentaire futur (voir `preseed/` et `config/`); les scripts actifs ci-dessus reposent sur `xorriso` + `isolinux` + `debian-13.8.0-amd64-netinst.iso`.

Les scripts calculent la racine du workspace via `REPO_ROOT` : ils peuvent être lancés depuis n'importe quel dossier. Sorties :
- client → `lyux-desktop/build/` (`lyux-installer-latest.iso`, `lyux-client-installer-latest.iso`, `lyux-client-autonomous-installer.iso`, `latest.json`, `latest.yml`, `RELEASE_v1.0.0.md`)
- serveur → `lyux-server/build/` (`lyux-server-appliance-latest.iso`)

Ces dossiers `build/` sont ignorés par Git.

---

## 📂 Structure du Répertoire

```
lyux-iso-builder/
├── build-all.sh                # Point d'entrée unifié
├── build-client-iso.sh         # ISO client Debian 13
├── build-server-iso.sh         # ISO serveur appliance Debian 13
├── build-autonomous-iso.sh     # ISO autonome
├── create-overlay-iso.sh       # Overlay live pour ISO autonome
├── capture-master.sh           # Capture image Master
├── verify-client-iso.sh        # Validation ISO client
├── verify-client.sh            # Contrôles VM élève (installé : lyux-verify-client.sh)
├── verify-server.sh            # Contrôles VM serveur (installé : lyux-verify-server.sh)
├── lyux-installer.sh           # Assistant d'installation autonome (versionné)
├── lib/lyux-shlib.sh           # Helpers shell communs (secrets, logs)
├── client-scripts/             # firstboot client (profil, SSSD, AZERTY)
├── preseed/                    # Fichiers de réponses d'installation automatique
├── server-scripts/             # Scripts firstboot & bannière (/etc/issue) du serveur
├── config/                     # Listes de paquets & hooks
└── README.md
```
