const std = @import("std");
const prime = @import("prime");

pub fn main(init: std.process.Init) !void {
    var buffer: [1024]u8 = undefined;
    var stdout = std.Io.File.stdout().writerStreaming(init.io, &buffer);
    const out = &stdout.interface;

    try out.writeAll("Primes from 1 to 100     * twin prime\n\n");
    var it = prime.primeIterator(1, 100);
    var next = it.next();
    for (1..101) |n| {
        if (next != null and next.? == n) {
            try out.print("{d:>3}{s}", .{ n, if (prime.isTwinPrime(n)) "*" else " " });
            next = it.next();
        } else {
            try out.writeAll("  . ");
        }
        if (n % 10 == 0) try out.writeByte('\n');
    }

    try out.print("\nPrime count             {d}\n", .{prime.primeCount(1, 100)});
    try out.print("100th prime             {d}\n", .{prime.nthPrime(100).?});
    try out.print("Neighbors of 1000       {d} and {d}\n", .{ prime.prevPrime(1000).?, prime.nextPrime(1000).? });
    try out.print("2^127 - 1 is prime      {}\n", .{prime.isPrime((1 << 127) - 1)});
    try out.flush();
}
