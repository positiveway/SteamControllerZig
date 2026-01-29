const std = @import("std");
const mem = std.mem;

/// Steam Controller packet types
pub const PacketType = enum(u8) {
    state = 0x01,
    disable_lizard_mode = 0x81,
    identification = 0x83,
    enable_lizard_buttons = 0x85,
    configuration = 0x87,
    enable_lizard_mouse = 0x8e,
    haptic_feedback = 0x8f,
    reset = 0x95,
    turn_off = 0x9f,
    _,
};

/// State packet sub-types
pub const StateSubType = enum(u8) {
    update = 0x01,
    hotplug = 0x03,
    sequence = 0x04,
    _,
};

/// Button bit masks (24-bit field)
pub const ButtonMask = struct {
    pub const RIGHT_GRIP: u24 = 0x000001;
    pub const LEFT_TRACKPAD_CLICK: u24 = 0x000002; // Also joystick click
    pub const RIGHT_TRACKPAD_CLICK: u24 = 0x000004;
    pub const LEFT_TRACKPAD_TOUCH: u24 = 0x000008;
    pub const RIGHT_TRACKPAD_TOUCH: u24 = 0x000010;
    pub const JOYSTICK_CLICK: u24 = 0x000040;
    pub const TRACKPAD_AND_JOYSTICK: u24 = 0x000080;
    pub const DPAD_UP: u24 = 0x000100;
    pub const DPAD_RIGHT: u24 = 0x000200;
    pub const DPAD_LEFT: u24 = 0x000400;
    pub const DPAD_DOWN: u24 = 0x000800;
    pub const SELECT: u24 = 0x001000;
    pub const STEAM: u24 = 0x002000;
    pub const START: u24 = 0x004000;
    pub const LEFT_GRIP: u24 = 0x008000;
    pub const RIGHT_TRIGGER_FULL: u24 = 0x010000;
    pub const LEFT_TRIGGER_FULL: u24 = 0x020000;
    pub const RIGHT_SHOULDER: u24 = 0x040000;
    pub const LEFT_SHOULDER: u24 = 0x080000;
    pub const Y: u24 = 0x100000;
    pub const B: u24 = 0x200000;
    pub const X: u24 = 0x400000;
    pub const A: u24 = 0x800000;
};

/// Parsed controller state
pub const ControllerState = struct {
    /// Sequence number for packet ordering
    sequence: u32 = 0,
    
    /// Button states (bitfield)
    buttons: u24 = 0,
    
    /// Left trigger value (0-255 for wireless, 0-65535 for wired)
    left_trigger: u16 = 0,
    
    /// Right trigger value (0-255 for wireless, 0-65535 for wired)
    right_trigger: u16 = 0,
    
    /// Left analog stick / left trackpad X position (-32768 to 32767)
    left_x: i16 = 0,
    
    /// Left analog stick / left trackpad Y position (-32768 to 32767)
    left_y: i16 = 0,
    
    /// Right trackpad X position (-32768 to 32767)
    right_x: i16 = 0,
    
    /// Right trackpad Y position (-32768 to 32767)
    right_y: i16 = 0,
    
    /// IMU angular velocity pitch
    pitch: i16 = 0,
    
    /// IMU angular velocity yaw
    yaw: i16 = 0,
    
    /// IMU angular velocity roll
    roll: i16 = 0,
    
    /// Quaternion components (if IMU enabled)
    quat_w: i16 = 0,
    quat_x: i16 = 0,
    quat_y: i16 = 0,
    quat_z: i16 = 0,
    
    /// Timestamp when this state was received
    timestamp_ns: i128 = 0,
    
    /// Check if a button is pressed
    pub fn isPressed(self: ControllerState, mask: u24) bool {
        return (self.buttons & mask) != 0;
    }
    
    /// Check if left trackpad is touched
    pub fn leftTrackpadTouched(self: ControllerState) bool {
        return self.isPressed(ButtonMask.LEFT_TRACKPAD_TOUCH);
    }
    
    /// Check if right trackpad is touched  
    pub fn rightTrackpadTouched(self: ControllerState) bool {
        return self.isPressed(ButtonMask.RIGHT_TRACKPAD_TOUCH);
    }
    
    /// Check if joystick is being used (pressed or moved from center)
    pub fn joystickActive(self: ControllerState) bool {
        return self.isPressed(ButtonMask.JOYSTICK_CLICK) or 
               self.isPressed(ButtonMask.TRACKPAD_AND_JOYSTICK);
    }
    
    /// Get left trigger normalized (0.0 - 1.0)
    pub fn leftTriggerNormalized(self: ControllerState) f32 {
        return @as(f32, @floatFromInt(self.left_trigger)) / 255.0;
    }
    
    /// Get right trigger normalized (0.0 - 1.0)
    pub fn rightTriggerNormalized(self: ControllerState) f32 {
        return @as(f32, @floatFromInt(self.right_trigger)) / 255.0;
    }
    
    /// Get distance from center for left stick/trackpad
    pub fn leftDistance(self: ControllerState) f32 {
        const x: f32 = @floatFromInt(self.left_x);
        const y: f32 = @floatFromInt(self.left_y);
        return @sqrt(x * x + y * y);
    }
    
    /// Get distance from center for right trackpad
    pub fn rightDistance(self: ControllerState) f32 {
        const x: f32 = @floatFromInt(self.right_x);
        const y: f32 = @floatFromInt(self.right_y);
        return @sqrt(x * x + y * y);
    }
    
    /// Get angle in radians for left stick/trackpad (0 = right, pi/2 = up)
    pub fn leftAngle(self: ControllerState) f32 {
        return std.math.atan2(@as(f32, @floatFromInt(self.left_y)), @as(f32, @floatFromInt(self.left_x)));
    }
    
    /// Get angle in radians for right trackpad
    pub fn rightAngle(self: ControllerState) f32 {
        return std.math.atan2(@as(f32, @floatFromInt(self.right_y)), @as(f32, @floatFromInt(self.right_x)));
    }
};

