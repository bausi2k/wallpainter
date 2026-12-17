// Viewer logic tests without a browser: the definitions of assets/index.html run in a vm with two stubs.
// Usage: node tests/viewer-test.js [path/to/index.html]
const fs = require("fs");
const path = require("path");
const vm = require("vm");

const file = process.argv[2] || path.join(__dirname, "..", "skills", "wallpainter", "assets", "index.html");
const html = fs.readFileSync(file, "utf8");
const script = html.match(/<script>([\s\S]*)<\/script>/)[1];
const definitions = script.slice(0, script.indexOf('document.addEventListener("click"'));

const any = () => new Proxy(function () {}, { get: (_t, key) => (key === Symbol.toPrimitive ? () => "" : any()), set: () => true, apply: () => any() });
const sandbox = {
  document: { getElementById: any, addEventListener() {}, documentElement: any(), createElement: any, head: any(), body: any() },
  window: { scrollY: 0, scrollTo() {}, addEventListener() {} },
  setInterval() {},
  matchMedia: () => ({ matches: false, addEventListener() {} }),
  localStorage: { getItem: () => null, setItem() {} },
  location: { hash: "" },
  console,
};
vm.createContext(sandbox);
vm.runInContext(`${definitions}
globalThis.api = { fold, renderCommands: typeof renderCommands === "function" ? renderCommands : null, renderRoutines: typeof renderRoutines === "function" ? renderRoutines : null, renderOverview, treeNodes, renderTabs, fmtWhen: typeof fmtWhen === "function" ? fmtWhen : null, renderTree, renderNext, renderItem, renderTopic, renderAsk, markBlock: typeof markBlock === "function" ? markBlock : null, blockKey: typeof blockKey === "function" ? blockKey : null, md, searchBoard: typeof searchBoard === "function" ? searchBoard : null, modelItem: (id) => model.items.get(id), setHideDone: (v) => { hideDone = v; }, setModel: (m) => { model = m; lastKey = "x"; } };`, sandbox);
const api = sandbox.api;

let fails = 0;
const check = (name, fn) => {
  let ok = false;
  try { ok = fn() === true; } catch (err) { ok = false; console.log("  " + err.message); }
  console.log((ok ? "PASS " : "FAIL ") + name);
  if (!ok) fails++;
};
const board = (lang, ...events) => {
  const m = api.fold([{ t: "board", title: "x", lang }, { t: "topic", id: "T1", title: "root", close: "aaaa", qa: "bbbb" }, ...events]);
  api.setModel(m);
  return m;
};

check("fold keeps routines by key", () => {
  const m = board("de", { t: "routine", k: "pr", md: "PRs holen" }, { t: "routine", k: "jira", md: "Jira prüfen" });
  return [...m.routines.keys()].join() === "pr,jira";
});
check("routine-del removes a routine", () => {
  const m = board("de", { t: "routine", k: "pr", md: "a" }, { t: "routine-del", k: "pr" });
  return m.routines.size === 0;
});
check("a routine with the same key replaces the old text", () => {
  const m = board("de", { t: "routine", k: "pr", md: "alt" }, { t: "routine", k: "pr", md: "neu" });
  return m.routines.size === 1 && m.routines.get("pr").md === "neu";
});
check("renderRoutines exists", () => typeof api.renderRoutines === "function");
check("the built-in update routine comes first", () => {
  board("de", { t: "routine", k: "pr", md: "PRs holen" });
  const out = api.renderRoutines();
  return out.indexOf('data-copy="rt up"') > -1 && out.indexOf('data-copy="rt up"') < out.indexOf('data-copy="rt pr"');
});
check("a user routine shows its text and a copy button for its key", () => {
  board("de", { t: "routine", k: "pr", md: "PRs holen" });
  const out = api.renderRoutines();
  return out.includes("PRs holen") && out.includes('data-copy="rt pr"');
});
check("a deleted routine disappears, the built-in one stays", () => {
  board("de", { t: "routine", k: "pr", md: "x" }, { t: "routine-del", k: "pr" });
  const out = api.renderRoutines();
  return !out.includes("rt pr") && out.includes("rt up");
});
check("the built-in routine cannot be deleted by routine-del", () => {
  board("de", { t: "routine-del", k: "up" });
  return api.renderRoutines().includes('data-copy="rt up"');
});
check("routine text is escaped", () => {
  board("de", { t: "routine", k: "x", md: "<script>alert(1)</script>" });
  const out = api.renderRoutines();
  return !out.includes("<script>") && out.includes("&lt;script&gt;");
});
check("the add-routine hint shows its key placeholder as text, not as a tag", () => {
  board("de");
  return api.renderRoutines().includes("rt &lt;Stichwort&gt; - …");
});
check("renderCommands exists", () => typeof api.renderCommands === "function");
check("commands list wp help, wp show, kom, zu and rt", () => {
  board("de");
  const out = api.renderCommands();
  return ["wp help", "wp show", "kom - ", "zu S", "rt <", "wp version", "neu - "].every((s) => out.includes(esc(s)));
});
check("English boards use the English keywords", () => {
  board("en");
  const out = api.renderCommands();
  return out.includes("new - ") && out.includes("com - ") && out.includes("to S") && !out.includes("kom - ");
});
check("German boards get German descriptions", () => {
  board("de");
  return /Thema/.test(api.renderCommands());
});
check("the overview shows both cards", () => {
  board("de");
  const out = api.renderOverview();
  return out.includes('id="commands"') && out.includes('id="routines"');
});

