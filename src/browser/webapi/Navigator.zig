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
const builtin = @import("builtin");

const js = @import("../js/js.zig");
const URL = @import("../URL.zig");
const Frame = @import("../Frame.zig");
const BodyInit = @import("net/body_init.zig").BodyInit;

// STEALTHPANDA: PluginArray/MimeTypeArray swap — the stealth module carries
// the Chromium PDF inventory (see src/stealth/webapi/Plugins.zig).
// Stood-down (internal test) builds compile with the stock (empty) types.
const build_config = @import("build_config");
const PluginArray = if (build_config.stealth_surface)
    @import("../../stealth/webapi/Plugins.zig").PluginArray
else
    @import("PluginArray.zig");
const MimeTypeArray = if (build_config.stealth_surface)
    @import("../../stealth/webapi/Plugins.zig").MimeTypeArray
else
    @import("MimeTypeArray.zig");
const stealth = @import("../../stealth/webapi/root.zig");
const stealth_identity = @import("../../stealth/identity.zig");
const Permissions = @import("Permissions.zig");
const ModelContext = @import("ModelContext.zig");
const StorageManager = @import("StorageManager.zig");
const NavigatorUAData = @import("NavigatorUAData.zig");
const Geolocation = @import("geolocation/Geolocation.zig");
const ServiceWorkerContainer = @import("ServiceWorkerContainer.zig");
const LockManager = @import("LockManager.zig");
const Clipboard = @import("Clipboard.zig");
const Window = @import("Window.zig");

const Execution = js.Execution;
const resource_load = Frame.resource_load;

const Navigator = @This();

comptime {
    // Ensure we don't cause an identity map conflict. Because _geolocation is
    // lazy and, for now, Zig orders the highest-aligned field first, none of
    // the other fields land at offset 0.
    for ([_][]const u8{ "_plugins", "_mime_types", "_permissions", "_storage", "_ua_data", "_languages_cache", "_media_devices", "_gpu", "_presentation", "_scheduling" }) |name| {
        if (@offsetOf(Navigator, name) == 0) @compileError(name ++ " aliases the Navigator");
    }
}

_plugins: PluginArray = .{},
_mime_types: MimeTypeArray = .{},
// STEALTHPANDA: Tier-1 surface singletons.
_connection: ?*stealth.NetworkInformation = null,
_media_devices: stealth.MediaDevices = .{},
_gpu: stealth.GPU = .{},
_presentation: stealth.Presentation = .{},
_scheduling: stealth.Scheduling = .{},
_permissions: Permissions = .{},
_geolocation: ?*Geolocation = null,
_storage: StorageManager = .{},
_ua_data: NavigatorUAData = .{},
_service_worker: ?*ServiceWorkerContainer = null,
_locks: ?*LockManager = null,
_clipboard: ?*Clipboard = null,
_beacon_bytes: ?*usize = null,

// STEALTHPANDA: Chrome parity — navigator.languages must be the SAME frozen
// array on every read. Cached as a v8 global, rebuilt when the
// Accept-Language override epoch changes (CDP emulation set/clear).
_languages_cache: LanguagesCache = .{},

pub const init: Navigator = .{};

pub fn getUserAgent(_: *const Navigator, exec: *const Execution) []const u8 {
    return exec.session.browser.http_client.getUserAgent();
}

// STEALTHPANDA: cache for the frozen navigator.languages array. `epoch`
// tracks HttpClient.languages_epoch; a mismatch means the Accept-Language
// override changed and the cached global must be rebuilt.
pub const LanguagesCache = struct {
    global: ?js.Value.Global = null,
    epoch: u64 = 0,
};

