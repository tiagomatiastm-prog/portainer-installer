# Portainer Installer

Installation automatisée de **Portainer Community Edition** (gestion centralisée de Docker) sur Debian 13.

## Présentation

Portainer est une plateforme de gestion Docker avec interface web qui permet de :
- **Gérer plusieurs serveurs Docker** depuis une seule interface
- Visualiser et gérer les containers, images, volumes, réseaux
- Déployer des applications via des stacks (docker-compose)
- Gérer les utilisateurs et les permissions (RBAC)
- Monitorer les ressources (CPU, RAM, réseau)
- Accéder aux logs et aux shells des containers

## Architecture

### Mode Serveur (Server)
Le serveur Portainer est l'interface web centrale qui :
- S'installe sur **une seule VM** (votre VM d'administration)
- Expose l'interface web sur le port 9000 (HTTP) ou 9443 (HTTPS)
- Se connecte aux agents distants pour gérer les autres VMs

### Mode Agent (Agent)
Les agents Portainer s'installent sur **chaque VM Docker** à gérer :
- Écoutent sur le port 9001
- Communiquent avec le serveur Portainer
- Permettent la gestion à distance du daemon Docker local

## Méthodes d'installation

### Installation du Serveur Portainer

#### Méthode 1 : Installation rapide

```bash
curl -fsSL https://raw.githubusercontent.com/tiagomatiastm-prog/portainer-installer/master/install-portainer.sh | sudo bash -s -- \
  --mode server \
  --domain portainer.example.com \
  --email admin@example.com
```

#### Méthode 2 : Installation manuelle

```bash
git clone https://github.com/tiagomatiastm-prog/portainer-installer.git
cd portainer-installer
sudo ./install-portainer.sh --mode server --domain portainer.example.com
```

### Installation d'un Agent Portainer

Sur chaque VM Docker à gérer :

```bash
curl -fsSL https://raw.githubusercontent.com/tiagomatiastm-prog/portainer-installer/master/install-portainer.sh | sudo bash -s -- \
  --mode agent \
  --server-url portainer.example.com
```

## Options disponibles

| Option | Description | Défaut | Serveur | Agent |
|--------|-------------|--------|---------|-------|
| `--mode` | Mode d'installation (`server` ou `agent`) | **Requis** | ✅ | ✅ |
| `--domain` | Nom de domaine pour le serveur | `portainer.local` | ✅ | ❌ |
| `--email` | Email administrateur | `admin@localhost` | ✅ | ❌ |
| `--reverse-proxy` | Mode reverse proxy (127.0.0.1) | `false` | ✅ | ❌ |
| `--bind-address` | Adresse IP d'écoute | `0.0.0.0` | ✅ | ✅ |
| `--port` | Port du serveur | `9000` | ✅ | ❌ |
| `--agent-port` | Port de l'agent | `9001` | ❌ | ✅ |
| `--server-url` | URL du serveur (pour agent) | - | ❌ | ⚠️ Info |
| `--data-dir` | Répertoire des données | `/opt/portainer` | ✅ | ✅ |

**Ordre de priorité** : Arguments CLI > Variables d'environnement > Valeurs par défaut

## Configuration post-installation

### 1. Premier accès au serveur Portainer

- **Sans reverse proxy** : `http://IP_SERVEUR:9000`
- **Avec reverse proxy** : `https://portainer.example.com`

### 2. Création du compte administrateur

Au premier accès :
1. Définir le **nom d'utilisateur** et **mot de passe** admin
2. Choisir "**Get Started**" pour gérer le Docker local

### 3. Ajout d'agents distants

Dans Portainer :
1. Menu **Environments** → **Add environment**
2. Choisir **Docker Standalone** (Agent)
3. Entrer les informations :
   - **Name** : Nom de la VM (ex: `vm-vaultwarden`)
   - **Environment URL** : `IP_VM:9001` (ex: `172.16.25.90:9001`)
4. Cliquer sur **Connect**

### 4. Configuration HTTPS (recommandé)

Pour sécuriser l'accès au serveur Portainer, configurez un reverse proxy avec HTTPS.

Voir [REVERSE_PROXY.md](REVERSE_PROXY.md) pour Nginx, Caddy, Traefik.

## Gestion du service

### Serveur Portainer

```bash
# Statut
sudo systemctl status portainer

# Démarrer
sudo systemctl start portainer

# Arrêter
sudo systemctl stop portainer

# Redémarrer
sudo systemctl restart portainer

# Logs
sudo docker logs portainer
sudo docker logs -f portainer
```

### Agent Portainer

```bash
# Statut
sudo systemctl status portainer-agent

# Démarrer
sudo systemctl start portainer-agent

# Arrêter
sudo systemctl stop portainer-agent

# Redémarrer
sudo systemctl restart portainer-agent

# Logs
sudo docker logs portainer_agent
sudo docker logs -f portainer_agent
```

## Backup et restauration

### Backup du serveur

```bash
# Arrêter Portainer
sudo systemctl stop portainer

# Backup des données
sudo tar -czf portainer-backup-$(date +%Y%m%d).tar.gz /opt/portainer/data

# Redémarrer Portainer
sudo systemctl start portainer
```

