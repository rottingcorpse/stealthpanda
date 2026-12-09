// STEALTHPANDA: src/stealth/gl_profile.zig
// Coherent WebGL1 + WebGL2 parameter profile for a machine with no GPU.
//
// Stock lightpanda answers getParameter() with "" for everything — creepjs
// reports the entire WebGL block "blocked" and bot.sannysoft shows "Canvas
// has no webgl context". This module supplies ONE internally-coherent
// profile: a Linux desktop Chrome machine with Intel Alder Lake integrated
// graphics (ADL GT2) via ANGLE/OpenGL, the same profile class bladebro's
// vectors.html pins (their Intel-captured branch). Re-measured against
// Chrome 158.0.8127.107 on 2026-12-07: the version-gated extension lists
// below are that capture's lists, not the previous milestone's.
//
// Coherence rules this profile maintains (all cross-checkable by detectors):
//   - UNMASKED_RENDERER matches the GPU family in UNMASKED_VENDOR
//   - the extension list implies the answered MAX_* values
//     (EXT_texture_filter_anisotropic present <-> anisotropy = 16)
//   - precision formats are Mesa i915-class (HIGH == MEDIUM == LOW for
//     float, per bladebro's gl-precision-remap check)
//   - MAX_COMBINED_TEXTURE_IMAGE_UNITS=64, MAX_TEXTURE_SIZE=16384
//   - webgl2: MAX_SAMPLES=16, 32 extensions, no OVR_multiview2
//   - the SAME profile answers in window, worker (OffscreenCanvas), and
//     same-origin iframe contexts (all contexts share this module)
//
// The values mirror public Mesa/ANGLE behavior for ADL GT2 (OpenGL 4.6
// core) plus bladebro's published vector expectations (tests/vectors.html,
// Apache-2.0; values re-derived, no code copied).
//
// New file in the stealthpanda fork (AGPL-3.0).

const std = @import("std");

pub const vendor = "WebKit";
pub const renderer = "WebKit WebGL";
/// Chrome's UNMASKED_VENDOR_WEBGL goes through ANGLE, which reports
/// "Google Inc. (<GL vendor>)". A bare "Intel" is a browser that cannot
/// exist; the local Chrome reports "Google Inc. (Mesa)".
pub const unmasked_vendor = "Google Inc. (Intel)";
/// Generic ADL identity (deliberately NOT the "Intel(R) Graphics (ADL GT2)"
/// form — bladebro's vectors pin count-specific expectations on that exact
/// string; the generic form keeps the profile self-defined).
pub const unmasked_renderer = "ANGLE (Intel, Intel(R) UHD Graphics 770 (ADL-S GT1), OpenGL 4.6 (Core Profile) Mesa 25.0.2)";
pub const version = "WebGL 1.0 (OpenGL ES 2.0 Chromium)";
pub const shading_language_version = "WebGL GLSL ES 1.0 (OpenGL ES GLSL ES 1.0 Chromium)";
/// A WebGL2 context names the ES 3.0 backend in both strings.
pub const version_webgl2 = "WebGL 2.0 (OpenGL ES 3.0 Chromium)";
pub const shading_language_version_webgl2 = "WebGL GLSL ES 3.00 (OpenGL ES GLSL ES 3.0 Chromium)";

/// UNMASKED_VENDOR_WEBGL / UNMASKED_RENDERER_WEBGL: answered only once
/// WEBGL_debug_renderer_info is enabled on the context (see webapi/WebGL.zig).
pub const UNMASKED_VENDOR_WEBGL: u32 = 0x9245;
pub const UNMASKED_RENDERER_WEBGL: u32 = 0x9246;
pub const INVALID_ENUM: u32 = 0x0500;

/// WebGL 1 getParameter answers by GL enum value.
/// Values not present here fall back to `defaultInt`/`defaultString`.
pub fn parameterString(pname: u32) ?[]const u8 {
    return switch (pname) {
        0x1F00 => vendor, // VENDOR
        0x1F01 => renderer, // RENDERER
        0x1F02 => version, // VERSION
        0x8B8C => shading_language_version, // SHADING_LANGUAGE_VERSION
        // UNMASKED_VENDOR/RENDERER_WEBGL (0x9245/0x9246) are answered by
        // webapi/WebGL.zig getParameter, gated on the enabled extension.
        else => null,
    };
}

