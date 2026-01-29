const std = @import("std");
const os = std.os;
const posix = std.posix;
const fs = std.fs;
const mem = std.mem;
const linux = std.os.linux;
const c = std.c;

/// C int type for ioctl calls
const CInt = i32;

/// Linux ioctl constants for input subsystem
pub const IOC = struct {
    pub const NONE: u2 = 0;
    pub const WRITE: u2 = 1;
    pub const READ: u2 = 2;

    pub inline fn make(dir: u2, io_type: u8, nr: u8, size: usize) u32 {
        return (@as(u32, dir) << 30) |
            (@as(u32, @truncate(size)) << 16) |
            (@as(u32, io_type) << 8) |
            nr;
    }
};

/// evdev/input ioctl codes
pub const EVIOC = struct {
    pub const GRAB: u32 = IOC.make(IOC.WRITE, 'E', 0x90, @sizeOf(CInt));
};

/// uinput ioctl codes
pub const UI = struct {
    pub const DEV_SETUP: u32 = IOC.make(IOC.WRITE, 'U', 3, @sizeOf(UinputSetup));
    pub const DEV_CREATE: u32 = IOC.make(IOC.NONE, 'U', 1, 0);
    pub const DEV_DESTROY: u32 = IOC.make(IOC.NONE, 'U', 2, 0);
    pub const SET_EVBIT: u32 = IOC.make(IOC.WRITE, 'U', 100, @sizeOf(CInt));
    pub const SET_KEYBIT: u32 = IOC.make(IOC.WRITE, 'U', 101, @sizeOf(CInt));
    pub const SET_RELBIT: u32 = IOC.make(IOC.WRITE, 'U', 102, @sizeOf(CInt));
};

/// Input event types
pub const EV = struct {
    pub const SYN: u16 = 0x00;
    pub const KEY: u16 = 0x01;
    pub const REL: u16 = 0x02;
    pub const ABS: u16 = 0x03;
    pub const MSC: u16 = 0x04;
};

/// Relative axis codes
pub const REL = struct {
    pub const X: u16 = 0x00;
    pub const Y: u16 = 0x01;
    pub const WHEEL: u16 = 0x08;
    pub const HWHEEL: u16 = 0x06;
    pub const WHEEL_HI_RES: u16 = 0x0b;
};

/// Key/button codes  
pub const KEY = struct {
    pub const RESERVED: u16 = 0;
    pub const ESC: u16 = 1;
    pub const _1: u16 = 2;
    pub const _2: u16 = 3;
    pub const _3: u16 = 4;
    pub const _4: u16 = 5;
    pub const _5: u16 = 6;
    pub const _6: u16 = 7;
    pub const _7: u16 = 8;
    pub const _8: u16 = 9;
    pub const _9: u16 = 10;
    pub const _0: u16 = 11;
    pub const MINUS: u16 = 12;
    pub const EQUAL: u16 = 13;
    pub const BACKSPACE: u16 = 14;
    pub const TAB: u16 = 15;
    pub const Q: u16 = 16;
    pub const W: u16 = 17;
    pub const E: u16 = 18;
    pub const R: u16 = 19;
    pub const T: u16 = 20;
    pub const Y: u16 = 21;
    pub const U: u16 = 22;
    pub const I: u16 = 23;
    pub const O: u16 = 24;
    pub const P: u16 = 25;
    pub const LEFTBRACE: u16 = 26;
    pub const RIGHTBRACE: u16 = 27;
    pub const ENTER: u16 = 28;
    pub const LEFTCTRL: u16 = 29;
    pub const A: u16 = 30;
    pub const S: u16 = 31;
    pub const D: u16 = 32;
    pub const F: u16 = 33;
    pub const G: u16 = 34;
    pub const H: u16 = 35;
    pub const J: u16 = 36;
    pub const K: u16 = 37;
    pub const L: u16 = 38;
    pub const SEMICOLON: u16 = 39;
    pub const APOSTROPHE: u16 = 40;
    pub const GRAVE: u16 = 41;
    pub const LEFTSHIFT: u16 = 42;
    pub const BACKSLASH: u16 = 43;
    pub const Z: u16 = 44;
    pub const X: u16 = 45;
    pub const C: u16 = 46;
    pub const V: u16 = 47;
    pub const B: u16 = 48;
    pub const N: u16 = 49;
    pub const M: u16 = 50;
    pub const COMMA: u16 = 51;
    pub const DOT: u16 = 52;
    pub const SLASH: u16 = 53;
    pub const RIGHTSHIFT: u16 = 54;
    pub const KPASTERISK: u16 = 55;
    pub const LEFTALT: u16 = 56;
    pub const SPACE: u16 = 57;
    pub const CAPSLOCK: u16 = 58;
    pub const F1: u16 = 59;
    pub const F2: u16 = 60;
    pub const F3: u16 = 61;
    pub const F4: u16 = 62;
    pub const F5: u16 = 63;
    pub const F6: u16 = 64;
    pub const F7: u16 = 65;
    pub const F8: u16 = 66;
    pub const F9: u16 = 67;
    pub const F10: u16 = 68;
    pub const NUMLOCK: u16 = 69;
    pub const SCROLLLOCK: u16 = 70;
    pub const KP7: u16 = 71;
    pub const KP8: u16 = 72;
    pub const KP9: u16 = 73;
    pub const KPMINUS: u16 = 74;
    pub const KP4: u16 = 75;
    pub const KP5: u16 = 76;
    pub const KP6: u16 = 77;
    pub const KPPLUS: u16 = 78;
    pub const KP1: u16 = 79;
    pub const KP2: u16 = 80;
    pub const KP3: u16 = 81;
    pub const KP0: u16 = 82;
    pub const KPDOT: u16 = 83;
    pub const F11: u16 = 87;
    pub const F12: u16 = 88;
    pub const RIGHTCTRL: u16 = 97;
    pub const KPSLASH: u16 = 98;
    pub const RIGHTALT: u16 = 100;
    pub const HOME: u16 = 102;
    pub const UP: u16 = 103;
    pub const PAGEUP: u16 = 104;
    pub const LEFT: u16 = 105;
    pub const RIGHT: u16 = 106;
    pub const END: u16 = 107;
    pub const DOWN: u16 = 108;
    pub const PAGEDOWN: u16 = 109;
    pub const INSERT: u16 = 110;
    pub const DELETE: u16 = 111;
    pub const KPENTER: u16 = 96;
    pub const PAUSE: u16 = 119;

    // Mouse buttons
    pub const BTN_MOUSE: u16 = 0x110;
    pub const BTN_LEFT: u16 = 0x110;
    pub const BTN_RIGHT: u16 = 0x111;
    pub const BTN_MIDDLE: u16 = 0x112;
    pub const BTN_SIDE: u16 = 0x113;
    pub const BTN_EXTRA: u16 = 0x114;
};

