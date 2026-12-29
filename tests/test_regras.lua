-- ============================================================================
-- test_regras.lua — Etapa R: seis regras corrigidas, Ehwaz, Contato de emergencia, almas em monte e a pergunta de trocar a Sala.
-- Uso: python tests/run_real.py test_regras.lua [parte do nome, ou 1/4, 2/4...]
-- ============================================================================
local SACOLA, GUDE, MASSA, HERANCA, DIPLOPIA, MARTELO = "6a71c9", "4bb6cf", "79d4c2", "a1d84e", "de35a9", "d36db6"
local DETONADOR, LEMEGETON, ADUBO, ARANHA, OLHO, PHD = "e99280", "792bca", "cd60a2", "d656ed", "975ef5", "9fdf4b"
local FALSA, FICHA, IMA, DIVORCIO, PLACENTA, AUREOLA = "0792fd", "4ff95c", "c16589", "162a3c", "97ed01", "8f9a76"
local COMUM, COMUM2, ULTRA, ASSOMBRA, SOMBRA = "f198c7", "c8a342", "9c8b15", "bebd38", "c7a9e6"
local FERA = "0203de"
local FILTRO = ARGS[1]
local PARTE, PARTES = tostring(FILTRO):match("^(%d+)/(%d+)$")
PARTE, PARTES = tonumber(PARTE), tonumber(PARTES)
local ok, falhas, comecar, contagem = 0, 0, true, 0

-- suave = quantos segundos cada carta leva para chegar (padrao 0,3; no jogo passa de 1 s)
local function T(nome, f, jogadores, suave)
    -- "2/4" roda so a segunda de quatro partes: quatro partes ao mesmo tempo terminam bem antes no Lua do jogo
    if PARTE then
        contagem = contagem + 1
        if contagem % PARTES ~= PARTE % PARTES then return end
    elseif FILTRO and not nome:find(FILTRO, 1, true) then return end
    local M = MESA.nova({ jogadores = jogadores, suave = suave })
    if comecar then M.comecar("Blue") end
    local certo, e = pcall(f, M, M.G.FS4)
    if certo then M.passar(3) end
    if certo and #M.erros > 0 then certo, e = false, M.erros[1] end
    if certo then ok = ok + 1 else falhas = falhas + 1 end
    print((certo and "ok    " or "FALHA ") .. nome .. (certo and "" or "  -> " .. tostring(e)))
end
local function eq(a, b, m) if a ~= b then error((m or "valor") .. " = " .. tostring(a) .. ", esperado " .. tostring(b), 2) end end

local TRES, QUATRO = { "Blue", "Red", "Green" }, { "Blue", "Red", "Green", "Yellow" }
local function D(M) return M.G.FS4.State.data end
local function daVida(M, c, v) M.contador(c, "Vida").call("setValue", v) M.passar(0.3) end
local function moedas(M, c) return M.G.FS4.TableAPI.getCoins(c) end
local function mao(M, c) return #M.Player[c].getHandObjects() end
local function info(M, s) return M.G.FS4.Combat.getMonsterInfo(s) end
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
local function bate(M, s, n, cor) return M.G.FS4.Combat.hitMonster({ slotId = s, amount = n, color = cor or "Blue", source = "teste", name = "alvo" }) end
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
local function efeito(M, c, e) M.G.FS4.CardEngine.executeEffect(e, c, "teste") M.passar(1) end
local function tesouros(M, c) local n = 0 for i = 3, 14 do local p = M.G.PONTOS[c][i] if M.G.FS4.TableAPI.getTopCardAt({ x = p[1], y = p[2], z = p[3] }, 1.35) then n = n + 1 end end return n end
-- Gira a carta (como o jogador faz) e resolve a ativacao na Pilha
local function gira(M, c, g) M.girar(M.obj(g), c) M.passar(0.3) end
local function ativa(M, c, g) gira(M, c, g) resolve(M) M.passar(0.5) end
local function dono(M, g) local o = M.obj(g) return o and (M.G.FS4.CardButtons.findCardOwner(o)) or nil end
local function pontos(M, g, v) if v then M.G.FS4.CustomCards.setCounters(g, v) end return M.G.FS4.CustomCards.getCounters(g) end
local function loja(M, s, g) local o = M.G.FS4.Shop.getCardInSlot(s) if o then o.setPosition({ 60 + s * 5, 2, 60 }) end local p = M.G.FS4.Config.SHOP_SLOTS[s].pos M.trazer(g, { p.x, 2, p.z }, 180) M.passar(1) end
local function dado(M, c, valores) M.dado = { valores[2], valores[3], valores[4] } if not valores[2] then M.dado = nil end M.G.FS4_onDiceRolled({ color = c, value = valores[1] }) M.dado = nil M.passar(0.3) end
local function daLoot(M, c, n) M.G.FS4.TableAPI.drawLootToPlayer(c, n) M.passar(2) end
-- Personagem no lugar 1, sem o item inicial que o jogo entrega junto (ocuparia o lugar 2)
local function pers(M, c, g)
    item(M, c, g, 1) M.passar(2)
    local p = M.G.PONTOS[c][2]
    local o = M.G.FS4.TableAPI.getTopCardAt({ x = p[1], y = p[2], z = p[3] }, 1.35)
    if o then o.setPosition({ 70, 2, 70 }) M.passar(1.5) end