/// Append `s` as a double-quoted JS string literal to `buf`.
fn appendJsString(buf: *std.ArrayList(u8), gpa: std.mem.Allocator, s: []const u8) !void {
    try buf.append(gpa, '"');
    for (s) |c| {
        switch (c) {
            '"' => try buf.appendSlice(gpa, "\\\""),
            '\\' => try buf.appendSlice(gpa, "\\\\"),
            0x08 => try buf.appendSlice(gpa, "\\b"),
            0x0c => try buf.appendSlice(gpa, "\\f"),
            '\n' => try buf.appendSlice(gpa, "\\n"),
            '\r' => try buf.appendSlice(gpa, "\\r"),
            '\t' => try buf.appendSlice(gpa, "\\t"),
            else => {
                if (c < 0x20) {
                    const hex = "0123456789abcdef";
                    try buf.appendSlice(gpa, "\\u00");
                    try buf.append(gpa, hex[c >> 4]);
                    try buf.append(gpa, hex[c & 0xf]);
                } else {
                    try buf.append(gpa, c);
                }
            },
        }
    }
    try buf.append(gpa, '"');
}

/// Build (or reuse) the frozen languages array for `exec`, matching Chrome:
/// every read of navigator.languages returns the same frozen, non-extensible
/// array. The v8 global is cached until the Accept-Language override epoch
/// changes.
pub fn languagesArray(cache: *LanguagesCache, exec: *const Execution) !js.Value {
    const local = exec.js.local.?;
    const epoch = exec.session.browser.http_client.languages_epoch;
    if (cache.global) |global| {
        if (cache.epoch == epoch) return global.local(local);
        global.deinit();
        cache.global = null;
    }
    const languages = exec.session.browser.http_client.getLanguages();
    var buf: std.ArrayList(u8) = .empty;
    try buf.append(exec.call_arena, '[');
    for (languages, 0..) |lang, i| {
        if (i > 0) try buf.append(exec.call_arena, ',');
        try appendJsString(&buf, exec.call_arena, lang);
    }
    try buf.appendSlice(exec.call_arena, "]");
    const src = try std.fmt.allocPrint(exec.call_arena, "Object.freeze({s})", .{buf.items});
    const value = try local.compileAndRun(src, null);
    const global = try value.persist();
    cache.global = global;
    cache.epoch = epoch;
    return global.local(local);
}

pub fn getLanguages(self: *Navigator, exec: *const Execution) !js.Value {
    return languagesArray(&self._languages_cache, exec);
}

fn getDoNotTrack(_: *const Navigator) ?[]const u8 {
    return null;
}

pub fn getAppName(_: *const Navigator) []const u8 {
    return "Netscape";
}

pub fn getAppCodeName(_: *const Navigator) []const u8 {
    return "Mozilla";
}

pub fn getAppVersion(_: *const Navigator) []const u8 {
    // STEALTHPANDA: Chrome's appVersion is the UA with the "Mozilla/" prefix
    // removed — `"5.0 (X11; Linux x86_64) AppleWebKit/537.36 … Chrome/158.…"`.
    // The stock value up to now was a bare platform token ("5.0 (X11)"), which
    // contradicts navigator.userAgent on the same object: any detector that
    // compares the two sees a browser that cannot exist. Derived from the same
    // capture as the UA so a milestone bump cannot desync it.
    if (!stealth_identity.enabled) {
        return switch (builtin.target.os.tag) {
            .macos => "5.0 (Macintosh)",
            .windows => "5.0 (Windows)",
            else => "5.0 (X11)",
        };
    }
    return stealth_identity.app_version;
}

pub fn getLanguage(_: *const Navigator, exec: *const Execution) []const u8 {
    const languages = exec.session.browser.http_client.getLanguages();
    return if (languages.len == 0) "" else languages[0];
}

/// False while offline is emulated (Network.emulateNetworkConditions)
pub fn getOnLine(_: *const Navigator, exec: *const Execution) bool {
    return exec.session.browser.http_client.offline == false;
}

fn getCookieEnabled(_: *const Navigator) bool {
    return true;
}

// STEALTHPANDA: reference truth (the reference Chrome reports 12 cores /
// 16 GB — oracle keys hc/dm must match). Stood-down (internal
// test) builds report the stock constants (4 cores / 8 GB).
pub fn getHardwareConcurrency(_: *const Navigator) u32 {
    if (!stealth_identity.enabled) return 4;
    return @intCast(std.Thread.getCpuCount() catch 12);
}

pub fn getDeviceMemory(_: *const Navigator) f64 {
    // Chrome quantizes deviceMemory; the desktop tier is 32 (32 GiB
    // installed, measured: Chrome 158.0.8127.107 reports 32 — the previous
    // 16 was a stale reading).
    // Stood-down (internal test) builds report the stock default of 8.
    return if (stealth_identity.enabled) 32.0 else 8.0;
}

