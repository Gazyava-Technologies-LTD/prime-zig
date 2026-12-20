# prime-zig

[![CI](https://github.com/Gazyava-Technologies-LTD/prime-zig/actions/workflows/ci.yml/badge.svg)](https://github.com/Gazyava-Technologies-LTD/prime-zig/actions/workflows/ci.yml)
[![Source coverage](https://gazyava-technologies-ltd.github.io/prime-zig/coverage/badge.svg)](https://gazyava-technologies-ltd.github.io/prime-zig/coverage/kcov-merged/)

Primality tests and prime searches for **Zig 0.17.1**. Check any unsigned integer up to `u128`, find neighboring primes, count a range or walk it one prime at a time. The library has no external dependencies and needs no allocator.

![The prime-zig demo shows the 25 primes through 100 and marks twin primes with stars](docs/preview.svg)

## Run the demo

```sh
zig build demo
zig build test
zig build bench
```

[The demo](examples/demo.zig) lays out the numbers from 1 through 100 in rows of ten. A dot marks a nonprime. A star marks a prime with a partner two places away. The final lines show the 100th prime, the primes on either side of 1,000 and a check of the Mersenne prime `2^127 - 1`.

### Draw an Ulam spiral

Start with 1 at the center, move right and turn counterclockwise. Each dot marks a prime. Choose an odd side length from 3 to 501. The default is 31.

```sh
zig build demo -- --ulam
zig build demo -- --ulam --size=41 --color
zig build demo -- --ulam --ascii
zig build demo -- --ulam --svg > spiral.svg
```

## Interactive documentation

[Open the playground](https://gazyava-technologies-ltd.github.io/prime-zig/) or serve the static site locally. Check a full-width number, count a range, find neighbors and save a spiral as SVG. Use Cancel to stop a long proof. The browser caps each query at 30 seconds and ranges at ten million integers through `u32`.

```sh
zig build site
python3 -m http.server 8000 --bind 127.0.0.1 --directory zig-out/site
```

The [Pages workflow](.github/workflows/pages.yml) deploys the tested site after successful pushes to `main`. CI adds the latest same-runner benchmark comparisons and source coverage. Local builds include recorded historical samples.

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
| Linux | ARM64 | `ubuntu-24.04-arm` |
| Linux musl, static | x86-64 | `ubuntu-24.04` |
| Linux musl, static | ARM64 | `ubuntu-24.04-arm` |
| Windows | ARM64 | `windows-11-arm` |
| Windows | x86-64 | `windows-2025` |
| macOS | ARM64 (Apple silicon) | `macos-26` |
| macOS | x86-64 (Intel) | `macos-26-intel` |

## Releases

The [release workflow](.github/workflows/release.yml) runs when a version tag such as `v0.1.0` is pushed. The tag must match the version in `build.zig.zon`. The workflow runs the native checks, verifies the package and publishes a [GitHub Release](https://github.com/Gazyava-Technologies-LTD/prime-zig/releases) with the tag annotation as its release notes.

Each release includes the Zig source package, a separate archive of the searchable API reference and `SHA256SUMS`. To browse the downloaded reference, extract the docs archive and serve its `docs` directory with the HTTP server command above in place of `zig-out/docs`.

## Add prime-zig to a project

Once the version tag is published, fetch the package from the directory containing your application's `build.zig.zon`.

```sh
zig fetch --save=prime https://github.com/Gazyava-Technologies-LTD/prime-zig/releases/download/v0.1.0/prime-zig-v0.1.0.tar.gz
```

If Zig reports `TooManyHttpRedirects`, download the archive first. Keep it with your project while the dependency URL points to the local file.

```sh
curl -fL https://github.com/Gazyava-Technologies-LTD/prime-zig/releases/download/v0.1.0/prime-zig-v0.1.0.tar.gz -o prime-zig.tar.gz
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

## Prime families, gaps and sums

| Query | Result | Meaning |
| --- | --- | --- |
| `primeGap(9)` | `4` | Distance from 7 to 11 |
| `isSafePrime(23)` | `true` | Both 23 and 11 are prime |
| `isSophieGermainPrime(11)` | `true` | Both 11 and 23 are prime |
| `isMersennePrime(127)` | `true` | 127 is prime and equals 2⁷ − 1 |
| `isPrimePower(27)` | `true` | 27 equals 3³. Exponent one also qualifies |
| `isPalindromePrime(131)` | `true` | Its decimal digits read the same backwards |
| `sumPrimes(1, 10)` | `17` | Inclusive sum returned as `u256` |

`primeGap` starts at the greatest prime at or below the input. It returns `null` below 2 or when the next prime cannot fit. `isSophieGermainPrime` returns `null` when `2n + 1` exceeds the input type. For example, 131 fits in `u8` but 263 needs a wider field.

## Reuse a sieve

Pass the lower bound first in both directions. Resetting an iterator discards pending values and keeps its direction. Reversed bounds produce an empty range.

```zig
var it = prime.reversePrimeIterator(1, 30);
try std.testing.expectEqual(29, it.next().?);
it.reset(1, 10);
try std.testing.expectEqual(7, it.next().?);

const values = [_]u16{ 1, 2, 9, 11 };
var flags: [values.len]bool = undefined;
try prime.isPrimeBatch(&values, &flags);
try std.testing.expectEqualSlices(bool, &.{ false, true, false, true }, &flags);

const table = prime.primeTable(4096);
try std.testing.expect(table.isPrime(4093));
try std.testing.expectEqual(78_498, try prime.primeCountParallel(1, 1_000_000, 4));
```

Batch inputs keep their order and duplicates. A length mismatch returns `error.LengthMismatch` before writing. The inclusive compile-time table accepts limits up to 4,096 and returns false outside its range. Choose the runtime iterator for larger bounds.

Parallel counting accepts 1 through 32 native workers including the caller. It uses at most one worker per 32,768 integers and stays sequential for fewer than two full segments. Invalid counts return `error.InvalidWorkerCount`. Thread startup errors propagate after the other workers finish.

## C11

Build the static library and [portable header](include/prime.h). On Linux, run the [standalone example](examples/prime.c) with the system compiler.

```sh
zig build c-lib
zig build test-c
cc -std=c11 -Izig-out/include examples/prime.c zig-out/lib/libprime.a -pthread -o zig-out/primes
./zig-out/primes
```

`prime_u128` holds the low word first, followed by the high word. The four words in `prime_u256` use the same order. Declare a `prime_iterator` in caller-owned storage (6,400 bytes aligned to 16). Initialize it with `prime_iter_init` before calling `prime_iter_next` or `prime_iter_reset`. Read optional outputs only on `PRIME_OK`. See [the C tests](examples/test.c) for error handling and full-width inputs.

## Browser and Node.js

Run `zig build wasm` and keep `prime.wasm` next to `prime.mjs`. Serve both over HTTP for browsers. In Node.js, save this example as an ES module in the project root and run it with Web Crypto enabled.

```js
import { loadPrime } from "./zig-out/wasm/prime.mjs";
const prime = await loadPrime();
console.log(prime.isPrime((1n << 64n) + 13n)); // true
console.log(prime.sumPrimes(1n, 10n)); // 17n
const it = prime.reversePrimeIterator(10n, 20n);
console.log([...it]); // [19n, 17n, 13n, 11n]
it.reset(2n, 5n);
console.log(it.next()); // 5n
```

Pass unsigned `BigInt` inputs. Optional answers use `null`. The round count for `isProbPrime` is a JavaScript number and random bytes come from `crypto.getRandomValues`. `isPrimeBatch(values, results)` accepts an optional output array. Parallel counting is native-only.

## Benchmarks, coverage and fuzzing

```sh
zig build bench
zig build bench -- --json
zig build bench-gmp -- --json
zig build coverage
zig build wasm
node web/test.mjs
zig build test -Doptimize=safe --fuzz=10000 -j1
zig fmt --check build.zig build.zig.zon src examples
```

[The benchmark](examples/bench.zig) checks each result during warmup and reports the median of seven timed samples in nanoseconds per operation. JSON output contains all seven samples. The SIMD row runs on CPUs with AVX-512 VPOPCNTDQ. Install GMP development headers and libraries only for `bench-gmp`. The GMP rows measure probable primality and next probable prime, including input conversion. The Zig exact tests can require much more work than a probable test.

[Regression checks](.github/regression.py) run both revisions on the same host. A slowdown above 15% triggers a fresh comparison in the opposite order. Reproduced regressions warn on pull requests and block releases against the preceding version tag. New workloads have no baseline and are skipped.

On Linux, install Python 3 and kcov 43 and allow tracing child processes. Open `zig-out/coverage/kcov-merged/index.html` for line coverage. The badge is in `zig-out/coverage/badge.svg`.

[The fuzz test](src/fuzz.zig) checks short ranges against trial division and builds full-width composites from odd factors. Regular tests replay its seed inputs. Use safe mode for coverage-guided fuzzing on Zig 0.17.1.

See the [public API](src/root.zig) and [implementation notes](docs/algorithms.md) for the exactness bounds and sieve memory use.

[MIT](LICENSE) · Gazyava Technologies LTD.
