#!/bin/bash

# Docker Applications Backup Script
# Backs up Docker Compose apps and their data
# Automated version with backup rotation (keeps last 3 backups)

set -e

BACKUP_ROOT="/home/mal/DockerBackups"
TIMESTAMP=$(date +"%Y%m%d_%H%M%S")
BACKUP_DIR="$BACKUP_ROOT/backup_$TIMESTAMP"
DOCKER_APPS_PATH="/home/mal/DockerApps"
MAX_BACKUPS=4
ERRORS=0

# ────────────────────────────────────────────
# Cleanup old backups (always runs, even on early exit)
# Keeps the newest MAX_BACKUPS directories.
# ────────────────────────────────────────────
cleanup_old_backups() {
    cd "$BACKUP_ROOT" 2>/dev/null || return
    local total
    total=$(ls -1d backup_* 2>/dev/null | wc -l)
    if [ "$total" -gt "$MAX_BACKUPS" ]; then
        local to_delete=$((total - MAX_BACKUPS))
        echo -e "${BLUE}=== Cleaning up old backups ===${NC}"
        echo "Removing oldest $to_delete backup(s)..."
        ls -1td backup_* | tail -n "$to_delete" | xargs rm -rf
        echo -e "${GREEN}✓ Cleanup complete${NC}"
    else
        echo -e "${BLUE}=== Cleaning up old backups ===${NC}"
        echo "Only $total backup(s), no cleanup needed"
    fi
}
trap cleanup_old_backups EXIT

GREEN='\033[0;32m'
BLUE='\033[0;34m'
RED='\033[0;31m'
YELLOW='\033[0;33m'
NC='\033[0m'

echo -e "${BLUE}=== Docker Applications Backup ===${NC}"
echo "Backup started at: $(date)"
echo "Backup location: $BACKUP_DIR"
echo ""

if [ ! -w "$BACKUP_ROOT" ]; then
    echo -e "${RED}ERROR: Cannot write to $BACKUP_ROOT${NC}"
    exit 1
fi

mkdir -p "$BACKUP_DIR"

# ────────────────────────────────────────────
# Verify a tar.gz is non-empty and valid
# ────────────────────────────────────────────
verify_backup() {
    local file=$1
    local min_size=100  # bytes

    if [ ! -f "$file" ]; then
        echo -e "  ${RED}✗ VERIFY FAILED: File does not exist: $file${NC}"
        ERRORS=$((ERRORS + 1))
        return 1
    fi

    local size
    size=$(stat -c%s "$file")
    if [ "$size" -lt "$min_size" ]; then
        echo -e "  ${RED}✗ VERIFY FAILED: $file is suspiciously small (${size} bytes) — backup likely empty!${NC}"
        ERRORS=$((ERRORS + 1))
        return 1
    fi

    if ! tar -tzf "$file" > /dev/null 2>&1; then
        echo -e "  ${RED}✗ VERIFY FAILED: $file is corrupted or unreadable${NC}"
        ERRORS=$((ERRORS + 1))
        return 1
    fi

    local file_count
    file_count=$(tar -tzf "$file" | grep -v '/$' | wc -l)
    if [ "$file_count" -eq 0 ]; then
        echo -e "  ${RED}✗ VERIFY FAILED: $file contains no files (only directories)${NC}"
        ERRORS=$((ERRORS + 1))
        return 1
    fi

    echo -e "  ${GREEN}✓ Verified: $(du -sh "$file" | cut -f1) — $file_count files${NC}"
    return 0
}

# ────────────────────────────────────────────
# Backup a bind mount (plain directory)
# ────────────────────────────────────────────
backup_bind_mount() {
    local app_name=$1
    local source_path=$2
    local dest_name=$3
    local out="$BACKUP_DIR/${app_name}_${dest_name}.tar.gz"

    if [ -d "$source_path" ]; then
        echo -e "  ${BLUE}→${NC} Backing up bind mount: $dest_name"
        tar -czf "$out" -C "$(dirname "$source_path")" "$(basename "$source_path")" 2>/dev/null \
            || { echo -e "  ${RED}✗ tar failed for $dest_name${NC}"; ERRORS=$((ERRORS+1)); return 1; }
        verify_backup "$out"
    else
        echo -e "  ${RED}✗ Directory not found: $source_path${NC}"
        ERRORS=$((ERRORS + 1))
    fi
}

