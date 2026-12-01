const std = @import("std");
const h264 = @import("../h264.zig");

const Slice = h264.Slice;
const NalHeader = h264.NalHeader;
const Sps = h264.Sps;
const Pps = h264.Pps;

const PocDecoder = @This();

prev_pic_order_cnt_lsb: u16,
prev_pic_order_cnt_msb: i32,
prev_frame_num: u16,
prev_frame_num_offset: i32,

pub const init: PocDecoder = .{
    .prev_pic_order_cnt_lsb = 0,
    .prev_pic_order_cnt_msb = 0,
    .prev_frame_num = 0,
    .prev_frame_num_offset = 0,
};

// Fields only have one of the two counts; the other is returned as 0.
pub fn next(poc_decoder: *PocDecoder, nal_header: NalHeader, sps: *const Sps, slice: *const Slice) [2]i32 {
    return switch (sps.pic_order_cnt_type) {
        0 => poc_decoder.calculatePocForCntType0(nal_header, sps, slice),
        1 => poc_decoder.calculatePocForCntType1(nal_header, sps, slice),
        2 => poc_decoder.calculatePocForCntType2(nal_header, sps, slice),
        else => unreachable,
    };
}

fn calculatePocForCntType0(poc_decoder: *PocDecoder, nal_header: NalHeader, sps: *const Sps, slice: *const Slice) [2]i32 {
    if (nal_header.nal_type == .idr) {
        poc_decoder.prev_pic_order_cnt_lsb = 0;
        poc_decoder.prev_pic_order_cnt_msb = 0;
    }

    const one: u17 = 1;
    const log2_max_pic_order_cnt_lsb_minus4: u5 = sps.log2_max_pic_order_cnt_lsb_minus4;
    const max_pic_order_cnt_lsb = one << (log2_max_pic_order_cnt_lsb_minus4 + 4);
    const pic_order_cnt_lsb = slice.pic_order_cnt_lsb;
    const prev_pic_order_cnt_lsb = poc_decoder.prev_pic_order_cnt_lsb;

    const pic_order_cnt_msb = if ((pic_order_cnt_lsb < prev_pic_order_cnt_lsb) and (prev_pic_order_cnt_lsb - pic_order_cnt_lsb >= max_pic_order_cnt_lsb / 2))
        poc_decoder.prev_pic_order_cnt_msb +% max_pic_order_cnt_lsb
    else if ((pic_order_cnt_lsb > prev_pic_order_cnt_lsb) and (pic_order_cnt_lsb - prev_pic_order_cnt_lsb > max_pic_order_cnt_lsb / 2))
        poc_decoder.prev_pic_order_cnt_msb -% max_pic_order_cnt_lsb
    else
        poc_decoder.prev_pic_order_cnt_msb;

    // 8-4 and 8-5: a field's own count is PicOrderCntMsb + pic_order_cnt_lsb.
    const field_order_cnt = pic_order_cnt_msb +% pic_order_cnt_lsb;
    const poc: [2]i32 = if (!slice.flags.field_pic_flag)
        .{ field_order_cnt, field_order_cnt +% slice.delta_pic_order_cnt_bottom }
    else if (!slice.flags.bottom_field_flag)
        .{ field_order_cnt, 0 }
    else
        .{ 0, field_order_cnt };

    if (nal_header.ref_idc != 0) {
        if (slice.flags.memory_management_control_operation_5) {
            // After mmco5 the top count becomes TopFieldOrderCnt - tempPicOrderCnt; 0 for a bottom field.
            const temp_pic_order_cnt = picOrderCnt(slice, poc);
            const top_after_mmco5: u32 = @bitCast(poc[0] -% temp_pic_order_cnt);
            poc_decoder.prev_pic_order_cnt_msb = 0;
            poc_decoder.prev_pic_order_cnt_lsb = if (slice.flags.bottom_field_flag) 0 else @truncate(top_after_mmco5);
        } else {
            poc_decoder.prev_pic_order_cnt_msb = pic_order_cnt_msb;
            poc_decoder.prev_pic_order_cnt_lsb = pic_order_cnt_lsb;
        }
    }
    return poc;
}