pub fn parameterInt(pname: u32) ?u32 {
    return switch (pname) {
        0x0D33 => 16384, // MAX_TEXTURE_SIZE
        0x851C => 16384, // MAX_CUBE_MAP_TEXTURE_SIZE
        0x8869 => 16, // MAX_VERTEX_ATTRIBS
        0x8DFB => 4096, // MAX_VERTEX_UNIFORM_VECTORS
        0x8DFC => 31, // MAX_VARYING_VECTORS
        0x8DFD => 1024, // MAX_FRAGMENT_UNIFORM_VECTORS
        0x8B4C => 16, // MAX_VERTEX_TEXTURE_IMAGE_UNITS
        0x8872 => 16, // MAX_TEXTURE_IMAGE_UNITS
        0x8B4D => 64, // MAX_COMBINED_TEXTURE_IMAGE_UNITS (bladebro pin)
        else => null,
    };
}

// Note: Chromium's WebGL 1 getParameter returns VECTORS for the uniform
// limits (MAX_VERTEX_UNIFORM_VECTORS etc.); component-wise enums are
// answered too. Keep both tables coherent (vectors = components/4).
pub const max_combined_texture_image_units: u32 = 64; // 35661
pub const max_texture_max_anisotropy: u32 = 16; // EXT_texture_filter_anisotropic

/// WebGL1 extension list — version-gated set, measured on Chrome
/// 158.0.8127.107 (2026-12-07) against both a SwiftShader and a Mesa/ANGLE
/// Intel capture. 33 entries. EXT_shader_texture_lod and WEBGL_polygon_mode
/// are GPU-gated (SwiftShader-only), so a fixed desktop profile must not
/// claim them.
pub const webgl1_extensions = [_][]const u8{
    "ANGLE_instanced_arrays",
    "EXT_blend_minmax",
    "EXT_clip_control",
    "EXT_color_buffer_half_float",
    "EXT_depth_clamp",
    "EXT_float_blend",
    "EXT_frag_depth",
    "EXT_polygon_offset_clamp",
    "EXT_texture_compression_bptc",
    "EXT_texture_compression_rgtc",
    "EXT_texture_filter_anisotropic",
    "EXT_texture_mirror_clamp_to_edge",
    "EXT_sRGB",
    "OES_element_index_uint",
    "OES_fbo_render_mipmap",
    "OES_standard_derivatives",
    "OES_texture_float",
    "OES_texture_float_linear",
    "OES_texture_half_float",
    "OES_texture_half_float_linear",
    "OES_vertex_array_object",
    "WEBGL_color_buffer_float",
    "WEBGL_compressed_texture_astc",
    "WEBGL_compressed_texture_etc",
    "WEBGL_compressed_texture_etc1",
    "WEBGL_compressed_texture_s3tc",
    "WEBGL_compressed_texture_s3tc_srgb",
    "WEBGL_debug_renderer_info",
    "WEBGL_debug_shaders",
    "WEBGL_depth_texture",
    "WEBGL_draw_buffers",
    "WEBGL_lose_context",
    "WEBGL_multi_draw",
};

/// WebGL2 extension list — version-gated set, measured the same way. 28
/// entries. WEBGL_polygon_mode was here before and is SwiftShader-only on
/// Chrome 158 — claiming it on an Intel/ANGLE profile is a contradiction a
/// detector can read straight from getSupportedExtensions().
pub const webgl2_extensions = [_][]const u8{
    "EXT_clip_control",
    "EXT_color_buffer_float",
    "EXT_color_buffer_half_float",
    "EXT_conservative_depth",
    "EXT_depth_clamp",
    "EXT_float_blend",
    "EXT_polygon_offset_clamp",
    "EXT_texture_compression_bptc",
    "EXT_texture_compression_rgtc",
    "EXT_texture_filter_anisotropic",
    "EXT_texture_mirror_clamp_to_edge",
    "NV_shader_noperspective_interpolation",
    "OES_draw_buffers_indexed",
    "OES_sample_variables",
    "OES_shader_multisample_interpolation",
    "OES_texture_float_linear",
    "WEBGL_clip_cull_distance",
    "WEBGL_compressed_texture_astc",
    "WEBGL_compressed_texture_etc",
    "WEBGL_compressed_texture_etc1",
    "WEBGL_compressed_texture_s3tc",
    "WEBGL_compressed_texture_s3tc_srgb",
    "WEBGL_debug_renderer_info",
    "WEBGL_debug_shaders",
    "WEBGL_lose_context",
    "WEBGL_multi_draw",
    "WEBGL_shader_pixel_local_storage",
    "WEBGL_stencil_texturing",
};

