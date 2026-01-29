const std = @import("std");
const math = std.math;

/// Direction sectors for stick/trackpad mapping
pub const Direction = enum {
    none,
    up,
    down,
    left,
    right,
    up_left,
    up_right,
    down_left,
    down_right,
    
    /// Check if direction includes up
    pub fn hasUp(self: Direction) bool {
        return switch (self) {
            .up, .up_left, .up_right => true,
            else => false,
        };
    }
    
    /// Check if direction includes down
    pub fn hasDown(self: Direction) bool {
        return switch (self) {
            .down, .down_left, .down_right => true,
            else => false,
        };
    }
    
    /// Check if direction includes left
    pub fn hasLeft(self: Direction) bool {
        return switch (self) {
            .left, .up_left, .down_left => true,
            else => false,
        };
    }
    
    /// Check if direction includes right
    pub fn hasRight(self: Direction) bool {
        return switch (self) {
            .right, .up_right, .down_right => true,
            else => false,
        };
    }
};

/// Pre-computed sector boundaries for fast angle-to-direction mapping
pub const SectorMapper = struct {
    /// Dead zone radius squared (pre-computed for fast distance check)
    dead_zone_sq: i64,
    
    /// Dead zone radius
    dead_zone: i32,
    
    /// Diagonal threshold (0-1, where 0.5 = 45 degree sectors)
    diagonal_threshold: f32,
    
    /// Whether diagonals are enabled
    diagonals_enabled: bool,
    
    /// Pre-computed angle boundaries in radians
    /// Sectors: Right (0), Up-Right, Up, Up-Left, Left, Down-Left, Down, Down-Right
    sector_boundaries: [8]f32,
    
    /// Initialize sector mapper with configuration
    pub fn init(dead_zone: i32, diagonal_threshold: f32, diagonals_enabled: bool) SectorMapper {
        var mapper = SectorMapper{
            .dead_zone = dead_zone,
            .dead_zone_sq = @as(i64, dead_zone) * @as(i64, dead_zone),
            .diagonal_threshold = diagonal_threshold,
            .diagonals_enabled = diagonals_enabled,
            .sector_boundaries = undefined,
        };
        
        mapper.computeBoundaries();
        return mapper;
    }
    
    /// Pre-compute sector angle boundaries
    fn computeBoundaries(self: *SectorMapper) void {
        const pi = math.pi;
        
        if (self.diagonals_enabled) {
            // 8 sectors with adjustable diagonal width
            const diagonal_width = (1.0 - self.diagonal_threshold) * (pi / 4.0);
            const cardinal_width = (pi / 4.0) - diagonal_width;
            
            // Starting from right (0 radians), going counter-clockwise
            self.sector_boundaries[0] = cardinal_width / 2.0;                    // Right -> Up-Right
            self.sector_boundaries[1] = self.sector_boundaries[0] + diagonal_width; // Up-Right -> Up
            self.sector_boundaries[2] = pi / 2.0 - cardinal_width / 2.0;           // Up start
            self.sector_boundaries[3] = pi / 2.0 + cardinal_width / 2.0;           // Up -> Up-Left
            self.sector_boundaries[4] = pi - cardinal_width / 2.0;                  // Up-Left -> Left
            self.sector_boundaries[5] = pi + cardinal_width / 2.0;                  // Left -> Down-Left (wrapped)
            self.sector_boundaries[6] = 3.0 * pi / 2.0 - cardinal_width / 2.0;     // Down-Left -> Down
            self.sector_boundaries[7] = 3.0 * pi / 2.0 + cardinal_width / 2.0;     // Down -> Down-Right
        } else {
            // 4 sectors (no diagonals) - 90 degrees each
            const quarter = pi / 4.0;
            self.sector_boundaries[0] = quarter;
            self.sector_boundaries[1] = quarter;
            self.sector_boundaries[2] = 3.0 * quarter;
            self.sector_boundaries[3] = 3.0 * quarter;
            self.sector_boundaries[4] = 5.0 * quarter;
            self.sector_boundaries[5] = 5.0 * quarter;
            self.sector_boundaries[6] = 7.0 * quarter;
            self.sector_boundaries[7] = 7.0 * quarter;
        }
    }
    
    /// Map x,y position to direction
    pub fn getDirection(self: *const SectorMapper, x: i16, y: i16) Direction {
        // Fast dead zone check using squared distance
        const x_i64: i64 = x;
        const y_i64: i64 = y;
        const dist_sq = x_i64 * x_i64 + y_i64 * y_i64;
        
        if (dist_sq < self.dead_zone_sq) {
            return .none;
        }
        
        // Calculate angle (0 = right, pi/2 = up, pi = left, -pi/2 = down)
        const angle = math.atan2(@as(f32, @floatFromInt(y)), @as(f32, @floatFromInt(x)));
        
        // Normalize to 0-2pi range
        const normalized_angle = if (angle < 0) angle + 2.0 * math.pi else angle;
        
        if (!self.diagonals_enabled) {
            // Simple 4-sector mapping
            return self.mapToCardinal(normalized_angle);
        } else {
            // 8-sector mapping with diagonals
            return self.mapToEightWay(normalized_angle);
        }
    }
    
    /// Map angle to cardinal direction only
    fn mapToCardinal(self: *const SectorMapper, angle: f32) Direction {
        _ = self;
        const pi = math.pi;
        const quarter = pi / 4.0;
        
        if (angle < quarter or angle >= 7.0 * quarter) {
            return .right;
        } else if (angle < 3.0 * quarter) {
            return .up;
        } else if (angle < 5.0 * quarter) {
            return .left;
        } else {
            return .down;
        }
    }
    
    /// Map angle to 8-way direction
    fn mapToEightWay(self: *const SectorMapper, angle: f32) Direction {
        const pi = math.pi;
        
        // Check each sector
        if (angle < self.sector_boundaries[0] or angle >= 2.0 * pi - self.sector_boundaries[0]) {
            return .right;
        } else if (angle < self.sector_boundaries[2]) {
            return .up_right;
        } else if (angle < self.sector_boundaries[3]) {
            return .up;
        } else if (angle < self.sector_boundaries[4]) {
            return .up_left;
        } else if (angle < pi + self.sector_boundaries[0]) {
            return .left;
        } else if (angle < self.sector_boundaries[6]) {
            return .down_left;
        } else if (angle < self.sector_boundaries[7]) {
            return .down;
        } else {
            return .down_right;
        }
    }
    
    /// Get distance from center (0.0 - 1.0 normalized)
    pub fn getNormalizedDistance(self: *const SectorMapper, x: i16, y: i16) f32 {
        const max_distance: f32 = 32767.0;
        const x_f: f32 = @floatFromInt(x);
        const y_f: f32 = @floatFromInt(y);
        const distance = @sqrt(x_f * x_f + y_f * y_f);
        
        // Apply dead zone
        const effective_distance = @max(0.0, distance - @as(f32, @floatFromInt(self.dead_zone)));
        const effective_max = max_distance - @as(f32, @floatFromInt(self.dead_zone));
        
        return @min(1.0, effective_distance / effective_max);
    }
};

