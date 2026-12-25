const std = @import("std");
const linux = std.os.linux;
const IOCTL = linux.IOCTL;
const assert = std.debug.assert;

const pixfmt = @import("pixfmt.zig");
const common = @import("common.zig");
const controls = @import("controls.zig");
const codec = @import("codec.zig");

const PixelFormat = pixfmt.PixelFormat;
const Cid = controls.Cid;
const CtrlClass = controls.CtrlClass;
const Edid = common.Edid;
const SelTarget = common.SelTarget;
const SelFlags = common.SelFlags;

pub const max_frame = 32;
pub const max_planes = 8;

pub const Rect = extern struct {
    left: i32,
    top: i32,
    width: u32,
    height: u32,

    pub const init: Rect = std.mem.zeroes(Rect);
};

pub const Fract = extern struct {
    numerator: u32,
    denominator: u32,

    pub const init: Fract = std.mem.zeroes(Fract);
};

pub const Area = extern struct {
    width: u32,
    height: u32,

    pub const init: Area = std.mem.zeroes(Area);
};

pub const Capability = extern struct {
    driver: [15:0]u8,
    card: [31:0]u8,
    bus_info: [31:0]u8,
    version: u32,
    capabilities: CapabilityFlags,
    device_caps: CapabilityFlags,
    reserved: [3]u32,

    pub const init: Capability = std.mem.zeroes(Capability);
};

pub const CapabilityFlags = packed struct(u32) {
    video_capture: bool = false,
    video_output: bool = false,
    video_overlay: bool = false,
    _3: u1 = 0,
    vbi_capture: bool = false,
    vbi_output: bool = false,
    sliced_vbi_capture: bool = false,
    sliced_vbi_output: bool = false,
    rds_capture: bool = false,
    video_output_overlay: bool = false,
    hw_freq_seek: bool = false,
    rds_output: bool = false,
    video_capture_mplane: bool = false,
    video_output_mplane: bool = false,
    video_m2m_mplane: bool = false,
    video_m2m: bool = false,
    tuner: bool = false,
    audio: bool = false,
    radio: bool = false,
    modulator: bool = false,
    sdr_capture: bool = false,
    ext_pix_format: bool = false,
    sdr_output: bool = false,
    meta_capture: bool = false,
    readwrite: bool = false,
    edid: bool = false,
    streaming: bool = false,
    meta_output: bool = false,
    touch: bool = false,
    io_mc: bool = false,
    _30: u1 = 0,
    device_caps: bool = false,
};

pub const PixFormat = extern struct {
    width: u32,
    height: u32,
    pixelformat: PixelFormat,
    field: Field,
    bytesperline: u32,
    sizeimage: u32,
    colorspace: Colorspace,
    priv: u32,
    flags: PixFmtFlags,
    u: extern union {
        ycbcr_enc: YcbcrEncoding,
        hsv_enc: HsvEncoding,
    },
    quantization: Quantization,
    xfer_func: XferFunc,

    pub const init: PixFormat = std.mem.zeroes(PixFormat);
};

pub const pix_fmt_priv_magic: u32 = 0xfeedcafe;

pub const PixFmtFlags = packed struct(u32) {
    premul_alpha: bool = false,
    set_csc: bool = false,
    _2: u30 = 0,
};

pub const PixFmtMplaneFlags = packed struct(u8) {
    premul_alpha: bool = false,
    set_csc: bool = false,
    _2: u6 = 0,
};

pub const FmtDesc = extern struct {
    index: u32,
    type: BufType,
    flags: FmtFlags,
    description: [31:0]u8,
    pixelformat: PixelFormat,
    mbus_code: u32,
    reserved: [3]u32,

    pub const init: FmtDesc = std.mem.zeroes(FmtDesc);
};

pub const FmtFlags = packed struct(u32) {
    compressed: bool = false,
    emulated: bool = false,
    continuous_bytestream: bool = false,
    dyn_resolution: bool = false,
    enc_cap_frame_interval: bool = false,
    csc_colorspace: bool = false,
    csc_xfer_func: bool = false,
    csc_ycbcr_enc: bool = false,
    csc_quantization: bool = false,
    meta_line_based: bool = false,
    _10: u22 = 0,
};

pub const fmtdesc_flag_enum_all: u32 = 0x80000000;

pub const FrmsizeDiscrete = extern struct {
    width: u32,
    height: u32,

    pub const init: FrmsizeDiscrete = std.mem.zeroes(FrmsizeDiscrete);
};

pub const FrmsizeStepwise = extern struct {
    min_width: u32,
    max_width: u32,
    step_width: u32,
    min_height: u32,
    max_height: u32,
    step_height: u32,

    pub const init: FrmsizeStepwise = std.mem.zeroes(FrmsizeStepwise);
};

pub const FrmsizeEnum = extern struct {
    index: u32,
    pixel_format: PixelFormat,
    type: FrmsizeType,
    u: extern union {
        discrete: FrmsizeDiscrete,
        stepwise: FrmsizeStepwise,
    },
    reserved: [2]u32,

    pub const init: FrmsizeEnum = std.mem.zeroes(FrmsizeEnum);
};

pub const FrmivalStepwise = extern struct {
    min: Fract,
    max: Fract,
    step: Fract,

    pub const init: FrmivalStepwise = std.mem.zeroes(FrmivalStepwise);
};

pub const FrmivalEnum = extern struct {
    index: u32,
    pixel_format: PixelFormat,
    width: u32,
    height: u32,
    type: FrmivalType,
    u: extern union {
        discrete: Fract,
        stepwise: FrmivalStepwise,
    },
    reserved: [2]u32,

    pub const init: FrmivalEnum = std.mem.zeroes(FrmivalEnum);
};

pub const Timecode = extern struct {
    type: TimecodeType,
    flags: TimecodeFlags,
    frames: u8,
    seconds: u8,
    minutes: u8,
    hours: u8,
    userbits: [4]u8,

    pub const init: Timecode = std.mem.zeroes(Timecode);
};

pub const TimecodeType = enum(u32) {
    @"24fps" = 1,
    @"25fps" = 2,
    @"30fps" = 3,
    @"50fps" = 4,
    @"60fps" = 5,
    _,
};

pub const TimecodeUserbits = enum(u2) {
    userdefined = 0,
    @"8bitchars" = 2,
    _,
};

pub const TimecodeFlags = packed struct(u32) {
    dropframe: bool = false,
    colorframe: bool = false,
    userbits: TimecodeUserbits = .userdefined,
    _4: u28 = 0,
};

pub const JpegCompression = extern struct {
    quality: i32,
    APPn: i32,
    APP_len: i32,
    APP_data: [60]u8,
    COM_len: i32,
    COM_data: [60]u8,
    jpeg_markers: JpegMarkers,

    pub const init: JpegCompression = std.mem.zeroes(JpegCompression);
};

pub const JpegMarkers = packed struct(u32) {
    _0: u3 = 0,
    dht: bool = false,
    dqt: bool = false,
    dri: bool = false,
    com: bool = false,
    app: bool = false,
    _8: u24 = 0,
};

