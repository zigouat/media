const std = @import("std");
const media = @import("media.zig");
const build_options = @import("build_options");

pub const VulkanData = if (build_options.vulkan) @import("vulkan/frame_data.zig") else void;

const Frame = @This();
const math = std.math;

pub const max_planes = 8;

width: u32,
height: u32,
pixel_format: media.PixelFormat,
pts: i64,
strides: [max_planes]u32,
crop: Crop,
buffer: *Buffer,

/// The number of pixels to discard from the top/left/bottom/right of the frame, in pixels.
pub const Crop = struct {
    top: u32,
    left: u32,
    bottom: u32,
    right: u32,

    pub const unset = Crop{ .top = 0, .left = 0, .bottom = 0, .right = 0 };
};

pub const InitConfig = struct {
    pixel_format: media.PixelFormat,
    width: u32,
    height: u32,
};

pub const BufferType = enum { none, host, v4l2, vulkan };

/// Reference-counted frame data, shared by every copy of a frame.
///
/// The producer of the frame owns the memory of the buffer itself: it may be heap allocated, or a slot in a
/// fixed array reused from frame to frame.
pub const Buffer = struct {
    ref_count: std.atomic.Value(u32),
    data: Data,

    ctx: ?*anyopaque,
    /// Called once the last reference is dropped, on the thread that dropped it.
    ///
    /// Takes back both `data` and the buffer itself, which the caller no longer accesses.
    release: *const fn (ctx: ?*anyopaque, buffer: *Buffer) void,

    pub const unset = Buffer{
        .ref_count = .init(0),
        .data = .none,
        .ctx = null,
        .release = undefined,
    };

    /// Drops one reference, and releases the buffer if it was the last one.
    pub fn unref(buffer: *Buffer) void {
        if (buffer.ref_count.fetchSub(1, .acq_rel) == 1) buffer.release(buffer.ctx, buffer);
    }

    /// Adds one reference. The caller must already hold one.
    pub fn retain(buffer: *Buffer) void {
        _ = buffer.ref_count.fetchAdd(1, .monotonic);
    }
};

pub const Data = union(BufferType) {
    none,
    host: HostData,
    v4l2: V4L2Data,
    vulkan: VulkanData,
};

pub const HostData = struct {
    planes: [max_planes][]u8,
    alignment: std.mem.Alignment = .@"1",

    pub fn init(
        allocator: std.mem.Allocator,
        sizes: [max_planes]usize,
        comptime alignment: std.mem.Alignment,
    ) !HostData {
        var total: usize = 0;
        for (sizes) |size| total = try math.add(usize, total, size);

        const data = try allocator.alignedAlloc(u8, alignment, total);
        var host_data: HostData = .{ .planes = undefined, .alignment = alignment };
        var offset: usize = 0;
        for (&host_data.planes, sizes) |*plane, size| {
            plane.* = data[offset..][0..size];
            offset += size;
        }
        return host_data;
    }

    pub fn deinit(host_data: *HostData, allocator: std.mem.Allocator) void {
        var total: usize = 0;
        for (host_data.planes) |plane| total += plane.len;
        if (total != 0) allocator.rawFree(host_data.planes[0].ptr[0..total], host_data.alignment, 0);
        host_data.* = undefined;
    }
};

pub const V4L2Data = struct {
    planes: [max_planes][]const u8,
    buffer_index: u32,
};

pub const unset = Frame{
    .width = 0,
    .height = 0,
    .pixel_format = .unknown,
    .pts = media.no_pts,
    .strides = @splat(0),
    .crop = .unset,
    .buffer = undefined,
};

/// Creates a frame with uninitialized host data, holding one reference.
///
/// Rows and planes are tightly packed, without padding.
/// The data and its buffer are both allocated with `allocator`, and freed with the last reference.
pub fn init(allocator: std.mem.Allocator, config: InitConfig) !Frame {
    return initAligned(allocator, config, .@"1");
}

pub fn initAligned(
    allocator: std.mem.Allocator,
    config: InitConfig,
    comptime alignment: std.mem.Alignment,
) !Frame {
    const heap = try allocator.create(HeapBuffer);
    errdefer allocator.destroy(heap);

    const layout = try calcFrameSize(config.pixel_format, config.width, config.height, alignment);
    const host: HostData = try .init(allocator, layout.sizes, alignment);

    heap.* = .{
        .buffer = .{
            .ref_count = .init(1),
            .data = .{ .host = host },
            .ctx = null,
            .release = HeapBuffer.release,
        },
        .allocator = allocator,
    };
    return .{
        .width = config.width,
        .height = config.height,
        .pixel_format = config.pixel_format,
        .pts = media.no_pts,
        .strides = layout.strides,
        .crop = .unset,
        .buffer = &heap.buffer,
    };
}

/// Drops the reference held by this frame, which must not be used afterwards.
pub fn unref(frame: *Frame) void {
    frame.buffer.unref();
    frame.* = undefined;
}