/// State tracker for sector-based WASD mapping
pub const WasdState = struct {
    w_pressed: bool = false,
    a_pressed: bool = false,
    s_pressed: bool = false,
    d_pressed: bool = false,
    shift_pressed: bool = false,
    
    /// Update state based on direction and return key changes
    pub fn update(self: *WasdState, direction: Direction, shift_active: bool) KeyChanges {
        var changes = KeyChanges{};
        
        // W key (up)
        const w_should_be = direction.hasUp();
        if (w_should_be != self.w_pressed) {
            if (w_should_be) {
                changes.w_press = true;
            } else {
                changes.w_release = true;
            }
            self.w_pressed = w_should_be;
        }
        
        // S key (down)
        const s_should_be = direction.hasDown();
        if (s_should_be != self.s_pressed) {
            if (s_should_be) {
                changes.s_press = true;
            } else {
                changes.s_release = true;
            }
            self.s_pressed = s_should_be;
        }
        
        // A key (left)
        const a_should_be = direction.hasLeft();
        if (a_should_be != self.a_pressed) {
            if (a_should_be) {
                changes.a_press = true;
            } else {
                changes.a_release = true;
            }
            self.a_pressed = a_should_be;
        }
        
        // D key (right)
        const d_should_be = direction.hasRight();
        if (d_should_be != self.d_pressed) {
            if (d_should_be) {
                changes.d_press = true;
            } else {
                changes.d_release = true;
            }
            self.d_pressed = d_should_be;
        }
        
        // Shift key (running)
        if (shift_active != self.shift_pressed) {
            if (shift_active) {
                changes.shift_press = true;
            } else {
                changes.shift_release = true;
            }
            self.shift_pressed = shift_active;
        }
        
        return changes;
    }
    
    /// Release all keys
    pub fn releaseAll(self: *WasdState) KeyChanges {
        var changes = KeyChanges{};
        
        if (self.w_pressed) {
            changes.w_release = true;
            self.w_pressed = false;
        }
        if (self.a_pressed) {
            changes.a_release = true;
            self.a_pressed = false;
        }
        if (self.s_pressed) {
            changes.s_release = true;
            self.s_pressed = false;
        }
        if (self.d_pressed) {
            changes.d_release = true;
            self.d_pressed = false;
        }
        if (self.shift_pressed) {
            changes.shift_release = true;
            self.shift_pressed = false;
        }
        
        return changes;
    }
};

