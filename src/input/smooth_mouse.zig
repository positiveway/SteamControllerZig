const std = @import("std");
const Thread = std.Thread;
const Mutex = Thread.Mutex;
const Atomic = std.atomic;
const posix = std.posix;
const c = std.c;
const linux = @import("../platform/linux.zig");

/// Helper to get current time in nanoseconds
fn getCurrentTimeNs() i128 {
    if (std.time.Instant.now()) |instant| {
        return @as(i128, instant.timestamp.sec) * std.time.ns_per_s + instant.timestamp.nsec;
    } else |_| {
        return 0;
    }
}

/// Helper to sleep for given nanoseconds
fn sleepNs(ns: u64) void {
    const sleep_time = posix.timespec{ 
        .sec = @intCast(ns / std.time.ns_per_s), 
        .nsec = @intCast(ns % std.time.ns_per_s) 
    };
    _ = c.nanosleep(&sleep_time, null);
}

/// Thread-safe position data for smooth mouse movement
const PositionData = struct {
    /// Target X position (raw trackpad value)
    target_x: i16 = 0,
    
    /// Target Y position (raw trackpad value)
    target_y: i16 = 0,
    
    /// Previous X position for delta calculation
    prev_x: i16 = 0,
    
    /// Previous Y position for delta calculation
    prev_y: i16 = 0,
    
    /// Whether finger is currently touching
    is_touching: bool = false,
    
    /// Timestamp of last update
    timestamp_ns: i128 = 0,
    
    /// Accumulated fractional movement (sub-pixel)
    accum_x: f32 = 0,
    accum_y: f32 = 0,
};