fn calculatePocForCntType1(poc_decoder: *PocDecoder, nal_header: NalHeader, sps: *const Sps, slice: *const Slice) [2]i32 {
    const pic_order = &sps.pic_order_cnt_type1;
    const one: u17 = 1;
    const log2_max_frame_num_minus4: u5 = sps.log2_max_frame_num_minus4;
    const max_frame_num = one << (log2_max_frame_num_minus4 + 4);

    const frame_num_offset = if (nal_header.nal_type == .idr)
        0
    else if (poc_decoder.prev_frame_num > slice.frame_num)
        poc_decoder.prev_frame_num_offset +% max_frame_num
    else
        poc_decoder.prev_frame_num_offset;

    var abs_frame_num: i32 = if (pic_order.num_ref_frames_in_pic_order_cnt_cycle != 0) frame_num_offset +% slice.frame_num else 0;
    if (nal_header.ref_idc == 0 and abs_frame_num > 0) abs_frame_num -= 1;

    const pic_order_cnt_cycle_cnt: i32 = if (abs_frame_num > 0) @divTrunc(abs_frame_num - 1, pic_order.num_ref_frames_in_pic_order_cnt_cycle) else 0;
    const frame_num_in_pic_order_cnt_cycle: i32 = if (abs_frame_num > 0) @rem(abs_frame_num - 1, pic_order.num_ref_frames_in_pic_order_cnt_cycle) else 0;

    var expected_pic_order_cnt: i32 = 0;
    if (abs_frame_num > 0) {
        expected_pic_order_cnt = pic_order_cnt_cycle_cnt *% pic_order.expected_delta_per_pic_order_cnt_cycle;
        for (0..@intCast(frame_num_in_pic_order_cnt_cycle + 1)) |i| expected_pic_order_cnt +%= pic_order.offset_for_ref_frame[i];
    }

    if (nal_header.ref_idc == 0) expected_pic_order_cnt = expected_pic_order_cnt +% pic_order.offset_for_non_ref_pic;

    if (slice.flags.memory_management_control_operation_5) {
        poc_decoder.prev_frame_num = 0;
        poc_decoder.prev_frame_num_offset = 0;
    } else {
        poc_decoder.prev_frame_num = slice.frame_num;
        poc_decoder.prev_frame_num_offset = frame_num_offset;
    }

    if (!slice.flags.field_pic_flag) {
        const top_field_order_cnt = expected_pic_order_cnt +% slice.delta_pic_order_cnt[0];
        return .{
            top_field_order_cnt,
            top_field_order_cnt +% pic_order.offset_for_top_to_bottom_field +% slice.delta_pic_order_cnt[1],
        };
    } else if (!slice.flags.bottom_field_flag) {
        return .{ expected_pic_order_cnt +% slice.delta_pic_order_cnt[0], 0 };
    } else {
        return .{ 0, expected_pic_order_cnt +% pic_order.offset_for_top_to_bottom_field +% slice.delta_pic_order_cnt[0] };
    }
}

fn calculatePocForCntType2(poc_decoder: *PocDecoder, nal_header: NalHeader, sps: *const Sps, slice: *const Slice) [2]i32 {
    const max_frame_num = @as(u17, 1) << (@as(u5, sps.log2_max_frame_num_minus4) + 4);

    const frame_num_offset: i32 = if (nal_header.nal_type == .idr)
        0
    else if (poc_decoder.prev_frame_num > slice.frame_num)
        poc_decoder.prev_frame_num_offset +% max_frame_num
    else
        poc_decoder.prev_frame_num_offset;

    const temp_pic_order_cnt: i32 = if (nal_header.nal_type == .idr)
        0
    else if (nal_header.ref_idc == 0)
        2 *% (frame_num_offset +% slice.frame_num) -% 1
    else
        2 *% (frame_num_offset +% slice.frame_num);

    if (slice.flags.memory_management_control_operation_5) {
        poc_decoder.prev_frame_num_offset = 0;
        poc_decoder.prev_frame_num = 0;
    } else {
        poc_decoder.prev_frame_num = slice.frame_num;
        poc_decoder.prev_frame_num_offset = frame_num_offset;
    }

    return if (!slice.flags.field_pic_flag)
        .{ temp_pic_order_cnt, temp_pic_order_cnt }
    else if (slice.flags.bottom_field_flag)
        .{ 0, temp_pic_order_cnt }
    else
        .{ temp_pic_order_cnt, 0 };
}

// 8-1
fn picOrderCnt(slice: *const Slice, poc: [2]i32) i32 {
    return if (!slice.flags.field_pic_flag) @min(poc[0], poc[1]) else if (slice.flags.bottom_field_flag) poc[1] else poc[0];
}

const TestPicture = struct {
    header: u8,
    frame_num: u16 = 0,
    pic_order_cnt_lsb: u16 = 0,
    delta_pic_order_cnt_bottom: i32 = 0,
    delta_pic_order_cnt_0: i32 = 0,
    // 0 frame, 1 top field, 2 bottom field
    field: u2 = 0,
    mmco5: bool = false,
    poc: [2]i32,
};