/// Add a reference to the frame and return a copy.
pub fn retain(frame: *const Frame) Frame {
    frame.buffer.retain();
    return frame.*;
}

/// Returns the planes of the stored picture, empty for unused planes.
///
/// The planes are not cropped: `crop` is left for the caller to apply.
/// Returns null if the buffer is neither `host` nor `v4l2`.
pub fn planes(frame: *const Frame) ?[max_planes][]const u8 {
    return switch (frame.buffer.data) {
        .host => |*host| host.planes,
        .v4l2 => |*v4l2| v4l2.planes,
        else => null,
    };
}

/// Returns the stride and the size in bytes of each plane of a `width` x `height` frame of `pix_fmt`.
///
/// Strides are rounded up to `alignment`, so planes stored back to back all start at a multiple of `alignment`.
/// Both are 0 for unused planes, and for every plane of `unknown`.
pub fn calcFrameSize(
    pix_fmt: media.PixelFormat,
    width: u32,
    height: u32,
    alignment: std.mem.Alignment,
) error{Overflow}!struct { strides: [max_planes]u32, sizes: [max_planes]usize } {
    var strides: [max_planes]u32 = @splat(0);
    var sizes: [max_planes]usize = @splat(0);
    const desc = pix_fmt.descriptor();
    const align_mask = math.cast(u32, alignment.toByteUnits() - 1) orelse return error.Overflow;
    for (0..desc.planeCount()) |plane| {
        const geometry = try planeGeometry(desc, @intCast(plane), width, height);
        const stride = try math.add(u32, geometry.row_bytes, align_mask) & ~align_mask;
        strides[plane] = stride;
        sizes[plane] = try math.mul(usize, stride, geometry.rows);
    }
    return .{ .strides = strides, .sizes = sizes };
}

/// Returns the data of the frame's buffer, which must be of type `kind`.
pub fn dataAs(frame: *const Frame, comptime kind: BufferType) *@FieldType(Data, @tagName(kind)) {
    return &@field(frame.buffer.data, @tagName(kind));
}

const HeapBuffer = struct {
    buffer: Buffer,
    allocator: std.mem.Allocator,

    fn release(_: ?*anyopaque, buffer: *Buffer) void {
        const heap: *HeapBuffer = @fieldParentPtr("buffer", buffer);
        const allocator = heap.allocator;
        buffer.data.host.deinit(allocator);
        allocator.destroy(heap);
    }
};

const PlaneGeometry = struct { row_bytes: u32, rows: u32 };

fn planeGeometry(desc: media.PixelFormat.Descriptor, plane: u2, width: u32, height: u32) error{Overflow}!PlaneGeometry {
    const chroma_width: u32 = @divCeil(width, @as(u32, 1) << desc.log2_chroma_w);
    const chroma_height: u32 = @divCeil(height, @as(u32, 1) << desc.log2_chroma_h);
    const is_chroma_plane = plane == 1 or plane == 2;

    const samples_per_row: u32, const rows: u32 = switch (desc.layout) {
        .planar => if (is_chroma_plane) .{ chroma_width, chroma_height } else .{ width, height },
        .semi_planar => if (plane == 1) .{ try math.mul(u32, 2, chroma_width), chroma_height } else .{ width, height },
        .interleaved => .{
            try math.add(u32, chroma_width << desc.log2_chroma_w, try math.mul(u32, desc.component_count - 1, chroma_width)),
            height,
        },
    };

    return .{ .row_bytes = try math.mul(u32, samples_per_row, desc.bytesPerSample()), .rows = rows };
}

const testing = std.testing;

fn expectLayout(
    strides: []const u32,
    sizes: []const usize,
    pix_fmt: media.PixelFormat,
    width: u32,
    height: u32,
    alignment: std.mem.Alignment,
) !void {
    const layout = try calcFrameSize(pix_fmt, width, height, alignment);
    try testing.expectEqualSlices(u32, strides, layout.strides[0..strides.len]);
    try testing.expectEqualSlices(usize, sizes, layout.sizes[0..sizes.len]);
    try testing.expect(std.mem.allEqual(u32, layout.strides[strides.len..], 0));
    try testing.expect(std.mem.allEqual(usize, layout.sizes[sizes.len..], 0));
}

test "init: rows are tightly packed" {
    var frame = try Frame.init(testing.allocator, .{ .pixel_format = .nv12, .width = 5, .height = 3 });
    defer frame.unref();

    const frame_planes = frame.planes().?;
    try testing.expectEqualSlices(u32, &.{ 5, 6, 0, 0, 0, 0, 0, 0 }, &frame.strides);
    try testing.expectEqual(15, frame_planes[0].len);
    try testing.expectEqual(12, frame_planes[1].len);
}

