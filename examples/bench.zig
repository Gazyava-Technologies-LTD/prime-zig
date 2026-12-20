//! Run with zig build bench. Each row measures one complete API call
//! or one complete iteration over the specified range.
const std = @import("std");
const prime = @import("support").prime;
const pop = @import("support").pop;
const gmp = @import("config").gmp;
extern fn gmp_query(lo: u64, hi: u64, next: c_int) u64;

var words: [256]u64 = @splat(0xffff);
var reusable: prime.PrimeIterator(u128) = undefined;
var values: [256]u128 = undefined;
var flags: [256]bool = undefined;

const Case = enum {
    exact64,
    exact128,
    probable128,
    next,
    previous,
    twin,
    nth,
    iterate,
    count,
    gap,
    safe,
    sophie,
    mersenne,
    power,
    palindrome,
    sum,
    parallel,
    reverse,
    fresh,
    reset,
    batch,
    table,
    scalar,
    vector,
    gmp64,
    gmp128,
    gmp_next,

    fn run(case: Case, n: u128) u128 {
        return switch (case) {
            .exact64 => @intFromBool(prime.isPrime(@as(u64, @intCast(n)))),
            .exact128 => @intFromBool(prime.isPrime(n)),
            .probable128 => @intFromBool(prime.isProbPrime(n, 16)),
            .next => prime.nextPrime(n).?,
            .previous => prime.prevPrime(n).?,
            .twin => @intFromBool(prime.isTwinPrime(n)),
            .nth => prime.nthPrime(n).?,
            .iterate => blk: {
                var primes = prime.primeIterator(2, n);
                var count: u128 = 0;
                while (primes.next() != null) count += 1;
                break :blk count;
            },
            .gap => prime.primeGap(n).?,
            .safe => @intFromBool(prime.isSafePrime(n)),
            .sophie => @intFromBool(prime.isSophieGermainPrime(n).?),
            .mersenne => @intFromBool(prime.isMersennePrime(n)),
            .power => @intFromBool(prime.isPrimePower(n)),
            .palindrome => @intFromBool(prime.isPalindromePrime(n)),
            .sum => @intCast(prime.sumPrimes(2, n)),
            .parallel => prime.primeCountParallel(2, n, 4) catch @panic("thread failure"),
            .reverse => blk: {
                var it = prime.reversePrimeIterator(2, n);
                var count: u128 = 0;
                while (it.next() != null) count += 1;
                break :blk count;
            },
            .fresh => blk: {
                var it = prime.primeIterator(n - 999, n);
                break :blk drain(&it);
            },
            .reset => blk: {
                reusable.reset(n - 999, n);
                break :blk drain(&reusable);
            },
            .batch => blk: {
                prime.isPrimeBatch(values[0..@intCast(n)], &flags) catch unreachable;
                var total: u128 = 0;
                for (flags) |flag| total += @intFromBool(flag);
                break :blk total;
            },
            .table => @intFromBool(prime.primeTable(4096).isPrime(n)),
            .scalar => pop.count(words[0..@intCast(n)], false),
            .vector => pop.count(words[0..@intCast(n)], true),
            .gmp64 => if (gmp) gmp_query(@truncate(n), 0, 0) else unreachable,
            .gmp128 => if (gmp) gmp_query(@truncate(n), @truncate(n >> 64), 0) else unreachable,
            .gmp_next => if (gmp) gmp_query(@truncate(n), 0, 1) else unreachable,
            .count => prime.primeCount(2, n),
        };
    }
};

const Workload = struct {
    case: Case,
    label: []const u8,
    input: u128,
    expected: u128,
    repeats: usize,
};

