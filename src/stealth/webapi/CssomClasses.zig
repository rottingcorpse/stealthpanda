// STEALTHPANDA: src/stealth/webapi/CssomClasses.zig
// The CSSOM interface classes Chrome exposes that stock lightpanda lacks.
//
// Reference behavior (Chrome 157): every one of these is a function on
// window — StyleSheet, CSSImportRule, CSSKeyframesRule (plus the existing
// CSSRule/CSSStyleRule/CSSStyleSheet). Scripts feature-probe them
// (typeof X === 'function') and use them as instanceof targets.
// Absent globals made `x instanceof X` throw "Right-hand side of 'instanceof'
// is not an object" on williams-sonoma AND macys (Akamai boot script da()).
//
// Presence-grade: correct class shape (name, toString, prototype);
// Chrome never constructs these from script.
//
// STEALTHPANDA: MediaList, CSSGroupingRule, CSSConditionRule (in
// WindowClasses.zig), CSSMediaRule and CSSSupportsRule used to be
// presence-grade stubs here. Upstream lightpanda now implements all five
// for real (src/browser/webapi/css/, a7e2699e5 era: CSSOM grouping rules,
// `sheet.cssRules[i] instanceof CSSMediaRule` holds, CSSMediaRule →
// CSSConditionRule → CSSGroupingRule → CSSRule prototype chain), so the
// stubs are gone: two interfaces with one Meta.name both install on the
// global and the later one wins — keeping the stubs would have shadowed
// the real classes with empty ones and broken that instanceof.
//
// New file in the stealthpanda fork (AGPL-3.0); no bladebro code.

const js = @import("../../browser/js/js.zig");

pub fn registerTypes() []const type {
    return &.{
        StyleSheet,
        CSSImportRule,
        CSSKeyframesRule,
    };
}

/// Abstract base of CSSStyleSheet — present as a global in Chrome.
pub const StyleSheet = struct {
    _pad: bool = false,

    pub const JsApi = struct {
        pub const bridge = js.Bridge(StyleSheet);

        pub const Meta = struct {
            pub const name = "StyleSheet";
            pub var class_id: bridge.ClassId = undefined;
        };
    };
};

/// @import rule.
pub const CSSImportRule = struct {
    _pad: bool = false,

    pub const JsApi = struct {
        pub const bridge = js.Bridge(CSSImportRule);

        pub const Meta = struct {
            pub const name = "CSSImportRule";
            pub var class_id: bridge.ClassId = undefined;
        };
    };
};

/// @keyframes rule.
pub const CSSKeyframesRule = struct {
    _pad: bool = false,

    pub const JsApi = struct {
        pub const bridge = js.Bridge(CSSKeyframesRule);

        pub const Meta = struct {
            pub const name = "CSSKeyframesRule";
            pub var class_id: bridge.ClassId = undefined;
        };
    };
};