test "initAligned: host data is laid out for the format and freed with the last reference" {
    var frame = try Frame.initAligned(testing.allocator, .{
        .pixel_format = .yuv420p,
        .width = 1921,
        .height = 1081,
    }, .@"32");

    frame.buffer.retain();
    var copy = frame;
    frame.unref();
    defer copy.unref();

    const frame_planes = copy.planes().?;
    try testing.expectEqual(2110112, frame_planes[0].len);
    try testing.expectEqual(536672, frame_planes[1].len);
    try testing.expectEqual(536672, frame_planes[2].len);
    try testing.expectEqual(0, frame_planes[3].len);
    try testing.expectEqual(frame_planes[0].ptr + 2110112, frame_planes[1].ptr);
    try testing.expectEqual(frame_planes[1].ptr + 536672, frame_planes[2].ptr);
    try testing.expectEqualSlices(u32, &.{ 1952, 992, 992, 0, 0, 0, 0, 0 }, &copy.strides);
}

test "initAligned: empty frame" {
    var frame = try Frame.initAligned(testing.allocator, .{
        .pixel_format = .unknown,
        .width = 0,
        .height = 0,
    }, .@"64");
    frame.unref();
}

test "initAligned: no leak on allocation failure" {
    const run = struct {
        fn call(allocator: std.mem.Allocator) !void {
            var frame = try Frame.initAligned(allocator, .{
                .pixel_format = .nv12,
                .width = 64,
                .height = 64,
            }, .@"64");
            frame.unref();
        }
    }.call;
    try testing.checkAllAllocationFailures(testing.allocator, run, .{});
}

test "retain: reference a frame" {
    const y_data = [_]u8{ 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15 };

    var frame = try Frame.init(testing.allocator, .{
        .pixel_format = .nv12,
        .width = 5,
        .height = 3,
    });
    defer frame.unref();
    @memcpy(frame.dataAs(.host).planes[0], &y_data);

    var copy = frame.retain();
    defer copy.unref();
    try testing.expectEqualSlices(u8, &y_data, copy.dataAs(.host).planes[0]);

    var copy2 = copy.retain();
    try testing.expectEqualSlices(u8, &y_data, copy2.dataAs(.host).planes[0]);
    copy2.unref();
}

test "calcFrameSize: planar, semi-planar and interleaved formats" {
    try expectLayout(&.{}, &.{}, .unknown, 1920, 1080, .@"1");
    try expectLayout(&.{ 1920, 960, 960 }, &.{ 2073600, 518400, 518400 }, .yuv420p, 1920, 1080, .@"1");
    try expectLayout(&.{ 3840, 1920, 1920 }, &.{ 4147200, 2073600, 2073600 }, .yuv422p10le, 1920, 1080, .@"1");
    try expectLayout(&.{ 4, 8 }, &.{ 16, 32 }, .nv24, 4, 4, .@"1");
    try expectLayout(&.{7680}, &.{8294400}, .rgba, 1920, 1080, .@"1");
    try expectLayout(&.{7680}, &.{8294400}, .y210le, 1920, 1080, .@"1");
}

test "calcFrameSize: odd sizes round chroma up" {
    try expectLayout(&.{ 1921, 1922 }, &.{ 2076601, 1039802 }, .nv12, 1921, 1081, .@"1");
    try expectLayout(&.{3844}, &.{7688}, .yuyv422, 1921, 2, .@"1");
}

test "calcFrameSize: each plane's stride is aligned" {
    try expectLayout(&.{ 1952, 992, 992 }, &.{ 2110112, 536672, 536672 }, .yuv420p, 1921, 1081, .@"32");
    try expectLayout(&.{ 3840, 3840 }, &.{ 4147200, 2073600 }, .p010le, 1920, 1080, .@"64");
    try expectLayout(&.{4}, &.{12}, .gray8, 3, 3, .@"4");
    try expectLayout(&.{16}, &.{16}, .rgb24, 1, 1, .@"16");
}

test "calcFrameSize: strides that do not fit in a u32" {
    const max = math.maxInt(u32);
    try testing.expectError(error.Overflow, calcFrameSize(.gray16le, 1 << 31, 1, .@"1"));
    try testing.expectError(error.Overflow, calcFrameSize(.y210le, 1 << 30, 1, .@"1"));
    try testing.expectError(error.Overflow, calcFrameSize(.rgba, 1 << 30, 1, .@"1"));
    try testing.expectError(error.Overflow, calcFrameSize(.yuyv422, max, 1, .@"1"));
    try testing.expectError(error.Overflow, calcFrameSize(.nv12, max, 1, .@"1"));
    try testing.expectError(error.Overflow, calcFrameSize(.gray8, max, 1, .@"64"));
    try expectLayout(&.{max}, &.{max}, .gray8, max, 1, .@"1");
}

test "HostData.init: total size that does not fit in a usize" {
    const sizes: [max_planes]usize = .{ math.maxInt(usize), 1, 0, 0, 0, 0, 0, 0 };
    try testing.expectError(error.Overflow, HostData.init(testing.allocator, sizes, .@"1"));
}