/// getExtension gating: only profile-listed extensions resolve.
pub fn webgl1ExtensionSupported(name: []const u8) bool {
    for (webgl1_extensions) |e| {
        if (std.mem.eql(u8, e, name)) return true;
    }
    return false;
}

pub fn webgl2ExtensionSupported(name: []const u8) bool {
    for (webgl2_extensions) |e| {
        if (std.mem.eql(u8, e, name)) return true;
    }
    return false;
}

// --- which pname values getParameter answers at all ------------------------
// Chrome answers null (and raises INVALID_ENUM) for any pname the context
// generation does not know: a WebGL2-only enum on a WebGL1 context
// (MAX_SAMPLES, ...), an extension's enums before that extension is enabled
// on the context, and unknown values. The fork used to answer 0 there, which
// BladeBro v4.9.1's differential oracle flags (battery probes
// gl1MaxSamples and gl1UnenabledRenderer, added 2026-11-17).
//
// The lists below were measured, not typed from memory: getParameter was run
// over the GL enum ranges of a stock Chrome 158 for each generation on a
// fresh context with no extension enabled, keeping every pname that answered
// something other than null. The binding pnames are the exception: they are
// valid, but answer null until an object is bound (no INVALID_ENUM).

/// pname values a WebGL1 context answers with no extension enabled (82).
pub const webgl1_pnames = [_]u32{
    0x0B21, 0x0B44, 0x0B45, 0x0B46, 0x0B70, 0x0B71, 0x0B72, 0x0B73, 0x0B74, 0x0B90, 0x0B91,
    0x0B92, 0x0B93, 0x0B94, 0x0B95, 0x0B96, 0x0B97, 0x0B98, 0x0BA2, 0x0BD0, 0x0BE2, 0x0C10,
    0x0C11, 0x0C22, 0x0C23, 0x0CF5, 0x0D05, 0x0D33, 0x0D3A, 0x0D50, 0x0D52, 0x0D53, 0x0D54,
    0x0D55, 0x0D56, 0x0D57, 0x1F00, 0x1F01, 0x1F02, 0x2A00, 0x8005, 0x8009, 0x8037, 0x8038,
    0x809E, 0x80A0, 0x80A8, 0x80A9, 0x80AA, 0x80AB, 0x80C8, 0x80C9, 0x80CA, 0x80CB, 0x8192,
    0x846D, 0x846E, 0x84E0, 0x84E8, 0x851C, 0x86A3, 0x8800, 0x8801, 0x8802, 0x8803, 0x883D,
    0x8869, 0x8872, 0x8B4C, 0x8B4D, 0x8B8C, 0x8B9A, 0x8B9B, 0x8CA3, 0x8CA4, 0x8CA5, 0x8DFB,
    0x8DFC, 0x8DFD, 0x9240, 0x9241, 0x9243,
};

