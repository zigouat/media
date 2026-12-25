const std = @import("std");
const IOCTL = std.os.linux.IOCTL;

pub const DeviceInfo = extern struct {
    driver: [15:0]u8,
    model: [31:0]u8,
    serial: [39:0]u8,
    bus_info: [31:0]u8,
    media_version: u32,
    hw_revision: u32,
    driver_version: u32,
    reserved: [31]u32,

    pub const init: DeviceInfo = std.mem.zeroes(DeviceInfo);
};

pub const Ioctl = enum(u32) {
    device_info = IOCTL.IOWR('|', 0x00, DeviceInfo),
    request_alloc = IOCTL.IOR('|', 0x05, i32),
    _,
};

pub fn ArgType(comptime request: Ioctl) type {
    return switch (request) {
        .device_info => DeviceInfo,
        .request_alloc => i32,
        _ => @compileError("unknown media ioctl"),
    };
}

pub const RequestIoctl = enum(u32) {
    queue = IOCTL.IO('|', 0x80),
    reinit = IOCTL.IO('|', 0x81),
    _,
};
