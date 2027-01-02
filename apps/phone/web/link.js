import { Session, Unknown, keep, unfold } from "./session.js";

const PING_EVERY = 25_000;
const PONG_WITHIN = 8_000;
const ANSWER_WITHIN = 12_000;
const RETRIES = { least: 500, most: 15_000 };

/** How often the relay may not know a code before it's no good: the Mac can be a moment behind its screen. */
const MOST_MISSES = 3;

/** The code after `#` in the address, which works once. */
export const parse = (fragment) => fragment.match(/^#?([0-9A-HJKMNP-TV-Z]{8})$/)?.[1] ?? null;

/**
 * The line to the Mac, kept for as long as the page is in sight. It says where it stands through `changed`: "connecting",
 * "away" when the Mac isn't there, "live", or "unknown" when the Mac doesn't know this phone.
 * It starts from a room and a secret, or from a code that leads to both.
 */
export class Link {
  #code;
  #search;
  #misses = 0;
  #room;
  #secret;
  #hello;
  #changed;
  #heard;
  #save;
  #socket;
  #session;
  #timers = new Set();
  #pause = RETRIES.least;
  #work = Promise.resolve();
  #isOver = false;
  state = "connecting";

  constructor({ code, room, secret, hello, changed, heard, save }) {
    this.#code = code && unfold(code);
    this.#room = room;
    this.#secret = secret;
    this.#hello = hello;
    this.#changed = changed;
    this.#heard = heard;
    this.#save = save;
    document.addEventListener("visibilitychange", this.#see);
    addEventListener("online", this.#look);
    addEventListener("pagehide", this.#hide);
    this.#look();
  }

  end() {
    this.#isOver = true;
    document.removeEventListener("visibilitychange", this.#see);
    removeEventListener("online", this.#look);
    removeEventListener("pagehide", this.#hide);
    this.#drop();
  }

  say(words) {
    const session = this.#session, socket = this.#socket;
    if (!session) return;
    this.#next(async () => {
      const message = await session.seal(JSON.stringify(words));
      if (socket === this.#socket) socket.send(message);
    });
  }

  /** Connected only while it's looked at, so the Mac isn't kept busy by a phone in a pocket. */
  #look = () => {
    if (document.visibilityState !== "visible") return this.#drop();
    this.#pause = RETRIES.least;
    this.#connect();
  };

  /** It's dropped when it goes out of sight, so one that's there is new: iPhones say they're in sight as they open. */
  #see = () => {
    if (document.visibilityState !== "visible" || !this.#socket) this.#look();
  };

  #hide = () => this.#drop();

  #connect() {
    this.#drop();
    if (this.#isOver) return;
    if (this.#code) return void this.#find();
    const scheme = location.protocol === "https:" ? "wss" : "ws";
    const socket = new WebSocket(`${scheme}://${location.host}/link/${this.#room}`);
    socket.binaryType = "arraybuffer";
    this.#socket = socket;
    socket.onopen = () => socket === this.#socket && this.#ping(socket);
    socket.onmessage = ({ data }) => socket === this.#socket && this.#hear(data, socket);
    socket.onclose = () => socket === this.#socket && this.#retry();
    this.#later(ANSWER_WITHIN, () => socket.readyState !== WebSocket.OPEN && this.#retry());
  }

  /** Asks the relay where the code leads. It's only told the code's name. */
  async #find() {
    const search = (this.#search = {});
    try {
      const { name, secret } = await this.#code;
      if (search !== this.#search) return;
      const answer = await fetch(`/code/${name}`, { cache: "no-store", signal: AbortSignal.timeout(ANSWER_WITHIN) });
      const room = answer.ok ? await answer.text() : "";
      if (search !== this.#search) return;
      if (/^[0-9a-f]{32}$/.test(room)) {
        this.#code = null;
        this.#room = room;
        this.#secret = secret;
        return this.#connect();
      }
      // It doesn't come back, so there's no use in asking on.
      if (answer.status === 404 && ++this.#misses >= MOST_MISSES) return this.#become("unknown");
    } catch {
      // No connection. It tries again.
    }
    if (search === this.#search) this.#retry();
  }

  #retry() {
    this.#drop();
    this.#become(this.state === "unknown" ? "unknown" : "connecting");
    this.#later(this.#pause * (0.5 + Math.random() / 2), () => this.#connect());
    this.#pause = Math.min(this.#pause * 2, RETRIES.most);
  }

  #drop() {
    for (const timer of this.#timers) clearTimeout(timer);
    this.#timers.clear();
    const socket = this.#socket;
    this.#socket = this.#session = this.#search = null;
    this.#work = Promise.resolve();
    if (this.state === "live") this.#become("connecting");
    socket?.close();
  }

  #later(time, work) {
    const timer = setTimeout(() => {
      this.#timers.delete(timer);
      work();
    }, time);
    this.#timers.add(timer);
    return timer;
  }

  #become(state) {
    if (state === this.state) return;
    this.state = state;
    this.#changed(state);
  }

  /** One thing at a time, in order. Anything that isn't right drops the line, and it starts over. */
  #next(work) {
    const socket = this.#socket;
    this.#work = this.#work
      .then(() => (socket === this.#socket ? work() : null))
      .catch((error) => {
        if (socket !== this.#socket) return;
        if (error instanceof Unknown) this.#become("unknown");
        this.#retry();
      });
  }

  #hear(data, socket) {
    // The relay's own words are text. They only say whether the Mac is there: nothing it says is trusted further.
    if (data === "here") return this.#greet(socket);
    if (data === "away") {
      this.#session = null;
      return this.#become("away");
    }
    if (data === "pong") return this.#pong?.();
    if (typeof data === "string") return;
    const session = this.#session;
    if (session) this.#next(() => this.#read(session, new Uint8Array(data)));
  }

  #greet(socket) {
    const session = new Session(this.#secret);
    session.isMet = false;
    this.#session = null;
    if (this.state !== "unknown") this.#become("connecting");
    this.#next(async () => {
      const hello = await session.hello();
      if (socket !== this.#socket) return;
      this.#session = session;
      socket.send(hello);
      this.#later(ANSWER_WITHIN, () => this.#session === session && this.state !== "live" && this.#retry());
    });
  }

  async #read(session, bytes) {
    if (session !== this.#session) return;
    if (!session.isMet) {
      await session.meet(bytes);
      session.isMet = true;
      return this.say(this.#hello());
    }
    const words = JSON.parse(await session.open(bytes));
    if (words.key) {
      // The code got it in. From now on it has a secret of its own.
      const secret = await keep(Uint8Array.from(atob(words.key), (letter) => letter.charCodeAt(0)));
      await this.#save({ room: this.#room, secret });
      this.#secret = secret;
      return this.say({ saved: true });
    }
    this.#pause = RETRIES.least;
    this.#heard(words);
    this.#become("live");
  }

  #pong;

  /** A line can be dead without saying so, such as after a change of network. */
  #ping(socket) {
    this.#later(PING_EVERY, () => {
      const timeout = this.#later(PONG_WITHIN, () => this.#retry());
      this.#pong = () => {
        clearTimeout(timeout);
        this.#timers.delete(timeout);
        this.#pong = null;
        this.#ping(socket);
      };
      socket.send("ping");
    });
  }
}