/// SYN codes
pub const SYN = struct {
    pub const REPORT: u16 = 0;
    pub const CONFIG: u16 = 1;
    pub const MT_REPORT: u16 = 2;
    pub const DROPPED: u16 = 3;
};

/// Input event structure (matches kernel struct input_event)
pub const InputEvent = extern struct {
    time: extern struct {
        tv_sec: isize,
        tv_usec: isize,
    },
    type: u16,
    code: u16,
    value: i32,
    
    pub fn init(ev_type: u16, code: u16, value: i32) InputEvent {
        return .{
            .time = .{ .tv_sec = 0, .tv_usec = 0 },
            .type = ev_type,
            .code = code,
            .value = value,
        };
    }
    
    pub fn syn() InputEvent {
        return init(EV.SYN, SYN.REPORT, 0);
    }
    
    pub fn keyPress(code: u16) InputEvent {
        return init(EV.KEY, code, 1);
    }
    
    pub fn keyRelease(code: u16) InputEvent {
        return init(EV.KEY, code, 0);
    }
    
    pub fn relativeMotion(code: u16, value: i32) InputEvent {
        return init(EV.REL, code, value);
    }
};

/// uinput device setup structure
pub const UinputSetup = extern struct {
    id: extern struct {
        bustype: u16,
        vendor: u16,
        product: u16,
        version: u16,
    },
    name: [80]u8,
    ff_effects_max: u32,
    
    pub fn init(name: []const u8) UinputSetup {
        var setup: UinputSetup = .{
            .id = .{
                .bustype = 0x03, // BUS_USB
                .vendor = 0x1234,
                .product = 0x5678,
                .version = 1,
            },
            .name = [_]u8{0} ** 80,
            .ff_effects_max = 0,
        };
        const copy_len = @min(name.len, setup.name.len - 1);
        @memcpy(setup.name[0..copy_len], name[0..copy_len]);
        return setup;
    }
};

