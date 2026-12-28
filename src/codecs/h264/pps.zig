const std = @import("std");
const BitReader = @import("../../io.zig").BitReader;
const h264 = @import("../h264.zig");
const Sps = @import("sps.zig");

const Pps = @This();
const ParameterSetReader = h264.ParameterSetReader;
const ScalingLists = Sps.ScalingLists;

pub const Flags = packed struct(u8) {
    transform_8x8_mode_flag: bool = false,
    redundant_pic_cnt_present_flag: bool = false,
    constrained_intra_pred_flag: bool = false,
    deblocking_filter_control_present_flag: bool = false,
    weighted_pred_flag: bool = false,
    bottom_field_pic_order_in_frame_present_flag: bool = false,
    entropy_coding_mode_flag: bool = false,
    pic_scaling_matrix_present_flag: bool = false,
};

pub const WeightedBipredIdc = enum(u2) { default, explicit, implicit };

pub const SliceGroupMapType = enum(u3) {
    interleaved,
    dispersed,
    foreground_with_left_over,
    box_out,
    raster_scan,
    wipe,
    explicit,
    not_present,
};

pub const SliceGroups = union(SliceGroupMapType) {
    interleaved: Interleaved,
    dispersed: void,
    foreground_with_left_over: ForegroundWithLeftOver,
    box_out: Changing,
    raster_scan: Changing,
    wipe: Changing,
    explicit: Explicit,
    not_present: void,

    pub const max_slice_groups = 8;

    pub const Interleaved = struct {
        run_length_minus1: [max_slice_groups]u32,
    };

    pub const ForegroundWithLeftOver = struct {
        top_left: [max_slice_groups - 1]u32,
        bottom_right: [max_slice_groups - 1]u32,
    };

    pub const Changing = struct {
        slice_group_change_direction_flag: bool,
        slice_group_change_rate_minus1: u32,
    };

    // slice_group_id[i] has one entry per map unit; it is consumed but not stored.
    pub const Explicit = struct {
        pic_size_in_map_units_minus1: u32,
    };
};

pic_parameter_set_id: u8,
seq_parameter_set_id: u8,
flags: Flags,
num_slice_groups_minus1: u3,
slice_groups: SliceGroups,
num_ref_idx_l0_default_active_minus1: u8,
num_ref_idx_l1_default_active_minus1: u8,
weighted_bipred_idc: WeightedBipredIdc,
pic_init_qp_minus26: i8,
pic_init_qs_minus26: i8,
chroma_qp_index_offset: i8,
second_chroma_qp_index_offset: i8,
scaling_lists: ScalingLists,

pub const Error = error{ ParseError, SpsMismatch } || std.Io.Reader.Error;

pub fn getSpsId(data: []const u8) Error!u8 {
    var reader = std.Io.Reader.fixed(data);
    var bit_reader = BitReader.init(&reader);

    _ = try bit_reader.takeExpGolombInRange(u8, 0, 255);
    return bit_reader.takeExpGolombInRange(u8, 0, 31);
}

pub fn getSpsAndPpsId(data: []const u8) Error!struct { u8, u8 } {
    var reader = std.Io.Reader.fixed(data);
    var bit_reader = BitReader.init(&reader);

    const pps_id = try bit_reader.takeExpGolombInRange(u8, 0, 255);
    const sps_id = try bit_reader.takeExpGolombInRange(u8, 0, 31);
    return .{ sps_id, pps_id };
}

