// Lista efeitos (kind) que alguma carta usa mas nenhum codigo executa. Uso, na raiz: node tests/auditar_efeitos.js
const fs = require("fs");
const db = require("../src/data/cards_db.json");
const dir = __dirname + "/../src/lua/";
const files = fs.readdirSync(dir).filter(f => f.endsWith(".lua") && !f.startsWith("00b_"));
const src = files.map(f => fs.readFileSync(dir + f, "utf8")).join("\n");
const usados = {};
const add = (k, quem) => (usados[k] = usados[k] || new Set()).add(quem);
(function () {
  for (const [g, c] of Object.entries(db)) (function varre(o) {
    if (!o || typeof o !== "object") return;
    if (typeof o.kind === "string") add(o.kind, g + " " + c.nome);
    Object.values(o).forEach(varre);
  })(c.efeitos);
})();
for (const f of files) fs.readFileSync(dir + f, "utf8").split("\n").forEach((l, i) => {
  for (const m of l.matchAll(/\bkind = "([A-Za-z0-9]+)"/g)) add(m[1], f + ":" + (i + 1));
});
let n = 0;
for (const [k, q] of Object.entries(usados)) {
  const lido = new RegExp(`(==|~=) "${k}"|(hasBoardEffect|sumPassives)\\([^)]*"${k}"|(KINDS|ON_MONSTER)\\.${k}\\b|DEFS_KIND\\["${k}"\\]`).test(src);
  if (!lido) { n++; console.log(k.padEnd(26), [...q].slice(0, 6).join(" ; ")); }
}
console.log("\n" + n + " efeitos sem execucao");