/// Virtual input device using uinput
pub const VirtualInputDevice = struct {
    fd: posix.fd_t,
    
    /// Create a new virtual input device
    pub fn create(name: []const u8) !VirtualInputDevice {
        // Open uinput device
        const fd = try posix.openat(posix.AT.FDCWD, "/dev/uinput", .{ .ACCMODE = .WRONLY, .NONBLOCK = true }, 0);
        errdefer posix.close(fd);
        
        // Enable event types
        try ioctl(fd, UI.SET_EVBIT, @intFromPtr(&@as(CInt, EV.KEY)));
        try ioctl(fd, UI.SET_EVBIT, @intFromPtr(&@as(CInt, EV.REL)));
        try ioctl(fd, UI.SET_EVBIT, @intFromPtr(&@as(CInt, EV.SYN)));
        
        // Enable mouse buttons
        try ioctl(fd, UI.SET_KEYBIT, @intFromPtr(&@as(CInt, KEY.BTN_LEFT)));
        try ioctl(fd, UI.SET_KEYBIT, @intFromPtr(&@as(CInt, KEY.BTN_RIGHT)));
        try ioctl(fd, UI.SET_KEYBIT, @intFromPtr(&@as(CInt, KEY.BTN_MIDDLE)));
        
        // Enable all standard keyboard keys
        var key: CInt = 1;
        while (key < 256) : (key += 1) {
            _ = ioctl(fd, UI.SET_KEYBIT, @intFromPtr(&key)) catch {};
        }
        
        // Enable relative axes (mouse movement, scroll)
        try ioctl(fd, UI.SET_RELBIT, @intFromPtr(&@as(CInt, REL.X)));
        try ioctl(fd, UI.SET_RELBIT, @intFromPtr(&@as(CInt, REL.Y)));
        try ioctl(fd, UI.SET_RELBIT, @intFromPtr(&@as(CInt, REL.WHEEL)));
        try ioctl(fd, UI.SET_RELBIT, @intFromPtr(&@as(CInt, REL.HWHEEL)));
        try ioctl(fd, UI.SET_RELBIT, @intFromPtr(&@as(CInt, REL.WHEEL_HI_RES)));
        
        // Setup device
        var setup = UinputSetup.init(name);
        try ioctl(fd, UI.DEV_SETUP, @intFromPtr(&setup));
        
        // Create device
        try ioctl(fd, UI.DEV_CREATE, 0);
        
        // Give kernel time to create the device (100ms)
        const sleep_time = posix.timespec{ .sec = 0, .nsec = 100 * std.time.ns_per_ms };
        _ = c.nanosleep(&sleep_time, null);
        
        return .{ .fd = fd };
    }
    
    /// Destroy the virtual device
    pub fn destroy(self: *VirtualInputDevice) void {
        _ = ioctl(self.fd, UI.DEV_DESTROY, 0) catch {};
        posix.close(self.fd);
    }
    
    /// Write a single event
    pub fn writeEvent(self: *VirtualInputDevice, event: InputEvent) !void {
        const bytes = mem.asBytes(&event);
        const rc = c.write(self.fd, bytes.ptr, bytes.len);
        if (rc < 0) return posix.unexpectedErrno(@enumFromInt(c._errno().*));
    }
    
    /// Write multiple events at once (more efficient)
    pub fn writeEvents(self: *VirtualInputDevice, events: []const InputEvent) !void {
        const bytes = mem.sliceAsBytes(events);
        const rc = c.write(self.fd, bytes.ptr, bytes.len);
        if (rc < 0) return posix.unexpectedErrno(@enumFromInt(c._errno().*));
    }
    
    /// Emit a key press event
    pub fn keyPress(self: *VirtualInputDevice, code: u16) !void {
        const events = [_]InputEvent{
            InputEvent.keyPress(code),
            InputEvent.syn(),
        };
        try self.writeEvents(&events);
    }
    
    /// Emit a key release event
    pub fn keyRelease(self: *VirtualInputDevice, code: u16) !void {
        const events = [_]InputEvent{
            InputEvent.keyRelease(code),
            InputEvent.syn(),
        };
        try self.writeEvents(&events);
    }
    
    /// Emit a key tap (press + release)
    pub fn keyTap(self: *VirtualInputDevice, code: u16) !void {
        const events = [_]InputEvent{
            InputEvent.keyPress(code),
            InputEvent.syn(),
            InputEvent.keyRelease(code),
            InputEvent.syn(),
        };
        try self.writeEvents(&events);
    }
    
    /// Move mouse by relative amount
    pub fn mouseMove(self: *VirtualInputDevice, dx: i32, dy: i32) !void {
        var events: [3]InputEvent = undefined;
        var count: usize = 0;
        
        if (dx != 0) {
            events[count] = InputEvent.relativeMotion(REL.X, dx);
            count += 1;
        }
        if (dy != 0) {
            events[count] = InputEvent.relativeMotion(REL.Y, dy);
            count += 1;
        }
        if (count > 0) {
            events[count] = InputEvent.syn();
            count += 1;
            try self.writeEvents(events[0..count]);
        }
    }
    
    /// Mouse button press
    pub fn mouseButtonPress(self: *VirtualInputDevice, button: u16) !void {
        const events = [_]InputEvent{
            InputEvent.keyPress(button),
            InputEvent.syn(),
        };
        try self.writeEvents(&events);
    }
    
    /// Mouse button release
    pub fn mouseButtonRelease(self: *VirtualInputDevice, button: u16) !void {
        const events = [_]InputEvent{
            InputEvent.keyRelease(button),
            InputEvent.syn(),
        };
        try self.writeEvents(&events);
    }
    
    /// Scroll wheel
    pub fn scroll(self: *VirtualInputDevice, amount: i32) !void {
        const events = [_]InputEvent{
            InputEvent.relativeMotion(REL.WHEEL, amount),
            InputEvent.syn(),
        };
        try self.writeEvents(&events);
    }
    
    /// High-resolution scroll
    pub fn scrollHiRes(self: *VirtualInputDevice, amount: i32) !void {
        const events = [_]InputEvent{
            InputEvent.relativeMotion(REL.WHEEL_HI_RES, amount),
            InputEvent.syn(),
        };
        try self.writeEvents(&events);
    }
};

/// HIDRAW ioctl codes for device info
pub const HIDRAW = struct {
    /// Get raw info (vendor, product)
    pub const HIDIOCGRAWINFO: u32 = IOC.make(IOC.READ, 'H', 0x03, @sizeOf(HidrawDevinfo));
    /// Get raw name
    pub const HIDIOCGRAWNAME: u32 = IOC.make(IOC.READ, 'H', 0x04, 256);
    /// Send a feature report to the device (use with size of buffer)
    pub fn HIDIOCSFEATURE(size: usize) u32 {
        return IOC.make(IOC.WRITE | IOC.READ, 'H', 0x06, size);
    }
    /// Get a feature report from the device (use with size of buffer)
    pub fn HIDIOCGFEATURE(size: usize) u32 {
        return IOC.make(IOC.WRITE | IOC.READ, 'H', 0x07, size);
    }
};

/// HID device info structure
pub const HidrawDevinfo = extern struct {
    bustype: u32,
    vendor: i16,
    product: i16,
};

