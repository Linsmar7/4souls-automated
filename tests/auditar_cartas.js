// Lista cartas que sao so fachada: o codigo tem o nome ou a regra, mas nada le. Uso, na raiz: node tests/auditar_cartas.js
const fs=require("fs");const c=JSON.parse(fs.readFileSync("src/data/cards_db.json","utf8"));
const files=fs.readdirSync("src/lua").filter(f=>f.endsWith(".lua")&&!f.startsWith("00b"));
const lines=files.flatMap(f=>fs.readFileSync("src/lua/"+f,"utf8").split(/\r?\n/).map((t,i)=>({f,i:i+1,t:t.replace(/--(?!\[).*$/,"")})));
const all=lines.map(l=>l.t).join("\n");
const read=k=>new RegExp("[\\w\\])]\\."+k+"\\b(?!\\s*=[^=])").test(all);
const val=v=>(all.match(new RegExp('"'+v+'"',"g"))||[]).length>1||new RegExp("ON_ABILITY_ROLL\\."+v+"\\b").test(all);
const vazias={},parciais=[];
for(const[g,x]of Object.entries(c)){const hits=lines.filter(l=>l.t.includes(g));if(!hits.length)continue;
 const effs=(x.efeitos||[]).length;let real=false,mortos=[];
 for(const h of hits){const pares=[...h.t.matchAll(/\["(\w{6})"\]\s*=\s*("([^"]*)"|\{([^{}]*)\}|\{)/g)].filter(m=>m[1]==g);
  if(!pares.length){real=true;continue}
  for(const m of pares){if(m[3]!==undefined)continue; if(m[4]===undefined){real=true;continue}
   const campos=[...m[4].matchAll(/(\w+)\s*=\s*("([^"]*)"|[^,]+)/g)].filter(k=>!["desc","name","nome","label","reason"].includes(k[1]));
   for(const k of campos){const lido=read(k[1])&&(k[3]===undefined||val(k[3]));if(lido)real=true;else mortos.push(k[1]+(k[3]?"="+k[3]:""))}}}
 if(!real&&!effs)(vazias[x.tipo]??=[]).push(g+" | "+x.nome+" | "+(x.descricao||"").replace(/\s*\n\s*/g," ")+(mortos.length?" | regra nunca lida: "+mortos.join(","):""));
 else if(mortos.length)parciais.push(g+" "+x.nome+": "+mortos.join(","))}
let n=0;for(const[t,v]of Object.entries(vazias)){n+=v.length;console.log("\n## "+t+" ("+v.length+")\n"+v.map(s=>s.slice(0,230)).join("\n"))}
console.log("\nTOTAL so fachada:",n,"\n\n## parciais ("+parciais.length+")\n"+parciais.join("\n"));