pub const RequestBuffers = extern struct {
    count: u32,
    type: BufType,
    memory: Memory,
    capabilities: BufCapFlags,
    flags: MemoryFlags,
    reserved: [3]u8,

    pub const init: RequestBuffers = std.mem.zeroes(RequestBuffers);
};

pub const MemoryFlags = packed struct(u8) {
    non_coherent: bool = false,
    _1: u7 = 0,
};

pub const BufCapFlags = packed struct(u32) {
    supports_mmap: bool = false,
    supports_userptr: bool = false,
    supports_dmabuf: bool = false,
    supports_requests: bool = false,
    supports_orphaned_bufs: bool = false,
    supports_m2m_hold_capture_buf: bool = false,
    supports_mmap_cache_hints: bool = false,
    supports_max_num_buffers: bool = false,
    supports_remove_bufs: bool = false,
    _9: u23 = 0,
};

pub const Plane = extern struct {
    bytesused: u32,
    length: u32,
    m: extern union {
        mem_offset: u32,
        userptr: usize,
        fd: i32,
    },
    data_offset: u32,
    reserved: [11]u32,

    pub const init: Plane = std.mem.zeroes(Plane);
};

pub const Buffer = extern struct {
    index: u32,
    type: BufType,
    bytesused: u32,
    flags: BufFlags,
    field: Field,
    timestamp: linux.timeval,
    timecode: Timecode,
    sequence: u32,
    memory: Memory,
    m: extern union {
        offset: u32,
        userptr: usize,
        planes: [*]Plane,
        fd: i32,
    },
    length: u32,
    reserved2: u32,
    u: extern union {
        request_fd: i32,
        reserved: u32,
    },

    pub const init: Buffer = std.mem.zeroes(Buffer);

    /// Planes of a multi-planar buffer: `m.planes` bounded by `length`, the plane count for `*_mplane` buffer types.
    pub fn planes(buffer: *const Buffer) []Plane {
        return buffer.m.planes[0..buffer.length];
    }
};

pub fn timevalToNs(tv: *const linux.timeval) u64 {
    const sec: u64 = @intCast(tv.sec);
    const usec: u64 = @intCast(tv.usec);
    return sec * std.time.ns_per_s + usec * std.time.ns_per_us;
}

pub const TimestampType = enum(u3) {
    unknown = 0,
    monotonic = 1,
    copy = 2,
    _,
};

pub const TimestampSource = enum(u3) {
    eof = 0,
    soe = 1,
    _,
};

pub const BufFlags = packed struct(u32) {
    mapped: bool = false,
    queued: bool = false,
    done: bool = false,
    keyframe: bool = false,
    pframe: bool = false,
    bframe: bool = false,
    @"error": bool = false,
    in_request: bool = false,
    timecode: bool = false,
    m2m_hold_capture_buf: bool = false,
    prepared: bool = false,
    no_cache_invalidate: bool = false,
    no_cache_clean: bool = false,
    timestamp: TimestampType = .unknown,
    tstamp_src: TimestampSource = .eof,
    _19: u1 = 0,
    last: bool = false,
    _21: u2 = 0,
    request_fd: bool = false,
    _24: u8 = 0,
};

pub const ExportBuffer = extern struct {
    type: BufType,
    index: u32,
    plane: u32,
    flags: linux.O,
    fd: i32,
    reserved: [11]u32,

    pub const init: ExportBuffer = std.mem.zeroes(ExportBuffer);
};

pub const Framebuffer = extern struct {
    capability: FbufCaps,
    flags: FbufFlags,
    base: ?*anyopaque,
    fmt: extern struct {
        width: u32,
        height: u32,
        pixelformat: PixelFormat,
        field: Field,
        bytesperline: u32,
        sizeimage: u32,
        colorspace: Colorspace,
        priv: u32,
    },

    pub const init: Framebuffer = std.mem.zeroes(Framebuffer);
};

pub const FbufCaps = packed struct(u32) {
    externoverlay: bool = false,
    chromakey: bool = false,
    list_clipping: bool = false,
    bitmap_clipping: bool = false,
    local_alpha: bool = false,
    global_alpha: bool = false,
    local_inv_alpha: bool = false,
    src_chromakey: bool = false,
    _8: u24 = 0,
};

pub const FbufFlags = packed struct(u32) {
    primary: bool = false,
    overlay: bool = false,
    chromakey: bool = false,
    local_alpha: bool = false,
    global_alpha: bool = false,
    local_inv_alpha: bool = false,
    src_chromakey: bool = false,
    _7: u25 = 0,
};

pub const Clip = extern struct {
    c: Rect,
    next: ?*Clip,

    pub const init: Clip = std.mem.zeroes(Clip);
};

pub const Window = extern struct {
    w: Rect,
    field: Field,
    chromakey: u32,
    clips: ?[*]Clip,
    clipcount: u32,
    bitmap: ?*anyopaque,
    global_alpha: u8,

    pub const init: Window = std.mem.zeroes(Window);
};

pub const CaptureParm = extern struct {
    capability: ParmCaps,
    capturemode: ParmMode,
    timeperframe: Fract,
    extendedmode: u32,
    readbuffers: u32,
    reserved: [4]u32,

    pub const init: CaptureParm = std.mem.zeroes(CaptureParm);
};

pub const OutputParm = extern struct {
    capability: ParmCaps,
    outputmode: ParmMode,
    timeperframe: Fract,
    extendedmode: u32,
    writebuffers: u32,
    reserved: [4]u32,

    pub const init: OutputParm = std.mem.zeroes(OutputParm);
};

pub const ParmMode = packed struct(u32) {
    highquality: bool = false,
    _1: u31 = 0,
};

pub const ParmCaps = packed struct(u32) {
    _0: u12 = 0,
    timeperframe: bool = false,
    _13: u19 = 0,
};

pub const CropCap = extern struct {
    type: BufType,
    bounds: Rect,
    defrect: Rect,
    pixelaspect: Fract,

    pub const init: CropCap = std.mem.zeroes(CropCap);
};

pub const Crop = extern struct {
    type: BufType,
    c: Rect,

    pub const init: Crop = std.mem.zeroes(Crop);
};

pub const Selection = extern struct {
    type: BufType,
    target: SelTarget,
    flags: SelFlags,
    r: Rect,
    reserved: [9]u32,

    pub const init: Selection = std.mem.zeroes(Selection);
};

