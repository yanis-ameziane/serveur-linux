# Serveur Linux pour Accessi'Lieux

Scripts et configuration pour faire tourner [Accessi'Lieux](https://github.com/yanis-ameziane/accessi-lieux) sur un serveur Ubuntu : service systemd, Nginx, HTTPS, SSH, sauvegardes et vérification.

Testé sur Ubuntu 24.04 et 26.04. Prévu pour un serveur Ubuntu ou Ubuntu sous Windows (WSL).

## Comment ça marche
```mermaid
flowchart LR
  N[Navigateur] -->|HTTPS, port 8443| X[Nginx]
  X -->|/| F[Fichiers du site]
  X -->|/api/| A[API : gunicorn, port 5000 interne]
  A --> B[(Base SQLite)]
  T[Timer systemd, 3 h] --> S[Sauvegarde]
  B --> S
```

## Installer
```bash
git clone https://github.com/yanis-ameziane/serveur-linux.git
cd serveur-linux
sudo bash scripts/installer.sh
```
Le site est ensuite sur https://localhost:8443 (http://localhost:8080 y renvoie). On peut relancer le script pour mettre à jour : il garde la base et la clé.

Le navigateur affiche un avertissement : le certificat est signé par la machine elle-même, pas par une autorité reconnue. Avec un vrai nom de domaine, on utiliserait Let's Encrypt.

## Activer SSH
Créer une clé sur son PC avec `ssh-keygen -t ed25519`, puis donner la partie **publique** au serveur :
```bash
sudo bash scripts/ssh.sh chemin/vers/id_ed25519.pub
```

## Commandes utiles
| Commande | Rôle |
|---|---|
| `sudo accessi-verif` | Dire si tout va bien |
| `systemctl status accessi` | État de l'API |
| `journalctl -u accessi -f` | Journaux de l'API en direct |
| `sudo systemctl start accessi-sauvegarde` | Sauvegarder maintenant |
| `sudo bash scripts/restaurer.sh` | Remettre la dernière sauvegarde |
| `sudo bash scripts/desinstaller.sh` | Enlever l'application (`--tout` : base et sauvegardes aussi) |

## Où sont les fichiers
| Dossier | Contenu |
|---|---|
| `/opt/accessi` | Code et environnement Python |
| `/etc/accessi/accessi.env` | Chemin de la base et clé secrète, lisible par root seulement |
| `/etc/accessi/tls.crt` et `tls.key` | Certificat HTTPS et sa clé |
| `/etc/ssh/sshd_config.d/00-accessi.conf` | Réglages SSH |
| `/var/lib/accessi` | Base de données |
| `/var/backups/accessi` | 7 dernières sauvegardes |
| `/var/www/accessi` | Fichiers du site |

## Choix faits
- L'API tourne avec un compte `accessi` qui n'a pas de mot de passe et ne peut pas se connecter.
- Avec `ProtectSystem=strict`, elle ne peut écrire que dans son dossier de données.
- Elle écoute sur `127.0.0.1` : on n'y accède qu'en passant par Nginx.
- La clé secrète est créée pendant l'installation. Elle n'est jamais dans le dépôt.
- SSH : connexion par clé seulement, jamais en root, et un seul compte autorisé.
- La sauvegarde utilise `.backup` de SQLite, qui reste correcte même si l'API écrit en même temps.

## Limites
- Les sauvegardes sont sur la même machine : si le disque meurt, elles sont perdues aussi.
- Le certificat HTTPS convient pour une machine de test, pas pour un site public.
- Pas encore de pare-feu.
- `desinstaller.sh` ne touche pas à SSH, pour ne pas rouvrir la connexion par mot de passe.
- Sous WSL, le serveur s'arrête quand WSL s'arrête.

## Si « systemd n'est pas actif » sous WSL
Ajouter ces deux lignes dans `/etc/wsl.conf`, puis taper `wsl --shutdown` dans PowerShell et rouvrir Ubuntu :
```ini
[boot]
systemd=true
```
