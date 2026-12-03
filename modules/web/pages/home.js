const view = document.getElementById("view");
const detail = document.getElementById("detail");
let services = [];
let now = 0;
let current = null;

const el = (tag, props = {}, ...kids) => {
  const node = Object.assign(document.createElement(tag), props);
  node.append(...kids);
  return node;
};

const link = (name) =>
  `${location.protocol}//${name}.localhost${location.port ? `:${location.port}` : ""}/`;

const hash = (s) => [...s].reduce((h, c) => (Math.imul(h, 31) + c.charCodeAt(0)) >>> 0, 7);

const age = (since) => {
  const m = Math.max(0, Math.floor((now - since) / 60));
  if (m >= 1440) return `${Math.floor(m / 1440)}d ${Math.floor((m % 1440) / 60)}h`;
  if (m >= 60) return `${Math.floor(m / 60)}h ${m % 60}m`;
  return `${m}m`;
};

const what = (s) => s.title || (s.copy_of ? "" : s.state === "project" ? "a project" : "no manifest");

// A copy stands right after the service it copies.
const place = (s) => (s.copy_of ? `${s.copy_of}\u0001${s.name}` : s.name);
const order = (list) =>
  [...list].sort((a, b) => (place(a) < place(b) ? -1 : place(a) > place(b) ? 1 : 0));

const listing = () => location.hash === "#list";

function building(s) {
  const h = hash(s.name);
  const cols = 3 + (h % 4);
  const rows = 5 + ((h >> 3) % 7);
  const tower = el("span", { className: "tower" });
  tower.style.gridTemplateColumns = `repeat(${cols}, 16px)`;
  for (let i = 0; i < cols * rows; i++) {
    tower.append(el("i", { className: hash(s.name + i) % 5 ? "on" : "" }));
  }
  const kids = s.copy_of ? [tower] : [el("span", { className: "roof" }), tower];
  const a = el("a", { className: `b ${s.state}${s.copy_of ? " copy" : ""}`, href: link(s.name) }, ...kids,
    el("span", { className: "name", textContent: [s.icon, s.name].filter(Boolean).join(" ") }));
  a.dataset.name = s.name;
  return a;
}

function row(s) {
  const marks = { answering: "●", silent: "○", erroring: "✕", site: "◆", project: "▫" };
  const tr = el("tr", {},
    el("td", { className: `dot ${s.state}`, textContent: marks[s.state] }),
    el("td", {}, el("a", { href: link(s.name), textContent: s.name })),
    el("td", { className: "what" }, what(s), ...(s.copy_of ? [el("span", { className: "of", textContent: ` copy of ${s.copy_of}` })] : [])),
    el("td", { textContent: s.kind || (s.state === "site" || s.state === "project" ? s.state : "app") }),
    el("td", { textContent: s.state === "answering" || s.state === "erroring" ? age(s.since) : "—" }));
  tr.querySelector("a").dataset.name = s.name;
  return tr;
}

function showDetail(s) {
  if (!s) return detail.replaceChildren();
  const copies = services.filter((c) => c.copy_of === s.name).map((c) => c.name);
  const field = (k, ...v) => el("div", {}, el("div", { className: "k", textContent: k }), ...v);
  const next = el("div", {},
    el("div", {}, el("h2", { textContent: s.name }), el("a", { href: link(s.name), textContent: `${s.name}.localhost` })),
    field("what", what(s)),
    field("state", el("span", { className: `chip ${s.state}`, textContent: s.state }),
      s.state === "silent" || s.state === "project" ? "" : ` ${s.state === "site" ? "built" : "up"} ${age(s.since)}${s.state === "site" ? " ago" : ""}`),
    field(s.copy_of ? "a copy of" : "repo · copies",
      s.copy_of || [s.repo, copies.join(", ")].filter(Boolean).join(" · ") || "—"));
  // #detail is a live region: replacing it with the same text would be read out on every refresh.
  if (next.textContent !== detail.textContent) detail.replaceChildren(...next.childNodes);
}

function render() {
  document.getElementById("other").textContent = listing() ? "skyline" : "list";
  const answering = services.filter((s) => s.state === "answering").length;
  document.getElementById("count").textContent = services.length ? `${answering} of ${services.length} answering` : "";
  if (!services.length) {
    view.replaceChildren(el("p", { className: "empty", textContent: "Nothing named yet: a socket at $XDG_RUNTIME_DIR/web/NAME.sock, or a port in NAME.port, is NAME.localhost." }));
    return showDetail(null);
  }
  const ordered = order(services);
  const hadFocus = !view.firstChild || view.contains(document.activeElement);
  view.replaceChildren(listing()
    ? el("div", { className: "box" }, el("table", {},
        el("tr", {}, ...["", "name", "what", "kind", "up"].map((t) => el("th", { textContent: t }))),
        ...ordered.map(row)))
    : el("div", { className: "city" }, el("span", { className: "moon" }), ...ordered.map(building)));
  const names = ordered.map((s) => s.name);
  if (!names.includes(current)) current = names[0];
  focus(current, hadFocus);
}

function focus(name, take = true) {
  current = name;
  if (take) view.querySelector(`a[data-name="${CSS.escape(name)}"]`)?.focus();
  showDetail(services.find((s) => s.name === name));
}

view.addEventListener("focusin", (e) => e.target.dataset.name && focus(e.target.dataset.name));

document.addEventListener("keydown", (e) => {
  if (e.ctrlKey || e.metaKey || e.altKey) return;
  const names = order(services).map((s) => s.name);
  const step = { ArrowLeft: -1, ArrowUp: -1, h: -1, k: -1, ArrowRight: 1, ArrowDown: 1, j: 1 }[e.key];
  if (step && names.length) {
    e.preventDefault();
    focus(names[(names.indexOf(current) + step + names.length) % names.length]);
  } else if (e.key === "l") {
    location.hash = listing() ? "" : "list";
  }
});

window.addEventListener("hashchange", render);

async function refresh() {
  try {
    const status = await (await fetch("/status.json", { cache: "no-store" })).json();
    now = status.now;
    services = status.services;
  } catch {
    services = [];
  }
  render();
}

refresh();
setInterval(refresh, 5000);