/// HID raw device for Steam Controller
pub const HidRawDevice = struct {
    fd: posix.fd_t,
    path: [256]u8,
    path_len: usize,
    vendor_id: u16 = 0,
    product_id: u16 = 0,
    
    /// Steam Controller USB vendor and product IDs
    pub const VALVE_VENDOR_ID: u16 = 0x28de;
    pub const SC_WIRED_PRODUCT_ID: u16 = 0x1102;
    pub const SC_WIRELESS_PRODUCT_ID: u16 = 0x1142;
    pub const SC_DONGLE_PRODUCT_ID: u16 = 0x1042;
    
    /// Find and open Steam Controller hidraw device
    /// Prefers interface 2 (input2) which is the main controller data interface
    pub fn findAndOpen() !HidRawDevice {
        // First pass: try to find all Steam Controller devices
        var path_buf: [32]u8 = undefined;
        var found_devices: [10]struct { index: usize, interface: u8 } = undefined;
        var found_count: usize = 0;
        
        for (0..32) |i| {
            const path = std.fmt.bufPrint(&path_buf, "/dev/hidraw{d}", .{i}) catch continue;
            
            // Check if this is a Steam Controller
            const fd = posix.openat(posix.AT.FDCWD, path, .{ .ACCMODE = .RDWR, .NONBLOCK = true }, 0) catch continue;
            defer posix.close(fd);
            
            var devinfo: HidrawDevinfo = undefined;
            if (ioctlRead(fd, HIDRAW.HIDIOCGRAWINFO, &devinfo)) {
                const vendor_id: u16 = @bitCast(devinfo.vendor);
                const product_id: u16 = @bitCast(devinfo.product);
                
                if (vendor_id == VALVE_VENDOR_ID and 
                    (product_id == SC_WIRED_PRODUCT_ID or
                     product_id == SC_WIRELESS_PRODUCT_ID or
                     product_id == SC_DONGLE_PRODUCT_ID)) {
                    // Found a Steam Controller - determine interface number
                    // Interface number is typically the last digit of the device index relative to first SC device
                    if (found_count < found_devices.len) {
                        found_devices[found_count] = .{ 
                            .index = i, 
                            .interface = @truncate(found_count) // Interface number relative to first device
                        };
                        found_count += 1;
                    }
                }
            } else |_| {}
        }
        
        if (found_count == 0) {
            return error.DeviceNotFound;
        }
        
        // Prefer interface 2 (index 2 in found devices) for wireless, or first for wired
        // Interface 0 = keyboard/mouse emulation (lizard mode)
        // Interface 1 = secondary interface  
        // Interface 2 = main controller input data
        const preferred_interface: usize = if (found_count > 2) 2 else 0;
        const device_index = if (preferred_interface < found_count) 
            found_devices[preferred_interface].index 
        else 
            found_devices[0].index;
        
        const path = std.fmt.bufPrint(&path_buf, "/dev/hidraw{d}", .{device_index}) catch 
            return error.DeviceNotFound;
        
        if (tryOpenSteamController(path)) |device| {
            return device;
        }
        
        // Fallback: try all found devices
        for (found_devices[0..found_count]) |dev| {
            const fallback_path = std.fmt.bufPrint(&path_buf, "/dev/hidraw{d}", .{dev.index}) catch continue;
            if (tryOpenSteamController(fallback_path)) |device| {
                return device;
            }
        }
        
        return error.DeviceNotFound;
    }
    
    /// Open a specific device path
    pub fn open(path: []const u8) !HidRawDevice {
        const fd = try posix.openat(posix.AT.FDCWD, path, .{ .ACCMODE = .RDWR, .NONBLOCK = true }, 0);
        
        var device = HidRawDevice{
            .fd = fd,
            .path = undefined,
            .path_len = path.len,
        };
        @memcpy(device.path[0..path.len], path);
        
        // Try to get device info
        var devinfo: HidrawDevinfo = undefined;
        if (ioctlRead(fd, HIDRAW.HIDIOCGRAWINFO, &devinfo)) {
            device.vendor_id = @bitCast(devinfo.vendor);
            device.product_id = @bitCast(devinfo.product);
        } else |_| {}
        
        return device;
    }
    
    fn tryOpenSteamController(path: []const u8) ?HidRawDevice {
        const fd = posix.openat(posix.AT.FDCWD, path, .{ .ACCMODE = .RDWR, .NONBLOCK = true }, 0) catch return null;
        
        // Get device info to check vendor/product ID
        var devinfo: HidrawDevinfo = undefined;
        if (ioctlRead(fd, HIDRAW.HIDIOCGRAWINFO, &devinfo)) {
            const vendor_id: u16 = @bitCast(devinfo.vendor);
            const product_id: u16 = @bitCast(devinfo.product);
            
            // Check if it's a Valve device
            if (vendor_id == VALVE_VENDOR_ID) {
                // Check for Steam Controller product IDs
                if (product_id == SC_WIRED_PRODUCT_ID or
                    product_id == SC_WIRELESS_PRODUCT_ID or
                    product_id == SC_DONGLE_PRODUCT_ID)
                {
                    var device = HidRawDevice{
                        .fd = fd,
                        .path = undefined,
                        .path_len = path.len,
                        .vendor_id = vendor_id,
                        .product_id = product_id,
                    };
                    @memcpy(device.path[0..path.len], path);
                    
                    std.log.info("Found Steam Controller at {s} (vendor=0x{x:0>4}, product=0x{x:0>4})", .{ path, vendor_id, product_id });
                    return device;
                }
            }
        } else |_| {
            // Fallback: Try to read a packet to verify it's a Steam Controller
            var buf: [64]u8 = undefined;
            _ = posix.read(fd, &buf) catch |err| {
                if (err != error.WouldBlock) {
                    posix.close(fd);
                    return null;
                }
            };
            
            // Check packet format (Steam Controller state packets start with 0x01)
            if (buf[0] == 0x01) {
                var device = HidRawDevice{
                    .fd = fd,
                    .path = undefined,
                    .path_len = path.len,
                };
                @memcpy(device.path[0..path.len], path);
                
                std.log.info("Found potential Steam Controller at {s} (via packet detection)", .{path});
                return device;
            }
        }
        
        posix.close(fd);
        return null;
    }
    
    /// Close the device
    pub fn close(self: *HidRawDevice) void {
        posix.close(self.fd);
    }
    
    /// Read a packet (non-blocking)
    pub fn read(self: *HidRawDevice, buf: []u8) !usize {
        return posix.read(self.fd, buf);
    }
    
    /// Write a packet (regular write)
    pub fn write(self: *HidRawDevice, data: []const u8) !usize {
        const rc = c.write(self.fd, data.ptr, data.len);
        if (rc < 0) {
            return posix.unexpectedErrno(@enumFromInt(c._errno().*));
        }
        return @intCast(rc);
    }
    
    /// Send a feature report (bypasses kernel driver, goes directly to device)
    /// This is the preferred method for Steam Controller configuration
    pub fn sendFeatureReport(self: *HidRawDevice, data: []const u8) !void {
        // Feature reports need a mutable buffer for the ioctl
        var buf: [65]u8 = undefined;
        const len = @min(data.len, 65);
        @memcpy(buf[0..len], data[0..len]);
        
        const request = HIDRAW.HIDIOCSFEATURE(len);
        const rc = linux.syscall3(
            .ioctl, 
            @as(usize, @bitCast(@as(isize, self.fd))), 
            request, 
            @intFromPtr(&buf)
        );
        const err = posix.errno(rc);
        if (err != .SUCCESS) {
            return switch (err) {
                .BADF => error.BadFileDescriptor,
                .INVAL => error.InvalidArgument,
                .PERM => error.PermissionDenied,
                .IO => error.InputOutput,
                else => error.Unexpected,
            };
        }
    }
    
    /// Get a feature report from the device
    pub fn getFeatureReport(self: *HidRawDevice, report_id: u8, buf: []u8) !usize {
        if (buf.len == 0) return 0;
        buf[0] = report_id;
        
        const request = HIDRAW.HIDIOCGFEATURE(buf.len);
        const rc = linux.syscall3(
            .ioctl,
            @as(usize, @bitCast(@as(isize, self.fd))),
            request,
            @intFromPtr(buf.ptr)
        );
        const err = posix.errno(rc);
        if (err != .SUCCESS) {
            return switch (err) {
                .BADF => error.BadFileDescriptor,
                .INVAL => error.InvalidArgument,
                .PERM => error.PermissionDenied,
                .IO => error.InputOutput,
                else => error.Unexpected,
            };
        }
        return @intCast(rc);
    }
    
    /// Grab device exclusively (prevent other programs from reading)
    pub fn grab(self: *HidRawDevice, exclusive: bool) !void {
        const value: CInt = if (exclusive) 1 else 0;
        try ioctl(self.fd, EVIOC.GRAB, @intFromPtr(&value));
    }
    
    /// Get file descriptor for polling
    pub fn getFd(self: *HidRawDevice) posix.fd_t {
        return self.fd;
    }
    
    /// Get device path
    pub fn getPath(self: *HidRawDevice) []const u8 {
        return self.path[0..self.path_len];
    }
};

