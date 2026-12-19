//! Module for managing the Decoded Picture Buffer (DPB) in H.264 video decoding.

const std = @import("std");
const DPB = @This();
const h264 = @import("../h264.zig");

const no_pts = @import("../../media.zig").no_pts;
const Logger = std.log.scoped(.h264_dpb);

pub const max_entries = 17;

ref_mask: u32,
output_mask: u32,
non_existing: u32,
prev_ref_frame_num: u16,
seq: u64,
slots: [max_entries]Slot,
slots_count: u8,

pub const Slot = struct {
    poc: [2]i32,
    frame_num: u16,
    long_ref: bool,
    long_term_idx: u8,
    frame_seq: u64,
    pts: i64,

    pub const unset: DPB.Slot = .{
        .poc = .{ 0, 0 },
        .frame_num = 0,
        .long_ref = false,
        .long_term_idx = 0,
        .frame_seq = 0,
        .pts = no_pts,
    };

    pub fn getPoc(slot: *const Slot) i32 {
        return @min(slot.poc[0], slot.poc[1]);
    }
};

pub const unset: DPB = .init(0);

pub fn init(count: u32) DPB {
    return .{
        .ref_mask = 0,
        .output_mask = 0,
        .non_existing = 0,
        .seq = 0,
        .prev_ref_frame_num = 0,
        .slots_count = @intCast(count),
        .slots = @splat(.unset),
    };
}

/// Acquires a free slot.
///
/// A return value of `null` indicates that the caller needs to output a frame to free up a slot.
pub fn acquireSlot(dpb_state: *DPB) ?u32 {
    const index = @ctz(~(dpb_state.ref_mask | dpb_state.output_mask));
    if (index < dpb_state.slots_count) return index;
    if (dpb_state.output_mask == 0) {
        dpb_state.releaseRef();
        return @ctz(~(dpb_state.ref_mask | dpb_state.output_mask));
    }
    return null;
}

pub fn markReference(dpb_state: *DPB, slot_index: u32, slice: *const h264.Slice, sps: *const h264.Sps) void {
    if (slice.nal_header.ref_idc == 0) return;
    const slot = &dpb_state.slots[slot_index];

    if (slice.nal_header.nal_type == .idr) {
        dpb_state.ref_mask = 0;
        dpb_state.prev_ref_frame_num = 0;
        dpb_state.makeRef(slot_index, if (slice.flags.long_term_reference_flag) 0 else null);
        return;
    }

    var curr_long_term_idx: ?u4 = null;
    const max_frame_num = sps.getMaxFrameNum();
    for (slice.mmco[0..slice.mmco_count]) |mmco| switch (mmco.op) {
        1 => {
            const pic_num_x: u16 = @intCast((max_frame_num + slice.frame_num - mmco.value - 1) % max_frame_num);
            dpb_state.unrefShortTerm(pic_num_x);
        },
        2 => dpb_state.unrefLongTerm(mmco.value),
        3 => {
            const pic_num_x: u16 = @intCast((max_frame_num + slice.frame_num - mmco.value - 1) % max_frame_num);
            dpb_state.unrefLongTerm(mmco.long_term_frame_idx);
            if (dpb_state.findShortTerm(pic_num_x)) |index| {
                const target = &dpb_state.slots[index];
                target.long_ref = true;
                target.long_term_idx = mmco.long_term_frame_idx;
            }
        },
        4 => dpb_state.unrefLongTermFrom(mmco.value),
        5 => {
            dpb_state.ref_mask = 0;
            const temp = @min(slot.poc[0], slot.poc[1]);
            slot.poc = .{ slot.poc[0] - temp, slot.poc[1] - temp };
            slot.frame_num = 0;
        },
        6 => {
            dpb_state.unrefLongTerm(mmco.long_term_frame_idx);
            curr_long_term_idx = mmco.long_term_frame_idx;
        },
        else => unreachable,
    };

    if (!slice.flags.adaptive_ref_pic_marking_mode_flag and @popCount(dpb_state.ref_mask) >= @max(sps.max_num_ref_frames, 1)) dpb_state.releaseRef();
    dpb_state.makeRef(slot_index, curr_long_term_idx);
    dpb_state.prev_ref_frame_num = slot.frame_num;
}

pub fn markOutput(dpb_state: *DPB, slot_index: u32) void {
    dpb_state.output_mask |= @as(u32, 1) << @intCast(slot_index);
}

