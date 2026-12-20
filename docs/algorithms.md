# How prime-zig checks a number

## Exact primality

[`isPrime`](../src/root.zig) checks divisibility by the first 12 primes and stops early if trial division has already settled the result. For the remaining candidates it chooses 32-, 64- or 128-bit [Montgomery arithmetic](../src/montgomery.zig) by value. Multiplication uses a double-width intermediate so a product near the integer limit cannot overflow before reduction.

| Candidate | Checks required for a positive result |
| --- | --- |
| Through `2^32 - 1` | Miller–Rabin with bases 2, 3, 5, 7 and 11 |
| From `2^32` through 318,665,857,834,031,151,167,460 | Miller–Rabin with the first 12 prime bases |
| From 318,665,857,834,031,151,167,461 through `2^128 - 1` | The same 12 checks followed by a Pocklington proof |

The [smallest composite passing the first five bases](https://oeis.org/A014233) exceeds the `u32` limit. The [12-base bound](https://arxiv.org/abs/1509.00864) is exclusive. Its first counterexample is part of the regression suite.

[Pocklington's theorem](https://t5k.org/prove/prove3_1.html) lets the checker stop when the verified prime powers of `n - 1` have a product larger than the remaining cofactor. The checker verifies each needed prime recursively. Proof time depends on the factors of `n - 1`, so equally sized primes can take very different amounts of time.

## Probable primes

For positive round counts, runtime `isProbPrime` uses trial division and draws a fresh random base from 2 through `n - 2` for each Miller–Rabin round. A witness ends the test immediately. For a fixed composite and independent uniform bases, the [chance of passing all rounds](https://cs.uwaterloo.ca/~eblais/cs365/w25/probabilistic) is at most `4^(-rounds)`.

The exact searches never call the randomized test.

## Segmented sieve

The [range iterator](../src/sieve.zig) handles 2 separately. A 2 KiB window stores one bit for each of 16,384 odd candidates. A 4 KiB base sieve supplies odd primes up to 65,535. Neither buffer grows with the length of the range.

Every composite `u32` has a factor no larger than 65,535. Below that input limit the sieve is conclusive and `primeCount` can count set bits directly. Above it, the iterator verifies survivors with `isPrime`. Use short ranges for large `u128` values because these checks can require individual primality proofs.

The iterator calculates multiples as offsets within a window. Even at `maxInt(u128)`, it can finish the last window without representing a value past the endpoint.

## Reusing windows

Reverse traversal starts at the greatest odd value in the range. Each refill uses the same marking loop as forward traversal and consumes the highest remaining set bit first. The iterator yields 2 last when present. A reset discards the current window and retains base primes whenever the previous sieve covers the new upper bound.

For a run of at least 64 consecutive batch inputs, one range traversal fills the corresponding output slice. Other entries use the individual predicate. Summation always visits the primes in order with a 256-bit accumulator. Even the sum of every unsigned 128-bit integer fits.

On targets with AVX-512 VPOPCNTDQ, the count reduction loads eight words at a time. A scalar loop handles the tail and other targets. The native parallel counter partitions inclusive ranges into disjoint jobs, keeping the final remainder on the caller. Every worker owns its own fixed-size sieve.

## Bounded lookups and powers

The compile-time lookup table stores one composite bit for every integer from 0 through the limit. The largest supported table is 513 bytes. Generation stops at 4,096 to bound compiler work.

A prime counts as its own first power. For odd composites, an integer binary search tests roots with prime exponents. Every exponent above one has a prime divisor. When an exact root exists, the root itself must be a prime power. Checked multiplication stops when a candidate exceeds the target or overflows.
