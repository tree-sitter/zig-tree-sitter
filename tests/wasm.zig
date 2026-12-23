const build = @import("build");
const std = @import("std");
const testing = std.testing;
const ts = @import("tree_sitter");

test "Wasm" {
    if (comptime !build.enable_wasm) return error.SkipZigTest;

    const engine = try ts.WasmEngine.init(null);
    defer engine.deinit();

    var error_message: []u8 = undefined;
    const store = ts.WasmStore.create(testing.allocator, engine, &error_message) catch |err| {
        std.log.err("{s}", .{error_message});
        testing.allocator.free(error_message);
        return err;
    };
    defer store.destroy();

    const wasm = @embedFile("tree-sitter-c.wasm");
    const language = store.loadLanguage(testing.allocator, "c", wasm, &error_message) catch |err| {
        std.log.err("{s}", .{error_message});
        testing.allocator.free(error_message);
        return err;
    };
    defer language.destroy();

    try testing.expect(language.isWasm());
    try testing.expectEqual(1, store.languageCount());

    const parser = ts.Parser.create();
    defer parser.destroy();

    try testing.expectError(error.IncompatibleLanguage, parser.setLanguage(language));
    parser.setWasmStore(store);
    defer _ = parser.takeWasmStore();
    try parser.setLanguage(language);

    const tree = parser.parseString("int main() {}", null).?;
    defer tree.destroy();

    try testing.expectEqualStrings("translation_unit", tree.rootNode().kind());

    try testing.expectError(error.ParseError, store.loadLanguage(testing.allocator, "c", "", &error_message));
    try testing.expectEqualStrings("failed to parse dylink section of Wasm module", error_message);
    testing.allocator.free(error_message);
}