/// pname values a WebGL2 context answers with no extension enabled (132);
/// a superset of webgl1_pnames.
pub const webgl2_pnames = [_]u32{
    0x0B21, 0x0B44, 0x0B45, 0x0B46, 0x0B70, 0x0B71, 0x0B72, 0x0B73, 0x0B74, 0x0B90, 0x0B91,
    0x0B92, 0x0B93, 0x0B94, 0x0B95, 0x0B96, 0x0B97, 0x0B98, 0x0BA2, 0x0BD0, 0x0BE2, 0x0C02,
    0x0C10, 0x0C11, 0x0C22, 0x0C23, 0x0CF2, 0x0CF3, 0x0CF4, 0x0CF5, 0x0D02, 0x0D03, 0x0D04,
    0x0D05, 0x0D33, 0x0D3A, 0x0D50, 0x0D52, 0x0D53, 0x0D54, 0x0D55, 0x0D56, 0x0D57, 0x1F00,
    0x1F01, 0x1F02, 0x2A00, 0x8005, 0x8009, 0x8037, 0x8038, 0x806D, 0x806E, 0x8073, 0x809E,
    0x80A0, 0x80A8, 0x80A9, 0x80AA, 0x80AB, 0x80C8, 0x80C9, 0x80CA, 0x80CB, 0x80E8, 0x80E9,
    0x8192, 0x846D, 0x846E, 0x84E0, 0x84E8, 0x84FD, 0x851C, 0x86A3, 0x8800, 0x8801, 0x8802,
    0x8803, 0x8824, 0x8825, 0x8826, 0x8827, 0x8828, 0x8829, 0x882A, 0x882B, 0x882C, 0x883D,
    0x8869, 0x8872, 0x88FF, 0x8904, 0x8905, 0x8A2B, 0x8A2D, 0x8A2E, 0x8A2F, 0x8A30, 0x8A31,
    0x8A33, 0x8A34, 0x8B49, 0x8B4A, 0x8B4B, 0x8B4C, 0x8B4D, 0x8B8B, 0x8B8C, 0x8B9A, 0x8B9B,
    0x8C80, 0x8C89, 0x8C8A, 0x8C8B, 0x8CA3, 0x8CA4, 0x8CA5, 0x8CDF, 0x8D57, 0x8D6B, 0x8DFB,
    0x8DFC, 0x8DFD, 0x8E23, 0x8E24, 0x9111, 0x9122, 0x9125, 0x9240, 0x9241, 0x9243, 0x9247,
};

/// Object-valued pname values: valid, but null until something is bound.
/// TEXTURE_BINDING_2D, TEXTURE_BINDING_CUBE_MAP, ARRAY_BUFFER_BINDING,
/// ELEMENT_ARRAY_BUFFER_BINDING, CURRENT_PROGRAM, FRAMEBUFFER_BINDING,
/// RENDERBUFFER_BINDING.
pub const webgl1_binding_pnames = [_]u32{ 0x8069, 0x8514, 0x8894, 0x8895, 0x8B8D, 0x8CA6, 0x8CA7 };

/// The WebGL1 set plus TEXTURE_BINDING_3D, VERTEX_ARRAY_BINDING,
/// COPY_READ/WRITE_BUFFER_BINDING, SAMPLER_BINDING, UNIFORM_BUFFER_BINDING,
/// TEXTURE_BINDING_2D_ARRAY, TRANSFORM_FEEDBACK_BUFFER_BINDING,
/// READ_FRAMEBUFFER_BINDING, TRANSFORM_FEEDBACK_BINDING,
/// PIXEL_PACK/UNPACK_BUFFER_BINDING.
pub const webgl2_binding_pnames = [_]u32{
    0x8069, 0x806A, 0x8514, 0x85B5, 0x8894, 0x8895, 0x88ED, 0x88EF, 0x8919, 0x8A28,
    0x8B8D, 0x8C1D, 0x8C8F, 0x8CA6, 0x8CA7, 0x8CAA, 0x8E25, 0x8F36, 0x8F37,
};

/// pname values Chrome answers with a boolean (fresh-context state).
pub const boolean_pnames = [_]u32{
    0x0B44, 0x0B71, 0x0B72, 0x0B90, 0x0BD0, 0x0BE2, 0x0C11, 0x8037, 0x809E, 0x80A0,
    0x80AB, 0x9240, 0x9241,
};

/// The two booleans a fresh context answers with true: DEPTH_WRITEMASK and
/// DITHER. Every other boolean pname starts false.
pub const default_true_pnames = [_]u32{ 0x0B72, 0x0BD0 };

pub fn isKnown(pnames: []const u32, pname: u32) bool {
    return std.mem.indexOfScalar(u32, pnames, pname) != null;
}

/// Fresh-context GL state where the answer is not 0 or false: the WebGL 1.0
/// defaults, which are the same on every backend (measured on a stock Chrome
/// 158; booleans live in boolean_pnames, the vector-valued ones in
/// webapi/WebGL.zig commonParameter). pname and value are decimal so a wrong
/// hex digit cannot hide.
pub const StateDefault = struct { pname: u32, value: i64 };

