//! Represents the Sequence Parameter Set (SPS) of an H.264 stream.

const std = @import("std");
const BitReader = @import("../../io.zig").BitReader;
const h264 = @import("../h264.zig");
const PixelFormat = @import("../../media.zig").PixelFormat;

const Sps = @This();
const ParameterSetReader = h264.ParameterSetReader;

// Table 7-3
pub const default_4x4_intra = [16]u8{ 6, 13, 13, 20, 20, 20, 28, 28, 28, 28, 32, 32, 32, 37, 37, 42 };
pub const default_4x4_inter = [16]u8{ 10, 14, 14, 20, 20, 20, 24, 24, 24, 24, 27, 27, 27, 30, 30, 34 };

// Table 7-4
pub const default_8x8_intra = [64]u8{
    6,  10, 10, 13, 11, 13, 16, 16, 16, 16, 18, 18, 18, 18, 18, 23,
    23, 23, 23, 23, 23, 25, 25, 25, 25, 25, 25, 25, 27, 27, 27, 27,
    27, 27, 27, 27, 29, 29, 29, 29, 29, 29, 29, 31, 31, 31, 31, 31,
    31, 33, 33, 33, 33, 33, 36, 36, 36, 36, 38, 38, 38, 40, 40, 42,
};
pub const default_8x8_inter = [64]u8{
    9,  13, 13, 15, 13, 15, 17, 17, 17, 17, 19, 19, 19, 19, 19, 21,
    21, 21, 21, 21, 21, 22, 22, 22, 22, 22, 22, 22, 24, 24, 24, 24,
    24, 24, 24, 24, 25, 25, 25, 25, 25, 25, 25, 27, 27, 27, 27, 27,
    27, 28, 28, 28, 28, 28, 30, 30, 30, 30, 32, 32, 32, 33, 33, 35,
};

pub const Error = error{ParseError} || std.Io.Reader.Error;

// A.3.1 and A.3.2 with the largest MaxFS of Table A-1 (levels 6 to 6.2): PicWidthInMbs and FrameHeightInMbs are at most
// Sqrt(MaxFS * 8) and PicWidthInMbs * FrameHeightInMbs at most MaxFS.
const max_frame_size_in_mbs = 139264;
const max_frame_dimension_in_mbs = 1055;

pub const Flags = packed struct(u8) {
    separate_colour_plane_flag: bool = false,
    qpprime_y_zero_transform_bypass_flag: bool = false,
    seq_scaling_matrix_present_flag: bool = false,
    delta_pic_order_always_zero_flag: bool = false,
    gaps_in_frame_num_value_allowed_flag: bool = false,
    frame_mbs_only_flag: bool = false,
    mb_adaptive_frame_field_flag: bool = false,
    direct_8x8_inference_flag: bool = false,
};

// Table E-1
pub const AspectRatioIdc = enum(u8) {
    unspecified,
    @"1:1",
    @"12:11",
    @"10:11",
    @"16:11",
    @"40:33",
    @"24:11",
    @"20:11",
    @"32:11",
    @"80:33",
    @"18:11",
    @"15:11",
    @"64:33",
    @"160:99",
    @"4:3",
    @"3:2",
    @"2:1",
    extended_sar = 255,
    _,
};

pub const ScalingLists = struct {
    scaling_list_4x4: [6][16]u8,
    scaling_list_8x8: [6][64]u8,
    scaling_list_present_mask: u16,
    use_default_scaling_matrix_mask: u16,

    pub const flat = ScalingLists{
        .scaling_list_4x4 = @splat(@splat(16)),
        .scaling_list_8x8 = @splat(@splat(16)),
        .scaling_list_present_mask = 0,
        .use_default_scaling_matrix_mask = 0,
    };

    // Table 7-2, "Default scaling list" column; also the fall-back rule A source.
    pub const default = ScalingLists{
        .scaling_list_4x4 = .{ default_4x4_intra, default_4x4_intra, default_4x4_intra, default_4x4_inter, default_4x4_inter, default_4x4_inter },
        .scaling_list_8x8 = .{ default_8x8_intra, default_8x8_inter, default_8x8_intra, default_8x8_inter, default_8x8_intra, default_8x8_inter },
        .scaling_list_present_mask = 0,
        .use_default_scaling_matrix_mask = 0,
    };

    // Lists 0, 3, 6 and 7 fall back to `fall_back` when absent: `default` for rule A, the SPS lists for rule B.
    pub fn parse(scaling_lists: *ScalingLists, reader: *BitReader, count: usize, fall_back: *const ScalingLists) !void {
        for (0..count) |i| {
            if (try reader.takeBit() == 0) {
                switch (i) {
                    0, 3 => |j| scaling_lists.scaling_list_4x4[j] = fall_back.scaling_list_4x4[j],
                    1, 2, 4, 5 => |j| scaling_lists.scaling_list_4x4[j] = scaling_lists.scaling_list_4x4[j - 1],
                    6, 7 => |j| scaling_lists.scaling_list_8x8[j - 6] = fall_back.scaling_list_8x8[j - 6],
                    else => |j| scaling_lists.scaling_list_8x8[j - 6] = scaling_lists.scaling_list_8x8[j - 8],
                }
                continue;
            }

            const scaling_list: []u8 = if (i < 6) &scaling_lists.scaling_list_4x4[i] else &scaling_lists.scaling_list_8x8[i - 6];
            if (try parseScalingList(scaling_list, reader)) {
                if (i < 6) {
                    scaling_list[0..16].* = default.scaling_list_4x4[i];
                } else {
                    scaling_list[0..64].* = default.scaling_list_8x8[i - 6];
                }
                scaling_lists.use_default_scaling_matrix_mask |= @as(u16, 1) << @intCast(i);
            }
            scaling_lists.scaling_list_present_mask |= @as(u16, 1) << @intCast(i);
        }
    }

    fn parseScalingList(scaling_list: []u8, reader: *BitReader) !bool {
        var last_scale: u8 = 8;
        var next_scale: u8 = 8;

        for (0..scaling_list.len) |idx| {
            if (next_scale != 0) {
                const delta_scale: u8 = @bitCast(try reader.takeExpGolomb(i8));
                next_scale = last_scale +% delta_scale;
                if (idx == 0 and next_scale == 0) return true;
            }
            scaling_list[idx] = if (next_scale == 0) last_scale else next_scale;
            last_scale = scaling_list[idx];
        }

        return false;
    }
};

// Table E-2
pub const VideoFormat = enum(u3) {
    component,
    pal,
    ntsc,
    secam,
    mac,
    unspecified,
    _,
};

