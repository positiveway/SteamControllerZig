const std = @import("std");
const builtin = @import("builtin");
const posix = std.posix;
const linux = std.os.linux;

const config_mod = @import("config.zig");
const platform = @import("platform/linux.zig");
const steam = @import("protocol/steam_controller.zig");
const input_mapper = @import("mapping/input_mapper.zig");

const Config = config_mod.Config;
const ConfigParser = config_mod.ConfigParser;
const HidRawDevice = platform.HidRawDevice;
const EvdevInputDevice = platform.EvdevInputDevice;
const JoystickInputDevice = platform.JoystickInputDevice;
const JsEvent = platform.JsEvent;
const VirtualInputDevice = platform.VirtualInputDevice;
const IoUring = platform.IoUring;
const PacketParser = steam.PacketParser;
const InputMapper = input_mapper.InputMapper;

/// Default configuration file path
const DEFAULT_CONFIG_PATH = "layout_config.yaml";

/// Global flag for graceful shutdown (set by signal handler)
var should_shutdown: std.atomic.Value(bool) = std.atomic.Value(bool).init(false);

/// Signal handler for SIGINT/SIGTERM
fn signalHandler(sig: linux.SIG) callconv(.c) void {
    _ = sig;
    should_shutdown.store(true, .seq_cst);
}