/// Smooth mouse movement handler with interpolation
/// Uses a dedicated thread to emit smooth mouse movements between trackpad samples
pub const SmoothMouse = struct {
    /// Thread handle
    thread: ?Thread = null,
    
    /// Shared position data (protected by mutex)
    position: PositionData = .{},
    
    /// Mutex for position data access
    mutex: Mutex = .{},
    
    /// Flag to signal thread shutdown
    should_stop: Atomic.Value(bool) = Atomic.Value(bool).init(false),
    
    /// Virtual input device (set by main thread)
    device: ?*linux.VirtualInputDevice = null,
    
    /// Sensitivity multiplier
    sensitivity: f32 = 1.0,
    
    /// Dead zone radius
    dead_zone: i32 = 50,
    
    /// Polling interval in nanoseconds
    poll_interval_ns: u64 = 1_000_000, // 1ms = 1000Hz
    
    /// Number of samples for smoothing
    smoothing_samples: u32 = 4,
    
    /// Enable interpolation between samples
    interpolation_enabled: bool = true,
    
    /// Sample history for smoothing
    sample_history_x: [16]f32 = [_]f32{0} ** 16,
    sample_history_y: [16]f32 = [_]f32{0} ** 16,
    sample_index: usize = 0,
    
    /// Edge spin configuration
    edge_spin_enabled: bool = true,
    edge_spin_threshold: i32 = 30000,
    edge_spin_speed: f32 = 2.0,
    
    /// Initialize smooth mouse handler
    pub fn init() SmoothMouse {
        return .{};
    }
    
    /// Configure the handler
    pub fn configure(
        self: *SmoothMouse,
        sensitivity: f32,
        dead_zone: i32,
        poll_rate_hz: u32,
        smoothing_samples: u32,
        interpolation_enabled: bool,
        edge_spin_enabled: bool,
        edge_spin_threshold: i32,
        edge_spin_speed: f32,
    ) void {
        self.sensitivity = sensitivity;
        self.dead_zone = dead_zone;
        self.poll_interval_ns = if (poll_rate_hz > 0) 1_000_000_000 / poll_rate_hz else 1_000_000;
        self.smoothing_samples = @min(smoothing_samples, 16);
        self.interpolation_enabled = interpolation_enabled;
        self.edge_spin_enabled = edge_spin_enabled;
        self.edge_spin_threshold = edge_spin_threshold;
        self.edge_spin_speed = edge_spin_speed;
    }
    
    /// Start the smooth mouse thread
    pub fn start(self: *SmoothMouse, device: *linux.VirtualInputDevice) !void {
        self.device = device;
        self.should_stop.store(false, .seq_cst);
        self.thread = try Thread.spawn(.{}, smoothMouseThread, .{self});
    }
    
    /// Stop the smooth mouse thread
    pub fn stop(self: *SmoothMouse) void {
        self.should_stop.store(true, .seq_cst);
        if (self.thread) |thread| {
            thread.join();
            self.thread = null;
        }
    }
    
    /// Update trackpad position (called from main thread)
    pub fn updatePosition(self: *SmoothMouse, x: i16, y: i16, is_touching: bool) void {
        self.mutex.lock();
        defer self.mutex.unlock();
        
        if (!is_touching and self.position.is_touching) {
            // Finger lifted - reset state
            self.position.accum_x = 0;
            self.position.accum_y = 0;
            // Reset smoothing history
            for (&self.sample_history_x) |*s| s.* = 0;
            for (&self.sample_history_y) |*s| s.* = 0;
        } else if (is_touching and !self.position.is_touching) {
            // Finger just placed - set initial position
            self.position.prev_x = x;
            self.position.prev_y = y;
        }
        
        self.position.target_x = x;
        self.position.target_y = y;
        self.position.is_touching = is_touching;
        self.position.timestamp_ns = getCurrentTimeNs();
    }
    
    /// Thread function for smooth mouse movement
    fn smoothMouseThread(self: *SmoothMouse) void {
        var last_instant = std.time.Instant.now() catch return;
        
        while (!self.should_stop.load(.seq_cst)) {
            const current_instant = std.time.Instant.now() catch continue;
            const delta_ns: i128 = @intCast(current_instant.since(last_instant));
            last_instant = current_instant;
            
            // Get current position data
            var pos: PositionData = undefined;
            {
                self.mutex.lock();
                defer self.mutex.unlock();
                pos = self.position;
            }
            
            if (pos.is_touching) {
                // Calculate movement delta
                const dx_raw = @as(i32, pos.target_x) - @as(i32, pos.prev_x);
                const dy_raw = @as(i32, pos.target_y) - @as(i32, pos.prev_y);
                
                // Apply dead zone to delta
                var dx_f: f32 = @floatFromInt(dx_raw);
                var dy_f: f32 = @floatFromInt(dy_raw);
                
                // Apply edge spin if enabled and near edge
                if (self.edge_spin_enabled) {
                    const distance = @sqrt(@as(f32, @floatFromInt(@as(i32, pos.target_x) * @as(i32, pos.target_x) + @as(i32, pos.target_y) * @as(i32, pos.target_y))));
                    if (distance > @as(f32, @floatFromInt(self.edge_spin_threshold))) {
                        // Calculate spin velocity based on angle
                        const angle = std.math.atan2(@as(f32, @floatFromInt(pos.target_y)), @as(f32, @floatFromInt(pos.target_x)));
                        const spin_factor = (distance - @as(f32, @floatFromInt(self.edge_spin_threshold))) / 
                                           (32767.0 - @as(f32, @floatFromInt(self.edge_spin_threshold)));
                        
                        // Add rotational velocity perpendicular to radius
                        const spin_magnitude = spin_factor * self.edge_spin_speed * 5.0;
                        dx_f += -@sin(angle) * spin_magnitude;
                        dy_f += @cos(angle) * spin_magnitude;
                    }
                }
                
                // Add to smoothing history
                if (self.interpolation_enabled and self.smoothing_samples > 1) {
                    self.sample_history_x[self.sample_index] = dx_f;
                    self.sample_history_y[self.sample_index] = dy_f;
                    self.sample_index = (self.sample_index + 1) % self.smoothing_samples;
                    
                    // Calculate smoothed average
                    var sum_x: f32 = 0;
                    var sum_y: f32 = 0;
                    var count: usize = 0;
                    while (count < self.smoothing_samples) : (count += 1) {
                        sum_x += self.sample_history_x[count];
                        sum_y += self.sample_history_y[count];
                    }
                    dx_f = sum_x / @as(f32, @floatFromInt(self.smoothing_samples));
                    dy_f = sum_y / @as(f32, @floatFromInt(self.smoothing_samples));
                }
                
                // Apply sensitivity and scale to screen movement
                // Trackpad is 65535 units for 40mm, scale appropriately
                const scale = self.sensitivity * 0.008; // Tunable scale factor
                var move_x = dx_f * scale;
                var move_y = -dy_f * scale; // Invert Y for screen coordinates
                
                // Add accumulated fractional movement
                move_x += pos.accum_x;
                move_y += pos.accum_y;
                
                // Calculate integer movement
                const int_x: i32 = @intFromFloat(move_x);
                const int_y: i32 = @intFromFloat(move_y);
                
                // Store fractional remainder
                {
                    self.mutex.lock();
                    defer self.mutex.unlock();
                    self.position.accum_x = move_x - @as(f32, @floatFromInt(int_x));
                    self.position.accum_y = move_y - @as(f32, @floatFromInt(int_y));
                    self.position.prev_x = pos.target_x;
                    self.position.prev_y = pos.target_y;
                }
                
                // Emit mouse movement if non-zero
                if (int_x != 0 or int_y != 0) {
                    if (self.device) |device| {
                        device.mouseMove(int_x, int_y) catch |err| {
                            // Log error but don't crash the thread
                            if (err != error.WouldBlock) {
                                std.log.debug("Mouse move error: {}", .{err});
                            }
                        };
                    }
                }
            }
            
            // Sleep until next poll
            _ = delta_ns; // Used for timing calculations if needed
            sleepNs(self.poll_interval_ns);
        }
    }
    
    /// Cleanup
    pub fn deinit(self: *SmoothMouse) void {
        self.stop();
    }
};

