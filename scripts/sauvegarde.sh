#!/bin/bash
# Sauvegarde la base et garde les 7 dernières copies
set -euo pipefail

BASE="${BASE:-/var/lib/accessi/accessibilite.db}"
DOSSIER="${DOSSIER:-/var/backups/accessi}"
A_GARDER=7

fichier="$DOSSIER/accessi-$(date +%Y%m%d-%H%M%S).db"
trap 'rm -f "$fichier"' ERR

# .backup copie la base proprement même si l'API écrit dedans (un simple cp pourrait la couper en deux)
# .timeout : si la base est occupée, on attend jusqu'à 30 secondes
sqlite3 -cmd ".timeout 30000" "$BASE" ".backup '$fichier'"

# Une sauvegarde abîmée ne sert à rien : on la contrôle avant de la garder
if [ "$(sqlite3 "$fichier" 'PRAGMA integrity_check;')" != "ok" ]; then
    echo "Sauvegarde abîmée, je la supprime" >&2
    rm -f "$fichier"
    exit 1
fi
gzip -f "$fichier"
echo "Sauvegarde créée : $fichier.gz"

# Le nom contient la date : l'ordre alphabétique est donc l'ordre du temps
find "$DOSSIER" -maxdepth 1 -name 'accessi-*.db.gz' | sort -r | tail -n +$((A_GARDER + 1)) | xargs -r rm -f
