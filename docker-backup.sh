#!/bin/bash

# Docker Applications Backup Script - rasp.local
# Created: 2026-01-03
# Backs up Docker Compose apps and their data
# Automated version with backup rotation (keeps last 3 backups)

set -e  # Exit on error

# Configuration
BACKUP_ROOT="/mnt/DockerBackups"
TIMESTAMP=$(date +"%Y%m%d_%H%M%S")
BACKUP_DIR="$BACKUP_ROOT/backup_$TIMESTAMP"
HOME_DIR="/home/mal"
MAX_BACKUPS=3

# Colors for output
GREEN='\033[0;32m'
BLUE='\033[0;34m'
RED='\033[0;31m'
NC='\033[0m' # No Color

echo -e "${BLUE}=== Docker Applications Backup (rasp.local) ===${NC}"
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

# Function to backup file
backup_file() {
    local app_name=$1
    local source_file=$2
    local dest_name=$3

    if [ -f "$source_file" ]; then
        echo -e "  ${GREEN}✓${NC} Backing up file: $dest_name"
        cp "$source_file" "$BACKUP_DIR/${app_name}_${dest_name}"
    else
        echo -e "  ${RED}✗${NC} File not found: $source_file"
    fi
}

# 1. Immich
echo -e "${BLUE}[1/4] Backing up Immich...${NC}"
if [ -d "$HOME_DIR/Immich" ]; then
    cp "$HOME_DIR/Immich/docker-compose.yml" "$BACKUP_DIR/Immich_docker-compose.yml" 2>/dev/null || echo -e "  ${RED}✗${NC} Failed to copy docker-compose.yml"
    backup_file "Immich" "$HOME_DIR/Immich/.env" "env"
    backup_bind_mount "Immich" "$HOME_DIR/Immich/postgres" "postgres"
    backup_named_volume "Immich" "immich_model-cache"
    # Note: UPLOAD_LOCATION, THUMB_LOCATION, ENCODED_VIDEO_LOCATION, PROFILE_LOCATION are in .env
    # These are bind mounts defined in .env - backing them up would require parsing .env
    echo -e "  ${BLUE}ℹ${NC} Note: Photo upload directories from .env need manual backup if desired"
    echo -e "${GREEN}✓ Immich backup complete${NC}
"
else
    echo -e "${RED}✗ Immich directory not found${NC}
"
fi

# 2. Jellyfin
echo -e "${BLUE}[2/4] Backing up Jellyfin...${NC}"
if [ -d "$HOME_DIR/Jellyfin" ]; then
    cp "$HOME_DIR/Jellyfin/docker-compose.yml" "$BACKUP_DIR/Jellyfin_docker-compose.yml" 2>/dev/null || echo -e "  ${RED}✗${NC} Failed to copy docker-compose.yml"
    backup_bind_mount "Jellyfin" "$HOME_DIR/Jellyfin/config" "config"
    backup_bind_mount "Jellyfin" "$HOME_DIR/Jellyfin/cache" "cache"
    echo -e "  ${BLUE}ℹ${NC} Note: Media files in /mnt/Repo not backed up (too large)"
    echo -e "${GREEN}✓ Jellyfin backup complete${NC}
"
else
    echo -e "${RED}✗ Jellyfin directory not found${NC}
"
fi

# 3. Prowlarr
echo -e "${BLUE}[3/4] Backing up Prowlarr...${NC}"
if [ -d "$HOME_DIR/Prowlarr" ]; then
    cp "$HOME_DIR/Prowlarr/docker-compose.yml" "$BACKUP_DIR/Prowlarr_docker-compose.yml" 2>/dev/null || echo -e "  ${RED}✗${NC} Failed to copy docker-compose.yml"
    # Note: Prowlarr config is at /path/to/prowlarr/data - needs actual path
    if [ -d "/path/to/prowlarr/data" ]; then
        backup_bind_mount "Prowlarr" "/path/to/prowlarr/data" "config"
    else
        echo -e "  ${RED}✗${NC} Prowlarr data directory not found at /path/to/prowlarr/data"
        echo -e "  ${BLUE}ℹ${NC} Update the path in docker-compose.yml and this script"
    fi
    echo -e "${GREEN}✓ Prowlarr backup complete${NC}
"
else
    echo -e "${RED}✗ Prowlarr directory not found${NC}
"
fi

# 4. Transmission
echo -e "${BLUE}[4/4] Backing up Transmission...${NC}"
if [ -d "$HOME_DIR/Transmission" ]; then
    cp "$HOME_DIR/Transmission/docker-compose.yml" "$BACKUP_DIR/Transmission_docker-compose.yml" 2>/dev/null || echo -e "  ${RED}✗${NC} Failed to copy docker-compose.yml"
    # Transmission config is at /mnt/Repo/Transmission/Config (large external mount)
    if [ -d "/mnt/Repo/Transmission/Config" ]; then
        backup_bind_mount "Transmission" "/mnt/Repo/Transmission/Config" "config"
    else
        echo -e "  ${RED}✗${NC} Transmission config directory not found"
    fi
    echo -e "  ${BLUE}ℹ${NC} Note: Downloads in /mnt/Repo/Movies not backed up (too large)"
    echo -e "${GREEN}✓ Transmission backup complete${NC}
"
else
    echo -e "${RED}✗ Transmission directory not found${NC}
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