pub const StdId = packed struct(u64) {
    pal_b: bool = false,
    pal_b1: bool = false,
    pal_g: bool = false,
    pal_h: bool = false,
    pal_i: bool = false,
    pal_d: bool = false,
    pal_d1: bool = false,
    pal_k: bool = false,
    pal_m: bool = false,
    pal_n: bool = false,
    pal_nc: bool = false,
    pal_60: bool = false,
    ntsc_m: bool = false,
    ntsc_m_jp: bool = false,
    ntsc_443: bool = false,
    ntsc_m_kr: bool = false,
    secam_b: bool = false,
    secam_d: bool = false,
    secam_g: bool = false,
    secam_h: bool = false,
    secam_k: bool = false,
    secam_k1: bool = false,
    secam_l: bool = false,
    secam_lc: bool = false,
    atsc_8_vsb: bool = false,
    atsc_16_vsb: bool = false,
    _26: u38 = 0,

    pub const ntsc: StdId = @fromBackingInt(0x0000b000);
    pub const secam_dk: StdId = @fromBackingInt(0x00320000);
    pub const secam: StdId = @fromBackingInt(0x00ff0000);
    pub const pal_bg: StdId = @fromBackingInt(0x00000007);
    pub const pal_dk: StdId = @fromBackingInt(0x000000e0);
    pub const pal: StdId = @fromBackingInt(0x000000ff);
    pub const b: StdId = @fromBackingInt(0x00010003);
    pub const g: StdId = @fromBackingInt(0x00040004);
    pub const h: StdId = @fromBackingInt(0x00080008);
    pub const l: StdId = @fromBackingInt(0x00c00000);
    pub const gh: StdId = @fromBackingInt(0x000c000c);
    pub const dk: StdId = @fromBackingInt(0x003200e0);
    pub const bg: StdId = @fromBackingInt(0x00050007);
    pub const mn: StdId = @fromBackingInt(0x0000b700);
    pub const mts: StdId = @fromBackingInt(0x00001700);
    pub const @"525_60": StdId = @fromBackingInt(0x0000f900);
    pub const @"625_50": StdId = @fromBackingInt(0x00ff06ff);
    pub const atsc: StdId = @fromBackingInt(0x03000000);
    pub const unknown: StdId = @fromBackingInt(0);
    pub const all: StdId = @fromBackingInt(0x00ffffff);
};

pub const Standard = extern struct {
    index: u32,
    id: StdId,
    name: [23:0]u8,
    frameperiod: Fract,
    framelines: u32,
    reserved: [4]u32,

    pub const init: Standard = std.mem.zeroes(Standard);
};

pub const BtTimings = extern struct {
    width: u32 align(1),
    height: u32 align(1),
    interlaced: DvScan align(1),
    polarities: DvPolarities align(1),
    pixelclock: u64 align(1),
    hfrontporch: u32 align(1),
    hsync: u32 align(1),
    hbackporch: u32 align(1),
    vfrontporch: u32 align(1),
    vsync: u32 align(1),
    vbackporch: u32 align(1),
    il_vfrontporch: u32 align(1),
    il_vsync: u32 align(1),
    il_vbackporch: u32 align(1),
    standards: DvBtStd align(1),
    flags: DvFlags align(1),
    picture_aspect: Fract align(1),
    cea861_vic: u8,
    hdmi_vic: u8,
    reserved: [46]u8,

    pub const init: BtTimings = std.mem.zeroes(BtTimings);

    pub fn blankingWidth(bt: *const BtTimings) u32 {
        return bt.hfrontporch + bt.hsync + bt.hbackporch;
    }

    pub fn frameWidth(bt: *const BtTimings) u32 {
        return bt.width + bt.blankingWidth();
    }

    pub fn blankingHeight(bt: *const BtTimings) u32 {
        const progressive = bt.vfrontporch + bt.vsync + bt.vbackporch;
        return switch (bt.interlaced) {
            .interlaced => progressive + bt.il_vfrontporch + bt.il_vsync + bt.il_vbackporch,
            else => progressive,
        };
    }

    pub fn frameHeight(bt: *const BtTimings) u32 {
        return bt.height + bt.blankingHeight();
    }
};

pub const DvScan = enum(u32) {
    progressive = 0,
    interlaced = 1,
    _,
};

pub const DvPolarities = packed struct(u32) {
    vsync_pos_pol: bool = false,
    hsync_pos_pol: bool = false,
    _2: u30 = 0,
};

pub const DvBtStd = packed struct(u32) {
    cea861: bool = false,
    dmt: bool = false,
    cvt: bool = false,
    gtf: bool = false,
    sdi: bool = false,
    _5: u27 = 0,
};

pub const DvFlags = packed struct(u32) {
    reduced_blanking: bool = false,
    can_reduce_fps: bool = false,
    reduced_fps: bool = false,
    half_line: bool = false,
    is_ce_video: bool = false,
    first_field_extra_line: bool = false,
    has_picture_aspect: bool = false,
    has_cea861_vic: bool = false,
    has_hdmi_vic: bool = false,
    can_detect_reduced_fps: bool = false,
    _10: u22 = 0,
};

pub const DvTimingsType = enum(u32) {
    bt_656_1120 = 0,
    _,
};

pub const DvTimings = extern struct {
    type: DvTimingsType align(1),
    u: extern union {
        bt: BtTimings,
        reserved: [32]u32,
    } align(1),

    pub const init: DvTimings = std.mem.zeroes(DvTimings);
};

pub const EnumDvTimings = extern struct {
    index: u32,
    pad: u32,
    reserved: [2]u32,
    timings: DvTimings,

    pub const init: EnumDvTimings = std.mem.zeroes(EnumDvTimings);
};

pub const BtTimingsCap = extern struct {
    min_width: u32 align(1),
    max_width: u32 align(1),
    min_height: u32 align(1),
    max_height: u32 align(1),
    min_pixelclock: u64 align(1),
    max_pixelclock: u64 align(1),
    standards: DvBtStd align(1),
    capabilities: DvBtCaps align(1),
    reserved: [16]u32 align(1),

    pub const init: BtTimingsCap = std.mem.zeroes(BtTimingsCap);
};

pub const DvBtCaps = packed struct(u32) {
    interlaced: bool = false,
    progressive: bool = false,
    reduced_blanking: bool = false,
    custom: bool = false,
    _4: u28 = 0,
};

pub const DvTimingsCap = extern struct {
    type: DvTimingsType,
    pad: u32,
    reserved: [2]u32,
    u: extern union {
        bt: BtTimingsCap,
        raw_data: [32]u32,
    },

    pub const init: DvTimingsCap = std.mem.zeroes(DvTimingsCap);
};

pub const Input = extern struct {
    index: u32,
    name: [31:0]u8,
    type: InputType,
    audioset: u32,
    tuner: u32,
    std: StdId,
    status: InputStatus,
    capabilities: InputCaps,
    reserved: [3]u32,

    pub const init: Input = std.mem.zeroes(Input);
};

pub const InputType = enum(u32) {
    tuner = 1,
    camera = 2,
    touch = 3,
    _,
};

pub const InputStatus = packed struct(u32) {
    no_power: bool = false,
    no_signal: bool = false,
    no_color: bool = false,
    _3: u1 = 0,
    hflip: bool = false,
    vflip: bool = false,
    _6: u2 = 0,
    no_h_lock: bool = false,
    color_kill: bool = false,
    no_v_lock: bool = false,
    no_std_lock: bool = false,
    _12: u4 = 0,
    no_sync: bool = false,
    no_equ: bool = false,
    no_carrier: bool = false,
    _19: u5 = 0,
    macrovision: bool = false,
    no_access: bool = false,
    vtr: bool = false,
    _27: u5 = 0,
};

pub const InputCaps = packed struct(u32) {
    _0: u1 = 0,
    dv_timings: bool = false,
    std: bool = false,
    native_size: bool = false,
    _4: u28 = 0,
};

