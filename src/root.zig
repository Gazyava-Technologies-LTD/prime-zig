//! Test unsigned integers through `u128` and search for primes without a heap allocator.
//! Untyped integer literals default to `u128`. Searches preserve the input width.
//!
//! Use `isPrime` for an exact decision or `isProbPrime` for a randomized screen.
//! Use `nextPrime` and `prevPrime` to exclude a starting value. For inclusive
//! ranges use `primeIterator` or `primeCount`.
const std = @import("std");
const Montgomery = @import("montgomery.zig").Montgomery;
const Sieve = @import("sieve.zig");

const bases = [_]u32{ 2, 3, 5, 7, 11, 13, 17, 19, 23, 29, 31, 37 };

// Smallest composite passing Miller–Rabin for every base above.
// Sorenson & Webster, Theorem 1.1, https://arxiv.org/abs/1509.00864
const first_pseudoprime = 318_665_857_834_031_151_167_461;

// Allow ordinary constant expressions to run several Miller-Rabin rounds
// without requiring callers to adjust the compiler's default branch quota.
const comptime_quota = 50_000;

fn Input(comptime T: type) type {
    if (T == comptime_int) return u128;
    if (@typeInfo(T) == .int) {
        const info = @typeInfo(T).int;
        if (info.signedness == .unsigned and info.bits <= 128) return T;
    }
    @compileError("expected an unsigned integer up to u128, found " ++ @typeName(T));
}

/// Returns true exactly when `value` is prime. Both 0 and 1 return false.
/// Large candidates may require a proof using factors of `value - 1`.
/// Run expensive proofs at runtime to avoid the compiler's evaluation limit.
pub fn isPrime(value: anytype) bool {
    if (@inComptime()) @setEvalBranchQuota(comptime_quota);
    const n: Input(@TypeOf(value)) = value;
    if (trialDivision(n)) |result| return result;

    // The first composite passing the first five bases is 2,152,302,898,747
    // (https://oeis.org/A014233), so five suffice throughout u32.
    if (n <= std.math.maxInt(u32)) return passesBases(Montgomery(u32).init(@intCast(n)), bases[0..5]);
    if (n <= std.math.maxInt(u64)) return passesBases(Montgomery(u64).init(@intCast(n)), &bases);

    const mod = Montgomery(u128).init(n);
    if (!passesBases(mod, &bases)) return false;
    return n < first_pseudoprime or pocklington(mod);
}

/// Returns true if the input is prime and has a prime neighbor at distance two.
/// Both 11 and 13 qualify. The partner may exceed the input type's range.
pub fn isTwinPrime(value: anytype) bool {
    const n: u128 = @as(Input(@TypeOf(value)), value);
    if (!isPrime(n)) return false;
    return isPrime(n - 2) or (n <= std.math.maxInt(u128) - 2 and isPrime(n + 2));
}

/// Distance from the greatest prime <= n to the next prime. Returns null
/// below 2 or when the upper neighbor does not fit the input type.
pub fn primeGap(n: anytype) ?Input(@TypeOf(n)) {
    const upper = nextPrime(n) orelse return null;
    const lower = if (isPrime(n)) n else prevPrime(n) orelse return null;
    return upper - lower;
}

/// Tests whether n and (n - 1) / 2 are both prime.
pub fn isSafePrime(value: anytype) bool {
    const n: u128 = @as(Input(@TypeOf(value)), value);
    return n >= 5 and isPrime((n - 1) / 2) and isPrime(n);
}

/// Tests `n` and `2*n + 1`. Returns `null` when `2*n + 1` exceeds the input width.
pub fn isSophieGermainPrime(value: anytype) ?bool {
    const T = Input(@TypeOf(value));
    const n: u128 = @as(T, value);
    if (@bitSizeOf(T) == 0 or n > std.math.maxInt(T) / 2) return null;
    return isPrime(n) and isPrime(2 * n + 1);
}

/// Tests whether n is a prime of the form 2^p - 1.
pub fn isMersennePrime(value: anytype) bool {
    const n: u128 = @as(Input(@TypeOf(value)), value);
    return n & (n +% 1) == 0 and isPrime(n);
}