// Table E-3
pub const ColourPrimaries = enum(u8) {
    bt709 = 1,
    unspecified = 2,
    bt470m = 4,
    bt470bg = 5,
    bt601 = 6,
    smpte240m = 7,
    film = 8,
    bt2020 = 9,
    smpte428 = 10,
    smpte431 = 11,
    smpte432 = 12,
    ebu3213 = 22,
    _,
};

// Table E-4
pub const TransferCharacteristics = enum(u8) {
    bt709 = 1,
    unspecified = 2,
    gamma22 = 4,
    gamma28 = 5,
    bt601 = 6,
    smpte240m = 7,
    linear = 8,
    log100 = 9,
    log316 = 10,
    iec61966_2_4 = 11,
    bt1361 = 12,
    srgb = 13,
    bt2020_10bit = 14,
    bt2020_12bit = 15,
    pq = 16,
    smpte428 = 17,
    hlg = 18,
    _,
};

// Table E-5
pub const MatrixCoefficients = enum(u8) {
    identity = 0,
    bt709 = 1,
    unspecified = 2,
    fcc = 4,
    bt470bg = 5,
    bt601 = 6,
    smpte240m = 7,
    ycgco = 8,
    bt2020_ncl = 9,
    bt2020_cl = 10,
    smpte2085 = 11,
    chroma_derived_ncl = 12,
    chroma_derived_cl = 13,
    ictcp = 14,
    _,
};

pub const VuiParameters = struct {
    flags: VuiFlags = .{},
    aspect_ratio_idc: AspectRatioIdc = .unspecified,
    sar_width: u16 = 0,
    sar_height: u16 = 0,
    video_format: VideoFormat = .unspecified,
    colour_primaries: ColourPrimaries = .unspecified,
    transfer_characteristics: TransferCharacteristics = .unspecified,
    matrix_coefficients: MatrixCoefficients = .unspecified,
    num_units_in_tick: u32 = 0,
    time_scale: u32 = 0,
    chroma_sample_loc_type_top_field: u3 = 0,
    chroma_sample_loc_type_bottom_field: u3 = 0,
    nal_hrd_parameters: HrdParameters = .{},
    vcl_hrd_parameters: HrdParameters = .{},
    max_bytes_per_pic_denom: u5 = 2,
    max_bits_per_mb_denom: u5 = 1,
    log2_max_mv_length_horizontal: u4 = 15,
    log2_max_mv_length_vertical: u4 = 15,

    pub const VuiFlags = packed struct(u16) {
        aspect_ratio_info_present_flag: bool = false,
        overscan_info_present_flag: bool = false,
        overscan_appropriate_flag: bool = false,
        video_signal_type_present_flag: bool = false,
        video_full_range_flag: bool = false,
        colour_description_present_flag: bool = false,
        chroma_loc_info_present_flag: bool = false,
        timing_info_present_flag: bool = false,
        fixed_frame_rate_flag: bool = false,
        bitstream_restriction_flag: bool = false,
        nal_hrd_parameters_present_flag: bool = false,
        vcl_hrd_parameters_present_flag: bool = false,
        low_delay_hrd_flag: bool = true,
        pic_struct_present_flag: bool = false,
        motion_vectors_over_pic_boundaries_flag: bool = true,
        reserved: u1 = 0,
    };

    pub const HrdParameters = struct {
        cpb_cnt_minus1: u5 = 0,
        bit_rate_scale: u4 = 0,
        cpb_size_scale: u4 = 0,
        bit_rate_value_minus1: [32]u32 = @splat(0),
        cpb_size_value_minus1: [32]u32 = @splat(0),
        cbr_flags: u32 = 0,
        initial_cpb_removal_delay_length_minus1: u5 = 23,
        cpb_removal_delay_length_minus1: u5 = 23,
        dpb_output_delay_length_minus1: u5 = 23,
        time_offset_length: u5 = 24,

        fn parse(reader: *BitReader) !HrdParameters {
            var hrd: HrdParameters = .{};
            const cpb_cnt_minus1 = try reader.takeExpGolomb(u32);
            if (cpb_cnt_minus1 > 31) return error.ParseError;
            hrd.cpb_cnt_minus1 = @intCast(cpb_cnt_minus1);
            hrd.bit_rate_scale = try reader.takeBits(u4, 4);
            hrd.cpb_size_scale = try reader.takeBits(u4, 4);
            for (0..@as(usize, hrd.cpb_cnt_minus1) + 1) |idx| {
                hrd.bit_rate_value_minus1[idx] = try reader.takeExpGolomb(u32);
                hrd.cpb_size_value_minus1[idx] = try reader.takeExpGolomb(u32);
                const cbr_flag: u32 = try reader.takeBit();
                hrd.cbr_flags |= cbr_flag << @intCast(idx);
            }
            hrd.initial_cpb_removal_delay_length_minus1 = try reader.takeBits(u5, 5);
            hrd.cpb_removal_delay_length_minus1 = try reader.takeBits(u5, 5);
            hrd.dpb_output_delay_length_minus1 = try reader.takeBits(u5, 5);
            hrd.time_offset_length = try reader.takeBits(u5, 5);
            return hrd;
        }
    };
};

profile_idc: h264.ProfileIdc,
constraint_set_flags: h264.ConstraintSetFlags,
level_idc: h264.LevelIdc,
seq_parameter_set_id: u8,
chroma_format_idc: h264.ChromaFormatIdc = .yuv420,
flags: Flags = .{},
bit_depth_luma_minus8: u8 = 0,
bit_depth_chroma_minus8: u8 = 0,
log2_max_frame_num_minus4: u4,
scaling_lists: ScalingLists = .flat,
pic_order_cnt_type: u8,
log2_max_pic_order_cnt_lsb_minus4: u4 = 0,
pic_order_cnt_type1: PicOrderCntType1 = .{},
max_num_ref_frames: u8,
pic_width_in_mbs_minus1: u32,
pic_height_in_map_units_minus1: u32,
frame_crop: Rect = .zero,
// `max_num_reorder_frames` and `max_dec_frame_buffering` are only present when `bitstream_restriction_flag` is 1.
// When it is 0, the values are inferred from the SPS (E.2.1).
max_num_reorder_frames: u8 = 0,
max_dec_frame_buffering: u8 = 0,
vui_parameters: ?VuiParameters = null,