pub const Output = extern struct {
    index: u32,
    name: [31:0]u8,
    type: OutputType,
    audioset: u32,
    modulator: u32,
    std: StdId,
    capabilities: OutputCaps,
    reserved: [3]u32,

    pub const init: Output = std.mem.zeroes(Output);
};

pub const OutputType = enum(u32) {
    modulator = 1,
    analog = 2,
    analogvgaoverlay = 3,
    _,
};

pub const OutputCaps = packed struct(u32) {
    _0: u1 = 0,
    dv_timings: bool = false,
    std: bool = false,
    native_size: bool = false,
    _4: u28 = 0,
};

pub const Control = extern struct {
    id: Cid,
    value: i32,

    pub const init: Control = std.mem.zeroes(Control);
};

pub const ExtControl = extern struct {
    id: Cid align(1),
    size: u32 align(1),
    reserved2: [1]u32 align(1),
    data: extern union {
        value: i32,
        value64: i64,
        string: ?[*:0]u8,
        p_u8: ?[*]u8,
        p_u16: ?[*]u16,
        p_u32: ?[*]u32,
        p_s32: ?[*]i32,
        p_s64: ?[*]i64,
        p_area: ?*Area,
        p_rect: ?*Rect,
        p_h264_sps: ?*codec.H264Sps,
        p_h264_pps: ?*codec.H264Pps,
        p_h264_scaling_matrix: ?*codec.H264ScalingMatrix,
        p_h264_pred_weights: ?*codec.H264PredWeights,
        p_h264_slice_params: ?[*]codec.H264SliceParams,
        p_h264_decode_params: ?*codec.H264DecodeParams,
        p_fwht_params: ?*codec.FwhtParams,
        p_vp8_frame: ?*codec.Vp8Frame,
        p_mpeg2_sequence: ?*codec.Mpeg2Sequence,
        p_mpeg2_picture: ?*codec.Mpeg2Picture,
        p_mpeg2_quantisation: ?*codec.Mpeg2Quantisation,
        p_vp9_compressed_hdr_probs: ?*codec.Vp9CompressedHdr,
        p_vp9_frame: ?*codec.Vp9Frame,
        p_hevc_sps: ?*codec.HevcSps,
        p_hevc_pps: ?*codec.HevcPps,
        p_hevc_slice_params: ?[*]codec.HevcSliceParams,
        p_hevc_scaling_matrix: ?*codec.HevcScalingMatrix,
        p_hevc_decode_params: ?*codec.HevcDecodeParams,
        p_av1_sequence: ?*codec.Av1Sequence,
        p_av1_tile_group_entry: ?[*]codec.Av1TileGroupEntry,
        p_av1_frame: ?*codec.Av1Frame,
        p_av1_film_grain: ?*codec.Av1FilmGrain,
        p_hdr10_cll_info: ?*codec.Hdr10CllInfo,
        p_hdr10_mastering_display: ?*codec.Hdr10MasteringDisplay,
        ptr: ?*anyopaque,
    } align(1),

    pub const init: ExtControl = std.mem.zeroes(ExtControl);
};

pub const ExtControls = extern struct {
    which_or_class: extern union {
        ctrl_class: CtrlClass,
        which: CtrlWhich,
    },
    count: u32,
    error_idx: u32,
    request_fd: i32,
    reserved: [1]u32,
    controls: ?[*]ExtControl,

    pub const init: ExtControls = std.mem.zeroes(ExtControls);
};

pub const ctrl_id_mask: u32 = 0x0fffffff;
pub const ctrl_max_dims = 4;
pub const cid_max_ctrls = 1024;

pub fn ctrlIdToClass(id: u32) CtrlClass {
    return @fromBackingInt(id & 0x0fff0000);
}

pub fn ctrlIdToWhich(id: u32) CtrlWhich {
    return @fromBackingInt(id & 0x0fff0000);
}

pub fn ctrlDriverPriv(id: u32) bool {
    return (id & 0xffff) >= 0x1000;
}

pub const CtrlWhich = enum(u32) {
    cur_val = 0,
    def_val = 0x0f000000,
    request_val = 0x0f010000,
    min_val = 0x0f020000,
    max_val = 0x0f030000,
    _,
};

pub const QueryCtrl = extern struct {
    id: Cid,
    type: CtrlType,
    name: [31:0]u8,
    minimum: i32,
    maximum: i32,
    step: i32,
    default_value: i32,
    flags: CtrlFlags,
    reserved: [2]u32,

    pub const init: QueryCtrl = std.mem.zeroes(QueryCtrl);
};

pub const QueryExtCtrl = extern struct {
    id: Cid,
    type: CtrlType,
    name: [31:0]u8,
    minimum: i64,
    maximum: i64,
    step: u64,
    default_value: i64,
    flags: CtrlFlags,
    elem_size: u32,
    elems: u32,
    nr_of_dims: u32,
    dims: [ctrl_max_dims]u32,
    reserved: [32]u32,

    pub const init: QueryExtCtrl = std.mem.zeroes(QueryExtCtrl);
};

pub const QueryMenu = extern struct {
    id: Cid align(1),
    index: u32 align(1),
    u: extern union {
        name: [31:0]u8,
        value: i64,
    } align(1),
    reserved: u32 align(1),

    pub const init: QueryMenu = std.mem.zeroes(QueryMenu);
};

pub const CtrlFlags = packed struct(u32) {
    disabled: bool = false,
    grabbed: bool = false,
    read_only: bool = false,
    update: bool = false,
    inactive: bool = false,
    slider: bool = false,
    write_only: bool = false,
    @"volatile": bool = false,
    has_payload: bool = false,
    execute_on_write: bool = false,
    modify_layout: bool = false,
    dynamic_array: bool = false,
    has_which_min_max: bool = false,
    _13: u17 = 0,
    next_compound: bool = false,
    next_ctrl: bool = false,
};

pub const ctrl_flag_next_ctrl: u32 = 0x80000000;
pub const ctrl_flag_next_compound: u32 = 0x40000000;

pub const Tuner = extern struct {
    index: u32,
    name: [31:0]u8,
    type: TunerType,
    capability: TunerCaps,
    rangelow: u32,
    rangehigh: u32,
    rxsubchans: TunerSub,
    audmode: TunerMode,
    signal: i32,
    afc: i32,
    reserved: [4]u32,

    pub const init: Tuner = std.mem.zeroes(Tuner);
};

pub const Modulator = extern struct {
    index: u32,
    name: [31:0]u8,
    capability: TunerCaps,
    rangelow: u32,
    rangehigh: u32,
    txsubchans: TunerSub,
    type: TunerType,
    reserved: [3]u32,

    pub const init: Modulator = std.mem.zeroes(Modulator);
};

pub const TunerCaps = packed struct(u32) {
    low: bool = false,
    norm: bool = false,
    hwseek_bounded: bool = false,
    hwseek_wrap: bool = false,
    stereo: bool = false,
    lang2: bool = false,
    lang1: bool = false,
    rds: bool = false,
    rds_block_io: bool = false,
    rds_controls: bool = false,
    freq_bands: bool = false,
    hwseek_prog_lim: bool = false,
    @"1hz": bool = false,
    _13: u19 = 0,
};

