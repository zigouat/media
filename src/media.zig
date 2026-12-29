pub const codecs = @import("codecs.zig");
pub const io = @import("io.zig");
pub const v4l2 = @import("v4l2.zig");
pub const vk = if (build_options.vulkan) @import("vulkan") else void;
pub const BufferPoolAllocator = @import("buffer_pool_allocator.zig").BufferPoolAllocator;
pub const BroadcastChannel = @import("broadcast_channel.zig").BroadcastChannel;
pub const VideoFrame = @import("video_frame.zig");

const std = @import("std");
const builtin = @import("builtin");
const build_options = @import("build_options");
const Allocator = std.mem.Allocator;

/// A special value indicating that a packet's PTS is not set or unkonwm.
///
/// Equivalent to ffmpeg's AV_NOPTS_VALUE.
pub const no_pts: i64 = std.math.minInt(i64);

pub const Rational = struct {
    num: u64,
    den: u64,

    pub fn of(num: u64, den: u64) Rational {
        return .{ .num = num, .den = den };
    }

    pub fn ofDen(den: u64) Rational {
        return .{ .num = 1, .den = den };
    }
};

/// Layout of the pixels of a raw video frame. Names follow FFmpeg's AVPixelFormat.
///
/// The list is not exhaustive and can be extended.
pub const PixelFormat = enum(u8) {
    /// Unknown or unset format: no planes.
    unknown,
    /// Y, 8bpp: one plane of 8-bit luma samples.
    gray8,
    /// Planar YUV 4:2:0, 12bpp: Y plane, then Cb and Cr planes with one sample per 2x2 Y samples.
    yuv420p,
    /// Planar YUV 4:2:2, 16bpp: Y plane, then Cb and Cr planes with one sample per 2x1 Y samples.
    yuv422p,
    /// Planar YUV 4:4:4, 24bpp: Y, Cb and Cr planes, all full resolution.
    yuv444p,
    /// Y, 16bpp: one plane of 10-bit luma in the low bits of little-endian u16.
    gray10le,
    /// Y, 16bpp: one plane of 10-bit luma in the low bits of big-endian u16.
    gray10be,
    /// Planar YUV 4:2:0, 24bpp: like `yuv420p`, 10-bit samples in the low bits of little-endian u16.
    yuv420p10le,
    /// Planar YUV 4:2:0, 24bpp: like `yuv420p`, 10-bit samples in the low bits of big-endian u16.
    yuv420p10be,
    /// Planar YUV 4:2:2, 32bpp: like `yuv422p`, 10-bit samples in the low bits of little-endian u16.
    yuv422p10le,
    /// Planar YUV 4:2:2, 32bpp: like `yuv422p`, 10-bit samples in the low bits of big-endian u16.
    yuv422p10be,
    /// Planar YUV 4:4:4, 48bpp: like `yuv444p`, 10-bit samples in the low bits of little-endian u16.
    yuv444p10le,
    /// Planar YUV 4:4:4, 48bpp: like `yuv444p`, 10-bit samples in the low bits of big-endian u16.
    yuv444p10be,
    /// Y, 16bpp: one plane of 12-bit luma in the low bits of little-endian u16.
    gray12le,
    /// Y, 16bpp: one plane of 12-bit luma in the low bits of big-endian u16.
    gray12be,
    /// Planar YUV 4:2:0, 24bpp: like `yuv420p`, 12-bit samples in the low bits of little-endian u16.
    yuv420p12le,
    /// Planar YUV 4:2:0, 24bpp: like `yuv420p`, 12-bit samples in the low bits of big-endian u16.
    yuv420p12be,
    /// Planar YUV 4:2:2, 32bpp: like `yuv422p`, 12-bit samples in the low bits of little-endian u16.
    yuv422p12le,
    /// Planar YUV 4:2:2, 32bpp: like `yuv422p`, 12-bit samples in the low bits of big-endian u16.
    yuv422p12be,
    /// Planar YUV 4:4:4, 48bpp: like `yuv444p`, 12-bit samples in the low bits of little-endian u16.
    yuv444p12le,
    /// Planar YUV 4:4:4, 48bpp: like `yuv444p`, 12-bit samples in the low bits of big-endian u16.
    yuv444p12be,
    /// Y, 16bpp: one plane of 10-bit luma in the high bits of little-endian u16.
    gray10msble,
    /// Y, 16bpp: one plane of 10-bit luma in the high bits of big-endian u16.
    gray10msbbe,
    /// Planar YUV 4:2:0, 24bpp: like `yuv420p`, 10-bit samples in the high bits of little-endian u16.
    yuv420p10msble,
    /// Planar YUV 4:2:0, 24bpp: like `yuv420p`, 10-bit samples in the high bits of big-endian u16.
    yuv420p10msbbe,
    /// Planar YUV 4:2:2, 32bpp: like `yuv422p`, 10-bit samples in the high bits of little-endian u16.
    yuv422p10msble,
    /// Planar YUV 4:2:2, 32bpp: like `yuv422p`, 10-bit samples in the high bits of big-endian u16.
    yuv422p10msbbe,
    /// Planar YUV 4:4:4, 48bpp: like `yuv444p`, 10-bit samples in the high bits of little-endian u16.
    yuv444p10msble,
    /// Planar YUV 4:4:4, 48bpp: like `yuv444p`, 10-bit samples in the high bits of big-endian u16.
    yuv444p10msbbe,
    /// Y, 16bpp: one plane of 12-bit luma in the high bits of little-endian u16.
    gray12msble,
    /// Y, 16bpp: one plane of 12-bit luma in the high bits of big-endian u16.
    gray12msbbe,
    /// Planar YUV 4:2:0, 24bpp: like `yuv420p`, 12-bit samples in the high bits of little-endian u16.
    yuv420p12msble,
    /// Planar YUV 4:2:0, 24bpp: like `yuv420p`, 12-bit samples in the high bits of big-endian u16.
    yuv420p12msbbe,
    /// Planar YUV 4:2:2, 32bpp: like `yuv422p`, 12-bit samples in the high bits of little-endian u16.
    yuv422p12msble,
    /// Planar YUV 4:2:2, 32bpp: like `yuv422p`, 12-bit samples in the high bits of big-endian u16.
    yuv422p12msbbe,
    /// Planar YUV 4:4:4, 48bpp: like `yuv444p`, 12-bit samples in the high bits of little-endian u16.
    yuv444p12msble,
    /// Planar YUV 4:4:4, 48bpp: like `yuv444p`, 12-bit samples in the high bits of big-endian u16.
    yuv444p12msbbe,
    /// Y, 16bpp: one plane of 16-bit luma in little-endian u16.
    gray16le,
    /// Y, 16bpp: one plane of 16-bit luma in big-endian u16.
    gray16be,
    /// Planar YUV 4:2:0, 24bpp: like `yuv420p`, 16-bit samples in little-endian u16.
    yuv420p16le,
    /// Planar YUV 4:2:0, 24bpp: like `yuv420p`, 16-bit samples in big-endian u16.
    yuv420p16be,
    /// Planar YUV 4:2:2, 32bpp: like `yuv422p`, 16-bit samples in little-endian u16.
    yuv422p16le,
    /// Planar YUV 4:2:2, 32bpp: like `yuv422p`, 16-bit samples in big-endian u16.
    yuv422p16be,
    /// Planar YUV 4:4:4, 48bpp: like `yuv444p`, 16-bit samples in little-endian u16.
    yuv444p16le,
    /// Planar YUV 4:4:4, 48bpp: like `yuv444p`, 16-bit samples in big-endian u16.
    yuv444p16be,
    /// Semi-planar YUV 4:2:0, 12bpp: Y plane, then one plane of interleaved CbCr pairs, one pair per 2x2 Y samples.
    nv12,
    /// Semi-planar YUV 4:2:2, 16bpp: Y plane, then one plane of interleaved CbCr pairs, one pair per 2x1 Y samples.
    nv16,
    /// Semi-planar YUV 4:4:4, 24bpp: Y plane, then one plane of interleaved CbCr pairs, one pair per Y sample.
    nv24,
    /// Semi-planar YUV 4:2:0, 24bpp: like `nv12`, 10-bit samples in the high bits of little-endian u16.
    p010le,
    /// Semi-planar YUV 4:2:0, 24bpp: like `nv12`, 10-bit samples in the high bits of big-endian u16.
    p010be,
    /// Semi-planar YUV 4:2:0, 24bpp: like `nv12`, 12-bit samples in the high bits of little-endian u16.
    p012le,
    /// Semi-planar YUV 4:2:0, 24bpp: like `nv12`, 12-bit samples in the high bits of big-endian u16.
    p012be,
    /// Semi-planar YUV 4:2:0, 24bpp: like `nv12`, 16-bit samples in little-endian u16.
    p016le,
    /// Semi-planar YUV 4:2:0, 24bpp: like `nv12`, 16-bit samples in big-endian u16.
    p016be,
    /// Semi-planar YUV 4:2:2, 32bpp: like `nv16`, 10-bit samples in the high bits of little-endian u16.
    p210le,
    /// Semi-planar YUV 4:2:2, 32bpp: like `nv16`, 10-bit samples in the high bits of big-endian u16.
    p210be,
    /// Semi-planar YUV 4:2:2, 32bpp: like `nv16`, 12-bit samples in the high bits of little-endian u16.
    p212le,
    /// Semi-planar YUV 4:2:2, 32bpp: like `nv16`, 12-bit samples in the high bits of big-endian u16.
    p212be,
    /// Semi-planar YUV 4:2:2, 32bpp: like `nv16`, 16-bit samples in little-endian u16.
    p216le,
    /// Semi-planar YUV 4:2:2, 32bpp: like `nv16`, 16-bit samples in big-endian u16.
    p216be,
    /// Semi-planar YUV 4:4:4, 48bpp: like `nv24`, 10-bit samples in the high bits of little-endian u16.
    p410le,
    /// Semi-planar YUV 4:4:4, 48bpp: like `nv24`, 10-bit samples in the high bits of big-endian u16.
    p410be,
    /// Semi-planar YUV 4:4:4, 48bpp: like `nv24`, 12-bit samples in the high bits of little-endian u16.
    p412le,
    /// Semi-planar YUV 4:4:4, 48bpp: like `nv24`, 12-bit samples in the high bits of big-endian u16.
    p412be,
    /// Semi-planar YUV 4:4:4, 48bpp: like `nv24`, 16-bit samples in little-endian u16.
    p416le,
    /// Semi-planar YUV 4:4:4, 48bpp: like `nv24`, 16-bit samples in big-endian u16.
    p416be,
    /// Packed RGB 8:8:8, 24bpp: one plane of R, G, B bytes per pixel.
    rgb24,
    /// Packed RGBA 8:8:8:8, 32bpp: one plane of R, G, B, A bytes per pixel.
    rgba,
    /// Packed BGR 8:8:8, 24bpp: one plane of B, G, R bytes per pixel.
    bgr24,
    /// Packed BGRA 8:8:8:8, 32bpp: one plane of B, G, R, A bytes per pixel.
    bgra,
    /// Packed ARGB 8:8:8:8, 32bpp: one plane of A, R, G, B bytes per pixel.
    argb,
    /// Packed ABGR 8:8:8:8, 32bpp: one plane of A, B, G, R bytes per pixel.
    abgr,
    /// Packed RGB 8:8:8, 32bpp: one plane of R, G, B bytes and one unused byte per pixel.
    rgbx,
    /// Packed BGR 8:8:8, 32bpp: one plane of B, G, R bytes and one unused byte per pixel.
    bgrx,
    /// Packed RGB 8:8:8, 32bpp: one plane of one unused byte and R, G, B bytes per pixel.
    xrgb,
    /// Packed BGR 8:8:8, 32bpp: one plane of one unused byte and B, G, R bytes per pixel.
    xbgr,
    /// Packed YUV 4:2:2, 16bpp: one plane of Y0, Cb, Y1, Cr bytes per 2 pixels.
    yuyv422,
    /// Packed YUV 4:2:2, 16bpp: one plane of Y0, Cr, Y1, Cb bytes per 2 pixels.
    yvyu422,
    /// Packed YUV 4:2:2, 16bpp: one plane of Cb, Y0, Cr, Y1 bytes per 2 pixels.
    uyvy422,
    /// Packed YUV 4:2:2, 16bpp: one plane of Cr, Y0, Cb, Y1 bytes per 2 pixels.
    vyuy422,
    /// Packed YUV 4:2:2, 32bpp: like `yuyv422`, 10-bit samples in the high bits of little-endian u16.
    y210le,
    /// Packed YUV 4:2:2, 32bpp: like `yuyv422`, 10-bit samples in the high bits of big-endian u16.
    y210be,
    /// Packed YUV 4:2:2, 32bpp: like `yuyv422`, 12-bit samples in the high bits of little-endian u16.
    y212le,
    /// Packed YUV 4:2:2, 32bpp: like `yuyv422`, 12-bit samples in the high bits of big-endian u16.
    y212be,
    /// Packed YUV 4:2:2, 32bpp: like `yuyv422`, 16-bit samples in little-endian u16.
    y216le,
    /// Packed YUV 4:2:2, 32bpp: like `yuyv422`, 16-bit samples in big-endian u16.
    y216be,
    /// Packed YUVA 4:4:4:4, 32bpp: one plane of A, Y, Cb, Cr bytes per pixel.
    ayuv,
    /// Packed YUVA 4:4:4:4, 32bpp: one plane of Cr, Cb, Y, A bytes per pixel.
    vuya,
    /// Packed YUV 4:4:4, 32bpp: one plane of Cr, Cb, Y bytes and one unused byte per pixel.
    vuyx,

    pub const gray10: PixelFormat = native(.gray10le, .gray10be);
    pub const yuv420p10: PixelFormat = native(.yuv420p10le, .yuv420p10be);
    pub const yuv422p10: PixelFormat = native(.yuv422p10le, .yuv422p10be);
    pub const yuv444p10: PixelFormat = native(.yuv444p10le, .yuv444p10be);
    pub const gray12: PixelFormat = native(.gray12le, .gray12be);
    pub const yuv420p12: PixelFormat = native(.yuv420p12le, .yuv420p12be);
    pub const yuv422p12: PixelFormat = native(.yuv422p12le, .yuv422p12be);
    pub const yuv444p12: PixelFormat = native(.yuv444p12le, .yuv444p12be);
    pub const p010: PixelFormat = native(.p010le, .p010be);
    pub const p012: PixelFormat = native(.p012le, .p012be);
    pub const p016: PixelFormat = native(.p016le, .p016be);
    pub const p210: PixelFormat = native(.p210le, .p210be);
    pub const p216: PixelFormat = native(.p216le, .p216be);
    pub const p410: PixelFormat = native(.p410le, .p410be);
    pub const p416: PixelFormat = native(.p416le, .p416be);
    pub const gray10msb: PixelFormat = native(.gray10msble, .gray10msbbe);
    pub const yuv420p10msb: PixelFormat = native(.yuv420p10msble, .yuv420p10msbbe);
    pub const yuv422p10msb: PixelFormat = native(.yuv422p10msble, .yuv422p10msbbe);
    pub const yuv444p10msb: PixelFormat = native(.yuv444p10msble, .yuv444p10msbbe);
    pub const gray12msb: PixelFormat = native(.gray12msble, .gray12msbbe);
    pub const yuv420p12msb: PixelFormat = native(.yuv420p12msble, .yuv420p12msbbe);
    pub const yuv422p12msb: PixelFormat = native(.yuv422p12msble, .yuv422p12msbbe);
    pub const yuv444p12msb: PixelFormat = native(.yuv444p12msble, .yuv444p12msbbe);
    pub const gray16: PixelFormat = native(.gray16le, .gray16be);
    pub const yuv420p16: PixelFormat = native(.yuv420p16le, .yuv420p16be);
    pub const yuv422p16: PixelFormat = native(.yuv422p16le, .yuv422p16be);
    pub const yuv444p16: PixelFormat = native(.yuv444p16le, .yuv444p16be);
    pub const p212: PixelFormat = native(.p212le, .p212be);
    pub const p412: PixelFormat = native(.p412le, .p412be);
    pub const y210: PixelFormat = native(.y210le, .y210be);
    pub const y212: PixelFormat = native(.y212le, .y212be);
    pub const y216: PixelFormat = native(.y216le, .y216be);

    fn native(little: PixelFormat, big: PixelFormat) PixelFormat {
        return switch (builtin.cpu.arch.endian()) {
            .little => little,
            .big => big,
        };
    }

    /// Memory layout of a pixel format, in the spirit of FFmpeg's AVPixFmtDescriptor.
    pub const Descriptor = packed struct(u16) {
        layout: Layout,
        /// Components per pixel: 1 (gray), 3 (YUV or RGB) or 4 (with alpha or an unused padding byte).
        ///
        /// 0 only for `unknown`.
        component_count: u3,
        /// Horizontal chroma subsampling shift: chroma width is `width >> log2_chroma_w`, rounded up.
        log2_chroma_w: u1,
        /// Vertical chroma subsampling shift: chroma height is `height >> log2_chroma_h`, rounded up.
        log2_chroma_h: u1,
        bit_depth_minus8: u4,
        /// Byte order of samples wider than 8 bits.
        big_endian: bool,
        /// Samples sit in the high bits of their 16-bit container (P010, Vulkan X6/X4 formats) instead of the low bits.
        msb_aligned: bool,
        _pad: u3,

        pub const Layout = enum(u2) {
            /// One plane per component.
            planar,
            /// Luma plane, then one plane of interleaved Cb/Cr pairs (NV12, P010).
            semi_planar,
            /// All components interleaved in a single plane.
            interleaved,
        };

        pub const none: Descriptor = @fromBackingInt(0);

        /// Number of planes of the format.
        pub fn planeCount(desc: Descriptor) u3 {
            return switch (desc.layout) {
                .planar => desc.component_count,
                .semi_planar => 2,
                .interleaved => @intFromBool(desc.component_count != 0),
            };
        }

        /// Bytes used to store one sample: 1 for 8-bit formats, 2 for deeper ones.
        pub fn bytesPerSample(desc: Descriptor) u2 {
            return if (desc.bit_depth_minus8 == 0) 1 else 2;
        }
    };

    /// Returns the memory layout of `pixel_format`.
    pub fn descriptor(pixel_format: PixelFormat) Descriptor {
        return switch (pixel_format) {
            .unknown => .none,
            .gray8 => .{ .layout = .planar, .component_count = 1, .log2_chroma_w = 0, .log2_chroma_h = 0, .bit_depth_minus8 = 0, .big_endian = false, .msb_aligned = false, ._pad = 0 },
            .yuv420p => .{ .layout = .planar, .component_count = 3, .log2_chroma_w = 1, .log2_chroma_h = 1, .bit_depth_minus8 = 0, .big_endian = false, .msb_aligned = false, ._pad = 0 },
            .yuv422p => .{ .layout = .planar, .component_count = 3, .log2_chroma_w = 1, .log2_chroma_h = 0, .bit_depth_minus8 = 0, .big_endian = false, .msb_aligned = false, ._pad = 0 },
            .yuv444p => .{ .layout = .planar, .component_count = 3, .log2_chroma_w = 0, .log2_chroma_h = 0, .bit_depth_minus8 = 0, .big_endian = false, .msb_aligned = false, ._pad = 0 },
            .gray10le => .{ .layout = .planar, .component_count = 1, .log2_chroma_w = 0, .log2_chroma_h = 0, .bit_depth_minus8 = 2, .big_endian = false, .msb_aligned = false, ._pad = 0 },
            .gray10be => .{ .layout = .planar, .component_count = 1, .log2_chroma_w = 0, .log2_chroma_h = 0, .bit_depth_minus8 = 2, .big_endian = true, .msb_aligned = false, ._pad = 0 },
            .yuv420p10le => .{ .layout = .planar, .component_count = 3, .log2_chroma_w = 1, .log2_chroma_h = 1, .bit_depth_minus8 = 2, .big_endian = false, .msb_aligned = false, ._pad = 0 },
            .yuv420p10be => .{ .layout = .planar, .component_count = 3, .log2_chroma_w = 1, .log2_chroma_h = 1, .bit_depth_minus8 = 2, .big_endian = true, .msb_aligned = false, ._pad = 0 },
            .yuv422p10le => .{ .layout = .planar, .component_count = 3, .log2_chroma_w = 1, .log2_chroma_h = 0, .bit_depth_minus8 = 2, .big_endian = false, .msb_aligned = false, ._pad = 0 },
            .yuv422p10be => .{ .layout = .planar, .component_count = 3, .log2_chroma_w = 1, .log2_chroma_h = 0, .bit_depth_minus8 = 2, .big_endian = true, .msb_aligned = false, ._pad = 0 },
            .yuv444p10le => .{ .layout = .planar, .component_count = 3, .log2_chroma_w = 0, .log2_chroma_h = 0, .bit_depth_minus8 = 2, .big_endian = false, .msb_aligned = false, ._pad = 0 },
            .yuv444p10be => .{ .layout = .planar, .component_count = 3, .log2_chroma_w = 0, .log2_chroma_h = 0, .bit_depth_minus8 = 2, .big_endian = true, .msb_aligned = false, ._pad = 0 },
            .gray12le => .{ .layout = .planar, .component_count = 1, .log2_chroma_w = 0, .log2_chroma_h = 0, .bit_depth_minus8 = 4, .big_endian = false, .msb_aligned = false, ._pad = 0 },
            .gray12be => .{ .layout = .planar, .component_count = 1, .log2_chroma_w = 0, .log2_chroma_h = 0, .bit_depth_minus8 = 4, .big_endian = true, .msb_aligned = false, ._pad = 0 },
            .yuv420p12le => .{ .layout = .planar, .component_count = 3, .log2_chroma_w = 1, .log2_chroma_h = 1, .bit_depth_minus8 = 4, .big_endian = false, .msb_aligned = false, ._pad = 0 },
            .yuv420p12be => .{ .layout = .planar, .component_count = 3, .log2_chroma_w = 1, .log2_chroma_h = 1, .bit_depth_minus8 = 4, .big_endian = true, .msb_aligned = false, ._pad = 0 },
            .yuv422p12le => .{ .layout = .planar, .component_count = 3, .log2_chroma_w = 1, .log2_chroma_h = 0, .bit_depth_minus8 = 4, .big_endian = false, .msb_aligned = false, ._pad = 0 },
            .yuv422p12be => .{ .layout = .planar, .component_count = 3, .log2_chroma_w = 1, .log2_chroma_h = 0, .bit_depth_minus8 = 4, .big_endian = true, .msb_aligned = false, ._pad = 0 },
            .yuv444p12le => .{ .layout = .planar, .component_count = 3, .log2_chroma_w = 0, .log2_chroma_h = 0, .bit_depth_minus8 = 4, .big_endian = false, .msb_aligned = false, ._pad = 0 },
            .yuv444p12be => .{ .layout = .planar, .component_count = 3, .log2_chroma_w = 0, .log2_chroma_h = 0, .bit_depth_minus8 = 4, .big_endian = true, .msb_aligned = false, ._pad = 0 },
            .gray10msble => .{ .layout = .planar, .component_count = 1, .log2_chroma_w = 0, .log2_chroma_h = 0, .bit_depth_minus8 = 2, .big_endian = false, .msb_aligned = true, ._pad = 0 },
            .gray10msbbe => .{ .layout = .planar, .component_count = 1, .log2_chroma_w = 0, .log2_chroma_h = 0, .bit_depth_minus8 = 2, .big_endian = true, .msb_aligned = true, ._pad = 0 },
            .yuv420p10msble => .{ .layout = .planar, .component_count = 3, .log2_chroma_w = 1, .log2_chroma_h = 1, .bit_depth_minus8 = 2, .big_endian = false, .msb_aligned = true, ._pad = 0 },
            .yuv420p10msbbe => .{ .layout = .planar, .component_count = 3, .log2_chroma_w = 1, .log2_chroma_h = 1, .bit_depth_minus8 = 2, .big_endian = true, .msb_aligned = true, ._pad = 0 },
            .yuv422p10msble => .{ .layout = .planar, .component_count = 3, .log2_chroma_w = 1, .log2_chroma_h = 0, .bit_depth_minus8 = 2, .big_endian = false, .msb_aligned = true, ._pad = 0 },
            .yuv422p10msbbe => .{ .layout = .planar, .component_count = 3, .log2_chroma_w = 1, .log2_chroma_h = 0, .bit_depth_minus8 = 2, .big_endian = true, .msb_aligned = true, ._pad = 0 },
            .yuv444p10msble => .{ .layout = .planar, .component_count = 3, .log2_chroma_w = 0, .log2_chroma_h = 0, .bit_depth_minus8 = 2, .big_endian = false, .msb_aligned = true, ._pad = 0 },
            .yuv444p10msbbe => .{ .layout = .planar, .component_count = 3, .log2_chroma_w = 0, .log2_chroma_h = 0, .bit_depth_minus8 = 2, .big_endian = true, .msb_aligned = true, ._pad = 0 },
            .gray12msble => .{ .layout = .planar, .component_count = 1, .log2_chroma_w = 0, .log2_chroma_h = 0, .bit_depth_minus8 = 4, .big_endian = false, .msb_aligned = true, ._pad = 0 },
            .gray12msbbe => .{ .layout = .planar, .component_count = 1, .log2_chroma_w = 0, .log2_chroma_h = 0, .bit_depth_minus8 = 4, .big_endian = true, .msb_aligned = true, ._pad = 0 },
            .yuv420p12msble => .{ .layout = .planar, .component_count = 3, .log2_chroma_w = 1, .log2_chroma_h = 1, .bit_depth_minus8 = 4, .big_endian = false, .msb_aligned = true, ._pad = 0 },
            .yuv420p12msbbe => .{ .layout = .planar, .component_count = 3, .log2_chroma_w = 1, .log2_chroma_h = 1, .bit_depth_minus8 = 4, .big_endian = true, .msb_aligned = true, ._pad = 0 },
            .yuv422p12msble => .{ .layout = .planar, .component_count = 3, .log2_chroma_w = 1, .log2_chroma_h = 0, .bit_depth_minus8 = 4, .big_endian = false, .msb_aligned = true, ._pad = 0 },
            .yuv422p12msbbe => .{ .layout = .planar, .component_count = 3, .log2_chroma_w = 1, .log2_chroma_h = 0, .bit_depth_minus8 = 4, .big_endian = true, .msb_aligned = true, ._pad = 0 },
            .yuv444p12msble => .{ .layout = .planar, .component_count = 3, .log2_chroma_w = 0, .log2_chroma_h = 0, .bit_depth_minus8 = 4, .big_endian = false, .msb_aligned = true, ._pad = 0 },
            .yuv444p12msbbe => .{ .layout = .planar, .component_count = 3, .log2_chroma_w = 0, .log2_chroma_h = 0, .bit_depth_minus8 = 4, .big_endian = true, .msb_aligned = true, ._pad = 0 },
            .gray16le => .{ .layout = .planar, .component_count = 1, .log2_chroma_w = 0, .log2_chroma_h = 0, .bit_depth_minus8 = 8, .big_endian = false, .msb_aligned = false, ._pad = 0 },
            .gray16be => .{ .layout = .planar, .component_count = 1, .log2_chroma_w = 0, .log2_chroma_h = 0, .bit_depth_minus8 = 8, .big_endian = true, .msb_aligned = false, ._pad = 0 },
            .yuv420p16le => .{ .layout = .planar, .component_count = 3, .log2_chroma_w = 1, .log2_chroma_h = 1, .bit_depth_minus8 = 8, .big_endian = false, .msb_aligned = false, ._pad = 0 },
            .yuv420p16be => .{ .layout = .planar, .component_count = 3, .log2_chroma_w = 1, .log2_chroma_h = 1, .bit_depth_minus8 = 8, .big_endian = true, .msb_aligned = false, ._pad = 0 },
            .yuv422p16le => .{ .layout = .planar, .component_count = 3, .log2_chroma_w = 1, .log2_chroma_h = 0, .bit_depth_minus8 = 8, .big_endian = false, .msb_aligned = false, ._pad = 0 },
            .yuv422p16be => .{ .layout = .planar, .component_count = 3, .log2_chroma_w = 1, .log2_chroma_h = 0, .bit_depth_minus8 = 8, .big_endian = true, .msb_aligned = false, ._pad = 0 },
            .yuv444p16le => .{ .layout = .planar, .component_count = 3, .log2_chroma_w = 0, .log2_chroma_h = 0, .bit_depth_minus8 = 8, .big_endian = false, .msb_aligned = false, ._pad = 0 },
            .yuv444p16be => .{ .layout = .planar, .component_count = 3, .log2_chroma_w = 0, .log2_chroma_h = 0, .bit_depth_minus8 = 8, .big_endian = true, .msb_aligned = false, ._pad = 0 },
            .nv12 => .{ .layout = .semi_planar, .component_count = 3, .log2_chroma_w = 1, .log2_chroma_h = 1, .bit_depth_minus8 = 0, .big_endian = false, .msb_aligned = false, ._pad = 0 },
            .p010le => .{ .layout = .semi_planar, .component_count = 3, .log2_chroma_w = 1, .log2_chroma_h = 1, .bit_depth_minus8 = 2, .big_endian = false, .msb_aligned = true, ._pad = 0 },
            .p010be => .{ .layout = .semi_planar, .component_count = 3, .log2_chroma_w = 1, .log2_chroma_h = 1, .bit_depth_minus8 = 2, .big_endian = true, .msb_aligned = true, ._pad = 0 },
            .p012le => .{ .layout = .semi_planar, .component_count = 3, .log2_chroma_w = 1, .log2_chroma_h = 1, .bit_depth_minus8 = 4, .big_endian = false, .msb_aligned = true, ._pad = 0 },
            .p012be => .{ .layout = .semi_planar, .component_count = 3, .log2_chroma_w = 1, .log2_chroma_h = 1, .bit_depth_minus8 = 4, .big_endian = true, .msb_aligned = true, ._pad = 0 },
            .p016le => .{ .layout = .semi_planar, .component_count = 3, .log2_chroma_w = 1, .log2_chroma_h = 1, .bit_depth_minus8 = 8, .big_endian = false, .msb_aligned = false, ._pad = 0 },
            .p016be => .{ .layout = .semi_planar, .component_count = 3, .log2_chroma_w = 1, .log2_chroma_h = 1, .bit_depth_minus8 = 8, .big_endian = true, .msb_aligned = false, ._pad = 0 },
            .nv16 => .{ .layout = .semi_planar, .component_count = 3, .log2_chroma_w = 1, .log2_chroma_h = 0, .bit_depth_minus8 = 0, .big_endian = false, .msb_aligned = false, ._pad = 0 },
            .p210le => .{ .layout = .semi_planar, .component_count = 3, .log2_chroma_w = 1, .log2_chroma_h = 0, .bit_depth_minus8 = 2, .big_endian = false, .msb_aligned = true, ._pad = 0 },
            .p210be => .{ .layout = .semi_planar, .component_count = 3, .log2_chroma_w = 1, .log2_chroma_h = 0, .bit_depth_minus8 = 2, .big_endian = true, .msb_aligned = true, ._pad = 0 },
            .p212le => .{ .layout = .semi_planar, .component_count = 3, .log2_chroma_w = 1, .log2_chroma_h = 0, .bit_depth_minus8 = 4, .big_endian = false, .msb_aligned = true, ._pad = 0 },
            .p212be => .{ .layout = .semi_planar, .component_count = 3, .log2_chroma_w = 1, .log2_chroma_h = 0, .bit_depth_minus8 = 4, .big_endian = true, .msb_aligned = true, ._pad = 0 },
            .p216le => .{ .layout = .semi_planar, .component_count = 3, .log2_chroma_w = 1, .log2_chroma_h = 0, .bit_depth_minus8 = 8, .big_endian = false, .msb_aligned = false, ._pad = 0 },
            .p216be => .{ .layout = .semi_planar, .component_count = 3, .log2_chroma_w = 1, .log2_chroma_h = 0, .bit_depth_minus8 = 8, .big_endian = true, .msb_aligned = false, ._pad = 0 },
            .nv24 => .{ .layout = .semi_planar, .component_count = 3, .log2_chroma_w = 0, .log2_chroma_h = 0, .bit_depth_minus8 = 0, .big_endian = false, .msb_aligned = false, ._pad = 0 },
            .p410le => .{ .layout = .semi_planar, .component_count = 3, .log2_chroma_w = 0, .log2_chroma_h = 0, .bit_depth_minus8 = 2, .big_endian = false, .msb_aligned = true, ._pad = 0 },
            .p410be => .{ .layout = .semi_planar, .component_count = 3, .log2_chroma_w = 0, .log2_chroma_h = 0, .bit_depth_minus8 = 2, .big_endian = true, .msb_aligned = true, ._pad = 0 },
            .p412le => .{ .layout = .semi_planar, .component_count = 3, .log2_chroma_w = 0, .log2_chroma_h = 0, .bit_depth_minus8 = 4, .big_endian = false, .msb_aligned = true, ._pad = 0 },
            .p412be => .{ .layout = .semi_planar, .component_count = 3, .log2_chroma_w = 0, .log2_chroma_h = 0, .bit_depth_minus8 = 4, .big_endian = true, .msb_aligned = true, ._pad = 0 },
            .p416le => .{ .layout = .semi_planar, .component_count = 3, .log2_chroma_w = 0, .log2_chroma_h = 0, .bit_depth_minus8 = 8, .big_endian = false, .msb_aligned = false, ._pad = 0 },
            .p416be => .{ .layout = .semi_planar, .component_count = 3, .log2_chroma_w = 0, .log2_chroma_h = 0, .bit_depth_minus8 = 8, .big_endian = true, .msb_aligned = false, ._pad = 0 },
            .rgb24 => .{ .layout = .interleaved, .component_count = 3, .log2_chroma_w = 0, .log2_chroma_h = 0, .bit_depth_minus8 = 0, .big_endian = false, .msb_aligned = false, ._pad = 0 },
            .rgba => .{ .layout = .interleaved, .component_count = 4, .log2_chroma_w = 0, .log2_chroma_h = 0, .bit_depth_minus8 = 0, .big_endian = false, .msb_aligned = false, ._pad = 0 },
            .bgr24 => .{ .layout = .interleaved, .component_count = 3, .log2_chroma_w = 0, .log2_chroma_h = 0, .bit_depth_minus8 = 0, .big_endian = false, .msb_aligned = false, ._pad = 0 },
            .bgra, .argb, .abgr, .rgbx, .bgrx, .xrgb, .xbgr => .{ .layout = .interleaved, .component_count = 4, .log2_chroma_w = 0, .log2_chroma_h = 0, .bit_depth_minus8 = 0, .big_endian = false, .msb_aligned = false, ._pad = 0 },
            .yuyv422, .yvyu422, .uyvy422, .vyuy422 => .{ .layout = .interleaved, .component_count = 3, .log2_chroma_w = 1, .log2_chroma_h = 0, .bit_depth_minus8 = 0, .big_endian = false, .msb_aligned = false, ._pad = 0 },
            .y210le => .{ .layout = .interleaved, .component_count = 3, .log2_chroma_w = 1, .log2_chroma_h = 0, .bit_depth_minus8 = 2, .big_endian = false, .msb_aligned = true, ._pad = 0 },
            .y210be => .{ .layout = .interleaved, .component_count = 3, .log2_chroma_w = 1, .log2_chroma_h = 0, .bit_depth_minus8 = 2, .big_endian = true, .msb_aligned = true, ._pad = 0 },
            .y212le => .{ .layout = .interleaved, .component_count = 3, .log2_chroma_w = 1, .log2_chroma_h = 0, .bit_depth_minus8 = 4, .big_endian = false, .msb_aligned = true, ._pad = 0 },
            .y212be => .{ .layout = .interleaved, .component_count = 3, .log2_chroma_w = 1, .log2_chroma_h = 0, .bit_depth_minus8 = 4, .big_endian = true, .msb_aligned = true, ._pad = 0 },
            .y216le => .{ .layout = .interleaved, .component_count = 3, .log2_chroma_w = 1, .log2_chroma_h = 0, .bit_depth_minus8 = 8, .big_endian = false, .msb_aligned = false, ._pad = 0 },
            .y216be => .{ .layout = .interleaved, .component_count = 3, .log2_chroma_w = 1, .log2_chroma_h = 0, .bit_depth_minus8 = 8, .big_endian = true, .msb_aligned = false, ._pad = 0 },
            .ayuv, .vuya, .vuyx => .{ .layout = .interleaved, .component_count = 4, .log2_chroma_w = 0, .log2_chroma_h = 0, .bit_depth_minus8 = 0, .big_endian = false, .msb_aligned = false, ._pad = 0 },
        };
    }
};

