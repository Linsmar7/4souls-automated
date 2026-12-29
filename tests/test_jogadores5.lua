-- Etapa 5 do plano: cartas com varios jogadores na luta, no save compilado com os contadores reais.
-- O texto da carta e a regra.   python tests/run_real.py test_jogadores5.lua [parte do nome]
local ACOITE, IRMAS, ULTRA, ASSOMBRA = "12a90b", "1bbbee", "9c8b15", "bebd38"
local SOBRA, RIVAL, KRAMPUS, CAVALEIRO = "3003de", "398bf0", "2196fc", "be90fb"
local COMUM, COMUM2, DUQUE, CABECA, PREGUICA = "f198c7", "c8a342", "d41fb9", "08b04f", "9604ef"
local COCOZAO, KEEPER, OSSUDO, COGUMELO, INCHADO = "b9664e", "545a98", "933247", "dc87c4", "91d04a"
local ENXAME, HORNFEL, SACO, NEUTRA, DIVINA, GAPER = "d7ebe8", "7d6d63", "120f83", "1daf45", "ca240a", "fa258e"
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
local function preso(M, c) return (M.G.FS4.TurnEngine.checkMandatoryAttackBlock(c or "Blue")) end
local function efeito(M, c, e) M.G.FS4.CardEngine.executeEffect(e, c, "teste") M.passar(1) end
local function noTopo(M, g) M.trazer(g, { 60, 2, 60 }) M.passar(1) M.G.FS4.TableAPI.putInDeck(M.obj(g), "MONSTER", false) M.passar(1) end
local function atacaTopo(M, s) M.G.FS4.Combat.attackTopDeck("Blue", s or 2) M.passar(4) end
local function tesouros(M, c) local n = 0 for i = 3, 14 do local p = M.G.PONTOS[c][i] if M.G.FS4.TableAPI.getTopCardAt({ x = p[1], y = p[2], z = p[3] }, 1.35) then n = n + 1 end end return n end
-- Voto de cada um, na ordem em que o jogo pergunta
local function vota(M, votos) for _, c in ipairs(D(M).activePlayers) do if votos[c] then opta(M, votos[c], c) end end end
local CHICOTE, RECUAR = "Chicote", "Recuar"

