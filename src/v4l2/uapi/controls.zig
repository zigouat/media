pub const LockFlags = packed struct(u32) {
    exposure: bool = false,
    white_balance: bool = false,
    focus: bool = false,
    _3: u29 = 0,
};

pub const AutoFocusStatus = packed struct(u32) {
    busy: bool = false,
    reached: bool = false,
    failed: bool = false,
    _3: u29 = 0,

    pub const idle: AutoFocusStatus = .{};
};

pub const CameraOrientation = enum(i32) {
    front = 0,
    back = 1,
    external = 2,
    _,
};

pub const FlashFault = packed struct(u32) {
    over_voltage: bool = false,
    timeout: bool = false,
    over_temperature: bool = false,
    short_circuit: bool = false,
    over_current: bool = false,
    indicator: bool = false,
    under_voltage: bool = false,
    input_voltage: bool = false,
    led_over_temperature: bool = false,
    _9: u23 = 0,
};

pub const JpegActiveMarker = packed struct(u32) {
    app0: bool = false,
    app1: bool = false,
    _2: u14 = 0,
    com: bool = false,
    dqt: bool = false,
    dht: bool = false,
    _19: u13 = 0,
};

pub const CtrlClass = enum(u32) {
    user = 0x00980000,
    codec = 0x00990000,
    camera = 0x009a0000,
    fm_tx = 0x009b0000,
    flash = 0x009c0000,
    jpeg = 0x009d0000,
    image_source = 0x009e0000,
    image_proc = 0x009f0000,
    dv = 0x00a00000,
    fm_rx = 0x00a10000,
    rf_tuner = 0x00a20000,
    detect = 0x00a30000,
    codec_stateless = 0x00a40000,
    colorimetry = 0x00a50000,
    _,

    pub const mpeg: CtrlClass = .codec;
};

pub const CidBase = struct {
    pub const user: u32 = 0x00980900;
    pub const user_meye: u32 = 0x00981900;
    pub const user_bttv: u32 = 0x00981910;
    pub const user_s2255: u32 = 0x00981930;
    pub const user_si476x: u32 = 0x00981940;
    pub const user_ti_vpe: u32 = 0x00981950;
    pub const user_saa7134: u32 = 0x00981960;
    pub const user_adv7180: u32 = 0x00981970;
    pub const user_tc358743: u32 = 0x00981980;
    pub const user_max217x: u32 = 0x00981990;
    pub const user_imx: u32 = 0x009819b0;
    pub const user_atmel_isc: u32 = 0x009819c0;
    pub const user_coda: u32 = 0x009819e0;
    pub const user_ccs: u32 = 0x009819f0;
    pub const user_allegro: u32 = 0x00981a70;
    pub const user_isl7998x: u32 = 0x00981a80;
    pub const user_dw100: u32 = 0x00981a90;
    pub const user_aspeed: u32 = 0x00981aa0;
    pub const user_npcm: u32 = 0x00981ab0;
    pub const user_thp7312: u32 = 0x00981ac0;
    pub const user_uvc: u32 = 0x00981ae0;
    pub const user_rkisp1: u32 = 0x00981b20;
    pub const user_mali_c55: u32 = 0x00981b30;
    pub const codec: u32 = 0x00990900;
    pub const codec_cx2341x: u32 = 0x00991000;
    pub const codec_mfc51: u32 = 0x00991100;
    pub const camera: u32 = 0x009a0900;
    pub const fm_tx: u32 = 0x009b0900;
    pub const flash: u32 = 0x009c0900;
    pub const jpeg: u32 = 0x009d0900;
    pub const image_source: u32 = 0x009e0900;
    pub const image_proc: u32 = 0x009f0900;
    pub const dv: u32 = 0x00a00900;
    pub const fm_rx: u32 = 0x00a10900;
    pub const rf_tuner: u32 = 0x00a20900;
    pub const detect: u32 = 0x00a30900;
    pub const codec_stateless: u32 = 0x00a40900;
    pub const colorimetry: u32 = 0x00a50900;
    pub const mpeg = codec;
    pub const mpeg_cx2341x = codec_cx2341x;
    pub const mpeg_mfc51 = codec_mfc51;
    pub const private: u32 = 0x08000000;
};

