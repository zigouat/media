const std = @import("std");
const videodev2 = @import("videodev2.zig");

pub const H264SpsConstraintSet = packed struct(u8) {
    set0: bool = false,
    set1: bool = false,
    set2: bool = false,
    set3: bool = false,
    set4: bool = false,
    set5: bool = false,
    _6: u2 = 0,
};

pub const H264SpsFlags = packed struct(u32) {
    separate_colour_plane: bool = false,
    qpprime_y_zero_transform_bypass: bool = false,
    delta_pic_order_always_zero: bool = false,
    gaps_in_frame_num_value_allowed: bool = false,
    frame_mbs_only: bool = false,
    mb_adaptive_frame_field: bool = false,
    direct_8x8_inference: bool = false,
    _7: u25 = 0,
};

pub const H264Sps = extern struct {
    profile_idc: u8,
    constraint_set_flags: H264SpsConstraintSet,
    level_idc: u8,
    seq_parameter_set_id: u8,
    chroma_format_idc: u8,
    bit_depth_luma_minus8: u8,
    bit_depth_chroma_minus8: u8,
    log2_max_frame_num_minus4: u8,
    pic_order_cnt_type: u8,
    log2_max_pic_order_cnt_lsb_minus4: u8,
    max_num_ref_frames: u8,
    num_ref_frames_in_pic_order_cnt_cycle: u8,
    offset_for_ref_frame: [255]i32,
    offset_for_non_ref_pic: i32,
    offset_for_top_to_bottom_field: i32,
    pic_width_in_mbs_minus1: u16,
    pic_height_in_map_units_minus1: u16,
    flags: H264SpsFlags,

    pub const init: H264Sps = std.mem.zeroes(H264Sps);

    pub fn hasChromaFormat(sps: *const H264Sps) bool {
        return switch (sps.profile_idc) {
            44, 83, 86, 100, 110, 118, 122, 128, 134, 135, 138, 139, 244 => true,
            else => false,
        };
    }
};

pub const H264PpsFlags = packed struct(u16) {
    entropy_coding_mode: bool = false,
    bottom_field_pic_order_in_frame_present: bool = false,
    weighted_pred: bool = false,
    deblocking_filter_control_present: bool = false,
    constrained_intra_pred: bool = false,
    redundant_pic_cnt_present: bool = false,
    transform_8x8_mode: bool = false,
    scaling_matrix_present: bool = false,
    _8: u8 = 0,
};

pub const H264Pps = extern struct {
    pic_parameter_set_id: u8,
    seq_parameter_set_id: u8,
    num_slice_groups_minus1: u8,
    num_ref_idx_l0_default_active_minus1: u8,
    num_ref_idx_l1_default_active_minus1: u8,
    weighted_bipred_idc: u8,
    pic_init_qp_minus26: i8,
    pic_init_qs_minus26: i8,
    chroma_qp_index_offset: i8,
    second_chroma_qp_index_offset: i8,
    flags: H264PpsFlags,

    pub const init: H264Pps = std.mem.zeroes(H264Pps);
};

pub const H264ScalingMatrix = extern struct {
    scaling_list_4x4: [6][16]u8,
    scaling_list_8x8: [6][64]u8,

    pub const init: H264ScalingMatrix = std.mem.zeroes(H264ScalingMatrix);
};

pub const H264WeightFactors = extern struct {
    luma_weight: [32]i16,
    luma_offset: [32]i16,
    chroma_weight: [32][2]i16,
    chroma_offset: [32][2]i16,

    pub const init: H264WeightFactors = std.mem.zeroes(H264WeightFactors);
};

pub const H264PredWeights = extern struct {
    luma_log2_weight_denom: u16,
    chroma_log2_weight_denom: u16,
    weight_factors: [2]H264WeightFactors,

    pub const init: H264PredWeights = std.mem.zeroes(H264PredWeights);

    pub fn required(pps: *const H264Pps, slice: *const H264SliceParams) bool {
        return (pps.flags.weighted_pred and (slice.slice_type == .p or slice.slice_type == .sp)) or
            (pps.weighted_bipred_idc == 1 and slice.slice_type == .b);
    }
};

pub const H264FieldRef = packed struct(u8) {
    top: bool = false,
    bottom: bool = false,
    _2: u6 = 0,

    pub const frame: H264FieldRef = .{ .top = true, .bottom = true };
};

pub const H264Reference = extern struct {
    fields: H264FieldRef,
    index: u8,

    pub const init: H264Reference = std.mem.zeroes(H264Reference);
};

pub const h264_num_dpb_entries = 16;
pub const h264_ref_list_len = 2 * h264_num_dpb_entries;

pub const H264SliceType = enum(u8) {
    p = 0,
    b = 1,
    i = 2,
    sp = 3,
    si = 4,
    _,
};

pub const H264SliceFlags = packed struct(u32) {
    direct_spatial_mv_pred: bool = false,
    sp_for_switch: bool = false,
    _2: u30 = 0,
};

pub const H264SliceParams = extern struct {
    header_bit_size: u32,
    first_mb_in_slice: u32,
    slice_type: H264SliceType,
    colour_plane_id: u8,
    redundant_pic_cnt: u8,
    cabac_init_idc: u8,
    slice_qp_delta: i8,
    slice_qs_delta: i8,
    disable_deblocking_filter_idc: u8,
    slice_alpha_c0_offset_div2: i8,
    slice_beta_offset_div2: i8,
    num_ref_idx_l0_active_minus1: u8,
    num_ref_idx_l1_active_minus1: u8,
    reserved: u8,
    ref_pic_list0: [h264_ref_list_len]H264Reference,
    ref_pic_list1: [h264_ref_list_len]H264Reference,
    flags: H264SliceFlags,

    pub const init: H264SliceParams = std.mem.zeroes(H264SliceParams);
};

