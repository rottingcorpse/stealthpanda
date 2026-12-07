// STEALTHPANDA: src/stealth/webapi/WebGL.zig
// Fingerprint-grade WebGL surface. Stock lightpanda answers getParameter
// with "" and Canvas.getContext('webgl') returns null — creepjs reports the
// whole WebGL block "blocked", bot.sannysoft shows "Canvas has no webgl
// context", and bladebro's vectors/battery fail every gl* probe.
//
// This module supplies the *identity* half of WebGL: every parameter,
// extension, precision and attribute answer comes from
// src/stealth/gl_profile.zig (one coherent profile — same answers in
// window, worker and iframe contexts). Drawing operations are no-op
// successes (fingerprint detectors read parameters; they do not diff
// rendered pixels against a reference GPU — creepjs hashes our canvas and
// compares it to ITSELF for stability, which no-ops satisfy).
//
// getParameter follows the native semantics BladeBro v4.9.1's oracle battery
// pins (its 2026-11-17 "preserve native WebGL null returns" change): a pname
// the context generation does not answer is null, never 0; UNMASKED_VENDOR/
// RENDERER_WEBGL stay null until WEBGL_debug_renderer_info is enabled on
// that context; the extension object is one per context ([SameObject]).
//
// New file in the stealthpanda fork (AGPL-3.0); no bladebro code.

const std = @import("std");

const js = @import("../../browser/js/js.zig");
const gl = @import("../gl_profile.zig");
const Frame = @import("../../browser/Frame.zig");

pub fn registerTypes() []const type {
    return &.{ ShaderPrecisionFormat, WebGL2RenderingContext, WebGL2DebugRendererInfo };
}

/// WEBGL_debug_renderer_info extension object for webgl2 contexts. Chrome's
/// interface is WebGLDebugRendererInfo (Object.prototype.toString tag and
/// constructor name); it is not a window global.
pub const WebGL2DebugRendererInfo = struct {
    _pad: bool = false,

    pub const JsApi = struct {
        pub const bridge = js.Bridge(WebGL2DebugRendererInfo);

        pub const Meta = struct {
            pub const name = "WebGLDebugRendererInfo";
            pub var class_id: bridge.ClassId = undefined;
        };

        pub const UNMASKED_VENDOR_WEBGL = bridge.property(0x9245, .{ .template = false });
        pub const UNMASKED_RENDERER_WEBGL = bridge.property(0x9246, .{ .template = false });
    };
};

/// The probe-relevant + commonly feature-detected method names every real
/// WebGL context answers (kept identical for WebGL1 and WebGL2 contexts).
const COMMON_NOOP_METHODS = [_][]const u8{
    "activeTexture",                     "attachShader",         "bindAttribLocation",
    "bindBuffer",                        "bindFramebuffer",      "bindRenderbuffer",
    "bindTexture",                       "blendColor",           "blendEquation",
    "blendEquationSeparate",             "blendFunc",            "blendFuncSeparate",
    "bufferData",                        "bufferSubData",        "checkFramebufferStatus",
    "clear",                             "clearColor",           "clearDepth",
    "clearStencil",                      "colorMask",            "compileShader",
    "copyTexImage2D",                    "copyTexSubImage2D",    "cullFace",
    "deleteBuffer",                      "deleteFramebuffer",    "deleteProgram",
    "deleteRenderbuffer",                "deleteShader",         "deleteTexture",
    "depthFunc",                         "depthMask",            "depthRange",
    "detachShader",                      "disable",              "disableVertexAttribArray",
    "drawArrays",                        "drawElements",         "enable",
    "enableVertexAttribArray",           "finish",               "flush",
    "framebufferRenderbuffer",           "framebufferTexture2D", "frontFace",
    "generateMipmap",                    "getBufferParameter",   "getError",
    "getFramebufferAttachmentParameter", "getProgramParameter",  "getProgramInfoLog",
    "getRenderbufferParameter",          "getShaderInfoLog",     "getShaderParameter",
    "getShaderSource",                   "getTexParameter",      "getUniform",
    "getUniformLocation",                "getVertexAttrib",      "getVertexAttribOffset",
    "hint",                              "isBuffer",             "isEnabled",
    "isFramebuffer",                     "isProgram",            "isRenderbuffer",
    "isShader",                          "isTexture",            "lineWidth",
    "linkProgram",                       "pixelStorei",          "polygonOffset",
    "readPixels",                        "renderbufferStorage",  "sampleCoverage",
    "scissor",                           "shaderSource",         "stencilFunc",
    "stencilMask",                       "stencilOp",            "texImage2D",
    "texParameterf",                     "texParameteri",        "texSubImage2D",
    "uniform1f",                         "uniform2f",            "uniform3f",
    "uniform4f",                         "useProgram",           "validateProgram",
    "vertexAttrib1f",                    "vertexAttribPointer",  "viewport",
};

pub const ShaderPrecisionFormat = struct {
    _range_min: i32,
    _range_max: i32,
    _precision: i32,

    fn getRangeMin(self: *const ShaderPrecisionFormat) u32 {
        return @intCast(self._range_min);
    }

    fn getRangeMax(self: *const ShaderPrecisionFormat) u32 {
        return @intCast(self._range_max);
    }

    fn getPrecision(self: *const ShaderPrecisionFormat) u32 {
        return @intCast(self._precision);
    }

    pub const JsApi = struct {
        pub const bridge = js.Bridge(ShaderPrecisionFormat);

        pub const Meta = struct {
            pub const name = "WebGLShaderPrecisionFormat";
            pub var class_id: bridge.ClassId = undefined;
        };

        pub const rangeMin = bridge.accessor(ShaderPrecisionFormat.getRangeMin, null, .{});
        pub const rangeMax = bridge.accessor(ShaderPrecisionFormat.getRangeMax, null, .{});
        pub const precision = bridge.accessor(ShaderPrecisionFormat.getPrecision, null, .{});
    };
};

/// Polymorphic getParameter answer. The bridge serializes a tagged union
/// as its active payload (Local.zig zigValueToJs .@"union" branch).
pub const GLValue = union(enum) {
    str: []const u8,
    int: u32,
    /// A negative GL answer (MIN_PROGRAM_TEXEL_OFFSET is -8).
    sint: i64,
    boolean: bool,
    /// Chrome answers MAX_VIEWPORT_DIMS with a fresh Int32Array(2).
    int32s: js.TypedArray(i32),
    /// ...and the ALIASED_* ranges, BLEND_COLOR, COLOR_CLEAR_VALUE and
    /// DEPTH_RANGE with a fresh Float32Array.
    float32s: js.TypedArray(f32),
    /// COMPRESSED_TEXTURE_FORMATS: an empty Uint32Array until a
    /// compressed-texture extension is enabled.
    uint32s: js.TypedArray(u32),
    /// COLOR_WRITEMASK: a plain Array of four booleans, as in Chrome.
    bools: [4]bool,
};

/// Which context generation is asking, and what was enabled on it.
pub const ContextFlags = struct {
    webgl2: bool = false,
    /// WEBGL_debug_renderer_info was enabled on this context by getExtension.
    debug_renderer_info: bool = false,
};

/// A getParameter answer. `value` is null where Chrome answers null: either
/// the pname is invalid for the context (`invalid_enum`, which a WebGL2
/// context reports once from getError), or it is an object binding with
/// nothing bound.
pub const Parameter = struct {
    value: ?GLValue = null,
    invalid_enum: bool = false,
};

/// The file-level getParameter, under a second name: WebGL2RenderingContext
/// has a getParameter of its own, which would make the call ambiguous.
const getParameterShared = getParameter;

const max_viewport_dims = [2]i32{ 16384, 16384 };
const aliased_point_size_range = [2]f32{ 1, 255 };
const aliased_line_width_range = [2]f32{ 1, 1 };
const zeros: [4]f32 = @splat(0);
const depth_range: [2]f32 = .{ 0, 1 };
const no_compressed_formats = [0]u32{};

/// getParameter, shared by WebGL1 and WebGL2 contexts.
pub fn getParameter(pname: u32, ctx: ContextFlags) Parameter {
    // An extension's enums are answered only once it is enabled on this context.
    switch (pname) {
        gl.UNMASKED_VENDOR_WEBGL => return if (ctx.debug_renderer_info)
            .{ .value = .{ .str = gl.unmasked_vendor } }
        else
            .{ .invalid_enum = true },
        gl.UNMASKED_RENDERER_WEBGL => return if (ctx.debug_renderer_info)
            .{ .value = .{ .str = gl.unmasked_renderer } }
        else
            .{ .invalid_enum = true },
        else => {},
    }

    // Any other pname outside the generation's set (measured on Chrome, see
    // gl_profile.zig) is unknown: null, as Chrome answers it.
    const known = if (ctx.webgl2) &gl.webgl2_pnames else &gl.webgl1_pnames;
    if (!gl.isKnown(known, pname)) {
        const bindings = if (ctx.webgl2) &gl.webgl2_binding_pnames else &gl.webgl1_binding_pnames;
        return if (gl.isKnown(bindings, pname)) .{} else .{ .invalid_enum = true };
    }

    if (ctx.webgl2) {
        if (webgl2Parameter(pname)) |value| return .{ .value = value };
    }
    if (commonParameter(pname)) |value| return .{ .value = value };
    // Fresh-context GL state: the WebGL defaults, the same on every backend.
    if (gl.stateDefault(pname, ctx.webgl2)) |value| {
        return .{ .value = if (value < 0) .{ .sint = value } else .{ .int = @intCast(value) } };
    }
    // A pname Chrome answers but the profile has no value for keeps the
    // fork's long-standing 0 (disclosed in SUPPORT-MATRIX.md).
    return .{ .value = .{ .int = 0 } };
}