/// Joystick event structure (matches kernel struct js_event)
pub const JsEvent = extern struct {
    time: u32,      // event timestamp in milliseconds
    value: i16,     // value
    type: u8,       // event type
    number: u8,     // axis/button number
    
    // Event types
    pub const JS_EVENT_BUTTON: u8 = 0x01;
    pub const JS_EVENT_AXIS: u8 = 0x02;
    pub const JS_EVENT_INIT: u8 = 0x80;
};

/// Joystick input device for reading from kernel joydev interface
/// The hid-steam driver properly routes events to /dev/input/js*
pub const JoystickInputDevice = struct {
    fd: posix.fd_t,
    path: [256]u8,
    path_len: usize,
    
    /// Find and open the Steam Controller's joystick device
    pub fn findAndOpen() !JoystickInputDevice {
        var path_buf: [32]u8 = undefined;
        var name_buf: [128]u8 = undefined;
        
        // JSIOCGNAME ioctl
        const JSIOCGNAME = IOC.make(IOC.READ, 'j', 0x13, 128);
        
        // Search /dev/input/js* for Steam Controller
        for (0..16) |i| {
            const path = std.fmt.bufPrint(&path_buf, "/dev/input/js{d}", .{i}) catch continue;
            
            // Try to open
            var path_z: [32:0]u8 = undefined;
            @memcpy(path_z[0..path.len], path);
            path_z[path.len] = 0;
            
            const fd = posix.openat(posix.AT.FDCWD, path_z[0..path.len :0], .{ .ACCMODE = .RDONLY }, 0) catch continue;
            
            // Get device name
            const rc = linux.syscall3(
                .ioctl,
                @as(usize, @bitCast(@as(isize, fd))),
                JSIOCGNAME,
                @intFromPtr(&name_buf)
            );
            
            if (posix.errno(rc) == .SUCCESS) {
                const name_len = @min(rc, name_buf.len - 1);
                const name = name_buf[0..name_len];
                
                // Check if this is the Steam Controller
                if (std.mem.indexOf(u8, name, "Steam Controller") != null) {
                    // Skip our mapper device
                    if (std.mem.indexOf(u8, name, "Mapper") != null) {
                        posix.close(fd);
                        continue;
                    }
                    
                    var device = JoystickInputDevice{
                        .fd = fd,
                        .path = undefined,
                        .path_len = path.len,
                    };
                    @memcpy(device.path[0..path.len], path);
                    
                    std.log.info("Found Steam Controller joystick at {s} (name: {s})", .{ path, name });
                    return device;
                }
            }
            
            posix.close(fd);
        }
        
        return error.DeviceNotFound;
    }
    
    /// Close the device
    pub fn close(self: *JoystickInputDevice) void {
        posix.close(self.fd);
    }
    
    /// Read joystick events (blocking or non-blocking depending on how file was opened)
    pub fn readEvents(self: *JoystickInputDevice, events: []JsEvent) !usize {
        const bytes = posix.read(self.fd, std.mem.sliceAsBytes(events)) catch |err| {
            return err;
        };
        return bytes / @sizeOf(JsEvent);
    }
    
    /// Get file descriptor for polling
    pub fn getFd(self: *JoystickInputDevice) posix.fd_t {
        return self.fd;
    }
    
    /// Get device path
    pub fn getPath(self: *JoystickInputDevice) []const u8 {
        return self.path[0..self.path_len];
    }
};

