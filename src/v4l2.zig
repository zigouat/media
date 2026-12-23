const std = @import("std");

pub const uapi = @import("v4l2/uapi.zig");

pub const Capability = uapi.Capability;
pub const CapabilityFlags = uapi.CapabilityFlags;
pub const Ioctl = uapi.Ioctl;
pub const ArgType = uapi.ArgType;

pub const IoctlError = error{
    /// The ioctl is not supported by the device.
    Unsupported,
    /// The ioctl was called with an invalid argument.
    InvalidArgument,
    /// The ioctl was called on a device that is busy.
    Busy,
    /// The ioctl was called on a device that is not ready to accept the request.
    Again,
    /// The ioctl failed for an unknown reason.
    IoctlFailed,
};

pub fn ioctl(fd: std.os.linux.fd_t, comptime request: Ioctl, arg: ArgPtr(request)) IoctlError!void {
    const addr: usize = if (ArgPtr(request) == void) 0 else @intFromPtr(arg);
    while (true) {
        const rc = std.os.linux.ioctl(fd, @backingInt(request), addr);
        switch (std.os.linux.errno(rc)) {
            .SUCCESS => return,
            .INTR => continue,
            .NOTTY => return error.Unsupported,
            .INVAL => return error.InvalidArgument,
            .BUSY => return error.Busy,
            .AGAIN => return error.Again,
            else => return error.IoctlFailed,
        }
    }
}

fn ArgPtr(comptime request: Ioctl) type {
    const T = ArgType(request);
    return if (T == void) void else *T;
}

fn refAllTypes(comptime Namespace: type) void {
    inline for (@typeInfo(Namespace).@"struct".decl_names) |decl_name| {
        const value = @field(Namespace, decl_name);
        if (@TypeOf(value) == type) {
            _ = @sizeOf(value);
            switch (@typeInfo(value)) {
                .@"struct", .@"enum", .@"union" => @import("std").testing.refAllDecls(value),
                else => {},
            }
        }
    }
}

test {
    refAllTypes(uapi.videodev2);
    refAllTypes(uapi.pixfmt);
    refAllTypes(uapi.common);
    refAllTypes(uapi.controls);
    refAllTypes(uapi.codec);
    refAllTypes(uapi.media);
    std.testing.refAllDecls(uapi);
}
