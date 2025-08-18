#!/bin/bash

# Raspberry Pi Disk Mount/Unmount Script
# Usage: ./disk_manager.sh mount   OR   ./disk_manager.sh unmount

# Configuration
DISK1_UUID="d3387f55-f5d2-476a-b2f4-a67c66c0ea80"
DISK1_MOUNT="/mnt/data"

DISK2_UUID="3ab6ff6a-b2de-4c8a-8474-dd2671a2de20"
DISK2_CRYPT_NAME="malEncrypted"
DISK2_MOUNT="/mnt/dataEncrypted"

DISK3_UUID="f04f76b6-6636-4a24-8a2e-65733c1768a5"
DISK3_MOUNT="/mnt/dataBack"

DISK4_UUID="096ed980-54c9-4ccf-8399-1efd68303a98"
DISK4_CRYPT_NAME="malEncryptedBack"
DISK4_MOUNT="/mnt/dataEncryptedBack"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Function to print colored output
print_status() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

print_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

print_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

# Function to create mount points if they don't exist
create_mount_points() {
    print_status "Creating mount points if they don't exist..."
    sudo mkdir -p "$DISK1_MOUNT" "$DISK2_MOUNT" "$DISK3_MOUNT" "$DISK4_MOUNT"
}

# Function to mount all disks
mount_disks() {
    print_status "Starting disk mounting process..."
    create_mount_points
    
    # Mount Disk 1 (regular mount)
    print_status "Mounting Disk 1 (UUID: $DISK1_UUID) to $DISK1_MOUNT"
    if sudo mount UUID="$DISK1_UUID" "$DISK1_MOUNT"; then
        print_status "✓ Disk 1 mounted successfully"
    else
        print_error "✗ Failed to mount Disk 1"
    fi
    
    # Mount Disk 2 (encrypted)
    print_status "Decrypting and mounting Disk 2 (UUID: $DISK2_UUID)"
    if sudo cryptsetup luksOpen UUID="$DISK2_UUID" "$DISK2_CRYPT_NAME"; then
        print_status "✓ Disk 2 decrypted successfully"
        if sudo mount /dev/mapper/"$DISK2_CRYPT_NAME" "$DISK2_MOUNT"; then
            print_status "✓ Disk 2 mounted successfully to $DISK2_MOUNT"
        else
            print_error "✗ Failed to mount decrypted Disk 2"
        fi
    else
        print_error "✗ Failed to decrypt Disk 2"
    fi
    
    # Mount Disk 3 (regular mount)
    print_status "Mounting Disk 3 (UUID: $DISK3_UUID) to $DISK3_MOUNT"
    if sudo mount UUID="$DISK3_UUID" "$DISK3_MOUNT"; then
        print_status "✓ Disk 3 mounted successfully"
    else
        print_error "✗ Failed to mount Disk 3"
    fi
    
    # Mount Disk 4 (encrypted)
    print_status "Decrypting and mounting Disk 4 (UUID: $DISK4_UUID)"
    if sudo cryptsetup luksOpen UUID="$DISK4_UUID" "$DISK4_CRYPT_NAME"; then
        print_status "✓ Disk 4 decrypted successfully"
        if sudo mount /dev/mapper/"$DISK4_CRYPT_NAME" "$DISK4_MOUNT"; then
            print_status "✓ Disk 4 mounted successfully to $DISK4_MOUNT"
        else
            print_error "✗ Failed to mount decrypted Disk 4"
        fi
    else
        print_error "✗ Failed to decrypt Disk 4"
    fi
    
    print_status "Mount process completed!"
    echo ""
    print_status "Current mount status:"
    df -h | grep -E "(${DISK1_MOUNT}|${DISK2_MOUNT}|${DISK3_MOUNT}|${DISK4_MOUNT})"
}

# Function to unmount all disks
unmount_disks() {
    print_status "Starting disk unmounting process..."
    
    # Unmount Disk 1
    print_status "Unmounting Disk 1 from $DISK1_MOUNT"
    if sudo umount "$DISK1_MOUNT" 2>/dev/null; then
        print_status "✓ Disk 1 unmounted successfully"
    else
        print_warning "⚠ Disk 1 was not mounted or failed to unmount"
    fi
    
    # Unmount and close Disk 2 (encrypted)
    print_status "Unmounting and closing encrypted Disk 2"
    if sudo umount "$DISK2_MOUNT" 2>/dev/null; then
        print_status "✓ Disk 2 unmounted successfully"
    else
        print_warning "⚠ Disk 2 was not mounted or failed to unmount"
    fi
    
    if sudo cryptsetup luksClose "$DISK2_CRYPT_NAME" 2>/dev/null; then
        print_status "✓ Disk 2 encryption closed successfully"
    else
        print_warning "⚠ Disk 2 encryption was not open or failed to close"
    fi
    
    # Unmount Disk 3
    print_status "Unmounting Disk 3 from $DISK3_MOUNT"
    if sudo umount "$DISK3_MOUNT" 2>/dev/null; then
        print_status "✓ Disk 3 unmounted successfully"
    else
        print_warning "⚠ Disk 3 was not mounted or failed to unmount"
    fi
    
    # Unmount and close Disk 4 (encrypted)
    print_status "Unmounting and closing encrypted Disk 4"
    if sudo umount "$DISK4_MOUNT" 2>/dev/null; then
        print_status "✓ Disk 4 unmounted successfully"
    else
        print_warning "⚠ Disk 4 was not mounted or failed to unmount"
    fi
    
    if sudo cryptsetup luksClose "$DISK4_CRYPT_NAME" 2>/dev/null; then
        print_status "✓ Disk 4 encryption closed successfully"
    else
        print_warning "⚠ Disk 4 encryption was not open or failed to close"
    fi
    
    print_status "Unmount process completed!"
}

# Function to show current status
show_status() {
    print_status "Current disk status:"
    echo ""
    echo "Regular mounts:"
    df -h | grep -E "(${DISK1_MOUNT}|${DISK2_MOUNT}|${DISK3_MOUNT}|${DISK4_MOUNT})" || echo "No disks currently mounted"
    echo ""
    echo "Encrypted devices:"
    ls -la /dev/mapper/ | grep -E "(${DISK2_CRYPT_NAME}|${DISK4_CRYPT_NAME})" || echo "No encrypted devices currently open"
}

# Main script logic
case "$1" in
    mount)
        mount_disks
        ;;
    unmount)
        unmount_disks
        ;;
    status)
        show_status
        ;;
    *)
        echo "Usage: $0 {mount|unmount|status}"
        echo ""
        echo "Commands:"
        echo "  mount    - Mount all 4 disks (decrypt encrypted ones)"
        echo "  unmount  - Unmount all 4 disks (close encrypted ones)"
        echo "  status   - Show current mount status"
        echo ""
        echo "Disk Configuration:"
        echo "  Disk 1: UUID=$DISK1_UUID → $DISK1_MOUNT"
        echo "  Disk 2: UUID=$DISK2_UUID → decrypt as '$DISK2_CRYPT_NAME' → $DISK2_MOUNT"
        echo "  Disk 3: UUID=$DISK3_UUID → $DISK3_MOUNT"
        echo "  Disk 4: UUID=$DISK4_UUID → decrypt as '$DISK4_CRYPT_NAME' → $DISK4_MOUNT"
        exit 1
        ;;
esac
