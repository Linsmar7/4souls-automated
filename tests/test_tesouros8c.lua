-- ============================================================================
-- test_tesouros8c.lua — Etapa 8c: os 208 tesouros, e o golpe de quem ja morreu.
-- Uso: python tests/run_real.py test_tesouros8c.lua [parte do nome, ou 1/4, 2/4...]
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
local function gira2(M, c, g) M.obj(g).setRotation({ 0, M.G.FS4.Config.COLOR_INFO[c].rotY, 0 }) M.passar(1.5) gira(M, c, g) end
local function fechaOlhar(M, c) c = c or "Blue" M.G.FS4_UI_LookConfirm(M.Player[c], nil, "fs4_look_ok_" .. c) M.passar(2) end
local function nomeDe(M, g) return M.G.FS4.CardsDB[g].nome end

-- ============================================================================
-- COMBATE: quem morre antes do golpe nao aplica o golpe
-- ============================================================================
T("Steven mata quem ataca: o golpe desta jogada nao vale", function(M)
    por(M, 1, "e40983", 4) item(M, "Blue", "8a36dc", 5) daVida(M, "Blue", 2)
    luta(M) D(M).combat.rollNeeded = 2
    ataca(M, 2)
    eq(vida(M, "Blue"), 0, "vida") eq(hp(M, 1), 4, "vida do Steven") eq(lutando(M), false, "luta")
end)
T("Steven fere mas nao mata: o golpe vale", function(M)
    por(M, 1, "e40983", 4) daVida(M, "Blue", 3)
    luta(M) D(M).combat.rollNeeded = 2
    ataca(M, 2)
    eq(vida(M, "Blue"), 1, "vida") eq(hp(M, 1), 3, "vida do Steven") eq(lutando(M), true, "luta")
end)

