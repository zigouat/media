pub const Sps = @import("h264/sps.zig");
pub const Pps = @import("h264/pps.zig");
pub const Slice = @import("h264/slice.zig");

const std = @import("std");
const BitReader = @import("../io.zig").BitReader;

pub const ParseError = error{ InvalidNal, InvalidSps };
pub const ReadError = std.Io.Reader.Error;
pub const WriteError = std.Io.Writer.Error;
pub const Error = ParseError || ReadError || WriteError;

pub const annexb_start_code = [_]u8{ 0x00, 0x00, 0x00, 0x01 };

/// H.264 NAL unit types.
pub const NalType = enum(u5) {
    unspecified0,
    non_idr,
    part_a,
    part_b,
    part_c,
    idr,
    sei,
    sps,
    pps,
    aud,
    end_sequence,
    end_stream,
    filler_data,
    sps_extension,
    prefix_nal_unit,
    subset_sps,
    depth_parameter_set,
    reserved17,
    reserved18,
    auxiliary_slice,
    coded_slice_extension,
    code_slice_extension_for_depth,
    reserved22,
    reserved23,
    // stap_a, stap_b, mtap_16, mtap_24, fu_a and fu_b are used in RTP
    stap_a,
    stap_b,
    mtap_16,
    mtap_24,
    fu_a,
    fu_b,
    unspecified30,
    unspecified31,

    pub inline fn isKeyframe(self: NalType) bool {
        return self == .idr;
    }
};

/// Describes the NAL unit header, which is the first byte of a NAL unit.
pub const NalHeader = packed struct {
    nal_type: NalType,
    ref_idc: u2,
    zero_bit: u1 = 0,

    pub inline fn fromByte(header: u8) NalHeader {
        return @bitCast(header);
    }

    pub fn format(self: @This(), writer: *std.Io.Writer) std.Io.Writer.Error!void {
        try writer.print("<Header: type={}, nal_ref_idc={}>", .{
            self.nal_type,
            self.ref_idc,
        });
    }

    test "parse nal header" {
        const header: u8 = 0b0100_0101;
        const nal_header = NalHeader.fromByte(header);

        try std.testing.expect(nal_header.nal_type == .idr);
        try std.testing.expect(nal_header.ref_idc == 2);
    }
};

pub const ProfileIdc = enum(u8) {
    baseline = 66,
    main = 77,
    extended = 88,
    high = 100,
    high10 = 110,
    high422 = 122,
    high444 = 144,
    _,
};

// Packed structs start at the least significant bit, while constraint_set0_flag is the most
// significant bit of the byte in the bitstream, hence the reversed order.
pub const ConstraintSetFlags = packed struct(u8) {
    reserved_zero_2bits: u2,
    constraint_set5_flag: bool,
    constraint_set4_flag: bool,
    constraint_set3_flag: bool,
    constraint_set2_flag: bool,
    constraint_set1_flag: bool,
    constraint_set0_flag: bool,

    const zero = ConstraintSetFlags{
        .constraint_set0_flag = false,
        .constraint_set1_flag = false,
        .constraint_set2_flag = false,
        .constraint_set3_flag = false,
        .constraint_set4_flag = false,
        .constraint_set5_flag = false,
        .reserved_zero_2bits = 0,
    };

    test "bit layout matches the bitstream" {
        const cs0: ConstraintSetFlags = @fromBackingInt(0x80);
        try std.testing.expect(cs0.constraint_set0_flag and !cs0.constraint_set5_flag);
        const cs3: ConstraintSetFlags = @fromBackingInt(0x10);
        try std.testing.expect(cs3.constraint_set3_flag and !cs3.constraint_set4_flag);
        const cs5: ConstraintSetFlags = @fromBackingInt(0x04);
        try std.testing.expect(cs5.constraint_set5_flag and cs5.reserved_zero_2bits == 0);
    }
};

