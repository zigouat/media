const std = @import("std");
const BitReader = @import("../../io.zig").BitReader;
const h264 = @import("../h264.zig");
const Sps = @import("sps.zig");
const Pps = @import("pps.zig");

const Slice = @This();
const ParameterSetReader = h264.ParameterSetReader;

// Table 7-6. The bitstream values 5..9 map to the same types and set `Flags.all_slices_same_type`.
pub const SliceType = enum(u3) {
    // Predictive: intra prediction, or inter prediction with at most one motion vector and reference index per block.
    p,
    // Bi-predictive: intra prediction, or inter prediction with at most two motion vectors and reference indices per block.
    b,
    // Intra: intra prediction only.
    i,
    // Switching P: like P, but with quantization of the prediction samples, so it can reconstruct
    // exactly the same samples as another SP or SI slice (stream switching). Extended profile only.
    sp,
    // Switching I: intra prediction only, with quantization of the prediction samples, so it can
    // reconstruct exactly the same samples as an SP slice. Extended profile only.
    si,
};

pub const Flags = packed struct(u8) {
    all_slices_same_type: bool = false,
    field_pic_flag: bool = false,
    bottom_field_flag: bool = false,
    _pad: u5 = 0,
};

// Must be below PicSizeInMbs (PicSizeInMbs / 2 with MBAFF), which needs the SPS.
first_mb_in_slice: u32,
slice_type: SliceType,
flags: Flags,
pic_parameter_set_id: u8,
// Only present when the SPS has separate_colour_plane_flag; 0 = Y, 1 = Cb, 2 = Cr.
colour_plane_id: u2,
frame_num: u16,
idr_pic_id: u16,
pic_order_cnt_lsb: u16,
// Only present with pic_order_cnt_type 0, PPS bottom_field_pic_order_in_frame_present_flag and a frame (not field).
delta_pic_order_cnt_bottom: i32,
// Only present with pic_order_cnt_type 1 and !delta_pic_order_always_zero_flag;
// [1] also needs bottom_field_pic_order_in_frame_present_flag and a frame.
delta_pic_order_cnt: [2]i32,

pub const Error = error{ParseError} || std.Io.Reader.Error;

pub fn getPpsId(nal: []const u8) Error!u8 {
    _ = try nalHeader(nal);
    var buffer: [16]u8 = undefined;
    var reader = ParameterSetReader.init(nal[1..], &buffer);
    var bit_reader = BitReader.init(&reader.interface);

    _ = try bit_reader.takeExpGolomb(u32);
    _ = try bit_reader.takeExpGolombInRange(u4, 0, 9);
    return bit_reader.takeExpGolombInRange(u8, 0, 255);
}

pub fn parse(nal: []const u8, pps: *const Pps, sps: *const Sps) Error!Slice {
    const nal_header = try nalHeader(nal);
    var buffer: [16]u8 = undefined;
    var reader = ParameterSetReader.init(nal[1..], &buffer);
    var bit_reader = BitReader.init(&reader.interface);

    var slice: Slice = undefined;
    slice.flags = .{};
    slice.first_mb_in_slice = try bit_reader.takeExpGolomb(u32);

    const slice_type = try bit_reader.takeExpGolombInRange(u4, 0, 9);
    slice.slice_type = @fromBackingInt(@as(u3, @intCast(slice_type % 5)));
    slice.flags.all_slices_same_type = slice_type >= 5;

    const idr = nal_header.nal_type == .idr;
    if (idr and slice.slice_type != .i and slice.slice_type != .si) return error.ParseError;

    slice.pic_parameter_set_id = try bit_reader.takeExpGolombInRange(u8, 0, 255);

    slice.colour_plane_id = 0;
    if (sps.flags.separate_colour_plane_flag) {
        slice.colour_plane_id = try bit_reader.takeBits(u2, 2);
        if (slice.colour_plane_id > 2) return error.ParseError;
    }

    slice.frame_num = try bit_reader.takeBits(u16, @as(usize, sps.log2_max_frame_num_minus4) + 4);

    if (!sps.flags.frame_mbs_only_flag) {
        slice.flags.field_pic_flag = try bit_reader.takeBit() == 1;
        if (slice.flags.field_pic_flag) slice.flags.bottom_field_flag = try bit_reader.takeBit() == 1;
    }

    slice.idr_pic_id = 0;
    if (idr) slice.idr_pic_id = try bit_reader.takeExpGolombInRange(u16, 0, 65535);

    const bottom_field_pic_order = pps.flags.bottom_field_pic_order_in_frame_present_flag and !slice.flags.field_pic_flag;
    const delta_min = -std.math.maxInt(i32);
    const delta_max = std.math.maxInt(i32);

    slice.pic_order_cnt_lsb = 0;
    slice.delta_pic_order_cnt_bottom = 0;
    if (sps.pic_order_cnt_type == 0) {
        slice.pic_order_cnt_lsb = try bit_reader.takeBits(u16, @as(usize, sps.log2_max_pic_order_cnt_lsb_minus4) + 4);
        if (bottom_field_pic_order) {
            slice.delta_pic_order_cnt_bottom = try bit_reader.takeExpGolombInRange(i32, delta_min, delta_max);
        }
    }

    slice.delta_pic_order_cnt = .{ 0, 0 };
    if (sps.pic_order_cnt_type == 1 and !sps.flags.delta_pic_order_always_zero_flag) {
        slice.delta_pic_order_cnt[0] = try bit_reader.takeExpGolombInRange(i32, delta_min, delta_max);
        if (bottom_field_pic_order) {
            slice.delta_pic_order_cnt[1] = try bit_reader.takeExpGolombInRange(i32, delta_min, delta_max);
        }
    }

    return slice;
}

// Only slices without partitioning (7.3.2.8); data partitions (types 2-4) are Extended profile only.
fn nalHeader(nal: []const u8) Error!h264.NalHeader {
    if (nal.len == 0) return error.EndOfStream;
    const header = h264.NalHeader.fromByte(nal[0]);
    if (header.nal_type != .non_idr and header.nal_type != .idr) return error.ParseError;
    return header;
}