pub fn parse(data: []const u8, sps: *const Sps) Error!Pps {
    var buffer: [16]u8 = undefined;
    // moreRbspData() needs the stop bit in the last byte.
    var reader = ParameterSetReader.init(std.mem.trimEnd(u8, data, &.{0}), &buffer);
    var bit_reader = BitReader.init(&reader.interface);

    var pps: Pps = undefined;
    pps.flags = .{};
    pps.pic_parameter_set_id = try bit_reader.takeExpGolombInRange(u8, 0, 255);
    pps.seq_parameter_set_id = try bit_reader.takeExpGolombInRange(u8, 0, 31);
    if (pps.seq_parameter_set_id != sps.seq_parameter_set_id) return error.SpsMismatch;
    pps.flags.entropy_coding_mode_flag = try bit_reader.takeBit() == 1;
    pps.flags.bottom_field_pic_order_in_frame_present_flag = try bit_reader.takeBit() == 1;
    pps.num_slice_groups_minus1 = try bit_reader.takeExpGolombInRange(u3, 0, 7);
    pps.slice_groups = try parseSliceGroups(&bit_reader, pps.num_slice_groups_minus1);
    pps.num_ref_idx_l0_default_active_minus1 = try bit_reader.takeExpGolombInRange(u8, 0, 31);
    pps.num_ref_idx_l1_default_active_minus1 = try bit_reader.takeExpGolombInRange(u8, 0, 31);
    pps.flags.weighted_pred_flag = try bit_reader.takeBit() == 1;
    const weighted_bipred_idc = try bit_reader.takeBits(u2, 2);
    if (weighted_bipred_idc > 2) return error.ParseError;
    pps.weighted_bipred_idc = @fromBackingInt(weighted_bipred_idc);

    const pic_init_qp_minus26 = try bit_reader.takeExpGolomb(i32);
    const qp_bd_offset_y: i32 = 6 * @as(i32, sps.bit_depth_luma_minus8);
    if (pic_init_qp_minus26 < -(26 + qp_bd_offset_y) or pic_init_qp_minus26 > 25) return error.ParseError;
    pps.pic_init_qp_minus26 = @intCast(pic_init_qp_minus26);
    pps.pic_init_qs_minus26 = try bit_reader.takeExpGolombInRange(i8, -26, 25);
    pps.chroma_qp_index_offset = try bit_reader.takeExpGolombInRange(i8, -12, 12);
    pps.flags.deblocking_filter_control_present_flag = try bit_reader.takeBit() == 1;
    pps.flags.constrained_intra_pred_flag = try bit_reader.takeBit() == 1;
    pps.flags.redundant_pic_cnt_present_flag = try bit_reader.takeBit() == 1;

    pps.second_chroma_qp_index_offset = pps.chroma_qp_index_offset;
    pps.scaling_lists = sps.scaling_lists;
    if (bit_reader.moreRbspData()) {
        pps.flags.transform_8x8_mode_flag = try bit_reader.takeBit() == 1;
        pps.flags.pic_scaling_matrix_present_flag = try bit_reader.takeBit() == 1;
        if (pps.flags.pic_scaling_matrix_present_flag) {
            const lists_8x8: usize = if (sps.chroma_format_idc != .yuv444) 2 else 6;
            const count = 6 + if (pps.flags.transform_8x8_mode_flag) lists_8x8 else 0;
            const fall_back = if (sps.flags.seq_scaling_matrix_present_flag) &sps.scaling_lists else &ScalingLists.default;
            pps.scaling_lists.scaling_list_present_mask = 0;
            pps.scaling_lists.use_default_scaling_matrix_mask = 0;
            try pps.scaling_lists.parse(&bit_reader, count, fall_back);
        }
        pps.second_chroma_qp_index_offset = try bit_reader.takeExpGolombInRange(i8, -12, 12);
    }

    return pps;
}

