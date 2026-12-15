const std = @import("std");
const h264 = @import("../h264.zig");

const H264Reader = @This();
const Io = std.Io;

nal_it: h264.NalIterator,
nal: Io.Writer.Allocating, // holds the current nal unit data
last_nal: h264.NalHeader,
last_primary_slice: ?h264.Slice,
sps: [32][]u8,
pps: [256][]u8,
active_sps: ?h264.Sps,
active_pps: ?h264.Pps,

pub fn init(allocator: std.mem.Allocator, reader: *Io.Reader) !H264Reader {
    return H264Reader{
        .nal_it = try .init(reader),
        .nal = .init(allocator),
        .last_nal = .fromByte(0),
        .sps = @splat(&.{}),
        .pps = @splat(&.{}),
        .active_sps = null,
        .active_pps = null,
        .last_primary_slice = null,
    };
}

pub fn deinit(reader: *H264Reader) void {
    const allocator = reader.nal.allocator;
    reader.nal.deinit();
    for (&reader.sps) |sps| allocator.free(sps);
    for (&reader.pps) |pps| allocator.free(pps);
}

fn reset(reader: *H264Reader) void {
    const allocator = reader.nal.allocator;
    for (&reader.sps) |*sps| allocator.free(sps.*);
    for (&reader.pps) |*pps| allocator.free(pps.*);
    reader.sps = @splat(&.{});
    reader.pps = @splat(&.{});
    reader.active_sps = null;
    reader.active_pps = null;
    reader.last_primary_slice = null;
    reader.last_nal = .fromByte(0);
}

pub fn next(reader: *H264Reader, au_buffer: []u8) !?[]const u8 {
    const allocator = reader.nal.allocator;
    var w: Io.Writer = .fixed(au_buffer);
    try writeAndClear(&w, &reader.nal);

    var refresh_parameter_sets = true;
    var have_primary_slice = reader.last_primary_slice != null;
    while (true) {
        const nal = try reader.nextNal();
        if (nal.len == 0) return if (w.buffered().len != 0) w.buffered() else null;

        const nal_header = h264.NalHeader.fromByte(nal[0]);
        const last_nal_type = reader.last_nal.nal_type;

        var slice: ?h264.Slice = null;
        switch (nal_header.nal_type) {
            .sps => {
                const sps = try h264.Sps.parse(nal[1..]);
                reader.sps[sps.seq_parameter_set_id] = try allocator.realloc(reader.sps[sps.seq_parameter_set_id], nal[1..].len);
                @memcpy(reader.sps[sps.seq_parameter_set_id], nal[1..]);
            },
            .pps => {
                _, const pps_id = try h264.Pps.getSpsAndPpsId(nal[1..]);
                reader.pps[pps_id] = try allocator.realloc(reader.pps[pps_id], nal[1..].len);
                @memcpy(reader.pps[pps_id], nal[1..]);
                if (reader.active_pps) |*pps| if (pps_id == pps.pic_parameter_set_id) {
                    reader.active_pps = null;
                };
            },
            .idr, .non_idr, .part_a => {
                if (nal_header.nal_type == .idr and refresh_parameter_sets) {
                    reader.active_pps = null;
                    reader.active_sps = null;
                    refresh_parameter_sets = false;
                }

                try reader.activateParameterSets(nal);
                slice = try h264.Slice.parse(nal, &reader.active_pps.?, &reader.active_sps.?);
            },
            else => {},
        }

        const new_access_unit = switch (@backingInt(nal_header.nal_type)) {
            6...9, 14...18 => blk: {
                if (nal_header.nal_type == .aud and !have_primary_slice and w.buffered().len != 0)
                    return error.UnexpectedNalUnit;
                reader.last_primary_slice = null;
                break :blk have_primary_slice;
            },
            1, 2, 5 => blk: {
                const redundant = slice.?.redundant_pic_cnt > 0;
                if (redundant and !have_primary_slice) return error.UnexpectedNalUnit;

                have_primary_slice = true;
                if (reader.last_primary_slice == null or redundant) break :blk false;
                if (last_nal_type == .end_sequence or differentPrimarySlices(&slice.?, &reader.last_primary_slice.?)) break :blk true;
                break :blk false;
            },
            else => false,
        };

        reader.last_nal = nal_header;
        if (slice) |*s| if (s.redundant_pic_cnt == 0) {
            reader.last_primary_slice = slice;
        };

        if (new_access_unit) return w.buffered();
        try writeAndClear(&w, &reader.nal);

        if (nal_header.nal_type == .end_stream) {
            reader.reset();
            return w.buffered();
        }
    }
}

fn nextNal(reader: *H264Reader) ![]const u8 {
    while (try reader.nal_it.next()) |part| {
        try reader.nal.writer.writeAll(part.nal_part);
        if (part.end_nal) return reader.nal.written();
    }

    return &.{};
}

fn writeAndClear(w: *Io.Writer, alloc_w: *Io.Writer.Allocating) !void {
    const nal = alloc_w.written();
    if (nal.len == 0) return;
    try w.writeAll(&[_]u8{ 0, 0, 0, 1 });
    try w.writeAll(nal);
    alloc_w.clearRetainingCapacity();
}

fn activateParameterSets(reader: *H264Reader, nal: []const u8) !void {
    const pps_id = try h264.Slice.getPpsId(nal);
    if (reader.active_pps == null or reader.active_pps.?.pic_parameter_set_id != pps_id) {
        if (reader.pps[pps_id].len == 0) return error.MissingParameterSets;
        const sps_id = try h264.Pps.getSpsId(reader.pps[pps_id]);
        if (reader.active_sps != null and reader.active_sps.?.seq_parameter_set_id != sps_id) return error.UnexpectedPPS;
        if (reader.active_sps == null) {
            if (reader.sps[sps_id].len == 0) return error.MissingParameterSets;
            reader.active_sps = try h264.Sps.parse(reader.sps[sps_id]);
        }
        reader.active_pps = try h264.Pps.parse(reader.pps[pps_id], &reader.active_sps.?);
    }
}

