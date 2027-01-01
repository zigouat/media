const std = @import("std");

const Io = std.Io;
const Reader = std.Io.Reader;
const assert = std.debug.assert;

pub const BitReader = struct {
    reader: *Reader,
    // Valid bits are left-justified: the next bit to read is bit 63.
    acc: u64 = 0,
    bit_count: u7 = 0,

    pub fn init(reader: *Reader) BitReader {
        return BitReader{ .reader = reader };
    }

    pub fn peekBit(self: *BitReader) Reader.Error!u1 {
        if (self.bit_count == 0) self.fill();
        if (self.bit_count == 0) return error.EndOfStream;
        return @intCast(self.acc >> 63);
    }

    pub fn skipBit(self: *BitReader) Reader.Error!void {
        if (self.bit_count == 0) self.fill();
        if (self.bit_count == 0) return error.EndOfStream;
        self.consume(1);
    }

    pub fn takeBit(self: *BitReader) Reader.Error!u1 {
        if (self.bit_count == 0) self.fill();
        if (self.bit_count == 0) return error.EndOfStream;
        const bit: u1 = @intCast(self.acc >> 63);
        self.consume(1);
        return bit;
    }

    pub fn takeBits(self: *BitReader, comptime T: type, count: usize) Reader.Error!T {
        assert(@typeInfo(T).int.bits >= count);
        if (count == 0) return 0;
        if (self.bit_count < count) self.fill();
        if (self.bit_count < count) return error.EndOfStream;

        const result = self.acc >> @intCast(64 - count);
        self.consume(@intCast(count));
        return @intCast(result);
    }

    /// Reads an signed/unsigned Exp-Golomb coded integer. Values wider than `T` are truncated.
    pub fn takeExpGolomb(self: *BitReader, comptime T: type) Reader.Error!T {
        if (self.bit_count == 0) self.fill();
        if (self.bit_count == 0) return error.EndOfStream;

        var leading_zeros: u7 = @clz(self.acc);
        while (leading_zeros >= self.bit_count) {
            const before = self.bit_count;
            self.fill();
            if (self.bit_count == before) return error.EndOfStream;
            leading_zeros = @clz(self.acc);
        }

        const total = 2 * leading_zeros + 1;
        if (self.bit_count < total) {
            self.fill();
            if (self.bit_count < total) return error.EndOfStream;
        }

        const code: u64 = (self.acc >> @intCast(64 - total)) - 1;
        self.consume(total);

        return switch (@typeInfo(T).int.signedness) {
            .unsigned => @truncate(code),
            .signed => blk: {
                const magnitude: i64 = @intCast((code + 1) >> 1);
                const value = if (code & 1 == 1) magnitude else -magnitude;
                break :blk @truncate(value);
            },
        };
    }

    pub fn takeExpGolombInRange(self: *BitReader, comptime T: type, comptime min: comptime_int, comptime max: comptime_int) (Reader.Error || error{ParseError})!T {
        comptime assert(min >= std.math.minInt(T) and max <= std.math.maxInt(T));
        const Wide = switch (@typeInfo(T).int.signedness) {
            .unsigned => u32,
            .signed => i32,
        };
        const value = try self.takeExpGolomb(Wide);
        if (value < min or value > max) return error.ParseError;
        return @intCast(value);
    }

    // more_rbsp_data() (7.2): true while bits remain before the rbsp_stop_one_bit.
    // The underlying data must not have trailing zero bytes, so the stop bit is in the last byte.
    pub fn moreRbspData(self: *BitReader) bool {
        self.fill();
        if (self.bit_count > 56) return true;
        return @ctz(self.acc) < 63;
    }

    fn fill(self: *BitReader) void {
        while (self.bit_count <= 56) {
            const byte = self.reader.takeByte() catch break;
            self.acc |= @as(u64, byte) << @intCast(56 - self.bit_count);
            self.bit_count += 8;
        }
    }

    fn consume(self: *BitReader, count: u7) void {
        self.acc = if (count == 64) 0 else self.acc << @intCast(count);
        self.bit_count -= count;
    }

    test "takeBit" {
        const data = [_]u8{ 0b10101010, 0b11001100 };
        var reader = Reader.fixed(&data);
        var bit_reader = BitReader.init(&reader);

        try std.testing.expectEqual(1, bit_reader.takeBit());
        try std.testing.expectEqual(0, bit_reader.takeBit());
        try std.testing.expectEqual(1, bit_reader.takeBit());
        try std.testing.expectEqual(0, bit_reader.takeBit());
        try std.testing.expectEqual(1, bit_reader.takeBit());
        try std.testing.expectEqual(0, bit_reader.takeBit());
        try std.testing.expectEqual(1, bit_reader.takeBit());
        try std.testing.expectEqual(0, bit_reader.takeBit());

        try std.testing.expectEqual(1, bit_reader.takeBit());
        try std.testing.expectEqual(1, bit_reader.takeBit());
        try std.testing.expectEqual(0, bit_reader.takeBit());
        try std.testing.expectEqual(0, bit_reader.takeBit());
        try std.testing.expectEqual(1, bit_reader.takeBit());
        try std.testing.expectEqual(1, bit_reader.takeBit());
        try std.testing.expectEqual(0, bit_reader.takeBit());
        try std.testing.expectEqual(0, bit_reader.takeBit());

        try std.testing.expectError(Reader.Error.EndOfStream, bit_reader.takeBit());
    }

    test "takeBits" {
        const data = [_]u8{ 0b10101010, 0b11001100 };
        var reader = Reader.fixed(&data);
        var bit_reader = BitReader.init(&reader);

        try std.testing.expectEqual(10, bit_reader.takeBits(u4, 4));
        try std.testing.expectEqual(5, bit_reader.takeBits(u3, 3));
        try std.testing.expectEqual(102, bit_reader.takeBits(u8, 8));

        try std.testing.expectError(Reader.Error.EndOfStream, bit_reader.takeBits(u2, 2));
    }

    test "peekBit does not advance position" {
        // 0b10110100 bits MSB-first: 1, 0, 1, 1, 0, 1, 0, 0
        const data = [_]u8{0b10110100};
        var reader = Reader.fixed(&data);
        var bit_reader = BitReader.init(&reader);

        // Repeated peeks return the same bit
        try std.testing.expectEqual(1, bit_reader.peekBit());
        try std.testing.expectEqual(1, bit_reader.peekBit());

        _ = try bit_reader.takeBit(); // consume bit 0 (=1)
        try std.testing.expectEqual(0, bit_reader.peekBit()); // bit 1
        try std.testing.expectEqual(0, bit_reader.peekBit()); // still bit 1
        _ = try bit_reader.takeBit(); // consume bit 1 (=0)
        try std.testing.expectEqual(1, bit_reader.peekBit()); // bit 2
    }

    test "peekBit returns EndOfStream on empty reader" {
        const data = [_]u8{};
        var reader = Reader.fixed(&data);
        var bit_reader = BitReader.init(&reader);

        try std.testing.expectError(Reader.Error.EndOfStream, bit_reader.peekBit());
    }

    test "skipBit advances past bits" {
        // 0b10110100 bits MSB-first: 1, 0, 1, 1, 0, 1, 0, 0
        const data = [_]u8{0b10110100};
        var reader = Reader.fixed(&data);
        var bit_reader = BitReader.init(&reader);

        _ = try bit_reader.takeBit(); // consume bit 0 (=1), bit_pos=1
        try bit_reader.skipBit(); // skip bit 1 (=0), bit_pos=2
        try std.testing.expectEqual(1, bit_reader.takeBit()); // bit 2
        try std.testing.expectEqual(1, bit_reader.takeBit()); // bit 3
        try bit_reader.skipBit(); // skip bit 4 (=0), bit_pos=5
        try std.testing.expectEqual(1, bit_reader.takeBit()); // bit 5
    }

    test "takeExpGolombUint" {
        // Encoding (this implementation's scheme):
        //   value 1 → "1"      (1 bit)
        //   value 2 → "010"    (3 bits)
        //   value 3 → "011"    (3 bits)
        // Packed: 1 010 011 x = 0b10100110 = 0xA6 (last bit unused)
        const data = [_]u8{0b10100110};
        var reader = Reader.fixed(&data);
        var bit_reader = BitReader.init(&reader);

        try std.testing.expectEqual(0, bit_reader.takeExpGolomb(u8));
        try std.testing.expectEqual(1, bit_reader.takeExpGolomb(u8));
        try std.testing.expectEqual(2, bit_reader.takeExpGolomb(u8));
    }

    test "takeExpGolombUint larger values" {
        // value 4 → "00100"   (5 bits)
        // value 5 → "00101"   (5 bits)
        // Packed: 00100 00101 xx = 0b00100001 0b01xxxxxx
        //                       = 0b00100001 = 0x21, 0b01000000 = 0x40
        const data = [_]u8{ 0b00100001, 0b01000000 };
        var reader = Reader.fixed(&data);
        var bit_reader = BitReader.init(&reader);

        try std.testing.expectEqual(3, bit_reader.takeExpGolomb(u8));
        try std.testing.expectEqual(4, bit_reader.takeExpGolomb(u8));
    }

    test "takeExpGolombInt" {
        // Signed mapping: num=0 → 0, num=1 → 1, num=2 → -1
        //   0 → "1"      (1 bit)
        //   1 → "010"    (3 bits)
        //  -1 → "011"    (3 bits)
        // Packed: 1 010 011 x = 0b10100110 = 0xA6 (last bit unused)
        const data = [_]u8{0b10100110};
        var reader = Reader.fixed(&data);
        var bit_reader = BitReader.init(&reader);

        try std.testing.expectEqual(0, bit_reader.takeExpGolomb(i8));
        try std.testing.expectEqual(1, bit_reader.takeExpGolomb(i8));
        try std.testing.expectEqual(-1, bit_reader.takeExpGolomb(i8));
    }

    test "takeExpGolombInt larger values" {
        // Signed mapping: num=3 → 2, num=4 → -2
        //   2 → "00100"  (5 bits)
        //  -2 → "00101"  (5 bits)
        // Packed: 00100 00101 xx = 0b00100001 0b01xxxxxx
        //                       = 0b00100001 = 0x21, 0b01000000 = 0x40
        const data = [_]u8{ 0b00100001, 0b01000000 };
        var reader = Reader.fixed(&data);
        var bit_reader = BitReader.init(&reader);

        try std.testing.expectEqual(2, bit_reader.takeExpGolomb(i8));
        try std.testing.expectEqual(-2, bit_reader.takeExpGolomb(i8));
    }

    test "moreRbspData" {
        // x264 4:2:0 PPS: transform_8x8_mode_flag is bit 26, the stop bit is bit 33.
        const pps = [_]u8{ 0xEB, 0xE3, 0xCB, 0x22, 0xC0 };
        var reader = Reader.fixed(&pps);
        var bit_reader = BitReader.init(&reader);
        _ = try bit_reader.takeBits(u26, 26);
        try std.testing.expect(bit_reader.moreRbspData());
        _ = try bit_reader.takeBits(u7, 7);
        try std.testing.expect(!bit_reader.moreRbspData());

        // A zero data bit before the stop bit still counts as data.
        var zero_reader = Reader.fixed(&.{0b0100_0000});
        var zero_bit_reader = BitReader.init(&zero_reader);
        try std.testing.expect(zero_bit_reader.moreRbspData());
        _ = try zero_bit_reader.takeBit();
        try std.testing.expect(!zero_bit_reader.moreRbspData());

        // More than 56 bits left: the stop bit is not loaded yet.
        var long_reader = Reader.fixed(&(@as([9]u8, @splat(0)) ++ [_]u8{0x80}));
        var long_bit_reader = BitReader.init(&long_reader);
        try std.testing.expect(long_bit_reader.moreRbspData());

        var empty_reader = Reader.fixed(&.{});
        var empty_bit_reader = BitReader.init(&empty_reader);
        try std.testing.expect(!empty_bit_reader.moreRbspData());
    }

    test "takeExpGolomb truncates values wider than the result type" {
        // 5 → "00110", 2 → "00100", -2 → "00101"
        // Packed: 00110 00100 00101 x = 0b00110001 0b00001010
        const data = [_]u8{ 0b00110001, 0b00001010 };
        var reader = Reader.fixed(&data);
        var bit_reader = BitReader.init(&reader);

        try std.testing.expectEqual(1, bit_reader.takeExpGolomb(u2));
        try std.testing.expectEqual(-2, bit_reader.takeExpGolomb(i2));
        try std.testing.expectEqual(-2, bit_reader.takeExpGolomb(i2));
    }
};