pub const TunerSub = packed struct(u32) {
    mono: bool = false,
    stereo: bool = false,
    lang2: bool = false,
    lang1: bool = false,
    rds: bool = false,
    _5: u27 = 0,
};

pub const TunerMode = enum(u32) {
    mono = 0,
    stereo = 1,
    lang2 = 2,
    lang1 = 3,
    lang1_lang2 = 4,
    _,

    pub const sap: TunerMode = .lang2;
};

pub const Frequency = extern struct {
    tuner: u32,
    type: TunerType,
    frequency: u32,
    reserved: [8]u32,

    pub const init: Frequency = std.mem.zeroes(Frequency);
};

pub const BandModulation = packed struct(u32) {
    _0: u1 = 0,
    vsb: bool = false,
    fm: bool = false,
    am: bool = false,
    _4: u28 = 0,
};

pub const FrequencyBand = extern struct {
    tuner: u32,
    type: TunerType,
    index: u32,
    capability: TunerCaps,
    rangelow: u32,
    rangehigh: u32,
    modulation: BandModulation,
    reserved: [9]u32,

    pub const init: FrequencyBand = std.mem.zeroes(FrequencyBand);
};

pub const HwFreqSeek = extern struct {
    tuner: u32,
    type: TunerType,
    seek_upward: u32,
    wrap_around: u32,
    spacing: u32,
    rangelow: u32,
    rangehigh: u32,
    reserved: [5]u32,

    pub const init: HwFreqSeek = std.mem.zeroes(HwFreqSeek);
};

pub const RdsData = extern struct {
    lsb: u8,
    msb: u8,
    block: RdsBlock,

    pub const init: RdsData = std.mem.zeroes(RdsData);
};

pub const RdsBlockId = enum(u3) {
    a = 0,
    b = 1,
    c = 2,
    d = 3,
    c_alt = 4,
    invalid = 7,
    _,
};

pub const RdsBlock = packed struct(u8) {
    id: RdsBlockId = .a,
    _3: u3 = 0,
    corrected: bool = false,
    @"error": bool = false,
};

pub const Audio = extern struct {
    index: u32,
    name: [31:0]u8,
    capability: AudioCaps,
    mode: AudioMode,
    reserved: [2]u32,

    pub const init: Audio = std.mem.zeroes(Audio);
};

pub const AudioOut = extern struct {
    index: u32,
    name: [31:0]u8,
    capability: AudioCaps,
    mode: AudioMode,
    reserved: [2]u32,

    pub const init: AudioOut = std.mem.zeroes(AudioOut);
};

pub const AudioCaps = packed struct(u32) {
    stereo: bool = false,
    avl: bool = false,
    _2: u30 = 0,
};

pub const AudioMode = packed struct(u32) {
    avl: bool = false,
    _1: u31 = 0,
};

pub const EncIdxFrame = enum(u4) {
    i = 0,
    p = 1,
    b = 2,
    _,
};

pub const EncIdxFlags = packed struct(u32) {
    frame: EncIdxFrame = .i,
    _4: u28 = 0,
};

pub const EncIdxEntry = extern struct {
    offset: u64,
    pts: u64,
    length: u32,
    flags: EncIdxFlags,
    reserved: [2]u32,

    pub const init: EncIdxEntry = std.mem.zeroes(EncIdxEntry);
};

pub const enc_idx_entries = 64;

pub const EncIdx = extern struct {
    entries: u32,
    entries_cap: u32,
    reserved: [4]u32,
    entry: [enc_idx_entries]EncIdxEntry,

    pub const init: EncIdx = std.mem.zeroes(EncIdx);
};

pub const EncCmd = enum(u32) {
    start = 0,
    stop = 1,
    pause = 2,
    @"resume" = 3,
    _,
};

pub const EncCmdFlags = packed struct(u32) {
    stop_at_gop_end: bool = false,
    _1: u31 = 0,
};

pub const EncoderCmd = extern struct {
    cmd: EncCmd,
    flags: EncCmdFlags,
    u: extern union {
        raw: extern struct {
            data: [8]u32,
        },
    },

    pub const init: EncoderCmd = std.mem.zeroes(EncoderCmd);
};

pub const DecCmd = enum(u32) {
    start = 0,
    stop = 1,
    pause = 2,
    @"resume" = 3,
    flush = 4,
    _,
};

pub const DecCmdFlags = packed struct(u32) {
    mute_audio_or_to_black: bool = false,
    stop_immediately: bool = false,
    _2: u30 = 0,

    pub const start_mute_audio: DecCmdFlags = .{ .mute_audio_or_to_black = true };
    pub const pause_to_black: DecCmdFlags = .{ .mute_audio_or_to_black = true };
    pub const stop_to_black: DecCmdFlags = .{ .mute_audio_or_to_black = true };
};

pub const DecStartFmt = enum(u32) {
    none = 0,
    gop = 1,
    _,
};

pub const DecoderCmd = extern struct {
    cmd: DecCmd,
    flags: DecCmdFlags,
    u: extern union {
        stop: extern struct {
            pts: u64,
        },
        start: extern struct {
            speed: i32,
            format: DecStartFmt,
        },
        raw: extern struct {
            data: [16]u32,
        },
    },

    pub const init: DecoderCmd = std.mem.zeroes(DecoderCmd);
};

pub const VbiFormat = extern struct {
    sampling_rate: u32,
    offset: u32,
    samples_per_line: u32,
    sample_format: PixelFormat,
    start: [2]i32,
    count: [2]u32,
    flags: VbiFlags,
    reserved: [2]u32,

    pub const init: VbiFormat = std.mem.zeroes(VbiFormat);
};

pub const VbiFlags = packed struct(u32) {
    unsync: bool = false,
    interlaced: bool = false,
    _2: u30 = 0,
};

pub const vbi_itu_525_f1_start = 1;
pub const vbi_itu_525_f2_start = 264;
pub const vbi_itu_625_f1_start = 1;
pub const vbi_itu_625_f2_start = 314;

pub const SlicedService = packed struct(u16) {
    teletext_b: bool = false,
    _1: u9 = 0,
    vps: bool = false,
    _11: u1 = 0,
    caption_525: bool = false,
    _13: u1 = 0,
    wss_625: bool = false,
    _15: u1 = 0,

    pub const vbi_525: SlicedService = .{ .caption_525 = true };
    pub const vbi_625: SlicedService = .{ .teletext_b = true, .vps = true, .wss_625 = true };
};

pub const SlicedVbiFormat = extern struct {
    service_set: SlicedService,
    service_lines: [2][24]SlicedService,
    io_size: u32,
    reserved: [2]u32,

    pub const init: SlicedVbiFormat = std.mem.zeroes(SlicedVbiFormat);
};

pub const SlicedVbiCap = extern struct {
    service_set: SlicedService,
    service_lines: [2][24]SlicedService,
    type: BufType,
    reserved: [3]u32,

    pub const init: SlicedVbiCap = std.mem.zeroes(SlicedVbiCap);
};