fn parseSliceGroups(reader: *BitReader, num_slice_groups_minus1: u3) !SliceGroups {
    if (num_slice_groups_minus1 == 0) return .not_present;

    const map_type = try reader.takeExpGolombInRange(u3, 0, 6);
    const num_slice_groups: usize = @as(usize, num_slice_groups_minus1) + 1;
    const tag: SliceGroupMapType = @fromBackingInt(map_type);
    switch (tag) {
        .interleaved => {
            var groups: SliceGroups.Interleaved = .{ .run_length_minus1 = @splat(0) };
            for (groups.run_length_minus1[0..num_slice_groups]) |*run_length| {
                run_length.* = try reader.takeExpGolomb(u32);
            }
            return .{ .interleaved = groups };
        },
        .dispersed => return .dispersed,
        .foreground_with_left_over => {
            var groups: SliceGroups.ForegroundWithLeftOver = .{ .top_left = @splat(0), .bottom_right = @splat(0) };
            for (0..num_slice_groups_minus1) |i| {
                groups.top_left[i] = try reader.takeExpGolomb(u32);
                groups.bottom_right[i] = try reader.takeExpGolomb(u32);
            }
            return .{ .foreground_with_left_over = groups };
        },
        .box_out, .raster_scan, .wipe => {
            if (num_slice_groups_minus1 != 1) return error.ParseError;
            const changing: SliceGroups.Changing = .{
                .slice_group_change_direction_flag = try reader.takeBit() == 1,
                .slice_group_change_rate_minus1 = try reader.takeExpGolomb(u32),
            };
            return switch (tag) {
                .box_out => .{ .box_out = changing },
                .raster_scan => .{ .raster_scan = changing },
                else => .{ .wipe = changing },
            };
        },
        .explicit => {
            const pic_size_in_map_units_minus1 = try reader.takeExpGolomb(u32);
            const id_bits = std.math.log2_int_ceil(usize, num_slice_groups);
            const pic_size_in_map_units: u64 = @as(u64, pic_size_in_map_units_minus1) + 1;
            var i: u64 = 0;
            while (i < pic_size_in_map_units) : (i += 1) {
                _ = try reader.takeBits(u3, id_bits);
            }
            return .{ .explicit = .{ .pic_size_in_map_units_minus1 = pic_size_in_map_units_minus1 } };
        },
        .not_present => unreachable,
    }
}

const testing = std.testing;

fn testSps(chroma_format_idc: h264.ChromaFormatIdc, bit_depth_luma_minus8: u8) Sps {
    return .{
        .profile_idc = .high,
        .constraint_set_flags = @fromBackingInt(0),
        .level_idc = .@"4",
        .seq_parameter_set_id = 0,
        .chroma_format_idc = chroma_format_idc,
        .bit_depth_luma_minus8 = bit_depth_luma_minus8,
        .log2_max_frame_num_minus4 = 0,
        .pic_order_cnt_type = 0,
        .max_num_ref_frames = 0,
        .pic_width_in_mbs_minus1 = 0,
        .pic_height_in_map_units_minus1 = 0,
    };
}

fn bitsToBytes(comptime bits: []const u8) [@divCeil(bits.len, 8)]u8 {
    var data: [@divCeil(bits.len, 8)]u8 = @splat(0);
    for (bits, 0..) |bit, i| {
        if (bit == '1') data[i / 8] |= @as(u8, 0x80) >> @intCast(i % 8);
    }
    return data;
}

test "parse x264 PPS" {
    // ffmpeg -f lavfi -i testsrc -pix_fmt yuv420p -c:v libx264
    const sps = try Sps.parse(&.{ 0x64, 0x00, 0x0D, 0xAC, 0xD9, 0x41, 0x41, 0xFB, 0x01, 0x10, 0x00, 0x00, 0x03, 0x00, 0x10, 0x00, 0x00, 0x03, 0x03, 0x20, 0xF1, 0x42, 0x99, 0x60 });
    const data = [_]u8{ 0xEB, 0xE3, 0xCB, 0x22, 0xC0 };
    try testing.expectEqual(0, try Pps.getSpsId(&data));
    const pps = try Pps.parse(&data, &sps);

    try testing.expectEqual(0, pps.pic_parameter_set_id);
    try testing.expectEqual(0, pps.seq_parameter_set_id);
    try testing.expectEqual(0, pps.num_slice_groups_minus1);
    try testing.expectEqual(.not_present, std.meta.activeTag(pps.slice_groups));
    try testing.expectEqual(2, pps.num_ref_idx_l0_default_active_minus1);
    try testing.expectEqual(0, pps.num_ref_idx_l1_default_active_minus1);
    try testing.expectEqual(.implicit, pps.weighted_bipred_idc);
    try testing.expectEqual(-3, pps.pic_init_qp_minus26);
    try testing.expectEqual(0, pps.pic_init_qs_minus26);
    try testing.expectEqual(-2, pps.chroma_qp_index_offset);
    try testing.expectEqual(-2, pps.second_chroma_qp_index_offset);
    try testing.expectEqual(Flags{
        .transform_8x8_mode_flag = true,
        .entropy_coding_mode_flag = true,
        .weighted_pred_flag = true,
        .deblocking_filter_control_present_flag = true,
    }, pps.flags);
    try testing.expectEqual(ScalingLists.flat, pps.scaling_lists);
}

