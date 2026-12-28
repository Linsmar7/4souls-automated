-- ============================================================================
-- test_iniciais8a.lua — Etapa 8a: os 39 personagens e os 40 itens iniciais, mais as regras gerais
-- (contagem de loots, descarte escolhido na mao). Uso: python tests/run_real.py test_iniciais8a.lua [parte do nome]
-- ============================================================================
local SACOLA, GUDE, MASSA, HERANCA, DIPLOPIA, MARTELO = "6a71c9", "4bb6cf", "79d4c2", "a1d84e", "de35a9", "d36db6"
local DETONADOR, LEMEGETON, ADUBO, ARANHA, OLHO, PHD = "e99280", "792bca", "cd60a2", "d656ed", "975ef5", "9fdf4b"
local FALSA, FICHA, IMA, DIVORCIO, PLACENTA, AUREOLA = "0792fd", "4ff95c", "c16589", "162a3c", "97ed01", "8f9a76"
local ENXOFRE, POLIFEMO, IPECAC, ABADDON, FACA, BUMBO = "c8a151", "66c838", "8a36dc", "e78eb0", "3ba083", "c35204"
local PELO, COLAR, ANKH = "8ff53f", "de9ea1", "3e5afa"
local ACHOCOLATADO, GRAVIDEZ, ALMOCO, CANTIL, ABISMO, GATO = "516e61", "44c24e", "bd55ae", "f9787b", "0c2bf7", "79568f"
local COMUM, COMUM2, ULTRA, ASSOMBRA, SOMBRA = "f198c7", "c8a342", "9c8b15", "bebd38", "c7a9e6"
local FILTRO = ARGS[1]
local ok, falhas, comecar = 0, 0, true

local function T(nome, f, jogadores)
    if FILTRO and not nome:find(FILTRO, 1, true) then return end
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
local function nMao(M, c, n) semLootMao(M, c) if n > 0 then daLoot(M, c, n) end eq(mao(M, c), n, "preparo da mao de " .. c) end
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

-- ============================================================================
-- PERSONAGENS
-- ============================================================================
local PERS = { ["783629"] = 2, ["03ba73"] = 2, ["05415d"] = 2, ["058ac2"] = 2, ["2f5d56"] = 2, ["3364b1"] = 2, ["365fe6"] = 2, ["37a273"] = 1, ["413aa4"] = 2,
    ["431af3"] = 2, ["47bf66"] = 2, ["53e163"] = 2, ["a1c815"] = 2, ["49c4ff"] = 2, ["64ccca"] = 2, ["6e60b6"] = 2, ["79c546"] = 1, ["7c0fce"] = 2, ["852b12"] = 2,
    ["8f51cf"] = 2, ["9c0335"] = 2, ["9c692e"] = 2, ["9de36f"] = 2, ["b9fe1b"] = 2, ["c0233e"] = 2, ["cd2808"] = 2, ["cf30fa"] = 2, ["d53914"] = 2, ["d58c36"] = 2,
    ["e56509"] = 2, ["e80d3d"] = 2, ["ea78cb"] = 2, ["eea5f7"] = 2, ["f07fcb"] = 2, ["f2b34b"] = 2, ["f94a54"] = 2, ["fbf08b"] = 1, ["fc81f6"] = 2 }
local ORDEM = {}
for g in pairs(PERS) do table.insert(ORDEM, g) end
table.sort(ORDEM)
for _, g in ipairs(ORDEM) do
    T("Personagem " .. g .. ": vida, ataque e +1 jogada de loot na propria vez e na do outro", function(M)
        pers(M, "Red", g) M.passar(2)
        eq(vida(M, "Red"), PERS[g], "vida") eq(ataque(M, "Red"), 1, "ataque")
        ativa(M, "Red", g)
        eq(D(M).lootPlaysRemaining, 1, "jogadas do Azul")
        eq(D(M).extraLootPlays.Red, 1, "jogadas do Vermelho")
        vira(M) M.passar(1)
        eq(pesado(M, "Red", g), false, "recarregou no turno dele")
        eq(vida(M, "Red"), PERS[g], "vida depois da virada")
        ativa(M, "Red", g)
        eq(D(M).lootPlaysRemaining, 2, "jogadas na propria vez")
    end)
end

T("O Instavel: +1 jogada, ou descarta qualquer um dos 5 espacos da Loja", function(M)
    pers(M, "Blue", "a26af7")
    M.G.FS4.Shop.setSlotCount(5) M.passar(3)
    ativa(M, "Blue", "a26af7") opta(M, "+1 Jogada") eq(D(M).lootPlaysRemaining, 2, "jogadas")
    M.obj("a26af7").setRotation({ 0, M.G.FS4.Config.COLOR_INFO.Blue.rotY, 0 }) M.passar(2)
    local g5 = M.G.FS4.Shop.getCardInSlot(5).getGUID()
    ativa(M, "Blue", "a26af7") opta(M, "Item da Loja") eq(opcoes(M), 5, "opcoes")
    opta(M, M.G.FS4.CardsDB[g5].nome) M.passar(2)
    eq(naLoja(M, g5), nil, "o 5o saiu") eq(M.G.FS4.Shop.getCardInSlot(5) ~= nil, true, "reposto")
end)

T("O Lamentavel: +1 de ataque com 1 ou 2 almas, +2 com 3, e a espadinha mostra; sem bonus no dado", function(M)
    pers(M, "Blue", "37a273") eq(ataque(M, "Blue"), 1, "sem alma")
    local s = 17
    local function alma(g) local p = M.G.PONTOS.Blue[s] s = s + 1 M.trazer(g, { p[1], 2, p[3] }) M.passar(2) end
    alma(ALMOCO) eq(ataque(M, "Blue"), 2, "1 alma") alma(ENXOFRE) eq(ataque(M, "Blue"), 2, "2 almas")
    alma(IPECAC) eq(ataque(M, "Blue"), 3, "3 almas")
    eq((M.G.FS4.CardEngine.getCombatRollBonus("Blue")), 0, "bonus no dado")
end)

T("O Perdido: vale 1 alma, e no fim do turno recarrega 1 personagem a escolha", function(M)
    pers(M, "Blue", "fbf08b") pers(M, "Red", "c0233e")
    eq(almas(M, "Blue"), 1, "alma impressa") eq(almas(M, "Red"), 0, "Isaac")
    gira(M, "Blue", "fbf08b") resolve(M) gira(M, "Red", "c0233e") resolve(M)
    vira(M)
    eq(pesado(M, "Blue", "fbf08b"), true, "espera a escolha")
    opta(M, "Isaac") eq(pesado(M, "Red", "c0233e"), false, "recarregou o Isaac") eq(pesado(M, "Blue", "fbf08b"), true, "so um")
end)

T("O Perdido: sozinho girado, recarrega sem perguntar", function(M)
    pers(M, "Blue", "fbf08b") ativa(M, "Blue", "fbf08b") vira(M)
    eq(pesado(M, "Blue", "fbf08b"), false, "recarregou") eq(escolha(M), nil, "sem janela")
end)

