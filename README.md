# prime-zig

Primality tests and prime searches for **Zig 0.17.1**. Check any unsigned integer up to `u128`, find neighboring primes, count a range or walk it one prime at a time. The library has no external dependencies and needs no allocator.

![The prime-zig demo shows the 25 primes through 100 and marks twin primes with stars](docs/preview.svg)

## Run the demo

```sh
zig build demo
zig build test
zig build bench
```

[The demo](examples/demo.zig) lays out the numbers from 1 through 100 in rows of ten. A dot marks a nonprime. A star marks a prime with a partner two places away. The final lines show the 100th prime, the primes on either side of 1,000 and a check of the Mersenne prime `2^127 - 1`.

## API reference

Build the searchable reference from the public declarations and serve it locally.

```sh
zig build docs
python3 -m http.server 8000 --bind 127.0.0.1 --directory zig-out/docs
```

Open [the prime module](http://127.0.0.1:8000/#prime) in a browser. Keep the server running while you browse. The viewer fetches WebAssembly and source files over HTTP.

## Native builds

[GitHub Actions](https://github.com/Gazyava-Technologies-LTD/prime-zig/actions/workflows/ci.yml) checks pushes to every branch and pull requests. Each platform builds the library and examples, runs the tests in debug and safe modes, and runs the demo. Linux also checks formatting, generates the API reference and runs a bounded fuzz test.

For a batch of commits, Linux checks formatting and runs tests on each earlier revision without a `[skip ci]` marker. The full matrix checks the tip. Run `zig build check -j1` locally to compile the tests, demo and benchmarks without running them.

| Platform | Architecture | Runner |
| --- | --- | --- |
| Linux | x86-64 | `ubuntu-24.04` |
| Windows | x86-64 | `windows-2025` |
| macOS | ARM64 (Apple silicon) | `macos-26` |
| macOS | x86-64 (Intel) | `macos-26-intel` |

## Releases

The [release workflow](.github/workflows/release.yml) runs when a version tag such as `v0.0.1` is pushed. The tag must match the version in `build.zig.zon`. The workflow runs the native checks, verifies the package and publishes a [GitHub Release](https://github.com/Gazyava-Technologies-LTD/prime-zig/releases) with the tag annotation as its release notes.

Each release includes the Zig source package, a separate archive of the searchable API reference and `SHA256SUMS`. To browse the downloaded reference, extract the docs archive and serve its `docs` directory with the HTTP server command above in place of `zig-out/docs`.

## Add prime-zig to a project

From the directory containing your application's `build.zig.zon`, fetch a pinned revision.

```sh
zig fetch --save=prime https://github.com/Gazyava-Technologies-LTD/prime-zig/releases/download/v0.0.1/prime-zig-v0.0.1.tar.gz
```

If Zig reports `TooManyHttpRedirects`, download the archive first. Keep it with your project while the dependency URL points to the local file.

```sh
curl -fL https://github.com/Gazyava-Technologies-LTD/prime-zig/releases/download/v0.0.1/prime-zig-v0.0.1.tar.gz -o prime-zig.tar.gz
zig fetch --save=prime ./prime-zig.tar.gz
```

For a checkout next to your project, add `.prime = .{ .path = "../prime-zig" },` inside `.dependencies` in `build.zig.zon` instead.

In `build.zig`, add the module after creating `exe`.

```zig
const prime = b.dependency("prime", .{ .target = target, .optimize = optimize });
exe.root_module.addImport("prime", prime.module("prime"));
```

### First program

```zig
const std = @import("std");
const prime = @import("prime");

pub fn main(init: std.process.Init) !void {
    var buffer: [256]u8 = undefined;
    var stdout = std.Io.File.stdout().writerStreaming(init.io, &buffer);
    const out = &stdout.interface;

    var it = prime.primeIterator(10, 30);
    while (it.next()) |p| {
        try out.print("{d} {s}\n", .{ p, if (prime.isTwinPrime(p)) "twin" else "prime" });
    }
    try out.flush();
}
```

The program prints 11, 13, 17, 19, 23 and 29. The last number has a twin outside the range. `isTwinPrime(29)` returns `true` because 31 is prime.

## Exact and probable primes

Use `isPrime` when you need an exact result. Both 0 and 1 return `false`. Use `isProbPrime` to screen large candidates when a small chance of a false positive is acceptable.

```zig
try std.testing.expect(prime.isPrime((1 << 127) - 1));
try std.testing.expect(!prime.isPrime((1 << 128) - 1));
try std.testing.expect(prime.isProbPrime((1 << 128) - 159, 16));
```

A prime always passes. For a fixed composite and independent uniform bases, 16 random Miller–Rabin rounds give a [false positive probability](https://cs.uwaterloo.ca/~eblais/cs365/w25/probabilistic) of at most `2^-32`. Zero rounds and compile-time calls use the exact test. Some large primes take seconds or longer to prove.

## Neighboring primes and fixed-width fields

Use `nextPrime` to grow a table past its current bucket count. Use `prevPrime` to stay below a strict limit. Both exclude the input even when it is prime.

```zig
try std.testing.expectEqual(1009, prime.nextPrime(1000).?);
try std.testing.expectEqual(1021, prime.prevPrime(1024).?);
try std.testing.expect(prime.prevPrime(2) == null);
```

Searches preserve the input type and return `null` if no answer fits. Widen a field before searching to go beyond its limit. Untyped integer literals default to `u128`.

```zig
const field: u8 = 251;
try std.testing.expect(prime.nextPrime(field) == null);
try std.testing.expectEqual(257, prime.nextPrime(@as(u16, field)).?);
```

### Compile-time sizing

```zig
const capacity = comptime prime.nextPrime(@as(u16, 4096)).?;
const buckets: [capacity]u8 = @splat(0);
try std.testing.expectEqual(4099, buckets.len);
```

Keep long ranges and expensive proofs at runtime. They can exceed Zig's compile-time evaluation budget.

## Ranges and positions

`primeIterator` and `primeCount` include both endpoints. Reversed ranges are empty. The iterator owns its buffer, so it needs no cleanup. Use one iterator for consecutive primes to avoid repeating the search.

```zig
var it = prime.primeIterator(11, 19);
for ([_]u128{ 11, 13, 17, 19 }) |p| {
    try std.testing.expectEqual(p, it.next().?);
}
try std.testing.expect(it.next() == null);
try std.testing.expectEqual(78_498, prime.primeCount(1, 1_000_000));
```

`nthPrime` counts from 1, so the first prime is 2. It returns `null` for zero or when the result exceeds the input type. Looking up a position scans forward from 2.

```zig
const hundredth = prime.nthPrime(100).?;
try std.testing.expectEqual(541, hundredth);
try std.testing.expectEqual(100, prime.primeCount(2, hundredth));
try std.testing.expect(prime.nthPrime(@as(u8, 55)) == null);
```

## Benchmarks and fuzzing

```sh
zig build bench
zig build test -Doptimize=safe --fuzz=10000 -j1
zig fmt --check build.zig build.zig.zon src examples
```

[The benchmark](examples/bench.zig) checks each expected result, then reports mean nanoseconds per operation in fast mode. The iterator row measures a full traversal through one million. The count row measures the same range without yielding individual primes.

[The fuzz test](src/fuzz.zig) checks short ranges against trial division and builds full-width composites from odd factors. Regular tests replay its seed inputs. Use safe mode for coverage-guided fuzzing on Zig 0.17.1.

See the [public API](src/root.zig) and [implementation notes](docs/algorithms.md) for the exactness bounds and sieve memory use.

[MIT](LICENSE) · Gazyava Technologies LTD.
