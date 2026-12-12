// STEALTHPANDA: src/stealth/tls_hooks.zig
// boringssl SSL_CTX hooks that add the two remaining ClientHello wire
// deltas which need neither a boringssl patch nor a curl patch:
//
//   - compress_certificate (001b, RFC 8879): registering brotli with a
//     non-NULL decompress hook is what makes boringssl advertise the
//     extension (cert_compression_add_clienthello, extensions.cc — algs
//     with a NULL decompress are skipped). Chrome advertises brotli only
//     (payload `02 00 02`: u16 contents len 3, u8 list len 2, u16 alg 2);
//     netweir's chrome-158 profile agrees (certificate_compression =
//     ["brotli"]). We never send client certificates, so the compress
//     direction stays NULL — documented as "acts like never registered"
//     for that side only.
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
// Applied from the CURLOPT_SSL_CTX_FUNCTION hook in src/network/http.zig
// (Connection.reset), next to the GREASE/permutation/SCT/OCSP/sigalgs
// knobs. Remaining wire deltas after this file: ALPS (44cd — needs a
// curl-side patch, Tier 2) and ECH GREASE (fe0d — the patched-encoding
// work, Tier 3) in docs/stealthpanda/NETWEIR-GAP-ANALYSIS.md.

const std = @import("std");
const crypto = @import("../sys/libcrypto.zig");
const brotli = @import("../sys/brotli.zig");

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

/// IANA cert-compression algorithm id for brotli (TLSEXT_cert_compression_brotli).
const cert_compression_brotli: u16 = 2;

/// Upper bound on a server-sent certificate chain we will decompress.
/// boringssl already rejects anything over max_cert_list before calling
/// the hook; this is a belt-and-braces cap on the allocation.
const max_cert_chain_len: usize = 4 * 1024 * 1024;

/// ssl_cert_decompression_func_t for brotli. `in` is the compressed chain;
/// the result must be exactly `uncompressed_len` bytes (boringssl
/// re-checks the length itself, but a short stream would leave the tail of
/// the allocated buffer uninitialized, so the hook verifies too).
fn certDecompressBrotli(
    ssl: ?*crypto.SSL,
    out: *?*crypto.CRYPTO_BUFFER,
    uncompressed_len: usize,
    in: [*c]const u8,
    in_len: usize,
) callconv(.c) c_int {
    _ = ssl;
    if (uncompressed_len == 0 or uncompressed_len > max_cert_chain_len) return 0;
    if (in_len == 0) return 0;

    var out_data: ?*u8 = null;
    const buf = crypto.CRYPTO_BUFFER_alloc(&out_data, uncompressed_len) orelse return 0;
    const dst: [*]u8 = @ptrCast(out_data orelse {
        crypto.CRYPTO_BUFFER_free(buf);
        return 0;
    });

    // Null allocators => brotli uses malloc/free, like everywhere else.
    const state = brotli.BrotliDecoderCreateInstance(null, null, null) orelse {
        crypto.CRYPTO_BUFFER_free(buf);
        return 0;
    };
    defer brotli.BrotliDecoderDestroyInstance(state);

    var avail_in: usize = in_len;
    var next_in: [*c]const u8 = in;
    var avail_out: usize = uncompressed_len;
    var next_out: [*c]u8 = dst;
    var total_out: usize = 0;
    // The whole compressed stream is supplied up front, so the only
    // outcomes are: completed within uncompressed_len (success), needs
    // more input (truncated stream), needs more output (chain longer than
    // the server claimed), or error (corrupt). Anything but success fails
    // the handshake — same as no hook at all would.
    switch (brotli.BrotliDecoderDecompressStream(state, &avail_in, &next_in, &avail_out, &next_out, &total_out)) {
        .success => {},
        else => {
            crypto.CRYPTO_BUFFER_free(buf);
            return 0;
        },
    }
    if (total_out != uncompressed_len) {
        crypto.CRYPTO_BUFFER_free(buf);
        return 0;
    }
    out.* = buf;
    return 1;
}

/// Registers the ClientHello surface hooks on a fresh SSL_CTX. Called from
/// the CURLOPT_SSL_CTX_FUNCTION hook in src/network/http.zig. Both
/// registrations are static calls on a per-connection ctx and can only
/// fail on a misconfigured ctx; the surrounding code tolerates quiet
/// degradation (like the curl options in Connection.reset), so the return
/// codes are dropped — the release-gate TLS diff is the real check.
pub fn applySslCtxHooks(ssl_ctx: *crypto.SSL_CTX) void {
    // decompress-only: advertising the extension requires a non-NULL
    // decompress hook; the compress side stays NULL (no client certs).
    _ = crypto.SSL_CTX_add_cert_compression_alg(
        ssl_ctx,
        cert_compression_brotli,
        null,
        &certDecompressBrotli,
    );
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

test "cert decompression hook round-trips a brotli stream" {
    // Compress a known chain with the encoder, run it through the hook,
    // require the exact bytes back. Then the failure paths: truncated
    // input and a claimed length that does not match the stream.
    const chain = "-----BEGIN CERTIFICATE-----\nMIIBfake-for-test-only\n-----END CERTIFICATE-----\n";

    // One-shot brotli compress via the streaming encoder (null output
    // buffer => pull from the encoder's ring buffer, as the webapi
    // compression stream does).
    var comp_len: usize = 0;
    var comp_buf: [4096]u8 = undefined;
    {
        const state = brotli.BrotliEncoderCreateInstance(null, null, null).?;
        defer brotli.BrotliEncoderDestroyInstance(state);
        var avail_in: usize = chain.len;
        var next_in: [*c]const u8 = chain;
        var avail_out: usize = 0;
        _ = brotli.BrotliEncoderCompressStream(state, .finish, &avail_in, &next_in, &avail_out, null, null);
        while (brotli.BrotliEncoderHasMoreOutput(state) == brotli.BROTLI_TRUE) {
            var size: usize = 0;
            const out = brotli.BrotliEncoderTakeOutput(state, &size);
            try std.testing.expect(comp_len + size <= comp_buf.len);
            @memcpy(comp_buf[comp_len .. comp_len + size], out[0..size]);
            comp_len += size;
        }
    }
    try std.testing.expect(comp_len > 0);

    var buf: ?*crypto.CRYPTO_BUFFER = null;
    const rc = certDecompressBrotli(null, &buf, chain.len, comp_buf[0..], comp_len);
    try std.testing.expectEqual(@as(c_int, 1), rc);
    const got = buf.?;
    defer crypto.CRYPTO_BUFFER_free(got);
    try std.testing.expectEqual(chain.len, crypto.CRYPTO_BUFFER_len(got));
    const data: [*c]const u8 = crypto.CRYPTO_BUFFER_data(got);
    var round: [chain.len]u8 = undefined;
    @memcpy(&round, data[0..chain.len]);
    try std.testing.expectEqualSlices(u8, chain, &round);

    // Truncated stream -> fail.
    var buf2: ?*crypto.CRYPTO_BUFFER = null;
    try std.testing.expectEqual(@as(c_int, 0), certDecompressBrotli(null, &buf2, chain.len, comp_buf[0..], comp_len - 1));

    // Claimed length shorter than the stream -> fail.
    var buf3: ?*crypto.CRYPTO_BUFFER = null;
    try std.testing.expectEqual(@as(c_int, 0), certDecompressBrotli(null, &buf3, chain.len - 1, comp_buf[0..], comp_len));
}
