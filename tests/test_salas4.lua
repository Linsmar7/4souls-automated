-- Etapa 4 do plano: Salas e cinco Maldicoes, no save compilado com os contadores reais. O texto da carta e a regra.
--   python tests/run_real.py test_salas4.lua [parte do nome]
local LASER, TAXA, VERMELHOS, PESO = "1d3d23", "37ced0", "45657e", "8064c8"
local IGUAL, DIVINA, OLHO, GUS = "9231a8", "ca240a", "6b1bc9", "6f4e00"
local NEUTRA = "1daf45" -- Bencao do Saque: nao mexe com nada destes testes
local FADIGA, IMPULSO, LUXURIA, SEMALMAS, MAOZINHAS, CACA = "811653", "1eb7e5", "00df77", "6fd940", "b00de2", "abc178"
local COMUM, COMUM2, GAPER, COM_ALMA, COM_ALMA2 = "f198c7", "c8a342", "fa258e", "a0bbdd", "91d04a"
local ATIVO1, ATIVO2, SACO = "004a9d", "33bd1b", "120f83"
local ok, falhas = 0, 0

local function T(nome, f, jogadores)
    if FILTRO and not nome:find(FILTRO, 1, true) then return end
    local M = MESA.nova({ jogadores = jogadores })
    M.comecar("Blue")
    local certo, e = pcall(f, M, M.G.FS4, M.G.FS4.State)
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
local function daMoedas(M, c, v) M.contador(c, "Moedas").call("FS4_alterarMoedas", { delta = v - moedas(M, c) }) M.passar(0.3) eq(moedas(M, c), v, "preparo das moedas") end
local function mao(M, c) return #M.Player[c].getHandObjects() end
local function info(M, s) return M.G.FS4.Combat.getMonsterInfo(s) end
local function hp(M, s) return info(M, s).vida end
local function limpaPilha(M) M.G.FS4.Stack.clearAll("Blue") end
local function por(M, s, guid, vidaM) M.porMonstro(s, guid) M.passar(2.5) eq(info(M, s).guid, guid, "preparo do slot " .. s) if vidaM then info(M, s).counter.call("setValue", vidaM) M.passar(0.2) end end
local function sala(M, guid)
    D(M).roomsEnabled = true
    local p = M.G.FS4.Config.DECKS.ROOM.slotPos
    M.trazer(guid, { p.x, 2.2, p.z }, 180) M.passar(2)
end
-- Tira a Sala de jogo e poe outra, como a troca do fim do turno faz
local function trocaSala(M, guid)
    local antiga = M.G.FS4.Rooms.getActiveRoomCard()
    if antiga then M.G.FS4.TableAPI.discardCard(antiga, "ROOM", false) M.passar(1.5) end
    sala(M, guid)