pub const H264DpbEntryFlags = packed struct(u32) {
    valid: bool = false,
    active: bool = false,
    long_term: bool = false,
    field: bool = false,
    _4: u28 = 0,
};

pub const H264DpbEntry = extern struct {
    reference_ts: u64,
    pic_num: u32,
    frame_num: u16,
    fields: H264FieldRef,
    reserved: [5]u8,
    top_field_order_cnt: i32,
    bottom_field_order_cnt: i32,
    flags: H264DpbEntryFlags,

    pub const init: H264DpbEntry = std.mem.zeroes(H264DpbEntry);
};

pub const H264DecodeParamFlags = packed struct(u32) {
    idr_pic: bool = false,
    field_pic: bool = false,
    bottom_field: bool = false,
    pframe: bool = false,
    bframe: bool = false,
    _5: u27 = 0,
};

pub const H264DecodeParams = extern struct {
    dpb: [h264_num_dpb_entries]H264DpbEntry,
    nal_ref_idc: u16,
    frame_num: u16,
    top_field_order_cnt: i32,
    bottom_field_order_cnt: i32,
    idr_pic_id: u16,
    pic_order_cnt_lsb: u16,
    delta_pic_order_cnt_bottom: i32,
    delta_pic_order_cnt0: i32,
    delta_pic_order_cnt1: i32,
    dec_ref_pic_marking_bit_size: u32,
    pic_order_cnt_bit_size: u32,
    slice_group_change_cycle: u32,
    reserved: u32,
    flags: H264DecodeParamFlags,

    pub const init: H264DecodeParams = std.mem.zeroes(H264DecodeParams);
};

pub const fwht_version = 3;

pub const FwhtPixenc = enum(u2) {
    yuv = 1,
    rgb = 2,
    hsv = 3,
    _,
};

pub const FwhtFlags = packed struct(u32) {
    is_interlaced: bool = false,
    is_bottom_first: bool = false,
    is_alternate: bool = false,
    is_bottom_field: bool = false,
    luma_is_uncompressed: bool = false,
    cb_is_uncompressed: bool = false,
    cr_is_uncompressed: bool = false,
    chroma_full_height: bool = false,
    chroma_full_width: bool = false,
    alpha_is_uncompressed: bool = false,
    i_frame: bool = false,
    _11: u5 = 0,
    components_num: u3 = 0,
    pixenc: FwhtPixenc = @fromBackingInt(0),
    _21: u11 = 0,
};

pub const FwhtParams = extern struct {
    backward_ref_ts: u64,
    version: u32,
    width: u32,
    height: u32,
    flags: FwhtFlags,
    colorspace: videodev2.Colorspace,
    xfer_func: videodev2.XferFunc,
    ycbcr_enc: videodev2.YcbcrEncoding,
    quantization: videodev2.Quantization,

    pub const init: FwhtParams = std.mem.zeroes(FwhtParams);
};

pub const Vp8SegmentFlags = packed struct(u32) {
    enabled: bool = false,
    update_map: bool = false,
    update_feature_data: bool = false,
    delta_value_mode: bool = false,
    _4: u28 = 0,
};

pub const Vp8Segment = extern struct {
    quant_update: [4]i8,
    lf_update: [4]i8,
    segment_probs: [3]u8,
    padding: u8,
    flags: Vp8SegmentFlags,

    pub const init: Vp8Segment = std.mem.zeroes(Vp8Segment);
};

pub const Vp8LoopFilterFlags = packed struct(u32) {
    adj_enable: bool = false,
    delta_update: bool = false,
    filter_type_simple: bool = false,
    _3: u29 = 0,
};

pub const Vp8LoopFilter = extern struct {
    ref_frm_delta: [4]i8,
    mb_mode_delta: [4]i8,
    sharpness_level: u8,
    level: u8,
    padding: u16,
    flags: Vp8LoopFilterFlags,

    pub const init: Vp8LoopFilter = std.mem.zeroes(Vp8LoopFilter);
};

pub const Vp8Quantization = extern struct {
    y_ac_qi: u8,
    y_dc_delta: i8,
    y2_dc_delta: i8,
    y2_ac_delta: i8,
    uv_dc_delta: i8,
    uv_ac_delta: i8,
    padding: u16,

    pub const init: Vp8Quantization = std.mem.zeroes(Vp8Quantization);
};

pub const vp8_coeff_prob_cnt = 11;
pub const vp8_mv_prob_cnt = 19;

pub const Vp8Entropy = extern struct {
    coeff_probs: [4][8][3][vp8_coeff_prob_cnt]u8,
    y_mode_probs: [4]u8,
    uv_mode_probs: [3]u8,
    mv_probs: [2][vp8_mv_prob_cnt]u8,
    padding: [3]u8,

    pub const init: Vp8Entropy = std.mem.zeroes(Vp8Entropy);
};

pub const Vp8EntropyCoderState = extern struct {
    range: u8,
    value: u8,
    bit_count: u8,
    padding: u8,

    pub const init: Vp8EntropyCoderState = std.mem.zeroes(Vp8EntropyCoderState);
};

