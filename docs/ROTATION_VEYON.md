# Procédure de rotation de la paire de clés Veyon (`teacher`)

1. **Générer une nouvelle paire RSA hors dépôt** (ou via `veyon-cli authkeys create teacher public|private` sur un poste sécurisé).
2. **Stocker la clé privée dans Ansible Vault** sous la variable `veyon_teacher_private_key` (jamais en clair dans Git).
3. **Remplacer la clé publique** dans les trois emplacements suivis du dépôt :
   - `lyux-ansible/configs/veyon/keys/public/teacher/key`
   - `lyux-ansible/roles/lyux-profile-prof/files/keys/public/teacher/key`
   - `lyux-ansible/roles/lyux-profile-eleve/files/keys/public/teacher/key`
4. **Déployer sur le parc** :
   - Postes enseignants (`lyux-profile-prof`) : clé privée en `0440 root:enseignants`, clé publique en `0444 root:root`.
   - Postes élèves (`lyux-profile-eleve`) : **aucune** clé privée (`/etc/veyon/keys/private` supprimé), clé publique en `0444 root:root`.
5. **Purger l'historique Git** en cas d'exposition d'une clé privée (`git filter-repo --invert-paths`), puis révoquer l'ancienne clé sur les postes déjà déployés.