/// Tests whether n is p^k for a prime p and k >= 1.
pub fn isPrimePower(value: anytype) bool {
    const n: u128 = @as(Input(@TypeOf(value)), value);
    if (n < 2) return false;
    if (n & 1 == 0) return @popCount(n) == 1;
    if (isPrime(n)) return true;

    // Search only prime exponents. An exact kth root is a prime power
    // iff n is, and is strictly smaller. Never round through floating point.
    const bits: usize = 128 - @clz(n);
    for (2..bits) |k| {
        if (!isPrime(k)) continue;
        var lo: u128 = 2;
        var hi = @as(u128, 1) << @intCast((bits + k - 1) / k);
        while (lo <= hi) {
            const mid = (lo + hi) / 2;
            var power: u128 = 1;
            for (0..k) |_| {
                const product = @mulWithOverflow(power, mid);
                if (product[1] != 0 or product[0] > n) break;
                power = product[0];
            } else {
                if (power == n) return isPrimePower(mid);
                lo = mid + 1;
                continue;
            }
            hi = mid - 1;
        }
    }
    return false;
}

/// Tests whether n is prime and reads the same backwards in decimal.
pub fn isPalindromePrime(value: anytype) bool {
    const n: u128 = @as(Input(@TypeOf(value)), value);
    var left = n;
    var right: u256 = 0;
    while (left != 0) : (left /= 10) right = right * 10 + left % 10;
    return right == n and isPrime(n);
}

/// Sums primes in the inclusive range, returning zero for reversed bounds.
pub fn sumPrimes(start: anytype, end: anytype) u256 {
    var it = primeIterator(start, end);
    var sum: u256 = 0;
    while (it.next()) |p| sum += p;
    return sum;
}

/// Tests primality with random Miller-Rabin bases.
/// A fixed composite passes with probability at most `4^(-rounds)` given
/// independent uniform bases. A prime always passes.
/// Zero rounds and compile-time calls use `isPrime` instead.
pub fn isProbPrime(value: anytype, rounds: usize) bool {
    const n: Input(@TypeOf(value)) = value;
    if (@inComptime() or rounds == 0) return isPrime(n);
    if (trialDivision(n)) |result| return result;

    if (@import("builtin").os.tag == .freestanding and @import("builtin").cpu.arch == .wasm32) {
        const Host = struct {
            extern "env" fn random_bytes(ptr: [*]u8, len: usize) void;
            fn fill(_: *@This(), bytes: []u8) void {
                random_bytes(bytes.ptr, bytes.len);
            }
        };
        var host: Host = .{};
        return probableRounds(n, rounds, std.Random.init(&host, Host.fill));
    }
    var threaded: std.Io.Threaded = .init_single_threaded;
    const source: std.Random.IoSource = .{ .io = threaded.io() };
    return probableRounds(n, rounds, source.interface());
}

fn probableRounds(n: u128, rounds: usize, random: std.Random) bool {
    if (n <= std.math.maxInt(u32)) return randomRounds(Montgomery(u32).init(@intCast(n)), rounds, random);
    if (n <= std.math.maxInt(u64)) return randomRounds(Montgomery(u64).init(@intCast(n)), rounds, random);
    return randomRounds(Montgomery(u128).init(n), rounds, random);
}

fn trialDivision(n: u128) ?bool {
    if (n < 2) return false;
    for (bases) |p| {
        if (n % p == 0) return n == p;
        if (n < p * p) return true;
    }

    return null;
}

/// Returns the least prime strictly greater than `n`, or `null` if none fits.
/// For example, `nextPrime(@as(u8, 251))` returns `null` and `nextPrime(251)` returns 257.
pub fn nextPrime(n: anytype) ?Input(@TypeOf(n)) {
    const T = Input(@TypeOf(n));
    if (@bitSizeOf(T) < 2) return null;
    var candidate: T = n;
    if (candidate < 2) return 2;
    while (candidate < std.math.maxInt(T)) {
        candidate = (candidate + 1) | 1;
        if (isPrime(candidate)) return candidate;
    }
    return null;
}