pub const Vp8FrameFlags = packed struct(u64) {
    key_frame: bool = false,
    experimental: bool = false,
    show_frame: bool = false,
    mb_no_skip_coeff: bool = false,
    sign_bias_golden: bool = false,
    sign_bias_alt: bool = false,
    _6: u58 = 0,
};

pub const Vp8Frame = extern struct {
    segment: Vp8Segment,
    lf: Vp8LoopFilter,
    quant: Vp8Quantization,
    entropy: Vp8Entropy,
    coder_state: Vp8EntropyCoderState,
    width: u16,
    height: u16,
    horizontal_scale: u8,
    vertical_scale: u8,
    version: u8,
    prob_skip_false: u8,
    prob_intra: u8,
    prob_last: u8,
    prob_gf: u8,
    num_dct_parts: u8,
    first_part_size: u32,
    first_part_header_bits: u32,
    dct_part_sizes: [8]u32,
    last_frame_ts: u64,
    golden_frame_ts: u64,
    alt_frame_ts: u64,
    flags: Vp8FrameFlags,

    pub const init: Vp8Frame = std.mem.zeroes(Vp8Frame);
};

pub const Mpeg2SeqFlags = packed struct(u8) {
    progressive: bool = false,
    _1: u7 = 0,
};

pub const Mpeg2Sequence = extern struct {
    horizontal_size: u16,
    vertical_size: u16,
    vbv_buffer_size: u32,
    profile_and_level_indication: u16,
    chroma_format: u8,
    flags: Mpeg2SeqFlags,

    pub const init: Mpeg2Sequence = std.mem.zeroes(Mpeg2Sequence);
};

pub const Mpeg2PicCodingType = enum(u8) {
    i = 1,
    p = 2,
    b = 3,
    d = 4,
    _,
};

pub const Mpeg2PicStructure = enum(u8) {
    top_field = 1,
    bottom_field = 2,
    frame = 3,
    _,
};

pub const Mpeg2PicFlags = packed struct(u32) {
    top_field_first: bool = false,
    frame_pred_dct: bool = false,
    concealment_mv: bool = false,
    q_scale_type: bool = false,
    intra_vlc: bool = false,
    alt_scan: bool = false,
    repeat_first: bool = false,
    progressive: bool = false,
    _8: u24 = 0,
};

pub const Mpeg2Picture = extern struct {
    backward_ref_ts: u64,
    forward_ref_ts: u64,
    flags: Mpeg2PicFlags,
    f_code: [2][2]u8,
    picture_coding_type: Mpeg2PicCodingType,
    picture_structure: Mpeg2PicStructure,
    intra_dc_precision: u8,
    reserved: [5]u8,

    pub const init: Mpeg2Picture = std.mem.zeroes(Mpeg2Picture);
};

pub const Mpeg2Quantisation = extern struct {
    intra_quantiser_matrix: [64]u8,
    non_intra_quantiser_matrix: [64]u8,
    chroma_intra_quantiser_matrix: [64]u8,
    chroma_non_intra_quantiser_matrix: [64]u8,

    pub const init: Mpeg2Quantisation = std.mem.zeroes(Mpeg2Quantisation);
};

pub const HevcSliceType = enum(u8) {
    b = 0,
    p = 1,
    i = 2,
    _,
};

pub const HevcSpsFlags = packed struct(u64) {
    separate_colour_plane: bool = false,
    scaling_list_enabled: bool = false,
    amp_enabled: bool = false,
    sample_adaptive_offset: bool = false,
    pcm_enabled: bool = false,
    pcm_loop_filter_disabled: bool = false,
    long_term_ref_pics_present: bool = false,
    sps_temporal_mvp_enabled: bool = false,
    strong_intra_smoothing_enabled: bool = false,
    _9: u55 = 0,
};

pub const HevcSps = extern struct {
    video_parameter_set_id: u8,
    seq_parameter_set_id: u8,
    pic_width_in_luma_samples: u16,
    pic_height_in_luma_samples: u16,
    bit_depth_luma_minus8: u8,
    bit_depth_chroma_minus8: u8,
    log2_max_pic_order_cnt_lsb_minus4: u8,
    sps_max_dec_pic_buffering_minus1: u8,
    sps_max_num_reorder_pics: u8,
    sps_max_latency_increase_plus1: u8,
    log2_min_luma_coding_block_size_minus3: u8,
    log2_diff_max_min_luma_coding_block_size: u8,
    log2_min_luma_transform_block_size_minus2: u8,
    log2_diff_max_min_luma_transform_block_size: u8,
    max_transform_hierarchy_depth_inter: u8,
    max_transform_hierarchy_depth_intra: u8,
    pcm_sample_bit_depth_luma_minus1: u8,
    pcm_sample_bit_depth_chroma_minus1: u8,
    log2_min_pcm_luma_coding_block_size_minus3: u8,
    log2_diff_max_min_pcm_luma_coding_block_size: u8,
    num_short_term_ref_pic_sets: u8,
    num_long_term_ref_pics_sps: u8,
    chroma_format_idc: u8,
    sps_max_sub_layers_minus1: u8,
    reserved: [6]u8,
    flags: HevcSpsFlags,

    pub const init: HevcSps = std.mem.zeroes(HevcSps);
};