T("Vida 1: O Lamentavel com Almoco tem 2, e volta a 1 sem ele", function(M)
    pers(M, "Blue", "37a273") item(M, "Blue", ALMOCO, 5) M.passar(2) eq(vida(M, "Blue"), 2, "com Almoco")
    vira(M) eq(vida(M, "Blue"), 2, "depois da virada")
    M.obj(ALMOCO).setPosition({ 60, 2, 60 }) M.passar(3) eq(vida(M, "Blue"), 1, "sem Almoco")
end)

-- Partida desde o sorteio, com o personagem pedido na 1a opcao de uma cor
local function sorteio(M, cor, guid)
    M.G.FS4_UI_StartGame(M.Player.Blue) M.passar(6)
    if guid then
        local p = M.G.PERSONAGENS[guid]
        D(M).pendingDrafts[cor].options[1] = { guid = guid, nome = p.nome, item = p.item, itemGUID = p.itemGUID, isEden = p.arte ~= nil }
    end
end

J("Cain: vai primeiro, e a ordem da mesa continua a mesma", function(M, FS4)
    sorteio(M, "Green", "6e60b6")
    for _, c in ipairs({ "Blue", "Green", "Red" }) do FS4.CharDraft.pickOption(c, 1) for _ = 1, 6 do M.passar(1) if D(M).pendingDrafts[c] == nil then for i = 1, 3 do FS4.CharDraft.pickEdenTreasure(c, i) end end end end
    for _ = 1, 20 do if D(M).turnNumber > 0 then break end M.passar(1) end
    eq(D(M).turnNumber, 1, "comecou") eq(D(M).activeColor, "Green", "primeiro") eq(M.G.Turns.turn_color, "Green", "vez no TTS")
    -- Sem Cain a ordem seria Vermelho, Azul, Verde
    M.passar(5) vira(M) eq(D(M).activeColor, "Red", "segundo") vira(M) eq(D(M).activeColor, "Blue", "terceiro") vira(M) eq(D(M).activeColor, "Green", "volta")
end, TRES)

