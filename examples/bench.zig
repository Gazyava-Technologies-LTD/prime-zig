//! Run with zig build bench. Each row measures one complete API call
//! or one complete iteration over the specified range.
const std = @import("std");
const prime = @import("prime");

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
};

pub fn main(init: std.process.Init) !void {
    var buf: [2048]u8 = undefined;
    var stdout = std.Io.File.stdout().writerStreaming(init.io, &buf);
    const out = &stdout.interface;
    try out.writeAll("Operation                         Runs     Mean ns/op\n");
    for (workloads) |item| {
        // Check the result and warm up outside the timed interval.
        if (item.case.run(item.input) != item.expected) return error.WrongResult;
        const input: *const volatile u128 = &item.input;
        const start = std.Io.Timestamp.now(init.io, .awake);
        for (0..item.repeats) |_| {
            std.mem.doNotOptimizeAway(item.case.run(input.*));
        }
        const elapsed = start.durationTo(std.Io.Timestamp.now(init.io, .awake));
        const mean = @as(u96, @intCast(elapsed.toNanoseconds())) / item.repeats;
        try out.print("{s:<30} {d:>7} {d:>14}\n", .{ item.label, item.repeats, mean });
    }
    try out.flush();
}
