#!/bin/bash
# Vérifie que le serveur va bien. Renvoie 1 s'il y a un problème.
# Usage : sudo accessi-verif
set -uo pipefail

DOSSIER="/var/backups/accessi"
CERTIFICAT="/etc/accessi/tls.crt"
problemes=0

resultat() {   # resultat <0 si tout va bien> <texte>
    if [ "$1" -eq 0 ]; then
        echo "[OK]       $2"
    else
        echo "[PROBLEME] $2"
        problemes=$((problemes + 1))
    fi
}

if [ "$(id -u)" -ne 0 ]; then
    echo "Lance ce script avec sudo." >&2
    exit 1
fi

for service in accessi nginx accessi-sauvegarde.timer; do
    systemctl is-active --quiet "$service"
    resultat $? "service $service"
done

curl -fs -o /dev/null --max-time 5 --cacert "$CERTIFICAT" https://localhost:8443/
resultat $? "le site répond en HTTPS"

curl -fs -o /dev/null --max-time 5 --cacert "$CERTIFICAT" https://localhost:8443/api/lieux
resultat $? "l'API répond"

openssl x509 -checkend 1209600 -noout -in "$CERTIFICAT" >/dev/null 2>&1
resultat $? "certificat HTTPS valable encore 14 jours"

disque=$(df --output=pcent / | tail -n 1 | tr -dc '0-9')
[ "$disque" -lt 90 ]
resultat $? "disque rempli à $disque %"

memoire=$(free | awk '/^Mem/ {printf "%d", ($2 - $7) * 100 / $2}')
[ "$memoire" -lt 90 ]
resultat $? "mémoire utilisée à $memoire %"

# Une sauvegarde de moins de 26 h : une par jour, avec un peu de marge
[ -n "$(find "$DOSSIER" -name 'accessi-*.db.gz' -mmin -1560 2>/dev/null)" ]
resultat $? "sauvegarde récente"

echo
if [ "$problemes" -eq 0 ]; then
    echo "Tout va bien."
else
    echo "$problemes problème(s). Pour chercher : journalctl -u accessi -n 50"
    exit 1
fi