fn getMaxTouchPoints(_: *const Navigator) u32 {
    return 0;
}

pub fn getVendor(_: *const Navigator) []const u8 {
    return "";
}

pub fn getProduct(_: *const Navigator) []const u8 {
    return "Gecko";
}

fn getWebdriver(_: *const Navigator) bool {
    return false;
}

// Default to false: per https://w3c.github.io/gpc/#javascript-property the
// signal reflects an explicit user preference, and none is configured here.
// Firefox defaults to false; Chrome doesn't expose the property. Returning
// true made GPC-compliant consent managers treat every page load as "reject
// tracking" and skip their consent UI entirely.
pub fn getGlobalPrivacyControl(_: *const Navigator) bool {
    return false;
}

pub fn getPlatform(_: *const Navigator) []const u8 {
    return switch (builtin.target.os.tag) {
        .macos => "MacIntel",
        .windows => "Win32",
        .linux => "Linux x86_64",
        .freebsd => "FreeBSD",
        else => "Unknown",
    };
}

/// Returns whether Java is enabled (always false)
fn javaEnabled(_: *const Navigator) bool {
    return false;
}

/// The keepalive quota: a document's in-flight keepalive request bodies,
/// beacons here, can't add up to more than 64 KiB (Fetch, "HTTP-network-or-cache
/// fetch").
const keepalive_quota = 64 * 1024;

/// https://w3c.github.io/beacon/#sec-processing-model
/// Only sent if --load-resources beacon is set.
fn sendBeacon(self: *Navigator, url: []const u8, data: ?BodyInit, frame: *Frame) !bool {
    const resolved = URL.resolve(frame.local_arena, frame.base(), url, .{}) catch {
        return frame.js.typeError("sendBeacon: invalid URL");
    };
    if (URL.isRemoteScheme(resolved) == false) {
        return frame.js.typeError("sendBeacon: the URL's scheme must be http or https");
    }

    var body: []const u8 = "";
    var content_type: ?[]const u8 = null;
    if (data) |d| {
        if (d == .stream) {
            // A keepalive request can't have a ReadableStream body.
            return frame.js.typeError("sendBeacon: a ReadableStream body is not supported");
        }
        const extracted = try d.extract(frame.local_arena);
        body = extracted.bytes;
        content_type = extracted.content_type;
    }

    if (frame._session.load_resources.beacon == false) {
        // Nothing is ever in flight, so only this body counts against the quota.
        if (body.len > keepalive_quota) {
            return false;
        }
        frame.page.status.noteSkipped(.beacon);
        return true;
    }

    // keep the # of bytes in-flight for the keepalive quota
    const in_flight = self._beacon_bytes orelse blk: {
        // windows can be re-used, heap allocate this so that each document
        // gets its own counter, and old beacons decrement what they counted
        // against.
        const counter = try frame.page_arena.create(usize);
        counter.* = 0;
        self._beacon_bytes = counter;
        break :blk counter;
    };
    if (in_flight.* + body.len > keepalive_quota) {
        return false;
    }
    try resource_load.beacon(frame, in_flight, resolved, body, content_type);
    return true;
}

fn getPlugins(self: *Navigator) *PluginArray {
    return &self._plugins;
}

fn getMimeTypes(self: *Navigator) *MimeTypeArray {
    return &self._mime_types;
}

// STEALTHPANDA: Tier-1 surface getters + getBattery.
// Lazily allocated like Geolocation: an inline NetworkInformation used to
// land at offset 0 of Navigator once it grew an 8-byte-aligned field, which
// aliased the Navigator identity (`navigator.connection === navigator`).
fn getConnection(self: *Navigator, exec: *const Execution) !*stealth.NetworkInformation {
    if (self._connection) |connection| {
        return connection;
    }
    const connection = try stealth.NetworkInformation.init(exec);
    self._connection = connection;
    return connection;
}

fn getMediaDevices(self: *Navigator) *stealth.MediaDevices {
    return &self._media_devices;
}

fn getGpu(self: *Navigator) *stealth.GPU {
    return &self._gpu;
}