// --- hide finished topics (default on) ---
const topic = (id, title, from) => ({ t: "topic", id, title, close: id.toLowerCase().padEnd(4, "0"), qa: id.toLowerCase().padEnd(4, "1"), ...(from ? { from } : {}) });
const done = (id) => ({ t: "status", in: id, s: "done" });
const refs = () => api.treeNodes().map((n) => n.ref).join();

check("finished topics are hidden in the tree by default", () => {
  board("de", topic("T2", "a", "T1"), topic("T3", "b", "T1"), done("T2"));
  api.setHideDone(true);
  return refs() === "T1,T3";
});
check("with the toggle off every topic is shown", () => {
  board("de", topic("T2", "a", "T1"), topic("T3", "b", "T1"), done("T2"));
  api.setHideDone(false);
  return refs() === "T1,T2,T3";
});
check("a finished topic with an open sub-topic stays visible", () => {
  board("de", topic("T2", "a", "T1"), topic("T4", "c", "T2"), done("T2"));
  api.setHideDone(true);
  return refs() === "T1,T2,T4";
});
check("a finished topic whose sub-topics are all finished is hidden with them", () => {
  board("de", topic("T2", "a", "T1"), topic("T4", "c", "T2"), done("T4"), done("T2"));
  api.setHideDone(true);
  return refs() === "T1";
});
check("dropped topics count as finished", () => {
  board("de", topic("T2", "a", "T1"), { t: "status", in: "T2", s: "dropped" });
  api.setHideDone(true);
  return refs() === "T1";
});
check("a finished topic has no tab unless it is the current one", () => {
  board("de", topic("T2", "a", "T1"), done("T2"));
  api.setHideDone(true);
  return !api.renderTabs("overview").includes("#T2") && api.renderTabs("T2").includes("#T2");
});
check("with the toggle off finished topics keep their tabs", () => {
  board("de", topic("T2", "a", "T1"), done("T2"));
  api.setHideDone(false);
  return api.renderTabs("overview").includes("#T2");
});
check("the overview counts finished topics with a show button (German)", () => {
  board("de", topic("T2", "a", "T1"), topic("T3", "b", "T1"), done("T2"), done("T3"));
  api.setHideDone(true);
  const out = api.renderOverview();
  return out.includes("2 erledigt") && out.includes("anzeigen") && out.includes("data-toggle-done");
});
check("the button offers to hide again when finished topics are shown", () => {
  board("de", topic("T2", "a", "T1"), done("T2"));
  api.setHideDone(false);
  return api.renderOverview().includes("ausblenden");
});
check("English boards say done and show", () => {
  board("en", topic("T2", "a", "T1"), done("T2"));
  api.setHideDone(true);
  const out = api.renderOverview();
  return out.includes("1 done") && out.includes("show");
});
check("no finished topics: no toggle line", () => {
  board("de", topic("T2", "a", "T1"));
  api.setHideDone(true);
  return !api.renderOverview().includes("data-toggle-done");
});

