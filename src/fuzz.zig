const std = @import("std");
const prime = @import("root.zig");
const expect = std.testing.expect;
const expectEqual = std.testing.expectEqual;

// Keep the oracle independent of both Miller-Rabin and the segmented sieve.
fn trialPrime(n: u32) bool {
    if (n < 2) return false;
    var d: u32 = 2;
    while (d * d <= n) : (d += 1) {
        if (n % d == 0) return false;
    }
    return true;
}

test "fuzz prime ranges and full-width composites" {
    try std.testing.fuzz({}, checkQueries, .{ .corpus = &.{
        "\x00\x00\x1f",                                                                 "\xff\x7f\x10", "\xfb\xff\x1f", "\xff\xff\x00",
        "\x00\x00\x00\xc5\xff\xff\xff\xff\xff\xff\xff\xad\xff\xff\xff\xff\xff\xff\xff",
    } });
}

fn checkQueries(_: void, smith: *std.testing.Smith) !void {
    const start = smith.value(u16);
    const end = start +| smith.value(u5);
    var it = prime.primeIterator(start, end);
    var reverse = prime.reversePrimeIterator(start, end);
    var expected_sum: u256 = 0;
    var batch: [2]bool = undefined;
    try prime.isPrimeBatch(&[_]u16{ start, end }, &batch);
    try expectEqual(trialPrime(start), batch[0]);
    try expectEqual(trialPrime(end), batch[1]);
    var count: u16 = 0;
    for (start..@as(u32, end) + 1) |i| {
        const n: u16 = @intCast(i);
        const expected = trialPrime(n);
        try expectEqual(expected, prime.isPrime(n));
        if (expected) {
            try expectEqual(@as(?u16, n), it.next());
            count += 1;
            expected_sum += n;
        }
    }
    var high: u32 = @as(u32, end) + 1;
    while (high > start) {
        high -= 1;
        if (trialPrime(high)) try expectEqual(high, reverse.next().?);
    }
    try expect(reverse.next() == null);
    try expectEqual(expected_sum, prime.sumPrimes(start, end));
    try expect(it.next() == null);
    it.reset(start, start);
    try expectEqual(trialPrime(start), it.next() != null);
    try expectEqual(count, prime.primeCount(start, end));
    try expectEqual(trialPrime(start) and
        (trialPrime(start -| 2) or trialPrime(@as(u32, start) + 2)), prime.isTwinPrime(start));

    const small: u8 = @truncate(start);
    const n: u32 = small;
    var factors: usize = 0;
    var remaining = n;
    var d: u32 = 2;
    while (d <= remaining) : (d += 1) {
        if (remaining % d != 0) continue;
        factors += 1;
        while (remaining % d == 0) remaining /= d;
    }
    try expectEqual(factors == 1, prime.isPrimePower(small));
    try expectEqual(trialPrime(n) and trialPrime((n -| 1) / 2), prime.isSafePrime(small));
    try expectEqual(trialPrime(n) and trialPrime(n * 2 + 1), prime.isSophieGermainPrime(n).?);
    try expectEqual(trialPrime(n) and @popCount(n + 1) == 1, prime.isMersennePrime(small));
    const pal = n < 10 or (if (n < 100) n / 10 == n % 10 else n / 100 == n % 10);
    try expectEqual(trialPrime(n) and pal, prime.isPalindromePrime(small));
    var below = n;
    while (below > 1 and !trialPrime(below)) below -= 1;
    var above = n + 1;
    while (above < 256 and !trialPrime(above)) above += 1;
    const gap: ?u8 = if (below < 2 or above > 255) null else @intCast(above - below);
    try expectEqual(gap, prime.primeGap(small));

    // Multiplying two nontrivial odd factors gives a known composite
    // without depending on another implementation of wide primality.
    const a = @max(3, smith.value(u64) | 1);
    const b = @max(3, smith.value(u64) | 1);
    try expect(!prime.isPrime(@as(u128, a) * b));
}
