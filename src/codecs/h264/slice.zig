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
    direct_spatial_mv_pred_flag: bool = false,
    num_ref_idx_active_override_flag: bool = false,
    _pad: u3 = 0,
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
delta_pic_order_cnt_bottom: i32,
delta_pic_order_cnt: [2]i32,
redundant_pic_cnt: u7,
// P, SP and B slices (l1: B only); the PPS defaults unless overridden. 0..15 for frames, 0..31 for fields.
num_ref_idx_l0_active_minus1: u5,
num_ref_idx_l1_active_minus1: u5,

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

    slice.redundant_pic_cnt = 0;
    if (pps.flags.redundant_pic_cnt_present_flag) {
        slice.redundant_pic_cnt = try bit_reader.takeExpGolombInRange(u7, 0, 127);
    }

    if (slice.slice_type == .b) {
        slice.flags.direct_spatial_mv_pred_flag = try bit_reader.takeBit() == 1;
    }

    slice.num_ref_idx_l0_active_minus1 = 0;
    slice.num_ref_idx_l1_active_minus1 = 0;
    if (slice.slice_type == .p or slice.slice_type == .sp or slice.slice_type == .b) {
        const max_ref_idx: u5 = if (slice.flags.field_pic_flag) 31 else 15;
        slice.num_ref_idx_l0_active_minus1 = @intCast(pps.num_ref_idx_l0_default_active_minus1);
        if (slice.slice_type == .b) slice.num_ref_idx_l1_active_minus1 = @intCast(pps.num_ref_idx_l1_default_active_minus1);

        slice.flags.num_ref_idx_active_override_flag = try bit_reader.takeBit() == 1;
        if (slice.flags.num_ref_idx_active_override_flag) {
            slice.num_ref_idx_l0_active_minus1 = try bit_reader.takeExpGolombInRange(u5, 0, 31);
            if (slice.slice_type == .b) {
                slice.num_ref_idx_l1_active_minus1 = try bit_reader.takeExpGolombInRange(u5, 0, 31);
            }
        }

        if (slice.num_ref_idx_l0_active_minus1 > max_ref_idx or slice.num_ref_idx_l1_active_minus1 > max_ref_idx) {
            return error.ParseError;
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

const testing = std.testing;

test "parse x264 slice headers" {
    const Case = struct { nal: []const u8, expected: Slice };

    // ffmpeg -f lavfi -i testsrc=size=320x240 -frames:v 12 -pix_fmt yuv420p -c:v libx264
    //   -x264-params slices=2:ref=4:bframes=3:b-adapt=0:b-pyramid=normal
    // Expected values from ffmpeg trace_headers; absent ref idx counts are the PPS defaults.
    const sps = try Sps.parse(&.{ 0x64, 0x00, 0x0D, 0xAC, 0xD9, 0x41, 0x41, 0xFB, 0x01, 0x10, 0x00, 0x00, 0x03, 0x00, 0x10, 0x00, 0x00, 0x03, 0x03, 0x20, 0xF1, 0x42, 0x99, 0x60 });
    const pps = try Pps.parse(&.{ 0xE9, 0x38, 0xF2, 0xC8, 0xB0 }, &sps);
    const cases = [_]Case{
        .{
            .nal = &.{ 0x65, 0x88, 0x84, 0x00, 0x3B, 0xFF, 0xFE, 0xF7, 0x4E, 0xBF, 0x02, 0x9B, 0x54, 0xC2, 0x2A, 0x02 },
            .expected = .{
                .pic_parameter_set_id = 0,
                .colour_plane_id = 0,
                .delta_pic_order_cnt = .{ 0, 0 },
                .redundant_pic_cnt = 0,
                .first_mb_in_slice = 0,
                .slice_type = .i,
                .flags = .{ .all_slices_same_type = true, .direct_spatial_mv_pred_flag = false, .num_ref_idx_active_override_flag = false },
                .frame_num = 0,
                .idr_pic_id = 0,
                .pic_order_cnt_lsb = 0,
                .delta_pic_order_cnt_bottom = 0,
                .num_ref_idx_l0_active_minus1 = 0,
                .num_ref_idx_l1_active_minus1 = 0,
            },
        },
        .{
            .nal = &.{ 0x65, 0x01, 0x42, 0x22, 0x10, 0x00, 0xEF, 0xFE, 0xF7, 0x4E, 0xBF, 0x02, 0x9B, 0x54, 0xAF, 0xDD },
            .expected = .{
                .pic_parameter_set_id = 0,
                .colour_plane_id = 0,
                .delta_pic_order_cnt = .{ 0, 0 },
                .redundant_pic_cnt = 0,
                .first_mb_in_slice = 160,
                .slice_type = .i,
                .flags = .{ .all_slices_same_type = true, .direct_spatial_mv_pred_flag = false, .num_ref_idx_active_override_flag = false },
                .frame_num = 0,
                .idr_pic_id = 0,
                .pic_order_cnt_lsb = 0,
                .delta_pic_order_cnt_bottom = 0,
                .num_ref_idx_l0_active_minus1 = 0,
                .num_ref_idx_l1_active_minus1 = 0,
            },
        },
        .{
            .nal = &.{ 0x41, 0x9A, 0x24, 0x6C, 0x43, 0x7F, 0xFE, 0xA7, 0x84, 0x9C, 0xF8, 0x4A, 0x20, 0x0D, 0xEF, 0x02 },
            .expected = .{
                .pic_parameter_set_id = 0,
                .colour_plane_id = 0,
                .delta_pic_order_cnt = .{ 0, 0 },
                .redundant_pic_cnt = 0,
                .first_mb_in_slice = 0,
                .slice_type = .p,
                .flags = .{ .all_slices_same_type = true, .direct_spatial_mv_pred_flag = false, .num_ref_idx_active_override_flag = true },
                .frame_num = 1,
                .idr_pic_id = 0,
                .pic_order_cnt_lsb = 8,
                .delta_pic_order_cnt_bottom = 0,
                .num_ref_idx_l0_active_minus1 = 0,
                .num_ref_idx_l1_active_minus1 = 0,
            },
        },
        .{
            .nal = &.{ 0x41, 0x01, 0x42, 0x68, 0x91, 0xB1, 0x0D, 0xFF, 0xFE, 0xA7, 0x84, 0x03, 0xA5, 0xA8, 0xCD, 0x47 },
            .expected = .{
                .pic_parameter_set_id = 0,
                .colour_plane_id = 0,
                .delta_pic_order_cnt = .{ 0, 0 },
                .redundant_pic_cnt = 0,
                .first_mb_in_slice = 160,
                .slice_type = .p,
                .flags = .{ .all_slices_same_type = true, .direct_spatial_mv_pred_flag = false, .num_ref_idx_active_override_flag = true },
                .frame_num = 1,
                .idr_pic_id = 0,
                .pic_order_cnt_lsb = 8,
                .delta_pic_order_cnt_bottom = 0,
                .num_ref_idx_l0_active_minus1 = 0,
                .num_ref_idx_l1_active_minus1 = 0,
            },
        },
        .{
            .nal = &.{ 0x41, 0x9E, 0x42, 0x78, 0x85, 0xFF, 0x09, 0x77, 0xDD, 0xE0, 0x3B, 0x59, 0x2A, 0x50, 0xB7, 0x41 },
            .expected = .{
                .pic_parameter_set_id = 0,
                .colour_plane_id = 0,
                .delta_pic_order_cnt = .{ 0, 0 },
                .redundant_pic_cnt = 0,
                .first_mb_in_slice = 0,
                .slice_type = .b,
                .flags = .{ .all_slices_same_type = true, .direct_spatial_mv_pred_flag = true, .num_ref_idx_active_override_flag = true },
                .frame_num = 2,
                .idr_pic_id = 0,
                .pic_order_cnt_lsb = 4,
                .delta_pic_order_cnt_bottom = 0,
                .num_ref_idx_l0_active_minus1 = 0,
                .num_ref_idx_l1_active_minus1 = 0,
            },
        },
        .{
            .nal = &.{ 0x41, 0x01, 0x42, 0x79, 0x09, 0xE2, 0x17, 0xFF, 0x06, 0xC1, 0xFC, 0xF8, 0xDC, 0x24, 0x1B, 0xF1 },
            .expected = .{
                .pic_parameter_set_id = 0,
                .colour_plane_id = 0,
                .delta_pic_order_cnt = .{ 0, 0 },
                .redundant_pic_cnt = 0,
                .first_mb_in_slice = 160,
                .slice_type = .b,
                .flags = .{ .all_slices_same_type = true, .direct_spatial_mv_pred_flag = true, .num_ref_idx_active_override_flag = true },
                .frame_num = 2,
                .idr_pic_id = 0,
                .pic_order_cnt_lsb = 4,
                .delta_pic_order_cnt_bottom = 0,
                .num_ref_idx_l0_active_minus1 = 0,
                .num_ref_idx_l1_active_minus1 = 0,
            },
        },
        .{
            .nal = &.{ 0x41, 0x9A, 0x68, 0x35, 0x08, 0x2D, 0x13, 0x29, 0x81, 0x0C, 0xFF, 0xFE, 0x9E, 0x10, 0x00, 0x7A },
            .expected = .{
                .pic_parameter_set_id = 0,
                .colour_plane_id = 0,
                .delta_pic_order_cnt = .{ 0, 0 },
                .redundant_pic_cnt = 0,
                .first_mb_in_slice = 0,
                .slice_type = .p,
                .flags = .{ .all_slices_same_type = true, .direct_spatial_mv_pred_flag = false, .num_ref_idx_active_override_flag = false },
                .frame_num = 3,
                .idr_pic_id = 0,
                .pic_order_cnt_lsb = 16,
                .delta_pic_order_cnt_bottom = 0,
                .num_ref_idx_l0_active_minus1 = 3,
                .num_ref_idx_l1_active_minus1 = 0,
            },
        },
        .{
            .nal = &.{ 0x41, 0x01, 0x42, 0x69, 0xA0, 0xD4, 0x20, 0xB4, 0x4C, 0xA6, 0x04, 0x33, 0xFF, 0xFE, 0x9E, 0x10 },
            .expected = .{
                .pic_parameter_set_id = 0,
                .colour_plane_id = 0,
                .delta_pic_order_cnt = .{ 0, 0 },
                .redundant_pic_cnt = 0,
                .first_mb_in_slice = 160,
                .slice_type = .p,
                .flags = .{ .all_slices_same_type = true, .direct_spatial_mv_pred_flag = false, .num_ref_idx_active_override_flag = false },
                .frame_num = 3,
                .idr_pic_id = 0,
                .pic_order_cnt_lsb = 16,
                .delta_pic_order_cnt_bottom = 0,
                .num_ref_idx_l0_active_minus1 = 3,
                .num_ref_idx_l1_active_minus1 = 0,
            },
        },
    };

    // Same source, interlaced (MBAFF): field_pic_flag is present and delta_pic_order_cnt_bottom is coded.
    // -flags +ildct+ilme -x264-params interlaced=1:tff=1
    const interlaced_sps = try Sps.parse(&.{ 0x64, 0x00, 0x15, 0xAC, 0xD9, 0x41, 0x41, 0x0F, 0xCB, 0x80, 0x88, 0x00, 0x00, 0x03, 0x00, 0x08, 0x00, 0x00, 0x03, 0x01, 0x90, 0xF8, 0xA1, 0x4C, 0xB0 });
    const interlaced_pps = try Pps.parse(&.{ 0xFB, 0xA3, 0xCB, 0x22, 0xC0 }, &interlaced_sps);
    const interlaced_cases = [_]Case{
        .{
            .nal = &.{ 0x65, 0x88, 0x82, 0x0B, 0x03, 0x3F, 0xF6, 0xF6, 0xEC, 0xBE, 0x05, 0x36, 0x14, 0xC8, 0x8C, 0xA7 },
            .expected = .{
                .pic_parameter_set_id = 0,
                .colour_plane_id = 0,
                .delta_pic_order_cnt = .{ 0, 0 },
                .redundant_pic_cnt = 0,
                .first_mb_in_slice = 0,
                .slice_type = .i,
                .flags = .{ .all_slices_same_type = true, .direct_spatial_mv_pred_flag = false, .num_ref_idx_active_override_flag = false },
                .frame_num = 0,
                .idr_pic_id = 0,
                .pic_order_cnt_lsb = 1,
                .delta_pic_order_cnt_bottom = -1,
                .num_ref_idx_l0_active_minus1 = 0,
                .num_ref_idx_l1_active_minus1 = 0,
            },
        },
        .{
            .nal = &.{ 0x41, 0x9A, 0x21, 0xDE, 0x42, 0xBF, 0xFE, 0xBD, 0x00, 0x15, 0x70, 0x1A, 0x27, 0x6C, 0xA0, 0xC4 },
            .expected = .{
                .pic_parameter_set_id = 0,
                .colour_plane_id = 0,
                .delta_pic_order_cnt = .{ 0, 0 },
                .redundant_pic_cnt = 0,
                .first_mb_in_slice = 0,
                .slice_type = .p,
                .flags = .{ .all_slices_same_type = true, .direct_spatial_mv_pred_flag = false, .num_ref_idx_active_override_flag = true },
                .frame_num = 1,
                .idr_pic_id = 0,
                .pic_order_cnt_lsb = 7,
                .delta_pic_order_cnt_bottom = -1,
                .num_ref_idx_l0_active_minus1 = 0,
                .num_ref_idx_l1_active_minus1 = 0,
            },
        },
        .{
            .nal = &.{ 0x41, 0x9E, 0x40, 0xDF, 0x88, 0x57, 0xFF, 0x01, 0x3C, 0xD7, 0x9E, 0xE3, 0xE4, 0x5D, 0x90, 0xA6 },
            .expected = .{
                .pic_parameter_set_id = 0,
                .colour_plane_id = 0,
                .delta_pic_order_cnt = .{ 0, 0 },
                .redundant_pic_cnt = 0,
                .first_mb_in_slice = 0,
                .slice_type = .b,
                .flags = .{ .all_slices_same_type = true, .direct_spatial_mv_pred_flag = true, .num_ref_idx_active_override_flag = true },
                .frame_num = 2,
                .idr_pic_id = 0,
                .pic_order_cnt_lsb = 3,
                .delta_pic_order_cnt_bottom = -1,
                .num_ref_idx_l0_active_minus1 = 0,
                .num_ref_idx_l1_active_minus1 = 0,
            },
        },
    };

    for (cases) |case| {
        try testing.expectEqual(0, try Slice.getPpsId(case.nal));
        try testing.expectEqualDeep(case.expected, try Slice.parse(case.nal, &pps, &sps));
    }

    for (interlaced_cases) |case| {
        try testing.expectEqualDeep(case.expected, try Slice.parse(case.nal, &interlaced_pps, &interlaced_sps));
    }
}

fn everyFieldParameterSets() !struct { Sps, Pps } {
    var sps = try Sps.parse(&.{ 0x64, 0x00, 0x0D, 0xAC, 0xD9, 0x41, 0x41, 0xFB, 0x01, 0x10, 0x00, 0x00, 0x03, 0x00, 0x10, 0x00, 0x00, 0x03, 0x03, 0x20, 0xF1, 0x42, 0x99, 0x60 });
    sps.flags.separate_colour_plane_flag = true;
    sps.flags.frame_mbs_only_flag = false;
    sps.flags.delta_pic_order_always_zero_flag = false;
    sps.log2_max_frame_num_minus4 = 12;
    sps.pic_order_cnt_type = 1;
    var pps = try Pps.parse(&.{ 0xE9, 0x38, 0xF2, 0xC8, 0xB0 }, &sps);
    pps.flags.redundant_pic_cnt_present_flag = true;
    pps.flags.bottom_field_pic_order_in_frame_present_flag = true;
    return .{ sps, pps };
}

test "parse slice header with every field" {
    const sps, const pps = try everyFieldParameterSets();
    // B slice in a bottom field: first_mb 3, slice_type 6, pps 0, colour_plane_id 2, frame_num 0xBEEF (16 bits),
    // field_pic_flag 1, bottom_field_flag 1, delta_pic_order_cnt[0] -3 ([1] is absent in a field),
    // redundant_pic_cnt 5, direct_spatial_mv_pred_flag 0, override 1, l0 20, l1 25 (above 15 is allowed in a field).
    const slice = try Slice.parse(&.{ 0x01, 0x21, 0xF5, 0xF7, 0x7E, 0x73, 0x21, 0x50, 0xD4 }, &pps, &sps);

    try testing.expectEqualDeep(Slice{
        .first_mb_in_slice = 3,
        .slice_type = .b,
        .flags = .{
            .all_slices_same_type = true,
            .field_pic_flag = true,
            .bottom_field_flag = true,
            .num_ref_idx_active_override_flag = true,
        },
        .pic_parameter_set_id = 0,
        .colour_plane_id = 2,
        .frame_num = 0xBEEF,
        .idr_pic_id = 0,
        .pic_order_cnt_lsb = 0,
        .delta_pic_order_cnt_bottom = 0,
        .delta_pic_order_cnt = .{ -3, 0 },
        .redundant_pic_cnt = 5,
        .num_ref_idx_l0_active_minus1 = 20,
        .num_ref_idx_l1_active_minus1 = 25,
    }, slice);
}

test "invalid slice headers" {
    const sps, const pps = try everyFieldParameterSets();
    const nals = [_][]const u8{
        // slice_type 10
        &.{ 0x41, 0x8B, 0xC0 },
        // P slice in an IDR
        &.{ 0x65, 0x9B },
        // data partition A
        &.{ 0x42, 0x9B },
        // colour_plane_id 3
        &.{ 0x41, 0x88, 0xE0, 0x00, 0x08 },
        // num_ref_idx_l0_active_minus1 16 in a frame
        &.{ 0x41, 0x9A, 0x00, 0x00, 0x3C, 0x23 },
    };
    for (nals) |nal| try testing.expectError(error.ParseError, Slice.parse(nal, &pps, &sps));
}
