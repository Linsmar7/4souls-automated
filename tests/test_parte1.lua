-- Parte 1 do plano: itens e maldicao de combate (13 cartas). O texto da carta e a regra.
local pass,fail=0,0
local function T(name,f) fresh(); start(); decks(); local ok,e=pcall(f); run(6); if ok and timerErr[1] then ok,e=false,"timer: "..timerErr[1] end; if ok then pass=pass+1 else fail=fail+1 end; print((ok and "ok    " or "FALHA ")..name..(ok and "" or "  -> "..tostring(e))) end
local function eq(a,b,m) if a~=b then error((m or "valor").." = "..tostring(a)..", esperado "..tostring(b),2) end end
local function D() return FS4.State.data end
local function put(color,slot,guid) local p=PONTOS[color][slot]; return obj(guid,"Card",{p[1],1.5,p[3]}) end
local function hp(s) return getObjectFromGUID(FS4.Config.MONSTER_SLOTS[s].counterGuid).hp end
local function vida(c) return FS4.TableAPI.getLife(c) end
local function setVida(c,v) FS4.TableAPI.getPlayerCounter(c,"Vida").val=v end
local function moedas(c) return FS4.TableAPI.getCoins(c) end
local function dado(n,f) local r=math.random; math.random=function(a,b) if b==6 then return n end return r(a,b) end; local ok,e=pcall(f); math.random=r; if not ok then error(e,2) end end
local function rola(n) dado(n,function() FS4.Combat.rollAttackDie("Blue") end) end
local function ataca(n) rola(n); FS4.Stack.resolveTop("Blue"); run(0.2) end
local function luta(vidaM,rolagem,atk) monster(1,"m1",vidaM or 9,rolagem or 4,atk or 1); FS4.Combat.startAttack(1,"Blue") end
local function espada(cor) local o=obj("atk"..cor,"Counter",{0,-5,0}); local env=setmetatable({},{__index=_G}); env.self={setName=function(n) o.name=n end,clearButtons=function() o.btn={} end,createButton=function(b) o.btn[#o.btn+1]=b end,editButton=function(b) for k,v in pairs(b) do o.btn[b.index+1][k]=v end end}
  setfenv(assert(loadstring(ATAQUE_SRC)),env)(); env.PLAYER_COLOR=cor; env.onLoad(""); o.getVar=function(k) return env[k] end; o.call=function(fn,p) return env[fn](p) end; o.mostra=function() return o.btn[1].label end; return o end
local function alvos(c) local pt=D().pendingTargets[c]; if not pt then error("nao abriu escolha de alvo",2) end; return pt end
local function naMao(c,n) hands[c]={}; for i=1,n do hands[c][i]=obj(c.."h"..i,"Card",{0,-9,0}) end end
local function almas(b,r) FS4.TableAPI.countPlayerSouls=function(c) return c=="Blue" and b or c=="Red" and r or 0 end end

-- Bola de Band-Aids
T("Bola de Band-Aids: rolagem 3 nao fere, 2 fere",function() put("Blue",4,"888900"); setVida("Blue",9); luta(9,4,2); ataca(3); eq(vida("Blue"),9,"no 3"); ataca(2); eq(vida("Blue"),7,"no 2") end)
T("Bola de Band-Aids: vale o resultado final do dado",function() put("Blue",4,"888900"); setVida("Blue",9); luta(9,5,2); rola(2); FS4.Stack.modifyTopRoll(1,"Blue"); FS4.Stack.resolveTop("Blue"); eq(vida("Blue"),9,"2+1") end)

-- Bebe Ossudo
T("Bebe Ossudo: dano de combate e de efeito vira 1",function() put("Blue",4,"4796c8"); setVida("Blue",9); luta(9,4,3); ataca(2); eq(vida("Blue"),8,"combate"); FS4.CardEngine.dealNonCombatDamageToPlayer("Blue",4,"x"); eq(vida("Blue"),7,"efeito"); FS4.CardEngine.dealNonCombatDamageToPlayer("Red",1,"x"); eq(vida("Red"),1,"outro jogador") end)
T("Bebe Ossudo: o escudo age depois da reducao e morte direta passa",function() put("Blue",4,"4796c8"); setVida("Blue",5); D().damagePreventByColor.Blue=1; FS4.CardEngine.dealNonCombatDamageToPlayer("Blue",3,"x"); eq(vida("Blue"),5,"3 vira 1 e o escudo segura"); FS4.CardEngine.dealNonCombatDamageToPlayer("Blue",99,"mata"); eq(vida("Blue"),0,"mata") end)

-- O Magico
T("O Magico: monstros precisam de +1 so no turno do dono",function() put("Blue",4,"8f2d43"); luta(9,4); rola(4); eq(FS4.Stack.peek().title,"Ataque (5+)","titulo"); FS4.Stack.resolveTop("Blue"); eq(hp(1),9,"4 erra"); D().activeColor="Red"; ataca(4); eq(hp(1),8,"turno do Red") end)
T("O Magico: acerto da 1 a outro monstro ou qualquer jogador",function() put("Blue",4,"8f2d43"); monster(2,"m2",5,4); luta(9,4); ataca(6); local pt=alvos("Blue"); eq(#pt.monsters,1,"monstros"); eq(pt.monsters[1].slotId,2,"so o outro monstro"); eq(#pt.players,2,"jogadores, com voce"); FS4.CardEngine.applyPickedTarget("Blue","m",1); eq(hp(2),4,"m2"); eq(hp(1),8,"m1"); eq(D().pendingTargets.Blue,nil,"nao repete") end)
T("O Magico: vale tambem quando o golpe mata; errar nao dispara",function() put("Blue",4,"8f2d43"); monster(2,"m2",5,4); luta(1,4); ataca(2); eq(D().pendingTargets.Blue,nil,"errou"); ataca(6); eq(#alvos("Blue").monsters,1,"matou") end)

-- Mente em Chamas
T("Mente em Chamas: 6 dobra o dado por voce, 1 dobra o recebido",function() put("Blue",4,"93e5b2"); setVida("Blue",9); luta(9,4,2); ataca(5); eq(hp(1),8,"no 5"); ataca(6); eq(hp(1),6,"no 6"); ataca(2); eq(vida("Blue"),7,"no 2"); ataca(1); eq(vida("Blue"),3,"no 1") end)
T("Mente em Chamas: dobra o ataque com bonus",function() put("Blue",4,"93e5b2"); D().tempAttackBonusByColor.Blue=2; luta(9,4); ataca(6); eq(hp(1),3,"(1+2)x2") end)

-- Leite de Soja
T("Leite de Soja: +1 no dado e 1 de dano em todos os outros monstros",function() put("Blue",4,"98b824"); D().monsterSlotsCount=3; monster(2,"m2",5,4); monster(3,"m3",5,4); luta(9,4); ataca(4); eq(hp(1),9,"4 erra"); eq(hp(2),5,"errar nao dispara"); ataca(5); eq(hp(1),8,"atacado"); eq(hp(2),4,"m2"); eq(hp(3),4,"m3") end)
T("Leite de Soja: outro monstro que morre paga recompensa e a luta segue",function() put("Blue",4,"98b824"); monster(2,"m2",1,4); luta(9,4); ataca(6); eq(FS4.Combat.isActive(),true,"luta"); eq(hp(2),0,"m2"); eq(D().monsterDiedThisTurn,true,"morte contada") end)

-- Abel
for _,n in ipairs{3,4} do T("Abel: rolou "..n,function() put("Blue",4,"b613a0"); monster(2,"m2",5,4); luta(9,4); dado(6,function() FS4.Combat.rollAttackDie("Blue") end); dado(n,function() FS4.Stack.resolveTop("Blue") end); eq(hp(1),8,"dano"); local top=FS4.Stack.peek(); eq(top and top.type,"ROLAGEM","dado do Abel"); eq(top.rollBase,n,"valor"); FS4.Stack.resolveTop("Blue"); eq(hp(1),8,"nao conta como ataque")
  if n==3 then eq(D().pendingTargets.Blue,nil,"1-3 nada") else local pt=alvos("Blue"); eq(#pt.monsters,1,"so o outro"); eq(#pt.players,2,"jogadores"); FS4.CardEngine.applyPickedTarget("Blue","p",2); eq(vida(pt.players[2].color),1,"dano") end end) end

-- Placa de Deficiente
T("Placa de Deficiente: -X no dado (X = almas do lider menos as suas)",function() put("Blue",4,"cc4974"); almas(1,3); luta(9,5); rola(3); eq(FS4.Stack.peek().title,"Ataque (3+)","titulo"); FS4.Stack.resolveTop("Blue"); eq(hp(1),8,"3 acerta"); almas(3,1); ataca(4); eq(hp(1),8,"dono lidera: sem bonus") end)
T("Placa de Deficiente: so no turno do dono",function() put("Red",4,"cc4974"); almas(3,0); luta(9,5); ataca(4); eq(hp(1),9,"turno do Blue") end)

-- Eutanasia
T("Eutanasia: 2 resultados iguais seguidos matam, mesmo errando",function() put("Blue",4,"e0d2d6"); setVida("Blue",5); luta(9,4); ataca(2); eq(vida("Blue"),4,"1a"); ataca(2); eq(hp(1),0,"morreu"); eq(vida("Blue"),4,"dano do erro some"); eq(FS4.Combat.isActive(),false,"luta acabou"); eq(D().monsterDiedThisTurn,true,"morte") end)
T("Eutanasia: resultado diferente quebra a sequencia",function() put("Blue",4,"e0d2d6"); luta(9,4); ataca(5); ataca(6); ataca(5); eq(hp(1),6,"5,6,5") end)
T("Eutanasia: so conta dentro da mesma luta",function() put("Blue",4,"e0d2d6"); luta(1,4); ataca(5); eq(hp(1),0,"1o morreu"); monster(2,"m2",9,4); FS4.Combat.startAttack(2,"Blue"); ataca(5); eq(hp(2),8,"2a luta"); ataca(5); eq(hp(2),0,"agora sim") end)
T("sem Eutanasia, repetir nao mata",function() luta(9,4); ataca(5); ataca(5); eq(hp(1),7,"hp") end)

-- Olho Amaldicoado
T("Olho Amaldicoado: +3 de dano so no 6",function() put("Blue",4,"f6cf06"); luta(9,4); ataca(5); eq(hp(1),8,"5"); ataca(6); eq(hp(1),4,"6") end)
T("Olho Amaldicoado + Mente em Chamas: soma antes de dobrar",function() put("Blue",4,"f6cf06"); put("Blue",5,"93e5b2"); luta(20,4); ataca(6); eq(hp(1),12,"(1+3)x2") end)
for _,obrig in ipairs{0,1} do T("Olho Amaldicoado: rolar 1 encerra o turno e limpa a pilha (obrigatorios "..obrig..")",function() Turns.turn_color="Blue"; Turns.enable=true; put("Blue",4,"f6cf06"); luta(9,4); D().mandatoryAttacksRemaining=obrig; FS4.Stack.push{type="EFEITO",ownerColor="Red",title="x"}; ataca(1); eq(vida("Blue"),2,"dano cancelado"); eq(FS4.Stack.count(),0,"pilha"); eq(FS4.Combat.isActive(),false,"luta"); run(6); eq(D().activeColor,"Red","turno passou") end) end

-- Cantil Vazio
T("Cantil Vazio: mao vazia da +1 de ataque, igual na espadinha e na luta",function() put("Blue",4,"f9787b"); moedas("Blue"); FS4.TableAPI.changeCoins("Blue",3); local o=espada("Blue"); FS4.HUD.refreshAll(); eq(o.mostra(),"2","sem loot"); luta(9,4); ataca(6); eq(hp(1),7,"dano"); naMao("Blue",1); FS4.HUD.refreshAll(); eq(o.mostra(),"1","com loot"); ataca(6); eq(hp(1),6,"dano com loot") end)
T("Cantil Vazio: 0 moedas da +1 na rolagem",function() put("Blue",4,"f9787b"); naMao("Blue",1); luta(9,4); rola(3); eq(FS4.Stack.peek().rollMod,1,"0c"); FS4.Stack.resolveTop("Blue"); eq(hp(1),8,"3+1 acerta"); FS4.TableAPI.changeCoins("Blue",1); rola(3); eq(FS4.Stack.peek().rollMod,0,"1c") end)
T("Cantil Vazio: espadinha muda sozinha quando a mao muda",function() onLoad(""); start(); D().activePlayers={"Blue","Red"}; put("Blue",4,"f9787b"); local o=espada("Blue"); run(2); eq(o.mostra(),"2","mao vazia"); naMao("Blue",2); run(2); eq(o.mostra(),"1","comprou"); naMao("Blue",0); run(2); eq(o.mostra(),"2","jogou tudo") end)

-- Maldicao da Caca
T("Maldicao da Caca: monstros +1 de ataque no turno do amaldicoado",function() put("Blue",15,"abc178"); setVida("Blue",9); luta(9,4,1); ataca(2); eq(vida("Blue"),7,"1+1"); eq(uis.fs4_combat_info:find("ATK 2")~=nil,true,"barra: "..tostring(uis.fs4_combat_info)) end)
T("Maldicao da Caca: nao vale no turno dos outros",function() put("Red",15,"abc178"); setVida("Blue",9); luta(9,4,1); ataca(2); eq(vida("Blue"),8,"dano") end)

-- Bum-Bo!
local function nivel() return FS4.CustomCards.getCounters("c35204") end
T("Bum-Bo!: cada moeda ganha vira 1 nivel; gastar continua normal",function() FS4.TableAPI.changeCoins("Blue",4); put("Blue",4,"c35204"); FS4.TableAPI.changeCoins("Blue",5); eq(nivel(),5,"nivel"); eq(moedas("Blue"),4,"moedas"); FS4.TableAPI.changeCoins("Blue",-3); eq(moedas("Blue"),1,"gastou"); eq(nivel(),5,"nivel"); FS4.TableAPI.changeCoins("Red",2); eq(moedas("Red"),2,"outro jogador") end)
T("Bum-Bo!: recompensa de monstro vira nivel",function() put("Blue",4,"c35204"); FS4.Combat.payRewards("Blue",{moedas=3},"m"); eq(nivel(),3,"nivel"); eq(moedas("Blue"),0,"moedas") end)
T("Bum-Bo!: nivel 1 da +2 so na 1a rolagem de ataque do turno",function() put("Blue",4,"c35204"); luta(9,6); rola(3); eq(FS4.Stack.peek().rollMod,0,"nivel 0"); FS4.Stack.clearAll("Blue"); FS4.TableAPI.changeCoins("Blue",1); rola(4); eq(FS4.Stack.peek().rollMod,2,"nivel 1"); FS4.Stack.resolveTop("Blue"); eq(hp(1),8,"4+2 acerta"); rola(4); eq(FS4.Stack.peek().rollMod,0,"2a") end)
T("Bum-Bo!: nivel 10 da +1 de ataque na espadinha e na luta",function() put("Blue",4,"c35204"); local o=espada("Blue"); FS4.TableAPI.changeCoins("Blue",9); eq(o.mostra(),"1","nivel 9"); FS4.TableAPI.changeCoins("Blue",1); eq(o.mostra(),"2","nivel 10"); luta(9,4); ataca(6); eq(hp(1),7,"dano") end)
T("Bum-Bo!: nivel 25 deixa atacar sem gastar ataque",function() put("Blue",4,"c35204"); FS4.TableAPI.changeCoins("Blue",25); D().attacksRemaining=0; FS4.HUD.refreshAll(); eq(uis.fs4_hint_text:find("ataque")~=nil,true,"dica"); eq(uis.fs4_counters_text:find("Ataque livre")~=nil,true,"barra"); luta(9,4); FS4.Combat.endCombat("x",true); FS4.Combat.startAttack(1,"Blue"); eq(FS4.Combat.isActive(),true,"atacou de novo"); D().activeColor="Red"; D().attacksRemaining=1; FS4.HUD.refreshAll(); eq(uis.fs4_counters_text:find("Ataque 1/1")~=nil,true,"turno do Red") end)
T("Bum-Bo!: Ficha de Poker e Costela do Greed",function() put("Blue",4,"c35204"); put("Blue",5,"4ff95c"); dado(5,function() FS4.TableAPI.changeCoins("Blue",3) end); FS4.Stack.resolveTop("Blue"); eq(nivel(),6,"dobro vira nivel"); eq(moedas("Blue"),0,"moedas"); local greed; for g,c in pairs(FS4.CardsDB) do for _,e in ipairs(c.efeitos or {}) do if e.kind=="greedProtection" then greed=g end end end; put("Blue",6,greed); FS4.Combat.openDeathAssistant("Blue",1); eq(moedas("Blue"),1,"moeda devolvida nao e ganho"); eq(nivel(),6,"nivel") end)
T("Bum-Bo!: destruido perde os niveis",function() put("Blue",4,"c35204"); FS4.TableAPI.changeCoins("Blue",7); FS4.CardEngine.onCardDestroyed("c35204","Blue","Bum-Bo!"); eq(nivel(),0,"nivel") end)
T("Bum-Bo!: o marcador de nivel fica fora da carta",function() local o=put("Blue",4,"c35204"); local b={}; o.createButton=function(x) b[#b+1]=x end; o.clearButtons=function() b={} end; FS4.TableAPI.changeCoins("Blue",2); FS4.CardButtons.refreshCard(o,"Blue"); eq(#b,1,"botoes"); eq(b[1].label,"Nv: 2","texto"); eq(math.abs(b[1].position[3])-b[1].height/1000>=1.55,true,"fora da borda") end)

-- Saco de Pancadas
local SACO="120f83"
T("Saco de Pancadas: +2 de vida ao entrar, volta com 4 na cura e perde ao sair",function() eq(vida("Blue"),2,"antes"); local o=put("Blue",4,SACO); FS4.HUD.refreshAll(); eq(vida("Blue"),4,"entrou"); FS4.HUD.refreshAll(); eq(vida("Blue"),4,"nao soma de novo"); FS4.CardEngine.dealNonCombatDamageToPlayer("Blue",3,"x"); eq(vida("Blue"),1,"ferido"); encerrarTurnoIsaac(); run(1); eq(vida("Blue"),4,"cura cheia"); eq(vida("Red"),2,"Red"); o.held_by_color="Blue"; o.pos={0,1.5,0}; FS4.HUD.refreshAll(); eq(vida("Blue"),4,"na mao do jogador: espera"); o.held_by_color=nil; FS4.HUD.refreshAll(); eq(vida("Blue"),2,"saiu") end)
T("Saco de Pancadas: Carrapato cura ate a vida maxima nova",function() put("Blue",4,SACO); FS4.HUD.refreshAll(); setVida("Blue",3); FS4.CardEngine.executeEffect({kind="theTickFirstKill"},"Blue","Carrapato"); eq(vida("Blue"),4,"curou") end)
local function atacaSaco(dono) local o=put(dono,4,SACO); local itens; o.clearContextMenu=function() itens={} end; o.addContextMenuItem=function(l,f) itens=itens or {}; itens[#itens+1]={l,f} end; FS4.CardButtons.refreshAll(); FS4.CardButtons.refreshAll(); if not itens then error("sem menu de clique direito",2) end; eq(#itens,1,"menu"); itens[1][2]("Blue"); eq(FS4.Combat.isActive(),true,"luta"); return o end
for _,dono in ipairs{"Red","Blue"} do T("Saco de Pancadas: atacar pelo clique direito e matar (dono "..dono..")",function() local o=atacaSaco(dono); eq(D().attacksRemaining,0,"gastou o ataque"); rola(4); eq(FS4.Stack.peek().title,"Ataque (5+)","precisa 5"); FS4.Stack.resolveTop("Blue"); eq(vida("Blue"),dono=="Blue" and 3 or 1,"levou 1"); ataca(5); eq(D().combat.monsterHP,1,"hp"); ataca(6); eq(FS4.Combat.isActive(),false,"acabou"); eq(moedas("Blue"),5,"recompensa"); local dp=FS4.Config.DECKS.TREASURE.discardPos; eq(FS4.TableAPI.distXZ(o.getPosition(),dp)<1,true,"destruido") end) end
T("Saco de Pancadas: nao e monstro",function() put("Blue",5,"98b824"); put("Blue",6,"abc178"); put("Blue",7,"e0d2d6"); put("Blue",8,"b613a0"); monster(2,"m2",5,4); FS4.Rooms.getMonsterRollMod=function() return 1,"x" end; setVida("Blue",9); atacaSaco("Red"); rola(2); eq(FS4.Stack.peek().title,"Ataque (5+)","dado"); FS4.Stack.resolveTop("Blue"); eq(vida("Blue"),8,"maldicao nao vale"); ataca(2); eq(FS4.Combat.isActive(),true,"eutanasia nao vale"); ataca(5); eq(hp(2),5,"leite de soja nao vale"); eq(FS4.Stack.count(),0,"abel nao vale") end)
T("Saco de Pancadas: dano fica ate o fim do turno e so a vez certa ataca",function() local o=put("Red",4,SACO); eq(FS4.Combat.startItemAttack(SACO,"Red"),false,"Red fora da vez"); FS4.Combat.startItemAttack(SACO,"Blue"); ataca(5); FS4.Combat.endCombat("x",true); FS4.Combat.startItemAttack(SACO,"Blue"); eq(D().combat.monsterHP,1,"continua ferido"); FS4.Combat.endCombat("x",true); FS4.State.resetTurnCounters(); FS4.Combat.startItemAttack(SACO,"Blue"); eq(D().combat.monsterHP,2,"curado") end)
T("Saco de Pancadas: destruido fora da luta tambem paga o jogador ativo",function() put("Red",4,SACO); FS4.CardEngine.executeEffect({kind="destroyCardGuid",targetGuid=SACO,itemOwnerColor="Red"},"Red","x"); eq(moedas("Blue"),5,"ativo"); eq(moedas("Red"),0,"dono") end)
T("Saco de Pancadas: sair da mesa nao trava outro ataque",function() local o=put("Red",4,SACO); FS4.Combat.startItemAttack(SACO,"Blue"); o.dead=true; monster(1,"m1",5,4); FS4.Combat.startAttack(1,"Blue"); eq(D().combat.slotId,1,"slot") end)
T("luta salva e recarregada continua",function() put("Blue",4,"e0d2d6"); put("Red",4,SACO); luta(9,4); ataca(5); FS4.State.deserialize(FS4.State.serialize()); ataca(5); eq(hp(1),0,"eutanasia lembra"); FS4.Combat.startItemAttack(SACO,"Blue"); ataca(5); FS4.State.deserialize(FS4.State.serialize()); eq(D().combat.monsterHP,1,"saco") end)
print(pass.." ok, "..fail.." falhas"); if fail>0 then error(fail.." teste(s) falharam",0) end
