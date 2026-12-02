const rows = document.getElementById("rows");

const el = (tag, props = {}, ...kids) => {
  const node = Object.assign(document.createElement(tag), props);
  node.append(...kids);
  return node;
};

const section = (title, ...lines) =>
  el("section", {}, el("h2", { textContent: title }), ...lines);

const line = (text, className = "") => el("p", { className, textContent: text });

const work = (w) => {
  const doing = w.doing.map((t) => `#${t.id} ${t.title}`);
  const head = `${w.open} open · ${w.doing.length} doing`;
  return section(
    "work",
    line(doing.length ? `${head} (${doing.join("; ")})` : head),
    ...w.goals.map((g) => line(`goal "${g.title}" ${g.done}/${g.total}`)),
  );
};

const sessions = (list) =>
  section(
    "sessions",
    ...(list.length
      ? list.map((s) => line([s.name, s.state, s.doing && `"${s.doing}"`].filter(Boolean).join("  ")))
      : [line("nobody is working in it", "none")]),
  );

const gate = (g) =>
  section(
    "gate",
    g
      ? line(`#${g.ticket} ${g.result === "ok" ? "green" : g.result || "no result"} · ${g.at}${g.took ? ` · ${g.took.split("\n")[0]}` : ""}`)
      : line("no gate on the board in the last six hours", "none"),
  );

const shown = (items) =>
  section(
    "shown here, newest first",
    ...(items.length
      ? items.map((i) => el("p", {}, el("a", { href: `/show/${i.url}`, textContent: i.name }), ` ${i.mod_time.slice(0, 16).replace("T", " ")}`))
      : [line("Nothing shown yet", "none")]),
  );

const get = async (url, accept) => {
  const r = await fetch(url, { headers: { Accept: accept } });
  if (!r.ok) throw new Error(`${url}: ${r.status}`);
  return r.json();
};

async function draw() {
  const [board, items] = await Promise.all([
    get("/_web/project.json", "application/json").catch((e) => e),
    get("/show/", "application/json").catch(() => []),
  ]);
  const above =
    board instanceof Error
      ? [section("board", line(`The board did not answer: ${board.message}`, "none"))]
      : [work(board.work), sessions(board.sessions), gate(board.gate)];
  rows.replaceChildren(...above, shown(items));
}

draw();