const workloads = [_]Workload{
    .{ .case = .exact64, .label = "isPrime / u64", .input = (1 << 64) - 59, .expected = 1, .repeats = 2000 },
    .{ .case = .exact128, .label = "isPrime / u128", .input = (1 << 128) - 159, .expected = 1, .repeats = 25 },
    .{ .case = .probable128, .label = "isProbPrime / 16 rounds", .input = (1 << 128) - 159, .expected = 1, .repeats = 100 },
    .{ .case = .next, .label = "nextPrime / 1,000,000", .input = 1_000_000, .expected = 1_000_003, .repeats = 5000 },
    .{ .case = .previous, .label = "prevPrime / 1,000,000", .input = 1_000_000, .expected = 999_983, .repeats = 5000 },
    .{ .case = .twin, .label = "isTwinPrime / 10,007", .input = 10_007, .expected = 1, .repeats = 5000 },
    .{ .case = .nth, .label = "nthPrime / 10,000", .input = 10_000, .expected = 104_729, .repeats = 25 },
    .{ .case = .iterate, .label = "primeIterator / 2..1,000,000", .input = 1_000_000, .expected = 78_498, .repeats = 10 },
    .{ .case = .count, .label = "primeCount / 2..1,000,000", .input = 1_000_000, .expected = 78_498, .repeats = 10 },
    .{ .case = .gap, .label = "primeGap / 7", .input = 7, .expected = 4, .repeats = 50000 },
    .{ .case = .safe, .label = "isSafePrime / 23", .input = 23, .expected = 1, .repeats = 50000 },
    .{ .case = .sophie, .label = "isSophieGermainPrime / 11", .input = 11, .expected = 1, .repeats = 50000 },
    .{ .case = .mersenne, .label = "isMersennePrime / 127", .input = 127, .expected = 1, .repeats = 50000 },
    .{ .case = .power, .label = "isPrimePower / 729", .input = 729, .expected = 1, .repeats = 20000 },
    .{ .case = .palindrome, .label = "isPalindromePrime / 131", .input = 131, .expected = 1, .repeats = 50000 },
    .{ .case = .sum, .label = "sumPrimes / 2..1,000,000", .input = 1000000, .expected = 37550402023, .repeats = 10 },
    .{ .case = .parallel, .label = "primeCount / 4 workers", .input = 1000000, .expected = 78498, .repeats = 10 },
    .{ .case = .reverse, .label = "reversePrimeIterator / 1M", .input = 1000000, .expected = 78498, .repeats = 10 },
    .{ .case = .fresh, .label = "fresh iterator / 1K near 1M", .input = 1000000, .expected = 65, .repeats = 500 },
    .{ .case = .reset, .label = "reset iterator / 1K near 1M", .input = 1000000, .expected = 65, .repeats = 500 },
    .{ .case = .batch, .label = "isPrimeBatch / 256", .input = 256, .expected = 54, .repeats = 5000 },
    .{ .case = .table, .label = "primeTable / 4093", .input = 4093, .expected = 1, .repeats = 500000 },
    .{ .case = .scalar, .label = "scalar popcount / 256 words", .input = 256, .expected = 4096, .repeats = 100000 },
    .{ .case = .vector, .label = "SIMD popcount / 256 words", .input = 256, .expected = 4096, .repeats = 100000 },
    .{ .case = .gmp64, .label = "GMP probable / u64", .input = (1 << 64) - 59, .expected = 1, .repeats = 2000 },
    .{ .case = .gmp128, .label = "GMP probable / u128", .input = (1 << 128) - 159, .expected = 1, .repeats = 100 },
    .{ .case = .gmp_next, .label = "GMP next probable / 1,000,000", .input = 1000000, .expected = 1000003, .repeats = 5000 },
};

fn drain(it: *prime.PrimeIterator(u128)) u128 {
    var count: u128 = 0;
    while (it.next() != null) count += 1;
    return count;
}

pub fn main(init: std.process.Init) !void {
    var buf: [2048]u8 = undefined;
    var stdout = std.Io.File.stdout().writerStreaming(init.io, &buf);
    const out = &stdout.interface;
    const args = try init.minimal.args.toSlice(init.arena.allocator());
    const json = args.len == 2 and std.mem.eql(u8, args[1], "--json");
    if (args.len > 1 and !json) return error.UnknownOption;
    reusable = prime.primeIterator(2, 1_000_000);
    for (&values, 0..) |*v, i| v.* = i;
    try out.writeAll(if (json) "{\n" else "Operation                          Median ns/op\n");
    var first = true;
    for (workloads) |item| {
        if (!gmp and @backingInt(item.case) >= @backingInt(Case.gmp64)) continue;
        if (item.case == .vector and !pop.supported) continue;
        const input: *const volatile u128 = &item.input;
        for (0..2) |_| if (item.case.run(input.*) != item.expected) {
            std.debug.print("Incorrect result for {s}\n", .{item.label});
            return error.WrongResult;
        };
        var samples: [7]u64 = undefined;
        for (&samples) |*sample| {
            const start = std.Io.Timestamp.now(init.io, .awake);
            for (0..item.repeats) |_| std.mem.doNotOptimizeAway(item.case.run(input.*));
            const elapsed = start.durationTo(std.Io.Timestamp.now(init.io, .awake));
            sample.* = @intCast(@divTrunc(elapsed.toNanoseconds(), item.repeats));
        }
        if (json) {
            if (!first) try out.writeAll(",\n");
            first = false;
            try out.print("  \"{s}\": [", .{item.label});
            for (samples, 0..) |ns, i| try out.print("{s}{d}", .{ if (i == 0) "" else ",", ns });
            try out.writeByte(']');
        } else {
            std.mem.sort(u64, &samples, {}, std.sort.asc(u64));
            try out.print("{s:<32} {d:>14}\n", .{ item.label, samples[3] });
        }
    }
    if (json) try out.writeAll("\n}\n");
    try out.flush();
}
