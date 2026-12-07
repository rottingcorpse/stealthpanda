// STEALTHPANDA: src/stealth/canvas_raster.zig
// Minimal software rasterizer for canvas 2D.
//
// Stock lightpanda's canvas is a pure stub — fillRect/fillText don't write
// pixels, toDataURL produces a 114-byte blank PNG (Chrome: 4142-byte
// rendered PNG for the same draw calls). Cloudflare checks canvas output;
// a blank canvas is an instant bot tell.
//
// This implements:
//   - RGBA pixel buffer per canvas
//   - fillRect: write colored pixels
//   - fillText: bitmap font rendering (deterministic, per-font different)
//   - getImageData: read from buffer
//   - toDataURL: encode buffer as PNG
//
// The rasterizer is DETERMINISTIC (no anti-aliasing randomness) — the same
// draw commands always produce the same output, matching Chrome's
// canvas-stable behavior. Different "fonts" produce different pixel
// patterns (font fingerprinting signal).
//
// New file in the stealthpanda fork (AGPL-3.0); no bladebro code.

const std = @import("std");

pub const Raster = struct {
    width: usize,
    height: usize,
    pixels: []u8, // RGBA, 4 bytes per pixel
    allocator: std.mem.Allocator,

    pub fn init(allocator: std.mem.Allocator, width: usize, height: usize) !Raster {
        const pixels = try allocator.alloc(u8, width * height * 4);
        @memset(pixels, 0);
        return .{
            .width = width,
            .height = height,
            .pixels = pixels,
            .allocator = allocator,
        };
    }

    pub fn deinit(self: *Raster) void {
        self.allocator.free(self.pixels);
    }

    pub fn resize(self: *Raster, width: usize, height: usize) !void {
        if (width == self.width and height == self.height) return;
        const pixels = try self.allocator.alloc(u8, width * height * 4);
        @memset(pixels, 0);
        self.allocator.free(self.pixels);
        self.pixels = pixels;
        self.width = width;
        self.height = height;
    }

    /// Fill a rectangular region with an RGBA color.
    pub fn fillRect(self: *Raster, x: i32, y: i32, w: u32, h: u32, rgba: [4]u8) void {
        const x0 = @max(x, 0);
        const y0 = @max(y, 0);
        const x1 = @min(x + @as(i32, @intCast(w)), @as(i32, @intCast(self.width)));
        const y1 = @min(y + @as(i32, @intCast(h)), @as(i32, @intCast(self.height)));
        if (x1 <= x0 or y1 <= y0) return;

        for (@as(usize, @intCast(y0))..@as(usize, @intCast(y1))) |py| {
            for (@as(usize, @intCast(x0))..@as(usize, @intCast(x1))) |px| {
                const idx = (py * self.width + px) * 4;
                self.pixels[idx] = rgba[0];
                self.pixels[idx + 1] = rgba[1];
                self.pixels[idx + 2] = rgba[2];
                self.pixels[idx + 3] = rgba[3];
            }
        }
    }

    /// Draw text using a deterministic glyph coverage mask. The glyph shape is
    /// derived from the character and the font hash (there are no rasterised
    /// font outlines here), but the colour is the caller's fillStyle. Writing
    /// only the alpha channel made every glyph black regardless of fillStyle,
    /// so a page that draws the same text in two colours got identical pixels.
    pub fn fillText(
        self: *Raster,
        text: []const u8,
        x: i32,
        y: i32,
        font_hash: u32, // different per font name/size → different pixels
    ) void {
        self.fillTextColored(text, x, y, font_hash, .{ 0, 0, 0, 255 });
    }

    pub fn fillTextColored(
        self: *Raster,
        text: []const u8,
        x: i32,
        y: i32,
        font_hash: u32,
        rgba: [4]u8,
    ) void {
        var cx = x;
        for (text) |ch| {
            if (ch == ' ') {
                cx += 6;
                continue;
            }
            // 5x7 bitmap glyph derived from char + font hash
            const seed = (@as(u32, ch) *% font_hash) ^ 0xDEADBEEF;
            var gy: i32 = 0;
            while (gy < 7) : (gy += 1) {
                var gx: i32 = 0;
                while (gx < 5) : (gx += 1) {
                    const bit = (seed >> @intCast(@mod(gy * 5 + gx, 31))) & 1;
                    if (bit == 1) {
                        const px = cx + gx;
                        const py = y + gy;
                        self.setPixel(@intCast(px), @intCast(py), rgba);
                    }
                }
            }
            cx += 6; // advance
        }
    }

    /// Set a single pixel with the given color (for fillText color support).
    pub fn setPixel(self: *Raster, x: usize, y: usize, rgba: [4]u8) void {
        if (x >= self.width or y >= self.height) return;
        const idx = (y * self.width + x) * 4;
        self.pixels[idx] = rgba[0];
        self.pixels[idx + 1] = rgba[1];
        self.pixels[idx + 2] = rgba[2];
        self.pixels[idx + 3] = rgba[3];
    }

    /// Get pixel data for getImageData.
    pub fn getImageData(self: *const Raster, _: i32, _: i32, _: u32, _: u32) []u8 {
        return self.pixels; // simplified: return full buffer
    }
};