pub const state_defaults = [_]StateDefault{
    .{ .pname = 2849, .value = 1 }, // LINE_WIDTH
    .{ .pname = 2885, .value = 1029 }, // CULL_FACE_MODE: BACK
    .{ .pname = 2886, .value = 2305 }, // FRONT_FACE: CCW
    .{ .pname = 2931, .value = 1 }, // DEPTH_CLEAR_VALUE
    .{ .pname = 2932, .value = 513 }, // DEPTH_FUNC: LESS
    .{ .pname = 2962, .value = 519 }, // STENCIL_FUNC: ALWAYS
    .{ .pname = 2963, .value = 4294967295 }, // STENCIL_VALUE_MASK
    .{ .pname = 2964, .value = 7680 }, // STENCIL_FAIL: KEEP
    .{ .pname = 2965, .value = 7680 }, // STENCIL_PASS_DEPTH_FAIL: KEEP
    .{ .pname = 2966, .value = 7680 }, // STENCIL_PASS_DEPTH_PASS: KEEP
    .{ .pname = 2968, .value = 4294967295 }, // STENCIL_WRITEMASK
    .{ .pname = 3317, .value = 4 }, // UNPACK_ALIGNMENT
    .{ .pname = 3333, .value = 4 }, // PACK_ALIGNMENT
    .{ .pname = 32777, .value = 32774 }, // BLEND_EQUATION_RGB: FUNC_ADD
    .{ .pname = 32938, .value = 1 }, // SAMPLE_COVERAGE_VALUE
    .{ .pname = 32969, .value = 1 }, // BLEND_SRC_RGB: ONE
    .{ .pname = 32971, .value = 1 }, // BLEND_SRC_ALPHA: ONE
    .{ .pname = 33170, .value = 4352 }, // GENERATE_MIPMAP_HINT: DONT_CARE
    .{ .pname = 34016, .value = 33984 }, // ACTIVE_TEXTURE: TEXTURE0
    .{ .pname = 34816, .value = 519 }, // STENCIL_BACK_FUNC: ALWAYS
    .{ .pname = 34817, .value = 7680 }, // STENCIL_BACK_FAIL: KEEP
    .{ .pname = 34818, .value = 7680 }, // STENCIL_BACK_PASS_DEPTH_FAIL: KEEP
    .{ .pname = 34819, .value = 7680 }, // STENCIL_BACK_PASS_DEPTH_PASS: KEEP
    .{ .pname = 34877, .value = 32774 }, // BLEND_EQUATION_ALPHA: FUNC_ADD
    .{ .pname = 35738, .value = 5121 }, // IMPLEMENTATION_COLOR_READ_TYPE: UNSIGNED_BYTE
    .{ .pname = 35739, .value = 6408 }, // IMPLEMENTATION_COLOR_READ_FORMAT: RGBA
    .{ .pname = 36004, .value = 4294967295 }, // STENCIL_BACK_VALUE_MASK
    .{ .pname = 36005, .value = 4294967295 }, // STENCIL_BACK_WRITEMASK
    .{ .pname = 37443, .value = 37444 }, // UNPACK_COLORSPACE_CONVERSION_WEBGL: BROWSER_DEFAULT_WEBGL
};

/// The WebGL2 additions to state_defaults.
pub const webgl2_state_defaults = [_]StateDefault{
    .{ .pname = 3074, .value = 1029 }, // READ_BUFFER: BACK
    .{ .pname = 35723, .value = 4352 }, // FRAGMENT_SHADER_DERIVATIVE_HINT: DONT_CARE
    .{ .pname = 35076, .value = -8 }, // MIN_PROGRAM_TEXEL_OFFSET (an ES 3.0 constant)
    .{ .pname = 35077, .value = 7 }, // MAX_PROGRAM_TEXEL_OFFSET (an ES 3.0 constant)
};

pub fn stateDefault(pname: u32, webgl2: bool) ?i64 {
    for (state_defaults) |d| {
        if (d.pname == pname) return d.value;
    }
    if (webgl2) {
        for (webgl2_state_defaults) |d| {
            if (d.pname == pname) return d.value;
        }
    }
    return null;
}

pub const Precision = struct {
    range_min: i32,
    range_max: i32,
    precision: i32,
};

/// Mesa i915-class answers: every float level answers the HIGH values
/// (bladebro's gl-precision-remap check pins M==H and L==H for this
/// profile class).
pub fn shaderPrecisionFloat(_: u32) Precision {
    return .{ .range_min = 127, .range_max = 127, .precision = 23 };
}

pub fn shaderPrecisionInt(_: u32) Precision {
    return .{ .range_min = 31, .range_max = 30, .precision = 0 };
}

