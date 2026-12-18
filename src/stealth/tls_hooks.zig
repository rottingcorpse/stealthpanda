// STEALTHPANDA: src/stealth/tls_hooks.zig
// boringssl SSL_CTX hook that adds the trust_anchors (0xca34) ClientHello
// wire delta, which needs neither a boringssl patch nor a curl patch:
//
//   - trust_anchors (0xca34): Chrome's fixed list of trust anchor IDs in
//     the draft-wijngaards-tls-trust-anchors wire format (a series of
//     non-empty, 8-bit length-prefixed strings). boringssl adds the u16
//     contents prefix itself (ext_trust_anchors_add_clienthello), so the
//     body below is the bare list. It is byte-for-byte identical to
//     netweir's chrome-158 profile capture and to a ClientHello recorded
//     from local Chrome 159.0.8154.58 (2026-12-12) — the list is a fixed
//     set baked into Chrome, not derived from the platform store. It does
//     not impact certificate verification, only what the ClientHello
//     announces.
//
// (compress_certificate 001b, RFC 8879 — the brotli cert-compression
// extension — is now registered by upstream's sslCtxCallback in
// src/network/http.zig next to its brotli decompression hook, so this
// file no longer carries its own. Registering brotli twice would
// advertise the extension twice and diverge from Chrome's single-entry
// payload `02 00 02`.)
//
// Applied from the CURLOPT_SSL_CTX_FUNCTION hook in src/network/http.zig
// (Connection.reset), next to the GREASE/permutation/SCT/OCSP/sigalgs
// knobs. Remaining wire deltas after this file: ALPS (44cd — needs a
// curl-side patch, Tier 2) and ECH GREASE (fe0d — the patched-encoding
// work, Tier 3) in docs/stealthpanda/NETWEIR-GAP-ANALYSIS.md.

const std = @import("std");
const crypto = @import("../sys/libcrypto.zig");

/// Chrome's trust_anchors (0xca34) body: 28 trust anchor IDs, wire format
/// (each id prefixed by its 1-byte length). See file header for provenance.
pub const trust_anchors: []const u8 = &[_]u8{
    0x05, 0x82, 0xdf, 0x13, 0x02, 0x01, 0x05, 0x82,
    0xdf, 0x13, 0x02, 0x06, 0x05, 0x82, 0xdf, 0x13,
    0x02, 0x0d, 0x05, 0x82, 0xdf, 0x13, 0x02, 0x0e,
    0x05, 0x82, 0xdf, 0x13, 0x02, 0x0f, 0x05, 0x82,
    0xdf, 0x13, 0x02, 0x12, 0x05, 0x82, 0xdf, 0x13,
    0x02, 0x13, 0x05, 0x82, 0xdf, 0x13, 0x02, 0x14,
    0x08, 0x83, 0x9a, 0x64, 0x8c, 0x9b, 0x2d, 0x01,
    0x07, 0x08, 0x83, 0x9a, 0x64, 0x8c, 0x9b, 0x2d,
    0x01, 0x08, 0x08, 0x83, 0x9a, 0x64, 0x8c, 0x9b,
    0x2d, 0x01, 0x09, 0x08, 0x83, 0x9a, 0x64, 0x8c,
    0x9b, 0x2d, 0x01, 0x0a, 0x08, 0x83, 0x9a, 0x64,
    0x8c, 0x9b, 0x2d, 0x01, 0x0b, 0x08, 0x83, 0x9a,
    0x64, 0x8c, 0x9b, 0x2d, 0x01, 0x0c, 0x08, 0x83,
    0x9a, 0x64, 0x8c, 0x9b, 0x2d, 0x01, 0x0d, 0x08,
    0x83, 0x9a, 0x64, 0x8c, 0x9b, 0x2d, 0x01, 0x12,
    0x08, 0x83, 0x9a, 0x64, 0x8c, 0x9b, 0x2d, 0x01,
    0x13, 0x04, 0xd6, 0x79, 0x09, 0x01, 0x04, 0xd6,
    0x79, 0x09, 0x04, 0x04, 0xd6, 0x79, 0x09, 0x05,
    0x04, 0xd6, 0x79, 0x09, 0x06, 0x04, 0xd6, 0x79,
    0x09, 0x07, 0x04, 0xd6, 0x79, 0x09, 0x08, 0x04,
    0xd6, 0x79, 0x09, 0x0a, 0x04, 0xd6, 0x79, 0x09,
    0x0b, 0x04, 0xd6, 0x79, 0x09, 0x0c, 0x04, 0xd6,
    0x79, 0x09, 0x0d, 0x04, 0xd6, 0x79, 0x09, 0x0f,
};

/// Registers the ClientHello surface hooks on a fresh SSL_CTX. Called from
/// the CURLOPT_SSL_CTX_FUNCTION hook in src/network/http.zig. Both
/// registrations are static calls on a per-connection ctx and can only
/// fail on a misconfigured ctx; the surrounding code tolerates quiet
/// degradation (like the curl options in Connection.reset), so the return
/// codes are dropped — the release-gate TLS diff is the real check.
pub fn applySslCtxHooks(ssl_ctx: *crypto.SSL_CTX) void {
    // compress_certificate (001b) is registered by upstream's sslCtxCallback
    // in src/network/http.zig (the brotli cert-compression hook), so this
    // only adds trust_anchors. Registering brotli twice would advertise the
    // extension twice and diverge from Chrome's single-entry payload.
    _ = crypto.SSL_CTX_set1_requested_trust_anchors(
        ssl_ctx,
        trust_anchors.ptr,
        trust_anchors.len,
    );
}

test "trust_anchors is a complete 8-bit length-prefixed list" {
    // The wire format SSL_CTX_set1_requested_trust_anchors documents:
    // non-empty strings, no gaps, no trailing bytes. Pins the recorded
    // capture (28 ids, 184 bytes) against accidental edits.
    var q: usize = 0;
    var count: usize = 0;
    while (q < trust_anchors.len) : (count += 1) {
        const l = trust_anchors[q];
        try std.testing.expect(l > 0);
        try std.testing.expect(q + 1 + l <= trust_anchors.len);
        q += 1 + l;
    }
    try std.testing.expectEqual(@as(usize, 28), count);
    try std.testing.expectEqual(@as(usize, 184), trust_anchors.len);
}
