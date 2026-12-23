const std = @import("std");
const testing = std.testing;
const ts = @import("tree_sitter");
const c = @import("tree-sitter-c");
const Language = ts.Language;

test "Language" {
    const language = Language.fromRaw(c.language());
    defer language.destroy();

    try testing.expectEqual(15, language.abiVersion());
    try testing.expect(language.semanticVersion() != null);
    try testing.expect(language.nodeKindCount() > 1);
    try testing.expect(language.fieldCount() > 1);
    try testing.expect(language.parseStateCount() > 1);
    try testing.expect(language.fieldIdForName("body") > 0);
    try testing.expect(language.fieldNameForId(1) != null);
    try testing.expectEqual(161, language.idForNodeKind("translation_unit", true));
    try testing.expectEqualStrings("identifier", language.nodeKindForId(1) orelse "");
    try testing.expect(language.nodeKindIsNamed(1));
    try testing.expect(language.nodeKindIsVisible(1));
    try testing.expect(!language.nodeKindIsSupertype(1));
    try testing.expect(language.nextState(1, 161) > 1);
    try testing.expect(!language.isWasm());

    const copy = language.dupe();
    try testing.expectEqual(language, copy);
    copy.destroy();
}

test "Language.supertypes" {
    const language = Language.fromRaw(c.language());
    defer language.destroy();

    for (language.supertypes()) |supertype| {
        try testing.expect(language.nodeKindForId(supertype) != null);
        const subtypes = language.subtypesForSupertype(supertype);
        try testing.expect(subtypes.len > 0);
        for (subtypes) |sub| try testing.expect(language.nodeKindForId(sub) != null);
    }

    try testing.expectEqual(0, language.subtypesForSupertype(0).len);
}

test "Language.format" {
    const language = Language.fromRaw(c.language());
    defer language.destroy();

    const lang_str = try std.fmt.allocPrint(testing.allocator, "{f}", .{language});
    defer testing.allocator.free(lang_str);
    try testing.expectStringStartsWith(lang_str, "Language(id=0x");
    try testing.expect(std.mem.indexOf(u8, lang_str, "version=15") != null);
    try testing.expect(std.mem.indexOf(u8, lang_str, "name=") != null);
}