pub fn markOutputDone(dpb_state: *DPB, slot_index: u32) void {
    dpb_state.output_mask &= ~(@as(u32, 1) << @intCast(slot_index));
}

pub fn isDueOutput(dpb_state: *const DPB, sps: *const h264.Sps) bool {
    return @popCount(dpb_state.output_mask) > sps.max_num_reorder_frames or
        @popCount(dpb_state.ref_mask | dpb_state.output_mask) >= dpb_state.slots_count;
}

/// Checks for gaps in frame numbers and fills them with non-existing frames if necessary.
pub fn checkGaps(dpb_state: *DPB, slice: *const h264.Slice, sps: *const h264.Sps) error{NoFreeSlot}!void {
    if (slice.nal_header.nal_type == .idr or !sps.flags.gaps_in_frame_num_value_allowed_flag) return;
    const max_frame_num = sps.getMaxFrameNum();
    const end = (max_frame_num + slice.frame_num - dpb_state.prev_ref_frame_num) % max_frame_num;
    for (0..end -| 1) |_| {
        const slot_index = dpb_state.acquireSlot() orelse return error.NoFreeSlot;
        const slot = &dpb_state.slots[slot_index];
        slot.frame_num = @intCast((dpb_state.prev_ref_frame_num + 1) % max_frame_num);
        if (@popCount(dpb_state.ref_mask) >= @max(sps.max_num_ref_frames, 1)) dpb_state.releaseRef();
        dpb_state.makeRef(slot_index, null);
        dpb_state.non_existing |= @as(u32, 1) << @intCast(slot_index);
        dpb_state.prev_ref_frame_num = slot.frame_num;
    }
}

fn makeRef(dpb_state: *DPB, slot_index: u32, long_term_idx: ?u4) void {
    dpb_state.ref_mask |= @as(u32, 1) << @intCast(slot_index);
    dpb_state.non_existing &= ~(@as(u32, 1) << @intCast(slot_index));
    dpb_state.seq += 1;
    const slot = &dpb_state.slots[slot_index];
    slot.frame_seq = dpb_state.seq;
    slot.long_ref = long_term_idx != null;
    slot.long_term_idx = long_term_idx orelse 0;
}

fn releaseRef(dpb_state: *DPB) void {
    var oldest: ?usize = null;
    var oldest_long_ref: ?usize = null;

    var refs = dpb_state.ref_mask;
    while (refs != 0) : (refs &= refs - 1) {
        const index = @ctz(refs);
        const slot = &dpb_state.slots[index];
        if (slot.long_ref) {
            if (oldest_long_ref == null or slot.frame_seq < dpb_state.slots[oldest_long_ref.?].frame_seq) oldest_long_ref = index;
            continue;
        }
        if (oldest == null or slot.frame_seq < dpb_state.slots[oldest.?].frame_seq) oldest = index;
    }

    if (oldest == null) Logger.warn("No short-term reference found, releasing oldest long-term reference", .{});
    dpb_state.ref_mask &= ~(@as(u32, 1) << @intCast(oldest orelse oldest_long_ref.?));
}

fn findShortTerm(dpb_state: *const DPB, frame_num: u16) ?u32 {
    var refs = dpb_state.ref_mask;
    while (refs != 0) : (refs &= refs - 1) {
        const index = @ctz(refs);
        const slot = &dpb_state.slots[index];
        if (!slot.long_ref and slot.frame_num == frame_num) return index;
    }
    return null;
}

fn unrefLongTermFrom(dpb_state: *DPB, first_idx: u32) void {
    var refs = dpb_state.ref_mask;
    while (refs != 0) : (refs &= refs - 1) {
        const index = @ctz(refs);
        const slot = &dpb_state.slots[index];
        if (slot.long_ref and slot.long_term_idx >= first_idx) dpb_state.ref_mask &= ~(@as(u32, 1) << @intCast(index));
    }
}

fn unrefShortTerm(dpb_state: *DPB, frame_num: u16) void {
    const index = dpb_state.findShortTerm(frame_num) orelse return;
    dpb_state.ref_mask &= ~(@as(u32, 1) << @intCast(index));
}

fn unrefLongTerm(dpb_state: *DPB, long_term_idx: u32) void {
    var refs = dpb_state.ref_mask;
    while (refs != 0) : (refs &= refs - 1) {
        const index = @ctz(refs);
        const slot = &dpb_state.slots[index];
        if (slot.long_ref and slot.long_term_idx == long_term_idx) {
            dpb_state.ref_mask &= ~(@as(u32, 1) << @intCast(index));
            return;
        }
    }
}

