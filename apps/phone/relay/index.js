import { Code } from "./code.js";
import { Room } from "./room.js";

export { Code, Room };

const ROOM = /^\/link\/([0-9a-f]{32})$/;
const CODE = /^\/code\/([0-9a-f]{32})$/;
const SECRET = /^Bearer ([0-9a-f]{64})$/;

/** Serves the web app, and joins a phone to its Mac. What they say is encrypted before it gets here. */
export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    const code = url.pathname.match(CODE)?.[1];
    if (code) return lead(request, env, code);
    const room = url.pathname.match(ROOM)?.[1];
    if (!room) return page(request, env, url);

    if (request.headers.get("Upgrade")?.toLowerCase() !== "websocket") return refuse(426);
    const authorization = request.headers.get("Authorization");
    if (authorization !== null) {
      // A room is named after its Mac's secret, so nobody else can take the Mac's place, not even a linked phone.
      const secret = authorization.match(SECRET)?.[1];
      if (!secret || (await name(secret)) !== room) return refuse(403);
    } else if (request.headers.get("Origin") !== url.origin) {
      return refuse(403);
    }
    // Counted last, so another site open on the same network can't use up the tries.
    if (!(await env.KNOCKS.limit({ key: caller(request) })).success) return refuse(429);
    return env.ROOMS.getByName(room).fetch(
      new Request(`https://${room}/${authorization === null ? "phone" : "mac"}`, { headers: { Upgrade: "websocket" } }),
    );
  },
};

const refuse = (status) => new Response(null, { status, headers: { "Cache-Control": "no-store" } });

/** Which room a code leads to, for a phone that scanned it. Few tries each, as a code is short. */
async function lead(request, env, code) {
  if (request.method !== "GET") return refuse(405);
  if ((request.headers.get("Sec-Fetch-Site") ?? "same-origin") !== "same-origin") return refuse(403);
  if (!(await env.GUESSES.limit({ key: caller(request) })).success) return refuse(429);
  const room = await env.CODES.getByName(code).room();
  return room
    ? new Response(room, { headers: { "Cache-Control": "no-store", "Cross-Origin-Resource-Policy": "same-origin" } })
    : refuse(404);
}

/** Who's calling, for the limits. One IPv6 connection comes with more addresses than could ever be counted, all in one /64. */
export function caller(request) {
  const address = request.headers.get("CF-Connecting-IP") ?? "";
  if (!address.includes(":")) return address;
  const [start, end] = address.split("::");
  const groups = start.split(":");
  if (end !== undefined) groups.push(...Array(8).fill("0"));
  return groups.slice(0, 4).map((group) => group.replace(/^0+(?=.)/, "") || "0").join(":");
}

/** The first half of the secret's SHA-256. */
async function name(secret) {
  const bytes = Uint8Array.from(secret.match(/../g), (pair) => parseInt(pair, 16));
  const hash = new Uint8Array(await crypto.subtle.digest("SHA-256", bytes));
  return Array.from(hash.slice(0, 16), (byte) => byte.toString(16).padStart(2, "0")).join("");
}

async function page(request, env, url) {
  if (request.method !== "GET" && request.method !== "HEAD") return refuse(405);
  const found = await env.PAGES.fetch(request);
  const response = new Response(found.body, found);
  const socket = `${url.protocol === "https:" ? "wss" : "ws"}://${url.host}`;
  const headers = {
    // Only this site's own files run, and they can only talk to this relay.
    "Content-Security-Policy": [
      "default-src 'none'",
      "script-src 'self'",
      "style-src 'self'",
      "font-src 'self'",
      "img-src 'self' data:",
      `connect-src 'self' ${socket}`,
      "manifest-src 'self'",
      "worker-src 'self'",
      "base-uri 'none'",
      "form-action 'none'",
      "frame-ancestors 'none'",
      "require-trusted-types-for 'script'",
      "trusted-types worker",
    ].join("; "),
    "Strict-Transport-Security": "max-age=63072000",
    "X-Content-Type-Options": "nosniff",
    "X-Frame-Options": "DENY",
    "Referrer-Policy": "no-referrer",
    "Cross-Origin-Opener-Policy": "same-origin",
    "Cross-Origin-Resource-Policy": "same-origin",
    "Permissions-Policy": "camera=(), microphone=(), geolocation=(), usb=(), bluetooth=(), payment=()",
    "X-Robots-Tag": "noindex",
    // Always the latest: a fix reaches every phone the next time it opens.
    "Cache-Control": url.pathname.startsWith("/fonts/") ? "public, max-age=86400" : "no-cache",
  };
  for (const [key, value] of Object.entries(headers)) response.headers.set(key, value);
  return response;
}