### Restauration

```bash
# Arrêter Portainer
sudo systemctl stop portainer

# Restaurer les données
sudo tar -xzf portainer-backup-YYYYMMDD.tar.gz -C /

# Redémarrer Portainer
sudo systemctl start portainer
```

## Fichiers importants

- **Installation** :
  - `install-portainer.sh` - Script d'installation principal
- **Configuration Serveur** :
  - `/opt/portainer/data/` - Base de données et configuration
  - `/etc/systemd/system/portainer.service` - Service systemd
  - `/root/portainer-info.txt` - Informations de connexion
- **Configuration Agent** :
  - `/etc/systemd/system/portainer-agent.service` - Service systemd
  - `/root/portainer-agent-info.txt` - Informations de l'agent

## Scénario d'utilisation typique

### Infrastructure exemple

```
┌─────────────────────────────────────────────┐
│  VM Admin (172.16.25.90)                    │
│  ┌────────────────────────────────┐         │
│  │   Portainer Server :9000       │◄────┐   │
│  └────────────────────────────────┘     │   │
└─────────────────────────────────────────┼───┘
                                          │
                 ┌────────────────────────┼────────────────────────┐
                 │                        │                        │
        ┌────────▼────────┐     ┌────────▼────────┐     ┌────────▼────────┐
        │ VM 1            │     │ VM 2            │     │ VM 3            │
        │ Agent :9001     │     │ Agent :9001     │     │ Agent :9001     │
        │ - Vaultwarden   │     │ - NetBox        │     │ - CloudBeaver   │
        │ - Step-CA       │     │ - SquashTM      │     │ - Semaphore     │
        └─────────────────┘     └─────────────────┘     └─────────────────┘
```

### Étapes d'installation

1. **Sur la VM Admin** : Installer Portainer Server
   ```bash
   sudo ./install-portainer.sh --mode server --domain portainer.ysalinde.fr
   ```

2. **Sur chaque VM Docker** : Installer Portainer Agent
   ```bash
   sudo ./install-portainer.sh --mode agent
   ```

3. **Dans Portainer** : Ajouter chaque environnement
   - Aller sur `http://IP_ADMIN:9000`
   - Créer le compte admin
   - Menu **Environments** → **Add environment**
   - Ajouter chaque agent : `IP_VM:9001`

4. **Gérer vos containers** depuis une seule interface ! 🎉

## Sécurité

- **HTTPS recommandé** : Utilisez un reverse proxy pour sécuriser l'accès
- **Firewall** :
  - Serveur : Ouvrir port 9000 (ou uniquement 80/443 si reverse proxy)
  - Agent : Ouvrir port 9001 uniquement vers l'IP du serveur Portainer
- **Mot de passe fort** : Utilisez un mot de passe robuste pour l'admin
- **Backup régulier** : Sauvegarder `/opt/portainer/data` régulièrement
- **RBAC** : Utiliser les rôles pour limiter les accès

## Mise à jour

### Serveur

```bash
cd /opt/portainer
sudo docker pull portainer/portainer-ce:latest
sudo systemctl restart portainer
```

### Agent

```bash
sudo docker pull portainer/agent:latest
sudo systemctl restart portainer-agent
```

## Désinstallation

### Serveur

```bash
sudo systemctl stop portainer
sudo systemctl disable portainer
sudo rm /etc/systemd/system/portainer.service
sudo systemctl daemon-reload
sudo docker rm -f portainer
sudo docker volume rm portainer_data
sudo rm -rf /opt/portainer
sudo rm /root/portainer-info.txt
```

### Agent

```bash
sudo systemctl stop portainer-agent
sudo systemctl disable portainer-agent
sudo rm /etc/systemd/system/portainer-agent.service
sudo systemctl daemon-reload
sudo docker rm -f portainer_agent
sudo rm /root/portainer-agent-info.txt
```

## Fonctionnalités Portainer

### Gestion des Containers
- Lister, démarrer, arrêter, redémarrer, supprimer
- Accès aux logs en temps réel
- Terminal/console intégré
- Inspection des détails (ressources, variables, volumes)

### Gestion des Stacks
- Déployer des applications docker-compose
- Éditeur de fichier compose intégré
- Templates d'applications prêtes à l'emploi

### Gestion des Images
- Lister les images locales
- Pull depuis Docker Hub ou registres privés
- Supprimer les images inutilisées

### Gestion des Volumes et Réseaux
- Créer, supprimer, inspecter
- Visualiser les connexions

### Monitoring
- Utilisation CPU, RAM, réseau par container
- Graphiques en temps réel
- Alertes (version Business)

### Utilisateurs et Permissions
- Créer des utilisateurs et des équipes
- Attribuer des rôles (admin, user, read-only)
- Limiter l'accès par environnement

## Support

- **Documentation officielle** : https://docs.portainer.io/
- **Forum communauté** : https://community.portainer.io/
- **GitHub** : https://github.com/portainer/portainer

## License

Ce projet d'installation est fourni sous licence MIT. Portainer Community Edition est sous licence Zlib.