/// Enumeration of supported media codecs. This is not exhaustive and can be extended as needed.
pub const Codec = enum {
    unknown,
    raw,
    // Video
    h264,
    h265,
    vp8,
    vp9,
    av1,
    // Audio
    aac,
    opus,
};

/// Represents a media packet, which may contain video frames, audio samples, or other media data.
pub const Packet = struct {
    const BufferRef = struct {
        ref_count: std.atomic.Value(u32),
        capacity: usize,
        alignment: std.mem.Alignment,
    };

    /// Presentation Timestamp (PTS) indicates when the packet should be presented to the user.
    pts: i64 = 0,
    /// Decoding Timestamp (DTS) indicates when the packet should be decoded.
    dts: i64 = 0,
    /// Duration of the packet in time units (e.g., milliseconds). This is optional and may not be set for all packets.
    duration: ?u64 = null,
    /// The stream identifier for this packet.
    stream_id: u32 = 0,
    /// Read-only view of the payload bytes, regardless of ownership.
    ///
    /// If `buffer_ref` is set, this slice points to the data owned by `buffer_ref`. Otherwise, it points to external data that this packet does not own.
    data: []const u8,
    /// Optional flags for the packet.
    flags: Flags = .{},
    /// Private. Non-null iff this packet owns its data via refcounted allocation.
    buffer_ref: ?*BufferRef = null,

    /// Struct describing packet flags.
    pub const Flags = packed struct(u16) {
        /// Indicates that this packet contains a keyframe (a self-contained frame that can be decoded without reference to other frames).
        keyframe: bool = false,
        /// Indicates that the packet's data is corrupted or invalid. The decoder should attempt to decode it but may produce artifacts or errors.
        corrupted: bool = false,
        _pad: u14 = 0,
    };

    /// Allocates an uninitialised owned buffer of `size` bytes.
    /// Use `mutableData()` to fill the buffer before sharing the packet.
    pub fn alloc(allocator: Allocator, size: usize) Allocator.Error!Packet {
        return try alignedAlloc(allocator, size, .of(BufferRef));
    }

    /// Allocates an uninitialised owned buffer of `size` bytes with the specified `alignment`.
    pub fn alignedAlloc(allocator: Allocator, size: usize, comptime alignment: std.mem.Alignment) Allocator.Error!Packet {
        const capacity = sizeOfControlBuf(alignment) + size;
        const buffer = try allocator.alignedAlloc(u8, alignment, capacity);

        const control_ref: *BufferRef = @ptrCast(@alignCast(buffer.ptr));
        control_ref.* = .{
            .ref_count = .init(1),
            .capacity = size,
            .alignment = alignment,
        };

        return .{
            .buffer_ref = control_ref,
            .data = buffer[sizeOfControlBuf(alignment)..],
        };
    }

    /// Allocates an owned buffer and copies `src` into it (analogous to `std.mem.Allocator.dupe`).
    pub fn dupe(allocator: Allocator, src: []const u8) Allocator.Error!Packet {
        var packet = try alloc(allocator, src.len);
        @memcpy(packet.mutableData().?, src);
        return packet;
    }

    /// Decrements the refcount and frees the underlying buffer when it reaches zero.
    pub fn deinit(self: *Packet, allocator: Allocator) void {
        if (self.buffer_ref) |buffer_ref| {
            if (buffer_ref.ref_count.fetchSub(1, .acq_rel) == 1) {
                const alignment = buffer_ref.alignment;
                const bytes: [*]u8 = @ptrCast(buffer_ref);
                const slice = bytes[0 .. buffer_ref.capacity + sizeOfControlBuf(alignment)];
                allocator.rawFree(slice, alignment, @returnAddress());

                self.buffer_ref = null;
                self.data = &.{};
            }
        }
    }

    /// Increments the refcount, signalling that this packet is now an additional live owner of the buffer.
    /// Call this after copying the packet struct to declare the copy as a co-owner.
    /// For non-owning packets (created with `fromSlice`) this is a no-op.
    pub fn retain(self: *const Packet) void {
        if (self.buffer_ref) |buffer_ref| {
            _ = buffer_ref.ref_count.fetchAdd(1, .monotonic);
        }
    }

    /// Borrows `src` without copying or allocating; the caller is responsible for keeping `src` alive.
    pub fn fromSlice(src: []const u8) Packet {
        return .{ .data = src };
    }

    /// Returns a mutable slice into the owned buffer, or null for non-owning packets.
    /// Only write before sharing with `retain`: writes are visible to all co-owners once the buffer is shared.
    pub fn mutableData(self: *Packet) ?[]u8 {
        return if (self.buffer_ref != null) @constCast(self.data) else null;
    }

    /// Returns true if this packet holds a reference-counted allocation.
    pub fn ownsData(self: *const Packet) bool {
        return self.buffer_ref != null;
    }

    pub fn scaleTimestamps(self: *Packet, src_time_base: Rational, dst_time_base: Rational) void {
        self.pts = scaleTimestamp(i64, self.pts, src_time_base, dst_time_base);
        self.dts = scaleTimestamp(i64, self.dts, src_time_base, dst_time_base);
        if (self.duration) |dur| {
            self.duration = scaleTimestamp(u64, dur, src_time_base, dst_time_base);
        }
    }

    fn scaleTimestamp(T: type, ts: T, src_time_base: Rational, dst_time_base: Rational) T {
        const scaled = @divTrunc(@as(i128, ts) * src_time_base.num * dst_time_base.den, @as(i128, src_time_base.den) * dst_time_base.num);
        return @intCast(scaled);
    }

    pub fn format(
        self: @This(),
        writer: *std.Io.Writer,
    ) std.Io.Writer.Error!void {
        try writer.print(
            "PTS: {}, DTS: {}, Duration: {?}, Data Length: {}",
            .{
                self.pts,
                self.dts,
                self.duration,
                self.data.len,
            },
        );
    }

    fn sizeOfControlBuf(alignment: std.mem.Alignment) usize {
        return std.mem.alignForward(usize, @sizeOf(BufferRef), alignment.toByteUnits());
    }
};