/// Hotplug event types
pub const HotplugEvent = enum(u8) {
    disconnected = 0x01,
    connected = 0x02,
    paired = 0x03,
    _,
};

/// Steam Controller packet parser
pub const PacketParser = struct {
    /// Buffer for storing partial packets
    buffer: [64]u8 = [_]u8{0} ** 64,
    
    /// Whether we're connected via wire (16-bit triggers)
    is_wired: bool = true,
    
    /// Last known state for delta calculations
    last_state: ControllerState = .{},
    
    /// Initialize the parser
    pub fn init() PacketParser {
        return .{};
    }
    
    /// Parse a raw HID packet (64 bytes)
    /// Returns the packet type and parsed data
    pub fn parse(self: *PacketParser, data: []const u8) ParseResult {
        if (data.len < 4) {
            return .{ .err = ParseError.PacketTooShort };
        }
        
        const packet_type: PacketType = @enumFromInt(data[0]);
        
        switch (packet_type) {
            .state => return self.parseStatePacket(data),
            else => return .{ .other = packet_type },
        }
    }
    
    /// Parse a state packet (type 0x01)
    fn parseStatePacket(self: *PacketParser, data: []const u8) ParseResult {
        if (data.len < 64) {
            return .{ .err = ParseError.PacketTooShort };
        }
        
        const sub_type: StateSubType = @enumFromInt(data[2]);
        const payload_size = data[3];
        _ = payload_size;
        
        switch (sub_type) {
            .update => return self.parseUpdatePacket(data),
            .hotplug => return self.parseHotplugPacket(data),
            .sequence => return .{ .sequence = {} },
            _ => return .{ .err = ParseError.UnknownSubType },
        }
    }
    
    /// Parse state update packet (sub-type 0x01)
    fn parseUpdatePacket(self: *PacketParser, data: []const u8) ParseResult {
        var state = ControllerState{};
        
        // Sequence number (offset 4-7, little-endian)
        state.sequence = readU32(data[4..8]);
        
        // Button states (offset 8-10, 3 bytes, little-endian)
        state.buttons = @as(u24, data[8]) | 
                       (@as(u24, data[9]) << 8) | 
                       (@as(u24, data[10]) << 16);
        
        // Triggers (offset 11-12, 8-bit each for wireless)
        state.left_trigger = data[11];
        state.right_trigger = data[12];
        
        // Skip unknown bytes 13-15
        
        // Left analog / left trackpad position (offset 16-19)
        state.left_x = readI16(data[16..18]);
        state.left_y = readI16(data[18..20]);
        
        // Right trackpad position (offset 20-23)
        state.right_x = readI16(data[20..22]);
        state.right_y = readI16(data[22..24]);
        
        // Full trigger values for wired (offset 24-27)
        if (self.is_wired) {
            state.left_trigger = readU16(data[24..26]);
            state.right_trigger = readU16(data[26..28]);
        }
        
        // IMU data (offset 34-47)
        state.pitch = readI16(data[34..36]);
        state.yaw = readI16(data[36..38]);
        state.roll = readI16(data[38..40]);
        state.quat_w = readI16(data[40..42]);
        state.quat_x = readI16(data[42..44]);
        state.quat_y = readI16(data[44..46]);
        state.quat_z = readI16(data[46..48]);
        
        // Set timestamp
        if (std.time.Instant.now()) |instant| {
            state.timestamp_ns = @intCast(instant.timestamp.sec * std.time.ns_per_s + instant.timestamp.nsec);
        } else |_| {
            state.timestamp_ns = 0;
        }
        
        self.last_state = state;
        
        return .{ .state = state };
    }
    
    /// Parse hotplug packet (sub-type 0x03)
    fn parseHotplugPacket(_: *PacketParser, data: []const u8) ParseResult {
        if (data.len < 5) {
            return .{ .err = ParseError.PacketTooShort };
        }
        return .{ .hotplug = @enumFromInt(data[4]) };
    }
    
    /// Create a packet to disable lizard mode (mouse emulation)
    pub fn createDisableLizardModePacket() [64]u8 {
        var packet = [_]u8{0} ** 64;
        packet[0] = @intFromEnum(PacketType.disable_lizard_mode);
        packet[1] = 0x00; // Length
        return packet;
    }
    
    /// Create a packet to disable lizard buttons (keyboard emulation)
    pub fn createDisableLizardButtonsPacket() [64]u8 {
        var packet = [_]u8{0} ** 64;
        packet[0] = @intFromEnum(PacketType.enable_lizard_buttons);
        packet[1] = 0x00; // Length (0 = disable)
        return packet;
    }
    
    /// Create a packet to enable lizard mouse
    pub fn createEnableLizardMousePacket() [64]u8 {
        var packet = [_]u8{0} ** 64;
        packet[0] = @intFromEnum(PacketType.enable_lizard_mouse);
        packet[1] = 0x00; // Length
        return packet;
    }
    
    /// Create a configuration packet to enable input reporting
    /// This is required to receive input data from the controller
    pub fn createConfigurationPacket() [64]u8 {
        var packet = [_]u8{0} ** 64;
        packet[0] = @intFromEnum(PacketType.configuration);
        packet[1] = 0x15; // Length = 21 bytes
        // Configuration data - enables all input reporting
        packet[2] = 0x32; // Timeout LSB
        packet[3] = 0x00; // Timeout MSB
        packet[4] = 0x00; // Unknown
        packet[5] = 0x18; // Gyro mode
        packet[6] = 0x00; // Unknown
        packet[7] = 0x00; // Unknown
        packet[8] = 0x00; // Unknown
        packet[9] = 0x31; // Unknown
        packet[10] = 0x02; // Unknown
        packet[11] = 0x00; // Unknown
        packet[12] = 0x08; // Unknown
        packet[13] = 0x07; // Unknown
        packet[14] = 0x00; // Unknown
        packet[15] = 0x07; // Unknown
        packet[16] = 0x07; // Unknown
        packet[17] = 0x00; // Unknown
        packet[18] = 0x30; // Unknown
        packet[19] = 0x00; // Unknown
        packet[20] = 0x00; // Unknown
        packet[21] = 0x00; // Unknown
        packet[22] = 0x00; // Unknown
        return packet;
    }
    
    /// Get all initialization packets that should be sent to the controller
    pub fn getInitPackets() [3][64]u8 {
        return .{
            createDisableLizardModePacket(),
            createDisableLizardButtonsPacket(),
            createConfigurationPacket(),
        };
    }
    
    /// Create a haptic feedback packet
    pub fn createHapticFeedbackPacket(left: bool, intensity: u8, duration: u16) [64]u8 {
        var packet = [_]u8{0} ** 64;
        packet[0] = @intFromEnum(PacketType.haptic_feedback);
        packet[1] = 7; // Size
        packet[2] = if (left) 1 else 0; // Side (0 = right, 1 = left)
        packet[3] = intensity;
        writeU16(packet[4..6], duration);
        packet[6] = 0; // Unknown
        packet[7] = 0; // Unknown
        packet[8] = 0; // Unknown
        return packet;
    }
};

