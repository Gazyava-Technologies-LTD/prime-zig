import { loadPrime } from "./prime.mjs";

const ready = loadPrime();
const max = (1n << 128n) - 1n;

function integer(text) {
  if (!/^\d{1,39}$/.test(text) || BigInt(text) > max)
    throw new Error("Enter a decimal integer from 0 through 2¹²⁸ − 1.");
  return BigInt(text);
}

function spiral(prime, size) {
  if (!Number.isInteger(size) || size < 3 || size > 501 || size % 2 !== 1)
    throw new Error("Choose an odd size from 3 to 501.");
  const marked = new Uint8Array(size * size + 1);
  let count = 0;
  for (const n of prime.primeIterator(2n, BigInt(size * size))) {
    marked[Number(n)] = 1;
    count++;
  }
  const center = (size - 1) / 2;
  const path = [];
  for (let y = -center; y <= center; ++y) {
    for (let x = -center; x <= center; ++x) {
      const r = Math.max(Math.abs(x), Math.abs(y));
      const back = y === r ? r - x : x === -r ? 3*r - y : y === -r ? 5*r + x : 7*r + y;
      if (marked[(2*r + 1)**2 - back]) path.push("M" + (x+center) + " " + (y+center) + "h1v1h-1z");
    }
  }
  return {
    message: count.toLocaleString("en-US") + " primes through " + (size*size).toLocaleString("en-US"),
    svg: '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ' + size + " " + size +
      '" shape-rendering="crispEdges"><title>Ulam spiral</title><rect width="100%" height="100%" fill="#101825"/>' +
      '<path fill="#5de3ba" d="' + path.join("") + '"/></svg>',
  };
}

self.onmessage = async ({ data }) => {
  try {
    const prime = await ready;
    const show = n => n === null ? "none" : n.toLocaleString("en-US");
    if (data.kind === "spiral") return self.postMessage(spiral(prime, Number(data.size)));
    const n = integer(data.n);
    let message;
    if (data.kind === "check") {
      message = n + (prime.isPrime(n) ? " is prime." : n < 2n ? " is neither prime nor composite." : " is composite.");
    } else if (data.kind === "range") {
      const end = integer(data.end);
      if (end > 4294967295n || n > end || end - n >= 10000000n)
        throw new Error("Use ascending bounds through 4,294,967,295 and at most 10 million integers.");
      message = show(prime.primeCount(n, end)) + " primes, including both bounds.";
    } else if (data.kind === "neighbors") {
      message = "Previous " + show(prime.prevPrime(n)) + "  ·  Next " + show(prime.nextPrime(n));
    } else throw new Error("Unknown query");
    self.postMessage({ message });
  } catch (error) {
    self.postMessage({ error: error.message });
  }
};
