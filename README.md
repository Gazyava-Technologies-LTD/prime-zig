# prime-zig

[![CI](https://github.com/Gazyava-Technologies-LTD/prime-zig/actions/workflows/ci.yml/badge.svg)](https://github.com/Gazyava-Technologies-LTD/prime-zig/actions/workflows/ci.yml)
[![Zig 0.17.1](https://img.shields.io/badge/Zig-0.17.1-f7a41d)](https://ziglang.org/download/)
[![License MIT](https://img.shields.io/badge/license-MIT-blue)](LICENSE)

Test unsigned integers for primality and find neighboring primes, all the
way up to `u128`. The library uses no heap allocator or external dependencies.
Choose an exact answer with `isPrime` or screen large candidates with
`isProbPrime`.

```zig
const std = @import("std");
const prime = @import("prime");

test "check a Mersenne prime and its neighbors" {
    const p: u128 = (1 << 127) - 1;
    try std.testing.expect(prime.isPrime(p));
    try std.testing.expect(!prime.isPrime(p + 1));
    try std.testing.expectEqual(p, prime.nextPrime(p - 1).?);
    try std.testing.expectEqual(p, prime.prevPrime(p + 1).?);
}
```

## Install

From your Zig 0.17.1 project, add the dependency with the package manager.

```sh
zig fetch --save=prime git+https://github.com/Gazyava-Technologies-LTD/prime-zig.git
```

For a local checkout, put this entry in the `.dependencies` block of
`build.zig.zon` instead.

```zig
.prime = .{ .path = "../prime-zig" },
```

In `build.zig`, add the import after creating your executable. Use the
same `target` and `optimize` options as the rest of your project.

```zig
const prime = b.dependency("prime", .{
    .target = target,
    .optimize = optimize,
});
exe.root_module.addImport("prime", prime.module("prime"));
```

## API

`T` is any unsigned integer type up to 128 bits. Searches preserve its
width. Untyped integer literals default to `u128`.

| Function | What it returns |
| --- | --- |
| `isPrime(n: T) bool` | An exact answer. Both 0 and 1 return `false`. |
| `isTwinPrime(n: T) bool` | Whether `n` is prime and either `n - 2` or `n + 2` is also prime. |
| `isProbPrime(n: T, rounds: usize) bool` | `true` means probably prime. Zero rounds calls `isPrime`. |
| `nextPrime(n: T) ?T` | The smallest prime **greater than** `n`, or `null` if none fits. |
| `prevPrime(n: T) ?T` | The largest prime **less than** `n`, or `null` when `n <= 2`. |
| `primeIterator(start, end)` | An ascending iterator over primes in the inclusive range. |
| `primeCount(start, end)` | The number of primes in that same range, or zero for a reversed range. |
| `nthPrime(n: T) ?T` | The one-based nth prime, or `null` if `n == 0` or the prime exceeds `T`. |

## Use cases

The following examples use the same imports as the first test.

### List primes in a range

Both endpoints are included. Reversed ranges are empty. The iterator
owns a fixed buffer, so it needs no allocator or cleanup.

```zig
test "list primes from 11 through 19" {
    try std.testing.expectEqual(4, prime.primeCount(11, 19));
    try std.testing.expect(prime.isTwinPrime(17)); // 17 and 19 form a pair.
    var it = prime.primeIterator(11, 19);
    for ([_]u128{ 11, 13, 17, 19 }) |p| {
        try std.testing.expectEqual(p, it.next().?);
    }
    try std.testing.expect(it.next() == null);
}
```

The segmented sieve uses a 4 KiB table of base candidates and a 2 KiB
window covering up to 32,768 integers. Above the `u32` range, it calls
`isPrime` on surviving candidates to keep results exact.

### Look up a prime by position

`nthPrime` enumerates from 2. Use a single iterator for consecutive
positions to avoid repeating the search.

```zig
test "the hundredth prime" {
    const p = prime.nthPrime(100).?;
    try std.testing.expectEqual(541, p);
    try std.testing.expectEqual(100, prime.primeCount(2, p));
}
```

### Choose a prime table size

For a table with a prime bucket count, use `nextPrime` to grow past the
current capacity. Use `prevPrime` to stay below a strict upper limit.

```zig
test "size a table within a budget" {
    const current: u16 = 1000;
    const limit: u16 = 1024;
    try std.testing.expectEqual(1009, prime.nextPrime(current).?);
    try std.testing.expectEqual(1021, prime.prevPrime(limit).?);
}
```

### Handle a fixed-width field

The largest prime in a byte is 251. Widen the input when you want the
search to continue past the field's limit.

```zig
test "choose whether a search may exceed one byte" {
    const field: u8 = 251;
    try std.testing.expect(prime.nextPrime(field) == null);
    try std.testing.expectEqual(257, prime.nextPrime(@as(u16, field)).?);
}
```

### Choose a capacity at compile time

```zig
test "size a fixed array at compile time" {
    const capacity = comptime prime.nextPrime(@as(u16, 4096)).?;
    const buckets: [capacity]u8 = @splat(0);
    try std.testing.expectEqual(4099, buckets.len);
}
```

At compile time `isProbPrime` uses the exact check because randomness is
unavailable. Large proofs and long ranges can exceed the compiler's
evaluation budget. Run those at runtime.

### Screen large candidates

Use `isProbPrime` when a small chance of a false positive is acceptable.
For an exact result, call `isPrime` directly. It already screens out
composites before attempting a proof.

```zig
test "screen a full-width candidate" {
    const candidate: u128 = (1 << 128) - 159;
    try std.testing.expect(prime.isProbPrime(candidate, 16));
}
```

After trial division, each round samples a Miller–Rabin base from 2 through
`n - 2`. A prime always passes. For a fixed composite and independent
uniform bases, the [chance of a false positive](https://cs.uwaterloo.ca/~eblais/cs365/w25/probabilistic)
is at most `4^(-rounds)`, or `2^-32` for 16 rounds.

## How exact checks work

Both searches call `isPrime`. All three functions are deterministic and
need no randomness.

1. Check small prime divisors and select 32-, 64-, or 128-bit arithmetic
   based on the input value.
2. Run Miller–Rabin with the [first five prime bases](https://oeis.org/A014233)
   for values that fit in `u32`. For larger inputs the first 12 prime bases
   are conclusive [below 318,665,857,834,031,151,167,461](https://arxiv.org/abs/1509.00864).
3. At or above that bound, apply [Pocklington's theorem](https://t5k.org/prove/prove3_1.html)
   to candidates that pass all 12 checks. Finding enough prime factors of
   `n - 1` can take seconds or longer for some large primes.

## Development

```sh
zig fmt --check build.zig build.zig.zon src examples
zig build bench
zig build test
zig build test -Doptimize=safe
zig build test -Doptimize=fast
zig build test -Doptimize=safe --fuzz=10000 -j1
```

[CI](.github/workflows/ci.yml) runs debug and safe tests on Linux x86-64,
Windows x86-64, macOS arm64, and macOS x86-64. The suite checks all values
below 10,000 against a sieve and covers strong pseudoprimes, arithmetic
at full width, and search boundaries.

## License

[MIT](LICENSE) © Gazyava Technologies LTD.