-- ============================================================================
-- ATIVOS, parte 1
-- ============================================================================
T("20/20: so jogada de ataque, e sem nenhuma recarrega", function(M)
    item(M, "Blue", "849bae") rolagem(M, "Blue", 3)
    gira(M, "Blue", "849bae") M.G.FS4.Stack.resolveTop("Blue") M.passar(1)
    eq(escolha(M), nil, "janela") eq(topo(M).rollMod, 0, "bonus") eq(pesado(M, "Blue", "849bae"), false, "recarregou")
    resolve(M) por(M, 1, COMUM, 4) luta(M) rola(M, 2) ativa(M, "Blue", "849bae") opta(M, "+2")
    eq(topo(M).rollMod, 2, "bonus no ataque")
end)
T("Pe da Sorte: nao muda jogada de ataque", function(M)
    item(M, "Blue", "42e9ed") por(M, 1, COMUM, 4) luta(M) rola(M, 2) ativa(M, "Blue", "42e9ed")
    eq(escolha(M), nil, "janela") eq(topo(M).rollMod, 0, "ataque") eq(pesado(M, "Blue", "42e9ed"), false, "recarregou")
    M.G.FS4.Combat.endCombat("x", true) M.G.FS4.Stack.fizzleCombatRolls("x") rolagem(M, "Red", 3)
    ativa(M, "Blue", "42e9ed") opta(M, "+1") eq(topo(M).rollMod, 1, "outra rolagem")
end)
T("Mini Cogumelo e Dobrador: com duas rolagens, escolhe qual", function(M)
    item(M, "Blue", "00bc3d") item(M, "Blue", "46407e", 5) rolagem(M, "Red", 5) rolagem(M, "Blue", 4)
    ativa(M, "Blue", "00bc3d") eq(opcoes(M), 2, "rolagens") M.G.FS4.CardEngine.pickChoice("Blue", 2) M.passar(0.5) opta(M, "-2")
    eq(M.G.FS4.Stack.getItems()[1].rollMod, -2, "dado do Vermelho") eq(topo(M).rollMod, 0, "o outro")
    ativa(M, "Blue", "46407e") M.G.FS4.CardEngine.pickChoice("Blue", 1) M.passar(0.5) eq(topo(M).rollMod, 1, "Dobrador")
end)
T("Divindade e Libra: mudam o resultado; sem dado, recarregam", function(M)
    item(M, "Blue", "e213e5") item(M, "Blue", "bb7df3", 5)
    ativa(M, "Blue", "bb7df3") eq(pesado(M, "Blue", "bb7df3"), false, "Libra recarregou")
    ativa(M, "Blue", "e213e5") eq(pesado(M, "Blue", "e213e5"), false, "Divindade recarregou")
    local r = rolagem(M, "Red", 5) ativa(M, "Blue", "bb7df3") eq(r.rollBase + r.rollMod, 3, "Libra")
    ativa(M, "Blue", "e213e5") opta(M, "para 1") eq(r.rollBase + r.rollMod, 1, "Divindade")
end)
T("A Biblia: cancelar o ataque nao da outro, e so mata a Mamae", function(M)
    item(M, "Blue", "8cbf66") por(M, 1, COMUM) por(M, 2, "7dda0b")
    luta(M) local antes = D(M).attacksRemaining
    ativa(M, "Blue", "8cbf66") eq(tem(M, "maldicao"), false, "sem maldicao em jogo")
    opta(M, "Cancelar") eq(lutando(M), false, "luta") eq(D(M).attacksRemaining, antes, "ataques")
    gira2(M, "Blue", "8cbf66") resolve(M)
    eq(opcoes(M), 1, "opcoes") opta(M, "Matar: Mam") M.passar(3)
    eq(info(M, 1).guid, COMUM, "o monstro comum continua") eq(info(M, 2) and info(M, 2).guid ~= "7dda0b" or not info(M, 2), true, "Mamae morta")
end)
T("A Pa: escolhe o monstro, evento nao entra", function(M)
    item(M, "Blue", "41bc02") descarta(M, "MONSTER", COMUM) descarta(M, "MONSTER", COMUM2)
    local evento for g, e in pairs(M.G.FS4.CardsDB) do if e.tipo == "EVENTO_MONSTRO" and (not evento or g < evento) then evento = g end end
    descarta(M, "MONSTER", evento)
    ativa(M, "Blue", "41bc02") eq(opcoes(M), 2, "opcoes") opta(M, nomeDe(M, COMUM)) M.passar(2)
    eq(noDesc(M, "MONSTER", COMUM), false, "saiu do descarte") eq(noDesc(M, "MONSTER", COMUM2), true, "o outro ficou")
    local ordem = M.G.FS4.DeckLook.deckOrder("MONSTER") eq(ordem[COMUM], 1, "posicao no baralho")
end)
T("Admirador Distante: quem ativou joga a carta sem gastar a jogada", function(M)
    item(M, "Blue", "93c585") semLootMao(M, "Red")
    daLoot(M, "Red", 2) local antes = D(M).lootPlaysRemaining
    ativa(M, "Blue", "93c585") aponta(M, "Red") eq(opcoes(M, "Red"), 2, "Vermelho escolhe a carta")
    M.G.FS4.CardEngine.pickChoice("Red", 1) M.passar(0.4)
    eq(topo(M) and topo(M).type, "LOOT", "loot na Pilha") eq(topo(M).ownerColor, "Blue", "dono") eq(D(M).lootPlaysRemaining, antes, "jogadas") eq(mao(M, "Red"), 1, "mao do Vermelho")
end)
T("Amigo Vagabundo: loot 1 e uma carta da mao no topo", function(M)
    item(M, "Blue", "acca98") nMao(M, "Blue", 1) ativa(M, "Blue", "acca98") M.passar(2)
    eq(mao(M, "Blue"), 2, "comprou") eq(opcoes(M), 2, "escolhe qual volta") M.G.FS4.CardEngine.pickChoice("Blue", 1) M.passar(2) eq(mao(M, "Blue"), 1, "devolveu")
end)
T("Bateria: outro item (nunca ela), de qualquer jogador", function(M)
    item(M, "Blue", "c7fce7") ativa(M, "Blue", "c7fce7") eq(pesado(M, "Blue", "c7fce7"), false, "sem outro item, recarrega")
    item(M, "Red", NAVALHA) M.obj(NAVALHA).setRotation({ 0, 90, 0 }) M.passar(0.5)
    ativa(M, "Blue", "c7fce7")
    eq(tem(M, "Bateria"), false, "nao oferece a si mesma")
end)
T("Bebe Arco-Iris: 1 de dano em cada um, e nao em cada um por jogador", function(M)
    item(M, "Blue", "30362b") for _, c in ipairs(TRES) do daVida(M, c, 4) end
    ativa(M, "Blue", "30362b") opta(M, "dano") for _, c in ipairs(TRES) do eq(vida(M, c), 3, "vida " .. c) end
end, TRES)
T("Cabeca de Krampus: 1 em cada jogador, ou 1 em cada monstro", function(M)
    item(M, "Blue", "c4f24e") for _, c in ipairs(TRES) do daVida(M, c, 4) end por(M, 1, COMUM, 4) por(M, 2, COMUM2, 4)
    ativa(M, "Blue", "c4f24e") resolve(M, 2) for _, c in ipairs(TRES) do eq(vida(M, c), 3, "vida " .. c) end
    gira2(M, "Blue", "c4f24e") resolve(M) resolve(M, 5)
    eq(hp(M, 1), 3, "monstro 1") eq(hp(M, 2), 3, "monstro 2")
end, TRES)
T("Bolsa Misteriosa: e de ativar, e nao age sozinha no inicio do turno", function(M)
    item(M, "Red", "004a9d") vira(M) for _, i in ipairs(M.G.FS4.Stack.getItems()) do if tostring(i.title):find("Misteriosa") then error("rolou sozinha") end end
    local antes = moedas(M, "Red") ativa(M, "Red", "004a9d") resolve(M, 4) eq(moedas(M, "Red"), antes + 4, "moedas")
end)
T("Caixa de Pandora: 6 vira alma, 3 mata um monstro", function(M)
    item(M, "Blue", "4733e7") M.dado = 6 ativa(M, "Blue", "4733e7") M.dado = nil M.passar(3) eq(almas(M, "Blue"), 1, "almas") eq(noDesc(M, "TREASURE", "4733e7"), false, "nao esta no descarte")
end)
T("Caixa!: as jogadas sao do dono, tambem fora da vez", function(M)
    item(M, "Red", "b1b42e") local antes = D(M).lootPlaysRemaining ativa(M, "Red", "b1b42e")
    eq(D(M).lootPlaysRemaining, antes, "jogadas do Azul") eq((D(M).extraLootPlays.Red or 0) >= 50, true, "jogadas do Vermelho")
end)
T("Carta do Caos: alma de qualquer jogador, item sem maldicao", function(M)
    item(M, "Blue", "04f370") alma(M, "Red", BONUS_A) alma(M, "Green", "7dda0b") alma(M, "Green", "a546cc") item(M, "Red", MALDICAO, 5)
    ativa(M, "Blue", "04f370") opta(M, "alma") eq(opcoes(M), 3, "almas de todos") opta(M, "(" .. M.G.FS4.Config.getColorName("Red") .. ")") M.passar(2)
    eq(almas(M, "Red"), 0, "alma do Vermelho") eq(almas(M, "Green") >= 2, true, "as do Verde ficam")
end, TRES)
T("Carta do Caos: o item pode ser da Loja, a maldicao nao entra", function(M)
    item(M, "Blue", "04f370") item(M, "Red", MALDICAO, 5) loja(M, 1, NAVALHA)
    ativa(M, "Blue", "04f370") opta(M, "item") eq(tem(M, nomeDe(M, MALDICAO)), false, "maldicao") opta(M, nomeDe(M, NAVALHA)) M.passar(2)
    eq(noDesc(M, "TREASURE", NAVALHA), true, "destruido")
end)
T("Cartao de Fidelidade: descartar um item da Loja e obrigatorio", function(M)
    item(M, "Blue", "99df0b") loja(M, 1, NAVALHA) loja(M, 2, SACO) ativa(M, "Blue", "99df0b")
    fechaOlhar(M) M.G.FS4.CardEngine.closeChoice("Blue") M.passar(0.5)
    eq(escolha(M) ~= nil, true, "janela continua") opta(M, nomeDe(M, NAVALHA)) M.passar(2) eq(noDesc(M, "TREASURE", NAVALHA), true, "descartado")
end)
T("Chapeu de Anfitriao: ao prevenir, causa 1 a um jogador", function(M)
    item(M, "Blue", "d0e490") daVida(M, "Red", 3) ativa(M, "Blue", "d0e490") daVida(M, "Blue", 3)
    fere(M, "Blue", 1) eq(vida(M, "Blue"), 3, "preveniu") aponta(M, "Red") eq(vida(M, "Red"), 2, "1 de dano")
    fere(M, "Blue", 1) eq(vida(M, "Blue"), 2, "so o proximo")
end)
T("Chave Vermelha: nao ativa durante um ataque", function(M)
    item(M, "Blue", "cade6e") por(M, 1, COMUM, 4) luta(M) ativa(M, "Blue", "cade6e") eq(escolha(M), nil, "janela") eq(pesado(M, "Blue", "cade6e"), false, "recarregou")
    M.G.FS4.Combat.endCombat("x", true) D(M).roomsEnabled = true gira2(M, "Blue", "cade6e") resolve(M) eq(opcoes(M) >= 2, true, "escolhe o baralho")
end)
T("Descarga!: vai para o fundo do baralho, nao para o descarte", function(M)
    item(M, "Blue", "345fa0") por(M, 1, COMUM) por(M, 2, COMUM2) luta(M, 1)
    ativa(M, "Blue", "345fa0") opta(M, "Monstros") M.passar(3)
    eq(noDesc(M, "MONSTER", COMUM2), false, "descarte") eq(M.obj(COMUM2), nil, "no baralho") eq(info(M, 1).guid, COMUM, "o atacado fica")
    M.G.FS4.Combat.endCombat("x", true) loja(M, 1, NAVALHA) loja(M, 2, SACO) M.obj("345fa0").setRotation({ 0, 180, 0 }) M.passar(0.5)
    M.girar(M.obj("345fa0"), "Blue") resolve(M) opta(M, "Loja") M.passar(4)
    eq(noDesc(M, "TREASURE", NAVALHA), false, "Loja no descarte") eq(naLoja(M, NAVALHA), nil, "saiu") eq(M.G.FS4.Shop.getCardInSlot(1) ~= nil, true, "reposto")
end)
T("Descascador: um de cada baralho; sem Salas, a Sala fica", function(M)
    D(M).roomsEnabled = false item(M, "Blue", "ea787b") local l, t, m, s = nDesc(M, "LOOT"), nDesc(M, "TREASURE"), nDesc(M, "MONSTER"), nDesc(M, "ROOM")
    ativa(M, "Blue", "ea787b") M.passar(3) eq(nDesc(M, "LOOT"), l + 1, "loot") eq(nDesc(M, "TREASURE"), t + 1, "tesouro") eq(nDesc(M, "MONSTER"), m + 1, "monstro") eq(nDesc(M, "ROOM"), s, "sala")
end)
T("Jarro de Moscas: ativa removendo pontos; monstro morto por qualquer um poe ponto", function(M)
    item(M, "Red", "3280f2") por(M, 1, COMUM, 1) bate(M, 1, 5, "Blue") M.passar(4) eq(pontos(M, "3280f2"), 1, "ponto")
    eq(M.G.FS4.CustomCards.DEFS["3280f2"].paid, nil, "sem botao de pagar") nMao(M, "Red", 0) ativa(M, "Red", "3280f2") M.passar(2) eq(mao(M, "Red"), 1, "loot") eq(pontos(M, "3280f2"), 0, "gastou")
    pontos(M, "3280f2", 3) por(M, 2, COMUM2, 4) gira2(M, "Red", "3280f2") resolve(M)
    opta(M, "3 pontos", "Red") mira1(M, 2, "Red") eq(hp(M, 2), 3, "1 de dano")
end)
T("Toque de Midas e Ultra Garoto: monstro morto por outro tambem conta", function(M)
    item(M, "Red", "6bfee4") item(M, "Red", "63add9", 5) por(M, 1, COMUM, 1) local m = moedas(M, "Red")
    bate(M, 1, 5, "Blue") M.passar(4) eq(moedas(M, "Red"), m + 3, "moedas") eq(pontos(M, "63add9"), 1, "ponto")
end)
T("Mosca Inteligente: recarrega ao sofrer dano", function(M)
    item(M, "Blue", "4d6bf1") daVida(M, "Blue", 4) gira(M, "Blue", "4d6bf1") eq(pesado(M, "Blue", "4d6bf1"), true, "desativada")
    fere(M, "Blue", 1) opta(M, "Nao recarregar") M.passar(1) eq(pesado(M, "Blue", "4d6bf1"), true, "pode recusar") fere(M, "Blue", 1) opta(M, "Recarregar") M.passar(1) eq(pesado(M, "Blue", "4d6bf1"), false, "recarregou")
end)
T("O D100: 5 da +1 de vida", function(M)
    item(M, "Blue", "4edd0b") local v = vida(M, "Blue") ativa(M, "Blue", "4edd0b") resolve(M, 5) eq(vida(M, "Blue"), v + 1, "vida")
end)
T("O D20: tambem rerola item da Loja", function(M)
    item(M, "Blue", "a8fdb6") loja(M, 1, NAVALHA) ativa(M, "Blue", "a8fdb6") opta(M, nomeDe(M, NAVALHA)) M.passar(2) eq(noDesc(M, "TREASURE", NAVALHA), true, "destruido") eq(M.G.FS4.Shop.getCardInSlot(1) ~= nil, true, "reposto")
end)
T("O D4: rerola todos os itens do escolhido", function(M)
    item(M, "Blue", "10cdb5") item(M, "Red", NAVALHA, 4) item(M, "Red", SACO, 5) local n = tesouros(M, "Red")
    ativa(M, "Blue", "10cdb5") aponta(M, "Red") M.passar(5) eq(noDesc(M, "TREASURE", NAVALHA), true, "um") eq(noDesc(M, "TREASURE", SACO), true, "outro") eq(tesouros(M, "Red"), n, "mesma quantidade")
end)
T("NAO!: cancela habilidade de item, mas nao loot", function(M)
    item(M, "Red", "f742d4") item(M, "Blue", SACO, 5) joga(M, "39d466") gira(M, "Red", "f742d4") M.G.FS4.Stack.resolveTop("Red") M.passar(1)
    eq(topo(M) and topo(M).type, "LOOT", "loot continua") eq(pesado(M, "Red", "f742d4"), false, "recarregou") resLoot(M)
    local m = moedas(M, "Blue") gira(M, "Blue", SACO) ativa(M, "Red", "f742d4") eq(pilha(M), 0, "cancelado") eq(moedas(M, "Blue"), m, "sem moeda")
end)
T("Nao e Feijao Branco: so o que mira item ou rolagem sua", function(M)
    item(M, "Red", "a46067") item(M, "Blue", SACO, 5) item(M, "Blue", "a8fdb6", 6)
    gira(M, "Blue", SACO) ativa(M, "Red", "a46067") eq(pilha(M), 1, "Saco de Moedas nao mira nada") eq(pesado(M, "Red", "a46067"), false, "recarregou") resolve(M)
    gira(M, "Blue", "a8fdb6") ativa(M, "Red", "a46067") eq(pilha(M), 0, "O D20 cancelado")
end)
T("Pata do Guppy: pagar vida nao e sofrer dano", function(M)
    item(M, "Blue", "e2eef2") item(M, "Blue", "a585ee", 5) efeito(M, "Blue", { kind = "preventDamage", amount = 1 }) daVida(M, "Blue", 3) nMao(M, "Blue", 0)
    ativa(M, "Blue", "e2eef2") M.passar(2) eq(vida(M, "Blue"), 2, "pagou") eq(mao(M, "Blue"), 0, "Pochete nao reage") aponta(M, "Red") daVida(M, "Red", 4)
    fere(M, "Red", 3) eq(vida(M, "Red"), 3, "preveniu 2")
end)
T("Placebo: item nao eterno, tambem da Loja", function(M)
    item(M, "Blue", "c44ff2") item(M, "Red", SACO, 5) eterno(M, "Red", NAVALHA, 6) local m = moedas(M, "Blue")
    ativa(M, "Blue", "c44ff2") eq(tem(M, nomeDe(M, NAVALHA)), false, "eterno") eq(tem(M, "Placebo"), false, "ele mesmo") opta(M, nomeDe(M, SACO)) eq(moedas(M, "Blue"), m + 1, "copiou")
end)
T("Plano C: no fim do turno todos morrem", function(M)
    item(M, "Blue", "7d7afa") por(M, 1, COMUM) ativa(M, "Blue", "7d7afa") opta(M, nomeDe(M, COMUM)) M.passar(4) eq(vida(M, "Blue") > 0, true, "ainda vivo")
    salva(M) local mortes = {} local f = M.G.processarMorteIsaac M.G.processarMorteIsaac = function(p) mortes[p.cor] = true return f(p) end
    vira(M) for _, c in ipairs(TRES) do eq(mortes[c], true, "morte " .. c) end
end, TRES)
T("Sutia da Mamae: 3 de dano viram 1", function(M)
    item(M, "Blue", "c55d52") daVida(M, "Red", 5) ativa(M, "Blue", "c55d52") aponta(M, "Red") fere(M, "Red", 3) eq(vida(M, "Red"), 4, "vida") fere(M, "Red", 2) eq(vida(M, "Red"), 2, "so o proximo")
end)
T("Tecla R: entra desativada e destroi todas as almas", function(M)
    item(M, "Blue", "1ee418") M.passar(3) eq(pesado(M, "Blue", "1ee418"), true, "entrou desativada")
    alma(M, "Red", "7dda0b") alma(M, "Red", "a546cc") alma(M, "Blue", BONUS_A)
    M.G.FS4.CardEngine.executeEffect({ kind = "resolveCardActivation", cardGuid = "1ee418" }, "Blue", "Tecla R") M.passar(8)
    eq(almas(M, "Red"), 0, "almas do Vermelho") eq(almas(M, "Blue"), 0, "almas do Azul") eq(mao(M, "Red"), 3, "mao") eq(noDesc(M, "MONSTER", "7dda0b"), true, "Mamae no descarte")
end)
T("Tecnologia X: 3 pontos matam jogador ou monstro", function(M)
    item(M, "Blue", "9a9e5e") pontos(M, "9a9e5e", 3) paga(M, "Blue", "9a9e5e", 1) resolve(M) aponta(M, "Red") M.passar(1) eq(vida(M, "Red"), 0, "Vermelho")
end)
T("O Bau: destruido, vira alma", function(M)
    item(M, "Blue", "b9a7e4") efeito(M, "Red", { kind = "destroyCardGuid", targetGuid = "b9a7e4", itemOwnerColor = "Blue" }) M.passar(4) eq(almas(M, "Blue"), 1, "alma") eq(noDesc(M, "TREASURE", "b9a7e4"), false, "descarte")
end)
T("Bauzinho: 3-4 devolve uma ao topo; 5-6 outro item seu", function(M)
    item(M, "Blue", "bbee20") item(M, "Blue", SACO, 5) item(M, "Red", NAVALHA, 5) nMao(M, "Blue", 0) por(M, 1, COMUM, 1) bate(M, 1, 5) M.passar(3)
    while topo(M) and not tostring(topo(M).title):find("Bauzinho") do resolve(M) end
    resolve(M, 3) M.passar(3) eq(mao(M, "Blue") >= 2, true, "loot 2") eq(escolha(M) ~= nil, true, "escolhe a que volta")
end)
T("9 Volts, Bateria Bebe e O Habito: da para recusar", function(M)
    item(M, "Blue", "995efc") item(M, "Blue", SACO, 5) item(M, "Blue", NAVALHA, 6) gira(M, "Blue", SACO) resolve(M) M.obj(NAVALHA).setRotation({ 0, M.obj(SACO).getRotation().y, 0 }) M.passar(0.5)
    efeito(M, "Blue", { kind = "mayRechargeOwnItems", amount = 2 }) eq(tem(M, "Nao recarregar"), true, "pode recusar")
    opta(M, nomeDe(M, SACO)) M.passar(2) eq(pesado(M, "Blue", SACO), false, "1o") eq(tem(M, "Nao recarregar"), true, "pergunta mesmo com um item so") opta(M, nomeDe(M, NAVALHA)) M.passar(1) eq(pesado(M, "Blue", NAVALHA), false, "2o")
end)

