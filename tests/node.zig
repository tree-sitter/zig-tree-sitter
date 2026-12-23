const std = @import("std");
const testing = std.testing;
const ts = @import("tree_sitter");
const c = @import("tree-sitter-c");
const Language = ts.Language;

test "Node" {
    ts.setAllocator(testing.allocator);
    defer ts.setAllocator(null);

    const language = Language.fromRaw(c.language());
    defer language.destroy();

    const parser = ts.Parser.create();
    defer parser.destroy();
    try parser.setLanguage(language);

    const tree = parser.parseStringEncoding("int main() {}", null, .utf8).?;
    defer tree.destroy();
    var node = tree.rootNode();

    try testing.expectEqual(tree, node.tree);
    try testing.expectEqual(tree.getLanguage(), node.getLanguage());

    try testing.expectEqual(161, node.kindId());
    try testing.expectEqual(161, node.grammarId());
    try testing.expectEqualStrings("translation_unit", node.kind());
    try testing.expectEqualStrings("translation_unit", node.grammarKind());

    try testing.expect(node.isNamed());
    try testing.expect(!node.isExtra());
    try testing.expect(!node.isError());
    try testing.expect(!node.isMissing());

    try testing.expectEqual(0, node.parseState());
    try testing.expectEqual(0, node.nextParseState());

    try testing.expectEqual(0, node.startByte());
    try testing.expectEqual(13, node.endByte());
    try testing.expectEqual(0, node.startPoint().column);
    try testing.expectEqual(13, node.endPoint().column);

    const range = node.range();
    try testing.expectEqual(0, range.start_byte);
    try testing.expectEqual(13, range.end_byte);
    try testing.expectEqual(0, range.start_point.column);
    try testing.expectEqual(13, range.end_point.column);

    try testing.expectEqual(1, node.childCount());
    try testing.expectEqual(1, node.namedChildCount());
    try testing.expectEqual(11, node.descendantCount());

    node = node.child(0).?;
    try testing.expectEqual(tree.rootNode(), node.parent());
    try testing.expectEqualStrings("function_declarator", node.namedChild(1).?.kind());
    try testing.expectEqual(null, node.childByFieldId(1));
    try testing.expectEqualStrings("primitive_type", node.childByFieldName("type").?.kind());

    try testing.expectEqualStrings("function_declarator", node.child(0).?.nextSibling().?.kind());
    try testing.expectEqualStrings("function_declarator", node.child(0).?.nextNamedSibling().?.kind());
    try testing.expectEqualStrings("function_declarator", node.child(2).?.prevSibling().?.kind());
    try testing.expectEqualStrings("function_declarator", node.child(2).?.prevNamedSibling().?.kind());

    try testing.expectEqual(node, tree.rootNode().childWithDescendant(node));
    try testing.expectEqualStrings("{", node.descendantForByteRange(11, 12).?.kind());
    try testing.expectEqualStrings("compound_statement", node.namedDescendantForByteRange(11, 12).?.kind());

    const points: [2]ts.Point = .{ .{ .row = 0, .column = 4 }, .{ .row = 0, .column = 8 } };
    try testing.expectEqualStrings("identifier", node.descendantForPointRange(points[0], points[1]).?.kind());
    try testing.expectEqualStrings("identifier", node.namedDescendantForPointRange(points[0], points[1]).?.kind());

    try testing.expectEqualStrings("body", node.fieldNameForChild(2).?);
    try testing.expectEqualStrings("body", node.fieldNameForNamedChild(2).?);

    const sexp = try node.toSexp(testing.allocator);
    defer testing.allocator.free(sexp);
    try testing.expectStringStartsWith(sexp, "(function_definition type:");

    const new_tree = tree.dupe();
    defer new_tree.destroy();
    const edit: ts.InputEdit = .{
        .start_byte = 0,
        .start_point = .{ .row = 0, .column = 0 },
        .old_end_byte = 13,
        .new_end_byte = 9,
        .old_end_point = .{ .row = 0, .column = 13 },
        .new_end_point = .{ .row = 0, .column = 9 },
    };
    new_tree.edit(edit);
    node = new_tree.rootNode();
    node.edit(edit);

    try testing.expect(node.hasChanges());
    try testing.expect(!node.hasError());
}

