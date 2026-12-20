const std = @import("std");
const prime = @import("prime");

pub fn main(init: std.process.Init) !void {
    var buffer: [1024]u8 = undefined;
    var stdout = std.Io.File.stdout().writerStreaming(init.io, &buffer);
    const out = &stdout.interface;
    const args = try init.minimal.args.toSlice(init.arena.allocator());
    if (args.len > 1) {
        var options: Options = .{};
        var ulam = false;
        for (args[1..]) |arg| {
            if (std.mem.eql(u8, arg, "--ulam")) {
                ulam = true;
            } else if (std.mem.eql(u8, arg, "--ascii")) {
                options.ascii = true;
            } else if (std.mem.eql(u8, arg, "--color")) {
                options.color = true;
            } else if (std.mem.eql(u8, arg, "--svg")) {
                options.svg = true;
            } else if (std.mem.startsWith(u8, arg, "--size=")) {
                options.size = try std.fmt.parseInt(usize, arg[7..], 10);
            } else if (std.mem.eql(u8, arg, "--help")) {
                try out.writeAll("prime-demo [--ulam [--size=ODD_3_TO_501] [--ascii] [--color] [--svg]]\n");
                return out.flush();
            } else return error.UnknownOption;
        }
        if (!ulam) return error.ExpectedUlam;
        try spiral(out, options);
        return out.flush();
    }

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

const Options = struct {
    size: usize = 31,
    ascii: bool = false,
    color: bool = false,
    svg: bool = false,
};

// In screen coordinates the bottom-right corner of ring r is (2r+1)^2.
// Count back along the bottom, left, top and right edges.
fn cell(x: i32, y: i32) usize {
    const r: i32 = @intCast(@max(@abs(x), @abs(y)));
    const side = 2 * r + 1;
    const back = if (y == r) r - x else if (x == -r) 3 * r - y else if (y == -r) 5 * r + x else 7 * r + y;
    return @intCast(side * side - back);
}

fn spiral(out: *std.Io.Writer, options: Options) !void {
    const size = options.size;
    if (size < 3 or size > 501 or size % 2 == 0) return error.InvalidSize;
    var primes: std.StaticBitSet(501 * 501 + 1) = .empty;
    var it = prime.primeIterator(2, size * size);
    while (it.next()) |p| primes.set(p);
    const center: i32 = @intCast(size / 2);
    if (options.svg) try out.print(
        \\<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {d} {d}" shape-rendering="crispEdges">
        \\<title>Ulam spiral</title><rect width="100%" height="100%" fill="#101825"/>
        \\<path fill="#5de3ba" d="
    , .{ size, size });
    for (0..size) |row| {
        for (0..size) |col| {
            const n = cell(@as(i32, @intCast(col)) - center, @as(i32, @intCast(row)) - center);
            const marked = primes.isSet(n);
            if (options.svg) {
                if (marked) try out.print("M{d} {d}h1v1h-1z", .{ col, row });
            } else if (marked) {
                if (options.color) try out.writeAll("\x1b[96m");
                try out.writeAll(if (options.ascii) "# " else "● ");
                if (options.color) try out.writeAll("\x1b[0m");
            } else try out.writeAll("  ");
        }
        if (!options.svg) try out.writeByte('\n');
    }
    if (options.svg) try out.writeAll("\"/></svg>\n");
}

test "spiral starts right and turns counterclockwise" {
    const grid = [_]usize{ 17, 16, 15, 14, 13, 18, 5, 4, 3, 12, 19, 6, 1, 2, 11, 20, 7, 8, 9, 10, 21, 22, 23, 24, 25 };
    for (grid, 0..) |n, i| try std.testing.expectEqual(n, cell(@as(i32, @intCast(i % 5)) - 2, @as(i32, @intCast(i / 5)) - 2));
    var buf: [256]u8 = undefined;
    var out = std.Io.Writer.fixed(&buf);
    for ([_]usize{ 1, 4, 503 }) |size| try std.testing.expectError(error.InvalidSize, spiral(&out, .{ .size = size }));
}