// x264 SPS with the POC fields replaced.
fn testSps() !Sps {
    return Sps.parse(&.{
        0x64, 0x00, 0x0A, 0xAC, 0xD9, 0x44, 0x26, 0xC0, 0x44,
        0x00, 0x00, 0x03, 0x00, 0x04, 0x00, 0x00, 0x03, 0x00,
        0xC8, 0x3C, 0x48, 0x96, 0x58,
    });
}

fn expectPocs(sps: *const Sps, pictures: []const TestPicture) !void {
    var poc_decoder: PocDecoder = .init;
    for (pictures) |picture| {
        var slice: Slice = undefined;
        slice.flags = .{
            .field_pic_flag = picture.field != 0,
            .bottom_field_flag = picture.field == 2,
            .memory_management_control_operation_5 = picture.mmco5,
        };
        slice.frame_num = picture.frame_num;
        slice.pic_order_cnt_lsb = picture.pic_order_cnt_lsb;
        slice.delta_pic_order_cnt_bottom = picture.delta_pic_order_cnt_bottom;
        slice.delta_pic_order_cnt = .{ picture.delta_pic_order_cnt_0, 0 };
        try std.testing.expectEqual(picture.poc, poc_decoder.next(NalHeader.fromByte(picture.header), sps, &slice));
    }
}