fn differentPrimarySlices(a: *const h264.Slice, b: *const h264.Slice) bool {
    return a.frame_num != b.frame_num or
        a.pic_parameter_set_id != b.pic_parameter_set_id or
        a.flags.bottom_field_flag != b.flags.bottom_field_flag or
        (a.nal_header.ref_idc != b.nal_header.ref_idc and (a.nal_header.ref_idc == 0 or b.nal_header.ref_idc == 0)) or
        a.flags.field_pic_flag != b.flags.field_pic_flag or
        a.idr_pic_id != b.idr_pic_id or
        (a.nal_header.nal_type == .idr) != (b.nal_header.nal_type == .idr) or
        a.pic_order_cnt_lsb != b.pic_order_cnt_lsb or
        a.delta_pic_order_cnt_bottom != b.delta_pic_order_cnt_bottom or
        a.delta_pic_order_cnt[0] != b.delta_pic_order_cnt[0] or
        a.delta_pic_order_cnt[1] != b.delta_pic_order_cnt[1];
}

const testing = std.testing;

fn expectAccessUnitSizes(path: []const u8, expected: []const usize) !void {
    const io = testing.io;
    var file = try std.Io.Dir.cwd().openFile(io, path, .{ .mode = .read_only });
    defer file.close(io);

    var buffer: [4096]u8 = undefined;
    var file_reader = file.reader(io, &buffer);
    var reader = try H264Reader.init(testing.allocator, &file_reader.interface);
    defer reader.deinit();

    var au_buffer: [64 * 1024]u8 = undefined;
    var sizes: std.ArrayList(usize) = .empty;
    defer sizes.deinit(testing.allocator);
    while (try reader.next(&au_buffer)) |au| {
        try sizes.append(testing.allocator, au.len);
        if (sizes.items.len > expected.len) break;
    }
    try testing.expectEqualSlices(usize, expected, sizes.items);
}

fn expectFirstAccessUnitError(path: []const u8, expected: anyerror) !void {
    const io = testing.io;
    var file = try std.Io.Dir.cwd().openFile(io, path, .{ .mode = .read_only });
    defer file.close(io);

    var buffer: [4096]u8 = undefined;
    var file_reader = file.reader(io, &buffer);
    var reader = try H264Reader.init(testing.allocator, &file_reader.interface);
    defer reader.deinit();

    var au_buffer: [64 * 1024]u8 = undefined;
    try testing.expectError(expected, reader.next(&au_buffer));
}

test "access units: AUD before every picture" {
    try expectAccessUnitSizes("fixtures/h264/aud.h264", &.{ 2632, 607, 324, 319, 2146, 591, 333, 340 });
}

test "access units: AUD with repeated parameter sets" {
    try expectAccessUnitSizes("fixtures/h264/aud_repeat.h264", &.{ 2574, 442, 334, 2157, 496, 315, 2104, 390 });
}

test "access units: all IDR" {
    try expectAccessUnitSizes("fixtures/h264/all_intra.h264", &.{ 3019, 1642, 1585, 1671, 1664, 1659, 1676, 1543 });
}

test "access units: SEI before every picture" {
    try expectAccessUnitSizes("fixtures/h264/hrd_sei.h264", &.{ 4334, 1379, 782, 661, 3870, 1255, 751, 715 });
}

test "access units: filler data after slices" {
    try expectAccessUnitSizes("fixtures/h264/hrd_filler.h264", &.{ 5720, 2746, 1586, 4959, 10004, 10003, 10003, 10003 });
}

test "access units: MBAFF" {
    try expectAccessUnitSizes("fixtures/h264/mbaff.h264", &.{ 2652, 649, 345, 320, 2183, 591, 342, 341 });
}

// Two streams joined by an end of stream NAL unit (type 11): it closes the 4th access unit, then the reader
// starts over and the second stream is read with its own SPS and PPS.
test "access units: data after end of stream" {
    try expectAccessUnitSizes("fixtures/h264/eostream_concat.h264", &.{ 1538, 41, 13, 18, 1538, 41, 13, 13 });
}

// The stream after end of stream has no SPS/PPS: the ones of the first stream must not be reused.
test "access units: parameter sets dropped at end of stream" {
    const io = testing.io;
    var file = try std.Io.Dir.cwd().openFile(io, "fixtures/h264/eostream_no_parameter_sets.h264", .{ .mode = .read_only });
    defer file.close(io);

    var buffer: [4096]u8 = undefined;
    var file_reader = file.reader(io, &buffer);
    var reader = try H264Reader.init(testing.allocator, &file_reader.interface);
    defer reader.deinit();

    var au_buffer: [64 * 1024]u8 = undefined;
    for ([_]usize{ 1538, 41, 13, 18 }) |size| {
        const au = (try reader.next(&au_buffer)).?;
        try testing.expectEqual(size, au.len);
    }
    try testing.expectError(error.MissingParameterSets, reader.next(&au_buffer));
}

test "access units: IDR without PPS" {
    try expectFirstAccessUnitError("fixtures/h264/missing_pps.h264", error.MissingParameterSets);
}

test "access units: IDR without SPS" {
    try expectFirstAccessUnitError("fixtures/h264/missing_sps.h264", error.MissingParameterSets);
}