test "second_chroma_qp_index_offset is inferred without more RBSP data" {
    // ffmpeg -f lavfi -i testsrc -c:v libx264 -x264-params weightb=1:weightp=2:chroma-qp-offset=-2 (4:4:4)
    const sps = try Sps.parse(&.{ 0xF4, 0x00, 0x0D, 0x91, 0x9B, 0x28, 0x28, 0x3F, 0x60, 0x22, 0x00, 0x00, 0x03, 0x00, 0x02, 0x00, 0x00, 0x03, 0x00, 0x64, 0x1E, 0x28, 0x53, 0x2C });
    // Trailing zero bytes after the stop bit, enough to push it out of moreRbspData's 64-bit window.
    const pps = try Pps.parse(&([_]u8{ 0xEB, 0xE3, 0xC9, 0x20 } ++ @as([8]u8, @splat(0))), &sps);

    try testing.expectEqual(2, pps.chroma_qp_index_offset);
    try testing.expectEqual(2, pps.second_chroma_qp_index_offset);
    try testing.expect(!pps.flags.transform_8x8_mode_flag);
    try testing.expect(!pps.flags.pic_scaling_matrix_present_flag);
}

test "PPS scaling lists fall back to the SPS lists (rule B)" {
    // JVT conformance FRExt2_Panasonic; expected lists rebuilt from ffmpeg trace_headers.
    const sps = try Sps.parse(&.{
        0x64, 0x00, 0x15, 0xAD, 0x94, 0x64, 0x76, 0x3B, 0x8A, 0xC4, 0x44, 0x4A, 0x32, 0x39, 0x31, 0xDC, 0x52, 0x62, 0x22, 0xA5, 0x1C, 0xC7,
        0x34, 0x10, 0x69, 0x0A, 0x2A, 0x32, 0x35, 0x08, 0x8A, 0xCD, 0xCD, 0x9A, 0x6A, 0x14, 0xC4, 0x24, 0x29, 0xB6, 0x64, 0x88, 0xCD, 0x42,
        0x22, 0x93, 0x37, 0x32, 0x66, 0x88, 0xA3, 0x48, 0xD1, 0x39, 0x3D, 0x7C, 0x9F, 0xAF, 0xE4, 0xFD, 0x7C, 0x9E, 0xB9, 0x35, 0x24, 0xA2,
        0x26, 0x68, 0xDC, 0xDE, 0x2B, 0xE4, 0xFC, 0x9F, 0xCD, 0xF9, 0x3E, 0x4F, 0x27, 0x26, 0x69, 0x0B, 0x66, 0x05, 0x84, 0xB2,
    });

    {
        // Lists 1, 4 absent (copy previous), 7 absent (SPS list).
        const pps = try Pps.parse(&.{
            0xCB, 0x60, 0x16, 0x63, 0x98, 0x26, 0x86, 0x0B, 0x10, 0x2C, 0xA1, 0x41, 0x6C, 0xA2, 0x07, 0xAC, 0x8C, 0x51, 0x47, 0x9C, 0x2C, 0x3D,
            0x89, 0x8E, 0x38, 0x4C, 0x20, 0x74, 0x74, 0xB3, 0x96, 0x75, 0x14, 0xA5, 0x08, 0x04, 0xD9, 0x87, 0x0B, 0x20, 0x46, 0x08, 0x86, 0xC2,
            0xBB, 0xEF, 0xDF, 0xDF, 0xEF, 0xF9, 0xD3, 0x6C,
        }, &sps);
        const lists = &pps.scaling_lists;

        try testing.expect(pps.flags.pic_scaling_matrix_present_flag and pps.flags.transform_8x8_mode_flag);
        try testing.expectEqual(22, pps.pic_init_qp_minus26);
        try testing.expectEqual(0, pps.second_chroma_qp_index_offset);
        try testing.expectEqual(0b0110_1101, lists.scaling_list_present_mask);
        try testing.expectEqual(0, lists.use_default_scaling_matrix_mask);
        try testing.expectEqual([16]u8{ 11, 2, 3, 9, 4, 8, 3, 1, 11, 6, 5, 3, 7, 7, 7, 7 }, lists.scaling_list_4x4[0]);
        try testing.expectEqual(lists.scaling_list_4x4[0], lists.scaling_list_4x4[1]);
        try testing.expectEqual([16]u8{ 15, 12, 3, 11, 8, 9, 6, 7, 8, 8, 8, 5, 3, 3, 3, 3 }, lists.scaling_list_4x4[3]);
        try testing.expectEqual(lists.scaling_list_4x4[3], lists.scaling_list_4x4[4]);
        try testing.expectEqual([16]u8{ 9, 7, 5, 3, 11, 2, 1, 4, 11, 6, 8, 8, 8, 8, 8, 8 }, lists.scaling_list_4x4[5]);
        try testing.expectEqualSlices(u8, &.{ 6, 10, 10, 13, 12, 13, 16, 16 }, lists.scaling_list_8x8[1][0..8]);
        try testing.expectEqual(sps.scaling_lists.scaling_list_8x8[1], lists.scaling_list_8x8[1]);
    }

    {
        // Lists 0, 3 absent (SPS lists), 2, 5 absent (copy previous).
        const pps = try Pps.parse(&.{
            0xCB, 0x80, 0x59, 0x8D, 0x67, 0x23, 0x08, 0x0D, 0x39, 0x04, 0x90, 0xE1, 0xC0, 0xCB, 0x20, 0xE2, 0x21, 0xAB, 0x20, 0x4D, 0x96, 0x20,
            0xA5, 0x32, 0x12, 0x82, 0x21, 0xB0, 0xAE, 0xFB, 0xF7, 0xF7, 0xFB, 0xFE, 0x74, 0xDC, 0x16, 0x07, 0xF9, 0x32, 0xC3, 0x24, 0x35, 0x0F,
            0x1D, 0x8D, 0xE5, 0xAB, 0xD3, 0xFF, 0xBC,
        }, &sps);
        const lists = &pps.scaling_lists;

        try testing.expectEqual(0b1101_0010, lists.scaling_list_present_mask);
        try testing.expectEqual([16]u8{ 6, 12, 12, 19, 19, 19, 26, 26, 26, 26, 31, 31, 31, 35, 35, 39 }, lists.scaling_list_4x4[0]);
        try testing.expectEqual(sps.scaling_lists.scaling_list_4x4[0], lists.scaling_list_4x4[0]);
        try testing.expectEqual([16]u8{ 7, 4, 6, 5, 13, 7, 4, 6, 2, 4, 1, 15, 3, 2, 4, 11 }, lists.scaling_list_4x4[1]);
        try testing.expectEqual(lists.scaling_list_4x4[1], lists.scaling_list_4x4[2]);
        try testing.expectEqual([16]u8{ 9, 13, 13, 18, 18, 18, 21, 21, 21, 21, 24, 24, 24, 27, 27, 30 }, lists.scaling_list_4x4[3]);
        try testing.expectEqual(sps.scaling_lists.scaling_list_4x4[3], lists.scaling_list_4x4[3]);
        try testing.expectEqual([16]u8{ 12, 11, 12, 12, 11, 13, 4, 3, 1, 1, 5, 3, 1, 4, 5, 1 }, lists.scaling_list_4x4[4]);
        try testing.expectEqual(lists.scaling_list_4x4[4], lists.scaling_list_4x4[5]);
        try testing.expectEqualSlices(u8, &.{ 30, 15, 15, 15, 15, 17, 17, 17 }, lists.scaling_list_8x8[1][0..8]);
    }
}