-- O Acoite ---------------------------------------------------------------------------------------------------------------
T("Acoite: cada jogador vivo vota antes do dano, na ordem do turno", function(M)
    por(M, 1, ACOITE) luta(M) ataca(M, 6) eq(hp(M, 1), 3, "o dano espera") eq(escolha(M) ~= nil, true, "Blue vota") eq(escolha(M, "Red"), nil, "Red espera")
    opta(M, CHICOTE) eq(hp(M, 1), 3, "falta votar") eq(escolha(M, "Red") ~= nil, true, "Red vota") opta(M, CHICOTE, "Red") eq(escolha(M, "Green") ~= nil, true, "Green vota")
    opta(M, CHICOTE, "Green") eq(hp(M, 1), 3, "dano prevenido") eq(vida(M, "Blue"), 2, "Blue") eq(vida(M, "Red"), 1, "Red") eq(vida(M, "Green"), 1, "Green")
end, TRES)
T("Acoite: recuar vence: 1 loot para o ativo e o dano acontece", function(M)
    por(M, 1, ACOITE) luta(M) local h = mao(M, "Blue") ataca(M, 6) vota(M, { Blue = RECUAR, Red = CHICOTE, Green = RECUAR })
    eq(hp(M, 1), 2, "vida") eq(mao(M, "Blue"), h + 1, "loot") eq(vida(M, "Red"), 2, "Red") eq(lutando(M), true, "luta segue")
end, TRES)
T("Acoite: empate vale como recuar", function(M) por(M, 1, ACOITE) luta(M) local h = mao(M, "Blue") ataca(M, 6) vota(M, { Blue = RECUAR, Red = CHICOTE }) eq(hp(M, 1), 2, "vida") eq(mao(M, "Blue"), h + 1, "loot") eq(vida(M, "Red"), 2, "Red") end)
T("Acoite: vale para bomba e dano em area, fora da luta", function(M)
    por(M, 1, ACOITE) por(M, 2, COMUM) local v = hp(M, 2) bate(M, 1, 1, "Red") M.passar(0.3) eq(hp(M, 1), 3, "bomba espera") vota(M, { Blue = CHICOTE, Red = CHICOTE }) eq(hp(M, 1), 3, "bomba prevenida") eq(vida(M, "Red"), 1, "Red")
    efeito(M, "Blue", { kind = "damageAllMonsters", amount = 1 }) eq(hp(M, 2), v - 1, "o outro sofre na hora") eq(hp(M, 1), 3, "espera") vota(M, { Blue = RECUAR, Red = RECUAR }) eq(hp(M, 1), 2, "area")
end)
T("Acoite: dois danos seguidos sao duas votacoes, uma por vez", function(M)
    por(M, 1, ACOITE) bate(M, 1, 1) bate(M, 1, 1) M.passar(0.3) vota(M, { Blue = RECUAR, Red = RECUAR }) eq(hp(M, 1), 2, "primeira") vota(M, { Blue = CHICOTE, Red = CHICOTE }) eq(hp(M, 1), 2, "segunda") eq(escolha(M), nil, "acabou")
end)
T("Acoite: X nao conta como voto e a janela continua", function(M, FS4) por(M, 1, ACOITE) bate(M, 1, 1) M.passar(0.3) FS4.CardEngine.closeChoice("Blue") M.passar(1.5) eq(escolha(M) ~= nil, true, "janela") eq(escolha(M, "Red"), nil, "Red espera") end)
T("Acoite: a luta e a passagem da vez esperam a votacao", function(M)
    por(M, 1, ACOITE) luta(M) ataca(M, 6) rola(M, 6) eq(pilha(M), 0, "nova jogada") eq(preso(M), true, "passar a vez") vota(M, { Blue = CHICOTE, Red = CHICOTE }) eq(preso(M), false, "liberado") rola(M, 6) eq(pilha(M), 1, "volta a rolar")
end)
T("Acoite: salvar no meio da votacao, com e sem a janela", function(M)
    por(M, 1, ACOITE) luta(M) ataca(M, 6) opta(M, CHICOTE) salva(M) eq(escolha(M, "Red") ~= nil, true, "janela salva") D(M).pendingChoices = {} salva(M) M.passar(3) opta(M, CHICOTE, "Red") eq(hp(M, 1), 3, "prevenido") eq(vida(M, "Red"), 1, "Red")
end)
T("Acoite: morto nao vota; quem morre no meio e pulado", function(M)
    daVida(M, "Green", 0) por(M, 1, ACOITE) bate(M, 1, 1) M.passar(0.3) opta(M, CHICOTE) daVida(M, "Red", 0) M.passar(2) eq(escolha(M, "Red"), nil, "Red") eq(escolha(M, "Green"), nil, "Green")
    opta(M, CHICOTE, "Yellow") eq(hp(M, 1), 3, "prevenido") eq(vida(M, "Yellow"), 1, "Yellow")
end, QUATRO)
T("Acoite: efeito que mata nao e dano", function(M) por(M, 1, ACOITE) bate(M, 1, 99) M.passar(0.2) eq(escolha(M), nil, "votacao") eq(D(M).monsterDiedThisTurn, true, "morreu") end)
T("Acoite: fugir da luta derruba a votacao do ataque", function(M, FS4) por(M, 1, ACOITE) luta(M) ataca(M, 6) FS4.Combat.endCombat("x", true) M.passar(1) eq(escolha(M), nil, "janela") eq(hp(M, 1), 3, "vida") eq(preso(M), false, "passar a vez") end)
T("Acoite: fim de turno forcado com a votacao aberta", function(M, FS4) por(M, 1, ACOITE) bate(M, 1, 1) M.passar(0.3) FS4.TurnEngine.passTurn("Blue", true) M.passar(6) eq(D(M).activeColor, "Red", "vez") eq(escolha(M), nil, "janela") eq(preso(M, "Red"), false, "turno livre") end)
T("Acoite: a morte do monstro com outra votacao aberta limpa a fila", function(M) por(M, 1, ACOITE) bate(M, 1, 1) bate(M, 1, 1) bate(M, 1, 99) M.passar(3) eq(escolha(M), nil, "janela") eq(preso(M), false, "turno livre") end)
T("Acoite: quem ajuda so rola depois da votacao, sozinho", function(M, FS4)
    por(M, 1, ACOITE) luta(M) FS4.Combat.addHelper("Red") ataca(M, 6) eq(pilha(M), 0, "Red espera") vota(M, { Blue = CHICOTE, Red = CHICOTE }) eq(topo(M) and topo(M).ownerColor, "Red", "Red rola") resolve(M, 6) eq(escolha(M) ~= nil, true, "dano do ajudante tambem vota")
    vota(M, { Blue = RECUAR, Red = RECUAR }) eq(hp(M, 1), 2, "vida")
end)

-- Irmas Vis -----------------------------------------------------------------------------------------------------------------
T("Irmas Vis: o ativo escolhe quem ataca junto, depois de cada jogada", function(M)
    por(M, 1, IRMAS) daVida(M, "Blue", 9) luta(M) eq(mira(M) ~= nil, true, "janela") rola(M, 6) eq(pilha(M), 0, "espera a escolha") aponta(M, "Green") ataca(M, 6) eq(hp(M, 1), 5, "Blue") eq(topo(M) and topo(M).ownerColor, "Green", "Green rola") resolve(M, 6) eq(hp(M, 1), 4, "Green")
    eq(pilha(M), 0, "so uma por jogada") ataca(M, 1) eq(topo(M) and topo(M).ownerColor, "Green", "2a rodada") resolve(M, 1) eq(vida(M, "Green"), 0, "quem errou sofre 2") eq(vida(M, "Red"), 2, "Red")
end, TRES)
T("Irmas Vis: com 2 jogadores nao precisa escolher", function(M) por(M, 1, IRMAS) luta(M) eq(mira(M), nil, "janela") ataca(M, 6) eq(topo(M) and topo(M).ownerColor, "Red", "Red rola") end)
T("Irmas Vis: X nao fecha; salvar reabre", function(M, FS4) por(M, 1, IRMAS) luta(M) FS4.CardEngine.closeTargetPicker("Blue") eq(mira(M) ~= nil, true, "X") D(M).pendingTargets = {} salva(M) M.passar(3) aponta(M, "Red") eq(D(M).combat.helpers[1], "Red", "entrou") end, TRES)
T("Irmas Vis: morrendo, quem ajudou ganha 1 tesouro e o ativo a recompensa", function(M)
    por(M, 1, IRMAS, 1) luta(M) local b, r = tesouros(M, "Blue"), tesouros(M, "Red") ataca(M, 6) M.passar(5) eq(tesouros(M, "Blue"), b + 1, "Blue") eq(tesouros(M, "Red"), r + 1, "Red")
end)
T("Irmas Vis: morrer depois, no mesmo turno e fora da luta, tambem paga", function(M, FS4)
    por(M, 1, IRMAS) luta(M) local r = tesouros(M, "Red") FS4.Combat.endCombat("fugiu", true) salva(M) bate(M, 1, 99) M.passar(5) eq(tesouros(M, "Red"), r + 1, "Red")
end)
T("Irmas Vis: morrer em outro turno nao paga", function(M, FS4) por(M, 1, IRMAS) luta(M) FS4.Combat.endCombat("fugiu", true) vira(M) local r = tesouros(M, "Red") bate(M, 1, 99, "Blue") M.passar(5) eq(tesouros(M, "Red"), r + 1, "so a recompensa do ativo") end)
T("Irmas Vis: fugir com a janela aberta nao deixa a janela", function(M, FS4) por(M, 1, IRMAS) luta(M) FS4.Combat.endCombat("fugiu", true) M.passar(1) eq(mira(M), nil, "janela") end, TRES)
T("Irmas Vis: revelada do topo tambem pede ajuda", function(M) noTopo(M, IRMAS) atacaTopo(M) eq(alvo(M), IRMAS, "luta") eq(D(M).combat.helpers and D(M).combat.helpers[1], "Red", "Red") end)
T("Irmas Vis: morto nao pode ser escolhido", function(M) daVida(M, "Red", 0) por(M, 1, IRMAS) luta(M) eq(mira(M), nil, "so sobra Green") eq(D(M).combat.helpers and D(M).combat.helpers[1], "Green", "Green") end, TRES)