pub const Cid = enum(u32) {
    user_class = 0x00980001,
    brightness = CidBase.user + 0,
    contrast = CidBase.user + 1,
    saturation = CidBase.user + 2,
    hue = CidBase.user + 3,
    audio_volume = CidBase.user + 5,
    audio_balance = CidBase.user + 6,
    audio_bass = CidBase.user + 7,
    audio_treble = CidBase.user + 8,
    audio_mute = CidBase.user + 9,
    audio_loudness = CidBase.user + 10,
    black_level = CidBase.user + 11,
    auto_white_balance = CidBase.user + 12,
    do_white_balance = CidBase.user + 13,
    red_balance = CidBase.user + 14,
    blue_balance = CidBase.user + 15,
    gamma = CidBase.user + 16,
    exposure = CidBase.user + 17,
    autogain = CidBase.user + 18,
    gain = CidBase.user + 19,
    hflip = CidBase.user + 20,
    vflip = CidBase.user + 21,
    power_line_frequency = CidBase.user + 24,
    hue_auto = CidBase.user + 25,
    white_balance_temperature = CidBase.user + 26,
    sharpness = CidBase.user + 27,
    backlight_compensation = CidBase.user + 28,
    chroma_agc = CidBase.user + 29,
    color_killer = CidBase.user + 30,
    colorfx = CidBase.user + 31,
    autobrightness = CidBase.user + 32,
    band_stop_filter = CidBase.user + 33,
    rotate = CidBase.user + 34,
    bg_color = CidBase.user + 35,
    chroma_gain = CidBase.user + 36,
    illuminators_1 = CidBase.user + 37,
    illuminators_2 = CidBase.user + 38,
    min_buffers_for_capture = CidBase.user + 39,
    min_buffers_for_output = CidBase.user + 40,
    alpha_component = CidBase.user + 41,
    colorfx_cbcr = CidBase.user + 42,
    colorfx_rgb = CidBase.user + 43,
    codec_class = 0x00990001,
    mpeg_stream_type = CidBase.codec + 0,
    mpeg_stream_pid_pmt = CidBase.codec + 1,
    mpeg_stream_pid_audio = CidBase.codec + 2,
    mpeg_stream_pid_video = CidBase.codec + 3,
    mpeg_stream_pid_pcr = CidBase.codec + 4,
    mpeg_stream_pes_id_audio = CidBase.codec + 5,
    mpeg_stream_pes_id_video = CidBase.codec + 6,
    mpeg_stream_vbi_fmt = CidBase.codec + 7,
    mpeg_audio_sampling_freq = CidBase.codec + 100,
    mpeg_audio_encoding = CidBase.codec + 101,
    mpeg_audio_l1_bitrate = CidBase.codec + 102,
    mpeg_audio_l2_bitrate = CidBase.codec + 103,
    mpeg_audio_l3_bitrate = CidBase.codec + 104,
    mpeg_audio_mode = CidBase.codec + 105,
    mpeg_audio_mode_extension = CidBase.codec + 106,
    mpeg_audio_emphasis = CidBase.codec + 107,
    mpeg_audio_crc = CidBase.codec + 108,
    mpeg_audio_mute = CidBase.codec + 109,
    mpeg_audio_aac_bitrate = CidBase.codec + 110,
    mpeg_audio_ac3_bitrate = CidBase.codec + 111,
    mpeg_audio_dec_playback = CidBase.codec + 112,
    mpeg_audio_dec_multilingual_playback = CidBase.codec + 113,
    mpeg_video_encoding = CidBase.codec + 200,
    mpeg_video_aspect = CidBase.codec + 201,
    mpeg_video_b_frames = CidBase.codec + 202,
    mpeg_video_gop_size = CidBase.codec + 203,
    mpeg_video_gop_closure = CidBase.codec + 204,
    mpeg_video_pulldown = CidBase.codec + 205,
    mpeg_video_bitrate_mode = CidBase.codec + 206,
    mpeg_video_bitrate = CidBase.codec + 207,
    mpeg_video_bitrate_peak = CidBase.codec + 208,
    mpeg_video_temporal_decimation = CidBase.codec + 209,
    mpeg_video_mute = CidBase.codec + 210,
    mpeg_video_mute_yuv = CidBase.codec + 211,
    mpeg_video_decoder_slice_interface = CidBase.codec + 212,
    mpeg_video_decoder_mpeg4_deblock_filter = CidBase.codec + 213,
    mpeg_video_cyclic_intra_refresh_mb = CidBase.codec + 214,
    mpeg_video_frame_rc_enable = CidBase.codec + 215,
    mpeg_video_header_mode = CidBase.codec + 216,
    mpeg_video_max_ref_pic = CidBase.codec + 217,
    mpeg_video_mb_rc_enable = CidBase.codec + 218,
    mpeg_video_multi_slice_max_bytes = CidBase.codec + 219,
    mpeg_video_multi_slice_max_mb = CidBase.codec + 220,
    mpeg_video_multi_slice_mode = CidBase.codec + 221,
    mpeg_video_vbv_size = CidBase.codec + 222,
    mpeg_video_dec_pts = CidBase.codec + 223,
    mpeg_video_dec_frame = CidBase.codec + 224,
    mpeg_video_vbv_delay = CidBase.codec + 225,
    mpeg_video_repeat_seq_header = CidBase.codec + 226,
    mpeg_video_mv_h_search_range = CidBase.codec + 227,
    mpeg_video_mv_v_search_range = CidBase.codec + 228,
    mpeg_video_force_key_frame = CidBase.codec + 229,
    mpeg_video_baselayer_priority_id = CidBase.codec + 230,
    mpeg_video_au_delimiter = CidBase.codec + 231,
    mpeg_video_ltr_count = CidBase.codec + 232,
    mpeg_video_frame_ltr_index = CidBase.codec + 233,
    mpeg_video_use_ltr_frames = CidBase.codec + 234,
    mpeg_video_dec_conceal_color = CidBase.codec + 235,
    mpeg_video_intra_refresh_period = CidBase.codec + 236,
    mpeg_video_intra_refresh_period_type = CidBase.codec + 237,
    mpeg_video_background_detection = CidBase.codec + 238,
    mpeg_video_mpeg2_level = CidBase.codec + 270,
    mpeg_video_mpeg2_profile = CidBase.codec + 271,
    fwht_i_frame_qp = CidBase.codec + 290,
    fwht_p_frame_qp = CidBase.codec + 291,
    mpeg_video_h263_i_frame_qp = CidBase.codec + 300,
    mpeg_video_h263_p_frame_qp = CidBase.codec + 301,
    mpeg_video_h263_b_frame_qp = CidBase.codec + 302,
    mpeg_video_h263_min_qp = CidBase.codec + 303,
    mpeg_video_h263_max_qp = CidBase.codec + 304,
    mpeg_video_h264_i_frame_qp = CidBase.codec + 350,
    mpeg_video_h264_p_frame_qp = CidBase.codec + 351,
    mpeg_video_h264_b_frame_qp = CidBase.codec + 352,
    mpeg_video_h264_min_qp = CidBase.codec + 353,
    mpeg_video_h264_max_qp = CidBase.codec + 354,
    mpeg_video_h264_8x8_transform = CidBase.codec + 355,
    mpeg_video_h264_cpb_size = CidBase.codec + 356,
    mpeg_video_h264_entropy_mode = CidBase.codec + 357,
    mpeg_video_h264_i_period = CidBase.codec + 358,
    mpeg_video_h264_level = CidBase.codec + 359,
    mpeg_video_h264_loop_filter_alpha = CidBase.codec + 360,
    mpeg_video_h264_loop_filter_beta = CidBase.codec + 361,
    mpeg_video_h264_loop_filter_mode = CidBase.codec + 362,
    mpeg_video_h264_profile = CidBase.codec + 363,
    mpeg_video_h264_vui_ext_sar_height = CidBase.codec + 364,
    mpeg_video_h264_vui_ext_sar_width = CidBase.codec + 365,
    mpeg_video_h264_vui_sar_enable = CidBase.codec + 366,
    mpeg_video_h264_vui_sar_idc = CidBase.codec + 367,
    mpeg_video_h264_sei_frame_packing = CidBase.codec + 368,
    mpeg_video_h264_sei_fp_current_frame_0 = CidBase.codec + 369,
    mpeg_video_h264_sei_fp_arrangement_type = CidBase.codec + 370,
    mpeg_video_h264_fmo = CidBase.codec + 371,
    mpeg_video_h264_fmo_map_type = CidBase.codec + 372,
    mpeg_video_h264_fmo_slice_group = CidBase.codec + 373,
    mpeg_video_h264_fmo_change_direction = CidBase.codec + 374,
    mpeg_video_h264_fmo_change_rate = CidBase.codec + 375,
    mpeg_video_h264_fmo_run_length = CidBase.codec + 376,
    mpeg_video_h264_aso = CidBase.codec + 377,
    mpeg_video_h264_aso_slice_order = CidBase.codec + 378,
    mpeg_video_h264_hierarchical_coding = CidBase.codec + 379,
    mpeg_video_h264_hierarchical_coding_type = CidBase.codec + 380,
    mpeg_video_h264_hierarchical_coding_layer = CidBase.codec + 381,
    mpeg_video_h264_hierarchical_coding_layer_qp = CidBase.codec + 382,
    mpeg_video_h264_constrained_intra_prediction = CidBase.codec + 383,
    mpeg_video_h264_chroma_qp_index_offset = CidBase.codec + 384,
    mpeg_video_h264_i_frame_min_qp = CidBase.codec + 385,
    mpeg_video_h264_i_frame_max_qp = CidBase.codec + 386,
    mpeg_video_h264_p_frame_min_qp = CidBase.codec + 387,
    mpeg_video_h264_p_frame_max_qp = CidBase.codec + 388,
    mpeg_video_h264_b_frame_min_qp = CidBase.codec + 389,
    mpeg_video_h264_b_frame_max_qp = CidBase.codec + 390,
    mpeg_video_h264_hier_coding_l0_br = CidBase.codec + 391,
    mpeg_video_h264_hier_coding_l1_br = CidBase.codec + 392,
    mpeg_video_h264_hier_coding_l2_br = CidBase.codec + 393,
    mpeg_video_h264_hier_coding_l3_br = CidBase.codec + 394,
    mpeg_video_h264_hier_coding_l4_br = CidBase.codec + 395,
    mpeg_video_h264_hier_coding_l5_br = CidBase.codec + 396,
    mpeg_video_h264_hier_coding_l6_br = CidBase.codec + 397,
    mpeg_video_mpeg4_i_frame_qp = CidBase.codec + 400,
    mpeg_video_mpeg4_p_frame_qp = CidBase.codec + 401,
    mpeg_video_mpeg4_b_frame_qp = CidBase.codec + 402,
    mpeg_video_mpeg4_min_qp = CidBase.codec + 403,
    mpeg_video_mpeg4_max_qp = CidBase.codec + 404,
    mpeg_video_mpeg4_level = CidBase.codec + 405,
    mpeg_video_mpeg4_profile = CidBase.codec + 406,
    mpeg_video_mpeg4_qpel = CidBase.codec + 407,
    mpeg_video_vpx_num_partitions = CidBase.codec + 500,
    mpeg_video_vpx_imd_disable_4x4 = CidBase.codec + 501,
    mpeg_video_vpx_num_ref_frames = CidBase.codec + 502,
    mpeg_video_vpx_filter_level = CidBase.codec + 503,
    mpeg_video_vpx_filter_sharpness = CidBase.codec + 504,
    mpeg_video_vpx_golden_frame_ref_period = CidBase.codec + 505,
    mpeg_video_vpx_golden_frame_sel = CidBase.codec + 506,
    mpeg_video_vpx_min_qp = CidBase.codec + 507,
    mpeg_video_vpx_max_qp = CidBase.codec + 508,
    mpeg_video_vpx_i_frame_qp = CidBase.codec + 509,
    mpeg_video_vpx_p_frame_qp = CidBase.codec + 510,
    mpeg_video_vp8_profile = CidBase.codec + 511,
    mpeg_video_vp9_profile = CidBase.codec + 512,
    mpeg_video_vp9_level = CidBase.codec + 513,
    mpeg_video_hevc_min_qp = CidBase.codec + 600,
    mpeg_video_hevc_max_qp = CidBase.codec + 601,
    mpeg_video_hevc_i_frame_qp = CidBase.codec + 602,
    mpeg_video_hevc_p_frame_qp = CidBase.codec + 603,
    mpeg_video_hevc_b_frame_qp = CidBase.codec + 604,
    mpeg_video_hevc_hier_qp = CidBase.codec + 605,
    mpeg_video_hevc_hier_coding_type = CidBase.codec + 606,
    mpeg_video_hevc_hier_coding_layer = CidBase.codec + 607,
    mpeg_video_hevc_hier_coding_l0_qp = CidBase.codec + 608,
    mpeg_video_hevc_hier_coding_l1_qp = CidBase.codec + 609,
    mpeg_video_hevc_hier_coding_l2_qp = CidBase.codec + 610,
    mpeg_video_hevc_hier_coding_l3_qp = CidBase.codec + 611,
    mpeg_video_hevc_hier_coding_l4_qp = CidBase.codec + 612,
    mpeg_video_hevc_hier_coding_l5_qp = CidBase.codec + 613,
    mpeg_video_hevc_hier_coding_l6_qp = CidBase.codec + 614,
    mpeg_video_hevc_profile = CidBase.codec + 615,
    mpeg_video_hevc_level = CidBase.codec + 616,
    mpeg_video_hevc_frame_rate_resolution = CidBase.codec + 617,
    mpeg_video_hevc_tier = CidBase.codec + 618,
    mpeg_video_hevc_max_partition_depth = CidBase.codec + 619,
    mpeg_video_hevc_loop_filter_mode = CidBase.codec + 620,
    mpeg_video_hevc_lf_beta_offset_div2 = CidBase.codec + 621,
    mpeg_video_hevc_lf_tc_offset_div2 = CidBase.codec + 622,
    mpeg_video_hevc_refresh_type = CidBase.codec + 623,
    mpeg_video_hevc_refresh_period = CidBase.codec + 624,
    mpeg_video_hevc_lossless_cu = CidBase.codec + 625,
    mpeg_video_hevc_const_intra_pred = CidBase.codec + 626,
    mpeg_video_hevc_wavefront = CidBase.codec + 627,
    mpeg_video_hevc_general_pb = CidBase.codec + 628,
    mpeg_video_hevc_temporal_id = CidBase.codec + 629,
    mpeg_video_hevc_strong_smoothing = CidBase.codec + 630,
    mpeg_video_hevc_max_num_merge_mv_minus1 = CidBase.codec + 631,
    mpeg_video_hevc_intra_pu_split = CidBase.codec + 632,
    mpeg_video_hevc_tmv_prediction = CidBase.codec + 633,
    mpeg_video_hevc_without_startcode = CidBase.codec + 634,
    mpeg_video_hevc_size_of_length_field = CidBase.codec + 635,
    mpeg_video_hevc_hier_coding_l0_br = CidBase.codec + 636,
    mpeg_video_hevc_hier_coding_l1_br = CidBase.codec + 637,
    mpeg_video_hevc_hier_coding_l2_br = CidBase.codec + 638,
    mpeg_video_hevc_hier_coding_l3_br = CidBase.codec + 639,
    mpeg_video_hevc_hier_coding_l4_br = CidBase.codec + 640,
    mpeg_video_hevc_hier_coding_l5_br = CidBase.codec + 641,
    mpeg_video_hevc_hier_coding_l6_br = CidBase.codec + 642,
    mpeg_video_ref_number_for_pframes = CidBase.codec + 643,
    mpeg_video_prepend_spspps_to_idr = CidBase.codec + 644,
    mpeg_video_constant_quality = CidBase.codec + 645,
    mpeg_video_frame_skip_mode = CidBase.codec + 646,
    mpeg_video_hevc_i_frame_min_qp = CidBase.codec + 647,
    mpeg_video_hevc_i_frame_max_qp = CidBase.codec + 648,
    mpeg_video_hevc_p_frame_min_qp = CidBase.codec + 649,
    mpeg_video_hevc_p_frame_max_qp = CidBase.codec + 650,
    mpeg_video_hevc_b_frame_min_qp = CidBase.codec + 651,
    mpeg_video_hevc_b_frame_max_qp = CidBase.codec + 652,
    mpeg_video_dec_display_delay = CidBase.codec + 653,
    mpeg_video_dec_display_delay_enable = CidBase.codec + 654,
    mpeg_video_av1_profile = CidBase.codec + 655,
    mpeg_video_av1_level = CidBase.codec + 656,
    mpeg_video_average_qp = CidBase.codec + 657,
    mpeg_cx2341x_video_spatial_filter_mode = CidBase.codec_cx2341x + 0,
    mpeg_cx2341x_video_spatial_filter = CidBase.codec_cx2341x + 1,
    mpeg_cx2341x_video_luma_spatial_filter_type = CidBase.codec_cx2341x + 2,
    mpeg_cx2341x_video_chroma_spatial_filter_type = CidBase.codec_cx2341x + 3,
    mpeg_cx2341x_video_temporal_filter_mode = CidBase.codec_cx2341x + 4,
    mpeg_cx2341x_video_temporal_filter = CidBase.codec_cx2341x + 5,
    mpeg_cx2341x_video_median_filter_type = CidBase.codec_cx2341x + 6,
    mpeg_cx2341x_video_luma_median_filter_bottom = CidBase.codec_cx2341x + 7,
    mpeg_cx2341x_video_luma_median_filter_top = CidBase.codec_cx2341x + 8,
    mpeg_cx2341x_video_chroma_median_filter_bottom = CidBase.codec_cx2341x + 9,
    mpeg_cx2341x_video_chroma_median_filter_top = CidBase.codec_cx2341x + 10,
    mpeg_cx2341x_stream_insert_nav_packets = CidBase.codec_cx2341x + 11,
    mpeg_mfc51_video_decoder_h264_display_delay = CidBase.codec_mfc51 + 0,
    mpeg_mfc51_video_decoder_h264_display_delay_enable = CidBase.codec_mfc51 + 1,
    mpeg_mfc51_video_frame_skip_mode = CidBase.codec_mfc51 + 2,
    mpeg_mfc51_video_force_frame_type = CidBase.codec_mfc51 + 3,
    mpeg_mfc51_video_padding = CidBase.codec_mfc51 + 4,
    mpeg_mfc51_video_padding_yuv = CidBase.codec_mfc51 + 5,
    mpeg_mfc51_video_rc_fixed_target_bit = CidBase.codec_mfc51 + 6,
    mpeg_mfc51_video_rc_reaction_coeff = CidBase.codec_mfc51 + 7,
    mpeg_mfc51_video_h264_adaptive_rc_activity = CidBase.codec_mfc51 + 50,
    mpeg_mfc51_video_h264_adaptive_rc_dark = CidBase.codec_mfc51 + 51,
    mpeg_mfc51_video_h264_adaptive_rc_smooth = CidBase.codec_mfc51 + 52,
    mpeg_mfc51_video_h264_adaptive_rc_static = CidBase.codec_mfc51 + 53,
    mpeg_mfc51_video_h264_num_ref_pic_for_p = CidBase.codec_mfc51 + 54,
    camera_class = 0x009a0001,
    exposure_auto = CidBase.camera + 1,
    exposure_absolute = CidBase.camera + 2,
    exposure_auto_priority = CidBase.camera + 3,
    pan_relative = CidBase.camera + 4,
    tilt_relative = CidBase.camera + 5,
    pan_reset = CidBase.camera + 6,
    tilt_reset = CidBase.camera + 7,
    pan_absolute = CidBase.camera + 8,
    tilt_absolute = CidBase.camera + 9,
    focus_absolute = CidBase.camera + 10,
    focus_relative = CidBase.camera + 11,
    focus_auto = CidBase.camera + 12,
    zoom_absolute = CidBase.camera + 13,
    zoom_relative = CidBase.camera + 14,
    zoom_continuous = CidBase.camera + 15,
    privacy = CidBase.camera + 16,
    iris_absolute = CidBase.camera + 17,
    iris_relative = CidBase.camera + 18,
    auto_exposure_bias = CidBase.camera + 19,
    auto_n_preset_white_balance = CidBase.camera + 20,
    wide_dynamic_range = CidBase.camera + 21,
    image_stabilization = CidBase.camera + 22,
    iso_sensitivity = CidBase.camera + 23,
    iso_sensitivity_auto = CidBase.camera + 24,
    exposure_metering = CidBase.camera + 25,
    scene_mode = CidBase.camera + 26,
    @"3a_lock" = CidBase.camera + 27,
    auto_focus_start = CidBase.camera + 28,
    auto_focus_stop = CidBase.camera + 29,
    auto_focus_status = CidBase.camera + 30,
    auto_focus_range = CidBase.camera + 31,
    pan_speed = CidBase.camera + 32,
    tilt_speed = CidBase.camera + 33,
    camera_orientation = CidBase.camera + 34,
    camera_sensor_rotation = CidBase.camera + 35,
    hdr_sensor_mode = CidBase.camera + 36,
    fm_tx_class = 0x009b0001,
    rds_tx_deviation = CidBase.fm_tx + 1,
    rds_tx_pi = CidBase.fm_tx + 2,
    rds_tx_pty = CidBase.fm_tx + 3,
    rds_tx_ps_name = CidBase.fm_tx + 5,
    rds_tx_radio_text = CidBase.fm_tx + 6,
    rds_tx_mono_stereo = CidBase.fm_tx + 7,
    rds_tx_artificial_head = CidBase.fm_tx + 8,
    rds_tx_compressed = CidBase.fm_tx + 9,
    rds_tx_dynamic_pty = CidBase.fm_tx + 10,
    rds_tx_traffic_announcement = CidBase.fm_tx + 11,
    rds_tx_traffic_program = CidBase.fm_tx + 12,
    rds_tx_music_speech = CidBase.fm_tx + 13,
    rds_tx_alt_freqs_enable = CidBase.fm_tx + 14,
    rds_tx_alt_freqs = CidBase.fm_tx + 15,
    audio_limiter_enabled = CidBase.fm_tx + 64,
    audio_limiter_release_time = CidBase.fm_tx + 65,
    audio_limiter_deviation = CidBase.fm_tx + 66,
    audio_compression_enabled = CidBase.fm_tx + 80,
    audio_compression_gain = CidBase.fm_tx + 81,
    audio_compression_threshold = CidBase.fm_tx + 82,
    audio_compression_attack_time = CidBase.fm_tx + 83,
    audio_compression_release_time = CidBase.fm_tx + 84,
    pilot_tone_enabled = CidBase.fm_tx + 96,
    pilot_tone_deviation = CidBase.fm_tx + 97,
    pilot_tone_frequency = CidBase.fm_tx + 98,
    tune_preemphasis = CidBase.fm_tx + 112,
    tune_power_level = CidBase.fm_tx + 113,
    tune_antenna_capacitor = CidBase.fm_tx + 114,
    flash_class = 0x009c0001,
    flash_led_mode = CidBase.flash + 1,
    flash_strobe_source = CidBase.flash + 2,
    flash_strobe = CidBase.flash + 3,
    flash_strobe_stop = CidBase.flash + 4,
    flash_strobe_status = CidBase.flash + 5,
    flash_timeout = CidBase.flash + 6,
    flash_intensity = CidBase.flash + 7,
    flash_torch_intensity = CidBase.flash + 8,
    flash_indicator_intensity = CidBase.flash + 9,
    flash_fault = CidBase.flash + 10,
    flash_charge = CidBase.flash + 11,
    flash_ready = CidBase.flash + 12,
    flash_duration = CidBase.flash + 13,
    flash_strobe_oe = CidBase.flash + 14,
    jpeg_class = 0x009d0001,
    jpeg_chroma_subsampling = CidBase.jpeg + 1,
    jpeg_restart_interval = CidBase.jpeg + 2,
    jpeg_compression_quality = CidBase.jpeg + 3,
    jpeg_active_marker = CidBase.jpeg + 4,
    image_source_class = 0x009e0001,
    vblank = CidBase.image_source + 1,
    hblank = CidBase.image_source + 2,
    analogue_gain = CidBase.image_source + 3,
    test_pattern_red = CidBase.image_source + 4,
    test_pattern_greenr = CidBase.image_source + 5,
    test_pattern_blue = CidBase.image_source + 6,
    test_pattern_greenb = CidBase.image_source + 7,
    unit_cell_size = CidBase.image_source + 8,
    notify_gains = CidBase.image_source + 9,
    image_proc_class = 0x009f0001,
    link_freq = CidBase.image_proc + 1,
    pixel_rate = CidBase.image_proc + 2,
    test_pattern = CidBase.image_proc + 3,
    deinterlacing_mode = CidBase.image_proc + 4,
    digital_gain = CidBase.image_proc + 5,
    dv_class = 0x00a00001,
    dv_tx_hotplug = CidBase.dv + 1,
    dv_tx_rxsense = CidBase.dv + 2,
    dv_tx_edid_present = CidBase.dv + 3,
    dv_tx_mode = CidBase.dv + 4,
    dv_tx_rgb_range = CidBase.dv + 5,
    dv_tx_it_content_type = CidBase.dv + 6,
    dv_rx_power_present = CidBase.dv + 100,
    dv_rx_rgb_range = CidBase.dv + 101,
    dv_rx_it_content_type = CidBase.dv + 102,
    fm_rx_class = 0x00a10001,
    tune_deemphasis = CidBase.fm_rx + 1,
    rds_reception = CidBase.fm_rx + 2,
    rds_rx_pty = CidBase.fm_rx + 3,
    rds_rx_ps_name = CidBase.fm_rx + 4,
    rds_rx_radio_text = CidBase.fm_rx + 5,
    rds_rx_traffic_announcement = CidBase.fm_rx + 6,
    rds_rx_traffic_program = CidBase.fm_rx + 7,
    rds_rx_music_speech = CidBase.fm_rx + 8,
    rf_tuner_class = 0x00a20001,
    rf_tuner_bandwidth_auto = CidBase.rf_tuner + 11,
    rf_tuner_bandwidth = CidBase.rf_tuner + 12,
    rf_tuner_rf_gain = CidBase.rf_tuner + 32,
    rf_tuner_lna_gain_auto = CidBase.rf_tuner + 41,
    rf_tuner_lna_gain = CidBase.rf_tuner + 42,
    rf_tuner_mixer_gain_auto = CidBase.rf_tuner + 51,
    rf_tuner_mixer_gain = CidBase.rf_tuner + 52,
    rf_tuner_if_gain_auto = CidBase.rf_tuner + 61,
    rf_tuner_if_gain = CidBase.rf_tuner + 62,
    rf_tuner_pll_lock = CidBase.rf_tuner + 91,
    detect_class = 0x00a30001,
    detect_md_mode = CidBase.detect + 1,
    detect_md_global_threshold = CidBase.detect + 2,
    detect_md_threshold_grid = CidBase.detect + 3,
    detect_md_region_grid = CidBase.detect + 4,
    codec_stateless_class = 0x00a40001,
    stateless_h264_decode_mode = CidBase.codec_stateless + 0,
    stateless_h264_start_code = CidBase.codec_stateless + 1,
    stateless_h264_sps = CidBase.codec_stateless + 2,
    stateless_h264_pps = CidBase.codec_stateless + 3,
    stateless_h264_scaling_matrix = CidBase.codec_stateless + 4,
    stateless_h264_pred_weights = CidBase.codec_stateless + 5,
    stateless_h264_slice_params = CidBase.codec_stateless + 6,
    stateless_h264_decode_params = CidBase.codec_stateless + 7,
    stateless_fwht_params = CidBase.codec_stateless + 100,
    stateless_vp8_frame = CidBase.codec_stateless + 200,
    stateless_mpeg2_sequence = CidBase.codec_stateless + 220,
    stateless_mpeg2_picture = CidBase.codec_stateless + 221,
    stateless_mpeg2_quantisation = CidBase.codec_stateless + 222,
    stateless_hevc_sps = CidBase.codec_stateless + 400,
    stateless_hevc_pps = CidBase.codec_stateless + 401,
    stateless_hevc_slice_params = CidBase.codec_stateless + 402,
    stateless_hevc_scaling_matrix = CidBase.codec_stateless + 403,
    stateless_hevc_decode_params = CidBase.codec_stateless + 404,
    stateless_hevc_decode_mode = CidBase.codec_stateless + 405,
    stateless_hevc_start_code = CidBase.codec_stateless + 406,
    stateless_hevc_entry_point_offsets = CidBase.codec_stateless + 407,
    stateless_hevc_ext_sps_st_rps = CidBase.codec_stateless + 408,
    stateless_hevc_ext_sps_lt_rps = CidBase.codec_stateless + 409,
    stateless_vp9_frame = CidBase.codec_stateless + 300,
    stateless_vp9_compressed_hdr = CidBase.codec_stateless + 301,
    stateless_av1_sequence = CidBase.codec_stateless + 500,
    stateless_av1_tile_group_entry = CidBase.codec_stateless + 501,
    stateless_av1_frame = CidBase.codec_stateless + 502,
    stateless_av1_film_grain = CidBase.codec_stateless + 505,
    colorimetry_class = 0x00a50001,
    colorimetry_hdr10_cll_info = CidBase.colorimetry + 0,
    colorimetry_hdr10_mastering_display = CidBase.colorimetry + 1,
    _,

    pub const whiteness: Cid = .gamma;
    pub const mpeg_video_vpx_profile: Cid = .mpeg_video_vp8_profile;
    pub const mpeg_class: Cid = .codec_class;
};