pub const LevelIdc = enum(u8) {
    @"1" = 10,
    @"1.1" = 11,
    @"1.2" = 12,
    @"1.3" = 13,
    @"2" = 20,
    @"2.1" = 21,
    @"2.2" = 22,
    @"3" = 30,
    @"3.1" = 31,
    @"3.2" = 32,
    @"4" = 40,
    @"4.1" = 41,
    @"4.2" = 42,
    @"5" = 50,
    @"5.1" = 51,
    @"5.2" = 52,
    @"6" = 60,
    @"6.1" = 61,
    @"6.2" = 62,
    _,

    // MaxDpbMbs column of Table A-1. Level 1b is not representable here, see Sps.maxDpbFrames.
    pub fn maxDpbMbs(level: LevelIdc) ?u32 {
        return switch (level) {
            .@"1" => 396,
            .@"1.1" => 900,
            .@"1.2", .@"1.3", .@"2" => 2376,
            .@"2.1" => 4752,
            .@"2.2", .@"3" => 8100,
            .@"3.1" => 18000,
            .@"3.2" => 20480,
            .@"4", .@"4.1" => 32768,
            .@"4.2" => 34816,
            .@"5" => 110400,
            .@"5.1", .@"5.2" => 184320,
            .@"6", .@"6.1", .@"6.2" => 696320,
            _ => null,
        };
    }
};

pub const ChromaFormatIdc = enum(u2) {
    monochrome,
    yuv420,
    yuv422,
    yuv444,

    pub fn subWidthC(self: ChromaFormatIdc) u8 {
        return switch (self) {
            .monochrome => 0,
            .yuv420 => 2,
            .yuv422 => 2,
            .yuv444 => 1,
        };
    }

    pub fn subHeightC(self: ChromaFormatIdc) u8 {
        return switch (self) {
            .monochrome => 0,
            .yuv420 => 2,
            .yuv422 => 1,
            .yuv444 => 1,
        };
    }
};