const testing = std.testing;

fn testSps(max_num_ref_frames: u8, allow_gaps: bool) !h264.Sps {
    var sps = try h264.Sps.parse(&.{
        0x64, 0x00, 0x0A, 0xAC, 0xD9, 0x44, 0x26, 0xC0, 0x44,
        0x00, 0x00, 0x03, 0x00, 0x04, 0x00, 0x00, 0x03, 0x00,
        0xC8, 0x3C, 0x48, 0x96, 0x58,
    });
    sps.max_num_ref_frames = max_num_ref_frames;
    sps.max_num_reorder_frames = 1;
    sps.log2_max_frame_num_minus4 = 0;
    sps.flags.gaps_in_frame_num_value_allowed_flag = allow_gaps;
    return sps;
}

// Headers: 0x65 IDR, 0x41 reference, 0x01 non-reference.
fn testSlice(header: u8, frame_num: u16, mmcos: []const h264.Slice.Mmco) h264.Slice {
    var slice: h264.Slice = undefined;
    slice.nal_header = .fromByte(header);
    slice.flags = .{ .adaptive_ref_pic_marking_mode_flag = mmcos.len > 0 };
    slice.frame_num = frame_num;
    slice.mmco_count = @intCast(mmcos.len);
    @memcpy(slice.mmco[0..mmcos.len], mmcos);
    return slice;
}

fn decode(dpb: *DPB, sps: *const h264.Sps, slice: *const h264.Slice) !u32 {
    try dpb.checkGaps(slice, sps);
    const slot_index = dpb.acquireSlot() orelse return error.NoFreeSlot;
    dpb.slots[slot_index].frame_num = slice.frame_num;
    dpb.markReference(slot_index, slice, sps);
    return slot_index;
}

fn bit(slot_index: u32) u32 {
    return @as(u32, 1) << @intCast(slot_index);
}

test "DPB: acquireSlot" {
    const sps = try testSps(4, false);
    var dpb: DPB = .init(2);
    try testing.expectEqual(0, dpb.acquireSlot());
    dpb.markOutput(0);
    try testing.expectEqual(1, dpb.acquireSlot());
    dpb.markOutputDone(0);

    const idr = try decode(&dpb, &sps, &testSlice(0x65, 0, &.{}));
    const p1 = try decode(&dpb, &sps, &testSlice(0x41, 1, &.{}));
    try testing.expectEqual(bit(idr) | bit(p1), dpb.ref_mask);

    dpb.markOutput(p1);
    try testing.expectEqual(null, dpb.acquireSlot());

    dpb.markOutputDone(p1);
    try testing.expectEqual(idr, dpb.acquireSlot());
    try testing.expectEqual(bit(p1), dpb.ref_mask);
}

test "DPB: output bookkeeping" {
    const sps = try testSps(4, false);
    var dpb: DPB = .init(4);

    dpb.markOutput(0);
    try testing.expectEqual(bit(0), dpb.output_mask);
    try testing.expect(!dpb.isDueOutput(&sps));
    // More pictures waiting than max_num_reorder_frames (1).
    dpb.markOutput(1);
    try testing.expect(dpb.isDueOutput(&sps));
    dpb.markOutputDone(0);
    dpb.markOutputDone(1);
    try testing.expectEqual(0, dpb.output_mask);

    const idr = try decode(&dpb, &sps, &testSlice(0x65, 0, &.{}));
    dpb.markOutput(idr);
    _ = try decode(&dpb, &sps, &testSlice(0x41, 1, &.{}));
    _ = try decode(&dpb, &sps, &testSlice(0x41, 2, &.{}));
    try testing.expect(!dpb.isDueOutput(&sps));
    // References and pending outputs fill all 4 slots.
    _ = try decode(&dpb, &sps, &testSlice(0x41, 3, &.{}));
    try testing.expect(dpb.isDueOutput(&sps));
}