/// Smooth scroll handler for non-gaming mode
pub const SmoothScroll = struct {
    /// Thread handle
    thread: ?Thread = null,
    
    /// Position data
    position: PositionData = .{},
    
    /// Mutex
    mutex: Mutex = .{},
    
    /// Stop flag
    should_stop: Atomic.Value(bool) = Atomic.Value(bool).init(false),
    
    /// Virtual input device
    device: ?*linux.VirtualInputDevice = null,
    
    /// Sensitivity
    sensitivity: f32 = 1.5,
    
    /// Dead zone
    dead_zone: i32 = 1000,
    
    /// Invert scroll direction
    invert: bool = false,
    
    /// Accumulated scroll amount
    scroll_accum: f32 = 0,
    
    /// Initialize
    pub fn init() SmoothScroll {
        return .{};
    }
    
    /// Configure
    pub fn configure(self: *SmoothScroll, sensitivity: f32, dead_zone: i32, invert: bool) void {
        self.sensitivity = sensitivity;
        self.dead_zone = dead_zone;
        self.invert = invert;
    }
    
    /// Start scroll thread
    pub fn start(self: *SmoothScroll, device: *linux.VirtualInputDevice) !void {
        self.device = device;
        self.should_stop.store(false, .seq_cst);
        self.thread = try Thread.spawn(.{}, smoothScrollThread, .{self});
    }
    
    /// Stop scroll thread
    pub fn stop(self: *SmoothScroll) void {
        self.should_stop.store(true, .seq_cst);
        if (self.thread) |thread| {
            thread.join();
            self.thread = null;
        }
    }
    
    /// Update trackpad position
    pub fn updatePosition(self: *SmoothScroll, x: i16, y: i16, is_touching: bool) void {
        _ = x; // Only vertical scrolling
        
        self.mutex.lock();
        defer self.mutex.unlock();
        
        if (!is_touching and self.position.is_touching) {
            // Finger lifted
            self.scroll_accum = 0;
        } else if (is_touching and !self.position.is_touching) {
            // Finger placed
            self.position.prev_y = y;
        }
        
        self.position.target_y = y;
        self.position.is_touching = is_touching;
        self.position.timestamp_ns = getCurrentTimeNs();
    }
    
    /// Thread function
    fn smoothScrollThread(self: *SmoothScroll) void {
        while (!self.should_stop.load(.seq_cst)) {
            var pos: PositionData = undefined;
            {
                self.mutex.lock();
                defer self.mutex.unlock();
                pos = self.position;
            }
            
            if (pos.is_touching) {
                const dy_raw = @as(i32, pos.target_y) - @as(i32, pos.prev_y);
                
                // Apply dead zone
                const dy_f: f32 = @floatFromInt(dy_raw);
                
                // Apply sensitivity and scale
                const scale = self.sensitivity * 0.001;
                var scroll_amount = dy_f * scale;
                
                if (self.invert) {
                    scroll_amount = -scroll_amount;
                }
                
                // Accumulate
                self.scroll_accum += scroll_amount;
                
                // Emit scroll events when accumulated enough
                const scroll_threshold: f32 = 1.0;
                var scroll_iterations: u32 = 0;
                const max_scroll_iterations: u32 = 10; // Prevent infinite loops
                
                while (@abs(self.scroll_accum) >= scroll_threshold and scroll_iterations < max_scroll_iterations) {
                    const direction: i32 = if (self.scroll_accum > 0) 1 else -1;
                    
                    if (self.device) |device| {
                        device.scroll(direction) catch |err| {
                            if (err != error.WouldBlock) {
                                std.log.debug("Scroll error: {}", .{err});
                            }
                            break;
                        };
                    }
                    
                    self.scroll_accum -= @as(f32, @floatFromInt(direction)) * scroll_threshold;
                    scroll_iterations += 1;
                }
                
                // Update previous position
                {
                    self.mutex.lock();
                    defer self.mutex.unlock();
                    self.position.prev_y = pos.target_y;
                }
            }
            
            sleepNs(1_000_000); // 1ms
        }
    }
    
    /// Cleanup
    pub fn deinit(self: *SmoothScroll) void {
        self.stop();
    }
};

