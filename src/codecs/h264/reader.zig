const std = @import("std");
const h264 = @import("../h264.zig");

const H264Reader = @This();
const Io = std.Io;

pub const Error = error{
    /// A slice refers to a PPS, or a PPS to an SPS, that was not received yet.
    MissingParameterSets,
    /// A non-IDR slice activates a PPS that refers to an SPS other than the active one.
    UnexpectedPPS,
    /// A received nal unit violates the access unit order rules.
    ///
    ///e.g: an AUD received after sps/pps but before any slice, or a redundant slice received before any primary slice.
    UnexpectedNalUnit,
    /// An SPS, PPS or slice header is malformed or truncated.
    ParseError,
    /// The provided buffer is too small to hold the access unit.
    BufferTooSmall,
} || h264.NalIterator.Error || std.mem.Allocator.Error;

const PictureKey = packed struct(u156) {
    delta_pic_order_cnt_bottom: i32,
    delta_pic_order_cnt_0: i32,
    delta_pic_order_cnt_1: i32,
    frame_num: u16,
    idr_pic_id: u16,
    pic_order_cnt_lsb: u16,
    pic_parameter_set_id: u8,
    field_pic: bool,
    bottom_field: bool,
    is_reference: bool,
    is_idr: bool,

    const init: PictureKey = @fromBackingInt(0);

    fn fromSlice(slice: *const h264.Slice) PictureKey {
        return .{
            .delta_pic_order_cnt_bottom = slice.delta_pic_order_cnt_bottom,
            .delta_pic_order_cnt_0 = slice.delta_pic_order_cnt[0],
            .delta_pic_order_cnt_1 = slice.delta_pic_order_cnt[1],
            .frame_num = slice.frame_num,
            .idr_pic_id = slice.idr_pic_id,
            .pic_order_cnt_lsb = slice.pic_order_cnt_lsb,
            .pic_parameter_set_id = slice.pic_parameter_set_id,
            .field_pic = slice.flags.field_pic_flag,
            .bottom_field = slice.flags.bottom_field_flag,
            .is_reference = slice.nal_header.ref_idc != 0,
            .is_idr = slice.nal_header.nal_type == .idr,
        };
    }
};

nal_it: h264.NalIterator,
nal: Io.Writer.Allocating, // holds the current nal unit data
nal_bytes: []const u8,

last_nal: h264.NalHeader,
have_primary_slice: bool,
last_primary: PictureKey,
sps: [32][]u8,
pps: [256][]u8,
active_sps: ?h264.Sps,
active_pps: ?h264.Pps,
/// offset in the user buffer where the next access unit will be written
///
/// This is used to track how many bytes written when the buffer is small to hold the access unit.
write_offset: usize,

pub fn init(allocator: std.mem.Allocator, reader: *Io.Reader) !H264Reader {
    return H264Reader{
        .nal_it = try .init(reader),
        .nal = .init(allocator),
        .nal_bytes = &.{},
        .last_nal = .fromByte(0),
        .sps = @splat(&.{}),
        .pps = @splat(&.{}),
        .active_sps = null,
        .active_pps = null,
        .have_primary_slice = false,
        .last_primary = .init,
        .write_offset = 0,
    };
}

pub fn deinit(reader: *H264Reader) void {
    const allocator = reader.nal.allocator;
    reader.nal.deinit();
    for (&reader.sps) |sps| allocator.free(sps);
    for (&reader.pps) |pps| allocator.free(pps);
}

/// Returns the next access unit in the stream, or null if the end of stream was reached.
///
/// If the buffer is small to hold the access unit, the user needs to call `next()` again with the same buffer to continue
/// writing the access unit. Care must be taken when providing a new buffer, data already written should not be overwritten.
pub fn next(reader: *H264Reader, au_buffer: []u8) Error!?[]const u8 {
    if (reader.write_offset >= au_buffer.len) return error.BufferTooSmall;

    const allocator = reader.nal.allocator;
    var w: Io.Writer = .fixed(au_buffer);
    w.advance(reader.write_offset);
    if (try reader.writeAndClear(&w, reader.nal_bytes)) {
        reader.reset();
        return w.buffered();
    }

    var refresh_parameter_sets = true;
    while (true) {
        const nal = try reader.nextNal();
        if (nal.len == 0) {
            reader.write_offset = 0;
            return if (w.buffered().len != 0) w.buffered() else null;
        }

        const nal_header = h264.NalHeader.fromByte(nal[0]);
        const last_nal_type = reader.last_nal.nal_type;

        var slice: ?h264.Slice = null;
        switch (nal_header.nal_type) {
            .sps => {
                const sps = h264.Sps.parse(nal[1..]) catch return error.ParseError;
                reader.sps[sps.seq_parameter_set_id] = try allocator.realloc(reader.sps[sps.seq_parameter_set_id], nal[1..].len);
                @memcpy(reader.sps[sps.seq_parameter_set_id], nal[1..]);
            },
            .pps => {
                _, const pps_id = h264.Pps.getSpsAndPpsId(nal[1..]) catch return error.ParseError;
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
                slice = h264.Slice.parse(nal, &reader.active_pps.?, &reader.active_sps.?) catch return error.ParseError;
            },
            else => {},
        }

        const new_access_unit = switch (@backingInt(nal_header.nal_type)) {
            6...9, 14...18 => blk: {
                if (nal_header.nal_type == .aud and !reader.have_primary_slice and w.buffered().len != 0)
                    return error.UnexpectedNalUnit;
                const new = reader.have_primary_slice;
                reader.have_primary_slice = false;
                break :blk new;
            },
            1, 2, 5 => blk: {
                if (slice.?.redundant_pic_cnt > 0) {
                    if (!reader.have_primary_slice) return error.UnexpectedNalUnit;
                    break :blk false;
                }

                const key: PictureKey = .fromSlice(&slice.?);
                const new = reader.have_primary_slice and
                    (last_nal_type == .end_sequence or key != reader.last_primary);
                reader.have_primary_slice = true;
                reader.last_primary = key;
                break :blk new;
            },
            else => false,
        };

        reader.last_nal = nal_header;

        if (new_access_unit) {
            reader.write_offset = 0;
            return w.buffered();
        }

        if (try reader.writeAndClear(&w, nal)) {
            reader.reset();
            return w.buffered();
        }
    }
}

