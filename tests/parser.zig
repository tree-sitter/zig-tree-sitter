const std = @import("std");
const testing = std.testing;
const ts = @import("tree_sitter");
const c = @import("tree-sitter-c");
const Language = ts.Language;

test "Parser" {
    const language = Language.fromRaw(c.language());
    defer language.destroy();

    const parser = ts.Parser.create();
    defer parser.destroy();
    try parser.setLanguage(language);

    try testing.expectEqual(language, parser.getLanguage());
    try testing.expectEqual(null, parser.getLogger().log);

    try testing.expectEqualSlices(ts.Range, &.{.{}}, parser.getIncludedRanges());
    try testing.expectError(error.IncludedRangesError, parser.setIncludedRanges(&.{ .{ .start_byte = 1 }, .{} }));

    try parser.setLanguage(null);
    try testing.expectEqual(null, parser.getLanguage());
    try testing.expectEqual(null, parser.parseString("int main() {}", null));
}

test "Parser.parse with Input callback" {
    const language = Language.fromRaw(c.language());
    defer language.destroy();

    const parser = ts.Parser.create();
    defer parser.destroy();
    try parser.setLanguage(language);

    // A read callback that serves the whole source in one chunk.
    const Reader = struct {
        fn read(payload: ?*anyopaque, byte_index: u32, _: ts.Point, bytes_read: *u32) callconv(.c) [*c]const u8 {
            const src: *const []const u8 = @ptrCast(@alignCast(payload.?));
            if (byte_index >= src.len) {
                bytes_read.* = 0;
                return "";
            }
            bytes_read.* = @intCast(src.len - byte_index);
            return src.ptr + byte_index;
        }
    };

    var source: []const u8 = "int main() {}";
    const tree = parser.parse(.{
        .payload = @ptrCast(&source),
        .read = &Reader.read,
        .encoding = .utf8,
    }, null).?;
    defer tree.destroy();

    try testing.expectEqualStrings("translation_unit", tree.rootNode().kind());
    try testing.expectEqual(13, tree.rootNode().endByte());
}

test "Parser.setLogger" {
    const language = Language.fromRaw(c.language());
    defer language.destroy();

    const parser = ts.Parser.create();
    defer parser.destroy();
    try parser.setLanguage(language);

    var calls: usize = 0;
    const L = struct {
        fn log(payload: ?*anyopaque, _: ts.Logger.LogType, _: [*:0]const u8) callconv(.c) void {
            const counter: *usize = @ptrCast(@alignCast(payload.?));
            counter.* += 1;
        }
    };
    parser.setLogger(.{ .payload = @ptrCast(&calls), .log = &L.log });

    const tree = parser.parseString("int main() {}", null).?;
    defer tree.destroy();

    try testing.expect(calls > 0);

    const logger = parser.getLogger();
    try testing.expect(logger.log != null);
    try testing.expectEqual(@as(?*anyopaque, @ptrCast(&calls)), logger.payload);
}

test "Parser.parseWithOptions progress callback" {
    const language = Language.fromRaw(c.language());
    defer language.destroy();

    const parser = ts.Parser.create();
    defer parser.destroy();
    try parser.setLanguage(language);

    // A large input so the progress callback is invoked mid-parse.
    const line = "int a;\n";
    const buf: [5000][line.len]u8 = @splat(line.*);
    const source: []const u8 = @ptrCast(&buf);
    const Ctx = struct {
        src: []const u8,
        calls: usize = 0,
        last_offset: u32 = 0,
        fn read(payload: ?*anyopaque, byte_index: u32, _: ts.Point, bytes_read: *u32) callconv(.c) [*c]const u8 {
            const ctx: *@This() = @ptrCast(@alignCast(payload.?));
            if (byte_index >= ctx.src.len) {
                bytes_read.* = 0;
                return "";
            }
            bytes_read.* = @intCast(ctx.src.len - byte_index);
            return ctx.src.ptr + byte_index;
        }
        fn cancel(state: *const ts.Parser.State) callconv(.c) bool {
            const ctx: *@This() =
                @ptrCast(@alignCast(state.payload.?));
            ctx.calls += 1;
            ctx.last_offset = state.current_byte_offset;
            return true;
        }
        fn keep(state: *const ts.Parser.State) callconv(.c) bool {
            const ctx: *@This() =
                @ptrCast(@alignCast(state.payload.?));
            ctx.calls += 1;
            ctx.last_offset = state.current_byte_offset;
            return false;
        }
    };
    var ctx = Ctx{ .src = source };
    const input: ts.Input = .{ .payload = @ptrCast(&ctx), .read = &Ctx.read, .encoding = .utf8 };

    // returning true from the progress callback cancels the parse
    try testing.expect(parser.parseWithOptions(input, null, .{
        .payload = @ptrCast(&ctx),
        .progress_callback = &Ctx.cancel,
    }) == null);
    try testing.expectEqual(1, ctx.calls);
    try testing.expect(ctx.last_offset > 0);

    // returning false lets it finish
    ctx.calls = 0;
    parser.reset();
    const tree = parser.parseWithOptions(input, null, .{
        .payload = @ptrCast(&ctx),
        .progress_callback = &Ctx.keep,
    }).?;
    defer tree.destroy();
    try testing.expect(ctx.calls > 0);
    try testing.expectEqualStrings("translation_unit", tree.rootNode().kind());
}

