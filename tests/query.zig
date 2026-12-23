const std = @import("std");
const testing = std.testing;
const ts = @import("tree_sitter");
const c = @import("tree-sitter-c");
const Language = ts.Language;

test "Query" {
    const language = Language.fromRaw(c.language());
    defer language.destroy();

    var error_offset: u32 = 0;
    try testing.expectError(error.InvalidNodeType, ts.Query.create(language, "(foo) @foo", &error_offset));
    try testing.expectEqual(1, error_offset);

    const source =
        \\(identifier) @variable
        \\["{" "}" "(" ")"] @punctuation
        \\((identifier) @main
        \\ (#eq? @main "main"))
    ;
    var query = try ts.Query.create(language, source, &error_offset);
    defer query.destroy();

    try testing.expectEqual(3, query.patternCount());
    try testing.expectEqual(3, query.captureCount());
    try testing.expectEqual(2, query.stringCount());

    try testing.expectEqual(23, query.startByteForPattern(1));
    try testing.expectEqual(54, query.endByteForPattern(1));

    try testing.expect(query.isPatternRooted(0));
    try testing.expect(!query.isPatternNonLocal(2));
    try testing.expect(!query.isPatternGuaranteedAtStep(9));

    try testing.expectEqualStrings("punctuation", query.captureNameForId(1).?);
    try testing.expectEqual(.one, query.captureQuantifierForId(0, 0).?);
    try testing.expectEqualStrings("main", query.stringValueForId(1).?);

    const steps: [4]ts.Query.PredicateStep = .{
        .{ .type = .string, .value_id = 0 },
        .{ .type = .capture, .value_id = 2 },
        .{ .type = .string, .value_id = 1 },
        .{ .type = .done, .value_id = 0 },
    };
    try testing.expectEqualSlices(ts.Query.PredicateStep, &steps, query.predicatesForPattern(2));
}

test "Query.dupe" {
    const language = Language.fromRaw(c.language());
    defer language.destroy();

    const source =
        \\(identifier) @name
        \\(compound_statement) @body
    ;
    var error_offset: u32 = 0;
    const query = try ts.Query.create(language, source, &error_offset);
    defer query.destroy();

    const copy = query.dupe();
    defer copy.destroy();
    copy.disablePattern(1);

    const parser = ts.Parser.create();
    defer parser.destroy();
    try parser.setLanguage(language);

    const tree = parser.parseString("int main() { return 1; }", null).?;
    defer tree.destroy();

    const cursor = ts.QueryCursor.create();
    defer cursor.destroy();

    // The copy has pattern 1 disabled, so it only matches @name.
    cursor.exec(copy, tree.rootNode());
    const copy_match = cursor.nextMatch().?;
    try testing.expectEqual(0, copy_match.pattern_index);
    try testing.expectEqualStrings("identifier", copy_match.captures[0].node.kind());
    try testing.expectEqual(null, cursor.nextMatch());

    // The original is unaffected and still matches both @name and @body.
    cursor.exec(query, tree.rootNode());
    const m0 = cursor.nextMatch().?;
    try testing.expectEqual(0, m0.pattern_index);
    try testing.expectEqualStrings("identifier", m0.captures[0].node.kind());
    const m1 = cursor.nextMatch().?;
    try testing.expectEqual(1, m1.pattern_index);
    try testing.expectEqualStrings("compound_statement", m1.captures[0].node.kind());
    try testing.expectEqual(null, cursor.nextMatch());
}

test "Query.errors" {
    const language = Language.fromRaw(c.language());
    defer language.destroy();

    var error_offset: u32 = 0;
    try testing.expectError(
        error.InvalidSyntax,
        ts.Query.create(language, "(identifier", &error_offset),
    );
    try testing.expectError(
        error.InvalidField,
        ts.Query.create(language, "(function_definition bogus: (identifier))", &error_offset),
    );
    try testing.expectError(
        error.InvalidCapture,
        ts.Query.create(language, "((identifier) @a (#eq? @b \"x\"))", &error_offset),
    );
    try testing.expectError(
        error.InvalidStructure,
        ts.Query.create(language, "(identifier (identifier))", &error_offset),
    );
}

test "Query.disableCapture and bounds checks" {
    const language = Language.fromRaw(c.language());
    defer language.destroy();

    var error_offset: u32 = 0;
    const query = try ts.Query.create(language, "(identifier) @id", &error_offset);
    defer query.destroy();

    // Out-of-bounds lookups return null safely.
    try testing.expectEqual(null, query.captureNameForId(99));
    try testing.expectEqual(null, query.captureQuantifierForId(99, 0));
    try testing.expectEqual(null, query.captureQuantifierForId(0, 99));
    try testing.expectEqual(null, query.stringValueForId(0));

    query.disableCapture("id");

    const parser = ts.Parser.create();
    defer parser.destroy();
    try parser.setLanguage(language);

    const tree = parser.parseString("int main() {}", null).?;
    defer tree.destroy();

    const cursor = ts.QueryCursor.create();
    defer cursor.destroy();
    cursor.exec(query, tree.rootNode());

    const match = cursor.nextMatch().?;
    try testing.expectEqual(0, match.captures.len);
}