/// Answers of both generations (the WebGL1 profile).
fn commonParameter(pname: u32) ?GLValue {
    if (gl.parameterString(pname)) |s| return .{ .str = s };
    if (gl.parameterInt(pname)) |v| return .{ .int = v };
    return switch (pname) {
        0x0D3A => .{ .int32s = .{ .values = &max_viewport_dims } }, // MAX_VIEWPORT_DIMS
        0x846D => .{ .float32s = .{ .values = &aliased_point_size_range } }, // ALIASED_POINT_SIZE_RANGE
        0x846E => .{ .float32s = .{ .values = &aliased_line_width_range } }, // ALIASED_LINE_WIDTH_RANGE
        0x0D50 => .{ .int = gl.subpixel_bits }, // SUBPIXEL_BITS
        0x0D52 => .{ .int = gl.red_bits }, // RED_BITS
        0x0D53 => .{ .int = gl.green_bits }, // GREEN_BITS
        0x0D54 => .{ .int = gl.blue_bits }, // BLUE_BITS
        0x0D55 => .{ .int = gl.alpha_bits }, // ALPHA_BITS
        0x0D56 => .{ .int = gl.depth_bits }, // DEPTH_BITS
        0x0D57 => .{ .int = gl.stencil_bits }, // STENCIL_BITS
        0x84E8 => .{ .int = gl.max_renderbuffer_size }, // MAX_RENDERBUFFER_SIZE
        0x80A8 => .{ .int = gl.sample_buffers }, // SAMPLE_BUFFERS
        0x80A9 => .{ .int = gl.samples }, // SAMPLES
        0x8005 => .{ .float32s = .{ .values = &zeros } }, // BLEND_COLOR
        0x0C22 => .{ .float32s = .{ .values = &zeros } }, // COLOR_CLEAR_VALUE
        0x0B70 => .{ .float32s = .{ .values = &depth_range } }, // DEPTH_RANGE
        0x0C23 => .{ .bools = .{ true, true, true, true } }, // COLOR_WRITEMASK
        0x86A3 => .{ .uint32s = .{ .values = &no_compressed_formats } }, // COMPRESSED_TEXTURE_FORMATS
        else => blk: {
            // The state booleans: Chrome answers a boolean, true only for
            // DEPTH_WRITEMASK and DITHER on a fresh context.
            if (gl.isKnown(&gl.boolean_pnames, pname)) {
                break :blk .{ .boolean = gl.isKnown(&gl.default_true_pnames, pname) };
            }
            break :blk null;
        },
    };
}

/// Answers only a WebGL2 context gives (it is asked before commonParameter).
fn webgl2Parameter(pname: u32) ?GLValue {
    return switch (pname) {
        0x1F02 => .{ .str = gl.version_webgl2 }, // VERSION
        0x8B8C => .{ .str = gl.shading_language_version_webgl2 }, // SHADING_LANGUAGE_VERSION
        0x8824 => .{ .int = gl.max_draw_buffers }, // MAX_DRAW_BUFFERS
        0x8CDF => .{ .int = gl.max_color_attachments }, // MAX_COLOR_ATTACHMENTS
        0x88FF => .{ .int = gl.max_array_texture_layers }, // MAX_ARRAY_TEXTURE_LAYERS
        0x8C80 => .{ .int = 4 }, // MAX_TRANSFORM_FEEDBACK_SEPARATE_COMPONENTS
        0x8C8A => .{ .int = gl.max_transform_feedback_interleaved_components }, // MAX_TRANSFORM_FEEDBACK_INTERLEAVED_COMPONENTS
        0x8C8B => .{ .int = gl.max_transform_feedback_separate_attribs }, // MAX_TRANSFORM_FEEDBACK_SEPARATE_ATTRIBS
        0x8073 => .{ .int = gl.max_3d_texture_size }, // MAX_3D_TEXTURE_SIZE
        0x8D57 => .{ .int = gl.max_samples }, // MAX_SAMPLES
        // the component counts are four times the profile's vector limits
        0x8B4B => .{ .int = 4 * 31 }, // MAX_VARYING_COMPONENTS (31 vectors)
        0x8B4A => .{ .int = 4 * 4096 }, // MAX_VERTEX_UNIFORM_COMPONENTS (4096 vectors)
        0x8B49 => .{ .int = 4 * 1024 }, // MAX_FRAGMENT_UNIFORM_COMPONENTS (1024 vectors)
        // RASTERIZER_DISCARD (35977), TRANSFORM_FEEDBACK_PAUSED (36387),
        // TRANSFORM_FEEDBACK_ACTIVE (36388)
        0x8C89, 0x8E23, 0x8E24 => .{ .boolean = false },
        else => null,
    };
}

test "getParameter answers null where Chrome does" {
    const webgl1 = ContextFlags{};
    // a WebGL2-only enum on a WebGL1 context: null + INVALID_ENUM, never 0
    try std.testing.expectEqual(@as(?GLValue, null), getParameter(36183, webgl1).value);
    try std.testing.expect(getParameter(36183, webgl1).invalid_enum);
    try std.testing.expectEqual(@as(?GLValue, .{ .int = gl.max_samples }), getParameter(36183, .{ .webgl2 = true }).value);
    // unknown values
    for ([_]u32{ 0, 0x1234, 0xDEADBEEF, 3402 }) |pname| {
        const r = getParameter(pname, webgl1);
        try std.testing.expectEqual(@as(?GLValue, null), r.value);
        try std.testing.expect(r.invalid_enum);
        try std.testing.expect(getParameter(pname, .{ .webgl2 = true }).invalid_enum);
    }
    // UNMASKED_*: null until WEBGL_debug_renderer_info is enabled on the context
    const gated = getParameter(gl.UNMASKED_RENDERER_WEBGL, webgl1);
    try std.testing.expectEqual(@as(?GLValue, null), gated.value);
    try std.testing.expect(gated.invalid_enum);
    const enabled = getParameter(gl.UNMASKED_RENDERER_WEBGL, .{ .debug_renderer_info = true });
    try std.testing.expect(!enabled.invalid_enum);
    try std.testing.expectEqualStrings(gl.unmasked_renderer, enabled.value.?.str);
    try std.testing.expectEqualStrings(gl.unmasked_vendor, getParameter(gl.UNMASKED_VENDOR_WEBGL, .{ .webgl2 = true, .debug_renderer_info = true }).value.?.str);
    // a WebGL1 binding pname is valid, and null while nothing is bound
    const binding = getParameter(0x8894, webgl1); // ARRAY_BUFFER_BINDING
    try std.testing.expectEqual(@as(?GLValue, null), binding.value);
    try std.testing.expect(!binding.invalid_enum);
    // every pname of the measured sets is answered without INVALID_ENUM
    for (gl.webgl1_pnames) |pname| try std.testing.expect(!getParameter(pname, webgl1).invalid_enum);
    for (gl.webgl2_pnames) |pname| try std.testing.expect(!getParameter(pname, .{ .webgl2 = true }).invalid_enum);
}