end
local function luta(M, s, c) M.G.FS4.Combat.startAttack(s or 1, c or "Blue") end
local function lutando(M) return M.G.FS4.Combat.isActive() end
local function topo(M) return M.G.FS4.Stack.peek() end
local function resolve(M, n) local t = topo(M) if not t then error("Pilha vazia", 2) end if n then t.rollBase, t.rollMod = n, 0 end M.G.FS4.Stack.resolveTop("Blue") M.passar(0.3) end
local function rola(M, n) M.dado = n M.G.FS4.Combat.rollAttackDie("Blue") M.dado = nil end
local function salva(M) M.G.onSave() M.G.FS4.State.deserialize(M.G.JSON.decode(M.G.JSON.encode(M.G.FS4.State.serialize()))) end
local function vira(M) M.G.FS4_UI_EndTurn(M.Player[D(M).activeColor]) M.passar(6) end
local function mata(M, s, cor) M.G.FS4.Combat.hitMonster({ slotId = s, amount = 99, color = cor or "Blue", source = "teste", name = "alvo", triggers = true }) end
local function almas(M, c) return M.G.FS4.TableAPI.countPlayerSouls(c) end
local function daAlma(M, c, guid, i) local p = M.G.PONTOS[c][i or 17] M.trazer(guid, { p[1], 1.9, p[3] }, 180) M.passar(1) end
local function escolha(M, c) return D(M).pendingChoices[c or "Blue"] end
local function opta(M, texto, c) c = c or "Blue"
    for _ = 1, 12 do
        local e = escolha(M, c) or error("sem janela para " .. c, 2)
        for i, o in ipairs(e.choices) do if o.label:find(texto, 1, true) then M.G.FS4.CardEngine.pickChoice(c, i) M.passar(0.8) return end end
        if e.choices[#e.choices].kind ~= "choicePage" then break end
        M.G.FS4.CardEngine.pickChoice(c, #e.choices)
    end
    error("sem opcao '" .. texto .. "'", 2) end
local function noTopo(M, g) M.trazer(g, { 60, 2, 60 }) M.passar(1) M.G.FS4.TableAPI.putInDeck(M.obj(g), "MONSTER", false) M.passar(1) end
local function atacaTopo(M, s) M.G.FS4.Combat.attackTopDeck("Blue", s or 2) M.passar(4) end
local function deitado(M, g, c) local d = math.abs((M.obj(g).getRotation().y - M.G.FS4.Config.COLOR_INFO[c].rotY) % 360) if d > 180 then d = 360 - d end return d > 55 end
local function deita(M, c, ...) for _, g in ipairs({ ... }) do M.obj(g).setRotation({ 0, M.G.FS4.Config.COLOR_INFO[c].rotY + 90, 0 }) end M.passar(0.5) end
local function temNaMesa(M, c, g) return M.G.FS4.CardEngine.hasBoardGuid(c, g) end
local function daMaldicao(M, c, g) local p = M.G.PONTOS[c][15] M.trazer(g, { p[1], 1.9, p[3] }, M.G.FS4.Config.COLOR_INFO[c].rotY) M.passar(1) eq(temNaMesa(M, c, g), true, "preparo da Maldicao") end
local function preso(M, c) return (M.G.FS4.TurnEngine.checkMandatoryAttackBlock(c or "Blue")) end
local function efeito(M, c, e) M.G.FS4.CardEngine.executeEffect(e, c, "teste") M.passar(1.5) end
local function daMao(M, c, n) while mao(M, c) < n do M.G.FS4.TableAPI.findFreeItemSlot(c) M.G.FS4.TableAPI.getDeckObject("LOOT").deal(1, c) M.passar(0.3) end end

-- Olho a Laser! ---------------------------------------------------------------------------------------
T("Olho a Laser: ganhar loot da 1 de dano, uma vez por ganho e nao por carta", function(M, FS4)
    sala(M, LASER) daVida(M, "Blue", 5) daVida(M, "Red", 5)
    efeito(M, "Blue", { kind = "drawLoot", amount = 3 }) eq(vida(M, "Blue"), 4, "3 cartas de uma vez") eq(vida(M, "Red"), 5, "o outro")
    efeito(M, "Red", { kind = "drawLoot", amount = 1 }) eq(vida(M, "Red"), 4, "fora do turno tambem") eq(vida(M, "Blue"), 4, "Blue")
end)
T("Olho a Laser: vale para o loot do inicio do turno", function(M) sala(M, LASER) vira(M) eq(D(M).activeColor, "Red", "vez") eq(vida(M, "Red"), 1, "Red") eq(D(M).phase, "ACAO", "turno aberto") end)
T("Olho a Laser: receber ou roubar loot nao e ganhar loot", function(M, FS4)
    daMao(M, "Red", 2) sala(M, LASER) efeito(M, "Red", { kind = "stealRandomLoot", amount = 1, casterColor = "Blue" }) eq(vida(M, "Blue"), 2, "Blue")
end)
T("Olho a Laser: some com a Sala; morto nao sofre de novo", function(M, FS4)
    sala(M, LASER) trocaSala(M, NEUTRA) efeito(M, "Blue", { kind = "drawLoot", amount = 1 }) eq(vida(M, "Blue"), 2, "sem a Sala")
    trocaSala(M, LASER) daVida(M, "Red", 0) D(M).pendingDeaths = {} efeito(M, "Red", { kind = "drawLoot", amount = 1 }) eq(vida(M, "Red"), 0, "morto") eq(D(M).pendingDeaths.Red, nil, "nao morre duas vezes")
end)
T("Olho a Laser: morrer no loot do inicio do turno nao trava a mesa", function(M)
    sala(M, LASER) daVida(M, "Red", 1) M.contador("Red", "Vida").call("setValue", 1) D(M).lifeBonusByColor = {} vira(M) eq(D(M).phase == "INICIO", false, "turno parado")
end)
T("Olho a Laser com Artes Sombrias: morrer da 1 loot e nao mata de novo", function(M)
    M.darItem("Red", 4, "2136ad") M.passar(1) sala(M, LASER) local h = mao(M, "Red") daVida(M, "Red", 1) efeito(M, "Red", { kind = "drawLoot", amount = 1 }) M.passar(2) eq(mao(M, "Red"), h + 2, "um do efeito e um da morte") eq(vida(M, "Red"), 0, "vida")
end)
T("Olho a Laser: a mao inicial da partida nao conta", function(M, FS4) sala(M, LASER) D(M).turnNumber = 0 FS4.TableAPI.drawLootToPlayer("Red", 3, nil, true) M.passar(2) eq(vida(M, "Red"), 2, "Red") end)

-- Taxa para os Grandiosos --------------------------------------------------------------------------------
T("Taxa: quem tem mais almas paga 2c a cada outro jogador para atacar", function(M)
    por(M, 1, COMUM) sala(M, TAXA) daAlma(M, "Blue", COM_ALMA) daMoedas(M, "Blue", 5) daMoedas(M, "Red", 0) daMoedas(M, "Green", 1) luta(M)
    eq(lutando(M), true, "atacou") eq(moedas(M, "Blue"), 1, "Blue") eq(moedas(M, "Red"), 2, "Red") eq(moedas(M, "Green"), 3, "Green")
end, TRES)
T("Taxa: empatado com mais almas tambem paga; quem tem menos nao", function(M, FS4)
    por(M, 1, COMUM) sala(M, TAXA) daAlma(M, "Blue", COM_ALMA) daAlma(M, "Red", COM_ALMA2) daMoedas(M, "Blue", 5) luta(M) eq(moedas(M, "Blue"), 3, "empate")
    FS4.Combat.endCombat("x", true) daAlma(M, "Red", GAPER, 18) daMoedas(M, "Blue", 5) luta(M) eq(moedas(M, "Blue"), 5, "menos almas") eq(lutando(M), true, "atacou")
end)
T("Taxa: sem nenhuma alma em jogo ninguem paga", function(M) por(M, 1, COMUM) sala(M, TAXA) daMoedas(M, "Blue", 5) luta(M) eq(moedas(M, "Blue"), 5, "Blue") eq(lutando(M), true, "atacou") end)
T("Taxa: sem moedas para todos nao ataca, nada e gasto e nao fica preso no turno", function(M, FS4)
    por(M, 1, COMUM) sala(M, TAXA) daAlma(M, "Blue", COM_ALMA) daMaldicao(M, "Blue", LUXURIA) daMoedas(M, "Blue", 3) luta(M)
    eq(lutando(M), false, "slot") eq(moedas(M, "Blue"), 3, "Blue") eq(D(M).attacksRemaining, 1, "ataque") atacaTopo(M) eq(lutando(M), false, "topo") eq(moedas(M, "Blue"), 3, "topo sem gastar")
    eq(preso(M), false, "Luxuria de Sangue: 'se possivel'") daMoedas(M, "Blue", 4) eq(preso(M), true, "com moedas volta a dever") luta(M) eq(lutando(M), true, "com 4c") eq(moedas(M, "Blue"), 0, "pagou")
end, TRES)
T("Taxa: atacar o topo paga uma vez so", function(M) noTopo(M, COMUM) sala(M, TAXA) daAlma(M, "Blue", COM_ALMA) daMoedas(M, "Blue", 6) atacaTopo(M) eq(lutando(M), true, "luta") eq(moedas(M, "Blue"), 4, "Blue") end)
T("Taxa: atacar um item (Saco de Pancadas) tambem paga", function(M, FS4) M.darItem("Red", 4, SACO) M.passar(1) sala(M, TAXA) daAlma(M, "Blue", COM_ALMA) daMoedas(M, "Blue", 6) FS4.Combat.startItemAttack(SACO, "Blue") eq(lutando(M), true, "luta") eq(moedas(M, "Blue"), 4, "Blue") end)
T("Taxa: some com a Sala", function(M) por(M, 1, COMUM) sala(M, TAXA) daAlma(M, "Blue", COM_ALMA) trocaSala(M, NEUTRA) daMoedas(M, "Blue", 5) luta(M) eq(moedas(M, "Blue"), 5, "Blue") end)

-- Campeoes Vermelhos ---------------------------------------------------------------------------------------
T("Campeoes Vermelhos: +1 nos monstros em jogo e nos que chegam depois", function(M)
    por(M, 1, COMUM) por(M, 2, COMUM2) local a, b = hp(M, 1), hp(M, 2) sala(M, VERMELHOS) eq(hp(M, 1), a + 1, "slot 1") eq(hp(M, 2), b + 1, "slot 2")
    por(M, 2, GAPER) eq(hp(M, 2), M.G.MONSTROS[GAPER].vida + 1, "chegou depois") M.passar(5) eq(hp(M, 2), M.G.MONSTROS[GAPER].vida + 1, "nao soma de novo") eq(hp(M, 1), a + 1, "slot 1 parado")
end)
T("Campeoes Vermelhos: a cura do fim do turno vai ate o novo maximo", function(M, FS4)
    por(M, 1, GAPER) local v = hp(M, 1) sala(M, VERMELHOS) FS4.Combat.hitMonster({ slotId = 1, amount = 1, color = "Blue", source = "x", name = "x" }) eq(hp(M, 1), v, "ferido") vira(M) eq(hp(M, 1), v + 1, "curado")
end)
T("Campeoes Vermelhos: sai a Sala, sai a vida extra; ferido nao perde alem do coracao vazio", function(M, FS4)
    por(M, 1, GAPER) por(M, 2, GAPER == COMUM2 and COMUM or COMUM2) local v, w = hp(M, 1), hp(M, 2) sala(M, VERMELHOS)
    FS4.Combat.hitMonster({ slotId = 1, amount = 1, color = "Blue", source = "x", name = "x" }) trocaSala(M, NEUTRA) eq(hp(M, 1), v, "ferido fica") eq(hp(M, 2), w, "cheio volta") M.passar(4) eq(hp(M, 1), v, "estavel")
end)
T("Campeoes Vermelhos: Sala trocada pelo botao e Sala coberta", function(M, FS4)
    por(M, 1, GAPER) local v = hp(M, 1) sala(M, VERMELHOS) eq(hp(M, 1), v + 1, "entrou") sala(M, NEUTRA) eq(FS4.Rooms.getActiveRoomName(), M.G.FS4.CardsDB[NEUTRA].nome, "em cima") eq(hp(M, 1), v, "coberta") eq(FS4.Rooms.getRewardMultiplier(), 2, "vale a de cima")
end)
T("Campeoes Vermelhos: luta, salvar e carregar", function(M, FS4)
    por(M, 1, GAPER) local v = hp(M, 1) luta(M) sala(M, VERMELHOS) eq(D(M).combat.monsterHP, v + 1, "luta acompanha") salva(M) M.passar(3) eq(hp(M, 1), v + 1, "depois de carregar") trocaSala(M, NEUTRA) eq(D(M).combat.monsterHP, v, "luta sem a Sala")
end)
T("Campeoes Vermelhos: levantar a carta para ler nao mexe na vida", function(M, FS4)
    por(M, 1, GAPER) local v = hp(M, 1) sala(M, VERMELHOS) FS4.Combat.hitMonster({ slotId = 1, amount = 1, color = "Blue", source = "x", name = "x" })
    local o = M.obj(VERMELHOS) local p = o.getPosition() o.held_by_color = "Red" o.setPosition({ 60, 6, 60 }) M.passar(3) eq(hp(M, 1), v, "na mao") o.held_by_color = nil o.setPosition({ p.x, p.y, p.z }) M.passar(3) eq(hp(M, 1), v, "devolvida")
end)
T("Campeoes Vermelhos: monstro ainda morre e o slot e reposto", function(M) por(M, 1, COMUM) sala(M, VERMELHOS) mata(M, 1) M.passar(6) eq(info(M, 1).ocupado, true, "slot") eq(hp(M, 1) == 0, false, "vivo") end)

-- Peso Pesado e Maldicao da Fadiga ------------------------------------------------------------------------------
local function doisItens(M, c) M.darItem(c, 4, ATIVO1) M.darItem(c, 5, ATIVO2) M.passar(1.5) deita(M, c, ATIVO1, ATIVO2) end
local function personagem(M, c) for i = 1, 1 do local p = M.G.PONTOS[c][1] return M.G.FS4.TableAPI.getTopCardAt({ x = p[1], y = p[2], z = p[3] }, 1.35) end end
T("Peso Pesado: quem tem mais itens recarrega so um, o que escolher", function(M, FS4)
    sala(M, PESO) doisItens(M, "Red") vira(M) eq(D(M).activeColor, "Red", "vez") eq(deitado(M, ATIVO1, "Red") and deitado(M, ATIVO2, "Red"), true, "espera a escolha") eq(D(M).phase, "ACAO", "turno abriu")
    salva(M) opta(M, FS4.CardsDB[ATIVO2].nome, "Red") M.passar(1) eq(deitado(M, ATIVO2, "Red"), false, "escolhido") eq(deitado(M, ATIVO1, "Red"), true, "o outro") eq(escolha(M, "Red"), nil, "uma vez so")
end)
T("Peso Pesado: empatado tambem; quem tem menos itens recarrega tudo", function(M)
    sala(M, PESO) doisItens(M, "Red") M.darItem("Blue", 4, "79568f") M.darItem("Blue", 5, "e0d2d6") M.passar(1) vira(M) eq(escolha(M, "Red") ~= nil, true, "empate") M.G.FS4.CardEngine.closeChoice("Red") M.passar(1)
    eq((deitado(M, ATIVO1, "Red") and 1 or 0) + (deitado(M, ATIVO2, "Red") and 1 or 0), 1, "X recarrega um")
end)
T("Peso Pesado: com menos itens que outro, recarrega tudo", function(M)
    sala(M, PESO) doisItens(M, "Red") for i, g in ipairs({ "79568f", "e0d2d6", "f6cf06" }) do M.darItem("Blue", 3 + i, g) end M.passar(1) vira(M) eq(escolha(M, "Red"), nil, "janela") eq(deitado(M, ATIVO1, "Red") or deitado(M, ATIVO2, "Red"), false, "recarregou tudo")
end)
T("Peso Pesado: janela velha nao recarrega no turno de outro", function(M)
    sala(M, PESO) doisItens(M, "Red") vira(M) eq(escolha(M, "Red") ~= nil, true, "janela") vira(M) opta(M, "Recarregar", "Red") eq(deitado(M, ATIVO1, "Red") and deitado(M, ATIVO2, "Red"), true, "continuam virados")
end)
T("Maldicao da Fadiga: recarrega so um item, a escolha do jogador", function(M, FS4)
    daMaldicao(M, "Red", FADIGA) doisItens(M, "Red") vira(M) opta(M, FS4.CardsDB[ATIVO2].nome, "Red") M.passar(1) eq(deitado(M, ATIVO2, "Red"), false, "escolhido") eq(deitado(M, ATIVO1, "Red"), true, "o outro")
end)
T("Maldicao da Fadiga: item em pe ou Maldicao em slot de item nao gasta a recarga", function(M)
    M.darItem("Red", 4, "79568f") M.darItem("Red", 5, FADIGA) M.darItem("Red", 6, ATIVO1) M.passar(1) deita(M, "Red", ATIVO1) vira(M) eq(escolha(M, "Red"), nil, "um virado so, sem janela") eq(deitado(M, ATIVO1, "Red"), false, "recarregou")
end)
T("Peso Pesado e Fadiga juntos: ainda e um item so", function(M) sala(M, PESO) daMaldicao(M, "Red", FADIGA) doisItens(M, "Red") vira(M) opta(M, "Recarregar", "Red") eq(escolha(M, "Red"), nil, "segunda janela") end)

-- Igualdade ----------------------------------------------------------------------------------------------------
T("Igualdade: cada jogador ganha a quantia, sem laco", function(M)
    sala(M, IGUAL) for _, c in ipairs(TRES) do daMoedas(M, c, 0) end efeito(M, "Red", { kind = "gainCoins", amount = 3 }) for _, c in ipairs(TRES) do eq(moedas(M, c), 3, c) end
end, TRES)
T("Igualdade: vale para recompensa de monstro", function(M) por(M, 1, GAPER, 1) sala(M, IGUAL) daMoedas(M, "Blue", 0) daMoedas(M, "Red", 0) mata(M, 1) M.passar(4) eq(moedas(M, "Blue"), 3, "Blue") eq(moedas(M, "Red"), 3, "Red") end)
T("Igualdade: roubar, perder e receber pagamento nao sao ganhar", function(M)
    sala(M, IGUAL) for _, c in ipairs(TRES) do daMoedas(M, c, 5) end efeito(M, "Red", { kind = "stealCoins", amount = 2, casterColor = "Blue" }) eq(moedas(M, "Blue"), 7, "Blue") eq(moedas(M, "Red"), 3, "Red") eq(moedas(M, "Green"), 5, "Green")
    efeito(M, "Red", { kind = "loseCoins", amount = 1 }) eq(moedas(M, "Red"), 2, "perdeu") eq(moedas(M, "Green"), 5, "Green parado")
end, TRES)
T("Igualdade: some com a Sala", function(M) sala(M, IGUAL) trocaSala(M, NEUTRA) daMoedas(M, "Blue", 0) daMoedas(M, "Red", 0) efeito(M, "Red", { kind = "gainCoins", amount = 3 }) eq(moedas(M, "Blue"), 0, "Blue") eq(moedas(M, "Red"), 3, "Red") end)
T("Igualdade com Moeda Falsificada e Ficha de Poker: cada um usa a propria carta, uma vez", function(M, FS4)
    local falsa, ficha for g, e in M.G.pairs(FS4.CardsDB) do for _, ef in ipairs(e.efeitos or {}) do if ef.kind == "counterfeitPenny" then falsa = g elseif ef.kind == "pokerChip" then ficha = g end end end
    M.darItem("Red", 4, falsa) M.darItem("Green", 4, ficha) M.passar(3) limpaPilha(M) sala(M, IGUAL) for _, c in ipairs(TRES) do daMoedas(M, c, 0) end D(M).coinGainCountThisTurn = {}
    efeito(M, "Blue", { kind = "gainCoins", amount = 3 }) eq(moedas(M, "Blue"), 3, "Blue") eq(moedas(M, "Red"), 4, "Red +1") eq(moedas(M, "Green"), 0, "Green espera o dado") resolve(M, 5) eq(moedas(M, "Green"), 6, "Green dobrou") eq(moedas(M, "Blue"), 3, "Blue nao ganha de novo")
end, TRES)

-- Intervencao Divina ---------------------------------------------------------------------------------------------
T("Intervencao Divina: depois de a carta ir para o slot, pode cancelar", function(M, FS4)
    noTopo(M, COMUM) por(M, 1, COMUM2) sala(M, DIVINA) atacaTopo(M) eq(info(M, 2).guid, COMUM, "no slot") eq(lutando(M), false, "espera a escolha") eq(#escolha(M).choices, 2, "opcoes")
    salva(M) opta(M, "Cancelar") eq(lutando(M), false, "cancelado") eq(info(M, 2).guid, COMUM, "monstro fica") eq(D(M).attacksRemaining, 0, "ataque usado") eq(D(M).phase, "ACAO", "fase") eq(D(M).attacksDeclaredThisTurn, 1, "conta como ataque")
end)
T("Intervencao Divina: manter comeca a luta; fechar no X tambem", function(M, FS4)
    noTopo(M, COMUM) sala(M, DIVINA) atacaTopo(M) opta(M, "Atacar") eq(lutando(M), true, "luta") eq(D(M).combat.monsterGuid, COMUM, "alvo") eq(D(M).attacksRemaining, 0, "gastou um")
    FS4.Combat.endCombat("x", true) noTopo(M, COMUM2) D(M).attacksRemaining = 1 atacaTopo(M) FS4.CardEngine.closeChoice("Blue") M.passar(1) eq(D(M).combat.monsterGuid, COMUM2, "X = atacar")
end)
T("Intervencao Divina: atacar um slot nao pergunta; com a janela aberta nao ataca outro", function(M, FS4)
    por(M, 1, COMUM2) noTopo(M, COMUM) sala(M, DIVINA) atacaTopo(M) luta(M, 1) eq(lutando(M), false, "espera a resposta") opta(M, "Cancelar") D(M).attacksRemaining = 1 luta(M, 1) eq(lutando(M), true, "direto") eq(escolha(M), nil, "sem janela")
end)
T("Intervencao Divina: janela do turno passado nao vale", function(M) noTopo(M, COMUM) sala(M, DIVINA) atacaTopo(M) eq(escolha(M) ~= nil, true, "janela") vira(M) opta(M, "Atacar") eq(lutando(M), false, "turno de outro") end)
T("Intervencao Divina: o monstro sai do slot antes da resposta", function(M) noTopo(M, COMUM) sala(M, DIVINA) atacaTopo(M) por(M, 2, COMUM2) opta(M, "Atacar") eq(lutando(M), false, "nao ataca outro") eq(D(M).attacksRemaining, 0, "usado") end)

-- Bencao do Olho Interior ------------------------------------------------------------------------------------------
T("Bencao do Olho Interior: olha 3 cartas ANTES de escolher o alvo, e pode mudar a ordem", function(M, FS4)
    por(M, 1, COMUM2) noTopo(M, COMUM) sala(M, OLHO) luta(M, 1) eq(lutando(M), false, "ainda nao escolheu o alvo") eq(#D(M).looks.Blue.cards, 3, "cartas") eq(D(M).looks.Blue.cards[1].guid, COMUM, "topo") eq(D(M).attacksRemaining, 1, "ataque inteiro")
    local segunda = D(M).looks.Blue.cards[2].guid FS4.DeckLook.move("Blue", 1, 1) FS4.DeckLook.confirm("Blue") M.passar(4) eq(FS4.DeckLook.deckOrder("MONSTER")[segunda], 1, "nova ordem") eq(preso(M), true, "ataque ja declarado")
    luta(M, 1) eq(lutando(M), true, "agora ataca") eq(D(M).looks.Blue, nil, "olha uma vez por ataque") eq(D(M).attacksRemaining, 0, "gastou um")
end)
T("Bencao do Olho Interior: vale para o topo do baralho, com a ordem nova", function(M, FS4)
    noTopo(M, COMUM2) noTopo(M, COMUM) sala(M, OLHO) atacaTopo(M) eq(lutando(M), false, "olhando") FS4.DeckLook.move("Blue", 1, 1) FS4.DeckLook.confirm("Blue") M.passar(4) salva(M) atacaTopo(M) eq(info(M, 2).guid, COMUM2, "veio a que ficou no topo") eq(lutando(M), true, "luta")
end)
T("Bencao do Olho Interior: cada ataque olha de novo", function(M, FS4)
    por(M, 1, COMUM2) sala(M, OLHO) luta(M, 1) FS4.DeckLook.confirm("Blue") M.passar(3) luta(M, 1) FS4.Combat.endCombat("x", true) D(M).attacksRemaining = 1 luta(M, 1) eq(D(M).looks.Blue ~= nil, true, "segundo ataque") FS4.DeckLook.confirm("Blue") M.passar(3)
end)

-- Gus ------------------------------------------------------------------------------------------------------------------
local function atacaGus(M, dados) -- dados[cor] = resultado da rolagem para entrar
    M.G.FS4.Combat.startItemAttack(GUS, "Blue") M.passar(0.2) eq(lutando(M), true, "ataque declarado")
    for _ = 1, 5 do local t = topo(M) if not t then break end eq(t.fightRoll, "join", "rolagem para entrar") resolve(M, dados[t.ownerColor]) end
end
T("Gus: ataque pelo clique direito, 9 de vida, dado 3+, ataque 1, sem botoes na carta", function(M, FS4)
    sala(M, GUS) FS4.CardButtons.refreshAll() M.passar(1) eq(#M.obj(GUS)._d.botoes, 0, "botoes") eq(M.clicarMenu(M.obj(GUS), "Atacar", "Blue"), true, "menu") eq(lutando(M), true, "luta")
    local c = D(M).combat eq(c.monsterHP, 9, "vida") local d, a = FS4.Combat.getShownStats(c) eq(d, 3, "dado") eq(a, 1, "ataque") eq(D(M).attacksRemaining, 0, "gastou o ataque")
end)
T("Gus: cada nao ativo rola na ordem de turno; 4-6 entra, 1-3 nao", function(M, FS4)
    sala(M, GUS) FS4.Combat.startItemAttack(GUS, "Blue") eq(FS4.Stack.count(), 3, "rolagens") eq(topo(M).ownerColor, "Red", "primeiro") rola(M, 5) eq(FS4.Stack.count(), 3, "o ativo espera")
    resolve(M, 4) eq(topo(M).ownerColor, "Green", "segundo") salva(M) resolve(M, 3) resolve(M, 6) local h = D(M).combat.helpers eq(#h, 2, "entraram") eq(h[1] .. h[2], "RedYellow", "quem")
end, QUATRO)
T("Gus: depois de cada jogada do ativo, cada um que entrou ataca com o proprio ataque", function(M, FS4)
    sala(M, GUS) M.contador("Red", "Ataque").setVar("val", 2) M.passar(0.5) atacaGus(M, { Red = 5, Green = 4 }) rola(M, 3) eq(topo(M).ownerColor, "Blue", "ativo primeiro") resolve(M) eq(D(M).combat.monsterHP, 8, "ativo tirou 1")
    eq(topo(M).ownerColor, "Red", "depois Red") eq(topo(M).fightRoll, "helper", "jogada extra") resolve(M, 3) eq(D(M).combat.monsterHP, 6, "Red tirou 2") eq(topo(M).ownerColor, "Green", "depois Green") salva(M) resolve(M, 2) eq(D(M).combat.monsterHP, 6, "errou") eq(vida(M, "Green"), 1, "quem errou sofre") eq(vida(M, "Blue"), 2, "o ativo nao")
    eq(FS4.Stack.count(), 0, "rodada acabou") rola(M, 3) eq(topo(M).ownerColor, "Blue", "nova rodada") eq(D(M).attackRollsThisTurn, 1, "conta so as do ativo")
end, TRES)
T("Gus: a espadinha de quem ataca junto mostra o dano usado", function(M, FS4)
    sala(M, GUS) M.darItem("Red", 4, "d50cd2") M.passar(3) limpaPilha(M) atacaGus(M, { Red = 5 }) rola(M, 3) resolve(M) FS4.HUD.refreshAll() M.passar(1) local espada, antes = tonumber(M.mostra("Red", "Ataque")), D(M).combat.monsterHP resolve(M, 4) eq(antes - D(M).combat.monsterHP, espada, "dano")
end)
T("Gus: quem ataca junto pode morrer sem acabar o ataque, e morto nao rola mais", function(M, FS4)
    sala(M, GUS) daVida(M, "Red", 1) atacaGus(M, { Red = 6 }) rola(M, 6) resolve(M) resolve(M, 1) M.passar(1) eq(vida(M, "Red"), 0, "Red morreu") eq(lutando(M), true, "a luta segue") rola(M, 6) resolve(M) eq(FS4.Stack.count(), 0, "morto nao rola")
end)
T("Gus: se o jogador ativo morrer, ninguem mais rola", function(M, FS4) sala(M, GUS) daVida(M, "Blue", 1) atacaGus(M, { Red = 6 }) rola(M, 1) resolve(M) M.passar(1) eq(lutando(M), false, "acabou") eq(FS4.Stack.count(), 0, "Pilha") end)
T("Gus: morto, cada jogador ganha 1 tesouro, o ativo ganha a alma e entra outra Sala", function(M, FS4)
    sala(M, GUS) D(M).itemDamage[GUS] = 8 atacaGus(M, { Red = 5, Green = 1 }) rola(M, 1) resolve(M) eq(topo(M).ownerColor, "Red", "Red ataca") resolve(M, 6) M.passar(8)
    for _, c in ipairs(TRES) do eq(#FS4.Combat.getDestroyableItems(c), 1, "tesouro " .. c) end eq(almas(M, "Red"), 0, "quem matou") eq(almas(M, "Blue"), 1, "alma do ativo") eq(lutando(M), false, "luta") eq(FS4.Stack.count(), 0, "Pilha")
    local nova = FS4.Rooms.getActiveRoomGuid() eq(nova ~= nil and nova ~= GUS, true, "Sala nova") eq(D(M).monsterDiedThisTurn, false, "Gus nao e monstro")
end, TRES)
T("Gus: o ativo nao pode ganhar almas, a carta vai para o descarte de Salas", function(M, FS4)
    daMaldicao(M, "Blue", SEMALMAS) sala(M, GUS) D(M).itemDamage[GUS] = 8 atacaGus(M, { Red = 1 }) rola(M, 6) resolve(M) M.passar(8) eq(almas(M, "Blue"), 0, "alma") eq(FS4.Rooms.getActiveRoomGuid() ~= GUS, true, "saiu do lugar") eq(FS4.TableAPI.withCard(GUS, "ROOM", function() end), true, "no descarte")
end)
T("Gus: Sala trocada ou coberta no meio da luta encerra o ataque", function(M, FS4)
    sala(M, GUS) atacaGus(M, { Red = 6 }) rola(M, 6) resolve(M) eq(FS4.Stack.count(), 1, "Red rolando") sala(M, NEUTRA) eq(lutando(M), false, "coberta") eq(FS4.Stack.count(), 0, "rolagem some")
end)
T("Gus: fugir da luta limpa as rolagens; dano volta no turno seguinte", function(M, FS4)
    sala(M, GUS) atacaGus(M, { Red = 6 }) rola(M, 6) resolve(M) FS4.Combat.endCombat("fuga") eq(FS4.Stack.count(), 0, "Pilha") D(M).attacksRemaining = 1 FS4.Combat.startItemAttack(GUS, "Blue") eq(D(M).combat.monsterHP, 8, "ferido no mesmo turno") FS4.Combat.endCombat("x", true) vira(M) FS4.Combat.startItemAttack(GUS, "Red") eq(D(M).combat.monsterHP, 9, "curou")
end)
T("Gus: morto nao rola para entrar; so a vez certa ataca; no monte tambem funciona", function(M, FS4)
    sala(M, NEUTRA) sala(M, GUS) daVida(M, "Red", 0) FS4.Combat.startItemAttack(GUS, "Red") eq(lutando(M), false, "Red fora da vez") FS4.Combat.startItemAttack(GUS, "Blue") eq(FS4.Stack.count(), 1, "so Green rola") resolve(M, 1) D(M).combat.monsterHP = 1 rola(M, 6) resolve(M) M.passar(6) eq(almas(M, "Blue"), 1, "alma")
end, TRES)
T("Gus: modificadores de monstro nao valem para ele", function(M, FS4) por(M, 1, "689c91") sala(M, GUS) atacaGus(M, { Red = 1 }) eq((FS4.Combat.getShownStats(D(M).combat)), 3, "dado com Pedro em jogo") end)

-- Battle Royale -----------------------------------------------------------------------------------------------------------
for g, n in pairs({ acbda9 = 3, f22bf0 = 4, ["752abe"] = 5 }) do
    T("Battle Royale " .. n .. "+: sem botao que da 1 de dano de graca; avisa o numero certo", function(M, FS4)
        sala(M, g) FS4.CardButtons.refreshAll() M.passar(1) eq(#M.obj(g)._d.botoes, 0, "botoes") FS4.Rooms.onRoomRevealed(M.obj(g), "Blue") M.passar(1)
        local achou = false for _, l in ipairs(D(M).log) do if tostring(l.reason):find("com " .. n .. " ou mais", 1, true) then achou = true end end eq(achou, true, "aviso")
    end)
end

-- Impulso, Luxuria de Sangue ------------------------------------------------------------------------------------------------
T("Maldicao do Impulso: no fim do SEU turno desativa itens e personagem; volta na recarga", function(M)
    daMaldicao(M, "Blue", IMPULSO) M.darItem("Blue", 4, ATIVO1) M.darItem("Blue", 5, CACA) M.darItem("Red", 4, ATIVO2) local pers = M.G.PERSONAGENS for g in M.G.pairs(pers) do M.darItem("Blue", 1, g) pers = g break end M.passar(1)
    vira(M) eq(deitado(M, ATIVO1, "Blue"), true, "item") eq(deitado(M, pers, "Blue"), true, "personagem") eq(deitado(M, CACA, "Blue"), false, "Maldicao nao e item") eq(deitado(M, ATIVO2, "Red"), false, "item do outro") vira(M) eq(deitado(M, ATIVO1, "Blue"), false, "recarregou") eq(deitado(M, pers, "Blue"), false, "personagem recarregou")
end)
T("Maldicao Luxuria de Sangue: deve atacar no proprio turno, se possivel", function(M, FS4)
    daMaldicao(M, "Blue", LUXURIA) por(M, 1, COMUM) eq(preso(M), true, "deve") eq(preso(M, "Red"), false, "o outro nao") D(M).attacksRemaining = 0 eq(preso(M), false, "sem ataques") D(M).attacksRemaining = 1 vira(M) eq(D(M).activeColor, "Blue", "nao passa")
    luta(M) eq(preso(M), false, "cumpriu") FS4.Combat.endCombat("x", true) vira(M) eq(D(M).activeColor, "Red", "passou")
end)
T("Maldicao Luxuria de Sangue: morto nao precisa; atacar o baralho e revelar um evento conta", function(M, FS4)
    daMaldicao(M, "Blue", LUXURIA) local evento for g, e in M.G.pairs(FS4.CardsDB) do if e.tipo == "EVENTO_MONSTRO" and M.obj(g) == nil then evento = evento or g end end
    noTopo(M, evento) atacaTopo(M) eq(preso(M), false, "atacou o baralho") D(M).deckAttackedThisTurn = false daVida(M, "Blue", 0) eq(preso(M), false, "morto")
end)

-- Sem Almas --------------------------------------------------------------------------------------------------------------------
T("Sem Almas: nao ganha alma de monstro; o monstro vai para o descarte", function(M, FS4)
    daMaldicao(M, "Blue", SEMALMAS) por(M, 1, COM_ALMA, 1) luta(M) rola(M, 6) resolve(M) M.passar(6) eq(almas(M, "Blue"), 0, "alma") eq(info(M, 1).ocupado and info(M, 1).guid ~= COM_ALMA, true, "slot reposto") eq(FS4.TableAPI.withCard(COM_ALMA, "MONSTER", function() end), true, "no descarte")
end)
T("Sem Almas: o outro jogador continua ganhando", function(M) daMaldicao(M, "Red", SEMALMAS) por(M, 1, COM_ALMA, 1) mata(M, 1) M.passar(6) eq(almas(M, "Blue"), 1, "Blue") end)
T("Vespera de Todas as Bencaos: ninguem ganha a alma do monstro", function(M) sala(M, "081a9a") por(M, 1, COM_ALMA, 1) mata(M, 1) M.passar(6) eq(almas(M, "Blue"), 0, "Blue") end)
T("Sem Almas: carta que viraria alma nao vira", function(M, FS4) daMaldicao(M, "Blue", SEMALMAS) M.darItem("Blue", 4, ATIVO1) M.passar(1) FS4.CustomCards.turnCardIntoSoul(ATIVO1, "Blue", "teste") M.passar(2) eq(almas(M, "Blue"), 0, "alma") eq(temNaMesa(M, "Blue", ATIVO1), true, "continua na mesa") end)
T("Sem Almas: o dono morre e ela vai para o outro jogador", function(M) daMaldicao(M, "Blue", SEMALMAS) daVida(M, "Blue", 1) M.G.FS4.CardEngine.dealNonCombatDamageToPlayer("Blue", 1, "teste") M.passar(3) eq(temNaMesa(M, "Red", SEMALMAS), true, "Red") eq(temNaMesa(M, "Blue", SEMALMAS), false, "Blue") end)
T("Sem Almas: com 3 jogadores o dono escolhe; o X nao a perde", function(M, FS4)
    daMaldicao(M, "Red", SEMALMAS) FS4.CardEngine.dealNonCombatDamageToPlayer("Red", 9, "teste") M.passar(3) eq(#escolha(M, "Red").choices, 2, "opcoes") eq(temNaMesa(M, "Red", SEMALMAS), true, "espera") salva(M) opta(M, FS4.Config.getColorName("Green"), "Red") M.passar(1) eq(temNaMesa(M, "Green", SEMALMAS), true, "Green")
    FS4.TableAPI.discardCard(M.obj(SEMALMAS), "MONSTER", false) FS4.TableAPI.discardCard(M.obj(SEMALMAS), "MONSTER", false) FS4.CardEngine.closeChoice("Green") M.passar(2) eq(temNaMesa(M, "Green", SEMALMAS), false, "X da a alguem") eq(escolha(M, "Green"), nil, "uma pergunta so")
end, TRES)
T("Sem Almas: destruida por um efeito tambem vai para outro; Maldicao comum vai para o descarte", function(M)
    daMaldicao(M, "Blue", SEMALMAS) efeito(M, "Blue", { kind = "destroyCurse" }) M.passar(1) eq(temNaMesa(M, "Red", SEMALMAS), true, "Red") daMaldicao(M, "Blue", CACA) efeito(M, "Blue", { kind = "destroyCurseGuid", targetGuid = CACA }) M.passar(1) eq(temNaMesa(M, "Red", CACA) or temNaMesa(M, "Blue", CACA), false, "Caca")
end)

-- Maozinhas -----------------------------------------------------------------------------------------------------------------------
T("Maozinhas: no fim do turno descarta ate ter 2, escolhendo as cartas", function(M, FS4)
    daMaldicao(M, "Blue", MAOZINHAS) daMao(M, "Blue", 6) vira(M) eq(D(M).activeColor, "Red", "a vez passou") local fica = {} local cartas = FS4.Combat.getHandLootCards("Blue") salva(M)
    for i = 1, 4 do eq(escolha(M) ~= nil, true, "janela " .. i) local pc = escolha(M) FS4.CardEngine.pickChoice("Blue", 1) M.passar(1.5) end eq(mao(M, "Blue"), 2, "mao") eq(escolha(M), nil, "acabou") eq(M.obj(cartas[5].guid) ~= nil and M.obj(cartas[6].guid) ~= nil, true, "ficaram as nao escolhidas")
end)
T("Maozinhas: so no fim do turno do dono; X descarta mesmo assim", function(M, FS4)
    daMaldicao(M, "Red", MAOZINHAS) daMao(M, "Red", 3) vira(M) M.passar(1) eq(escolha(M, "Red"), nil, "fim do turno do Blue nao cobra") vira(M) eq(escolha(M, "Red") ~= nil, true, "fim do turno do Red") local h = mao(M, "Red") FS4.CardEngine.closeChoice("Red") M.passar(1.5) eq(mao(M, "Red"), h - 1, "o X descarta uma")
end)
T("Maozinhas: 2 cartas ou menos, ou sem a Maldicao, nada acontece", function(M) daMaldicao(M, "Blue", MAOZINHAS) daMao(M, "Blue", 2) daMao(M, "Red", 5) vira(M) eq(escolha(M), nil, "Blue") eq(escolha(M, "Red"), nil, "Red") end)

print(ok .. " ok, " .. falhas .. " falhas")
if falhas > 0 then error(falhas .. " teste(s) falharam", 0) end
