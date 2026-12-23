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

test "Point and Range format" {
    const p: ts.Point = .{ .row = 1, .column = 2 };
    const p_str = try std.fmt.allocPrint(testing.allocator, "{f}", .{p});
    defer testing.allocator.free(p_str);
    try testing.expectEqualStrings("(1, 2)", p_str);

    const r: ts.Range = .{
        .start_point = .{ .row = 0, .column = 0 },
        .end_point = .{ .row = 1, .column = 5 },
        .start_byte = 0,
        .end_byte = 10,
    };
    const r_str = try std.fmt.allocPrint(testing.allocator, "{f}", .{r});
    defer testing.allocator.free(r_str);
    try testing.expectEqualStrings(
        "Range(start_point=(0, 0), end_point=(1, 5), start_byte=0, end_byte=10)",
        r_str,
    );
}