test "getParameter profile answers keep their GL types" {
    const webgl1 = ContextFlags{};
    const webgl2 = ContextFlags{ .webgl2 = true };
    const cases = [_]struct { ctx: ContextFlags, pname: u32, want: GLValue }{
        .{ .ctx = webgl1, .pname = 3408, .want = .{ .int = 4 } }, // SUBPIXEL_BITS
        .{ .ctx = webgl1, .pname = 3410, .want = .{ .int = 8 } }, // RED_BITS
        .{ .ctx = webgl1, .pname = 3411, .want = .{ .int = 8 } }, // GREEN_BITS
        .{ .ctx = webgl1, .pname = 3412, .want = .{ .int = 8 } }, // BLUE_BITS
        .{ .ctx = webgl1, .pname = 3413, .want = .{ .int = 8 } }, // ALPHA_BITS
        .{ .ctx = webgl1, .pname = 3414, .want = .{ .int = 24 } }, // DEPTH_BITS
        .{ .ctx = webgl1, .pname = 3415, .want = .{ .int = 0 } }, // STENCIL_BITS
        .{ .ctx = webgl1, .pname = 34024, .want = .{ .int = 16384 } }, // MAX_RENDERBUFFER_SIZE
        .{ .ctx = webgl1, .pname = 32936, .want = .{ .int = 1 } }, // SAMPLE_BUFFERS
        .{ .ctx = webgl1, .pname = 32937, .want = .{ .int = 4 } }, // SAMPLES
        .{ .ctx = webgl1, .pname = 2930, .want = .{ .boolean = true } }, // DEPTH_WRITEMASK
        .{ .ctx = webgl1, .pname = 3024, .want = .{ .boolean = true } }, // DITHER
        .{ .ctx = webgl1, .pname = 3042, .want = .{ .boolean = false } }, // BLEND
        .{ .ctx = webgl2, .pname = 35977, .want = .{ .boolean = false } }, // RASTERIZER_DISCARD
        .{ .ctx = webgl2, .pname = 34852, .want = .{ .int = 8 } }, // MAX_DRAW_BUFFERS
        .{ .ctx = webgl2, .pname = 36063, .want = .{ .int = 8 } }, // MAX_COLOR_ATTACHMENTS
        .{ .ctx = webgl2, .pname = 35071, .want = .{ .int = 2048 } }, // MAX_ARRAY_TEXTURE_LAYERS
        .{ .ctx = webgl2, .pname = 32883, .want = .{ .int = 2048 } }, // MAX_3D_TEXTURE_SIZE
        .{ .ctx = webgl2, .pname = 35978, .want = .{ .int = 64 } }, // MAX_TRANSFORM_FEEDBACK_INTERLEAVED_COMPONENTS
        .{ .ctx = webgl2, .pname = 35979, .want = .{ .int = 4 } }, // MAX_TRANSFORM_FEEDBACK_SEPARATE_ATTRIBS
        .{ .ctx = webgl1, .pname = 2886, .want = .{ .int = 2305 } }, // FRONT_FACE
        .{ .ctx = webgl1, .pname = 34016, .want = .{ .int = 33984 } }, // ACTIVE_TEXTURE
        .{ .ctx = webgl1, .pname = 2963, .want = .{ .int = 4294967295 } }, // STENCIL_VALUE_MASK
        .{ .ctx = webgl2, .pname = 3074, .want = .{ .int = 1029 } }, // READ_BUFFER
        .{ .ctx = webgl2, .pname = 35077, .want = .{ .int = 7 } }, // MAX_PROGRAM_TEXEL_OFFSET
        .{ .ctx = webgl2, .pname = 35968, .want = .{ .int = 4 } }, // MAX_TRANSFORM_FEEDBACK_SEPARATE_COMPONENTS
        .{ .ctx = webgl2, .pname = 35659, .want = .{ .int = 124 } }, // MAX_VARYING_COMPONENTS
        .{ .ctx = webgl2, .pname = 35658, .want = .{ .int = 16384 } }, // MAX_VERTEX_UNIFORM_COMPONENTS
        .{ .ctx = webgl2, .pname = 35657, .want = .{ .int = 4096 } }, // MAX_FRAGMENT_UNIFORM_COMPONENTS
    };
    for (cases) |case| {
        const r = getParameter(case.pname, case.ctx);
        try std.testing.expect(!r.invalid_enum);
        try std.testing.expectEqual(case.want, r.value.?);
    }
    // the WebGL1 booleans are booleans, both generations
    for (gl.boolean_pnames) |pname| {
        for ([_]ContextFlags{ webgl1, webgl2 }) |ctx| {
            try std.testing.expect(getParameter(pname, ctx).value.? == .boolean);
        }
    }
    // typed answers: a WebGL2 context names the ES 3.0 backend
    try std.testing.expectEqualStrings("WebGL 2.0 (OpenGL ES 3.0 Chromium)", getParameter(0x1F02, webgl2).value.?.str);
    try std.testing.expectEqualStrings("WebGL GLSL ES 3.00 (OpenGL ES GLSL ES 3.0 Chromium)", getParameter(0x8B8C, webgl2).value.?.str);
    try std.testing.expectEqualStrings(gl.version, getParameter(0x1F02, webgl1).value.?.str);
    try std.testing.expectEqualSlices(i32, &.{ 16384, 16384 }, getParameter(3386, webgl1).value.?.int32s.values); // MAX_VIEWPORT_DIMS
    try std.testing.expectEqualSlices(f32, &.{ 1, 255 }, getParameter(33901, webgl1).value.?.float32s.values); // ALIASED_POINT_SIZE_RANGE
    try std.testing.expectEqualSlices(f32, &.{ 1, 1 }, getParameter(33902, webgl2).value.?.float32s.values); // ALIASED_LINE_WIDTH_RANGE
    // fresh-context state
    try std.testing.expectEqual(@as(i64, -8), getParameter(35076, webgl2).value.?.sint); // MIN_PROGRAM_TEXEL_OFFSET
    try std.testing.expectEqualSlices(f32, &.{ 0, 1 }, getParameter(2928, webgl1).value.?.float32s.values); // DEPTH_RANGE
    try std.testing.expectEqualSlices(f32, &.{ 0, 0, 0, 0 }, getParameter(32773, webgl1).value.?.float32s.values); // BLEND_COLOR
    try std.testing.expect(getParameter(3107, webgl1).value.? == .bools); // COLOR_WRITEMASK
    try std.testing.expectEqual(@as(usize, 0), getParameter(34467, webgl1).value.?.uint32s.values.len); // COMPRESSED_TEXTURE_FORMATS
    // MIN_PROGRAM_TEXEL_OFFSET is WebGL2-only: unknown on WebGL1
    try std.testing.expect(getParameter(35076, webgl1).invalid_enum);
}

/// getShaderPrecisionFormat(shaderType, precisionType) — profile-driven.
/// Mesa i915 class: every float level answers the HIGH values (remap),
/// ints answer the int table.
pub fn precisionFor(shader_type: u32, precision_type: u32) *ShaderPrecisionFormat {
    _ = shader_type;
    return switch (precision_type) {
        36336, 36337, 36338 => &float_precision_instance, // LOW/MEDIUM/HIGH FLOAT
        else => &int_precision_instance, // int levels (and unknowns)
    };
}

var float_precision_instance: ShaderPrecisionFormat = blk: {
    const p = gl.shaderPrecisionFloat(36338);
    break :blk .{ ._range_min = p.range_min, ._range_max = p.range_max, ._precision = p.precision };
};

var int_precision_instance: ShaderPrecisionFormat = blk: {
    const p = gl.shaderPrecisionInt(36341);
    break :blk .{ ._range_min = p.range_min, ._range_max = p.range_max, ._precision = p.precision };
};

/// Context attributes (battery glCtxAttrs / vectors).
pub fn contextAttrs() gl.ContextAttributes {
    return .{};
}

