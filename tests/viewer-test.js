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
globalThis.api = { fold, renderCommands: typeof renderCommands === "function" ? renderCommands : null, renderRoutines: typeof renderRoutines === "function" ? renderRoutines : null, renderOverview, setModel: (m) => { model = m; lastKey = "x"; } };`, sandbox);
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

function esc(s) { return s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;"); }

console.log("---");
console.log(fails === 0 ? "ALL PASS" : `${fails} FAILED`);
process.exit(fails ? 1 : 0);
