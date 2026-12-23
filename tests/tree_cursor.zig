const std = @import("std");
const testing = std.testing;
const ts = @import("tree_sitter");
const c = @import("tree-sitter-c");
const Language = ts.Language;

test "TreeCursor" {
    const language = Language.fromRaw(c.language());
    defer language.destroy();

    const parser = ts.Parser.create();
    defer parser.destroy();
    try parser.setLanguage(language);

    const tree = parser.parseStringEncoding("int main() {}", null, .utf8).?;
    defer tree.destroy();
    const root_node = tree.rootNode();

    var cursor = root_node.walk();
    defer cursor.destroy();

    var node = cursor.node();
    try testing.expect(node.eql(root_node));
    try testing.expectEqual(node, cursor.node());

    var copy = cursor.dupe();
    try testing.expect(cursor.id != copy.id);
    try testing.expectEqual(cursor.tree, copy.tree);

    cursor.resetTo(&copy);
    try testing.expectEqual(copy.node(), cursor.node());
    copy.destroy();

    try testing.expect(cursor.gotoFirstChild());
    try testing.expectEqualStrings("function_definition", cursor.node().kind());
    try testing.expectEqual(1, cursor.depth());

    try testing.expect(cursor.gotoLastChild());
    try testing.expectEqualStrings("compound_statement", cursor.node().kind());
    try testing.expectEqualStrings("body", cursor.fieldName().?);

    try testing.expect(cursor.gotoParent());
    try testing.expectEqualStrings("function_definition", cursor.node().kind());
    try testing.expectEqual(0, cursor.fieldId());

    try testing.expect(!cursor.gotoNextSibling());
    try testing.expect(!cursor.gotoPreviousSibling());

    cursor.gotoDescendant(2);
    try testing.expectEqual(2, cursor.descendantIndex());
    cursor.reset(root_node);

    try testing.expectEqual(0, cursor.gotoFirstChildForByte(1));
    try testing.expectEqual(1, cursor.gotoFirstChildForPoint(.{ .row = 0, .column = 5 }));
    try testing.expectEqualStrings("declarator", cursor.fieldName().?);
}
