import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { execFileSync } from "node:child_process";

let result;
globalThis.self = { postMessage: value => result = value };
await import("../zig-out/site/worker.mjs");
async function run(kind, data) {
  result = null;
  await self.onmessage({ data: { kind, ...data } });
  assert(result);
  return result;
}
assert.match((await run("check", { n: String((1n << 127n) - 1n) })).message, /is prime/);
assert.match((await run("check", { n: "0" })).message, /neither/);
assert((await run("check", { n: String(1n << 128n) })).error);
assert.match((await run("range", { n: "1", end: "1000000" })).message, /78,498/);
assert((await run("range", { n: "0", end: "10000000" })).error);
assert.match((await run("neighbors", { n: "1000" })).message, /997.*1,009/);
assert((await run("spiral", { size: 4 })).error);
const { svg } = await run("spiral", { size: 41 });
const cli = execFileSync("zig", ["build", "demo", "-j1", "--", "--ulam", "--size=41", "--svg"], {encoding:"utf8"});
assert.equal(svg.match(/d="M[^"]+"/)[0], cli.match(/d="M[^"]+"/)[0]);
for (const asset of ["index.html", "main.js", "main.wasm", "sources.tar"])
  assert((await readFile("zig-out/site/api/" + asset)).length);
