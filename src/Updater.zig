// Copyright (C) 2023-2026 Lightpanda (Selecy SAS)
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
const lp = @import("lightpanda");

const Allocator = std.mem.Allocator;

/// STEALTHPANDA: upstream sent the running version to
/// telemetry.lightpanda.io and printed whatever came back. Update checks
/// are disabled in this fork: the endpoint is never contacted and no
/// version information leaves the machine.
pub fn inform(allocator: Allocator, config: *const lp.Config, writer: *std.Io.Writer) !void {
    _ = allocator;
    _ = config;
    try writer.writeAll("Update checks are disabled in this build.\n");
    return writer.flush();
}
