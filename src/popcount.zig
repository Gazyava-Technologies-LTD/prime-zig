//! Count the set bits in at most one segment (256 words).
const builtin = @import("builtin");
const std = @import("std");

pub const supported = builtin.cpu.arch.isX86() and builtin.cpu.has(.x86, .avx512vpopcntdq);

pub fn count(words: []const u64, comptime vector: bool) u32 {
    std.debug.assert(words.len <= 256);
    var total: u32 = 0;
    var i: usize = 0;
    if (vector) {
        const V = @Vector(8, u64);
        var sums: V = @splat(0);
        while (i + 8 <= words.len) : (i += 8) {
            const block: V = words[i..][0..8].*;
            sums += @intCast(@popCount(block));
        }
        total = @intCast(@reduce(.Add, sums));
    }
    for (words[i..]) |word| total += @popCount(word);
    return total;
}

test "scalar and vector reductions agree on every tail length" {
    var words: [256]u64 = undefined;
    for (&words, 0..) |*word, i| word.* = ~@as(u64, i);
    for (0..257) |len| try std.testing.expectEqual(count(words[0..len], false), count(words[0..len], true));
}