/// Evdev input device for reading from kernel-processed input
/// This reads from the hid-steam driver's evdev interface
pub const EvdevInputDevice = struct {
    fd: posix.fd_t,
    path: [256]u8,
    path_len: usize,
    grabbed: bool = false,
    
    /// Find and open the Steam Controller's evdev device
    /// The hid-steam driver creates an evdev device named "Wireless Steam Controller"
    /// We prefer "Wireless Steam Controller" (gamepad) over "Valve Software Steam Controller" (lizard mode)
    pub fn findAndOpen() !EvdevInputDevice {
        var path_buf: [64]u8 = undefined;
        var best_fd: posix.fd_t = -1;
        var best_priority: u8 = 0;
        var best_path: [64]u8 = undefined;
        var best_path_len: usize = 0;
        
        // Search /dev/input/event* for Steam Controller, find the best one
        for (0..64) |i| {
            const path = std.fmt.bufPrint(&path_buf, "/dev/input/event{d}", .{i}) catch continue;
            
            const result = checkSteamControllerDevice(path);
            if (result.priority > best_priority) {
                // Close previous best if any
                if (best_fd >= 0) {
                    posix.close(best_fd);
                }
                best_fd = result.fd;
                best_priority = result.priority;
                @memcpy(best_path[0..path.len], path);
                best_path_len = path.len;
            } else if (result.fd >= 0) {
                posix.close(result.fd);
            }
        }
        
        if (best_fd >= 0) {
            var device = EvdevInputDevice{
                .fd = best_fd,
                .path = undefined,
                .path_len = best_path_len,
            };
            @memcpy(device.path[0..best_path_len], best_path[0..best_path_len]);
            std.log.info("Using evdev device at {s}", .{ device.path[0..device.path_len] });
            return device;
        }
        
        return error.DeviceNotFound;
    }
    
    /// Open a specific evdev device path
    pub fn open(path: []const u8) !EvdevInputDevice {
        const fd = try posix.openat(posix.AT.FDCWD, path, .{ .ACCMODE = .RDONLY }, 0);
        
        var device = EvdevInputDevice{
            .fd = fd,
            .path = undefined,
            .path_len = path.len,
        };
        @memcpy(device.path[0..path.len], path);
        
        return device;
    }
    
    /// Check if a device is the Steam Controller gamepad interface
    /// Returns: 0 = not SC, 1 = lizard mode interface, 2 = gamepad interface (preferred)
    fn checkSteamControllerDevice(path: []const u8) struct { fd: posix.fd_t, priority: u8 } {
        // Need null-terminated path for ioctl
        var path_z: [64:0]u8 = undefined;
        if (path.len >= path_z.len) return .{ .fd = -1, .priority = 0 };
        @memcpy(path_z[0..path.len], path);
        path_z[path.len] = 0;
        
        const fd = posix.openat(posix.AT.FDCWD, path_z[0..path.len :0], .{ .ACCMODE = .RDONLY }, 0) catch return .{ .fd = -1, .priority = 0 };
        
        // Get device name using EVIOCGNAME
        var name_buf: [256]u8 = undefined;
        const EVIOCGNAME = IOC.make(IOC.READ, 'E', 0x06, 256);
        const rc = linux.syscall3(
            .ioctl,
            @as(usize, @bitCast(@as(isize, fd))),
            EVIOCGNAME,
            @intFromPtr(&name_buf)
        );
        
        if (posix.errno(rc) == .SUCCESS) {
            const name_len = @min(rc, name_buf.len - 1);
            const name = name_buf[0..name_len];
            
            // Skip our virtual mapper device
            if (std.mem.indexOf(u8, name, "Mapper") != null) {
                posix.close(fd);
                return .{ .fd = -1, .priority = 0 };
            }
            
            // "Wireless Steam Controller" is the gamepad interface (priority 2)
            if (std.mem.indexOf(u8, name, "Wireless Steam Controller") != null) {
                std.log.info("Found Steam Controller gamepad at {s} (name: {s})", .{ path, name });
                return .{ .fd = fd, .priority = 2 };
            }
            
            // "Valve Software Steam Controller" is the lizard mode interface (priority 1)
            if (std.mem.indexOf(u8, name, "Valve Software Steam Controller") != null) {
                std.log.debug("Found Steam Controller lizard mode at {s}", .{ path });
                return .{ .fd = fd, .priority = 1 };
            }
            
            // Generic "Steam Controller" match (priority 1)
            if (std.mem.indexOf(u8, name, "Steam Controller") != null) {
                std.log.debug("Found Steam Controller at {s} (name: {s})", .{ path, name });
                return .{ .fd = fd, .priority = 1 };
            }
        }
        
        posix.close(fd);
        return .{ .fd = -1, .priority = 0 };
    }
    
    fn tryOpenSteamController(path: []const u8) ?EvdevInputDevice {
        const result = checkSteamControllerDevice(path);
        if (result.priority >= 2) {
            // High priority device (gamepad interface)
            var device = EvdevInputDevice{
                .fd = result.fd,
                .path = undefined,
                .path_len = path.len,
            };
            @memcpy(device.path[0..path.len], path);
            return device;
        } else if (result.fd >= 0) {
            posix.close(result.fd);
        }
        return null;
    }
    
    /// Close the device
    pub fn close(self: *EvdevInputDevice) void {
        if (self.grabbed) {
            self.ungrab() catch {};
        }
        posix.close(self.fd);
    }
    
    /// Grab device exclusively (prevent other programs from reading)
    pub fn grab(self: *EvdevInputDevice) !void {
        var value: CInt = 1;
        const rc = linux.syscall3(
            .ioctl,
            @as(usize, @bitCast(@as(isize, self.fd))),
            EVIOC.GRAB,
            @intFromPtr(&value)
        );
        const err = posix.errno(rc);
        if (err != .SUCCESS) {
            return error.GrabFailed;
        }
        self.grabbed = true;
    }
    
    /// Release exclusive grab
    pub fn ungrab(self: *EvdevInputDevice) !void {
        var value: CInt = 0;
        const rc = linux.syscall3(
            .ioctl,
            @as(usize, @bitCast(@as(isize, self.fd))),
            EVIOC.GRAB,
            @intFromPtr(&value)
        );
        const err = posix.errno(rc);
        if (err != .SUCCESS) {
            return error.UngrabFailed;
        }
        self.grabbed = false;
    }
    
    /// Read input events (blocking or non-blocking depending on how file was opened)
    pub fn readEvents(self: *EvdevInputDevice, events: []InputEvent) !usize {
        const bytes = posix.read(self.fd, std.mem.sliceAsBytes(events)) catch |err| {
            return err;
        };
        return bytes / @sizeOf(InputEvent);
    }
    
    /// Get file descriptor for polling
    pub fn getFd(self: *EvdevInputDevice) posix.fd_t {
        return self.fd;
    }
    
    /// Get device path
    pub fn getPath(self: *EvdevInputDevice) []const u8 {
        return self.path[0..self.path_len];
    }
};

