const std = @import("std");

const NalIterator = @This();
const Io = std.Io;

pub const Error = error{InvalidStream} || Io.Reader.Error;

const State = enum(u2) {
    // A start code was consumed and no byte of the NAL that follows it was returned yet.
    nal_start,
    // Part of the current NAL was returned with `end_nal = false`.
    mid_nal,
    // The last NAL of the stream was returned.
    done,
};

reader: *Io.Reader,
eos: bool,
refill: bool,
state: State,

pub fn init(reader: *Io.Reader) Error!NalIterator {
    var eos = false;
    // Run `fillMore` just to check for end of stream. So in case of fixed buffer
    // we can skip returning an empty Nal at the end of the stream and a call to `fillMore` in `next()`.
    reader.fillMore() catch |err| switch (err) {
        error.EndOfStream => eos = true,
        else => |e| return e,
    };

    const start_code = try reader.peek(4);

    if (start_code[0] != 0 or start_code[1] != 0) return error.InvalidStream;
    switch (start_code[2]) {
        0 => if (start_code[3] != 1) return error.InvalidStream,
        1 => {},
        else => return error.InvalidStream,
    }

    reader.toss(if (start_code[2] == 0) 4 else 3);
    return .{
        .reader = reader,
        .eos = eos,
        .refill = false,
        .state = .nal_start,
    };
}

pub const NextResult = struct { nal_part: []const u8, end_nal: bool };

/// Returns the next NAL unit in the stream. The returned slice points to the internal buffer of the reader,
/// and is only valid until the next call to `next()`.
///
/// A NAL may be returned in several parts: `end_nal` is set on its last one.
/// Fixed buffer reader always returns complete NAL units.
pub fn next(it: *NalIterator) Error!?NextResult {
    if (it.refill) {
        it.reader.fillMore() catch |err| switch (err) {
            error.EndOfStream => it.eos = true,
            else => |e| return e,
        };
        it.refill = false;
    }
    const buffered = it.reader.buffered();

    // A stream ending right after a start code ends with an empty NAL.
    if (it.eos and buffered.len == 0) return if (it.state == .nal_start) error.InvalidStream else null;

    var search_pos: usize = 0;
    while (true) {
        const pos = std.mem.findScalarPos(u8, buffered, search_pos, 1) orelse {
            if (!it.eos and buffered.len <= 3) {
                it.refill = true;
                return .{ .nal_part = &.{}, .end_nal = false };
            }

            const len = if (it.eos) buffered.len else buffered.len - 3; // keep the last three bytes for checking the start code
            it.reader.toss(len);
            it.refill = !it.eos;
            it.state = if (it.eos) .done else .mid_nal;
            return .{ .nal_part = buffered[0..len], .end_nal = it.eos };
        };

        search_pos = pos + 1;
        if (pos < 2 or buffered[pos - 1] != 0 or buffered[pos - 2] != 0) continue;
        const start_code_len: u3 = if (pos >= 3 and buffered[pos - 3] == 0) 4 else 3;

        const nal_length = search_pos - start_code_len;
        // Without a previous part, the stream has two consecutive start codes.
        if (nal_length == 0 and it.state != .mid_nal) return error.InvalidStream;
        it.reader.toss(search_pos);
        it.state = .nal_start;
        return .{ .nal_part = buffered[0..nal_length], .end_nal = true };
    }
}

const testing = std.testing;
const h264 = @import("../h264.zig");

const Expected = struct { nal_type: h264.NalType, size: usize };
const expected = [_]Expected{
    .{ .nal_type = .aud, .size = 2 },
    .{ .nal_type = .sps, .size = 33 },
    .{ .nal_type = .pps, .size = 5 },
    .{ .nal_type = .sei, .size = 37 },
    .{ .nal_type = .sei, .size = 781 },
    .{ .nal_type = .sei, .size = 12 },
    .{ .nal_type = .sei, .size = 5 },
    .{ .nal_type = .sei, .size = 8 },
    .{ .nal_type = .idr, .size = 551 },
    .{ .nal_type = .idr, .size = 333 },
    .{ .nal_type = .idr, .size = 302 },
    .{ .nal_type = .idr, .size = 314 },
    .{ .nal_type = .idr, .size = 674 },
    .{ .nal_type = .idr, .size = 1119 },
    .{ .nal_type = .filler_data, .size = 805 },
    .{ .nal_type = .end_sequence, .size = 1 },
    .{ .nal_type = .end_stream, .size = 1 },
};

test "NalIterator: iterates over NAL units in a H.264 Annex B stream using fixed buffer" {
    const data = try std.Io.Dir.cwd().readFileAlloc(
        testing.io,
        "fixtures/h264/idr_au_eos.h264",
        testing.allocator,
        .unlimited,
    );
    defer testing.allocator.free(data);

    var reader = Io.Reader.fixed(data);
    var it = try NalIterator.init(&reader);
    for (expected) |e| {
        const nal_unit = (try it.next()).?;
        try std.testing.expectEqual(e.nal_type, h264.NalHeader.fromByte(nal_unit.nal_part[0]).nal_type);
        try std.testing.expectEqual(e.size, nal_unit.nal_part.len);
        try std.testing.expect(nal_unit.end_nal);
    }

    try std.testing.expectEqual(null, try it.next());
}

test "NalIterator: iterates over NAL units in a H.264 Annex B stream using a file reader" {
    var size: usize = 4;
    while (size <= 1024) : (size += 4) {
        var file = try std.Io.Dir.cwd().openFile(testing.io, "fixtures/h264/idr_au_eos.h264", .{
            .mode = .read_only,
        });
        defer file.close(testing.io);

        const buffer = try testing.allocator.alloc(u8, size);
        defer testing.allocator.free(buffer);

        var reader = file.reader(testing.io, buffer);
        var nal_writer = std.Io.Writer.Allocating.init(testing.allocator);
        defer nal_writer.deinit();

        var it = try NalIterator.init(&reader.interface);
        var idx: usize = 0;

        while (idx < expected.len) {
            const part = try it.next() orelse return error.TestFailed;
            try nal_writer.writer.writeAll(part.nal_part);

            if (part.end_nal) {
                const e = expected[idx];
                try std.testing.expectEqual(e.nal_type, h264.NalHeader.fromByte(nal_writer.written()[0]).nal_type);
                try std.testing.expectEqual(e.size, nal_writer.written().len);
                idx += 1;
                nal_writer.clearRetainingCapacity();
            }
        }
        try std.testing.expectEqual(null, try it.next());
    }
}