pub const PicOrderCntType1 = struct {
    offset_for_non_ref_pic: i32 = 0,
    offset_for_top_to_bottom_field: i32 = 0,
    num_ref_frames_in_pic_order_cnt_cycle: u8 = 0,
    // ExpectedDeltaPerPicOrderCntCycle (7-12): the sum of offset_for_ref_frame.
    expected_delta_per_pic_order_cnt_cycle: i32 = 0,
    offset_for_ref_frame: [256]i32 = @splat(0),

    fn parse(bit_reader: *BitReader) !PicOrderCntType1 {
        // 7.4.2.1.1: the offsets are in -2^31 + 1 .. 2^31 - 1.
        const offset_min = -std.math.maxInt(i32);
        const offset_max = std.math.maxInt(i32);
        var result: PicOrderCntType1 = .{};
        result.offset_for_non_ref_pic = try bit_reader.takeExpGolombInRange(i32, offset_min, offset_max);
        result.offset_for_top_to_bottom_field = try bit_reader.takeExpGolombInRange(i32, offset_min, offset_max);
        result.num_ref_frames_in_pic_order_cnt_cycle = try bit_reader.takeExpGolombInRange(u8, 0, 255);

        for (0..result.num_ref_frames_in_pic_order_cnt_cycle) |idx| {
            result.offset_for_ref_frame[idx] = try bit_reader.takeExpGolombInRange(i32, offset_min, offset_max);
            result.expected_delta_per_pic_order_cnt_cycle +%= result.offset_for_ref_frame[idx];
        }

        return result;
    }
};

pub const Rect = struct {
    left: u32,
    right: u32,
    top: u32,
    bottom: u32,

    pub const zero = Rect{ .left = 0, .right = 0, .top = 0, .bottom = 0 };

    fn parse(bit_reader: *BitReader) !Rect {
        return Rect{
            .left = try bit_reader.takeExpGolomb(@FieldType(Rect, "left")),
            .right = try bit_reader.takeExpGolomb(@FieldType(Rect, "right")),
            .top = try bit_reader.takeExpGolomb(@FieldType(Rect, "top")),
            .bottom = try bit_reader.takeExpGolomb(@FieldType(Rect, "bottom")),
        };
    }
};

pub fn parse(data: []const u8) Error!Sps {
    var buffer: [16]u8 = undefined;
    var reader = ParameterSetReader.init(data, &buffer);
    var bit_reader = BitReader.init(&reader.interface);

    var sps: Sps = .{
        .profile_idc = @fromBackingInt(try reader.interface.takeByte()),
        .constraint_set_flags = @fromBackingInt(try reader.interface.takeByte()),
        .level_idc = @fromBackingInt(try reader.interface.takeByte()),
        .seq_parameter_set_id = try bit_reader.takeExpGolomb(@FieldType(Sps, "seq_parameter_set_id")),
        .log2_max_frame_num_minus4 = 0,
        .pic_order_cnt_type = 0,
        .max_num_ref_frames = 0,
        .pic_width_in_mbs_minus1 = 0,
        .pic_height_in_map_units_minus1 = 0,
    };

    switch (@backingInt(sps.profile_idc)) {
        100, 110, 122, 244, 44, 83, 86, 118, 128, 138, 139, 134, 135 => {
            sps.chroma_format_idc = @fromBackingInt(try bit_reader.takeExpGolomb(u2));
            if (sps.chroma_format_idc == .yuv444) sps.flags.separate_colour_plane_flag = try bit_reader.takeBit() == 1;
            sps.bit_depth_luma_minus8 = try bit_reader.takeExpGolomb(@TypeOf(sps.bit_depth_luma_minus8));
            sps.bit_depth_chroma_minus8 = try bit_reader.takeExpGolomb(@TypeOf(sps.bit_depth_chroma_minus8));
            if (sps.bit_depth_luma_minus8 != sps.bit_depth_chroma_minus8) return error.ParseError;
            // Like FFmpeg, different luma and chroma bit depths are unsupported. The chroma bit depth is unused when
            // ChromaArrayType is 0 (7.4.2.1.1 NOTE 4).
            const chroma_array_type_is_0 = sps.chroma_format_idc == .monochrome or sps.flags.separate_colour_plane_flag;
            if (!chroma_array_type_is_0 and sps.bit_depth_luma_minus8 != sps.bit_depth_chroma_minus8) return error.ParseError;
            sps.flags.qpprime_y_zero_transform_bypass_flag = try bit_reader.takeBit() == 1;
            sps.flags.seq_scaling_matrix_present_flag = try bit_reader.takeBit() == 1;
            if (sps.flags.seq_scaling_matrix_present_flag) {
                const count: usize = if (sps.chroma_format_idc != .yuv444) 8 else 12;
                try sps.scaling_lists.parse(&bit_reader, count, &ScalingLists.default);
            }
        },
        else => {},
    }

    sps.log2_max_frame_num_minus4 = try bit_reader.takeExpGolombInRange(u4, 0, 12);
    sps.pic_order_cnt_type = try bit_reader.takeExpGolomb(@TypeOf(sps.pic_order_cnt_type));
    if (sps.pic_order_cnt_type > 2) return error.ParseError;

    switch (sps.pic_order_cnt_type) {
        0 => {
            const value = try bit_reader.takeExpGolomb(u32);
            if (value > 12) return error.ParseError;
            sps.log2_max_pic_order_cnt_lsb_minus4 = @intCast(value);
        },
        1 => {
            sps.flags.delta_pic_order_always_zero_flag = try bit_reader.takeBit() == 1;
            sps.pic_order_cnt_type1 = try PicOrderCntType1.parse(&bit_reader);
        },
        else => {},
    }

    sps.max_num_ref_frames = try bit_reader.takeExpGolomb(@TypeOf(sps.max_num_ref_frames));
    sps.flags.gaps_in_frame_num_value_allowed_flag = try bit_reader.takeBit() == 1;
    sps.pic_width_in_mbs_minus1 = try bit_reader.takeExpGolombInRange(u32, 0, max_frame_dimension_in_mbs - 1);
    sps.pic_height_in_map_units_minus1 = try bit_reader.takeExpGolombInRange(u32, 0, max_frame_dimension_in_mbs - 1);
    sps.flags.frame_mbs_only_flag = try bit_reader.takeBit() == 1;
    if (!sps.flags.frame_mbs_only_flag) {
        sps.flags.mb_adaptive_frame_field_flag = try bit_reader.takeBit() == 1;
    }
    const frame_height_in_mbs = sps.getCodedHeight() / 16;
    if (frame_height_in_mbs > max_frame_dimension_in_mbs) return error.ParseError;
    if ((sps.pic_width_in_mbs_minus1 + 1) * frame_height_in_mbs > max_frame_size_in_mbs) return error.ParseError;
    sps.flags.direct_8x8_inference_flag = try bit_reader.takeBit() == 1;

    if (try bit_reader.takeBit() == 1) {
        sps.frame_crop = try Rect.parse(&bit_reader);
        // 7.4.2.1.1: the cropping rectangle keeps at least one sample in each direction.
        const crop_units = sps.cropUnits();
        const left: u64 = sps.frame_crop.left;
        const top: u64 = sps.frame_crop.top;
        if ((left + sps.frame_crop.right) * crop_units.x >= sps.getCodedWidth()) return error.ParseError;
        if ((top + sps.frame_crop.bottom) * crop_units.y >= sps.getCodedHeight()) return error.ParseError;
    }

    const inferred = sps.inferredMaxDecFrameBuffering();
    sps.max_num_reorder_frames = inferred;
    sps.max_dec_frame_buffering = inferred;

    // vui_parameters_present_flag
    if (try bit_reader.takeBit() == 1) try sps.parseVuiParameters(&bit_reader);

    return sps;
}