pub const SlicedVbiData = extern struct {
    id: u32,
    field: u32,
    line: u32,
    reserved: u32,
    data: [48]u8,

    pub const init: SlicedVbiData = std.mem.zeroes(SlicedVbiData);
};

pub const MpegVbiIvtv = enum(u8) {
    teletext_b = 1,
    caption_525 = 4,
    wss_625 = 5,
    vps = 7,
    _,
};

pub const MpegVbiItv0Line = extern struct {
    id: MpegVbiIvtv,
    data: [42]u8,

    pub const init: MpegVbiItv0Line = std.mem.zeroes(MpegVbiItv0Line);
};

pub const MpegVbiItv0 = extern struct {
    linemask: [2]u32 align(1),
    line: [35]MpegVbiItv0Line,

    pub const init: MpegVbiItv0 = std.mem.zeroes(MpegVbiItv0);
};

pub const MpegVbiITV0 = extern struct {
    line: [36]MpegVbiItv0Line,

    pub const init: MpegVbiITV0 = std.mem.zeroes(MpegVbiITV0);
};

pub const mpeg_vbi_ivtv_magic0 = "itv0";
pub const mpeg_vbi_ivtv_magic1 = "ITV0";

pub const MpegVbiFmtIvtv = extern struct {
    magic: [4]u8,
    u: extern union {
        itv0: MpegVbiItv0,
        ITV0: MpegVbiITV0,
    } align(1),

    pub const init: MpegVbiFmtIvtv = std.mem.zeroes(MpegVbiFmtIvtv);
};

pub const PlanePixFormat = extern struct {
    sizeimage: u32 align(1),
    bytesperline: u32 align(1),
    reserved: [6]u16 align(1),

    pub const init: PlanePixFormat = std.mem.zeroes(PlanePixFormat);
};

pub const PixFormatMplane = extern struct {
    width: u32 align(1),
    height: u32 align(1),
    pixelformat: PixelFormat align(1),
    field: Field align(1),
    colorspace: Colorspace align(1),
    plane_fmt: [max_planes]PlanePixFormat,
    num_planes: u8,
    flags: PixFmtMplaneFlags,
    u: extern union {
        ycbcr_enc: u8,
        hsv_enc: u8,
    },
    quantization: u8,
    xfer_func: u8,
    reserved: [7]u8,

    pub const init: PixFormatMplane = std.mem.zeroes(PixFormatMplane);
};

pub const SdrFormat = extern struct {
    pixelformat: PixelFormat align(1),
    buffersize: u32 align(1),
    reserved: [24]u8,

    pub const init: SdrFormat = std.mem.zeroes(SdrFormat);
};

pub const MetaFormat = extern struct {
    dataformat: PixelFormat align(1),
    buffersize: u32 align(1),
    width: u32 align(1),
    height: u32 align(1),
    bytesperline: u32 align(1),

    pub const init: MetaFormat = std.mem.zeroes(MetaFormat);
};

pub const Format = extern struct {
    type: BufType,
    fmt: extern union {
        pix: PixFormat,
        pix_mp: PixFormatMplane,
        win: Window,
        vbi: VbiFormat,
        sliced: SlicedVbiFormat,
        sdr: SdrFormat,
        meta: MetaFormat,
        raw_data: [200]u8,
    },

    pub const init: Format = std.mem.zeroes(Format);
};

pub const StreamParm = extern struct {
    type: BufType,
    parm: extern union {
        capture: CaptureParm,
        output: OutputParm,
        raw_data: [200]u8,
    },

    pub const init: StreamParm = std.mem.zeroes(StreamParm);
};

pub const EventType = enum(u32) {
    all = 0,
    vsync = 1,
    eos = 2,
    ctrl = 3,
    frame_sync = 4,
    source_change = 5,
    motion_det = 6,
    private_start = 0x08000000,
    _,
};

pub const EventVsync = extern struct {
    field: u8,

    pub const init: EventVsync = std.mem.zeroes(EventVsync);
};

pub const EventCtrlChanges = packed struct(u32) {
    value: bool = false,
    flags: bool = false,
    range: bool = false,
    dimensions: bool = false,
    _4: u28 = 0,
};

pub const EventCtrl = extern struct {
    changes: EventCtrlChanges,
    type: CtrlType,
    u: extern union {
        value: i32,
        value64: i64,
    },
    flags: CtrlFlags,
    minimum: i32,
    maximum: i32,
    step: i32,
    default_value: i32,

    pub const init: EventCtrl = std.mem.zeroes(EventCtrl);
};

pub const EventFrameSync = extern struct {
    frame_sequence: u32,

    pub const init: EventFrameSync = std.mem.zeroes(EventFrameSync);
};

pub const EventSrcChanges = packed struct(u32) {
    resolution: bool = false,
    _1: u31 = 0,
};

pub const EventSrcChange = extern struct {
    changes: EventSrcChanges,

    pub const init: EventSrcChange = std.mem.zeroes(EventSrcChange);
};

pub const EventMotionDetFlags = packed struct(u32) {
    have_frame_seq: bool = false,
    _1: u31 = 0,
};

pub const EventMotionDet = extern struct {
    flags: EventMotionDetFlags,
    frame_sequence: u32,
    region_mask: u32,

    pub const init: EventMotionDet = std.mem.zeroes(EventMotionDet);
};

pub const Event = extern struct {
    type: EventType,
    u: extern union {
        vsync: EventVsync,
        ctrl: EventCtrl,
        frame_sync: EventFrameSync,
        src_change: EventSrcChange,
        motion_det: EventMotionDet,
        data: [64]u8,
    },
    pending: u32,
    sequence: u32,
    timestamp: linux.timespec,
    id: u32,
    reserved: [8]u32,

    pub const init: Event = std.mem.zeroes(Event);
};

pub const EventSubFlags = packed struct(u32) {
    send_initial: bool = false,
    allow_feedback: bool = false,
    _2: u30 = 0,
};

pub const EventSubscription = extern struct {
    type: EventType,
    id: u32,
    flags: EventSubFlags,
    reserved: [5]u32,

    pub const init: EventSubscription = std.mem.zeroes(EventSubscription);
};

pub const ChipMatch = enum(u32) {
    bridge = 0,
    i2c_driver = 1,
    i2c_addr = 2,
    ac97 = 3,
    subdev = 4,
    _,

    pub const host: ChipMatch = .bridge;
};

pub const DbgMatch = extern struct {
    type: ChipMatch align(1),
    u: extern union {
        addr: u32,
        name: [31:0]u8,
    } align(1),

    pub const init: DbgMatch = std.mem.zeroes(DbgMatch);
};

pub const DbgRegister = extern struct {
    match: DbgMatch,
    size: u32 align(1),
    reg: u64 align(1),
    val: u64 align(1),

    pub const init: DbgRegister = std.mem.zeroes(DbgRegister);
};

pub const ChipFlags = packed struct(u32) {
    readable: bool = false,
    writable: bool = false,
    _2: u30 = 0,
};

