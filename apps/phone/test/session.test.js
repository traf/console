import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { test } from "node:test";
import { parse } from "../web/link.js";
import { Session, Unknown, keep, unfold } from "../web/session.js";

// One whole conversation with made-up keys, which `PhoneTests.swift` checks too: if either side changes, both notice.
const FILE = new URL("vectors.json", import.meta.url);
const hex = (bytes) => Buffer.from(bytes).toString("hex");
const bytes = (text) => new Uint8Array(Buffer.from(text, "hex"));
const P256 = { name: "ECDH", namedCurve: "P-256" };

async function pair({ d, x, y }) {
  const jwk = { kty: "EC", crv: "P-256", x, y, ext: true };
  return {
    privateKey: await crypto.subtle.importKey("jwk", { ...jwk, d }, P256, false, ["deriveBits"]),
    publicKey: await crypto.subtle.importKey("jwk", jwk, P256, true, []),
  };
}

const vectors = JSON.parse(await readFile(FILE, "utf8"));

async function phone() {
  const session = new Session(await keep(bytes(vectors.secret)));
  const hello = await session.hello(await pair(vectors.phone));
  await session.meet(bytes(vectors.answer));
  return { session, hello };
}

test("says exactly what the Mac expects", async () => {
  const { session, hello } = await phone();
  assert.equal(hex(hello), vectors.hello);
  for (const { text, sealed } of vectors.toMac) assert.equal(hex(await session.seal(text)), sealed);
});

test("understands the Mac", async () => {
  const { session } = await phone();
  for (const { text, sealed } of vectors.toPhone) assert.equal(await session.open(bytes(sealed)), text);
});

test("a message only opens once, in order and unchanged", async () => {
  const [first, second] = vectors.toPhone.map(({ sealed }) => bytes(sealed));
  await assert.rejects((await phone()).session.open(second));
  const { session } = await phone();
  await session.open(first);
  await assert.rejects(session.open(first));
  for (const at of [0, 1, second.length - 1]) {
    const changed = second.slice();
    changed[at] ^= 1;
    await assert.rejects(session.open(changed));
  }
  assert.equal(await session.open(second), vectors.toPhone[1].text);
});

test("an answer that isn't the Mac's opens nothing", async () => {
  const session = new Session(await keep(crypto.getRandomValues(new Uint8Array(32))));
  await session.hello();
  await session.meet(bytes(vectors.answer));
  await assert.rejects(session.open(bytes(vectors.toPhone[0].sealed)));
});

test("a Mac that doesn't know the phone says so", async () => {
  const session = new Session(await keep(bytes(vectors.secret)));
  await session.hello();
  await assert.rejects(session.meet(new Uint8Array([0])), Unknown);
  await assert.rejects(session.meet(new Uint8Array([2, 1])));
});

test("a secret can't be read back", async () => {
  const secret = await keep(bytes(vectors.secret));
  await assert.rejects(crypto.subtle.exportKey("raw", secret));
});

test("a code stands for what the Mac says it does", async () => {
  const { name, secret } = await unfold(vectors.code.text);
  assert.equal(name, vectors.code.name);
  const own = await pair(vectors.phone);
  const expected = await new Session(await keep(bytes(vectors.code.secret))).hello(own);
  assert.deepEqual(await new Session(secret).hello(own), expected);
});

test("only a whole code is one", () => {
  assert.equal(parse("#K7M4QX9B"), "K7M4QX9B");
  for (const wrong of ["", "#", "#K7M4QX9", "#K7M4QX9BB", "#K7M4QX9O", "#k7m4qx9b", "#K7M4/X9B", `#${"a".repeat(64)}`]) {
    assert.equal(parse(wrong), null);
  }
});
