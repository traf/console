import { icon, make, text } from "./draw.js";

/**
 * Stim's cards, drawn from what the Mac says. They stay in place and change what they show, so nothing jumps, and
 * VoiceOver keeps its place.
 */
export class Panel {
  element = make("div", { class: "content" });
  #grid = make("div", { class: "grid" });
  #cards = new Map();
  #turn;

  /** `turn(title, isOn)` asks the Mac, and says whether it could. */
  constructor(turn) {
    this.#turn = turn;
    this.element.append(this.#grid);
  }

  show({ switches, notices }) {
    const names = switches.map(({ title }) => title);
    for (const [name, view] of this.#cards) {
      if (names.includes(name)) continue;
      view.element.remove();
      this.#cards.delete(name);
    }
    for (const card of switches) {
      if (!this.#cards.has(card.title)) this.#add(card);
      const view = this.#cards.get(card.title);
      view.card = card;
      this.#draw(view);
    }
    this.element.replaceChildren(this.#grid, ...notices.map(notice));
  }

  /** The Mac has done it, or couldn't. What it says now is how it is. */
  settle(title) {
    const view = this.#cards.get(title);
    if (!view) return;
    view.wanted = undefined;
    this.#draw(view);
  }

  settleAll() {
    for (const title of this.#cards.keys()) this.settle(title);
  }

  #add(card) {
    const detail = make("span", { class: "detail" });
    const element = make(
      "button",
      { class: "tile surface", role: "switch", type: "button", onclick: () => this.#tap(view) },
      make("span", { class: "top" }, icon(card.icon), make("span", { class: "switch" }, make("span", { class: "knob" }))),
      make("span", { class: "words" }, make("span", { class: "name" }, card.title), detail),
      make("span", { class: "sheen", "aria-hidden": "true" }),
    );
    const view = { element, detail, card };
    this.#cards.set(card.title, view);
    this.#grid.append(element);
  }

  #draw(view) {
    const { element, detail, card } = view;
    // A tap the Mac hasn't answered yet shows at once, and doesn't flip back meanwhile.
    const isOn = view.wanted ?? card.isOn;
    text(detail, card.detail);
    element.setAttribute("aria-checked", isOn);
    element.setAttribute("aria-busy", card.isBusy || view.wanted !== undefined);
    if (view.isOn === false && isOn) {
      element.classList.remove("sweeping");
      void element.offsetWidth;
      element.classList.add("sweeping");
    }
    view.isOn = isOn;
  }

  #tap(view) {
    if (view.card.isBusy || view.wanted !== undefined) return;
    const isOn = !view.card.isOn;
    if (!this.#turn(view.card.title, isOn)) return;
    view.wanted = isOn;
    this.#draw(view);
  }
}

const notice = (words) =>
  make("div", { class: "notice surface", role: "status" }, icon("exclamation-triangle", "mark"), make("span", { class: "detail" }, words));