pub const DbgChipInfo = extern struct {
    match: DbgMatch,
    name: [31:0]u8,
    flags: ChipFlags align(1),
    reserved: [32]u32 align(1),

    pub const init: DbgChipInfo = std.mem.zeroes(DbgChipInfo);
};

pub const CreateBufFlags = packed struct(u32) {
    non_coherent: bool = false,
    _1: u31 = 0,
};

pub const CreateBuffers = extern struct {
    index: u32,
    count: u32,
    memory: Memory,
    format: Format,
    capabilities: BufCapFlags,
    flags: CreateBufFlags,
    max_num_buffers: u32,
    reserved: [5]u32,

    pub const init: CreateBuffers = std.mem.zeroes(CreateBuffers);
};

pub const RemoveBuffers = extern struct {
    index: u32,
    count: u32,
    type: BufType,
    reserved: [13]u32,

    pub const init: RemoveBuffers = std.mem.zeroes(RemoveBuffers);
};

pub const Ioctl = enum(u32) {
    querycap = IOCTL.IOR('V', 0, Capability),
    enum_fmt = IOCTL.IOWR('V', 2, FmtDesc),
    g_fmt = IOCTL.IOWR('V', 4, Format),
    s_fmt = IOCTL.IOWR('V', 5, Format),
    reqbufs = IOCTL.IOWR('V', 8, RequestBuffers),
    querybuf = IOCTL.IOWR('V', 9, Buffer),
    g_fbuf = IOCTL.IOR('V', 10, Framebuffer),
    s_fbuf = IOCTL.IOW('V', 11, Framebuffer),
    overlay = IOCTL.IOW('V', 14, i32),
    qbuf = IOCTL.IOWR('V', 15, Buffer),
    expbuf = IOCTL.IOWR('V', 16, ExportBuffer),
    dqbuf = IOCTL.IOWR('V', 17, Buffer),
    streamon = IOCTL.IOW('V', 18, i32),
    streamoff = IOCTL.IOW('V', 19, i32),
    g_parm = IOCTL.IOWR('V', 21, StreamParm),
    s_parm = IOCTL.IOWR('V', 22, StreamParm),
    g_std = IOCTL.IOR('V', 23, StdId),
    s_std = IOCTL.IOW('V', 24, StdId),
    enumstd = IOCTL.IOWR('V', 25, Standard),
    enuminput = IOCTL.IOWR('V', 26, Input),
    g_ctrl = IOCTL.IOWR('V', 27, Control),
    s_ctrl = IOCTL.IOWR('V', 28, Control),
    g_tuner = IOCTL.IOWR('V', 29, Tuner),
    s_tuner = IOCTL.IOW('V', 30, Tuner),
    g_audio = IOCTL.IOR('V', 33, Audio),
    s_audio = IOCTL.IOW('V', 34, Audio),
    queryctrl = IOCTL.IOWR('V', 36, QueryCtrl),
    querymenu = IOCTL.IOWR('V', 37, QueryMenu),
    g_input = IOCTL.IOR('V', 38, i32),
    s_input = IOCTL.IOWR('V', 39, i32),
    g_edid = IOCTL.IOWR('V', 40, Edid),
    s_edid = IOCTL.IOWR('V', 41, Edid),
    g_output = IOCTL.IOR('V', 46, i32),
    s_output = IOCTL.IOWR('V', 47, i32),
    enumoutput = IOCTL.IOWR('V', 48, Output),
    g_audout = IOCTL.IOR('V', 49, AudioOut),
    s_audout = IOCTL.IOW('V', 50, AudioOut),
    g_modulator = IOCTL.IOWR('V', 54, Modulator),
    s_modulator = IOCTL.IOW('V', 55, Modulator),
    g_frequency = IOCTL.IOWR('V', 56, Frequency),
    s_frequency = IOCTL.IOW('V', 57, Frequency),
    cropcap = IOCTL.IOWR('V', 58, CropCap),
    g_crop = IOCTL.IOWR('V', 59, Crop),
    s_crop = IOCTL.IOW('V', 60, Crop),
    g_jpegcomp = IOCTL.IOR('V', 61, JpegCompression),
    s_jpegcomp = IOCTL.IOW('V', 62, JpegCompression),
    querystd = IOCTL.IOR('V', 63, StdId),
    try_fmt = IOCTL.IOWR('V', 64, Format),
    enumaudio = IOCTL.IOWR('V', 65, Audio),
    enumaudout = IOCTL.IOWR('V', 66, AudioOut),
    g_priority = IOCTL.IOR('V', 67, u32),
    s_priority = IOCTL.IOW('V', 68, u32),
    g_sliced_vbi_cap = IOCTL.IOWR('V', 69, SlicedVbiCap),
    log_status = IOCTL.IO('V', 70),
    g_ext_ctrls = IOCTL.IOWR('V', 71, ExtControls),
    s_ext_ctrls = IOCTL.IOWR('V', 72, ExtControls),
    try_ext_ctrls = IOCTL.IOWR('V', 73, ExtControls),
    enum_framesizes = IOCTL.IOWR('V', 74, FrmsizeEnum),
    enum_frameintervals = IOCTL.IOWR('V', 75, FrmivalEnum),
    g_enc_index = IOCTL.IOR('V', 76, EncIdx),
    encoder_cmd = IOCTL.IOWR('V', 77, EncoderCmd),
    try_encoder_cmd = IOCTL.IOWR('V', 78, EncoderCmd),
    dbg_s_register = IOCTL.IOW('V', 79, DbgRegister),
    dbg_g_register = IOCTL.IOWR('V', 80, DbgRegister),
    s_hw_freq_seek = IOCTL.IOW('V', 82, HwFreqSeek),
    s_dv_timings = IOCTL.IOWR('V', 87, DvTimings),
    g_dv_timings = IOCTL.IOWR('V', 88, DvTimings),
    dqevent = IOCTL.IOR('V', 89, Event),
    subscribe_event = IOCTL.IOW('V', 90, EventSubscription),
    unsubscribe_event = IOCTL.IOW('V', 91, EventSubscription),
    create_bufs = IOCTL.IOWR('V', 92, CreateBuffers),
    prepare_buf = IOCTL.IOWR('V', 93, Buffer),
    g_selection = IOCTL.IOWR('V', 94, Selection),
    s_selection = IOCTL.IOWR('V', 95, Selection),
    decoder_cmd = IOCTL.IOWR('V', 96, DecoderCmd),
    try_decoder_cmd = IOCTL.IOWR('V', 97, DecoderCmd),
    enum_dv_timings = IOCTL.IOWR('V', 98, EnumDvTimings),
    query_dv_timings = IOCTL.IOR('V', 99, DvTimings),
    dv_timings_cap = IOCTL.IOWR('V', 100, DvTimingsCap),
    enum_freq_bands = IOCTL.IOWR('V', 101, FrequencyBand),
    dbg_g_chip_info = IOCTL.IOWR('V', 102, DbgChipInfo),
    query_ext_ctrl = IOCTL.IOWR('V', 103, QueryExtCtrl),
    remove_bufs = IOCTL.IOWR('V', 104, RemoveBuffers),
    _,
};