fn reset(reader: *H264Reader) void {
    const allocator = reader.nal.allocator;
    for (&reader.sps) |*sps| allocator.free(sps.*);
    for (&reader.pps) |*pps| allocator.free(pps.*);
    reader.sps = @splat(&.{});
    reader.pps = @splat(&.{});
    reader.active_sps = null;
    reader.active_pps = null;
    reader.have_primary_slice = false;
    reader.last_primary = .init;
    reader.last_nal = .fromByte(0);
    reader.write_offset = 0;
}

fn nextNal(reader: *H264Reader) ![]const u8 {
    const next_part = try reader.nal_it.next() orelse return &.{};
    if (next_part.end_nal) {
        reader.nal_bytes = next_part.nal_part;
        return reader.nal_bytes;
    }

    reader.nal.writer.writeAll(next_part.nal_part) catch return error.OutOfMemory;
    while (try reader.nal_it.next()) |part| {
        reader.nal.writer.writeAll(part.nal_part) catch return error.OutOfMemory;
        if (part.end_nal) break;
    }

    reader.nal_bytes = reader.nal.written();
    return reader.nal_bytes;
}

fn writeAndClear(r: *H264Reader, w: *Io.Writer, nal: []const u8) !bool {
    if (nal.len == 0) return false;
    if (w.buffer.len - w.end < h264.annexb_start_code.len + nal.len) return error.BufferTooSmall;
    w.writeAll(&h264.annexb_start_code) catch unreachable;
    w.writeAll(nal) catch unreachable;
    r.write_offset = w.end;
    r.nal.clearRetainingCapacity();
    r.nal_bytes = &.{};
    return h264.NalHeader.fromByte(nal[0]).nal_type == .end_stream;
}

fn activateParameterSets(reader: *H264Reader, nal: []const u8) !void {
    const pps_id = h264.Slice.getPpsId(nal) catch return error.ParseError;
    if (reader.active_pps == null or reader.active_pps.?.pic_parameter_set_id != pps_id) {
        if (reader.pps[pps_id].len == 0) return error.MissingParameterSets;
        const sps_id = h264.Pps.getSpsId(reader.pps[pps_id]) catch return error.ParseError;
        if (reader.active_sps != null and reader.active_sps.?.seq_parameter_set_id != sps_id) return error.UnexpectedPPS;
        if (reader.active_sps == null) {
            if (reader.sps[sps_id].len == 0) return error.MissingParameterSets;
            reader.active_sps = h264.Sps.parse(reader.sps[sps_id]) catch return error.ParseError;
        }
        reader.active_pps = h264.Pps.parse(reader.pps[pps_id], &reader.active_sps.?) catch return error.ParseError;
    }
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
    while (try reader.next(&au_buffer)) |au| try sizes.append(testing.allocator, au.len);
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

test "access units: buffer too small" {
    const expected = &[_]usize{ 2632, 607, 324, 319, 2146, 591, 333, 340 };

    const io = testing.io;
    var file = try std.Io.Dir.cwd().openFile(io, "fixtures/h264/aud.h264", .{ .mode = .read_only });
    defer file.close(io);

    var buffer: [4096]u8 = undefined;
    var file_reader = file.reader(io, &buffer);
    var reader = try H264Reader.init(testing.allocator, &file_reader.interface);
    defer reader.deinit();

    var au_buffer: [64 * 1024]u8 = undefined;
    var sizes: std.ArrayList(usize) = .empty;
    defer sizes.deinit(testing.allocator);

    while (true) {
        var size: usize = 16;
        const au = blk: {
            while (true) : (size = @min(au_buffer.len, size * 2)) {
                break :blk reader.next(au_buffer[0..size]) catch |err| switch (err) {
                    error.BufferTooSmall => continue,
                    else => return err,
                };
            }
        };

        if (au == null) break;
        try sizes.append(testing.allocator, au.?.len);
    }

    try testing.expectEqualSlices(usize, expected, sizes.items);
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