// --- timestamps ---
const at = (h, m) => `2026-12-01T${String(h).padStart(2, "0")}:${String(m).padStart(2, "0")}:00Z`;
check("fmtWhen exists and ignores a missing or broken ts", () => typeof api.fmtWhen === "function" && api.fmtWhen() === "" && api.fmtWhen("nope") === "");
check("fmtWhen shows a short local time for a valid ts", () => /\d{1,2}:\d{2}/.test(api.fmtWhen(at(5, 42))));
check("a topic's last update is the newest ts of its events", () => {
  const m = board("de", topic("T2", "a", "T1"), { t: "step", id: "S1", in: "T2", kind: "note", md: "x", ts: at(5, 10) }, { t: "step", id: "S2", in: "T2", kind: "note", md: "y", ts: at(7, 30) });
  return m.topics.get("T2").upd === at(7, 30);
});
check("an answer and a patch count as an update of their topic", () => {
  const m = board("de", topic("T2", "a", "T1"), { t: "ask", id: "D1", in: "T2", q: "?", opts: [], ts: at(5, 0) }, { t: "step", id: "S1", in: "T2", kind: "note", md: "x", ts: at(5, 5) },
    { t: "answer", d: "D1", c: "aaaa", ts: at(8, 0) }, { t: "patch", id: "S1", md: "z", ts: at(9, 0) });
  return m.topics.get("T2").upd === at(9, 0);
});
check("events without ts leave the update empty", () => {
  const m = board("de", topic("T2", "a", "T1"), { t: "step", id: "S1", in: "T2", kind: "note", md: "x" });
  return !m.topics.get("T2").upd;
});
check("a topic node in the tree shows its last update", () => {
  board("de", topic("T2", "a", "T1"), { t: "step", id: "S1", in: "T2", kind: "note", md: "x", ts: at(5, 42) });
  return api.renderTree().includes('class="when"');
});
check("a topic without ts shows no time", () => {
  board("de", topic("T2", "a", "T1"));
  return !api.renderTree().includes('class="when"');
});
check("a step card shows its own time", () => {
  const m = board("de", topic("T2", "a", "T1"), { t: "step", id: "S1", in: "T2", kind: "note", md: "x", ts: at(5, 42) });
  return api.renderItem(m.items.get("S1")).includes('class="when"');
});
check("the Next list shows the topic's last update", () => {
  const m = board("de", topic("T2", "a", "T1"), { t: "step", id: "S1", in: "T2", kind: "note", md: "x", ts: at(5, 42) }, { t: "next", items: [{ ref: "T2", why: "warten" }] });
  return api.renderNext().includes('class="when"');
});

check("a fenced code block gets a copy button holding the raw text", () => {
  const html = api.md("```sh\ngit status & <x>\nls\n```");
  return html.includes('class="code copy-block"') && html.includes('data-copy="git status &amp; &lt;x&gt;\nls"');
});
check("every code block is wrapped so the button can sit in its corner", () => {
  return api.md("```\na\n```").startsWith('<div class="codewrap">');
});

check("fold: the open-topic limit defaults to 5", () => board("de").limit === 5);
check("fold: a board event can raise the limit to 25", () => board("de", { t: "board", limit: 25 }).limit === 25);
check("fold: a limit above 25 or below 1 is ignored", () => {
  return board("de", { t: "board", limit: 99 }).limit === 5 && board("de", { t: "board", limit: 0 }).limit === 5;
});
check("fold: a later board event keeps the limit when it sets only the title", () => {
  return board("de", { t: "board", limit: 12 }, { t: "board", title: "neu" }).limit === 12;
});
check("the Commands card lists wp update", () => { board("de"); return api.renderCommands().includes("wp update"); });
check("the Commands card lists wp limit", () => { board("de"); return api.renderCommands().includes("wp limit"); });

check("the header has a version tag filled from data-wp-version", () => {
  return html.includes('id="ver"') && /byId\("ver"\)\.textContent = "v" \+ document\.documentElement\.dataset\.wpVersion/.test(script);
});
check("the version in the html tag equals the skill version in SKILL.md", () => {
  const skill = fs.readFileSync(path.join(__dirname, "..", "skills", "wallpainter", "SKILL.md"), "utf8");
  return html.match(/data-wp-version="([^"]+)"/)[1] === skill.match(/Skill version: ([0-9.]+)/)[1];
});

// --- board search ---
const searchBoardFixture = () => board("de",
  { t: "topic", id: "T2", title: "Login Maske", from: "T1", close: "c0de", qa: "a1b2" },
  { t: "step", id: "S5", in: "T2", kind: "note", title: "Passwort Regeln", md: "x" },
  { t: "ask", id: "D3", in: "T2", q: "Welche Hashfunktion?", opts: [{ c: "beef", h: "bcrypt" }, { c: "f00d", h: "argon2" }], own: "9abc" },
  { t: "status", in: "T2", s: "done", by: "c0de" });