end
local function semLootMao(M, c) for _, o in ipairs(M.Player[c].getHandObjects()) do o.setPosition({ 60, 2, 70 }) end M.passar(0.5) end
local function nMao(M, c, n) semLootMao(M, c) if n > 0 then daLoot(M, c, n) M.passar(n * 0.3) end eq(mao(M, c), n, "preparo da mao de " .. c) end
local function paga(M, c, g, i) M.G["FS4_CB_Pay" .. i](M.obj(g), c) M.passar(0.5) end
local function pesado(M, c, g) return M.G.FS4.CardButtons.isCardTapped(M.obj(g), c) end
local function fere(M, c, n) M.G.FS4.CardEngine.dealNonCombatDamageToPlayer(c, n, "teste") M.passar(0.5) end
local function mata(M, c) fere(M, c, 20) M.passar(1.5) end
local function nDesc(M, k) local o = M.G.FS4.TableAPI.getDiscardObject(k) if not o then return 0 end return o.tag == "Deck" and #o.getObjects() or 1 end
local SACO, NAVALHA, BOOM, FUNDIDORA, DADO6, BONUS_A, MALDICAO = "ab06ff", "a6f499", "175c4f", "53083c", "fc0b0f", "46aebd", "06ddef"
-- Poe a carta na mao de c e joga; fica na Pilha
local function joga(M, g, c)
    c = c or "Blue"
    local o = M.trazer(g, { 60, 2, 60 }) M.passar(0.5) o.deal(1, c) M.passar(1)
    if c == D(M).activeColor then D(M).lootPlaysRemaining = 3 else D(M).extraLootPlays[c] = 3 end
    M.G.FS4.CardButtons.playLootFromHand(M.obj(g), c) M.passar(0.3)
    eq(topo(M) and topo(M).cardGuid, g, "loot na Pilha")
end
local function resLoot(M, c) M.G.FS4.Stack.resolveTop(c or "Blue") M.passar(1.2) end
local function usa(M, g, c) joga(M, g, c) resLoot(M, c) end
local function noDesc(M, k, g)
    local o = M.G.FS4.TableAPI.getDiscardObject(k) if not o then return false end
    if o.tag ~= "Deck" then return o.getGUID() == g end
    for _, x in ipairs(o.getObjects()) do if x.guid == g then return true end end
    return false
