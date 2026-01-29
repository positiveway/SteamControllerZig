const std = @import("std");
const fs = std.fs;
const mem = std.mem;
const posix = std.posix;

/// Mouse configuration
pub const MouseConfig = struct {
    sensitivity: f32 = 1.0,
    acceleration: f32 = 0.0,
    smoothing_samples: u32 = 4,
    polling_rate_hz: u32 = 1000,
    interpolation_enabled: bool = true,
};

/// Right trackpad configuration
pub const RightTrackpadConfig = struct {
    sensitivity: f32 = 1.2,
    dead_zone_radius: i32 = 50,
    edge_spin_enabled: bool = true,
    edge_spin_threshold: i32 = 30000,
    edge_spin_speed: f32 = 2.0,
};

/// Left trackpad gaming mode configuration
pub const LeftTrackpadGamingConfig = struct {
    dead_zone_radius: i32 = 4000,
    shift_activation_threshold: i32 = 20000,
    diagonal_threshold: f32 = 0.7,
};

/// Left trackpad scroll mode configuration
pub const LeftTrackpadScrollConfig = struct {
    sensitivity: f32 = 1.5,
    dead_zone_radius: i32 = 1000,
    invert: bool = false,
};

/// Left trackpad configuration
pub const LeftTrackpadConfig = struct {
    gaming: LeftTrackpadGamingConfig = .{},
    scroll: LeftTrackpadScrollConfig = .{},
};

/// Left stick configuration
pub const LeftStickConfig = struct {
    dead_zone_radius: i32 = 8000,
    diagonal_enabled: bool = false,
    up_key: []const u8 = "Up",
    down_key: []const u8 = "Down",
    left_key: []const u8 = "Left",
    right_key: []const u8 = "Right",
};

/// Trigger configuration
pub const TriggerConfig = struct {
    activation_threshold: u8 = 30,
    full_pull_threshold: u8 = 200,
    action: []const u8 = "",
};

/// Triggers configuration
pub const TriggersConfig = struct {
    left: TriggerConfig = .{ .action = "left_mouse" },
    right: TriggerConfig = .{ .action = "right_mouse" },
};

/// WASD keys configuration
pub const WasdKeysConfig = struct {
    up: []const u8 = "W",
    down: []const u8 = "S",
    left: []const u8 = "A",
    right: []const u8 = "D",
    shift: []const u8 = "LeftShift",
};

/// Button mappings
pub const ButtonMappings = struct {
    a: []const u8 = "Space",
    b: []const u8 = "E",
    x: []const u8 = "R",
    y: []const u8 = "Q",
    left_shoulder: []const u8 = "G",
    right_shoulder: []const u8 = "F",
    left_grip: []const u8 = "Tab",
    right_grip: []const u8 = "C",
    start: []const u8 = "Escape",
    select: []const u8 = "M",
    steam: []const u8 = "",
    left_trackpad_click: []const u8 = "LeftShift",
    right_trackpad_click: []const u8 = "left_mouse",
};

/// Advanced configuration
pub const AdvancedConfig = struct {
    device_path: []const u8 = "",
    use_io_uring: bool = true,
    io_uring_queue_depth: u32 = 32,
    exclusive_grab: bool = true,
    disable_lizard_mode: bool = true,
    debug_logging: bool = false,
    log_events: bool = false,
};

/// Complete configuration structure
pub const Config = struct {
    gaming_mode: bool = true,
    mouse: MouseConfig = .{},
    right_trackpad: RightTrackpadConfig = .{},
    left_trackpad: LeftTrackpadConfig = .{},
    left_stick: LeftStickConfig = .{},
    triggers: TriggersConfig = .{},
    wasd_keys: WasdKeysConfig = .{},
    buttons: ButtonMappings = .{},
    advanced: AdvancedConfig = .{},
    
    // Internal: allocator for string storage
    allocator: ?std.mem.Allocator = null,
    // Using ArrayListUnmanaged for Zig 0.15+ compatibility
    strings: std.ArrayListUnmanaged([]u8) = .{},
    
    pub fn deinit(self: *Config) void {
        if (self.allocator) |alloc| {
            for (self.strings.items) |s| {
                alloc.free(s);
            }
            self.strings.deinit(alloc);
        }
    }
};

