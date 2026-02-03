#!/bin/bash

# Définir le nom du fichier de log
log_file="delete_files_$(date +"%Y-%m-%d_%H-%M-%S").log"

# Parcourir tous les fichiers .log dans le répertoire courant
for file in *pull*.log; do
    # Vérifier si le fichier contient les deux phrases
    if grep -q "NO FILES UPDATED!" "$file" && grep -q "NO FILES DELETED!" "$file"; then
        # Récupérer les 15 premiers caractères du nom du fichier
        prefix=${file:0:15}

        # Supprimer tous les fichiers .log avec le même préfixe
        for f in "$prefix"*.log; do
            rm "$f"
            echo "$(date +"%Y-%m-%d %H:%M:%S") - Fichier supprimé : $f" >> "$log_file"
        done
    fi
done