// ffmpeg -f lavfi -i testsrc=size=64x64:rate=25 -frames:v 40 -pix_fmt yuv420p -c:v libx264
//   -x264-params keyint=1000:min-keyint=1000:scenecut=0:bframes=3:b-adapt=0:b-pyramid=normal:ref=4
// MaxPicOrderCntLsb = 64, so the P frame at POC 64 wraps forward and the B frames after it wrap back.
// x264 uses POC = 2 * display index (from the mkv pts); the traced pic_order_cnt_lsb equals it mod 64.
// First 12 bytes of each slice NAL, in decoding order.
test "poc type 0 from x264 with lsb wrap-around" {
    const Case = struct { nal: []const u8, poc: i32 };
    const cases = [_]Case{
        .{ .nal = &.{ 0x65, 0x88, 0x84, 0x01, 0x7F, 0xF1, 0xF0, 0x94, 0x27, 0xE3, 0xFC, 0x0F }, .poc = 0 },
        .{ .nal = &.{ 0x41, 0x9A, 0x24, 0x6C, 0x57, 0x02, 0x13, 0xD3, 0xAA, 0x8F, 0x8A, 0x8A }, .poc = 8 },
        .{ .nal = &.{ 0x41, 0x9E, 0x42, 0x78, 0x85, 0x3F, 0x67, 0x41, 0x00 }, .poc = 4 },
        .{ .nal = &.{ 0x01, 0x9E, 0x61, 0x74, 0x43, 0x1F, 0x6E, 0xC0, 0x00 }, .poc = 2 },
        .{ .nal = &.{ 0x01, 0x9E, 0x63, 0x6A, 0x43, 0x1F, 0x6E, 0xC1, 0x00 }, .poc = 6 },
        .{ .nal = &.{ 0x41, 0x9A, 0x68, 0x35, 0x08, 0x2D, 0x13, 0x29, 0x81, 0x27, 0x02, 0xCD }, .poc = 16 },
        .{ .nal = &.{ 0x41, 0x9E, 0x86, 0x6E, 0x51, 0x12, 0xC2, 0x9F, 0x67, 0x41, 0x00 }, .poc = 12 },
        .{ .nal = &.{ 0x01, 0x9E, 0xA5, 0x74, 0x43, 0x1F, 0x6E, 0xC1, 0x00 }, .poc = 10 },
        .{ .nal = &.{ 0x01, 0x9E, 0xA7, 0x6A, 0x43, 0x1F, 0x6E, 0xC0, 0x00 }, .poc = 14 },
        .{ .nal = &.{ 0x41, 0x9A, 0xAC, 0x35, 0x08, 0x2D, 0x93, 0x29, 0x81, 0x27, 0x02, 0xDD }, .poc = 24 },
        .{ .nal = &.{ 0x41, 0x9E, 0xCA, 0x6E, 0x51, 0x52, 0xC2, 0x9F, 0x67, 0x41, 0x00 }, .poc = 20 },
        .{ .nal = &.{ 0x01, 0x9E, 0xE9, 0x74, 0x43, 0x1F, 0x6E, 0xC0, 0x00 }, .poc = 18 },
        .{ .nal = &.{ 0x01, 0x9E, 0xEB, 0x6A, 0x43, 0x1F, 0x6E, 0xC0, 0x00 }, .poc = 22 },
        .{ .nal = &.{ 0x41, 0x9A, 0xF0, 0x35, 0x08, 0x2D, 0x93, 0x29, 0x81, 0x37, 0x04, 0x12 }, .poc = 32 },
        .{ .nal = &.{ 0x41, 0x9F, 0x0E, 0x6E, 0x51, 0x52, 0xC2, 0x9F, 0x67, 0x41, 0x00 }, .poc = 28 },
        .{ .nal = &.{ 0x01, 0x9F, 0x2D, 0x74, 0x43, 0x1F, 0x6E, 0xC1, 0x00 }, .poc = 26 },
        .{ .nal = &.{ 0x01, 0x9F, 0x2F, 0x6A, 0x43, 0x1F, 0x6E, 0xC0, 0x00 }, .poc = 30 },
        .{ .nal = &.{ 0x41, 0x9B, 0x34, 0x35, 0x08, 0x2D, 0x93, 0x29, 0x81, 0x37, 0x04, 0x09 }, .poc = 40 },
        .{ .nal = &.{ 0x41, 0x9F, 0x52, 0x6E, 0x51, 0x52, 0xC2, 0x9F, 0x67, 0x41, 0x00 }, .poc = 36 },
        .{ .nal = &.{ 0x01, 0x9F, 0x71, 0x74, 0x43, 0x1F, 0x6E, 0xC0, 0x00 }, .poc = 34 },
        .{ .nal = &.{ 0x01, 0x9F, 0x73, 0x6A, 0x43, 0x1F, 0x6E, 0xC0, 0x00 }, .poc = 38 },
        .{ .nal = &.{ 0x41, 0x9B, 0x78, 0x35, 0x08, 0x2D, 0x93, 0x29, 0x81, 0x11, 0xFF, 0x07 }, .poc = 48 },
        .{ .nal = &.{ 0x41, 0x9F, 0x96, 0x6E, 0x51, 0x52, 0xC2, 0x9F, 0x67, 0x40, 0x00 }, .poc = 44 },
        .{ .nal = &.{ 0x01, 0x9F, 0xB5, 0x74, 0x43, 0x1F, 0x6E, 0xC1, 0x00 }, .poc = 42 },
        .{ .nal = &.{ 0x01, 0x9F, 0xB7, 0x6A, 0x43, 0x1F, 0x6E, 0xC1, 0x00 }, .poc = 46 },
        .{ .nal = &.{ 0x41, 0x9B, 0xBC, 0x35, 0x08, 0x2D, 0x93, 0x29, 0x81, 0x15, 0xFF, 0x09 }, .poc = 56 },
        .{ .nal = &.{ 0x41, 0x9F, 0xDA, 0x6E, 0x51, 0x52, 0xC2, 0x9F, 0x67, 0x41, 0x00 }, .poc = 52 },
        .{ .nal = &.{ 0x01, 0x9F, 0xF9, 0x74, 0x43, 0x1F, 0x6E, 0xC0, 0x00 }, .poc = 50 },
        .{ .nal = &.{ 0x01, 0x9F, 0xFB, 0x6A, 0x43, 0x1F, 0x6E, 0xC1, 0x00 }, .poc = 54 },
        .{ .nal = &.{ 0x41, 0x9B, 0xE0, 0x35, 0x08, 0x2D, 0x93, 0x29, 0x81, 0x19, 0xFF, 0x0A }, .poc = 64 },
        .{ .nal = &.{ 0x41, 0x9E, 0x1E, 0x6E, 0x51, 0x52, 0xC2, 0x9F, 0x8A, 0xEC, 0xC8, 0x00 }, .poc = 60 },
        .{ .nal = &.{ 0x01, 0x9E, 0x3D, 0x74, 0x43, 0x1F, 0x6E, 0xC0, 0x00 }, .poc = 58 },
        .{ .nal = &.{ 0x01, 0x9E, 0x3F, 0x6A, 0x43, 0x1F, 0x93, 0xEE, 0x85, 0x00 }, .poc = 62 },
        .{ .nal = &.{ 0x41, 0x9A, 0x24, 0x35, 0x08, 0x2D, 0x93, 0x29, 0x81, 0x08, 0x7F, 0x10 }, .poc = 72 },
        .{ .nal = &.{ 0x41, 0x9E, 0x42, 0x6E, 0x51, 0x52, 0xC2, 0x9F, 0x8C, 0x77, 0x09, 0x00 }, .poc = 68 },
        .{ .nal = &.{ 0x01, 0x9E, 0x61, 0x74, 0x43, 0x1F, 0x6E, 0xC0, 0x00 }, .poc = 66 },
        .{ .nal = &.{ 0x01, 0x9E, 0x63, 0x6A, 0x43, 0x1F, 0x93, 0xEE, 0x85, 0x00 }, .poc = 70 },
        .{ .nal = &.{ 0x41, 0x9A, 0x67, 0x35, 0x08, 0x2D, 0x93, 0x29, 0x81, 0x0C, 0x7F, 0x24 }, .poc = 78 },
        .{ .nal = &.{ 0x41, 0x9E, 0x85, 0x6E, 0x51, 0x52, 0xC2, 0xDF, 0x8A, 0xAE, 0xEA, 0x61 }, .poc = 74 },
        .{ .nal = &.{ 0x01, 0x9E, 0xA6, 0x6A, 0x43, 0x1F, 0x90, 0x2C, 0x60, 0xE1 }, .poc = 76 },
    };

    const sps = try Sps.parse(&.{
        0x64, 0x00, 0x0A, 0xAC, 0xD9, 0x44, 0x26, 0xC0, 0x44, 0x00, 0x00, 0x03, 0x00,
        0x04, 0x00, 0x00, 0x03, 0x00, 0xC8, 0x3C, 0x48, 0x96, 0x58,
    });
    const pps = try Pps.parse(&.{ 0xE9, 0x38, 0xF2, 0xC8, 0xB0 }, &sps);
    try std.testing.expectEqual(0, sps.pic_order_cnt_type);
    try std.testing.expectEqual(2, sps.log2_max_pic_order_cnt_lsb_minus4);

    var poc_decoder: PocDecoder = .init;
    for (cases) |case| {
        const slice = try Slice.parse(case.nal, &pps, &sps);
        const poc = poc_decoder.next(NalHeader.fromByte(case.nal[0]), &sps, &slice);
        try std.testing.expectEqual([2]i32{ case.poc, case.poc }, poc);
    }
}

