local function findfn(t,path,seen) seen=seen or {}; if type(t)=="function" then return path end; if type(t)~="table" or seen[t] then return end; seen[t]=true; for k,v in pairs(t) do local r=findfn(v,path.."."..tostring(k),seen); if r then return r end end end
fresh(); local guids,defs={},{}
-- O gatilho sempre diz a qual monstro o efeito pertence
local function noMonstro(ef,g) local e={} for k,v in pairs(ef) do e[k]=v end e.monsterGuid=g return e end
for g in pairs(FS4.CardsDB) do guids[#guids+1]=g end; for g,d in pairs(FS4.CustomCards.DEFS) do defs[g]=true end
table.sort(guids)
local bad,errs={},{}
local function try(g,label,f) fresh(); start(); decks(); monster(1,"m1",5,4); FS4.State.data.roomsEnabled=false
  for _,c in ipairs{"Blue","Red"} do FS4.TableAPI.getPlayerCounter(c,"Moedas").val=30; for i=1,3 do hands[c][i]=obj(c.."h"..i,"Card",{0,-9,0}) end end
  obj(g,"Card",{PONTOS.Blue[4][1],1.5,PONTOS.Blue[4][3]})
  local ok,e=pcall(f); if not ok then errs[#errs+1]=label.." "..tostring(e) end; run(3)
  for _,x in ipairs(timerErr) do errs[#errs+1]=label.." [timer] "..x end
  local p=findfn(FS4.State.serialize(),"state"); if p then bad[#bad+1]=label.." -> "..p end end
for _,g in ipairs(guids) do local n=FS4.CardsDB[g].nome
  if defs[g] or FS4.CardsDB[g].subtipo=="ATIVO" then try(g,g.." "..n.." activate",function() FS4.CardEngine.executeEffect({kind="resolveCardActivation",cardGuid=g},"Blue",n) end) end
  if defs[g] then for i=1,3 do if FS4.CustomCards.DEFS[g] and (FS4.CustomCards.DEFS[g].paid or {})[i] then try(g,g.." "..n.." pay"..i,function() FS4.CardEngine.executeEffect({kind="resolvePaidAbility",cardGuid=g,payIndex=i},"Blue",n) end) end end end
  for i,ef in ipairs(FS4.CardsDB[g].efeitos or {}) do try(g,g.." "..n.." ef"..i,function() FS4.CardEngine.runEffectDef(noMonstro(ef,g),"Blue",n) end) end
end
print("functions in saved state: "..#bad); for _,b in ipairs(bad) do print("  "..b) end
print("errors: "..#errs); for i=1,math.min(25,#errs) do print("  "..errs[i]:sub(1,230)) end