/// High-precision mouse movement calculator (for direct use without threading)
pub const MouseMovementCalculator = struct {
    /// Result type for calculate function
    pub const MovementResult = struct { dx: i32, dy: i32 };
    
    /// Previous X position
    prev_x: i16 = 0,
    
    /// Previous Y position
    prev_y: i16 = 0,
    
    /// Accumulated fractional X movement
    accum_x: f32 = 0,
    
    /// Accumulated fractional Y movement
    accum_y: f32 = 0,
    
    /// Was touching on previous update
    was_touching: bool = false,
    
    /// Sensitivity multiplier
    sensitivity: f32 = 1.0,
    
    /// Dead zone radius
    dead_zone: i32 = 50,
    
    /// Initialize
    pub fn init(sensitivity: f32, dead_zone: i32) MouseMovementCalculator {
        return .{
            .sensitivity = sensitivity,
            .dead_zone = dead_zone,
        };
    }
    
    /// Calculate mouse movement from trackpad position
    /// Returns (dx, dy) in pixels
    pub fn calculate(self: *MouseMovementCalculator, x: i16, y: i16, is_touching: bool) MovementResult {
        var result = MovementResult{ .dx = 0, .dy = 0 };
        
        if (!is_touching) {
            if (self.was_touching) {
                // Finger lifted - reset
                self.accum_x = 0;
                self.accum_y = 0;
            }
            self.was_touching = false;
            return result;
        }
        
        if (!self.was_touching) {
            // Finger just placed - set initial position, no movement
            self.prev_x = x;
            self.prev_y = y;
            self.was_touching = true;
            return result;
        }
        
        // Calculate delta
        const dx_raw = @as(i32, x) - @as(i32, self.prev_x);
        const dy_raw = @as(i32, y) - @as(i32, self.prev_y);
        
        // Check dead zone
        const dist_sq = dx_raw * dx_raw + dy_raw * dy_raw;
        if (dist_sq < self.dead_zone * self.dead_zone) {
            return result;
        }
        
        // Convert to float and apply scaling
        const dx_f: f32 = @floatFromInt(dx_raw);
        const dy_f: f32 = @floatFromInt(dy_raw);
        
        // Scale factor: trackpad units to pixels
        const scale = self.sensitivity * 0.008;
        const move_x = dx_f * scale + self.accum_x;
        const move_y = -dy_f * scale + self.accum_y; // Invert Y
        
        // Extract integer part
        result.dx = @intFromFloat(move_x);
        result.dy = @intFromFloat(move_y);
        
        // Store fractional remainder
        self.accum_x = move_x - @as(f32, @floatFromInt(result.dx));
        self.accum_y = move_y - @as(f32, @floatFromInt(result.dy));
        
        // Update previous position
        self.prev_x = x;
        self.prev_y = y;
        
        return result;
    }
};

test "mouse movement calculator" {
    var calc = MouseMovementCalculator.init(1.0, 0);
    
    // First touch - no movement
    var result = calc.calculate(0, 0, true);
    try std.testing.expect(result.dx == 0);
    try std.testing.expect(result.dy == 0);
    
    // Movement
    result = calc.calculate(1000, 0, true);
    try std.testing.expect(result.dx > 0);
    try std.testing.expect(result.dy == 0);
    
    // Release
    result = calc.calculate(0, 0, false);
    try std.testing.expect(result.dx == 0);
    try std.testing.expect(result.dy == 0);
}