-- ============================================================================
-- ATIVOS, parte 2: cartas que so avisavam
-- ============================================================================
T("Manual do Monstro: o jogador ativo deve atacar o escolhido", function(M)
    por(M, 1, COMUM, 4) por(M, 2, COMUM2, 4) item(M, "Blue", "363693") ativa(M, "Blue", "363693") opta(M, nomeDe(M, COMUM2))
    eq(preso(M), true, "nao passa a vez") luta(M, 1) eq(lutando(M), false, "outro alvo e recusado")
    luta(M, 2) eq(alvo(M), COMUM2, "ataca o escolhido") M.G.FS4.Combat.endCombat("x", true) eq(preso(M), false, "cumpriu")
end)
T("Isca: troca de lugar com o item escolhido", function(M)
    item(M, "Blue", "769a3d") item(M, "Red", SACO) eterno(M, "Red", NAVALHA, 2) ativa(M, "Blue", "769a3d")
    eq(tem(M, nomeDe(M, NAVALHA)), false, "eterno nao entra") opta(M, nomeDe(M, SACO)) M.passar(2)
    eq(dono(M, SACO), "Blue", "item") eq(dono(M, "769a3d"), "Red", "Isca") eq(pesado(M, "Red", "769a3d"), true, "a Isca continua virada")
end)
T("Isca: sem item para trocar, recarrega", function(M)
    item(M, "Blue", "769a3d") ativa(M, "Blue", "769a3d") M.passar(1) eq(escolha(M), nil, "janela") eq(pesado(M, "Blue", "769a3d"), false, "recarregou")
end)
T("Indefinido: vira copia ate o proximo turno do dono", function(M)
    item(M, "Blue", "529d4e") loja(M, 1, SACO) ativa(M, "Blue", "529d4e") opta(M, nomeDe(M, SACO)) M.passar(2)
    eq(M.G.FS4.CardEngine.ruleGuid("529d4e"), SACO, "copiou") eq(pesado(M, "Blue", "529d4e"), false, "recarregou") salva(M) M.passar(3)
    local m = moedas(M, "Blue") gira2(M, "Blue", "529d4e") resolve(M) eq(moedas(M, "Blue"), m + 1, "age como o Saco")
    vira(M) eq(M.G.FS4.CardEngine.ruleGuid("529d4e"), SACO, "no turno do outro") vira(M)
    eq(M.G.FS4.CardEngine.ruleGuid("529d4e"), "529d4e", "voltou a ser ele")
    while pilha(M) > 0 do resolve(M) end
    local g = M.G.FS4.Shop.getCardInSlot(1).getGUID() opta(M, "Descartar") M.passar(2) eq(noDesc(M, "TREASURE", g), true, "descartou item da Loja")
end)
T("Bola da Amizade: guarda e solta o monstro", function(M)
    por(M, 1, COMUM, 4) por(M, 2, COMUM2, 4) item(M, "Blue", "77d4fb") ativa(M, "Blue", "77d4fb") opta(M, nomeDe(M, COMUM2)) M.passar(3)
    eq(info(M, 2).guid ~= COMUM2, true, "saiu do espaco") eq(info(M, 2).ocupado, true, "espaco reposto") salva(M)
    eq(M.obj("77d4fb").getDescription():find("Embaixo", 1, true) ~= nil, true, "nome embaixo")
    D(M).attacksRemaining = 0 gira2(M, "Blue", "77d4fb") resolve(M) opta(M, "Soltar em") M.passar(2.5)
    eq(info(M, 1).guid == COMUM2 or info(M, 2).guid == COMUM2, true, "voltou a um espaco") eq(D(M).attacksRemaining, 1, "ataque obrigatorio") eq(preso(M), true, "deve atacar")
end)
T("Bola da Amizade: destruida, o monstro vai para o descarte", function(M)
    por(M, 1, COMUM, 4) item(M, "Blue", "77d4fb") ativa(M, "Blue", "77d4fb") opta(M, nomeDe(M, COMUM)) M.passar(2)
    M.G.FS4.TableAPI.discardCard(M.obj("77d4fb"), "TREASURE", true) M.passar(4) eq(noDesc(M, "MONSTER", COMUM), true, "descarte")
end)
T("Controle Remoto: escolhe entre todos os personagens fora de jogo", function(M)
    pers(M, "Blue", "64ccca") item(M, "Blue", "d3d6f7") ativa(M, "Blue", "d3d6f7") eq(noDesc(M, "TREASURE", "d3d6f7"), true, "destruido")
    eq(opcoes(M) > 10, true, "lista completa") local e = escolha(M) local pick = e.choices[2] M.G.FS4.CardEngine.pickChoice("Blue", 2) M.passar(4)
    local p = M.G.PONTOS.Blue[1] local o = M.G.FS4.TableAPI.getTopCardAt({ x = p[1], y = p[2], z = p[3] }, 1.35) eq(o and o.getGUID(), pick.targetGuid, "personagem novo")
end)
T("Carta em Branco: copia o proximo loot, uma vez", function(M)
    item(M, "Blue", "c2303f") ativa(M, "Blue", "c2303f") local m = moedas(M, "Blue")
    M.trazer("39d466", { 60, 2, 60 }) M.passar(0.5) M.obj("39d466").deal(1, "Blue") M.passar(1) M.G.FS4.CardButtons.playLootFromHand(M.obj("39d466"), "Blue") M.passar(0.3)
    eq(pilha(M), 2, "loot e copia") eq(topo(M).cardGuid, nil, "a copia vem primeiro") resLoot(M) eq(moedas(M, "Blue"), m + 1, "copia") eq(noDesc(M, "LOOT", "39d466"), false, "a carta ainda esta na Pilha")
    resLoot(M) eq(moedas(M, "Blue"), m + 2, "original") eq(noDesc(M, "LOOT", "39d466"), true, "descarte") joga(M, "494db9") eq(pilha(M), 1, "uma vez so")
end)
T("Bola de Cristal: so o proximo dado conta, e nao some no turno seguinte", function(M)
    item(M, "Blue", "de60c0") ativa(M, "Blue", "de60c0") opta(M, "Numero 4") M.passar(1) nMao(M, "Blue", 0) rolagem(M, "Red", 2) resolve(M) rolagem(M, "Red", 4) resolve(M) M.passar(1)
    eq(mao(M, "Blue"), 0, "errou o proximo") gira2(M, "Blue", "de60c0") resolve(M) opta(M, "Numero 4") D(M).pendingChoices = {} M.G.FS4.State.resetTurnCounters() salva(M)
    rolagem(M, "Red", 4) resolve(M) M.passar(1.5) eq(mao(M, "Blue"), 3, "acertou")
end)
T("Vela Vermelha: o dono causa 1 cada vez, ate o fim do turno", function(M)
    item(M, "Blue", "768a68") ativa(M, "Blue", "768a68") opta(M, "Numero 3")
    for i = 1, 2 do rolagem(M, "Red", 3) resolve(M) aponta(M, "Red") eq(vida(M, "Red"), 2 - i, "vida " .. i) end
    M.G.FS4.State.resetTurnCounters() rolagem(M, "Blue", 3) resolve(M) eq(mira(M), nil, "turno novo")
end)
T("Bolo de Frutas: mesmo jogador, mesmo numero duas vezes seguidas", function(M)
    item(M, "Blue", "8182f8") gira(M, "Blue", "8182f8") M.G.FS4.Stack.clearAll("Blue")
    rolagem(M, "Red", 2) resolve(M) rolagem(M, "Blue", 2) resolve(M) M.passar(1) eq(pesado(M, "Blue", "8182f8"), true, "jogadores diferentes")
    rolagem(M, "Red", 2) resolve(M) M.passar(1) eq(pesado(M, "Blue", "8182f8"), false, "recarregou")
end)
T("D6 Eterno: 2 e 3 viram 1 ate o fim do turno", function(M)
    item(M, "Blue", "21c6f7") pontos(M, "21c6f7", 2) paga(M, "Blue", "21c6f7", 1) resolve(M) eq(pontos(M, "21c6f7"), 0, "pagou")
    local r = rolagem(M, "Red", 3) M.passar(1.2) eq(r.rollBase, 1, "3 vira 1") resolve(M) r = rolagem(M, "Red", 4) M.passar(1.2) eq(r.rollBase, 4, "4 fica")
end)
T("Coracao Sagrado: 1 vira 6 antes de valer, se o dono quiser", function(M)
    item(M, "Blue", "85ec47") por(M, 1, COMUM, 4) luta(M) rola(M, 1) M.passar(1.2) resolve(M) eq(pilha(M), 1, "espera a resposta")
    salva(M) M.passar(1.2) opta(M, "para 6") resolve(M) eq(hp(M, 1), 3, "acertou com 6")
    rola(M, 1) M.passar(1.2) opta(M, "Deixar") resolve(M) eq(vida(M, "Blue") < 2, true, "ficou 1")
end)
T("Moeda Perdida e Pagina Perdida: qualquer dono manda rolar de novo", function(M)
    item(M, "Blue", "d6a951") item(M, "Green", "f52fb7") local r = rolagem(M, "Red", 1) M.passar(1.2) M.dado = 5 opta(M, "rola de novo") M.dado = nil M.passar(1.2)
    eq(r.rollBase, 5, "rolou de novo") M.dado = 1 opta(M, "rola de novo", "Green") M.dado = nil M.passar(1.2) eq(r.rollBase, 1, "Pagina") eq(tem(M, "rola de novo"), true, "a Moeda vale para a rolagem nova") opta(M, "Deixar") resolve(M) eq(pilha(M), 0, "resolveu")
end, TRES)
T("Moeda Perdida: vale tambem para o dado que uma carta rola na hora", function(M)
    item(M, "Blue", "d6a951") item(M, "Red", "f1a911") M.dado = 1 paga(M, "Red", "f1a911", 1) resolve(M) M.dado = 6 M.passar(1.2) local m = moedas(M, "Red") opta(M, "rola de novo") M.dado = nil resolve(M) eq(moedas(M, "Red"), m + 24, "4 x 6")
end)
T("Telepatia: o dado do inicio do turno pode trocar a proxima rolagem", function(M)
    item(M, "Blue", "1b900e") M.dado = 6 M.G.FS4.TreasuresExtra.onTurnStart("Blue") M.dado = nil M.passar(1) local r = rolagem(M, "Blue", 2) M.passar(1.2)
    opta(M, "para 6") eq(r.rollBase, 6, "trocou") resolve(M) rolagem(M, "Blue", 2) M.passar(1.2) eq(escolha(M), nil, "so uma vez")
end)
T("Moeda do Keeper: 9c ao ganhar; dar a carta e obrigatorio", function(M)
    local m = moedas(M, "Blue") item(M, "Blue", "3888a4") M.passar(2.5) eq(moedas(M, "Blue"), m + 9, "ganhou 9c")
    ativa(M, "Blue", "3888a4") eq(moedas(M, "Blue"), m + 10, "1 ponto, 1c") M.G.FS4.CardEngine.closeChoice("Blue") M.passar(0.3) opta(M, "Verde") M.passar(3)
    eq(dono(M, "3888a4"), "Green", "entregue") eq(pontos(M, "3888a4"), 1, "o ponto fica") eq(moedas(M, "Green") < 9, true, "receber nao e ganhar")
end, TRES)
T("Pele Magica: no inicio do turno, menos que os pontos destroi tudo", function(M)
    item(M, "Blue", "809aa5", 4) item(M, "Blue", SACO, 5) pontos(M, "809aa5", 3) M.passar(1)
    M.dado = 3 efeito(M, "Blue", { kind = "magicSkinStart", cardGuid = "809aa5" }) eq(dono(M, SACO), "Blue", "igual nao destroi")
    M.dado = 2 efeito(M, "Blue", { kind = "magicSkinStart", cardGuid = "809aa5" }) M.dado = nil M.passar(1) eq(noDesc(M, "TREASURE", SACO), true, "outro item") eq(noDesc(M, "TREASURE", "809aa5"), true, "ela mesma")
end)
T("Umbigo: sofrer dano recarrega o personagem", function(M)
    pers(M, "Blue", "64ccca") item(M, "Blue", "b9f51a") M.girar(M.obj("64ccca"), "Blue") M.passar(1) eq(pesado(M, "Blue", "64ccca"), true, "preparo") fere(M, "Blue", 1) opta(M, "Recarregar") M.passar(1) eq(pesado(M, "Blue", "64ccca"), false, "recarregou")
end)

