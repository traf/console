// The phone's side of `Session.swift`: one conversation with the Mac, encrypted end to end. The two must match to the
// byte, which `test/vectors.json` holds both to.

const VERSION = "console link 1";
const UNKNOWN = 0, HELLO = 1, ANSWER = 2, SEALED = 3;
const KEY_LENGTH = 65;

const encode = (text) => new TextEncoder().encode(text);

export function join(...parts) {
  const all = new Uint8Array(parts.reduce((length, part) => length + part.length, 0));
  let at = 0;
  for (const part of parts) {
    all.set(part, at);
    at += part.length;
  }
  return all;
}

/** A secret the browser can use but never gives back, not even to this page. */
export const keep = (bytes) =>
  crypto.subtle.importKey("raw", bytes, { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);

/** What a code stands for, as in `Code.swift`: the name the relay knows it by, and a secret. Slow, so it can't be guessed. */
export async function unfold(code) {
  const key = await crypto.subtle.importKey("raw", encode(code), "PBKDF2", false, ["deriveBits"]);
  const slowly = { name: "PBKDF2", hash: "SHA-512", salt: encode("console code 1"), iterations: 500_000 };
  const bytes = new Uint8Array(await crypto.subtle.deriveBits(slowly, key, 512));
  const name = Array.from(bytes.slice(0, 16), (byte) => byte.toString(16).padStart(2, "0")).join("");
  return { name, secret: await keep(bytes.slice(32)) };
}

const sign = async (secret, data) => new Uint8Array(await crypto.subtle.sign("HMAC", secret, data));

/** The Mac doesn't know this phone, or no longer does. */
export class Unknown extends Error {}

export class Session {
  #secret;
  #pair;
  #hello;
  #incoming;
  #outgoing;
  #received = 0n;
  #sent = 0n;

  constructor(secret) {
    this.#secret = secret;
  }

  /** The first message. `pair` is only given by tests. */
  async hello(pair) {
    this.#pair = pair ?? (await crypto.subtle.generateKey({ name: "ECDH", namedCurve: "P-256" }, false, ["deriveBits"]));
    const name = (await sign(this.#secret, encode(`${VERSION} name`))).slice(0, 16);
    const key = new Uint8Array(await crypto.subtle.exportKey("raw", this.#pair.publicKey));
    this.#hello = join([HELLO], name, key);
    return this.#hello;
  }

  /** Works out the keys from the Mac's answer. That it's the Mac is proven by the first message that opens. */
  async meet(answer) {
    if (answer.length === 1 && answer[0] === UNKNOWN) throw new Unknown();
    if (answer.length !== 1 + KEY_LENGTH || answer[0] !== ANSWER) throw new Error("Not an answer");
    const theirs = await crypto.subtle.importKey(
      "raw", answer.slice(1), { name: "ECDH", namedCurve: "P-256" }, false, [],
    );
    const shared = await crypto.subtle.deriveBits({ name: "ECDH", public: theirs }, this.#pair.privateKey, 256);
    const bits = await crypto.subtle.deriveBits(
      {
        name: "HKDF",
        hash: "SHA-256",
        salt: await sign(this.#secret, join(encode(VERSION), this.#hello, answer)),
        info: encode(`${VERSION} keys`),
      },
      await crypto.subtle.importKey("raw", shared, "HKDF", false, ["deriveBits"]),
      512,
    );
    const key = (from, use) => crypto.subtle.importKey("raw", bits.slice(from, from + 32), "AES-GCM", false, [use]);
    this.#outgoing = await key(0, "encrypt");
    this.#incoming = await key(32, "decrypt");
    this.#pair = null;
  }

  /** Each message has to be sealed before the next is, and opened in the order it came. */
  async seal(text) {
    const iv = nonce(this.#sent++);
    return join([SEALED], new Uint8Array(await crypto.subtle.encrypt({ name: "AES-GCM", iv }, this.#outgoing, encode(text))));
  }

  async open(message) {
    if (message[0] !== SEALED) throw new Error("Not sealed");
    const iv = nonce(this.#received);
    const text = await crypto.subtle.decrypt({ name: "AES-GCM", iv }, this.#incoming, message.slice(1));
    this.#received++;
    return new TextDecoder().decode(text);
  }
}

/** Counts up and is never sent, so a message only opens in its own place. */
function nonce(count) {
  const bytes = new Uint8Array(12);
  new DataView(bytes.buffer).setBigUint64(4, count);
  return bytes;
}
