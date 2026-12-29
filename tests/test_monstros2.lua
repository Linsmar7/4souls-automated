-- Etapa 2 do plano, bloco B: 11 monstros que so existiam no papel, no save compilado com os contadores reais.
-- O texto da carta e a regra.   python tests/run_real.py test_monstros2.lua [parte do nome]
local ANEL, NULO, PERNAS, HORNFEL, LARVAO, DUQUE = "2a4389", "45c819", "7853da", "7d6d63", "c8a342", "d41fb9"
local GLOBIN, DELIRIO, GURDY, GORFADOR, COCO = "d6a9a9", "a82bb7", "b080e7", "b14f19", "411ed6"
local COMUM = "f198c7" -- 8 de vida, 3+
local FILTRO = ARGS[1]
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

local TRES = { "Blue", "Red", "Green" }
local function vida(M, c) return M.G.FS4.TableAPI.getLife(c) end
local function daVida(M, c, v) M.contador(c, "Vida").call("setValue", v) M.passar(0.3) end
local function mao(M, c) return #M.Player[c].getHandObjects() end
local function info(M, s) return M.G.FS4.Combat.getMonsterInfo(s) end
local function hp(M, s) return info(M, s).vida end
local function pilha(M) return M.G.FS4.Stack.count() end
local function por(M, s, guid, vidaM) M.porMonstro(s, guid) M.passar(2.5) eq(info(M, s).guid, guid, "preparo do slot " .. s) if vidaM then info(M, s).counter.call("setValue", vidaM) M.passar(0.2) end end
local function luta(M, s) M.G.FS4.Combat.startAttack(s or 1, "Blue") eq(M.G.FS4.Combat.isActive(), true, "luta") end
local function rola(M, n) M.dado = n M.G.FS4.Combat.rollAttackDie("Blue") M.dado = nil end
local function resolve(M, n) local t = M.G.FS4.Stack.peek() if not t then error("Pilha vazia", 2) end if n then t.rollBase, t.rollMod = n, 0 end M.G.FS4.Stack.resolveTop("Blue") M.passar(0.3) end
local function ataca(M, n) rola(M, n) eq(M.G.FS4.Stack.peek() and M.G.FS4.Stack.peek().rollSource, "COMBATE", "rolagem de ataque") resolve(M) end
local function precisa(M) rola(M, 1) local t = M.G.FS4.Stack.peek().title M.G.FS4.Stack.clearAll("Blue") return t:match("%d+") end
local function bomba(M, s, n) M.G.FS4.CardEngine.openTargetPicker("Blue", "Bomba", { kind = "dealDamage", amount = n }, "chooseMonster")
    for i, m in ipairs(M.G.FS4.State.data.pendingTargets.Blue.monsters) do if m.slotId == s then M.G.FS4.CardEngine.applyPickedTarget("Blue", "m", i) end end M.passar(0.3) end
local function dadoMonstro(M, m) local t = M.G.FS4.Stack.peek() eq(t and t.type, "ROLAGEM", m or "o jogador ativo rola") eq(t.rollSource ~= "COMBATE", true, "nao e ataque") eq(t.ownerColor, "Blue", "quem rola") end
local function salva(M) M.G.FS4.State.deserialize(M.G.FS4.State.serialize()) end
local function vira(M) M.G.FS4_UI_EndTurn(M.Player[M.G.FS4.State.data.activeColor]) M.passar(6) end