pub const HevcPpsFlags = packed struct(u64) {
    dependent_slice_segment_enabled: bool = false,
    output_flag_present: bool = false,
    sign_data_hiding_enabled: bool = false,
    cabac_init_present: bool = false,
    constrained_intra_pred: bool = false,
    transform_skip_enabled: bool = false,
    cu_qp_delta_enabled: bool = false,
    pps_slice_chroma_qp_offsets_present: bool = false,
    weighted_pred: bool = false,
    weighted_bipred: bool = false,
    transquant_bypass_enabled: bool = false,
    tiles_enabled: bool = false,
    entropy_coding_sync_enabled: bool = false,
    loop_filter_across_tiles_enabled: bool = false,
    pps_loop_filter_across_slices_enabled: bool = false,
    deblocking_filter_override_enabled: bool = false,
    pps_disable_deblocking_filter: bool = false,
    lists_modification_present: bool = false,
    slice_segment_header_extension_present: bool = false,
    deblocking_filter_control_present: bool = false,
    uniform_spacing: bool = false,
    _21: u43 = 0,
};

pub const HevcPps = extern struct {
    pic_parameter_set_id: u8,
    num_extra_slice_header_bits: u8,
    num_ref_idx_l0_default_active_minus1: u8,
    num_ref_idx_l1_default_active_minus1: u8,
    init_qp_minus26: i8,
    diff_cu_qp_delta_depth: u8,
    pps_cb_qp_offset: i8,
    pps_cr_qp_offset: i8,
    num_tile_columns_minus1: u8,
    num_tile_rows_minus1: u8,
    column_width_minus1: [20]u8,
    row_height_minus1: [22]u8,
    pps_beta_offset_div2: i8,
    pps_tc_offset_div2: i8,
    log2_parallel_merge_level_minus2: u8,
    reserved: u8,
    flags: HevcPpsFlags,

    pub const init: HevcPps = std.mem.zeroes(HevcPps);
};

pub const HevcDpbEntryFlags = packed struct(u8) {
    long_term_reference: bool = false,
    _1: u7 = 0,
};

pub const HevcSeiPicStruct = enum(u8) {
    frame = 0,
    top_field = 1,
    bottom_field = 2,
    top_bottom = 3,
    bottom_top = 4,
    top_bottom_top = 5,
    bottom_top_bottom = 6,
    frame_doubling = 7,
    frame_tripling = 8,
    top_paired_previous_bottom = 9,
    bottom_paired_previous_top = 10,
    top_paired_next_bottom = 11,
    bottom_paired_next_top = 12,
    _,
};

pub const hevc_dpb_entries_num_max = 16;

pub const HevcDpbEntry = extern struct {
    timestamp: u64,
    flags: HevcDpbEntryFlags,
    field_pic: HevcSeiPicStruct,
    reserved: u16,
    pic_order_cnt_val: i32,

    pub const init: HevcDpbEntry = std.mem.zeroes(HevcDpbEntry);
};

pub const HevcPredWeightTable = extern struct {
    delta_luma_weight_l0: [hevc_dpb_entries_num_max]i8,
    luma_offset_l0: [hevc_dpb_entries_num_max]i8,
    delta_chroma_weight_l0: [hevc_dpb_entries_num_max][2]i8,
    chroma_offset_l0: [hevc_dpb_entries_num_max][2]i8,
    delta_luma_weight_l1: [hevc_dpb_entries_num_max]i8,
    luma_offset_l1: [hevc_dpb_entries_num_max]i8,
    delta_chroma_weight_l1: [hevc_dpb_entries_num_max][2]i8,
    chroma_offset_l1: [hevc_dpb_entries_num_max][2]i8,
    luma_log2_weight_denom: u8,
    delta_chroma_log2_weight_denom: i8,

    pub const init: HevcPredWeightTable = std.mem.zeroes(HevcPredWeightTable);
};

pub const HevcSliceParamsFlags = packed struct(u64) {
    slice_sao_luma: bool = false,
    slice_sao_chroma: bool = false,
    slice_temporal_mvp_enabled: bool = false,
    mvd_l1_zero: bool = false,
    cabac_init: bool = false,
    collocated_from_l0: bool = false,
    use_integer_mv: bool = false,
    slice_deblocking_filter_disabled: bool = false,
    slice_loop_filter_across_slices_enabled: bool = false,
    dependent_slice_segment: bool = false,
    _10: u54 = 0,
};

pub const HevcSliceParams = extern struct {
    bit_size: u32,
    data_byte_offset: u32,
    num_entry_point_offsets: u32,
    nal_unit_type: u8,
    nuh_temporal_id_plus1: u8,
    slice_type: HevcSliceType,
    colour_plane_id: u8,
    slice_pic_order_cnt: i32,
    num_ref_idx_l0_active_minus1: u8,
    num_ref_idx_l1_active_minus1: u8,
    collocated_ref_idx: u8,
    five_minus_max_num_merge_cand: u8,
    slice_qp_delta: i8,
    slice_cb_qp_offset: i8,
    slice_cr_qp_offset: i8,
    slice_act_y_qp_offset: i8,
    slice_act_cb_qp_offset: i8,
    slice_act_cr_qp_offset: i8,
    slice_beta_offset_div2: i8,
    slice_tc_offset_div2: i8,
    pic_struct: HevcSeiPicStruct,
    reserved0: [3]u8,
    slice_segment_addr: u32,
    ref_idx_l0: [hevc_dpb_entries_num_max]u8,
    ref_idx_l1: [hevc_dpb_entries_num_max]u8,
    short_term_ref_pic_set_size: u16,
    long_term_ref_pic_set_size: u16,
    pred_weight_table: HevcPredWeightTable,
    reserved1: [2]u8,
    flags: HevcSliceParamsFlags,

    pub const init: HevcSliceParams = std.mem.zeroes(HevcSliceParams);
};

