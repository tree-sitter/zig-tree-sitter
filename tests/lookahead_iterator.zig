const std = @import("std");
const testing = std.testing;
const ts = @import("tree_sitter");
const c = @import("tree-sitter-c");
const Language = ts.Language;

test "LookaheadIterator" {
    const language = Language.fromRaw(c.language());
    defer language.destroy();

    const state = language.nextState(1, 161);
    const lookahead = language.lookaheadIterator(state).?;
    defer lookahead.destroy();

    try testing.expectEqual(language, lookahead.language());
    try testing.expectEqual(0xFFFF, lookahead.currentSymbol());
    try testing.expectEqual(null, lookahead.currentSymbolName());

    try testing.expect(lookahead.next());
    try testing.expectEqual(160, lookahead.currentSymbol());
    try testing.expectEqualStrings("comment", lookahead.currentSymbolName().?);

    try testing.expect(lookahead.next());
    try testing.expectEqual(0, lookahead.currentSymbol());
    try testing.expectEqualStrings("end", lookahead.currentSymbolName().?);

    try testing.expect(!lookahead.next());
    try testing.expectEqual(null, lookahead.currentSymbolName());
    try testing.expect(!lookahead.next()); // exhaustion is sticky

    try testing.expect(lookahead.resetState(state));
    try testing.expectEqual(null, lookahead.currentSymbolName());

    try testing.expect(lookahead.next());
    try testing.expect(lookahead.reset(language, state));
    try testing.expectEqual(null, lookahead.currentSymbolName());
}