// A.3.1 item h): Min(MaxDpbMbs / (PicWidthInMbs * FrameHeightInMbs), 16).
// Unknown level_idc values yield the upper bound of 16.
pub fn maxDpbFrames(sps: *const Sps) u8 {
    const level_1b = @backingInt(sps.level_idc) == 9 or
        (@backingInt(sps.level_idc) == 11 and sps.constraint_set_flags.constraint_set3_flag and
            switch (@backingInt(sps.profile_idc)) {
                66, 77, 88 => true,
                else => false,
            });
    const max_dpb_mbs: u64 = if (level_1b) 396 else sps.level_idc.maxDpbMbs() orelse return 16;
    const width: u64 = sps.pic_width_in_mbs_minus1;
    const height: u64 = sps.pic_height_in_map_units_minus1;
    const field_factor: u64 = if (sps.flags.frame_mbs_only_flag) 1 else 2;
    const frame_size_in_mbs = (width + 1) * (height + 1) * field_factor;
    return @intCast(@min(max_dpb_mbs / frame_size_in_mbs, 16));
}

/// Returns the display width of the frame in pixels.
pub fn getWidth(sps: *const Sps) u32 {
    return sps.getCodedWidth() - (sps.frame_crop.left + sps.frame_crop.right) * sps.cropUnits().x;
}

/// Returns the width of the coded frame in pixels, including any cropped area.
pub fn getCodedWidth(sps: *const Sps) u32 {
    return (sps.pic_width_in_mbs_minus1 + 1) * 16;
}

/// Returns the display height of the frame in pixels.
pub fn getHeight(sps: *const Sps) u32 {
    return sps.getCodedHeight() - (sps.frame_crop.top + sps.frame_crop.bottom) * sps.cropUnits().y;
}

/// Returns the height of the coded frame in pixels, including any cropped area.
pub fn getCodedHeight(sps: *const Sps) u32 {
    const field_factor: u32 = if (sps.flags.frame_mbs_only_flag) 1 else 2;
    return field_factor * (sps.pic_height_in_map_units_minus1 + 1) * 16;
}

/// Returns the pixel offsets of the top-left corner of the cropped area relative to the top-left corner of the coded frame.
pub fn getCropOffsets(sps: *const Sps) struct { x: u32, y: u32 } {
    const crop_units = sps.cropUnits();
    return .{ .x = sps.frame_crop.left * crop_units.x, .y = sps.frame_crop.top * crop_units.y };
}

/// Returns the size of a frame in bytes, excluding any cropped area.
pub fn getFrameSize(sps: *const Sps) u32 {
    const y_size = sps.getWidth() * sps.getHeight();
    const bytes_per_sample: u32 = if (sps.bit_depth_luma_minus8 == 0) 1 else 2;
    const size = switch (sps.chroma_format_idc) {
        .monochrome => y_size,
        .yuv420 => y_size + (y_size >> 1),
        .yuv422 => y_size * 2,
        .yuv444 => y_size * 3,
    };
    return size * bytes_per_sample;
}

/// Returns the maximum frame number for the given SPS.
///
/// The maximum frame number is 2^(log2_max_frame_num_minus4 + 4).
pub fn getMaxFrameNum(sps: *const Sps) u32 {
    const log2_max_frame_num: u5 = sps.log2_max_frame_num_minus4;
    const log2_max_pic_num = log2_max_frame_num + 4;
    const one: u32 = 1;
    return one << log2_max_pic_num;
}

/// Returns the pixel format corresponding to the given SPS.
///
/// An unknown pixel format is returned if the SPS specifies an unsupported bit depth.
pub fn pixelFormat(sps: *const Sps) PixelFormat {
    return switch (sps.chroma_format_idc) {
        .monochrome => switch (sps.bit_depth_luma_minus8) {
            0 => PixelFormat.gray8,
            2 => PixelFormat.gray10,
            4 => PixelFormat.gray12,
            else => PixelFormat.unknown,
        },
        .yuv420 => switch (sps.bit_depth_luma_minus8) {
            0 => PixelFormat.yuv420p,
            2 => PixelFormat.yuv420p10,
            4 => PixelFormat.yuv420p12,
            else => PixelFormat.unknown,
        },
        .yuv422 => switch (sps.bit_depth_luma_minus8) {
            0 => PixelFormat.yuv422p,
            2 => PixelFormat.yuv422p10,
            4 => PixelFormat.yuv422p12,
            else => PixelFormat.unknown,
        },
        .yuv444 => switch (sps.bit_depth_luma_minus8) {
            0 => PixelFormat.yuv444p,
            2 => PixelFormat.yuv444p10,
            4 => PixelFormat.yuv444p12,
            else => PixelFormat.unknown,
        },
    };
}