end
local function descarta(M, k, g) M.trazer(g, { 60, 2, 60 }) M.passar(0.5) M.G.FS4.TableAPI.discardCard(M.obj(g), k, true) M.passar(1) eq(noDesc(M, k, g), true, "preparo do descarte") end
local function alma(M, c, g) M.trazer(g, { 60, 2, 60 }) M.passar(0.5) M.G.FS4.BonusSouls.awardCard(M.obj(g), c, "teste") M.passar(2) end
local function tem(M, texto, c) local e = escolha(M, c) if not e then return false end
    local l = e.choices[#e.choices].kind == "choicePage" and e.choices[#e.choices].all or e.choices
    for _, o in ipairs(l) do if o.label:find(texto, 1, true) then return true end end return false end
local function nomeDe(M, g) return M.G.FS4.CardsDB[g].nome end

-- ============================================================================
-- COMBATE: quem morre antes do golpe nao aplica o golpe
-- ============================================================================

local function daMoedas(M, c, v) M.contador(c, "Moedas").call("FS4_alterarMoedas", { delta = v - moedas(M, c) }) M.passar(0.5) end
local function morto(M, c) return (D(M).pendingDeaths or {})[c] end
-- Gira a carta do dono sem ativar nada (preparo)
local function deita(M, c, g) M.obj(g).setRotation({ 0, M.G.FS4.Config.COLOR_INFO[c].rotY + 90, 0 }) M.passar(0.5) eq(pesado(M, c, g), true, "preparo: deitada") end
-- Item deitado na mesa de c, com 2 pontos
local function gasto(M, c, g, i) item(M, c, g, i) deita(M, c, g) pontos(M, g, 2) end
local function chegou(M, c, g) M.passar(3) eq(dono(M, g), c, "dono") eq(pesado(M, c, g), true, "continua desativado na mesa de " .. c) eq(pontos(M, g), 2, "pontos") end
local function entrega(M, g, de, c) efeito(M, de, { kind = "transferCardGuidToPlayer", targetGuid = g, destColor = c }) end
local function naMao(M, g, c) for _, o in ipairs(M.Player[c].getHandObjects()) do if o.getGUID() == g then return true end end return false end
local function poeNaMao(M, g, c) M.trazer(g, { 60, 2, 60 }) M.passar(0.5) M.obj(g).deal(1, c) M.passar(1) eq(naMao(M, g, c), true, "preparo da mao") end
-- O jogador arrasta a carta da mao e solta
local function solta(M, g, c, p) local o = M.obj(g) o.setLock(true) o.setPosition({ p[1], 6, p[3] }) M.passar(0.5) o.setLock(false) o.setPosition(p) M.soltou(c, o) M.passar(2.5) end
local function descarteLoot(M) local p = M.G.FS4.Config.DECKS.LOOT.discardPos return { p.x, 2.2, p.z } end
local function livre(M, c, i) local p = M.G.PONTOS[c][i] return { p[1], 1.9, p[3] } end
local function jogadas(M, c) if c == D(M).activeColor then return D(M).lootPlaysRemaining or 0 end return D(M).extraLootPlays[c] or 0 end
local function semJogada(M) D(M).lootPlaysRemaining = 0 D(M).extraLootPlays = {} end
local function cobre(M, g) M.porMonstro(1, g) M.passar(2.5) eq(M.obj(COMUM), nil, "preparo: virou monte") eq(info(M, 1).guid, g, "preparo: o de cima") end
local BOMBA, FALSA2, ITEM, ITEM2 = "f84102", "0792fd", SACO, NAVALHA

-- ALMAS E RECOMPENSA ---------------------------------------------------------------------------------
T("Ultra Greed: morto por outro jogador, 40c para quem matou e alma para o jogador ativo", function(M)
    por(M, 1, ULTRA, 1) local b, r = moedas(M, "Blue"), moedas(M, "Red") bate(M, 1, 1, "Red") M.passar(5)
    eq(moedas(M, "Red"), r + 40, "Red") eq(moedas(M, "Blue"), b, "Blue") eq(almas(M, "Blue"), 1, "alma do ativo") eq(almas(M, "Red"), 0, "alma de quem matou")
end)
T("Gus: morto por outro jogador, a alma e do jogador ativo", function(M)
    sala(M, "6f4e00") D(M).itemDamage["6f4e00"] = 8 M.G.FS4.Combat.startItemAttack("6f4e00", "Blue") M.passar(0.3) resolve(M, 5) rola(M, 1) resolve(M) eq(topo(M).ownerColor, "Red", "Red ataca junto") resolve(M, 6) M.passar(8)
    eq(almas(M, "Blue"), 1, "alma do ativo") eq(almas(M, "Red"), 0, "alma de quem matou") eq(tesouros(M, "Blue") >= 1 and tesouros(M, "Red") >= 1, true, "um tesouro para cada")
    local texto = M.G.JSON.encode(M.G.FS4.CardsDB["6f4e00"]) eq(texto:find("+1 alma", 1, true) ~= nil, true, "texto") eq(texto:lower():find("quem matou", 1, true), nil, "texto sem a regra velha")
end)

-- MAOZINHAS ------------------------------------------------------------------------------------------
T("Maozinhas: so no fim do turno do proprio dono", function(M)
    item(M, "Red", "b00de2", 15) nMao(M, "Red", 5) nMao(M, "Blue", 5) vira(M) eq(escolha(M, "Red"), nil, "fim do turno do Blue") eq(escolha(M), nil, "Blue nao tem a Maldicao") eq(mao(M, "Red") >= 5, true, "mao inteira")
    nMao(M, "Red", 5) vira(M) for _ = 1, 3 do M.G.FS4.CardEngine.pickChoice("Red", 1) M.passar(1) end eq(mao(M, "Red"), 2, "fim do turno do Red") eq(escolha(M, "Red"), nil, "acabou")
end)

-- ITEM QUE MUDA DE DONO ------------------------------------------------------------------------------
T("Entregue: desativado continua desativado em mesa de qualquer angulo, com os pontos; em pe chega em pe", function(M)
    gasto(M, "Blue", ITEM) local de = "Blue" for _, c in ipairs({ "Green", "Teal", "Orange", "Yellow", "Red" }) do entrega(M, ITEM, de, c) chegou(M, c, ITEM) de = c end
    M.obj(ITEM).setRotation({ 0, M.G.FS4.Config.COLOR_INFO.Red.rotY, 0 }) M.passar(0.5) entrega(M, ITEM, "Red", "Teal") M.passar(3) eq(pesado(M, "Teal", ITEM), false, "em pe") eq(pontos(M, ITEM), 2, "pontos") eq(pilha(M), 0, "nada ativou")
end, { "Blue", "Red", "Green", "Yellow", "Teal", "Orange" })
T("Entregue: carta de dois lados de jogo (Anima Sola) nao desvira", function(M)
    item(M, "Blue", "3dcef8") local o = M.obj("3dcef8") o.setRotation({ 0, M.G.FS4.Config.COLOR_INFO.Blue.rotY + 90, 180 }) M.passar(0.5) entrega(M, "3dcef8", "Blue", "Red") M.passar(3) eq(dono(M, "3dcef8"), "Red", "dono")
    eq(math.abs(M.obj("3dcef8").getRotation().z % 360 - 180) < 60, true, "verso") eq(pesado(M, "Red", "3dcef8"), true, "desativada")
end)
T("Roubo: Pague para Jogar e a escolha de roubar levam o item como esta", function(M)
    gasto(M, "Red", ITEM) efeito(M, "Blue", { kind = "stealPlayerItem" }) opta(M, nomeDe(M, ITEM)) chegou(M, "Blue", ITEM)
    gasto(M, "Red", ITEM2) efeito(M, "Red", { kind = "stealChosenItem", casterColor = "Blue" }) opta(M, nomeDe(M, ITEM2)) chegou(M, "Blue", ITEM2)
end)
T("O Diabo: o item roubado vem como esta", function(M) gasto(M, "Red", ITEM) efeito(M, "Blue", { kind = "devilStealPick", targetGuid = ITEM }) chegou(M, "Blue", ITEM) end)
T("Papeis do Divorcio: o item dado vai como esta", function(M)
    item(M, "Blue", DIVORCIO) gasto(M, "Red", ITEM) semLootMao(M, "Red") daMoedas(M, "Red", 0) ativa(M, "Blue", DIVORCIO) if mira(M) then aponta(M, "Red") end
    if escolha(M, "Red") then opta(M, nomeDe(M, ITEM), "Red") end chegou(M, "Blue", ITEM)
end)
T("Moeda do Keeper: girada para usar, chega desativada em quem a recebe", function(M)
    item(M, "Blue", "3888a4") M.passar(2.5) ativa(M, "Blue", "3888a4") opta(M, "Verde") M.passar(3) eq(dono(M, "3888a4"), "Green", "dono") eq(pesado(M, "Green", "3888a4"), true, "desativada") eq(pontos(M, "3888a4"), 1, "ponto")
end, TRES)
T("Alma Amaldicoada: passa adiante como esta", function(M) gasto(M, "Blue", "38091b") vira(M) opta(M, "Verde") M.passar(3) eq(dono(M, "38091b"), "Green", "dono") eq(pontos(M, "38091b"), 2, "pontos") end, TRES)
T("Assombradas: dadas na morte como estao", function(M) gasto(M, "Red", "8b2bea") mata(M, "Red") opta(M, "Verde", "Red") chegou(M, "Green", "8b2bea") end, TRES)
T("Battle Royale: o item do morto vai para o ativo como esta", function(M)
    sala(M, "acbda9") gasto(M, "Red", ITEM) M.G.FS4.Combat.startPlayerAttack("Red", "Blue") M.passar(0.5) eq(lutando(M), true, "preparo") daVida(M, "Red", 1) ataca(M, 6) M.passar(1.5)
    local n for i, it in ipairs(morto(M, "Red").items) do if it.guid == ITEM then n = i end end M.G.FS4.Combat.destroyItemForDeath("Red", n) chegou(M, "Blue", ITEM)
end)
T("Sacola do Keeper e as outras cartas que se dao: pelo mesmo caminho", function(M)
    item(M, "Blue", SACOLA) M.passar(3) deita(M, "Blue", SACOLA) daMoedas(M, "Blue", 9) paga(M, "Blue", SACOLA, 1) while pilha(M) > 0 do resolve(M) end if escolha(M) then opta(M, "Dar para") end M.passar(3) eq(dono(M, SACOLA), "Red", "dono") eq(pesado(M, "Red", SACOLA), true, "desativada")
end)
T("Isca: a troca mantem o estado das duas", function(M)
    item(M, "Blue", "769a3d") gasto(M, "Red", ITEM) ativa(M, "Blue", "769a3d") opta(M, nomeDe(M, ITEM)) chegou(M, "Blue", ITEM) eq(dono(M, "769a3d"), "Red", "a Isca foi") eq(pesado(M, "Red", "769a3d"), true, "a Isca girada continua girada")
end)
T("Da Loja (leilao, roubo e compra) o item chega carregado", function(M)
    loja(M, 1, ITEM) item(M, "Blue", MARTELO) daMoedas(M, "Red", 5) ativa(M, "Blue", MARTELO) opta(M, nomeDe(M, ITEM)) opta(M, "1¢", "Red") M.passar(4) eq(dono(M, ITEM), "Red", "leilao") eq(pesado(M, "Red", ITEM), false, "carregado")
    loja(M, 1, ITEM2) daMoedas(M, "Blue", 20) D(M).shopBuysRemaining = 1 M.G.FS4.Shop.buySlot(1, "Blue") M.passar(3) eq(dono(M, ITEM2), "Blue", "compra") eq(pesado(M, "Blue", ITEM2), false, "carregado")
end)
T("Dois tesouros ganhos juntos nao caem no mesmo espaco, mesmo com a carta lenta", function(M)
    local n = tesouros(M, "Blue") M.G.FS4.Combat.payRewards("Blue", { tesouros = 3 }, "teste") M.passar(6) eq(tesouros(M, "Blue"), n + 3, "tres espacos")
end, nil, 1.2)
T("Dois itens dados juntos a mesma pessoa ficam em espacos separados", function(M)
    item(M, "Red", ITEM) item(M, "Red", ITEM2, 5) for _, g in ipairs({ ITEM, ITEM2 }) do M.G.FS4.CardEngine.executeEffect({ kind = "transferCardGuidToPlayer", targetGuid = g, destColor = "Blue" }, "Red", "teste") end M.passar(5) eq(dono(M, ITEM), "Blue", "1o") eq(dono(M, ITEM2), "Blue", "2o")
end, nil, 1.2)

-- ADUBO ----------------------------------------------------------------------------------------------
local function pilhaDescarte(M, lista) local o = M.G.FS4.TableAPI.getDiscardObject("LOOT") if o then o.setPosition({ 75, 2, 75 }) M.passar(1) end for _, g in ipairs(lista) do descarta(M, "LOOT", g) end eq(nDesc(M, "LOOT"), #lista, "preparo do descarte") end
T("Adubo: o loot 3 inteiro sai do descarte, e o seguinte vem do baralho", function(M)
    pilhaDescarte(M, { BOMBA, "4206ed", "39d466", "c68ee3" }) item(M, "Blue", ADUBO) ativa(M, "Blue", ADUBO) semLootMao(M, "Red") daLoot(M, "Red", 3)
    eq(mao(M, "Red"), 3, "3 cartas") for _, g in ipairs({ "4206ed", "39d466", "c68ee3" }) do eq(naMao(M, g, "Red"), true, g) end eq(noDesc(M, "LOOT", BOMBA), true, "a de baixo ficou")
    daLoot(M, "Red", 1) eq(mao(M, "Red"), 4, "o seguinte") eq(noDesc(M, "LOOT", BOMBA), true, "do baralho")
end)
T("Adubo: com menos cartas no descarte, pega as que houver e o efeito acaba", function(M)
    pilhaDescarte(M, { BOMBA, "4206ed" }) item(M, "Blue", ADUBO) ativa(M, "Blue", ADUBO) semLootMao(M, "Red") salva(M) daLoot(M, "Red", 3) eq(mao(M, "Red"), 2, "so as 2") eq(nDesc(M, "LOOT"), 0, "descarte vazio") daLoot(M, "Red", 2) eq(mao(M, "Red"), 4, "o seguinte vem do baralho")
end)
T("Adubo: descarte vazio nao da carta, e o efeito acaba", function(M)
    pilhaDescarte(M, {}) item(M, "Blue", ADUBO) ativa(M, "Blue", ADUBO) semLootMao(M, "Red") daLoot(M, "Red", 2) eq(mao(M, "Red"), 0, "nada") daLoot(M, "Red", 2) eq(mao(M, "Red"), 2, "normal de novo")
end)

-- O aviso do comeco do turno (o mais novo do historico)
local function avisoDoTurno(M) for _, l in ipairs(D(M).log) do if tostring(l.title):find("TURNO #", 1, true) then return l.reason end end end
T("Adubo: descarte vazio na etapa de loot, e o aviso do turno nao manda puxar 1", function(M)
    pilhaDescarte(M, {}) item(M, "Blue", ADUBO) ativa(M, "Blue", ADUBO) semLootMao(M, "Red") vira(M)
    eq(D(M).activeColor, "Red", "vez") eq(mao(M, "Red"), 0, "0 loot") local aviso = avisoDoTurno(M)
    eq(aviso:find("puxe 1", 1, true), nil, aviso) eq(aviso:find("Adubo", 1, true) ~= nil, true, aviso)
end)

-- RECARREGAR COM VARIAS PAGINAS ----------------------------------------------------------------------
T("Recarregar 1 item: ao virar a pagina, quem ja ficou em pe sai da lista", function(M)
    for i, g in ipairs({ "cd60a2", "d656ed", "ab06ff", "e99280", "792bca" }) do item(M, "Blue", g, i + 3) M.obj(g).setRotation({ 0, M.G.FS4.Config.COLOR_INFO.Blue.rotY + 90, 0 }) end M.passar(1)
    local function opcoes() local t = {} for _, o in ipairs(D(M).pendingChoices.Blue.choices) do if o.label:find("Recarregar", 1, true) then t[o.targetGuid] = true end end return t end
    efeito(M, "Blue", { kind = "rechargeChosenItem" }) eq(D(M).pendingChoices.Blue.choices[4].label:find("Ver mais", 1, true) ~= nil, true, "5 itens dao 2 paginas")
    M.obj("792bca").setRotation({ 0, M.G.FS4.Config.COLOR_INFO.Blue.rotY, 0 }) M.G.FS4.CardEngine.pickChoice("Blue", 4) M.passar(0.5)
    eq(opcoes()["792bca"], nil, "o que ficou em pe") eq(opcoes()["e99280"], true, "o que continua deitado")
end)

-- ALMAS BONUS ----------------------------------------------------------------------------------------
T("Alma do Orgulho: o contador Pts volta ao carregar a partida, sem esperar o ponto seguinte", function(M)
    local p = M.G.FS4.Config.DECKS.SOUL.bonusSlots[1] local o = M.G.FS4.TableAPI.getTopCardAt(p, 1.2) if o then o.setPosition({ 60, 2, 70 }) end
    local alma = M.trazer(BONUS_A, { p.x, 1.8, p.z }, 180) M.passar(1.5) M.G.FS4.BonusSouls.onTreasureGained("Blue") M.passar(1)
    local function pontos() local b = alma.getButtons() return b and b[1] and b[1].label end
    eq(pontos(), "Pts: 1/6", "antes de salvar") local texto = M.G.onSave() alma.clearButtons() -- o TTS nao guarda os botoes
    M.G.onLoad(texto) M.passar(2) eq(pontos(), "Pts: 1/6", "depois de carregar")
end)

-- JOGAR LOOT PEDE JOGADA -----------------------------------------------------------------------------
T("Sem jogada: a carta solta no descarte volta para a mao, com aviso", function(M)
    local avisos, velho = "", M.G.FS4.Notifier.warnPlayer M.G.FS4.Notifier.warnPlayer = function(c, a, b) avisos = avisos .. c .. ":" .. tostring(a) return velho(c, a, b) end
    for _, c in ipairs({ "Blue", "Red" }) do semJogada(M) poeNaMao(M, BOMBA, c) solta(M, BOMBA, c, descarteLoot(M)) eq(naMao(M, BOMBA, c), true, "na mao de " .. c) eq(pilha(M), 0, "Pilha") eq(avisos:find(c .. ":Sem jogada", 1, true) ~= nil, true, "aviso") end
    D(M).extraLootPlays.Red = 1 solta(M, BOMBA, "Red", descarteLoot(M)) eq(topo(M) and topo(M).cardGuid, BOMBA, "com jogada, entra") eq(jogadas(M, "Red"), 0, "gastou")
end)
T("Sem jogada: pelo clique direito a carta fica na mao", function(M)
    for _, c in ipairs({ "Blue", "Red" }) do semJogada(M) poeNaMao(M, BOMBA, c) M.G.FS4.CardButtons.playLootFromHand(M.obj(BOMBA), c) M.passar(2) eq(naMao(M, BOMBA, c), true, "na mao de " .. c) eq(pilha(M), 0, "Pilha") end
end)
T("Sem jogada: o botao de jogar loot tambem recusa", function(M) semJogada(M) M.G.FS4.TurnEngine.useLootPlay("Blue") M.passar(0.5) eq(pilha(M), 0, "Pilha") eq(D(M).lootPlaysRemaining, 0, "conta") end)
T("Sem jogada: acessorio solto na propria mesa volta para a mao; com jogada, fica", function(M)
    semJogada(M) poeNaMao(M, FALSA2, "Blue") solta(M, FALSA2, "Blue", livre(M, "Blue", 6)) eq(naMao(M, FALSA2, "Blue"), true, "voltou")
    D(M).lootPlaysRemaining = 1 solta(M, FALSA2, "Blue", livre(M, "Blue", 6)) while pilha(M) > 0 do resolve(M) end M.passar(1) eq(dono(M, FALSA2), "Blue", "em jogo") eq(D(M).lootPlaysRemaining, 0, "gastou")
    solta(M, FALSA2, "Blue", livre(M, "Blue", 7)) eq(naMao(M, FALSA2, "Blue"), false, "mexer nele depois nao e jogar") eq(dono(M, FALSA2), "Blue", "continua em jogo")
end)
T("Acessorio recebido de outro jogador pode ser mexido sem voltar para a mao", function(M)
    D(M).lootPlaysRemaining = 1 item(M, "Blue", FALSA2, 6) while pilha(M) > 0 do resolve(M) end entrega(M, FALSA2, "Blue", "Red") M.passar(3) D(M).trinketsInPlay = {} entrega(M, FALSA2, "Red", "Blue") M.passar(3) semJogada(M) solta(M, FALSA2, "Blue", livre(M, "Blue", 9)) eq(dono(M, FALSA2), "Blue", "na mesa")
end)
T("Silencio e Sombra da Fome: a carta solta tambem volta para a mao", function(M)
    D(M).silencedExceptColor = "Blue" D(M).extraLootPlays.Red = 1 poeNaMao(M, BOMBA, "Red") solta(M, BOMBA, "Red", descarteLoot(M)) eq(naMao(M, BOMBA, "Red"), true, "silencio") eq(jogadas(M, "Red"), 1, "nao gastou") D(M).silencedExceptColor = nil
    sala(M, "57a51f") D(M).lootPlaysRemaining = 3 joga(M, "4206ed") poeNaMao(M, BOMBA, "Blue") solta(M, BOMBA, "Blue", descarteLoot(M)) eq(naMao(M, BOMBA, "Blue"), true, "Sombra da Fome")
end)
T("Partida que nao comecou: a mesa e livre", function(M) semJogada(M) D(M).started = false eq(M.G.FS4.Stack.canPlayLoot("Blue"), true, "livre") end)

-- JOGADAS EXTRAS -------------------------------------------------------------------------------------
-- Todo personagem e item inicial com "Jogue uma carta de loot adicional" de girar da a jogada, na vez e fora dela
for parte = 1, 4 do
    T("Jogada extra: todo personagem e item que da '+1 loot' ao girar, na vez e fora dela (" .. parte .. ")", function(M)
        local lista = {} for g, e in M.G.pairs(M.G.FS4.CardsDB) do local t = M.G.JSON.encode(e) if (e.tipo == "PERSONAGEM" or g == "8b9c0c" or g == "8cef47" or g == "ac3925" or g == "570975") and t:find("de loot adicional", 1, true) then lista[#lista + 1] = g end end
        table.sort(lista) eq(#lista >= 40, true, "cartas achadas: " .. #lista) local ruins = ""
        for i, g in ipairs(lista) do if i % 4 == parte % 4 then for _, c in ipairs({ "Blue", "Red" }) do
            semJogada(M) M.trazer(g, livre(M, c, 9), M.G.FS4.Config.COLOR_INFO[c].rotY) M.passar(1.5) gira(M, c, g) while pilha(M) > 0 do resolve(M) end
            if escolha(M, c) then for k, o in ipairs(escolha(M, c).choices) do if o.label:lower():find("loot") then M.G.FS4.CardEngine.pickChoice(c, k) M.passar(0.5) break end end end
            while pilha(M) > 0 do resolve(M) end if jogadas(M, c) ~= 1 then ruins = ruins .. " " .. g .. "/" .. c .. "=" .. jogadas(M, c) end
            M.obj(g).setPosition({ 70, 2, 70 }) M.passar(0.5) for _, k in ipairs({ "pendingChoices", "pendingChoiceQueue" }) do D(M)[k] = {} end
            local eterna = M.G.FS4.TableAPI.getTopCardAt({ x = M.G.PONTOS[c][2][1], y = 2, z = M.G.PONTOS[c][2][3] }, 1.35) if eterna then eterna.setPosition({ 75, 2, 70 }) end M.passar(0.5)
        end end end
        eq(ruins, "", "sem a jogada")
    end)
end
T("Personagem girado fora da vez: da para jogar a carta, e so uma", function(M)
    semJogada(M) pers(M, "Red", "c0233e") gira(M, "Red", "c0233e") while pilha(M) > 0 do resolve(M) end poeNaMao(M, BOMBA, "Red") poeNaMao(M, "4206ed", "Red") M.G.FS4.CardButtons.playLootFromHand(M.obj(BOMBA), "Red") M.passar(0.5) eq(topo(M) and topo(M).cardGuid, BOMBA, "jogou")
    M.G.FS4.CardButtons.playLootFromHand(M.obj("4206ed"), "Red") M.passar(1) eq(pilha(M), 1, "a segunda nao") eq(naMao(M, "4206ed", "Red"), true, "fica na mao")
end)
T("Caixa!: varias cartas no mesmo turno, na vez e fora dela", function(M)
    for _, c in ipairs({ "Blue", "Red" }) do semJogada(M) item(M, c, "b1b42e") ativa(M, c, "b1b42e") for _, g in ipairs({ BOMBA, "4206ed", "39d466" }) do poeNaMao(M, g, c) M.G.FS4.CardButtons.playLootFromHand(M.obj(g), c) M.passar(0.5) eq(topo(M) and topo(M).cardGuid, g, g .. " de " .. c) M.G.FS4.Stack.clearAll() M.passar(0.5) end end
end)
T("Admirador Distante: joga sem gastar, mesmo sem jogada sobrando", function(M)
    item(M, "Blue", "93c585") semLootMao(M, "Red") daLoot(M, "Red", 2) semJogada(M) ativa(M, "Blue", "93c585") aponta(M, "Red") M.G.FS4.CardEngine.pickChoice("Red", 1) M.passar(0.5) eq(topo(M) and topo(M).type, "LOOT", "na Pilha") eq(D(M).lootPlaysRemaining, 0, "conta")
end)
T("Multi-Bracos e Umbigo: uma jogada a mais no turno do dono", function(M) for i, g in ipairs({ "41c099", "b9f51a" }) do item(M, "Red", g, 3 + i) end vira(M) eq(D(M).activeColor, "Red", "vez") while pilha(M) > 0 do resolve(M) end M.passar(1) eq(D(M).lootPlaysRemaining, 3, "1 + 2") end)
T("Sucubo e Saco-de-Lixo: pagar da as jogadas", function(M)
    for g, n in M.G.pairs({ ["79271b"] = 2, ["acd5b0"] = 1 }) do item(M, "Blue", g) daMoedas(M, "Blue", 9) semJogada(M) paga(M, "Blue", g, 1) while pilha(M) > 0 do resolve(M) end eq(jogadas(M, "Blue"), n, g) M.obj(g).setPosition({ 70, 2, 70 }) M.passar(1) end
end)

-- MONSTRO COBERTO ------------------------------------------------------------------------------------
T("Ehwaz: so o monstro de cima vai para o descarte; o de baixo fica, coberto pelo novo", function(M)
    por(M, 1, COMUM, 4) cobre(M, ULTRA) usa(M, "c4f47a") M.passar(4) eq(noDesc(M, "MONSTER", ULTRA), true, "o de cima saiu") eq(noDesc(M, "MONSTER", COMUM), false, "o de baixo nao foi descartado")
end)
T("Contato de emergencia: so o monstro atacado volta ao baralho; o de baixo fica", function(M)
    por(M, 1, COMUM, 4) cobre(M, ULTRA) luta(M) usa(M, "b81489") M.passar(4) eq(lutando(M), false, "luta") eq(info(M, 1).guid, COMUM, "o de baixo aparece") local achou = false for _, x in ipairs(M.G.FS4.TableAPI.getDeckObject("MONSTER").getObjects()) do if x.guid == ULTRA then achou = true end eq(x.guid ~= COMUM, true, "so um voltou") end eq(achou, true, "no baralho")
end)

-- ALMAS EMPILHADAS -----------------------------------------------------------------------------------
-- O mod base nao deixa A Fera! entrar em um monte: solta em cima de outra alma, ela continua solta
T("A Fera! com os 4 espacos de alma cheios: fica em cima da ultima e vale 2", function(M)
    for _, g in ipairs({ "46aebd", "a47b4a", "7dc856", "e5e8e2" }) do alma(M, "Blue", g) end eq(almas(M, "Blue"), 4, "preparo")
    M.obj(FERA).setLock(false) alma(M, "Blue", FERA) eq(almas(M, "Blue"), 6, "4 + 2")
end)
T("Carta de 2 almas vale 2 sozinha e dentro de um monte", function(M)
    for _, g in ipairs({ FERA, "75f5ab", "7dda0b", "97f9c8", "a41518", "a546cc", "d5bfdb", "f198c7" }) do
        M.trazer(g, livre(M, "Blue", 17)).setLock(false) M.passar(0.5) eq(almas(M, "Blue"), 2, nomeDe(M, g) .. " sozinha")
        local monte = M.obj(g).putObject(M.trazer("46aebd", { 60, 2, 60 })) eq(monte.tag, "Deck", "preparo: virou monte") eq(almas(M, "Blue"), 3, nomeDe(M, g) .. " em um monte com outra alma")
        monte.setPosition({ 70, 2, 70 }) M.passar(0.5)
    end
end)

-- PERGUNTA DE TROCAR A SALA ----------------------------------------------------------------------------
-- No jogo a carta nova passa de 1 s no caminho: a pergunta espera ela chegar
local function perguntaDaSala(M) local p = D(M).pendingRoomChoice eq(type(p), "table", "pergunta aberta") return p.roomName end
local function salasNoLugar(M) local o = M.G.FS4.Rooms.getActiveRoomCard() return o and (o.tag == "Deck" and #o.getObjects() or 1) or 0 end
T("Pergunta da Sala: a Sala de Dados sai e a pergunta mostra o nome da nova", function(M, FS4)
    sala(M, "eb37c9") D(M).monsterDiedThisTurn = true vira(M)
    local nova = FS4.Rooms.getActiveRoomGuid() eq(nova ~= nil and nova ~= "eb37c9", true, "Sala nova") eq(perguntaDaSala(M), nomeDe(M, nova), "nome")
end, nil, 1.0)
T("Pergunta da Sala: Sala trocada por um efeito logo antes de passar a vez; trocar de novo nao empilha", function(M, FS4)
    sala(M, "57d425") D(M).monsterDiedThisTurn = true FS4.Rooms.discardAndReplace("Blue") M.passar(0.6) vira(M)
    eq(perguntaDaSala(M), nomeDe(M, FS4.Rooms.getActiveRoomGuid()), "nome")
    FS4.Rooms.resolveRoomChoice(true, "Blue") M.passar(6) eq(salasNoLugar(M), 1, "uma Sala no lugar") eq(D(M).activeColor, "Red", "vez")
end, nil, 1.0)
T("Pergunta da Sala: sem Sala na mesa, a vez nao fica presa", function(M, FS4)
    D(M).roomsEnabled = true local o = FS4.Rooms.getActiveRoomCard() if o then o.setPosition({ 70, 2, 70 }) end M.passar(0.5) eq(salasNoLugar(M), 0, "preparo")
    D(M).monsterDiedThisTurn = true vira(M) perguntaDaSala(M) FS4.Rooms.resolveRoomChoice(false, "Blue") M.passar(6) eq(D(M).activeColor, "Red", "vez")
end)

print(ok .. " ok, " .. falhas .. " falhas")
if falhas > 0 then error(falhas .. " teste(s) falharam", 0) end