pub const PowerLineFrequency = enum(i32) {
    disabled = 0,
    @"50hz" = 1,
    @"60hz" = 2,
    auto = 3,
    _,
};

pub const Colorfx = enum(i32) {
    none = 0,
    bw = 1,
    sepia = 2,
    negative = 3,
    emboss = 4,
    sketch = 5,
    sky_blue = 6,
    grass_green = 7,
    skin_whiten = 8,
    vivid = 9,
    aqua = 10,
    art_freeze = 11,
    silhouette = 12,
    solarization = 13,
    antique = 14,
    set_cbcr = 15,
    set_rgb = 16,
    _,
};

pub const MpegStreamType = enum(i32) {
    mpeg2_ps = 0,
    mpeg2_ts = 1,
    mpeg1_ss = 2,
    mpeg2_dvd = 3,
    mpeg1_vcd = 4,
    mpeg2_svcd = 5,
    _,
};

pub const MpegStreamVbiFmt = enum(i32) {
    none = 0,
    ivtv = 1,
    _,
};

pub const MpegAudioSamplingFreq = enum(i32) {
    @"44100" = 0,
    @"48000" = 1,
    @"32000" = 2,
    _,
};

pub const MpegAudioEncoding = enum(i32) {
    layer_1 = 0,
    layer_2 = 1,
    layer_3 = 2,
    aac = 3,
    ac3 = 4,
    _,
};

