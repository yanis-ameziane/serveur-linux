#!/bin/bash
# Installe SSH et n'autorise que la connexion par clé (ni mot de passe, ni root).
# Usage : sudo bash scripts/ssh.sh chemin/vers/cle.pub
set -euo pipefail

if [ "$(id -u)" -ne 0 ]; then
    echo "Lance ce script avec sudo." >&2
    exit 1
fi
utilisateur="${SUDO_USER:-root}"
if [ "$utilisateur" = "root" ]; then
    echo "Lance ce script avec sudo depuis ton compte normal, pas depuis root." >&2
    exit 1
fi
cle="${1:-}"
if [ ! -f "$cle" ]; then
    echo "Usage : sudo bash scripts/ssh.sh chemin/vers/cle.pub" >&2
    exit 1
fi
# Une clé privée ne doit jamais quitter le PC où elle a été créée
if grep -q "PRIVATE KEY" "$cle"; then
    echo "C'est ta clé privée ! Donne le fichier qui finit par .pub" >&2
    exit 1
fi
# ssh-keygen contrôle la clé avant qu'on installe le serveur
if ! command -v ssh-keygen >/dev/null; then
    apt-get update -qq
    apt-get install -y -qq openssh-client
fi
if ! ssh-keygen -l -f "$cle" >/dev/null 2>&1; then
    echo "$cle n'est pas une clé publique valide." >&2
    exit 1
fi

apt-get update -qq
apt-get install -y -qq openssh-server

# La clé d'abord, le verrouillage ensuite : sinon on peut s'enfermer dehors
maison="$(getent passwd "$utilisateur" | cut -d: -f6)"
groupe="$(id -gn "$utilisateur")"
autorisees="$maison/.ssh/authorized_keys"
install -d -o "$utilisateur" -g "$groupe" -m 700 "$maison/.ssh"
touch "$autorisees"
ligne="$(tr -d '\r' < "$cle")"
if ! grep -qxF "$ligne" "$autorisees"; then
    echo "$ligne" >> "$autorisees"
fi
chown "$utilisateur:$groupe" "$autorisees"
chmod 600 "$autorisees"

# SSH garde la première valeur lue : le 00- fait passer ce fichier avant les autres
reglages=/etc/ssh/sshd_config.d/00-accessi.conf
cat > "$reglages" <<FIN
PermitRootLogin no
PasswordAuthentication no
KbdInteractiveAuthentication no
PubkeyAuthentication yes
AllowUsers $utilisateur
MaxAuthTries 3
X11Forwarding no
FIN
chmod 644 "$reglages"

mkdir -p /run/sshd
if ! sshd -t; then
    rm -f "$reglages"
    echo "Réglage SSH refusé, je l'enlève." >&2
    exit 1
fi
systemctl enable ssh
systemctl restart ssh

echo
echo "SSH est prêt. Depuis PowerShell : ssh $utilisateur@localhost"