pub const HevcDecodeParamFlags = packed struct(u64) {
    irap_pic: bool = false,
    idr_pic: bool = false,
    no_output_of_prior: bool = false,
    _3: u61 = 0,
};

pub const HevcDecodeParams = extern struct {
    pic_order_cnt_val: i32,
    short_term_ref_pic_set_size: u16,
    long_term_ref_pic_set_size: u16,
    num_active_dpb_entries: u8,
    num_poc_st_curr_before: u8,
    num_poc_st_curr_after: u8,
    num_poc_lt_curr: u8,
    poc_st_curr_before: [hevc_dpb_entries_num_max]u8,
    poc_st_curr_after: [hevc_dpb_entries_num_max]u8,
    poc_lt_curr: [hevc_dpb_entries_num_max]u8,
    num_delta_pocs_of_ref_rps_idx: u8,
    reserved: [3]u8,
    dpb: [hevc_dpb_entries_num_max]HevcDpbEntry,
    flags: HevcDecodeParamFlags,

    pub const init: HevcDecodeParams = std.mem.zeroes(HevcDecodeParams);
};

pub const HevcScalingMatrix = extern struct {
    scaling_list_4x4: [6][16]u8,
    scaling_list_8x8: [6][64]u8,
    scaling_list_16x16: [6][64]u8,
    scaling_list_32x32: [2][64]u8,
    scaling_list_dc_coef_16x16: [6]u8,
    scaling_list_dc_coef_32x32: [2]u8,

    pub const init: HevcScalingMatrix = std.mem.zeroes(HevcScalingMatrix);
};

pub const HevcExtSpsStRpsFlags = packed struct(u16) {
    inter_ref_pic_set_pred: bool = false,
    _1: u15 = 0,
};

pub const HevcExtSpsStRps = extern struct {
    delta_idx_minus1: u8,
    delta_rps_sign: u8,
    num_negative_pics: u8,
    num_positive_pics: u8,
    used_by_curr_pic: u32,
    use_delta_flag: u32,
    abs_delta_rps_minus1: u16,
    delta_poc_s0_minus1: [16]u16,
    delta_poc_s1_minus1: [16]u16,
    flags: HevcExtSpsStRpsFlags,

    pub const init: HevcExtSpsStRps = std.mem.zeroes(HevcExtSpsStRps);
};

pub const HevcExtSpsLtRpsFlags = packed struct(u16) {
    used_lt: bool = false,
    _1: u15 = 0,
};

pub const HevcExtSpsLtRps = extern struct {
    lt_ref_pic_poc_lsb_sps: u16,
    flags: HevcExtSpsLtRpsFlags,

    pub const init: HevcExtSpsLtRps = std.mem.zeroes(HevcExtSpsLtRps);
};

pub const Vp9LoopFilterFlags = packed struct(u8) {
    delta_enabled: bool = false,
    delta_update: bool = false,
    _2: u6 = 0,
};

pub const Vp9LoopFilter = extern struct {
    ref_deltas: [4]i8,
    mode_deltas: [2]i8,
    level: u8,
    sharpness: u8,
    flags: Vp9LoopFilterFlags,
    reserved: [7]u8,

    pub const init: Vp9LoopFilter = std.mem.zeroes(Vp9LoopFilter);
};

pub const Vp9Quantization = extern struct {
    base_q_idx: u8,
    delta_q_y_dc: i8,
    delta_q_uv_dc: i8,
    delta_q_uv_ac: i8,
    reserved: [4]u8,

    pub const init: Vp9Quantization = std.mem.zeroes(Vp9Quantization);
};

pub const Vp9SegmentationFlags = packed struct(u8) {
    enabled: bool = false,
    update_map: bool = false,
    temporal_update: bool = false,
    update_data: bool = false,
    abs_or_delta_update: bool = false,
    _5: u3 = 0,
};

pub const Vp9SegLvl = enum(u8) {
    alt_q = 0,
    alt_l = 1,
    ref_frame = 2,
    skip = 3,
    _,
};

pub const vp9_seg_lvl_max = 4;

pub const Vp9SegmentFeatures = packed struct(u8) {
    alt_q: bool = false,
    alt_l: bool = false,
    ref_frame: bool = false,
    skip: bool = false,
    _4: u4 = 0,
};

pub const Vp9Segmentation = extern struct {
    feature_data: [8][vp9_seg_lvl_max]i16,
    feature_enabled: [8]Vp9SegmentFeatures,
    tree_probs: [7]u8,
    pred_probs: [3]u8,
    flags: Vp9SegmentationFlags,
    reserved: [5]u8,

    pub const init: Vp9Segmentation = std.mem.zeroes(Vp9Segmentation);
};

pub const Vp9FrameFlags = packed struct(u32) {
    key_frame: bool = false,
    show_frame: bool = false,
    error_resilient: bool = false,
    intra_only: bool = false,
    allow_high_prec_mv: bool = false,
    refresh_frame_ctx: bool = false,
    parallel_dec_mode: bool = false,
    x_subsampling: bool = false,
    y_subsampling: bool = false,
    color_range_full_swing: bool = false,
    _10: u22 = 0,
};

pub const Vp9SignBias = packed struct(u8) {
    last: bool = false,
    golden: bool = false,
    alt: bool = false,
    _3: u5 = 0,
};

pub const Vp9ResetFrameCtx = enum(u8) {
    none = 0,
    spec = 1,
    all = 2,
    _,
};

