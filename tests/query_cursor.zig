const std = @import("std");
const testing = std.testing;
const ts = @import("tree_sitter");
const c = @import("tree-sitter-c");
const Language = ts.Language;

test "QueryCursor" {
    const language = Language.fromRaw(c.language());
    defer language.destroy();

    const source =
        \\(identifier) @variable
        \\["{" "}" "(" ")"] @punctuation
        \\((identifier) @main
        \\ (#eq? @main "main"))
    ;
    var error_offset: u32 = 0;
    var query = try ts.Query.create(language, source, &error_offset);
    defer query.destroy();

    const parser = ts.Parser.create();
    defer parser.destroy();
    try parser.setLanguage(language);

    const tree = parser.parseStringEncoding("int main() {}", null, .utf8).?;
    defer tree.destroy();

    const cursor = ts.QueryCursor.create();
    defer cursor.destroy();

    cursor.exec(query, tree.rootNode());

    try testing.expect(!cursor.didExceedMatchLimit());
    try testing.expectEqual(0xFFFFFFFF, cursor.getMatchLimit());

    var match = cursor.nextMatch().?;
    try testing.expectEqual(0, match.id);
    try testing.expectEqual(0, match.pattern_index);
    try testing.expectEqual(1, match.captures.len);
    try testing.expectEqual(0, match.captures[0].index);
    try testing.expectEqualStrings("identifier", match.captures[0].node.kind());

    _ = cursor.nextMatch();

    match = cursor.nextCapture().?[1];
    try testing.expectEqual(2, match.id);
    try testing.expectEqual(1, match.pattern_index);
    try testing.expectEqual(1, match.captures.len);
    try testing.expectEqual(1, match.captures[0].index);
    try testing.expectEqualStrings("(", match.captures[0].node.kind());
}

test "QueryCursor limits and ranges" {
    const language = Language.fromRaw(c.language());
    defer language.destroy();

    var error_offset: u32 = 0;
    const query = try ts.Query.create(language, "(identifier) @id", &error_offset);
    defer query.destroy();

    const parser = ts.Parser.create();
    defer parser.destroy();
    try parser.setLanguage(language);

    const tree = parser.parseString("int main() { return x; }", null).?;
    defer tree.destroy();

    const cursor = ts.QueryCursor.create();
    defer cursor.destroy();

    cursor.setMatchLimit(16);
    try testing.expectEqual(16, cursor.getMatchLimit());

    try cursor.setByteRange(0, 1000);
    try testing.expectError(error.InvalidRange, cursor.setByteRange(10, 5));

    try cursor.setPointRange(
        .{ .row = 0, .column = 0 },
        .{ .row = 100, .column = 0 },
    );

    cursor.setMaxStartDepth(0xFFFFFFFF);

    cursor.exec(query, tree.rootNode());
    var count: usize = 0;
    while (cursor.nextMatch()) |_| count += 1;
    try testing.expect(count >= 1);
}