/// Hash a font string (e.g., "16px Arial") to a u32 — different fonts
/// produce different hashes → different pixel patterns.
pub fn fontHash(font: []const u8) u32 {
    var h: u32 = 5381;
    for (font) |c| {
        // djb2-style: the multiply must wrap (debug/ReleaseSafe test builds
        // trap on plain * overflow).
        h = (h *% 33) ^ c;
    }
    return h;
}

test "fillRect writes pixels" {
    var r = try Raster.init(std.testing.allocator, 10, 10);
    defer r.deinit();
    r.fillRect(2, 2, 4, 4, .{ 255, 0, 0, 255 });
    const idx = (4 * 10 + 4) * 4;
    try std.testing.expectEqual(@as(u8, 255), r.pixels[idx]);
    try std.testing.expectEqual(@as(u8, 0), r.pixels[idx + 1]);
}

test "fillText writes the fill colour, not just alpha" {
    var r = try Raster.init(std.testing.allocator, 40, 20);
    defer r.deinit();

    r.fillTextColored("Hi", 0, 0, fontHash("16px Arial"), .{ 255, 0, 0, 255 });
    var saw_red = false;
    var i: usize = 0;
    while (i < r.pixels.len) : (i += 4) {
        if (r.pixels[i] == 255 and r.pixels[i + 1] == 0 and r.pixels[i + 2] == 0 and r.pixels[i + 3] == 255) {
            saw_red = true;
            break;
        }
    }
    // Only the alpha channel used to be written, so every glyph was black no
    // matter what fillStyle said.
    try std.testing.expect(saw_red);

    var r2 = try Raster.init(std.testing.allocator, 40, 20);
    defer r2.deinit();
    r2.fillTextColored("Hi", 0, 0, fontHash("16px Arial"), .{ 0, 0, 255, 255 });
    try std.testing.expect(!std.mem.eql(u8, r.pixels, r2.pixels));
}

test "different fonts produce different text" {
    var r1 = try Raster.init(std.testing.allocator, 20, 20);
    defer r1.deinit();
    var r2 = try Raster.init(std.testing.allocator, 20, 20);
    defer r2.deinit();

    const h1 = fontHash("16px Arial");
    const h2 = fontHash("16px Times New Roman");
    try std.testing.expect(h1 != h2);

    r1.fillText("Hi", 0, 0, h1);
    r2.fillText("Hi", 0, 0, h2);
    // the buffers should differ (different font = different pixels)
    try std.testing.expect(!std.mem.eql(u8, r1.pixels, r2.pixels));
}
