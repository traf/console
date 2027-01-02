import { DurableObject } from "cloudflare:workers";

const LONGEST = 10 * 60;

/** Where a code on a Mac's screen leads, by a name that only who has the code can work out. Gone when the code is. */
export class Code extends DurableObject {
  async list(room, seconds) {
    const kept = await this.room();
    // Whoever had it first keeps it.
    if (kept && kept !== room) return;
    if (seconds === 0) return this.forget();
    const ends = Date.now() + Math.min(seconds, LONGEST) * 1000;
    await this.ctx.storage.put("kept", { room, ends });
    await this.ctx.storage.setAlarm(ends);
  }

  async room() {
    const kept = await this.ctx.storage.get("kept");
    return kept && kept.ends > Date.now() ? kept.room : null;
  }

  alarm() {
    return this.forget();
  }

  async forget() {
    await this.ctx.storage.deleteAlarm();
    await this.ctx.storage.deleteAll();
  }
}