pub const MediaType = enum {
    video,
    audio,
    subtitle,
    data,
    unknown,
};

pub const StreamConfig = union(MediaType) {
    video: VideoConfig,
    audio: AudioConfig,
    subtitle: void,
    data: void,
    unknown: void,
};

pub const VideoConfig = struct {
    width: u32,
    height: u32,
};

pub const AudioConfig = struct {
    sample_rate: u32,
    channels: u16,
};

/// Represents a media stream.
pub const Stream = struct {
    /// Unique stream identifier.
    id: u32,
    /// This is the fundamental unit of time (in seconds) in terms of which frame timestamps are represented.
    time_base: Rational,
    /// The stream's codec.
    codec: Codec,
    /// Stream specific configuration.
    config: StreamConfig,
    /// Total duration of the stream in `time_base` units, or 0 if unknown/unspecified.
    duration: u64 = 0,
    /// Total number of frames in the stream, or 0 if unknown/unspecified.
    nb_frames: u64 = 0,
    /// Codec initialization data (e.g., SPS/PPS for H.264) or other stream-specific metadata.
    extra_data: []u8 = &.{},
    /// Private data used internally.
    priv_data: []u8 = &.{},

    pub inline fn mediaType(self: *const Stream) MediaType {
        return @as(MediaType, self.config);
    }

    pub fn deinit(self: *Stream, allocator: Allocator) void {
        allocator.free(self.extra_data);
        allocator.free(self.priv_data);
    }
};