test "PPS scaling lists use the defaults (rule A) and 4:4:4 reads 12 lists" {
    const sps = testSps(.yuv444, 0);
    // pps 0, sps 0, flags 00, groups-1 0, l0 0, l1 0, weighted 0 00, qp 0, qs 0, cqp 0, flags 000,
    // transform_8x8 1, pic_scaling_matrix 1, list 0 absent, list 1 delta -8, lists 2-11 absent,
    // second_chroma_qp_index_offset 5, stop bit.
    const data = bitsToBytes("1" ++ "1" ++ "00" ++ "1" ++ "1" ++ "1" ++ "0" ++ "00" ++ "1" ++ "1" ++ "1" ++ "000" ++ "1" ++ "1" ++
        "0" ++ "1" ++ "000010001" ++ "0000000000" ++ "0001010" ++ "1");
    const pps = try Pps.parse(&data, &sps);

    var expected = ScalingLists.default;
    expected.scaling_list_present_mask = 0b10;
    expected.use_default_scaling_matrix_mask = 0b10;
    try testing.expectEqualDeep(expected, pps.scaling_lists);
    try testing.expectEqual(5, pps.second_chroma_qp_index_offset);
}

test "getSpsId" {
    // pps 3, sps 5
    try testing.expectEqual(5, try Pps.getSpsId(&bitsToBytes("00100" ++ "00110")));
    try testing.expectError(error.ParseError, Pps.getSpsId(&bitsToBytes("1" ++ "00000100001")));

    const sps = testSps(.yuv420, 0);
    try testing.expectError(error.SpsMismatch, Pps.parse(&bitsToBytes("00100" ++ "00110"), &sps));
}