-- Anel de Moscas ------------------------------------------------------------------------------------
local function anel(M) por(M, 1, ANEL, 9) luta(M) end
T("Anel de Moscas: ataque 3 rouba 1 loot do jogador escolhido", function(M, FS4)
    for _, c in ipairs({ "Red", "Green" }) do FS4.TableAPI.drawLootToPlayer(c, 2, nil, true) end M.passar(2) anel(M)
    local b, r, g = mao(M, "Blue"), mao(M, "Red"), mao(M, "Green")
    ataca(M, 3) local pt = FS4.State.data.pendingTargets.Blue
    eq(pt ~= nil, true, "abre a escolha") eq(#pt.players, 2, "so os outros") eq(pt.players[2].color, "Green", "ordem")
    FS4.CardEngine.applyPickedTarget("Blue", "p", 2) M.passar(1)
    eq(mao(M, "Blue"), b + 1, "Blue") eq(mao(M, "Green"), g - 1, "Green") eq(mao(M, "Red"), r, "Red") eq(hp(M, 1), 8, "o ataque tambem acerta")
end, TRES)
T("Anel de Moscas: com um so jogador possivel rouba direto; 2 e 4 nao roubam", function(M, FS4)
    FS4.TableAPI.drawLootToPlayer("Red", 3, nil, true) M.passar(2) daVida(M, "Blue", 9) anel(M) local r = mao(M, "Red")
    ataca(M, 2) ataca(M, 4) M.passar(1) eq(mao(M, "Red"), r, "2 e 4") ataca(M, 3) M.passar(1) eq(mao(M, "Red"), r - 1, "3")
end)
T("Anel de Moscas: vale o resultado final do dado", function(M, FS4)
    FS4.TableAPI.drawLootToPlayer("Red", 3, nil, true) M.passar(2) anel(M) local r = mao(M, "Red")
    rola(M, 3) FS4.Stack.modifyTopRoll(1, "Blue") resolve(M) M.passar(1) eq(mao(M, "Red"), r, "3+1")
    rola(M, 4) FS4.Stack.modifyTopRoll(-1, "Blue") resolve(M) M.passar(1) eq(mao(M, "Red"), r - 1, "4-1")
end)
T("Anel de Moscas: parado em outro slot nao rouba; ninguem com loot nao trava", function(M, FS4)
    FS4.TableAPI.drawLootToPlayer("Red", 3, nil, true) M.passar(2) por(M, 1, ANEL) por(M, 2, COMUM) luta(M, 2) local r = mao(M, "Red")
    ataca(M, 3) M.passar(1) eq(mao(M, "Red"), r, "outro monstro") FS4.Combat.endCombat("x", true)
    for _, c in ipairs(M.Player.Red.getHandObjects()) do FS4.TableAPI.discardCard(c, "LOOT", true) end M.passar(1)
    luta(M, 1) ataca(M, 3) eq(FS4.State.data.pendingTargets.Blue, nil, "sem alvo")
end)

-- Larvao ------------------------------------------------------------------------------------------------
T("Larvao: ataque 1 cura 2, sem passar da vida maxima, e o dano ao jogador continua", function(M, FS4)
    daVida(M, "Blue", 9) por(M, 1, LARVAO, 1) luta(M) ataca(M, 1) eq(hp(M, 1), 3, "1+2") eq(vida(M, "Blue"), 8, "Blue") eq(FS4.State.data.combat.monsterHP, 3, "barra")
    ataca(M, 1) eq(hp(M, 1), 4, "teto") ataca(M, 2) eq(hp(M, 1), 4, "2 nao cura")
end)
T("Larvao: em outro slot nao cura", function(M) daVida(M, "Blue", 9) por(M, 1, LARVAO, 1) por(M, 2, COMUM) luta(M, 2) ataca(M, 1) eq(hp(M, 1), 1, "vida") end)
T("fim do turno continua curando o monstro inteiro", function(M) por(M, 1, LARVAO, 1) vira(M) eq(hp(M, 1), 4, "vida") end)

-- Pernas Longas do Papai ----------------------------------------------------------------------------------
T("Pernas Longas: cada ataque 1 da +1 de dado a todos ate o fim do turno", function(M, FS4)
    daVida(M, "Blue", 9) por(M, 1, PERNAS) por(M, 2, COMUM) luta(M) eq(precisa(M), "4", "antes")
    ataca(M, 1) eq(precisa(M), "5", "um") salva(M) ataca(M, 1) eq(precisa(M), "6", "dois")
    FS4.Combat.endCombat("x", true) luta(M, 2) eq(precisa(M), "5", "o outro monstro tambem (3+2)")
    FS4.Combat.endCombat("x", true) vira(M) vira(M) luta(M, 2) eq(precisa(M), "3", "turno novo")
end)
T("Pernas Longas: em outro slot nao conta", function(M) daVida(M, "Blue", 9) por(M, 1, PERNAS) por(M, 2, COMUM) luta(M, 2) ataca(M, 1) eq(precisa(M), "3", "dado") end)

-- Hornfel -----------------------------------------------------------------------------------------------------
T("Hornfel: o dano de combate e prevenido e 1 vai para um jogador aleatorio", function(M, FS4)
    for _, c in ipairs(TRES) do daVida(M, c, 30) end por(M, 1, HORNFEL) FS4.State.data.combat = { active = false } luta(M)
    FS4.State.data.combat.monsterAtk = 3 FS4.State.data.damagePreventByColor = {}
    local levou = { Blue = 0, Red = 0, Green = 0 }
    for i = 1, 24 do
        local a = {} for _, c in ipairs(TRES) do a[c] = vida(M, c) end
        ataca(M, 2) local soma = 0
        for _, c in ipairs(TRES) do local d = a[c] - vida(M, c) soma = soma + d levou[c] = levou[c] + d end
        eq(soma, 1, "dano total na rolagem " .. i)
    end
    for _, c in ipairs(TRES) do eq(levou[c] > 0, true, c .. " pode ser sorteado") end
end, TRES)
T("Hornfel: nao gasta o escudo de quem ataca quando o sorteado e outro", function(M, FS4)
    for _, c in ipairs(TRES) do daVida(M, c, 30) end por(M, 1, HORNFEL) luta(M)
    for _ = 1, 12 do FS4.State.data.damagePreventByColor = { Blue = 1 } local b = vida(M, "Blue") local o = vida(M, "Red") + vida(M, "Green") ataca(M, 2)
        eq(vida(M, "Blue"), b, "Blue") if o > vida(M, "Red") + vida(M, "Green") then eq(FS4.State.data.damagePreventByColor.Blue, 1, "escudo intacto") end end
end, TRES)
T("Hornfel: sorteado que morre e o proprio atacante encerra a luta sem erro", function(M, FS4)
    daVida(M, "Blue", 1) por(M, 1, HORNFEL) luta(M) for _ = 1, 20 do if vida(M, "Blue") == 0 or not FS4.Combat.isActive() then break end daVida(M, "Red", 5) ataca(M, 2) end
    M.passar(1) eq(vida(M, "Blue"), 0, "vida") eq(FS4.Combat.isActive(), false, "luta")
end)

-- Nulo ----------------------------------------------------------------------------------------------------------
T("Nulo: jogada sim, jogada nao; errar tambem conta", function(M, FS4)
    daVida(M, "Blue", 9) por(M, 1, NULO, 9) luta(M)
    ataca(M, 5) eq(hp(M, 1), 8, "1a") ataca(M, 5) eq(hp(M, 1), 8, "2a") salva(M) ataca(M, 5) eq(hp(M, 1), 7, "3a")
    ataca(M, 1) eq(vida(M, "Blue"), 8, "a 4a errou e fere o jogador") ataca(M, 5) eq(hp(M, 1), 6, "5a")
end)
T("Nulo: dano que nao vem de ataque sempre fere", function(M) por(M, 1, NULO, 9) luta(M) ataca(M, 5) bomba(M, 1, 1) eq(hp(M, 1), 7, "bomba 1") bomba(M, 1, 1) eq(hp(M, 1), 6, "bomba 2") ataca(M, 5) eq(hp(M, 1), 6, "a 2a jogada continua sem ferir") end)
T("Nulo: volta a contar do comeco se sair de jogo", function(M, FS4)
    por(M, 1, NULO, 9) luta(M) ataca(M, 5) FS4.Combat.endCombat("x", true)
    M.trazer(NULO, { 0, 2, 60 }) M.passar(1) FS4.HUD.refreshAll() por(M, 2, NULO, 9) luta(M, 2) ataca(M, 5) eq(hp(M, 2), 8, "primeira de novo")
end)

-- Duque das Moscas ------------------------------------------------------------------------------------------------
T("Duque: dano de ataque so entra depois da rolagem do jogador ativo; 1 previne", function(M, FS4)
    por(M, 1, DUQUE) luta(M) ataca(M, 5) dadoMonstro(M) eq(hp(M, 1), 4, "esperando") resolve(M, 1) eq(hp(M, 1), 4, "prevenido") eq(pilha(M), 0, "pilha")
    ataca(M, 5) resolve(M, 2) eq(hp(M, 1), 3, "2 nao previne") eq(FS4.State.data.combat.monsterHP, 3, "barra")
end)
T("Duque: vale o resultado final e nao da para atacar de novo com o dado na Pilha", function(M, FS4)
    por(M, 1, DUQUE) luta(M) ataca(M, 5) FS4.Stack.peek().rollBase = 1 FS4.Stack.peek().rollMod = 0 FS4.Stack.modifyTopRoll(1, "Red")
    eq(FS4.Combat.rollAttackDie("Blue"), false, "novo ataque") eq(pilha(M), 1, "pilha") resolve(M) eq(hp(M, 1), 3, "1+1 nao previne")
end)
T("Duque: bomba, area e clique direito tambem rolam", function(M, FS4)
    por(M, 1, DUQUE, 9) bomba(M, 1, 3) dadoMonstro(M, "bomba") eq(hp(M, 1), 9, "esperando") resolve(M, 1) eq(hp(M, 1), 9, "bomba prevenida") bomba(M, 1, 3) resolve(M, 4) eq(hp(M, 1), 6, "bomba")
    FS4.CardEngine.executeEffect({ kind = "damageAllMonsters", amount = 1 }, "Blue", "area") dadoMonstro(M, "area") resolve(M, 5) eq(hp(M, 1), 5, "area")
    luta(M) FS4.CardEngine.executeEffect({ kind = "damageCombatMonster", amount = 1 }, "Blue", "x") dadoMonstro(M, "na luta") resolve(M, 5) eq(hp(M, 1), 4, "na luta")
    FS4.CardEngine.resolveHighPriestessRoll("Blue", 2, { kind = "m", slotId = 1, name = "Duque" }, "II") dadoMonstro(M, "Sacerdotisa") resolve(M, 5) eq(hp(M, 1), 2, "Sacerdotisa")
end)
T("Duque: morre pelo dado, paga a recompensa e acaba a luta; matar direto nao rola", function(M, FS4)
    por(M, 1, DUQUE, 1) luta(M) local m = mao(M, "Blue") ataca(M, 5) eq(FS4.Combat.isActive(), true, "ainda vivo") salva(M) resolve(M, 3) M.passar(4)
    eq(FS4.Combat.isActive(), false, "luta") eq(mao(M, "Blue"), m + 2, "recompensa") eq(FS4.TableAPI.countPlayerSouls("Blue"), 1, "alma")
end)
T("Duque: efeito que mata nao e dano", function(M, FS4)
    por(M, 1, DUQUE) FS4.CardEngine.openTargetPicker("Blue", "Morte", { kind = "killMonster" }, "chooseMonster") FS4.CardEngine.applyPickedTarget("Blue", "m", 1) M.passar(4)
    eq(pilha(M), 0, "sem rolagem") eq(FS4.TableAPI.countPlayerSouls("Blue"), 1, "morreu")
end)
T("Duque: luta encerrada com o dado na Pilha descarta o dano de combate", function(M, FS4)
    por(M, 1, DUQUE) luta(M) ataca(M, 5) FS4.Combat.endCombat("fugiu", true) while pilha(M) > 0 do resolve(M, 6) end eq(hp(M, 1), 4, "vida")
end)
T("Duque: a bomba continua valendo se a luta acabar; e some se ele sair do slot", function(M, FS4)
    por(M, 1, DUQUE) luta(M) bomba(M, 1, 1) FS4.Combat.endCombat("fugiu", true) resolve(M, 6) eq(hp(M, 1), 3, "bomba")
    bomba(M, 1, 1) por(M, 1, COMUM) resolve(M, 6) eq(hp(M, 1), 8, "quem cobriu o Duque nao leva o dano")
end)

-- Globin ----------------------------------------------------------------------------------------------------------------
T("Globin: chegar a 1 de vida faz o ativo rolar; 5-6 cura 2 e pode acontecer de novo", function(M, FS4)
    por(M, 1, GLOBIN, 2) luta(M) ataca(M, 5) dadoMonstro(M) eq(hp(M, 1), 1, "vida") eq(FS4.Combat.rollAttackDie("Blue"), false, "espera o dado") salva(M) resolve(M, 5) eq(hp(M, 1), 3, "curou") eq(FS4.State.data.combat.monsterHP, 3, "barra")
    ataca(M, 5) eq(pilha(M), 0, "3 para 2 nao rola") ataca(M, 5) dadoMonstro(M) resolve(M, 6) eq(hp(M, 1), 3, "de novo")
end)
for _, n in ipairs({ 1, 4 }) do T("Globin: " .. n .. " faz sofrer 1 e morrer, com recompensa ao jogador ativo", function(M, FS4)
    por(M, 1, GLOBIN, 2) luta(M) local m = mao(M, "Blue") ataca(M, 5) dadoMonstro(M) resolve(M, n) M.passar(4) eq(FS4.Combat.isActive(), false, "luta") eq(mao(M, "Blue"), m + 3, "recompensa")
end) end
T("Globin: dano fora da luta tambem dispara; morrer direto ou pular o 1 nao", function(M, FS4)
    por(M, 1, GLOBIN) bomba(M, 1, 3) dadoMonstro(M) resolve(M, 5) eq(hp(M, 1), 3, "curou") bomba(M, 1, 3) eq(pilha(M), 0, "morreu sem rolar")
end)
T("Globin: se morrer antes de o dado resolver, nada acontece", function(M, FS4)
    por(M, 1, GLOBIN, 2) bomba(M, 1, 1) dadoMonstro(M) bomba(M, 1, 1) M.passar(5) local s = info(M, 1).guid local v = hp(M, 1) resolve(M, 2) eq(info(M, 1).guid, s, "slot") eq(hp(M, 1), v, "o novo monstro nao sofre")
end)

-- Delirio --------------------------------------------------------------------------------------------------------------------
T("Delirio: os outros monstros tem +1 de dado, ele nao", function(M, FS4)
    por(M, 1, DELIRIO) por(M, 2, COMUM) luta(M, 2) eq(precisa(M), "4", "outro") FS4.Combat.endCombat("x", true) luta(M, 1) eq(precisa(M), "4", "ele mesmo")
end)
T("Delirio: vale cobrindo outro monstro e deixa de valer coberto", function(M, FS4)
    por(M, 2, COMUM) por(M, 1, ANEL) por(M, 1, DELIRIO) luta(M, 2) eq(precisa(M), "4", "cobrindo") FS4.Combat.endCombat("x", true) por(M, 1, LARVAO) luta(M, 2) eq(precisa(M), "3", "coberto")
end)
local function ordem(M) local t = {} for _, c in ipairs(M.G.FS4.TableAPI.getDeckObject("MONSTER").getObjects()) do t[#t + 1] = c.guid end return t end
T("Delirio: morto, vira a 6a carta do baralho e as outras ficam na mesma ordem", function(M, FS4)
    por(M, 1, DELIRIO, 1) luta(M) local antes = ordem(M) ataca(M, 5) M.passar(10) local agora = ordem(M)
    eq(info(M, 1).guid, antes[1], "a carta do topo repos o slot") eq(#agora, #antes, "cartas") for i = 1, 4 do eq(agora[i], antes[i + 1], "posicao " .. i) end
    eq(agora[5], DELIRIO, "6a antes de repor o slot") eq(agora[6], antes[6], "a seguinte")
    eq(#FS4.State.data.stack, 0, "pilha") eq(FS4.DeckLook.isHeld("MONSTER"), false, "baralho liberado")
end)
T("Delirio: com menos de 5 cartas no baralho vai para o fundo", function(M, FS4)
    por(M, 1, DELIRIO, 1) M.passar(1) local d = FS4.TableAPI.getDeckObject("MONSTER") while #d.getObjects() > 3 do d.takeObject({ position = { 60, 2, 60 }, smooth = false }) end M.passar(1)
    luta(M) ataca(M, 5) M.passar(10) local o = ordem(M) eq(#o, 3, "cartas") eq(o[3], DELIRIO, "fundo")
end)

-- Gurdy Jr. e Gorfador Psi Amaldicoado -----------------------------------------------------------------------------------------
local ITEM -- um item que ativa, sem efeito no combate
local function ativa(M, cor) ITEM = ITEM or "33bd1b" for g, c in pairs(M.G.FS4.CardsDB) do if c.tipo == "TESOURO" and c.subtipo == "ATIVO" and M.G.FS4.CardButtons.isActivatable(g) and c.nome == "O D20" then ITEM = g end end
    local o = M.darItem(cor, 4, ITEM) M.passar(2) M.girar(o, cor) M.passar(1) return o end
local function pers(M, cor) for _, g in ipairs({ "783629" }) do local p = M.G.PONTOS[cor][1] local o = M.trazer(g, { p[1], 1.9, p[3] }, M.G.FS4.Config.COLOR_INFO[cor].rotY) M.passar(2) M.girar(o, cor) M.passar(1) return end end
T("Gurdy Jr.: quem o ataca sofre 1 ao ativar um item", function(M) daVida(M, "Blue", 9) por(M, 1, GURDY) luta(M) ativa(M, "Blue") eq(vida(M, "Blue"), 8, "Blue") eq(pilha(M) > 0, true, "o item foi para a Pilha") end)
T("Gurdy Jr.: sem luta contra ele, ou outro jogador ativando, nada", function(M, FS4)
    daVida(M, "Blue", 9) daVida(M, "Red", 9) por(M, 1, GURDY) por(M, 2, COMUM) luta(M, 2) ativa(M, "Blue") eq(vida(M, "Blue"), 9, "lutando com outro") FS4.Combat.endCombat("x", true) FS4.Stack.clearAll("Blue") luta(M, 1) M.trazer(ITEM, { 0, 2, 60 }) M.passar(1.5) ativa(M, "Red") eq(vida(M, "Red"), 9, "Red") eq(vida(M, "Blue"), 9, "Blue")
end)
T("Gurdy Jr.: personagem nao e item", function(M) daVida(M, "Blue", 9) por(M, 1, GURDY) luta(M) pers(M, "Blue") eq(pilha(M) > 0, true, "ativou o personagem") eq(vida(M, "Blue"), 9, "Blue") end)
T("Gurdy Jr.: habilidade paga ($) de item tambem e ativar", function(M, FS4)
    daVida(M, "Blue", 9) FS4.TableAPI.changeCoins("Blue", 20) local g for k, d in M.G.pairs(FS4.CustomCards.DEFS) do local c = FS4.CardsDB[k] if not g and c and c.tipo == "TESOURO" and d.paid and d.paid[1] and d.paid[1].costType == "coins" then g = k end end
    por(M, 1, GURDY) luta(M) local o = M.darItem("Blue", 4, g) M.passar(2) FS4.CardButtons.handlePayClick(o, "Blue", 1) M.passar(0.5) eq(pilha(M), 1, "pagou") eq(vida(M, "Blue"), 8, "Blue")
end)
T("Gorfador Psi: qualquer jogador que ativar item sofre 1, sem luta; em jogo mesmo cobrindo outro", function(M)
    daVida(M, "Red", 9) daVida(M, "Blue", 9) por(M, 2, COMUM) por(M, 2, GORFADOR) ativa(M, "Red") eq(vida(M, "Red"), 8, "Red") eq(vida(M, "Blue"), 9, "Blue")
end)
T("Gorfador Psi: coberto nao age; personagem nao conta", function(M)
    daVida(M, "Red", 9) por(M, 2, GORFADOR) pers(M, "Red") eq(vida(M, "Red"), 9, "personagem") por(M, 2, COMUM) ativa(M, "Red") eq(vida(M, "Red"), 9, "coberto")
end)

-- Cocozinhos -------------------------------------------------------------------------------------------------------------------------
T("Cocozinhos: so o 2 fere, e a 2a jogada de ataque do turno cancela o ataque depois do dano", function(M, FS4)
    daVida(M, "Blue", 9) por(M, 1, COCO, 5) luta(M) ataca(M, 6) eq(hp(M, 1), 5, "6 nao fere") eq(FS4.Combat.isActive(), true, "1a jogada") salva(M) ataca(M, 2) eq(hp(M, 1), 4, "2 fere") eq(FS4.Combat.isActive(), false, "cancelado") eq(FS4.State.data.attacksRemaining, 0, "o ataque foi gasto")
    bomba(M, 1, 1) eq(hp(M, 1), 3, "bomba fere")
end)
T("Cocozinhos: a 2a jogada errada fere o jogador antes de cancelar; a 3a do turno nao cancela", function(M, FS4)
    daVida(M, "Blue", 9) por(M, 1, COCO, 5) luta(M) ataca(M, 6) ataca(M, 1) eq(vida(M, "Blue"), 7, "dano") eq(FS4.Combat.isActive(), false, "cancelado") luta(M) ataca(M, 6) eq(FS4.Combat.isActive(), true, "3a")
end)
T("Cocozinhos: conta a jogada feita contra outro monstro; em outro slot nao cancela", function(M, FS4)
    por(M, 1, COCO, 5) por(M, 2, COMUM) luta(M, 2) ataca(M, 5) ataca(M, 5) eq(FS4.Combat.isActive(), true, "outro monstro") FS4.State.data.attackRollsThisTurn = 1 FS4.Combat.endCombat("x", true) luta(M, 1) ataca(M, 6) eq(FS4.Combat.isActive(), false, "2a do turno")
end)

-- Casos vizinhos --------------------------------------------------------------------------------------------------------
T("Larvao: morto pela Eutanasia com dois 1 seguidos nao volta a vida", function(M, FS4)
    daVida(M, "Blue", 9) por(M, 1, LARVAO, 4) M.darItem("Blue", 4, "e0d2d6") M.passar(2) luta(M) ataca(M, 1) ataca(M, 1) M.passar(5)
    eq(FS4.Combat.isActive(), false, "luta") eq(info(M, 1).guid ~= LARVAO, true, "saiu do slot")
end)
T("Duque: clique direito no monstro tambem passa pela rolagem", function(M, FS4)
    por(M, 1, DUQUE) M.G.FS4_Board_AttackMonster_1(nil, "Blue", true) M.passar(0.5) dadoMonstro(M) resolve(M, 1) eq(hp(M, 1), 4, "prevenido")
end)
T("Duque: jogador morre com o dado na Pilha e o dano de combate some", function(M, FS4)
    por(M, 1, DUQUE) luta(M) ataca(M, 5) FS4.CardEngine.dealNonCombatDamageToPlayer("Blue", 9, "teste") M.passar(1)
    eq(FS4.Combat.isActive(), false, "luta") while pilha(M) > 0 do resolve(M, 6) end eq(hp(M, 1), 4, "vida")
end)
T("Duque: dano maior que 1 e prevenido ou aplicado inteiro, com uma rolagem so", function(M, FS4)
    por(M, 1, DUQUE) bomba(M, 1, 3) eq(pilha(M), 1, "uma rolagem") resolve(M, 6) eq(hp(M, 1), 1, "vida") eq(pilha(M), 0, "sem repetir")
end)
T("Globin: rolagem que mata fora da luta paga ao jogador ativo", function(M, FS4)
    por(M, 1, GLOBIN) local m = mao(M, "Blue") bomba(M, 1, 3) resolve(M, 1) M.passar(4) eq(mao(M, "Blue"), m + 3, "recompensa")
end)
T("Globin: a habilidade ja na Pilha continua valendo depois da cura do fim do turno", function(M, FS4)
    por(M, 1, GLOBIN) bomba(M, 1, 3) dadoMonstro(M) vira(M) for _ = 1, 5 do if pilha(M) == 0 then break end resolve(M, 1) end eq(hp(M, 1), 3, "4 - 1")
end)
T("Delirio: morto fora da luta por efeito tambem volta em 6o", function(M, FS4)
    por(M, 1, DELIRIO, 1) local antes = ordem(M) bomba(M, 1, 1) M.passar(10) local agora = ordem(M) eq(agora[5], DELIRIO, "posicao") eq(info(M, 1).guid, antes[1], "slot")
end)
T("Delirio: salvar com a carta indo para o baralho nao prende o baralho", function(M, FS4)
    por(M, 1, DELIRIO, 1) bomba(M, 1, 1) salva(M) M.passar(15) eq(FS4.DeckLook.isHeld("MONSTER"), false, "livre")
end)
T("Gurdy Jr.: dano que mata o atacante encerra a luta sem travar", function(M, FS4)
    daVida(M, "Blue", 1) por(M, 1, GURDY) luta(M) ativa(M, "Blue") M.passar(1) eq(vida(M, "Blue"), 0, "vida") eq(FS4.Combat.isActive(), false, "luta")
end)
T("Imune ao 6: o erro continua ferindo quem ataca", function(M)
    daVida(M, "Blue", 9) por(M, 1, "ae9fce") luta(M) ataca(M, 1) eq(vida(M, "Blue") < 9, true, "levou dano") local v = hp(M, 1) ataca(M, 6) eq(hp(M, 1), v, "6 nao fere")
end)

print(ok .. " ok, " .. falhas .. " falhas")
if falhas > 0 then error(falhas .. " teste(s) falharam", 0) end