pub const MpegAudioL1Bitrate = enum(i32) {
    @"32k" = 0,
    @"64k" = 1,
    @"96k" = 2,
    @"128k" = 3,
    @"160k" = 4,
    @"192k" = 5,
    @"224k" = 6,
    @"256k" = 7,
    @"288k" = 8,
    @"320k" = 9,
    @"352k" = 10,
    @"384k" = 11,
    @"416k" = 12,
    @"448k" = 13,
    _,
};

pub const MpegAudioL2Bitrate = enum(i32) {
    @"32k" = 0,
    @"48k" = 1,
    @"56k" = 2,
    @"64k" = 3,
    @"80k" = 4,
    @"96k" = 5,
    @"112k" = 6,
    @"128k" = 7,
    @"160k" = 8,
    @"192k" = 9,
    @"224k" = 10,
    @"256k" = 11,
    @"320k" = 12,
    @"384k" = 13,
    _,
};

pub const MpegAudioL3Bitrate = enum(i32) {
    @"32k" = 0,
    @"40k" = 1,
    @"48k" = 2,
    @"56k" = 3,
    @"64k" = 4,
    @"80k" = 5,
    @"96k" = 6,
    @"112k" = 7,
    @"128k" = 8,
    @"160k" = 9,
    @"192k" = 10,
    @"224k" = 11,
    @"256k" = 12,
    @"320k" = 13,
    _,
};