// MaxPicOrderCntLsb 16. Headers: 0x65 IDR, 0x41 reference, 0x01 non-reference.
test "poc type 0 resets" {
    var sps = try testSps();
    sps.log2_max_pic_order_cnt_lsb_minus4 = 0;
    try expectPocs(&sps, &.{
        .{ .header = 0x65, .poc = .{ 0, 0 } },
        .{ .header = 0x41, .pic_order_cnt_lsb = 6, .poc = .{ 6, 6 } },
        // A step of exactly MaxPicOrderCntLsb / 2 upwards is not a wrap (8-3 uses >).
        .{ .header = 0x41, .pic_order_cnt_lsb = 14, .poc = .{ 14, 14 } },
        // Non-reference pictures don't update prevPicOrderCnt*: the next one compares with 14, not 7.
        .{ .header = 0x01, .pic_order_cnt_lsb = 7, .poc = .{ 7, 7 } },
        .{ .header = 0x41, .pic_order_cnt_lsb = 0, .poc = .{ 16, 16 } },
        // Backward wrap.
        .{ .header = 0x41, .pic_order_cnt_lsb = 10, .poc = .{ 10, 10 } },
        // An IDR resets before comparing: 0 after lsb 10 would otherwise wrap forward to 16.
        .{ .header = 0x65, .pic_order_cnt_lsb = 0, .poc = .{ 0, 0 } },
        // mmco5 frame, bottom first: tempPicOrderCnt 1, so prevPicOrderCntLsb becomes 4 - 1 = 3.
        .{ .header = 0x41, .pic_order_cnt_lsb = 4, .delta_pic_order_cnt_bottom = -3, .mmco5 = true, .poc = .{ 4, 1 } },
        // 12 - 3 > 8 wraps backward (with 4 it would not).
        .{ .header = 0x41, .pic_order_cnt_lsb = 12, .poc = .{ -4, -4 } },
        // mmco5 top field: prevPicOrderCntLsb becomes 0.
        .{ .header = 0x41, .pic_order_cnt_lsb = 2, .field = 1, .mmco5 = true, .poc = .{ 2, 0 } },
        .{ .header = 0x41, .pic_order_cnt_lsb = 9, .poc = .{ -7, -7 } },
    });
}