pub const base_vidioc_private = 192;

pub fn ArgType(comptime request: Ioctl) type {
    return switch (request) {
        .querycap => Capability,
        .enum_fmt => FmtDesc,
        .g_fmt, .s_fmt, .try_fmt => Format,
        .reqbufs => RequestBuffers,
        .querybuf, .qbuf, .dqbuf, .prepare_buf => Buffer,
        .g_fbuf, .s_fbuf => Framebuffer,
        .overlay, .g_input, .s_input, .g_output, .s_output => i32,
        .streamon, .streamoff => BufType,
        .expbuf => ExportBuffer,
        .g_parm, .s_parm => StreamParm,
        .g_std, .s_std, .querystd => StdId,
        .enumstd => Standard,
        .enuminput => Input,
        .g_ctrl, .s_ctrl => Control,
        .g_tuner, .s_tuner => Tuner,
        .g_audio, .s_audio, .enumaudio => Audio,
        .queryctrl => QueryCtrl,
        .querymenu => QueryMenu,
        .g_edid, .s_edid => Edid,
        .enumoutput => Output,
        .g_audout, .s_audout, .enumaudout => AudioOut,
        .g_modulator, .s_modulator => Modulator,
        .g_frequency, .s_frequency => Frequency,
        .cropcap => CropCap,
        .g_crop, .s_crop => Crop,
        .g_jpegcomp, .s_jpegcomp => JpegCompression,
        .g_priority, .s_priority => Priority,
        .g_sliced_vbi_cap => SlicedVbiCap,
        .log_status => void,
        .g_ext_ctrls, .s_ext_ctrls, .try_ext_ctrls => ExtControls,
        .enum_framesizes => FrmsizeEnum,
        .enum_frameintervals => FrmivalEnum,
        .g_enc_index => EncIdx,
        .encoder_cmd, .try_encoder_cmd => EncoderCmd,
        .dbg_s_register, .dbg_g_register => DbgRegister,
        .s_hw_freq_seek => HwFreqSeek,
        .s_dv_timings, .g_dv_timings, .query_dv_timings => DvTimings,
        .dqevent => Event,
        .subscribe_event, .unsubscribe_event => EventSubscription,
        .create_bufs => CreateBuffers,
        .g_selection, .s_selection => Selection,
        .decoder_cmd, .try_decoder_cmd => DecoderCmd,
        .enum_dv_timings => EnumDvTimings,
        .dv_timings_cap => DvTimingsCap,
        .enum_freq_bands => FrequencyBand,
        .dbg_g_chip_info => DbgChipInfo,
        .query_ext_ctrl => QueryExtCtrl,
        .remove_bufs => RemoveBuffers,
        _ => @compileError("unknown V4L2 ioctl"),
    };
}

comptime {
    for (@typeInfo(Ioctl).@"enum".field_names) |name| {
        const request: Ioctl = @field(Ioctl, name);
        const T = ArgType(request);
        const encoded: IOCTL.Request = @bitCast(@backingInt(request));
        if (T != void) assert(@sizeOf(T) == encoded.size);
    }
}

pub const Field = enum(u32) {
    any = 0,
    none = 1,
    top = 2,
    bottom = 3,
    interlaced = 4,
    seq_tb = 5,
    seq_bt = 6,
    alternate = 7,
    interlaced_tb = 8,
    interlaced_bt = 9,
    _,
};

pub const BufType = enum(u32) {
    video_capture = 1,
    video_output = 2,
    video_overlay = 3,
    vbi_capture = 4,
    vbi_output = 5,
    sliced_vbi_capture = 6,
    sliced_vbi_output = 7,
    video_output_overlay = 8,
    video_capture_mplane = 9,
    video_output_mplane = 10,
    sdr_capture = 11,
    sdr_output = 12,
    meta_capture = 13,
    meta_output = 14,
    private = 128,
    _,
};

pub const TunerType = enum(u32) {
    radio = 1,
    analog_tv = 2,
    digital_tv = 3,
    sdr = 4,
    rf = 5,
    _,
};

pub const Memory = enum(u32) {
    mmap = 1,
    userptr = 2,
    overlay = 3,
    dmabuf = 4,
    _,
};

pub const Colorspace = enum(u32) {
    default = 0,
    smpte170m = 1,
    smpte240m = 2,
    rec709 = 3,
    bt878 = 4,
    @"470_system_m" = 5,
    @"470_system_bg" = 6,
    jpeg = 7,
    srgb = 8,
    oprgb = 9,
    bt2020 = 10,
    raw = 11,
    dci_p3 = 12,
    _,
};

pub const XferFunc = enum(u32) {
    default = 0,
    @"709" = 1,
    srgb = 2,
    oprgb = 3,
    smpte240m = 4,
    none = 5,
    dci_p3 = 6,
    smpte2084 = 7,
    _,
};

pub const YcbcrEncoding = enum(u32) {
    default = 0,
    @"601" = 1,
    @"709" = 2,
    xv601 = 3,
    xv709 = 4,
    sycc = 5,
    bt2020 = 6,
    bt2020_const_lum = 7,
    smpte240m = 8,
    _,
};

pub const HsvEncoding = enum(u32) {
    @"180" = 128,
    @"256" = 129,
    _,
};

pub const Quantization = enum(u32) {
    default = 0,
    full_range = 1,
    lim_range = 2,
    _,
};

pub const Priority = enum(u32) {
    unset = 0,
    background = 1,
    interactive = 2,
    record = 3,
    _,

    pub const default: Priority = .interactive;
};

pub const FrmsizeType = enum(u32) {
    discrete = 1,
    continuous = 2,
    stepwise = 3,
    _,
};

pub const FrmivalType = enum(u32) {
    discrete = 1,
    continuous = 2,
    stepwise = 3,
    _,
};

pub const CtrlType = enum(u32) {
    integer = 1,
    boolean = 2,
    menu = 3,
    button = 4,
    integer64 = 5,
    ctrl_class = 6,
    string = 7,
    bitmask = 8,
    integer_menu = 9,
    u8 = 256,
    u16 = 257,
    u32 = 258,
    area = 262,
    rect = 263,
    hdr10_cll_info = 272,
    hdr10_mastering_display = 273,
    h264_sps = 512,
    h264_pps = 513,
    h264_scaling_matrix = 514,
    h264_slice_params = 515,
    h264_decode_params = 516,
    h264_pred_weights = 517,
    fwht_params = 544,
    vp8_frame = 576,
    mpeg2_quantisation = 592,
    mpeg2_sequence = 593,
    mpeg2_picture = 594,
    vp9_compressed_hdr = 608,
    vp9_frame = 609,
    hevc_sps = 624,
    hevc_pps = 625,
    hevc_slice_params = 626,
    hevc_scaling_matrix = 627,
    hevc_decode_params = 628,
    hevc_ext_sps_st_rps = 629,
    hevc_ext_sps_lt_rps = 630,
    av1_sequence = 640,
    av1_tile_group_entry = 641,
    av1_frame = 642,
    av1_film_grain = 643,
    _,

    pub const compound_types: CtrlType = .u8;
};
