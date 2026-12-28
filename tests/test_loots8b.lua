-- ============================================================================
-- test_loots8b.lua — Etapa 8b: os 175 loots, e o limite de 10 cartas na mao no fim do turno.
-- Uso: python tests/run_real.py test_loots8b.lua [parte do nome, ou 1/4, 2/4...]
-- ============================================================================
local SACOLA, GUDE, MASSA, HERANCA, DIPLOPIA, MARTELO = "6a71c9", "4bb6cf", "79d4c2", "a1d84e", "de35a9", "d36db6"
local DETONADOR, LEMEGETON, ADUBO, ARANHA, OLHO, PHD = "e99280", "792bca", "cd60a2", "d656ed", "975ef5", "9fdf4b"
local FALSA, FICHA, IMA, DIVORCIO, PLACENTA, AUREOLA = "0792fd", "4ff95c", "c16589", "162a3c", "97ed01", "8f9a76"
local ENXOFRE, POLIFEMO, IPECAC, ABADDON, FACA, BUMBO = "c8a151", "66c838", "8a36dc", "e78eb0", "3ba083", "c35204"
local PELO, COLAR, ANKH = "8ff53f", "de9ea1", "3e5afa"
local ACHOCOLATADO, GRAVIDEZ, ALMOCO, CANTIL, ABISMO, GATO = "516e61", "44c24e", "bd55ae", "f9787b", "0c2bf7", "79568f"
local COMUM, COMUM2, ULTRA, ASSOMBRA, SOMBRA = "f198c7", "c8a342", "9c8b15", "bebd38", "c7a9e6"
local FILTRO = ARGS[1]
local PARTE, PARTES = tostring(FILTRO):match("^(%d+)/(%d+)$")
PARTE, PARTES = tonumber(PARTE), tonumber(PARTES)
local ok, falhas, comecar, contagem = 0, 0, true, 0

local function T(nome, f, jogadores)
    -- "2/4" roda so a segunda de quatro partes: quatro partes ao mesmo tempo terminam bem antes no Lua do jogo
    if PARTE then
        contagem = contagem + 1
        if contagem % PARTES ~= PARTE % PARTES then return end
    elseif FILTRO and not nome:find(FILTRO, 1, true) then return end
    local M = MESA.nova({ jogadores = jogadores })
    if comecar then M.comecar("Blue") end
    local certo, e = pcall(f, M, M.G.FS4)
    if certo then M.passar(3) end
    if certo and #M.erros > 0 then certo, e = false, M.erros[1] end
    if certo then ok = ok + 1 else falhas = falhas + 1 end
    print((certo and "ok    " or "FALHA ") .. nome .. (certo and "" or "  -> " .. tostring(e)))
end
-- Partida que ainda nao comecou (sorteio de personagens)
local function J(nome, f, jogadores) comecar = false T(nome, f, jogadores) comecar = true end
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
-- Personagem no lugar 1, sem o item inicial que o jogo entrega junto (ocuparia o lugar 2)
local function pers(M, c, g)
    item(M, c, g, 1) M.passar(2)
    local p = M.G.PONTOS[c][2]
    local o = M.G.FS4.TableAPI.getTopCardAt({ x = p[1], y = p[2], z = p[3] }, 1.35)
    if o then o.setPosition({ 70, 2, 70 }) M.passar(1.5) end
end
local function eterno(M, c, g, slot) item(M, c, g, slot or 2) M.obj(g).addTag("Eternal") end
local function semLootMao(M, c) for _, o in ipairs(M.Player[c].getHandObjects()) do o.setPosition({ 60, 2, 70 }) end M.passar(0.5) end
local function nMao(M, c, n) semLootMao(M, c) if n > 0 then daLoot(M, c, n) M.passar(n * 0.3) end eq(mao(M, c), n, "preparo da mao de " .. c) end
local function mira1(M, s, c) local t = mira(M, c) or error("sem alvo para " .. (c or "Blue"), 2)
    for i, m in ipairs(t.monsters) do if m.slotId == s then M.G.FS4.CardEngine.applyPickedTarget(c or "Blue", "m", i) M.passar(0.5) return end end
    error("nao da para mirar o slot " .. s, 2) end