test "DPB: sliding window releases the oldest short-term reference" {
    const sps = try testSps(2, false);
    var dpb: DPB = .init(4);
    _ = try decode(&dpb, &sps, &testSlice(0x65, 0, &.{}));
    _ = try decode(&dpb, &sps, &testSlice(0x41, 1, &.{}));
    const p2 = try decode(&dpb, &sps, &testSlice(0x41, 2, &.{}));
    const p3 = try decode(&dpb, &sps, &testSlice(0x41, 3, &.{}));
    try testing.expectEqual(bit(p2) | bit(p3), dpb.ref_mask);

    var long_term_idr = testSlice(0x65, 0, &.{});
    long_term_idr.flags.long_term_reference_flag = true;
    const lt = try decode(&dpb, &sps, &long_term_idr);
    _ = try decode(&dpb, &sps, &testSlice(0x41, 1, &.{}));
    // The long-term IDR is older but survives.
    const p = try decode(&dpb, &sps, &testSlice(0x41, 2, &.{}));
    try testing.expectEqual(bit(lt) | bit(p), dpb.ref_mask);
}

test "DPB: MMCO 1 with frame_num wrap-around" {
    const sps = try testSps(8, false);
    var dpb: DPB = .init(8);
    const idr = try decode(&dpb, &sps, &testSlice(0x65, 0, &.{}));
    _ = try decode(&dpb, &sps, &testSlice(0x41, 14, &.{}));
    const p15 = try decode(&dpb, &sps, &testSlice(0x41, 15, &.{}));
    // picNumX = 1 - (2 + 1) mod 16 = 14.
    const p1 = try decode(&dpb, &sps, &testSlice(0x41, 1, &.{.{ .op = 1, .value = 2, .long_term_frame_idx = 0 }}));
    try testing.expectEqual(bit(idr) | bit(p15) | bit(p1), dpb.ref_mask);
}

test "DPB: MMCO 2, 3, 4 and 6" {
    const sps = try testSps(8, false);
    var dpb: DPB = .init(8);
    const f0 = try decode(&dpb, &sps, &testSlice(0x65, 0, &.{}));

    // 6: the current picture becomes long-term 1.
    const f1 = try decode(&dpb, &sps, &testSlice(0x41, 1, &.{.{ .op = 6, .value = 0, .long_term_frame_idx = 1 }}));
    try testing.expect(dpb.slots[f1].long_ref);
    try testing.expectEqual(1, dpb.slots[f1].long_term_idx);

    // 6 again with index 1: the previous holder is released.
    const f2 = try decode(&dpb, &sps, &testSlice(0x41, 2, &.{.{ .op = 6, .value = 0, .long_term_frame_idx = 1 }}));
    try testing.expectEqual(bit(f0) | bit(f2), dpb.ref_mask);

    // 3: picNumX = 3 - (2 + 1) = 0, the IDR becomes long-term 3.
    const f3 = try decode(&dpb, &sps, &testSlice(0x41, 3, &.{.{ .op = 3, .value = 2, .long_term_frame_idx = 3 }}));
    try testing.expectEqual(bit(f0) | bit(f2) | bit(f3), dpb.ref_mask);
    try testing.expect(dpb.slots[f0].long_ref);
    try testing.expectEqual(3, dpb.slots[f0].long_term_idx);

    // 3 onto an index in use: the previous holder (f2) is released.
    const f4 = try decode(&dpb, &sps, &testSlice(0x41, 4, &.{.{ .op = 3, .value = 0, .long_term_frame_idx = 1 }}));
    try testing.expectEqual(bit(f0) | bit(f3) | bit(f4), dpb.ref_mask);
    try testing.expect(dpb.slots[f3].long_ref);
    try testing.expectEqual(1, dpb.slots[f3].long_term_idx);

    // 2: long-term 1 (f3) is released.
    const f5 = try decode(&dpb, &sps, &testSlice(0x41, 5, &.{.{ .op = 2, .value = 1, .long_term_frame_idx = 0 }}));
    try testing.expectEqual(bit(f0) | bit(f4) | bit(f5), dpb.ref_mask);

    // 4: MaxLongTermFrameIdx 0 releases long-term 3 (f0).
    const f6 = try decode(&dpb, &sps, &testSlice(0x41, 6, &.{.{ .op = 4, .value = 1, .long_term_frame_idx = 0 }}));
    try testing.expectEqual(bit(f4) | bit(f5) | bit(f6), dpb.ref_mask);
}

test "DPB: MMCO 5" {
    const sps = try testSps(8, false);
    var dpb: DPB = .init(8);
    _ = try decode(&dpb, &sps, &testSlice(0x65, 0, &.{}));
    _ = try decode(&dpb, &sps, &testSlice(0x41, 1, &.{}));

    const slice = testSlice(0x41, 2, &.{.{ .op = 5, .value = 0, .long_term_frame_idx = 0 }});
    const slot_index = dpb.acquireSlot().?;
    const slot = &dpb.slots[slot_index];
    slot.frame_num = slice.frame_num;
    slot.poc = .{ 4, 1 };
    dpb.markReference(slot_index, &slice, &sps);

    try testing.expectEqual(bit(slot_index), dpb.ref_mask);
    try testing.expectEqual([2]i32{ 3, 0 }, slot.poc);
    try testing.expectEqual(0, slot.frame_num);
    try testing.expectEqual(0, dpb.prev_ref_frame_num);
}