/// Represents the AVCDecoderConfigurationRecord structure as defined in ISO/IEC 14496-15 (Carriage of network abstraction layer (NAL)
/// unit in the ISO base media file format).
pub const DecoderConfigurationRecord = struct {
    avc_profile_indication: ProfileIdc,
    profile_compatibility: ConstraintSetFlags,
    avc_level_indication: LevelIdc,
    length_size: u8,
    ps_bytes: []const u8 = &.{},

    pub const H264Error = error{InvalidH264DCR};

    pub fn initFromSps(sps: *const Sps) DecoderConfigurationRecord {
        return DecoderConfigurationRecord{
            .avc_profile_indication = sps.profile_idc,
            .profile_compatibility = sps.constraint_set_flags,
            .avc_level_indication = sps.level_idc,
            .length_size = 4,
        };
    }

    pub fn parse(data: []const u8) H264Error!DecoderConfigurationRecord {
        if (data.len < 7) return error.InvalidH264DCR;

        return DecoderConfigurationRecord{
            .avc_profile_indication = @fromBackingInt(data[1]),
            .profile_compatibility = @fromBackingInt(data[2]),
            .avc_level_indication = @fromBackingInt(data[3]),
            .length_size = (data[4] & 0x03) + 1,
            .ps_bytes = data[5..],
        };
    }

    pub fn iterateParameterSets(self: *const DecoderConfigurationRecord) Iterator {
        return .init(self.ps_bytes);
    }

    pub fn writer(self: *const DecoderConfigurationRecord, w: *std.Io.Writer) !Writer {
        try w.writeByte(1); // configurationVersion
        try w.writeByte(@backingInt(self.avc_profile_indication));
        try w.writeByte(@backingInt(self.profile_compatibility));
        try w.writeByte(@backingInt(self.avc_level_indication));
        try w.writeByte(0xFC | (self.length_size - 1));
        return .{ .writer = w };
    }

    pub const Iterator = struct {
        reader: std.Io.Reader,
        nal_type: NalType,
        count: u8,

        pub fn init(bytes: []const u8) Iterator {
            return .{
                .reader = std.Io.Reader.fixed(bytes[1..]),
                .nal_type = .sps,
                .count = bytes[0] & 0x1F,
            };
        }

        pub fn next(it: *Iterator) H264Error!?[]const u8 {
            if (it.count == 0) {
                switch (it.nal_type) {
                    .sps => {
                        it.nal_type = .pps;
                        it.count = it.reader.takeByte() catch return error.InvalidH264DCR;
                        return it.next();
                    },
                    .pps => return null,
                    else => unreachable,
                }
            }

            const nal_size = it.reader.takeInt(u16, .big) catch return error.InvalidH264DCR;
            const result = it.reader.take(nal_size) catch return error.InvalidH264DCR;
            it.count -= 1;
            return result;
        }
    };

    pub const Writer = struct {
        writer: *std.Io.Writer,

        pub fn writeSpsCount(self: *Writer, count: u8) !void {
            std.debug.assert(count <= 31);
            try self.writer.writeByte(0xE0 | (count & 0x1F));
        }

        pub fn writePpsCount(self: *Writer, count: u8) !void {
            try self.writer.writeByte(count);
        }

        pub fn writeNalUnit(self: *Writer, nal_data: []const u8) !void {
            try self.writer.writeInt(u16, @intCast(nal_data.len), .big);
            try self.writer.writeAll(nal_data);
        }

        pub fn writeBase64NalUnit(self: *Writer, nal_data: []const u8) !void {
            var decoder = std.base64.standard.Decoder;

            const nal_size = try decoder.calcSizeForSlice(nal_data);
            try self.writer.writeInt(u16, @intCast(nal_size), .big);

            const slice = try self.writer.writableSlice(nal_size);
            try decoder.decode(slice, nal_data);
        }
    };

    test "parse valid configuration" {
        const data = [_]u8{ 1, 100, 0, 40, 0xFF, 0xE0, 0x00 };
        const config = try DecoderConfigurationRecord.parse(&data);

        try std.testing.expect(config.avc_profile_indication == .high);
        try std.testing.expectEqual(.@"4", config.avc_level_indication);
        try std.testing.expect(config.length_size == 4);
        try std.testing.expectEqual(ConstraintSetFlags.zero, config.profile_compatibility);
    }

    test "write produces correct byte layout" {
        const config = DecoderConfigurationRecord{
            .avc_profile_indication = .high,
            .profile_compatibility = .zero,
            .avc_level_indication = .@"4",
            .length_size = 4,
        };
        const sps_nal = [_]u8{ 0xAB, 0xCD };
        const pps_nal = [_]u8{0xEF};

        var buf: [64]u8 = undefined;
        var w = std.Io.Writer.fixed(&buf);
        var dcr_writer = try config.writer(&w);
        try dcr_writer.writeSpsCount(1);
        try dcr_writer.writeNalUnit(&sps_nal);
        try dcr_writer.writePpsCount(1);
        try dcr_writer.writeNalUnit(&pps_nal);

        const expected = [_]u8{
            0x01, 0x64, 0x00, 0x28, 0xFF,
            0xE1, 0x00, 0x02, 0xAB, 0xCD,
            0x01, 0x00, 0x01, 0xEF,
        };
        try std.testing.expectEqualSlices(u8, &expected, w.buffered());
    }

    test "write then parse round-trip" {
        const original = DecoderConfigurationRecord{
            .avc_profile_indication = .high,
            .profile_compatibility = @fromBackingInt(0xC0),
            .avc_level_indication = .@"4",
            .length_size = 2,
        };

        var buf: [64]u8 = undefined;
        var w = std.Io.Writer.fixed(&buf);
        var dcr_writer = try original.writer(&w);
        try dcr_writer.writeSpsCount(0);
        try dcr_writer.writePpsCount(0);

        const parsed = try DecoderConfigurationRecord.parse(w.buffered());
        try std.testing.expectEqual(original.avc_profile_indication, parsed.avc_profile_indication);
        try std.testing.expectEqual(original.profile_compatibility, parsed.profile_compatibility);
        try std.testing.expectEqual(original.avc_level_indication, parsed.avc_level_indication);
        try std.testing.expectEqual(original.length_size, parsed.length_size);
    }

    test "initFromSps populates fields from SPS" {
        const sps_data = &[_]u8{
            0x64, 0xC0, 0x28, 0xAC, 0xD9, 0x40,
            0x50, 0x05, 0xBB, 0x01, 0x6C, 0x80,
            0x00, 0x00, 0x03, 0x00, 0x80, 0x00,
            0x00, 0x1E, 0x07, 0x8C, 0x18, 0xCB,
        };
        const sps = try Sps.parse(sps_data);
        const config = DecoderConfigurationRecord.initFromSps(&sps);

        try std.testing.expectEqual(sps.profile_idc, config.avc_profile_indication);
        try std.testing.expectEqual(sps.constraint_set_flags, config.profile_compatibility);
        try std.testing.expectEqual(sps.level_idc, config.avc_level_indication);
        try std.testing.expectEqual(@as(u8, 4), config.length_size);
    }

    test "iterator parameter sets" {
        const bytes = [_]u8{
            0x01, 0x4d, 0x40, 0x1f, 0xff, 0xe1, 0x00,
            0x1d, 0x67, 0x4d, 0x40, 0x1f, 0xec, 0xa0,
            0x6c, 0x1f, 0xf2, 0x44, 0x7f, 0xe1, 0xe2,
            0x01, 0xe2, 0xa2, 0x00, 0x00, 0x03, 0x00,
            0x64, 0x00, 0x00, 0x12, 0xbc, 0x1e, 0x30,
            0x63, 0x2c, 0x01, 0x00, 0x04, 0x68, 0xef,
            0x86, 0xf2,
        };

        const dcr = try parse(&bytes);
        try std.testing.expectEqual(.main, dcr.avc_profile_indication);
        try std.testing.expectEqual(64, @backingInt(dcr.profile_compatibility));
        try std.testing.expectEqual(.@"3.1", dcr.avc_level_indication);
        try std.testing.expectEqual(4, dcr.length_size);

        const expected_sps = [_]u8{
            0x67, 0x4d, 0x40, 0x1f, 0xec,
            0xa0, 0x6c, 0x1f, 0xf2, 0x44,
            0x7f, 0xe1, 0xe2, 0x01, 0xe2,
            0xa2, 0x00, 0x00, 0x03, 0x00,
            0x64, 0x00, 0x00, 0x12, 0xbc,
            0x1e, 0x30, 0x63, 0x2c,
        };

        const expected_pps = [_]u8{ 0x68, 0xef, 0x86, 0xf2 };

        var it = dcr.iterateParameterSets();
        try std.testing.expectEqualSlices(u8, &expected_sps, (try it.next()).?);
        try std.testing.expectEqualSlices(u8, &expected_pps, (try it.next()).?);
        try std.testing.expectEqual(null, try it.next());
    }
};