-- Ultra Greed ----------------------------------------------------------------------------------------------------------------
T("Ultra Greed: depois de cada jogada do ativo, todos os outros atacam na ordem", function(M)
    por(M, 1, ULTRA) luta(M) ataca(M, 6) eq(hp(M, 1), 7, "Blue") for i, c in ipairs({ "Red", "Green", "Yellow" }) do eq(topo(M) and topo(M).ownerColor, c, "vez de " .. c) resolve(M, 6) eq(hp(M, 1), 7 - i, c) end
    eq(pilha(M), 0, "rodada acabou") eq(D(M).attackRollsThisTurn, 1, "conta so o ativo")
end, QUATRO)
T("Ultra Greed: quem ajuda e mata leva as moedas, e a alma e do ativo", function(M) por(M, 1, ULTRA, 2) luta(M) local b, r = moedas(M, "Blue"), moedas(M, "Red") ataca(M, 6) resolve(M, 6) M.passar(4) eq(lutando(M), false, "acabou") eq(moedas(M, "Red"), r + 40, "Red") eq(moedas(M, "Blue"), b, "Blue") eq(almas(M, "Red"), 0, "Red sem alma") eq(almas(M, "Blue"), 1, "alma do ativo") eq(pilha(M), 0, "Green nao rola") end, TRES)
T("Ultra Greed: o ativo que mata leva tudo e ninguem mais rola", function(M) por(M, 1, ULTRA, 1) luta(M) local b = moedas(M, "Blue") ataca(M, 6) M.passar(3) eq(moedas(M, "Blue"), b + 40, "Blue") eq(pilha(M), 0, "Pilha") end, TRES)
T("Ultra Greed: erro de quem ajuda fere so quem errou; morto nao rola", function(M)
    por(M, 1, ULTRA) daVida(M, "Red", 1) luta(M) ataca(M, 6) resolve(M, 1) M.passar(1) eq(vida(M, "Red"), 0, "Red morreu") eq(vida(M, "Blue"), 2, "Blue") eq(lutando(M), true, "a luta segue") eq(topo(M) and topo(M).ownerColor, "Green", "Green rola") resolve(M, 6)
    ataca(M, 6) eq(topo(M) and topo(M).ownerColor, "Green", "Red nao rola mais")
end, TRES)
T("Ultra Greed: salvar no meio da rodada", function(M) por(M, 1, ULTRA) luta(M) ataca(M, 6) salva(M) resolve(M, 6) eq(topo(M) and topo(M).ownerColor, "Green", "Green") salva(M) resolve(M, 6) eq(hp(M, 1), 5, "vida") end, TRES)
T("Ultra Greed: o ativo morre e a rodada para", function(M) por(M, 1, ULTRA) daVida(M, "Blue", 1) luta(M) ataca(M, 1) M.passar(1) eq(lutando(M), false, "luta") eq(pilha(M), 0, "Pilha") end, TRES)

