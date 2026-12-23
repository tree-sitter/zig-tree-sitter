const std = @import("std");
const testing = std.testing;
const ts = @import("tree_sitter");
const c = @import("tree-sitter-c");
const Language = ts.Language;

test "Tree" {
    const language = Language.fromRaw(c.language());
    defer language.destroy();

    const parser = ts.Parser.create();
    defer parser.destroy();
    try parser.setLanguage(language);

    const tree = parser.parseString("int main() {}", null).?;
    defer tree.destroy();
    try testing.expectEqual(language, tree.getLanguage());
    try testing.expectEqual(13, tree.rootNode().endByte());
    try testing.expectEqual(3, tree.rootNodeWithOffset(3, .{ .row = 0, .column = 3 }).startByte());

    var ranges = try tree.getIncludedRanges(testing.allocator);
    var range: ts.Range = .{
        .start_point = .{ .row = 0, .column = 0 },
        .end_point = .{ .row = 0xFFFFFFFF, .column = 0xFFFFFFFF },
        .start_byte = 0,
        .end_byte = 0xFFFFFFFF,
    };
    try testing.expectEqualSlices(ts.Range, &.{range}, ranges);
    testing.allocator.free(ranges);

    const old_tree = tree.dupe();
    try testing.expect(tree != old_tree);
    defer old_tree.destroy();

    old_tree.edit(.{
        .start_byte = 0,
        .start_point = .{ .row = 0, .column = 0 },
        .old_end_byte = 13,
        .new_end_byte = 9,
        .old_end_point = .{ .row = 0, .column = 13 },
        .new_end_point = .{ .row = 0, .column = 9 },
    });
    const new_tree = parser.parseStringEncoding("main() {}", old_tree, .utf8).?;
    defer new_tree.destroy();
    range = .{
        .start_point = .{ .row = 0, .column = 0 },
        .end_point = .{ .row = 0, .column = 9 },
        .start_byte = 0,
        .end_byte = 9,
    };
    ranges = try old_tree.getChangedRanges(testing.allocator, new_tree);
    try testing.expectEqualSlices(ts.Range, &.{range}, ranges);
    testing.allocator.free(ranges);
}

test "Tree.printDotGraph" {
    const language = Language.fromRaw(c.language());
    defer language.destroy();
    const parser = ts.Parser.create();
    defer parser.destroy();
    try parser.setLanguage(language);
    const tree = parser.parseString("int main() {}", null).?;
    defer tree.destroy();

    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const file = try tmp.dir.createFile(testing.io, "tree.dot", .{ .read = true });
    defer file.close(testing.io);

    tree.printDotGraph(file);
    try testing.expect((try file.stat(testing.io)).size > 0);
}
