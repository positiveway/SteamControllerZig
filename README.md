# Steam Controller Mapper

A high-performance, low-latency Steam Controller input mapper written in Zig. Maps Steam Controller buttons, triggers, and trackpads to keyboard and mouse events for playing games and using desktop applications without relying on Steam client's mapping.

## Features

- **High Performance**: Uses io_uring for asynchronous I/O on Linux, minimizing syscalls and context switches
- **Low Latency**: Dedicated threads for smooth mouse movement interpolation between input samples
- **Smooth Mouse Movement**: Right trackpad provides precise, non-jittery mouse control with configurable smoothing
- **Gaming Mode**: Left trackpad maps to WASD with automatic shift (run) activation based on distance from center
- **Scroll Mode**: Non-gaming mode converts left trackpad to smooth vertical scrolling
- **Sector-Based Mapping**: Left stick maps to 4/8 directional keys with configurable dead zones
- **Trigger Mapping**: Triggers map to mouse buttons with configurable activation thresholds
- **Full Button Mapping**: All controller buttons configurable via YAML
- **Works with Steam Running**: Takes priority over Steam client's input handling
- **Exclusive Mode**: Prevents other applications from receiving controller input

## System Requirements

### Linux (Fully Supported)

- Ubuntu 24.04.3 LTS or compatible distribution
- Zig 0.15.0 or later (0.16.x-dev also supported)
- Linux kernel 5.1+ for io_uring support (5.10+ recommended, falls back to polling if unavailable)
- Root or appropriate permissions for /dev/hidraw* and /dev/uinput

**Note**: No external libraries required! Zig uses its own io_uring implementation from `std.os.linux.IoUring`.

### Windows (Stub Implementation)

Windows support is partially implemented with stub code. Full implementation requires:
- Windows HID API for device access
- SendInput API for keyboard/mouse simulation
- IOCP (I/O Completion Ports) for async I/O

## Installation

### 1. Install Zig

This project requires Zig 0.15.0 or later due to build system API changes.

#### Manual Installation (Recommended)
```bash
# Download Zig 0.15.x or 0.16.x-dev
# Visit https://ziglang.org/download/ for the latest version
wget https://ziglang.org/download/0.15.1/zig-linux-x86_64-0.15.1.tar.xz
tar xf zig-linux-x86_64-0.15.1.tar.xz
sudo mv zig-linux-x86_64-0.15.1 /opt/zig

# Add to PATH (add to ~/.bashrc or ~/.zshrc)
export PATH="/opt/zig:$PATH"
```

#### Note on Package Managers
Package managers may provide older Zig versions. Check your version with:
```bash
zig version
```

### 2. Load uinput Module

```bash
# Load uinput module for virtual input device
sudo modprobe uinput

# Make it persistent (optional)
echo "uinput" | sudo tee -a /etc/modules
```

**No external libraries required!** Zig includes its own io_uring implementation.

### 3. Set Up System (IMPORTANT)

The Linux kernel includes the `hid-steam` driver which intercepts Steam Controller input. You must configure the system to allow this mapper to work.

#### Easy Setup (Recommended)

Run the included setup script:
```bash
sudo ./setup.sh
```

This script:
1. Disables the kernel's "lizard mode" (built-in keyboard/mouse emulation)
2. Creates udev rules for device permissions
3. Configures the hid-steam driver to disable lizard mode by default
4. Adds your user to the 'input' group

After running the script:
1. Disconnect and reconnect your Steam Controller
2. Log out and back in (for group membership to take effect)

#### Manual Setup

If you prefer to set up manually:

**1. Disable Lizard Mode:**
```bash
# Disable for current session
echo N | sudo tee /sys/module/hid_steam/parameters/lizard_mode

# Disable permanently (survives reboots)
echo "options hid_steam lizard_mode=0" | sudo tee /etc/modprobe.d/hid-steam.conf
```