/// Application state
const App = struct {
    allocator: std.mem.Allocator,
    config: Config,
    hidraw_device: ?HidRawDevice = null,
    evdev_device: ?EvdevInputDevice = null,
    joystick_device: ?JoystickInputDevice = null,
    virtual_device: ?VirtualInputDevice = null,
    io_uring: ?IoUring = null,
    packet_parser: PacketParser,
    mapper: ?InputMapper = null,
    debug_mode: bool = false,
    use_evdev: bool = false,
    use_joystick: bool = false,
    
    /// Initialize application
    pub fn init(allocator: std.mem.Allocator) App {
        return .{
            .allocator = allocator,
            .config = .{},
            .packet_parser = PacketParser.init(),
        };
    }
    
    /// Load configuration from file
    pub fn loadConfig(self: *App, path: []const u8) !void {
        var parser = ConfigParser.init(self.allocator);
        self.config = try parser.parseFile(path);
        self.debug_mode = self.config.advanced.debug_logging;
        
        if (self.debug_mode) {
            std.log.info("Configuration loaded from {s}", .{path});
            std.log.info("Gaming mode: {}", .{self.config.gaming_mode});
        }
    }
    
    /// Find and open Steam Controller device
    /// Tries joystick first (kernel hid-steam driver), then evdev, falls back to hidraw
    pub fn openDevice(self: *App) !void {
        // First, try to open via joystick (kernel driver handles parsing, joydev interface works)
        if (self.debug_mode) {
            std.log.info("Trying joystick input (kernel hid-steam driver)...", .{});
        }
        
        if (JoystickInputDevice.findAndOpen()) |js| {
            self.joystick_device = js;
            self.use_joystick = true;
            std.log.info("Using joystick input from kernel driver at {s}", .{self.joystick_device.?.getPath()});
            
            // Also try to open hidraw for sending haptic feedback
            if (HidRawDevice.findAndOpen()) |hidraw| {
                self.hidraw_device = hidraw;
                if (self.debug_mode) {
                    std.log.info("Opened hidraw for haptic feedback at {s}", .{self.hidraw_device.?.getPath()});
                }
            } else |_| {
                if (self.debug_mode) {
                    std.log.info("No hidraw available for haptics (not critical)", .{});
                }
            }
            
            return;
        } else |js_err| {
            if (self.debug_mode) {
                std.log.info("Joystick not available: {}, trying evdev...", .{js_err});
            }
        }
        
        // Try evdev (may not work with hid-steam but keeping as fallback)
        if (self.debug_mode) {
            std.log.info("Trying evdev input...", .{});
        }
        
        if (EvdevInputDevice.findAndOpen()) |evdev| {
            self.evdev_device = evdev;
            self.use_evdev = true;
            std.log.info("Using evdev input from kernel driver at {s}", .{self.evdev_device.?.getPath()});
            
            // Grab device exclusively if configured
            if (self.config.advanced.exclusive_grab) {
                if (self.debug_mode) {
                    std.log.info("Grabbing evdev device exclusively", .{});
                }
                self.evdev_device.?.grab() catch |err| {
                    std.log.warn("Failed to grab evdev device: {}", .{err});
                };
            }
            
            // Also try to open hidraw for sending haptic feedback
            if (HidRawDevice.findAndOpen()) |hidraw| {
                self.hidraw_device = hidraw;
                if (self.debug_mode) {
                    std.log.info("Opened hidraw for haptic feedback at {s}", .{self.hidraw_device.?.getPath()});
                }
            } else |_| {
                if (self.debug_mode) {
                    std.log.info("No hidraw available for haptics (not critical)", .{});
                }
            }
            
            return;
        } else |evdev_err| {
            if (self.debug_mode) {
                std.log.info("Evdev not available: {}, trying hidraw...", .{evdev_err});
            }
        }
        
        // Fall back to hidraw (requires unbinding hid-steam driver)
        if (self.config.advanced.device_path.len > 0) {
            // Use specified device path
            if (self.debug_mode) {
                std.log.info("Opening specified device: {s}", .{self.config.advanced.device_path});
            }
            self.hidraw_device = try HidRawDevice.open(self.config.advanced.device_path);
        } else {
            // Auto-detect Steam Controller
            if (self.debug_mode) {
                std.log.info("Auto-detecting Steam Controller via hidraw...", .{});
            }
            self.hidraw_device = try HidRawDevice.findAndOpen();
        }
        
        self.use_evdev = false;
        std.log.info("Steam Controller found at {s}", .{self.hidraw_device.?.getPath()});
        
        // Send initialization packets to configure the controller (only for hidraw mode)
        if (self.config.advanced.disable_lizard_mode) {
            if (self.debug_mode) {
                std.log.info("Sending initialization packets to controller via feature reports", .{});
            }
            
            const init_packets = PacketParser.getInitPackets();
            for (init_packets, 0..) |packet, i| {
                // Try feature report first (bypasses kernel driver)
                self.hidraw_device.?.sendFeatureReport(&packet) catch |err| {
                    if (self.debug_mode) {
                        std.log.warn("Feature report {d} failed: {}, trying regular write", .{ i, err });
                    }
                    // Fall back to regular write
                    _ = self.hidraw_device.?.write(&packet) catch |err2| {
                        std.log.warn("Failed to send init packet {d}: {}", .{ i, err2 });
                    };
                };
            }
            
            if (self.debug_mode) {
                std.log.info("Controller initialization complete", .{});
            }
        }
    }
    
    /// Create virtual input device
    pub fn createVirtualDevice(self: *App) !void {
        if (self.debug_mode) {
            std.log.info("Creating virtual input device", .{});
        }
        self.virtual_device = try VirtualInputDevice.create("Steam Controller Mapper");
        std.log.info("Virtual input device created", .{});
    }
    
    /// Initialize io_uring if enabled
    pub fn initIoUring(self: *App) !void {
        if (!self.config.advanced.use_io_uring) {
            if (self.debug_mode) {
                std.log.info("io_uring disabled in config", .{});
            }
            return;
        }
        
        if (self.debug_mode) {
            std.log.info("Initializing io_uring with queue depth {}", .{self.config.advanced.io_uring_queue_depth});
        }
        
        self.io_uring = try IoUring.init(@truncate(self.config.advanced.io_uring_queue_depth));
        std.log.info("io_uring initialized", .{});
    }
    
    /// Initialize input mapper
    pub fn initMapper(self: *App) !void {
        self.mapper = InputMapper.init(self.config);
        
        if (self.virtual_device) |*vd| {
            try self.mapper.?.setDevice(vd);
        }
        
        if (self.debug_mode) {
            std.log.info("Input mapper initialized", .{});
        }
    }
    
    /// Main event loop using polling
    pub fn runPollingLoop(self: *App) !void {
        const hidraw = &self.hidraw_device.?;
        var mapper = &self.mapper.?;
        
        var read_buffer: [64]u8 = undefined;
        var poll_fds = [_]posix.pollfd{
            .{ .fd = hidraw.fd, .events = posix.POLL.IN, .revents = 0 },
        };
        
        std.log.info("Starting main loop (polling mode)", .{});
        std.log.info("Press Ctrl+C to exit", .{});
        
        while (!should_shutdown.load(.seq_cst)) {
            // Poll with 10ms timeout
            const poll_result = posix.poll(&poll_fds, 10) catch |err| {
                // Check for signal interrupt or other error
                std.log.debug("Poll error: {}", .{err});
                continue;
            };
            
            if (poll_result == 0) {
                // Timeout - continue loop
                continue;
            }
            
            if (poll_fds[0].revents & posix.POLL.IN != 0) {
                // Read available data
                const bytes_read = hidraw.read(&read_buffer) catch |err| {
                    if (err == error.WouldBlock) continue;
                    std.log.err("Read error: {}", .{err});
                    continue;
                };
                
                if (bytes_read == 64) {
                    // Parse packet
                    const result = self.packet_parser.parse(&read_buffer);
                    
                    switch (result) {
                        .state => |state| {
                            if (self.config.advanced.log_events) {
                                self.logState(state);
                            }
                            
                            // Process state through mapper
                            try mapper.processState(state);
                        },
                        .hotplug => |event| {
                            std.log.info("Hotplug event: {}", .{event});
                        },
                        .err => |err| {
                            if (self.debug_mode) {
                                std.log.warn("Parse error: {}", .{err});
                            }
                        },
                        else => {},
                    }
                }
            }
            
            if (poll_fds[0].revents & posix.POLL.ERR != 0) {
                std.log.err("Device error", .{});
                return error.DeviceError;
            }
            
            if (poll_fds[0].revents & posix.POLL.HUP != 0) {
                std.log.info("Device disconnected", .{});
                return error.DeviceDisconnected;
            }
        }
    }
    
    /// Main event loop using io_uring
    pub fn runIoUringLoop(self: *App) !void {
        var ring = &self.io_uring.?;
        const hidraw = &self.hidraw_device.?;
        var mapper = &self.mapper.?;
        
        var read_buffer: [64]u8 = undefined;
        
        std.log.info("Starting main loop (io_uring mode)", .{});
        std.log.info("Press Ctrl+C to exit", .{});
        
        // Submit initial read
        try ring.submitRead(hidraw.fd, &read_buffer, 0);
        
        while (!should_shutdown.load(.seq_cst)) {
            // Submit pending operations and wait
            _ = try ring.submitAndWait(1);
            
            // Process completions
            const maybe_cqe = try ring.getCqe();
            
            // Check if we got interrupted by a signal
            if (maybe_cqe == null) {
                continue; // Will check should_shutdown at loop start
            }
            const cqe = maybe_cqe.?;
            
            if (cqe.res < 0) {
                const errno: linux.E = @enumFromInt(@as(u16, @truncate(@as(u32, @bitCast(-cqe.res)))));
                if (errno == .AGAIN) {
                    // Resubmit read
                    try ring.submitRead(hidraw.fd, &read_buffer, 0);
                    continue;
                }
                std.log.err("io_uring read error: {}", .{errno});
                continue;
            }
            
            if (cqe.res == 64) {
                // Parse packet
                const result = self.packet_parser.parse(&read_buffer);
                
                switch (result) {
                    .state => |state| {
                        if (self.config.advanced.log_events) {
                            self.logState(state);
                        }
                        
                        // Process state through mapper
                        try mapper.processState(state);
                    },
                    .hotplug => |event| {
                        std.log.info("Hotplug event: {}", .{event});
                    },
                    else => {},
                }
            }
            
            // Submit next read
            try ring.submitRead(hidraw.fd, &read_buffer, 0);
        }
    }
    
    /// Main event loop using evdev input from kernel driver
    pub fn runEvdevLoop(self: *App) !void {
        var evdev = &self.evdev_device.?;
        var mapper = &self.mapper.?;
        
        var events: [32]platform.InputEvent = undefined;
        var poll_fds = [_]posix.pollfd{
            .{ .fd = evdev.getFd(), .events = posix.POLL.IN, .revents = 0 },
        };
        
        std.log.info("Starting main loop (evdev mode - kernel driver)", .{});
        std.log.info("Press Ctrl+C to exit", .{});
        
        while (!should_shutdown.load(.seq_cst)) {
            // Poll with 10ms timeout
            const poll_result = posix.poll(&poll_fds, 10) catch |err| {
                std.log.debug("Poll error: {}", .{err});
                continue;
            };
            
            if (poll_result == 0) {
                // Timeout - continue loop
                continue;
            }
            
            if (poll_fds[0].revents & posix.POLL.IN != 0) {
                // Read available events
                const event_count = evdev.readEvents(&events) catch |err| {
                    if (err == error.WouldBlock) continue;
                    std.log.err("Read error: {}", .{err});
                    continue;
                };
                
                // Process each event
                for (events[0..event_count]) |event| {
                    if (self.config.advanced.log_events) {
                        std.log.debug("Event: type={d}, code={d}, value={d}", .{ event.type, event.code, event.value });
                    }
                    
                    // Map evdev event to our controller state and process
                    try mapper.processEvdevEvent(event);
                }
            }
            
            if (poll_fds[0].revents & posix.POLL.ERR != 0) {
                std.log.err("Device error", .{});
                return error.DeviceError;
            }
            
            if (poll_fds[0].revents & posix.POLL.HUP != 0) {
                std.log.info("Device disconnected", .{});
                return error.DeviceDisconnected;
            }
        }
    }
    
    /// Main event loop using joystick input from kernel driver
    pub fn runJoystickLoop(self: *App) !void {
        var js = &self.joystick_device.?;
        var mapper = &self.mapper.?;
        
        var events: [32]JsEvent = undefined;
        var poll_fds = [_]posix.pollfd{
            .{ .fd = js.getFd(), .events = posix.POLL.IN, .revents = 0 },
        };
        
        std.log.info("Starting main loop (joystick mode - kernel driver)", .{});
        std.log.info("Press Ctrl+C to exit", .{});
        
        while (!should_shutdown.load(.seq_cst)) {
            // Poll with 10ms timeout
            const poll_result = posix.poll(&poll_fds, 10) catch |err| {
                std.log.debug("Poll error: {}", .{err});
                continue;
            };
            
            if (poll_result == 0) {
                // Timeout - continue loop
                continue;
            }
            
            if (poll_fds[0].revents & posix.POLL.IN != 0) {
                // Read available events
                const event_count = js.readEvents(&events) catch |err| {
                    if (err == error.WouldBlock) continue;
                    std.log.err("Read error: {}", .{err});
                    continue;
                };
                
                // Process each event
                for (events[0..event_count]) |event| {
                    // Skip init events
                    if (event.type & JsEvent.JS_EVENT_INIT != 0) continue;
                    
                    if (self.config.advanced.log_events) {
                        std.log.debug("JS Event: type={d}, number={d}, value={d}", .{ event.type, event.number, event.value });
                    }
                    
                    // Map joystick event and process
                    try mapper.processJsEvent(event);
                }
            }
            
            if (poll_fds[0].revents & posix.POLL.ERR != 0) {
                std.log.err("Device error", .{});
                return error.DeviceError;
            }
            
            if (poll_fds[0].revents & posix.POLL.HUP != 0) {
                std.log.info("Device disconnected", .{});
                return error.DeviceDisconnected;
            }
        }
    }
    
    /// Log controller state for debugging
    fn logState(self: *App, state: steam.ControllerState) void {
        _ = self;
        std.log.debug(
            "seq={} btn=0x{x:0>6} lt={} rt={} lx={} ly={} rx={} ry={}",
            .{
                state.sequence,
                state.buttons,
                state.left_trigger,
                state.right_trigger,
                state.left_x,
                state.left_y,
                state.right_x,
                state.right_y,
            },
        );
    }
    
    /// Cleanup resources
    pub fn deinit(self: *App) void {
        if (self.mapper) |*m| {
            m.deinit();
        }
        
        if (self.io_uring) |*ring| {
            ring.deinit();
        }
        
        if (self.virtual_device) |*vd| {
            vd.destroy();
        }
        
        if (self.hidraw_device) |*hd| {
            hd.close();
        }
        
        if (self.evdev_device) |*ed| {
            ed.close();
        }
        
        if (self.joystick_device) |*jd| {
            jd.close();
        }
        
        self.config.deinit();
        
        std.log.info("Cleanup complete", .{});
    }
};