# ────────────────────────────────────────────
# Backup a named Docker volume
# KEY FIX: resolve the real volume name via docker volume ls
# ────────────────────────────────────────────
backup_named_volume() {
    local app_name=$1
    local volume_pattern=$2  # can be partial, e.g. "open-webui"

    # Find the actual volume name (handles compose prefix like llm_open-webui)
    local real_volume
    real_volume=$(docker volume ls --format '{{.Name}}' | grep -E "(^|_)${volume_pattern}$" | head -n1)

    if [ -z "$real_volume" ]; then
        echo -e "  ${RED}✗ No volume matching '$volume_pattern' found. Available volumes:${NC}"
        docker volume ls --format '  {{.Name}}'
        ERRORS=$((ERRORS + 1))
        return 1
    fi

    local out="$BACKUP_DIR/${app_name}_${real_volume}.tar.gz"
    echo -e "  ${BLUE}→${NC} Backing up volume: $real_volume"

    docker run --rm \
        -v "${real_volume}:/data:ro" \
        -v "$BACKUP_DIR:/backup" \
        alpine tar -czf "/backup/${app_name}_${real_volume}.tar.gz" -C /data . 2>/dev/null \
        || { echo -e "  ${RED}✗ docker run failed for $real_volume${NC}"; ERRORS=$((ERRORS+1)); return 1; }

    verify_backup "$out"
}

# ════════════════════════════════════════════
# 1. CodeServer
# ════════════════════════════════════════════
echo -e "${BLUE}[1/6] Backing up CodeServer...${NC}"
if [ -d "$DOCKER_APPS_PATH/CodeServer" ]; then
    cp "$DOCKER_APPS_PATH/CodeServer/docker-compose.yml" "$BACKUP_DIR/CodeServer_docker-compose.yml"
    backup_bind_mount "CodeServer" "$DOCKER_APPS_PATH/CodeServer/config" "config" || true
    backup_bind_mount "CodeServer" "$DOCKER_APPS_PATH/CodeServer/projects" "projects" || true
    echo -e "${GREEN}✓ CodeServer backup complete${NC}\n"
else
    echo -e "${RED}✗ CodeServer directory not found${NC}\n"; ERRORS=$((ERRORS+1))
fi

# ════════════════════════════════════════════
# 2. LLM (OpenWebUI)
# ════════════════════════════════════════════
echo -e "${BLUE}[2/6] Backing up LLM (OpenWebUI)...${NC}"
if [ -d "$DOCKER_APPS_PATH/LLM" ]; then
    cp "$DOCKER_APPS_PATH/LLM/docker-compose.yml" "$BACKUP_DIR/LLM_docker-compose.yml"
    backup_named_volume "LLM" "open-webui"  # will resolve to llm_open-webui automatically || true
    echo -e "${GREEN}✓ LLM backup complete${NC}\n"
else
    echo -e "${RED}✗ LLM directory not found${NC}\n"; ERRORS=$((ERRORS+1))
fi

# ════════════════════════════════════════════
# 3. Nextcloud
# ════════════════════════════════════════════
echo -e "${BLUE}[3/6] Backing up Nextcloud...${NC}"
if [ -d "$DOCKER_APPS_PATH/Nextcloud" ]; then
    cp "$DOCKER_APPS_PATH/Nextcloud/docker-compose.yml" "$BACKUP_DIR/Nextcloud_docker-compose.yml"
    backup_named_volume "Nextcloud" "nextcloud_aio_mastercontainer" || true
    if [ -d "/home/mal/NextcloudDrive" ]; then
        echo -e "  ${BLUE}→${NC} Backing up Nextcloud data directory"
        tar -czf "$BACKUP_DIR/Nextcloud_data.tar.gz" -C /home/mal NextcloudDrive 2>/dev/null \
            || echo -e "  ${RED}✗ Failed to backup Nextcloud data${NC}"
        verify_backup "$BACKUP_DIR/Nextcloud_data.tar.gz"
    fi
    echo -e "${GREEN}✓ Nextcloud backup complete${NC}\n"