**2. Create udev rules** (`/etc/udev/rules.d/99-steam-controller.rules`):
```udev
# Steam Controller
SUBSYSTEM=="usb", ATTRS{idVendor}=="28de", MODE="0666"
KERNEL=="hidraw*", ATTRS{idVendor}=="28de", MODE="0666"

# uinput device
KERNEL=="uinput", MODE="0660", GROUP="input", OPTIONS+="static_node=uinput"

# Disable lizard mode on device connect
ACTION=="add", SUBSYSTEM=="hid", ATTRS{idVendor}=="28de", RUN+="/bin/sh -c 'echo N > /sys/module/hid_steam/parameters/lizard_mode 2>/dev/null || true'"
```

**3. Apply rules:**
```bash
sudo udevadm control --reload-rules
sudo udevadm trigger
sudo usermod -aG input $USER

# Log out and back in for group changes
```

### 4. Build the Project

```bash
cd steam-controller-mapper

# Build release version (optimized)
zig build -Doptimize=ReleaseFast

# Or build debug version
zig build

# Run tests
zig build test
```

### 5. Run the Mapper

```bash
# With default config (layout_config.yaml in current directory)
./zig-out/bin/steam-controller-mapper

# With custom config
./zig-out/bin/steam-controller-mapper -c /path/to/config.yaml

# With debug output
./zig-out/bin/steam-controller-mapper -d

# Show help
./zig-out/bin/steam-controller-mapper -h
```

## Configuration

Edit `layout_config.yaml` to customize the mapping. The file is well-documented with comments.

### Key Configuration Options

#### Gaming Mode vs Desktop Mode

```yaml
gaming_mode: true  # true: left trackpad = WASD, false: left trackpad = scroll
```

#### Mouse Sensitivity

```yaml
mouse:
  sensitivity: 1.0           # Overall multiplier
  smoothing_samples: 4       # Higher = smoother but more latency
  polling_rate_hz: 1000      # Internal polling rate
  interpolation_enabled: true

right_trackpad:
  sensitivity: 1.2           # Trackpad-specific sensitivity
  dead_zone_radius: 50       # Dead zone at center
```

#### WASD Settings (Gaming Mode)

```yaml
left_trackpad:
  gaming:
    dead_zone_radius: 4000   # Dead zone for WASD activation
    shift_activation_threshold: 20000  # Distance to activate shift (run)
```

#### Trigger Settings

```yaml
triggers:
  left:
    activation_threshold: 30   # Threshold to register press (0-255)
    action: "left_mouse"       # Maps to left mouse button
  right:
    activation_threshold: 30
    action: "right_mouse"      # Maps to right mouse button
```

#### Button Mappings

```yaml
buttons:
  a: "Space"           # Jump
  b: "E"               # Interact
  x: "R"               # Reload
  y: "Q"               # Ability
  left_shoulder: "G"   # Grenade
  right_shoulder: "F"  # Melee
  left_grip: "Tab"     # Scoreboard
  right_grip: "C"      # Crouch
```

### Available Key Names

- Letters: `A` through `Z`
- Numbers: `0` through `9`
- Function keys: `F1` through `F12`
- Modifiers: `LeftShift`, `RightShift`, `LeftCtrl`, `RightCtrl`, `LeftAlt`, `RightAlt`
- Navigation: `Up`, `Down`, `Left`, `Right`, `Home`, `End`, `PageUp`, `PageDown`
- Special: `Space`, `Enter`, `Tab`, `Escape`, `Backspace`, `Insert`, `Delete`
- Mouse buttons: `left_mouse`, `right_mouse`, `middle_mouse`

## Architecture

### Project Structure

```
src/
├── main.zig                 # Application entry point
├── config.zig               # YAML-like configuration parser
├── platform/
│   ├── linux.zig            # Linux-specific code (hidraw, uinput, io_uring)
│   └── windows.zig          # Windows stub (HID API, SendInput, IOCP)
├── protocol/
│   └── steam_controller.zig # Steam Controller HID protocol parser
├── mapping/
│   ├── input_mapper.zig     # High-level input mapping logic
│   └── sector.zig           # Sector-based directional mapping
└── input/
    └── smooth_mouse.zig     # Threaded smooth mouse movement
```

