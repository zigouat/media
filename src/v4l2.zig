const std = @import("std");
const linux = std.os.linux;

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
    /// The ioctl was called on a device that is not ready to accept the request. (applicable to non-blocking ioctls)
    ///
    /// e.g. Dequeueing a capture buffer when none are available.
    Again,
    Pipe,
    /// The ioctl failed for an unknown reason.
    IoctlFailed,
};

pub fn ioctl(fd: linux.fd_t, comptime request: Ioctl, arg: ArgPtr(request)) IoctlError!void {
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
            .PIPE => return error.Pipe,
            else => return error.IoctlFailed,
        }
    }
}

pub fn queryCapabilities(fd: linux.fd_t) IoctlError!Capability {
    var cap: Capability = undefined;
    try ioctl(fd, .querycap, &cap);
    return cap;
}

pub const FormatIterator = struct {
    fd: linux.fd_t,
    buf_type: uapi.BufType,
    index: u32,

    pub fn init(fd: linux.fd_t, buf_type: uapi.BufType) FormatIterator {
        return FormatIterator{ .fd = fd, .buf_type = buf_type, .index = 0 };
    }

    pub fn next(it: *FormatIterator) IoctlError!?uapi.FmtDesc {
        var desc: uapi.FmtDesc = .init;
        desc.index = it.index;
        desc.type = it.buf_type;

        ioctl(it.fd, .enum_fmt, &desc) catch |err| switch (err) {
            error.InvalidArgument => return null,
            else => return err,
        };

        it.index += 1;
        return desc;
    }
};

pub const FrameSizeIterator = struct {
    fd: linux.fd_t,
    pixelformat: uapi.PixelFormat,
    index: u32,

    pub fn init(fd: linux.fd_t, pixelformat: uapi.PixelFormat) FrameSizeIterator {
        return FrameSizeIterator{ .fd = fd, .pixelformat = pixelformat, .index = 0 };
    }

    pub fn next(it: *FrameSizeIterator) IoctlError!?uapi.FrmsizeEnum {
        var desc: uapi.FrmsizeEnum = .init;
        desc.index = it.index;
        desc.pixel_format = it.pixelformat;

        ioctl(it.fd, .enum_framesizes, &desc) catch |err| switch (err) {
            error.InvalidArgument => return null,
            else => return err,
        };

        it.index += 1;
        return desc;
    }
};

pub const FrameIntervalIterator = struct {
    fd: linux.fd_t,
    pixelformat: uapi.PixelFormat,
    width: u32,
    height: u32,
    index: u32,

    pub fn init(fd: linux.fd_t, pixelformat: uapi.PixelFormat, width: u32, height: u32) FrameIntervalIterator {
        return FrameIntervalIterator{ .fd = fd, .pixelformat = pixelformat, .width = width, .height = height, .index = 0 };
    }

    pub fn next(it: *FrameIntervalIterator) IoctlError!?uapi.FrmivalEnum {
        var desc: uapi.FrmivalEnum = .init;
        desc.index = it.index;
        desc.pixel_format = it.pixelformat;
        desc.width = it.width;
        desc.height = it.height;

        ioctl(it.fd, .enum_frameintervals, &desc) catch |err| switch (err) {
            error.InvalidArgument => return null,
            else => return err,
        };

        it.index += 1;
        return desc;
    }
};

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
