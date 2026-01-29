#!/bin/bash
# Steam Controller Mapper Setup Script
# This script configures the system to allow the mapper to work properly

set -e

echo "Steam Controller Mapper Setup"
echo "=============================="
echo

# Check if running as root
if [ "$EUID" -ne 0 ]; then
    echo "This script needs to be run as root (sudo)."
    echo "Usage: sudo ./setup.sh"
    exit 1
fi

echo "1. Disabling lizard mode in hid-steam driver..."
if [ -f /sys/module/hid_steam/parameters/lizard_mode ]; then
    echo "N" > /sys/module/hid_steam/parameters/lizard_mode
    echo "   Lizard mode disabled"
else
    echo "   hid-steam driver not loaded (this is fine)"
fi

echo
echo "2. Creating udev rules for Steam Controller..."
cat > /etc/udev/rules.d/99-steam-controller.rules << 'EOF'
# Steam Controller udev rules for Steam Controller Mapper

# Valve Steam Controller (wired and wireless)
SUBSYSTEM=="usb", ATTRS{idVendor}=="28de", ATTRS{idProduct}=="1102", MODE="0666"
SUBSYSTEM=="usb", ATTRS{idVendor}=="28de", ATTRS{idProduct}=="1142", MODE="0666"
SUBSYSTEM=="usb", ATTRS{idVendor}=="28de", ATTRS{idProduct}=="1042", MODE="0666"

# hidraw devices for Steam Controller
KERNEL=="hidraw*", ATTRS{idVendor}=="28de", ATTRS{idProduct}=="1102", MODE="0666"
KERNEL=="hidraw*", ATTRS{idVendor}=="28de", ATTRS{idProduct}=="1142", MODE="0666"
KERNEL=="hidraw*", ATTRS{idVendor}=="28de", ATTRS{idProduct}=="1042", MODE="0666"

# Disable hid-steam driver lizard mode on device connect
ACTION=="add", SUBSYSTEM=="hid", ATTRS{idVendor}=="28de", RUN+="/bin/sh -c 'echo N > /sys/module/hid_steam/parameters/lizard_mode 2>/dev/null || true'"
EOF

echo "   Created /etc/udev/rules.d/99-steam-controller.rules"

echo
echo "3. Reloading udev rules..."
udevadm control --reload-rules
udevadm trigger
echo "   Udev rules reloaded"

echo
echo "4. Setting up modprobe configuration to disable lizard mode by default..."
cat > /etc/modprobe.d/hid-steam.conf << 'EOF'
# Disable lizard mode for Steam Controller Mapper
options hid_steam lizard_mode=0
EOF
echo "   Created /etc/modprobe.d/hid-steam.conf"

echo
echo "5. Adding user to 'input' group (for evdev access)..."
if [ -n "$SUDO_USER" ]; then
    usermod -a -G input "$SUDO_USER"
    echo "   Added $SUDO_USER to 'input' group"
    echo "   (Log out and back in for this to take effect)"
else
    echo "   Could not determine user, please run: sudo usermod -a -G input YOUR_USERNAME"
fi

echo
echo "Setup complete!"
echo
echo "Next steps:"
echo "  1. Disconnect and reconnect your Steam Controller"
echo "  2. Log out and back in (for group membership to take effect)"
echo "  3. Run: ./zig-out/bin/steam-controller-mapper"
echo
echo "To revert changes:"
echo "  sudo rm /etc/udev/rules.d/99-steam-controller.rules"
echo "  sudo rm /etc/modprobe.d/hid-steam.conf"
echo "  echo Y | sudo tee /sys/module/hid_steam/parameters/lizard_mode"