const testing = std.testing;

test "PixelFormat.descriptor: plane count and sample size" {
    try testing.expectEqual(0, PixelFormat.unknown.descriptor().planeCount());
    try testing.expectEqual(1, PixelFormat.gray8.descriptor().planeCount());
    try testing.expectEqual(3, PixelFormat.yuv420p.descriptor().planeCount());
    try testing.expectEqual(2, PixelFormat.nv12.descriptor().planeCount());
    try testing.expectEqual(1, PixelFormat.rgba.descriptor().planeCount());

    try testing.expectEqual(1, PixelFormat.yuv420p.descriptor().bytesPerSample());
    try testing.expectEqual(2, PixelFormat.yuv420p10be.descriptor().bytesPerSample());

    try testing.expect(PixelFormat.p010le.descriptor().msb_aligned);
    try testing.expect(PixelFormat.yuv420p10msble.descriptor().msb_aligned);
    try testing.expect(!PixelFormat.yuv420p10le.descriptor().msb_aligned);
    try testing.expect(!PixelFormat.p016le.descriptor().msb_aligned);
}

test "PixelFormat: native aliases follow host endianness" {
    const native_big = builtin.cpu.arch.endian() == .big;
    inline for (.{ PixelFormat.gray10, PixelFormat.yuv420p10, PixelFormat.yuv422p10, PixelFormat.yuv444p10, PixelFormat.gray12, PixelFormat.yuv420p12, PixelFormat.yuv422p12, PixelFormat.yuv444p12, PixelFormat.p010, PixelFormat.p012, PixelFormat.p016, PixelFormat.p210, PixelFormat.p216, PixelFormat.p410, PixelFormat.p416, PixelFormat.gray16, PixelFormat.yuv420p16, PixelFormat.yuv422p16, PixelFormat.yuv444p16, PixelFormat.p212, PixelFormat.p412, PixelFormat.gray10msb, PixelFormat.yuv420p10msb, PixelFormat.yuv422p10msb, PixelFormat.yuv444p10msb, PixelFormat.gray12msb, PixelFormat.yuv420p12msb, PixelFormat.yuv422p12msb, PixelFormat.yuv444p12msb, PixelFormat.y210, PixelFormat.y212, PixelFormat.y216 }) |pixel_format| {
        try testing.expectEqual(native_big, pixel_format.descriptor().big_endian);
    }
}