/// Returns the greatest prime strictly less than `n`, or `null` when `n <= 2`.
pub fn prevPrime(n: anytype) ?Input(@TypeOf(n)) {
    const T = Input(@TypeOf(n));
    if (@bitSizeOf(T) < 2) return null;
    var candidate: T = n;
    if (candidate <= 2) return null;
    if (candidate == 3) return 2;
    candidate = (candidate - 2) | 1;
    while (!isPrime(candidate)) candidate -= 2;
    return candidate;
}

/// Iterates over primes in `[start, end]` in ascending order. Reversed
/// ranges are empty. The iterator owns its buffer and needs no deinit.
pub fn primeIterator(start: anytype, end: anytype) PrimeIterator(Input(@TypeOf(start, end))) {
    if (@inComptime()) @setEvalBranchQuota(comptime_quota);
    const T = Input(@TypeOf(start, end));
    return .{ .sieve = .init(@as(T, start), @as(T, end)) };
}

/// Walks [start, end] from the greatest prime down to the least.
pub fn reversePrimeIterator(start: anytype, end: anytype) PrimeIterator(Input(@TypeOf(start, end))) {
    var it = primeIterator(start, end);
    it.sieve.reverse = true;
    it.reset(start, end);
    return it;
}

/// Checks a slice or pointer to an array of unsigned integers in input order.
/// Dense runs share the segmented sieve. Mismatched lengths leave results intact.
pub fn isPrimeBatch(values: anytype, results: []bool) error{LengthMismatch}!void {
    if (values.len != results.len) return error.LengthMismatch;
    const T = Input(std.meta.Elem(@TypeOf(values)));
    var i: usize = 0;
    while (i < values.len) {
        var end = i + 1;
        while (end < values.len and values[end - 1] != std.math.maxInt(T) and
            values[end] == values[end - 1] +| 1) end += 1;
        if (end - i >= 64) {
            @memset(results[i..end], false);
            var it = primeIterator(values[i], values[end - 1]);
            while (it.next()) |p| results[i + @as(usize, @intCast(p - values[i]))] = true;
        } else {
            for (values[i..end], results[i..end]) |n, *result| result.* = isPrime(n);
        }
        i = end;
    }
}

/// Iterator type returned by `primeIterator`. The two bounds determine
/// the common unsigned type `T`. Each iterator owns about 6 KiB of buffers.
pub fn PrimeIterator(comptime T: type) type {
    return struct {
        sieve: Sieve,

        /// Reuses the buffers and traversal direction for a new inclusive range.
        pub fn reset(self: *@This(), start: T, end: T) void {
            self.sieve.reset(start, end);
        }

        /// Returns the next prime, or `null` once the range is exhausted.
        pub inline fn next(self: *@This()) ?T {
            return @intCast(self.sieve.next() orelse return null);
        }
    };
}

/// Counts the primes in `[start, end]`. Reversed ranges contain zero primes.
/// Above the `u32` range the sieve verifies survivors individually.
pub fn primeCount(start: anytype, end: anytype) Input(@TypeOf(start, end)) {
    if (@inComptime()) @setEvalBranchQuota(comptime_quota);
    const T = Input(@TypeOf(start, end));
    return @intCast(Sieve.count(@as(T, start), @as(T, end)));
}

/// Returns the prime at a one-based position, starting with 2. Returns
/// `null` for index zero or when the prime exceeds the input type's range.
/// Each call scans from the beginning. Prefer `primeIterator` for a sequence.
pub fn nthPrime(index: anytype) ?Input(@TypeOf(index)) {
    const T = Input(@TypeOf(index));
    if (@bitSizeOf(T) < 2) return null;
    var left: T = index;
    const max = std.math.maxInt(T);
    // At most 2 and the odd numbers from 3 through max can be prime.
    if (left == 0 or left > max / 2 + 1) return null;
    if (left == 1) return 2;

    // At comptime avoid building a base sieve sized for the entire type.
    if (@inComptime()) {
        var p: T = 2;
        while (left > 1) : (left -= 1) p = nextPrime(p) orelse return null;
        return p;
    }

    var it = primeIterator(@as(T, 2), @as(T, max));
    while (it.next()) |p| {
        left -= 1;
        if (left == 0) return p;
    }
    return null;
}

