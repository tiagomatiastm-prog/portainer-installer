#!/bin/bash

#######################################################
# Script d'installation de Portainer sur Debian 13
# Auteur: Tiago Matias
# Date: 2025-11-01
#######################################################

set -euo pipefail

# Couleurs pour les messages
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

LOGFILE="/var/log/portainer-install.log"

# Fonction d'affichage
log() {
    echo -e "${GREEN}[$(date +'%Y-%m-%d %H:%M:%S')]${NC} $1" | tee -a "$LOGFILE"
}

error() {
    echo -e "${RED}[ERREUR]${NC} $1" | tee -a "$LOGFILE" >&2
}

warning() {
    echo -e "${YELLOW}[ATTENTION]${NC} $1" | tee -a "$LOGFILE"
}

info() {
    echo -e "${BLUE}[INFO]${NC} $1" | tee -a "$LOGFILE"
}

# Fonction d'aide
show_help() {
    cat << EOF
Usage: $0 --mode <server|agent> [OPTIONS]

Installation automatisée de Portainer Community Edition

OPTIONS COMMUNES:
    --mode MODE              Mode d'installation : "server" ou "agent" (REQUIS)
    --bind-address IP        Adresse IP d'écoute (défaut: 0.0.0.0)
    --data-dir PATH          Répertoire des données (défaut: /opt/portainer)
    -h, --help               Afficher cette aide

OPTIONS SERVEUR (--mode server):
    --domain DOMAIN          Nom de domaine (défaut: portainer.local)
    --email EMAIL            Email administrateur (défaut: admin@localhost)
    --reverse-proxy          Mode reverse proxy (écoute sur 127.0.0.1)
    --port PORT              Port d'écoute (défaut: 9000)
    --https-port PORT        Port HTTPS (défaut: 9443)

OPTIONS AGENT (--mode agent):
    --agent-port PORT        Port de l'agent (défaut: 9001)
    --server-url URL         URL du serveur Portainer (info uniquement)

EXEMPLES:

    # Installation du serveur (interface web centrale)
    $0 --mode server --domain portainer.example.com --email admin@example.com

    # Installation du serveur avec reverse proxy
    $0 --mode server --domain portainer.example.com --reverse-proxy

    # Installation d'un agent sur une VM distante
    $0 --mode agent

    # Installation d'un agent avec port personnalisé
    $0 --mode agent --agent-port 9002

VARIABLES D'ENVIRONNEMENT:
    MODE                     Équivalent à --mode
    DOMAIN_NAME              Équivalent à --domain
    ADMIN_EMAIL              Équivalent à --email
    BEHIND_REVERSE_PROXY     Équivalent à --reverse-proxy (true/false)
    BIND_ADDRESS             Équivalent à --bind-address
    PORTAINER_PORT           Équivalent à --port
    PORTAINER_HTTPS_PORT     Équivalent à --https-port
    PORTAINER_AGENT_PORT     Équivalent à --agent-port
    DATA_DIR                 Équivalent à --data-dir

Ordre de priorité: Arguments CLI > Variables d'env > Valeurs par défaut

EOF
}

# Valeurs par défaut
MODE="${MODE:-}"
DOMAIN_NAME="${DOMAIN_NAME:-portainer.local}"
ADMIN_EMAIL="${ADMIN_EMAIL:-admin@localhost}"
BEHIND_REVERSE_PROXY="${BEHIND_REVERSE_PROXY:-false}"
BIND_ADDRESS="${BIND_ADDRESS:-}"
PORTAINER_PORT="${PORTAINER_PORT:-9000}"
PORTAINER_HTTPS_PORT="${PORTAINER_HTTPS_PORT:-9443}"
PORTAINER_AGENT_PORT="${PORTAINER_AGENT_PORT:-9001}"
SERVER_URL=""
DATA_DIR="${DATA_DIR:-/opt/portainer}"

