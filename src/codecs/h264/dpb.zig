//! Module for managing the Decoded Picture Buffer (DPB) in H.264 video decoding.

const std = @import("std");
const DPB = @This();
const h264 = @import("media").codecs.h264;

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
    frame_seq: u32,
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