fn parseVuiParameters(sps: *Sps, reader: *BitReader) !void {
    sps.vui_parameters = .{};
    const vui = &sps.vui_parameters.?;
    vui.flags.aspect_ratio_info_present_flag = try reader.takeBit() == 1;
    if (vui.flags.aspect_ratio_info_present_flag) {
        vui.aspect_ratio_idc = @fromBackingInt(try reader.takeBits(u8, 8));
        if (vui.aspect_ratio_idc == .extended_sar) {
            vui.sar_width = try reader.takeBits(u16, 16);
            vui.sar_height = try reader.takeBits(u16, 16);
        }
    }

    vui.flags.overscan_info_present_flag = try reader.takeBit() == 1;
    if (vui.flags.overscan_info_present_flag) vui.flags.overscan_appropriate_flag = try reader.takeBit() == 1;
    vui.flags.video_signal_type_present_flag = try reader.takeBit() == 1;
    if (vui.flags.video_signal_type_present_flag) {
        vui.video_format = @fromBackingInt(try reader.takeBits(u3, 3));
        vui.flags.video_full_range_flag = try reader.takeBit() == 1;
        vui.flags.colour_description_present_flag = try reader.takeBit() == 1;
        if (vui.flags.colour_description_present_flag) {
            vui.colour_primaries = @fromBackingInt(try reader.takeBits(u8, 8));
            vui.transfer_characteristics = @fromBackingInt(try reader.takeBits(u8, 8));
            vui.matrix_coefficients = @fromBackingInt(try reader.takeBits(u8, 8));
        }
    }

    vui.flags.chroma_loc_info_present_flag = try reader.takeBit() == 1;
    if (vui.flags.chroma_loc_info_present_flag) {
        vui.chroma_sample_loc_type_top_field = try takeChromaSampleLocType(reader);
        vui.chroma_sample_loc_type_bottom_field = try takeChromaSampleLocType(reader);
    }

    vui.flags.timing_info_present_flag = try reader.takeBit() == 1;
    if (vui.flags.timing_info_present_flag) {
        vui.num_units_in_tick = try reader.takeBits(u32, 32);
        vui.time_scale = try reader.takeBits(u32, 32);
        vui.flags.fixed_frame_rate_flag = try reader.takeBit() == 1;
    }

    vui.flags.nal_hrd_parameters_present_flag = try reader.takeBit() == 1;
    if (vui.flags.nal_hrd_parameters_present_flag) vui.nal_hrd_parameters = try VuiParameters.HrdParameters.parse(reader);
    vui.flags.vcl_hrd_parameters_present_flag = try reader.takeBit() == 1;
    if (vui.flags.vcl_hrd_parameters_present_flag) vui.vcl_hrd_parameters = try VuiParameters.HrdParameters.parse(reader);
    if (vui.flags.nal_hrd_parameters_present_flag or vui.flags.vcl_hrd_parameters_present_flag) {
        vui.flags.low_delay_hrd_flag = try reader.takeBit() == 1;
    } else {
        vui.flags.low_delay_hrd_flag = !vui.flags.fixed_frame_rate_flag;
    }
    vui.flags.pic_struct_present_flag = try reader.takeBit() == 1;

    vui.flags.bitstream_restriction_flag = try reader.takeBit() == 1;
    if (vui.flags.bitstream_restriction_flag) {
        vui.flags.motion_vectors_over_pic_boundaries_flag = try reader.takeBit() == 1;
        vui.max_bytes_per_pic_denom = try reader.takeExpGolomb(u5);
        vui.max_bits_per_mb_denom = try reader.takeExpGolomb(u5);
        vui.log2_max_mv_length_horizontal = try reader.takeExpGolomb(u4);
        vui.log2_max_mv_length_vertical = try reader.takeExpGolomb(u4);
        sps.max_num_reorder_frames = try reader.takeExpGolomb(u8);
        sps.max_dec_frame_buffering = try reader.takeExpGolomb(u8);
    }
}

fn takeChromaSampleLocType(reader: *BitReader) !u3 {
    const value = try reader.takeExpGolomb(u32);
    if (value > 5) return error.ParseError;
    return @intCast(value);
}

// E.2.1: value of max_num_reorder_frames and max_dec_frame_buffering when bitstream_restriction_flag is 0.
fn inferredMaxDecFrameBuffering(sps: *const Sps) u8 {
    const intra_profile = switch (@backingInt(sps.profile_idc)) {
        44, 86, 100, 110, 122, 244 => true,
        else => false,
    };
    if (intra_profile and sps.constraint_set_flags.constraint_set3_flag) return 0;
    return sps.maxDpbFrames();
}

// 7-19 to 7-22
fn cropUnits(sps: *const Sps) struct { x: u32, y: u32 } {
    const field_factor: u32 = if (sps.flags.frame_mbs_only_flag) 1 else 2;
    if (sps.flags.separate_colour_plane_flag or sps.chroma_format_idc == .monochrome) return .{ .x = 1, .y = field_factor };
    return .{ .x = sps.chroma_format_idc.subWidthC(), .y = sps.chroma_format_idc.subHeightC() * field_factor };
}

const testing = std.testing;

test "parse valid SPS" {
    const sps_data = &[_]u8{
        0x67, 0x64, 0x00, 0x1F, 0xAC, 0xD9, 0x40,
        0x50, 0x05, 0xBB, 0x01, 0x6C, 0x80, 0x00,
        0x00, 0x03, 0x00, 0x80, 0x00, 0x00, 0x1E,
        0x07, 0x8C, 0x18, 0xCB,
    };

    const sps = try Sps.parse(sps_data[1..]);

    try testing.expectEqual(.high, sps.profile_idc);
    try testing.expectEqual(.@"3.1", sps.level_idc);
    try testing.expectEqual(0, sps.seq_parameter_set_id);
    try testing.expectEqual(.yuv420, sps.chroma_format_idc);
    try testing.expectEqual(0, sps.bit_depth_luma_minus8);
    try testing.expectEqual(0, sps.bit_depth_chroma_minus8);
    try testing.expectEqual(0, sps.log2_max_frame_num_minus4);
    try testing.expectEqual(0, sps.pic_order_cnt_type);
    try testing.expectEqual(2, sps.log2_max_pic_order_cnt_lsb_minus4);
    try testing.expectEqual(PicOrderCntType1{}, sps.pic_order_cnt_type1);
    try testing.expectEqual(4, sps.max_num_ref_frames);
    try testing.expect(!sps.flags.gaps_in_frame_num_value_allowed_flag);
    try testing.expectEqual(79, sps.pic_width_in_mbs_minus1);
    try testing.expectEqual(44, sps.pic_height_in_map_units_minus1);
    try testing.expect(sps.flags.frame_mbs_only_flag);
    try testing.expect(!sps.flags.mb_adaptive_frame_field_flag);
    try testing.expect(sps.flags.direct_8x8_inference_flag);
    try testing.expect(std.meta.eql(sps.frame_crop, Rect.zero));
    try testing.expect(!sps.flags.seq_scaling_matrix_present_flag);
    try testing.expectEqual(ScalingLists.flat, sps.scaling_lists);

    const vui = sps.vui_parameters.?;
    try testing.expectEqual(VuiParameters.VuiFlags{
        .aspect_ratio_info_present_flag = true,
        .video_signal_type_present_flag = true,
        .video_full_range_flag = true,
        .timing_info_present_flag = true,
        .bitstream_restriction_flag = true,
    }, vui.flags);
    try testing.expectEqual(.@"1:1", vui.aspect_ratio_idc);
    try testing.expectEqual(.unspecified, vui.video_format);
    try testing.expectEqual(.unspecified, vui.colour_primaries);
    try testing.expectEqual(.unspecified, vui.transfer_characteristics);
    try testing.expectEqual(.unspecified, vui.matrix_coefficients);
    try testing.expectEqual(0, vui.chroma_sample_loc_type_top_field);
    try testing.expectEqual(0, vui.chroma_sample_loc_type_bottom_field);
    try testing.expectEqual(1, vui.num_units_in_tick);
    try testing.expectEqual(60, vui.time_scale);
    try testing.expectEqual(0, vui.max_bytes_per_pic_denom);
    try testing.expectEqual(0, vui.max_bits_per_mb_denom);
    try testing.expectEqual(11, vui.log2_max_mv_length_horizontal);
    try testing.expectEqual(11, vui.log2_max_mv_length_vertical);
    try testing.expectEqual(2, sps.max_num_reorder_frames);
    try testing.expectEqual(4, sps.max_dec_frame_buffering);
    try testing.expectEqual(VuiParameters.HrdParameters{}, vui.nal_hrd_parameters);

    try testing.expectEqual(1280, sps.getWidth());
    try testing.expectEqual(720, sps.getHeight());
    try testing.expectEqual(1280, sps.getCodedWidth());
    try testing.expectEqual(720, sps.getCodedHeight());
}