### Performance Optimizations

1. **io_uring**: Uses Linux's io_uring for zero-copy, asynchronous I/O with minimal syscall overhead
2. **Pre-computed Lookups**: Key mappings and sector boundaries are computed at initialization
3. **Separate Mouse Thread**: Dedicated thread interpolates mouse movements between trackpad samples
4. **Batch Event Writing**: Multiple input events are written in single syscalls
5. **Lock-free Communication**: Atomic operations for thread synchronization where possible
6. **Squared Distance Checks**: Dead zone checks use squared distances to avoid sqrt()

### Latency Considerations

- **Input Polling**: ~1000Hz default polling rate
- **io_uring**: Eliminates per-read syscall overhead
- **Smooth Mouse Thread**: Runs at configurable rate (default 1000Hz)
- **Event Batching**: Related events (key + syn) sent together
- **No Garbage Collection**: Zig's manual memory management avoids GC pauses

## Troubleshooting

### "Device not found"

1. Make sure Steam Controller is connected and powered on
2. Check if device appears: `ls /dev/hidraw*`
3. Verify permissions: `ls -la /dev/hidraw*`
4. If Steam is running, it may grab the device. Try stopping Steam

### "No input events" / Controller not responding

The Linux kernel's `hid-steam` driver may be intercepting input:

1. Check if lizard mode is enabled:
   ```bash
   cat /sys/module/hid_steam/parameters/lizard_mode
   ```
   If it shows `Y`, disable it:
   ```bash
   echo N | sudo tee /sys/module/hid_steam/parameters/lizard_mode
   ```

2. Run the setup script:
   ```bash
   sudo ./setup.sh
   ```

3. Reconnect the controller after making changes

### "Permission denied" for /dev/uinput

1. Check if uinput module is loaded: `lsmod | grep uinput`
2. Load module: `sudo modprobe uinput`
3. Check permissions: `ls -la /dev/uinput`
4. Apply udev rules (see installation section)

### "io_uring initialization failed"

1. Check kernel version: `uname -r` (requires 5.1+, 5.10+ recommended)
2. io_uring may be disabled by seccomp or container restrictions
3. The program automatically falls back to polling mode if io_uring is unavailable

### Mouse movement is jittery

1. Increase `smoothing_samples` in config
2. Enable `interpolation_enabled: true`
3. Increase `polling_rate_hz` if CPU allows

### Triggers activate too easily/hard

Adjust `activation_threshold` in the triggers section (0-255):
- Lower value = more sensitive
- Higher value = requires more pressure

## Steam Client Coexistence

The mapper is designed to work alongside Steam:

1. **Priority**: Opens the hidraw device first to receive input
2. **Lizard Mode**: Automatically disables Steam Controller's built-in mouse/keyboard emulation
3. **Exclusive Mode**: When enabled, prevents Steam from receiving raw input

If having issues with Steam:
1. In Steam, go to Settings > Controller > Desktop Configuration
2. Set "Desktop Layout" to a minimal configuration
3. Or disable Steam Input for the controller entirely

## Contributing

Contributions welcome! Areas that need work:

1. **Windows Implementation**: Complete the stub implementation in `src/platform/windows.zig`
2. **Gyro Support**: Add gyroscope-based mouse control using IMU data
3. **Haptic Feedback**: Implement rumble/vibration feedback
4. **Multiple Controllers**: Support for multiple connected controllers
5. **Profiles**: Hot-swappable configuration profiles

## License

MIT License - see LICENSE file for details.

## Acknowledgments

- [Steam Controller Protocol Documentation](https://dennis-hamester.gitlab.io/scraw/protocol/)
- [Linux HID-Steam Driver](https://git.kernel.org/pub/scm/linux/kernel/git/torvalds/linux.git/tree/drivers/hid/hid-steam.c)
- [sc-controller Project](https://github.com/kozec/sc-controller)