/// Parse result variants
pub const ParseResult = union(enum) {
    state: ControllerState,
    hotplug: HotplugEvent,
    sequence: void,
    other: PacketType,
    err: ParseError,
};

/// Parse errors
pub const ParseError = enum {
    PacketTooShort,
    UnknownSubType,
    InvalidData,
};

// Helper functions for reading little-endian values
fn readU16(data: []const u8) u16 {
    return @as(u16, data[0]) | (@as(u16, data[1]) << 8);
}

fn readI16(data: []const u8) i16 {
    return @bitCast(readU16(data));
}

fn readU32(data: []const u8) u32 {
    return @as(u32, data[0]) | 
           (@as(u32, data[1]) << 8) | 
           (@as(u32, data[2]) << 16) | 
           (@as(u32, data[3]) << 24);
}

fn writeU16(data: []u8, value: u16) void {
    data[0] = @truncate(value);
    data[1] = @truncate(value >> 8);
}

/// State change detection for efficient event processing
pub const StateChanges = struct {
    /// Buttons that were just pressed
    pressed: u24 = 0,
    
    /// Buttons that were just released
    released: u24 = 0,
    
    /// Left trigger changed
    left_trigger_changed: bool = false,
    
    /// Right trigger changed
    right_trigger_changed: bool = false,
    
    /// Left position changed (trackpad or joystick)
    left_position_changed: bool = false,
    
    /// Right trackpad position changed
    right_position_changed: bool = false,
    
    /// Detect changes between two states
    pub fn detect(old: ControllerState, new: ControllerState) StateChanges {
        return .{
            .pressed = new.buttons & ~old.buttons,
            .released = old.buttons & ~new.buttons,
            .left_trigger_changed = old.left_trigger != new.left_trigger,
            .right_trigger_changed = old.right_trigger != new.right_trigger,
            .left_position_changed = old.left_x != new.left_x or old.left_y != new.left_y,
            .right_position_changed = old.right_x != new.right_x or old.right_y != new.right_y,
        };
    }
    
    /// Check if any changes occurred
    pub fn hasChanges(self: StateChanges) bool {
        return self.pressed != 0 or 
               self.released != 0 or 
               self.left_trigger_changed or 
               self.right_trigger_changed or 
               self.left_position_changed or 
               self.right_position_changed;
    }
};

test "parse state packet" {
    var parser = PacketParser.init();
    parser.is_wired = false; // Test wireless format (8-bit triggers at offset 11-12)
    
    // Create a mock state packet
    var packet = [_]u8{0} ** 64;
    packet[0] = 0x01; // Type: state
    packet[1] = 0x00;
    packet[2] = 0x01; // Sub-type: update
    packet[3] = 60;   // Size
    
    // Sequence number
    packet[4] = 0x01;
    packet[5] = 0x00;
    packet[6] = 0x00;
    packet[7] = 0x00;
    
    // Buttons (A button pressed)
    packet[8] = 0x00;
    packet[9] = 0x00;
    packet[10] = 0x80; // A button
    
    // Triggers
    packet[11] = 128; // Left trigger half
    packet[12] = 0;   // Right trigger none
    
    const result = parser.parse(&packet);
    switch (result) {
        .state => |state| {
            try std.testing.expect(state.sequence == 1);
            try std.testing.expect(state.isPressed(ButtonMask.A));
            try std.testing.expect(state.left_trigger == 128);
        },
        else => try std.testing.expect(false),
    }
}