// JVT conformance stream FRExt/HPCALQ_BRCM_B: seq_scaling_matrix_present_flag=1 with every
// seq_scaling_list_present_flag=0, so all lists come from fall-back rule A (Table 7-2).
test "scaling lists absent use fall-back rule A" {
    const data = [_]u8{ 0x27, 0x64, 0x00, 0x28, 0xAD, 0x00, 0x1B, 0x2A, 0x05, 0x82, 0x59 };

    const sps = try Sps.parse(data[1..]);
    try testing.expect(sps.flags.seq_scaling_matrix_present_flag);

    const lists = &sps.scaling_lists;
    for (lists.scaling_list_4x4[0..3]) |list| try testing.expectEqual(default_4x4_intra, list);
    for (lists.scaling_list_4x4[3..6]) |list| try testing.expectEqual(default_4x4_inter, list);
    try testing.expectEqual(default_8x8_intra, lists.scaling_list_8x8[0]);
    try testing.expectEqual(default_8x8_inter, lists.scaling_list_8x8[1]);
    for (lists.scaling_list_8x8[2..6]) |list| try testing.expectEqual(ScalingLists.flat.scaling_list_8x8[0], list);

    try testing.expectEqual(12, sps.log2_max_frame_num_minus4);
    try testing.expectEqual(4, sps.log2_max_pic_order_cnt_lsb_minus4);
    try testing.expectEqual(1, sps.max_num_ref_frames);
    try testing.expectEqual(352, sps.getWidth());
    try testing.expectEqual(288, sps.getHeight());
    try testing.expectEqual(352, sps.getCodedWidth());
    try testing.expectEqual(288, sps.getCodedHeight());
}