local function temMira(M, s, c) for _, m in ipairs(mira(M, c).monsters) do if m.slotId == s then return true end end return false end
local function paga(M, c, g, i) M.G["FS4_CB_Pay" .. i](M.obj(g), c) M.passar(0.5) end
local function pesado(M, c, g) return M.G.FS4.CardButtons.isCardTapped(M.obj(g), c) end
local function fere(M, c, n) M.G.FS4.CardEngine.dealNonCombatDamageToPlayer(c, n, "teste") M.passar(0.5) end
local function mata(M, c) fere(M, c, 20) M.passar(1.5) end
local function rolagem(M, c, v) M.G.FS4.Stack.push({ type = "ROLAGEM", ownerColor = c, title = "dado", rollBase = v, rollMod = 0, rollSource = "CARD_ROLL", cardName = "teste" }) M.passar(0.1) return topo(M) end
local function dano6(M, valor) M.dado = valor end
local function opcoes(M, c) local e, n = escolha(M, c), 0 if not e then return 0 end local u = e.choices[#e.choices] if u.kind == "choicePage" then return #u.all end return #e.choices end
local function nDesc(M, k) local o = M.G.FS4.TableAPI.getDiscardObject(k) if not o then return 0 end return o.tag == "Deck" and #o.getObjects() or 1 end
local function virada(M, g) return math.abs(M.obj(g).getRotation().z % 360 - 180) < 60 end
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
-- Loot com tabela de dado: joga, resolve a carta e depois a rolagem com o valor pedido
local function usaDado(M, g, n, c) usa(M, g, c) resolve(M, n) M.passar(1) end
local function noDesc(M, k, g)
    local o = M.G.FS4.TableAPI.getDiscardObject(k) if not o then return false end
    if o.tag ~= "Deck" then return o.getGUID() == g end
    for _, x in ipairs(o.getObjects()) do if x.guid == g then return true end end
    return false
end
local function descarta(M, k, g) M.trazer(g, { 60, 2, 60 }) M.passar(0.5) M.G.FS4.TableAPI.discardCard(M.obj(g), k, true) M.passar(1) eq(noDesc(M, k, g), true, "preparo do descarte") end
local function semSlot(M, s) local o = M.G.FS4.TableAPI.getTopCardAt(M.G.FS4.Config.MONSTER_SLOTS[s].pos, 1.3) if o then o.setPosition({ 80, 2, 60 + s * 4 }) M.passar(1) end end
local function alma(M, c, g) M.trazer(g, { 60, 2, 60 }) M.passar(0.5) M.G.FS4.BonusSouls.awardCard(M.obj(g), c, "teste") M.passar(2) end
local function tem(M, texto, c) local e = escolha(M, c) if not e then return false end
    local l = e.choices[#e.choices].kind == "choicePage" and e.choices[#e.choices].all or e.choices
    for _, o in ipairs(l) do if o.label:find(texto, 1, true) then return true end end return false end
local function nomeDe(M, g) return M.G.FS4.CardsDB[g].nome end

-- ============================================================================
-- CARTAS QUE JA FUNCIONAVAM: um teste curto do efeito principal
-- ============================================================================
local MOEDAS = {
    [1] = { "39d466", "5659ea", "7bed74", "8a46df", "936e88", "d275cc", "d7601b", "ef14bd" },
    [2] = { "095ff7", "0a0f3b", "1dc34f", "33435f", "4c7b0f", "6a92bd", "8fe3fc", "938c8f", "a4a52d", "cf0f0f", "d79058", "ee81ee", "f0cea2", "f16ef4", "fe7f7a" },
    [3] = { "02f97c", "037d71", "210fee", "4206ed", "43f3b7", "6e8677", "74468c", "858cdd", "9db568", "a7a971", "a8dc38", "b38e82", "ca7cb7", "d33a40", "eb5607", "f2c7a8", "f6e14a", "fce16c" },
    [4] = { "0ad297", "2f0d45", "5099b0", "5555ee", "5aaddd", "6460ca", "74a02d", "7d8cc2", "9a0bdb", "c5c8b8", "f3ad8f", "f407ce" },
    [5] = { "32a6c9", "494db9", "713b35", "72a3fb", "7fa102", "cd2a64", "dc79c0" }, [10] = { "f84102" } }
for _, valor in ipairs({ 1, 2, 3, 4, 5, 10 }) do
    T("Moedas de " .. valor .. "c: as " .. #MOEDAS[valor] .. " copias pagam o valor da carta", function(M)
        for _, g in ipairs(MOEDAS[valor]) do daMoedas(M, "Blue", 0) usa(M, g) eq(moedas(M, "Blue"), valor, g) eq(noDesc(M, "LOOT", g), true, g .. " no descarte") end
    end)
end

T("Bombas: 1, 2 e 3 de dano em monstro atacado ou em jogador", function(M)
    por(M, 1, COMUM, 20) luta(M, 1)
    for _, b in ipairs({ { "2deca2", 1 }, { "3beb3a", 1 }, { "93262e", 1 }, { "a06de0", 1 }, { "a3f0e5", 1 }, { "afc76d", 1 }, { "d88ffb", 1 }, { "88e7e3", 2 }, { "e638e6", 3 } }) do
        local antes = hp(M, 1) usa(M, b[1]) mira1(M, 1) M.passar(0.5) eq(antes - hp(M, 1), b[2], b[1] .. " no monstro")
        daVida(M, "Red", 5) usa(M, b[1]) aponta(M, "Red") eq(vida(M, "Red"), 5 - b[2], b[1] .. " no jogador")
    end
end)

T("Sacolas e Jera: loot 3 (duas copias) e dobrar a propria mao", function(M)
    for _, g in ipairs({ "4cae7a", "a446f0" }) do nMao(M, "Blue", 0) usa(M, g) M.passar(1) eq(mao(M, "Blue"), 3, g) end
    nMao(M, "Blue", 2) usa(M, "4c674d") M.passar(1) eq(mao(M, "Blue"), 4, "Jera")
end)

T("As de Ouros: espacos de monstro mais as cartas da propria mao", function(M)
    nMao(M, "Blue", 3) nMao(M, "Red", 5) daMoedas(M, "Blue", 0) usa(M, "023ffc") eq(moedas(M, "Blue"), 5, "2 espacos + 3 cartas")
end)

T("Justica: compra e ganha ate igualar, e nunca perde", function(M)
    nMao(M, "Blue", 1) nMao(M, "Red", 4) daMoedas(M, "Blue", 9) daMoedas(M, "Red", 6)
    usa(M, "a9801f") aponta(M, "Red") M.passar(1.5) eq(mao(M, "Blue"), 4, "mao") eq(moedas(M, "Blue"), 9, "moedas") eq(mao(M, "Red"), 4, "mao do outro")
end)

T("Equilibrio: 2 de dano e +8c", function(M) daVida(M, "Blue", 5) daMoedas(M, "Blue", 0) usa(M, "a1c887") opta(M, "Sofrer 2") eq(vida(M, "Blue"), 3) eq(moedas(M, "Blue"), 8) end)

T("Torre: 1-2 fere jogadores, 3-4 monstros, 5-6 dois nos jogadores", function(M)
    por(M, 1, COMUM, 9) por(M, 2, COMUM2, 9) daVida(M, "Blue", 9) daVida(M, "Red", 9)
    usaDado(M, "6c412e", 1) eq(vida(M, "Blue"), 8) eq(vida(M, "Red"), 8) eq(hp(M, 1), 9)
    usaDado(M, "6c412e", 4) eq(vida(M, "Red"), 8) eq(hp(M, 1), 8) eq(hp(M, 2), 8)
    usaDado(M, "6c412e", 6) eq(vida(M, "Blue"), 6) eq(vida(M, "Red"), 6)
end)

T("Roda da Fortuna: os seis resultados, e perder 4c tendo 2 leva a zero", function(M)
    nMao(M, "Blue", 0) daVida(M, "Blue", 9) daMoedas(M, "Blue", 0)
    usaDado(M, "ccbb2b", 1) eq(moedas(M, "Blue"), 1) usaDado(M, "ccbb2b", 2) eq(vida(M, "Blue"), 7) usaDado(M, "ccbb2b", 3) M.passar(1) eq(mao(M, "Blue"), 3)
    daMoedas(M, "Blue", 2) usaDado(M, "ccbb2b", 4) eq(moedas(M, "Blue"), 0, "sem ficar negativo") usaDado(M, "ccbb2b", 5) eq(moedas(M, "Blue"), 5)
    local t = tesouros(M, "Blue") usaDado(M, "ccbb2b", 6) M.passar(2) eq(tesouros(M, "Blue"), t + 1)
end)

T("Pilulas: moedas (d31c42), loots (811c4e) e dano (8cb65c)", function(M)
    por(M, 1, COMUM, 9) daMoedas(M, "Blue", 0) daVida(M, "Blue", 9) daVida(M, "Red", 9)
    usaDado(M, "d31c42", 2) eq(moedas(M, "Blue"), 1) usaDado(M, "d31c42", 3) eq(moedas(M, "Blue"), 8) usaDado(M, "d31c42", 6) eq(moedas(M, "Blue"), 4)
    nMao(M, "Blue", 0) usaDado(M, "811c4e", 1) eq(mao(M, "Blue"), 1) usaDado(M, "811c4e", 4) M.passar(1) eq(mao(M, "Blue"), 4) usaDado(M, "811c4e", 5) M.G.FS4.CardEngine.pickChoice("Blue", 1) M.passar(1) eq(mao(M, "Blue"), 3)
    usaDado(M, "8cb65c", 1) aponta(M, "Red") eq(vida(M, "Red"), 8) usaDado(M, "8cb65c", 3) mira1(M, 1) eq(hp(M, 1), 8) usaDado(M, "8cb65c", 6) eq(vida(M, "Blue"), 8)
end)

T("Pilula de recarregar e mudar dado (41b698 e 0c2043)", function(M)
    for _, g in ipairs({ "41b698", "0c2043" }) do
        item(M, "Blue", SACO, 4) gira(M, "Blue", SACO) resolve(M) eq(pesado(M, "Blue", SACO), true, "preparo") usaDado(M, g, 1) M.passar(1) eq(pesado(M, "Blue", SACO), false, g .. " recarrega")
    end
    por(M, 1, COMUM, 5) local need = info(M, 1).rollNeeded
    usaDado(M, "41b698", 3) usaDado(M, "0c2043", 6) luta(M, 1)
    eq(M.G.FS4.Combat.getCurrent() ~= nil, true) eq(D(M).tempMonsterRollMod or 1, 1, "-1 e +2 somam +1")
end)

T("PILULAS! de tres rolagens (37aa83)", function(M)
    daVida(M, "Blue", 5) usa(M, "37aa83") eq(pilha(M), 3, "tres rolagens")
    resolve(M, 1) M.passar(2) eq(ataque(M, "Blue"), 2) resolve(M, 3) M.passar(1) eq(vida(M, "Blue"), 6) resolve(M, 5) M.passar(1) eq(vida(M, "Blue"), 5) eq(pilha(M), 0)
end)

T("Pilulas 807ea9: 1-2 compra 3 e devolve 3 na ordem escolhida", function(M)
    nMao(M, "Blue", 2) usaDado(M, "807ea9", 1) M.passar(2) eq(mao(M, "Blue"), 5)
    local ordem = {}
    for i = 1, 3 do local e = escolha(M) ordem[i] = e.choices[2].targetGuid M.G.FS4.CardEngine.pickChoice("Blue", 2) M.passar(2) end
    eq(mao(M, "Blue"), 2) daLoot(M, "Red", 1)
    local achou = false for _, o in ipairs(M.Player.Red.getHandObjects()) do achou = achou or o.getGUID() == ordem[3] end
    eq(achou, true, "a ultima devolvida e a do topo")
end)

T("Pilulas 807ea9: 3-4 devolve 1, 5-6 nenhuma", function(M)
    nMao(M, "Blue", 0) usaDado(M, "807ea9", 3) M.passar(2) M.G.FS4.CardEngine.pickChoice("Blue", 1) M.passar(2) eq(mao(M, "Blue"), 2) eq(escolha(M), nil)
    usaDado(M, "807ea9", 6) M.passar(2) eq(mao(M, "Blue"), 5) eq(escolha(M), nil)
end)

T("Morte, Carruagem, Imperatriz e Hierofante no jogador escolhido", function(M)
    daVida(M, "Red", 2) usa(M, "cebd49") aponta(M, "Red") M.passar(2) eq(vida(M, "Red"), 3) eq(ataque(M, "Red"), 2)
    usa(M, "27b7c0") aponta(M, "Red") M.passar(2) eq(ataque(M, "Red"), 3) eq(rolagem(M, "Red", 2).rollMod, 1, "+1 na rolagem") resolve(M)
    usa(M, "9c0403") aponta(M, "Red") fere(M, "Red", 3) eq(vida(M, "Red"), 2, "preveniu 2 de 3")
    usa(M, "a50474") aponta(M, "Red") M.passar(1.5) eq(vida(M, "Red"), 0)
end)

T("Alta Sacerdotisa: dano igual ao dado, em monstro ou jogador", function(M)
    por(M, 1, COMUM, 9) usa(M, "1ec42e") mira1(M, 1) resolve(M, 4) M.passar(1) eq(hp(M, 1), 5)
    daVida(M, "Red", 9) usa(M, "1ec42e") aponta(M, "Red") resolve(M, 6) M.passar(1) eq(vida(M, "Red"), 3)
end)

T("Estrelas, e as cinco baterias pequenas", function(M)
    local t = tesouros(M, "Blue") usa(M, "db0835") M.passar(2) eq(tesouros(M, "Blue"), t + 1)
    item(M, "Red", SACO, 4)
    for _, g in ipairs({ "294a4d", "6844bb", "a94e11", "baffb6", "dd19cb", "f3ca70" }) do
        gira(M, "Red", SACO) resolve(M) eq(pesado(M, "Red", SACO), true, "preparo " .. g)
        usa(M, g) if mira(M) then error(g .. " pediu um jogador") end if escolha(M) then opta(M, nomeDe(M, SACO)) end M.passar(1) eq(pesado(M, "Red", SACO), false, g)
    end
end)

T("Mega Bateria: todos os itens do escolhido, e so dele", function(M)
    item(M, "Red", SACO, 4) item(M, "Red", NAVALHA, 5) item(M, "Blue", BOOM, 4)
    por(M, 1, COMUM, 9) gira(M, "Red", SACO) resolve(M) gira(M, "Red", NAVALHA) resolve(M) aponta(M, "Blue", "Red") gira(M, "Blue", BOOM) resolve(M) mira1(M, 1)
    usa(M, "c4d22a") aponta(M, "Red") M.passar(1) eq(pesado(M, "Red", SACO), false) eq(pesado(M, "Red", NAVALHA), false) eq(pesado(M, "Blue", BOOM), true)
end)

T("Lua, Imperador e Eremita: 5 cartas olhadas, 1 fica no topo", function(M)
    for g, k in pairs({ ["01700c"] = "LOOT", ["1cc810"] = "MONSTER", ["329ab1"] = "TREASURE" }) do
        usa(M, g) M.passar(2) eq(#D(M).looks.Blue.cards, 5, g) eq(M.G.FS4.CardsDB[D(M).looks.Blue.cards[1].guid] ~= nil and D(M).looks.Blue.cards[1].deckKey, k, g) M.G.FS4_UI_LookConfirm(M.Player.Blue, nil, "fs4_look_ok_Blue") M.passar(2) eq(D(M).looks.Blue, nil)
    end
end)

T("Ansuz e Enforcado: olham baralhos; o Enforcado compra 2", function(M)
    usa(M, "67ed32") opta(M, "Loot") M.passar(2) eq(#D(M).looks.Blue.cards, 4) M.G.FS4_UI_LookConfirm(M.Player.Blue, nil, "fs4_look_ok_Blue") M.passar(2)
    nMao(M, "Blue", 0) usa(M, "03f9eb") M.passar(2)
    for _ = 1, 6 do if D(M).looks.Blue then M.G.FS4_UI_LookConfirm(M.Player.Blue, nil, "fs4_look_ok_Blue") M.passar(2) end end
    M.passar(2) eq(mao(M, "Blue"), 2)
end)

T("Trinkets que olham o topo no inicio do turno", function(M)
    for g, k in pairs({ ["167b6f"] = "MONSTER", ["81a919"] = "TREASURE", ["f4e55a"] = "LOOT" }) do
        item(M, "Red", g, 5) if D(M).activeColor == "Red" then vira(M) end vira(M) M.passar(3)
        eq(D(M).looks.Red and D(M).looks.Red.cards[1].deckKey, k, g) M.G.FS4_UI_LookConfirm(M.Player.Red, nil, "fs4_look_ok_Red") M.passar(2) M.obj(g).setPosition({ 70, 2, 70 }) M.passar(1)
    end
end)

T("Carta Santa: evita a morte e encerra a vez de quem morreria", function(M)
    usa(M, "b6535a") aponta(M, "Red") mata(M, "Red") eq(vida(M, "Red") > 0, true, "Red vivo") eq(D(M).activeColor, "Blue")
    usa(M, "b6535a") aponta(M, "Blue") mata(M, "Blue") M.passar(6) eq(vida(M, "Blue") > 0, true, "Blue vivo") eq(D(M).activeColor, "Red", "a vez acabou")
end)

T("Algiz: os itens do escolhido nao podem ser destruidos ate o fim do turno", function(M)
    item(M, "Red", SACO, 4) usa(M, "92f3dd") aponta(M, "Red") eq(#M.G.FS4.Combat.getDestroyableItems("Red"), 0) vira(M) eq(#M.G.FS4.Combat.getDestroyableItems("Red") > 0, true)
end)

T("Calo, Costela, Olho Rosa e Bateria AAA", function(M)
    item(M, "Red", "ead2d0", 5) daVida(M, "Red", 3) fere(M, "Red", 2) eq(vida(M, "Red"), 3, "Calo")
    item(M, "Red", "9dcf56", 6) nMao(M, "Red", 2) efeito(M, "Red", { kind = "forceDiscardLoot", amount = 1 }) eq(mao(M, "Red"), 2, "Costela: loot") daMoedas(M, "Red", 5) efeito(M, "Red", { kind = "loseCoins", amount = 4 }) eq(moedas(M, "Red"), 5, "Costela: moedas")
    item(M, "Blue", "4da4b2", 5) por(M, 1, COMUM, 5) daVida(M, "Blue", 5) luta(M, 1) ataca(M, 1) M.passar(1) eq(hp(M, 1), 4, "Olho Rosa")
end)

T("Bateria AAA: 4-6 no fim do turno recarrega um item, 1-3 nada", function(M)
    item(M, "Blue", "f7aa68", 5) item(M, "Blue", SACO, 4) gira(M, "Blue", SACO) resolve(M) M.dado = 5 vira(M) M.dado = nil
    for _ = 1, 3 do if topo(M) then resolve(M, 5) M.passar(1) end end
    if escolha(M) then opta(M, nomeDe(M, SACO)) end M.passar(1) eq(pesado(M, "Blue", SACO), false)
end)

T("Moeda cuspida: +1c cada vez que voce sofre dano", function(M) item(M, "Blue", "1309d2", 5) daVida(M, "Blue", 5) daMoedas(M, "Blue", 0) fere(M, "Blue", 2) eq(moedas(M, "Blue"), 1) end)

T("Dois loots na Pilha caem juntos, e cada um chega ao descarte", function(M) joga(M, "f84102", "Red") joga(M, "4206ed") M.passar(3) resLoot(M) resLoot(M) M.passar(2) eq(noDesc(M, "LOOT", "f84102"), true) eq(noDesc(M, "LOOT", "4206ed"), true) end)

T("Moeda ensanguentada, Osso da sorte, Moeda da sorte e Dedao", function(M)
    item(M, "Blue", "a0caea", 5) nMao(M, "Blue", 0) mata(M, "Red") M.passar(2) eq(mao(M, "Blue"), 1, "Moeda ensanguentada")
    item(M, "Blue", "65cffa", 6) local t = tesouros(M, "Blue") efeito(M, "Blue", { kind = "destroyCardGuid", targetGuid = "65cffa", itemOwnerColor = "Blue" }) M.passar(3) eq(tesouros(M, "Blue"), t, "saiu 1, entrou 1") eq(noDesc(M, "LOOT", "65cffa"), true, "trinket destruido vai para o descarte de Loot")
    daMoedas(M, "Blue", 0) usa(M, "3525af") eq(moedas(M, "Blue"), 1)
    item(M, "Blue", "efb121", 7) nMao(M, "Blue", 0) usa(M, "4cae7a") M.passar(2) eq(mao(M, "Blue"), 4, "Dedao: 3 + 1")
end)

T("Carrapato e eterno, e so a primeira morte do turno cura e da ataque", function(M)
    item(M, "Blue", "595985", 5) eq(M.G.FS4.Combat.isEternal(M.obj("595985")), true) por(M, 1, COMUM, 1) por(M, 2, COMUM2, 1) fere(M, "Blue", 1)
    local v, a = vida(M, "Blue"), D(M).attacksRemaining bate(M, 1, 5) M.passar(2) eq(vida(M, "Blue"), v + 1) eq(D(M).attacksRemaining, a + 1) bate(M, 2, 5) M.passar(2) eq(D(M).attacksRemaining, a + 1, "segunda morte")
end)

T("Mao esquerda: outro morreu, pode recarregar um item", function(M)
    item(M, "Blue", "0af1f9", 5) item(M, "Blue", SACO, 4) gira(M, "Blue", SACO) resolve(M) mata(M, "Red") M.passar(1) if escolha(M) then opta(M, nomeDe(M, SACO)) end M.passar(1) eq(pesado(M, "Blue", SACO), false)
end)

T("Joker: a mao inteira aparece, e a carta escolhida muda de dono", function(M)
    nMao(M, "Red", 13) nMao(M, "Blue", 0) usa(M, "749591") aponta(M, "Red") M.passar(1.5) eq(#D(M).looks.Blue.cards, 13)
    local g = D(M).looks.Blue.cards[12].guid M.G.FS4_UI_LookDest(M.Player.Blue, nil, "fs4_look_dest_Blue_12") M.G.FS4_UI_LookConfirm(M.Player.Blue, nil, "fs4_look_ok_Blue") M.passar(2) eq(mao(M, "Blue"), 1) eq(M.Player.Blue.getHandObjects()[1].getGUID(), g)
end)

T("Mundo: ve as maos de todos e compra 2", function(M) nMao(M, "Blue", 0) nMao(M, "Red", 3) usa(M, "bb75c6") M.passar(3) eq(mao(M, "Blue"), 2) end)

-- ============================================================================
-- CARTAS CORRIGIDAS
-- ============================================================================
T("Os Amantes: +2 de vida ate o fim do turno, e nao prevencao", function(M)
    daVida(M, "Red", 2) usa(M, "0dff93") aponta(M, "Red") eq(vida(M, "Red"), 4)
end)

T("Coracao da alma (4 copias): previne o proximo 1 de dano", function(M)
    for _, g in ipairs({ "238b4c", "44c0ea", "4909cd", "c21c4c" }) do daVida(M, "Red", 5) usa(M, g) aponta(M, "Red") eq(vida(M, "Red"), 5, g .. " nao da vida") fere(M, "Red", 2) eq(vida(M, "Red"), 4, g .. " previne 1 de 2") end
end)

T("Pilulas cc3472: 3-4 da vida, 1-2 ataque, 5-6 dano", function(M)
    daVida(M, "Blue", 3) usaDado(M, "cc3472", 3) eq(vida(M, "Blue"), 4) usaDado(M, "cc3472", 6) eq(vida(M, "Blue"), 3) usaDado(M, "cc3472", 1) M.passar(2) eq(ataque(M, "Blue"), 2)
end)

T("Morto nao ganha vida nem cura (Amantes, Carruagem)", function(M)
    mata(M, "Red") eq(vida(M, "Red"), 0) for _, g in ipairs({ "0dff93", "cebd49" }) do usa(M, g) aponta(M, "Red") eq(vida(M, "Red"), 0, g) end
end)

T("Feijao Branco (5 copias): cancela item e loot, nunca rolagem ou gatilho", function(M)
    for _, g in ipairs({ "004a27", "3e3b65", "b75220", "f7a0f6", "fb0fd4" }) do
        rolagem(M, "Red", 4) usa(M, g) eq(pilha(M), 1, g .. " deixa a rolagem") resolve(M)
        daMoedas(M, "Red", 0) joga(M, "f84102", "Red") usa(M, g) M.passar(1) eq(pilha(M), 0, g .. " cancela o loot") eq(moedas(M, "Red"), 0) eq(noDesc(M, "LOOT", "f84102"), true)
    end
    item(M, "Red", SACO, 4) gira(M, "Red", SACO) usa(M, "004a27") eq(pilha(M), 0, "habilidade de item")
end)

T("Pilulas 15186d: 1-2 so cancela loot, 3-4 os outros descartam, 5-6 nada", function(M)
    item(M, "Red", SACO, 4) gira(M, "Red", SACO) usaDado(M, "15186d", 1) eq(pilha(M), 1, "a habilidade fica") resolve(M) M.G.FS4.CardEngine.closeChoice("Red") -- o Saco pergunta ao rolar 1
    joga(M, "f84102", "Red") daMoedas(M, "Red", 0) usaDado(M, "15186d", 2) eq(pilha(M), 0) eq(moedas(M, "Red"), 0)
    nMao(M, "Red", 3) nMao(M, "Green", 0) nMao(M, "Blue", 2) usaDado(M, "15186d", 3) M.G.FS4.CardEngine.pickChoice("Red", 1) M.passar(1) eq(mao(M, "Red"), 2) eq(mao(M, "Blue"), 2)
    usaDado(M, "15186d", 6) eq(mao(M, "Red"), 2) eq(escolha(M), nil)
end, TRES)

T("Fragmento de dado (5 copias): sem perguntar jogador; com duas rolagens, escolhe qual", function(M)
    for _, g in ipairs({ "0a864c", "5f9ff8", "7ad3ad", "9be0b8", "ef22db" }) do
        local r = rolagem(M, "Red", 2) joga(M, g) M.dado = 6 resLoot(M) M.dado = nil eq(mira(M), nil, g .. " nao mira jogador") eq(r.rollBase, 6, g) resolve(M)
    end
    local a, b = rolagem(M, "Red", 2), rolagem(M, "Blue", 3) joga(M, "0a864c") resLoot(M) eq(opcoes(M), 2, "duas rolagens") M.dado = 5 M.G.FS4.CardEngine.pickChoice("Blue", 2) M.passar(0.5) M.dado = nil eq(a.rollBase, 5) eq(b.rollBase, 3)
end)

T("O Magico: qualquer rolagem da Pilha e os seis numeros", function(M)
    local a, b = rolagem(M, "Red", 2), rolagem(M, "Blue", 3) usa(M, "e037a9") eq(opcoes(M), 2) M.G.FS4.CardEngine.pickChoice("Blue", 2) M.passar(0.3) opta(M, "resultado para 6")
    eq((a.rollBase or 0) + (a.rollMod or 0), 6) eq(b.rollBase, 3)
end)

T("Dois de ouros: dobra as moedas de quem foi escolhido", function(M)
    daMoedas(M, "Blue", 1) daMoedas(M, "Red", 6) usa(M, "0f1985") aponta(M, "Red") eq(moedas(M, "Red"), 12) eq(moedas(M, "Blue"), 1)
end)

T("Dois de espadas: quem joga compra a mao do outro; mao vazia nao compra nada", function(M)
    nMao(M, "Blue", 1) nMao(M, "Red", 4) usa(M, "debc2d") aponta(M, "Red") M.passar(2) eq(mao(M, "Blue"), 5) eq(mao(M, "Red"), 4)
    nMao(M, "Red", 0) usa(M, "debc2d") aponta(M, "Red") M.passar(2) eq(mao(M, "Blue"), 5, "X = 0")
end)

T("Runa em branco: cada jogador, em cada resultado; o 3 fere todo mundo", function(M)
    for _, c in ipairs(TRES) do daVida(M, c, 9) daMoedas(M, c, 0) nMao(M, c, 0) end
    usaDado(M, "d70b39", 1) usaDado(M, "d70b39", 4) usaDado(M, "d70b39", 6) for _, c in ipairs(TRES) do eq(moedas(M, c), 11, c) end
    usaDado(M, "d70b39", 3) for _, c in ipairs(TRES) do eq(vida(M, c), 6, c) end
    usaDado(M, "d70b39", 2) M.passar(2) for _, c in ipairs(TRES) do eq(mao(M, c), 2, c) end usaDado(M, "d70b39", 5) M.passar(3) for _, c in ipairs(TRES) do eq(mao(M, c), 7, c) end
end, TRES)

T("Runa Negra: 1-2 fere monstros, 3-4 rerola item, 5-6 troca a mao por 3", function(M)
    por(M, 1, COMUM, 5) por(M, 2, COMUM2, 5) usaDado(M, "d37f86", 1) eq(hp(M, 1), 4) eq(hp(M, 2), 4)
    item(M, "Red", SACO, 4) usaDado(M, "d37f86", 3) opta(M, nomeDe(M, SACO)) M.passar(3) eq(noDesc(M, "TREASURE", SACO), true)
    nMao(M, "Blue", 5) usaDado(M, "d37f86", 5) M.passar(2) eq(mao(M, "Blue"), 3)
end)

T("Perthro: tambem rerola item da Loja, e nunca uma Maldicao", function(M)
    item(M, "Red", SACO, 4) item(M, "Red", MALDICAO, 5) loja(M, 1, NAVALHA) usa(M, "834919") eq(tem(M, nomeDe(M, MALDICAO)), false, "Maldicao") opta(M, nomeDe(M, NAVALHA)) M.passar(3)
    eq(noDesc(M, "TREASURE", NAVALHA), true) eq(M.G.FS4.Shop.getCardInSlot(1) ~= nil, true, "a Loja repos")
end)

T("Perthro num trinket: ele vai para o descarte de Loot, o dono recebe um tesouro e o Osso da sorte age", function(M)
    item(M, "Red", "65cffa", 5) local t = tesouros(M, "Red") usa(M, "834919") opta(M, nomeDe(M, "65cffa")) M.passar(4) eq(noDesc(M, "LOOT", "65cffa"), true) eq(tesouros(M, "Red"), t + 1, "-1, +1 da troca, +1 do Osso")
end)

T("Perthro: item que saiu com a janela aberta nao rende tesouro", function(M)
    item(M, "Red", SACO, 4) item(M, "Red", NAVALHA, 5) usa(M, "834919") M.obj(SACO).setPosition({ 70, 2, 70 }) M.passar(1) local t = tesouros(M, "Red") opta(M, nomeDe(M, SACO)) M.passar(3) eq(tesouros(M, "Red"), t) eq(escolha(M) ~= nil, true, "escolhe de novo")
end)

T("Berkano: o dono escolhe se rouba da Loja, e pode destruir item da Loja", function(M)
    item(M, "Red", SACO, 4) loja(M, 1, NAVALHA) usa(M, "2c81f6") opta(M, nomeDe(M, SACO)) M.passar(1) eq(noDesc(M, "TREASURE", SACO), true) opta(M, nomeDe(M, NAVALHA), "Red") M.passar(2) eq(dono(M, NAVALHA), "Red")
end)

T("Carta ?: copia item de outro, eterno ou da Loja, sem girar o copiado", function(M)
    item(M, "Red", SACO, 4) M.obj(SACO).addTag("Eternal") loja(M, 1, NAVALHA) daMoedas(M, "Blue", 0) daMoedas(M, "Red", 0) usa(M, "28cdbb") opta(M, nomeDe(M, SACO)) M.passar(1) if topo(M) then resolve(M) end
    eq(moedas(M, "Blue"), 1) eq(moedas(M, "Red"), 0) eq(pesado(M, "Red", SACO), false)
    daVida(M, "Red", 5) usa(M, "28cdbb") opta(M, nomeDe(M, NAVALHA)) M.passar(0.5) if topo(M) then resolve(M) end aponta(M, "Red") eq(vida(M, "Red"), 4, "item da Loja")
end)

T("Carta ?: nenhuma habilidade de ativar da erro quando copiada", function(M)
    por(M, 1, COMUM, 30) item(M, "Blue", SACO, 4) item(M, "Red", NAVALHA, 4)
    local lista = {}
    for g, db in pairs(M.G.FS4.CardsDB) do if (db.tipo == "TESOURO" or db.tipo == "ITEM_INICIAL") and M.G.FS4.CardButtons.isActivatable(g) then table.insert(lista, g) end end
    table.sort(lista)
    for _, g in ipairs(lista) do
        daVida(M, "Blue", 20) daVida(M, "Red", 20)
        local certo, e = pcall(M.G.FS4.CardEngine.executeEffect, { kind = "resolveCardActivation", cardGuid = "copia?", ruleGuid = g }, "Blue", "Carta ?")
        M.passar(0.6)
        if not certo or #M.erros > 0 then error(g .. " " .. nomeDe(M, g) .. ": " .. tostring(certo and M.erros[1] or e)) end
        for _, c in ipairs({ "Blue", "Red" }) do D(M).pendingChoices[c], D(M).pendingTargets[c], D(M).looks[c], D(M).pendingDeaths[c] = nil, nil, nil, nil D(M).pendingChoiceQueue[c], D(M).pendingTargetQueue[c] = nil, nil end
        D(M).stack = {} if M.G.FS4.Combat.isActive() then M.G.FS4.Combat.endCombat("teste", true) end
    end
    eq(#lista > 60, true, "itens varridos: " .. #lista)
    eq(D(M).permanentCopies["copia?"], nil, "nao vira copia")
end)

T("Carta do papai: escolhe os monstros do descarte e o espaco de cada um", function(M)
    por(M, 1, COMUM, 5) por(M, 2, COMUM2, 5) descarta(M, "MONSTER", ULTRA) descarta(M, "MONSTER", ASSOMBRA) descarta(M, "MONSTER", "062603")
    usa(M, "dae66c") eq(tem(M, nomeDe(M, "062603")), false, "evento nao") opta(M, nomeDe(M, ULTRA)) opta(M, "Espaco 2") M.passar(1.5) eq(info(M, 2).guid, ULTRA) eq(info(M, 1).guid, COMUM)
    opta(M, "Pronto") M.passar(1) eq(noDesc(M, "MONSTER", ASSOMBRA), true) eq(escolha(M), nil)
end)

T("Carta do papai: nunca no espaco atacado", function(M)
    por(M, 1, COMUM, 5) por(M, 2, COMUM2, 5) descarta(M, "MONSTER", ULTRA) luta(M, 1) usa(M, "dae66c") opta(M, nomeDe(M, ULTRA)) if escolha(M) and tem(M, "Espaco 2") then opta(M, "Espaco 2") end M.passar(1.5) eq(info(M, 2).guid, ULTRA) eq(info(M, 1).guid, COMUM)
end)

T("Chave: +1 ataque ao jogador da vez, ou o topo num espaco a escolha", function(M)
    local a = D(M).attacksRemaining usa(M, "78ac26") opta(M, "+1 Ataque") eq(D(M).attacksRemaining, a + 1)
    por(M, 1, COMUM, 5) por(M, 2, COMUM2, 5) noTopo(M, ULTRA) usa(M, "78ac26") M.G.FS4.CardEngine.pickChoice("Blue", 2) M.passar(0.8) opta(M, "Espaco 2") M.passar(2.5) eq(info(M, 2).guid, ULTRA) eq(info(M, 1).guid, COMUM)
end)

T("Chave de ouro: ataques ao baralho sem gastar, e o ataque normal continua valendo um", function(M)
    por(M, 1, COMUM, 5) por(M, 2, COMUM2, 5) usa(M, "7b8e1b") local a = D(M).attacksRemaining
    noTopo(M, ULTRA) atacaTopo(M, 2) eq(lutando(M), true) eq(D(M).attacksRemaining, a, "o baralho nao gasta") M.G.FS4.Combat.endCombat("teste", true) M.passar(1)
    noTopo(M, ASSOMBRA) atacaTopo(M, 2) eq(lutando(M), true, "de novo") M.G.FS4.Combat.endCombat("teste", true) M.passar(1)
    luta(M, 1) eq(lutando(M), true) eq(D(M).attacksRemaining, a - 1, "o monstro gasta") vira(M) eq(D(M).freeDeckAttacks, false)
end)

T("Contato de emergencia: monstro no fundo do baralho, espaco reposto, sem luta", function(M)
    por(M, 1, COMUM, 5) luta(M, 1) usa(M, "b81489") M.passar(3) eq(lutando(M), false) eq(M.obj(COMUM), nil, "dentro do baralho")
    local b = M.G.FS4.TableAPI.getDeckObject("MONSTER").getObjects() eq(b[#b].guid, COMUM, "no fundo") eq(info(M, 1) ~= nil, true, "espaco reposto")
end)

T("Hagalaz: depois de olhar, descarta Sala ou monstro, mas so monstro mesmo", function(M)
    por(M, 1, COMUM, 5) por(M, 2, COMUM2, 5) usa(M, "08034b") opta(M, "Monstros") M.passar(2) M.G.FS4_UI_LookConfirm(M.Player.Blue, nil, "fs4_look_ok_Blue") M.passar(3) eq(info(M, 1).guid, COMUM)
    luta(M, 1) eq(tem(M, nomeDe(M, COMUM2)), true) opta(M, nomeDe(M, COMUM2)) M.passar(2) eq(noDesc(M, "MONSTER", COMUM2), true) eq(M.G.FS4.Combat.classifyMonsterSlot(2) ~= "VAZIO", true, "espaco reposto")
end)

T("Ehwaz: troca os monstros nao atacados e repoe os espacos", function(M)
    por(M, 1, COMUM, 5) por(M, 2, COMUM2, 5) luta(M, 1) usa(M, "c4f47a") M.passar(3) eq(info(M, 1).guid, COMUM) eq(noDesc(M, "MONSTER", COMUM2), true) eq(M.G.FS4.Combat.classifyMonsterSlot(2) ~= "VAZIO", true)
end)

T("Controle Quebrado: pode recusar, mostra todos os espacos, e o que foi atacado some da lista", function(M)
    item(M, "Blue", "9c171e", 5) item(M, "Blue", SACO, 4) por(M, 1, COMUM, 5) por(M, 2, COMUM2, 5) ativa(M, "Blue", SACO) M.passar(1) opta(M, "Nao descartar") eq(info(M, 1).guid, COMUM) eq(info(M, 2).guid, COMUM2)
    M.G.FS4.CardEngine.executeEffect({ kind = "discardMonsterOrRoom" }, "Blue", "Hagalaz") luta(M, 1) opta(M, nomeDe(M, COMUM)) M.passar(1) eq(info(M, 1).guid, COMUM, "atacado com a janela aberta")
end)

T("Hagalaz e Ehwaz: evento parado no espaco nao e monstro", function(M)
    por(M, 1, COMUM, 5) M.porMonstro(2, "0f2873") M.passar(2) M.G.FS4.Stack.clearAll("Blue") D(M).pendingChoices, D(M).pendingTargets = {}, {} if not M.obj("0f2873") or M.G.FS4.Combat.classifyMonsterSlot(2) == "VAZIO" then M.trazer("0f2873", (function() local q = M.G.FS4.Config.MONSTER_SLOTS[2].pos return { q.x, 2.2, q.z } end)(), 180) M.passar(1) end
    eq(M.G.FS4.Combat.classifyMonsterSlot(2), "EVENTO", "preparo") M.G.FS4.CardEngine.runEffectDef(M.G.FS4.CardsDB["08034b"].efeitos[1].after, "Blue", "Hagalaz") M.passar(1) eq(tem(M, nomeDe(M, COMUM)), true) eq(tem(M, nomeDe(M, "0f2873")), false, "Hagalaz")
    M.G.FS4.CardEngine.closeChoice("Blue") usa(M, "c4f47a") M.passar(3) eq(noDesc(M, "MONSTER", COMUM), true) eq(noDesc(M, "MONSTER", "0f2873"), false, "Ehwaz")
end)

T("Contato de emergencia: nao serve para ataque a jogador", function(M)
    por(M, 1, COMUM, 5) sala(M, "acbda9") M.G.FS4.Combat.startPlayerAttack("Red", "Blue") M.passar(0.5) eq(lutando(M), true, "preparo") usa(M, "b81489") M.passar(2) eq(lutando(M), true, "a luta continua") eq(info(M, 1).guid, COMUM)
end)

T("Imperatriz: +1 tambem nas rolagens que aplicam na hora", function(M)
    usa(M, "27b7c0") aponta(M, "Blue") M.G.FS4.CardEngine.KINDS.teste8b = function(e) D(M).visto8b = e.roll return true end
    M.dado = 3 M.G.FS4.Stack.rollThen("Blue", "Blue", "teste", { kind = "teste8b" }) M.dado = nil eq(D(M).visto8b, 4)
end)

T("Bola de pelo: nao rola contra a morte direta", function(M)
    item(M, "Red", "8ff53f", 5) M.dado = 6 local n = 0 local f = M.G.FS4.Stack.fireRollHooks M.G.FS4.Stack.fireRollHooks = function(...) n = n + 1 return f(...) end usa(M, "a50474") aponta(M, "Red") M.passar(1.5) M.dado = nil eq(vida(M, "Red"), 0) eq(n, 0, "rolagens")
end)

T("Pilulas 807ea9: a devolucao espera quem esta olhando o baralho de loot", function(M)
    nMao(M, "Blue", 2) nMao(M, "Red", 0) usaDado(M, "807ea9", 3) M.passar(2) usa(M, "01700c", "Red") M.passar(1) eq(D(M).looks.Red ~= nil, true, "preparo") M.G.FS4.CardEngine.pickChoice("Blue", 1) M.passar(2) eq(mao(M, "Blue"), 5, "ainda na mao")
    M.G.FS4_UI_LookConfirm(M.Player.Red, nil, "fs4_look_ok_Red") M.passar(4) eq(mao(M, "Blue"), 4)
end)

T("Julgamento: quem destroi escolhe a alma, e ela vai para o descarte certo", function(M)
    alma(M, "Red", COMUM) alma(M, "Red", SACO) usa(M, "a8f306") opta(M, "mais almas") opta(M, nomeDe(M, SACO), "Red") M.passar(2) eq(almas(M, "Red"), 2, "sobra o Hush, que vale 2") eq(noDesc(M, "TREASURE", SACO), true)
end)

T("Julgamento: todos os empatados podem ser escolhidos", function(M)
    alma(M, "Red", BONUS_A) alma(M, "Green", "586c41") usa(M, "a8f306") eq(opcoes(M), 4)
end, QUATRO)

T("O Diabo: destroi o seu e rouba de jogador ou da Loja, sem limite de 4", function(M)
    item(M, "Blue", SACO, 4) for i, g in ipairs({ NAVALHA, BOOM, FUNDIDORA, "fbc3d2" }) do item(M, "Red", g, 8 + i) end loja(M, 1, "e7b89d")
    usa(M, "f72dbb") opta(M, nomeDe(M, SACO)) M.passar(1) opta(M, nomeDe(M, "e7b89d")) M.passar(2) eq(dono(M, "e7b89d"), "Blue") eq(noDesc(M, "TREASURE", SACO), true)
end)

T("O Diabo: a Sacola do Almoco impede a destruicao, e nada e roubado", function(M)
    item(M, "Blue", "e53888", 5) item(M, "Red", NAVALHA, 5) usa(M, "f72dbb") opta(M, nomeDe(M, "e53888")) M.passar(1) eq(escolha(M), nil) eq(dono(M, NAVALHA), "Red") eq(dono(M, "e53888"), "Blue")
end)

T("Forca: fora da vez so o +1 de ataque; na vez, mais um ataque", function(M)
    local a = D(M).attacksRemaining usa(M, "b8a42f") aponta(M, "Red") M.passar(2) eq(ataque(M, "Red"), 2) eq(D(M).attacksRemaining, a, "o da vez nao ganha")
    usa(M, "b8a42f") aponta(M, "Blue") M.passar(2) eq(ataque(M, "Blue"), 2) eq(D(M).attacksRemaining, a + 1)
end)

T("O Tolo: acaba o turno mesmo com ataque obrigatorio, e os loots cancelados vao para o descarte", function(M)
    D(M).mustAttackDeck = 1 D(M).attacksRemaining = 1 joga(M, "f84102", "Red") usa(M, "9bf3bd") M.passar(6) eq(D(M).activeColor, "Red") eq(noDesc(M, "LOOT", "f84102"), true)
end)

T("O Sol: turno extra depois deste, e a carta vai para o fundo do baralho", function(M)
    usa(M, "c68ee3") M.passar(2) local b = M.G.FS4.TableAPI.getDeckObject("LOOT").getObjects() eq(b[#b].guid, "c68ee3") vira(M) eq(D(M).activeColor, "Blue") vira(M) eq(D(M).activeColor, "Red")
end)

T("O Sol fora da vez: o turno extra e de quem usou, e a ordem continua certa", function(M)
    usa(M, "c68ee3", "Green") M.passar(2) vira(M) eq(D(M).activeColor, "Green", "extra") vira(M) eq(D(M).activeColor, "Red", "segue de quem jogava") vira(M) eq(D(M).activeColor, "Green") vira(M) eq(D(M).activeColor, "Blue")
end, TRES)

T("O Sol fora da vez, passando pelo End Turn do TTS: mesma ordem", function(M)
    local function fim(cor) M.G.Turns.turn_color = cor M.passar(7) end
    usa(M, "c68ee3", "Green") M.passar(2) fim("Red") eq(D(M).activeColor, "Green", "extra") fim("Blue") eq(D(M).activeColor, "Red", "segue de quem jogava") fim("Green") eq(D(M).activeColor, "Green") eq(D(M).extraTurnFrom, nil)
end, TRES)

T("O Sol na propria vez pelo End Turn do TTS: o fim do turno roda uma vez por turno", function(M)
    local n, f = 0, M.G.FS4.TurnEngine.runEndOfTurn M.G.FS4.TurnEngine.runEndOfTurn = function(...) n = n + 1 return f(...) end
    usa(M, "c68ee3") M.passar(2) M.G.Turns.turn_color = "Red" M.passar(7) eq(D(M).activeColor, "Blue", "extra") eq(n, 1) M.G.Turns.turn_color = "Red" M.passar(7) eq(D(M).activeColor, "Red") eq(n, 2)
end)

T("O Sol duas vezes no mesmo turno: dois turnos extras", function(M)
    usa(M, "c68ee3") M.passar(2) usa(M, "c68ee3", "Red") M.passar(2) vira(M) eq(D(M).activeColor, "Blue") vira(M) eq(D(M).activeColor, "Red") vira(M) eq(D(M).activeColor, "Red", "o turno normal dele") vira(M) eq(D(M).activeColor, "Blue")
end)

T("Marcador magico: muda o numero de um loot na Pilha", function(M)
    daMoedas(M, "Red", 0) joga(M, "4206ed", "Red") usa(M, "d3dd21") opta(M, "Na Pilha") opta(M, "3 vira 4") resolve(M) M.passar(1) eq(moedas(M, "Red"), 4)
    eq(M.G.FS4.CardsDB["4206ed"].efeitos[1].amount, 3, "o cadastro nao muda")
end)

T("Marcador magico: item em jogo ate o fim do turno, tambem depois de carregar o save, entre 1 e 6", function(M)
    item(M, "Blue", SACO, 4) daMoedas(M, "Blue", 0) usa(M, "d3dd21") opta(M, nomeDe(M, SACO)) eq(tem(M, "vira 0"), false) opta(M, "1 vira 2") salva(M) ativa(M, "Blue", SACO) M.passar(0.5) eq(moedas(M, "Blue"), 2)
    vira(M) vira(M) daMoedas(M, "Blue", 0) ativa(M, "Blue", SACO) eq(moedas(M, "Blue"), 1, "voltou ao normal")
end)

T("Marcador magico: numero de uma tabela de dado que ja esta na Pilha", function(M)
    daMoedas(M, "Blue", 0) usa(M, "d31c42") usa(M, "d3dd21") opta(M, "Na Pilha") opta(M, "1 vira 2") resolve(M, 1) M.passar(1) eq(moedas(M, "Blue"), 2)
end)

T("Moeda grudada: 1-3 vai para a mao do jogador a esquerda, 4-6 paga 5c e e descartada", function(M)
    nMao(M, "Red", 0) nMao(M, "Green", 0) usaDado(M, "f2b378", 2) M.passar(2) eq(mao(M, "Red"), 1) eq(M.Player.Red.getHandObjects()[1].getGUID(), "f2b378")
    daMoedas(M, "Blue", 0) usaDado(M, "f2b378", 5) M.passar(1) eq(moedas(M, "Blue"), 5) eq(noDesc(M, "LOOT", "f2b378"), true, "descarte")
end, TRES)

T("Coracao negro: previne 1 (nao da vida); se morrer, 2 de dano em quem nao e o alvo nem quem jogou", function(M)
    daVida(M, "Red", 3) daVida(M, "Green", 5) daVida(M, "Blue", 5) usa(M, "07d3a3") aponta(M, "Red") eq(vida(M, "Red"), 3) fere(M, "Red", 2) eq(vida(M, "Red"), 2) mata(M, "Red") M.passar(1) eq(vida(M, "Green"), 3) eq(vida(M, "Blue"), 5)
end, TRES)

T("Dagaz: lista todas as Maldicoes (sem parar na quarta)", function(M)
    for i, g in ipairs({ "00df77", "06ddef", "08e85e", "1eb7e5", "811653" }) do item(M, i < 4 and "Red" or "Blue", g, 10 + i % 4) end
    usa(M, "0c0cca") M.G.FS4.CardEngine.pickChoice("Blue", 1) M.passar(1) eq(opcoes(M), 5)
end)

T("Cartao de saida: os outros nao jogam loot nem ativam ou compram item, mas o personagem pode", function(M)
    item(M, "Red", SACO, 4) item(M, "Red", FUNDIDORA, 5) pers(M, "Red", "783629") nMao(M, "Red", 2) daMoedas(M, "Red", 0) usa(M, "8e088d")
    gira(M, "Red", SACO) eq(pilha(M), 0, "item") paga(M, "Red", FUNDIDORA, 1) M.passar(1) eq(escolha(M, "Red"), nil, "habilidade paga") eq(mao(M, "Red"), 2) gira(M, "Red", "783629") eq(pilha(M), 1, "personagem")
end)

T("Cartao de credito: o primeiro item da Loja no turno, nao o topo do baralho", function(M)
    daMoedas(M, "Blue", 20) loja(M, 1, SACO) usa(M, "d4873e") D(M).shopBuysRemaining = 3 M.G.FS4.Shop.buyTopDeck("Blue") M.passar(2) eq(moedas(M, "Blue"), 10, "topo do baralho custa 10") M.G.FS4.Shop.buySlot(1, "Blue") M.passar(2) eq(moedas(M, "Blue"), 10, "Loja de graca")
end)

T("Cartao de credito depois de ja ter comprado na Loja: nao vale", function(M)
    daMoedas(M, "Blue", 20) loja(M, 1, SACO) D(M).shopBuysRemaining = 3 M.G.FS4.Shop.buySlot(1, "Blue") M.passar(2) eq(moedas(M, "Blue"), 10) loja(M, 1, NAVALHA) usa(M, "d4873e") D(M).shopBuysRemaining = 3 M.G.FS4.Shop.buySlot(1, "Blue") M.passar(2) eq(moedas(M, "Blue"), 0)
end)

T("Acessorio de ouro: copia o item marcado e perde a copia quando ele sai", function(M)
    item(M, "Blue", "57417c", 5) usa(M, "16033c") M.passar(1) opta(M, nomeDe(M, "57417c")) M.passar(2) eq(M.G.FS4.CardEngine.ruleGuid("16033c"), "57417c") eq(rolagem(M, "Blue", 2).rollMod, 2, "Cancer e a copia") resolve(M)
    salva(M) eq(M.G.FS4.CardEngine.ruleGuid("16033c"), "57417c", "depois do save") efeito(M, "Blue", { kind = "destroyCardGuid", targetGuid = "57417c", itemOwnerColor = "Blue" }) M.passar(6) eq(M.G.FS4.CardEngine.ruleGuid("16033c"), "16033c", "sem o item marcado") eq(dono(M, "16033c"), "Blue")
end)

T("Acessorio de ouro: Maldicao e ele mesmo nao recebem o ponto", function(M)
    item(M, "Blue", MALDICAO, 6) item(M, "Blue", SACO, 4) usa(M, "16033c") M.passar(1) eq(tem(M, nomeDe(M, MALDICAO)), false) eq(tem(M, nomeDe(M, "16033c")), false) eq(tem(M, nomeDe(M, SACO)), true)
end)

T("Alma Perdida: vira alma de verdade", function(M)
    local a = almas(M, "Blue") usa(M, "16f3be") M.passar(3) eq(almas(M, "Blue"), a + 1) eq(noDesc(M, "LOOT", "16f3be"), false)
end)

T("Sacola do Almoco: a 1a destruicao vira ponto e +1 de vida; sem o ponto ou sem a carta, a vida some", function(M)
    item(M, "Blue", "e53888", 5) local v = vida(M, "Blue") efeito(M, "Blue", { kind = "destroyCardGuid", targetGuid = "e53888", itemOwnerColor = "Blue" }) M.passar(2) eq(dono(M, "e53888"), "Blue") eq(pontos(M, "e53888"), 1) eq(vida(M, "Blue"), v + 1)
    vira(M) M.passar(1) eq(vida(M, "Blue"), v + 1, "continua no outro turno") efeito(M, "Blue", { kind = "destroyCardGuid", targetGuid = "e53888", itemOwnerColor = "Blue" }) M.passar(4) eq(dono(M, "e53888"), nil) eq(vida(M, "Blue"), v)
end)

T("Costela: Runa Negra e Vaso nao descartam a mao de quem a tem", function(M)
    item(M, "Blue", "9dcf56", 5) nMao(M, "Blue", 4) usaDado(M, "d37f86", 6) M.passar(2) eq(mao(M, "Blue"), 7)
    item(M, "Red", "9dcf56", 5) daMoedas(M, "Red", 8) efeito(M, "Blue", { kind = "wipeCoinsOfColor", targetColor = "Red" }) eq(moedas(M, "Red"), 8)
end)

T("Cancer: so a primeira rolagem do turno, inclusive as que aplicam na hora", function(M)
    item(M, "Blue", "57417c", 5) M.G.FS4.CardEngine.KINDS.teste8b = function(e) D(M).visto8b = e.roll return true end
    M.dado = 3 M.G.FS4.Stack.rollThen("Blue", "Blue", "teste", { kind = "teste8b" }) eq(D(M).visto8b, 4) M.G.FS4.Stack.rollThen("Blue", "Blue", "teste", { kind = "teste8b" }) M.dado = nil eq(D(M).visto8b, 3)
end)

T("Tenia: ao errar, escolhe outro jogador vivo", function(M)
    item(M, "Blue", "c95391", 5) mata(M, "Red") daVida(M, "Green", 5) daVida(M, "Blue", 9) por(M, 1, COMUM, 5) luta(M, 1) ataca(M, 1) M.passar(1) eq(#mira(M).players, 1, "so os vivos") aponta(M, "Green") eq(vida(M, "Green"), 4)
end, TRES)

T("Moeda Carregada: +1c e recarrega um item", function(M)
    item(M, "Blue", SACO, 4) gira(M, "Blue", SACO) resolve(M) daMoedas(M, "Blue", 0) usa(M, "7bcb46") if escolha(M) then opta(M, nomeDe(M, SACO)) end M.passar(1) eq(moedas(M, "Blue"), 1) eq(pesado(M, "Blue", SACO), false)
end)

T("Ankh Quebrado: com 6 nao morre, e a vez acaba mesmo devendo um ataque", function(M)
    item(M, "Blue", ANKH, 5) D(M).mustAttackDeck = 1 D(M).attacksRemaining = 1 M.dado = 6 mata(M, "Blue") M.passar(6) M.dado = nil eq(vida(M, "Blue") > 0, true) eq(D(M).activeColor, "Red")
end)

-- ============================================================================
-- LIMITE DE 10 CARTAS NA MAO
-- ============================================================================
T("Limite de mao: quem passa a vez com 13 descarta 3, mesmo com a Costela, e nao pode fechar", function(M)
    item(M, "Blue", "9dcf56", 5) nMao(M, "Blue", 13) nMao(M, "Red", 12) vira(M)
    local antes = mao(M, "Red")
    for i = 1, 3 do if not escolha(M) then error("sem janela no descarte " .. i) end M.G.FS4_UI_ChoiceClose(M.Player.Blue, nil, "fs4_choice_close_Blue") M.passar(0.3) M.G.FS4.CardEngine.pickChoice("Blue", 1) M.passar(1.2) end
    eq(mao(M, "Blue"), 10) eq(escolha(M), nil) eq(mao(M, "Red"), antes, "so quem terminou a vez") eq(escolha(M, "Red"), nil)
end)

T("Limite de mao: com 10 cartas nada acontece; loot ganho no fim do turno conta", function(M)
    nMao(M, "Blue", 10) vira(M) eq(escolha(M), nil) vira(M) nMao(M, "Blue", 10) M.G.FS4_UI_EndTurn(M.Player.Blue) M.G.FS4.TableAPI.drawLootToPlayer("Blue", 2) M.passar(6) eq(escolha(M) ~= nil, true)
end)

print(ok .. " ok, " .. falhas .. " falhas")
if falhas > 0 then error(falhas .. " teste(s) falharam", 0) end
