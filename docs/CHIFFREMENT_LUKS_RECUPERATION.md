# Chiffrement au repos (LUKS) et récupération des clés

## Modèle retenu
- Chiffrement disque complet via **LUKS2** (`enableLuksAutomatedPartitioning: true` dans Calamares).
- **Une clé de récupération unique par poste** (32 octets aléatoires), ajoutée dans un slot LUKS dédié via `setup-luks-recovery.sh` et transmise au serveur en HTTPS (`ca_cert_path` vérifié).
- Aucune clé de récupération commune au parc, aucune écriture en clair sur disque local ou dans les logs.

## Procédure de récupération
1. Identifier le poste concerné (`hostname`, `client_id`) dans l'interface d'administration.
2. Récupérer la clé de récupération depuis le coffre serveur (action journalisée dans l'audit log).
3. Déverrouiller le volume en local (`cryptsetup luksOpen /dev/nvme0n1pX lyux_crypt`), réparer ou extraire les données.
4. **Rotation obligatoire après usage** : révoquer l'ancien slot (`cryptsetup luksKillSlot`) et générer une nouvelle clé via `setup-luks-recovery.sh`.