// MaxFrameNum 16, offset_for_ref_frame { 4, 2 } (ExpectedDeltaPerPicOrderCntCycle 6), offset_for_non_ref_pic -3,
// offset_for_top_to_bottom_field 1.
test "poc type 1" {
    var sps = try testSps();
    sps.pic_order_cnt_type = 1;
    sps.log2_max_frame_num_minus4 = 0;
    sps.pic_order_cnt_type1.offset_for_non_ref_pic = -3;
    sps.pic_order_cnt_type1.offset_for_top_to_bottom_field = 1;
    sps.pic_order_cnt_type1.num_ref_frames_in_pic_order_cnt_cycle = 2;
    sps.pic_order_cnt_type1.offset_for_ref_frame[0] = 4;
    sps.pic_order_cnt_type1.offset_for_ref_frame[1] = 2;
    sps.pic_order_cnt_type1.expected_delta_per_pic_order_cnt_cycle = 6;
    try expectPocs(&sps, &.{
        .{ .header = 0x65, .poc = .{ 0, 1 } },
        // absFrameNum 1: cycle 0, index 0.
        .{ .header = 0x41, .frame_num = 1, .poc = .{ 4, 5 } },
        // Non-reference: absFrameNum 2 - 1, plus offset_for_non_ref_pic.
        .{ .header = 0x01, .frame_num = 2, .poc = .{ 1, 2 } },
        // absFrameNum 2: offsets 0 and 1 (the loop includes frameNumInPicOrderCntCycle).
        .{ .header = 0x41, .frame_num = 2, .poc = .{ 6, 7 } },
        // absFrameNum 15: 7 * 6 + 4.
        .{ .header = 0x41, .frame_num = 15, .poc = .{ 46, 47 } },
        // frame_num wraps: FrameNumOffset 16, absFrameNum 16.
        .{ .header = 0x41, .frame_num = 0, .poc = .{ 48, 49 } },
        // FrameNumOffset is kept: absFrameNum 17.
        .{ .header = 0x41, .frame_num = 1, .poc = .{ 52, 53 } },
        // Bottom field uses delta_pic_order_cnt[0]: 54 + 1 + 5.
        .{ .header = 0x41, .frame_num = 2, .field = 2, .delta_pic_order_cnt_0 = 5, .poc = .{ 0, 60 } },
        // mmco5: afterwards frame_num and FrameNumOffset are 0.
        .{ .header = 0x41, .frame_num = 3, .mmco5 = true, .poc = .{ 58, 59 } },
        .{ .header = 0x41, .frame_num = 1, .poc = .{ 4, 5 } },
    });
}