fn passesBases(mod: anytype, witnesses: []const u32) bool {
    for (witnesses) |base| {
        if (!millerRabin(mod, base)) return false;
    }
    return true;
}

fn randomRounds(mod: anytype, rounds: usize, random: std.Random) bool {
    for (0..rounds) |_| {
        const base = random.intRangeAtMost(@TypeOf(mod.n), 2, mod.n - 2);
        if (!millerRabin(mod, base)) return false;
    }
    return true;
}

fn millerRabin(mod: anytype, base: @TypeOf(mod.n)) bool {
    // n - 1 = d * 2^s with d odd.
    const s: std.math.Log2Int(@TypeOf(mod.n)) = @intCast(@ctz(mod.n - 1));
    const d = (mod.n - 1) >> s;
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
fn pocklington(mod: Montgomery(u128)) bool {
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
    const mod = Montgomery(u128).init(n);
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
    var sieve: [10_000]bool = @splat(true);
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

test "typed searches preserve the input type and stop at its maximum" {
    inline for (.{ u8, u16, u32, u64, u128 }, .{ 251, 65_521, (1 << 32) - 5, (1 << 64) - 59, (1 << 128) - 159 }) |T, largest| {
        const max: T = std.math.maxInt(T);
        const p: T = largest;
        try std.testing.expect(@TypeOf(nextPrime(p)) == ?T);
        try std.testing.expect(@TypeOf(prevPrime(p)) == ?T);
        try std.testing.expect(isPrime(p));
        try std.testing.expect(!isPrime(max));
        try std.testing.expectEqual(p, prevPrime(max).?);
        try std.testing.expectEqual(p, nextPrime(p - 1).?);
        try std.testing.expect(nextPrime(p) == null);
        try std.testing.expect(nextPrime(max) == null);
    }
    try std.testing.expect(@TypeOf(nextPrime(251)) == ?u128);
    try std.testing.expectEqual(257, nextPrime(251).?);
}

test "nonstandard unsigned integer widths" {
    try std.testing.expect(!isPrime(@as(u1, 1)));
    try std.testing.expect(nextPrime(@as(u1, 0)) == null);
    try std.testing.expect(prevPrime(@as(u1, 1)) == null);
    try std.testing.expectEqual(@as(?u2, 3), nextPrime(@as(u2, 2)));
    try std.testing.expectEqual(@as(?u2, 2), prevPrime(@as(u2, 3)));
    try std.testing.expectEqual(@as(?u7, 127), nextPrime(@as(u7, 120)));
    try std.testing.expect(isPrime(@as(u65, (1 << 64) + 13)));
}

test "probable prime checks handle small inputs and never reject primes" {
    for (0..256) |i| {
        const n: u8 = @intCast(i);
        try std.testing.expectEqual(isPrime(n), isProbPrime(n, 1));
    }
    try std.testing.expect(isProbPrime(@as(u16, 65_521), 1));
    try std.testing.expect(isProbPrime(@as(u32, (1 << 32) - 5), 4));
    try std.testing.expect(isProbPrime(@as(u64, (1 << 64) - 59), 8));
    try std.testing.expect(isProbPrime((1 << 128) - 159, 16));
    try std.testing.expect(!isProbPrime(std.math.maxInt(u128), 8));
}

test "zero rounds requests exact primality" {
    try std.testing.expect(!isProbPrime(first_pseudoprime, 0));
    try std.testing.expect(isProbPrime((1 << 89) - 1, 0));
}

test "seeded random rounds reject strong pseudoprimes" {
    var prng = std.Random.DefaultPrng.init(42);
    const random = prng.random();
    try std.testing.expect(!randomRounds(Montgomery(u32).init(3_215_031_751), 16, random));
    try std.testing.expect(!randomRounds(Montgomery(u64).init(3_825_123_056_546_413_051), 16, random));
    try std.testing.expect(!randomRounds(Montgomery(u128).init(first_pseudoprime), 16, random));
}

test "inclusive prime ranges, empty ranges and repeated exhaustion" {
    var it = primeIterator(@as(u8, 2), 13);
    try std.testing.expect(@TypeOf(it.next()) == ?u8);
    for ([_]u8{ 2, 3, 5, 7, 11, 13 }) |p| try std.testing.expectEqual(p, it.next().?);
    try std.testing.expect(it.next() == null);
    try std.testing.expect(it.next() == null);
    var reversed = primeIterator(13, 2);
    try std.testing.expect(reversed.next() == null);
    var one = primeIterator(97, 97);
    try std.testing.expectEqual(97, one.next().?);
    try std.testing.expect(one.next() == null);
    var tiny = primeIterator(@as(u1, 0), @as(u1, 1));
    try std.testing.expect(tiny.next() == null);
}

test "iterator agrees with exact checks across segment boundaries" {
    var it = primeIterator(98, 70_000);
    for (98..70_001) |n| {
        if (isPrime(n)) try std.testing.expectEqual(n, it.next().?);
    }
    try std.testing.expect(it.next() == null);
}

test "large ranges reject unsieved composites and stop at maxInt" {
    const square = 65_537 * 65_537;
    var composite = primeIterator(square, square);
    try std.testing.expect(composite.next() == null);
    const largest = (1 << 128) - 159;
    var top = primeIterator(largest, std.math.maxInt(u128));
    try std.testing.expectEqual(largest, top.next().?);
    try std.testing.expect(top.next() == null);
}

test "counts include both endpoints and span multiple segments" {
    try std.testing.expectEqual(0, primeCount(2, 1));
    try std.testing.expectEqual(0, primeCount(0, 1));
    try std.testing.expectEqual(1, primeCount(2, 2));
    try std.testing.expectEqual(1, primeCount(97, 97));
    try std.testing.expectEqual(4, primeCount(11, 19));
    try std.testing.expectEqual(@as(u8, 54), primeCount(@as(u8, 0), 255));
    try std.testing.expectEqual(78_498, primeCount(0, 1_000_000));
    try std.testing.expectEqual(1, primeCount((1 << 128) - 159, std.math.maxInt(u128)));
}

test "counts agree with exact checks across the u32 limit" {
    const start = (1 << 32) - 200;
    var expected: u64 = 0;
    for (0..400) |i| expected += @intFromBool(isPrime(@as(u64, start) + i));
    try std.testing.expectEqual(expected, primeCount(start, start + 399));
}

test "one-based prime indices respect the result width" {
    try std.testing.expect(nthPrime(0) == null);
    try std.testing.expectEqual(2, nthPrime(1).?);
    try std.testing.expectEqual(3, nthPrime(2).?);
    try std.testing.expectEqual(541, nthPrime(100).?);
    try std.testing.expectEqual(104_729, nthPrime(10_000).?);
    try std.testing.expectEqual(@as(?u8, 251), nthPrime(@as(u8, 54)));
    try std.testing.expect(nthPrime(@as(u8, 55)) == null);
    try std.testing.expect(nthPrime(@as(u1, 1)) == null);
    try std.testing.expect(nthPrime(std.math.maxInt(u128)) == null);
}

test "twin primes include either member and exclude composite inputs" {
    for ([_]u128{ 3, 5, 7, 11, 13, 17, 19, 101, 103 }) |n| {
        try std.testing.expect(isTwinPrime(n));
    }
    for ([_]u128{ 0, 1, 2, 9, 15, 23, 37, std.math.maxInt(u128) }) |n| {
        try std.testing.expect(!isTwinPrime(n));
    }
    // The partner 5 lies outside u2, but 3 is still a twin prime.
    try std.testing.expect(isTwinPrime(@as(u2, 3)));
}

test "constant expressions use the public API without a caller quota" {
    const largest_u64 = comptime isPrime((1 << 64) - 59);
    const wide = comptime isPrime((7 << 120) + 1);
    const twin = comptime isTwinPrime(101);
    const capacity = comptime nextPrime(@as(u16, 4096)).?;
    const below = comptime prevPrime(capacity).?;
    const hundredth = comptime nthPrime(100).?;
    const count = comptime primeCount(2, 541);
    const probable = comptime isProbPrime(65_521, 16);
    const first = comptime blk: {
        var it = primeIterator(100, 120);
        break :blk it.next().?;
    };
    try std.testing.expect(largest_u64 and wide and twin and probable);
    try std.testing.expectEqual(4099, capacity);
    try std.testing.expectEqual(4093, below);
    try std.testing.expectEqual(541, hundredth);
    try std.testing.expectEqual(100, count);
    try std.testing.expectEqual(101, first);
}

test {
    _ = @import("fuzz.zig");
}

test "gaps, related primes and fixed-width limits" {
    const expect = std.testing.expect;
    try expect(primeGap(1) == null and primeGap(2) == 1);
    try expect(primeGap(7) == 4 and primeGap(9) == 4);
    try expect(primeGap(@as(u8, 251)) == null);
    try expect(isSafePrime(23) and !isSafePrime(13));
    try expect(isSophieGermainPrime(11).? and !isSophieGermainPrime(7).?);
    try expect(isSophieGermainPrime(@as(u8, 131)) == null);
    try expect(isSophieGermainPrime(std.math.maxInt(u128)) == null);
    try expect(isMersennePrime(127) and !isMersennePrime(2047));
    try expect(!isMersennePrime(std.math.maxInt(u128)));
    try expect(isPalindromePrime(131) and !isPalindromePrime(121));
    try expect(!isPalindromePrime(std.math.maxInt(u128)));
}

test "prime powers and exact wide sums" {
    const p = (1 << 64) - 59;
    for ([_]u128{ 2, 27, 81, 729, 1 << 127, p * p, 97 }) |n| try std.testing.expect(isPrimePower(n));
    for ([_]u128{ 0, 1, 6, 36, 45, p * p - 1, std.math.maxInt(u128) }) |n| try std.testing.expect(!isPrimePower(n));
    try std.testing.expectEqual(17, sumPrimes(1, 10));
    try std.testing.expectEqual(0, sumPrimes(11, 10));
    const last = (1 << 128) - 159;
    const before = prevPrime(last).?;
    try std.testing.expectEqual(@as(u256, last) + before, sumPrimes(before, last));
}

test "reverse segments, partial reset, smaller and larger bounds" {
    var it = reversePrimeIterator(1, 100);
    try std.testing.expectEqual(97, it.next().?);
    it.reset(2, 70_000);
    var n: u32 = 70_000;
    while (n >= 2) : (n -= 1) {
        if (isPrime(n)) try std.testing.expectEqual(n, it.next().?);
    }
    try std.testing.expect(it.next() == null and it.next() == null);
    it.reset(3, 2);
    try std.testing.expect(it.next() == null);
    it.reset(2, 2);
    try std.testing.expectEqual(2, it.next().?);
    it.reset((1 << 128) - 159, std.math.maxInt(u128));
    try std.testing.expectEqual((1 << 128) - 159, it.next().?);
    try std.testing.expect(it.next() == null);
    var asc = primeIterator(2, 100_000);
    _ = asc.next();
    asc.reset(7, 10);
    try std.testing.expectEqual(7, asc.next().?);
    try std.testing.expect(asc.next() == null);
}

test "batch preserves order, duplicates and the output on error" {
    var values: [260]u8 = undefined;
    for (0..256) |i| values[i] = @intCast(i);
    values[256..].* = .{ 0, 7, 7, 4 };
    var results: [values.len]bool = @splat(false);
    try std.testing.expectError(error.LengthMismatch, isPrimeBatch(&values, results[0..1]));
    try isPrimeBatch(values[0..0], results[0..0]);
    try isPrimeBatch(&values, &results);
    for (values, results) |n, result| try std.testing.expectEqual(isPrime(n), result);
}

/// Returns an inclusive, bit-packed lookup table for 0..limit. Out-of-range
/// queries return false. Use primeIterator for bounds above 4096.
pub fn primeTable(comptime limit: usize) Table(limit) {
    return comptime blk: {
        @setEvalBranchQuota(100_000);
        var table: Table(limit) = .{};
        var p: usize = 2;
        while (p <= limit) : (p += 1) {
            if (table.composite[p / 8] & (@as(u8, 1) << @intCast(p % 8)) != 0) continue;
            var multiple = p * p;
            while (multiple <= limit) : (multiple += p) {
                table.composite[multiple / 8] |= @as(u8, 1) << @intCast(multiple % 8);
            }
        }
        break :blk table;
    };
}

fn Table(comptime limit: usize) type {
    if (limit > 4096) @compileError("primeTable limit exceeds 4096, use primeIterator at runtime");
    return struct {
        composite: [limit / 8 + 1]u8 = @splat(0),

        /// Returns false outside [2, limit].
        pub fn isPrime(self: *const @This(), value: anytype) bool {
            const n: u128 = @as(Input(@TypeOf(value)), value);
            if (n < 2 or n > limit) return false;
            const i: usize = @intCast(n);
            return self.composite[i / 8] & (@as(u8, 1) << @intCast(i % 8)) == 0;
        }
    };
}

test "bounded tables include the upper endpoint" {
    const table = primeTable(4096);
    try std.testing.expectEqual(513, @sizeOf(@TypeOf(table)));
    for (0..4097) |n| try std.testing.expectEqual(isPrime(n), table.isPrime(n));
    try std.testing.expect(!table.isPrime(4099));
    try std.testing.expect(!primeTable(0).isPrime(0));
    try std.testing.expect(comptime primeTable(7).isPrime(7));
}

const CountJob = struct {
    low: u128,
    high: u128,
    result: u128 = 0,

    fn run(self: *CountJob) void {
        self.result = Sieve.count(self.low, self.high);
    }
};

/// Counts an inclusive range with 1..32 workers, including the calling thread.
/// Uses the sequential sieve below two full segments. All started threads
/// are joined even when the OS refuses another worker.
pub fn primeCountParallel(start: anytype, end: anytype, workers: usize) !Input(@TypeOf(start, end)) {
    const T = Input(@TypeOf(start, end));
    const first: u128 = @as(T, start);
    const last: u128 = @as(T, end);
    if (workers == 0 or workers > 32) return error.InvalidWorkerCount;
    const n: usize = @intCast(@min(workers, ((last -| first) +| 1) / 32768));
    if (n < 2 or @import("builtin").single_threaded) return primeCount(start, end);

    var jobs: [32]CountJob = undefined;
    var threads: [31]std.Thread = undefined;
    var started: usize = 0;
    var total: u128 = 0;
    {
        defer for (threads[0..started]) |thread| thread.join();
        // Divide the distance, avoiding last + 1 at the u128 boundary.
        const width = (last - first) / n;
        var low = first;
        for (jobs[0..n], 0..) |*job, i| {
            job.* = .{ .low = low, .high = if (i + 1 == n) last else low + width - 1 };
            if (i + 1 == n) {
                job.run();
            } else {
                threads[i] = try std.Thread.spawn(.{}, CountJob.run, .{job});
                started += 1;
                low += width;
            }
        }
    }
    for (jobs[0..n]) |job| total += job.result;
    return @intCast(total);
}

test "parallel counting partitions endpoints exactly once" {
    for ([_]usize{ 1, 2, 3, 5, 32 }) |workers| {
        try std.testing.expectEqual(78_498, try primeCountParallel(0, 1_000_000, workers));
        try std.testing.expectEqual(primeCount(17, 100_037), try primeCountParallel(17, 100_037, workers));
        try std.testing.expectEqual(0, try primeCountParallel(10, 1, workers));
        try std.testing.expectEqual(4, try primeCountParallel(@as(u8, 1), 10, workers));
    }
    try std.testing.expectError(error.InvalidWorkerCount, primeCountParallel(1, 2, 0));
    try std.testing.expectError(error.InvalidWorkerCount, primeCountParallel(1, 2, 33));
}