for _, g in ipairs({ "47bf66", "53e163", "a1c815" }) do
    J("Eden " .. g .. ": 1 dos 3 tesouros vira eterno e os outros 2 vao para o fundo, sem embaralhar", function(M, FS4)
        sorteio(M, "Blue", g)
        local function lista() local t = {} for _, x in ipairs(FS4.TableAPI.getDeckObject("TREASURE").getObjects()) do t[#t + 1] = x.guid end return t end
        local antes = lista()
        FS4.CharDraft.pickOption("Blue", 1) M.passar(6)
        local meio, faltam = lista(), {} eq(#meio, #antes - 3, "3 na mesa")
        local tem = {} for _, x in ipairs(meio) do tem[x] = true end for _, x in ipairs(antes) do if not tem[x] then faltam[#faltam + 1] = x end end
        FS4.CharDraft.pickEdenTreasure("Blue", 1) M.passar(4)
        local fim, eternos = lista(), 0 eq(#fim, #antes - 1, "voltaram 2")
        for _, x in ipairs(faltam) do local o = M.obj(x) if o then eternos = eternos + (FS4.Combat.isEternal(o) and 1 or 0) end end eq(eternos, 1, "eterno")
        -- O baralho fica igual, com as duas cartas novas na ponta que nao e o topo
        local topoAntes = antes[1] ~= meio[1] and 1 or 0
        for i = 1, #meio do eq(fim[topoAntes == 1 and i or i + 2], meio[i], "ordem na posicao " .. i) end
    end)
end

T("O Enigma: o verso tem 1 de vida e 2 de ataque; recarregar nao desvira", function(M)
    pers(M, "Blue", "b9fe1b") item(M, "Blue", "f37e11", 2) nMao(M, "Blue", 2)
    mata(M, "Blue") M.passar(3)
    eq(virada(M, "b9fe1b"), true, "virou") eq(mao(M, "Blue"), 3, "descartou a mao e comprou 3")
    eq(#D(M).pendingDeaths.Blue.loots, 3, "a pena escolhe entre as 3 novas")
    M.G.FS4.Combat.discardChosenLootForDeath("Blue", 1) M.passar(1) eq(mao(M, "Blue"), 2, "pagou a pena")
    M.G.FS4.TurnEngine.passTurn("Blue", true) M.passar(6)
    eq(vida(M, "Blue"), 1, "vida do verso") eq(ataque(M, "Blue"), 2, "ataque do verso")
    M.G.FS4.TurnEngine.passTurn("Red", true) M.passar(6)
    eq(virada(M, "b9fe1b"), true, "continua virado") ativa(M, "Blue", "b9fe1b") eq(D(M).lootPlaysRemaining, 2, "ativa igual")
end)

T("Vire: personagem sem verso nao vira, e o resto acontece", function(M)
    pers(M, "Blue", "c0233e") item(M, "Blue", "f37e11", 2) nMao(M, "Blue", 1) mata(M, "Blue") M.passar(3)
    eq(mao(M, "Blue"), 3, "mao") eq(virada(M, "c0233e"), false, "Isaac")
end)

-- ============================================================================
-- REGRAS GERAIS
-- ============================================================================
T("Loots: soltar mais uma carta sem jogada sobrando volta para a mao, e a conta nao fica em -1", function(M)
    nMao(M, "Blue", 2)
    local h = M.Player.Blue.getHandObjects()
    for i = 1, 2 do local p = M.G.FS4.Config.DECKS.LOOT.discardPos local g = h[i].getGUID() h[i].setLock(true) h[i].setPosition({ p.x, 6, p.z }) M.passar(0.5) h[i].setLock(false) h[i].setPosition({ p.x + 0.8 * i, 2, p.z }) M.G.FS4.Stack.onCardDropped("Blue", h[i]) M.passar(0.5) end
    eq(D(M).lootPlaysRemaining, 0, "conta") eq(pilha(M), 1, "so a primeira entrou na Pilha") M.passar(2) eq(mao(M, "Blue"), 1, "a segunda voltou para a mao")
end)

T("Loots: jogada dada fora da vez e gasta por quem ganhou, e Desfazer devolve a ele", function(M, FS4)
    pers(M, "Red", "c0233e") ativa(M, "Red", "c0233e")
    eq(FS4.Stack.spendLootPlay("Red"), true, "gastou") eq(FS4.Stack.spendLootPlay("Red"), false, "acabou") eq(D(M).lootPlaysRemaining, 1, "Azul intacto")
    FS4.Stack.push({ type = "LOOT", ownerColor = "Red", title = "x", deductedLootPlay = true }) FS4.Stack.undoTop("Red") M.passar(0.5)
    eq(D(M).extraLootPlays.Red, 1, "devolveu") eq(D(M).lootPlaysRemaining, 1, "Azul intacto")
    vira(M) eq(D(M).extraLootPlays.Red, nil, "zera na virada")
end)

T("Descartar loot: a mao inteira aparece, e obrigatorio e descarta a quantidade pedida", function(M)
    nMao(M, "Blue", 6)
    efeito(M, "Blue", { kind = "forceDiscardLoot", amount = 2 }) eq(opcoes(M), 6, "opcoes")
    M.G.FS4.CardEngine.closeChoice("Blue") eq(escolha(M) ~= nil, true, "nao fecha")
    opta(M, "Descartar: ") eq(mao(M, "Blue"), 5, "1a") eq(opcoes(M), 5, "sem a ja escolhida") opta(M, "Descartar: ")
    M.passar(1) eq(mao(M, "Blue"), 4, "2a") eq(escolha(M), nil, "acabou")
end)

T("Descartar loot: carta que saiu da mao com a janela aberta pergunta de novo; salvar no meio", function(M)
    nMao(M, "Blue", 3) efeito(M, "Blue", { kind = "forceDiscardLoot", amount = 1 }) salva(M)
    M.obj(escolha(M).choices[1].targetGuid).setPosition({ 60, 2, 72 }) M.passar(0.5)
    M.G.FS4.CardEngine.pickChoice("Blue", 1) M.passar(0.5)
    eq(opcoes(M), 2, "pergunta de novo") opta(M, "Descartar: ") M.passar(1) eq(mao(M, "Blue"), 1, "mao")
end)

T("Um 6 rolado na hora por uma carta tambem conta (Artes Sombrias)", function(M)
    item(M, "Red", "2136ad", 2) item(M, "Blue", "25bca0", 2) daMoedas(M, "Red", 0) daMoedas(M, "Blue", 0)
    ativa(M, "Blue", "25bca0") M.dado = 6 aponta(M, "Blue") M.dado = nil M.passar(1)
    eq(moedas(M, "Blue"), 6, "Azul") eq(moedas(M, "Red"), 2, "Artes Sombrias")
end)

-- ============================================================================
-- ITENS INICIAIS
-- ============================================================================
T("Trapos de Lazaro: ao morrer ganha 1 tesouro", function(M)
    item(M, "Blue", "020e88", 2) local n = tesouros(M, "Blue") mata(M, "Blue") M.passar(3) eq(tesouros(M, "Blue"), n + 1, "tesouros")
end)

T("Abismo: destroi item seu e ganha ponto; +1 de ataque a cada 2 pontos, na espadinha", function(M)
    eterno(M, "Blue", ABISMO) item(M, "Blue", ALMOCO, 5)
    ativa(M, "Blue", ABISMO) opta(M, "Almo") M.passar(2)
    eq(pontos(M, ABISMO), 1, "ponto") eq(dono(M, ALMOCO), nil, "destruido") eq(ataque(M, "Blue"), 1, "1 ponto")
    pontos(M, ABISMO, 2) M.passar(1.5) eq(ataque(M, "Blue"), 2, "2 pontos") pontos(M, ABISMO, 5) M.passar(1.5) eq(ataque(M, "Blue"), 3, "5 pontos")
end)

T("Abismo: sem item para destruir, avisa e volta pronto", function(M)
    eterno(M, "Blue", ABISMO) ativa(M, "Blue", ABISMO) M.passar(1) eq(pesado(M, "Blue", ABISMO), false, "pronto") eq(pontos(M, ABISMO), 0, "pontos")
end)

T("Fistula: 1 ponto cada vez que sofre dano; 2 pontos tiram 1 do dado do monstro", function(M, FS4)
    por(M, 1, COMUM, 3) eterno(M, "Blue", "110acb") daVida(M, "Blue", 4)
    fere(M, "Blue", 2) eq(pontos(M, "110acb"), 1, "um dano, um ponto") fere(M, "Blue", 1) eq(pontos(M, "110acb"), 2, "2")
    luta(M, 1) local antes = FS4.Combat.getShownStats(D(M).combat)
    paga(M, "Blue", "110acb", 1) resolve(M) mira1(M, 1) eq(pontos(M, "110acb"), 0, "gastou")
    eq(FS4.Combat.getShownStats(D(M).combat), math.max(1, antes - 1), "dado do monstro")
end)

T("Maos-Ageis: olha 5 cartas", function(M)
    item(M, "Blue", "181b3a", 2) ativa(M, "Blue", "181b3a") M.passar(2) eq(escolha(M) ~= nil or next(D(M).looks) ~= nil, true, "olhando")
end)

T("Artes Sombrias: loot quando alguem morre", function(M)
    item(M, "Blue", "2136ad", 2) nMao(M, "Blue", 0) mata(M, "Red") M.passar(2) eq(mao(M, "Blue"), 1, "mao")
end)

T("Moeda de Madeira: quem ativou rola; o escolhido ganha", function(M)
    item(M, "Blue", "25bca0", 2) item(M, "Blue", "9fdf4b", 5) daMoedas(M, "Red", 0)
    ativa(M, "Blue", "25bca0") M.dado = 3 aponta(M, "Red") M.dado = nil
    eq(topo(M).ownerColor, "Blue", "quem rola (P.h.d. do dono)") opta(M, "+1") resolve(M) M.passar(0.5) eq(moedas(M, "Red"), 4, "Vermelho")
end)

T("Infestacao: compra 2 e so depois pergunta o descarte, com as novas na lista", function(M)
    item(M, "Blue", "2aa508", 2) nMao(M, "Blue", 3) ativa(M, "Blue", "2aa508") M.passar(2)
    eq(opcoes(M), 5, "opcoes") opta(M, "Descartar: ") M.passar(1) eq(mao(M, "Blue"), 4, "mao")
end)

T("Rivalidade Entre Irmaos: o escolhido ataca junto", function(M)
    por(M, 1, COMUM, 3) item(M, "Blue", "398bf0", 2) ativa(M, "Blue", "398bf0") aponta(M, "Red") luta(M, 1)
    eq(D(M).combat.helpers and D(M).combat.helpers[1], "Red", "ajudante")
end)

T("Anima Sola: vira, recarregar nao desvira, pode ser atacada e o atacante leva 2 loot e outro ataque", function(M, FS4)
    local A = "3dcef8" eterno(M, "Red", A)
    ativa(M, "Red", A) M.passar(1) eq(virada(M, A), true, "virou") eq(FS4.CardButtons.isActivatable(A), false, "verso nao ativa")
    vira(M) eq(virada(M, A), true, "recarga nao desvira") vira(M)
    nMao(M, "Blue", 0) nMao(M, "Red", 0) semLootMao(M, "Blue")
    FS4.Combat.startItemAttack(A, "Blue") M.passar(0.3) eq(lutando(M), true, "luta")
    local n, atk = FS4.Combat.getShownStats(D(M).combat) eq(n, 3, "dado") eq(atk, 2, "ataque")
    local sobra = D(M).attacksRemaining
    ataca(M, 3) eq(lutando(M), true, "vida 2") ataca(M, 3) M.passar(3)
    eq(lutando(M), false, "acabou") eq(mao(M, "Blue"), 2, "2 loot") eq(D(M).attacksRemaining, sobra + 1, "outro ataque")
    eq(virada(M, A), false, "desvirou") eq(mao(M, "Red"), 1, "virada para cima: 1 loot") eq(dono(M, A), "Red", "eterno")
end)

T("Anima Sola: errar contra o verso fere 2; o dono ativa de novo no turno seguinte pelo lado da frente", function(M)
    local A = "3dcef8" eterno(M, "Red", A) ativa(M, "Red", A) M.passar(1) daVida(M, "Blue", 5)
    M.G.FS4.Combat.startItemAttack(A, "Blue") M.passar(0.3) ataca(M, 1) eq(vida(M, "Blue"), 3, "vida")
end)

T("Glitch: no inicio do turno vira um item da Loja; no fim, outro, ate o proximo turno do dono", function(M, FS4)
    local G = "40d0f5" eterno(M, "Red", G) loja(M, 1, ALMOCO) loja(M, 2, ENXOFRE)
    vira(M) eq(D(M).activeColor, "Red", "vez") eq(preso(M, "Red"), true, "a vez espera a escolha") salva(M)
    opta(M, FS4.CardsDB[ENXOFRE].nome, "Red") M.passar(1.5)
    eq(FS4.CardEngine.ruleGuid(G), ENXOFRE, "copia") eq(ataque(M, "Red"), 2, "bonus do inicio do turno")
    vira(M) eq(FS4.CardEngine.ruleGuid(G), G, "acabou no fim do turno")
    opta(M, FS4.CardsDB[ALMOCO].nome, "Red") M.passar(2) eq(vida(M, "Red"), 3, "Almoco fora da vez")
    vira(M) eq(FS4.CardEngine.ruleGuid(G), G, "acabou no turno do dono") eq(escolha(M, "Red") ~= nil, true, "pergunta de novo") eq(vida(M, "Red"), 2, "vida")
end)

T("Glitch: Loja vazia nao trava; dono ausente nao trava", function(M)
    local G = "40d0f5" eterno(M, "Red", G) vira(M) M.Player.Red.seated = false
    eq(preso(M, "Red"), false, "ausente") eq(#D(M).itemAsks, 0, "perguntas")
end)

T("Livro da Virtude: dano de combate rola sozinho; 5-6 fere, 1-4 nao", function(M)
    por(M, 1, COMUM2, 4) por(M, 2, COMUM, 3) eterno(M, "Blue", "43d6b0") daVida(M, "Blue", 6)
    luta(M, 1) local h = hp(M, 2) ataca(M, 6) eq(topo(M) ~= nil, true, "rolou") resolve(M, 5) eq(mira(M) ~= nil, true, "alvo") mira1(M, 2) eq(hp(M, 2), h - 1, "1 dano")
    ataca(M, 6) resolve(M, 4) eq(mira(M), nil, "4 nao fere")
end)

T("Livro da Virtude: matar monstro da 1 loot ao dono e a outro jogador escolhido", function(M)
    por(M, 1, COMUM, 1) eterno(M, "Blue", "43d6b0") nMao(M, "Blue", 0) nMao(M, "Green", 0) nMao(M, "Red", 0)
    bate(M, 1, 1) M.passar(2) local azul = mao(M, "Blue") aponta(M, "Green") M.passar(2)
    eq(mao(M, "Green"), 1, "Verde") eq(mao(M, "Red"), 0, "Vermelho") eq(mao(M, "Blue"), azul + 1, "Azul")
end, TRES)

T("Coracao Mordido: previne o proximo dano inteiro, uma vez, em jogador", function(M)
    item(M, "Red", "4bc7d9", 2) daVida(M, "Blue", 5) ativa(M, "Red", "4bc7d9") aponta(M, "Blue", "Red")
    fere(M, "Blue", 3) eq(vida(M, "Blue"), 5, "prevenido") fere(M, "Blue", 1) eq(vida(M, "Blue"), 4, "so o proximo")
end)

T("Coracao Mordido: em monstro, no dano de efeito e no de ataque", function(M)
    por(M, 1, COMUM, 3) por(M, 2, COMUM2, 3) item(M, "Blue", "4bc7d9", 2) ativa(M, "Blue", "4bc7d9") mira1(M, 1)
    bate(M, 1, 2) eq(hp(M, 1), 3, "prevenido") bate(M, 1, 1) eq(hp(M, 1), 2, "so o proximo")
    D(M).preventNextMonster[COMUM2] = 1 luta(M, 2) ataca(M, 6) eq(hp(M, 2), 3, "ataque prevenido") eq(lutando(M), true, "a luta segue")
end)

T("Vacuo: nao oferece Sala nem o monstro atacado; troca a mao", function(M)
    D(M).roomsEnabled = true por(M, 1, COMUM, 3) por(M, 2, COMUM2, 3) item(M, "Blue", "4fa78a", 2) luta(M, 1)
    ativa(M, "Blue", "4fa78a") opta(M, "Descartar monstro")
    for _, o in ipairs(escolha(M).choices) do eq(o.slotKind ~= "ROOM", true, "Sala na lista") eq(o.label:find(M.G.FS4.CardsDB[COMUM].nome, 1, true), nil, "o atacado na lista") end
    opta(M, M.G.FS4.CardsDB[COMUM2].nome) M.passar(3) eq(info(M, 2).guid ~= COMUM2, true, "saiu")
end)

T("Rolagem Classica: 2 dados, o controlador escolhe quem escolhe; recarrega no fim do turno", function(M)
    local R = "5778db" item(M, "Blue", R, 2) local it = rolagem(M, "Red", 1) rolagem(M, "Blue", 2).type = "EFEITO"
    gira(M, "Blue", R) M.dado = { 3, 6 } resolve(M) M.dado = nil
    eq(mira(M, "Red") ~= nil, true, "o Vermelho escolhe quem") M.G.FS4.Stack.resolveTop("Blue") M.passar(0.3) salva(M)
    aponta(M, "Green", "Red") opta(M, "Usar 6", "Green")
    local achou for _, s in ipairs(D(M).stack) do if s.id == it.id then achou = s end end
    eq(achou.rollBase, 6, "resultado") M.G.FS4.Stack.clearAll("Blue") vira(M) eq(pesado(M, "Blue", R), false, "recarregou")
end, TRES)

T("Rolagem Classica: com 2 jogadores o outro escolhe direto; sem rolagem volta pronta", function(M)
    local R = "5778db" item(M, "Blue", R, 2) ativa(M, "Blue", R) M.passar(1) eq(pesado(M, "Blue", R), false, "pronta") M.passar(2)
    rolagem(M, "Blue", 1) gira(M, "Blue", R) M.dado = { 2, 5 } resolve(M) M.dado = nil opta(M, "Usar 2", "Red") eq(topo(M).rollBase, 2, "resultado")
    resolve(M) eq(pilha(M), 0, "resolveu")
end)

T("Rolagem Classica: quem escolhe saiu da mesa nao trava", function(M)
    local R = "5778db" item(M, "Blue", R, 2) rolagem(M, "Blue", 1) gira(M, "Blue", R) M.dado = { 2, 5 } resolve(M) M.dado = nil
    M.Player.Red.seated = false M.Player.Blue.seated = false M.G.FS4.Stack.resolveTop("Green") M.passar(0.5) eq(pilha(M), 0, "resolveu")
end, TRES)

T("Gimpy: ao sofrer dano, 2c, ou loot com descarte, ou +2 de ataque", function(M)
    item(M, "Blue", "5a80ae", 2) daVida(M, "Blue", 6) nMao(M, "Blue", 2) daMoedas(M, "Blue", 0)
    fere(M, "Blue", 1) opta(M, "Ganhe 2c") eq(moedas(M, "Blue"), 2, "moedas") eq(escolha(M), nil, "uma escolha so")
    fere(M, "Blue", 1) opta(M, "Loot 1") M.passar(2) eq(opcoes(M), 3, "descarte com a nova") opta(M, "Descartar: ") M.passar(1) eq(mao(M, "Blue"), 2, "mao")
    fere(M, "Blue", 1) opta(M, "+2 ATK") eq(ataque(M, "Blue"), 3, "ataque")
end)

T("O Osso: +1 so com rolagem, 1 dano, e 5 pontos viram alma", function(M)
    local O = "6436b0" por(M, 1, COMUM, 3) eterno(M, "Blue", O) ativa(M, "Blue", O) eq(pontos(M, O), 1, "ponto")
    paga(M, "Blue", O, 1) eq(pontos(M, O), 1, "sem rolagem nao cobra") eq(pilha(M), 0, "nada na Pilha")
    local r = rolagem(M, "Red", 3) paga(M, "Blue", O, 1) resolve(M) eq(r.rollMod, 1, "+1") M.G.FS4.Stack.clearAll("Blue")
    pontos(M, O, 7) paga(M, "Blue", O, 2) resolve(M) mira1(M, 1) eq(hp(M, 1), 2, "1 dano")
    paga(M, "Blue", O, 3) resolve(M) M.passar(3) eq(pontos(M, O), 0, "gastou") eq(almas(M, "Blue"), 1, "alma")
end)

T("Hipercoagulacao: +1 vida por ponto; com 3 no fim do turno, zera e compra 3", function(M)
    local H = "682df3" eterno(M, "Blue", H) vira(M) vira(M)
    eq(pontos(M, H), 1, "ponto do inicio do turno") eq(vida(M, "Blue"), 3, "vida")
    vira(M) eq(vida(M, "Blue"), 3, "vida fora da vez") vira(M) eq(vida(M, "Blue"), 4, "2 pontos") vira(M) vira(M)
    eq(pontos(M, H), 3, "3 pontos") nMao(M, "Blue", 0) vira(M) M.passar(2)
    eq(pontos(M, H), 0, "zerou") eq(mao(M, "Blue"), 3, "loot 3") eq(vida(M, "Blue"), 2, "vida normal")
end)

T("Lemegeton: ativa, ganha tesouro e fica devendo 1 item", function(M)
    eterno(M, "Blue", "792bca") local n = tesouros(M, "Blue") ativa(M, "Blue", "792bca") M.passar(3) eq(tesouros(M, "Blue"), n + 1, "tesouro") eq(D(M).destroyDebts[1], "Blue", "divida")
end)

T("Barganha de Keeper: cada outro jogador escolhe; Loja 3c mais barata", function(M, FS4)
    local B = "815fce" item(M, "Blue", B, 2) for _, c in ipairs(TRES) do daMoedas(M, c, 0) end
    eq((FS4.CardEngine.getShopDiscount("Blue")), 3, "desconto")
    ativa(M, "Blue", B) eq(moedas(M, "Blue"), 0, "espera") eq(preso(M), true, "a vez espera") salva(M)
    opta(M, "Ganhar 1", "Red") opta(M, "Nao ganhar", "Green")
    eq(moedas(M, "Red"), 1, "Vermelho") eq(moedas(M, "Green"), 0, "Verde") eq(moedas(M, "Blue"), 2, "Azul")
end, TRES)

T("Dado Marcador: item de jogador, e ele pode roubar qualquer item da Loja; 4-6 recarrega", function(M)
    local DM = "852559" eterno(M, "Blue", DM) item(M, "Red", ALMOCO, 5) loja(M, 1, ENXOFRE) loja(M, 2, AUREOLA)
    ativa(M, "Blue", DM) opta(M, "Almo") M.passar(1) eq(escolha(M, "Red") ~= nil, true, "o dono escolhe")
    opta(M, M.G.FS4.CardsDB[AUREOLA].nome, "Red") M.passar(2) eq(dono(M, AUREOLA), "Red", "roubou") eq(dono(M, ALMOCO), nil, "destruido")
    eq(pesado(M, "Blue", DM), true, "girado") vira(M) eq(topo(M) ~= nil, true, "rola no fim do turno") resolve(M, 4) M.passar(1) eq(pesado(M, "Blue", DM), false, "recarregou")
end)

T("Dado Marcador: tambem destroi item da Loja, e recusar o roubo vale", function(M)
    local DM = "852559" eterno(M, "Blue", DM) item(M, "Red", ALMOCO, 5) loja(M, 1, ENXOFRE)
    ativa(M, "Blue", DM) opta(M, M.G.FS4.CardsDB[ENXOFRE].nome) M.passar(3) eq(naLoja(M, ENXOFRE), nil, "saiu") eq(M.G.FS4.Shop.getCardInSlot(1) ~= nil, true, "reposto")
    M.obj(DM).setRotation({ 0, M.G.FS4.Config.COLOR_INFO.Blue.rotY, 0 }) M.passar(2)
    local n = tesouros(M, "Red") ativa(M, "Blue", DM) opta(M, "Almo") opta(M, "Nao roubar", "Red") M.passar(1) eq(tesouros(M, "Red"), n - 1, "recusou")
end)

T("Saco de Artesanato: descarta por ponto; 4 pontos dao tesouro", function(M)
    local S = "86c5d3" eterno(M, "Blue", S) nMao(M, "Blue", 2) paga(M, "Blue", S, 1) eq(pilha(M), 0, "espera o descarte") opta(M, "Descartar: ") resolve(M) eq(pontos(M, S), 1, "ponto")
    pontos(M, S, 4) local n = tesouros(M, "Blue") paga(M, "Blue", S, 2) resolve(M) M.passar(3) eq(tesouros(M, "Blue"), n + 1, "tesouro")
end)

T("Custo de descarte: fechar a janela nao paga e nao ativa", function(M)
    local S = "86c5d3" eterno(M, "Blue", S) nMao(M, "Blue", 2) paga(M, "Blue", S, 1) M.G.FS4.CardEngine.closeChoice("Blue") M.passar(0.5)
    eq(mao(M, "Blue"), 2, "mao") eq(pilha(M), 0, "Pilha") eq(pontos(M, S), 0, "pontos")
end)

T("O Avarento e Jaco e Esau: +1 jogada de loot, tambem na vez do outro", function(M)
    item(M, "Blue", "8b9c0c", 2) ativa(M, "Blue", "8b9c0c") eq(D(M).lootPlaysRemaining, 2, "O Avarento")
    item(M, "Red", "8cef47", 2) ativa(M, "Red", "8cef47") eq(D(M).extraLootPlays.Red, 1, "Jaco e Esau na vez do outro") eq(D(M).lootPlaysRemaining, 2, "Azul")
end)

T("Biblia Satanica: muda uma rolagem e recarrega no fim do turno", function(M)
    local B = "8d4f7f" item(M, "Blue", B, 2) rolagem(M, "Red", 2) gira(M, "Blue", B) resolve(M) M.passar(0.5) eq(escolha(M) ~= nil, true, "escolha")
    M.G.FS4.CardEngine.closeChoice("Blue") M.G.FS4.Stack.clearAll("Blue") vira(M) eq(pesado(M, "Blue", B), false, "recarregou")
end)

T("Lamina Cerimonial: +1 jogada; loot e descarte no fim do turno; loot ao matar", function(M)
    local L = "ac3925" por(M, 1, COMUM, 1) item(M, "Blue", L, 2) ativa(M, "Blue", L) eq(D(M).lootPlaysRemaining, 2, "jogadas")
    nMao(M, "Blue", 2) bate(M, 1, 1) M.passar(2) local n = mao(M, "Blue") eq(n >= 3, true, "loot ao matar")
    vira(M) eq(opcoes(M), n + 1, "descarte ve a carta nova") opta(M, "Descartar: ") M.passar(1) eq(mao(M, "Blue"), n, "mao")
end)

T("Saco-de-Lixo: 3c jogada, 4c loot, 6c dano; matar monstro nao da moeda extra", function(M)
    local S = "acd5b0" por(M, 1, COMUM, 5) item(M, "Blue", S, 2) daMoedas(M, "Blue", 13) nMao(M, "Blue", 0)
    paga(M, "Blue", S, 1) resolve(M) eq(D(M).lootPlaysRemaining, 2, "jogada") paga(M, "Blue", S, 2) resolve(M) M.passar(1) eq(mao(M, "Blue"), 1, "loot")
    paga(M, "Blue", S, 3) resolve(M) mira1(M, 1) eq(hp(M, 1), 4, "dano") eq(moedas(M, "Blue"), 0, "pagou 13")
    M.G.FS4.CardEngine.onMonsterKilled("Blue", "x") M.passar(1) eq(moedas(M, "Blue"), 0, "sem moeda extra")
end)

T("Ibs: 3c; cancela so o proprio ataque a monstro, sem ataque extra", function(M)
    local I = "bbd0de" por(M, 1, COMUM, 3) item(M, "Blue", I, 2) nMao(M, "Blue", 3) daMoedas(M, "Blue", 0)
    paga(M, "Blue", I, 1) opta(M, "Descartar: ") resolve(M) eq(moedas(M, "Blue"), 3, "3c")
    paga(M, "Blue", I, 2) eq(escolha(M), nil, "sem ataque nao cobra") luta(M, 1) local n = D(M).attacksRemaining
    paga(M, "Blue", I, 2) opta(M, "Descartar: ") resolve(M) eq(lutando(M), false, "cancelou") eq(D(M).attacksRemaining, n, "sem ataque extra") eq(mao(M, "Blue"), 1, "mao")
end)

T("Ibs: 2 descartes cancelam loot ou habilidade de item, nao a de personagem", function(M)
    local I = "bbd0de" item(M, "Blue", I, 2) pers(M, "Red", "c0233e") item(M, "Red", "25bca0", 2) nMao(M, "Blue", 4)
    gira(M, "Red", "c0233e") paga(M, "Blue", I, 3) eq(escolha(M), nil, "personagem nao e item") resolve(M)
    gira(M, "Red", "25bca0") paga(M, "Blue", I, 3) opta(M, "Descartar: ") opta(M, "Descartar: ") eq(pilha(M), 2, "Pilha") resolve(M)
    eq(pilha(M), 0, "cancelou") eq(mira(M, "Red"), nil, "a Moeda nao agiu") eq(mao(M, "Blue"), 2, "pagou 2")
end)

T("Sede de Sangue: +1 de ataque em monstro ou em jogador, ate o fim do turno", function(M, FS4)
    local S = "c03bce" por(M, 1, COMUM, 3) item(M, "Blue", S, 2) luta(M, 1) local _, a = FS4.Combat.getShownStats(D(M).combat)
    ativa(M, "Blue", S) mira1(M, 1) local _, b = FS4.Combat.getShownStats(D(M).combat) eq(b, a + 1, "monstro") vira(M) eq(pesado(M, "Blue", S), false, "recarregou")
    eq(D(M).monsterAtkModByGuid[COMUM], nil, "acabou") ativa(M, "Blue", S) aponta(M, "Red") eq(ataque(M, "Red"), 2, "jogador")
end)

T("Solitario: rouba 1c, ou descarta e compra; recarrega ao sofrer dano", function(M)
    local S = "c5b8ac" item(M, "Blue", S, 2) daMoedas(M, "Red", 2) daMoedas(M, "Blue", 0) nMao(M, "Blue", 2) daVida(M, "Blue", 5)
    ativa(M, "Blue", S) opta(M, "Roubar") aponta(M, "Red") eq(moedas(M, "Blue"), 1, "roubou")
    fere(M, "Blue", 1) M.passar(2) eq(pesado(M, "Blue", S), false, "recarregou")
    ativa(M, "Blue", S) opta(M, "Descartar 1") eq(opcoes(M), 2, "opcoes") opta(M, "Descartar: ") M.passar(2) eq(mao(M, "Blue"), 2, "descartou e comprou")
end)

T("Gello: na vez do outro, cura o atacado, fere outro com o que curou, e devolve o ataque", function(M)
    local G = "d20745" por(M, 1, ULTRA) por(M, 2, COMUM2, 9) local cheia = hp(M, 1) por(M, 1, ULTRA, cheia - 2) item(M, "Red", G, 2) luta(M, 1)
    local n = D(M).attacksRemaining ativa(M, "Red", G) eq(hp(M, 1), cheia, "curou") eq(lutando(M), false, "cancelou") eq(D(M).attacksRemaining, n + 1, "ataque")
    eq(temMira(M, 1, "Red"), false, "nao o mesmo") local h = hp(M, 2) mira1(M, 2, "Red") eq(hp(M, 2), h - 2, "dano")
end)

T("Gello: sem ataque nao faz nada e volta pronto; vida cheia nao fere", function(M)
    local G = "d20745" por(M, 1, COMUM) por(M, 2, COMUM2) item(M, "Blue", G, 2) ativa(M, "Blue", G) M.passar(1) eq(pesado(M, "Blue", G), false, "pronto") M.passar(2)
    luta(M, 1) ativa(M, "Blue", G) eq(lutando(M), true, "na propria vez a luta segue") eq(mira(M), nil, "nada curado, nada ferido")
end)

T("Hemoptise: o ataque do monstro vira 1; 1 dano em ate 2 alvos", function(M, FS4)
    local H = "da4c4a" por(M, 1, "885eb1") por(M, 2, COMUM2, 3) eterno(M, "Blue", H) ativa(M, "Blue", H) eq(pontos(M, H), 1, "ponto")
    luta(M, 1) local _, a = FS4.Combat.getShownStats(D(M).combat) eq(a > 1, true, "preparo: ataque maior que 1")
    paga(M, "Blue", H, 1) resolve(M) mira1(M, 1) local _, b = FS4.Combat.getShownStats(D(M).combat) eq(b, 1, "ataque") daVida(M, "Blue", 5) ataca(M, 1) eq(vida(M, "Blue"), 4, "sofre 1")
    pontos(M, H, 2) local h2 = hp(M, 2) paga(M, "Blue", H, 2) resolve(M) mira1(M, 2) eq(hp(M, 2), h2 - 1, "1o alvo") eq(temMira(M, 2), false, "outro alvo") aponta(M, "Red") eq(vida(M, "Red"), 1, "2o alvo") eq(mira(M), nil, "ate 2")
end)

T("Incubo: loot 1 e qualquer carta da mao vai ao topo; ou olha e troca", function(M)
    local I = "df4482" item(M, "Blue", I, 2) nMao(M, "Blue", 5) ativa(M, "Blue", I) opta(M, "+1 Loot") M.passar(2) eq(opcoes(M), 6, "a mao inteira")
    local g = escolha(M).choices[1].targetGuid M.G.FS4.CardEngine.pickChoice("Blue", 1) M.passar(2) eq(mao(M, "Blue"), 5, "mao") daLoot(M, "Red", 1)
    local achou = false for _, o in ipairs(M.Player.Red.getHandObjects()) do achou = achou or o.getGUID() == g end eq(achou, true, "estava no topo")
end)

T("Peso Morto: cancela so habilidade disparada de item nao eterno ou monstro", function(M)
    local P = "e3aec6" item(M, "Blue", P, 2) item(M, "Red", "25bca0", 2) gira(M, "Red", "25bca0") gira(M, "Blue", P) resolve(M) M.passar(1)
    eq(pilha(M), 1, "a ativada continua") eq(pesado(M, "Blue", P), false, "voltou pronto") M.G.FS4.Stack.clearAll("Red") M.passar(2)
    item(M, "Red", ENXOFRE, 5) M.G.FS4.Stack.push({ type = "TRIGGER", ownerColor = "Red", title = "x", cardGuid = ENXOFRE, effect = { kind = "gainCoins", amount = 5 } })
    gira(M, "Blue", P) resolve(M) eq(pilha(M), 0, "cancelou")
end)

T("Peso Morto: nao sofre dano de combate no 1", function(M)
    por(M, 1, COMUM, 3) item(M, "Blue", "e3aec6", 2) daVida(M, "Blue", 5) luta(M, 1) ataca(M, 1) eq(vida(M, "Blue"), 5, "vida")
end)

T("Almas Ligadas: escolhe outro vivo para morrer; so a pena de morte e protegida", function(M)
    local A = "e99d5a" item(M, "Blue", A, 2) daMoedas(M, "Blue", 3) nMao(M, "Blue", 3)
    efeito(M, "Blue", { kind = "forceDiscardLoot", amount = 1 }) eq(escolha(M) ~= nil, true, "habilidade faz descartar") opta(M, "Descartar: ")
    mata(M, "Blue") eq(moedas(M, "Blue"), 3, "moedas") eq(D(M).pendingDeaths.Blue.discardedLoot, true, "sem descarte")
    eq(#mira(M).players, 2, "so os outros") aponta(M, "Green") M.passar(2) eq(vida(M, "Green"), 0, "morreu junto") eq(vida(M, "Red"), 2, "Vermelho")
end, TRES)

T("Protecao da pena de morte nao cria moeda para quem nao tinha", function(M)
    item(M, "Blue", "9dcf56", 5) daMoedas(M, "Blue", 0) mata(M, "Blue") eq(moedas(M, "Blue"), 0, "moedas")
end)

T("Senhor das Profundezas: cancela o ataque e da outro", function(M)
    por(M, 1, COMUM, 3) item(M, "Red", "eaca10", 2) luta(M, 1) local n = D(M).attacksRemaining ativa(M, "Red", "eaca10") eq(lutando(M), false, "cancelou") eq(D(M).attacksRemaining, n + 1, "ataque")
end)

T("Manto Sagrado: espera a morte, mesmo em outro turno; com ataque obrigatorio, encerra a vez", function(M)
    local H = "ee1a69" item(M, "Blue", H, 2) ativa(M, "Blue", H) aponta(M, "Red") vira(M) eq(pesado(M, "Blue", H), false, "recarregou") salva(M)
    D(M).mandatoryAttacksRemaining = 1 rolagem(M, "Red", 1) mata(M, "Red") M.passar(6)
    eq(D(M).pendingDeaths.Red, nil, "nao morreu") eq(D(M).activeColor, "Blue", "a vez acabou") eq(pilha(M), 0, "Pilha")
    mata(M, "Red") eq(D(M).pendingDeaths.Red ~= nil, true, "so uma vez")
end)

T("Berserk!: +1 ataque no inicio do turno e vida ao matar", function(M)
    item(M, "Red", "eeeffc", 2) vira(M) if topo(M) then resolve(M) end eq(D(M).attacksRemaining, 2, "ataques") por(M, 1, COMUM, 1) bate(M, 1, 1, "Red") M.passar(1) eq(vida(M, "Red"), 3, "vida")
end)

T("A Maldicao: topo de um baralho para o descarte no inicio; topo do descarte de volta ao baralho", function(M)
    local C = "f8399f" item(M, "Red", C, 2) local n = nDesc(M, "TREASURE") vira(M) eq(opcoes(M, "Red") >= 3, true, "baralhos")
    opta(M, "Tesouro", "Red") M.passar(2) eq(nDesc(M, "TREASURE"), n + 1, "descarte") eq(escolha(M, "Red"), nil, "uma vez")
    local d = M.G.FS4.TableAPI.getDiscardObject("TREASURE") local g = d.tag == "Deck" and d.getObjects()[1].guid or d.getGUID()
    ativa(M, "Red", C) opta(M, "Tesouro", "Red") M.passar(2) eq(nDesc(M, "TREASURE"), n, "saiu do descarte")
    local t = M.G.FS4.TableAPI.getDeckObject("TREASURE").getObjects() eq(t[1].guid == g or t[#t].guid == g, true, "na ponta do baralho")
    eq(M.G.FS4.TableAPI.isValid(M.obj(C)), true, "carta")
end)

T("O D6: rola de novo mesmo com outra coisa por cima, e recarrega no fim do turno", function(M)
    local D6 = "fc0b0f" item(M, "Blue", D6, 2) local r = rolagem(M, "Red", 1) M.G.FS4.Stack.push({ type = "TRIGGER", ownerColor = "Red", title = "x", effect = { kind = "reminder" } })
    gira(M, "Blue", D6) M.dado = 5 resolve(M) M.dado = nil eq(r.rollBase, 5, "novo dado") M.G.FS4.Stack.clearAll("Blue") vira(M) eq(pesado(M, "Blue", D6), false, "recarregou")
end)

-- ============================================================================
-- CASOS VIZINHOS
-- ============================================================================
T("Copia: Massa de Modelar como Fistula ganha os pontos nela mesma", function(M, FS4)
    eterno(M, "Red", "110acb") item(M, "Blue", MASSA, 5) D(M).copiedItems[MASSA] = "110acb" M.passar(1.5) daVida(M, "Blue", 5)
    fere(M, "Blue", 1) eq(pontos(M, MASSA), 1, "Massa") eq(pontos(M, "110acb"), 0, "a original nao")
end)

T("Copia: Massa de Modelar como Hipercoagulacao e Abismo da vida e ataque pelos proprios pontos", function(M)
    item(M, "Blue", MASSA, 5) D(M).copiedItems[MASSA] = "682df3" pontos(M, MASSA, 2) M.passar(2) eq(vida(M, "Blue"), 4, "vida")
    D(M).copiedItems[MASSA] = ABISMO M.passar(2) eq(ataque(M, "Blue"), 2, "ataque") eq(vida(M, "Blue"), 2, "vida volta")
end)

T("Glitch copiando item de vida: morrer e salvar nao estragam a vida depois", function(M, FS4)
    local G = "40d0f5" eterno(M, "Red", G) loja(M, 1, ALMOCO) loja(M, 2, ENXOFRE) vira(M) opta(M, FS4.CardsDB[ENXOFRE].nome, "Red") M.passar(1)
    vira(M) opta(M, FS4.CardsDB[ALMOCO].nome, "Red") M.passar(2) salva(M) eq(vida(M, "Red"), 3, "vida 3")
    mata(M, "Red") vira(M) M.passar(2) eq(vida(M, "Red"), 2, "voltou com 2") vira(M) eq(vida(M, "Red") >= 2, true, "vida normal")
end)

T("Clique duplo: girar, pagar e responder duas vezes vale uma", function(M, FS4)
    local I = "bbd0de" item(M, "Blue", I, 2) item(M, "Red", "815fce", 2) nMao(M, "Blue", 3) for _, c in ipairs({ "Blue", "Red" }) do daMoedas(M, c, 0) end
    paga(M, "Blue", I, 1) paga(M, "Blue", I, 1) FS4.CardEngine.pickChoice("Blue", 1) M.passar(0.1) FS4.CardEngine.pickChoice("Blue", 1) M.passar(1)
    eq(mao(M, "Blue"), 2, "um descarte") eq(pilha(M), 1, "uma habilidade") resolve(M) eq(moedas(M, "Blue"), 3, "3c")
    if escolha(M) then FS4.CardEngine.closeChoice("Blue") end
    gira(M, "Red", "815fce") gira(M, "Red", "815fce") eq(pilha(M), 1, "Barganha uma vez") resolve(M)
    opta(M, "Ganhar 1") FS4.CardEngine.pickChoice("Blue", 1) M.passar(0.5) eq(moedas(M, "Blue"), 4, "1 moeda") eq(moedas(M, "Red"), 2, "Vermelho")
end)

T("Barganha de Keeper: quem saiu da mesa nao trava e nao conta", function(M)
    local B = "815fce" item(M, "Blue", B, 2) for _, c in ipairs(TRES) do daMoedas(M, c, 0) end ativa(M, "Blue", B)
    opta(M, "Ganhar 1", "Red") M.Player.Green.seated = false M.passar(2) eq(preso(M), false, "livre")
    eq(moedas(M, "Blue"), 2, "Azul") eq(moedas(M, "Green"), 0, "Verde")
end, TRES)

T("Salvar e carregar no meio: Dado Marcador, Livro da Virtude e protecao do Coracao Mordido", function(M)
    eterno(M, "Blue", "852559") item(M, "Red", ALMOCO, 5) loja(M, 1, ENXOFRE) ativa(M, "Blue", "852559") opta(M, "Almo") salva(M)
    opta(M, M.G.FS4.CardsDB[ENXOFRE].nome, "Red") M.passar(2) eq(dono(M, ENXOFRE), "Red", "roubou")
    item(M, "Green", "4bc7d9", 2) ativa(M, "Green", "4bc7d9") aponta(M, "Red", "Green") salva(M) fere(M, "Red", 1) eq(vida(M, "Red"), 2, "prevenido")
end, TRES)

T("Almas Ligadas: o morto nao e alvo, e a janela nao abre se ninguem mais esta vivo", function(M)
    item(M, "Blue", "e99d5a", 2) mata(M, "Red") mata(M, "Blue") M.passar(1) eq(mira(M), nil, "sem alvo")
end)

T("Vida 1: morrer de novo logo no comeco do turno seguinte nao revive ninguem", function(M)
    pers(M, "Blue", "79c546") mata(M, "Blue") M.G.FS4.TurnEngine.passTurn("Blue", true)
    for _ = 1, 60 do if D(M).activeColor == "Red" and vida(M, "Blue") > 0 then break end M.passar(0.1) end
    M.passar(0.5) eq(D(M).activeColor, "Red", "vez") fere(M, "Blue", 20) eq(vida(M, "Blue"), 0, "morreu") M.passar(3) eq(vida(M, "Blue"), 0, "continua morto")
    M.G.FS4.TurnEngine.passTurn("Red", true) M.passar(6) eq(vida(M, "Blue"), 1, "volta com 1")
end)

T("Vire e Manto: protegido nao vira nem descarta a mao", function(M)
    pers(M, "Blue", "b9fe1b") item(M, "Blue", "f37e11", 2) nMao(M, "Blue", 2) D(M).mantleProtect.Blue = true
    mata(M, "Blue") M.passar(4) eq(virada(M, "b9fe1b"), false, "nao virou") eq(mao(M, "Blue") >= 2, true, "mao")
end)

T("Rolagem Classica: numa rolagem de ataque, a luta usa o resultado escolhido", function(M)
    local R = "5778db" por(M, 1, COMUM, 3) item(M, "Blue", R, 2) luta(M, 1) M.dado = 1 M.G.FS4.Combat.rollAttackDie("Blue") M.passar(0.3)
    gira(M, "Blue", R) M.dado = { 2, 6 } resolve(M) M.dado = nil opta(M, "Usar 6", "Red") resolve(M) M.passar(1) eq(hp(M, 1), 2, "acertou")
end)

print(ok .. " ok, " .. falhas .. " falhas")
if falhas > 0 then error(falhas .. " teste(s) falharam", 0) end