// ffmpeg -f lavfi -i testsrc=size=64x64:rate=25 -frames:v 40 -pix_fmt yuv420p -c:v libx264
//   -x264-params keyint=36:min-keyint=36:scenecut=0:bframes=0:ref=1
// Without B frames x264 uses POC type 2. MaxFrameNum = 16, so frame_num wraps twice before the IDR at frame 36.
// Output order is decoding order (8.2.1.3 NOTE 3): POC = 2 * frames since the last IDR.
// First 12 bytes of each slice NAL, in decoding order.
test "poc type 2 from x264 with frame_num wrap-around" {
    const Case = struct { nal: []const u8, poc: i32 };
    const cases = [_]Case{
        .{ .nal = &.{ 0x65, 0x88, 0x84, 0x5F, 0xF1, 0xF0, 0x94, 0x27, 0xE3, 0xFC, 0x0F, 0x22 }, .poc = 0 },
        .{ .nal = &.{ 0x41, 0x9A, 0x26, 0x24, 0xFF, 0x02, 0x9B, 0xB0, 0x33, 0x7A, 0xF1, 0x55 }, .poc = 2 },
        .{ .nal = &.{ 0x41, 0x9A, 0x46, 0x24, 0xFF, 0x02, 0xD0, 0xB8, 0xFD, 0xFD, 0x92, 0x03 }, .poc = 4 },
        .{ .nal = &.{ 0x41, 0x9A, 0x66, 0x24, 0xFF, 0x02, 0xD2, 0x45, 0x52, 0x16, 0x24, 0x77 }, .poc = 6 },
        .{ .nal = &.{ 0x41, 0x9A, 0x86, 0x24, 0xFF, 0x02, 0xD0, 0xB8, 0xF6, 0xA7, 0xC6, 0x00 }, .poc = 8 },
        .{ .nal = &.{ 0x41, 0x9A, 0xA6, 0x24, 0xFF, 0x02, 0xD0, 0xB8, 0x9A, 0x49, 0xF3, 0xE4 }, .poc = 10 },
        .{ .nal = &.{ 0x41, 0x9A, 0xC6, 0x24, 0xFF, 0x02, 0x9B, 0xB0, 0x35, 0xBC, 0xEF, 0x89 }, .poc = 12 },
        .{ .nal = &.{ 0x41, 0x9A, 0xE6, 0x24, 0xFF, 0x02, 0xD0, 0xB8, 0x8E, 0xC0, 0x87, 0x4B }, .poc = 14 },
        .{ .nal = &.{ 0x41, 0x9B, 0x06, 0x24, 0xFF, 0x02, 0xD0, 0xB8, 0xF6, 0x29, 0xEF, 0x00 }, .poc = 16 },
        .{ .nal = &.{ 0x41, 0x9B, 0x26, 0x24, 0xFF, 0x02, 0xD2, 0x45, 0x5A, 0xBC, 0x03, 0x1F }, .poc = 18 },
        .{ .nal = &.{ 0x41, 0x9B, 0x46, 0x24, 0xFF, 0x02, 0xD0, 0xB8, 0xD9, 0xC3, 0x1C, 0x3D }, .poc = 20 },
        .{ .nal = &.{ 0x41, 0x9B, 0x66, 0x24, 0xFF, 0x02, 0xD0, 0xB8, 0xFD, 0xE7, 0x3E, 0xB9 }, .poc = 22 },
        .{ .nal = &.{ 0x41, 0x9B, 0x86, 0x24, 0xFF, 0x02, 0xD0, 0xBA, 0x38, 0x87, 0x82, 0x04 }, .poc = 24 },
        .{ .nal = &.{ 0x41, 0x9B, 0xA6, 0x24, 0xFF, 0x02, 0xD0, 0xB9, 0x00, 0xCC, 0x42, 0x2D }, .poc = 26 },
        .{ .nal = &.{ 0x41, 0x9B, 0xC6, 0x24, 0xFF, 0x02, 0xD2, 0x3F, 0xBD, 0x1A, 0xEF, 0x16 }, .poc = 28 },
        .{ .nal = &.{ 0x41, 0x9B, 0xE6, 0x26, 0xFF, 0x04, 0x03, 0x25, 0xAF, 0x10, 0x02, 0x95 }, .poc = 30 },
        // frame_num 0: FrameNumOffset 16.
        .{ .nal = &.{ 0x41, 0x9A, 0x06, 0x26, 0xFF, 0x04, 0x03, 0x25, 0x23, 0xEC, 0xA1, 0x75 }, .poc = 32 },
        .{ .nal = &.{ 0x41, 0x9A, 0x26, 0x26, 0xFF, 0x04, 0x03, 0x25, 0x06, 0xAB, 0x90, 0xFD }, .poc = 34 },
        .{ .nal = &.{ 0x41, 0x9A, 0x46, 0x26, 0xFF, 0x04, 0x04, 0xB4, 0x51, 0x00, 0x28, 0xA0 }, .poc = 36 },
        .{ .nal = &.{ 0x41, 0x9A, 0x66, 0x26, 0xFF, 0x04, 0x03, 0x25, 0x09, 0x1C, 0xDF, 0x1E }, .poc = 38 },
        .{ .nal = &.{ 0x41, 0x9A, 0x86, 0x26, 0xFF, 0x04, 0x03, 0x25, 0x06, 0x18, 0x2C, 0xD9 }, .poc = 40 },
        .{ .nal = &.{ 0x41, 0x9A, 0xA6, 0x26, 0xFF, 0x04, 0x04, 0xB0, 0x7A, 0xEA, 0x40, 0xD2 }, .poc = 42 },
        .{ .nal = &.{ 0x41, 0x9A, 0xC6, 0x26, 0xFF, 0x0A, 0x07, 0xC4, 0x4F, 0x33, 0xB9, 0x8A }, .poc = 44 },
        .{ .nal = &.{ 0x41, 0x9A, 0xE6, 0x22, 0x3F, 0x05, 0xC1, 0xDE, 0xAD, 0x25, 0x82, 0x2A }, .poc = 46 },
        .{ .nal = &.{ 0x41, 0x9B, 0x06, 0x22, 0x3F, 0x05, 0xC1, 0xDD, 0xFD, 0xBD, 0x0D, 0xB9 }, .poc = 48 },
        .{ .nal = &.{ 0x41, 0x9B, 0x26, 0x22, 0x3F, 0x05, 0xC1, 0xDF, 0x20, 0x6D, 0x69, 0x89 }, .poc = 50 },
        .{ .nal = &.{ 0x41, 0x9B, 0x46, 0x22, 0x3F, 0x05, 0x70, 0xDC, 0x43, 0x87, 0x3D, 0xCF }, .poc = 52 },
        .{ .nal = &.{ 0x41, 0x9B, 0x66, 0x22, 0x3F, 0x05, 0xC1, 0xDE, 0x88, 0x70, 0xB0, 0xE9 }, .poc = 54 },
        .{ .nal = &.{ 0x41, 0x9B, 0x86, 0x22, 0xBF, 0x09, 0x18, 0x0C, 0xEC, 0x0A, 0xE3, 0x5A }, .poc = 56 },
        .{ .nal = &.{ 0x41, 0x9B, 0xA6, 0x22, 0xBF, 0x09, 0x14, 0x7C, 0x39, 0xCC, 0x79, 0x8D }, .poc = 58 },
        .{ .nal = &.{ 0x41, 0x9B, 0xC6, 0x22, 0xBF, 0x09, 0x14, 0x7D, 0xA4, 0xB0, 0x7C, 0x6B }, .poc = 60 },
        .{ .nal = &.{ 0x41, 0x9B, 0xE6, 0x22, 0xBF, 0x09, 0x14, 0x7C, 0x3E, 0xE6, 0x55, 0x87 }, .poc = 62 },
        // frame_num 0 again: FrameNumOffset 32.
        .{ .nal = &.{ 0x41, 0x9A, 0x06, 0x23, 0x3F, 0x08, 0xE1, 0x19, 0xB8, 0xE5, 0x68, 0x93 }, .poc = 64 },
        .{ .nal = &.{ 0x41, 0x9A, 0x26, 0x23, 0x3F, 0x0A, 0xA0, 0x47, 0x3D, 0x38, 0x80, 0x44 }, .poc = 66 },
        .{ .nal = &.{ 0x41, 0x9A, 0x46, 0x23, 0xBF, 0x0E, 0x4A, 0x80, 0xC0, 0x4C, 0xB7, 0xF2 }, .poc = 68 },
        .{ .nal = &.{ 0x41, 0x9A, 0x66, 0x23, 0xBF, 0x0E, 0x4A, 0x84, 0x48, 0x4E, 0xFD, 0x76 }, .poc = 70 },
        // IDR: FrameNumOffset resets although prevFrameNum 3 > frame_num 0.
        .{ .nal = &.{ 0x65, 0x88, 0x82, 0x05, 0x7F, 0xD3, 0xA4, 0xB4, 0x10, 0xF8, 0xFF, 0xC2 }, .poc = 0 },
        .{ .nal = &.{ 0x41, 0x9A, 0x26, 0x21, 0x2F, 0x14, 0x4E, 0xD6, 0x2E, 0x17, 0xBE, 0xCE }, .poc = 2 },
        .{ .nal = &.{ 0x41, 0x9A, 0x46, 0x21, 0x4F, 0x19, 0x2D, 0x13, 0x42, 0xF3, 0x13, 0x4E }, .poc = 4 },
        .{ .nal = &.{ 0x41, 0x9A, 0x66, 0x21, 0x8F, 0x19, 0x11 }, .poc = 6 },
    };

    const sps = try Sps.parse(&.{
        0x64, 0x00, 0x0A, 0xAC, 0xB4, 0x21, 0x36, 0x02, 0x20, 0x00, 0x00,
        0x03, 0x00, 0x20, 0x00, 0x00, 0x06, 0x41, 0xE2, 0x44, 0xD4,
    });
    const pps = try Pps.parse(&.{ 0xEF, 0x0F, 0x2C, 0x8B }, &sps);
    try std.testing.expectEqual(2, sps.pic_order_cnt_type);
    try std.testing.expectEqual(0, sps.log2_max_frame_num_minus4);

    var poc_decoder: PocDecoder = .init;
    for (cases) |case| {
        const slice = try Slice.parse(case.nal, &pps, &sps);
        const poc = poc_decoder.next(NalHeader.fromByte(case.nal[0]), &sps, &slice);
        try std.testing.expectEqual([2]i32{ case.poc, case.poc }, poc);
    }
}