-- ============================================================================
-- PAGOS
-- ============================================================================
T("Athame: um jogador descarta 2, pode ser voce", function(M)
    item(M, "Blue", "31526c") nMao(M, "Blue", 4) nMao(M, "Red", 3) paga(M, "Blue", "31526c", 1) opta(M, "Descartar") resolve(M)
    aponta(M, "Red") opta(M, "Descartar", "Red") M.passar(0.5) opta(M, "Descartar", "Red") M.passar(1) eq(mao(M, "Red"), 1, "descartou 2") eq(mao(M, "Blue"), 3, "custo")
end)
T("Bateria de Carro: ate 3 outros itens, e so ela se recarrega", function(M)
    item(M, "Blue", "07e928") item(M, "Blue", SACO, 5) item(M, "Red", NAVALHA) gira(M, "Blue", SACO) resolve(M) gira(M, "Red", NAVALHA) resolve(M) D(M).pendingTargets = {}
    ativa(M, "Blue", "07e928") eq(tem(M, "Nao recarregar"), true, "ate 3: pode parar") opta(M, nomeDe(M, SACO)) M.passar(1) opta(M, nomeDe(M, NAVALHA)) M.passar(1)
    eq(pesado(M, "Blue", SACO), false, "o seu") eq(pesado(M, "Red", NAVALHA), false, "o de outro") eq(escolha(M), nil, "ela mesma nao entra")
    M.G.FS4.TurnEngine.rechargePlayerCards("Blue") M.passar(1) eq(pesado(M, "Blue", "07e928"), true, "a etapa de recarga nao a recarrega")
    daMoedas(M, "Blue", 7) paga(M, "Blue", "07e928", 1) resolve(M) M.passar(1) eq(pesado(M, "Blue", "07e928"), false, "pagou 7c") eq(moedas(M, "Blue"), 0, "7c")
end)
T("Contrato de Baixo: destroi DOIS e rouba de um jogador", function(M)
    item(M, "Blue", "c90829") item(M, "Red", SACO) loja(M, 1, "bd55ae") paga(M, "Blue", "c90829", 1) eq(pilha(M), 0, "com 1 item so nao paga")
    item(M, "Blue", NAVALHA, 5) item(M, "Blue", "a585ee", 6) paga(M, "Blue", "c90829", 1) resolve(M) opta(M, nomeDe(M, NAVALHA)) M.passar(1) eq(tem(M, "Roubar"), false, "falta destruir outro") opta(M, nomeDe(M, "a585ee")) M.passar(1)
    eq(noDesc(M, "TREASURE", NAVALHA) and noDesc(M, "TREASURE", "a585ee"), true, "dois destruidos") eq(opcoes(M), 1, "a Loja nao entra") opta(M, "Roubar") M.passar(2) eq(dono(M, SACO), "Blue", "roubou")
end)
T("Maquina de Doacao: precisa dar outro item para ganhar 8c", function(M)
    item(M, "Blue", "b740cd") local m = moedas(M, "Blue") paga(M, "Blue", "b740cd", 1) eq(pilha(M), 0, "sem outro item nao paga") item(M, "Blue", SACO, 5) paga(M, "Blue", "b740cd", 1) resolve(M)
    eq(opcoes(M), 1, "ela mesma nao entra") opta(M, "Dar") opta(M, "Verde") M.passar(2) eq(dono(M, SACO), "Green", "entregue") eq(moedas(M, "Blue"), m + 8, "8c")
end, TRES)
T("O Pote: previne tambem em monstro", function(M)
    item(M, "Blue", "fbc3d2") por(M, 1, COMUM, 4) daMoedas(M, "Blue", 8) paga(M, "Blue", "fbc3d2", 1) resolve(M) mira1(M, 1) salva(M)
    M.G.FS4.Combat.hitMonster({ slotId = 1, amount = 2, color = "Blue", source = "x", name = "x" }) eq(hp(M, 1), 3, "previne 1 de 2") M.G.FS4.Combat.hitMonster({ slotId = 1, amount = 1, color = "Blue", source = "x", name = "x" }) eq(hp(M, 1), 2, "so uma vez")
    paga(M, "Blue", "fbc3d2", 1) resolve(M) aponta(M, "Red") fere(M, "Red", 1) eq(vida(M, "Red"), 2, "jogador")
end)
T("Pague para Jogar: todos os itens, e so cobra se houver o que roubar", function(M)
    item(M, "Blue", "990df1") daMoedas(M, "Blue", 10) paga(M, "Blue", "990df1", 1) eq(moedas(M, "Blue"), 10, "nada para roubar: nao cobra")
    local l = { SACO, NAVALHA, "bd55ae", "a585ee", "4435b5" } for i, g in ipairs(l) do item(M, "Red", g, 3 + i) end paga(M, "Blue", "990df1", 1) resolve(M)
    eq(opcoes(M), 5, "os 5 itens")
end)
T("Terra Sagrada: a carta do topo do descarte", function(M)
    item(M, "Blue", "be894c") pontos(M, "be894c", 3) nMao(M, "Blue", 0)
    if M.G.FS4.TableAPI.getDiscardObject("LOOT") == nil then paga(M, "Blue", "be894c", 1) eq(pontos(M, "be894c"), 3, "descarte vazio nao cobra") end
    descarta(M, "LOOT", "494db9") descarta(M, "LOOT", "39d466") paga(M, "Blue", "be894c", 1) resolve(M) M.passar(1.5) eq(mao(M, "Blue"), 1, "na mao") eq(M.G.FS4.Combat.getHandLootCards("Blue")[1].guid, "39d466", "a de cima")
end)
T("Tratamento Experimental: 6 vira alma, 1 mata", function(M)
    item(M, "Blue", "38b8e0") M.dado = 6 paga(M, "Blue", "38b8e0", 1) resolve(M) resolve(M) M.dado = nil M.passar(3) eq(almas(M, "Blue"), 1, "alma")
end)
T("Tratamento Experimental: 1 mata", function(M)
    item(M, "Blue", "38b8e0") M.dado = 1 paga(M, "Blue", "38b8e0", 1) resolve(M) resolve(M) M.dado = nil eq(vida(M, "Blue"), 0, "morreu")
end)
T("Moeda Trapaceira: 1c a menos nos itens $", function(M)
    item(M, "Blue", "fbd4db") item(M, "Blue", "e7b89d", 5) daMoedas(M, "Blue", 4) paga(M, "Blue", "e7b89d", 1) eq(moedas(M, "Blue"), 0, "5c viram 4c") eq(pilha(M), 1, "ativou")
end)
T("Pagos que ja estavam certos: Lamina Dourada, Sucubo, Fundidora, Fezes, Pacote, Adaga", function(M)
    daMoedas(M, "Blue", 20) item(M, "Blue", "e7b89d", 4) paga(M, "Blue", "e7b89d", 1) resolve(M) aponta(M, "Red") eq(vida(M, "Red"), 1, "Lamina") eq(moedas(M, "Blue"), 15, "5c")
    item(M, "Blue", "79271b", 5) local n = D(M).lootPlaysRemaining paga(M, "Blue", "79271b", 1) resolve(M) eq(D(M).lootPlaysRemaining, n + 2, "Sucubo") eq(moedas(M, "Blue"), 12, "3c")
    item(M, "Blue", "53083c", 6) nMao(M, "Blue", 1) paga(M, "Blue", "53083c", 1) M.passar(1) resolve(M) eq(moedas(M, "Blue"), 15, "Fundidora") eq(mao(M, "Blue"), 0, "descartou")
    item(M, "Blue", "76af4d", 7) daVida(M, "Blue", 4) fere(M, "Blue", 1) eq(pontos(M, "76af4d"), 1, "Fezes: ponto") paga(M, "Blue", "76af4d", 1) resolve(M) fere(M, "Blue", 1) eq(vida(M, "Blue"), 3, "Fezes: previne")
    item(M, "Blue", "bff9f4", 8) rolagem(M, "Red", 1) resolve(M) eq(pontos(M, "bff9f4"), 1, "Adaga: ponto com o 1 de outro") pontos(M, "bff9f4", 3) daVida(M, "Red", 2) paga(M, "Blue", "bff9f4", 1) resolve(M) aponta(M, "Red") eq(vida(M, "Red"), 1, "Adaga")
    item(M, "Red", SACO) gira(M, "Red", SACO) resolve(M) item(M, "Blue", "09a6f6", 9) pontos(M, "09a6f6", 2) paga(M, "Blue", "09a6f6", 1) resolve(M) aponta(M, "Red") M.passar(1) eq(pesado(M, "Red", SACO), false, "Pacote")
end)
T("Vagabundo Eletrico e Caca-Niqueis", function(M)
    daMoedas(M, "Blue", 7) item(M, "Blue", "7f53f8") item(M, "Red", SACO) gira(M, "Red", SACO) resolve(M) paga(M, "Blue", "7f53f8", 1) resolve(M) opta(M, nomeDe(M, SACO)) M.passar(1) eq(pesado(M, "Red", SACO), false, "item de outro") eq(moedas(M, "Blue"), 3, "4c")
    item(M, "Blue", "9ab78a", 5) M.dado = 3 paga(M, "Blue", "9ab78a", 1) resolve(M) resolve(M) M.dado = nil eq(moedas(M, "Blue"), 4, "3c por 4c")
end)

