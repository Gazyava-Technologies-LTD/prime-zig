//! Arithmetic modulo an odd n > 1. Store x as xR mod n, R = 2^bits,
//! so repeated multiplication needs no wide division.
const std = @import("std");

pub fn Montgomery(comptime T: type) type {
    const bits = @bitSizeOf(T);
    const Wide = std.meta.Int(.unsigned, 2 * bits);
    return struct {
        const Self = @This();

        n: T,
        inverse: T,
        one: T,

        pub fn init(n: T) Self {
            // Newton iteration doubles the number of correct bits on each step.
            var inverse: T = 1;
            for (0..std.math.log2_int(usize, bits)) |_| inverse *%= 2 -% (n *% inverse);
            return .{ .n = n, .inverse = inverse, .one = (-%n) % n };
        }

        pub fn encode(m: Self, a: T) T {
            return @intCast((@as(Wide, a) * m.one) % m.n);
        }

        pub fn add(m: Self, a: T, b: T) T {
            const gap = m.n - b;
            return if (a >= gap) a - gap else a + b;
        }

        pub fn mul(m: Self, a: T, b: T) T {
            // Choose k so ab - kn is divisible by R. The low halves cancel,
            // and the quotient lies strictly between -n and n.
            const ab = @as(Wide, a) * b;
            const k = @as(T, @truncate(ab)) *% m.inverse;
            const kn = @as(Wide, k) * m.n;
            const hi: T = @intCast(ab >> bits);
            const correction: T = @intCast(kn >> bits);
            return if (hi >= correction) hi - correction else m.n - (correction - hi);
        }

        pub fn pow(m: Self, base: T, exponent: T) T {
            var result = m.one;
            var x = base;
            var e = exponent;
            while (e != 0) : (e >>= 1) {
                if (e & 1 != 0) result = m.mul(result, x);
                x = m.mul(x, x);
            }
            return result;
        }
    };
}

test "Montgomery arithmetic agrees with wide remainders" {
    try checkArithmetic(u32, &.{ 3, 41, (1 << 31) - 1, std.math.maxInt(u32) });
    try checkArithmetic(u64, &.{ (1 << 32) + 1, (1 << 64) - 59, std.math.maxInt(u64) });
    try checkArithmetic(u128, &.{ (1 << 64) + 13, (1 << 127) - 1, (1 << 128) - 159, std.math.maxInt(u128) });
}

fn checkArithmetic(comptime T: type, moduli: []const T) !void {
    var prng = std.Random.DefaultPrng.init(0);
    const random = prng.random();
    for (moduli) |n| {
        const m = Montgomery(T).init(n);
        for (0..100) |i| {
            const a = if (i == 0) n - 1 else random.int(T) % n;
            const b = if (i == 0) n - 1 else random.int(T) % n;
            const sum = m.add(m.encode(a), m.encode(b));
            const product = m.mul(m.encode(a), m.encode(b));
            // Multiplication by an unscaled 1 converts back to ordinary integers.
            try std.testing.expectEqual((@as(u256, a) + b) % n, m.mul(sum, 1));
            try std.testing.expectEqual((@as(u256, a) * b) % n, m.mul(product, 1));
        }
    }
}