pub const SeekableReader = struct {
    reader: *Reader,
    vtable: *const VTable,

    pub const VTable = struct {
        /// Seeks to the given position in the stream. The position is in bytes from the start of the stream.
        seek: *const fn (self: *Reader, pos: u64) error{SeekFailed}!void,
        /// Returns the current position in the stream, ignoring any buffered data.
        pos: *const fn (self: *const Reader) u64,
    };

    pub fn seekTo(seek_reader: *SeekableReader, pos: u64) error{SeekFailed}!void {
        try seek_reader.vtable.seek(seek_reader.reader, pos);
    }

    pub fn seekBy(seek_reader: *SeekableReader, offset: i64) error{SeekFailed}!void {
        const pos = std.math.add(i64, @intCast(seek_reader.getPos()), offset) catch return error.SeekFailed;
        if (pos < 0) return error.SeekFailed;
        try seek_reader.vtable.seek(seek_reader.reader, @intCast(pos));
    }

    /// Returns the position of the next byte to read, whatever is already buffered.
    pub fn getPos(seek_reader: *const SeekableReader) u64 {
        return seek_reader.vtable.pos(seek_reader.reader) - seek_reader.reader.bufferedLen();
    }

    /// Builds a SeekableReader from a File.Reader.
    pub fn fromFileReader(reader: *Io.File.Reader) SeekableReader {
        return .{
            .reader = &reader.interface,
            .vtable = &.{
                .seek = fileSeekTo,
                .pos = filePos,
            },
        };
    }

    /// Builds a SeekableReader from a fixed-size reader.
    pub fn fromFixedReader(reader: *Io.Reader) SeekableReader {
        return .{
            .reader = reader,
            .vtable = &.{
                .seek = fixedSeekTo,
                .pos = fixedPos,
            },
        };
    }

    fn fileSeekTo(reader: *Io.Reader, pos: u64) error{SeekFailed}!void {
        const file_reader: *Io.File.Reader = @alignCast(@fieldParentPtr("interface", reader));
        file_reader.seekTo(pos) catch return error.SeekFailed;
    }

    fn filePos(reader: *const Io.Reader) u64 {
        const file_reader: *const Io.File.Reader = @alignCast(@fieldParentPtr("interface", reader));
        return file_reader.pos;
    }

    fn fixedSeekTo(reader: *Io.Reader, pos: u64) error{SeekFailed}!void {
        if (pos > reader.end) return error.SeekFailed;
        reader.seek = @intCast(pos);
    }

    fn fixedPos(reader: *const Io.Reader) u64 {
        return reader.end;
    }

    test "getPos: position of the next byte to read" {
        const io = std.testing.io;
        var tmp = std.testing.tmpDir(.{});
        defer tmp.cleanup();
        try tmp.dir.writeFile(io, .{ .sub_path = "data", .data = "0123456789abcdefghij" });
        const file = try tmp.dir.openFile(io, "data", .{});
        defer file.close(io);

        var buffer: [8]u8 = undefined;
        var file_reader = file.reader(io, &buffer);
        var seek_reader: SeekableReader = .fromFileReader(&file_reader);
        try std.testing.expectEqual(0, seek_reader.getPos());

        try std.testing.expectEqualStrings("012", try seek_reader.reader.take(3));
        const pos = seek_reader.getPos();
        try std.testing.expectEqual(3, pos);

        _ = try seek_reader.reader.take(8);
        try seek_reader.seekTo(pos);
        try std.testing.expectEqual('3', try seek_reader.reader.takeByte());

        try seek_reader.seekBy(6);
        try std.testing.expectEqual(10, seek_reader.getPos());
        try std.testing.expectEqual('a', try seek_reader.reader.takeByte());
    }

    test "fromFixedReader: seek up to the end" {
        var reader: Reader = .fixed("0123456789");
        var seek_reader: SeekableReader = .fromFixedReader(&reader);
        try std.testing.expectEqual(0, seek_reader.getPos());

        try std.testing.expectEqualStrings("0123", try seek_reader.reader.take(4));
        try std.testing.expectEqual(4, seek_reader.getPos());
        try seek_reader.seekBy(-3);
        try std.testing.expectEqual('1', try seek_reader.reader.takeByte());

        try seek_reader.seekTo(10);
        try std.testing.expectEqual(10, seek_reader.getPos());
        try std.testing.expectError(error.EndOfStream, seek_reader.reader.takeByte());
        try seek_reader.seekTo(seek_reader.getPos());

        try seek_reader.seekTo(9);
        try std.testing.expectEqual('9', try seek_reader.reader.takeByte());
    }

    test "fromFixedReader: a failed seek does not move the reader" {
        var reader: Reader = .fixed("0123456789");
        var seek_reader: SeekableReader = .fromFixedReader(&reader);
        try seek_reader.seekTo(4);

        try std.testing.expectError(error.SeekFailed, seek_reader.seekTo(11));
        try std.testing.expectError(error.SeekFailed, seek_reader.seekTo(std.math.maxInt(u64)));
        try std.testing.expectError(error.SeekFailed, seek_reader.seekBy(7));
        try std.testing.expectError(error.SeekFailed, seek_reader.seekBy(-5));
        try std.testing.expectError(error.SeekFailed, seek_reader.seekBy(std.math.minInt(i64)));
        try std.testing.expectError(error.SeekFailed, seek_reader.seekBy(std.math.maxInt(i64)));
        try std.testing.expectEqual('4', try seek_reader.reader.takeByte());
    }
};

