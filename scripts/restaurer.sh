#!/bin/bash
# Remet une sauvegarde en place.
# Usage : sudo bash scripts/restaurer.sh [fichier.db.gz]   (sans fichier : la plus récente)
set -euo pipefail

BASE="/var/lib/accessi/accessibilite.db"
DOSSIER="/var/backups/accessi"

if [ "$(id -u)" -ne 0 ]; then
    echo "Lance ce script avec sudo." >&2
    exit 1
fi

sauvegarde="${1:-$(find "$DOSSIER" -maxdepth 1 -name 'accessi-*.db.gz' | sort | tail -n 1)}"
if [ ! -f "$sauvegarde" ]; then
    echo "Aucune sauvegarde trouvée." >&2
    exit 1
fi

# On contrôle la copie avant d'arrêter le site
copie="$(mktemp)"
trap 'rm -f "$copie"' EXIT
gunzip -c "$sauvegarde" > "$copie"
if [ "$(sqlite3 "$copie" 'PRAGMA integrity_check;')" != "ok" ]; then
    echo "Cette sauvegarde est abîmée, je ne touche à rien." >&2
    exit 1
fi

systemctl stop accessi
if [ -f "$BASE" ]; then
    cp -p "$BASE" "$BASE.avant-restauration"
fi
rm -f "$BASE-wal" "$BASE-shm" "$BASE-journal"
install -o accessi -g accessi -m 640 "$copie" "$BASE"
systemctl start accessi
echo "Base restaurée depuis $sauvegarde"