fn getPresentation(self: *Navigator) *stealth.Presentation {
    return &self._presentation;
}

fn getScheduling(self: *Navigator) *stealth.Scheduling {
    return &self._scheduling;
}

fn getBattery(_: *Navigator, exec: *const Execution) !js.Promise {
    // Desktop without a battery (reference Chrome): charging, full,
    // chargingTime 0, dischargingTime Infinity.
    return exec.js.local.?.resolvePromise(.{
        .charging = true,
        .level = @as(f64, 1.0),
        .chargingTime = @as(f64, 0),
        .dischargingTime = std.math.inf(f64),
    });
}

fn getPermissions(self: *Navigator) *Permissions {
    return &self._permissions;
}

fn getGeolocation(self: *Navigator, exec: *Execution) !*Geolocation {
    if (self._geolocation) |g| {
        return g;
    }
    const g = try exec._factory.create(Geolocation{});
    self._geolocation = g;
    return g;
}

fn getStorage(self: *Navigator) *StorageManager {
    return &self._storage;
}

// NOTE, the binding for this API is removed at runtime if ServiceWorkers are
// not enabled (Env.createContext; by default, they are not) or if the frame
// isn't a secure context (Context.setOrigin).
fn getServiceWorker(self: *Navigator, frame: *Frame) !*ServiceWorkerContainer {
    if (self._service_worker) |sw| {
        return sw;
    }
    const sw = try ServiceWorkerContainer.init(frame);
    self._service_worker = sw;
    return sw;
}

/// Removed at runtime when the frame isn't a secure context
/// (Env.hideSecureContextInterfaces).
fn getClipboard(self: *Navigator, exec: *Execution) !*Clipboard {
    if (self._clipboard) |c| {
        return c;
    }
    const c = try exec._factory.eventTarget(Clipboard{ ._proto = undefined });
    self._clipboard = c;
    return c;
}

fn getLocks(self: *Navigator, exec: *Execution) !*LockManager {
    if (self._locks) |l| {
        return l;
    }
    const window: *Window = @alignCast(@fieldParentPtr("_navigator", self));
    const l = try exec._factory.create(LockManager{ ._exec = .{ .anchor = window._frame.anchor } });
    self._locks = l;
    return l;
}

fn getUserAgentData(self: *Navigator) *NavigatorUAData {
    return &self._ua_data;
}

fn getModelContext(_: *const Navigator, frame: *Frame) !*ModelContext {
    return frame.window.getModelContext();
}

fn registerProtocolHandler(_: *const Navigator, scheme: []const u8, url: [:0]const u8, frame: *const Frame) !void {
    try validateProtocolHandlerScheme(scheme);
    try validateProtocolHandlerURL(url, frame);
}
fn unregisterProtocolHandler(_: *const Navigator, scheme: []const u8, url: [:0]const u8, frame: *const Frame) !void {
    try validateProtocolHandlerScheme(scheme);
    try validateProtocolHandlerURL(url, frame);
}

fn validateProtocolHandlerScheme(scheme: []const u8) !void {
    const allowed = std.StaticStringMap(void).initComptime(.{
        .{ "bitcoin", {} },
        .{ "cabal", {} },
        .{ "dat", {} },
        .{ "did", {} },
        .{ "dweb", {} },
        .{ "ethereum", .{} },
        .{ "ftp", {} },
        .{ "ftps", {} },
        .{ "geo", {} },
        .{ "im", {} },
        .{ "ipfs", {} },
        .{ "ipns", .{} },
        .{ "irc", {} },
        .{ "ircs", {} },
        .{ "hyper", {} },
        .{ "magnet", {} },
        .{ "mailto", {} },
        .{ "matrix", {} },
        .{ "mms", {} },
        .{ "news", {} },
        .{ "nntp", {} },
        .{ "openpgp4fpr", {} },
        .{ "sftp", {} },
        .{ "sip", {} },
        .{ "sms", {} },
        .{ "smsto", {} },
        .{ "ssb", {} },
        .{ "ssh", {} },
        .{ "tel", {} },
        .{ "urn", {} },
        .{ "webcal", {} },
        .{ "wtai", {} },
        .{ "xmpp", {} },
    });
    if (allowed.has(scheme)) {
        return;
    }

    if (scheme.len < 5 or !std.mem.startsWith(u8, scheme, "web+")) {
        return error.SecurityError;
    }
    for (scheme[4..]) |b| {
        if (std.ascii.isLower(b) == false) {
            return error.SecurityError;
        }
    }
}

