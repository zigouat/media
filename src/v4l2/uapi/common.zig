const std = @import("std");

pub const SelTarget = enum(u32) {
    crop = 0x0000,
    crop_default = 0x0001,
    crop_bounds = 0x0002,
    native_size = 0x0003,
    compose = 0x0100,
    compose_default = 0x0101,
    compose_bounds = 0x0102,
    compose_padded = 0x0103,
    _,

    pub const crop_active: SelTarget = .crop;
    pub const compose_active: SelTarget = .compose;
};

pub const SelFlags = packed struct(u32) {
    ge: bool = false,
    le: bool = false,
    keep_config: bool = false,
    _3: u29 = 0,
};

pub const Edid = extern struct {
    pad: u32,
    start_block: u32,
    blocks: u32,
    reserved: [5]u32,
    edid: ?[*]u8,

    pub const init: Edid = std.mem.zeroes(Edid);
};