pub const Vp9InterpFilter = enum(u8) {
    eighttap = 0,
    eighttap_smooth = 1,
    eighttap_sharp = 2,
    bilinear = 3,
    switchable = 4,
    _,
};

pub const Vp9ReferenceMode = enum(u8) {
    single_reference = 0,
    compound_reference = 1,
    select = 2,
    _,
};

pub const vp9_profile_max = 3;

pub const Vp9Frame = extern struct {
    lf: Vp9LoopFilter,
    quant: Vp9Quantization,
    seg: Vp9Segmentation,
    flags: Vp9FrameFlags,
    compressed_header_size: u16,
    uncompressed_header_size: u16,
    frame_width_minus_1: u16,
    frame_height_minus_1: u16,
    render_width_minus_1: u16,
    render_height_minus_1: u16,
    last_frame_ts: u64,
    golden_frame_ts: u64,
    alt_frame_ts: u64,
    ref_frame_sign_bias: Vp9SignBias,
    reset_frame_context: Vp9ResetFrameCtx,
    frame_context_idx: u8,
    profile: u8,
    bit_depth: u8,
    interpolation_filter: Vp9InterpFilter,
    tile_cols_log2: u8,
    tile_rows_log2: u8,
    reference_mode: Vp9ReferenceMode,
    reserved: [7]u8,

    pub const init: Vp9Frame = std.mem.zeroes(Vp9Frame);
};

pub const vp9_num_frame_ctx = 4;

pub const Vp9MvProbs = extern struct {
    joint: [3]u8,
    sign: [2]u8,
    classes: [2][10]u8,
    class0_bit: [2]u8,
    bits: [2][10]u8,
    class0_fr: [2][2][3]u8,
    fr: [2][3]u8,
    class0_hp: [2]u8,
    hp: [2]u8,

    pub const init: Vp9MvProbs = std.mem.zeroes(Vp9MvProbs);
};

pub const Vp9TxMode = enum(u8) {
    only_4x4 = 0,
    allow_8x8 = 1,
    allow_16x16 = 2,
    allow_32x32 = 3,
    select = 4,
    _,
};

pub const Vp9CompressedHdr = extern struct {
    tx_mode: Vp9TxMode,
    tx8: [2][1]u8,
    tx16: [2][2]u8,
    tx32: [2][3]u8,
    coef: [4][2][2][6][6][3]u8,
    skip: [3]u8,
    inter_mode: [7][3]u8,
    interp_filter: [4][2]u8,
    is_inter: [4]u8,
    comp_mode: [5]u8,
    single_ref: [5][2]u8,
    comp_ref: [5]u8,
    y_mode: [4][9]u8,
    uv_mode: [10][9]u8,
    partition: [16][3]u8,
    mv: Vp9MvProbs,

    pub const init: Vp9CompressedHdr = std.mem.zeroes(Vp9CompressedHdr);
};

pub const av1_total_refs_per_frame = 8;
pub const av1_cdef_max = 8;
pub const av1_num_planes_max = 3;
pub const av1_max_segments = 8;
pub const av1_max_operating_points = 1 << 5;
pub const av1_refs_per_frame = 7;
pub const av1_max_num_y_points = 1 << 4;
pub const av1_max_num_cb_points = 1 << 4;
pub const av1_max_num_cr_points = 1 << 4;
pub const av1_ar_coeffs_size = 25;
pub const av1_max_num_planes = 3;
pub const av1_max_tile_cols = 64;
pub const av1_max_tile_rows = 64;
pub const av1_max_tile_count = 512;

pub const Av1SequenceFlags = packed struct(u32) {
    still_picture: bool = false,
    use_128x128_superblock: bool = false,
    enable_filter_intra: bool = false,
    enable_intra_edge_filter: bool = false,
    enable_interintra_compound: bool = false,
    enable_masked_compound: bool = false,
    enable_warped_motion: bool = false,
    enable_dual_filter: bool = false,
    enable_order_hint: bool = false,
    enable_jnt_comp: bool = false,
    enable_ref_frame_mvs: bool = false,
    enable_superres: bool = false,
    enable_cdef: bool = false,
    enable_restoration: bool = false,
    mono_chrome: bool = false,
    color_range: bool = false,
    subsampling_x: bool = false,
    subsampling_y: bool = false,
    film_grain_params_present: bool = false,
    separate_uv_delta_q: bool = false,
    _20: u12 = 0,
};

pub const Av1Sequence = extern struct {
    flags: Av1SequenceFlags,
    seq_profile: u8,
    order_hint_bits: u8,
    bit_depth: u8,
    reserved: u8,
    max_frame_width_minus_1: u16,
    max_frame_height_minus_1: u16,

    pub const init: Av1Sequence = std.mem.zeroes(Av1Sequence);
};

pub const Av1TileGroupEntry = extern struct {
    tile_offset: u32,
    tile_size: u32,
    tile_row: u32,
    tile_col: u32,

    pub const init: Av1TileGroupEntry = std.mem.zeroes(Av1TileGroupEntry);
};

pub const Av1GlobalMotionFlags = packed struct(u8) {
    is_global: bool = false,
    is_rot_zoom: bool = false,
    is_translation: bool = false,
    _3: u5 = 0,
};

