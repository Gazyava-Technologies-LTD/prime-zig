//! Each bit represents an odd number. A full segment covers 32,768 integers.
const pop = @import("popcount.zig");
const std = @import("std");
const isPrime = @import("root.zig").isPrime;
const Sieve = @This();
const word_count = 256;
const capacity = word_count * 64;

// Bit i represents 2*i + 1. Every composite u32 has a factor fitting
// in u16, so the base sieve never needs more than 4 KiB.
const Bases = std.StaticBitSet(1 << 15);

fn basePrimes(end: u128) Bases {
    const limit: usize = std.math.sqrt(@as(u32, @intCast(@min(end, std.math.maxInt(u32)))));
    var primes: Bases = .full;
    primes.unset(0);
    var p: usize = 3;
    while (p * p <= limit) : (p += 2) {
        if (!primes.isSet(p / 2)) continue;
        var multiple = p * p;
        while (multiple <= limit) : (multiple += 2 * p) primes.unset(multiple / 2);
    }
    return primes;
}

bases: Bases,
base_end: u128,
reverse: bool = false,
first: u128 = undefined,
two: bool,
end: u128,
pending: ?u128,
low: u128 = undefined,
words: [word_count]u64 = undefined,
used: usize = 0,
index: usize = 0,

pub fn init(start: u128, end: u128) Sieve {
    var self: Sieve = .{
        .bases = basePrimes(end),
        .base_end = end,
        .two = false,
        .end = undefined,
        .pending = null,
    };
    self.reset(start, end);
    return self;
}

pub fn reset(self: *Sieve, start: u128, end: u128) void {
    if (end > self.base_end and self.base_end < std.math.maxInt(u32)) {
        self.bases = basePrimes(end);
        self.base_end = end;
    }
    self.two = start <= 2 and end >= 2;
    self.first = @max(start, 3) | 1;
    self.end = end;
    self.pending = if (self.first > end) null else if (self.reverse) (end - 1) | 1 else self.first;
    self.index = 0;
    self.used = 0;
}

pub fn count(start: u128, end: u128) u128 {
    var sieve = init(start, end);
    var total: u128 = @intFromBool(sieve.two);
    sieve.two = false;
    // A fully sieved window can be counted a word at a time. Leave the
    // first window crossing the u32 bound to next() for exact checks.
    while (sieve.pending) |low| {
        if (@min(end, low +| (2 * capacity - 2)) > std.math.maxInt(u32)) break;
        sieve.refill(low);
        total += pop.count(sieve.words[0..sieve.used], pop.supported);
        sieve.index = sieve.used;
    }
    while (sieve.next() != null) total += 1;
    return total;
}

pub inline fn next(self: *Sieve) ?u128 {
    return if (self.reverse) self.take(true) else self.take(false);
}

inline fn take(self: *Sieve, comptime descending: bool) ?u128 {
    if (self.two and !descending) {
        self.two = false;
        return 2;
    }
    while (true) {
        if (self.index == self.used) {
            if (self.pending) |edge| {
                self.refill(edge);
            } else if (self.two) {
                self.two = false;
                return 2;
            } else return null;
        }
        const index = if (descending) self.used - 1 - self.index else self.index;
        const word = &self.words[index];
        if (word.* == 0) {
            self.index += 1;
            continue;
        }
        const bit: u6 = @intCast(if (descending) 63 - @clz(word.*) else @ctz(word.*));
        const offset = index * 64 + bit;
        if (descending) {
            word.* &= ~(@as(u64, 1) << bit);
        } else {
            word.* &= word.* - 1;
        }
        const n = self.low + 2 * offset;
        if (n <= std.math.maxInt(u32) or isPrime(n)) return n;
    }
}

fn refill(self: *Sieve, edge: u128) void {
    const low = if (self.reverse) @max(self.first, edge -| (2 * capacity - 2)) else edge;
    const end = if (self.reverse) edge else self.end;
    // Limit the distance before adding it, even when end is maxInt(u128).
    const len: usize = @intCast(@min(capacity, (end - low) / 2 + 1));
    const high = low + 2 * (len - 1);
    self.low = low;
    self.pending = if (self.reverse)
        (if (low > self.first) low - 2 else null)
    else if (end - high >= 2) high + 2 else null;
    self.index = 0;
    self.used = (len + 63) / 64;
    @memset(self.words[0..self.used], std.math.maxInt(u64));
    self.words[self.used - 1] >>= @intCast(self.used * 64 - len);

    var bases = self.bases.iterator(.{});
    while (bases.next()) |bit| {
        const p: u32 = @intCast(2 * bit + 1);
        const square = p * p;
        if (square > high) break;

        // Start at p² or the first odd multiple in this segment. Work in
        // offsets so the next multiple can lie beyond maxInt(u128).
        var delta = if (square >= low) square - low else (p - low % p) % p;
        if (delta & 1 != 0) delta += p;
        var i: usize = @intCast(delta / 2);
        while (i < len) : (i += p) {
            self.words[i / 64] &= ~(@as(u64, 1) << @intCast(i % 64));
        }
    }
}
