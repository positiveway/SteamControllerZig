const std = @import("std");
const config_mod = @import("../config.zig");
const linux = @import("../platform/linux.zig");
const steam = @import("../protocol/steam_controller.zig");
const sector = @import("sector.zig");
const smooth_mouse = @import("../input/smooth_mouse.zig");

const Config = config_mod.Config;
const ControllerState = steam.ControllerState;
const ButtonMask = steam.ButtonMask;
const StateChanges = steam.StateChanges;

/// Trigger state for press/release detection
const TriggerState = struct {
    was_pressed: bool = false,
    
    const TriggerUpdateResult = struct { pressed: bool, released: bool };
    
    fn update(self: *TriggerState, value: u16, threshold: u8) TriggerUpdateResult {
        const is_pressed = value >= threshold;
        var pressed = false;
        var released = false;
        
        if (is_pressed and !self.was_pressed) {
            pressed = true;
        } else if (!is_pressed and self.was_pressed) {
            released = true;
        }
        
        self.was_pressed = is_pressed;
        return .{ .pressed = pressed, .released = released };
    }
};

/// Button state for press/release tracking
const ButtonState = struct {
    was_pressed: bool = false,
    
    const UpdateResult = struct { pressed: bool, released: bool };
    
    fn update(self: *ButtonState, is_pressed: bool) UpdateResult {
        var pressed = false;
        var released = false;
        
        if (is_pressed and !self.was_pressed) {
            pressed = true;
        } else if (!is_pressed and self.was_pressed) {
            released = true;
        }
        
        self.was_pressed = is_pressed;
        return .{ .pressed = pressed, .released = released };
    }
};