pub const Av1GlobalMotion = extern struct {
    flags: [av1_total_refs_per_frame]Av1GlobalMotionFlags,
    type: [av1_total_refs_per_frame]Av1WarpModel,
    params: [av1_total_refs_per_frame][6]i32,
    invalid: u8,
    reserved: [3]u8,

    pub const init: Av1GlobalMotion = std.mem.zeroes(Av1GlobalMotion);

    pub fn isInvalid(global_motion: *const Av1GlobalMotion, ref: Av1ReferenceFrame) bool {
        const shift: u3 = @intCast(@backingInt(ref));
        const one: u8 = 1;
        return global_motion.invalid & (one << shift) != 0;
    }
};

pub const Av1LoopRestorationFlags = packed struct(u8) {
    uses_lr: bool = false,
    uses_chroma_lr: bool = false,
    _2: u6 = 0,
};

pub const Av1LoopRestoration = extern struct {
    flags: Av1LoopRestorationFlags,
    lr_unit_shift: u8,
    lr_uv_shift: u8,
    reserved: u8,
    frame_restoration_type: [av1_num_planes_max]Av1FrameRestorationType,
    loop_restoration_size: [av1_max_num_planes]u32,

    pub const init: Av1LoopRestoration = std.mem.zeroes(Av1LoopRestoration);
};

pub const Av1Cdef = extern struct {
    damping_minus_3: u8,
    bits: u8,
    y_pri_strength: [av1_cdef_max]u8,
    y_sec_strength: [av1_cdef_max]u8,
    uv_pri_strength: [av1_cdef_max]u8,
    uv_sec_strength: [av1_cdef_max]u8,

    pub const init: Av1Cdef = std.mem.zeroes(Av1Cdef);
};

pub const Av1SegmentationFlags = packed struct(u8) {
    enabled: bool = false,
    update_map: bool = false,
    temporal_update: bool = false,
    update_data: bool = false,
    seg_id_pre_skip: bool = false,
    _5: u3 = 0,
};

pub const av1_seg_lvl_max = 8;

pub const Av1Segmentation = extern struct {
    flags: Av1SegmentationFlags,
    last_active_seg_id: u8,
    feature_enabled: [av1_max_segments]u8,
    feature_data: [av1_max_segments][av1_seg_lvl_max]i16,

    pub const init: Av1Segmentation = std.mem.zeroes(Av1Segmentation);

    pub fn featureEnabled(segmentation: *const Av1Segmentation, segment: u3, feature: Av1SegmentFeature) bool {
        const shift: u3 = @intCast(@backingInt(feature));
        const one: u8 = 1;
        return segmentation.feature_enabled[segment] & (one << shift) != 0;
    }
};

pub const Av1LoopFilterFlags = packed struct(u8) {
    delta_enabled: bool = false,
    delta_update: bool = false,
    delta_lf_present: bool = false,
    delta_lf_multi: bool = false,
    _4: u4 = 0,
};

pub const Av1LoopFilter = extern struct {
    flags: Av1LoopFilterFlags,
    level: [4]u8,
    sharpness: u8,
    ref_deltas: [av1_total_refs_per_frame]i8,
    mode_deltas: [2]i8,
    delta_lf_res: u8,

    pub const init: Av1LoopFilter = std.mem.zeroes(Av1LoopFilter);
};

pub const Av1QuantizationFlags = packed struct(u8) {
    diff_uv_delta: bool = false,
    using_qmatrix: bool = false,
    delta_q_present: bool = false,
    _3: u5 = 0,
};

pub const Av1Quantization = extern struct {
    flags: Av1QuantizationFlags,
    base_q_idx: u8,
    delta_q_y_dc: i8,
    delta_q_u_dc: i8,
    delta_q_u_ac: i8,
    delta_q_v_dc: i8,
    delta_q_v_ac: i8,
    qm_y: u8,
    qm_u: u8,
    qm_v: u8,
    delta_q_res: u8,

    pub const init: Av1Quantization = std.mem.zeroes(Av1Quantization);
};

pub const Av1TileInfoFlags = packed struct(u8) {
    uniform_tile_spacing: bool = false,
    _1: u7 = 0,
};

pub const Av1TileInfo = extern struct {
    flags: Av1TileInfoFlags,
    context_update_tile_id: u8,
    tile_cols: u8,
    tile_rows: u8,
    mi_col_starts: [av1_max_tile_cols + 1]u32,
    mi_row_starts: [av1_max_tile_rows + 1]u32,
    width_in_sbs_minus_1: [av1_max_tile_cols]u32,
    height_in_sbs_minus_1: [av1_max_tile_rows]u32,
    tile_size_bytes: u8,
    reserved: [3]u8,

    pub const init: Av1TileInfo = std.mem.zeroes(Av1TileInfo);
};

pub const Av1FrameFlags = packed struct(u32) {
    show_frame: bool = false,
    showable_frame: bool = false,
    error_resilient_mode: bool = false,
    disable_cdf_update: bool = false,
    allow_screen_content_tools: bool = false,
    force_integer_mv: bool = false,
    allow_intrabc: bool = false,
    use_superres: bool = false,
    allow_high_precision_mv: bool = false,
    is_motion_mode_switchable: bool = false,
    use_ref_frame_mvs: bool = false,
    disable_frame_end_update_cdf: bool = false,
    allow_warped_motion: bool = false,
    reference_select: bool = false,
    reduced_tx_set: bool = false,
    skip_mode_allowed: bool = false,
    skip_mode_present: bool = false,
    frame_size_override: bool = false,
    buffer_removal_time_present: bool = false,
    frame_refs_short_signaling: bool = false,
    _20: u12 = 0,
};