/// Key change events for WASD
pub const KeyChanges = struct {
    w_press: bool = false,
    w_release: bool = false,
    a_press: bool = false,
    a_release: bool = false,
    s_press: bool = false,
    s_release: bool = false,
    d_press: bool = false,
    d_release: bool = false,
    shift_press: bool = false,
    shift_release: bool = false,
    
    pub fn hasChanges(self: KeyChanges) bool {
        return self.w_press or self.w_release or
               self.a_press or self.a_release or
               self.s_press or self.s_release or
               self.d_press or self.d_release or
               self.shift_press or self.shift_release;
    }
};

/// State tracker for 4-directional stick mapping
pub const StickDirectionState = struct {
    up_pressed: bool = false,
    down_pressed: bool = false,
    left_pressed: bool = false,
    right_pressed: bool = false,
    
    /// Update state based on direction and return key changes
    pub fn update(self: *StickDirectionState, direction: Direction) StickKeyChanges {
        var changes = StickKeyChanges{};
        
        const up_should_be = direction.hasUp();
        if (up_should_be != self.up_pressed) {
            if (up_should_be) changes.up_press = true else changes.up_release = true;
            self.up_pressed = up_should_be;
        }
        
        const down_should_be = direction.hasDown();
        if (down_should_be != self.down_pressed) {
            if (down_should_be) changes.down_press = true else changes.down_release = true;
            self.down_pressed = down_should_be;
        }
        
        const left_should_be = direction.hasLeft();
        if (left_should_be != self.left_pressed) {
            if (left_should_be) changes.left_press = true else changes.left_release = true;
            self.left_pressed = left_should_be;
        }
        
        const right_should_be = direction.hasRight();
        if (right_should_be != self.right_pressed) {
            if (right_should_be) changes.right_press = true else changes.right_release = true;
            self.right_pressed = right_should_be;
        }
        
        return changes;
    }
    
    /// Release all keys
    pub fn releaseAll(self: *StickDirectionState) StickKeyChanges {
        var changes = StickKeyChanges{};
        
        if (self.up_pressed) {
            changes.up_release = true;
            self.up_pressed = false;
        }
        if (self.down_pressed) {
            changes.down_release = true;
            self.down_pressed = false;
        }
        if (self.left_pressed) {
            changes.left_release = true;
            self.left_pressed = false;
        }
        if (self.right_pressed) {
            changes.right_release = true;
            self.right_pressed = false;
        }
        
        return changes;
    }
};

/// Key change events for stick directions
pub const StickKeyChanges = struct {
    up_press: bool = false,
    up_release: bool = false,
    down_press: bool = false,
    down_release: bool = false,
    left_press: bool = false,
    left_release: bool = false,
    right_press: bool = false,
    right_release: bool = false,
    
    pub fn hasChanges(self: StickKeyChanges) bool {
        return self.up_press or self.up_release or
               self.down_press or self.down_release or
               self.left_press or self.left_release or
               self.right_press or self.right_release;
    }
};

test "sector mapper cardinal directions" {
    var mapper = SectorMapper.init(1000, 0.7, false);
    
    // Right (positive X)
    try std.testing.expect(mapper.getDirection(20000, 0) == .right);
    
    // Up (positive Y)
    try std.testing.expect(mapper.getDirection(0, 20000) == .up);
    
    // Left (negative X)
    try std.testing.expect(mapper.getDirection(-20000, 0) == .left);
    
    // Down (negative Y)
    try std.testing.expect(mapper.getDirection(0, -20000) == .down);
    
    // Dead zone
    try std.testing.expect(mapper.getDirection(500, 500) == .none);
}

test "sector mapper 8-way directions" {
    var mapper = SectorMapper.init(1000, 0.7, true);
    
    // Cardinal directions
    try std.testing.expect(mapper.getDirection(20000, 0) == .right);
    try std.testing.expect(mapper.getDirection(0, 20000) == .up);
    
    // Diagonals (45 degree angles)
    try std.testing.expect(mapper.getDirection(15000, 15000) == .up_right);
    try std.testing.expect(mapper.getDirection(-15000, 15000) == .up_left);
    try std.testing.expect(mapper.getDirection(-15000, -15000) == .down_left);
    try std.testing.expect(mapper.getDirection(15000, -15000) == .down_right);
}

test "wasd state tracking" {
    var state = WasdState{};
    
    // Press forward
    var changes = state.update(.up, false);
    try std.testing.expect(changes.w_press);
    try std.testing.expect(!changes.w_release);
    
    // Keep holding forward
    changes = state.update(.up, false);
    try std.testing.expect(!changes.hasChanges());
    
    // Release
    changes = state.update(.none, false);
    try std.testing.expect(changes.w_release);
}