-- Assombracao Amaldicoada ----------------------------------------------------------------------------------------------------
T("Assombracao: rola 2 dados e quem esta a esquerda escolhe", function(M)
    por(M, 1, COMUM) por(M, 2, ASSOMBRA) luta(M) local v = hp(M, 1) rola(M, { 6, 1 }) eq(escolha(M, "Red") ~= nil, true, "Red escolhe") eq(escolha(M), nil, "Blue nao") resolve(M) eq(pilha(M), 1, "a Pilha espera")
    opta(M, "6", "Red") resolve(M) eq(hp(M, 1), v - 1, "acertou com 6")
end)
T("Assombracao: a outra opcao tambem vale, e o bonus soma depois", function(M, FS4)
    por(M, 1, COMUM) por(M, 2, ASSOMBRA) luta(M) rola(M, { 6, 1 }) FS4.Stack.modifyTopRoll(1, "Blue") opta(M, "1", "Red") eq(FS4.Stack.formatRollValue(topo(M)):sub(1, 1), "2", "1 mais 1")
end)
T("Assombracao: com 3 jogadores escolhe o da esquerda de quem rolou", function(M)
    por(M, 1, ASSOMBRA) M.dado = { 5 } M.G.FS4_onDiceRolled({ color = "Red", value = 2 }) M.dado = nil M.passar(0.3) eq(escolha(M, "Green") ~= nil, true, "Green") eq(escolha(M), nil, "Blue")
    M.dado = { 3 } M.G.FS4_onDiceRolled({ color = "Green", value = 2 }) M.dado = nil M.passar(0.3) eq(escolha(M, "Blue") ~= nil, true, "Blue") opta(M, "3", "Blue") eq(topo(M).rollBase, 3, "valor")
end, TRES)
T("Assombracao: dados iguais nao pedem escolha", function(M) por(M, 1, COMUM) por(M, 2, ASSOMBRA) luta(M) rola(M, { 4, 4 }) eq(escolha(M, "Red"), nil, "janela") resolve(M) eq(pilha(M), 0, "resolveu") end)
T("Assombracao: rerrolar rola 2 de novo", function(M, FS4)
    por(M, 1, COMUM) por(M, 2, ASSOMBRA) luta(M) rola(M, { 6, 1 }) M.dado = { 2, 3 } FS4.Stack.rerollTop("Blue") M.dado = nil M.passar(0.3) eq(#escolha(M, "Red").choices, 2, "opcoes") opta(M, "3", "Red") eq(topo(M).rollBase, 3, "novo") eq(escolha(M, "Red"), nil, "a janela antiga sumiu")
    M.dado = { 5, 1 } FS4.Stack.rerollTop("Blue") M.dado = nil M.passar(0.3) opta(M, "5", "Red") eq(topo(M).rollBase, 5, "rerrolou depois da escolha")
end)
T("Assombracao: carta que fixa o resultado dispensa a escolha", function(M) por(M, 1, COMUM) por(M, 2, ASSOMBRA) luta(M) rola(M, { 6, 1 }) efeito(M, "Blue", { kind = "magicianApplyNum", amount = 4 }) eq(escolha(M, "Red"), nil, "janela") eq(topo(M).rollBase, 4, "valor") resolve(M) eq(pilha(M), 0, "resolveu") end)
T("Assombracao: Resolver Tudo espera e nao trava; cancelar fecha a janela", function(M, FS4)
    por(M, 1, ASSOMBRA) M.dado = { 5 } M.G.FS4_onDiceRolled({ color = "Blue", value = 2 }) M.dado = nil M.passar(0.3) FS4.Stack.resolveAll("Blue") M.passar(2) eq(pilha(M), 1, "espera") opta(M, "5", "Red") FS4.Stack.resolveAll("Blue") M.passar(2) eq(pilha(M), 0, "resolveu tudo")
    M.dado = { 5 } M.G.FS4_onDiceRolled({ color = "Blue", value = 2 }) M.dado = nil M.passar(0.3) FS4.Stack.cancelTop("Blue") M.passar(1) eq(escolha(M, "Red"), nil, "janela")
end)
T("Assombracao: X nao escolhe; salvar reabre; ausente nao trava", function(M, FS4)
    por(M, 1, ASSOMBRA) M.dado = { 5 } M.G.FS4_onDiceRolled({ color = "Blue", value = 2 }) M.dado = nil M.passar(0.3) FS4.CardEngine.closeChoice("Red") eq(escolha(M, "Red") ~= nil, true, "X") D(M).pendingChoices = {} salva(M) M.passar(3) eq(escolha(M, "Red") ~= nil, true, "reabriu")
    M.Player.Red.seated = false resolve(M) eq(pilha(M), 0, "vale o 1o dado") eq(escolha(M, "Red"), nil, "fechou")
end)
T("Assombracao: a resolucao automatica do ataque comeca so depois da escolha", function(M) D(M).combatRollAutoSec = 2 por(M, 1, COMUM) por(M, 2, ASSOMBRA) luta(M) rola(M, { 2, 1 }) M.passar(4) eq(pilha(M), 1, "espera") opta(M, "2", "Red") M.passar(4) eq(pilha(M), 0, "sozinha") end)
T("Assombracao: sozinho na mesa ou sem ela em jogo, 1 dado", function(M, FS4)
    por(M, 1, COMUM) luta(M) rola(M, { 6, 1 }) eq(topo(M).dice, nil, "sem ela") resolve(M) FS4.Combat.endCombat("x", true) por(M, 2, ASSOMBRA) D(M).activePlayers = { "Blue" } M.dado = { 6, 1 } M.G.FS4_onDiceRolled({ color = "Blue", value = 2 }) M.dado = nil eq(topo(M).dice, nil, "sozinho") resolve(M) eq(pilha(M), 0, "resolveu")
end)
T("Assombracao: jogador a esquerda morto ainda escolhe", function(M) daVida(M, "Red", 0) por(M, 1, ASSOMBRA) M.dado = { 5 } M.G.FS4_onDiceRolled({ color = "Blue", value = 2 }) M.dado = nil M.passar(0.3) opta(M, "5", "Red") eq(topo(M).rollBase, 5, "valor") end)
T("Assombracao: vale para carta que rola na hora", function(M, FS4)
    local b = moedas(M, "Blue") M.dado = 4 efeito(M, "Blue", { kind = "woodenNickelRoll" }) eq(moedas(M, "Blue"), b + 4, "sem ela, na hora") eq(pilha(M), 0, "sem Pilha")
    por(M, 1, ASSOMBRA) M.dado = { 2, 5 } efeito(M, "Blue", { kind = "woodenNickelRoll" }) M.dado = nil eq(moedas(M, "Blue"), b + 4, "espera") salva(M) opta(M, "5", "Red") resolve(M) eq(moedas(M, "Blue"), b + 9, "+5")
end)
T("Assombracao: recompensa por dado, Mumia, Transbordar e A Fera", function(M, FS4)
    por(M, 1, ASSOMBRA) por(M, 2, "d1db09") M.dado = { 1, 3 } bate(M, 2, 99) M.passar(4) eq(escolha(M, "Red") ~= nil, true, "Mumia") opta(M, "1", "Red") while pilha(M) > 0 do resolve(M) end M.passar(2) eq(FS4.Combat.getMonsterInfo(2).guid, "d1db09", "voltou ao topo, e a reposicao do espaco compra ela") M.dado = nil
    por(M, 2, "22b47f") M.dado = { 1, 5, 6, 5 } luta(M, 2) M.dado = nil eq(pilha(M), 2, "um de cada") opta(M, "Usar 5", topo(M).ownerColor == "Blue" and "Red" or "Blue") resolve(M) opta(M, "1", topo(M).ownerColor == "Blue" and "Red" or "Blue") local quem = topo(M).ownerColor resolve(M) eq(D(M).skipNextTurn[quem], true, "pula") eq(D(M).skipNextTurn[quem == "Blue" and "Red" or "Blue"], nil, "o outro nao")
    M.passar(3) D(M).skipNextTurn = {} por(M, 2, "0203de") M.dado = { 1, 6, 4, 4 } luta(M, 2) M.dado = nil eq(alvo(M), "0203de", "luta") local r1 = topo(M) rola(M, 6) eq(topo(M), r1, "o ataque espera os dados")
    while pilha(M) > 0 do local d = topo(M).ownerColor local e = d == "Blue" and "Red" or "Blue" if escolha(M, e) then opta(M, "6", e) end resolve(M) end M.passar(1) eq((vida(M, "Blue") == 0) ~= (vida(M, "Red") == 0), true, "so o menor (4) morre")
end)
T("Assombracao: rolagem de quem ajuda tambem, com a esquerda dele", function(M) por(M, 1, ULTRA) por(M, 2, ASSOMBRA) luta(M) rola(M, { 6, 6 }) M.dado = { 1, 6 } resolve(M) M.dado = nil eq(topo(M) and topo(M).ownerColor, "Red", "Red rola") opta(M, "6", "Green") resolve(M) eq(hp(M, 1), 6, "vida") end, TRES)

-- Sobra de Olho da Mamae -----------------------------------------------------------------------------------------------------
T("Sobra de Olho: o dono pode mudar o alvo do ataque", function(M)
    item(M, "Red", SOBRA) por(M, 1, COMUM) por(M, 2, COMUM2) luta(M, 1) eq(lutando(M), false, "espera") eq(D(M).attacksRemaining, 1, "nada gasto") eq(#escolha(M, "Red").choices, 2, "opcoes") opta(M, M.G.FS4.CardsDB[COMUM2].nome, "Red") eq(alvo(M), COMUM2, "novo alvo") eq(D(M).combat.attackerColor, "Blue", "atacante") eq(D(M).attacksRemaining, 0, "gastou 1")
end)
T("Sobra de Olho: pode deixar como esta, e o X deixa", function(M, FS4) item(M, "Red", SOBRA) por(M, 1, COMUM) por(M, 2, COMUM2) luta(M, 1) FS4.CardEngine.closeChoice("Red") M.passar(0.5) eq(alvo(M), COMUM, "alvo") eq(D(M).attacksDeclaredThisTurn, 1, "um ataque") end)
T("Sobra de Olho: nao vale no ataque do proprio dono nem no topo do baralho", function(M) item(M, "Blue", SOBRA) por(M, 1, COMUM) por(M, 2, COMUM2) luta(M, 1) eq(alvo(M), COMUM, "dono") M.G.FS4.Combat.endCombat("x", true) M.darItem("Red", 4, SOBRA) M.passar(1) noTopo(M, GAPER) atacaTopo(M) eq(alvo(M), GAPER, "topo") end)
T("Sobra de Olho: nao oferece quem nao pode ser atacado; sem outro alvo, nem pergunta", function(M) item(M, "Red", SOBRA) por(M, 1, COMUM) por(M, 2, CABECA) luta(M, 1) eq(escolha(M, "Red"), nil, "janela") eq(alvo(M), COMUM, "luta") end)
T("Sobra de Olho: enquanto espera, nao ha outro ataque nem passagem da vez; salvar reabre", function(M, FS4)
    item(M, "Red", SOBRA) por(M, 1, COMUM) por(M, 2, COMUM2) luta(M, 1) luta(M, 2) atacaTopo(M, 1) eq(lutando(M), false, "luta") eq(info(M, 1).guid, COMUM, "topo nao saiu") eq(preso(M), true, "vez") D(M).pendingChoices = {} salva(M) M.passar(3) opta(M, FS4.CardsDB[COMUM2].nome, "Red") eq(alvo(M), COMUM2, "alvo")
end)
T("Sobra de Olho: o alvo escolhido saiu: vale o original; os dois sairam: nada e gasto", function(M, FS4)
    item(M, "Red", SOBRA) por(M, 1, COMUM) por(M, 2, COMUM2) luta(M, 1) por(M, 2, GAPER) opta(M, FS4.CardsDB[COMUM2].nome, "Red") eq(alvo(M), COMUM, "original") FS4.Combat.endCombat("x", true) D(M).attacksRemaining = 1
    luta(M, 1) por(M, 1, COMUM2) opta(M, "Deixar", "Red") eq(lutando(M), false, "luta") eq(D(M).attacksRemaining, 1, "ataque") eq(preso(M), false, "livre")
end)
T("Sobra de Olho: fim de turno forcado; dono ausente", function(M, FS4) item(M, "Red", SOBRA) por(M, 1, COMUM) por(M, 2, COMUM2) luta(M, 1) M.Player.Red.seated = false luta(M, 1) eq(alvo(M), COMUM, "segue sem o ausente") FS4.Combat.endCombat("x", true) D(M).attacksRemaining = 1 luta(M, 1) eq(alvo(M), COMUM, "nao pergunta de novo") FS4.Combat.endCombat("x", true) M.Player.Red.seated = true luta(M, 1) FS4.TurnEngine.passTurn("Blue", true) M.passar(6) eq(escolha(M, "Red"), nil, "janela") eq(D(M).activeColor, "Red", "vez") end)

-- Rivalidade Entre Irmaos ----------------------------------------------------------------------------------------------------
local function rivaliza(M, dono, quem) M.girar(M.obj(RIVAL), dono) M.passar(1) if topo(M) then resolve(M) end aponta(M, quem, dono) end
T("Rivalidade: o escolhido ataca junto no proximo ataque e tambem ganha a recompensa", function(M)
    item(M, "Blue", RIVAL) por(M, 1, PREGUICA, 2) rivaliza(M, "Blue", "Green") salva(M) local b, g, r = moedas(M, "Blue"), moedas(M, "Green"), moedas(M, "Red") luta(M) ataca(M, 6) eq(hp(M, 1), 1, "Blue") eq(topo(M) and topo(M).ownerColor, "Green", "Green rola") resolve(M, 6) M.passar(4)
    eq(moedas(M, "Blue"), b + 3, "Blue") eq(moedas(M, "Green"), g + 3, "Green") eq(moedas(M, "Red"), r, "Red")
end, TRES)
T("Rivalidade: so jogadores nao ativos; o dono pode se escolher na vez de outro", function(M)
    item(M, "Red", RIVAL) M.girar(M.obj(RIVAL), "Red") M.passar(1) if topo(M) then resolve(M) end local t = mira(M, "Red") eq(#t.players, 2, "opcoes") aponta(M, "Red", "Red") por(M, 1, COMUM) luta(M) ataca(M, 6) eq(topo(M) and topo(M).ownerColor, "Red", "Red rola")
end, TRES)
T("Rivalidade: vale so para um ataque e so neste turno", function(M, FS4) item(M, "Blue", RIVAL) por(M, 1, COMUM) rivaliza(M, "Blue", "Red") luta(M) FS4.Combat.endCombat("x", true) luta(M) ataca(M, 6) eq(pilha(M), 0, "2o ataque") end, TRES)
T("Rivalidade: some no fim do turno", function(M) item(M, "Blue", RIVAL) por(M, 1, COMUM) rivaliza(M, "Blue", "Red") vira(M) M.G.FS4.Combat.startAttack(1, "Red") M.G.FS4.Combat.rollAttackDie("Red") resolve(M, 6) eq(pilha(M), 0, "ninguem ajuda") end, TRES)
T("Rivalidade: morto fora daquele ataque nao paga o escolhido", function(M) item(M, "Blue", RIVAL) por(M, 1, COMUM) por(M, 2, PREGUICA) rivaliza(M, "Blue", "Red") local r = moedas(M, "Red") luta(M, 1) bate(M, 2, 99) M.passar(4) eq(moedas(M, "Red"), r, "Red") end, TRES)
T("Rivalidade: bomba durante o ataque tambem conta; alma so do ativo", function(M) item(M, "Blue", RIVAL) por(M, 1, KRAMPUS) rivaliza(M, "Blue", "Red") luta(M) local r = tesouros(M, "Red") bate(M, 1, 99) M.passar(5) eq(tesouros(M, "Red"), r + 1, "tesouro") eq(almas(M, "Red"), 0, "alma") end, TRES)
T("Rivalidade: recompensa que vem do dado", function(M) item(M, "Blue", RIVAL) por(M, 1, COCOZAO, 1) rivaliza(M, "Blue", "Red") local b, r = moedas(M, "Blue"), moedas(M, "Red") luta(M) M.dado = 5 ataca(M, 6) M.dado = 5 M.passar(4) M.dado = nil eq(moedas(M, "Blue") > b, true, "Blue") eq(moedas(M, "Red"), r + 5, "Red") end, TRES)
T("Rivalidade com Ultra Greed: o escolhido rola duas vezes; quem mata nao recebe em dobro", function(M)
    item(M, "Blue", RIVAL) por(M, 1, ULTRA, 2) rivaliza(M, "Blue", "Red") luta(M) local r, b, g = moedas(M, "Red"), moedas(M, "Blue"), moedas(M, "Green") ataca(M, 6) eq(topo(M).ownerColor, "Red", "1a") resolve(M, 6) M.passar(4) eq(moedas(M, "Red"), r + 40, "Red") eq(moedas(M, "Blue"), b, "Blue") eq(moedas(M, "Green"), g, "Green")
end, TRES)
T("Rivalidade com Ultra Greed: duas jogadas do mesmo jogador; o escolhido ganha junto com quem matou", function(M)
    item(M, "Blue", RIVAL) por(M, 1, ULTRA) rivaliza(M, "Blue", "Red") luta(M) ataca(M, 6) local ordem = "" for _ = 1, 3 do ordem = ordem .. topo(M).ownerColor resolve(M, 6) end eq(ordem, "RedRedGreen", "ordem") eq(pilha(M), 0, "fim") info(M, 1).counter.call("setValue", 1) local r, b = moedas(M, "Red"), moedas(M, "Blue") ataca(M, 6) M.passar(4) eq(moedas(M, "Blue"), b + 40, "Blue matou") eq(moedas(M, "Red"), r + 40, "Red tambem")
end, TRES)
T("Rivalidade: ataque ao Saco de Pancadas gasta o efeito", function(M, FS4) item(M, "Blue", RIVAL) item(M, "Green", SACO) rivaliza(M, "Blue", "Red") FS4.Combat.startItemAttack(SACO, "Blue") ataca(M, 6) eq(topo(M) and topo(M).ownerColor, "Red", "Red rola") end, TRES)

-- Krampus --------------------------------------------------------------------------------------------------------------------
T("Krampus: atacar outro monstro nao cumpre", function(M) por(M, 1, KRAMPUS) por(M, 2, COMUM) D(M).attacksRemaining = 1 eq(preso(M), true, "deve") luta(M, 2) eq(lutando(M), false, "alvo obrigatorio") eq(D(M).attacksRemaining, 1, "nada gasto") atacaTopo(M, 2) eq(info(M, 2).guid, COMUM, "topo tambem nao") luta(M, 1) eq(alvo(M), KRAMPUS, "Krampus") eq(preso(M), false, "cumpriu") end)
T("Krampus: chegou depois de um ataque, com ataque sobrando ainda prende", function(M, FS4) por(M, 1, COMUM) luta(M, 1) FS4.Combat.endCombat("x", true) D(M).attacksRemaining = 1 por(M, 1, KRAMPUS) eq(preso(M), true, "deve") D(M).attacksRemaining = 0 eq(preso(M), false, "sem ataque") end)
T("Krampus: sem ataque disponivel nao prende", function(M) por(M, 1, KRAMPUS) D(M).attacksRemaining = 0 eq(preso(M), false, "livre") vira(M) eq(D(M).activeColor, "Red", "vez") eq(preso(M, "Red"), true, "o proximo deve") end)
T("Krampus: uma vez por turno", function(M, FS4) por(M, 1, KRAMPUS) por(M, 2, COMUM) D(M).attacksRemaining = 2 luta(M, 1) FS4.Combat.endCombat("fugiu", true) salva(M) eq(preso(M), false, "ja cumpriu") luta(M, 2) eq(alvo(M), COMUM, "outro alvo") end)
T("Krampus: em cima de outro monstro continua valendo; coberto, nao", function(M) por(M, 1, COMUM) por(M, 1, KRAMPUS) eq(preso(M), true, "em cima") por(M, 1, COMUM2) eq(preso(M), false, "coberto") end)
T("Krampus: ativo morto nao fica preso", function(M) por(M, 1, KRAMPUS) daVida(M, "Blue", 0) eq(preso(M), false, "livre") end)
T("Krampus com Sobra de Olho: desviado, ainda deve se tiver ataque", function(M, FS4) item(M, "Red", SOBRA) por(M, 1, KRAMPUS) por(M, 2, COMUM) D(M).attacksRemaining = 2 luta(M, 1) opta(M, FS4.CardsDB[COMUM].nome, "Red") eq(alvo(M), COMUM, "desviado") FS4.Combat.endCombat("x", true) eq(preso(M), true, "deve") D(M).attacksRemaining = 0 eq(preso(M), false, "sem ataque") end)
T("Krampus: devendo outro ataque obrigatorio, escolhe a ordem", function(M, FS4) por(M, 1, KRAMPUS) por(M, 2, GAPER) FS4.Combat.requireAttackOn({ GAPER }, "Blue", "teste") luta(M, 2) eq(alvo(M), GAPER, "o outro obrigatorio") FS4.Combat.endCombat("x", true) eq(preso(M), true, "Krampus ainda") end)
T("Krampus: ataque ao topo que o revela e e cancelado cumpre", function(M) noTopo(M, KRAMPUS) sala(M, DIVINA) D(M).attacksRemaining = 2 atacaTopo(M) opta(M, "Cancelar") eq(D(M).attacksRemaining, 1, "sobrou ataque") eq(preso(M), false, "cumpriu") end)

-- Cavaleiro Sem-Cabeca -------------------------------------------------------------------------------------------------------
T("Cavaleiro: evita a 1a morte, cura 2, +1 dado e -1 ataque ate o fim do turno", function(M, FS4)
    por(M, 1, CAVALEIRO, 1) luta(M) local n, a = FS4.Combat.getShownStats(D(M).combat) ataca(M, 6) eq(hp(M, 1), 2, "vida") eq(lutando(M), true, "luta segue") eq(D(M).monsterDiedThisTurn, false, "nao morreu") local n2, a2 = FS4.Combat.getShownStats(D(M).combat) eq(n2, n + 1, "dado") eq(a2, a - 1, "ataque")
    salva(M) FS4.Combat.endCombat("x", true) vira(M) FS4.Combat.startAttack(1, "Red") local n3, a3 = FS4.Combat.getShownStats(D(M).combat) eq(n3, n, "dado depois") eq(a3, a, "ataque depois") FS4.Combat.endCombat("x", true) bate(M, 1, 99, "Red") M.passar(1) eq(D(M).monsterDiedThisTurn, true, "a 2a morte vale")
end)
T("Cavaleiro: saiu de jogo sem morrer: quando voltar, evita a morte de novo", function(M, FS4) por(M, 1, CAVALEIRO, 1) bate(M, 1, 1) M.passar(0.3) eq(D(M).headlessRevived, true, "evitou") FS4.TableAPI.discardCard(M.obj(CAVALEIRO), "MONSTER", false) M.passar(3) por(M, 1, CAVALEIRO, 1) bate(M, 1, 1) M.passar(0.3) eq(hp(M, 1), 2, "evitou de novo") end)
T("Cavaleiro: quem ajuda da o golpe e ele evita; Eutanasia a parte, morre uma vez so", function(M, FS4) por(M, 1, CAVALEIRO, 2) luta(M) FS4.Combat.addHelper("Red") ataca(M, 6) resolve(M, 6) eq(hp(M, 1), 2, "evitou") eq(lutando(M), true, "segue") end)

-- Quem ajuda nao e o "jogador atacante" --------------------------------------------------------------------------------------
local function comAjuda(M, g, v) por(M, 1, g, v) luta(M) M.G.FS4.Combat.addHelper("Red") end
T("Ajudante: 'jogador atacante' e so o ativo (Enxame, Ossudo, Hornfel)", function(M)
    comAjuda(M, ENXAME) ataca(M, 6) resolve(M, 5) eq(vida(M, "Red"), 2, "Enxame nao fere Red") eq(vida(M, "Blue"), 2, "nem Blue")
end)
T("Ajudante: Ossudo nao ganha ataque com o 1 dele", function(M) comAjuda(M, OSSUDO) ataca(M, 6) if not topo(M) then return error("Ossudo morreu cedo") end local a = D(M).combat.monsterAtk resolve(M, 1) eq(lutando(M) and D(M).combat.monsterAtk, a, "ataque") end)
T("Ajudante: Hornfel nao previne o dano nele", function(M) comAjuda(M, HORNFEL) ataca(M, 6) local v = vida(M, "Red") resolve(M, 1) eq(vida(M, "Red") < v, true, "Red sofreu") eq(vida(M, "Blue"), 2, "Blue") end)
T("Ajudante: O Inchado fere cada nao ativo; Cogumelo so reage ao atacante", function(M)
    daVida(M, "Red", 2) daVida(M, "Green", 2) comAjuda(M, INCHADO) ataca(M, 6) resolve(M, 1) eq(vida(M, "Blue"), 2, "Blue ativo") eq(vida(M, "Green"), 1, "Green") M.G.FS4.Combat.endCombat("x", true) daVida(M, "Red", 2) daVida(M, "Green", 2) comAjuda(M, COGUMELO, 3) ataca(M, 6) resolve(M, 1) eq(vida(M, "Blue"), 2, "Blue") eq(vida(M, "Green"), 2, "Cogumelo")
end, TRES)
T("Ajudante: Cabeca do Keeper cobra de quem feriu; Preguica pune quem matou", function(M)
    M.contador("Red", "Moedas").call("FS4_alterarMoedas", { delta = 5 }) M.contador("Blue", "Moedas").call("FS4_alterarMoedas", { delta = 5 }) comAjuda(M, KEEPER, 9) local r, b = moedas(M, "Red"), moedas(M, "Blue") ataca(M, 6) eq(moedas(M, "Blue"), b - 2, "Blue") resolve(M, 6) eq(moedas(M, "Red"), r - 2, "Red") eq(moedas(M, "Blue"), b - 2, "Blue so uma vez") M.G.FS4.Combat.endCombat("x", true)
    efeito(M, "Red", { kind = "drawLoot", amount = 2 }) efeito(M, "Blue", { kind = "drawLoot", amount = 2 }) comAjuda(M, PREGUICA, 2) local h, c = mao(M, "Blue"), moedas(M, "Blue") ataca(M, 6) resolve(M, 6) M.passar(3) eq(mao(M, "Red"), 0, "Red descartou") eq(mao(M, "Blue"), h, "Blue nao") eq(moedas(M, "Blue"), c + 3, "recompensa do ativo")
end)
T("Ajudante: depois do dado do Duque das Moscas, quem ajuda rola sozinho", function(M) comAjuda(M, DUQUE) ataca(M, 6) eq(topo(M) and topo(M).monsterRoll ~= nil, true, "dado do Duque") resolve(M, 4) eq(topo(M) and topo(M).fightRoll, "helper", "Red rola") end)
T("Tudo junto: Assombracao, Rivalidade e Irmas Vis no mesmo ataque", function(M)
    item(M, "Blue", RIVAL) por(M, 1, IRMAS, 2) por(M, 2, ASSOMBRA) rivaliza(M, "Blue", "Red") luta(M) aponta(M, "Red") local r = tesouros(M, "Red") rola(M, { 6, 1 }) opta(M, "6", "Red") M.dado = { 6, 1 } resolve(M) M.dado = nil opta(M, "6", "Green") resolve(M) M.passar(6) eq(lutando(M), false, "morreu") eq(tesouros(M, "Red"), r + 2, "recompensa da Rivalidade e tesouro das Irmas")
end, TRES)

print(ok .. " ok, " .. falhas .. " falhas")
if falhas > 0 then error(falhas .. " teste(s) falharam", 0) end
