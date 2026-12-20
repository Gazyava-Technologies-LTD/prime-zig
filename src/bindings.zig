const prime = @import("root.zig");
const Iter = prime.PrimeIterator(u128);
const Number = extern struct {
    lo: u64,
    hi: u64,

    fn get(self: Number) u128 {
        return (@as(u128, self.hi) << 64) | self.lo;
    }
    fn put(self: *Number, value: ?u128) c_int {
        const n = value orelse return 1;
        self.* = .{ .lo = @truncate(n), .hi = @truncate(n >> 64) };
        return 0;
    }
};

comptime {
    if (@sizeOf(Iter) > 6400 or @alignOf(Iter) > 16) @compileError("iterator exceeds prime.h storage");
}

export fn prime_is_prime(n: *const Number) u8 {
    return @intFromBool(prime.isPrime(n.get()));
}
export fn prime_is_prob_prime(n: *const Number, rounds: usize) u8 {
    return @intFromBool(prime.isProbPrime(n.get(), rounds));
}
export fn prime_is_twin(n: *const Number) u8 {
    return @intFromBool(prime.isTwinPrime(n.get()));
}
export fn prime_is_safe(n: *const Number) u8 {
    return @intFromBool(prime.isSafePrime(n.get()));
}
export fn prime_is_mersenne(n: *const Number) u8 {
    return @intFromBool(prime.isMersennePrime(n.get()));
}
export fn prime_is_power(n: *const Number) u8 {
    return @intFromBool(prime.isPrimePower(n.get()));
}
export fn prime_is_palindrome(n: *const Number) u8 {
    return @intFromBool(prime.isPalindromePrime(n.get()));
}
export fn prime_is_sophie_germain(n: *const Number, out: *u8) c_int {
    out.* = @intFromBool(prime.isSophieGermainPrime(n.get()) orelse return 1);
    return 0;
}
export fn prime_next(n: *const Number, out: *Number) c_int {
    return out.put(prime.nextPrime(n.get()));
}
export fn prime_prev(n: *const Number, out: *Number) c_int {
    return out.put(prime.prevPrime(n.get()));
}
export fn prime_gap(n: *const Number, out: *Number) c_int {
    return out.put(prime.primeGap(n.get()));
}
export fn prime_nth(n: *const Number, out: *Number) c_int {
    return out.put(prime.nthPrime(n.get()));
}
export fn prime_count(a: *const Number, b: *const Number, out: *Number) void {
    _ = out.put(prime.primeCount(a.get(), b.get()));
}
export fn prime_sum(a: *const Number, b: *const Number, out: *[4]u64) void {
    var sum = prime.sumPrimes(a.get(), b.get());
    for (out) |*word| {
        word.* = @truncate(sum);
        sum >>= 64;
    }
}
comptime {
    if (@import("builtin").cpu.arch == .wasm32) {
        @export(&scratch, .{ .name = "scratch" });
        @export(&iterator_storage, .{ .name = "iterator_storage" });
    } else {
        @export(&prime_count_parallel, .{ .name = "prime_count_parallel" });
    }
}

var buffer: [4096 + 256]u8 align(16) = undefined;
var iterator: Iter = undefined;
fn scratch() callconv(.c) [*]u8 {
    return &buffer;
}
fn iterator_storage() callconv(.c) *Iter {
    return &iterator;
}

fn prime_count_parallel(a: *const Number, b: *const Number, workers: usize, out: *Number) callconv(.c) c_int {
    return out.put(prime.primeCountParallel(a.get(), b.get(), workers) catch |err| switch (err) {
        error.InvalidWorkerCount => return 3,
        else => return 4,
    });
}
export fn prime_batch(values: [*]const Number, len: usize, out: [*]u8, capacity: usize) c_int {
    if (len != capacity) return 2;
    var inputs: [256]u128 = undefined;
    var flags: [256]bool = undefined;
    var i: usize = 0;
    while (i < len) {
        const size = @min(inputs.len, len - i);
        for (inputs[0..size], values[i..][0..size]) |*n, v| n.* = v.get();
        prime.isPrimeBatch(inputs[0..size], flags[0..size]) catch unreachable;
        for (out[i..][0..size], flags[0..size]) |*result, flag| result.* = @intFromBool(flag);
        i += size;
    }
    return 0;
}
export fn prime_iter_init(it: *Iter, a: *const Number, b: *const Number, reverse: u8) void {
    it.* = if (reverse != 0) prime.reversePrimeIterator(a.get(), b.get()) else prime.primeIterator(a.get(), b.get());
}
export fn prime_iter_reset(it: *Iter, a: *const Number, b: *const Number) void {
    it.reset(a.get(), b.get());
}
export fn prime_iter_next(it: *Iter, out: *Number) c_int {
    return out.put(it.next());
}