/// Input mapper that converts controller state to keyboard/mouse events
pub const InputMapper = struct {
    /// Configuration
    config: Config,
    
    /// Virtual input device for emitting events
    device: ?*linux.VirtualInputDevice = null,
    
    /// Smooth mouse handler
    mouse_handler: smooth_mouse.SmoothMouse,
    
    /// Smooth scroll handler
    scroll_handler: smooth_mouse.SmoothScroll,
    
    /// Previous controller state for change detection
    prev_state: ControllerState = .{},
    
    /// Left trackpad WASD state
    wasd_state: sector.WasdState = .{},
    
    /// Left trackpad sector mapper
    left_trackpad_mapper: sector.SectorMapper,
    
    /// Left stick sector mapper
    left_stick_mapper: sector.SectorMapper,
    
    /// Left stick direction state
    stick_state: sector.StickDirectionState = .{},
    
    /// Trigger states
    left_trigger_state: TriggerState = .{},
    right_trigger_state: TriggerState = .{},
    
    /// Button states for all mapped buttons
    button_a_state: ButtonState = .{},
    button_b_state: ButtonState = .{},
    button_x_state: ButtonState = .{},
    button_y_state: ButtonState = .{},
    button_left_shoulder_state: ButtonState = .{},
    button_right_shoulder_state: ButtonState = .{},
    button_left_grip_state: ButtonState = .{},
    button_right_grip_state: ButtonState = .{},
    button_start_state: ButtonState = .{},
    button_select_state: ButtonState = .{},
    button_steam_state: ButtonState = .{},
    button_left_trackpad_click_state: ButtonState = .{},
    button_right_trackpad_click_state: ButtonState = .{},
    
    /// Pre-computed key codes for fast lookup
    key_w: u16 = linux.KEY.W,
    key_a: u16 = linux.KEY.A,
    key_s: u16 = linux.KEY.S,
    key_d: u16 = linux.KEY.D,
    key_shift: u16 = linux.KEY.LEFTSHIFT,
    
    key_stick_up: u16 = linux.KEY.UP,
    key_stick_down: u16 = linux.KEY.DOWN,
    key_stick_left: u16 = linux.KEY.LEFT,
    key_stick_right: u16 = linux.KEY.RIGHT,
    
    key_button_a: u16 = linux.KEY.SPACE,
    key_button_b: u16 = linux.KEY.E,
    key_button_x: u16 = linux.KEY.R,
    key_button_y: u16 = linux.KEY.Q,
    key_button_left_shoulder: u16 = linux.KEY.G,
    key_button_right_shoulder: u16 = linux.KEY.F,
    key_button_left_grip: u16 = linux.KEY.TAB,
    key_button_right_grip: u16 = linux.KEY.C,
    key_button_start: u16 = linux.KEY.ESC,
    key_button_select: u16 = linux.KEY.M,
    key_button_steam: u16 = 0, // Disabled
    key_button_left_trackpad_click: u16 = linux.KEY.LEFTSHIFT,
    key_button_right_trackpad_click: u16 = linux.KEY.BTN_LEFT,
    
    key_left_trigger: u16 = linux.KEY.BTN_LEFT,
    key_right_trigger: u16 = linux.KEY.BTN_RIGHT,
    
    // Evdev axis state tracking
    evdev_right_x: i16 = 0,
    evdev_stick_x: i16 = 0,
    evdev_stick_y: i16 = 0,
    
    /// Initialize input mapper with configuration
    pub fn init(cfg: Config) InputMapper {
        var mapper = InputMapper{
            .config = cfg,
            .mouse_handler = smooth_mouse.SmoothMouse.init(),
            .scroll_handler = smooth_mouse.SmoothScroll.init(),
            .left_trackpad_mapper = sector.SectorMapper.init(
                cfg.left_trackpad.gaming.dead_zone_radius,
                cfg.left_trackpad.gaming.diagonal_threshold,
                true, // Enable diagonals for WASD
            ),
            .left_stick_mapper = sector.SectorMapper.init(
                cfg.left_stick.dead_zone_radius,
                0.7,
                cfg.left_stick.diagonal_enabled,
            ),
        };
        
        // Pre-compute key codes from config
        mapper.precomputeKeyCodes();
        
        // Configure mouse handler
        mapper.mouse_handler.configure(
            cfg.right_trackpad.sensitivity * cfg.mouse.sensitivity,
            cfg.right_trackpad.dead_zone_radius,
            cfg.mouse.polling_rate_hz,
            cfg.mouse.smoothing_samples,
            cfg.mouse.interpolation_enabled,
            cfg.right_trackpad.edge_spin_enabled,
            cfg.right_trackpad.edge_spin_threshold,
            cfg.right_trackpad.edge_spin_speed,
        );
        
        // Configure scroll handler
        mapper.scroll_handler.configure(
            cfg.left_trackpad.scroll.sensitivity,
            cfg.left_trackpad.scroll.dead_zone_radius,
            cfg.left_trackpad.scroll.invert,
        );
        
        return mapper;
    }
    
    /// Pre-compute all key codes from string names
    fn precomputeKeyCodes(self: *InputMapper) void {
        // WASD keys
        self.key_w = linux.KeyMapping.fromName(self.config.wasd_keys.up) orelse linux.KEY.W;
        self.key_a = linux.KeyMapping.fromName(self.config.wasd_keys.left) orelse linux.KEY.A;
        self.key_s = linux.KeyMapping.fromName(self.config.wasd_keys.down) orelse linux.KEY.S;
        self.key_d = linux.KeyMapping.fromName(self.config.wasd_keys.right) orelse linux.KEY.D;
        self.key_shift = linux.KeyMapping.fromName(self.config.wasd_keys.shift) orelse linux.KEY.LEFTSHIFT;
        
        // Stick keys
        self.key_stick_up = linux.KeyMapping.fromName(self.config.left_stick.up_key) orelse linux.KEY.UP;
        self.key_stick_down = linux.KeyMapping.fromName(self.config.left_stick.down_key) orelse linux.KEY.DOWN;
        self.key_stick_left = linux.KeyMapping.fromName(self.config.left_stick.left_key) orelse linux.KEY.LEFT;
        self.key_stick_right = linux.KeyMapping.fromName(self.config.left_stick.right_key) orelse linux.KEY.RIGHT;
        
        // Button keys
        self.key_button_a = linux.KeyMapping.fromName(self.config.buttons.a) orelse linux.KEY.SPACE;
        self.key_button_b = linux.KeyMapping.fromName(self.config.buttons.b) orelse linux.KEY.E;
        self.key_button_x = linux.KeyMapping.fromName(self.config.buttons.x) orelse linux.KEY.R;
        self.key_button_y = linux.KeyMapping.fromName(self.config.buttons.y) orelse linux.KEY.Q;
        self.key_button_left_shoulder = linux.KeyMapping.fromName(self.config.buttons.left_shoulder) orelse linux.KEY.G;
        self.key_button_right_shoulder = linux.KeyMapping.fromName(self.config.buttons.right_shoulder) orelse linux.KEY.F;
        self.key_button_left_grip = linux.KeyMapping.fromName(self.config.buttons.left_grip) orelse linux.KEY.TAB;
        self.key_button_right_grip = linux.KeyMapping.fromName(self.config.buttons.right_grip) orelse linux.KEY.C;
        self.key_button_start = linux.KeyMapping.fromName(self.config.buttons.start) orelse linux.KEY.ESC;
        self.key_button_select = linux.KeyMapping.fromName(self.config.buttons.select) orelse linux.KEY.M;
        self.key_button_steam = linux.KeyMapping.fromName(self.config.buttons.steam) orelse 0;
        self.key_button_left_trackpad_click = linux.KeyMapping.fromName(self.config.buttons.left_trackpad_click) orelse linux.KEY.LEFTSHIFT;
        self.key_button_right_trackpad_click = linux.KeyMapping.fromName(self.config.buttons.right_trackpad_click) orelse linux.KEY.BTN_LEFT;
        
        // Trigger keys
        self.key_left_trigger = linux.KeyMapping.fromName(self.config.triggers.left.action) orelse linux.KEY.BTN_LEFT;
        self.key_right_trigger = linux.KeyMapping.fromName(self.config.triggers.right.action) orelse linux.KEY.BTN_RIGHT;
    }
    
    /// Set the virtual input device and start background threads
    pub fn setDevice(self: *InputMapper, device: *linux.VirtualInputDevice) !void {
        self.device = device;
        
        // Start smooth mouse thread
        try self.mouse_handler.start(device);
        
        // Start scroll thread if not in gaming mode
        if (!self.config.gaming_mode) {
            try self.scroll_handler.start(device);
        }
    }
    
    /// Process controller state and emit events
    pub fn processState(self: *InputMapper, state: ControllerState) !void {
        if (self.device == null) return;
        
        // Process buttons
        try self.processButtons(state);
        
        // Process triggers
        try self.processTriggers(state);
        
        // Process right trackpad (mouse)
        self.processRightTrackpad(state);
        
        // Process left trackpad (WASD or scroll)
        try self.processLeftTrackpad(state);
        
        // Process left stick
        try self.processLeftStick(state);
        
        // Store state for next comparison
        self.prev_state = state;
    }
    
    /// Process button states
    fn processButtons(self: *InputMapper, state: ControllerState) !void {
        const device = self.device orelse return;
        
        // A button
        const a_change = self.button_a_state.update(state.isPressed(ButtonMask.A));
        if (a_change.pressed and self.key_button_a != 0) {
            try self.emitKeyPress(device, self.key_button_a);
        }
        if (a_change.released and self.key_button_a != 0) {
            try self.emitKeyRelease(device, self.key_button_a);
        }
        
        // B button
        const b_change = self.button_b_state.update(state.isPressed(ButtonMask.B));
        if (b_change.pressed and self.key_button_b != 0) {
            try self.emitKeyPress(device, self.key_button_b);
        }
        if (b_change.released and self.key_button_b != 0) {
            try self.emitKeyRelease(device, self.key_button_b);
        }
        
        // X button
        const x_change = self.button_x_state.update(state.isPressed(ButtonMask.X));
        if (x_change.pressed and self.key_button_x != 0) {
            try self.emitKeyPress(device, self.key_button_x);
        }
        if (x_change.released and self.key_button_x != 0) {
            try self.emitKeyRelease(device, self.key_button_x);
        }
        
        // Y button
        const y_change = self.button_y_state.update(state.isPressed(ButtonMask.Y));
        if (y_change.pressed and self.key_button_y != 0) {
            try self.emitKeyPress(device, self.key_button_y);
        }
        if (y_change.released and self.key_button_y != 0) {
            try self.emitKeyRelease(device, self.key_button_y);
        }
        
        // Left shoulder
        const ls_change = self.button_left_shoulder_state.update(state.isPressed(ButtonMask.LEFT_SHOULDER));
        if (ls_change.pressed and self.key_button_left_shoulder != 0) {
            try self.emitKeyPress(device, self.key_button_left_shoulder);
        }
        if (ls_change.released and self.key_button_left_shoulder != 0) {
            try self.emitKeyRelease(device, self.key_button_left_shoulder);
        }
        
        // Right shoulder
        const rs_change = self.button_right_shoulder_state.update(state.isPressed(ButtonMask.RIGHT_SHOULDER));
        if (rs_change.pressed and self.key_button_right_shoulder != 0) {
            try self.emitKeyPress(device, self.key_button_right_shoulder);
        }
        if (rs_change.released and self.key_button_right_shoulder != 0) {
            try self.emitKeyRelease(device, self.key_button_right_shoulder);
        }
        
        // Left grip
        const lg_change = self.button_left_grip_state.update(state.isPressed(ButtonMask.LEFT_GRIP));
        if (lg_change.pressed and self.key_button_left_grip != 0) {
            try self.emitKeyPress(device, self.key_button_left_grip);
        }
        if (lg_change.released and self.key_button_left_grip != 0) {
            try self.emitKeyRelease(device, self.key_button_left_grip);
        }
        
        // Right grip
        const rg_change = self.button_right_grip_state.update(state.isPressed(ButtonMask.RIGHT_GRIP));
        if (rg_change.pressed and self.key_button_right_grip != 0) {
            try self.emitKeyPress(device, self.key_button_right_grip);
        }
        if (rg_change.released and self.key_button_right_grip != 0) {
            try self.emitKeyRelease(device, self.key_button_right_grip);
        }
        
        // Start
        const start_change = self.button_start_state.update(state.isPressed(ButtonMask.START));
        if (start_change.pressed and self.key_button_start != 0) {
            try self.emitKeyPress(device, self.key_button_start);
        }
        if (start_change.released and self.key_button_start != 0) {
            try self.emitKeyRelease(device, self.key_button_start);
        }
        
        // Select
        const select_change = self.button_select_state.update(state.isPressed(ButtonMask.SELECT));
        if (select_change.pressed and self.key_button_select != 0) {
            try self.emitKeyPress(device, self.key_button_select);
        }
        if (select_change.released and self.key_button_select != 0) {
            try self.emitKeyRelease(device, self.key_button_select);
        }
        
        // Steam button
        const steam_change = self.button_steam_state.update(state.isPressed(ButtonMask.STEAM));
        if (steam_change.pressed and self.key_button_steam != 0) {
            try self.emitKeyPress(device, self.key_button_steam);
        }
        if (steam_change.released and self.key_button_steam != 0) {
            try self.emitKeyRelease(device, self.key_button_steam);
        }
        
        // Left trackpad click
        const ltc_change = self.button_left_trackpad_click_state.update(state.isPressed(ButtonMask.LEFT_TRACKPAD_CLICK));
        if (ltc_change.pressed and self.key_button_left_trackpad_click != 0) {
            try self.emitKeyPress(device, self.key_button_left_trackpad_click);
        }
        if (ltc_change.released and self.key_button_left_trackpad_click != 0) {
            try self.emitKeyRelease(device, self.key_button_left_trackpad_click);
        }
        
        // Right trackpad click
        const rtc_change = self.button_right_trackpad_click_state.update(state.isPressed(ButtonMask.RIGHT_TRACKPAD_CLICK));
        if (rtc_change.pressed and self.key_button_right_trackpad_click != 0) {
            try self.emitKeyPress(device, self.key_button_right_trackpad_click);
        }
        if (rtc_change.released and self.key_button_right_trackpad_click != 0) {
            try self.emitKeyRelease(device, self.key_button_right_trackpad_click);
        }
    }
    
    /// Process trigger states
    fn processTriggers(self: *InputMapper, state: ControllerState) !void {
        const device = self.device orelse return;
        
        // Left trigger - use activation threshold, ignore full pull
        const lt_change = self.left_trigger_state.update(
            state.left_trigger,
            self.config.triggers.left.activation_threshold,
        );
        
        if (lt_change.pressed and self.key_left_trigger != 0) {
            try self.emitKeyPress(device, self.key_left_trigger);
        }
        if (lt_change.released and self.key_left_trigger != 0) {
            try self.emitKeyRelease(device, self.key_left_trigger);
        }
        
        // Right trigger
        const rt_change = self.right_trigger_state.update(
            state.right_trigger,
            self.config.triggers.right.activation_threshold,
        );
        
        if (rt_change.pressed and self.key_right_trigger != 0) {
            try self.emitKeyPress(device, self.key_right_trigger);
        }
        if (rt_change.released and self.key_right_trigger != 0) {
            try self.emitKeyRelease(device, self.key_right_trigger);
        }
    }
    
    /// Process right trackpad for mouse movement
    fn processRightTrackpad(self: *InputMapper, state: ControllerState) void {
        const is_touching = state.rightTrackpadTouched();
        self.mouse_handler.updatePosition(state.right_x, state.right_y, is_touching);
    }
    
    /// Process left trackpad for WASD or scrolling
    fn processLeftTrackpad(self: *InputMapper, state: ControllerState) !void {
        const device = self.device orelse return;
        const is_touching = state.leftTrackpadTouched();
        
        if (self.config.gaming_mode) {
            // WASD mode
            if (!is_touching) {
                // Release all keys when not touching
                const changes = self.wasd_state.releaseAll();
                try self.emitWasdChanges(device, changes);
            } else {
                // Get direction from sector mapper
                const direction = self.left_trackpad_mapper.getDirection(state.left_x, state.left_y);
                
                // Check if shift should be active (running)
                const distance = self.left_trackpad_mapper.getNormalizedDistance(state.left_x, state.left_y);
                const shift_threshold = @as(f32, @floatFromInt(self.config.left_trackpad.gaming.shift_activation_threshold)) / 32767.0;
                const shift_active = distance > shift_threshold and direction != .none;
                
                // Update WASD state and get changes
                const changes = self.wasd_state.update(direction, shift_active);
                try self.emitWasdChanges(device, changes);
            }
        } else {
            // Scroll mode
            self.scroll_handler.updatePosition(state.left_x, state.left_y, is_touching);
        }
    }
    
    /// Process left stick
    fn processLeftStick(self: *InputMapper, state: ControllerState) !void {
        const device = self.device orelse return;
        
        // Check if joystick is being used (bit 7 indicates trackpad+joystick combo)
        // In that case, left_x/left_y might be trackpad position in one packet
        // For simplicity, we use left_x/left_y when joystick is active
        const is_joystick_active = state.joystickActive();
        
        if (!is_joystick_active) {
            // Release all stick keys when joystick not active
            const changes = self.stick_state.releaseAll();
            try self.emitStickChanges(device, changes);
        } else {
            // Get direction from sector mapper
            const direction = self.left_stick_mapper.getDirection(state.left_x, state.left_y);
            
            // Update state and get changes
            const changes = self.stick_state.update(direction);
            try self.emitStickChanges(device, changes);
        }
    }
    
    /// Emit WASD key changes
    fn emitWasdChanges(self: *InputMapper, device: *linux.VirtualInputDevice, changes: sector.KeyChanges) !void {
        if (changes.w_press) try self.emitKeyPress(device, self.key_w);
        if (changes.w_release) try self.emitKeyRelease(device, self.key_w);
        if (changes.a_press) try self.emitKeyPress(device, self.key_a);
        if (changes.a_release) try self.emitKeyRelease(device, self.key_a);
        if (changes.s_press) try self.emitKeyPress(device, self.key_s);
        if (changes.s_release) try self.emitKeyRelease(device, self.key_s);
        if (changes.d_press) try self.emitKeyPress(device, self.key_d);
        if (changes.d_release) try self.emitKeyRelease(device, self.key_d);
        if (changes.shift_press) try self.emitKeyPress(device, self.key_shift);
        if (changes.shift_release) try self.emitKeyRelease(device, self.key_shift);
    }
    
    /// Emit stick direction key changes
    fn emitStickChanges(self: *InputMapper, device: *linux.VirtualInputDevice, changes: sector.StickKeyChanges) !void {
        if (changes.up_press) try self.emitKeyPress(device, self.key_stick_up);
        if (changes.up_release) try self.emitKeyRelease(device, self.key_stick_up);
        if (changes.down_press) try self.emitKeyPress(device, self.key_stick_down);
        if (changes.down_release) try self.emitKeyRelease(device, self.key_stick_down);
        if (changes.left_press) try self.emitKeyPress(device, self.key_stick_left);
        if (changes.left_release) try self.emitKeyRelease(device, self.key_stick_left);
        if (changes.right_press) try self.emitKeyPress(device, self.key_stick_right);
        if (changes.right_release) try self.emitKeyRelease(device, self.key_stick_right);
    }
    
    /// Emit key press (handles both keyboard keys and mouse buttons)
    fn emitKeyPress(self: *InputMapper, device: *linux.VirtualInputDevice, code: u16) !void {
        _ = self;
        if (linux.KeyMapping.isMouseButton(code)) {
            try device.mouseButtonPress(code);
        } else {
            try device.keyPress(code);
        }
    }
    
    /// Emit key release
    fn emitKeyRelease(self: *InputMapper, device: *linux.VirtualInputDevice, code: u16) !void {
        _ = self;
        if (linux.KeyMapping.isMouseButton(code)) {
            try device.mouseButtonRelease(code);
        } else {
            try device.keyRelease(code);
        }
    }
    
    /// Process an evdev input event from the kernel driver
    /// This is used when reading from the hid-steam driver's evdev interface
    pub fn processEvdevEvent(self: *InputMapper, event: linux.InputEvent) !void {
        if (self.device == null) return;
        const device = self.device.?;
        
        switch (event.type) {
            linux.EV.KEY => {
                // Button events - directly pass through after mapping
                const pressed = event.value != 0;
                const mapped_key = self.mapEvdevButton(event.code);
                if (mapped_key != 0) {
                    if (pressed) {
                        try device.keyPress(mapped_key);
                    } else {
                        try device.keyRelease(mapped_key);
                    }
                    // keyPress/keyRelease already include sync
                }
            },
            linux.EV.ABS => {
                // Absolute axis events (trackpads, triggers, stick)
                self.processEvdevAxis(event.code, event.value);
            },
            linux.EV.SYN => {
                // Sync event - can use this to flush accumulated changes
            },
            else => {},
        }
    }
    
    /// Map evdev button codes to our configured key codes
    fn mapEvdevButton(self: *InputMapper, code: u16) u16 {
        // Steam Controller button codes from hid-steam driver
        const BTN_A: u16 = 0x130; // 304
        const BTN_B: u16 = 0x131; // 305
        const BTN_X: u16 = 0x133; // 307
        const BTN_Y: u16 = 0x134; // 308
        const BTN_TL: u16 = 0x136; // 310 - left shoulder
        const BTN_TR: u16 = 0x137; // 311 - right shoulder
        const BTN_SELECT: u16 = 0x13a; // 314
        const BTN_START: u16 = 0x13b; // 315
        const BTN_MODE: u16 = 0x13c; // 316 - steam button
        const BTN_THUMBL: u16 = 0x13d; // 317 - left trackpad click / stick click
        const BTN_THUMBR: u16 = 0x13e; // 318 - right trackpad click
        const BTN_DPAD_UP: u16 = 0x220; // 544
        const BTN_DPAD_DOWN: u16 = 0x221; // 545
        const BTN_DPAD_LEFT: u16 = 0x222; // 546
        const BTN_DPAD_RIGHT: u16 = 0x223; // 547
        const BTN_TRIGGER_HAPPY1: u16 = 0x2c0; // 704 - left grip
        const BTN_TRIGGER_HAPPY2: u16 = 0x2c1; // 705 - right grip
        const BTN_TRIGGER_HAPPY3: u16 = 0x2c2; // 706 - left trigger digital
        const BTN_TRIGGER_HAPPY4: u16 = 0x2c3; // 707 - right trigger digital
        
        return switch (code) {
            BTN_A => self.key_button_a,
            BTN_B => self.key_button_b,
            BTN_X => self.key_button_x,
            BTN_Y => self.key_button_y,
            BTN_TL => self.key_button_left_shoulder,
            BTN_TR => self.key_button_right_shoulder,
            BTN_SELECT => self.key_button_select,
            BTN_START => self.key_button_start,
            BTN_MODE => self.key_button_steam,
            BTN_THUMBL => self.key_button_left_trackpad_click,
            BTN_THUMBR => self.key_button_right_trackpad_click,
            BTN_TRIGGER_HAPPY1 => self.key_button_left_grip,
            BTN_TRIGGER_HAPPY2 => self.key_button_right_grip,
            BTN_TRIGGER_HAPPY3 => self.key_left_trigger,
            BTN_TRIGGER_HAPPY4 => self.key_right_trigger,
            // DPAD events from left trackpad
            BTN_DPAD_UP => self.key_w,
            BTN_DPAD_DOWN => self.key_s,
            BTN_DPAD_LEFT => self.key_a,
            BTN_DPAD_RIGHT => self.key_d,
            else => 0,
        };
    }
    
    /// Process evdev absolute axis events
    fn processEvdevAxis(self: *InputMapper, code: u16, value: i32) void {
        // Absolute axis codes
        const ABS_X: u16 = 0x00; // Left stick X
        const ABS_Y: u16 = 0x01; // Left stick Y
        const ABS_HAT0X: u16 = 0x10; // Left trackpad X
        const ABS_HAT0Y: u16 = 0x11; // Left trackpad Y
        const ABS_HAT1X: u16 = 0x12; // Right trackpad X
        const ABS_HAT1Y: u16 = 0x13; // Right trackpad Y
        const ABS_HAT2X: u16 = 0x14; // Left trigger
        const ABS_HAT2Y: u16 = 0x15; // Right trigger
        
        switch (code) {
            ABS_HAT1X => {
                // Right trackpad X - mouse movement
                self.evdev_right_x = @intCast(value);
            },
            ABS_HAT1Y => {
                // Right trackpad Y - mouse movement
                // Update mouse handler with position
                self.mouse_handler.updatePosition(self.evdev_right_x, @intCast(value), true);
            },
            ABS_X => {
                // Left stick X
                self.evdev_stick_x = @intCast(value);
            },
            ABS_Y => {
                // Left stick Y
                self.evdev_stick_y = @intCast(value);
            },
            ABS_HAT0X, ABS_HAT0Y => {
                // Left trackpad - handled via DPAD buttons by kernel
            },
            ABS_HAT2X, ABS_HAT2Y => {
                // Triggers - handled via digital buttons
            },
            else => {},
        }
    }
    
    /// Process a joystick event from the kernel driver
    /// This is used when reading from the hid-steam driver's joydev interface
    pub fn processJsEvent(self: *InputMapper, event: linux.JsEvent) !void {
        if (self.device == null) return;
        const device = self.device.?;
        
        const event_type = event.type & 0x7F; // Mask out init bit
        
        switch (event_type) {
            linux.JsEvent.JS_EVENT_BUTTON => {
                // Button events
                const pressed = event.value != 0;
                const mapped_key = self.mapJsButton(event.number);
                if (mapped_key != 0) {
                    if (pressed) {
                        try device.keyPress(mapped_key);
                    } else {
                        try device.keyRelease(mapped_key);
                    }
                }
            },
            linux.JsEvent.JS_EVENT_AXIS => {
                // Axis events
                self.processJsAxis(event.number, event.value);
            },
            else => {},
        }
    }
    
    /// Map joystick button number to configured key code
    /// Steam Controller button mapping via joydev:
    fn mapJsButton(self: *InputMapper, number: u8) u16 {
        return switch (number) {
            0 => self.key_button_a,           // A
            1 => self.key_button_b,           // B
            2 => self.key_button_x,           // X
            3 => self.key_button_y,           // Y
            4 => self.key_button_left_shoulder,  // Left shoulder
            5 => self.key_button_right_shoulder, // Right shoulder
            6 => self.key_button_select,      // Select/Back
            7 => self.key_button_start,       // Start
            8 => self.key_button_steam,       // Steam button
            9 => self.key_button_left_trackpad_click,  // Left trackpad click
            10 => self.key_button_right_trackpad_click, // Right trackpad click
            11 => self.key_button_left_grip,  // Left grip
            12 => self.key_button_right_grip, // Right grip
            13 => self.key_left_trigger,      // Left trigger (digital)
            14 => self.key_right_trigger,     // Right trigger (digital)
            // DPAD buttons from left trackpad
            15 => self.key_w,  // Up
            16 => self.key_s,  // Down
            17 => self.key_a,  // Left
            18 => self.key_d,  // Right
            else => 0,
        };
    }
    
    /// Process joystick axis events
    fn processJsAxis(self: *InputMapper, number: u8, value: i16) void {
        // Axis mapping for Steam Controller via joydev:
        // 0 = Left stick X
        // 1 = Left stick Y
        // 2 = Right trackpad X
        // 3 = Right trackpad Y
        // 4 = Left trigger (analog)
        // 5 = Right trigger (analog)
        // 6 = Left trackpad X (when touched)
        // 7 = Left trackpad Y (when touched)
        
        switch (number) {
            2 => {
                // Right trackpad X - store for mouse movement
                self.evdev_right_x = value;
            },
            3 => {
                // Right trackpad Y - update mouse handler with position
                // Note: We need touch detection for proper mouse handling
                // For now, assume any non-zero position means touch
                const touching = value != 0 or self.evdev_right_x != 0;
                self.mouse_handler.updatePosition(self.evdev_right_x, value, touching);
            },
            0 => {
                // Left stick X
                self.evdev_stick_x = value;
            },
            1 => {
                // Left stick Y
                self.evdev_stick_y = value;
            },
            else => {},
        }
    }
    
    /// Cleanup resources
    pub fn deinit(self: *InputMapper) void {
        self.mouse_handler.deinit();
        self.scroll_handler.deinit();
    }
};
