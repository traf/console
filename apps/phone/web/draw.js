// Text only ever goes in as text, never as markup, wherever it comes from.

/** `make("div", { class: "card", onclick }, ...children)` */
export function make(tag, attributes = {}, ...children) {
  const element = document.createElement(tag);
  for (const [name, value] of Object.entries(attributes)) {
    if (name.startsWith("on")) element.addEventListener(name.slice(2), value);
    else element.setAttribute(name, value);
  }
  element.append(...children);
  return element;
}

export function text(element, value) {
  if (element.textContent !== value) element.textContent = value;
}

/** An icon from `theme.css`, in the color of the text around it. */
export function icon(name, size = "icon") {
  const element = make("span", { class: `art ${size}`, "aria-hidden": "true" });
  element.style.setProperty("--art", `var(--art-${name})`);
  return element;
}