/// Simple YAML-like config parser
pub const ConfigParser = struct {
    allocator: std.mem.Allocator,
    
    pub fn init(allocator: std.mem.Allocator) ConfigParser {
        return .{ .allocator = allocator };
    }
    
    /// Parse configuration from file
    pub fn parseFile(self: *ConfigParser, path: []const u8) !Config {
        const fd = posix.openat(posix.AT.FDCWD, path, .{}, 0) catch |err| {
            std.log.warn("Could not open config file '{s}': {}", .{ path, err });
            return err;
        };
        defer posix.close(fd);
        
        // Read file in chunks up to 1MB max
        const max_size = 1024 * 1024;
        var content: std.ArrayList(u8) = .empty;
        defer content.deinit(self.allocator);
        
        var buf: [4096]u8 = undefined;
        while (true) {
            const bytes_read = posix.read(fd, &buf) catch |err| {
                std.log.warn("Error reading config file: {}", .{err});
                return err;
            };
            if (bytes_read == 0) break;
            
            if (content.items.len + bytes_read > max_size) {
                return error.FileTooLarge;
            }
            try content.appendSlice(self.allocator, buf[0..bytes_read]);
        }
        
        return self.parse(content.items);
    }
    
    /// Parse configuration from string content
    pub fn parse(self: *ConfigParser, content: []const u8) !Config {
        var config = Config{
            .allocator = self.allocator,
            .strings = .{},
        };
        
        var current_section: []const u8 = "";
        var current_subsection: []const u8 = "";
        
        var lines = mem.splitScalar(u8, content, '\n');
        while (lines.next()) |line| {
            const trimmed = mem.trim(u8, line, " \t\r");
            
            // Skip empty lines and comments
            if (trimmed.len == 0 or trimmed[0] == '#') continue;
            
            // Check for section headers (no leading whitespace)
            if (!mem.startsWith(u8, line, " ") and !mem.startsWith(u8, line, "\t")) {
                if (mem.endsWith(u8, trimmed, ":") and !mem.containsAtLeast(u8, trimmed, 2, ":")) {
                    current_section = trimmed[0..trimmed.len - 1];
                    current_subsection = "";
                    continue;
                }
            }
            
            // Check for subsection headers (2 spaces or 1 tab indent)
            const indent_level = countIndent(line);
            if (indent_level == 1 and mem.endsWith(u8, trimmed, ":") and !mem.containsAtLeast(u8, trimmed, 2, ":")) {
                current_subsection = trimmed[0..trimmed.len - 1];
                continue;
            }
            
            // Parse key-value pairs
            if (mem.indexOf(u8, trimmed, ":")) |colon_pos| {
                const key = mem.trim(u8, trimmed[0..colon_pos], " \t");
                var value = mem.trim(u8, trimmed[colon_pos + 1..], " \t");
                
                // Remove comments from value FIRST (before quote removal)
                // to avoid matching quotes inside comments
                if (mem.indexOf(u8, value, "#")) |comment_pos| {
                    value = mem.trim(u8, value[0..comment_pos], " \t");
                }
                
                // Remove quotes if present
                if (value.len >= 2 and value[0] == '"' and value[value.len - 1] == '"') {
                    value = value[1..value.len - 1];
                }
                
                try self.setValue(&config, current_section, current_subsection, key, value);
            }
        }
        
        return config;
    }
    
    fn countIndent(line: []const u8) usize {
        var spaces: usize = 0;
        for (line) |c| {
            if (c == ' ') {
                spaces += 1;
            } else if (c == '\t') {
                return 1; // Tab counts as 1 indent level
            } else {
                break;
            }
        }
        return spaces / 2; // 2 spaces = 1 indent level
    }
    
    fn setValue(self: *ConfigParser, config: *Config, section: []const u8, subsection: []const u8, key: []const u8, value: []const u8) !void {
        // Top-level values
        if (section.len == 0 or mem.eql(u8, section, key)) {
            if (mem.eql(u8, key, "gaming_mode")) {
                config.gaming_mode = parseBool(value);
            }
            return;
        }
        
        // Mouse section
        if (mem.eql(u8, section, "mouse")) {
            if (mem.eql(u8, key, "sensitivity")) {
                config.mouse.sensitivity = parseFloat(value);
            } else if (mem.eql(u8, key, "acceleration")) {
                config.mouse.acceleration = parseFloat(value);
            } else if (mem.eql(u8, key, "smoothing_samples")) {
                config.mouse.smoothing_samples = parseU32(value);
            } else if (mem.eql(u8, key, "polling_rate_hz")) {
                config.mouse.polling_rate_hz = parseU32(value);
            } else if (mem.eql(u8, key, "interpolation_enabled")) {
                config.mouse.interpolation_enabled = parseBool(value);
            }
            return;
        }
        
        // Right trackpad section
        if (mem.eql(u8, section, "right_trackpad")) {
            if (mem.eql(u8, key, "sensitivity")) {
                config.right_trackpad.sensitivity = parseFloat(value);
            } else if (mem.eql(u8, key, "dead_zone_radius")) {
                config.right_trackpad.dead_zone_radius = parseInt(value);
            } else if (mem.eql(u8, key, "edge_spin_enabled")) {
                config.right_trackpad.edge_spin_enabled = parseBool(value);
            } else if (mem.eql(u8, key, "edge_spin_threshold")) {
                config.right_trackpad.edge_spin_threshold = parseInt(value);
            } else if (mem.eql(u8, key, "edge_spin_speed")) {
                config.right_trackpad.edge_spin_speed = parseFloat(value);
            }
            return;
        }
        
        // Left trackpad section
        if (mem.eql(u8, section, "left_trackpad")) {
            if (mem.eql(u8, subsection, "gaming")) {
                if (mem.eql(u8, key, "dead_zone_radius")) {
                    config.left_trackpad.gaming.dead_zone_radius = parseInt(value);
                } else if (mem.eql(u8, key, "shift_activation_threshold")) {
                    config.left_trackpad.gaming.shift_activation_threshold = parseInt(value);
                } else if (mem.eql(u8, key, "diagonal_threshold")) {
                    config.left_trackpad.gaming.diagonal_threshold = parseFloat(value);
                }
            } else if (mem.eql(u8, subsection, "scroll")) {
                if (mem.eql(u8, key, "sensitivity")) {
                    config.left_trackpad.scroll.sensitivity = parseFloat(value);
                } else if (mem.eql(u8, key, "dead_zone_radius")) {
                    config.left_trackpad.scroll.dead_zone_radius = parseInt(value);
                } else if (mem.eql(u8, key, "invert")) {
                    config.left_trackpad.scroll.invert = parseBool(value);
                }
            }
            return;
        }
        
        // Left stick section
        if (mem.eql(u8, section, "left_stick")) {
            if (mem.eql(u8, key, "dead_zone_radius")) {
                config.left_stick.dead_zone_radius = parseInt(value);
            } else if (mem.eql(u8, key, "diagonal_enabled")) {
                config.left_stick.diagonal_enabled = parseBool(value);
            } else if (mem.eql(u8, key, "up_key")) {
                config.left_stick.up_key = try self.allocString(config, value);
            } else if (mem.eql(u8, key, "down_key")) {
                config.left_stick.down_key = try self.allocString(config, value);
            } else if (mem.eql(u8, key, "left_key")) {
                config.left_stick.left_key = try self.allocString(config, value);
            } else if (mem.eql(u8, key, "right_key")) {
                config.left_stick.right_key = try self.allocString(config, value);
            }
            return;
        }
        
        // Triggers section
        if (mem.eql(u8, section, "triggers")) {
            if (mem.eql(u8, subsection, "left")) {
                if (mem.eql(u8, key, "activation_threshold")) {
                    config.triggers.left.activation_threshold = parseU8(value);
                } else if (mem.eql(u8, key, "full_pull_threshold")) {
                    config.triggers.left.full_pull_threshold = parseU8(value);
                } else if (mem.eql(u8, key, "action")) {
                    config.triggers.left.action = try self.allocString(config, value);
                }
            } else if (mem.eql(u8, subsection, "right")) {
                if (mem.eql(u8, key, "activation_threshold")) {
                    config.triggers.right.activation_threshold = parseU8(value);
                } else if (mem.eql(u8, key, "full_pull_threshold")) {
                    config.triggers.right.full_pull_threshold = parseU8(value);
                } else if (mem.eql(u8, key, "action")) {
                    config.triggers.right.action = try self.allocString(config, value);
                }
            }
            return;
        }
        
        // WASD keys section
        if (mem.eql(u8, section, "wasd_keys")) {
            if (mem.eql(u8, key, "up")) {
                config.wasd_keys.up = try self.allocString(config, value);
            } else if (mem.eql(u8, key, "down")) {
                config.wasd_keys.down = try self.allocString(config, value);
            } else if (mem.eql(u8, key, "left")) {
                config.wasd_keys.left = try self.allocString(config, value);
            } else if (mem.eql(u8, key, "right")) {
                config.wasd_keys.right = try self.allocString(config, value);
            } else if (mem.eql(u8, key, "shift")) {
                config.wasd_keys.shift = try self.allocString(config, value);
            }
            return;
        }
        
        // Buttons section
        if (mem.eql(u8, section, "buttons")) {
            if (mem.eql(u8, key, "a")) {
                config.buttons.a = try self.allocString(config, value);
            } else if (mem.eql(u8, key, "b")) {
                config.buttons.b = try self.allocString(config, value);
            } else if (mem.eql(u8, key, "x")) {
                config.buttons.x = try self.allocString(config, value);
            } else if (mem.eql(u8, key, "y")) {
                config.buttons.y = try self.allocString(config, value);
            } else if (mem.eql(u8, key, "left_shoulder")) {
                config.buttons.left_shoulder = try self.allocString(config, value);
            } else if (mem.eql(u8, key, "right_shoulder")) {
                config.buttons.right_shoulder = try self.allocString(config, value);
            } else if (mem.eql(u8, key, "left_grip")) {
                config.buttons.left_grip = try self.allocString(config, value);
            } else if (mem.eql(u8, key, "right_grip")) {
                config.buttons.right_grip = try self.allocString(config, value);
            } else if (mem.eql(u8, key, "start")) {
                config.buttons.start = try self.allocString(config, value);
            } else if (mem.eql(u8, key, "select")) {
                config.buttons.select = try self.allocString(config, value);
            } else if (mem.eql(u8, key, "steam")) {
                config.buttons.steam = try self.allocString(config, value);
            } else if (mem.eql(u8, key, "left_trackpad_click")) {
                config.buttons.left_trackpad_click = try self.allocString(config, value);
            } else if (mem.eql(u8, key, "right_trackpad_click")) {
                config.buttons.right_trackpad_click = try self.allocString(config, value);
            }
            return;
        }
        
        // Advanced section
        if (mem.eql(u8, section, "advanced")) {
            if (mem.eql(u8, key, "device_path")) {
                config.advanced.device_path = try self.allocString(config, value);
            } else if (mem.eql(u8, key, "use_io_uring")) {
                config.advanced.use_io_uring = parseBool(value);
            } else if (mem.eql(u8, key, "io_uring_queue_depth")) {
                config.advanced.io_uring_queue_depth = parseU32(value);
            } else if (mem.eql(u8, key, "exclusive_grab")) {
                config.advanced.exclusive_grab = parseBool(value);
            } else if (mem.eql(u8, key, "disable_lizard_mode")) {
                config.advanced.disable_lizard_mode = parseBool(value);
            } else if (mem.eql(u8, key, "debug_logging")) {
                config.advanced.debug_logging = parseBool(value);
            } else if (mem.eql(u8, key, "log_events")) {
                config.advanced.log_events = parseBool(value);
            }
            return;
        }
    }
    
    fn allocString(self: *ConfigParser, config: *Config, value: []const u8) ![]const u8 {
        const copy = try self.allocator.alloc(u8, value.len);
        @memcpy(copy, value);
        try config.strings.append(self.allocator, copy);
        return copy;
    }
    
    fn parseBool(value: []const u8) bool {
        return mem.eql(u8, value, "true") or mem.eql(u8, value, "yes") or mem.eql(u8, value, "1");
    }
    
    fn parseFloat(value: []const u8) f32 {
        return std.fmt.parseFloat(f32, value) catch 0.0;
    }
    
    fn parseInt(value: []const u8) i32 {
        return std.fmt.parseInt(i32, value, 10) catch 0;
    }
    
    fn parseU32(value: []const u8) u32 {
        return std.fmt.parseInt(u32, value, 10) catch 0;
    }
    
    fn parseU8(value: []const u8) u8 {
        return std.fmt.parseInt(u8, value, 10) catch 0;
    }
};

test "parse config" {
    const allocator = std.testing.allocator;
    var parser = ConfigParser.init(allocator);
    
    const test_config =
        \\gaming_mode: true
        \\mouse:
        \\  sensitivity: 1.5
        \\  smoothing_samples: 8
        \\triggers:
        \\  left:
        \\    activation_threshold: 25
    ;
    
    var config = try parser.parse(test_config);
    defer config.deinit();
    
    try std.testing.expect(config.gaming_mode == true);
    try std.testing.expect(config.mouse.sensitivity == 1.5);
    try std.testing.expect(config.mouse.smoothing_samples == 8);
    try std.testing.expect(config.triggers.left.activation_threshold == 25);
}
