// STEALTHPANDA: src/stealth/webapi/NetworkInformation.zig
// navigator.connection (NetworkInformation). Stock lightpanda lacks it;
// bladebro's battery probes `navigator.connection.effectiveType` and
// vectors.html checks the connection-api.
//
// Reference values (Chrome 158, this machine): effectiveType "4g",
// rtt 100, downlink 1.55, saveData false; proto keys constructor/downlink/
// effectiveType/onchange/rtt/saveData.
//
// New file in the stealthpanda fork (AGPL-3.0); no bladebro code.

const js = @import("../../browser/js/js.zig");
const Execution = js.Execution;
const EventTarget = @import("../../browser/webapi/EventTarget.zig");

pub fn registerTypes() []const type {
    return &.{NetworkInformation};
}

pub const NetworkInformation = struct {
    // A zero-size inline struct would share the Navigator's identity key
    // (both would hash their address). `_pad` keeps this object addressable;
    // Navigator now allocates it lazily, so its layout cannot alias either.
    _pad: bool = false,
    // Chrome's `connection.onchange` is a writable event-handler property.
    // A getter with no setter made `connection.onchange = fn` throw
    // `TypeError: Cannot assign to read only property 'onchange'`, which
    // douyin.com hit during bootstrap. A Function.Global is a page-tracked
    // v8 global (not a call-local handle), so the handler survives the
    // assignment call and the getter returns the same function.
    _onchange: ?js.Function.Global = null,

    pub fn init(exec: *const Execution) !*NetworkInformation {
        return exec._factory.create(NetworkInformation{});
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

    fn getOnChange(self: *const NetworkInformation) ?js.Function.Global {
        return self._onchange;
    }

    fn setOnChange(self: *NetworkInformation, value: ?EventTarget.HandlerValue) void {
        // Chrome clears the handler on null and replaces it on a new
        // function; any other value (5, an object) also becomes null. The
        // HandlerValue union accepts anything so the conversion does not
        // reject the assignment with a TypeError.
        if (self._onchange) |old| {
            old.deinit();
        }
        self._onchange = EventTarget.HandlerValue.function(value);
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