fn validateProtocolHandlerURL(url: [:0]const u8, frame: *const Frame) !void {
    if (std.mem.find(u8, url, "%s") == null) {
        return error.SyntaxError;
    }
    if (frame.isSameOrigin(url) == false) {
        return error.SyntaxError;
    }
}

pub const JsApi = struct {
    pub const bridge = js.Bridge(Navigator);

    pub const Meta = struct {
        pub const name = "Navigator";
        pub var class_id: bridge.ClassId = undefined;
    };

    pub const userAgent = bridge.accessor(Navigator.getUserAgent, null, .{});
    pub const appName = bridge.accessor(Navigator.getAppName, null, .{});
    pub const appCodeName = bridge.accessor(Navigator.getAppCodeName, null, .{});
    pub const appVersion = bridge.accessor(Navigator.getAppVersion, null, .{});
    pub const platform = bridge.accessor(Navigator.getPlatform, null, .{});
    pub const language = bridge.accessor(Navigator.getLanguage, null, .{});
    pub const languages = bridge.accessor(Navigator.getLanguages, null, .{});
    pub const onLine = bridge.accessor(Navigator.getOnLine, null, .{});
    pub const cookieEnabled = bridge.accessor(Navigator.getCookieEnabled, null, .{});
    pub const hardwareConcurrency = bridge.accessor(Navigator.getHardwareConcurrency, null, .{});
    pub const deviceMemory = bridge.accessor(Navigator.getDeviceMemory, null, .{});
    pub const maxTouchPoints = bridge.accessor(Navigator.getMaxTouchPoints, null, .{});
    pub const vendor = bridge.accessor(Navigator.getVendor, null, .{});
    pub const product = bridge.accessor(Navigator.getProduct, null, .{});
    pub const webdriver = bridge.accessor(Navigator.getWebdriver, null, .{});
    pub const doNotTrack = bridge.accessor(Navigator.getDoNotTrack, null, .{});
    pub const globalPrivacyControl = bridge.accessor(Navigator.getGlobalPrivacyControl, null, .{});

    pub const javaEnabled = bridge.function(Navigator.javaEnabled, .{});
    pub const sendBeacon = bridge.function(Navigator.sendBeacon, .{ .js_name = "sendBeacon", .webidl_arity = 1 });
    pub const permissions = bridge.accessor(Navigator.getPermissions, null, .{});
    pub const storage = bridge.accessor(Navigator.getStorage, null, .{});
    pub const serviceWorker = bridge.accessor(Navigator.getServiceWorker, null, .{});
    pub const locks = bridge.accessor(Navigator.getLocks, null, .{});
    pub const clipboard = bridge.accessor(Navigator.getClipboard, null, .{});
    pub const userAgentData = bridge.accessor(Navigator.getUserAgentData, null, .{});
    pub const plugins = bridge.accessor(Navigator.getPlugins, null, .{});
    pub const mimeTypes = bridge.accessor(Navigator.getMimeTypes, null, .{});

    // STEALTHPANDA: Tier-1 surface accessors.
    pub const connection = bridge.accessor(Navigator.getConnection, null, .{});
    pub const mediaDevices = bridge.accessor(Navigator.getMediaDevices, null, .{});
    pub const gpu = bridge.accessor(Navigator.getGpu, null, .{});
    pub const presentation = bridge.accessor(Navigator.getPresentation, null, .{});
    pub const scheduling = bridge.accessor(Navigator.getScheduling, null, .{});
    // STEALTHPANDA: Chrome exposes getBattery; stock lightpanda (like
    // Firefox) does not. Stood-down (internal test) builds omit it so
    // `typeof navigator.getBattery` is undefined as the stock tests expect.
    pub const getBattery = if (build_config.stealth_surface) bridge.function(Navigator.getBattery, .{}) else {};
    pub const pdfViewerEnabled = bridge.property(true, .{ .template = false });
    pub const geolocation = bridge.accessor(Navigator.getGeolocation, null, .{});
    pub const modelContext = bridge.accessor(Navigator.getModelContext, null, .{});
    pub const registerProtocolHandler = bridge.function(Navigator.registerProtocolHandler, .{});
    pub const unregisterProtocolHandler = bridge.function(Navigator.unregisterProtocolHandler, .{});
};

