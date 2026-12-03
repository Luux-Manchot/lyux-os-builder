# Sécurité des artefacts de VM (`VM/`)

- Les répertoires `VM/`, les disques (`*.vdi`, `*.vmdk`, `*.raw`), les états mémoire (`*.sav`) et les fichiers générés `Unattended-*-preseed.cfg` sont **exclus de Git** (`.gitignore`) et **doivent être exclus de toute sauvegarde ou partage réseau**.
- Les images de VM ne doivent jamais contenir de secrets figés : injecter les identifiants uniquement au premier démarrage.
- Toute VM ayant contenu d'anciens secrets doit voir ses snapshots/disques supprimés et être reconstruite depuis une image ISO propre.
