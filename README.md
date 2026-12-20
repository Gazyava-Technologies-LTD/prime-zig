# u128-zig

A Zig 0.15.2 library for exact and probabilistic primality testing and prime
searches. It needs no allocator or external dependencies.
The input type `T` can be any unsigned integer up to `u128`. Searches preserve
that type. Integer literals default to `u128`.

| Function | Result |
| --- | --- |
| `isPrime(n: T) bool` | Whether `n` is prime. Both 0 and 1 return `false`. |
| `isProbPrime(n: T, rounds: usize) bool` | Whether `n` passes a probabilistic primality test. Zero rounds calls `isPrime`. |
| `nextPrime(n: T) ?T` | The smallest prime greater than `n`, or `null` if none fits. |
| `prevPrime(n: T) ?T` | The largest prime less than `n`, or `null` when `n <= 2`. |

```zig
const std = @import("std");
const prime = @import("prime");

test "check a u128" {
    try std.testing.expect(prime.isPrime((1 << 127) - 1));
    try std.testing.expect(prime.isProbPrime((1 << 128) - 159, 16));
    try std.testing.expect(!prime.isPrime((1 << 128) - 1));
    try std.testing.expectEqual(@as(?u128, 101), prime.nextPrime(97));
    try std.testing.expectEqual(@as(?u128, 89), prime.prevPrime(97));
    try std.testing.expect(prime.nextPrime(@as(u8, 251)) == null);
    try std.testing.expectEqual(@as(?u128, 257), prime.nextPrime(251));
}
```

## Use in another project

For a local checkout next to your project, add this entry inside
`.dependencies` in your `build.zig.zon`.

```zig
.prime = .{ .path = "../u128-zig" },
```

In `build.zig`, import the module into your executable using your existing
`target` and `optimize` options.

```zig
const prime = b.dependency("prime", .{ .target = target, .optimize = optimize });
exe.root_module.addImport("prime", prime.module("prime"));
```

## Choosing a test

Use `isPrime` for an exact result. Both searches call it, so they also
return proven primes. None of these functions needs randomness.

Use `isProbPrime` to skip the potentially expensive proof for large
candidates. After checking small divisors, it draws a fresh Miller–Rabin
base from `2...n-2` with `std.crypto.random` for each round. It stops at
the first witness that proves the number composite. A prime always passes.
For a fixed composite and independent uniform bases, the
[false positive probability](https://cs.uwaterloo.ca/~eblais/cs365/w25/probabilistic)
is at most `4^(-rounds)`, or `2^-32` for 16 rounds. Passing zero rounds
selects the exact test.

## How the exact test works

Small prime divisors are checked first. The checker uses 32-, 64-, or
128-bit arithmetic according to the value of the input. For values that
fit in `u32`, [five prime bases suffice](https://oeis.org/A014233).
Below 318,665,857,834,031,151,167,461,
Miller–Rabin with the first 12 prime bases is conclusive
([Sorenson and Webster, Theorem 1.1](https://arxiv.org/abs/1509.00864)).

At and above that bound, candidates that pass those checks must also pass
[a Pocklington primality proof](https://t5k.org/prove/prove3_1.html).
The checker finds and verifies enough prime factors of `n - 1` to complete
the proof. This can take seconds or longer for some large primes. Use a
release build for workloads with many large inputs.

## Tests

Run `zig build test` or `zig build test -Doptimize=ReleaseFast` from this
directory. Tests cover a small sieve, strong pseudoprimes, full-width
arithmetic, and primes and composites near the upper limit.
