-- Etapa 7 do plano: itens que so avisavam, e itens com defeito achados nas etapas 4 a 6.
-- O texto da carta e a regra.   python tests/run_real.py test_itens7.lua [parte do nome]
local SACOLA, GUDE, MASSA, HERANCA, DIPLOPIA, MARTELO = "6a71c9", "4bb6cf", "79d4c2", "a1d84e", "de35a9", "d36db6"
local DETONADOR, LEMEGETON, ADUBO, ARANHA, OLHO, PHD = "e99280", "792bca", "cd60a2", "d656ed", "975ef5", "9fdf4b"
local FALSA, FICHA, IMA, DIVORCIO, PLACENTA, AUREOLA = "0792fd", "4ff95c", "c16589", "162a3c", "97ed01", "8f9a76"
local ENXOFRE, POLIFEMO, IPECAC, ABADDON, FACA, BUMBO = "c8a151", "66c838", "8a36dc", "e78eb0", "3ba083", "c35204"
local PELO, COLAR, ANKH = "8ff53f", "de9ea1", "3e5afa"
local ACHOCOLATADO, GRAVIDEZ, ALMOCO, CANTIL, ABISMO, GATO = "516e61", "44c24e", "bd55ae", "f9787b", "0c2bf7", "79568f"
local COMUM, COMUM2, ULTRA, ASSOMBRA, SOMBRA = "f198c7", "c8a342", "9c8b15", "bebd38", "c7a9e6"
local ok, falhas = 0, 0

local function T(nome, f, jogadores)
    if FILTRO and not nome:find(FILTRO, 1, true) then return end
    local M = MESA.nova({ jogadores = jogadores })
    M.comecar("Blue")
    local certo, e = pcall(f, M, M.G.FS4)
    if certo then M.passar(3) end
    if certo and #M.erros > 0 then certo, e = false, M.erros[1] end
    if certo then ok = ok + 1 else falhas = falhas + 1 end
    print((certo and "ok    " or "FALHA ") .. nome .. (certo and "" or "  -> " .. tostring(e)))
end
local function eq(a, b, m) if a ~= b then error((m or "valor") .. " = " .. tostring(a) .. ", esperado " .. tostring(b), 2) end end