pub const SeekableWriter = struct {
    writer: *Io.Writer,
    /// A reader, needed when the written data is read back.
    reader: ?*Io.Reader = null,
    vtable: *const VTable,

    pub const VTable = struct {
        /// Seeks to the given position in the stream. The position is in bytes from the start of the stream.
        seek: *const fn (self: *Io.Writer, pos: u64) error{SeekFailed}!void,
        /// Returns the current position in the stream, ignoring any buffered data.
        pos: *const fn (self: *const Io.Writer) u64,
    };

    pub fn seekTo(seek_writer: *SeekableWriter, pos: u64) error{SeekFailed}!void {
        try seek_writer.vtable.seek(seek_writer.writer, pos);
    }

    pub fn seekBy(seek_writer: *SeekableWriter, offset: i64) error{SeekFailed}!void {
        const pos = std.math.add(i64, @intCast(seek_writer.getPos()), offset) catch return error.SeekFailed;
        if (pos < 0) return error.SeekFailed;
        try seek_writer.vtable.seek(seek_writer.writer, @intCast(pos));
    }

    /// Returns the position of the next byte to write, counting the bytes still buffered.
    pub fn getPos(seek_writer: *const SeekableWriter) u64 {
        return seek_writer.vtable.pos(seek_writer.writer) + seek_writer.writer.buffered().len;
    }

    pub fn flush(seek_writer: *SeekableWriter) Io.Writer.Error!void {
        try seek_writer.writer.flush();
    }

    pub fn fromFileWriter(writer: *Io.File.Writer) SeekableWriter {
        return .{
            .writer = &writer.interface,
            .vtable = &.{
                .seek = fileSeekTo,
                .pos = filePos,
            },
        };
    }

    pub fn fromFileWriterAndReader(writer: *Io.File.Writer, reader: *Io.File.Reader) SeekableWriter {
        return .{
            .writer = &writer.interface,
            .reader = &reader.interface,
            .vtable = &.{
                .seek = fileSeekTo,
                .pos = filePos,
            },
        };
    }

    pub fn fromMemoryWriter(memory_writer: *SeekableMemoryWriter) SeekableWriter {
        return .{
            .writer = &memory_writer.writer.writer,
            .vtable = &.{
                .seek = SeekableMemoryWriter.seekTo,
                .pos = SeekableMemoryWriter.getPos,
            },
        };
    }

    fn fileSeekTo(writer: *Io.Writer, pos: u64) error{SeekFailed}!void {
        const file_writer: *Io.File.Writer = @alignCast(@fieldParentPtr("interface", writer));
        file_writer.seekTo(pos) catch return error.SeekFailed;
    }

    fn filePos(writer: *const Io.Writer) u64 {
        const file_writer: *const Io.File.Writer = @alignCast(@fieldParentPtr("interface", writer));
        return file_writer.pos;
    }

    test "SeekableWriter.getPos: position of the next byte to write" {
        var memory_writer = SeekableMemoryWriter.init(std.testing.allocator);
        var seek_writer: SeekableWriter = .fromMemoryWriter(&memory_writer);
        defer memory_writer.deinit();

        try seek_writer.writer.writeAll("abc");
        const pos = seek_writer.getPos();
        try std.testing.expectEqual(3, pos);

        try seek_writer.writer.writeAll("????0123456789");
        try std.testing.expectEqual(17, seek_writer.getPos());
        try seek_writer.seekTo(pos);
        try seek_writer.writer.writeAll("size");
        try seek_writer.flush();

        try std.testing.expectEqualStrings("abcsize0123456789", memory_writer.written());
    }
};