/// io_uring wrapper for async I/O
pub const IoUring = struct {
    ring: linux.IoUring,
    
    /// Check if io_uring is supported on this system
    pub fn isSupported() bool {
        // Try to initialize a minimal io_uring to check support
        var ring = linux.IoUring.init(4, 0) catch return false;
        ring.deinit();
        return true;
    }
    
    pub fn init(queue_depth: u16) !IoUring {
        const ring = linux.IoUring.init(queue_depth, 0) catch |err| {
            std.log.warn("io_uring initialization failed: {}", .{err});
            return err;
        };
        return .{ .ring = ring };
    }
    
    pub fn deinit(self: *IoUring) void {
        self.ring.deinit();
    }
    
    /// Submit a read operation
    pub fn submitRead(self: *IoUring, fd: posix.fd_t, buffer: []u8, user_data: u64) !void {
        _ = self.ring.read(user_data, fd, .{ .buffer = buffer }, 0) catch |err| {
            // If submission queue is full, submit and retry
            if (err == error.SubmissionQueueFull) {
                _ = try self.ring.submit();
                _ = try self.ring.read(user_data, fd, .{ .buffer = buffer }, 0);
            } else {
                return err;
            }
        };
    }
    
    /// Submit and wait for completions
    pub fn submitAndWait(self: *IoUring, wait_nr: u32) !u32 {
        return self.ring.submit_and_wait(wait_nr);
    }
    
    /// Get completion queue entry (returns null on signal interrupt for graceful shutdown)
    pub fn getCqe(self: *IoUring) !?linux.io_uring_cqe {
        return self.ring.copy_cqe() catch |err| {
            if (err == error.SignalInterrupt) {
                return null; // Signal received, allow caller to check shutdown flag
            }
            return err;
        };
    }
    
    /// Get file descriptor for epoll/select integration
    pub fn getFd(self: *IoUring) posix.fd_t {
        return self.ring.fd;
    }
};

/// Helper for ioctl calls (write direction)
fn ioctl(fd: posix.fd_t, request: u32, arg: usize) !void {
    const rc = linux.syscall3(.ioctl, @as(usize, @bitCast(@as(isize, fd))), request, arg);
    const err = posix.errno(rc);
    if (err != .SUCCESS) {
        return switch (err) {
            .BADF => error.BadFileDescriptor,
            .FAULT => error.BadAddress,
            .INVAL => error.InvalidArgument,
            .NOTTY => error.NotATerminal,
            .PERM => error.PermissionDenied,
            else => error.Unexpected,
        };
    }
}

/// Helper for ioctl calls (read direction)
fn ioctlRead(fd: posix.fd_t, request: u32, data: anytype) !void {
    const rc = linux.syscall3(.ioctl, @as(usize, @bitCast(@as(isize, fd))), request, @intFromPtr(data));
    const errno = posix.errno(rc);
    if (errno != .SUCCESS) {
        return switch (errno) {
            .BADF => error.BadFileDescriptor,
            .FAULT => error.BadAddress,
            .INVAL => error.InvalidArgument,
            .NOTTY => error.NotATerminal,
            .PERM => error.PermissionDenied,
            else => error.Unexpected,
        };
    }
}