pub const MpegAudioMode = enum(i32) {
    stereo = 0,
    joint_stereo = 1,
    dual = 2,
    mono = 3,
    _,
};

pub const MpegAudioModeExtension = enum(i32) {
    @"4" = 0,
    @"8" = 1,
    @"12" = 2,
    @"16" = 3,
    _,
};

pub const MpegAudioEmphasis = enum(i32) {
    none = 0,
    @"50_div_15_us" = 1,
    ccitt_j17 = 2,
    _,
};

pub const MpegAudioCrc = enum(i32) {
    none = 0,
    crc16 = 1,
    _,
};

pub const MpegAudioAc3Bitrate = enum(i32) {
    @"32k" = 0,
    @"40k" = 1,
    @"48k" = 2,
    @"56k" = 3,
    @"64k" = 4,
    @"80k" = 5,
    @"96k" = 6,
    @"112k" = 7,
    @"128k" = 8,
    @"160k" = 9,
    @"192k" = 10,
    @"224k" = 11,
    @"256k" = 12,
    @"320k" = 13,
    @"384k" = 14,
    @"448k" = 15,
    @"512k" = 16,
    @"576k" = 17,
    @"640k" = 18,
    _,
};

pub const MpegAudioDecPlayback = enum(i32) {
    auto = 0,
    stereo = 1,
    left = 2,
    right = 3,
    mono = 4,
    swapped_stereo = 5,
    _,
};

