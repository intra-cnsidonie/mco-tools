# mco-tools

Outils de gestion pour les opérations MCO (Maintien en Condition Opérationnelle).

## Table des matières

- [Backup](#backup)
  - [Description](#description)
  - [Prérequis](#prérequis)
  - [Installation](#installation)
  - [Configuration](#configuration)
  - [Utilisation](#utilisation)
  - [Tests](#tests)
  - [Sécurité](#sécurité)
- [Structure du projet](#structure-du-projet)
- [Contribution](#contribution)

---

## Backup

### Description

Module de sauvegarde et restauration basé sur **Duplicati** et **Podman**. Ce système permet de :
- Créer des sauvegardes chiffrées avec AES
- Restaurer des sauvegardes complètes
- Gérer les secrets de chiffrement de manière sécurisée via Podman secrets
- Automatiser les opérations via des fichiers de configuration TOML

L'architecture utilise des conteneurs Podman pour isoler l'environnement de backup et garantir la reproductibilité.

### Prérequis

- **Podman** installé et configuré
- **Python 3** (avec le module `tomllib` pour Python 3.11+, ou `tomli` pour versions antérieures)
- **Bash** ou **sh** compatible POSIX
- Image Docker Duplicati : `local/duplicati_ubi10:2.2.0.1_stable_2025-11-09` (ou personnalisée)

### Installation

1. Cloner le repository :
```bash
git clone <repo-url>
cd mco-tools/backup
```

2. Construire l'image Duplicati (optionnel) :
```bash
./scripts/podman_build.sh
```

3. Créer un secret Podman pour vos sauvegardes :
```bash
./scripts/create_podman_secret.sh my-backup-secret
```

### Configuration

#### Fichier de configuration TOML

Créez un fichier de configuration pour chaque source de backup. Exemple `my-backup-env.toml` :

```toml
[general]
BACKUP_NAME = "my_backup"

[duplicati]
DUPLICATI_CONFIG = "/path/to/config"
SOURCE_DIR = "/path/to/source"
BACKUP_DIR = "/path/to/backup"
PODMAN_SECRET = "secret_${BACKUP_NAME}"
EXTRA_ARGS = [
    "--dblock-size=50MB",
    "--zip-compression-level=6"
]
```

**Variables :**
- `BACKUP_NAME` : Nom unique de la sauvegarde
- `DUPLICATI_CONFIG` : Répertoire pour la configuration Duplicati (base de données locale)
- `SOURCE_DIR` : Répertoire source à sauvegarder
- `BACKUP_DIR` : Répertoire de destination des backups
- `PODMAN_SECRET` : Nom du secret Podman contenant la passphrase (supporte `${BACKUP_NAME}`)
- `EXTRA_ARGS` : Arguments supplémentaires pour Duplicati CLI (optionnel)

### Utilisation

#### 1. Créer un secret Podman

```bash
./scripts/create_podman_secret.sh secret_my_backup
```

Le script vous demandera interactivement le mot de passe (avec confirmation).

**Options disponibles :**
```bash
# Supprimer un secret
./scripts/create_podman_secret.sh --delete secret_my_backup

# Aide
./scripts/create_podman_secret.sh --help
```

#### 2. Effectuer une sauvegarde

```bash
./scripts/run_backup.sh /path/to/my-backup-env.toml
```

Le script va :
1. Lire la configuration TOML
2. Vérifier l'existence du secret Podman
3. Monter les volumes nécessaires en lecture seule
4. Exécuter Duplicati pour créer un backup chiffré
5. Générer des fichiers `.dlist`, `.dblock`, et `.dindex` dans le répertoire de backup

#### 3. Restaurer une sauvegarde

```bash
./scripts/run_restore_full.sh /path/to/backup /path/to/restore
```

Le script vous demandera la passphrase de manière interactive et sécurisée, puis restaurera tous les fichiers.

**Exemple :**
```bash
./scripts/run_restore_full.sh \
  /backups/my_backup \
  /tmp/restore_destination
```

Les fichiers seront restaurés dans `/tmp/restore_destination/files/`.

### Tests

Un script de test unitaire complet est disponible pour valider le cycle backup/restore :

```bash
./scripts/unit_test_backup_restore.sh
```

**Options :**
```bash
# Exécuter les tests et conserver les fichiers générés
./scripts/unit_test_backup_restore.sh --no-cleanup

# Aide
./scripts/unit_test_backup_restore.sh --help
```

**Ce que teste le script :**
- ✅ Création et suppression du secret Podman
- ✅ Exécution du backup via `run_backup.sh`
- ✅ Vérification de la présence des fichiers `.dlist`, `.dblock`, `.dindex`
- ✅ Restauration complète via `run_restore_full.sh`
- ✅ Comparaison bit-à-bit des fichiers restaurés avec les sources

### Sécurité

Le projet suit plusieurs principes de sécurité :

#### Gestion des secrets
- **Secrets Podman** : Les passphrases sont stockées dans des secrets Podman, jamais en clair dans les scripts
- **Lecture interactive** : Utilisation de `read -s` pour masquer la saisie des mots de passe
- **Montage read-only** : Les secrets sont montés en lecture seule dans `/run/secrets/`
- **Pas de logs** : Les passphrases ne sont jamais loggées ou affichées
- **Nettoyage** : Les variables contenant des secrets sont explicitement supprimées avec `unset`

#### Conteneurisation
- **Userns keep-id** : Utilisation de l'ID utilisateur courant dans le conteneur
- **Volumes read-only** : Les sources sont montées en lecture seule (`:ro`)
- **Tmpfs** : Utilisation de tmpfs pour les fichiers temporaires
- **Isolation** : Chaque backup s'exécute dans un conteneur isolé et éphémère

#### Bonnes pratiques
- Scripts en mode strict : `set -eu` pour arrêter en cas d'erreur
- Validation des entrées : Vérification de l'existence des répertoires et secrets
- Confirmation pour les suppressions : Demande de confirmation avant de supprimer un secret

### Scripts disponibles

| Script | Description |
|--------|-------------|
| `create_podman_secret.sh` | Créer ou supprimer un secret Podman interactivement |
| `run_backup.sh` | Lancer une sauvegarde depuis un fichier TOML |
| `run_restore_full.sh` | Restaurer une sauvegarde complète |
| `podman_build.sh` | Construire l'image Docker Duplicati (si nécessaire) |
| `unit_test_backup_restore.sh` | Test unitaire du cycle complet |

## Structure du projet

```
mco-tools/
├── README.md
├── backup/
│   ├── .cicd/
│   │   └── docker/
│   │       └── entrypoint.sh              # Entrypoint du conteneur Duplicati
│   ├── scripts/
│   │   ├── create_podman_secret.sh        # Gestion des secrets Podman
│   │   ├── podman_build.sh                # Construction de l'image
│   │   ├── run_backup.sh                  # Exécution des backups
│   │   ├── run_restore_full.sh            # Restauration complète
│   │   └── unit_test_backup_restore.sh    # Tests unitaires
│   └── tests/
│       ├── duplicati/                     # Répertoires de test
│       │   ├── backup/
│       │   ├── config/
│       │   ├── env/
│       │   │   └── source1_dir11-env.toml
│       │   └── restore/
│       ├── source1/
│       │   └── dir11/
│       └── source2/
│           └── dir21/
└── scripts/
    └── kif-kroker/
```

## Contribution

### Développement

1. Créer une branche pour vos modifications
2. Exécuter les tests avant de committer : `./scripts/unit_test_backup_restore.sh`
3. Suivre les principes de sécurité décrits ci-dessus
4. Documenter toute nouvelle fonctionnalité

### Convention de code

- Scripts shell : Mode strict (`set -eu`), syntaxe POSIX si possible
- Commentaires en français
- Messages utilisateur clairs et explicites
- Gestion d'erreur robuste

## Licence

[À définir]

## Auteurs

[À définir]

## Support

Pour signaler un bug ou demander une fonctionnalité, ouvrir une issue sur le repository.

---

## Changelog

### [v1.0.0] - Version initiale

#### Backup
- **CI/CD** :
  - Création de l'image Duplicati

- **Scripts** :
  - `create_podman_secret.sh` pour gérer les secrets Podman
  - `podman_build.sh` pour construire l'image Duplicati
  - `run_backup.sh` pour exécuter les backups
  - `run_restore_full.sh` pour restaurer les backups
  - `unit_test_backup_restore.sh` pour tester le cycle complet

- **Logging**

#### Sync-Cloud
- **CI/CD** :
  - Création de l'image rclone

- **Scripts** :
  - `podman_build.sh` pour construire l'image rclone
  - `run_copy.sh` pour exécuter les synchronisations vers le cloud

- **Logging**
