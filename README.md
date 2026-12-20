# u128-zig

A Zig 0.15.2 library with one public function, `prime.isPrime(n: u128) bool`.
It gives an exact answer across the full `u128` range, including `false` for 0 and 1.
It needs no allocator, random source, or external dependencies.

```zig
const std = @import("std");
const prime = @import("prime");

test "check a u128" {
    try std.testing.expect(prime.isPrime((1 << 127) - 1));
    try std.testing.expect(!prime.isPrime((1 << 128) - 1));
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

## How it works

Small prime divisors are checked first. Below 318,665,857,834,031,151,167,461,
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