pub const MpegVideoEncoding = enum(i32) {
    @"1" = 0,
    @"2" = 1,
    @"4_avc" = 2,
    _,
};

pub const MpegVideoAspect = enum(i32) {
    @"1x1" = 0,
    @"4x3" = 1,
    @"16x9" = 2,
    @"221x100" = 3,
    _,
};

pub const MpegVideoBitrateMode = enum(i32) {
    vbr = 0,
    cbr = 1,
    cq = 2,
    _,
};

pub const MpegVideoHeaderMode = enum(i32) {
    separate = 0,
    joined_with_1st_frame = 1,
    _,
};

pub const MpegVideoMultiSliceMode = enum(i32) {
    single = 0,
    max_mb = 1,
    max_bytes = 2,
    _,

    pub const sice_mode_max_mb: MpegVideoMultiSliceMode = .max_mb;
    pub const sice_mode_max_bytes: MpegVideoMultiSliceMode = .max_bytes;
};

pub const MpegVideoIntraRefreshPeriodType = enum(i32) {
    random = 0,
    cyclic = 1,
    _,
};

pub const MpegVideoMpeg2Level = enum(i32) {
    low = 0,
    main = 1,
    high_1440 = 2,
    high = 3,
    _,
};

pub const MpegVideoMpeg2Profile = enum(i32) {
    simple = 0,
    main = 1,
    snr_scalable = 2,
    spatially_scalable = 3,
    high = 4,
    multiview = 5,
    _,
};