test "Packet.fromSlice: non-owning packet" {
    const data = "hello world";
    const packet = Packet.fromSlice(data);
    try testing.expectEqual(@as(i64, 0), packet.pts);
    try testing.expectEqual(@as(i64, 0), packet.dts);
    try testing.expectEqual(@as(?u64, null), packet.duration);
    try testing.expect(!packet.ownsData());
    try testing.expectEqualSlices(u8, data, packet.data);
}

test "Packet.alloc: allocates owned buffer with correct initial state" {
    var packet = try Packet.alloc(testing.allocator, 128);
    defer packet.deinit(testing.allocator);

    try testing.expectEqual(0, packet.pts);
    try testing.expectEqual(0, packet.dts);
    try testing.expect(packet.ownsData());
    try testing.expectEqual(128, packet.data.len);
    try testing.expectEqual(packet.mutableData().?.ptr, packet.data.ptr);
    try testing.expectEqual(1, packet.buffer_ref.?.ref_count.load(.seq_cst));
}

test "Packet.alignedAlloc: allocates buffer aligned to the requested alignment" {
    var packet = try Packet.alignedAlloc(testing.allocator, 100, .fromByteUnits(64));
    defer packet.deinit(testing.allocator);

    try testing.expect(packet.ownsData());
    try testing.expectEqual(100, packet.data.len);
    try testing.expect(std.mem.isAligned(@intFromPtr(packet.data.ptr), 64));
    try testing.expectEqual(1, packet.buffer_ref.?.ref_count.load(.seq_cst));
}

