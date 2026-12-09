// STEALTHPANDA: src/stealth/webapi/Presentation.zig
// navigator.presentation. Chrome exposes the object on every page with
// `defaultRequest` and `receiver` (both null outside a presentation
// controller/receiver context); a missing object is a one-line tell.
//
// New file in the stealthpanda fork (AGPL-3.0); no bladebro code.

const js = @import("../../browser/js/js.zig");

pub fn registerTypes() []const type {
    return &.{Presentation};
}

pub const Presentation = struct {
    _pad: bool = false,

    fn getDefaultRequest(_: *const Presentation) ?js.Value {
        return null;
    }

    fn getReceiver(_: *const Presentation) ?js.Value {
        return null;
    }

    pub const JsApi = struct {
        pub const bridge = js.Bridge(Presentation);

        pub const Meta = struct {
            pub const name = "Presentation";
            pub var class_id: bridge.ClassId = undefined;
        };

        pub const defaultRequest = bridge.accessor(Presentation.getDefaultRequest, null, .{});
        pub const receiver = bridge.accessor(Presentation.getReceiver, null, .{});
    };
};
