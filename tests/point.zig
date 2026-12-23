const std = @import("std");
const testing = std.testing;
const ts = @import("tree_sitter");

test "Point.cmp" {
    const a: ts.Point = .{ .row = 0, .column = 5 };
    const b: ts.Point = .{ .row = 1, .column = 0 };
    const c_pt: ts.Point = .{ .row = 1, .column = 3 };

    try testing.expectEqual(.eq, a.cmp(a));
    try testing.expectEqual(.lt, a.cmp(b));
    try testing.expectEqual(.gt, b.cmp(a));
    try testing.expectEqual(.lt, b.cmp(c_pt));
    try testing.expectEqual(.gt, c_pt.cmp(b));
}