test "Node error, missing, extra, childForByte, and format" {
    const language = Language.fromRaw(c.language());
    defer language.destroy();

    const parser = ts.Parser.create();
    defer parser.destroy();
    try parser.setLanguage(language);

    // Extra node (comment) and firstChildForByte / firstNamedChildForByte + format
    {
        const tree = parser.parseString("/* comment */ int main() {}", null).?;
        defer tree.destroy();

        const root = tree.rootNode();
        const comment = root.child(0).?;
        try testing.expect(comment.isExtra());

        const func = root.child(1).?;
        try testing.expectEqualStrings("function_declarator", func.firstChildForByte(19).?.kind());
        try testing.expectEqualStrings("compound_statement", func.firstNamedChildForByte(25).?.kind());

        const formatted = try std.fmt.allocPrint(testing.allocator, "{f}", .{func});
        defer testing.allocator.free(formatted);
        try testing.expectStringStartsWith(formatted, "Node(id=0x");
        try testing.expect(std.mem.indexOf(u8, formatted, "kind=function_definition") != null);
    }

    // Syntax error node
    {
        const tree = parser.parseString("int main( {}", null).?;
        defer tree.destroy();
        try testing.expect(tree.rootNode().hasError());
    }

    // Missing node and tree-sitter 0.27 parseState on missing nodes
    {
        const tree = parser.parseString("int x = 1", null).?;
        defer tree.destroy();

        const root = tree.rootNode();
        try testing.expect(root.hasError());
        const decl = root.child(0).?;
        const missing = decl.child(decl.childCount() - 1).?;
        try testing.expect(missing.isMissing());
        try testing.expect(missing.parseState() != 0);

        const lookahead =
            language.lookaheadIterator(missing.parseState()).?;
        defer lookahead.destroy();
        try testing.expect(lookahead.next());
    }
}

test "Node.children" {
    const language = Language.fromRaw(c.language());
    defer language.destroy();

    const parser = ts.Parser.create();
    defer parser.destroy();
    try parser.setLanguage(language);

    const tree = parser.parseString("int main() { return 0; }", null).?;
    defer tree.destroy();

    const root = tree.rootNode();
    var cursor = root.walk();
    defer cursor.destroy();

    const func = root.child(0).?; // function_definition

    // children(): all direct children, returned as an owned slice
    const children = try func.children(&cursor, testing.allocator);
    defer testing.allocator.free(children);
    try testing.expectEqual(3, children.len);
    try testing.expectEqualStrings("primitive_type", children[0].kind());
    try testing.expectEqualStrings("function_declarator", children[1].kind());
    try testing.expectEqualStrings("compound_statement", children[2].kind());

    // namedChildren(): anonymous tokens (the braces) are filtered out
    const body = func.childByFieldName("body").?; // compound_statement
    const named = try body.namedChildren(&cursor, testing.allocator);
    defer testing.allocator.free(named);
    try testing.expectEqual(1, named.len);
    try testing.expectEqualStrings("return_statement", named[0].kind());

    // childrenByFieldName() / childrenByFieldId()
    const by_name = try func.childrenByFieldName("type", &cursor, testing.allocator);
    defer testing.allocator.free(by_name);
    try testing.expectEqual(1, by_name.len);
    try testing.expectEqualStrings("primitive_type", by_name[0].kind());

    const by_id = try func.childrenByFieldId(
        language.fieldIdForName("body"),
        &cursor,
        testing.allocator,
    );
    defer testing.allocator.free(by_id);
    try testing.expectEqual(1, by_id.len);
    try testing.expectEqualStrings("compound_statement", by_id[0].kind());

    // empty cases still return a valid, freeable slice
    const leaf = try children[0].children(&cursor, testing.allocator); // primitive_type is a leaf
    defer testing.allocator.free(leaf);
    try testing.expectEqual(0, leaf.len);

    const no_field = try func.childrenByFieldId(0, &cursor, testing.allocator);
    defer testing.allocator.free(no_field);
    try testing.expectEqual(0, no_field.len);
}
