import { loadPrime } from "../zig-out/wasm/prime.mjs";
import assert from "node:assert/strict";
const prime = await loadPrime();
const wide = (1n << 64n) + 13n;
const max = (1n << 128n) - 1n;
const last = max - 158n;
assert(prime.isPrime(wide) && prime.isProbPrime(wide, 16));
assert(prime.isPrime(last) && !prime.isPrime(max));
assert.equal(prime.nextPrime(last), null);
assert.equal(prime.prevPrime(max), last);
assert.equal(prime.prevPrime(2n), null);
assert.equal(prime.isSophieGermainPrime(max), null);
assert(prime.isSophieGermainPrime(11n) && prime.isSafePrime(23n));
assert(prime.isTwinPrime(11n) && prime.isPrimePower(27n));
assert(prime.isMersennePrime(127n) && prime.isPalindromePrime(131n));
assert.equal(prime.primeGap(7n), 4n);
assert.equal(prime.nthPrime(100n), 541n);
assert.equal(prime.primeCount(1n, 1000000n), 78498n);
assert.equal(prime.sumPrimes(1n, 10n), 17n);
const before = prime.prevPrime(last);
assert.equal(prime.sumPrimes(before, last), before + last);
const it = prime.reversePrimeIterator(1n, 10n);
assert.equal(it.next(), 7n);
const other = prime.primeIterator(1n, 10n);
it.reset(wide, wide);
assert.deepEqual([...other], [2n, 3n, 5n, 7n]);
assert.deepEqual([...it], [wide]);
assert.equal(it.next(), null);
assert.throws(() => prime.isPrime(max + 1n), RangeError);
assert.throws(() => prime.isPrime(-1n), RangeError);
assert.throws(() => prime.isPrime(11), RangeError);
assert.throws(() => prime.isPrimeBatch([1n], []), RangeError);
assert.throws(() => prime.isProbPrime(11n, -1), RangeError);

function trial(n) {
  for (let d = 2n; d * d <= n; ++d) if (n % d === 0n) return false;
  return n >= 2n;
}
let seed = 41;
for (let run = 0; run < 64; ++run) {
  seed = (seed * 1664525 + 1013904223) >>> 0;
  const start = BigInt(seed % 65536);
  const values = Array.from({ length: seed % 514 }, (_, i) => start + BigInt(i));
  assert.deepEqual(prime.isPrimeBatch(values), values.map(trial));
  it.reset(start, start + BigInt(values.length) - 1n);
  assert.deepEqual([...it], values.filter(trial).reverse());
}