// No available encoder emits non-reference pictures, fields or mmco5 with POC type 2. MaxFrameNum 16.
test "poc type 2" {
    var sps = try testSps();
    sps.pic_order_cnt_type = 2;
    sps.log2_max_frame_num_minus4 = 0;
    try expectPocs(&sps, &.{
        .{ .header = 0x65, .poc = .{ 0, 0 } },
        .{ .header = 0x41, .frame_num = 1, .poc = .{ 2, 2 } },
        // Non-reference: 2 * (0 + 2) - 1.
        .{ .header = 0x01, .frame_num = 2, .poc = .{ 3, 3 } },
        .{ .header = 0x41, .frame_num = 2, .poc = .{ 4, 4 } },
        .{ .header = 0x41, .frame_num = 15, .field = 1, .poc = .{ 30, 0 } },
        .{ .header = 0x41, .frame_num = 15, .field = 2, .poc = .{ 0, 30 } },
        // A non-reference picture also updates prevFrameNum and prevFrameNumOffset: 2 * (16 + 0) - 1.
        .{ .header = 0x01, .frame_num = 0, .poc = .{ 31, 31 } },
        .{ .header = 0x41, .frame_num = 1, .mmco5 = true, .poc = .{ 34, 34 } },
        // After mmco5 prevFrameNum and prevFrameNumOffset are 0.
        .{ .header = 0x41, .frame_num = 1, .poc = .{ 2, 2 } },
    });
}
