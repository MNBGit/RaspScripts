#!/bin/bash

# Configuration
SOURCE_DIR="/mnt/dataEncrypted"
BACKUP_DIR="/mnt/dataEncryptedBack"
LOG_FILE="/home/mal/Scripts/backup_syncEncrypted.log"

# Create log directory if it doesn't exist
mkdir -p "$(dirname "$LOG_FILE")"

# Function to log messages
log_message() {
    echo "$(date '+%Y-%m-%d %H:%M:%S') - $1" | tee -a "$LOG_FILE"
}

# Check if source and backup directories exist
if [ ! -d "$SOURCE_DIR" ] || [ ! -d "$BACKUP_DIR" ]; then
    log_message "ERROR: Source or backup directory does not exist!"
    exit 1
fi

# Check if directories are mounted
if ! mountpoint -q "$SOURCE_DIR" || ! mountpoint -q "$BACKUP_DIR"; then
    log_message "ERROR: One or both directories are not mounted!"
    exit 1
fi

# Start backup
log_message "Starting synchronization..."

# Perform the sync using rsync
# -a: archive mode (preserves permissions, timestamps, etc.)
# -v: verbose
# -h: human-readable sizes
# --delete: remove files in backup that don't exist in source
# --progress: show progress during transfer
# --stats: show statistics at the end
rsync -avh --progress --delete --stats "$SOURCE_DIR/" "$BACKUP_DIR/" 2>&1 | tee -a "$LOG_FILE"

# Check rsync exit status
if [ ${PIPESTATUS[0]} -eq 0 ]; then
    log_message "Synchronization completed successfully!"
else
    log_message "ERROR: Synchronization failed!"
    exit 1
fi

# Calculate and log disk usage
SOURCE_USAGE=$(df -h "$SOURCE_DIR" | awk 'NR==2 {print $5}')
BACKUP_USAGE=$(df -h "$BACKUP_DIR" | awk 'NR==2 {print $5}')
log_message "Source disk usage: $SOURCE_USAGE"
log_message "Backup disk usage: $BACKUP_USAGE"