-- ============================================================================
-- PASSIVOS: dados, dano e pontos
-- ============================================================================
T("Barbeador da Mamae: pode ferir quem rolou 6", function(M)
    item(M, "Blue", "8af6a7") rolagem(M, "Red", 6) resolve(M) eq(mira(M), nil, "nao escolhe outro jogador") opta(M, "Nao causar") eq(vida(M, "Red"), 2, "recusou") rolagem(M, "Red", 6) resolve(M) opta(M, "Causar 1") eq(vida(M, "Red"), 1, "feriu")
end)
T("Aranha Robo: so monstro, e pode recusar", function(M)
    item(M, "Blue", "34f5df") por(M, 1, COMUM, 4) por(M, 2, COMUM2, 4) D(M).roomsEnabled = true sala(M, "91e2f0") rolagem(M, "Red", 5) resolve(M) eq(tem(M, "Sala"), false, "Sala nao entra") eq(tem(M, "Nao descartar"), true, "recusar")
    opta(M, nomeDe(M, COMUM)) M.passar(2.5) eq(noDesc(M, "MONSTER", COMUM), true, "descartado") eq(info(M, 1).ocupado, true, "substituido")
end)
T("Bug do Milenio: item de quem rolou 1", function(M)
    item(M, "Blue", "728aa4") item(M, "Blue", NAVALHA, 5) item(M, "Red", SACO) rolagem(M, "Red", 1) resolve(M) for _ = 1, 3 do if tem(M, "Nao recarregar") then opta(M, "Nao recarregar") end end
    eq(tem(M, nomeDe(M, NAVALHA)), false, "o seu nao entra") eq(tem(M, "Nao rerolar"), true, "recusar") opta(M, nomeDe(M, SACO)) M.passar(3) eq(noDesc(M, "TREASURE", SACO), true, "rerolou") eq(tesouros(M, "Red"), 1, "ganhou outro")
end)
T("Caixa da Mamae: pode pegar 1 e descartar 1", function(M)
    item(M, "Blue", "15b2a9") nMao(M, "Blue", 2) rolagem(M, "Red", 4) resolve(M) opta(M, "Nao fazer") M.passar(1) eq(mao(M, "Blue"), 2, "recusou") rolagem(M, "Red", 4) resolve(M) opta(M, "Loot 1") M.passar(2.5) eq(mao(M, "Blue"), 3, "pegou") opta(M, "Descartar") M.passar(1) eq(mao(M, "Blue"), 2, "descartou")
end)
T("O D10: pode recusar", function(M)
    item(M, "Blue", "f57032") por(M, 1, COMUM, 4) por(M, 2, COMUM2, 4) rolagem(M, "Red", 3) resolve(M) opta(M, "Nao fazer") M.passar(1) eq(info(M, 1).guid, COMUM, "recusou") rolagem(M, "Red", 3) resolve(M) opta(M, "Escolher") M.G.FS4.CardEngine.pickChoice("Blue", 1) M.passar(2.5) eq(info(M, 1).guid ~= COMUM, true, "cobriu")
end)
T("Ampulheta: desativa item de qualquer um", function(M)
    item(M, "Blue", "37fc48") item(M, "Red", SACO) item(M, "Red", "bd55ae", 5) local m = moedas(M, "Red") rolagem(M, "Red", 2) resolve(M) eq(opcoes(M), 2, "so itens que ativam, e recusar") opta(M, nomeDe(M, SACO)) M.passar(1) eq(pesado(M, "Red", SACO), true, "desativado") eq(moedas(M, "Red"), m, "nao ativa")
end)
T("Dedo!: troca um item seu por um de quem rolou 2", function(M)
    item(M, "Blue", "d95f7b") item(M, "Blue", NAVALHA, 5) item(M, "Red", SACO) rolagem(M, "Blue", 2) resolve(M) eq(escolha(M), nil, "rolagem sua") rolagem(M, "Red", 2) resolve(M) opta(M, nomeDe(M, SACO)) opta(M, nomeDe(M, NAVALHA)) M.passar(2)
    eq(dono(M, SACO), "Blue", "seu") eq(dono(M, NAVALHA), "Red", "dele")
end)
T("Saco de Moedas: pode recusar a recarga", function(M)
    item(M, "Blue", SACO) gira(M, "Blue", SACO) resolve(M) rolagem(M, "Red", 1) resolve(M) opta(M, "Nao recarregar") M.passar(1) eq(pesado(M, "Blue", SACO), true, "recusou") rolagem(M, "Red", 1) resolve(M) opta(M, "Recarregar") M.passar(1) eq(pesado(M, "Blue", SACO), false, "recarregou")
end)
T("Ipecac: 6 no ataque fere os outros jogadores", function(M)
    item(M, "Blue", "8a36dc") por(M, 1, COMUM, 4) luta(M) rola(M, 6) resolve(M) eq(vida(M, "Red"), 1, "Vermelho") eq(vida(M, "Green"), 1, "Verde") eq(vida(M, "Blue"), 2, "voce nao")
end, TRES)
T("Enxofre: dano de combate em monstro fere outro jogador", function(M)
    item(M, "Blue", "c8a151") por(M, 1, COMUM, 4) luta(M) rola(M, 6) resolve(M) aponta(M, "Red") eq(vida(M, "Red"), 1, "1 de dano")
end)
T("Faca da Mamae: so com 6, 1 em cada monstro", function(M)
    item(M, "Blue", "3ba083") por(M, 1, COMUM, 6) por(M, 2, COMUM2, 6) luta(M) rola(M, 5) resolve(M) eq(hp(M, 2), 6, "5: nada") local h = hp(M, 1) rola(M, 6) resolve(M) eq(hp(M, 2), 5, "o outro") eq(h - hp(M, 1), 3, "golpe de 2 e mais 1")
end)
T("Cabeca do Keeper: 1c por dano, 2c por morte", function(M)
    item(M, "Blue", "644be7") por(M, 1, COMUM, 2) local m = moedas(M, "Blue") M.G.FS4.Combat.hitMonster({ slotId = 1, amount = 1, color = "Blue", source = "Mr. Boom", name = "x" }) eq(moedas(M, "Blue"), m + 1, "dano em monstro")
    M.G.FS4.Combat.hitMonster({ slotId = 1, amount = 1, color = "Blue", source = nomeDe(M, COMUM), name = "x" }) M.passar(1) m = moedas(M, "Blue")
    M.G.FS4.CardEngine.runEffectDef({ kind = "dealDamage", amount = 1, target = "otherPlayers" }, "Blue", "Mr. Boom") M.passar(1.5) eq(moedas(M, "Blue"), m + 1, "dano em jogador") M.G.FS4.CardEngine.runEffectDef({ kind = "dealDamage", amount = 1, target = "otherPlayers" }, "Blue", "Mr. Boom") M.passar(1.5) eq(vida(M, "Red"), 0, "morto") eq(moedas(M, "Blue"), m + 4, "dano e morte")
end)
T("Papai Assombrado: +1 em qualquer dano", function(M) item(M, "Blue", "8b2bea") daVida(M, "Blue", 5) fere(M, "Blue", 1) eq(vida(M, "Blue"), 3, "1 vira 2") end)
T("Achocolatado: +1 de ataque so com 2 pontos", function(M)
    item(M, "Blue", "516e61") pontos(M, "516e61", 1) eq(ataque(M, "Blue"), 1, "1 ponto") pontos(M, "516e61", 2) eq(ataque(M, "Blue"), 2, "2 pontos") por(M, 1, COMUM, 4) efeito(M, "Blue", { kind = "chocolateMilkTick", cardGuid = "516e61" }) eq(pontos(M, "516e61"), 0, "3o ponto zera") mira1(M, 1) eq(hp(M, 1), 3, "1 de dano") eq(ataque(M, "Blue"), 1, "voltou")
end)
T("Doguinho Sangrento: nivel 4 da ataque", function(M)
    item(M, "Blue", "e4009a") pontos(M, "e4009a", 3) eq(ataque(M, "Blue"), 1, "nivel 3") mata(M, "Red") eq(pontos(M, "e4009a"), 4, "sobe com a morte de outro") eq(ataque(M, "Blue"), 2, "nivel 4")
end)
T("Bebe Assombrado e Polifemo: monstros com +1 no dado, no turno do dono", function(M)
    por(M, 1, COMUM, 4) local b = M.G.FS4.TreasuresExtra.getMonsterRollMod() item(M, "Blue", "b6af15") item(M, "Blue", "66c838", 5) eq(M.G.FS4.TreasuresExtra.getMonsterRollMod(), b + 2, "os dois") D(M).activeColor = "Red" eq(M.G.FS4.TreasuresExtra.getMonsterRollMod(), 0, "no turno do outro nao")
end)

-- ============================================================================
-- PASSIVOS: turno, Loja, tesouros ganhos e morte
-- ============================================================================
-- Deixa c com as moedas n sem disparar "quando ganhar"
local function moedasDe(M, c, n) M.G.FS4.TableAPI.changeCoins(c, n - moedas(M, c), true, true) end
local function morto(M, c) return (D(M).pendingDeaths or {})[c] end
local function itemPena(M, c, g) for i, it in ipairs(morto(M, c).items) do if it.guid == g then return i end end return nil end
local function limpa(M, c) for _, k in ipairs({ "pendingChoices", "pendingChoiceQueue", "pendingTargets", "pendingTargetQueue" }) do D(M)[k][c or "Blue"] = nil end end