pub const ParameterSetReader = struct {
    buffer: []const u8,
    interface: std.Io.Reader,
    pos: usize = 0,
    zero_run: usize = 0,

    pub fn init(data: []const u8, reader_buf: []u8) ParameterSetReader {
        return ParameterSetReader{
            .buffer = data,
            .interface = .{
                .buffer = reader_buf,
                .seek = 0,
                .end = 0,
                .vtable = &.{
                    .stream = undefined,
                    .discard = undefined,
                    .rebase = std.Io.Reader.defaultRebase,
                    .readVec = readVec,
                },
            },
        };
    }

    fn readVec(r: *std.Io.Reader, _: [][]u8) !usize {
        var reader: *ParameterSetReader = @alignCast(@fieldParentPtr("interface", r));
        const src = reader.buffer;
        if (reader.pos >= src.len) return error.EndOfStream;

        const dest = r.buffer[r.seek..];
        var written: usize = 0;
        while (written < dest.len and reader.pos < src.len) {
            const byte = src[reader.pos];
            // Drop the emulation_prevention_three_byte in a `00 00 03` run.
            if (reader.zero_run >= 2 and byte == 3 and reader.pos + 1 < src.len and src[reader.pos + 1] <= 3) {
                reader.zero_run = 0;
                reader.pos += 1;
                continue;
            }

            dest[written] = byte;
            written += 1;
            reader.pos += 1;
            reader.zero_run = if (byte == 0) reader.zero_run + 1 else 0;
        }

        r.end += written;
        return 0;
    }

    test "passthrough without emulation prevention bytes" {
        const data = [_]u8{ 0x01, 0x02, 0x03, 0x04 };
        var buffer: [64]u8 = undefined;
        var psr = ParameterSetReader.init(&data, &buffer);
        var reader = &psr.interface;

        try std.testing.expectEqual(0x01, reader.takeByte());
        try std.testing.expectEqual(0x02, reader.takeByte());
        try std.testing.expectEqual(0x03, reader.takeByte());
        try std.testing.expectEqual(0x04, reader.takeByte());
        try std.testing.expectError(error.EndOfStream, reader.takeByte());
    }

    test "strips emulation prevention byte 00 00 03 01" {
        // 00 00 03 01 → 00 00 01 (the 03 EPB is removed)
        const data = [_]u8{ 0x00, 0x00, 0x03, 0x01 };
        var buffer: [64]u8 = undefined;
        var psr = ParameterSetReader.init(&data, &buffer);
        var reader = &psr.interface;

        try std.testing.expectEqual(0x00, reader.takeByte());
        try std.testing.expectEqual(0x00, reader.takeByte());
        try std.testing.expectEqual(0x01, reader.takeByte());
        try std.testing.expectError(error.EndOfStream, reader.takeByte());
    }

    test "does not strip 00 00 03 04 (not an EPB sequence)" {
        // byte after 03 is 0x04 > 3, so this is not an EPB — all bytes kept
        const data = [_]u8{ 0x00, 0x00, 0x03, 0x04 };
        var buffer: [64]u8 = undefined;
        var psr = ParameterSetReader.init(&data, &buffer);
        var reader = &psr.interface;

        try std.testing.expectEqual(0x00, reader.takeByte());
        try std.testing.expectEqual(0x00, reader.takeByte());
        try std.testing.expectEqual(0x03, reader.takeByte());
        try std.testing.expectEqual(0x04, reader.takeByte());
    }

    test "EPB at position 2 (first possible EPB position)" {
        // buffer[0..4] = 00 00 03 02 — EPB at pos=2, requires pos < 2 guard fix
        const data = [_]u8{ 0x00, 0x00, 0x03, 0x02 };
        var buffer: [64]u8 = undefined;
        var psr = ParameterSetReader.init(&data, &buffer);
        var reader = &psr.interface;

        try std.testing.expectEqual(0x00, reader.takeByte());
        try std.testing.expectEqual(0x00, reader.takeByte());
        try std.testing.expectEqual(0x02, reader.takeByte());
        try std.testing.expectError(error.EndOfStream, reader.takeByte());
    }

    test "multiple EPBs in sequence" {
        // prefix + 00 00 03 03 + 00 00 03 03
        // Each 03 is an EPB, yielding: AA 00 00 03 00 00 03
        const data = [_]u8{ 0xAA, 0x00, 0x00, 0x03, 0x03, 0x00, 0x00, 0x03, 0x03 };
        var buffer: [64]u8 = undefined;
        var psr = ParameterSetReader.init(&data, &buffer);
        var reader = &psr.interface;

        try std.testing.expectEqual(0xAA, reader.takeByte());
        try std.testing.expectEqual(0x00, reader.takeByte());
        try std.testing.expectEqual(0x00, reader.takeByte());
        try std.testing.expectEqual(0x03, reader.takeByte()); // kept (this is the value, not EPB)
        try std.testing.expectEqual(0x00, reader.takeByte());
        try std.testing.expectEqual(0x00, reader.takeByte());
        try std.testing.expectEqual(0x03, reader.takeByte());
        try std.testing.expectError(error.EndOfStream, reader.takeByte());
    }

    test "short reader buffer forces multiple refills" {
        // Use a 2-byte reader buffer so readVec is called multiple times.
        // Data: 01 00 00 03 02 05 → strips EPB → 01 00 00 02 05
        const data = [_]u8{ 0x01, 0x00, 0x00, 0x03, 0x02, 0x05 };
        var buffer: [2]u8 = undefined;
        var psr = ParameterSetReader.init(&data, &buffer);
        var reader = &psr.interface;

        try std.testing.expectEqual(0x01, reader.takeByte());
        try std.testing.expectEqual(0x00, reader.takeByte());
        try std.testing.expectEqual(0x00, reader.takeByte());
        try std.testing.expectEqual(0x02, reader.takeByte());
        try std.testing.expectEqual(0x05, reader.takeByte());
        try std.testing.expectError(error.EndOfStream, reader.takeByte());
    }
};

pub const PocDecoder = struct {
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
            else => .{ 0, 0 },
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

    // 8-1
    fn picOrderCnt(slice: *const Slice, poc: [2]i32) i32 {
        return if (!slice.flags.field_pic_flag) @min(poc[0], poc[1]) else if (slice.flags.bottom_field_flag) poc[1] else poc[0];
    }
};

test {
    std.testing.refAllDecls(@This());
    _ = @import("h264/sps.zig");
    _ = @import("h264/pps.zig");
}
