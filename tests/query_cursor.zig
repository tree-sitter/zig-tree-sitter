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

test "QueryCursor.execWithOptions progress callback" {
    const language = Language.fromRaw(c.language());
    defer language.destroy();

    const line = "int a;\n";
    const buf: [5000][line.len]u8 = @splat(line.*);
    const source: []const u8 = @ptrCast(&buf);

    const parser = ts.Parser.create();
    defer parser.destroy();
    try parser.setLanguage(language);

    const tree = parser.parseString(source, null).?;
    defer tree.destroy();

    var error_offset: u32 = 0;
    const query = try ts.Query.create(language, "(identifier) @id", &error_offset);
    defer query.destroy();

    const Ctx = struct {
        calls: usize = 0,
        last_offset: u32 = 0,
        fn cancel(state: *const ts.QueryCursor.State) callconv(.c) bool {
            const ctx: *@This() =
                @ptrCast(@alignCast(state.payload.?));
            ctx.calls += 1;
            ctx.last_offset = state.current_byte_offset;
            return true;
        }
        fn keep(state: *const ts.QueryCursor.State) callconv(.c) bool {
            const ctx: *@This() =
                @ptrCast(@alignCast(state.payload.?));
            ctx.calls += 1;
            ctx.last_offset = state.current_byte_offset;
            return false;
        }
    };

    const cursor = ts.QueryCursor.create();
    defer cursor.destroy();

    // Returning true halts query execution early.
    var ctx: Ctx = .{};
    cursor.execWithOptions(query, tree.rootNode(), &.{
        .payload = @ptrCast(&ctx),
        .progress_callback = &Ctx.cancel,
    });
    var cancelled_matches: usize = 0;
    while (cursor.nextMatch()) |_| cancelled_matches += 1;
    try testing.expectEqual(1, ctx.calls);
    try testing.expect(ctx.last_offset > 0);
    try testing.expect(cancelled_matches < 5000);

    // Returning false lets all 5000 matches complete.
    ctx = .{};
    cursor.execWithOptions(query, tree.rootNode(), &.{
        .payload = @ptrCast(&ctx),
        .progress_callback = &Ctx.keep,
    });
    var full_matches: usize = 0;
    while (cursor.nextMatch()) |m| {
        if (full_matches == 0) cursor.removeMatch(m.id);
        full_matches += 1;
    }
    try testing.expect(ctx.calls > 0);
    try testing.expectEqual(5000, full_matches);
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
    try testing.expectError(error.InvalidRange, cursor.setPointRange(
        .{ .row = 10, .column = 0 },
        .{ .row = 5, .column = 0 },
    ));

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
