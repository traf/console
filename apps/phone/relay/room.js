import { DurableObject } from "cloudflare:workers";

// The first byte of what goes to and from the Mac, then which phone it's about, in four bytes.
const OPENED = 1, DATA = 2, CLOSED = 3;
// From the Mac: how many seconds a code leads here, in those four bytes, then the code's name.
const LISTED = 4, NAME = 16;
// And that a phone is linked, which only the Mac can tell.
const KNOWN = 5;
const HEAD = 5;

const MOST_PHONES = 8;
const LARGEST = { mac: 16 * 1024, phone: 4 * 1024 };
/** In ten seconds. A phone sends a few words per tap, and a Mac tells each phone what changed. More isn't either. */
const BUSIEST = { mac: 600, phone: 60, codes: 12 }, WINDOW = 10_000;

/**
 * One Mac and its phones. It passes bytes between them and keeps none: it can't read them, change them unnoticed, or
 * pretend to be either. The worst it could do is nothing.
 *
 * Phones hear "here" and "away" as the Mac comes and goes. It sleeps between messages, with everyone still connected.
 */
export class Room extends DurableObject {
  counts = new Map();

  constructor(ctx, env) {
    super(ctx, env);
    ctx.setWebSocketAutoResponse(new WebSocketRequestResponsePair("ping", "pong"));
  }

  fetch(request) {
    const { hostname, pathname } = new URL(request.url);
    const role = pathname.slice(1);
    const [client, socket] = Object.values(new WebSocketPair());
    if (role === "mac") this.joinMac(socket, hostname);
    else this.joinPhone(socket);
    return new Response(null, { status: 101, webSocket: client });
  }

  joinMac(socket, room) {
    // The one it had is gone, or about to be.
    for (const old of this.open("mac")) this.close(old, 4000, "Replaced");
    this.ctx.acceptWebSocket(socket, ["mac"]);
    socket.serializeAttachment({ role: "mac", room });
    for (const phone of this.open("phone")) {
      // From here on it's a new conversation, which only its number tells apart from the last.
      const id = number();
      phone.serializeAttachment({ ...phone.deserializeAttachment(), id });
      this.send(socket, frame(OPENED, id));
      this.send(phone, "here");
    }
  }

  joinPhone(socket) {
    // Strangers make room before linked phones do, then whoever has been here longest.
    const rank = (phone) => phone.deserializeAttachment();
    const phones = this.open("phone").sort((a, b) => !!rank(a).known - !!rank(b).known || rank(a).at - rank(b).at);
    for (const old of phones.slice(0, Math.max(0, phones.length - MOST_PHONES + 1))) this.leave(old, 4001, "Too many");
    const id = number();
    this.ctx.acceptWebSocket(socket, ["phone"]);
    socket.serializeAttachment({ role: "phone", id, at: Date.now() });
    const mac = this.mac();
    if (mac) this.send(mac, frame(OPENED, id));
    this.send(socket, mac ? "here" : "away");
  }

  webSocketMessage(socket, message) {
    const { role, id, room } = socket.deserializeAttachment();
    // Everything but the pings answered above is encrypted, so never text.
    if (typeof message === "string" || message.byteLength > LARGEST[role]) return this.leave(socket, 1009, "Refused");
    if (this.isFlooding(id ?? "mac", BUSIEST[role])) return this.leave(socket, 1008, "Too fast");
    if (role === "mac") return this.fromMac(message, room);
    const mac = this.mac();
    if (mac) this.send(mac, frame(DATA, id, message));
  }

  fromMac(message, room) {
    if (message.byteLength < HEAD) return;
    const view = new DataView(message);
    const id = view.getUint32(1);
    if (view.getUint8(0) === LISTED) {
      if (message.byteLength !== HEAD + NAME || this.isFlooding("codes", BUSIEST.codes)) return;
      const name = Array.from(new Uint8Array(message, HEAD), (byte) => byte.toString(16).padStart(2, "0")).join("");
      return this.env.CODES.getByName(name).list(room, id);
    }
    const phone = this.open("phone").find((each) => each.deserializeAttachment().id === id);
    if (!phone) return;
    if (view.getUint8(0) === DATA) this.send(phone, message.slice(HEAD));
    if (view.getUint8(0) === KNOWN) phone.serializeAttachment({ ...phone.deserializeAttachment(), known: true });
    if (view.getUint8(0) === CLOSED) this.close(phone, 4002, "Done");
  }

  webSocketClose(socket) {
    this.left(socket);
  }

  webSocketError(socket) {
    this.left(socket);
  }

  left(socket) {
    const { role, id } = socket.deserializeAttachment();
    if (role === "phone") {
      this.counts.delete(id);
      const mac = this.mac();
      if (mac) this.send(mac, frame(CLOSED, id));
    } else if (!this.open("mac").some((other) => other !== socket)) {
      for (const phone of this.open("phone")) this.send(phone, "away");
    }
  }

  leave(socket, code, reason) {
    this.left(socket);
    this.close(socket, code, reason);
  }

  isFlooding(id, most) {
    const now = Date.now();
    const count = this.counts.get(id);
    if (!count || now - count.since > WINDOW) return this.counts.set(id, { since: now, sent: 1 }), false;
    return ++count.sent > most;
  }

  mac() {
    return this.open("mac")[0];
  }

  open(role) {
    return this.ctx.getWebSockets(role).filter((socket) => socket.readyState === WebSocket.OPEN);
  }

  send(socket, message) {
    try {
      socket.send(message);
    } catch {
      // It has just gone, which `left` hears about.
    }
  }

  close(socket, code, reason) {
    try {
      socket.close(code, reason);
    } catch {
      // Closed already.
    }
  }
}

const number = () => crypto.getRandomValues(new Uint32Array(1))[0];

function frame(kind, id, data = new ArrayBuffer(0)) {
  const bytes = new Uint8Array(HEAD + data.byteLength);
  bytes[0] = kind;
  new DataView(bytes.buffer).setUint32(1, id);
  bytes.set(new Uint8Array(data), HEAD);
  return bytes;
}
