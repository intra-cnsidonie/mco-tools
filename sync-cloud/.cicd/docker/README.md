# Rclone Sync Container

Container Docker/Podman pour synchroniser des données vers un cloud via rclone.

## Structure

```
.cicd/docker/
├── Dockerfile           # Image multi-stage basée sur UBI10-minimal
├── entrypoint.sh        # Point d'entrée qui délègue à rclone ou scripts
├── scripts/             # Scripts helper pour simplifier les opérations
└── README.md            # Cette documentation
```

## Build

```bash
podman build -t rclone-sync:latest -f .cicd/docker/Dockerfile .cicd/docker/
```

Avec une version spécifique de rclone :
```bash
podman build -t rclone-sync:latest \
  --build-arg RCLONE_VERSION=v1.68.2 \
  -f .cicd/docker/Dockerfile .cicd/docker/
```

## Utilisation

### Configuration rclone

Créez d'abord un fichier de configuration rclone `rclone.conf` avec vos remotes configurés :

```bash
rclone config
```

### Synchronisation basique

```bash
podman run --rm \
  -v /path/to/source:/rclone/data:ro \
  -v /path/to/config:/rclone/config:ro \
  rclone-sync:latest sync /rclone/data remote:backup/folder
```

### Commandes disponibles

- `help` : Afficher l'aide
- `version` : Afficher la version de rclone
- `sync SOURCE DEST` : Synchroniser source vers destination
- `copy SOURCE DEST` : Copier source vers destination
- `ls REMOTE:PATH` : Lister les fichiers
- `*.sh` : Exécuter un script helper depuis `/usr/local/scripts/`

### Options rclone courantes

```bash
# Dry-run (simulation)
--dry-run

# Mode verbeux
-v

# Filtres
--include "*.txt"
--exclude "*.tmp"

# Bande passante
--bwlimit 10M
```

## Variables d'environnement

- `RCLONE_CONFIG` : Chemin vers le fichier de configuration (défaut: `/rclone/config/rclone.conf`)

## Exemples

### Sync avec filtres

```bash
podman run --rm \
  -v /data/photos:/rclone/data:ro \
  -v ~/.config/rclone:/rclone/config:ro \
  rclone-sync:latest sync /rclone/data remote:photos \
    --include "*.jpg" \
    --include "*.png" \
    -v
```

### Copy avec limite de bande passante

```bash
podman run --rm \
  -v /data/backup:/rclone/data:ro \
  -v ~/.config/rclone:/rclone/config:ro \
  rclone-sync:latest copy /rclone/data remote:backup \
    --bwlimit 5M \
    -v
```

## Sécurité

- Les volumes source sont montés en lecture seule (`:ro`) par défaut
- Le container tourne en tant que root mais peut être configuré avec un USER si nécessaire
- Les credentials cloud sont dans le fichier rclone.conf qui doit être protégé

## Limitations

- Pas de support FUSE mount dans ce container de base (nécessiterait `--privileged`)
- Configuration rclone doit être préparée en amont