else
    echo -e "${RED}✗ Nextcloud directory not found${NC}\n"; ERRORS=$((ERRORS+1))
fi

# ════════════════════════════════════════════
# 4. Trilium
# ════════════════════════════════════════════
echo -e "${BLUE}[4/6] Backing up Trilium...${NC}"
if [ -d "$DOCKER_APPS_PATH/Trilium" ]; then
    cp "$DOCKER_APPS_PATH/Trilium/docker-compose.yml" "$BACKUP_DIR/Trilium_docker-compose.yml"
    backup_bind_mount "Trilium" "$DOCKER_APPS_PATH/Trilium/trilium-data" "trilium-data" || true
    echo -e "${GREEN}✓ Trilium backup complete${NC}\n"
else
    echo -e "${RED}✗ Trilium directory not found${NC}\n"; ERRORS=$((ERRORS+1))
fi

# ════════════════════════════════════════════
# 5. Umami
# ════════════════════════════════════════════
echo -e "${BLUE}[5/6] Backing up Umami...${NC}"
if [ -d "$DOCKER_APPS_PATH/umami" ]; then
    cp "$DOCKER_APPS_PATH/umami/docker-compose.yml" "$BACKUP_DIR/Umami_docker-compose.yml"
    backup_named_volume "Umami" "umami-db-data" || true
    echo -e "${GREEN}✓ Umami backup complete${NC}\n"
else
    echo -e "${RED}✗ Umami directory not found${NC}\n"; ERRORS=$((ERRORS+1))
fi

# ════════════════════════════════════════════
# 6. Budget Tracker
# ════════════════════════════════════════════
echo -e "${BLUE}[6/6] Backing up Budget Tracker...${NC}"
if [ -d "$DOCKER_APPS_PATH/budget-tracker" ]; then
    cp "$DOCKER_APPS_PATH/budget-tracker/docker-compose.yml" "$BACKUP_DIR/BudgetTracker_docker-compose.yml"
    if docker inspect budget-tracker-server > /dev/null 2>&1; then
        echo -e "  ${BLUE}→${NC} Copying budget.db directly from container"
        docker cp budget-tracker-server:/app/budget.db "$BACKUP_DIR/BudgetTracker_budget.db" 2>/dev/null \
            && echo -e "  ${GREEN}✓ budget.db copied${NC}" \
            || { echo -e "  ${RED}✗ Failed to copy budget.db${NC}"; ERRORS=$((ERRORS+1)); }
    fi
    echo -e "${GREEN}✓ Budget Tracker backup complete${NC}\n"
else
    echo -e "${RED}✗ Budget Tracker directory not found${NC}\n"; ERRORS=$((ERRORS+1))
fi

# ════════════════════════════════════════════
# Final summary
# (Old backup cleanup runs automatically via EXIT trap)
# ════════════════════════════════════════════
echo -e "${BLUE}=== Backup Summary ===${NC}"
echo "Backup location: $BACKUP_DIR"
echo "Backup size: $(du -sh "$BACKUP_DIR" | cut -f1)"
echo "Total backups retained: $(ls -1d "$BACKUP_ROOT"/backup_* 2>/dev/null | wc -l)"
echo ""

if [ "$ERRORS" -gt 0 ]; then
    echo -e "${RED}✗ Backup completed WITH $ERRORS ERROR(S) at: $(date)${NC}"
    echo -e "${YELLOW}⚠ Review errors above — do NOT trust this backup blindly${NC}"
    exit 1
else
    echo -e "${GREEN}✓ Backup completed successfully at: $(date)${NC}"
fi
