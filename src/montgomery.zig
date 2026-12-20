//! Arithmetic modulo an odd n > 1. Store x as xR mod n, R = 2^128,
//! so repeated multiplication needs no wide division.
const Montgomery = @This();

n: u128,
inverse: u128,
one: u128,

pub fn init(n: u128) Montgomery {
    // Newton iteration doubles the number of correct bits from 1 to 128.
    var inverse: u128 = 1;
    for (0..7) |_| inverse *%= 2 -% (n *% inverse);
    return .{ .n = n, .inverse = inverse, .one = (-%n) % n };
}

pub fn encode(m: Montgomery, a: u128) u128 {
    return @intCast((@as(u256, a) * m.one) % m.n);
}

pub fn add(m: Montgomery, a: u128, b: u128) u128 {
    const gap = m.n - b;
    return if (a >= gap) a - gap else a + b;
}

pub fn mul(m: Montgomery, a: u128, b: u128) u128 {
    // Choose k so ab - kn is divisible by R. The low halves cancel,
    // and the quotient lies strictly between -n and n.
    const ab = @as(u256, a) * b;
    const k = @as(u128, @truncate(ab)) *% m.inverse;
    const kn = @as(u256, k) * m.n;
    const hi: u128 = @intCast(ab >> 128);
    const correction: u128 = @intCast(kn >> 128);
    return if (hi >= correction) hi - correction else m.n - (correction - hi);
}

pub fn pow(m: Montgomery, base: u128, exponent: u128) u128 {
    var result = m.one;
    var x = base;
    var e = exponent;
    while (e != 0) : (e >>= 1) {
        if (e & 1 != 0) result = m.mul(result, x);
        x = m.mul(x, x);
    }
    return result;
}

test "Montgomery arithmetic agrees with wide remainders" {
    const std = @import("std");
    var prng = std.Random.DefaultPrng.init(0);
    const random = prng.random();
    for ([_]u128{ 3, 41, (1 << 64) + 13, (1 << 127) - 1, (1 << 128) - 159, std.math.maxInt(u128) }) |n| {
        const m = init(n);
        for (0..100) |i| {
            const a = if (i == 0) n - 1 else random.int(u128) % n;
            const b = if (i == 0) n - 1 else random.int(u128) % n;
            const sum = m.add(m.encode(a), m.encode(b));
            const product = m.mul(m.encode(a), m.encode(b));
            // Multiplication by an unscaled 1 converts back to ordinary integers.
            try std.testing.expectEqual((@as(u256, a) + b) % n, m.mul(sum, 1));
            try std.testing.expectEqual((@as(u256, a) * b) % n, m.mul(product, 1));
        }
    }
}