# Parser les arguments CLI
while [[ $# -gt 0 ]]; do
    case $1 in
        --mode)
            MODE="$2"
            shift 2
            ;;
        --domain)
            DOMAIN_NAME="$2"
            shift 2
            ;;
        --email)
            ADMIN_EMAIL="$2"
            shift 2
            ;;
        --reverse-proxy)
            BEHIND_REVERSE_PROXY="true"
            shift
            ;;
        --bind-address)
            BIND_ADDRESS="$2"
            shift 2
            ;;
        --port)
            PORTAINER_PORT="$2"
            shift 2
            ;;
        --https-port)
            PORTAINER_HTTPS_PORT="$2"
            shift 2
            ;;
        --agent-port)
            PORTAINER_AGENT_PORT="$2"
            shift 2
            ;;
        --server-url)
            SERVER_URL="$2"
            shift 2
            ;;
        --data-dir)
            DATA_DIR="$2"
            shift 2
            ;;
        -h|--help)
            show_help
            exit 0
            ;;
        *)
            error "Option inconnue: $1"
            show_help
            exit 1
            ;;
    esac
done

# Vérification du mode
if [ -z "$MODE" ]; then
    error "Le paramètre --mode est obligatoire (server ou agent)"
    show_help
    exit 1
fi

if [ "$MODE" != "server" ] && [ "$MODE" != "agent" ]; then
    error "Mode invalide: $MODE (doit être 'server' ou 'agent')"
    exit 1
fi

# Déterminer l'adresse de bind si non spécifiée
if [ -z "$BIND_ADDRESS" ]; then
    if [ "$MODE" = "server" ] && [ "$BEHIND_REVERSE_PROXY" = "true" ]; then
        BIND_ADDRESS="127.0.0.1"
    else
        BIND_ADDRESS="0.0.0.0"
    fi
fi

# Vérification root
if [ "$EUID" -ne 0 ]; then
    error "Ce script doit être exécuté en tant que root"
    exit 1
fi

log "============================================"
if [ "$MODE" = "server" ]; then
    log "  Installation de Portainer Server"
else
    log "  Installation de Portainer Agent"
fi
log "============================================"
info "Mode: $MODE"
if [ "$MODE" = "server" ]; then
    info "Domaine: $DOMAIN_NAME"
    info "Email: $ADMIN_EMAIL"
    info "Reverse proxy: $BEHIND_REVERSE_PROXY"
    info "Bind address: $BIND_ADDRESS"
    info "Port HTTP: $PORTAINER_PORT"
    info "Port HTTPS: $PORTAINER_HTTPS_PORT"
else
    info "Port agent: $PORTAINER_AGENT_PORT"
    info "Bind address: $BIND_ADDRESS"
    if [ -n "$SERVER_URL" ]; then
        info "Serveur Portainer: $SERVER_URL"
    fi
fi
info "Répertoire données: $DATA_DIR"
log ""

# Mise à jour du système
log "Mise à jour du système..."
apt-get update >> "$LOGFILE" 2>&1
apt-get install -y curl ca-certificates gnupg lsb-release >> "$LOGFILE" 2>&1

# Installation de Docker
if ! command -v docker &> /dev/null; then
    log "Installation de Docker..."

    # Ajouter la clé GPG officielle de Docker
    install -m 0755 -d /etc/apt/keyrings
    curl -fsSL https://download.docker.com/linux/debian/gpg -o /etc/apt/keyrings/docker.asc
    chmod a+r /etc/apt/keyrings/docker.asc

    # Ajouter le dépôt Docker
    echo \
      "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/debian \
      $(. /etc/os-release && echo "$VERSION_CODENAME") stable" | \
      tee /etc/apt/sources.list.d/docker.list > /dev/null

    apt-get update >> "$LOGFILE" 2>&1
    apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin >> "$LOGFILE" 2>&1

    systemctl enable docker >> "$LOGFILE" 2>&1
    systemctl start docker >> "$LOGFILE" 2>&1

    log "Docker installé avec succès"
else
    info "Docker est déjà installé"
fi

# Vérifier que Docker fonctionne
if ! docker info > /dev/null 2>&1; then
    error "Docker n'est pas correctement installé ou démarré"
    exit 1
fi

# Créer le répertoire de données
log "Création de la structure de fichiers..."
mkdir -p "$DATA_DIR"