pub const Av1Frame = extern struct {
    tile_info: Av1TileInfo,
    quantization: Av1Quantization,
    superres_denom: u8,
    segmentation: Av1Segmentation,
    loop_filter: Av1LoopFilter,
    cdef: Av1Cdef,
    skip_mode_frame: [2]u8,
    primary_ref_frame: u8,
    loop_restoration: Av1LoopRestoration,
    global_motion: Av1GlobalMotion,
    flags: Av1FrameFlags,
    frame_type: Av1FrameType,
    order_hint: u32,
    upscaled_width: u32,
    interpolation_filter: Av1InterpolationFilter,
    tx_mode: Av1TxMode,
    frame_width_minus_1: u32,
    frame_height_minus_1: u32,
    render_width_minus_1: u16,
    render_height_minus_1: u16,
    current_frame_id: u32,
    buffer_removal_time: [av1_max_operating_points]u32,
    reserved: [4]u8,
    order_hints: [av1_total_refs_per_frame]u32,
    reference_frame_ts: [av1_total_refs_per_frame]u64,
    ref_frame_idx: [av1_refs_per_frame]i8,
    refresh_frame_flags: u8,

    pub const init: Av1Frame = std.mem.zeroes(Av1Frame);
};

pub const Av1FilmGrainFlags = packed struct(u8) {
    apply_grain: bool = false,
    update_grain: bool = false,
    chroma_scaling_from_luma: bool = false,
    overlap: bool = false,
    clip_to_restricted_range: bool = false,
    _5: u3 = 0,
};

pub const Av1FilmGrain = extern struct {
    flags: Av1FilmGrainFlags,
    cr_mult: u8,
    grain_seed: u16,
    film_grain_params_ref_idx: u8,
    num_y_points: u8,
    point_y_value: [av1_max_num_y_points]u8,
    point_y_scaling: [av1_max_num_y_points]u8,
    num_cb_points: u8,
    point_cb_value: [av1_max_num_cb_points]u8,
    point_cb_scaling: [av1_max_num_cb_points]u8,
    num_cr_points: u8,
    point_cr_value: [av1_max_num_cr_points]u8,
    point_cr_scaling: [av1_max_num_cr_points]u8,
    grain_scaling_minus_8: u8,
    ar_coeff_lag: u8,
    ar_coeffs_y_plus_128: [av1_ar_coeffs_size]u8,
    ar_coeffs_cb_plus_128: [av1_ar_coeffs_size]u8,
    ar_coeffs_cr_plus_128: [av1_ar_coeffs_size]u8,
    ar_coeff_shift_minus_6: u8,
    grain_scale_shift: u8,
    cb_mult: u8,
    cb_luma_mult: u8,
    cr_luma_mult: u8,
    cb_offset: u16,
    cr_offset: u16,
    reserved: [4]u8,

    pub const init: Av1FilmGrain = std.mem.zeroes(Av1FilmGrain);
};

pub const Hdr10CllInfo = extern struct {
    max_content_light_level: u16,
    max_pic_average_light_level: u16,

    pub const init: Hdr10CllInfo = std.mem.zeroes(Hdr10CllInfo);
};

pub const hdr10_mastering_primaries_x_low = 5;
pub const hdr10_mastering_primaries_x_high = 37000;
pub const hdr10_mastering_primaries_y_low = 5;
pub const hdr10_mastering_primaries_y_high = 42000;
pub const hdr10_mastering_white_point_x_low = 5;
pub const hdr10_mastering_white_point_x_high = 37000;
pub const hdr10_mastering_white_point_y_low = 5;
pub const hdr10_mastering_white_point_y_high = 42000;
pub const hdr10_mastering_max_luma_low = 50000;
pub const hdr10_mastering_max_luma_high = 100000000;
pub const hdr10_mastering_min_luma_low = 1;
pub const hdr10_mastering_min_luma_high = 50000;

pub const Hdr10MasteringDisplay = extern struct {
    display_primaries_x: [3]u16,
    display_primaries_y: [3]u16,
    white_point_x: u16,
    white_point_y: u16,
    max_display_mastering_luminance: u32,
    min_display_mastering_luminance: u32,

    pub const init: Hdr10MasteringDisplay = std.mem.zeroes(Hdr10MasteringDisplay);
};

pub const Av1WarpModel = enum(u32) {
    identity = 0,
    translation = 1,
    rotzoom = 2,
    affine = 3,
    _,
};

pub const Av1ReferenceFrame = enum(u32) {
    intra_frame = 0,
    last_frame = 1,
    last2_frame = 2,
    last3_frame = 3,
    golden_frame = 4,
    bwdref_frame = 5,
    altref2_frame = 6,
    altref_frame = 7,
    _,
};

pub const Av1FrameRestorationType = enum(u32) {
    none = 0,
    wiener = 1,
    sgrproj = 2,
    switchable = 3,
    _,
};

pub const Av1SegmentFeature = enum(u32) {
    alt_q = 0,
    alt_lf_y_v = 1,
    ref_frame = 5,
    ref_skip = 6,
    ref_globalmv = 7,
    max = 8,
    _,
};

pub const Av1FrameType = enum(u32) {
    key_frame = 0,
    inter_frame = 1,
    intra_only_frame = 2,
    switch_frame = 3,
    _,
};

pub const Av1InterpolationFilter = enum(u32) {
    eighttap = 0,
    eighttap_smooth = 1,
    eighttap_sharp = 2,
    bilinear = 3,
    switchable = 4,
    _,
};

pub const Av1TxMode = enum(u32) {
    only_4x4 = 0,
    largest = 1,
    select = 2,
    _,
};