// Hand-built SPS that sets every parsed field to a non-default value and exercises every branch:
// 4:4:4 (12 scaling lists: explicit, absent copy, absent default, -8 default, early stop),
// pic_order_cnt_type 1, interlaced with cropping, and a full VUI with NAL and VCL HRD.
// Written by a bit writer and checked field by field against ffmpeg's trace_headers.
test "parse SPS with every field" {
    const data = [_]u8{
        0x67, 0xF4, 0x00, 0x28, 0x21, 0x0D, 0xF0, 0x90, 0x79, 0xB1, 0xE1, 0x10,
        0x48, 0x32, 0x26, 0x0A, 0xC3, 0x82, 0x05, 0xD0, 0x8C, 0x86, 0x0D, 0x93,
        0x8E, 0x1C, 0x38, 0x70, 0xE0, 0x21, 0x8E, 0x1C, 0x38, 0x70, 0xE0, 0x21,
        0x8E, 0x1C, 0x38, 0x70, 0xE0, 0x21, 0x8E, 0x1C, 0x38, 0x70, 0x10, 0xC7,
        0x0E, 0x1C, 0x38, 0x70, 0x10, 0xC7, 0x0E, 0x1C, 0x38, 0x70, 0x10, 0xC7,
        0x0E, 0x1C, 0x38, 0x08, 0x63, 0x87, 0x0E, 0x1C, 0x38, 0x08, 0x63, 0x87,
        0x0E, 0x1C, 0x38, 0x08, 0x63, 0x87, 0x0E, 0x1C, 0x38, 0x08, 0x63, 0x87,
        0x0E, 0x1C, 0x04, 0x32, 0x11, 0x43, 0x02, 0x85, 0x03, 0xD3, 0x28, 0xB3,
        0x11, 0x14, 0x41, 0x60, 0x78, 0x04, 0x4E, 0xDC, 0xBF, 0xF8, 0x00, 0x20,
        0x00, 0x1F, 0x58, 0x48, 0x80, 0x4D, 0x38, 0x00, 0x00, 0x1F, 0x48, 0x00,
        0x07, 0x53, 0x06, 0xCD, 0x00, 0x1F, 0x48, 0x01, 0xF4, 0x40, 0x01, 0x38,
        0x90, 0x00, 0xBB, 0x8C, 0x00, 0x02, 0x22, 0xE2, 0x00, 0x01, 0x38, 0x81,
        0x5E, 0xF7, 0xC6, 0x24, 0x01, 0x2D, 0x00, 0xC8, 0xD4, 0xB6, 0x35, 0x9A,
        0x08, 0x0F, 0x21, 0xA0,
    };

    const sps = try Sps.parse(data[1..]);

    try testing.expectEqual(244, @backingInt(sps.profile_idc));
    try testing.expectEqual(0, @backingInt(sps.constraint_set_flags));
    try testing.expectEqual(.@"4", sps.level_idc);
    try testing.expectEqual(3, sps.seq_parameter_set_id);
    try testing.expectEqual(.yuv444, sps.chroma_format_idc);
    try testing.expectEqual(2, sps.bit_depth_luma_minus8);
    try testing.expectEqual(2, sps.bit_depth_chroma_minus8);
    try testing.expectEqual(Flags{
        .qpprime_y_zero_transform_bypass_flag = true,
        .seq_scaling_matrix_present_flag = true,
        .delta_pic_order_always_zero_flag = true,
        .gaps_in_frame_num_value_allowed_flag = true,
        .mb_adaptive_frame_field_flag = true,
        .direct_8x8_inference_flag = true,
    }, sps.flags);

    const lists = &sps.scaling_lists;
    const list0 = [16]u8{ 17, 32, 31, 30, 23, 15, 33, 39, 39, 35, 35, 14, 28, 32, 27, 27 };
    const list6 = [64]u8{
        5,  12, 19, 26, 33, 40, 7,  14, 21, 28, 35, 42, 9,  16, 23, 30,
        37, 44, 11, 18, 25, 32, 39, 6,  13, 20, 27, 34, 41, 8,  15, 22,
        29, 36, 43, 10, 17, 24, 31, 38, 5,  12, 19, 26, 33, 40, 7,  14,
        21, 28, 35, 42, 9,  16, 23, 30, 37, 44, 11, 18, 25, 32, 39, 6,
    };
    const early_stop_4x4 = [2]u8{ 10, 13 } ++ @as([14]u8, @splat(13));
    const early_stop_8x8 = [3]u8{ 20, 25, 30 } ++ @as([61]u8, @splat(30));
    try testing.expectEqual(list0, lists.scaling_list_4x4[0]);
    try testing.expectEqual(list0, lists.scaling_list_4x4[1]);
    try testing.expectEqual(default_4x4_intra, lists.scaling_list_4x4[2]);
    try testing.expectEqual(early_stop_4x4, lists.scaling_list_4x4[3]);
    try testing.expectEqual(early_stop_4x4, lists.scaling_list_4x4[4]);
    try testing.expectEqual(early_stop_4x4, lists.scaling_list_4x4[5]);
    try testing.expectEqual(list6, lists.scaling_list_8x8[0]);
    try testing.expectEqual(default_8x8_inter, lists.scaling_list_8x8[1]);
    try testing.expectEqual(list6, lists.scaling_list_8x8[2]);
    try testing.expectEqual(default_8x8_inter, lists.scaling_list_8x8[3]);
    try testing.expectEqual(list6, lists.scaling_list_8x8[4]);
    try testing.expectEqual(early_stop_8x8, lists.scaling_list_8x8[5]);
    try testing.expectEqual(0b1010_0100_1101, lists.scaling_list_present_mask);
    try testing.expectEqual(0b0010_0000_0100, lists.use_default_scaling_matrix_mask);

    try testing.expectEqual(5, sps.log2_max_frame_num_minus4);
    try testing.expectEqual(1, sps.pic_order_cnt_type);
    const poc = &sps.pic_order_cnt_type1;
    try testing.expectEqual(-5, poc.offset_for_non_ref_pic);
    try testing.expectEqual(3, poc.offset_for_top_to_bottom_field);
    try testing.expectEqual(3, poc.num_ref_frames_in_pic_order_cnt_cycle);
    try testing.expectEqualSlices(i32, &.{ 1, -2, 4 }, poc.offset_for_ref_frame[0..3]);
    try testing.expectEqual(3, poc.expected_delta_per_pic_order_cnt_cycle);
    try testing.expectEqual(4, sps.max_num_ref_frames);
    try testing.expectEqual(119, sps.pic_width_in_mbs_minus1);
    try testing.expectEqual(33, sps.pic_height_in_map_units_minus1);
    try testing.expect(std.meta.eql(sps.frame_crop, Rect{ .left = 2, .right = 2, .top = 0, .bottom = 4 }));
    try testing.expectEqual(1916, sps.getWidth());
    try testing.expectEqual(1080, sps.getHeight());
    try testing.expectEqual(1920, sps.getCodedWidth());
    try testing.expectEqual(1088, sps.getCodedHeight());

    const vui = sps.vui_parameters.?;
    try testing.expectEqual(VuiParameters.VuiFlags{
        .aspect_ratio_info_present_flag = true,
        .overscan_info_present_flag = true,
        .overscan_appropriate_flag = true,
        .video_signal_type_present_flag = true,
        .video_full_range_flag = true,
        .colour_description_present_flag = true,
        .chroma_loc_info_present_flag = true,
        .timing_info_present_flag = true,
        .fixed_frame_rate_flag = true,
        .bitstream_restriction_flag = true,
        .nal_hrd_parameters_present_flag = true,
        .vcl_hrd_parameters_present_flag = true,
        .low_delay_hrd_flag = false,
        .pic_struct_present_flag = true,
        .motion_vectors_over_pic_boundaries_flag = false,
    }, vui.flags);
    try testing.expectEqual(.extended_sar, vui.aspect_ratio_idc);
    try testing.expectEqual(4, vui.sar_width);
    try testing.expectEqual(3, vui.sar_height);
    try testing.expectEqual(.ntsc, vui.video_format);
    try testing.expectEqual(.bt2020, vui.colour_primaries);
    try testing.expectEqual(.pq, vui.transfer_characteristics);
    try testing.expectEqual(.bt2020_ncl, vui.matrix_coefficients);
    try testing.expectEqual(1, vui.chroma_sample_loc_type_top_field);
    try testing.expectEqual(2, vui.chroma_sample_loc_type_bottom_field);
    try testing.expectEqual(1001, vui.num_units_in_tick);
    try testing.expectEqual(60000, vui.time_scale);

    const nal = &vui.nal_hrd_parameters;
    try testing.expectEqual(2, nal.cpb_cnt_minus1);
    try testing.expectEqual(3, nal.bit_rate_scale);
    try testing.expectEqual(4, nal.cpb_size_scale);
    try testing.expectEqualSlices(u32, &.{ 1000, 5000, 70000 }, nal.bit_rate_value_minus1[0..3]);
    try testing.expectEqualSlices(u32, &.{ 2000, 6000, 80000 }, nal.cpb_size_value_minus1[0..3]);
    try testing.expectEqual(0b010, nal.cbr_flags);
    try testing.expectEqual(23, nal.initial_cpb_removal_delay_length_minus1);
    try testing.expectEqual(23, nal.cpb_removal_delay_length_minus1);
    try testing.expectEqual(23, nal.dpb_output_delay_length_minus1);
    try testing.expectEqual(24, nal.time_offset_length);

    const vcl = &vui.vcl_hrd_parameters;
    try testing.expectEqual(0, vcl.cpb_cnt_minus1);
    try testing.expectEqual(1, vcl.bit_rate_scale);
    try testing.expectEqual(2, vcl.cpb_size_scale);
    try testing.expectEqual(300, vcl.bit_rate_value_minus1[0]);
    try testing.expectEqual(400, vcl.cpb_size_value_minus1[0]);
    try testing.expectEqual(0b1, vcl.cbr_flags);
    try testing.expectEqual(10, vcl.initial_cpb_removal_delay_length_minus1);
    try testing.expectEqual(11, vcl.cpb_removal_delay_length_minus1);
    try testing.expectEqual(12, vcl.dpb_output_delay_length_minus1);
    try testing.expectEqual(13, vcl.time_offset_length);

    // Read after both HRD structures, so these also catch any bit-count error in HRD parsing.
    try testing.expectEqual(2, vui.max_bytes_per_pic_denom);
    try testing.expectEqual(1, vui.max_bits_per_mb_denom);
    try testing.expectEqual(15, vui.log2_max_mv_length_horizontal);
    try testing.expectEqual(14, vui.log2_max_mv_length_vertical);
    try testing.expectEqual(3, sps.max_num_reorder_frames);
    try testing.expectEqual(5, sps.max_dec_frame_buffering);
}

