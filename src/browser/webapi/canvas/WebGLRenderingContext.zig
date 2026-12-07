// Copyright (C) 2023-2025  Lightpanda (Selecy SAS)
//
// Francis Bouvier <francis@lightpanda.io>
// Pierre Tachoire <pierre@lightpanda.io>
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as
// published by the Free Software Foundation, either version 3 of the
// License, or (at your option) any later version.
//
// This program is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
// GNU Affero General Public License for more details.
//
// You should have received a copy of the GNU Affero General Public License
// along with this program.  If not, see <https://www.gnu.org/licenses/>.

const std = @import("std");

const js = @import("../../js/js.zig");
const Frame = @import("../../Frame.zig");
const Execution = js.Execution;

// STEALTHPANDA: fingerprint-grade GL answers (src/stealth/).
const stealth_gl = @import("../../../stealth/gl_profile.zig");
const stealth_webgl = @import("../../../stealth/webapi/WebGL.zig");

pub fn registerTypes() []const type {
    return &.{
        WebGLRenderingContext,
        // Extension types should be runtime generated. We might want
        // to revisit this.
        Extension.Type.WEBGL_debug_renderer_info,
        Extension.Type.WEBGL_lose_context,
    };
}

const WebGLRenderingContext = @This();

// STEALTHPANDA: per-context extension state. Chrome answers
// UNMASKED_VENDOR/RENDERER_WEBGL with null until WEBGL_debug_renderer_info
// is enabled on *this* context, and hands out one extension object per
// context per name ([SameObject]).
_debug_renderer_info: ?*Extension.Type.WEBGL_debug_renderer_info = null,
_lose_context: ?*Extension.Type.WEBGL_lose_context = null,

/// On Chrome and Safari, a call to `getSupportedExtensions` returns total of 39.
/// The reference for it lists lesser number of extensions:
/// https://developer.mozilla.org/en-US/docs/Web/API/WebGL_API/Using_Extensions#extension_list
const Extension = union(enum) {
    ANGLE_instanced_arrays: void,
    EXT_blend_minmax: void,
    EXT_clip_control: void,
    EXT_color_buffer_half_float: void,
    EXT_depth_clamp: void,
    EXT_disjoint_timer_query: void,
    EXT_float_blend: void,
    EXT_frag_depth: void,
    EXT_polygon_offset_clamp: void,
    EXT_shader_texture_lod: void,
    EXT_texture_compression_bptc: void,
    EXT_texture_compression_rgtc: void,
    EXT_texture_filter_anisotropic: void,
    EXT_texture_mirror_clamp_to_edge: void,
    EXT_sRGB: void,
    KHR_parallel_shader_compile: void,
    OES_element_index_uint: void,
    OES_fbo_render_mipmap: void,
    OES_standard_derivatives: void,
    OES_texture_float: void,
    OES_texture_float_linear: void,
    OES_texture_half_float: void,
    OES_texture_half_float_linear: void,
    OES_vertex_array_object: void,
    WEBGL_blend_func_extended: void,
    WEBGL_color_buffer_float: void,
    WEBGL_compressed_texture_astc: void,
    WEBGL_compressed_texture_etc: void,
    WEBGL_compressed_texture_etc1: void,
    WEBGL_compressed_texture_pvrtc: void,
    WEBGL_compressed_texture_s3tc: void,
    WEBGL_compressed_texture_s3tc_srgb: void,
    WEBGL_debug_renderer_info: *Type.WEBGL_debug_renderer_info,
    WEBGL_debug_shaders: void,
    WEBGL_depth_texture: void,
    WEBGL_draw_buffers: void,
    WEBGL_lose_context: *Type.WEBGL_lose_context,
    WEBGL_multi_draw: void,
    WEBGL_polygon_mode: void,

    /// Reified enum type from the fields of this union.
    const Kind = blk: {
        const names = @typeInfo(Extension).@"union".field_names;
        const Tag = std.math.IntFittingRange(0, if (names.len == 0) 0 else names.len - 1);
        break :blk @Enum(Tag, .exhaustive, names, &std.simd.iota(Tag, names.len));
    };

    /// Returns the `Extension.Kind` by its name.
    fn find(name: []const u8) ?Kind {
        // Just to make you really sad, this function has to be case-insensitive.
        // So here we copy what's being done in `std.meta.stringToEnum` but replace
        // the comparison function.
        const kvs = comptime build_kvs: {
            const T = Extension.Kind;
            const EnumKV = struct { []const u8, T };
            var kvs_array: [@typeInfo(T).@"enum".field_names.len]EnumKV = undefined;
            for (@typeInfo(T).@"enum".field_names, 0..) |field_name, i| {
                kvs_array[i] = .{ field_name, @field(T, field_name) };
            }
            break :build_kvs kvs_array[0..];
        };
        const Map = std.StaticStringMapWithEql(Extension.Kind, std.static_string_map.eqlAsciiIgnoreCase);
        const map = Map.initComptime(kvs);
        return map.get(name);
    }

    /// Extension types.
    pub const Type = struct {
        pub const WEBGL_debug_renderer_info = struct {
            _: u8 = 0,
            const UNMASKED_VENDOR_WEBGL: u64 = 0x9245;
            const UNMASKED_RENDERER_WEBGL: u64 = 0x9246;

            pub const JsApi = struct {
                pub const bridge = js.Bridge(WEBGL_debug_renderer_info);

                pub const Meta = struct {
                    // STEALTHPANDA: Chrome's interface name (the
                    // Object.prototype.toString tag), not the extension's.
                    pub const name = "WebGLDebugRendererInfo";

                    pub var class_id: bridge.ClassId = undefined;
                };

                pub const UNMASKED_VENDOR_WEBGL = bridge.property(WEBGL_debug_renderer_info.UNMASKED_VENDOR_WEBGL, .{ .template = false, .readonly = true });
                pub const UNMASKED_RENDERER_WEBGL = bridge.property(WEBGL_debug_renderer_info.UNMASKED_RENDERER_WEBGL, .{ .template = false, .readonly = true });
            };
        };

        pub const WEBGL_lose_context = struct {
            _: u8 = 0,
            fn loseContext(_: *const WEBGL_lose_context) void {}
            fn restoreContext(_: *const WEBGL_lose_context) void {}

            pub const JsApi = struct {
                pub const bridge = js.Bridge(WEBGL_lose_context);

                pub const Meta = struct {
                    // STEALTHPANDA: Chrome's interface name.
                    pub const name = "WebGLLoseContext";

                    pub var class_id: bridge.ClassId = undefined;
                };

                pub const loseContext = bridge.function(WEBGL_lose_context.loseContext, .{ .noop = true });
                pub const restoreContext = bridge.function(WEBGL_lose_context.restoreContext, .{ .noop = true });
            };
        };
    };
};

