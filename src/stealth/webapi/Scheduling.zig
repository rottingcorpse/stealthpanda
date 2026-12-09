// STEALTHPANDA: src/stealth/webapi/Scheduling.zig
// navigator.scheduling.isInputPending(). Chrome exposes the object on every
// page and answers false when no input is waiting, which is what a settled
// page reports. Missing it is a one-line tell.
//
// New file in the stealthpanda fork (AGPL-3.0); no bladebro code.

const js = @import("../../browser/js/js.zig");

pub fn registerTypes() []const type {
    return &.{Scheduling};
}

pub const Scheduling = struct {
    _pad: bool = false,

    fn isInputPending(_: *const Scheduling, _: ?js.Value) bool {
        return false;
    }

    pub const JsApi = struct {
        pub const bridge = js.Bridge(Scheduling);

        pub const Meta = struct {
            pub const name = "Scheduling";
            pub var class_id: bridge.ClassId = undefined;
        };

        pub const isInputPending = bridge.function(Scheduling.isInputPending, .{});
    };
};
