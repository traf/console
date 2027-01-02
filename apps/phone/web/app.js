import { icon, make, text } from "./draw.js";
import { Link, parse } from "./link.js";
import { Panel } from "./panel.js";
import { link as saved, memory } from "./store.js";

const agent = navigator.userAgent;
const isInstalled = navigator.standalone === true || matchMedia("(display-mode: standalone)").matches;
const isPad = /iPad/.test(agent) || (/Macintosh/.test(agent) && navigator.maxTouchPoints > 1);
const kind = /iPhone/.test(agent) ? "iPhone" : isPad ? "iPad" : /Android/.test(agent) ? "Android" : "Browser";
/** There, an app on the Home Screen keeps nothing Safari knows, so it needs a link of its own. */
const isApple = kind === "iPhone" || kind === "iPad";

const badge = make("span", { class: "badge", role: "status" });
const home = make("main", { class: "page" });
const welcome = make("main", { class: "page", id: "welcome" });
document.body.append(
  make("div", { class: "backdrop" }), home, welcome, make("header", {}, icon("logo"), make("h1", {}, "Console"), badge),
);

let link = null;
/** How it was last time, unless another version of this page wrote it. */
let state = memory.get("state");
if (!isState(state)) state = null;
let count = 0;
const taps = new Map();

const panel = new Panel((title, on) => {
  if (link?.state !== "live") return false;
  taps.set(++count, title);
  link.say({ turn: title, on, tap: count });
  return true;
});

const install = make(
  "div", { class: "notice surface" },
  make("span", { class: "detail" }, "To install, tap Share, then Add to Home Screen"),
  make("button", { class: "chip", type: "button", onclick: () => (memory.set("dismissed", true), install.remove()) }, "Hide"),
);
home.append(panel.element);
if (wantsInstall()) home.append(install);

/** Checked before it's drawn or kept: one that can't be drawn would break the page each time it opens. */
function isState(it) {
  const isText = (...all) => all.every((each) => typeof each === "string");
  return Array.isArray(it?.switches) && Array.isArray(it.notices) && isText(...it.notices)
    && it.switches.every((each) => each && isText(each.title, each.detail, each.icon));
}

function wantsInstall() {
  return isApple && !isInstalled && !memory.get("dismissed");
}

function show() {
  const isLinked = link !== null && link.state !== "unknown";
  home.hidden = !isLinked;
  welcome.hidden = isLinked;
  document.body.dataset.live = link?.state === "live";
  text(badge, (isLinked && { connecting: "Connecting", away: "Mac offline" }[link.state]) || "");
  dress(isLinked ? state?.style : undefined);
  if (isLinked && state) panel.show(state);
  if (!isLinked) {
    welcome.replaceChildren(
      make("div", {}, icon("phone"), make("h2", {}, "Link your Mac"), make("p", { class: "detail" }, steps())),
    );
  }
}

/** The theme, appearance and toggle color picked on the Mac. */
function dress(style) {
  const { look, appearance, tint } = style ?? {};
  const root = document.documentElement;
  root.dataset.look = ["mono", "dot"].includes(look) ? look : "glass";
  root.dataset.appearance = ["light", "dark"].includes(appearance) ? appearance : "system";
  const isColor = (text) => /^#[0-9a-f]{6}$/.test(text);
  if (isColor(tint?.light) && isColor(tint.dark)) root.style.setProperty("--tint", `light-dark(${tint.light}, ${tint.dark})`);
  else root.style.removeProperty("--tint");
}

function steps() {
  if (!link) return "On your Mac, open Console and click the code beside Power. Then scan it with your camera";
  if (isApple && isInstalled) return "This phone isn’t linked. Scan a new code, then add it to your Home Screen again";
  if (isApple) return "This page isn’t linked. Open Console from your Home Screen, or scan a new code";
  return "This phone was unlinked. Scan a new code to link it again";
}

/** To a Mac it knows, or to the one a code leads to. */
function connect(to) {
  link = new Link({
    ...to, heard,
    hello: () => ({ hello: kind, installs: wantsInstall() }),
    save: (mac) => saved.save(mac),
    changed(now) {
      if (now !== "live") {
        taps.clear();
        panel.settleAll();
      }
      if (now === "unknown") {
        memory.set("state", (state = null));
        if (spare) return start(spare);
      }
      show();
    },
  });
  show();
}

/** What it came with, for when the link it has isn't known: it was unlinked, or cut off just before that was saved. */
let spare = null;
function start(code) {
  spare = null;
  link?.end();
  connect({ code });
}

function heard({ state: next, done, install: code }) {
  if (isState(next)) {
    memory.set("state", (state = next));
    dress(state.style);
    panel.show(state);
  }
  if (done !== undefined) {
    panel.settle(taps.get(done));
    taps.delete(done);
  }
  // An app on the Home Screen opens at the address this page was loaded from, whatever became of it since. So it's loaded
  // again with a code in it, which the app there can link itself with once.
  if (wantsInstall() && typeof code === "string" && parse(code) && location.hash !== `#${code}`) {
    memory.set("install", code);
    location.replace(`/#${code}`);
  }
}

// A code scanned while the page is open only changes what's after `#`.
addEventListener("hashchange", () => location.reload());

const code = parse(location.hash);
const mac = await saved.load();
// The code for the app on the Home Screen stays in the address for it. Any other goes at once.
const isKept = code && mac && (isInstalled || code === memory.get("install"));
if (code && !isKept) history.replaceState(null, "", "/");
const isNew = code && !isKept && (!mac || confirm("Link this phone to the Mac you scanned?"));
if (isNew) start(code);
else if (mac) connect(mac);
else show();
if (isNew || isKept) spare = code;
document.body.dataset.ready = true;

// The one script loaded by its address, so the page's rules want it named.
const worker = globalThis.trustedTypes?.createPolicy("worker", { createScriptURL: () => "/worker.js" }).createScriptURL("");
navigator.serviceWorker?.register(worker ?? "/worker.js").catch(() => {});