test "Packet.alignedAlloc: writes through mutableData are visible" {
    var packet = try Packet.alignedAlloc(testing.allocator, 5, .fromByteUnits(32));
    defer packet.deinit(testing.allocator);
    @memcpy(packet.mutableData().?, "hello");
    try testing.expectEqualSlices(u8, "hello", packet.data);
}

test "Packet.deinit: no-op for non-owning packet" {
    const data = "static data";
    var packet = Packet.fromSlice(data);
    packet.deinit(testing.allocator);
}

test "Packet.retain: increments ref count and shares data pointer" {
    var p1 = try Packet.alloc(testing.allocator, 64);
    p1.pts = 1000;
    p1.dts = 900;
    p1.duration = 33;

    var p2 = p1;
    p2.retain();

    try testing.expectEqual(@as(u32, 2), p1.buffer_ref.?.ref_count.load(.seq_cst));
    try testing.expectEqual(p1.buffer_ref, p2.buffer_ref);
    try testing.expectEqual(p1.data.ptr, p2.data.ptr);
    try testing.expectEqual(p1.pts, p2.pts);
    try testing.expectEqual(p1.dts, p2.dts);
    try testing.expectEqual(p1.duration, p2.duration);

    p2.deinit(testing.allocator);
    try testing.expectEqual(@as(u32, 1), p1.buffer_ref.?.ref_count.load(.seq_cst));

    p1.deinit(testing.allocator);
}