/// This actually takes "GLenum" which, in fact, is a fancy way to say number.
/// STEALTHPANDA: answers come from the stealth GL profile (coherent across
/// window/worker/iframe); the stock stub answered "" for everything. A pname
/// this generation does not answer is null, as in Chrome (never 0), and
/// UNMASKED_* need WEBGL_debug_renderer_info enabled on this context.
fn getParameter(self: *const WebGLRenderingContext, pname: u32) ?stealth_webgl.GLValue {
    return stealth_webgl.getParameter(pname, .{
        .debug_renderer_info = self._debug_renderer_info != null,
    }).value;
}

/// getShaderPrecisionFormat — profile-driven (Mesa i915 class remap).
fn getShaderPrecisionFormat(
    _: *const WebGLRenderingContext,
    shader_type: u32,
    precision_type: u32,
) *stealth_webgl.ShaderPrecisionFormat {
    return stealth_webgl.precisionFor(shader_type, precision_type);
}

/// Context attributes (battery glCtxAttrs).
fn getContextAttributes(_: *const WebGLRenderingContext) stealth_gl.ContextAttributes {
    return stealth_webgl.contextAttrs();
}

/// Enables a WebGL extension.
/// STEALTHPANDA: gated by the profile's extension list (absent extensions
/// must return null — bladebro's gl-ext-blocked-call pin). The typed
/// extension objects are created once per context ([SameObject], Chrome);
/// enabling WEBGL_debug_renderer_info is what opens UNMASKED_* to
/// getParameter.
fn getExtension(self: *WebGLRenderingContext, name: []const u8, exec: *Execution) !?Extension {
    if (!stealth_gl.webgl1ExtensionSupported(name)) return null;
    const tag = Extension.find(name) orelse return null;

    return switch (tag) {
        .WEBGL_debug_renderer_info => .{ .WEBGL_debug_renderer_info = try cachedExtension(Extension.Type.WEBGL_debug_renderer_info, &self._debug_renderer_info, exec) },
        .WEBGL_lose_context => .{ .WEBGL_lose_context = try cachedExtension(Extension.Type.WEBGL_lose_context, &self._lose_context, exec) },
        inline else => |comptime_enum| @unionInit(Extension, @tagName(comptime_enum), {}),
    };
}

/// STEALTHPANDA: the context's instance of an extension, created on first
/// getExtension and returned unchanged afterwards.
fn cachedExtension(comptime T: type, slot: *?*T, exec: *Execution) !*T {
    if (slot.*) |instance| return instance;
    const instance = try exec._factory.create(T{});
    slot.* = instance;
    return instance;
}

/// Returns a list of all the supported WebGL extensions.
/// STEALTHPANDA: the profile's extension list (not the internal stub enum).
fn getSupportedExtensions(_: *const WebGLRenderingContext) []const []const u8 {
    return &stealth_gl.webgl1_extensions;
}

pub const JsApi = struct {
    pub const bridge = js.Bridge(WebGLRenderingContext);

    pub const Meta = struct {
        pub const name = "WebGLRenderingContext";

        pub var class_id: bridge.ClassId = undefined;
    };

    // STEALTHPANDA: every GL enum constant Chrome 158 exposes on
    // WebGLRenderingContext.prototype (298), in its order and with its
    // values — read off the reference implementation with
    // Object.getOwnPropertyNames and getOwnPropertyDescriptor (data, not
    // code; regenerate rather than hand-edit). A constant missing here
    // leaves `gl.MAX_…` undefined and sends the probe into
    // getParameter(0), which is null. Stock lightpanda had none.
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
    pub const RGB8 = prop(32849, .{ .template = false });
    pub const RGBA8 = prop(32856, .{ .template = false });

    pub const getParameter = bridge.function(WebGLRenderingContext.getParameter, .{});
    pub const getExtension = bridge.function(WebGLRenderingContext.getExtension, .{});
    pub const getSupportedExtensions = bridge.function(WebGLRenderingContext.getSupportedExtensions, .{});
    // STEALTHPANDA: precision + attributes probes.
    pub const getShaderPrecisionFormat = bridge.function(WebGLRenderingContext.getShaderPrecisionFormat, .{});
    pub const getContextAttributes = bridge.function(WebGLRenderingContext.getContextAttributes, .{});
};

// getContext('web-gl') currently returns null, so this cannot be tested
// const testing = @import("../../../testing.zig");
// test "WebApi: WebGLRenderingContext" {
//     try testing.htmlRunner("canvas/webgl_rendering_context.html", .{});
// }