/// Print usage information
fn printUsage() void {
    const usage =
        \\Steam Controller Mapper
        \\
        \\Usage: steam-controller-mapper [options]
        \\
        \\Options:
        \\  -c, --config <path>    Path to configuration file (default: layout_config.yaml)
        \\  -d, --debug            Enable debug logging
        \\  -h, --help             Show this help message
        \\  -v, --version          Show version information
        \\
        \\Example:
        \\  steam-controller-mapper -c my_config.yaml
        \\
        \\Notes:
        \\  - Requires root or appropriate permissions for /dev/hidraw* and /dev/uinput
        \\  - Add your user to the 'input' group or use udev rules for non-root access
        \\
    ;
    std.debug.print("{s}", .{usage});
}

/// Print version information
fn printVersion() void {
    std.debug.print("Steam Controller Mapper v1.1.0\n", .{});
    std.debug.print("Built with Zig {d}.{d}.{d}", .{
        builtin.zig_version.major,
        builtin.zig_version.minor,
        builtin.zig_version.patch,
    });
    if (builtin.zig_version.pre) |pre| {
        std.debug.print("-{s}", .{pre});
    }
    std.debug.print("\n", .{});
    std.debug.print("Target: {s}-{s}\n", .{
        @tagName(builtin.cpu.arch),
        @tagName(builtin.os.tag),
    });
}

