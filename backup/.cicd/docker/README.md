# Image Duplicati (CLI) — construction depuis `dhi.io/debian-base:trixie`

But: cette image est prévue pour **exécuter uniquement la CLI** de Duplicati (sans GUI).

Principes
- Base : `dhi.io/debian-base:trixie` (hardened fournie)
- Duplicati : par défaut `2.2.0.1_stable_2025-11-09` (modifiable via arg `DUPLICATI_VERSION`)
- Exécution prévue via Podman (exemples ci-dessous)

Construction (avec Podman) — multi-stage

```bash
cd mco-tools/backup/.cicd/docker
podman build -t local/duplicati:2.2.0.1_stable_2025-11-09 \
  --build-arg DUPLICATI_VERSION=2.2.0.1_stable_2025-11-09 \
  --build-arg DUPLICATI_UID=$(id -u your-local-user) \
  --build-arg DUPLICATI_GID=$(id -g your-local-user) .
```

- `DUPLICATI_UID` / `DUPLICATI_GID` servent à créer l'utilisateur `duplicati` dans l'image avec les mêmes IDs que l'utilisateur hôte, ce qui évite des problèmes de permissions sur les volumes montés.


Remarques sur l'asset Duplicati
- Le Dockerfile télécharge l'archive depuis GitHub en utilisant l'URL construite automatiquement :
  `https://github.com/duplicati/duplicati/releases/download/${DUPLICATI_VERSION}/Duplicati-${DUPLICATI_VERSION}.zip`
- Si le nom d'asset est différent, utilisez `--build-arg DUPLICATI_ASSET_URL=<url>` pour forcer l'URL exacte.

Exemples d'utilisation Podman (backup single-shot)

> Attention sécurité : n'envoyez pas la phrase de passe en clair dans la ligne de commande en production. Préférez fichiers montés ou Podman secret.

```bash
# Exemple: sauvegarder ~/tmp/source1 -> /home/nicolas/duplicati/data/backups/source1
podman run --rm \
  -v /home/nicolas/tmp/source1:/source:ro \
  -v /home/nicolas/duplicati/data:/data \
  --user 1000:1000 \
  --read-only \
  --tmpfs /tmp:rw,size=64M \
  local/duplicati:2.2.0.1_stable_2025-11-09 \
  backup "file:///data/backups/source1" /source \
    --encryption-module=aes --passphrase-file=/run/duplicati/passphrase

# Pour source2, changez simplement les chemins
```

Exemple d'utilisation avec Podman secret (secure passphrase)

```bash
# Créez un fichier secret en local (protégez bien ce fichier):
printf '%s' "MyVeryStrongPassphrase" > /tmp/duplicati_passphrase
podman secret create duplicati-pass /tmp/duplicati_passphrase

podman run --rm \
  --secret id=duplicati-pass,target=/run/duplicati/passphrase \
  -v /home/nicolas/tmp/source1:/source:ro \
  -v /home/nicolas/duplicati/data:/data \
  local/duplicati:2.2.0.1_stable_2025-11-09 \
  backup "file:///data/backups/source1" /source --encryption-module=aes --passphrase-file=/run/duplicati/passphrase
```

Bonnes pratiques
- Montez le répertoire source en `:ro` pour éviter l'écriture depuis le conteneur.
- Stockez les backups sur un volume persistant et hors du conteneur.
- Testez `restore` régulièrement : `restore <backup> <target>`.
- Scannez l'image finale (Trivy / clair) avant production.

Si vous voulez, j'ajoute :
- un `podman-compose.yml` (si vous utilisez podman-compose),
- un script `run_backup.sh` pour intégrer au cron/systemd-run, ou
- CI pour construire et publier l'image sur votre registre.