local TRES, QUATRO = { "Blue", "Red", "Green" }, { "Blue", "Red", "Green", "Yellow" }
local function D(M) return M.G.FS4.State.data end
local function vida(M, c) return M.G.FS4.TableAPI.getLife(c) end
local function daVida(M, c, v) M.contador(c, "Vida").call("setValue", v) M.passar(0.3) end
local function moedas(M, c) return M.G.FS4.TableAPI.getCoins(c) end
local function mao(M, c) return #M.Player[c].getHandObjects() end
local function info(M, s) return M.G.FS4.Combat.getMonsterInfo(s) end
local function hp(M, s) return info(M, s).vida end
local function por(M, s, guid, vidaM) M.porMonstro(s, guid) M.passar(2.5) eq(info(M, s).guid, guid, "preparo do slot " .. s) if vidaM then info(M, s).counter.call("setValue", vidaM) M.passar(0.2) end end
local function sala(M, guid) D(M).roomsEnabled = true local p = M.G.FS4.Config.DECKS.ROOM.slotPos M.trazer(guid, { p.x, 2.2, p.z }, 180) M.passar(2) end
local function luta(M, s, c) M.G.FS4.Combat.startAttack(s or 1, c or "Blue") M.passar(0.2) end
local function lutando(M) return M.G.FS4.Combat.isActive() end
local function alvo(M) return lutando(M) and D(M).combat.monsterGuid or nil end
local function topo(M) return M.G.FS4.Stack.peek() end
local function pilha(M) return M.G.FS4.Stack.count() end
local function resolve(M, n) local t = topo(M) if not t then error("Pilha vazia", 2) end if n then t.rollBase, t.rollMod = n, 0 end M.G.FS4.Stack.resolveTop("Blue") M.passar(0.4) end
local function rola(M, n) M.dado = n M.G.FS4.Combat.rollAttackDie("Blue") M.dado = nil M.passar(0.1) end
local function ataca(M, n) rola(M, n) resolve(M, n) end
local function salva(M) M.G.onSave() M.G.FS4.State.deserialize(M.G.JSON.decode(M.G.JSON.encode(M.G.FS4.State.serialize()))) M.passar(0.2) end
local function vira(M) M.G.FS4_UI_EndTurn(M.Player[D(M).activeColor]) M.passar(6) end
local function bate(M, s, n, cor) return M.G.FS4.Combat.hitMonster({ slotId = s, amount = n, color = cor or "Blue", source = "teste", name = "alvo", triggers = true }) end
local function almas(M, c) return M.G.FS4.TableAPI.countPlayerSouls(c) end
local function escolha(M, c) return D(M).pendingChoices[c or "Blue"] end
local function mira(M, c) return D(M).pendingTargets[c or "Blue"] end
local function opta(M, texto, c) c = c or "Blue"
    for _ = 1, 12 do
        local e = escolha(M, c) or error("sem janela para " .. c, 2)
        for i, o in ipairs(e.choices) do if o.label:find(texto, 1, true) then M.G.FS4.CardEngine.pickChoice(c, i) M.passar(0.8) return end end
        if e.choices[#e.choices].kind ~= "choicePage" then break end
        M.G.FS4.CardEngine.pickChoice(c, #e.choices)
    end
    error("sem opcao '" .. texto .. "'", 2) end
local function aponta(M, quem, c) local t = mira(M, c) or error("sem alvo para " .. tostring(c or "Blue"), 2)
    for i, p in ipairs(t.players) do if p.color == quem then M.G.FS4.CardEngine.applyPickedTarget(c or "Blue", "p", i) M.passar(0.5) return end end
    error("nao da para escolher " .. quem, 2) end
local function item(M, c, g, i) M.darItem(c, i or 4, g) M.passar(1) end
local function preso(M, c) return (M.G.FS4.TurnEngine.checkMandatoryAttackBlock(c or "Blue")) end
local function efeito(M, c, e) M.G.FS4.CardEngine.executeEffect(e, c, "teste") M.passar(1) end
local function noTopo(M, g) M.trazer(g, { 60, 2, 60 }) M.passar(1) M.G.FS4.TableAPI.putInDeck(M.obj(g), "MONSTER", false) M.passar(1) end
local function atacaTopo(M, s) M.G.FS4.Combat.attackTopDeck("Blue", s or 2) M.passar(4) end
local function tesouros(M, c) local n = 0 for i = 3, 14 do local p = M.G.PONTOS[c][i] if M.G.FS4.TableAPI.getTopCardAt({ x = p[1], y = p[2], z = p[3] }, 1.35) then n = n + 1 end end return n end
local function daMoedas(M, c, v) M.contador(c, "Moedas").call("FS4_alterarMoedas", { delta = v - moedas(M, c) }) M.passar(0.5) end
-- Gira a carta (como o jogador faz) e resolve a ativacao na Pilha
local function gira(M, c, g) M.girar(M.obj(g), c) M.passar(0.3) end
local function ativa(M, c, g) gira(M, c, g) resolve(M) M.passar(0.5) end
local function dono(M, g) local o = M.obj(g) return o and (M.G.FS4.CardButtons.findCardOwner(o)) or nil end
local function pontos(M, g, v) if v then M.G.FS4.CustomCards.setCounters(g, v) end return M.G.FS4.CustomCards.getCounters(g) end
local function loja(M, s, g) local o = M.G.FS4.Shop.getCardInSlot(s) if o then o.setPosition({ 60 + s * 5, 2, 60 }) end local p = M.G.FS4.Config.SHOP_SLOTS[s].pos M.trazer(g, { p.x, 2, p.z }, 180) M.passar(1) end
local function naLoja(M, g) for i = 1, 5 do local o = M.G.FS4.Shop.getCardInSlot(i) if o and o.getGUID() == g then return i end end end
local function ataque(M, c) return tonumber(M.mostra(c, "Ataque")) end
local function dado(M, c, valores) M.dado = { valores[2], valores[3], valores[4] } if not valores[2] then M.dado = nil end M.G.FS4_onDiceRolled({ color = c, value = valores[1] }) M.dado = nil M.passar(0.3) end
local function daLoot(M, c, n) M.G.FS4.TableAPI.drawLootToPlayer(c, n) M.passar(2) end
local function semLoot(M, c) for _, o in ipairs(M.Player[c].getHandObjects()) do M.G.FS4.TableAPI.discardCard(o, "LOOT", true) M.passar(0.3) end M.passar(1) eq(mao(M, c), 0, "mao de " .. c) end
local function temNaMao(M, c, g) for _, o in ipairs(M.Player[c].getHandObjects()) do if o.getGUID() == g then return true end end return false end

-- Sacola do Keeper --------------------------------------------------------------------------------------------------------
T("Sacola: comprar da 14c, uma vez so", function(M, FS4) loja(M, 1, SACOLA) daMoedas(M, "Blue", 20) FS4.Shop.buySlot(1, "Blue") M.passar(4) eq(moedas(M, "Blue"), 20 - D(M).shopPrice + 14, "moedas") M.passar(5) salva(M) M.passar(3) eq(moedas(M, "Blue"), 20 - D(M).shopPrice + 14, "de novo") end)
T("Sacola: ganhar tambem da 14c", function(M, FS4) loja(M, 1, SACOLA) local b = moedas(M, "Red") FS4.Shop.gainSlot(1, "Red") M.passar(4) eq(moedas(M, "Red"), b + 14, "moedas") end)
T("Sacola: pagar 4c da a carta, e quem recebe nao ganha 14c", function(M)
    item(M, "Blue", SACOLA) M.passar(2) daMoedas(M, "Blue", 10) local g = moedas(M, "Green") M.clicarBotao(M.obj(SACOLA), "4c", "Blue") resolve(M) M.G.FS4.CardEngine.closeChoice("Blue") eq(escolha(M) ~= nil, true, "X nao perde as 4c")
    opta(M, "Verde") M.passar(4) eq(moedas(M, "Blue"), 6, "Blue pagou") eq(dono(M, SACOLA), "Green", "dono") eq(moedas(M, "Green"), g, "Green")
end, TRES)
T("Sacola: clique duplo cobra uma vez", function(M) item(M, "Blue", SACOLA) M.passar(2) daMoedas(M, "Blue", 10) local o = M.obj(SACOLA) M.clicarBotao(o, "4c", "Blue") M.clicarBotao(o, "4c", "Blue") eq(moedas(M, "Blue"), 6, "moedas") eq(pilha(M), 1, "Pilha") end)
T("Sacola: com 6 jogadores da para escolher qualquer um", function(M) item(M, "Blue", SACOLA) M.passar(2) daMoedas(M, "Blue", 10) M.clicarBotao(M.obj(SACOLA), "4c", "Blue") resolve(M) local ult = D(M).activePlayers[#D(M).activePlayers] opta(M, M.G.FS4.Config.getColorName(ult)) M.passar(2) eq(dono(M, SACOLA), ult, "dono") end, { "Blue", "Red", "Green", "Yellow", "Teal", "Orange" })
T("Sacola: fim do seu turno descarta 1 loot a escolha", function(M, FS4)
    item(M, "Blue", SACOLA) semLoot(M, "Blue") daLoot(M, "Blue", 6) vira(M) FS4.CardEngine.closeChoice("Blue") eq(#M.Player.Blue.getHandObjects(), 6, "ainda 6") local ultima = M.Player.Blue.getHandObjects()[6].getGUID()
    for _ = 1, 4 do local ch = escolha(M).choices local achou for i, o in ipairs(ch) do if o.targetGuid == ultima then achou = i end end FS4.CardEngine.pickChoice("Blue", achou or #ch) M.passar(1) if achou then break end end
    eq(mao(M, "Blue"), 5, "descartou") eq(temNaMao(M, "Blue", ultima), false, "a escolhida")
end)
T("Sacola: sem loot, sofre 2 de dano antes da cura do fim do turno", function(M) item(M, "Blue", SACOLA) semLoot(M, "Blue") daVida(M, "Blue", 4) local visto M.G.FS4.CardEngine.onPlayerTookDamage, visto = (function(f) return function(c, n) if c == "Blue" then D(M).teste = n end return f(c, n) end end)(M.G.FS4.CardEngine.onPlayerTookDamage) M.G.FS4_UI_EndTurn(M.Player.Blue) M.passar(6) eq(D(M).teste, 2, "dano") eq(D(M).activeColor, "Red", "vez") end)
T("Sacola: nao age no fim do turno dos outros", function(M) item(M, "Red", SACOLA) local h = mao(M, "Red") vira(M) eq(escolha(M, "Red"), nil, "janela") eq(mao(M, "Red") >= h, true, "mao") end)
T("Sacola: e eterna, nao pode ser destruida nem roubada", function(M, FS4) item(M, "Blue", SACOLA) for _, it in ipairs(FS4.Combat.getDestroyableItems("Blue")) do if it.guid == SACOLA then error("destruivel") end end end)

T("Sacola: sozinha no descarte, o proximo ganho da 14c de novo", function(M, FS4)
    for _ = 1, 40 do local d = FS4.TableAPI.getDiscardObject("TREASURE") if not d then break end d.setPosition({ 70, 2, 70 }) M.passar(1) end
    item(M, "Blue", SACOLA) FS4.TableAPI.discardCard(M.obj(SACOLA), "TREASURE", true) M.passar(3) eq(FS4.TableAPI.getDiscardObject("TREASURE").getGUID(), SACOLA, "descarte") local m = moedas(M, "Red") item(M, "Red", SACOLA) eq(moedas(M, "Red"), m + 14, "ganhou")
end)

-- Bolinhas de Gude --------------------------------------------------------------------------------------------------------
T("Bolinhas: poe ou tira 1 ponto de carta que ja tem ponto", function(M)
    item(M, "Blue", GUDE) item(M, "Red", ACHOCOLATADO) item(M, "Red", ABISMO, 5) pontos(M, ACHOCOLATADO, 1) pontos(M, ABISMO, 2) ativa(M, "Blue", GUDE) eq(#escolha(M).choices, 1, "eterno e sem ponto ficam fora")
    opta(M, "Achocolatado") opta(M, "Tirar") eq(pontos(M, ACHOCOLATADO), 0, "tirou") eq(pontos(M, ABISMO), 2, "o eterno nao muda")
end)
T("Bolinhas: sem carta com ponto, volta a ficar pronta", function(M, FS4) item(M, "Blue", GUDE) item(M, "Red", ACHOCOLATADO) ativa(M, "Blue", GUDE) M.passar(1) eq(escolha(M), nil, "janela") eq(FS4.CardButtons.isCardTapped(M.obj(GUDE), "Blue"), false, "recarregou") end)
T("Bolinhas: o 6o ponto da Gravidez Demoniaca vale", function(M) item(M, "Blue", GUDE) item(M, "Blue", GRAVIDEZ, 5) pontos(M, GRAVIDEZ, 5) local t = tesouros(M, "Blue") ativa(M, "Blue", GUDE) opta(M, "Demon") opta(M, "Colocar") M.passar(4) eq(pontos(M, GRAVIDEZ), 0, "pontos") eq(tesouros(M, "Blue"), t + 1, "tesouro") end)
T("Bolinhas: a carta sai de jogo com a janela aberta", function(M, FS4) item(M, "Blue", GUDE) item(M, "Red", ACHOCOLATADO) pontos(M, ACHOCOLATADO, 2) ativa(M, "Blue", GUDE) opta(M, "Achocolatado") FS4.TableAPI.discardCard(M.obj(ACHOCOLATADO), "TREASURE", true) M.passar(2) local p = pontos(M, ACHOCOLATADO) opta(M, "Colocar") eq(pontos(M, ACHOCOLATADO), p, "nada muda") end)

-- Massa de Modelar --------------------------------------------------------------------------------------------------------
T("Massa: vira copia sem volta, no proprio turno e nos seguintes", function(M)
    item(M, "Blue", MASSA) item(M, "Red", ENXOFRE) local a = ataque(M, "Blue") ativa(M, "Blue", MASSA) opta(M, "Enxofre") M.passar(1) eq(ataque(M, "Blue"), a + 1, "agora") vira(M) vira(M) while pilha(M) > 0 do resolve(M) end M.passar(1) eq(ataque(M, "Blue"), a + 1, "turno seguinte")
    salva(M) vira(M) vira(M) while pilha(M) > 0 do resolve(M) end M.passar(1) eq(ataque(M, "Blue"), a + 1, "depois de salvar")
end)
T("Massa: copia de item que ativa age com a carta da Massa", function(M, FS4) item(M, "Blue", MASSA) item(M, "Red", DETONADOR) item(M, "Red", ALMOCO, 5) ativa(M, "Blue", MASSA) opta(M, "Detonador") vira(M) vira(M) ativa(M, "Blue", MASSA) eq(escolha(M) ~= nil, true, "votacao") eq(FS4.CardButtons.isCardTapped(M.obj(MASSA), "Blue"), true, "Massa virada") eq(FS4.CardButtons.isCardTapped(M.obj(DETONADOR), "Red"), false, "o original nao") end)
T("Massa: copia item da Loja", function(M) loja(M, 1, ALMOCO) item(M, "Blue", MASSA) ativa(M, "Blue", MASSA) local v = vida(M, "Blue") opta(M, "Loja") M.passar(2) eq(vida(M, "Blue"), v + 1, "vida") end)
T("Massa: nao lista eterno, maldicao nem ela mesma", function(M) item(M, "Blue", MASSA) item(M, "Red", FACA) item(M, "Red", "00df77", 6) item(M, "Red", ENXOFRE, 5) for i = 1, 5 do local o = M.G.FS4.Shop.getCardInSlot(i) if o then o.setPosition({ 60 + i * 5, 2, 70 }) end end M.passar(0.5) ativa(M, "Blue", MASSA) eq(#escolha(M).choices, 1, "so o Enxofre") end)
T("Massa: copia de carta com pontos tem os proprios pontos", function(M)
    item(M, "Blue", MASSA) item(M, "Red", ACHOCOLATADO) pontos(M, ACHOCOLATADO, 2) ativa(M, "Blue", MASSA) opta(M, "Achocolatado") eq(pontos(M, MASSA), 0, "comeca sem") vira(M) resolve(M) vira(M) while pilha(M) > 0 do resolve(M) end eq(pontos(M, MASSA), 1, "Massa")
end)
T("Massa: a copia roubada continua copia; destruida, volta a ser Massa", function(M, FS4)
    item(M, "Blue", MASSA) item(M, "Green", ALMOCO) ativa(M, "Blue", MASSA) opta(M, FS4.CardsDB[ALMOCO].nome) M.passar(2) local r, b = vida(M, "Red"), vida(M, "Blue") efeito(M, "Blue", { kind = "transferCardGuidToPlayer", targetGuid = MASSA, destColor = "Red" }) M.passar(2) eq(vida(M, "Red"), r + 1, "Red") eq(vida(M, "Blue"), b - 1, "Blue")
    FS4.TableAPI.discardCard(M.obj(MASSA), "TREASURE", true) M.passar(5) M.darItem("Blue", 4, MASSA) M.passar(4) eq(vida(M, "Blue"), b - 1, "sem copia") eq(FS4.CardEngine.ruleGuid(MASSA), MASSA, "e Massa de novo")
end, TRES)
T("Massa: recarregar e destruir acham a carta certa", function(M, FS4) item(M, "Blue", MASSA) item(M, "Red", DETONADOR) ativa(M, "Blue", MASSA) opta(M, "Detonador") efeito(M, "Blue", { kind = "rechargeChosenItem" }) if escolha(M) then opta(M, "Detonador") end M.passar(1) eq(FS4.CardButtons.isCardTapped(M.obj(MASSA), "Blue"), false, "recarregou a Massa") efeito(M, "Blue", { kind = "destroyCardGuid", targetGuid = MASSA, itemOwnerColor = "Blue" }) M.passar(1) eq(dono(M, DETONADOR), "Red", "o original fica") end)
T("Massa: copia da Sombra de Judas paga ao ser destruida", function(M) item(M, "Blue", MASSA) item(M, "Red", SOMBRA) ativa(M, "Blue", MASSA) opta(M, "Sombra de Judas") pontos(M, MASSA, 3) local b = moedas(M, "Blue") efeito(M, "Red", { kind = "destroyCardGuid", targetGuid = MASSA, itemOwnerColor = "Blue" }) M.passar(3) eq(moedas(M, "Blue"), b + 3, "moedas") end)
T("Massa: o original sai da mesa e a copia segue valendo", function(M, FS4) item(M, "Blue", MASSA) item(M, "Red", CANTIL) semLoot(M, "Blue") ativa(M, "Blue", MASSA) opta(M, "Cantil") local a = ataque(M, "Blue") FS4.TableAPI.discardCard(M.obj(CANTIL), "TREASURE", true) M.passar(4) eq(ataque(M, "Blue"), a, "ataque") eq(a >= 2, true, "Cantil ligado") end)
T("Massa: o alvo sai antes da escolha", function(M, FS4) item(M, "Blue", MASSA) item(M, "Red", ENXOFRE) ativa(M, "Blue", MASSA) FS4.TableAPI.discardCard(M.obj(ENXOFRE), "TREASURE", true) M.passar(2) opta(M, "Enxofre") eq(FS4.CardEngine.ruleGuid(MASSA), MASSA, "nao copiou") end)
T("Massa: girar a carta que virou passiva nao ativa nada", function(M) item(M, "Blue", MASSA) item(M, "Red", ALMOCO) ativa(M, "Blue", MASSA) opta(M, M.G.FS4.CardsDB[ALMOCO].nome) vira(M) vira(M) while pilha(M) > 0 do resolve(M) end gira(M, "Blue", MASSA) eq(pilha(M), 0, "Pilha") end)

-- Heranca -----------------------------------------------------------------------------------------------------------------
T("Heranca: copia um item eterno seu e nao fica eterna", function(M, FS4)
    item(M, "Blue", HERANCA) item(M, "Blue", FACA, 5) item(M, "Blue", ENXOFRE, 6) item(M, "Red", SACOLA) local a = ataque(M, "Blue") ativa(M, "Blue", HERANCA) for _, o in ipairs(escolha(M).choices) do if o.label:find("Enxofre") or o.label:find("Sacola") then error("nao pode: " .. o.label) end end
    opta(M, "Faca") M.passar(1) eq(ataque(M, "Blue"), a + 1, "ataque") local achou for _, it in ipairs(FS4.Combat.getDestroyableItems("Blue")) do if it.guid == HERANCA then achou = true end end eq(achou, true, "pode ser destruida") vira(M) vira(M) while pilha(M) > 0 do resolve(M) end eq(FS4.CardEngine.ruleGuid(HERANCA), FACA, "continua valendo")
end)
T("Heranca: copia a Sacola sem ganhar 14c", function(M, FS4) item(M, "Blue", HERANCA) item(M, "Blue", SACOLA, 5) M.passar(2) local b = moedas(M, "Blue") ativa(M, "Blue", HERANCA) opta(M, "Sacola") M.passar(3) eq(moedas(M, "Blue"), b, "moedas") daMoedas(M, "Blue", 9) M.clicarBotao(M.obj(HERANCA), "4c", "Blue") resolve(M) M.passar(3) eq(dono(M, HERANCA), "Red", "deu a copia") eq(dono(M, SACOLA), "Blue", "a Sacola fica") end)

-- Diplopia ----------------------------------------------------------------------------------------------------------------
T("Diplopia: copia passivo so ate o fim do turno, inclusive o ataque", function(M, FS4) item(M, "Blue", DIPLOPIA) item(M, "Red", ENXOFRE) local a = ataque(M, "Blue") ativa(M, "Blue", DIPLOPIA) opta(M, "Enxofre") M.passar(1) eq(ataque(M, "Blue"), a + 1, "agora") vira(M) M.passar(1) eq(FS4.CardEngine.ruleGuid(DIPLOPIA), DIPLOPIA, "acabou") vira(M) M.passar(1) eq(ataque(M, "Blue"), a, "proximo turno") end)
T("Diplopia: nao desfaz a copia da Massa", function(M, FS4) item(M, "Blue", DIPLOPIA) item(M, "Blue", MASSA, 5) item(M, "Red", ALMOCO) ativa(M, "Blue", MASSA) opta(M, FS4.CardsDB[ALMOCO].nome) ativa(M, "Blue", DIPLOPIA) opta(M, FS4.CardsDB[ALMOCO].nome) M.passar(2) eq(FS4.CardEngine.ruleGuid(MASSA), ALMOCO, "Massa") eq(FS4.CardEngine.ruleGuid(DIPLOPIA), ALMOCO, "Diplopia") eq(vida(M, "Blue"), 4, "duas copias, +2 de vida") end)

-- Martelo de Leilao -------------------------------------------------------------------------------------------------------
T("Martelo: leilao na ordem do turno, e o maior lance leva", function(M)
    loja(M, 1, ENXOFRE) item(M, "Blue", MARTELO) for _, c in ipairs(TRES) do daMoedas(M, c, 5) end ativa(M, "Blue", MARTELO) opta(M, "Enxofre") eq(escolha(M), nil, "Blue nao da lance") eq(escolha(M, "Green"), nil, "Green espera")
    opta(M, "2¢", "Red") opta(M, "3¢", "Green") opta(M, "4¢", "Red") opta(M, "Passar", "Green") M.passar(3) eq(moedas(M, "Red"), 1, "Red pagou") eq(moedas(M, "Blue"), 9, "Blue recebeu") eq(moedas(M, "Green"), 5, "Green") eq(dono(M, ENXOFRE), "Red", "dono") M.passar(3) eq(M.G.FS4.Shop.getCardInSlot(1) ~= nil, true, "Loja reposta")
end, TRES)
T("Martelo: ninguem passa do que tem, e sem moeda nao entra", function(M) loja(M, 1, ENXOFRE) item(M, "Blue", MARTELO) daMoedas(M, "Red", 0) daMoedas(M, "Green", 2) ativa(M, "Blue", MARTELO) opta(M, "Enxofre") eq(escolha(M, "Red"), nil, "Red sem moeda") for _, o in ipairs(escolha(M, "Green").choices) do if o.label:find("3¢") then error("lance acima") end end opta(M, "2¢", "Green") M.passar(2) eq(dono(M, ENXOFRE), "Green", "dono") end, TRES)
T("Martelo: quem passou pode voltar se o lance subir", function(M) loja(M, 1, ENXOFRE) item(M, "Blue", MARTELO) daMoedas(M, "Red", 9) daMoedas(M, "Green", 9) ativa(M, "Blue", MARTELO) opta(M, "Enxofre") opta(M, "Passar", "Red") opta(M, "1¢", "Green") opta(M, "2¢", "Red") opta(M, "Passar", "Green") M.passar(2) eq(dono(M, ENXOFRE), "Red", "dono") end, TRES)
T("Martelo: todos passam e nada acontece", function(M) loja(M, 1, ENXOFRE) item(M, "Blue", MARTELO) daMoedas(M, "Red", 9) ativa(M, "Blue", MARTELO) opta(M, "Enxofre") opta(M, "Passar", "Red") M.passar(2) eq(naLoja(M, ENXOFRE), 1, "na Loja") eq(preso(M), false, "livre") end)
T("Martelo: salvar no meio, ausente e item que sai da Loja", function(M, FS4)
    loja(M, 1, ENXOFRE) item(M, "Blue", MARTELO) daMoedas(M, "Red", 9) daMoedas(M, "Green", 9) ativa(M, "Blue", MARTELO) opta(M, "Enxofre") opta(M, "1¢", "Red") D(M).pendingChoices = {} salva(M) M.passar(3) eq(escolha(M, "Green") ~= nil, true, "reabriu") eq(preso(M), true, "a vez espera")
    M.Player.Green.seated = false eq(preso(M), false, "ausente passa") M.passar(3) eq(dono(M, ENXOFRE), "Red", "Red levou") M.Player.Green.seated = true
    loja(M, 2, ALMOCO) efeito(M, "Blue", { kind = "rechargeSelf", cardGuid = MARTELO }) ativa(M, "Blue", MARTELO) opta(M, FS4.CardsDB[ALMOCO].nome) FS4.TableAPI.discardCard(M.obj(ALMOCO), "TREASURE", true) M.passar(3) eq(escolha(M, "Red"), nil, "acabou") eq(preso(M), false, "livre")
end, TRES)
T("Martelo: levar a Sacola no leilao e roubo, sem 14c", function(M, FS4) loja(M, 1, SACOLA) item(M, "Blue", MARTELO) daMoedas(M, "Red", 5) ativa(M, "Blue", MARTELO) opta(M, "Sacola") opta(M, "1¢", "Red") M.passar(4) eq(dono(M, SACOLA), "Red", "dono") eq(moedas(M, "Red"), 4, "moedas") end)
T("Martelo: fim de turno forcado cancela o leilao", function(M, FS4) loja(M, 1, ENXOFRE) item(M, "Blue", MARTELO) daMoedas(M, "Red", 5) ativa(M, "Blue", MARTELO) opta(M, "Enxofre") FS4.TurnEngine.passTurn("Blue", true) M.passar(6) eq(escolha(M, "Red"), nil, "janela") eq(naLoja(M, ENXOFRE), 1, "na Loja") end)

-- Detonador Remoto --------------------------------------------------------------------------------------------------------
T("Detonador: o mais votado e destruido; morto tambem vota", function(M)
    item(M, "Blue", DETONADOR) item(M, "Red", ENXOFRE) item(M, "Green", ALMOCO) daVida(M, "Green", 0) M.passar(2) ativa(M, "Blue", DETONADOR) opta(M, "Enxofre") opta(M, "Almo", "Red") eq(dono(M, ENXOFRE), "Red", "falta votar") opta(M, "Enxofre", "Green") M.passar(3) eq(dono(M, ENXOFRE), nil, "destruido") eq(dono(M, ALMOCO), "Green", "o outro fica")
end, TRES)
T("Detonador: empate nao faz nada", function(M) item(M, "Blue", DETONADOR) item(M, "Red", ENXOFRE) item(M, "Red", IPECAC, 5) ativa(M, "Blue", DETONADOR) opta(M, "Enxofre") opta(M, "Ipecac", "Red") M.passar(3) eq(dono(M, ENXOFRE), "Red", "Enxofre") eq(dono(M, IPECAC), "Red", "Ipecac") eq(preso(M), false, "livre") end)
T("Detonador: item da Loja tambem esta em jogo", function(M) loja(M, 1, ENXOFRE) item(M, "Blue", DETONADOR) ativa(M, "Blue", DETONADOR) opta(M, "Enxofre") opta(M, "Enxofre", "Red") M.passar(4) eq(naLoja(M, ENXOFRE), nil, "saiu") eq(M.G.FS4.Shop.getCardInSlot(1) ~= nil, true, "reposta") end)
T("Detonador: X nao vota, salvar reabre, ausente perde o voto", function(M, FS4) item(M, "Blue", DETONADOR) item(M, "Red", ENXOFRE) ativa(M, "Blue", DETONADOR) FS4.CardEngine.closeChoice("Blue") eq(escolha(M) ~= nil, true, "X") D(M).pendingChoices = {} salva(M) M.passar(3) opta(M, "Enxofre") M.Player.Red.seated = false eq(preso(M), false, "ausente") M.passar(3) eq(dono(M, ENXOFRE), nil, "destruido") end)
T("Detonador: o item votado sai antes do fim", function(M, FS4) item(M, "Blue", DETONADOR) item(M, "Red", ENXOFRE) item(M, "Red", IPECAC, 5) ativa(M, "Blue", DETONADOR) opta(M, "Enxofre") FS4.TableAPI.discardCard(M.obj(ENXOFRE), "TREASURE", true) M.passar(2) opta(M, "Ipecac", "Red") M.passar(3) eq(preso(M), false, "livre") eq(dono(M, IPECAC), "Red", "empate 1 a 1") end)

-- Lemegeton ---------------------------------------------------------------------------------------------------------------
T("Lemegeton: 1 tesouro agora, e destroi 1 item seu quando o SEU turno acabar", function(M, FS4)
    M.darItem("Blue", 2, LEMEGETON) item(M, "Blue", ENXOFRE, 5) item(M, "Red", IPECAC) local t = tesouros(M, "Blue") ativa(M, "Blue", LEMEGETON) M.passar(3) eq(tesouros(M, "Blue"), t + 1, "ganhou") eq(escolha(M), nil, "ainda nao") vira(M) FS4.CardEngine.closeChoice("Blue") eq(escolha(M) ~= nil, true, "obrigatorio")
    for _, o in ipairs(escolha(M).choices) do if o.label:find("Ipecac") then error("so itens seus") end end salva(M) opta(M, "Enxofre") M.passar(2) eq(dono(M, ENXOFRE), nil, "destruido") eq(tesouros(M, "Blue"), t, "um a menos") vira(M) vira(M) eq(escolha(M), nil, "so uma vez")
end)
T("Lemegeton: ativado na vez de outro, espera o seu turno", function(M) vira(M) M.darItem("Blue", 2, LEMEGETON) ativa(M, "Blue", LEMEGETON) M.passar(3) vira(M) eq(escolha(M), nil, "turno do Red") vira(M) eq(escolha(M) ~= nil, true, "turno do Blue") eq(preso(M, "Red"), true, "Red espera") opta(M, "Destruir") eq(preso(M, "Red"), false, "livre") end)

-- Adubo -------------------------------------------------------------------------------------------------------------------
T("Adubo: o proximo loot de qualquer jogador vem inteiro do descarte, ate onde houver carta", function(M, FS4)
    item(M, "Blue", ADUBO) semLoot(M, "Blue") M.passar(1) local h = mao(M, "Blue") ativa(M, "Blue", ADUBO) M.passar(1) eq(mao(M, "Blue"), h, "ativar nao da loot") local d = FS4.TableAPI.getDiscardObject("LOOT") local ordem = {} for _, x in ipairs(d.tag == "Deck" and d.getObjects() or { { guid = d.getGUID() } }) do ordem[#ordem + 1] = x.guid end
    local topoDescarte = #ordem > 0 and d.takeObject and ordem[#ordem] or d.getGUID() salva(M) local r = mao(M, "Red") daLoot(M, "Red", 2) local n = math.min(2, #ordem) eq(mao(M, "Red"), r + n, "so do descarte") eq(temNaMao(M, "Red", topoDescarte), true, "uma veio do topo do descarte")
    local d2 = FS4.TableAPI.getDiscardObject("LOOT") eq(d2 and (d2.tag == "Deck" and #d2.getObjects() or 1) or 0, #ordem - n, "sairam do descarte")
end)
T("Adubo: com o descarte vazio nao vem carta e o efeito acaba", function(M, FS4) item(M, "Blue", ADUBO) ativa(M, "Blue", ADUBO) local d = FS4.TableAPI.getDiscardObject("LOOT") if d then d.setPosition({ 70, 2, 70 }) end M.passar(1) local h = mao(M, "Blue") daLoot(M, "Blue", 1) eq(mao(M, "Blue"), h, "nada") daLoot(M, "Blue", 1) eq(mao(M, "Blue"), h + 1, "o seguinte vem do baralho") end)

-- Aranha Mutante ----------------------------------------------------------------------------------------------------------
T("Aranha: o proximo dado de outro jogador vira 4, e voce escolhe", function(M, FS4)
    item(M, "Blue", ARANHA) ativa(M, "Blue", ARANHA) eq(escolha(M), nil, "nada ainda") dado(M, "Red", { 1, 6, 3, 2 }) eq(escolha(M, "Red"), nil, "Red nao escolhe") resolve(M) eq(pilha(M), 1, "a Pilha espera") salva(M) opta(M, "3") eq(topo(M).rollBase, 3, "valor") resolve(M) dado(M, "Red", { 1, 6, 3, 2 }) eq(topo(M).dice, nil, "so uma vez")
end)
T("Aranha: vale no ataque e em carta que rola na hora", function(M) por(M, 1, COMUM) item(M, "Blue", ARANHA) ativa(M, "Blue", ARANHA) luta(M) rola(M, { 1, 2, 5, 6 }) opta(M, "6") local v = hp(M, 1) resolve(M) eq(hp(M, 1), v - 1, "acertou") efeito(M, "Blue", { kind = "rechargeSelf", cardGuid = ARANHA }) ativa(M, "Blue", ARANHA) local b = moedas(M, "Blue") M.dado = { 1, 2, 5, 3 } efeito(M, "Blue", { kind = "woodenNickelRoll" }) M.dado = nil opta(M, "5") resolve(M) eq(moedas(M, "Blue"), b + 5, "moedas") end)
T("Aranha: rerrolar antes da escolha rola 4 de novo; depois, 1", function(M, FS4) item(M, "Blue", ARANHA) ativa(M, "Blue", ARANHA) dado(M, "Red", { 1, 6, 3, 2 }) M.dado = { 4, 5, 1, 2 } FS4.Stack.rerollTop("Red") M.dado = nil M.passar(0.3) opta(M, "4") eq(topo(M).rollBase, 4, "novo") M.dado = { 2 } FS4.Stack.rerollTop("Red") M.dado = nil M.passar(0.3) eq(topo(M).dice, nil, "1 dado") end)
T("Aranha: com a Assombracao, sao 4 dados e escolhe o dono da Aranha", function(M) por(M, 1, ASSOMBRA) item(M, "Blue", ARANHA) ativa(M, "Blue", ARANHA) dado(M, "Blue", { 1, 6, 3, 2 }) eq(escolha(M, "Red"), nil, "Red") opta(M, "6") eq(topo(M).rollBase, 6, "valor") resolve(M) dado(M, "Blue", { 1, 6 }) opta(M, "1", "Red") eq(topo(M).rollBase, 1, "volta a Assombracao") end)

-- Olho do Guppy -----------------------------------------------------------------------------------------------------------
local function escondida(M, c, de) for _, o in ipairs(M.Player[c].getHandObjects()) do local achou = false for _, x in ipairs(o._d.escondida or {}) do if x == de then achou = true end end if not achou then return false end end return true end
T("Olho do Guppy: revela a mao dos outros e esconde a do dono", function(M, FS4)
    M.G.Hands = { hiding = 1 } daLoot(M, "Blue", 2) daLoot(M, "Red", 2) item(M, "Blue", OLHO) M.passar(2) eq(M.G.Hands.hiding, 3, "maos abertas") eq(escondida(M, "Blue", "Red"), true, "mao do Blue") eq(escondida(M, "Red", "Blue"), false, "mao do Red") daLoot(M, "Blue", 2) eq(escondida(M, "Blue", "Red"), true, "cartas novas")
    local carta = M.Player.Blue.getHandObjects()[1] carta.setPosition({ 60, 2, 60 }) M.passar(3) eq(#(carta._d.escondida or {}), 0, "carta que saiu da mao aparece") FS4.TableAPI.discardCard(M.obj(OLHO), "TREASURE", true) M.passar(3) eq(M.G.Hands.hiding, 1, "voltou ao normal") eq(escondida(M, "Blue", "Red"), false, "sem marca")
end)
T("Olho do Guppy: com dois donos, todas as maos ficam reveladas", function(M) M.G.Hands = { hiding = 1 } daLoot(M, "Blue", 2) daLoot(M, "Red", 2) item(M, "Blue", OLHO) item(M, "Red", MASSA) ativa(M, "Red", MASSA) opta(M, "Olho", "Red") M.passar(3) eq(M.G.Hands.hiding, 3, "abertas") eq(escondida(M, "Blue", "Red"), false, "Blue") eq(escondida(M, "Red", "Blue"), false, "Red") end)

-- P.h.d. ------------------------------------------------------------------------------------------------------------------
T("PhD: soma ou tira 1 na sua rolagem que nao e de ataque", function(M, FS4)
    item(M, "Blue", PHD) dado(M, "Blue", { 4 }) resolve(M) eq(pilha(M), 1, "espera") opta(M, "+1") eq(FS4.Stack.formatRollValue(topo(M)):sub(1, 1), "5", "somou") eq(escolha(M), nil, "uma vez") resolve(M) eq(pilha(M), 0, "resolveu")
    dado(M, "Blue", { 4 }) opta(M, "-1") eq(FS4.Stack.formatRollValue(topo(M)):sub(1, 1), "3", "tirou") resolve(M) dado(M, "Blue", { 4 }) FS4.CardEngine.closeChoice("Blue") eq(FS4.Stack.formatRollValue(topo(M)):sub(1, 1), "4", "X deixa como esta") resolve(M) dado(M, "Red", { 4 }) eq(escolha(M), nil, "dado de outro") resolve(M) eq(pilha(M), 0, "Red resolve")
end)
T("PhD: nao vale na rolagem de ataque", function(M) por(M, 1, COMUM) item(M, "Blue", PHD) luta(M) rola(M, 4) eq(escolha(M), nil, "janela") resolve(M) eq(pilha(M), 0, "resolveu") dado(M, "Blue", { 3 }) eq(escolha(M), nil, "dado fisico no ataque") end)
T("PhD: vale em carta que rola na hora", function(M) item(M, "Blue", PHD) local b = moedas(M, "Blue") M.dado = 4 efeito(M, "Blue", { kind = "woodenNickelRoll" }) M.dado = nil salva(M) opta(M, "+1") resolve(M) eq(moedas(M, "Blue"), b + 5, "moedas") end)
T("PhD: depois da escolha da Aranha, e de novo ao rerrolar", function(M, FS4) item(M, "Blue", PHD) item(M, "Blue", ARANHA, 5) ativa(M, "Blue", ARANHA) dado(M, "Blue", { 1, 6, 3, 2 }) opta(M, "3") opta(M, "+1") M.dado = { 2 } FS4.Stack.rerollTop("Blue") M.dado = nil M.passar(0.3) opta(M, "+1") eq(FS4.Stack.formatRollValue(topo(M)):sub(1, 1), "3", "2 + 1") end)
T("PhD: salva da morte com o Colar no 4 e com o Ankh no 5", function(M) item(M, "Red", PHD) item(M, "Red", COLAR, 5) M.dado = 4 efeito(M, "Red", { kind = "killPlayer" }) M.dado = nil eq(vida(M, "Red"), 1, "Colar") M.obj(COLAR).setPosition({ 60, 2, 60 }) item(M, "Red", ANKH, 6) M.dado = 5 efeito(M, "Red", { kind = "killPlayer" }) M.dado = nil eq(vida(M, "Red"), 1, "Ankh") end)

-- Grupo B: ganhar, roubar e receber ----------------------------------------------------------------------------------------
T("Moeda Falsificada: +1 ao ganhar, nada ao roubar ou receber", function(M, FS4) item(M, "Blue", FALSA) daMoedas(M, "Blue", 0) daMoedas(M, "Red", 9) FS4.TableAPI.changeCoins("Blue", 2) eq(moedas(M, "Blue"), 3, "ganhou") efeito(M, "Red", { kind = "stealCoins", amount = 2, casterColor = "Blue" }) eq(moedas(M, "Blue"), 5, "roubou") end)
T("Ficha de Poker: roubo nao conta como o 1o ganho", function(M, FS4) item(M, "Blue", FICHA) daMoedas(M, "Blue", 0) daMoedas(M, "Red", 9) D(M).coinGainCountThisTurn = {} efeito(M, "Red", { kind = "stealCoins", amount = 2, casterColor = "Blue" }) eq(moedas(M, "Blue"), 2, "roubou") eq(pilha(M), 0, "sem dado") FS4.TableAPI.changeCoins("Blue", 3) eq(pilha(M), 1, "o ganho rola") resolve(M, 5) eq(moedas(M, "Blue"), 8, "dobro") end)
T("Bum-Bo: moeda roubada nao vira nivel", function(M) item(M, "Blue", BUMBO) daMoedas(M, "Blue", 0) daMoedas(M, "Red", 9) efeito(M, "Red", { kind = "stealCoins", amount = 2, casterColor = "Blue" }) eq(moedas(M, "Blue"), 2, "moedas") eq(pontos(M, BUMBO), 0, "nivel") end)
T("Ima: cada ganho de outro jogador da 1c ao dono", function(M, FS4)
    item(M, "Blue", IMA) for _, c in ipairs(TRES) do daMoedas(M, c, 5) end FS4.TableAPI.changeCoins("Red", 3) eq(moedas(M, "Red"), 7, "Red") eq(moedas(M, "Blue"), 6, "Blue") FS4.TableAPI.changeCoins("Blue", 3) eq(moedas(M, "Blue"), 9, "o dono nao paga") FS4.TableAPI.changeCoins("Red", -2) eq(moedas(M, "Blue"), 9, "perder nao conta")
    efeito(M, "Green", { kind = "stealCoins", amount = 2, casterColor = "Red" }) eq(moedas(M, "Blue"), 9, "roubar nao conta") eq(moedas(M, "Red"), 7, "Red inteiro")
end, TRES)
T("Ima: receber nao liga a Moeda Falsificada nem a Ficha, e o ganho pela Ficha tambem paga", function(M, FS4) item(M, "Blue", IMA) item(M, "Blue", FALSA, 5) item(M, "Red", FICHA) daMoedas(M, "Blue", 0) daMoedas(M, "Red", 0) D(M).coinGainCountThisTurn = {} FS4.TableAPI.changeCoins("Red", 3) eq(moedas(M, "Blue"), 0, "ainda nao") resolve(M, 6) eq(moedas(M, "Red"), 5, "6 menos 1") eq(moedas(M, "Blue"), 1, "Blue") end)

T("Divorcio: a vitima da metade das moedas, dos loots e 1 item, a escolha dela", function(M, FS4)
    item(M, "Blue", DIVORCIO) item(M, "Red", ENXOFRE) item(M, "Red", IPECAC, 5) semLoot(M, "Red") daLoot(M, "Red", 5) semLoot(M, "Blue") daMoedas(M, "Blue", 1) daMoedas(M, "Red", 7) local fica = M.Player.Red.getHandObjects()[1].getGUID()
    ativa(M, "Blue", DIVORCIO) if mira(M) then aponta(M, "Red") end eq(moedas(M, "Red"), 4, "Red fica com 4") eq(moedas(M, "Blue"), 4, "Blue recebe 3") salva(M)
    for _ = 1, 2 do local ch = escolha(M, "Red").choices local i = 1 while ch[i].targetGuid == fica do i = i + 1 end FS4.CardEngine.pickChoice("Red", i) M.passar(1) end eq(mao(M, "Blue"), 2, "2 loots") eq(mao(M, "Red"), 3, "sobram 3") eq(temNaMao(M, "Red", fica), true, "a vitima escolheu")
    FS4.CardEngine.closeChoice("Red") opta(M, "Ipecac", "Red") M.passar(2) eq(dono(M, IPECAC), "Blue", "item") eq(dono(M, ENXOFRE), "Red", "o outro fica") eq(dono(M, DIVORCIO), nil, "a carta foi destruida") eq(preso(M), false, "livre")
end)
T("Divorcio: vitima sem nada, e vitima ausente", function(M) item(M, "Blue", DIVORCIO) semLoot(M, "Red") daMoedas(M, "Red", 1) ativa(M, "Blue", DIVORCIO) if mira(M) then aponta(M, "Red") end eq(moedas(M, "Red"), 1, "metade de 1 e 0") eq(escolha(M, "Red"), nil, "janela") eq(preso(M), false, "livre")
    item(M, "Blue", DIVORCIO, 6) item(M, "Red", ENXOFRE) item(M, "Red", IPECAC, 5) ativa(M, "Blue", DIVORCIO) if mira(M) then aponta(M, "Red") end eq(preso(M), true, "espera") M.Player.Red.seated = false eq(preso(M), false, "ausente da o primeiro") M.passar(2) eq(dono(M, ENXOFRE), "Blue", "item") end)

-- Grupo B: dano e ataque em combate ----------------------------------------------------------------------------------------
local function atacaJogador(M, de, em, n) D(M).combat = { active = true, targetColor = em, attackerColor = de, monsterName = em, monsterHP = vida(M, em), rollNeeded = 2, monsterSouls = 0 } ataca(M, n) end
T("Placenta: sem dano de combate no 4, atacando ou sendo atacado", function(M) por(M, 1, COMUM) item(M, "Blue", PLACENTA) M.passar(1) daVida(M, "Blue", 5) luta(M) D(M).combat.rollNeeded = 5 M.G.FS4.State.data.monsterRollModAll = 3 ataca(M, 4) eq(vida(M, "Blue"), 5, "4") ataca(M, 2) eq(vida(M, "Blue") < 5, true, "2 machuca") end)
T("Placenta: quem e atacado por jogador nao sofre no 4", function(M) item(M, "Red", PLACENTA) M.passar(1) daVida(M, "Red", 5) atacaJogador(M, "Blue", "Red", 4) eq(vida(M, "Red"), 5, "4") ataca(M, 5) eq(vida(M, "Red"), 4, "5") end)
T("Aureola: protege no 1 e no 6", function(M) item(M, "Red", AUREOLA) daVida(M, "Red", 5) atacaJogador(M, "Blue", "Red", 6) eq(vida(M, "Red"), 5, "6") ataca(M, 5) eq(vida(M, "Red"), 4, "5") end)
T("Aureola: atacando monstro, protege no 1", function(M) por(M, 1, COMUM) item(M, "Blue", AUREOLA) luta(M) ataca(M, 1) eq(vida(M, "Blue"), 2, "1") end)
T("Placenta e Aureola valem para quem ataca junto", function(M) for _, x in ipairs({ { PLACENTA, 4 }, { AUREOLA, 1 } }) do por(M, 1, ULTRA) item(M, "Red", x[1]) M.passar(1) daVida(M, "Red", 5) luta(M) D(M).monsterRollModAll = 2 ataca(M, 6) resolve(M, x[2]) eq(vida(M, "Red"), 5, x[1]) M.G.FS4.Combat.endCombat("x", true) M.obj(x[1]).setPosition({ 60, 2, 60 }) M.passar(1) end end)
for _, x in ipairs({ { ENXOFRE, 1 }, { POLIFEMO, 2 }, { IPECAC, 1 }, { ABADDON, 3 }, { FACA, 1 } }) do
    T("Ataque +" .. x[2] .. " (" .. x[1] .. ") conta para quem ataca junto, e a espadinha mostra", function(M) por(M, 1, ULTRA) item(M, "Red", x[1]) local a = ataque(M, "Red") luta(M) M.passar(0.5) eq(ataque(M, "Red"), a + x[2], "espadinha") ataca(M, 6) local v = hp(M, 1) resolve(M, 6) eq(v - hp(M, 1), a + x[2] + (x[1] == FACA and 1 or 0), "dano (a Faca causa mais 1 no 6)") M.G.FS4.Combat.endCombat("x", true) M.passar(1) eq(ataque(M, "Red"), a, "acabou") end)
end

print(ok .. " ok, " .. falhas .. " falhas")
if falhas > 0 then error(falhas .. " teste(s) falharam", 0) end