test "Parser.setIncludedRanges" {
    const language = Language.fromRaw(c.language());
    defer language.destroy();

    const parser = ts.Parser.create();
    defer parser.destroy();
    try parser.setLanguage(language);

    const source = "prefix int x = 1; suffix";
    const included: [1]ts.Range = .{.{
        .start_byte = 7,
        .end_byte = 17,
        .start_point = .{ .row = 0, .column = 7 },
        .end_point = .{ .row = 0, .column = 17 },
    }};
    try parser.setIncludedRanges(&included);
    try testing.expectEqualSlices(ts.Range, &included, parser.getIncludedRanges());

    const tree = parser.parseString(source, null).?;
    defer tree.destroy();
    try testing.expect(!tree.rootNode().hasError());
    try testing.expectEqual(7, tree.rootNode().startByte());
    try testing.expectEqual(17, tree.rootNode().endByte());

    try parser.setIncludedRanges(null);
    try testing.expectEqualSlices(ts.Range, &.{.{}}, parser.getIncludedRanges());
}

test "Parser.parseStringEncoding UTF-16" {
    const language = Language.fromRaw(c.language());
    defer language.destroy();

    const parser = ts.Parser.create();
    defer parser.destroy();
    try parser.setLanguage(language);

    const utf16le = std.unicode.utf8ToUtf16LeStringLiteral("int main() {}");
    const tree =
        parser.parseStringEncoding(std.mem.sliceAsBytes(utf16le), null, .utf16le).?;
    defer tree.destroy();

    try testing.expect(!tree.rootNode().hasError());
    try testing.expectEqualStrings("translation_unit", tree.rootNode().kind());
    try testing.expectEqual(utf16le.len * 2, tree.rootNode().endByte());
}

test "Parser.format" {
    const language = Language.fromRaw(c.language());
    defer language.destroy();

    const parser = ts.Parser.create();
    defer parser.destroy();

    const no_parser_str = try std.fmt.allocPrint(testing.allocator, "{f}", .{parser});
    defer testing.allocator.free(no_parser_str);
    try testing.expectEqualStrings("Parser(language=null)", no_parser_str);

    try parser.setLanguage(language);

    const parser_str = try std.fmt.allocPrint(testing.allocator, "{f}", .{parser});
    defer testing.allocator.free(parser_str);
    try testing.expectStringStartsWith(parser_str, "Parser(language=Language(id=0x");
}

test "Parser.printDotGraphs" {
    const language = Language.fromRaw(c.language());
    defer language.destroy();
    const parser = ts.Parser.create();
    defer parser.destroy();
    try parser.setLanguage(language);

    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const file = try tmp.dir.createFile(testing.io, "graphs.dot", .{ .read = true });
    defer file.close(testing.io);

    parser.printDotGraphs(file);
    const tree = parser.parseString("int main() {}", null).?;
    defer tree.destroy();
    parser.printDotGraphs(null);

    try testing.expect((try file.stat(testing.io)).size > 0);
}