pub const WebGL2RenderingContext = struct {
    _pad: bool = false,
    /// STEALTHPANDA: per-context extension state, see getExtension.
    _debug_renderer_info: ?*WebGL2DebugRendererInfo = null,
    /// The GL error the last invalid getParameter raised, reported once.
    _error: u32 = 0,

    fn getParameter(self: *WebGL2RenderingContext, pname: u32) ?GLValue {
        const r = getParameterShared(pname, .{
            .webgl2 = true,
            .debug_renderer_info = self._debug_renderer_info != null,
        });
        if (r.invalid_enum) self._error = gl.INVALID_ENUM;
        return r.value;
    }

    fn getSupportedExtensions(_: *const WebGL2RenderingContext) []const []const u8 {
        return &gl.webgl2_extensions;
    }

    fn getShaderPrecisionFormat(_: *const WebGL2RenderingContext, shader_type: u32, precision_type: u32) *ShaderPrecisionFormat {
        return precisionFor(shader_type, precision_type);
    }

    fn getContextAttributes(_: *const WebGL2RenderingContext) gl.ContextAttributes {
        return contextAttrs();
    }

    fn getError(self: *WebGL2RenderingContext) u32 {
        const err = self._error;
        self._error = 0;
        return err;
    }

    /// WEBGL_debug_renderer_info for webgl2 (the upstream Extension union
    /// only serves the WebGL1 class; glInfo's try/catch turns a missing
    /// method into a null context). [SameObject]: one object per context,
    /// and enabling it is what makes getParameter answer UNMASKED_*.
    fn getExtension(self: *WebGL2RenderingContext, name: []const u8, exec: *js.Execution) !?*WebGL2DebugRendererInfo {
        if (!std.mem.eql(u8, name, "WEBGL_debug_renderer_info")) return null;
        if (self._debug_renderer_info) |info| return info;
        const info = try exec._factory.create(WebGL2DebugRendererInfo{});
        self._debug_renderer_info = info;
        return info;
    }

    pub const JsApi = struct {
        pub const bridge = js.Bridge(WebGL2RenderingContext);

        pub const Meta = struct {
            pub const name = "WebGL2RenderingContext";
            // STEALTHPANDA: window global only when the stealth surface is
            // on — stock lightpanda has no webgl2 global and upstream's
            // PageStatus fixture counts it among the missing globals. The
            // class stays registered either way: canvas.getContext('webgl2')
            // returns instances of it.
            pub const stealth_global = true;
            pub var class_id: bridge.ClassId = undefined;
        };

        // STEALTHPANDA: every GL enum constant Chrome 158 exposes on
        // WebGL2RenderingContext.prototype (559 — it carries the WebGL1 base
        // set itself; the two prototypes are not chained), in its order and
        // with its values — read off the reference implementation with
        // Object.getOwnPropertyNames and getOwnPropertyDescriptor (data,
        // not code; regenerate rather than hand-edit). A constant missing
        // here leaves `g2.MAX_…` undefined and sends the probe into
        // getParameter(0), which is null.
        const prop = bridge.property;
        pub const DEPTH_BUFFER_BIT = prop(256, .{ .template = false });
        pub const STENCIL_BUFFER_BIT = prop(1024, .{ .template = false });
        pub const COLOR_BUFFER_BIT = prop(16384, .{ .template = false });
        pub const POINTS = prop(0, .{ .template = false });
        pub const LINES = prop(1, .{ .template = false });
        pub const LINE_LOOP = prop(2, .{ .template = false });
        pub const LINE_STRIP = prop(3, .{ .template = false });
        pub const TRIANGLES = prop(4, .{ .template = false });
        pub const TRIANGLE_STRIP = prop(5, .{ .template = false });
        pub const TRIANGLE_FAN = prop(6, .{ .template = false });
        pub const ZERO = prop(0, .{ .template = false });
        pub const ONE = prop(1, .{ .template = false });
        pub const SRC_COLOR = prop(768, .{ .template = false });
        pub const ONE_MINUS_SRC_COLOR = prop(769, .{ .template = false });
        pub const SRC_ALPHA = prop(770, .{ .template = false });
        pub const ONE_MINUS_SRC_ALPHA = prop(771, .{ .template = false });
        pub const DST_ALPHA = prop(772, .{ .template = false });
        pub const ONE_MINUS_DST_ALPHA = prop(773, .{ .template = false });
        pub const DST_COLOR = prop(774, .{ .template = false });
        pub const ONE_MINUS_DST_COLOR = prop(775, .{ .template = false });
        pub const SRC_ALPHA_SATURATE = prop(776, .{ .template = false });
        pub const FUNC_ADD = prop(32774, .{ .template = false });
        pub const BLEND_EQUATION = prop(32777, .{ .template = false });
        pub const BLEND_EQUATION_RGB = prop(32777, .{ .template = false });
        pub const BLEND_EQUATION_ALPHA = prop(34877, .{ .template = false });
        pub const FUNC_SUBTRACT = prop(32778, .{ .template = false });
        pub const FUNC_REVERSE_SUBTRACT = prop(32779, .{ .template = false });
        pub const BLEND_DST_RGB = prop(32968, .{ .template = false });
        pub const BLEND_SRC_RGB = prop(32969, .{ .template = false });
        pub const BLEND_DST_ALPHA = prop(32970, .{ .template = false });
        pub const BLEND_SRC_ALPHA = prop(32971, .{ .template = false });
        pub const CONSTANT_COLOR = prop(32769, .{ .template = false });
        pub const ONE_MINUS_CONSTANT_COLOR = prop(32770, .{ .template = false });
        pub const CONSTANT_ALPHA = prop(32771, .{ .template = false });
        pub const ONE_MINUS_CONSTANT_ALPHA = prop(32772, .{ .template = false });
        pub const BLEND_COLOR = prop(32773, .{ .template = false });
        pub const ARRAY_BUFFER = prop(34962, .{ .template = false });
        pub const ELEMENT_ARRAY_BUFFER = prop(34963, .{ .template = false });
        pub const ARRAY_BUFFER_BINDING = prop(34964, .{ .template = false });
        pub const ELEMENT_ARRAY_BUFFER_BINDING = prop(34965, .{ .template = false });
        pub const STREAM_DRAW = prop(35040, .{ .template = false });
        pub const STATIC_DRAW = prop(35044, .{ .template = false });
        pub const DYNAMIC_DRAW = prop(35048, .{ .template = false });
        pub const BUFFER_SIZE = prop(34660, .{ .template = false });
        pub const BUFFER_USAGE = prop(34661, .{ .template = false });
        pub const CURRENT_VERTEX_ATTRIB = prop(34342, .{ .template = false });
        pub const FRONT = prop(1028, .{ .template = false });
        pub const BACK = prop(1029, .{ .template = false });
        pub const FRONT_AND_BACK = prop(1032, .{ .template = false });
        pub const TEXTURE_2D = prop(3553, .{ .template = false });
        pub const CULL_FACE = prop(2884, .{ .template = false });
        pub const BLEND = prop(3042, .{ .template = false });
        pub const DITHER = prop(3024, .{ .template = false });
        pub const STENCIL_TEST = prop(2960, .{ .template = false });
        pub const DEPTH_TEST = prop(2929, .{ .template = false });
        pub const SCISSOR_TEST = prop(3089, .{ .template = false });
        pub const POLYGON_OFFSET_FILL = prop(32823, .{ .template = false });
        pub const SAMPLE_ALPHA_TO_COVERAGE = prop(32926, .{ .template = false });
        pub const SAMPLE_COVERAGE = prop(32928, .{ .template = false });
        pub const NO_ERROR = prop(0, .{ .template = false });
        pub const INVALID_ENUM = prop(1280, .{ .template = false });
        pub const INVALID_VALUE = prop(1281, .{ .template = false });
        pub const INVALID_OPERATION = prop(1282, .{ .template = false });
        pub const OUT_OF_MEMORY = prop(1285, .{ .template = false });
        pub const CW = prop(2304, .{ .template = false });
        pub const CCW = prop(2305, .{ .template = false });
        pub const LINE_WIDTH = prop(2849, .{ .template = false });
        pub const ALIASED_POINT_SIZE_RANGE = prop(33901, .{ .template = false });
        pub const ALIASED_LINE_WIDTH_RANGE = prop(33902, .{ .template = false });
        pub const CULL_FACE_MODE = prop(2885, .{ .template = false });
        pub const FRONT_FACE = prop(2886, .{ .template = false });
        pub const DEPTH_RANGE = prop(2928, .{ .template = false });
        pub const DEPTH_WRITEMASK = prop(2930, .{ .template = false });
        pub const DEPTH_CLEAR_VALUE = prop(2931, .{ .template = false });
        pub const DEPTH_FUNC = prop(2932, .{ .template = false });
        pub const STENCIL_CLEAR_VALUE = prop(2961, .{ .template = false });
        pub const STENCIL_FUNC = prop(2962, .{ .template = false });
        pub const STENCIL_FAIL = prop(2964, .{ .template = false });
        pub const STENCIL_PASS_DEPTH_FAIL = prop(2965, .{ .template = false });
        pub const STENCIL_PASS_DEPTH_PASS = prop(2966, .{ .template = false });
        pub const STENCIL_REF = prop(2967, .{ .template = false });
        pub const STENCIL_VALUE_MASK = prop(2963, .{ .template = false });
        pub const STENCIL_WRITEMASK = prop(2968, .{ .template = false });
        pub const STENCIL_BACK_FUNC = prop(34816, .{ .template = false });
        pub const STENCIL_BACK_FAIL = prop(34817, .{ .template = false });
        pub const STENCIL_BACK_PASS_DEPTH_FAIL = prop(34818, .{ .template = false });
        pub const STENCIL_BACK_PASS_DEPTH_PASS = prop(34819, .{ .template = false });
        pub const STENCIL_BACK_REF = prop(36003, .{ .template = false });
        pub const STENCIL_BACK_VALUE_MASK = prop(36004, .{ .template = false });
        pub const STENCIL_BACK_WRITEMASK = prop(36005, .{ .template = false });
        pub const VIEWPORT = prop(2978, .{ .template = false });
        pub const SCISSOR_BOX = prop(3088, .{ .template = false });
        pub const COLOR_CLEAR_VALUE = prop(3106, .{ .template = false });
        pub const COLOR_WRITEMASK = prop(3107, .{ .template = false });
        pub const UNPACK_ALIGNMENT = prop(3317, .{ .template = false });
        pub const PACK_ALIGNMENT = prop(3333, .{ .template = false });
        pub const MAX_TEXTURE_SIZE = prop(3379, .{ .template = false });
        pub const MAX_VIEWPORT_DIMS = prop(3386, .{ .template = false });
        pub const SUBPIXEL_BITS = prop(3408, .{ .template = false });
        pub const RED_BITS = prop(3410, .{ .template = false });
        pub const GREEN_BITS = prop(3411, .{ .template = false });
        pub const BLUE_BITS = prop(3412, .{ .template = false });
        pub const ALPHA_BITS = prop(3413, .{ .template = false });
        pub const DEPTH_BITS = prop(3414, .{ .template = false });
        pub const STENCIL_BITS = prop(3415, .{ .template = false });
        pub const POLYGON_OFFSET_UNITS = prop(10752, .{ .template = false });
        pub const POLYGON_OFFSET_FACTOR = prop(32824, .{ .template = false });
        pub const TEXTURE_BINDING_2D = prop(32873, .{ .template = false });
        pub const SAMPLE_BUFFERS = prop(32936, .{ .template = false });
        pub const SAMPLES = prop(32937, .{ .template = false });
        pub const SAMPLE_COVERAGE_VALUE = prop(32938, .{ .template = false });
        pub const SAMPLE_COVERAGE_INVERT = prop(32939, .{ .template = false });
        pub const COMPRESSED_TEXTURE_FORMATS = prop(34467, .{ .template = false });
        pub const DONT_CARE = prop(4352, .{ .template = false });
        pub const FASTEST = prop(4353, .{ .template = false });
        pub const NICEST = prop(4354, .{ .template = false });
        pub const GENERATE_MIPMAP_HINT = prop(33170, .{ .template = false });
        pub const BYTE = prop(5120, .{ .template = false });
        pub const UNSIGNED_BYTE = prop(5121, .{ .template = false });
        pub const SHORT = prop(5122, .{ .template = false });
        pub const UNSIGNED_SHORT = prop(5123, .{ .template = false });
        pub const INT = prop(5124, .{ .template = false });
        pub const UNSIGNED_INT = prop(5125, .{ .template = false });
        pub const FLOAT = prop(5126, .{ .template = false });
        pub const DEPTH_COMPONENT = prop(6402, .{ .template = false });
        pub const ALPHA = prop(6406, .{ .template = false });
        pub const RGB = prop(6407, .{ .template = false });
        pub const RGBA = prop(6408, .{ .template = false });
        pub const LUMINANCE = prop(6409, .{ .template = false });
        pub const LUMINANCE_ALPHA = prop(6410, .{ .template = false });
        pub const UNSIGNED_SHORT_4_4_4_4 = prop(32819, .{ .template = false });
        pub const UNSIGNED_SHORT_5_5_5_1 = prop(32820, .{ .template = false });
        pub const UNSIGNED_SHORT_5_6_5 = prop(33635, .{ .template = false });
        pub const FRAGMENT_SHADER = prop(35632, .{ .template = false });
        pub const VERTEX_SHADER = prop(35633, .{ .template = false });
        pub const MAX_VERTEX_ATTRIBS = prop(34921, .{ .template = false });
        pub const MAX_VERTEX_UNIFORM_VECTORS = prop(36347, .{ .template = false });
        pub const MAX_VARYING_VECTORS = prop(36348, .{ .template = false });
        pub const MAX_COMBINED_TEXTURE_IMAGE_UNITS = prop(35661, .{ .template = false });
        pub const MAX_VERTEX_TEXTURE_IMAGE_UNITS = prop(35660, .{ .template = false });
        pub const MAX_TEXTURE_IMAGE_UNITS = prop(34930, .{ .template = false });
        pub const MAX_FRAGMENT_UNIFORM_VECTORS = prop(36349, .{ .template = false });
        pub const SHADER_TYPE = prop(35663, .{ .template = false });
        pub const DELETE_STATUS = prop(35712, .{ .template = false });
        pub const LINK_STATUS = prop(35714, .{ .template = false });
        pub const VALIDATE_STATUS = prop(35715, .{ .template = false });
        pub const ATTACHED_SHADERS = prop(35717, .{ .template = false });
        pub const ACTIVE_UNIFORMS = prop(35718, .{ .template = false });
        pub const ACTIVE_ATTRIBUTES = prop(35721, .{ .template = false });
        pub const SHADING_LANGUAGE_VERSION = prop(35724, .{ .template = false });
        pub const CURRENT_PROGRAM = prop(35725, .{ .template = false });
        pub const NEVER = prop(512, .{ .template = false });
        pub const LESS = prop(513, .{ .template = false });
        pub const EQUAL = prop(514, .{ .template = false });
        pub const LEQUAL = prop(515, .{ .template = false });
        pub const GREATER = prop(516, .{ .template = false });
        pub const NOTEQUAL = prop(517, .{ .template = false });
        pub const GEQUAL = prop(518, .{ .template = false });
        pub const ALWAYS = prop(519, .{ .template = false });
        pub const KEEP = prop(7680, .{ .template = false });
        pub const REPLACE = prop(7681, .{ .template = false });
        pub const INCR = prop(7682, .{ .template = false });
        pub const DECR = prop(7683, .{ .template = false });
        pub const INVERT = prop(5386, .{ .template = false });
        pub const INCR_WRAP = prop(34055, .{ .template = false });
        pub const DECR_WRAP = prop(34056, .{ .template = false });
        pub const VENDOR = prop(7936, .{ .template = false });
        pub const RENDERER = prop(7937, .{ .template = false });
        pub const VERSION = prop(7938, .{ .template = false });
        pub const NEAREST = prop(9728, .{ .template = false });
        pub const LINEAR = prop(9729, .{ .template = false });
        pub const NEAREST_MIPMAP_NEAREST = prop(9984, .{ .template = false });
        pub const LINEAR_MIPMAP_NEAREST = prop(9985, .{ .template = false });
        pub const NEAREST_MIPMAP_LINEAR = prop(9986, .{ .template = false });
        pub const LINEAR_MIPMAP_LINEAR = prop(9987, .{ .template = false });
        pub const TEXTURE_MAG_FILTER = prop(10240, .{ .template = false });
        pub const TEXTURE_MIN_FILTER = prop(10241, .{ .template = false });
        pub const TEXTURE_WRAP_S = prop(10242, .{ .template = false });
        pub const TEXTURE_WRAP_T = prop(10243, .{ .template = false });
        pub const TEXTURE = prop(5890, .{ .template = false });
        pub const TEXTURE_CUBE_MAP = prop(34067, .{ .template = false });
        pub const TEXTURE_BINDING_CUBE_MAP = prop(34068, .{ .template = false });
        pub const TEXTURE_CUBE_MAP_POSITIVE_X = prop(34069, .{ .template = false });
        pub const TEXTURE_CUBE_MAP_NEGATIVE_X = prop(34070, .{ .template = false });
        pub const TEXTURE_CUBE_MAP_POSITIVE_Y = prop(34071, .{ .template = false });
        pub const TEXTURE_CUBE_MAP_NEGATIVE_Y = prop(34072, .{ .template = false });
        pub const TEXTURE_CUBE_MAP_POSITIVE_Z = prop(34073, .{ .template = false });
        pub const TEXTURE_CUBE_MAP_NEGATIVE_Z = prop(34074, .{ .template = false });
        pub const MAX_CUBE_MAP_TEXTURE_SIZE = prop(34076, .{ .template = false });
        pub const TEXTURE0 = prop(33984, .{ .template = false });
        pub const TEXTURE1 = prop(33985, .{ .template = false });
        pub const TEXTURE2 = prop(33986, .{ .template = false });
        pub const TEXTURE3 = prop(33987, .{ .template = false });
        pub const TEXTURE4 = prop(33988, .{ .template = false });
        pub const TEXTURE5 = prop(33989, .{ .template = false });
        pub const TEXTURE6 = prop(33990, .{ .template = false });
        pub const TEXTURE7 = prop(33991, .{ .template = false });
        pub const TEXTURE8 = prop(33992, .{ .template = false });
        pub const TEXTURE9 = prop(33993, .{ .template = false });
        pub const TEXTURE10 = prop(33994, .{ .template = false });
        pub const TEXTURE11 = prop(33995, .{ .template = false });
        pub const TEXTURE12 = prop(33996, .{ .template = false });
        pub const TEXTURE13 = prop(33997, .{ .template = false });
        pub const TEXTURE14 = prop(33998, .{ .template = false });
        pub const TEXTURE15 = prop(33999, .{ .template = false });
        pub const TEXTURE16 = prop(34000, .{ .template = false });
        pub const TEXTURE17 = prop(34001, .{ .template = false });
        pub const TEXTURE18 = prop(34002, .{ .template = false });
        pub const TEXTURE19 = prop(34003, .{ .template = false });
        pub const TEXTURE20 = prop(34004, .{ .template = false });
        pub const TEXTURE21 = prop(34005, .{ .template = false });
        pub const TEXTURE22 = prop(34006, .{ .template = false });
        pub const TEXTURE23 = prop(34007, .{ .template = false });
        pub const TEXTURE24 = prop(34008, .{ .template = false });
        pub const TEXTURE25 = prop(34009, .{ .template = false });
        pub const TEXTURE26 = prop(34010, .{ .template = false });
        pub const TEXTURE27 = prop(34011, .{ .template = false });
        pub const TEXTURE28 = prop(34012, .{ .template = false });
        pub const TEXTURE29 = prop(34013, .{ .template = false });
        pub const TEXTURE30 = prop(34014, .{ .template = false });
        pub const TEXTURE31 = prop(34015, .{ .template = false });
        pub const ACTIVE_TEXTURE = prop(34016, .{ .template = false });
        pub const REPEAT = prop(10497, .{ .template = false });
        pub const CLAMP_TO_EDGE = prop(33071, .{ .template = false });
        pub const MIRRORED_REPEAT = prop(33648, .{ .template = false });
        pub const FLOAT_VEC2 = prop(35664, .{ .template = false });
        pub const FLOAT_VEC3 = prop(35665, .{ .template = false });
        pub const FLOAT_VEC4 = prop(35666, .{ .template = false });
        pub const INT_VEC2 = prop(35667, .{ .template = false });
        pub const INT_VEC3 = prop(35668, .{ .template = false });
        pub const INT_VEC4 = prop(35669, .{ .template = false });
        pub const BOOL = prop(35670, .{ .template = false });
        pub const BOOL_VEC2 = prop(35671, .{ .template = false });
        pub const BOOL_VEC3 = prop(35672, .{ .template = false });
        pub const BOOL_VEC4 = prop(35673, .{ .template = false });
        pub const FLOAT_MAT2 = prop(35674, .{ .template = false });
        pub const FLOAT_MAT3 = prop(35675, .{ .template = false });
        pub const FLOAT_MAT4 = prop(35676, .{ .template = false });
        pub const SAMPLER_2D = prop(35678, .{ .template = false });
        pub const SAMPLER_CUBE = prop(35680, .{ .template = false });
        pub const VERTEX_ATTRIB_ARRAY_ENABLED = prop(34338, .{ .template = false });
        pub const VERTEX_ATTRIB_ARRAY_SIZE = prop(34339, .{ .template = false });
        pub const VERTEX_ATTRIB_ARRAY_STRIDE = prop(34340, .{ .template = false });
        pub const VERTEX_ATTRIB_ARRAY_TYPE = prop(34341, .{ .template = false });
        pub const VERTEX_ATTRIB_ARRAY_NORMALIZED = prop(34922, .{ .template = false });
        pub const VERTEX_ATTRIB_ARRAY_POINTER = prop(34373, .{ .template = false });
        pub const VERTEX_ATTRIB_ARRAY_BUFFER_BINDING = prop(34975, .{ .template = false });
        pub const IMPLEMENTATION_COLOR_READ_TYPE = prop(35738, .{ .template = false });
        pub const IMPLEMENTATION_COLOR_READ_FORMAT = prop(35739, .{ .template = false });
        pub const COMPILE_STATUS = prop(35713, .{ .template = false });
        pub const LOW_FLOAT = prop(36336, .{ .template = false });
        pub const MEDIUM_FLOAT = prop(36337, .{ .template = false });
        pub const HIGH_FLOAT = prop(36338, .{ .template = false });
        pub const LOW_INT = prop(36339, .{ .template = false });
        pub const MEDIUM_INT = prop(36340, .{ .template = false });
        pub const HIGH_INT = prop(36341, .{ .template = false });
        pub const FRAMEBUFFER = prop(36160, .{ .template = false });
        pub const RENDERBUFFER = prop(36161, .{ .template = false });
        pub const RGBA4 = prop(32854, .{ .template = false });
        pub const RGB5_A1 = prop(32855, .{ .template = false });
        pub const RGB565 = prop(36194, .{ .template = false });
        pub const DEPTH_COMPONENT16 = prop(33189, .{ .template = false });
        pub const STENCIL_INDEX8 = prop(36168, .{ .template = false });
        pub const DEPTH_STENCIL = prop(34041, .{ .template = false });
        pub const RENDERBUFFER_WIDTH = prop(36162, .{ .template = false });
        pub const RENDERBUFFER_HEIGHT = prop(36163, .{ .template = false });
        pub const RENDERBUFFER_INTERNAL_FORMAT = prop(36164, .{ .template = false });
        pub const RENDERBUFFER_RED_SIZE = prop(36176, .{ .template = false });
        pub const RENDERBUFFER_GREEN_SIZE = prop(36177, .{ .template = false });
        pub const RENDERBUFFER_BLUE_SIZE = prop(36178, .{ .template = false });
        pub const RENDERBUFFER_ALPHA_SIZE = prop(36179, .{ .template = false });
        pub const RENDERBUFFER_DEPTH_SIZE = prop(36180, .{ .template = false });
        pub const RENDERBUFFER_STENCIL_SIZE = prop(36181, .{ .template = false });
        pub const FRAMEBUFFER_ATTACHMENT_OBJECT_TYPE = prop(36048, .{ .template = false });
        pub const FRAMEBUFFER_ATTACHMENT_OBJECT_NAME = prop(36049, .{ .template = false });
        pub const FRAMEBUFFER_ATTACHMENT_TEXTURE_LEVEL = prop(36050, .{ .template = false });
        pub const FRAMEBUFFER_ATTACHMENT_TEXTURE_CUBE_MAP_FACE = prop(36051, .{ .template = false });
        pub const COLOR_ATTACHMENT0 = prop(36064, .{ .template = false });
        pub const DEPTH_ATTACHMENT = prop(36096, .{ .template = false });
        pub const STENCIL_ATTACHMENT = prop(36128, .{ .template = false });
        pub const DEPTH_STENCIL_ATTACHMENT = prop(33306, .{ .template = false });
        pub const NONE = prop(0, .{ .template = false });
        pub const FRAMEBUFFER_COMPLETE = prop(36053, .{ .template = false });
        pub const FRAMEBUFFER_INCOMPLETE_ATTACHMENT = prop(36054, .{ .template = false });
        pub const FRAMEBUFFER_INCOMPLETE_MISSING_ATTACHMENT = prop(36055, .{ .template = false });
        pub const FRAMEBUFFER_INCOMPLETE_DIMENSIONS = prop(36057, .{ .template = false });
        pub const FRAMEBUFFER_UNSUPPORTED = prop(36061, .{ .template = false });
        pub const FRAMEBUFFER_BINDING = prop(36006, .{ .template = false });
        pub const RENDERBUFFER_BINDING = prop(36007, .{ .template = false });
        pub const MAX_RENDERBUFFER_SIZE = prop(34024, .{ .template = false });
        pub const INVALID_FRAMEBUFFER_OPERATION = prop(1286, .{ .template = false });
        pub const UNPACK_FLIP_Y_WEBGL = prop(37440, .{ .template = false });
        pub const UNPACK_PREMULTIPLY_ALPHA_WEBGL = prop(37441, .{ .template = false });
        pub const CONTEXT_LOST_WEBGL = prop(37442, .{ .template = false });
        pub const UNPACK_COLORSPACE_CONVERSION_WEBGL = prop(37443, .{ .template = false });
        pub const BROWSER_DEFAULT_WEBGL = prop(37444, .{ .template = false });
        pub const READ_BUFFER = prop(3074, .{ .template = false });
        pub const UNPACK_ROW_LENGTH = prop(3314, .{ .template = false });
        pub const UNPACK_SKIP_ROWS = prop(3315, .{ .template = false });
        pub const UNPACK_SKIP_PIXELS = prop(3316, .{ .template = false });
        pub const PACK_ROW_LENGTH = prop(3330, .{ .template = false });
        pub const PACK_SKIP_ROWS = prop(3331, .{ .template = false });
        pub const PACK_SKIP_PIXELS = prop(3332, .{ .template = false });
        pub const COLOR = prop(6144, .{ .template = false });
        pub const DEPTH = prop(6145, .{ .template = false });
        pub const STENCIL = prop(6146, .{ .template = false });
        pub const RED = prop(6403, .{ .template = false });
        pub const RGB8 = prop(32849, .{ .template = false });
        pub const RGBA8 = prop(32856, .{ .template = false });
        pub const RGB10_A2 = prop(32857, .{ .template = false });
        pub const TEXTURE_BINDING_3D = prop(32874, .{ .template = false });
        pub const UNPACK_SKIP_IMAGES = prop(32877, .{ .template = false });
        pub const UNPACK_IMAGE_HEIGHT = prop(32878, .{ .template = false });
        pub const TEXTURE_3D = prop(32879, .{ .template = false });
        pub const TEXTURE_WRAP_R = prop(32882, .{ .template = false });
        pub const MAX_3D_TEXTURE_SIZE = prop(32883, .{ .template = false });
        pub const UNSIGNED_INT_2_10_10_10_REV = prop(33640, .{ .template = false });
        pub const MAX_ELEMENTS_VERTICES = prop(33000, .{ .template = false });
        pub const MAX_ELEMENTS_INDICES = prop(33001, .{ .template = false });
        pub const TEXTURE_MIN_LOD = prop(33082, .{ .template = false });
        pub const TEXTURE_MAX_LOD = prop(33083, .{ .template = false });
        pub const TEXTURE_BASE_LEVEL = prop(33084, .{ .template = false });
        pub const TEXTURE_MAX_LEVEL = prop(33085, .{ .template = false });
        pub const MIN = prop(32775, .{ .template = false });
        pub const MAX = prop(32776, .{ .template = false });
        pub const DEPTH_COMPONENT24 = prop(33190, .{ .template = false });
        pub const MAX_TEXTURE_LOD_BIAS = prop(34045, .{ .template = false });
        pub const TEXTURE_COMPARE_MODE = prop(34892, .{ .template = false });
        pub const TEXTURE_COMPARE_FUNC = prop(34893, .{ .template = false });
        pub const CURRENT_QUERY = prop(34917, .{ .template = false });
        pub const QUERY_RESULT = prop(34918, .{ .template = false });
        pub const QUERY_RESULT_AVAILABLE = prop(34919, .{ .template = false });
        pub const STREAM_READ = prop(35041, .{ .template = false });
        pub const STREAM_COPY = prop(35042, .{ .template = false });
        pub const STATIC_READ = prop(35045, .{ .template = false });
        pub const STATIC_COPY = prop(35046, .{ .template = false });
        pub const DYNAMIC_READ = prop(35049, .{ .template = false });
        pub const DYNAMIC_COPY = prop(35050, .{ .template = false });
        pub const MAX_DRAW_BUFFERS = prop(34852, .{ .template = false });
        pub const DRAW_BUFFER0 = prop(34853, .{ .template = false });
        pub const DRAW_BUFFER1 = prop(34854, .{ .template = false });
        pub const DRAW_BUFFER2 = prop(34855, .{ .template = false });
        pub const DRAW_BUFFER3 = prop(34856, .{ .template = false });
        pub const DRAW_BUFFER4 = prop(34857, .{ .template = false });
        pub const DRAW_BUFFER5 = prop(34858, .{ .template = false });
        pub const DRAW_BUFFER6 = prop(34859, .{ .template = false });
        pub const DRAW_BUFFER7 = prop(34860, .{ .template = false });
        pub const DRAW_BUFFER8 = prop(34861, .{ .template = false });
        pub const DRAW_BUFFER9 = prop(34862, .{ .template = false });
        pub const DRAW_BUFFER10 = prop(34863, .{ .template = false });
        pub const DRAW_BUFFER11 = prop(34864, .{ .template = false });
        pub const DRAW_BUFFER12 = prop(34865, .{ .template = false });
        pub const DRAW_BUFFER13 = prop(34866, .{ .template = false });
        pub const DRAW_BUFFER14 = prop(34867, .{ .template = false });
        pub const DRAW_BUFFER15 = prop(34868, .{ .template = false });
        pub const MAX_FRAGMENT_UNIFORM_COMPONENTS = prop(35657, .{ .template = false });
        pub const MAX_VERTEX_UNIFORM_COMPONENTS = prop(35658, .{ .template = false });
        pub const SAMPLER_3D = prop(35679, .{ .template = false });
        pub const SAMPLER_2D_SHADOW = prop(35682, .{ .template = false });
        pub const FRAGMENT_SHADER_DERIVATIVE_HINT = prop(35723, .{ .template = false });
        pub const PIXEL_PACK_BUFFER = prop(35051, .{ .template = false });
        pub const PIXEL_UNPACK_BUFFER = prop(35052, .{ .template = false });
        pub const PIXEL_PACK_BUFFER_BINDING = prop(35053, .{ .template = false });
        pub const PIXEL_UNPACK_BUFFER_BINDING = prop(35055, .{ .template = false });
        pub const FLOAT_MAT2x3 = prop(35685, .{ .template = false });
        pub const FLOAT_MAT2x4 = prop(35686, .{ .template = false });
        pub const FLOAT_MAT3x2 = prop(35687, .{ .template = false });
        pub const FLOAT_MAT3x4 = prop(35688, .{ .template = false });
        pub const FLOAT_MAT4x2 = prop(35689, .{ .template = false });
        pub const FLOAT_MAT4x3 = prop(35690, .{ .template = false });
        pub const SRGB = prop(35904, .{ .template = false });
        pub const SRGB8 = prop(35905, .{ .template = false });
        pub const SRGB8_ALPHA8 = prop(35907, .{ .template = false });
        pub const COMPARE_REF_TO_TEXTURE = prop(34894, .{ .template = false });
        pub const RGBA32F = prop(34836, .{ .template = false });
        pub const RGB32F = prop(34837, .{ .template = false });
        pub const RGBA16F = prop(34842, .{ .template = false });
        pub const RGB16F = prop(34843, .{ .template = false });
        pub const VERTEX_ATTRIB_ARRAY_INTEGER = prop(35069, .{ .template = false });
        pub const MAX_ARRAY_TEXTURE_LAYERS = prop(35071, .{ .template = false });
        pub const MIN_PROGRAM_TEXEL_OFFSET = prop(35076, .{ .template = false });
        pub const MAX_PROGRAM_TEXEL_OFFSET = prop(35077, .{ .template = false });
        pub const MAX_VARYING_COMPONENTS = prop(35659, .{ .template = false });
        pub const TEXTURE_2D_ARRAY = prop(35866, .{ .template = false });
        pub const TEXTURE_BINDING_2D_ARRAY = prop(35869, .{ .template = false });
        pub const R11F_G11F_B10F = prop(35898, .{ .template = false });
        pub const UNSIGNED_INT_10F_11F_11F_REV = prop(35899, .{ .template = false });
        pub const RGB9_E5 = prop(35901, .{ .template = false });
        pub const UNSIGNED_INT_5_9_9_9_REV = prop(35902, .{ .template = false });
        pub const TRANSFORM_FEEDBACK_BUFFER_MODE = prop(35967, .{ .template = false });
        pub const MAX_TRANSFORM_FEEDBACK_SEPARATE_COMPONENTS = prop(35968, .{ .template = false });
        pub const TRANSFORM_FEEDBACK_VARYINGS = prop(35971, .{ .template = false });
        pub const TRANSFORM_FEEDBACK_BUFFER_START = prop(35972, .{ .template = false });
        pub const TRANSFORM_FEEDBACK_BUFFER_SIZE = prop(35973, .{ .template = false });
        pub const TRANSFORM_FEEDBACK_PRIMITIVES_WRITTEN = prop(35976, .{ .template = false });
        pub const RASTERIZER_DISCARD = prop(35977, .{ .template = false });
        pub const MAX_TRANSFORM_FEEDBACK_INTERLEAVED_COMPONENTS = prop(35978, .{ .template = false });
        pub const MAX_TRANSFORM_FEEDBACK_SEPARATE_ATTRIBS = prop(35979, .{ .template = false });
        pub const INTERLEAVED_ATTRIBS = prop(35980, .{ .template = false });
        pub const SEPARATE_ATTRIBS = prop(35981, .{ .template = false });
        pub const TRANSFORM_FEEDBACK_BUFFER = prop(35982, .{ .template = false });
        pub const TRANSFORM_FEEDBACK_BUFFER_BINDING = prop(35983, .{ .template = false });
        pub const RGBA32UI = prop(36208, .{ .template = false });
        pub const RGB32UI = prop(36209, .{ .template = false });
        pub const RGBA16UI = prop(36214, .{ .template = false });
        pub const RGB16UI = prop(36215, .{ .template = false });
        pub const RGBA8UI = prop(36220, .{ .template = false });
        pub const RGB8UI = prop(36221, .{ .template = false });
        pub const RGBA32I = prop(36226, .{ .template = false });
        pub const RGB32I = prop(36227, .{ .template = false });
        pub const RGBA16I = prop(36232, .{ .template = false });
        pub const RGB16I = prop(36233, .{ .template = false });
        pub const RGBA8I = prop(36238, .{ .template = false });
        pub const RGB8I = prop(36239, .{ .template = false });
        pub const RED_INTEGER = prop(36244, .{ .template = false });
        pub const RGB_INTEGER = prop(36248, .{ .template = false });
        pub const RGBA_INTEGER = prop(36249, .{ .template = false });
        pub const SAMPLER_2D_ARRAY = prop(36289, .{ .template = false });
        pub const SAMPLER_2D_ARRAY_SHADOW = prop(36292, .{ .template = false });
        pub const SAMPLER_CUBE_SHADOW = prop(36293, .{ .template = false });
        pub const UNSIGNED_INT_VEC2 = prop(36294, .{ .template = false });
        pub const UNSIGNED_INT_VEC3 = prop(36295, .{ .template = false });
        pub const UNSIGNED_INT_VEC4 = prop(36296, .{ .template = false });
        pub const INT_SAMPLER_2D = prop(36298, .{ .template = false });
        pub const INT_SAMPLER_3D = prop(36299, .{ .template = false });
        pub const INT_SAMPLER_CUBE = prop(36300, .{ .template = false });
        pub const INT_SAMPLER_2D_ARRAY = prop(36303, .{ .template = false });
        pub const UNSIGNED_INT_SAMPLER_2D = prop(36306, .{ .template = false });
        pub const UNSIGNED_INT_SAMPLER_3D = prop(36307, .{ .template = false });
        pub const UNSIGNED_INT_SAMPLER_CUBE = prop(36308, .{ .template = false });
        pub const UNSIGNED_INT_SAMPLER_2D_ARRAY = prop(36311, .{ .template = false });
        pub const DEPTH_COMPONENT32F = prop(36012, .{ .template = false });
        pub const DEPTH32F_STENCIL8 = prop(36013, .{ .template = false });
        pub const FLOAT_32_UNSIGNED_INT_24_8_REV = prop(36269, .{ .template = false });
        pub const FRAMEBUFFER_ATTACHMENT_COLOR_ENCODING = prop(33296, .{ .template = false });
        pub const FRAMEBUFFER_ATTACHMENT_COMPONENT_TYPE = prop(33297, .{ .template = false });
        pub const FRAMEBUFFER_ATTACHMENT_RED_SIZE = prop(33298, .{ .template = false });
        pub const FRAMEBUFFER_ATTACHMENT_GREEN_SIZE = prop(33299, .{ .template = false });
        pub const FRAMEBUFFER_ATTACHMENT_BLUE_SIZE = prop(33300, .{ .template = false });
        pub const FRAMEBUFFER_ATTACHMENT_ALPHA_SIZE = prop(33301, .{ .template = false });
        pub const FRAMEBUFFER_ATTACHMENT_DEPTH_SIZE = prop(33302, .{ .template = false });
        pub const FRAMEBUFFER_ATTACHMENT_STENCIL_SIZE = prop(33303, .{ .template = false });
        pub const FRAMEBUFFER_DEFAULT = prop(33304, .{ .template = false });
        pub const UNSIGNED_INT_24_8 = prop(34042, .{ .template = false });
        pub const DEPTH24_STENCIL8 = prop(35056, .{ .template = false });
        pub const UNSIGNED_NORMALIZED = prop(35863, .{ .template = false });
        pub const DRAW_FRAMEBUFFER_BINDING = prop(36006, .{ .template = false });
        pub const READ_FRAMEBUFFER = prop(36008, .{ .template = false });
        pub const DRAW_FRAMEBUFFER = prop(36009, .{ .template = false });
        pub const READ_FRAMEBUFFER_BINDING = prop(36010, .{ .template = false });
        pub const RENDERBUFFER_SAMPLES = prop(36011, .{ .template = false });
        pub const FRAMEBUFFER_ATTACHMENT_TEXTURE_LAYER = prop(36052, .{ .template = false });
        pub const MAX_COLOR_ATTACHMENTS = prop(36063, .{ .template = false });
        pub const COLOR_ATTACHMENT1 = prop(36065, .{ .template = false });
        pub const COLOR_ATTACHMENT2 = prop(36066, .{ .template = false });
        pub const COLOR_ATTACHMENT3 = prop(36067, .{ .template = false });
        pub const COLOR_ATTACHMENT4 = prop(36068, .{ .template = false });
        pub const COLOR_ATTACHMENT5 = prop(36069, .{ .template = false });
        pub const COLOR_ATTACHMENT6 = prop(36070, .{ .template = false });
        pub const COLOR_ATTACHMENT7 = prop(36071, .{ .template = false });
        pub const COLOR_ATTACHMENT8 = prop(36072, .{ .template = false });
        pub const COLOR_ATTACHMENT9 = prop(36073, .{ .template = false });
        pub const COLOR_ATTACHMENT10 = prop(36074, .{ .template = false });
        pub const COLOR_ATTACHMENT11 = prop(36075, .{ .template = false });
        pub const COLOR_ATTACHMENT12 = prop(36076, .{ .template = false });
        pub const COLOR_ATTACHMENT13 = prop(36077, .{ .template = false });
        pub const COLOR_ATTACHMENT14 = prop(36078, .{ .template = false });
        pub const COLOR_ATTACHMENT15 = prop(36079, .{ .template = false });
        pub const FRAMEBUFFER_INCOMPLETE_MULTISAMPLE = prop(36182, .{ .template = false });
        pub const MAX_SAMPLES = prop(36183, .{ .template = false });
        pub const HALF_FLOAT = prop(5131, .{ .template = false });
        pub const RG = prop(33319, .{ .template = false });
        pub const RG_INTEGER = prop(33320, .{ .template = false });
        pub const R8 = prop(33321, .{ .template = false });
        pub const RG8 = prop(33323, .{ .template = false });
        pub const R16F = prop(33325, .{ .template = false });
        pub const R32F = prop(33326, .{ .template = false });
        pub const RG16F = prop(33327, .{ .template = false });
        pub const RG32F = prop(33328, .{ .template = false });
        pub const R8I = prop(33329, .{ .template = false });
        pub const R8UI = prop(33330, .{ .template = false });
        pub const R16I = prop(33331, .{ .template = false });
        pub const R16UI = prop(33332, .{ .template = false });
        pub const R32I = prop(33333, .{ .template = false });
        pub const R32UI = prop(33334, .{ .template = false });
        pub const RG8I = prop(33335, .{ .template = false });
        pub const RG8UI = prop(33336, .{ .template = false });
        pub const RG16I = prop(33337, .{ .template = false });
        pub const RG16UI = prop(33338, .{ .template = false });
        pub const RG32I = prop(33339, .{ .template = false });
        pub const RG32UI = prop(33340, .{ .template = false });
        pub const VERTEX_ARRAY_BINDING = prop(34229, .{ .template = false });
        pub const R8_SNORM = prop(36756, .{ .template = false });
        pub const RG8_SNORM = prop(36757, .{ .template = false });
        pub const RGB8_SNORM = prop(36758, .{ .template = false });
        pub const RGBA8_SNORM = prop(36759, .{ .template = false });
        pub const SIGNED_NORMALIZED = prop(36764, .{ .template = false });
        pub const COPY_READ_BUFFER = prop(36662, .{ .template = false });
        pub const COPY_WRITE_BUFFER = prop(36663, .{ .template = false });
        pub const COPY_READ_BUFFER_BINDING = prop(36662, .{ .template = false });
        pub const COPY_WRITE_BUFFER_BINDING = prop(36663, .{ .template = false });
        pub const UNIFORM_BUFFER = prop(35345, .{ .template = false });
        pub const UNIFORM_BUFFER_BINDING = prop(35368, .{ .template = false });
        pub const UNIFORM_BUFFER_START = prop(35369, .{ .template = false });
        pub const UNIFORM_BUFFER_SIZE = prop(35370, .{ .template = false });
        pub const MAX_VERTEX_UNIFORM_BLOCKS = prop(35371, .{ .template = false });
        pub const MAX_FRAGMENT_UNIFORM_BLOCKS = prop(35373, .{ .template = false });
        pub const MAX_COMBINED_UNIFORM_BLOCKS = prop(35374, .{ .template = false });
        pub const MAX_UNIFORM_BUFFER_BINDINGS = prop(35375, .{ .template = false });
        pub const MAX_UNIFORM_BLOCK_SIZE = prop(35376, .{ .template = false });
        pub const MAX_COMBINED_VERTEX_UNIFORM_COMPONENTS = prop(35377, .{ .template = false });
        pub const MAX_COMBINED_FRAGMENT_UNIFORM_COMPONENTS = prop(35379, .{ .template = false });
        pub const UNIFORM_BUFFER_OFFSET_ALIGNMENT = prop(35380, .{ .template = false });
        pub const ACTIVE_UNIFORM_BLOCKS = prop(35382, .{ .template = false });
        pub const UNIFORM_TYPE = prop(35383, .{ .template = false });
        pub const UNIFORM_SIZE = prop(35384, .{ .template = false });
        pub const UNIFORM_BLOCK_INDEX = prop(35386, .{ .template = false });
        pub const UNIFORM_OFFSET = prop(35387, .{ .template = false });
        pub const UNIFORM_ARRAY_STRIDE = prop(35388, .{ .template = false });
        pub const UNIFORM_MATRIX_STRIDE = prop(35389, .{ .template = false });
        pub const UNIFORM_IS_ROW_MAJOR = prop(35390, .{ .template = false });
        pub const UNIFORM_BLOCK_BINDING = prop(35391, .{ .template = false });
        pub const UNIFORM_BLOCK_DATA_SIZE = prop(35392, .{ .template = false });
        pub const UNIFORM_BLOCK_ACTIVE_UNIFORMS = prop(35394, .{ .template = false });
        pub const UNIFORM_BLOCK_ACTIVE_UNIFORM_INDICES = prop(35395, .{ .template = false });
        pub const UNIFORM_BLOCK_REFERENCED_BY_VERTEX_SHADER = prop(35396, .{ .template = false });
        pub const UNIFORM_BLOCK_REFERENCED_BY_FRAGMENT_SHADER = prop(35398, .{ .template = false });
        pub const INVALID_INDEX = prop(4294967295, .{ .template = false });
        pub const MAX_VERTEX_OUTPUT_COMPONENTS = prop(37154, .{ .template = false });
        pub const MAX_FRAGMENT_INPUT_COMPONENTS = prop(37157, .{ .template = false });
        pub const MAX_SERVER_WAIT_TIMEOUT = prop(37137, .{ .template = false });
        pub const OBJECT_TYPE = prop(37138, .{ .template = false });
        pub const SYNC_CONDITION = prop(37139, .{ .template = false });
        pub const SYNC_STATUS = prop(37140, .{ .template = false });
        pub const SYNC_FLAGS = prop(37141, .{ .template = false });
        pub const SYNC_FENCE = prop(37142, .{ .template = false });
        pub const SYNC_GPU_COMMANDS_COMPLETE = prop(37143, .{ .template = false });
        pub const UNSIGNALED = prop(37144, .{ .template = false });
        pub const SIGNALED = prop(37145, .{ .template = false });
        pub const ALREADY_SIGNALED = prop(37146, .{ .template = false });
        pub const TIMEOUT_EXPIRED = prop(37147, .{ .template = false });
        pub const CONDITION_SATISFIED = prop(37148, .{ .template = false });
        pub const WAIT_FAILED = prop(37149, .{ .template = false });
        pub const SYNC_FLUSH_COMMANDS_BIT = prop(1, .{ .template = false });
        pub const VERTEX_ATTRIB_ARRAY_DIVISOR = prop(35070, .{ .template = false });
        pub const ANY_SAMPLES_PASSED = prop(35887, .{ .template = false });
        pub const ANY_SAMPLES_PASSED_CONSERVATIVE = prop(36202, .{ .template = false });
        pub const SAMPLER_BINDING = prop(35097, .{ .template = false });
        pub const RGB10_A2UI = prop(36975, .{ .template = false });
        pub const INT_2_10_10_10_REV = prop(36255, .{ .template = false });
        pub const TRANSFORM_FEEDBACK = prop(36386, .{ .template = false });
        pub const TRANSFORM_FEEDBACK_PAUSED = prop(36387, .{ .template = false });
        pub const TRANSFORM_FEEDBACK_ACTIVE = prop(36388, .{ .template = false });
        pub const TRANSFORM_FEEDBACK_BINDING = prop(36389, .{ .template = false });
        pub const TEXTURE_IMMUTABLE_FORMAT = prop(37167, .{ .template = false });
        pub const MAX_ELEMENT_INDEX = prop(36203, .{ .template = false });
        pub const TEXTURE_IMMUTABLE_LEVELS = prop(33503, .{ .template = false });
        pub const TIMEOUT_IGNORED = prop(-1, .{ .template = false });
        pub const MAX_CLIENT_WAIT_TIMEOUT_WEBGL = prop(37447, .{ .template = false });

        pub const getParameter = bridge.function(WebGL2RenderingContext.getParameter, .{});
        pub const getSupportedExtensions = bridge.function(WebGL2RenderingContext.getSupportedExtensions, .{});
        pub const getShaderPrecisionFormat = bridge.function(WebGL2RenderingContext.getShaderPrecisionFormat, .{});
        pub const getContextAttributes = bridge.function(WebGL2RenderingContext.getContextAttributes, .{});
        pub const getError = bridge.function(WebGL2RenderingContext.getError, .{});
        pub const getExtension = bridge.function(WebGL2RenderingContext.getExtension, .{});
    };
};