if [ "$MODE" = "server" ]; then
    # Installation du serveur Portainer
    log "Installation de Portainer Server..."

    # Créer le volume Docker pour les données
    if ! docker volume inspect portainer_data > /dev/null 2>&1; then
        docker volume create portainer_data >> "$LOGFILE" 2>&1
        log "Volume portainer_data créé"
    else
        info "Volume portainer_data existe déjà"
    fi

    # Arrêter et supprimer le container existant si présent
    if docker ps -a | grep -q portainer; then
        warning "Container Portainer existant détecté, suppression..."
        docker stop portainer >> "$LOGFILE" 2>&1 || true
        docker rm portainer >> "$LOGFILE" 2>&1 || true
    fi

    # Démarrer le container Portainer
    log "Démarrage du container Portainer..."
    docker run -d \
      --name=portainer \
      --restart=unless-stopped \
      -p ${BIND_ADDRESS}:${PORTAINER_PORT}:9000 \
      -p ${BIND_ADDRESS}:${PORTAINER_HTTPS_PORT}:9443 \
      -v /var/run/docker.sock:/var/run/docker.sock \
      -v portainer_data:/data \
      portainer/portainer-ce:latest >> "$LOGFILE" 2>&1

    # Créer le service systemd
    log "Création du service systemd..."
    cat > /etc/systemd/system/portainer.service << EOF
[Unit]
Description=Portainer - Docker Management UI
Requires=docker.service
After=docker.service

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/usr/bin/docker start portainer
ExecStop=/usr/bin/docker stop portainer
TimeoutStartSec=300

[Install]
WantedBy=multi-user.target
EOF

    systemctl daemon-reload
    systemctl enable portainer >> "$LOGFILE" 2>&1

    # Attendre que le container démarre
    log "Attente du démarrage du container..."
    for i in {1..30}; do
        if docker ps | grep -q portainer; then
            break
        fi
        sleep 1
    done

    # Vérifier que le container est en cours d'exécution
    sleep 3
    if docker ps | grep -q portainer; then
        log "Container Portainer démarré avec succès"
    else
        error "Le container Portainer n'a pas démarré correctement"
        docker logs portainer
        exit 1
    fi

    # Tester l'accès à l'API
    log "Vérification de l'accès à l'API..."
    for i in {1..15}; do
        if curl -sf "http://${BIND_ADDRESS}:${PORTAINER_PORT}/api/status" > /dev/null 2>&1; then
            log "API Portainer accessible"
            break
        fi
        if [ $i -eq 15 ]; then
            warning "L'API Portainer n'est pas encore accessible (cela peut être normal au premier démarrage)"
        fi
        sleep 2
    done

    # Créer le fichier d'informations
    log "Création du fichier d'informations..."
    INFO_FILE="/root/portainer-info.txt"
    cat > "$INFO_FILE" << EOF
================================================================================
                      PORTAINER SERVER - INFORMATIONS D'INSTALLATION
================================================================================

Date d'installation : $(date)
Hostname : $(hostname -f)
Adresse IP : $(hostname -I | awk '{print $1}')

CONFIGURATION
=============

Domaine : ${DOMAIN_NAME}
Email administrateur : ${ADMIN_EMAIL}
Mode reverse proxy : ${BEHIND_REVERSE_PROXY}
Adresse d'écoute : ${BIND_ADDRESS}
Port HTTP : ${PORTAINER_PORT}
Port HTTPS : ${PORTAINER_HTTPS_PORT}

ACCÈS WEB
=========

EOF

    if [ "$BEHIND_REVERSE_PROXY" = "true" ]; then
        cat >> "$INFO_FILE" << EOF