test "DPB: checkGaps fills missing frame numbers" {
    const sps = try testSps(8, true);
    var dpb: DPB = .init(8);
    _ = try decode(&dpb, &sps, &testSlice(0x65, 0, &.{}));
    _ = try decode(&dpb, &sps, &testSlice(0x41, 1, &.{}));
    _ = try decode(&dpb, &sps, &testSlice(0x41, 2, &.{}));

    const refs = dpb.ref_mask;
    try dpb.checkGaps(&testSlice(0x41, 5, &.{}), &sps);
    try testing.expectEqual(4, dpb.prev_ref_frame_num);
    try testing.expectEqual(2, @popCount(dpb.non_existing));
    try testing.expectEqual(refs | dpb.non_existing, dpb.ref_mask);
    var frame_nums: [2]u16 = undefined;
    var it = dpb.non_existing;
    for (&frame_nums) |*frame_num| {
        frame_num.* = dpb.slots[@ctz(it)].frame_num;
        it &= it - 1;
    }
    try testing.expectEqualSlices(u16, &.{ 3, 4 }, &frame_nums);

    // No gap.
    try dpb.checkGaps(&testSlice(0x41, 5, &.{}), &sps);
    try testing.expectEqual(2, @popCount(dpb.non_existing));
}

test "DPB: checkGaps with frame_num wrap-around" {
    const sps = try testSps(8, true);
    var dpb: DPB = .init(8);
    _ = try decode(&dpb, &sps, &testSlice(0x65, 0, &.{}));
    dpb.prev_ref_frame_num = 15;
    try dpb.checkGaps(&testSlice(0x41, 1, &.{}), &sps);
    try testing.expectEqual(1, @popCount(dpb.non_existing));
    try testing.expectEqual(0, dpb.slots[@ctz(dpb.non_existing)].frame_num);
    try testing.expectEqual(0, dpb.prev_ref_frame_num);
}

test "DPB: checkGaps does nothing for IDR or when gaps are not allowed" {
    const gaps = try testSps(8, true);
    const no_gaps = try testSps(8, false);
    var dpb: DPB = .init(8);
    _ = try decode(&dpb, &gaps, &testSlice(0x65, 0, &.{}));
    try dpb.checkGaps(&testSlice(0x65, 5, &.{}), &gaps);
    try dpb.checkGaps(&testSlice(0x41, 5, &.{}), &no_gaps);
    try testing.expectEqual(0, dpb.non_existing);
    try testing.expectEqual(0, dpb.prev_ref_frame_num);
}

test "DPB: checkGaps without a free slot" {
    const sps = try testSps(8, true);
    var dpb: DPB = .init(2);
    dpb.markOutput(try decode(&dpb, &sps, &testSlice(0x65, 0, &.{})));
    dpb.markOutput(try decode(&dpb, &sps, &testSlice(0x41, 1, &.{})));
    try testing.expectError(error.NoFreeSlot, dpb.checkGaps(&testSlice(0x41, 4, &.{}), &sps));
}

test "DPB: a decoded picture clears the non-existing mark of its slot" {
    const sps = try testSps(2, true);
    var dpb: DPB = .init(3);
    _ = try decode(&dpb, &sps, &testSlice(0x65, 0, &.{}));
    _ = try decode(&dpb, &sps, &testSlice(0x41, 1, &.{}));
    try dpb.checkGaps(&testSlice(0x41, 4, &.{}), &sps);
    // Frames 2 and 3 replace 0 and 1 in the window of 2.
    try testing.expectEqual(dpb.non_existing, dpb.ref_mask);

    // Frames 4 and 5 reuse the slots of the non-existing frames once they leave the window.
    _ = try decode(&dpb, &sps, &testSlice(0x41, 4, &.{}));
    _ = try decode(&dpb, &sps, &testSlice(0x41, 5, &.{}));
    try testing.expectEqual(2, @popCount(dpb.ref_mask));
    try testing.expectEqual(0, dpb.non_existing & dpb.ref_mask);
}
