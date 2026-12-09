// STEALTHPANDA: src/stealth/webapi/NetworkInformation.zig
// navigator.connection (NetworkInformation). Stock lightpanda lacks it;
// bladebro's battery probes `navigator.connection.effectiveType` and
// vectors.html checks the connection-api.
//
// Reference values (Chrome 158): effectiveType "4g", rtt 100, downlink 1.55,
// saveData false; proto keys constructor/downlink/effectiveType/onchange/
// rtt/saveData, with EventTarget as the prototype's prototype
// (`navigator.connection instanceof EventTarget` is true).
//
// New file in the stealthpanda fork (AGPL-3.0); no bladebro code.

const js = @import("../../browser/js/js.zig");
const Execution = js.Execution;
const EventTarget = @import("../../browser/webapi/EventTarget.zig");

pub fn registerTypes() []const type {
    return &.{NetworkInformation};
}

pub const NetworkInformation = struct {
    // NetworkInformation is an EventTarget in Chrome, and `onchange` is an
    // ordinary event-handler property: writable, with addEventListener
    // alongside it. A getter-only accessor made `connection.onchange = fn`
    // throw `TypeError: Cannot assign to read only property 'onchange'`
    // (douyin.com aborted its bootstrap on it). The object is allocated like
    // Geolocation rather than inline, so its address cannot alias the
    // Navigator's identity when the struct grows.
    _proto: *EventTarget,

    pub const Proto = EventTarget;

    pub fn init(exec: *const Execution) !*NetworkInformation {
        return exec._factory.eventTarget(NetworkInformation{ ._proto = undefined });
    }

    pub fn asEventTarget(self: *NetworkInformation) *EventTarget {
        return self._proto;
    }

    fn getEffectiveType(_: *const NetworkInformation) []const u8 {
        return "4g";
    }

    fn getRtt(_: *const NetworkInformation) u32 {
        return 100;
    }

    fn getDownlink(_: *const NetworkInformation) f64 {
        return 1.55;
    }

    fn getSaveData(_: *const NetworkInformation) bool {
        return false;
    }

    fn getOnChange(self: *NetworkInformation, exec: *js.Execution) ?js.Function.Global {
        return exec.getHandler(self.asEventTarget(), "change");
    }

    fn setOnChange(self: *NetworkInformation, value: ?EventTarget.HandlerValue, exec: *js.Execution) !void {
        return exec.setHandler(self.asEventTarget(), "change", EventTarget.HandlerValue.function(value));
    }

    pub const JsApi = struct {
        pub const bridge = js.Bridge(NetworkInformation);

        pub const Meta = struct {
            pub const name = "NetworkInformation";
            pub var class_id: bridge.ClassId = undefined;
        };

        pub const effectiveType = bridge.accessor(NetworkInformation.getEffectiveType, null, .{});
        pub const rtt = bridge.accessor(NetworkInformation.getRtt, null, .{});
        pub const downlink = bridge.accessor(NetworkInformation.getDownlink, null, .{});
        pub const saveData = bridge.accessor(NetworkInformation.getSaveData, null, .{});
        pub const onchange = bridge.accessor(NetworkInformation.getOnChange, NetworkInformation.setOnChange, .{});
    };
};
