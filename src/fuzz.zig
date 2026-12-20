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

    // Multiplying two nontrivial odd factors gives a known composite
    // without depending on another implementation of wide primality.
    const a = @max(3, smith.value(u64) | 1);
    const b = @max(3, smith.value(u64) | 1);
    try expect(!prime.isPrime(@as(u128, a) * b));
}
