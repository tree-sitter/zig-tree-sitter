const build = @import("build");
const std = @import("std");
const testing = std.testing;
const ts = @import("tree_sitter");

test {
    _ = @import("language.zig");
    _ = @import("lookahead_iterator.zig");
    _ = @import("node.zig");
    _ = @import("parser.zig");
    _ = @import("point.zig");
    _ = @import("query.zig");
    _ = @import("query_cursor.zig");
    _ = @import("tree.zig");
    _ = @import("tree_cursor.zig");
    _ = @import("wasm.zig");
}

test "refAllDecls" {
    testing.refAllDecls(ts);

    inline for (.{
        ts.Language,    ts.LookaheadIterator, ts.Node,
        ts.Input,       ts.InputEdit,         ts.Logger,
        ts.Tree,        ts.TreeCursor,        ts.Query,
        ts.QueryCursor, ts.Point,             ts.Range,
    }) |T| testing.refAllDecls(T);

    if (comptime build.enable_wasm) {
        inline for (.{ ts.Parser, ts.WasmEngine, ts.WasmStore }) |T|
            testing.refAllDecls(T);
    } else {
        inline for (comptime std.meta.declarations(ts.Parser)) |decl| {
            if (comptime std.mem.eql(u8, decl, "setWasmStore") or
                std.mem.eql(u8, decl, "takeWasmStore")) continue;
            _ = &@field(ts.Parser, decl);
        }
    }
}