test "parse slice groups" {
    const sps = testSps(.yuv420, 0);
    // The fields after the slice groups: l0 0, l1 0, weighted_pred 0, bipred 00, qp 0, qs 0, cqp 0, flags 000, stop bit.
    const tail = "1" ++ "1" ++ "0" ++ "00" ++ "1" ++ "1" ++ "1" ++ "000" ++ "1";
    const cases = [_]struct { bits: []const u8, expected: SliceGroups }{
        // pps 1, sps 0, flags 00, groups-1 = 2, type 0, runs 0, 1, 2
        .{ .bits = "010" ++ "1" ++ "00" ++ "011" ++ "1" ++ "1" ++ "010" ++ "011", .expected = .{ .interleaved = .{ .run_length_minus1 = .{ 0, 1, 2, 0, 0, 0, 0, 0 } } } },
        // pps 0, sps 0, flags 00, groups-1 = 1, type 1
        .{ .bits = "1" ++ "1" ++ "00" ++ "010" ++ "010", .expected = .dispersed },
        // groups-1 = 1, type 2, top_left 3, bottom_right 4
        .{ .bits = "1" ++ "1" ++ "00" ++ "010" ++ "011" ++ "00100" ++ "00101", .expected = .{ .foreground_with_left_over = .{ .top_left = .{ 3, 0, 0, 0, 0, 0, 0 }, .bottom_right = .{ 4, 0, 0, 0, 0, 0, 0 } } } },
        // groups-1 = 1, type 3, direction 1, rate-1 = 2
        .{ .bits = "1" ++ "1" ++ "00" ++ "010" ++ "00100" ++ "1" ++ "011", .expected = .{ .box_out = .{ .slice_group_change_direction_flag = true, .slice_group_change_rate_minus1 = 2 } } },
        // groups-1 = 1, type 4, direction 0, rate-1 = 0
        .{ .bits = "1" ++ "1" ++ "00" ++ "010" ++ "00101" ++ "0" ++ "1", .expected = .{ .raster_scan = .{ .slice_group_change_direction_flag = false, .slice_group_change_rate_minus1 = 0 } } },
        // groups-1 = 1, type 5, direction 1, rate-1 = 1
        .{ .bits = "1" ++ "1" ++ "00" ++ "010" ++ "00110" ++ "1" ++ "010", .expected = .{ .wipe = .{ .slice_group_change_direction_flag = true, .slice_group_change_rate_minus1 = 1 } } },
        // groups-1 = 2 (2-bit ids), type 6, map units-1 = 2, ids 00 01 10
        .{ .bits = "1" ++ "1" ++ "00" ++ "011" ++ "00111" ++ "011" ++ "00" ++ "01" ++ "10", .expected = .{ .explicit = .{ .pic_size_in_map_units_minus1 = 2 } } },
    };

    inline for (cases) |case| {
        var data: [16]u8 = @splat(0);
        const bits = case.bits ++ tail;
        for (bits, 0..) |bit, i| {
            if (bit == '1') data[i / 8] |= @as(u8, 0x80) >> @intCast(i % 8);
        }
        const pps = try Pps.parse(data[0..@divCeil(bits.len, 8)], &sps);
        try testing.expectEqualDeep(case.expected, pps.slice_groups);
        try testing.expectEqual(0, pps.num_ref_idx_l0_default_active_minus1);
        try testing.expectEqual(0, pps.chroma_qp_index_offset);
    }
}

