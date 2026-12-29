SRC=...
local files={"00_config","00b_cards_db","01_notifier","01b_common","02_table_api","02b_player_cards","03_state","04_shop","05_turn_engine","06_hud_controller","07_board_buttons","08_stack","09_combat","09a_extra_attacks","09b_monsters_extra","09c_monster_slots","09d_death_penalty","10_card_engine","10a_card_points","10b_card_abilities","10c_coin_effects","10c_loot_discard","10c_loot_effects","10d_deck_effects","10d_deck_look","10e_item_destroy","10e_item_recharge","10e_item_trade","10f_item_copies","10g_damage","10g_life_effects","10g_max_life","10h_turn_effects","10i_cancel_effects","10i_number_marker","10i_roll_effects","10i_roll_reactions","10j_gained_items","10j_shop_effects","10k_monster_effects","10k_monster_slot_effects","10l_monster_deaths","10m_monster_events","10n_curses","10o_soul_effects","10p_combat_passives","10p_death_passives","10p_death_prevention","10p_turn_passives","10q_characters","10q_multi_effect_cards","10r_board_watch","10r_card_table","11_rooms","11b_bonus_souls","11c_room_effects","11d_group_fights","11e_player_fights","11f_item_asks","11g_room_cards","12_char_draft","13_card_buttons","98_chat_commands","99_bootstrap"}
chunks={}
for _,f in ipairs(files) do local c,e=loadfile(SRC.."/"..f..".lua"); if not c then print("SYNTAX "..e) else chunks[#chunks+1]={f,c} end end
print("syntax ok: "..#chunks.."/"..#files.." modules")
function fresh(nodraft)
  FS4=nil; now=0; timers={}; objs={}; uicalls=0; scans=0; uis={}; swallowed={}; warns={}; timerErr={}
  onSave,onLoad,onPlayerTurn,onObjectDrop,onChat,processarMorteIsaac,concluirDerrotaMonstro=nil
  Time={time=0}; math.randomseed(1)
  Wait={time=function(f,t,n) local function g() f(); if n==-1 then timers[#timers+1]={now+t,#timers,g} end end; timers[#timers+1]={now+(t or 0),#timers,g} end}
  Wait.frames=function(f,n) Wait.time(f,(n or 1)/60) end
  UI={setAttribute=function(i,a,v) uicalls=uicalls+1; uis[i.."."..a]=v end,setValue=function(i,v) uicalls=uicalls+1; uis[i]=v end}
  Global={}; JSON={encode=function(x) return x end,decode=function(x) return x end}
  printToAll=function() end; broadcastToAll=function(m) warns[#warns+1]=m end; broadcastToColor=broadcastToAll
  local tc; Turns=setmetatable({enable=false,getNextTurnColor=function() return tc=="Blue" and "Red" or "Blue" end},{__index=function(_,k) if k=="turn_color" then return tc end end,__newindex=function(t,k,v) if k~="turn_color" then rawset(t,k,v) return end; local p=tc; tc=v; if t.enable and p~=v then Wait.frames(function() onPlayerTurn(Player[v],p and Player[p]) end,1) end end})
  Player={getPlayers=function() return {Player.Blue,Player.Red} end}
  hands={}
  for _,c in ipairs{"Red","Blue","Green","Yellow","Teal","Orange"} do hands[c]={}
    Player[c]={color=c,seated=(c=="Blue" or c=="Red"),host=(c=="Blue"),steam_name=c,getHandObjects=function() return hands[c] end} end
  PERSONAGENS,ITENS,MONSTROS={bfb08b={nome="O Perdido",item="Manto Sagrado",itemGUID="ee1a69"}}, {}, {} -- GUID trocado, como no mod base
  -- Igual ao script base: cura todos e, 5 frames depois, inicia o turno
  encerrarTurnoIsaac=function() for _,o in ipairs(objs) do if o.name=="Vida" then o.val=2 end end end; iniciarTurnoIsaac=function() end
  onPlayerTurn=function(p) if not Turns.enable or not p or not PONTOS[p.color] then return end; encerrarTurnoIsaac(); Wait.frames(function() iniciarTurnoIsaac(p.color) end,5) end
  PONTOS={}; local k=0
  for _,c in ipairs{"Red","Blue","Green","Yellow","Teal","Orange"} do k=k+1; PONTOS[c]={}; for i=1,20 do PONTOS[c][i]={i*4,1.5,100+k*10} end end
  getObjects=function() scans=scans+1; return objs end
  getObjectFromGUID=function(g) for _,o in ipairs(objs) do if o.guid==g and not o.dead then return o end end end
  for _,m in ipairs(chunks) do m[2]() end
  if nodraft then FS4.CharDraft=nil end
  for i,s in ipairs(FS4.Config.MONSTER_SLOTS) do
    local o=obj(s.counterGuid,"Counter",{0,-5,0}); o.hp=0
    local function top() return FS4.TableAPI.getTopCardAt(s.pos,1.45) end
    o.fn={activateZone=function() end,
     FS4_obterInfoMonstro=function() local t=top(); local st=t and MONSTROS[t.guid]; return {ocupado=t~=nil,vida=o.hp,stats=st,guid=t and t.guid,name=""} end,
     FS4_causarDanoMonstro=function(p) local t=top(); if not t then return {ok=false} end; local a=o.hp; o.hp=math.max(0,a-p.dano); return {ok=true,vidaAntes=a,vidaDepois=o.hp,morreu=o.hp<=0,guid=t.guid,stats=MONSTROS[t.guid]} end,
     FS4_derrotarMonstro=function() local t=top(); if t then t.setPosition{34.69,1.6,0} end; return true end,
     setValue=function(x) o.hp=x end, FS4_curarMonstro=function(p) local t=top(); local m=t and MONSTROS[t.guid]; if not (p and p.quanto and m) or o.hp<=0 or o.hp>=m.vida then return {curado=false} end; local a=o.hp; o.hp=math.min(m.vida,a+p.quanto); return {curado=true,de=a,para=o.hp} end}
  end
  for _,c in ipairs{"Red","Blue"} do
    local m=obj("coin"..c,"Counter",{0,-5,0}); m.name="Moedas"; m.PLAYER_COLOR=c; m.val=0
    m.fn={FS4_obterMoedas=function() return m.val end,FS4_alterarMoedas=function(p) m.val=math.max(0,m.val+p.delta); return {ok=true} end}
    local v=obj("life"..c,"Counter",{0,-5,0}); v.name="Vida"; v.PLAYER_COLOR=c; v.val=2
    v.fn={setValue=function(x) v.val=x end,FS4_causarDanoJogador=function(p) local a=v.val; v.val=math.max(0,a-p.dano); return {ok=true,vidaAntes=a,vidaDepois=v.val,morreu=a>0 and v.val<=0} end}
  end
  FS4.State.data.activePlayers={"Blue","Red"}
end
copias=0
function spawnObjectData(p) assert(p.data.GUID==nil,"copia com GUID da original"); assert(p.rotation[3]==180,"copia nasceu virada para cima"); copias=copias+1; local o=obj("copia"..copias,"Card",p.position); o.rot={x=0,y=p.rotation[2],z=180}; o.copia=p.data; Wait.time(function() p.callback_function(o) end,0.1); return o end
function merge(card,deck) card.dead=true; deck.cards=deck.cards or {}; deck.cards[#deck.cards+1]={guid=card.guid,name=card.name} end
function obj(guid,tag,pos)
  local o={guid=guid,tag=tag,pos=pos,rot={x=0,y=180,z=0},name=""}
  o.isDestroyed=function() return o.dead==true end; o.getGUID=function() return guid end; o.getName=function() return o.name end; o.getDescription=function() return o.desc or "" end; o.setDescription=function(t) o.desc=t end
  o.getPosition=function() return {x=o.pos[1],y=o.pos[2],z=o.pos[3]} end; o.getRotation=function() return o.rot end
  o.setPosition=function(p) o.pos={p[1] or p.x,p[2] or p.y,p[3] or p.z} end; o.setPositionSmooth=o.setPosition
  o.setRotation=function(r) o.rot={x=r[1],y=r[2],z=r[3]} end; o.setRotationSmooth=o.setRotation
  o.setVelocity=function() end; o.setAngularVelocity=o.setVelocity; o.hasTag=function() return false end
  o.clearButtons=function() end; o.createButton=o.clearButtons; o.editButton=o.clearButtons; o.addContextMenuItem=o.clearButtons
  o.getVar=function(k) return o[k] end; o.call=function(f,p) return o.fn[f](p) end; o.shuffle=function() end
  o.deal=function(n,c) if o.tag=="Deck" then o.n=(o.n or 9)-1; table.insert(hands[c],obj("h"..#objs,"Card",{0,-9,0})) else table.insert(hands[c],o) end end
  o.getObjects=function() return o.cards or {} end
  o.flip=function() end; o.setVar=function(k,v) o[k]=v end; o.setLock=function(v) o.locked=v end; o.destruct=function() o.dead=true end
  o.setHiddenFrom=function(t) o.hidden=table.concat(t,",") end
  o.getData=function() if o.tag=="Deck" then local t={}; for i,c in ipairs(o.cards or {}) do t[i]={GUID=c.guid,Name="Card"} end; return {ContainedObjects=t} end; return {GUID=guid,Name="Card"} end
  o.putObject=function(c) c.dead=true; for i,x in ipairs(hands.Blue) do if x==c then table.remove(hands.Blue,i) break end end; o.cards=o.cards or {}; local e={guid=c.guid,name=c.name}; if c.pos[2]<o.pos[2] then o.cards[#o.cards+1]=e else table.insert(o.cards,1,e) end; return o end
  o.takeObject=function(p) local g=p.guid; if o.cards then if g then local hit; for i,x in ipairs(o.cards) do if x.guid==g then table.remove(o.cards,i) hit=true break end end; if not hit then error("carta "..g.." nao esta no recipiente") end elseif o.cards[1] then g=table.remove(o.cards,1).guid end end; local c=obj(g or ("t"..#objs),"Card",p.position or o.pos); if p.callback_function then Wait.time(function() p.callback_function(c) end,p.smooth==false and 0.02 or 0.3) end; return c end
  objs[#objs+1]=o; return o
end
function monster(slot,guid,hp,roll,atk) MONSTROS[guid]={vida=hp,rolagem=roll,ataque=atk or 1,almas=0}; local s=FS4.Config.MONSTER_SLOTS[slot]; getObjectFromGUID(s.counterGuid).hp=hp; return obj(guid,"Card",{s.pos.x,1.5,s.pos.z}) end
function decks() for k,d in pairs(FS4.Config.DECKS) do local o=obj(d.guid,"Deck",{d.pos.x,1.6,d.pos.z}) end end
function run(sec) local lim=now+sec; while true do local b; for i,t in ipairs(timers) do if t[1]<=lim and (not b or t[1]<timers[b][1] or (t[1]==timers[b][1] and t[2]<timers[b][2])) then b=i end end
  if not b then break end; local t=table.remove(timers,b); now=math.max(now,t[1]); Time.time=now; local ok,e=pcall(t[3]); if not ok then timerErr[#timerErr+1]=tostring(e) end end; now=lim; Time.time=now end
function start(c) FS4.State.data.started=true; FS4.State.data.turnNumber=1; FS4.State.data.activeColor=c or "Blue"; FS4.State.data.phase="ACAO"; FS4.State.data.roomsEnabled=false end