pub fn main(init: std.process.Init.Minimal) !void {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();
    
    // Install signal handlers for graceful shutdown
    const act = posix.Sigaction{
        .handler = .{ .handler = signalHandler },
        .mask = .{0} ** 16,
        .flags = 0,
    };
    posix.sigaction(linux.SIG.INT, &act, null);
    posix.sigaction(linux.SIG.TERM, &act, null);
    
    // Parse command line arguments
    var config_path: []const u8 = DEFAULT_CONFIG_PATH;
    var force_debug = false;
    
    var args = std.process.Args.Iterator.init(init.args);
    
    // Skip program name
    _ = args.skip();
    
    while (args.next()) |arg| {
        if (std.mem.eql(u8, arg, "-h") or std.mem.eql(u8, arg, "--help")) {
            printUsage();
            return;
        } else if (std.mem.eql(u8, arg, "-v") or std.mem.eql(u8, arg, "--version")) {
            printVersion();
            return;
        } else if (std.mem.eql(u8, arg, "-d") or std.mem.eql(u8, arg, "--debug")) {
            force_debug = true;
        } else if (std.mem.eql(u8, arg, "-c") or std.mem.eql(u8, arg, "--config")) {
            if (args.next()) |path| {
                config_path = path;
            } else {
                std.debug.print("Error: --config requires a path argument\n", .{});
                return;
            }
        }
    }
    
    std.log.info("Steam Controller Mapper starting...", .{});
    
    var app = App.init(allocator);
    defer app.deinit();
    
    // Load configuration
    app.loadConfig(config_path) catch |err| {
        std.log.err("Failed to load config from {s}: {}", .{ config_path, err });
        std.log.info("Using default configuration", .{});
    };
    
    if (force_debug) {
        app.debug_mode = true;
        app.config.advanced.debug_logging = true;
    }
    
    // Open Steam Controller
    app.openDevice() catch |err| {
        std.log.err("Failed to open Steam Controller: {}", .{err});
        std.log.info("Make sure:", .{});
        std.log.info("  1. Steam Controller is connected", .{});
        std.log.info("  2. You have permission to access /dev/hidraw*", .{});
        std.log.info("  3. Steam client is not holding the device exclusively", .{});
        return err;
    };
    
    // Create virtual input device
    app.createVirtualDevice() catch |err| {
        std.log.err("Failed to create virtual device: {}", .{err});
        std.log.info("Make sure:", .{});
        std.log.info("  1. You have permission to access /dev/uinput", .{});
        std.log.info("  2. The uinput kernel module is loaded", .{});
        return err;
    };
    
    // Initialize io_uring if enabled
    app.initIoUring() catch |err| {
        std.log.warn("Failed to initialize io_uring: {}, falling back to polling", .{err});
        app.config.advanced.use_io_uring = false;
    };
    
    // Initialize mapper
    try app.initMapper();
    
    // Run main loop
    if (app.use_joystick) {
        // Joystick mode - kernel driver handles parsing, uses joydev interface
        app.runJoystickLoop() catch |err| {
            std.log.err("Main loop error: {}", .{err});
        };
    } else if (app.use_evdev) {
        // Evdev mode - kernel driver handles parsing
        app.runEvdevLoop() catch |err| {
            std.log.err("Main loop error: {}", .{err});
        };
    } else if (app.io_uring != null) {
        // Hidraw mode with io_uring
        app.runIoUringLoop() catch |err| {
            std.log.err("Main loop error: {}", .{err});
        };
    } else {
        // Hidraw mode with polling
        app.runPollingLoop() catch |err| {
            std.log.err("Main loop error: {}", .{err});
        };
    }
    
    std.log.info("Shutting down gracefully...", .{});
}

test "config parser" {
    _ = @import("config.zig");
}

test "protocol parser" {
    _ = @import("protocol/steam_controller.zig");
}

test "sector mapper" {
    _ = @import("mapping/sector.zig");
}

test "smooth mouse" {
    _ = @import("input/smooth_mouse.zig");
}

test "platform linux" {
    _ = @import("platform/linux.zig");
}