T("Etapa de saque: Bolsa da Mamae, Porta Moedas e Cauda do Guppy pegam junto, sem Pilha", function(M)
    item(M, "Red", "b65d5f") item(M, "Red", "d7afa3", 5) item(M, "Red", "c4d942", 6) nMao(M, "Red", 1) vira(M) eq(mao(M, "Red"), 5, "1 + 4") eq(pilha(M), 0, "nada na Pilha")
    vira(M) resolve(M) opta(M, "Descartar", "Red") M.passar(1) eq(mao(M, "Red"), 4, "Cauda: descarta 1 no fim do turno")
end)
T("Chave Mestra: ataques sem limite, contra monstro da mesa tambem", function(M)
    item(M, "Blue", "103d00") por(M, 1, COMUM, 6) local n = D(M).attacksRemaining for _ = 1, 3 do luta(M) eq(lutando(M), true, "ataca") M.G.FS4.Combat.endCombat("x", true) end eq(D(M).attacksRemaining, n, "nao gasta")
end)
T("Biscoito de Massinha: ponto em um item, ou 1c", function(M)
    item(M, "Red", "0a5c97") item(M, "Red", "44c24e", 5) item(M, "Red", SACO, 6) local m = moedas(M, "Red") vira(M) opta(M, "Ganhar 1c", "Red") eq(moedas(M, "Red"), m + 1, "1c")
    limpa(M, "Red") pontos(M, "44c24e", 2) M.G.FS4.Treasures.onTurnStart("Red") opta(M, "Por ou tirar", "Red") opta(M, nomeDe(M, "44c24e"), "Red") opta(M, "Tirar", "Red") eq(pontos(M, "44c24e"), 1, "tirou") eq(moedas(M, "Red"), m + 1, "sem 1c")
    M.G.FS4.Treasures.onTurnStart("Red") opta(M, "Por ou tirar", "Red") opta(M, nomeDe(M, SACO), "Red") eq(pontos(M, SACO), 1, "item sem ponto")
end)
T("Mamae Assombrada: a recarga nao mexe no personagem", function(M)
    pers(M, "Red", "64ccca") item(M, "Red", "2da260") vira(M) eq(pesado(M, "Red", "64ccca"), false, "em pe continua em pe") M.girar(M.obj("64ccca"), "Red") M.passar(1) vira(M) vira(M) eq(pesado(M, "Red", "64ccca"), true, "deitado continua deitado")
end)
T("Dente de Monstro: o sorteado tem de destruir um item", function(M)
    item(M, "Red", "7929c3") item(M, "Blue", SACO) item(M, "Blue", NAVALHA, 5) vira(M) local c = escolha(M, "Red") and "Red" or "Blue" local g = c == "Red" and "7929c3" or SACO
    M.G.FS4.CardEngine.closeChoice(c) eq(escolha(M, c) ~= nil, true, "nao da para fechar") opta(M, nomeDe(M, g), c) M.passar(1) eq(noDesc(M, "TREASURE", g), true, "destruido")
end)
T("Reabastecer: descarta quantos quiser da Loja", function(M)
    item(M, "Red", "b6dae7") loja(M, 1, SACO) loja(M, 2, NAVALHA) vira(M) opta(M, nomeDe(M, SACO), "Red") M.passar(1.5) eq(noDesc(M, "TREASURE", SACO), true, "descartado") eq(M.G.FS4.Shop.getCardInSlot(1) ~= nil, true, "reposto")
    eq(tem(M, "Parar", "Red"), true, "pode parar") eq(opcoes(M, "Red"), 2, "a carta nova nao entra") opta(M, nomeDe(M, NAVALHA), "Red") M.passar(1.5) eq(noDesc(M, "TREASURE", NAVALHA), true, "os dois") eq(escolha(M, "Red"), nil, "acabou")
end)
T("Pernas-Longas: escolhe monstro ou jogador", function(M)
    item(M, "Red", "9bca78") por(M, 1, COMUM, 4) vira(M) resolve(M) local h = hp(M, 1) mira1(M, 1, "Red") eq(hp(M, 1), h - 1, "monstro") eq(vida(M, "Red"), 2, "nao em si mesmo")
end)
T("Doguinho Sangrento: nivel 8 fere, nivel 10 pode matar o dono", function(M)
    item(M, "Red", "e4009a") pontos(M, "e4009a", 8) vira(M) eq(pilha(M), 0, "nivel 8 nao rola") aponta(M, "Blue", "Red") eq(vida(M, "Blue"), 1, "1 de dano")
    pontos(M, "e4009a", 10) M.dado = 4 M.G.FS4.Treasures.onTurnStart("Red") M.passar(0.2) resolve(M) eq(vida(M, "Red"), 2, "4: nada") M.dado = 3 M.G.FS4.Treasures.onTurnStart("Red") M.passar(0.2) resolve(M) M.dado = nil eq(vida(M, "Red"), 0, "3: morre")
end)
T("Bomba Bob: escolhe qual bomba do descarte", function(M)
    local b = {} for g, c in M.G.pairs(M.G.FS4.CardsDB) do if c.subtipo == "BOMBA" and M.obj(g) then b[#b + 1] = g end end table.sort(b)
    if #b < 2 then b = {} for g, c in M.G.pairs(M.G.FS4.CardsDB) do if c.subtipo == "BOMBA" then b[#b + 1] = g end end table.sort(b) end
    local a, z = b[1], nil for _, g in ipairs(b) do if M.G.FS4.CardsDB[g].nome ~= M.G.FS4.CardsDB[a].nome then z = g break end end
    item(M, "Red", "6dbceb") limpa(M, "Red") nMao(M, "Red", 0) descarta(M, "LOOT", a) descarta(M, "LOOT", z) vira(M) opta(M, M.G.FS4.CardsDB[a].nome, "Red") M.passar(1.5) eq(noDesc(M, "LOOT", a), false, "saiu do descarte") eq(noDesc(M, "LOOT", z), true, "a outra ficou")
end)
T("Fundo do Poco: menos loots que pontos, loot 2", function(M)
    nMao(M, "Blue", 3) item(M, "Blue", "fa1f3f") eq(pontos(M, "fa1f3f"), 3, "pontos = mao") vira(M) eq(mao(M, "Blue"), 3, "igual: nada") vira(M) nMao(M, "Blue", 2) D(M).autoDrawOnTurnStart = false vira(M) eq(mao(M, "Blue"), 4, "+2")
end)
T("Pequena Assombracao: da 1 loot no fim do turno", function(M)
    item(M, "Blue", "0141a7") nMao(M, "Blue", 2) nMao(M, "Red", 0) D(M).autoDrawOnTurnStart = false vira(M) opta(M, "Vermelho") opta(M, "Dar:") M.passar(1) eq(mao(M, "Red"), 1, "recebeu") eq(mao(M, "Blue"), 1, "deu")
end, TRES)
T("Cabeca da Cabra: descarta N e ganha N", function(M)
    item(M, "Blue", "2526ba") nMao(M, "Blue", 3) D(M).autoDrawOnTurnStart = false local n = nDesc(M, "LOOT") vira(M) opta(M, "Descartar:") opta(M, "Descartar:") eq(mao(M, "Blue"), 1, "2 descartados") opta(M, "Parar e ganhar 2") M.passar(2) eq(mao(M, "Blue"), 3, "ganhou 2") eq(nDesc(M, "LOOT"), n + 2, "no descarte")
end)
T("Alma Amaldicoada: passa adiante no fim do turno; com 6 vira alma", function(M)
    item(M, "Blue", "38091b") pontos(M, "38091b", 3) vira(M) opta(M, "Verde") M.passar(2) eq(dono(M, "38091b"), "Green", "outro jogador") eq(pontos(M, "38091b"), 3, "pontos ficam")
    pontos(M, "38091b", 5) daVida(M, "Green", 3) efeito(M, "Green", { kind = "cursedSoulTick", cardGuid = "38091b" }) M.passar(2) eq(almas(M, "Green"), 1, "alma") D(M).activeColor = "Green" M.G.FS4.Treasures.onOwnerTurnEnd("Green") eq(escolha(M, "Green"), nil, "alma nao passa")
end, TRES)
T("Comprar: Moeda Trapaceira da 1c, Caixa do Keeper paga o dono", function(M)
    item(M, "Blue", "fbd4db") item(M, "Red", "932532") M.passar(2) loja(M, 1, SACO) moedasDe(M, "Blue", 20) local r, h = moedas(M, "Red"), mao(M, "Red") M.G.FS4.Shop.buySlot(1, "Blue") M.passar(2) eq(moedas(M, "Blue"), 12, "10 - 1 + 1") eq(moedas(M, "Red"), r + 2, "2c") eq(mao(M, "Red"), h + 1, "1 loot")
    D(M).shopBuysRemaining = 1 M.G.FS4.Shop.buyTopDeck("Blue") M.passar(2) eq(moedas(M, "Blue"), 4, "topo tambem da 1c") eq(moedas(M, "Red"), r + 2, "topo nao e item da Loja")
end)
T("Caixa do Keeper: a Loja cresce 2", function(M) local n = D(M).shopSlotsCount item(M, "Blue", "932532") M.passar(2) eq(D(M).shopSlotsCount, n + 2, "+2") end)
T("Gato Morto: 9 pontos, e cada ponto previne 1", function(M)
    item(M, "Blue", "79568f") M.passar(1) eq(pontos(M, "79568f"), 9, "9 pontos") paga(M, "Blue", "79568f", 1) resolve(M) paga(M, "Blue", "79568f", 1) resolve(M) fere(M, "Blue", 3) eq(vida(M, "Blue"), 1, "previne 2 de 3") eq(pontos(M, "79568f"), 7, "7")
end)
T("Damocles: +1 por ganho, nao por carta; comprar nao conta", function(M)
    item(M, "Blue", "9939fc") efeito(M, "Blue", { kind = "gainTreasure", amount = 2 }) M.passar(5) eq(tesouros(M, "Blue"), 4, "Damocles + 2 + 1") moedasDe(M, "Blue", 10) M.G.FS4.Shop.buyTopDeck("Blue") M.passar(5) eq(tesouros(M, "Blue"), 5, "compra")
end)
T("Damocles: destruido antes da pena, entao nao paga por ela", function(M)
    item(M, "Red", "9939fc") item(M, "Red", SACO, 5) mata(M, "Red") eq(noDesc(M, "TREASURE", "9939fc"), true, "destruido") eq(itemPena(M, "Red", "9939fc"), nil, "nao paga") eq(itemPena(M, "Red", SACO) ~= nil, true, "falta destruir outro") eq(morto(M, "Red").destroyedItem, false, "pena aberta")
end)
T("Assombradas: antes da pena, e tem de dar", function(M)
    for i, g in ipairs({ "0141a7", "8b2bea", "b6af15" }) do item(M, "Red", g, 3 + i) end mata(M, "Red") eq(#morto(M, "Red").items, 0, "nenhuma paga a pena")
    for _ = 1, 3 do M.G.FS4.CardEngine.closeChoice("Red") opta(M, "Verde", "Red") M.passar(1.5) end for _, g in ipairs({ "0141a7", "8b2bea", "b6af15" }) do eq(dono(M, g), "Green", g) end
end, TRES)
T("Mamae Assombrada: so muda de dono depois da pena", function(M)
    item(M, "Red", "2da260") item(M, "Red", SACO, 5) mata(M, "Red") eq(itemPena(M, "Red", "2da260") ~= nil, true, "pode pagar a pena") eq(dono(M, "2da260"), "Red", "ainda nao") M.G.FS4.Combat.destroyItemForDeath("Red", itemPena(M, "Red", SACO)) M.G.FS4.Combat.closeDeathAssistant("Red") M.passar(2) eq(dono(M, "2da260"), "Blue", "depois")
end)
T("Sombra: escolhe o item e fica com o loot e a moeda", function(M)
    item(M, "Blue", "838851") item(M, "Red", SACO) item(M, "Red", NAVALHA, 5) nMao(M, "Red", 2) nMao(M, "Blue", 0) moedasDe(M, "Red", 3) moedasDe(M, "Blue", 0) mata(M, "Red") eq(moedas(M, "Blue"), 1, "1c") eq(moedas(M, "Red"), 2, "perdeu 1c")
    eq(M.G.FS4.Combat.destroyItemForDeath("Red", 1), false, "o morto nao escolhe") M.G.FS4_UI_DeathClose(M.Player.Red, nil, "x_Red") eq(morto(M, "Red") ~= nil, true, "nem fecha o painel antes") salva(M) opta(M, nomeDe(M, NAVALHA)) M.passar(1) eq(noDesc(M, "TREASURE", NAVALHA), true, "escolha da Sombra") eq(dono(M, SACO), "Red", "o outro fica")
    M.G.FS4.Combat.discardChosenLootForDeath("Red", 1) M.passar(1) eq(mao(M, "Blue"), 1, "loot") eq(mao(M, "Red"), 1, "perdeu") M.G.FS4.Combat.closeDeathAssistant("Red")
end)
T("Sombra: morto sem moeda nao da moeda, e o dono morrendo nao ganha", function(M)
    item(M, "Blue", "838851") moedasDe(M, "Red", 0) moedasDe(M, "Blue", 5) mata(M, "Red") eq(moedas(M, "Blue"), 5, "nada") mata(M, "Blue") eq(moedas(M, "Blue"), 4, "perde a sua") eq(morto(M, "Blue").shadow, nil, "sem Sombra")
end)
T("Rei Suicida e Saco da Ganancia: o ganho vem antes da pena", function(M)
    item(M, "Red", "a283a6") item(M, "Red", "2a6bac", 5) nMao(M, "Red", 0) moedasDe(M, "Red", 0) mata(M, "Red") M.passar(2) eq(moedas(M, "Red"), 7, "8c e perde 1") eq(#morto(M, "Red").loots, 3, "3 loots podem pagar") eq(morto(M, "Red").discardedLoot, false, "falta descartar 1")
end)
T("Sombra de Judas: 2 pontos por morte, e paga ao ser destruida", function(M)
    item(M, "Red", "c7a9e6") nMao(M, "Red", 0) moedasDe(M, "Red", 5) mata(M, "Red") eq(pontos(M, "c7a9e6"), 2, "2 pontos") M.G.FS4.Combat.destroyItemForDeath("Red", itemPena(M, "Red", "c7a9e6")) M.passar(2) eq(moedas(M, "Red"), 6, "4 + 2") eq(mao(M, "Red"), 2, "loot 2")
end)

-- ============================================================================
-- CARTAS CONFERIDAS QUE NAO TINHAM TESTE (uma verificacao curta de cada)
-- ============================================================================
T("Bonus do turno valem para o tesouro que chega no meio do turno, uma vez so", function(M)
    local d = D(M) local c, l, a = d.shopBuysRemaining, d.lootPlaysRemaining, d.attacksRemaining
    item(M, "Blue", "1d3fb3") item(M, "Blue", "cfcb8b", 5) item(M, "Blue", "41c099", 6) item(M, "Blue", "6b4b6d", 7) M.passar(3)
    eq(d.shopBuysRemaining, c + 2, "Ha Opcoes e Mais Opcoes") eq(d.lootPlaysRemaining, l + 1, "Multi-Bracos") eq(d.attacksRemaining, a + 1, "Cinturao") salva(M) M.passar(3) eq(D(M).shopBuysRemaining, c + 2, "nao repete")
end)
T("Bonus do turno no inicio do turno: uma vez so", function(M)
    item(M, "Red", "1d3fb3") item(M, "Red", "41c099", 5) item(M, "Red", "6b4b6d", 6) vira(M) for _ = 1, 3 do resolve(M) end M.passar(3) eq(pilha(M), 0, "Pilha") eq(D(M).shopBuysRemaining, 2, "compras") eq(D(M).lootPlaysRemaining, 2, "loots") eq(D(M).attacksRemaining, 2, "ataques")
end)
T("Multi-Bracos e Cinturao: +1 so na primeira jogada de ataque", function(M)
    for _, g in ipairs({ "41c099", "6b4b6d" }) do item(M, "Blue", g) por(M, 1, COMUM, 6) D(M).attackRollsThisTurn = 0 luta(M) local h = hp(M, 1) ataca(M, 6) local um = h - hp(M, 1) h = hp(M, 1) ataca(M, 6) eq(um - (h - hp(M, 1)), 1, g) M.G.FS4.Combat.endCombat("x", true) M.obj(g).setPosition({ 60, 2, 60 }) M.passar(1) vira(M) vira(M) end
end)
T("Mais Opcoes e Capacete de Mineiro: olham o topo no inicio do turno", function(M)
    item(M, "Red", "cfcb8b") vira(M) eq(#D(M).looks.Red.cards, 2, "2 tesouros") fechaOlhar(M, "Red") M.obj("cfcb8b").setPosition({ 60, 2, 60 }) item(M, "Blue", "efc4c9") vira(M) opta(M, "Loot") eq(#D(M).looks.Blue.cards, 3, "3 do baralho escolhido")
end)
T("Coracoes: Cafe da Manha, Almoco e Jantar dao +1", function(M)
    for i, g in ipairs({ "2c574e", "bd55ae", "4435b5" }) do item(M, "Blue", g, 3 + i) M.passar(1) eq(M.G.FS4.TreasuresExtra.getLifeBonus("Blue"), i, g) end
end)
T("Carne! e Oleo de Maquina: +1 em cada jogada de ataque", function(M)
    local b = M.G.FS4.CardEngine.getCombatRollBonus("Blue") item(M, "Blue", "42ee60") item(M, "Blue", "c28240", 5) eq((M.G.FS4.CardEngine.getCombatRollBonus("Blue")), b + 2, "os dois")
end)
T("Infamia: sem dano de combate no 1", function(M) por(M, 1, COMUM, 6) item(M, "Blue", "0b1845") daVida(M, "Blue", 4) luta(M) ataca(M, 1) eq(vida(M, "Blue"), 4, "1") D(M).combat.rollNeeded = 5 ataca(M, 2) eq(vida(M, "Blue") < 4, true, "2 machuca") end)
T("Reliquia, Olho do Greed: numero de qualquer jogador", function(M)
    item(M, "Blue", "3201ef") item(M, "Blue", "37e4c9", 5) local h, m = mao(M, "Blue"), moedas(M, "Blue") rolagem(M, "Red", 1) resolve(M) M.passar(1) eq(mao(M, "Blue"), h + 1, "Reliquia") rolagem(M, "Blue", 5) resolve(M) eq(moedas(M, "Blue"), m + 3, "Olho")
end)
T("Bateria Bebe: com 2 pode recarregar um item", function(M)
    item(M, "Blue", "417e3b") item(M, "Blue", SACO, 5) gira(M, "Blue", SACO) resolve(M) rolagem(M, "Red", 2) resolve(M) opta(M, nomeDe(M, SACO)) M.passar(1) eq(pesado(M, "Blue", SACO), false, "recarregou")
end)
T("Ralador de Queijo: com 6 revela o topo de um baralho e pode descartar", function(M)
    item(M, "Blue", "30c6bb") rolagem(M, "Red", 6) resolve(M) opta(M, "Loot") local n = nDesc(M, "LOOT") eq(#D(M).looks.Blue.cards, 1, "1 carta") fechaOlhar(M) eq(nDesc(M, "LOOT"), n, "pode devolver")
end)
T("Massa de Borracha: errar o ataque rola, 1-3 fere", function(M)
    item(M, "Blue", "4713a1") por(M, 1, COMUM, 6) luta(M) D(M).combat.rollNeeded = 5 M.dado = 1 M.G.FS4.Combat.rollAttackDie("Blue") M.dado = 2 resolve(M, 2) M.dado = nil resolve(M, 2) aponta(M, "Red") eq(vida(M, "Red"), 1, "1 de dano")
end)
T("Vagabundo Sombrio: 1-2 da 3c, 3-4 loot, 5-6 fere", function(M)
    item(M, "Red", "4dadc8") local m = moedas(M, "Red") vira(M) resolve(M, 2) eq(moedas(M, "Red"), m + 3, "3c") vira(M) vira(M) resolve(M, 5) eq(vida(M, "Red"), 1, "1 de dano")
end)
T("Cartao da Biblioteca, Pedra Brilhante", function(M)
    item(M, "Blue", "6e6b31") item(M, "Blue", "570975", 5) M.passar(1) local n, m = D(M).lootPlaysRemaining, moedas(M, "Blue") ativa(M, "Blue", "570975") if pilha(M) > 0 then resolve(M) end eq(D(M).lootPlaysRemaining, n + 1, "+1 loot") eq(moedas(M, "Blue"), m + 1, "Pedra: 1c por ativar")
end)
T("Livro do Pecado: 1-2 1c, 3-4 loot, 5-6 vida no turno", function(M)
    item(M, "Blue", "e24a0c") local m, h, v = moedas(M, "Blue"), mao(M, "Blue"), vida(M, "Blue") gira(M, "Blue", "e24a0c") if topo(M).type ~= "ROLAGEM" then resolve(M) end resolve(M, 2) eq(moedas(M, "Blue"), m + 1, "1c")
    gira2(M, "Blue", "e24a0c") if topo(M).type ~= "ROLAGEM" then resolve(M) end resolve(M, 6) eq(vida(M, "Blue"), v + 1, "+1 vida")
end)
T("Feijao Branco: 6 recarrega", function(M)
    item(M, "Blue", "733347") M.dado = 6 gira(M, "Blue", "733347") resolve(M) if pilha(M) > 0 then resolve(M, 6) end M.dado = nil M.passar(1) eq(pesado(M, "Blue", "733347"), false, "recarregou")
end)
T("Moeda Torta: 1-3 dobra, 4-6 zera", function(M)
    item(M, "Blue", "8af59d") moedasDe(M, "Red", 4) M.dado = 3 ativa(M, "Blue", "8af59d") aponta(M, "Red") if pilha(M) > 0 then resolve(M, 3) end eq(moedas(M, "Red"), 8, "dobrou") M.dado = 4 gira2(M, "Blue", "8af59d") resolve(M) aponta(M, "Red") if pilha(M) > 0 then resolve(M, 4) end M.dado = nil eq(moedas(M, "Red"), 0, "zerou")
end)
T("Dois de Paus: dobra os saques do escolhido ate o fim do turno", function(M)
    item(M, "Blue", "e5549b") nMao(M, "Red", 0) ativa(M, "Blue", "e5549b") aponta(M, "Red") daLoot(M, "Red", 1) eq(mao(M, "Red"), 2, "dobrado") D(M).autoDrawOnTurnStart = false vira(M) daLoot(M, "Red", 1) eq(mao(M, "Red"), 3, "acabou")
end)
T("Limonada Salgada: 1 ou 2 no ataque fere cada monstro", function(M)
    por(M, 1, COMUM, 6) por(M, 2, COMUM2, 6) item(M, "Blue", "1ca1e8") ativa(M, "Blue", "1ca1e8") daVida(M, "Blue", 6) luta(M) ataca(M, 2) eq(hp(M, 2), 5, "2") ataca(M, 5) eq(hp(M, 2), 5, "5 nao")
end)
T("Mega Mae: destruida, 3 em cada monstro e jogador", function(M)
    por(M, 1, COMUM, 6) item(M, "Blue", "a7165e") daVida(M, "Red", 5) daVida(M, "Blue", 5) ativa(M, "Blue", "a7165e") M.passar(1) eq(hp(M, 1), 3, "monstro") eq(vida(M, "Red"), 2, "Vermelho") eq(vida(M, "Blue"), 2, "voce tambem") eq(noDesc(M, "TREASURE", "a7165e"), true, "destruida")
end)
T("Me Esquecam Agora: cada jogador destroi uma alma", function(M)
    alma(M, "Blue", "2196fc") alma(M, "Red", "7b3f82") local a, r = almas(M, "Blue"), almas(M, "Red") item(M, "Blue", "3de8db") ativa(M, "Blue", "3de8db") M.passar(2) for _, c in ipairs({ "Blue", "Red" }) do if escolha(M, c) then M.G.FS4.CardEngine.pickChoice(c, 1) M.passar(2) end end
    eq(a > 0 and r > 0, true, "preparo") eq(almas(M, "Blue") < a, true, "voce") eq(almas(M, "Red") < r, true, "o outro") eq(noDesc(M, "TREASURE", "3de8db"), true, "destruida")
end)
T("Caos: a mao inteira vai para a esquerda", function(M)
    nMao(M, "Blue", 1) nMao(M, "Red", 2) nMao(M, "Green", 3) item(M, "Blue", "41089d") local p = D(M).activePlayers local antes, prox = {}, {} for i, c in ipairs(p) do antes[c] = mao(M, c) prox[c] = p[i % #p + 1] end
    ativa(M, "Blue", "41089d") M.passar(2) for _, c in ipairs(p) do eq(mao(M, prox[c]), antes[c], c) end
end, TRES)
T("Chave do Papai: descarta 1 loot e poe o topo dos monstros em um espaco", function(M)
    por(M, 1, COMUM, 4) por(M, 2, COMUM2, 4) item(M, "Blue", "08b397") nMao(M, "Blue", 1) paga(M, "Blue", "08b397", 1) M.passar(1) resolve(M) if escolha(M) then M.G.FS4.CardEngine.pickChoice("Blue", 1) end M.passar(2.5) eq(mao(M, "Blue"), 0, "custo") eq(info(M, 1).guid ~= COMUM or info(M, 2).guid ~= COMUM2, true, "monstro novo")
end)
T("Fim do turno: Deck Inicial, Polaroid, Bencao do Eden", function(M)
    D(M).autoDrawOnTurnStart = false item(M, "Blue", "128a78") nMao(M, "Blue", 7) vira(M) if pilha(M) > 0 then resolve(M) end M.passar(1) eq(mao(M, "Blue"), 7, "7: nada") vira(M) nMao(M, "Blue", 8) vira(M) resolve(M) M.passar(1) eq(mao(M, "Blue"), 10, "8: loot 2")
    M.obj("128a78").setPosition({ 60, 2, 60 }) M.passar(1) vira(M) item(M, "Blue", "d2ed0a") item(M, "Blue", "fac659", 5) nMao(M, "Blue", 0) moedasDe(M, "Blue", 0) vira(M) resolve(M) resolve(M) M.passar(1) eq(mao(M, "Blue"), 2, "Polaroid") eq(moedas(M, "Blue"), 6, "Eden")
end)
T("Premio de Consolacao: loot pela diferenca de almas", function(M)
    D(M).autoDrawOnTurnStart = false item(M, "Red", "6df4a1") alma(M, "Blue", "2196fc") local h, dif = mao(M, "Red"), almas(M, "Blue") - almas(M, "Red") vira(M) resolve(M) M.passar(1) eq(dif > 0, true, "preparo") eq(mao(M, "Red"), h + dif, "loot X")
end)
T("Caixa do Alabastro: 10c no 2o, loot 4 no 4o, 2 tesouros no 6o", function(M)
    item(M, "Blue", "841f52") local m, h, n = moedas(M, "Blue"), mao(M, "Blue"), tesouros(M, "Blue") for _ = 1, 6 do efeito(M, "Blue", { kind = "alabasterBoxTick", cardGuid = "841f52" }) end M.passar(4) eq(moedas(M, "Blue"), m + 10, "10c") eq(mao(M, "Blue"), h + 4, "loot 4") eq(tesouros(M, "Blue"), n + 2, "2 tesouros")
end)
T("Vida Extra: evita a morte no seu turno, cura e da +1 ataque", function(M)
    item(M, "Blue", "a81066") por(M, 1, COMUM, 4) luta(M) local a = D(M).attacksRemaining mata(M, "Blue") eq(vida(M, "Blue"), 2, "vida cheia") eq(lutando(M), false, "ataque cancelado") eq(D(M).attacksRemaining, a + 1, "+1 ataque") eq(noDesc(M, "TREASURE", "a81066"), true, "destruida")
    item(M, "Red", "a81066") mata(M, "Red") eq(vida(M, "Red"), 0, "no turno dos outros nao salva")
end)
T("Escudo da Trindade: os outros nao jogam loot nem ativam no seu turno", function(M)
    item(M, "Blue", "d0e313") M.passar(2) eq(D(M).silencedExceptColor, "Blue", "mesmo ganho no meio do turno") item(M, "Red", SACO) M.girar(M.obj(SACO), "Red") M.passar(1) eq(pilha(M), 0, "nao ativa") vira(M) eq(D(M).silencedExceptColor, nil, "so no turno do dono")
end)
T("Desconto!: 5c a menos na Loja", function(M) item(M, "Blue", "146bb1") loja(M, 1, SACO) moedasDe(M, "Blue", 10) M.G.FS4.Shop.buySlot(1, "Blue") M.passar(1) eq(moedas(M, "Blue"), 5, "pagou 5") end)
T("Gravidez Demoniaca, Pochete, Ima, Mr. Boom e Lamina de Barbear", function(M)
    item(M, "Blue", "44c24e") item(M, "Blue", "a585ee", 5) daVida(M, "Blue", 5) pontos(M, "44c24e", 5) local n, h = tesouros(M, "Blue"), mao(M, "Blue") fere(M, "Blue", 1) while pilha(M) > 0 do resolve(M) end M.passar(3) eq(tesouros(M, "Blue"), n + 1, "Gravidez: 6o ponto") eq(pontos(M, "44c24e"), 0, "zera") eq(mao(M, "Blue"), h + 1, "Pochete")
    item(M, "Blue", "c16589", 8) local b, r = moedas(M, "Blue"), moedas(M, "Red") M.G.FS4.TableAPI.changeCoins("Red", 3) M.passar(1) eq(moedas(M, "Red"), r + 2, "Ima: deu 1c") eq(moedas(M, "Blue"), b + 1, "recebeu")
    item(M, "Blue", BOOM, 9) por(M, 1, COMUM, 4) ativa(M, "Blue", BOOM) mira1(M, 1) eq(hp(M, 1), 3, "Mr. Boom") item(M, "Blue", NAVALHA, 10) ativa(M, "Blue", NAVALHA) aponta(M, "Red") eq(vida(M, "Red"), 1, "Lamina")
end)
T("Ganhador do Concurso: 4c por ponto do dado", function(M) item(M, "Blue", "f1a911") moedasDe(M, "Blue", 0) M.dado = 3 paga(M, "Blue", "f1a911", 1) while pilha(M) > 0 do resolve(M) end M.dado = nil eq(moedas(M, "Blue"), 12, "3 x 4") eq(noDesc(M, "TREASURE", "f1a911"), true, "destruido") end)

T("Monstro que cobre outro: Bola da Amizade e Aranha Robo tiram so o de cima", function(M)
    local function cobre(g) noTopo(M, g) M.G.FS4.Combat.attackTopDeck("Blue", 1) M.passar(4) M.G.FS4.Combat.endCombat("x", true) M.G.FS4.Stack.fizzleCombatRolls("x") M.passar(1) eq(M.obj(g), nil, "preparo: virou monte") end
    por(M, 1, COMUM, 4) por(M, 2, COMUM2, 4) cobre("9c8b15") item(M, "Blue", "77d4fb") ativa(M, "Blue", "77d4fb") opta(M, nomeDe(M, "9c8b15")) M.passar(3)
    eq(escolha(M), nil, "nao pergunta de novo") eq(info(M, 1).guid, COMUM, "o de baixo aparece") eq(D(M).treasureKeep.balls["77d4fb"].guid, "9c8b15", "guardado")
    cobre("6f8f7e") item(M, "Blue", "34f5df", 5) rolagem(M, "Red", 5) resolve(M) opta(M, nomeDe(M, "6f8f7e")) M.passar(3) eq(escolha(M), nil, "nao pergunta de novo") eq(info(M, 1).guid, COMUM, "o de baixo aparece") eq(noDesc(M, "MONSTER", "6f8f7e"), true, "descartado")
end)

T("Descarga! com monstro cobrindo outro: so o de cima vai para o fundo, e o aviso conta certo", function(M)
    por(M, 1, COMUM, 4) por(M, 2, COMUM2, 4) noTopo(M, "9c8b15") M.G.FS4.Combat.attackTopDeck("Blue", 1) M.passar(4) M.G.FS4.Combat.endCombat("x", true) M.G.FS4.Stack.fizzleCombatRolls("x") M.passar(1)
    eq(M.obj("9c8b15"), nil, "preparo: virou monte") local avisos, velho = "", M.G.FS4.Notifier.notify
    M.G.FS4.Notifier.notify = function(a) avisos = avisos .. "|" .. tostring(a.title) return velho(a) end
    item(M, "Blue", "345fa0") ativa(M, "Blue", "345fa0") opta(M, "Monstros") M.passar(4)
    local noBaralho = {} for _, c in ipairs(M.G.FS4.TableAPI.getDeckObject("MONSTER").getObjects()) do noBaralho[c.guid] = true end
    eq(noBaralho["9c8b15"], true, "o de cima foi para o baralho") eq(noBaralho[COMUM], nil, "o de baixo ficou") eq(info(M, 1).guid, COMUM, "o de baixo aparece") eq(noBaralho[COMUM2], true, "o do espaco 2 tambem foi")
    eq(avisos:find("2 monstro(s) no fundo", 1, true) ~= nil, true, "conta o que saiu") eq(info(M, 2).ocupado, true, "espaco 2 reposto")
end)
T("Matar com carta o monstro que cobre outro: so o de cima morre", function(M)
    por(M, 1, COMUM, 4) por(M, 2, COMUM2, 4) noTopo(M, "6f8f7e") M.G.FS4.Combat.attackTopDeck("Blue", 1) M.passar(4) M.G.FS4.Combat.endCombat("x", true) M.G.FS4.Stack.fizzleCombatRolls("x") M.passar(1)
    eq(M.obj("6f8f7e"), nil, "preparo: virou monte") item(M, "Blue", "4733e7") M.dado = 3 ativa(M, "Blue", "4733e7") M.dado = nil M.passar(1) opta(M, nomeDe(M, "6f8f7e")) M.passar(4)
    eq(info(M, 1).guid, COMUM, "o de baixo aparece") eq(info(M, 1).vida > 0, true, "vivo")
end)

print(ok .. " ok, " .. falhas .. " falhas")
if falhas > 0 then error(falhas .. " teste(s) falharam", 0) end
