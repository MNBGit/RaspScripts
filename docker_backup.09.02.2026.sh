#!/bin/bash

# Docker Applications Backup Script
# Created: 2026-01-02
# Backs up Docker Compose apps and their data
# Automated version with backup rotation (keeps last 3 backups)

set -e  # Exit on error

# Configuration
BACKUP_ROOT="/mnt/DockerBackups"
TIMESTAMP=$(date +"%Y%m%d_%H%M%S")
BACKUP_DIR="$BACKUP_ROOT/backup_$TIMESTAMP"
DOCKER_APPS_PATH="/home/mal/DockerApps"
MAX_BACKUPS=3

# Colors for output
GREEN='\033[0;32m'
BLUE='\033[0;34m'
RED='\033[0;31m'
NC='\033[0m' # No Color

echo -e "${BLUE}=== Docker Applications Backup ===${NC}"
echo "Backup started at: $(date)"
echo "Backup location: $BACKUP_DIR"
echo ""

# Check if backup root is writable
if [ ! -w "$BACKUP_ROOT" ]; then
    echo -e "${RED}ERROR: Cannot write to $BACKUP_ROOT${NC}"
    echo "Please run: sudo chown -R mal:mal $BACKUP_ROOT"
    exit 1
fi

# Create backup directory
mkdir -p "$BACKUP_DIR"

# Function to backup bind mount volumes
backup_bind_mount() {
    local app_name=$1
    local source_path=$2
    local dest_name=$3

    if [ -d "$source_path" ]; then
        echo -e "  ${GREEN}✓${NC} Backing up bind mount: $dest_name"
        tar -czf "$BACKUP_DIR/${app_name}_${dest_name}.tar.gz" -C "$(dirname "$source_path")" "$(basename "$source_path")" 2>/dev/null || echo -e "  ${RED}✗${NC} Failed to backup $dest_name"
    else
        echo -e "  ${RED}✗${NC} Directory not found: $source_path"
    fi
}

# Function to backup named volume
backup_named_volume() {
    local app_name=$1
    local volume_name=$2

    if docker volume inspect "$volume_name" >/dev/null 2>&1; then
        echo -e "  ${GREEN}✓${NC} Backing up named volume: $volume_name"
        docker run --rm -v "$volume_name:/data" -v "$BACKUP_DIR:/backup" alpine tar -czf "/backup/${app_name}_${volume_name}.tar.gz" -C /data . 2>/dev/null || echo -e "  ${RED}✗${NC} Failed to backup volume $volume_name"
    else
        echo -e "  ${RED}✗${NC} Volume not found: $volume_name"
    fi
}

# 1. CodeServer
echo -e "${BLUE}[1/5] Backing up CodeServer...${NC}"
if [ -d "$DOCKER_APPS_PATH/CodeServer" ]; then
    cp -r "$DOCKER_APPS_PATH/CodeServer/docker-compose.yml" "$BACKUP_DIR/CodeServer_docker-compose.yml"
    backup_bind_mount "CodeServer" "$DOCKER_APPS_PATH/CodeServer/config" "config"
    backup_bind_mount "CodeServer" "$DOCKER_APPS_PATH/CodeServer/projects" "projects"
    echo -e "${GREEN}✓ CodeServer backup complete${NC}
"
else
    echo -e "${RED}✗ CodeServer directory not found${NC}
"
fi

# 2. LLM (OpenWebUI)
echo -e "${BLUE}[2/5] Backing up LLM (OpenWebUI)...${NC}"
if [ -d "$DOCKER_APPS_PATH/LLM" ]; then
    cp -r "$DOCKER_APPS_PATH/LLM/docker-compose.yml" "$BACKUP_DIR/LLM_docker-compose.yml"
    backup_named_volume "LLM" "open-webui"
    echo -e "${GREEN}✓ LLM backup complete${NC}
"
else
    echo -e "${RED}✗ LLM directory not found${NC}
"
fi

# 3. Nextcloud
echo -e "${BLUE}[3/5] Backing up Nextcloud...${NC}"
if [ -d "$DOCKER_APPS_PATH/Nextcloud" ]; then
    cp -r "$DOCKER_APPS_PATH/Nextcloud/docker-compose.yml" "$BACKUP_DIR/Nextcloud_docker-compose.yml"
    backup_named_volume "Nextcloud" "nextcloud_aio_mastercontainer"
    # Note: Nextcloud data is in /home/mal/NextcloudDrive/ (bind mount via environment variable)
    if [ -d "/home/mal/NextcloudDrive" ]; then
        echo -e "  ${GREEN}✓${NC} Backing up Nextcloud data directory"
        tar -czf "$BACKUP_DIR/Nextcloud_data.tar.gz" -C /home/mal NextcloudDrive 2>/dev/null || echo -e "  ${RED}✗${NC} Failed to backup Nextcloud data"
    fi
    echo -e "${GREEN}✓ Nextcloud backup complete${NC}
"
else
    echo -e "${RED}✗ Nextcloud directory not found${NC}
"
fi

# 4. Trilium
echo -e "${BLUE}[4/5] Backing up Trilium...${NC}"
if [ -d "$DOCKER_APPS_PATH/Trilium" ]; then
    cp -r "$DOCKER_APPS_PATH/Trilium/docker-compose.yml" "$BACKUP_DIR/Trilium_docker-compose.yml"
    backup_bind_mount "Trilium" "$DOCKER_APPS_PATH/Trilium/trilium-data" "trilium-data"
    echo -e "${GREEN}✓ Trilium backup complete${NC}
"
else
    echo -e "${RED}✗ Trilium directory not found${NC}
"
fi

# 5. Umami
echo -e "${BLUE}[5/5] Backing up Umami...${NC}"
if [ -d "$DOCKER_APPS_PATH/umami" ]; then
    cp -r "$DOCKER_APPS_PATH/umami/docker-compose.yml" "$BACKUP_DIR/Umami_docker-compose.yml"
    backup_named_volume "Umami" "umami-db-data"
    echo -e "${GREEN}✓ Umami backup complete${NC}
"
else
    echo -e "${RED}✗ Umami directory not found${NC}
"
fi

# Cleanup old backups (keep only last 3)
echo -e "${BLUE}=== Cleaning up old backups ===${NC}"
cd "$BACKUP_ROOT"
BACKUP_COUNT=$(ls -1d backup_* 2>/dev/null | wc -l)
if [ "$BACKUP_COUNT" -gt "$MAX_BACKUPS" ]; then
    BACKUPS_TO_DELETE=$((BACKUP_COUNT - MAX_BACKUPS))
    echo "Found $BACKUP_COUNT backups, removing oldest $BACKUPS_TO_DELETE..."
    ls -1td backup_* | tail -n "$BACKUPS_TO_DELETE" | xargs rm -rf
    echo -e "${GREEN}✓ Cleanup complete${NC}"
else
    echo "Only $BACKUP_COUNT backups found, no cleanup needed"
fi
echo ""

# Create backup summary
echo -e "${BLUE}=== Backup Summary ===${NC}"
echo "Backup location: $BACKUP_DIR"
echo "Backup size: $(du -sh "$BACKUP_DIR" | cut -f1)"
echo "Total backups retained: $(ls -1d "$BACKUP_ROOT"/backup_* 2>/dev/null | wc -l)"
echo ""
echo -e "${GREEN}✓ Backup completed at: $(date)${NC}"