/// Key name to scancode mapping (pre-computed lookup table)
pub const KeyMapping = struct {
    /// Lookup table for common key names
    const key_map = std.StaticStringMap(u16).initComptime(.{
        .{ "Escape", KEY.ESC },
        .{ "Esc", KEY.ESC },
        .{ "1", KEY._1 },
        .{ "2", KEY._2 },
        .{ "3", KEY._3 },
        .{ "4", KEY._4 },
        .{ "5", KEY._5 },
        .{ "6", KEY._6 },
        .{ "7", KEY._7 },
        .{ "8", KEY._8 },
        .{ "9", KEY._9 },
        .{ "0", KEY._0 },
        .{ "Minus", KEY.MINUS },
        .{ "Equal", KEY.EQUAL },
        .{ "Backspace", KEY.BACKSPACE },
        .{ "Tab", KEY.TAB },
        .{ "Q", KEY.Q },
        .{ "W", KEY.W },
        .{ "E", KEY.E },
        .{ "R", KEY.R },
        .{ "T", KEY.T },
        .{ "Y", KEY.Y },
        .{ "U", KEY.U },
        .{ "I", KEY.I },
        .{ "O", KEY.O },
        .{ "P", KEY.P },
        .{ "LeftBrace", KEY.LEFTBRACE },
        .{ "RightBrace", KEY.RIGHTBRACE },
        .{ "Enter", KEY.ENTER },
        .{ "Return", KEY.ENTER },
        .{ "LeftCtrl", KEY.LEFTCTRL },
        .{ "LCtrl", KEY.LEFTCTRL },
        .{ "A", KEY.A },
        .{ "S", KEY.S },
        .{ "D", KEY.D },
        .{ "F", KEY.F },
        .{ "G", KEY.G },
        .{ "H", KEY.H },
        .{ "J", KEY.J },
        .{ "K", KEY.K },
        .{ "L", KEY.L },
        .{ "Semicolon", KEY.SEMICOLON },
        .{ "Apostrophe", KEY.APOSTROPHE },
        .{ "Grave", KEY.GRAVE },
        .{ "LeftShift", KEY.LEFTSHIFT },
        .{ "LShift", KEY.LEFTSHIFT },
        .{ "Shift", KEY.LEFTSHIFT },
        .{ "Backslash", KEY.BACKSLASH },
        .{ "Z", KEY.Z },
        .{ "X", KEY.X },
        .{ "C", KEY.C },
        .{ "V", KEY.V },
        .{ "B", KEY.B },
        .{ "N", KEY.N },
        .{ "M", KEY.M },
        .{ "Comma", KEY.COMMA },
        .{ "Dot", KEY.DOT },
        .{ "Period", KEY.DOT },
        .{ "Slash", KEY.SLASH },
        .{ "RightShift", KEY.RIGHTSHIFT },
        .{ "RShift", KEY.RIGHTSHIFT },
        .{ "LeftAlt", KEY.LEFTALT },
        .{ "LAlt", KEY.LEFTALT },
        .{ "Alt", KEY.LEFTALT },
        .{ "Space", KEY.SPACE },
        .{ "CapsLock", KEY.CAPSLOCK },
        .{ "F1", KEY.F1 },
        .{ "F2", KEY.F2 },
        .{ "F3", KEY.F3 },
        .{ "F4", KEY.F4 },
        .{ "F5", KEY.F5 },
        .{ "F6", KEY.F6 },
        .{ "F7", KEY.F7 },
        .{ "F8", KEY.F8 },
        .{ "F9", KEY.F9 },
        .{ "F10", KEY.F10 },
        .{ "F11", KEY.F11 },
        .{ "F12", KEY.F12 },
        .{ "NumLock", KEY.NUMLOCK },
        .{ "ScrollLock", KEY.SCROLLLOCK },
        .{ "RightCtrl", KEY.RIGHTCTRL },
        .{ "RCtrl", KEY.RIGHTCTRL },
        .{ "RightAlt", KEY.RIGHTALT },
        .{ "RAlt", KEY.RIGHTALT },
        .{ "Home", KEY.HOME },
        .{ "Up", KEY.UP },
        .{ "PageUp", KEY.PAGEUP },
        .{ "Left", KEY.LEFT },
        .{ "Right", KEY.RIGHT },
        .{ "End", KEY.END },
        .{ "Down", KEY.DOWN },
        .{ "PageDown", KEY.PAGEDOWN },
        .{ "Insert", KEY.INSERT },
        .{ "Delete", KEY.DELETE },
        .{ "Pause", KEY.PAUSE },
        // Mouse buttons as special names
        .{ "left_mouse", KEY.BTN_LEFT },
        .{ "right_mouse", KEY.BTN_RIGHT },
        .{ "middle_mouse", KEY.BTN_MIDDLE },
        .{ "LeftMouse", KEY.BTN_LEFT },
        .{ "RightMouse", KEY.BTN_RIGHT },
        .{ "MiddleMouse", KEY.BTN_MIDDLE },
    });
    
    /// Convert key name to scancode
    pub fn fromName(name: []const u8) ?u16 {
        if (name.len == 0) return null;
        
        // Check the lookup table first
        if (key_map.get(name)) |code| {
            return code;
        }
        
        // Try single character (case-insensitive for letters)
        if (name.len == 1) {
            const ch = name[0];
            if (ch >= 'a' and ch <= 'z') {
                return KEY.A + (ch - 'a');
            }
            if (ch >= 'A' and ch <= 'Z') {
                return KEY.A + (ch - 'A');
            }
        }
        
        return null;
    }
    
    /// Check if the key name refers to a mouse button
    pub fn isMouseButton(code: u16) bool {
        return code >= KEY.BTN_MOUSE and code <= KEY.BTN_EXTRA;
    }
};

test "key mapping" {
    try std.testing.expect(KeyMapping.fromName("W") == KEY.W);
    try std.testing.expect(KeyMapping.fromName("Space") == KEY.SPACE);
    try std.testing.expect(KeyMapping.fromName("LeftShift") == KEY.LEFTSHIFT);
    try std.testing.expect(KeyMapping.fromName("left_mouse") == KEY.BTN_LEFT);
    try std.testing.expect(KeyMapping.fromName("") == null);
}
