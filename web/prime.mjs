// Pass bytes in Node, or let the browser load the adjacent module.
export async function loadPrime(bytes) {
  if (bytes === undefined) {
    const url = new URL("prime.wasm", import.meta.url);
    bytes = url.protocol === "file:" && typeof process !== "undefined"
      ? await (await import("node:fs/promises")).readFile(url)
      : await (await fetch(url)).arrayBuffer();
  }
  const module = await WebAssembly.compile(bytes);

  function instance() {
    const { exports: api } = new WebAssembly.Instance(module, {
      env: {
        random_bytes(ptr, length) {
          globalThis.crypto.getRandomValues(new Uint8Array(api.memory.buffer, ptr, length));
        },
      },
    });
    const data = new DataView(api.memory.buffer);
    const input = api.scratch();
    const out = input + 4096;
    function put(n, offset = 0) {
      if (typeof n !== "bigint" || n < 0n || n >= 1n << 128n)
        throw new RangeError("Expected an unsigned 128-bit BigInt");
      data.setBigUint64(input + offset, n, true);
      data.setBigUint64(input + offset + 8, n >> 64n, true);
      return input + offset;
    }
    function read(offset = 0) {
      return data.getBigUint64(out + offset, true) |
        (data.getBigUint64(out + offset + 8, true) << 64n);
    }
    return { api, data, input, out, put, read };
  }

  const { api, data, input, out, put, read } = instance();
  const predicate = fn => n => Boolean(fn(put(n)));
  const optional = fn => n => fn(put(n), out) ? null : read();

  // Separate instances let iterators interleave without shared mutable state.
  function iterator(a, b, reverse) {
    const { api, out, put, read } = instance();
    const it = api.iterator_storage();
    api.prime_iter_init(it, put(a), put(b, 16), reverse);
    return {
      next() { return api.prime_iter_next(it, out) ? null : read(); },
      reset(a, b) { api.prime_iter_reset(it, put(a), put(b, 16)); },
      *[Symbol.iterator]() {
        for (let p; (p = this.next()) !== null;) yield p;
      },
    };
  }
  return {
    isPrime: predicate(api.prime_is_prime),
    isTwinPrime: predicate(api.prime_is_twin),
    isSafePrime: predicate(api.prime_is_safe),
    isMersennePrime: predicate(api.prime_is_mersenne),
    isPrimePower: predicate(api.prime_is_power),
    isPalindromePrime: predicate(api.prime_is_palindrome),
    isSophieGermainPrime(n) {
      return api.prime_is_sophie_germain(put(n), out) ? null : Boolean(data.getUint8(out));
    },
    isProbPrime(n, rounds = 16) {
      if (!Number.isInteger(rounds) || rounds < 0 || rounds > 0xffffffff)
        throw new RangeError("Expected a uint32 round count");
      return Boolean(api.prime_is_prob_prime(put(n), rounds));
    },
    nextPrime: optional(api.prime_next),
    prevPrime: optional(api.prime_prev),
    nthPrime: optional(api.prime_nth),
    primeGap: optional(api.prime_gap),
    primeCount(a, b) {
      api.prime_count(put(a), put(b, 16), out);
      return read();
    },
    sumPrimes(a, b) {
      api.prime_sum(put(a), put(b, 16), out);
      return read() | (read(16) << 128n);
    },
    isPrimeBatch(values, results = new Array(values.length)) {
      if (values.length !== results.length) throw new RangeError("Mismatched lengths");
      for (let i = 0; i < values.length; i += 256) {
        const len = Math.min(256, values.length - i);
        for (let j = 0; j < len; ++j) put(values[i + j], 16 * j);
        if (api.prime_batch(input, len, out, len)) throw new Error("Batch failed");
        for (let j = 0; j < len; ++j) results[i + j] = Boolean(data.getUint8(out + j));
      }
      return results;
    },
    primeIterator: (a, b) => iterator(a, b, 0),
    reversePrimeIterator: (a, b) => iterator(a, b, 1),
  };
}
