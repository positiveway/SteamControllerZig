#!/bin/bash
# Steam Controller Mapper Launcher
# This script disables lizard mode and runs the mapper.
# The mapper uses the kernel's hid-steam evdev interface.

set -e

# Store original lizard_mode setting
LIZARD_MODE_ORIG=""
if [ -f /sys/module/hid_steam/parameters/lizard_mode ]; then
    LIZARD_MODE_ORIG=$(cat /sys/module/hid_steam/parameters/lizard_mode)
fi

cleanup() {
    echo ""
    echo "Cleaning up..."
    
    # Restore lizard mode
    if [ -n "$LIZARD_MODE_ORIG" ]; then
        echo "Restoring lizard mode to: $LIZARD_MODE_ORIG"
        echo "$LIZARD_MODE_ORIG" > /sys/module/hid_steam/parameters/lizard_mode 2>/dev/null || true
    fi
    
    echo "Done."
}

# Set trap to cleanup on exit
trap cleanup EXIT INT TERM

echo "Steam Controller Mapper Launcher"
echo "================================="
echo

# Check if running as root
if [ "$EUID" -ne 0 ]; then
    echo "This script needs root access to modify kernel parameters."
    echo "Usage: sudo ./run-mapper.sh"
    exit 1
fi

# Check if hid-steam module is loaded
if [ ! -d /sys/module/hid_steam ]; then
    echo "Loading hid-steam module..."
    modprobe hid_steam || true
    sleep 1
fi

# Disable lizard mode (keyboard/mouse emulation)
echo "Disabling lizard mode..."
echo "N" > /sys/module/hid_steam/parameters/lizard_mode 2>/dev/null || true

echo ""
echo "Starting Steam Controller Mapper..."
echo "Press Ctrl+C to exit."
echo ""

# Run the mapper as root (needed for device access and virtual device creation)
MAPPER_PATH="$(dirname "$0")/zig-out/bin/steam-controller-mapper"
"$MAPPER_PATH" "$@"