URL d'accès : https://${DOMAIN_NAME}
(Nécessite la configuration d'un reverse proxy Nginx/Caddy/Traefik)

Backend local HTTP : http://${BIND_ADDRESS}:${PORTAINER_PORT}
Backend local HTTPS : https://${BIND_ADDRESS}:${PORTAINER_HTTPS_PORT}

EOF
    else
        cat >> "$INFO_FILE" << EOF
URL HTTP : http://$(hostname -I | awk '{print $1}'):${PORTAINER_PORT}
URL HTTPS : https://$(hostname -I | awk '{print $1}'):${PORTAINER_HTTPS_PORT}

NOTE : Portainer génère automatiquement un certificat auto-signé pour HTTPS.
Pour un certificat valide, configurez un reverse proxy avec Let's Encrypt.

EOF
    fi

    cat >> "$INFO_FILE" << EOF
PREMIÈRE CONNEXION
==================

1. Accéder à l'interface web (URL ci-dessus)
2. Créer le compte administrateur :
   - Nom d'utilisateur : admin (ou personnalisé)
   - Mot de passe : (à définir, minimum 12 caractères)
3. Choisir "Get Started" pour gérer le Docker local
4. Aller dans Environments > Add environment pour ajouter des agents distants

AJOUTER DES ENVIRONNEMENTS (AGENTS)
====================================

Pour gérer des serveurs Docker distants :

1. Installer l'agent sur chaque VM Docker :
   curl -fsSL https://raw.githubusercontent.com/tiagomatiastm-prog/portainer-installer/master/install-portainer.sh | sudo bash -s -- --mode agent

2. Dans Portainer : Menu Environments > Add environment
3. Choisir "Docker Standalone" (Agent)
4. Entrer :
   - Name : nom de la VM (ex: vm-vaultwarden)
   - Environment URL : IP_VM:9001
5. Cliquer sur "Connect"

GESTION DU SERVICE
==================

Statut : systemctl status portainer
Démarrer : systemctl start portainer
Arrêter : systemctl stop portainer
Redémarrer : systemctl restart portainer
Logs Docker : docker logs portainer
Logs en temps réel : docker logs -f portainer

FICHIERS IMPORTANTS
===================

Service systemd : /etc/systemd/system/portainer.service
Données (volume Docker) : portainer_data
Logs d'installation : ${LOGFILE}

BACKUP
======

Arrêter : systemctl stop portainer
Backup : docker run --rm -v portainer_data:/data -v \$(pwd):/backup alpine tar czf /backup/portainer-backup-\$(date +%Y%m%d).tar.gz -C /data .
Démarrer : systemctl start portainer

MISE À JOUR
===========

docker pull portainer/portainer-ce:latest
systemctl restart portainer

SÉCURITÉ
========

- Mot de passe admin fort (minimum 12 caractères)
- HTTPS recommandé (reverse proxy avec Let's Encrypt)
- Configurer le firewall (autoriser uniquement 9000/9443 ou 80/443 si reverse proxy)
- Limiter l'accès par IP si possible
- Utiliser RBAC pour gérer les permissions des utilisateurs

RESSOURCES
==========

Documentation : https://docs.portainer.io/
Forum communauté : https://community.portainer.io/
GitHub : https://github.com/portainer/portainer

================================================================================
EOF

    chmod 600 "$INFO_FILE"

    log ""
    log "============================================"
    log "  Installation terminée avec succès !"
    log "============================================"
    log ""
    info "Fichier d'informations : $INFO_FILE"
    log ""

    if [ "$BEHIND_REVERSE_PROXY" = "true" ]; then
        info "Portainer écoute sur http://${BIND_ADDRESS}:${PORTAINER_PORT}"
        warning "Configurez votre reverse proxy pour exposer https://${DOMAIN_NAME}"
        info "Voir REVERSE_PROXY.md pour des exemples de configuration"
    else
        info "Accès HTTP : http://$(hostname -I | awk '{print $1}'):${PORTAINER_PORT}"
        info "Accès HTTPS : https://$(hostname -I | awk '{print $1}'):${PORTAINER_HTTPS_PORT}"
        warning "Certificat auto-signé ! Configurez un reverse proxy pour un certificat valide"
    fi

    log ""
    log "Prochaines étapes :"
    log "1. Accéder à l'interface web"
    log "2. Créer le compte administrateur"
    log "3. Installer les agents sur vos VMs Docker distantes"
    log "4. Ajouter les environnements dans Portainer"
    log "5. Gérer vos containers depuis une interface centralisée !"
    log ""

    cat "$INFO_FILE"

else
    # Installation de l'agent Portainer
    log "Installation de Portainer Agent..."

    # Arrêter et supprimer le container existant si présent
    if docker ps -a | grep -q portainer_agent; then
        warning "Container Portainer Agent existant détecté, suppression..."
        docker stop portainer_agent >> "$LOGFILE" 2>&1 || true
        docker rm portainer_agent >> "$LOGFILE" 2>&1 || true
    fi

    # Démarrer le container Portainer Agent
    log "Démarrage du container Portainer Agent..."
    docker run -d \
      --name=portainer_agent \
      --restart=unless-stopped \
      -p ${BIND_ADDRESS}:${PORTAINER_AGENT_PORT}:9001 \
      -v /var/run/docker.sock:/var/run/docker.sock \
      -v /var/lib/docker/volumes:/var/lib/docker/volumes \
      portainer/agent:latest >> "$LOGFILE" 2>&1

    # Créer le service systemd
    log "Création du service systemd..."
    cat > /etc/systemd/system/portainer-agent.service << EOF
[Unit]
Description=Portainer Agent - Docker Management Agent
Requires=docker.service
After=docker.service

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/usr/bin/docker start portainer_agent
ExecStop=/usr/bin/docker stop portainer_agent
TimeoutStartSec=300

[Install]
WantedBy=multi-user.target
EOF

    systemctl daemon-reload
    systemctl enable portainer-agent >> "$LOGFILE" 2>&1

    # Attendre que le container démarre
    log "Attente du démarrage du container..."
    for i in {1..30}; do
        if docker ps | grep -q portainer_agent; then
            break
        fi
        sleep 1
    done

    # Vérifier que le container est en cours d'exécution
    sleep 3
    if docker ps | grep -q portainer_agent; then
        log "Container Portainer Agent démarré avec succès"
    else
        error "Le container Portainer Agent n'a pas démarré correctement"
        docker logs portainer_agent
        exit 1
    fi

    # Créer le fichier d'informations
    log "Création du fichier d'informations..."
    INFO_FILE="/root/portainer-agent-info.txt"
    cat > "$INFO_FILE" << EOF
================================================================================
                      PORTAINER AGENT - INFORMATIONS D'INSTALLATION
================================================================================

Date d'installation : $(date)
Hostname : $(hostname -f)
Adresse IP : $(hostname -I | awk '{print $1}')

CONFIGURATION
=============

Port agent : ${PORTAINER_AGENT_PORT}
Adresse d'écoute : ${BIND_ADDRESS}:${PORTAINER_AGENT_PORT}

CONNEXION AU SERVEUR PORTAINER
===============================

Dans l'interface Portainer Server :

1. Menu "Environments" > "Add environment"
2. Choisir "Docker Standalone" (Agent)
3. Entrer les informations :
   - Name : $(hostname -s) (ou nom personnalisé)
   - Environment URL : $(hostname -I | awk '{print $1}'):${PORTAINER_AGENT_PORT}
4. Cliquer sur "Connect"

URL de connexion : $(hostname -I | awk '{print $1}'):${PORTAINER_AGENT_PORT}

GESTION DU SERVICE
==================

Statut : systemctl status portainer-agent
Démarrer : systemctl start portainer-agent
Arrêter : systemctl stop portainer-agent
Redémarrer : systemctl restart portainer-agent
Logs Docker : docker logs portainer_agent
Logs en temps réel : docker logs -f portainer_agent

FICHIERS IMPORTANTS
===================

Service systemd : /etc/systemd/system/portainer-agent.service
Logs d'installation : ${LOGFILE}

MISE À JOUR
===========

docker pull portainer/agent:latest
systemctl restart portainer-agent

SÉCURITÉ
========

- Firewall : Autoriser port ${PORTAINER_AGENT_PORT} uniquement depuis l'IP du serveur Portainer
- L'agent n'a pas d'interface web, uniquement une API pour le serveur Portainer

RESSOURCES
==========

Documentation : https://docs.portainer.io/
Forum communauté : https://community.portainer.io/

================================================================================
EOF

    chmod 600 "$INFO_FILE"

    log ""
    log "============================================"
    log "  Installation terminée avec succès !"
    log "============================================"
    log ""
    info "Fichier d'informations : $INFO_FILE"
    log ""
    info "Agent écoute sur : $(hostname -I | awk '{print $1}'):${PORTAINER_AGENT_PORT}"
    log ""
    log "Prochaines étapes :"
    log "1. Dans Portainer Server : Environments > Add environment"
    log "2. Choisir 'Docker Standalone' (Agent)"
    log "3. Entrer : $(hostname -I | awk '{print $1}'):${PORTAINER_AGENT_PORT}"
    log "4. Cliquer sur 'Connect'"
    log ""

    cat "$INFO_FILE"
fi

exit 0
