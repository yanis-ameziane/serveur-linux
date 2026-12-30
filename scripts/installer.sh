#!/bin/bash
# Installe Accessi'Lieux sur Ubuntu. On peut le relancer : il ne touche ni à la base ni à la clé.
# Usage : sudo bash scripts/installer.sh
set -euo pipefail

DEPOT="https://github.com/yanis-ameziane/accessi-lieux.git"
CODE="/opt/accessi"
DONNEES="/var/lib/accessi"
SAUVEGARDES="/var/backups/accessi"
SITE="/var/www/accessi"
CONF="/etc/accessi"
PROJET="$(cd "$(dirname "$0")/.." && pwd)"

etape() { echo; echo "== $1"; }

if [ "$(id -u)" -ne 0 ]; then
    echo "Lance ce script avec sudo." >&2
    exit 1
fi
if [ ! -d /run/systemd/system ]; then
    echo "systemd n'est pas actif sur cette machine (voir le README)." >&2
    exit 1
fi

etape "1/6 Paquets"
apt-get update -qq
apt-get install -y -qq python3-venv git nginx sqlite3 curl openssl

etape "2/6 Utilisateur accessi"
# Compte système : pas de mot de passe, et impossible de s'y connecter
if ! id accessi >/dev/null 2>&1; then
    useradd --system --user-group --home-dir "$DONNEES" --shell /usr/sbin/nologin accessi
fi

etape "3/6 Code"
mkdir -p "$CODE"
if [ -d "$CODE/source/.git" ]; then
    git -C "$CODE/source" pull --ff-only
else
    git clone --depth 1 "$DEPOT" "$CODE/source"
fi
python3 -m venv "$CODE/venv"
"$CODE/venv/bin/pip" install --quiet -r "$CODE/source/Backend/requirements.txt" gunicorn

# Le site appelle /api (Nginx) au lieu du port 5000
rm -rf "$SITE"
cp -r "$CODE/source/frontend" "$SITE"
sed -i 's|http://127.0.0.1:5000|/api|' "$SITE/app.js"

etape "4/6 Base de données, clé et certificat"
install -d -o accessi -g accessi -m 750 "$DONNEES" "$SAUVEGARDES"
if [ ! -f "$DONNEES/accessibilite.db" ]; then
    install -o accessi -g accessi -m 640 "$CODE/source/Backend/accessibilite.db" "$DONNEES/accessibilite.db"
fi
install -d -m 750 "$CONF"
if [ ! -f "$CONF/accessi.env" ]; then
    # La clé est tirée au hasard ici et ne va jamais sur GitHub
    install -m 600 /dev/null "$CONF/accessi.env"
    {
        echo "DB_PATH=$DONNEES/accessibilite.db"
        echo "SECRET_KEY=$(python3 -c 'import secrets; print(secrets.token_hex(32))')"
    } > "$CONF/accessi.env"
fi

# Certificat HTTPS signé par la machine elle-même, refait s'il expire dans moins de 30 jours
if ! openssl x509 -checkend 2592000 -noout -in "$CONF/tls.crt" >/dev/null 2>&1; then
    install -m 600 /dev/null "$CONF/tls.key"
    openssl req -x509 -newkey rsa:2048 -nodes -days 365 -subj "/CN=localhost" \
        -addext "subjectAltName=DNS:localhost,IP:127.0.0.1" \
        -keyout "$CONF/tls.key" -out "$CONF/tls.crt" 2>/dev/null
fi

etape "5/6 Services"
install -m 755 "$PROJET/scripts/sauvegarde.sh" /usr/local/sbin/accessi-sauvegarde
install -m 755 "$PROJET/scripts/verif.sh" /usr/local/sbin/accessi-verif
install -m 644 "$PROJET"/config/accessi*.service "$PROJET"/config/accessi*.timer /etc/systemd/system/
systemctl daemon-reload
systemctl enable accessi.service
systemctl restart accessi.service
# Au démarrage, l'API prépare la base : on attend qu'elle réponde avant de sauvegarder
if ! curl -fs -o /dev/null --retry 30 --retry-delay 1 --retry-connrefused http://127.0.0.1:5000/categories; then
    echo "L'API ne répond pas. Pour chercher : journalctl -u accessi -n 50" >&2
    exit 1
fi
systemctl enable --now accessi-sauvegarde.timer
systemctl start accessi-sauvegarde.service

etape "6/6 Nginx"
install -m 644 "$PROJET/config/nginx-accessi.conf" /etc/nginx/sites-available/accessi
ln -sf /etc/nginx/sites-available/accessi /etc/nginx/sites-enabled/accessi
# Le site d'exemple de Nginx ne sert à rien ici
rm -f /etc/nginx/sites-enabled/default
nginx -t
systemctl enable nginx
systemctl reload-or-restart nginx

sleep 2
etape "Vérification"
/usr/local/sbin/accessi-verif
echo
echo "Le site est sur https://localhost:8443"