const hits = (q) => api.searchBoard(q).map((h) => `${h.kind}:${h.ref}`).join();
check("searchBoard exists", () => typeof api.searchBoard === "function");
check("search finds a close code and jumps to its topic", () => { searchBoardFixture(); return hits("c0de") === "close:T2"; });
check("search finds a question code", () => { searchBoardFixture(); return hits("a1b2") === "qa:T2"; });
check("search finds an answer code and points to its decision", () => { searchBoardFixture(); return hits("beef") === "answer:D3"; });
check("search finds an own-solution code", () => { searchBoardFixture(); return hits("9abc") === "own:D3"; });
check("search finds IDs case-insensitively", () => { searchBoardFixture(); return hits("s5").startsWith("id:S5"); });
check("search finds a part of a code", () => { searchBoardFixture(); return hits("f00").includes("answer:D3"); });
check("search finds titles and questions from three characters on", () => {
  searchBoardFixture();
  return hits("passwort").includes("S5") && hits("hashfunk").includes("D3");
});
check("search ignores titles for one or two characters", () => { searchBoardFixture(); return !hits("lo").includes("T2"); });
check("search includes closed topics and says where a hit lives", () => {
  searchBoardFixture();
  const h = api.searchBoard("c0de")[0];
  return h.topic === "T2" && h.closed === true && h.text.length > 0;
});
check("an exact match comes before a partial one", () => {
  board("de", { t: "topic", id: "T2", title: "x", from: "T1", close: "1abcd", qa: "abce" }, { t: "topic", id: "T3", title: "y", from: "T1", close: "abcd", qa: "2abd" });
  return api.searchBoard("abcd")[0].ref === "T3";
});
check("an empty query finds nothing", () => { searchBoardFixture(); return api.searchBoard("  ").length === 0; });
check("the header has a search field and the / shortcut", () => html.includes('id="search"') && /key === "\/"/.test(script));

// --- executed code blocks ---
const codeCard = () => board("de", topic("T2", "a", "T1"),
  { t: "step", id: "S1", in: "T2", kind: "note", md: "Zuerst:\n```bash\nls -la\n```\nDann:\n```bash\npwd\n```" });
check("fold keeps ran events by card and block number", () => {
  const m = board("de", { t: "ran", in: "S1", n: 2, ts: "2026-12-17T08:00:00Z" });
  return m.ran.get("S1#2") === "2026-12-17T08:00:00Z" && !m.ran.has("S1#1");
});
check("each code block gets a bar with a mark-as-run tag that copies ran <card> <n>", () => {
  const out = api.renderItem(codeCard().items.get("S1"));
  return out.includes('data-copy="ran S1 1"') && out.includes('data-copy="ran S1 2"') && out.split('class="blockbar"').length === 3;
});
check("blocks in the topic header are numbered too", () => {
  const m = board("de", { t: "topic", id: "T2", title: "a", from: "T1", close: "t2c0", qa: "t2q0", md: "```sh\nx\n```" });
  return api.renderTopic(m.topics.get("T2")).includes('data-copy="ran T2 1"');
});
check("a ran event marks the block as run, dims it and drops the tag", () => {
  const m = board("de", topic("T2", "a", "T1"), { t: "step", id: "S1", in: "T2", kind: "note", md: "```sh\nls\n```" }, { t: "ran", in: "S1", n: 1, ts: "2026-12-17T08:00:00Z" });
  const out = api.renderItem(m.items.get("S1"));
  return out.includes("state-ran") && !out.includes('data-copy="ran S1 1"');
});
check("copying a block marks it as copied in this browser only", () => {
  const m = codeCard();
  api.markBlock(api.blockKey("S1", 1, "ls -la"), "copied");
  const out = api.renderItem(m.items.get("S1"));
  return out.includes("state-copied") && out.split("state-copied").length === 2;
});
check("the mark-as-run tag marks the block as run locally", () => {
  const m = codeCard();
  api.markBlock(api.blockKey("S1", 2, "pwd"), "ran");
  return api.renderItem(m.items.get("S1")).includes("state-ran");
});
check("a changed block text starts unmarked again", () => {
  board("de", topic("T2", "a", "T1"), { t: "step", id: "S1", in: "T2", kind: "note", md: "```bash\nls -l\n```" });
  api.markBlock(api.blockKey("S1", 1, "ls -la"), "ran");
  return !api.renderItem(api.modelItem("S1")).includes("state-ran");
});
function esc(s) { return s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;"); }

console.log("---");
console.log(fails === 0 ? "ALL PASS" : `${fails} FAILED`);
process.exit(fails ? 1 : 0);
