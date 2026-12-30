#!/bin/bash
# Enlève l'application. La base et les sauvegardes restent, sauf avec --tout.
# Usage : sudo bash scripts/desinstaller.sh [--tout]
set -euo pipefail

if [ "$(id -u)" -ne 0 ]; then
    echo "Lance ce script avec sudo." >&2
    exit 1
fi

systemctl disable --now accessi.service accessi-sauvegarde.timer 2>/dev/null || true
rm -f /etc/systemd/system/accessi.service /etc/systemd/system/accessi-sauvegarde.service \
      /etc/systemd/system/accessi-sauvegarde.timer
systemctl daemon-reload

rm -f /etc/nginx/sites-enabled/accessi /etc/nginx/sites-available/accessi
systemctl reload nginx 2>/dev/null || true
rm -f /usr/local/sbin/accessi-sauvegarde /usr/local/sbin/accessi-verif
rm -rf /opt/accessi /var/www/accessi

if [ "${1:-}" = "--tout" ]; then
    rm -rf /var/lib/accessi /var/backups/accessi /etc/accessi
    userdel accessi 2>/dev/null || true
    echo "Tout est supprimé, base et sauvegardes comprises."
else
    echo "Application enlevée. La base est toujours dans /var/lib/accessi."
fi
