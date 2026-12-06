// Copyright (C) 2023-2026  Lightpanda (Selecy SAS)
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

const Blob = @import("../Blob.zig");
const EventTarget = @import("../EventTarget.zig");
const Canvas = @import("../element/html/Canvas.zig");
const OffscreenCanvasRenderingContext2D = @import("OffscreenCanvasRenderingContext2D.zig");
// STEALTHPANDA: worker GL surface. Upstream's no-op WebGL2 interface
// (canvas/WebGL2RenderingContext.zig) is not attached: the stealth
// WebGL2RenderingContext below is the WebGL2 surface of this fork.
const WebGLRenderingContext = @import("WebGLRenderingContext.zig");
const stealth_webgl = @import("../../../stealth/webapi/WebGL.zig");
const stealth_identity = @import("../../../stealth/identity.zig");

const Execution = js.Execution;

/// https://developer.mozilla.org/en-US/docs/Web/API/OffscreenCanvas
const OffscreenCanvas = @This();

pub const Proto = EventTarget;

_proto: *EventTarget,
_width: u32,
_height: u32,
_cached: ?DrawingContext = null,

/// Since there's no base class rendering contexts inherit from,
/// we're using tagged union.
const DrawingContext = union(enum) {
    @"2d": *OffscreenCanvasRenderingContext2D,
    // STEALTHPANDA: worker GL (vectors worker-tostring-mask; OffscreenCanvas
    // is how pages probe WebGL inside workers).
    webgl: *WebGLRenderingContext,
    webgl2: *stealth_webgl.WebGL2RenderingContext,
};

pub fn constructor(width: u32, height: u32, exec: *Execution) !*OffscreenCanvas {
    return exec._factory.eventTarget(OffscreenCanvas{
        ._proto = undefined,
        ._width = width,
        ._height = height,
    });
}

pub fn getWidth(self: *const OffscreenCanvas) u32 {
    return self._width;
}

fn setWidth(self: *OffscreenCanvas, value: u32) void {
    self._width = value;
}

pub fn getHeight(self: *const OffscreenCanvas) u32 {
    return self._height;
}

fn setHeight(self: *OffscreenCanvas, value: u32) void {
    self._height = value;
}

fn getContext(self: *OffscreenCanvas, context_type: []const u8, exec: *Execution) !?DrawingContext {
    if (self._cached) |cached| {
        const matches = switch (cached) {
            .@"2d" => std.mem.eql(u8, context_type, "2d"),
            .webgl => Canvas.webglVersion(context_type) == .webgl1,
            .webgl2 => Canvas.webglVersion(context_type) == .webgl2,
        };
        return if (matches) cached else null;
    }

    if (std.mem.eql(u8, context_type, "2d")) {
        const ctx = try exec._factory.create(OffscreenCanvasRenderingContext2D{ ._canvas = self });
        self._cached = .{ .@"2d" = ctx };
        return self._cached;
    }

    // STEALTHPANDA: fingerprint-grade GL from OffscreenCanvas (workers
    // probe GL via OffscreenCanvas — stock lightpanda returned null,
    // failing every worker-side WebGL check). Stood-down (internal test)
    // builds keep the stock null. Upstream's no-op WebGL stack (behind
    // --experimental-features webgl) is not wired here: the stealth
    // surface above is this fork's WebGL surface, and upstream's tests
    // for it (canvas/webgl.html) were dropped with it.
    if (stealth_identity.enabled) {
        if (std.mem.eql(u8, context_type, "webgl") or std.mem.eql(u8, context_type, "experimental-webgl")) {
            const ctx = try exec._factory.create(WebGLRenderingContext{});
            self._cached = .{ .webgl = ctx };
            return self._cached;
        }
        if (std.mem.eql(u8, context_type, "webgl2")) {
            const ctx = try exec._factory.create(stealth_webgl.WebGL2RenderingContext{});
            self._cached = .{ .webgl2 = ctx };
            return self._cached;
        }
    }

    return null;
}

/// Resolves to the same blank PNG as `HTMLCanvasElement.toBlob`. A canvas
/// with no pixels rejects with IndexSizeError, per spec.
fn convertToBlob(self: *const OffscreenCanvas, exec: *Execution) !js.Promise {
    if (!BlankPNG.hasBitmap(self._width, self._height)) {
        return error.IndexSizeError;
    }
    const blob = try BlankPNG.blob(exec);
    return exec.js.local.?.resolvePromise(blob);
}

/// Returns an ImageBitmap with the rendered content (stub).
fn transferToImageBitmap(_: *OffscreenCanvas) ?void {
    // ImageBitmap not implemented yet, return null
    return null;
}

pub const BlankPNG = struct {
    const mime = "image/png";

    const base64 = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAACklEQVR4nGMAAQAABQABDQottAAAAABJRU5ErkJggg==";

    pub const data_url = "data:" ++ mime ++ ";base64," ++ base64;

    pub const bytes = blk: {
        const decoder = std.base64.standard.Decoder;
        var buf: [decoder.calcSizeForSlice(base64) catch unreachable]u8 = undefined;
        decoder.decode(&buf, base64) catch unreachable;
        break :blk buf;
    };

    /// Largest canvas Chrome backs with a bitmap (16384 x 16384). Past that, and
    /// at zero size, there are no pixels to serialize and the serializers answer
    /// with the spec's "no data" values.
    const max_area = 16384 * 16384;

    pub fn hasBitmap(width: u32, height: u32) bool {
        return width > 0 and height > 0 and @as(u64, width) * height <= max_area;
    }

    pub fn blob(exec: *js.Execution) !*Blob {
        return Blob.initFromBytes(&BlankPNG.bytes, BlankPNG.mime, exec);
    }
};

pub const JsApi = struct {
    pub const bridge = js.Bridge(OffscreenCanvas);

    pub const Meta = struct {
        pub const name = "OffscreenCanvas";
        pub var class_id: bridge.ClassId = undefined;
    };

    pub const constructor = bridge.constructor(OffscreenCanvas.constructor, .{});
    pub const width = bridge.fastAccessor("_width", OffscreenCanvas.setWidth);
    pub const height = bridge.fastAccessor("_height", OffscreenCanvas.setHeight);
    pub const getContext = bridge.function(OffscreenCanvas.getContext, .{});
    pub const convertToBlob = bridge.function(OffscreenCanvas.convertToBlob, .{});
    pub const transferToImageBitmap = bridge.function(OffscreenCanvas.transferToImageBitmap, .{});
};

const testing = @import("../../../testing.zig");
test "WebApi: OffscreenCanvas" {
    try testing.htmlRunner("canvas/offscreen_canvas.html", .{});
}
