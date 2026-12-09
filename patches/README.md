# Dependency patches

A stock `make build` produces a fully working StealthPanda with every
JS/DOM/canvas/audio stealth layer. Two network-level fingerprints live in
the vendored dependencies; the HTTP/2 one is applied automatically, the TLS
one is optional.

| Patch | Applies to | Status |
|---|---|---|
| `curl-8.23.0-chrome-h2-settings.patch` | curl 8.23.0 (`lib/http2.c`, `lib/http.c`) | **Built in.** `build.zig` copies the pristine curl tree, applies this patch, and compiles from the copy. It adds Chrome's initial SETTINGS (HEADER_TABLE_SIZE 65536, ENABLE_PUSH 0, INITIAL_WINDOW_SIZE 6291456, MAX_HEADER_LIST_SIZE 262144), the connection WINDOW_UPDATE(15663105) and the pseudo-header order `:method, :authority, :scheme, :path`. |
| `boringssl-ech-grease.patch` | boringssl @ 7c1efd8d | **Optional, not shipped.** Adds `SSL_CTX_set_ech_grease_enabled()` — CTX-level ECH GREASE, which Chrome sends on every ClientHello. Currently breaks TLS against some Fastly-fronted hosts (`SslConnectError`) and needs its GREASE encoding fixed before it can be enabled by default. |
| `boringssl-zig-ech-grease.patch` | lightpanda-io/boringssl-zig | **Optional.** Points the wrapper at the patched boringssl tree for the ECH build. |

Without the optional ECH patch the ClientHello omits ECH GREASE. Everything
else (cipher list and order, curves, GREASE, extension permutation, sigalgs,
SCT/OCSP) is applied through boringssl's public API at runtime and ships in
the stock build.

## The HTTP/2 patch (automatic)

Nothing to do: `build.zig` runs the patch on a cached copy of the curl
dependency. The fingerprint can be checked against `https://tls.peet.ws/api/all`:
the `akamai` field should be
`1:65536;2:0;4:6291456;6:262144|15663105|0|m,a,s,p`.

## The ECH GREASE patch (optional, manual)

```sh
git clone https://github.com/<you>/stealthpanda && cd stealthpanda

# 1. Fetch the pristine sources
zig fetch --save git+https://github.com/lightpanda-io/boringssl-zig.git#5b5ad66f65c5cc4323680ab71284403598251678

# 2. Extract the wrapper and the boringssl tree to sibling dirs and patch them
git clone https://github.com/lightpanda-io/boringssl-zig.git ../boringssl-zig-local
cd ../boringssl-zig-local && git checkout 5b5ad66f65c5cc4323680ab71284403598251678
git clone https://boringssl.googlesource.com/boringssl ../boringssl-src
cd ../boringssl-src && git checkout 7c1efd8d6ffb36a57feba44e8c73cf674801f3cb
patch -p1 -d ../boringssl-src    < ../stealthpanda/patches/boringssl-ech-grease.patch
patch -p1 -d ../boringssl-zig-local < ../stealthpanda/patches/boringssl-zig-ech-grease.patch

# 3. Point build.zig.zon at the patched wrapper (same shape as upstream's
#    commented .path examples):
#      .@"boringssl-zig" = .{ .path = "../boringssl-zig-local" },

# 4. Build with ECH GREASE enabled
make download-v8 && make build ZIGFLAGS=-Dech_grease=true
```

The patches are minimal and readable; review them before applying.