pub const max_samples: u32 = 16; // 36183 (gl2)
/// WebGL2-only limits of the same ADL GT2 / Mesa class.
pub const max_draw_buffers: u32 = 8; // 34852
pub const max_color_attachments: u32 = 8; // 36063
pub const max_array_texture_layers: u32 = 2048; // 35071
pub const max_transform_feedback_interleaved_components: u32 = 64; // 35978
pub const max_transform_feedback_separate_attribs: u32 = 4; // 35979
pub const max_3d_texture_size: u32 = 2048; // 32883
/// MAX_RENDERBUFFER_SIZE tracks MAX_TEXTURE_SIZE on this driver class.
pub const max_renderbuffer_size: u32 = 16384; // 34024
/// The default framebuffer is multisampled, matching the antialias: true
/// the context attributes report.
pub const sample_buffers: u32 = 1; // 32936
pub const samples: u32 = 4; // 32937
pub const red_bits: u32 = 8;
pub const green_bits: u32 = 8;
pub const blue_bits: u32 = 8;
pub const alpha_bits: u32 = 8;
pub const depth_bits: u32 = 24;
pub const stencil_bits: u32 = 0;
pub const subpixel_bits: u32 = 4;

pub const ContextAttributes = struct {
    alpha: bool = true,
    antialias: bool = true,
    depth: bool = true,
    desynchronized: bool = false,
    failIfMajorPerformanceCaveat: bool = false,
    powerPreference: []const u8 = "default",
    premultipliedAlpha: bool = true,
    preserveDrawingBuffer: bool = false,
    stencil: bool = false,
    xrCompatible: bool = false,
};

test "profile coherence basics" {
    try std.testing.expect(parameterInt(0x0D33).? == 16384);
    try std.testing.expect(max_combined_texture_image_units == 64);
}