test "Packet.retain: non-owning packet retain is a no-op" {
    const data = "static";
    const p1 = Packet.fromSlice(data);
    var p2 = p1;
    p2.retain();
    defer p2.deinit(testing.allocator);
    try testing.expect(!p2.ownsData());
    try testing.expectEqualSlices(u8, data, p2.data);
}

test "Packet.mutableData: returns null for non-owning packet" {
    var packet = Packet.fromSlice("hello");
    try testing.expect(packet.mutableData() == null);
}

test "Packet.mutableData: writes are visible through data slice" {
    var packet = try Packet.alloc(testing.allocator, 5);
    defer packet.deinit(testing.allocator);
    @memcpy(packet.mutableData().?, "hello");
    try testing.expectEqualSlices(u8, "hello", packet.data);
}

test "Packet.scaleTimestamps: rescales a 90kHz PTS clock to milliseconds" {
    var packet = Packet.fromSlice("data");
    packet.pts = 90000;
    packet.dts = 88200;
    packet.duration = 3600;

    packet.scaleTimestamps(.ofDen(90000), .ofDen(1000));

    try testing.expectEqual(1000, packet.pts);
    try testing.expectEqual(980, packet.dts);
    try testing.expectEqual(40, packet.duration.?);
}

test "Packet.scaleTimestamps: zero pts/dts and null duration are left untouched" {
    var packet = Packet.fromSlice("data");
    packet.pts = 0;
    packet.dts = 0;
    packet.duration = null;

    packet.scaleTimestamps(.ofDen(48000), .ofDen(1000));

    try testing.expectEqual(0, packet.pts);
    try testing.expectEqual(0, packet.dts);
    try testing.expectEqual(null, packet.duration);
}

test "Packet.scaleTimestamps: round-trip between a 90kHz clock and milliseconds preserves values" {
    var packet = Packet.fromSlice("data");
    packet.pts = 90000;
    packet.dts = 88200;
    packet.duration = 3600;

    const pts_clock: Rational = .ofDen(90000);
    const ms_clock: Rational = .of(1, 1000);

    packet.scaleTimestamps(pts_clock, ms_clock);
    packet.scaleTimestamps(ms_clock, pts_clock);

    try testing.expectEqual(90000, packet.pts);
    try testing.expectEqual(88200, packet.dts);
    try testing.expectEqual(3600, packet.duration.?);
}

test {
    std.testing.refAllDecls(@This());
    _ = @import("codecs.zig");
    _ = @import("broadcast_channel.zig");
    _ = @import("v4l2.zig");
    _ = @import("video_frame.zig");
}
