//! Exact primality testing and prime searches for unsigned 128-bit integers.
const std = @import("std");
const Montgomery = @import("montgomery.zig");

const bases = [_]u128{ 2, 3, 5, 7, 11, 13, 17, 19, 23, 29, 31, 37 };

// Smallest composite passing Miller–Rabin for every base above.
// Sorenson & Webster, Theorem 1.1, https://arxiv.org/abs/1509.00864
const first_pseudoprime = 318_665_857_834_031_151_167_461;

/// Returns true exactly when n is prime. Uses no allocator or randomness.
/// For large primes the running time depends on the factors of n - 1.
pub fn isPrime(n: u128) bool {
    if (n < 2) return false;
    for (bases) |p| {
        if (n % p == 0) return n == p;
        if (n < p * p) return true;
    }

    const mod = Montgomery.init(n);
    const s: u7 = @intCast(@ctz(n - 1));
    const d = (n - 1) >> s;
    for (bases) |base| {
        if (!millerRabin(mod, base, d, s)) return false;
    }
    return n < first_pseudoprime or pocklington(mod);
}

/// Returns the least prime strictly greater than n, or null if none fits.
pub fn nextPrime(n: u128) ?u128 {
    if (n < 2) return 2;
    var candidate = n;
    while (candidate < std.math.maxInt(u128)) {
        candidate = (candidate + 1) | 1;
        if (isPrime(candidate)) return candidate;
    }
    return null;
}

/// Returns the greatest prime strictly less than n, or null if n <= 2.
pub fn prevPrime(n: u128) ?u128 {
    if (n <= 2) return null;
    if (n == 3) return 2;
    var candidate = (n - 2) | 1;
    while (!isPrime(candidate)) candidate -= 2;
    return candidate;
}

// n - 1 = d * 2^s with d odd.
fn millerRabin(mod: Montgomery, base: u128, d: u128, s: u7) bool {
    const minus_one = mod.n - mod.one;
    var x = mod.pow(mod.encode(base), d);
    if (x == mod.one or x == minus_one) return true;
    for (1..s) |_| {
        x = mod.mul(x, x);
        if (x == minus_one) return true;
        if (x == mod.one) return false;
    }
    return false;
}

// Pocklington's theorem: each certified prime power in n - 1 divides
// p - 1 for every prime divisor p of n. Once their product F exceeds
// the remaining cofactor, F^2 >= n, so n cannot have a small divisor.
fn pocklington(mod: Montgomery) bool {
    const n = mod.n;
    var remaining = n - 1;
    while (remaining >= (n - 1) / remaining) {
        const q = primeDivisor(remaining);
        var a = mod.one;
        while (true) {
            a = mod.add(a, mod.one);
            const x = mod.pow(a, (n - 1) / q);
            if (x == mod.one) continue; // Try the next base for this q.
            if (mod.pow(x, q) != mod.one) return false;
            // The Montgomery scale is coprime to n, so it preserves gcds.
            if (std.math.gcd(difference(x, mod.one), n) != 1) return false;
            break;
        }
        while (remaining % q == 0) remaining /= q;
    }
    return true;
}

// Only called on cofactors of n - 1. Recursive primality tests therefore
// have strictly smaller inputs, and stop at the Miller–Rabin bound.
fn primeDivisor(value: u128) u128 {
    for (bases) |p| {
        if (value % p == 0) return p;
    }
    var q = value;
    while (!isPrime(q)) q = splitOddComposite(q);
    return q;
}

fn difference(a: u128, b: u128) u128 {
    return @max(a, b) - @min(a, b);
}

// Pollard's rho with Brent's power-of-two checkpoints. Try one odd
// divisor per batch as well, so even repeated bad cycles make progress.
fn splitOddComposite(n: u128) u128 {
    const mod = Montgomery.init(n);
    var trial: u128 = 3;
    var c = mod.one;
    restart: while (true) : (c = mod.add(c, mod.one)) {
        var y = mod.one;
        var span: u128 = 1;
        while (true) : (span *= 2) {
            const x = y;
            var left = span;
            while (left != 0) {
                if (n % trial == 0) return trial;
                trial += 2;

                const count: usize = @intCast(@min(left, 64));
                var product = mod.one;
                for (0..count) |_| {
                    y = mod.add(mod.mul(y, y), c);
                    product = mod.mul(product, difference(x, y));
                }
                const g = std.math.gcd(product, n);
                if (g == n) continue :restart;
                if (g > 1) return g;
                left -= count;
            }
        }
    }
}

test "agrees with a sieve for 0 through 9999" {
    var sieve = [_]bool{true} ** 10_000;
    sieve[0] = false;
    sieve[1] = false;
    for (2..100) |p| {
        if (!sieve[p]) continue;
        var multiple = p * p;
        while (multiple < sieve.len) : (multiple += p) sieve[multiple] = false;
    }
    for (sieve, 0..) |expected, n| {
        try std.testing.expectEqual(expected, isPrime(n));
    }
}

test "strong pseudoprimes including the exclusive Miller-Rabin bound" {
    for ([_]u128{
        3_215_031_751,
        341_550_071_728_321,
        3_825_123_056_546_413_051,
        first_pseudoprime,
        3_317_044_064_679_887_385_961_981,
    }) |n| try std.testing.expect(!isPrime(n));
}

test "primes across the u128 range" {
    for ([_]u128{
        (1 << 64) - 59,
        (1 << 64) + 13,
        first_pseudoprime + 22,
        (1 << 89) - 1,
        136 * ((1 << 89) - 1) + 1, // Requires a recursive proof for 2^89 - 1.
        (7 << 120) + 1,
        (1 << 127) - 1,
        (1 << 128) - 159,
    }) |n| try std.testing.expect(isPrime(n));
}

test "wide composites including a prime square and the u128 maximum" {
    const p = (1 << 64) - 59;
    for ([_]u128{
        1 << 64,
        (1 << 64) + 1,
        p * p,
        p * ((1 << 64) - 83),
        1 << 127,
        std.math.maxInt(u128),
    }) |n| try std.testing.expect(!isPrime(n));
}

test "neighboring primes exclude the input and handle the prime 2" {
    const expectEqual = std.testing.expectEqual;
    try expectEqual(@as(?u128, 2), nextPrime(0));
    try expectEqual(@as(?u128, 2), nextPrime(1));
    try expectEqual(@as(?u128, 3), nextPrime(2));
    try expectEqual(@as(?u128, 5), nextPrime(4));
    try expectEqual(@as(?u128, 101), nextPrime(97));
    try expectEqual(@as(?u128, null), prevPrime(0));
    try expectEqual(@as(?u128, null), prevPrime(1));
    try expectEqual(@as(?u128, null), prevPrime(2));
    try expectEqual(@as(?u128, 2), prevPrime(3));
    try expectEqual(@as(?u128, 3), prevPrime(4));
    try expectEqual(@as(?u128, 89), prevPrime(97));
}

test "prime searches stop at the u128 boundary" {
    const max = std.math.maxInt(u128);
    const largest = (1 << 128) - 159;
    try std.testing.expectEqual(@as(?u128, largest), prevPrime(max));
    try std.testing.expectEqual(@as(?u128, largest), nextPrime(largest - 1));
    try std.testing.expect(nextPrime(largest) == null);
    try std.testing.expect(nextPrime(max) == null);
}