pub const SeekableMemoryWriter = struct {
    writer: Io.Writer.Allocating,
    end: usize = 0,
    err: ?anyerror = null,

    pub fn init(allocator: std.mem.Allocator) SeekableMemoryWriter {
        return .{ .writer = Io.Writer.Allocating.init(allocator) };
    }

    pub fn deinit(mem_writer: *SeekableMemoryWriter) void {
        mem_writer.writer.deinit();
    }

    pub fn written(mem_writer: *SeekableMemoryWriter) []const u8 {
        return mem_writer.writer.writer.buffer[0..@max(mem_writer.end, mem_writer.writer.writer.end)];
    }

    fn seekTo(writer: *Io.Writer, offset: u64) !void {
        const off = std.math.cast(usize, offset) orelse return error.SeekFailed;
        const alloc_writer: *Io.Writer.Allocating = @alignCast(@fieldParentPtr("writer", writer));
        const mem_writer: *SeekableMemoryWriter = @alignCast(@fieldParentPtr("writer", alloc_writer));

        const old_pos = writer.end;
        mem_writer.end = @max(writer.end, mem_writer.end);

        // ensureTotalCapacity discard data after writer.end, so we must update it to mem_writer.end first.
        writer.end = mem_writer.end;
        mem_writer.writer.ensureTotalCapacity(off) catch |err| {
            writer.end = old_pos;
            mem_writer.err = err;
            return error.SeekFailed;
        };

        if (off > mem_writer.end) @memset(writer.buffer[writer.end..off], 0);
        writer.end = off;
    }

    fn getPos(_: *const Io.Writer) u64 {
        return 0;
    }

    test "SeekableMemoryWriter: getPos and seekTo" {
        const allocator = std.testing.allocator;
        var memory_writer = SeekableMemoryWriter.init(allocator);
        defer memory_writer.deinit();

        var seek_writer: SeekableWriter = .fromMemoryWriter(&memory_writer);

        try seek_writer.writer.writeAll("abc");
        const pos = seek_writer.getPos();
        try std.testing.expectEqual(3, pos);

        try seek_writer.writer.writeAll("????0123456789");
        try std.testing.expectEqual(17, seek_writer.getPos());
        try seek_writer.seekTo(pos);
        try seek_writer.writer.writeAll("size");
        try seek_writer.flush();

        const written_data = memory_writer.written();
        try std.testing.expectEqualStrings("abcsize0123456789", written_data);
    }

    test "SeekableMemoryWriter: growing after seeking back keeps the data" {
        var memory_writer: SeekableMemoryWriter = .init(std.testing.allocator);
        defer memory_writer.deinit();
        var seek_writer: SeekableWriter = .fromMemoryWriter(&memory_writer);

        try seek_writer.writer.writeAll("0123456789");
        try seek_writer.seekTo(3);
        try seek_writer.seekTo(5000);
        try seek_writer.writer.writeAll("end");

        const data = memory_writer.written();
        try std.testing.expectEqual(5003, data.len);
        try std.testing.expectEqualStrings("0123456789", data[0..10]);
        try std.testing.expect(std.mem.allEqual(u8, data[10..5000], 0));
        try std.testing.expectEqualStrings("end", data[5000..]);
    }

    test "SeekableMemoryWriter: seeking past the end fills the gap with zeros" {
        // Memory that is not already zeroed, as the testing allocator may return fresh pages.
        var memory: [1024]u8 = @splat(0xFF);
        var fixed: std.heap.FixedBufferAllocator = .init(&memory);
        var memory_writer: SeekableMemoryWriter = .init(fixed.allocator());
        defer memory_writer.deinit();
        var seek_writer: SeekableWriter = .fromMemoryWriter(&memory_writer);

        try seek_writer.writer.writeAll("ab");
        try seek_writer.seekBy(4);
        try seek_writer.writer.writeAll("cd");
        try std.testing.expectEqualStrings("ab\x00\x00\x00\x00cd", memory_writer.written());

        // Only the bytes past the end are cleared, not the ones skipped over.
        try seek_writer.seekTo(0);
        try seek_writer.seekTo(10);
        try std.testing.expectEqualStrings("ab\x00\x00\x00\x00cd\x00\x00", memory_writer.written());
    }

    test "SeekableMemoryWriter: a failed seek keeps the data and the position" {
        var memory: [256]u8 = undefined;
        var fixed: std.heap.FixedBufferAllocator = .init(&memory);
        var memory_writer: SeekableMemoryWriter = .init(fixed.allocator());
        defer memory_writer.deinit();
        var seek_writer: SeekableWriter = .fromMemoryWriter(&memory_writer);

        try seek_writer.writer.writeAll("0123456789");
        try seek_writer.seekTo(4);

        try std.testing.expectError(error.SeekFailed, seek_writer.seekBy(-5));
        try std.testing.expectError(error.SeekFailed, seek_writer.seekBy(std.math.maxInt(i64)));
        try std.testing.expectEqual(null, memory_writer.err);

        try std.testing.expectError(error.SeekFailed, seek_writer.seekTo(1000));
        try std.testing.expectEqual(error.OutOfMemory, memory_writer.err.?);

        try std.testing.expectEqual(4, seek_writer.getPos());
        try seek_writer.writer.writeAll("x");
        try std.testing.expectEqualStrings("0123x56789", memory_writer.written());
    }
};

test {
    std.testing.refAllDecls(@This());
}