// Hand-built SPSs with VUI but no bitstream restriction, checked against ffmpeg's trace_headers.
test "infer max_dec_frame_buffering when bitstream restriction is absent" {
    // Baseline, level 3.1, 1280x720: 18000 / (80 * 45) = 5.
    const level_31 = try Sps.parse(&.{ 0x42, 0x00, 0x1F, 0xDA, 0x01, 0x40, 0x16, 0xE8, 0x02 });
    try testing.expectEqual(5, level_31.maxDpbFrames());
    try testing.expectEqual(5, level_31.max_num_reorder_frames);
    try testing.expectEqual(5, level_31.max_dec_frame_buffering);

    // Baseline, level_idc 11 with constraint_set3_flag (level 1b), 176x144: 396 / (11 * 9) = 4.
    const level_1b = try Sps.parse(&.{ 0x42, 0x10, 0x0B, 0xDA, 0x0B, 0x13, 0xA0, 0x08 });
    try testing.expectEqual(4, level_1b.maxDpbFrames());
    try testing.expectEqual(4, level_1b.max_dec_frame_buffering);

    // High with constraint_set3_flag, level 4, 1920x1088 interlaced: 32768 / (120 * 34 * 2) = 4,
    // but intra profiles infer 0.
    const intra = try Sps.parse(&.{ 0x64, 0x10, 0x28, 0xAC, 0xB4, 0x03, 0xC0, 0x22, 0x28, 0x02 });
    try testing.expectEqual(4, intra.maxDpbFrames());
    try testing.expectEqual(0, intra.max_num_reorder_frames);
    try testing.expectEqual(0, intra.max_dec_frame_buffering);
}

test "log2_max_pic_order_cnt_lsb_minus4 range" {
    // baseline, level 3.0, sps_id=0, log2_max_frame_num_minus4=0, pic_order_cnt_type=0,
    // log2_max_pic_order_cnt_lsb_minus4=12, then minimal remaining fields.
    const max_valid = [_]u8{ 0x42, 0x00, 0x1E, 0b11100011, 0b01101111, 0x00 };
    const sps = try Sps.parse(&max_valid);
    try testing.expectEqual(12, sps.log2_max_pic_order_cnt_lsb_minus4);

    // Same prefix with log2_max_pic_order_cnt_lsb_minus4=13.
    const out_of_range = [_]u8{ 0x42, 0x00, 0x1E, 0b11100011, 0b10000000 };
    try testing.expectError(error.ParseError, Sps.parse(&out_of_range));
}

test "num_ref_frames_in_pic_order_cnt_cycle range" {
    // baseline, level 3.0, sps_id 0, log2_max_frame_num_minus4 0, pic_order_cnt_type 1, delta_pic_order_always_zero 0,
    // both offsets 0, 255 offset_for_ref_frame equal to 0, then minimal remaining fields.
    const max_valid = [_]u8{
        0x42, 0x00, 0x1E, 0xD3, 0x00, 0x80, 0x7F, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF,
        0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xBC, 0x80,
    };
    const sps = try Sps.parse(&max_valid);
    try testing.expectEqual(255, sps.pic_order_cnt_type1.num_ref_frames_in_pic_order_cnt_cycle);

    // Same prefix with num_ref_frames_in_pic_order_cnt_cycle 256.
    const out_of_range = [_]u8{ 0x42, 0x00, 0x1E, 0xD3, 0x00, 0x80, 0xDE, 0x40 };
    try testing.expectError(error.ParseError, Sps.parse(&out_of_range));
}

test "parse with frame cropping" {
    const data = [_]u8{
        0x67, 0x42, 0xC0, 0x28, 0xD9, 0x00, 0x78, 0x02,
        0x27, 0xE5, 0x84, 0x00, 0x00, 0x03, 0x00, 0x04,
        0x00, 0x00, 0x03, 0x00, 0xF0, 0x3C, 0x60, 0xC9,
        0x20,
    };

    const sps = try Sps.parse(data[1..]);
    try testing.expectEqual(.baseline, sps.profile_idc);
    try testing.expectEqual(.@"4", sps.level_idc);
    try testing.expectEqual(0, sps.seq_parameter_set_id);
    try testing.expect(std.meta.eql(sps.frame_crop, .{ .left = 0, .right = 0, .top = 0, .bottom = 4 }));
    try testing.expectEqual(1920, sps.getWidth());
    try testing.expectEqual(1080, sps.getHeight());
    try testing.expectEqual(1920, sps.getCodedWidth());
    try testing.expectEqual(1088, sps.getCodedHeight());
}

test "pixelFormat maps chroma format and bit depth" {
    const sps_data = &[_]u8{
        0x67, 0x64, 0x00, 0x1F, 0xAC, 0xD9, 0x40,
        0x50, 0x05, 0xBB, 0x01, 0x6C, 0x80, 0x00,
        0x00, 0x03, 0x00, 0x80, 0x00, 0x00, 0x1E,
        0x07, 0x8C, 0x18, 0xCB,
    };
    var sps = try Sps.parse(sps_data[1..]);
    try testing.expectEqual(.yuv420p, sps.pixelFormat());

    const cases = [_]struct { h264.ChromaFormatIdc, u8, PixelFormat }{
        .{ .monochrome, 0, .gray8 },
        .{ .monochrome, 2, .gray10 },
        .{ .monochrome, 4, .gray12 },
        .{ .yuv420, 0, .yuv420p },
        .{ .yuv420, 2, .yuv420p10 },
        .{ .yuv420, 4, .yuv420p12 },
        .{ .yuv422, 0, .yuv422p },
        .{ .yuv422, 2, .yuv422p10 },
        .{ .yuv422, 4, .yuv422p12 },
        .{ .yuv444, 0, .yuv444p },
        .{ .yuv444, 2, .yuv444p10 },
        .{ .yuv444, 4, .yuv444p12 },
        // 9, 11, 13 and 14 bits have no PixelFormat.
        .{ .yuv420, 1, .unknown },
        .{ .yuv420, 3, .unknown },
        .{ .yuv444, 5, .unknown },
        .{ .yuv444, 6, .unknown },
    };
    for (cases) |case| {
        const chroma_format_idc, const bit_depth_minus8, const expected = case;
        sps.chroma_format_idc = chroma_format_idc;
        sps.bit_depth_luma_minus8 = bit_depth_minus8;
        sps.bit_depth_chroma_minus8 = bit_depth_minus8;
        try testing.expectEqual(expected, sps.pixelFormat());
    }
}