const testing = @import("../../testing.zig");
test "WebApi: Navigator" {
    // Embed the build version so the fixture can verify UA-CH brand
    // derivation without hardcoding it (every release bumps .version).
    const version_script = std.fmt.comptimePrint(
        "window.__LP_TEST_VERSION__ = '{s}';",
        .{build_config.version},
    );
    try testing.htmlRunner("navigator", .{ .inject_script = version_script });
    try testing.htmlRunner("beacon.html", .{ .load_resources = .{ .beacon = true, .iframe = true } });
}

test "WebApi: connection.onchange is a writable event handler" {
    const frame = try testing.createFrame();
    defer testing.test_session.closeAllPages();
    var ls: js.Local.Scope = undefined;
    frame.js.localScope(&ls);
    defer ls.deinit();

    // Chrome's `connection.onchange` is a settable event-handler property.
    // Exposing it with a getter only made `navigator.connection.onchange =
    // fn` throw `TypeError: Cannot assign to read only property 'onchange'`;
    // douyin.com's bootstrap aborted on exactly that.
    const value = try ls.local.exec(
        \\ (() => {
        \\   const connection = navigator.connection;
        \\   const handler = () => {};
        \\   connection.onchange = handler;
        \\   const installed = connection.onchange === handler;
        \\   connection.onchange = null;
        \\   return JSON.stringify({
        \\     installed,
        \\     cleared: connection.onchange === null,
        \\     distinct: connection !== navigator,
        \\     coerced: (() => { connection.onchange = 5; return connection.onchange === null; })(),
        \\   });
        \\ })()
    , null);
    const text = try value.toStringSlice();
    try testing.expect(std.mem.find(u8, text, "\"installed\":true") != null);
    try testing.expect(std.mem.find(u8, text, "\"cleared\":true") != null);
    try testing.expect(std.mem.find(u8, text, "\"distinct\":true") != null);
    try testing.expect(std.mem.find(u8, text, "\"coerced\":true") != null);
}

test "WebApi: Navigator.languages is frozen and override-invalidated" {
    const frame = try testing.createFrame();
    defer testing.test_session.closeAllPages();
    var ls: js.Local.Scope = undefined;
    frame.js.localScope(&ls);
    defer ls.deinit();

    // Chrome parity: the same frozen, non-extensible array on every read.
    const first = try ls.local.exec("navigator.languages", null);
    const second = try ls.local.exec("navigator.languages", null);
    try testing.expect(first.strictEquals(second));
    try testing.expect((try ls.local.exec("Object.isFrozen(navigator.languages)", null)).toBool());
    try testing.expect(!(try ls.local.exec("Object.isExtensible(navigator.languages)", null)).toBool());
    try testing.expect((try ls.local.exec("Array.isArray(navigator.languages)", null)).toBool());

    // An Accept-Language override must invalidate the cached array.
    const client = &testing.test_session.browser.http_client;
    try client.setAcceptLanguageOverride("fr-FR");
    defer client.clearAcceptLanguageOverride();
    const overridden = try ls.local.exec("navigator.languages", null);
    try testing.expect(!first.strictEquals(overridden));
    try testing.expect((try ls.local.exec("Object.isFrozen(navigator.languages)", null)).toBool());
    try testing.expect((try ls.local.exec("navigator.languages[0] === 'fr-FR'", null)).toBool());
    try testing.expect((try ls.local.exec("navigator.language === 'fr-FR'", null)).toBool());

    // Clearing restores the config default; still the same frozen contract.
    client.clearAcceptLanguageOverride();
    try testing.expect((try ls.local.exec("Object.isFrozen(navigator.languages)", null)).toBool());
    try testing.expect(!(try ls.local.exec("navigator.languages[0] === 'fr-FR'", null)).toBool());
}