pub const MpegVideoH264EntropyMode = enum(i32) {
    cavlc = 0,
    cabac = 1,
    _,
};

pub const MpegVideoH264Level = enum(i32) {
    @"1_0" = 0,
    @"1b" = 1,
    @"1_1" = 2,
    @"1_2" = 3,
    @"1_3" = 4,
    @"2_0" = 5,
    @"2_1" = 6,
    @"2_2" = 7,
    @"3_0" = 8,
    @"3_1" = 9,
    @"3_2" = 10,
    @"4_0" = 11,
    @"4_1" = 12,
    @"4_2" = 13,
    @"5_0" = 14,
    @"5_1" = 15,
    @"5_2" = 16,
    @"6_0" = 17,
    @"6_1" = 18,
    @"6_2" = 19,
    _,
};

pub const MpegVideoH264LoopFilterMode = enum(i32) {
    enabled = 0,
    disabled = 1,
    disabled_at_slice_boundary = 2,
    _,
};

pub const MpegVideoH264Profile = enum(i32) {
    baseline = 0,
    constrained_baseline = 1,
    main = 2,
    extended = 3,
    high = 4,
    high_10 = 5,
    high_422 = 6,
    high_444_predictive = 7,
    high_10_intra = 8,
    high_422_intra = 9,
    high_444_intra = 10,
    cavlc_444_intra = 11,
    scalable_baseline = 12,
    scalable_high = 13,
    scalable_high_intra = 14,
    stereo_high = 15,
    multiview_high = 16,
    constrained_high = 17,
    _,
};

pub const MpegVideoH264VuiSarIdc = enum(i32) {
    unspecified = 0,
    @"1x1" = 1,
    @"12x11" = 2,
    @"10x11" = 3,
    @"16x11" = 4,
    @"40x33" = 5,
    @"24x11" = 6,
    @"20x11" = 7,
    @"32x11" = 8,
    @"80x33" = 9,
    @"18x11" = 10,
    @"15x11" = 11,
    @"64x33" = 12,
    @"160x99" = 13,
    @"4x3" = 14,
    @"3x2" = 15,
    @"2x1" = 16,
    extended = 17,
    _,
};

pub const MpegVideoH264SeiFpArrangementType = enum(i32) {
    checkerboard = 0,
    column = 1,
    row = 2,
    side_by_side = 3,
    top_bottom = 4,
    temporal = 5,
    _,
};

pub const MpegVideoH264FmoMapType = enum(i32) {
    interleaved_slices = 0,
    scattered_slices = 1,
    foreground_with_left_over = 2,
    box_out = 3,
    raster_scan = 4,
    wipe_scan = 5,
    explicit = 6,
    _,
};

pub const MpegVideoH264FmoChangeDir = enum(i32) {
    right = 0,
    left = 1,
    _,
};

pub const MpegVideoH264HierarchicalCodingType = enum(i32) {
    b = 0,
    p = 1,
    _,
};

pub const MpegVideoMpeg4Level = enum(i32) {
    @"0" = 0,
    @"0b" = 1,
    @"1" = 2,
    @"2" = 3,
    @"3" = 4,
    @"3b" = 5,
    @"4" = 6,
    @"5" = 7,
    _,
};

pub const MpegVideoMpeg4Profile = enum(i32) {
    simple = 0,
    advanced_simple = 1,
    core = 2,
    simple_scalable = 3,
    advanced_coding_efficiency = 4,
    _,
};

pub const Vp8NumPartitions = enum(i32) {
    @"1_partition" = 0,
    @"2_partitions" = 1,
    @"4_partitions" = 2,
    @"8_partitions" = 3,
    _,
};

pub const Vp8NumRefFrames = enum(i32) {
    @"1_ref_frame" = 0,
    @"2_ref_frame" = 1,
    @"3_ref_frame" = 2,
    _,
};

pub const Vp8GoldenFrameSel = enum(i32) {
    prev = 0,
    ref_period = 1,
    _,
};

pub const MpegVideoVp8Profile = enum(i32) {
    @"0" = 0,
    @"1" = 1,
    @"2" = 2,
    @"3" = 3,
    _,
};

pub const MpegVideoVp9Profile = enum(i32) {
    @"0" = 0,
    @"1" = 1,
    @"2" = 2,
    @"3" = 3,
    _,
};

pub const MpegVideoVp9Level = enum(i32) {
    @"1_0" = 0,
    @"1_1" = 1,
    @"2_0" = 2,
    @"2_1" = 3,
    @"3_0" = 4,
    @"3_1" = 5,
    @"4_0" = 6,
    @"4_1" = 7,
    @"5_0" = 8,
    @"5_1" = 9,
    @"5_2" = 10,
    @"6_0" = 11,
    @"6_1" = 12,
    @"6_2" = 13,
    _,
};

pub const MpegVideoHevcHierCodingType = enum(i32) {
    b = 0,
    p = 1,
    _,
};

pub const MpegVideoHevcProfile = enum(i32) {
    main = 0,
    main_still_picture = 1,
    main_10 = 2,
    _,
};