test "field out of range" {
    const sps = testSps(.yuv420, 6);
    // pps 0, sps 0, flags 00, groups-1 0, then the fields up to the one under test.
    const head = "1" ++ "1" ++ "00" ++ "1";
    const cases = [_][]const u8{
        // pic_parameter_set_id 256
        "000000001" ++ "00000001",
        // seq_parameter_set_id 32
        "1" ++ "00000100001",
        // num_ref_idx_l0_default_active_minus1 32
        head ++ "00000100001",
        // num_ref_idx_l1_default_active_minus1 32
        head ++ "1" ++ "00000100001",
        // weighted_bipred_idc 3
        head ++ "1" ++ "1" ++ "0" ++ "11",
        // pic_init_qp_minus26 26
        head ++ "1" ++ "1" ++ "0" ++ "00" ++ "00000110100",
        // pic_init_qp_minus26 -63
        head ++ "1" ++ "1" ++ "0" ++ "00" ++ "0000001111111",
        // pic_init_qs_minus26 -27
        head ++ "1" ++ "1" ++ "0" ++ "00" ++ "1" ++ "00000110111",
        // chroma_qp_index_offset 13
        head ++ "1" ++ "1" ++ "0" ++ "00" ++ "1" ++ "1" ++ "000011010",
        // chroma_qp_index_offset -13
        head ++ "1" ++ "1" ++ "0" ++ "00" ++ "1" ++ "1" ++ "000011011",
    };

    inline for (cases) |case| {
        var data: [16]u8 = @splat(0);
        const bits = case ++ "1";
        for (bits, 0..) |bit, i| {
            if (bit == '1') data[i / 8] |= @as(u8, 0x80) >> @intCast(i % 8);
        }
        try testing.expectError(error.ParseError, Pps.parse(data[0..@divCeil(bits.len, 8)], &sps));
    }
}

test "field range limits are accepted" {
    const sps = testSps(.yuv420, 6);
    // l0 31, l1 31, bipred 2, qp -62, qs -26, cqp -12
    const fields = "1" ++ "1" ++ "00" ++ "1" ++ "00000100000" ++ "00000100000" ++ "0" ++ "10" ++
        "0000001111101" ++ "00000110101" ++ "000011001";
    const bits = fields ++ "000" ++ "1";
    var data: [16]u8 = @splat(0);
    for (bits, 0..) |bit, i| {
        if (bit == '1') data[i / 8] |= @as(u8, 0x80) >> @intCast(i % 8);
    }
    const pps = try Pps.parse(data[0..@divCeil(bits.len, 8)], &sps);
    try testing.expectEqual(31, pps.num_ref_idx_l0_default_active_minus1);
    try testing.expectEqual(31, pps.num_ref_idx_l1_default_active_minus1);
    try testing.expectEqual(.implicit, pps.weighted_bipred_idc);
    try testing.expectEqual(-62, pps.pic_init_qp_minus26);
    try testing.expectEqual(-26, pps.pic_init_qs_minus26);
    try testing.expectEqual(-12, pps.chroma_qp_index_offset);
}

test "pic_init_qp_minus26 lower bound follows the luma bit depth" {
    // pic_init_qp_minus26 -27
    const data = bitsToBytes("1" ++ "1" ++ "00" ++ "1" ++ "1" ++ "1" ++ "0" ++ "00" ++ "00000110111" ++ "1" ++ "1" ++ "000" ++ "1");
    try testing.expectError(error.ParseError, Pps.parse(&data, &testSps(.yuv420, 0)));
    _ = try Pps.parse(&data, &testSps(.yuv420, 1));
}

test "slice group syntax out of range" {
    const sps = testSps(.yuv420, 0);
    // groups-1 = 8
    try testing.expectError(error.ParseError, Pps.parse(&.{ 0b1100_0001, 0b0010_0000 }, &sps));
    // groups-1 = 1, type 7
    try testing.expectError(error.ParseError, Pps.parse(&.{ 0b1100_0100, 0b0010_0000 }, &sps));
    // groups-1 = 2, type 3 (changing slice groups need exactly 2 groups)
    try testing.expectError(error.ParseError, Pps.parse(&.{ 0b1100_0110, 0b0100_1100 }, &sps));
}