test "pname tables are measured Chrome sets, sorted and inclusive" {
    // sorted: isKnown may become a binary search
    for ([_][]const u32{ &webgl1_pnames, &webgl2_pnames, &webgl1_binding_pnames, &webgl2_binding_pnames }) |list| {
        for (list[1..], list[0 .. list.len - 1]) |a, b| try std.testing.expect(a > b);
    }
    // every profile answer is a pname Chrome answers for that generation
    for ([_]u32{ 0x1F00, 0x1F01, 0x1F02, 0x8B8C, 0x0D33, 0x851C, 0x8869, 0x8DFB, 0x8DFC, 0x8DFD, 0x8B4C, 0x8872, 0x8B4D, 0x0D3A, 0x846D, 0x846E, 0x84E8, 0x80A8, 0x80A9, 0x0D50, 0x0D52, 0x0D53, 0x0D54, 0x0D55, 0x0D56, 0x0D57 }) |pname| {
        try std.testing.expect(isKnown(&webgl1_pnames, pname));
    }
    for ([_]u32{ 0x8824, 0x8CDF, 0x88FF, 0x8C8A, 0x8C8B, 0x8073, 0x8D57 }) |pname| {
        try std.testing.expect(isKnown(&webgl2_pnames, pname));
        try std.testing.expect(!isKnown(&webgl1_pnames, pname));
    }
    // WebGL2 answers everything WebGL1 does
    for (webgl1_pnames) |pname| try std.testing.expect(isKnown(&webgl2_pnames, pname));
    for (boolean_pnames) |pname| try std.testing.expect(isKnown(&webgl1_pnames, pname));
    // the enum constants the tables are keyed by (transcribed from the GL
    // headers in decimal, so a wrong hex digit cannot hide)
    try std.testing.expectEqual(@as(u32, 3386), 0x0D3A); // MAX_VIEWPORT_DIMS
    try std.testing.expectEqual(@as(u32, 3408), 0x0D50); // SUBPIXEL_BITS
    try std.testing.expectEqual(@as(u32, 3410), 0x0D52); // RED_BITS
    try std.testing.expectEqual(@as(u32, 3415), 0x0D57); // STENCIL_BITS
    try std.testing.expectEqual(@as(u32, 33901), 0x846D); // ALIASED_POINT_SIZE_RANGE
    try std.testing.expectEqual(@as(u32, 33902), 0x846E); // ALIASED_LINE_WIDTH_RANGE
    try std.testing.expectEqual(@as(u32, 34024), 0x84E8); // MAX_RENDERBUFFER_SIZE
    try std.testing.expectEqual(@as(u32, 34852), 0x8824); // MAX_DRAW_BUFFERS
    try std.testing.expectEqual(@as(u32, 36063), 0x8CDF); // MAX_COLOR_ATTACHMENTS
    try std.testing.expectEqual(@as(u32, 35071), 0x88FF); // MAX_ARRAY_TEXTURE_LAYERS
    try std.testing.expectEqual(@as(u32, 35978), 0x8C8A); // MAX_TRANSFORM_FEEDBACK_INTERLEAVED_COMPONENTS
    try std.testing.expectEqual(@as(u32, 35979), 0x8C8B); // MAX_TRANSFORM_FEEDBACK_SEPARATE_ATTRIBS
    try std.testing.expectEqual(@as(u32, 32883), 0x8073); // MAX_3D_TEXTURE_SIZE
    try std.testing.expectEqual(@as(u32, 36183), 0x8D57); // MAX_SAMPLES
    try std.testing.expectEqual(@as(u32, 37445), UNMASKED_VENDOR_WEBGL);
    try std.testing.expectEqual(@as(u32, 37446), UNMASKED_RENDERER_WEBGL);
    try std.testing.expectEqual(@as(u32, 1280), INVALID_ENUM);
    // the boolean and vector state pnames, by their GL names
    try std.testing.expectEqual(@as(u32, 2884), 0x0B44); // CULL_FACE
    try std.testing.expectEqual(@as(u32, 2929), 0x0B71); // DEPTH_TEST
    try std.testing.expectEqual(@as(u32, 2930), 0x0B72); // DEPTH_WRITEMASK
    try std.testing.expectEqual(@as(u32, 2960), 0x0B90); // STENCIL_TEST
    try std.testing.expectEqual(@as(u32, 3024), 0x0BD0); // DITHER
    try std.testing.expectEqual(@as(u32, 3042), 0x0BE2); // BLEND
    try std.testing.expectEqual(@as(u32, 3089), 0x0C11); // SCISSOR_TEST
    try std.testing.expectEqual(@as(u32, 32823), 0x8037); // POLYGON_OFFSET_FILL
    try std.testing.expectEqual(@as(u32, 32926), 0x809E); // SAMPLE_ALPHA_TO_COVERAGE
    try std.testing.expectEqual(@as(u32, 32928), 0x80A0); // SAMPLE_COVERAGE
    try std.testing.expectEqual(@as(u32, 32939), 0x80AB); // SAMPLE_COVERAGE_INVERT
    try std.testing.expectEqual(@as(u32, 37440), 0x9240); // UNPACK_FLIP_Y_WEBGL
    try std.testing.expectEqual(@as(u32, 37441), 0x9241); // UNPACK_PREMULTIPLY_ALPHA_WEBGL
    try std.testing.expectEqual(@as(u32, 32773), 0x8005); // BLEND_COLOR
    try std.testing.expectEqual(@as(u32, 3106), 0x0C22); // COLOR_CLEAR_VALUE
    try std.testing.expectEqual(@as(u32, 2928), 0x0B70); // DEPTH_RANGE
    try std.testing.expectEqual(@as(u32, 3107), 0x0C23); // COLOR_WRITEMASK
    try std.testing.expectEqual(@as(u32, 34467), 0x86A3); // COMPRESSED_TEXTURE_FORMATS
    // every state default is a pname of its generation, and none is a boolean
    for (state_defaults) |d| {
        try std.testing.expect(isKnown(&webgl1_pnames, d.pname));
        try std.testing.expect(!isKnown(&boolean_pnames, d.pname));
    }
    for (webgl2_state_defaults) |d| try std.testing.expect(isKnown(&webgl2_pnames, d.pname));
    // the defaults the GL names pin (pname and answer both decimal)
    try std.testing.expectEqual(@as(?i64, 2305), stateDefault(2886, false)); // FRONT_FACE: CCW
    try std.testing.expectEqual(@as(?i64, 33984), stateDefault(34016, false)); // ACTIVE_TEXTURE: TEXTURE0
    try std.testing.expectEqual(@as(?i64, -8), stateDefault(35076, true)); // MIN_PROGRAM_TEXEL_OFFSET
    try std.testing.expectEqual(@as(?i64, null), stateDefault(35076, false));
    try std.testing.expectEqual(@as(?i64, null), stateDefault(3042, false)); // BLEND is a boolean, not here
}