pub const MpegVideoHevcLevel = enum(i32) {
    @"1" = 0,
    @"2" = 1,
    @"2_1" = 2,
    @"3" = 3,
    @"3_1" = 4,
    @"4" = 5,
    @"4_1" = 6,
    @"5" = 7,
    @"5_1" = 8,
    @"5_2" = 9,
    @"6" = 10,
    @"6_1" = 11,
    @"6_2" = 12,
    _,
};

pub const MpegVideoHevcTier = enum(i32) {
    main = 0,
    high = 1,
    _,
};

pub const MpegVideoHevcLoopFilterMode = enum(i32) {
    disabled = 0,
    enabled = 1,
    disabled_at_slice_boundary = 2,
    _,
};

pub const MpegVideoHevcRefreshType = enum(i32) {
    none = 0,
    cra = 1,
    idr = 2,
    _,
};

pub const MpegVideoHevcSizeOfLengthField = enum(i32) {
    @"0" = 0,
    @"1" = 1,
    @"2" = 2,
    @"4" = 3,
    _,
};

pub const MpegVideoFrameSkipMode = enum(i32) {
    disabled = 0,
    level_limit = 1,
    buf_limit = 2,
    _,
};

pub const MpegVideoAv1Profile = enum(i32) {
    main = 0,
    high = 1,
    professional = 2,
    _,
};

pub const MpegVideoAv1Level = enum(i32) {
    @"2_0" = 0,
    @"2_1" = 1,
    @"2_2" = 2,
    @"2_3" = 3,
    @"3_0" = 4,
    @"3_1" = 5,
    @"3_2" = 6,
    @"3_3" = 7,
    @"4_0" = 8,
    @"4_1" = 9,
    @"4_2" = 10,
    @"4_3" = 11,
    @"5_0" = 12,
    @"5_1" = 13,
    @"5_2" = 14,
    @"5_3" = 15,
    @"6_0" = 16,
    @"6_1" = 17,
    @"6_2" = 18,
    @"6_3" = 19,
    @"7_0" = 20,
    @"7_1" = 21,
    @"7_2" = 22,
    @"7_3" = 23,
    _,
};

pub const MpegCx2341xVideoSpatialFilterMode = enum(i32) {
    manual = 0,
    auto = 1,
    _,
};

pub const MpegCx2341xVideoLumaSpatialFilterType = enum(i32) {
    off = 0,
    @"1d_hor" = 1,
    @"1d_vert" = 2,
    @"2d_hv_separable" = 3,
    @"2d_sym_non_separable" = 4,
    _,
};

pub const MpegCx2341xVideoChromaSpatialFilterType = enum(i32) {
    off = 0,
    @"1d_hor" = 1,
    _,
};

pub const MpegCx2341xVideoTemporalFilterMode = enum(i32) {
    manual = 0,
    auto = 1,
    _,
};

pub const MpegCx2341xVideoMedianFilterType = enum(i32) {
    off = 0,
    hor = 1,
    vert = 2,
    hor_vert = 3,
    diag = 4,
    _,
};

pub const MpegMfc51VideoFrameSkipMode = enum(i32) {
    disabled = 0,
    level_limit = 1,
    buf_limit = 2,
    _,
};

pub const MpegMfc51VideoForceFrameType = enum(i32) {
    disabled = 0,
    i_frame = 1,
    not_coded = 2,
    _,
};

pub const ExposureAutoType = enum(i32) {
    auto = 0,
    manual = 1,
    shutter_priority = 2,
    aperture_priority = 3,
    _,
};

pub const AutoNPresetWhiteBalance = enum(i32) {
    manual = 0,
    auto = 1,
    incandescent = 2,
    fluorescent = 3,
    fluorescent_h = 4,
    horizon = 5,
    daylight = 6,
    flash = 7,
    cloudy = 8,
    shade = 9,
    _,
};

pub const IsoSensitivityAutoType = enum(i32) {
    manual = 0,
    auto = 1,
    _,
};

pub const ExposureMetering = enum(i32) {
    average = 0,
    center_weighted = 1,
    spot = 2,
    matrix = 3,
    _,
};

pub const SceneMode = enum(i32) {
    none = 0,
    backlight = 1,
    beach_snow = 2,
    candle_light = 3,
    dawn_dusk = 4,
    fall_colors = 5,
    fireworks = 6,
    landscape = 7,
    night = 8,
    party_indoor = 9,
    portrait = 10,
    sports = 11,
    sunset = 12,
    text = 13,
    _,
};

pub const AutoFocusRange = enum(i32) {
    auto = 0,
    normal = 1,
    macro = 2,
    infinity = 3,
    _,
};

pub const Preemphasis = enum(i32) {
    disabled = 0,
    @"50_us" = 1,
    @"75_us" = 2,
    _,
};

pub const FlashLedMode = enum(i32) {
    none = 0,
    flash = 1,
    torch = 2,
    _,
};

pub const FlashStrobeSource = enum(i32) {
    software = 0,
    external = 1,
    _,
};

pub const JpegChromaSubsampling = enum(i32) {
    @"444" = 0,
    @"422" = 1,
    @"420" = 2,
    @"411" = 3,
    @"410" = 4,
    gray = 5,
    _,
};

pub const DvTxMode = enum(i32) {
    dvi_d = 0,
    hdmi = 1,
    _,
};

pub const DvRgbRange = enum(i32) {
    auto = 0,
    limited = 1,
    full = 2,
    _,
};

pub const DvItContentType = enum(i32) {
    graphics = 0,
    photo = 1,
    cinema = 2,
    game = 3,
    no_itc = 4,
    _,
};

pub const Deemphasis = enum(i32) {
    disabled = 0,
    @"50_us" = 1,
    @"75_us" = 2,
    _,
};

pub const DetectMdMode = enum(i32) {
    disabled = 0,
    global = 1,
    threshold_grid = 2,
    region_grid = 3,
    _,
};

pub const StatelessH264DecodeMode = enum(i32) {
    slice_based = 0,
    frame_based = 1,
    _,
};

pub const StatelessH264StartCode = enum(i32) {
    none = 0,
    annex_b = 1,
    _,
};

pub const StatelessHevcDecodeMode = enum(i32) {
    slice_based = 0,
    frame_based = 1,
    _,
};

pub const StatelessHevcStartCode = enum(i32) {
    none = 0,
    annex_b = 1,
    _,
};
