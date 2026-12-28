-- Etapa 3 do plano: monstros ao morrer, regras parciais e bugs vizinhos, no save compilado com os contadores reais.
-- O texto da carta e a regra.   python tests/run_real.py test_monstros3.lua [parte do nome]
local PEEP, INCHADO, ENCANTADO, GAPER, CHUVA = "2269e1", "91d04a", "3d2b30", "fa258e", "c89dbb"
local CABECA, PEDRO, GAPERA, OLHOS, OLHOM = "08b04f", "689c91", "9bf212", "0689fc", "f4f3cd"
local CEREBRO, OSSUDO, CORDEIRO, PA, MAO = "2b6f3f", "80914b", "31d3d6", "99e4f7", "38cf60"
local COMUM, COMUM2 = "f198c7", "c8a342"
local COM_ALMA = "a0bbdd"
local ATIVO1, ATIVO2 = "004a9d", "33bd1b"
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
local function mata(M, s, cor) M.G.FS4.Combat.hitMonster({ slotId = s, amount = 99, color = cor or "Blue", source = "teste", name = "alvo" }) end
local function almas(M, c) return M.G.FS4.TableAPI.countPlayerSouls(c) end
local function daAlma(M, c, guid, i) local p = M.G.PONTOS[c][i or 17] M.trazer(guid, { p[1], 1.9, p[3] }, 180) M.passar(1) end
local function escolha(M, c) return M.G.FS4.State.data.pendingChoices[c or "Blue"] end
local function alvo(M, c) return M.G.FS4.State.data.pendingTargets[c or "Blue"] end
local function opta(M, texto, c) c = c or "Blue"
    for _ = 1, 12 do
        for i, o in ipairs((escolha(M, c) or error("sem janela para " .. c, 2)).choices) do
            if o.label:find(texto, 1, true) then M.G.FS4.CardEngine.pickChoice(c, i) M.passar(0.5) return end
        end
        local n = #escolha(M, c).choices if escolha(M, c).choices[n].kind ~= "choicePage" then break end
        M.G.FS4.CardEngine.pickChoice(c, n)
    end
    error("sem opcao '" .. texto .. "'", 2) end
local function mira(M, cor, c) c = c or "Blue" for i, p in ipairs((alvo(M, c) or error("sem alvo para " .. c, 2)).players) do if p.color == cor then M.G.FS4.CardEngine.applyPickedTarget(c, "p", i) M.passar(0.5) return end end error("alvo ausente: " .. cor, 2) end
local function noBaralho(M, g) return M.G.FS4.DeckLook.deckOrder("MONSTER")[g] ~= nil end
local function mostrado(M) return M.G.FS4.Combat.getShownStats(M.G.FS4.Combat.getCurrent()) end
local function dono(M, g) local o = M.obj(g) return o and M.G.FS4.CardButtons.findCardOwner(o) end

-- Espreitador ----------------------------------------------------------------------------------------
T("Espreitador: ao morrer, O Inchado sai do baralho para o slot escolhido; da alma e 1 tesouro", function(M, FS4)
    por(M, 1, PEEP, 1) por(M, 2, COMUM) luta(M) ataca(M, 6) M.passar(5)
    eq(#escolha(M).choices, 2, "slots") eq(info(M, 1).ocupado, false, "o slot espera a escolha") salva(M) opta(M, "Slot 2") M.passar(5)
    eq(info(M, 2).guid, INCHADO, "slot 2") eq(info(M, 1).ocupado, true, "slot 1 reposto") eq(noBaralho(M, INCHADO), false, "saiu do baralho")
    eq(almas(M, "Blue"), 1, "alma") eq(#FS4.Combat.getDestroyableItems("Blue"), 1, "tesouro") eq(FS4.DeckLook.isHeld("MONSTER"), false, "baralho livre")
end)
T("Espreitador: no slot vazio dele, sem gastar outra carta", function(M, FS4)
    por(M, 1, PEEP, 1) por(M, 2, COMUM) mata(M, 1) M.passar(5) opta(M, "vazio") M.passar(5) eq(info(M, 1).guid, INCHADO, "slot 1") eq(info(M, 2).guid, COMUM, "slot 2")
end)
T("Espreitador: morto por bomba durante outra luta, nao oferece o slot atacado", function(M, FS4)
    por(M, 1, PEEP, 1) por(M, 2, COMUM) luta(M, 2) bomba(M, 1, 1) M.passar(6)
    eq(info(M, 1).guid, INCHADO, "slot 1 direto") eq(FS4.Combat.isActive(), true, "a luta continua") eq(info(M, 2).guid, COMUM, "slot 2")
end)
T("Espreitador: sem O Inchado no baralho o slot e reposto normalmente", function(M, FS4)
    M.trazer(INCHADO, { 60, 2, 60 }) M.passar(1) por(M, 1, PEEP, 1) mata(M, 1) M.passar(6) eq(escolha(M), nil, "janela") eq(info(M, 1).ocupado, true, "reposto")
end)
T("Espreitador: se o slot escolhido entrar em luta com a janela aberta, pergunta de novo", function(M, FS4)
    FS4.State.data.monsterSlotsCount = 3 por(M, 1, PEEP, 1) por(M, 2, COMUM) por(M, 3, COMUM2) mata(M, 1) M.passar(5) luta(M, 2) opta(M, "Slot 2") M.passar(1)
    for _, o in ipairs(escolha(M).choices) do eq(o.slotId ~= 2, true, "slot atacado fora") end opta(M, "Slot 3") M.passar(4) eq(info(M, 3).guid, INCHADO, "slot 3")
end)
T("Espreitador: fechar a janela no X nao trava a mesa", function(M, FS4)
    por(M, 1, PEEP, 1) por(M, 2, COMUM) mata(M, 1) M.passar(5) FS4.CardEngine.closeChoice("Blue") M.passar(6) eq(info(M, 1).ocupado, true, "slot 1") eq(noBaralho(M, INCHADO), false, "em jogo")
end)
T("Espreitador: baralho sendo olhado por outro jogador espera a vez", function(M, FS4)
    por(M, 1, PEEP, 1) por(M, 2, COMUM) FS4.CardEngine.executeEffect({ kind = "lookDeck", deckKey = "MONSTER", amount = 3, look = "order" }, "Red", "teste") M.passar(1)
    mata(M, 1) M.passar(5) eq(escolha(M), nil, "espera") FS4.DeckLook.confirm("Red") M.passar(6) opta(M, "Slot 1") M.passar(5) eq(info(M, 1).guid, INCHADO, "slot 1")
end)
T("Espreitador: carregar o jogo entre a morte e a janela retoma a procura", function(M, FS4)
    por(M, 1, PEEP, 1) por(M, 2, COMUM) mata(M, 1) M.passar(5) FS4.State.data.pendingChoices = {} salva(M) FS4.MonstersExtra.resumeSearch() M.passar(1) opta(M, "Slot 1") M.passar(5) eq(info(M, 1).guid, INCHADO, "slot 1")
end)

-- O Mestre da Chuva ----------------------------------------------------------------------------------
T("Mestre da Chuva: ao morrer, procura uma Maldicao e poe no slot", function(M, FS4)
    por(M, 1, CHUVA, 1) por(M, 2, COMUM) mata(M, 1) M.passar(5) eq(#escolha(M).choices, 4, "maldicoes") salva(M) opta(M, "Caça") opta(M, "Slot 1") M.passar(5)
    local tipo, i = FS4.Combat.classifyMonsterSlot(1) eq(tipo, "MALDICAO", "slot 1") eq(i.guid, "abc178", "a escolhida") eq(almas(M, "Blue"), 1, "alma")
end)
T("Mestre da Chuva: rolar 1 da 1 loot a quem rolou; coberto nao", function(M, FS4)
    por(M, 1, CHUVA) local r, b = mao(M, "Red"), mao(M, "Blue") FS4.MonstersExtra.onAnyRollResolved("Red", 1) M.passar(1) eq(mao(M, "Red"), r + 1, "Red") eq(mao(M, "Blue"), b, "Blue")
    por(M, 1, COMUM) FS4.MonstersExtra.onAnyRollResolved("Red", 1) M.passar(1) eq(mao(M, "Red"), r + 1, "coberto")
end)
T("Mestre da Chuva e Espreitador mortos juntos: uma escolha depois da outra", function(M, FS4)
    por(M, 1, CHUVA, 1) por(M, 2, PEEP, 1) FS4.CardEngine.executeEffect({ kind = "damageAllMonsters", amount = 1 }, "Blue", "area") M.passar(6)
    for _ = 1, 4 do if escolha(M) then FS4.CardEngine.pickChoice("Blue", 1) M.passar(6) end end
    eq(escolha(M), nil, "sem janelas") eq(noBaralho(M, INCHADO), false, "O Inchado saiu") eq(info(M, 1).ocupado and info(M, 2).ocupado, true, "slots cheios") eq(almas(M, "Blue"), 2, "almas")
end)

-- Monstro Encantado ----------------------------------------------------------------------------------
T("Monstro Encantado: o jogador ativo escolhe quem ganha a alma e fica com os tesouros", function(M, FS4)
    por(M, 1, ENCANTADO, 1) luta(M) ataca(M, 6) M.passar(5) eq(#alvo(M).players, 2, "so os outros") eq(almas(M, "Blue"), 0, "ninguem ainda") eq(info(M, 1).ocupado, true, "slot reposto")
    FS4.CardEngine.closeTargetPicker("Blue") eq(alvo(M) ~= nil, true, "X nao pula a escolha") salva(M) mira(M, "Green") M.passar(3)
    eq(almas(M, "Green"), 1, "Green") eq(almas(M, "Blue"), 0, "Blue") eq(#FS4.Combat.getDestroyableItems("Blue"), 2, "tesouros")
end, TRES)
T("Monstro Encantado: com 2 jogadores o outro ganha direto, mesmo se foi ele quem matou", function(M)
    por(M, 1, ENCANTADO, 1) mata(M, 1, "Red") M.passar(6) eq(alvo(M), nil, "sem janela") eq(almas(M, "Red"), 1, "Red") eq(almas(M, "Blue"), 0, "Blue")
end)
T("Monstro Encantado: a alma dada pode fazer o outro vencer, e nao quem matou", function(M, FS4)
    FS4.State.data.winSouls = 1 por(M, 1, ENCANTADO, 1) mata(M, 1) M.passar(6) eq(FS4.State.data.winnerColor, "Red", "vencedor")
end)
T("Monstro Encantado: descarte voltou para o baralho com a janela aberta", function(M, FS4)
    por(M, 1, ENCANTADO, 1) mata(M, 1) M.passar(5) local c = M.obj(ENCANTADO) FS4.TableAPI.withCard(ENCANTADO, "MONSTER", function(o) FS4.TableAPI.putInDeck(o, "MONSTER", true) end) M.passar(1)
    mira(M, "Red") M.passar(3) eq(almas(M, "Red"), 1, "Red")
end, TRES)

-- Quem ganha a recompensa -----------------------------------------------------------------------------
T("Bomba de outro jogador: recompensa e alma vao para o jogador ativo", function(M, FS4)
    local b, r = FS4.TableAPI.getCoins("Blue"), FS4.TableAPI.getCoins("Red") por(M, 1, GAPER, 1) mata(M, 1, "Red") M.passar(4) eq(FS4.TableAPI.getCoins("Blue"), b + 3, "Blue") eq(FS4.TableAPI.getCoins("Red"), r, "Red")
    por(M, 1, COM_ALMA, 1) mata(M, 1, "Red") M.passar(4) eq(almas(M, "Blue"), 1, "alma")
end)
T("Ultra Greed: a alma vai para o jogador ativo, nao para quem matou", function(M)
    por(M, 1, "9c8b15", 1) mata(M, 1, "Red") M.passar(5) eq(almas(M, "Red"), 0, "Red") eq(almas(M, "Blue") > 0, true, "alma do Blue")
end)
T("Preguica e Negro Ossudo: o efeito continua em quem matou, nao no jogador ativo", function(M, FS4)
    local b = mao(M, "Blue") por(M, 1, "9604ef", 1) mata(M, 1, "Red") M.passar(5) eq(mao(M, "Red"), 0, "mao do Red") eq(mao(M, "Blue") >= b, true, "mao do Blue")
end)

-- Gaper ------------------------------------------------------------------------------------------------
local function preso(M) return (M.G.FS4.TurnEngine.checkMandatoryAttackBlock("Blue")) end
T("Gaper: morto em ataque 6, ataque adicional obrigatorio no baralho", function(M, FS4)
    por(M, 1, GAPER, 1) por(M, 2, COMUM) luta(M) ataca(M, 6) M.passar(5) eq(preso(M), true, "obrigatorio") eq(FS4.State.data.attacksRemaining, 1, "ataques") salva(M)
    FS4.Combat.startAttack(2, "Blue") eq(FS4.Combat.isActive(), false, "atacar um slot nao serve")
    M.trazer(COMUM2, { 60, 2, 60 }) M.passar(1) FS4.TableAPI.putInDeck(M.obj(COMUM2), "MONSTER", false) M.passar(1)
    FS4.Combat.attackTopDeck("Blue", 2) M.passar(4) eq(FS4.Combat.isActive(), true, "ataca o topo") eq(FS4.State.data.attacksRemaining, 0, "gastou") eq(preso(M), false, "cumprido")
end)
T("Gaper: so no 6 final e so por jogada de ataque", function(M, FS4)
    por(M, 1, GAPER, 1) luta(M) ataca(M, 5) M.passar(5) eq(preso(M), false, "5") M.trazer(GAPER, { 60, 2, 60 }) por(M, 1, GAPER, 1) mata(M, 1) M.passar(5) eq(preso(M), false, "bomba")
    M.trazer(GAPER, { 60, 2, 60 }) por(M, 1, GAPER, 1) luta(M) rola(M, 5) FS4.Stack.modifyTopRoll(1, "Blue") resolve(M) M.passar(5) eq(preso(M), true, "5+1")
end)
T("Gaper: 6 que nao mata nao conta; outro monstro morto com 6 tambem nao", function(M, FS4)
    por(M, 1, GAPER, 2) luta(M) ataca(M, 6) eq(preso(M), false, "ainda vivo") ataca(M, 5) M.passar(5) eq(preso(M), false, "morreu no 5") por(M, 1, COMUM, 1) luta(M) ataca(M, 6) M.passar(5) eq(preso(M), false, "outro")
end)
T("Gaper: a obrigacao some no turno seguinte e se o jogador morrer", function(M, FS4)
    por(M, 1, GAPER, 1) luta(M) ataca(M, 6) M.passar(5) daVida(M, "Blue", 0) eq(preso(M), false, "morto") FS4.State.resetTurnCounters() daVida(M, "Blue", 2) eq(preso(M), false, "turno novo")
end)

-- Cabeca da Morte e Pedro ------------------------------------------------------------------------------
T("Pedro: monstros tem +1 de dado, em jogo; coberto deixa de valer", function(M, FS4)
    por(M, 1, PEDRO) por(M, 2, COMUM) luta(M, 2) eq(precisa(M), "4", "dado") local d, a = mostrado(M) eq(d, 4, "barra") eq(a, tonumber(FS4.State.data.combat.monsterAtk), "ataque igual")
    por(M, 1, COMUM2) eq(precisa(M), "3", "coberto")
end)
T("Cabeca da Morte: monstros tem +1 de ATAQUE, e nao de dado", function(M, FS4)
    daVida(M, "Blue", 9) por(M, 1, CABECA) por(M, 2, COMUM) luta(M, 2) local base = FS4.State.data.combat.monsterAtk eq(precisa(M), "3", "dado") local _, a = mostrado(M) eq(a, base + 1, "barra") ataca(M, 1) eq(vida(M, "Blue"), 9 - base - 1, "dano")
end)
for g, n in pairs({ [PEDRO] = "Pedro", [CABECA] = "Cabeca da Morte" }) do
    T(n .. ": quando outro monstro morre, ele morre, da 1 loot ao ativo e o slot e reposto", function(M, FS4)
        por(M, 1, g) por(M, 2, GAPER, 1) local b = mao(M, "Blue") mata(M, 2, "Red") M.passar(9) eq(mao(M, "Blue"), b + 1, "loot") eq(info(M, 1).ocupado, true, "slot") eq(info(M, 1).guid ~= g, true, "saiu")
    end)
end
T("Pedro e Cabeca da Morte juntos: cada um morre e paga uma vez", function(M, FS4)
    FS4.State.data.monsterSlotsCount = 3 por(M, 1, PEDRO) por(M, 2, CABECA) por(M, 3, GAPER, 1) local b = mao(M, "Blue") mata(M, 3) M.passar(12) eq(mao(M, "Blue"), b + 2, "2 loots") for i = 1, 3 do eq(info(M, i).ocupado, true, "slot " .. i) end
end)
T("Pedro: morre cobrindo outro monstro, e a morte dele nao encerra outra luta", function(M, FS4)
    FS4.State.data.monsterSlotsCount = 3 por(M, 1, COMUM2) por(M, 1, PEDRO) por(M, 2, COMUM) por(M, 3, GAPER, 1) luta(M, 2) bomba(M, 3, 1) M.passar(9) eq(info(M, 1).guid, COMUM2, "o de baixo volta") eq(FS4.Combat.isActive(), true, "luta")
end)

-- Gaper Amaldicoado ------------------------------------------------------------------------------------
T("Gaper Amaldicoado: 4 de qualquer jogador da +1 de ataque aos monstros ativos ate o fim do turno", function(M, FS4)
    daVida(M, "Blue", 9) por(M, 1, GAPERA) por(M, 2, COMUM) luta(M, 2) local _, base = mostrado(M) FS4.MonstersExtra.onAnyRollResolved("Red", 4) FS4.MonstersExtra.onAnyRollResolved("Blue", 3)
    local _, a = mostrado(M) eq(a, base + 1, "barra") salva(M) ataca(M, 1) eq(vida(M, "Blue"), 9 - base - 1, "dano") FS4.MonstersExtra.onAnyRollResolved("Blue", 4) _, a = mostrado(M) eq(a, base + 2, "soma")
    FS4.Combat.endCombat("x", true) por(M, 1, COMUM2) luta(M, 1) _, a = mostrado(M) eq(a, 1, "monstro que chegou depois") FS4.Combat.endCombat("x", true) vira(M) vira(M) luta(M, 2) _, a = mostrado(M) eq(a, base, "turno novo")
end)

-- Olho da Mae Sagrado, Olho da Mamae, Cerebro Sagrado, Ossudo Sagrado -----------------------------------
local function deitado(M, o, c) local d = math.abs((o.getRotation().y - M.G.FS4.Config.COLOR_INFO[c].rotY) % 360) if d > 180 then d = 360 - d end return d > 55 end
T("Olho da Mae Sagrado: quem rolar 2 recarrega um item; sem item virado nao trava", function(M, FS4)
    por(M, 1, OLHOS) FS4.MonstersExtra.onAnyRollResolved("Red", 2) eq(escolha(M, "Red"), nil, "nada virado")
    local o = M.darItem("Red", 4, ATIVO1) local p = M.darItem("Red", 5, ATIVO2) M.passar(2) for _, x in ipairs({ o, p }) do x.setRotation({ 0, FS4.Config.COLOR_INFO.Red.rotY + 90, 0 }) end
    FS4.MonstersExtra.onAnyRollResolved("Red", 3) eq(escolha(M, "Red"), nil, "3 nao") FS4.MonstersExtra.onAnyRollResolved("Red", 2) eq(#escolha(M, "Red").choices, 3, "os 2 itens e a recusa: a carta diz pode") FS4.CardEngine.pickChoice("Red", 1) M.passar(1)
    eq((deitado(M, o, "Red") and 1 or 0) + (deitado(M, p, "Red") and 1 or 0), 1, "um recarregado")
end)
T("Olho da Mamae: morto, o jogador ativo pode olhar a mao de alguem, mesmo se outro matou", function(M, FS4)
    FS4.TableAPI.drawLootToPlayer("Green", 2, nil, true) M.passar(2) por(M, 1, OLHOM) mata(M, 1, "Red") M.passar(4) eq(alvo(M, "Red"), nil, "Red") mira(M, "Green") eq(FS4.State.data.looks.Blue ~= nil, true, "olhando") FS4.DeckLook.confirm("Blue") M.passar(2)
end, TRES)
T("Cerebro Sagrado: 3 de qualquer jogador da -1 de dado a cada monstro ate o fim do turno", function(M, FS4)
    por(M, 1, CEREBRO) por(M, 2, COMUM) luta(M, 2) eq(precisa(M), "3", "antes") FS4.MonstersExtra.onAnyRollResolved("Red", 3) eq(precisa(M), "2", "depois") FS4.Combat.endCombat("x", true) vira(M) vira(M) luta(M, 2) eq(precisa(M), "3", "turno novo")
end)
T("Ossudo Sagrado: quem rolar 6 olha 3 cartas do topo do baralho escolhido", function(M, FS4)
    por(M, 1, OSSUDO) FS4.MonstersExtra.onAnyRollResolved("Red", 6) opta(M, "Loot", "Red") M.passar(1) eq(#FS4.State.data.looks.Red.cards, 3, "cartas") FS4.DeckLook.confirm("Red") M.passar(3)
end)

-- O Cordeiro, Pa da Mamae e Mao Morta ---------------------------------------------------------------------
T("O Cordeiro: o jogador escolhido da uma alma que ele mesmo escolhe", function(M, FS4)
    daAlma(M, "Red", COM_ALMA, 17) daAlma(M, "Red", INCHADO, 18) por(M, 1, CORDEIRO, 1) mata(M, 1) M.passar(5) eq(#alvo(M).players, 1, "so quem tem alma") mira(M, "Red") eq(escolha(M), nil, "nao e o ativo que escolhe")
    salva(M) opta(M, "Inchado", "Red") M.passar(3) eq(almas(M, "Red"), 1, "Red") eq(almas(M, "Blue"), 2, "Blue") eq(M.obj(COM_ALMA) ~= nil, true, "a outra ficou")
end, TRES)
T("O Cordeiro: pode nao escolher ninguem; sem almas na mesa nao abre janela", function(M, FS4)
    por(M, 1, CORDEIRO, 1) mata(M, 1) M.passar(5) eq(alvo(M), nil, "ninguem tem") daAlma(M, "Red", COM_ALMA) M.trazer(CORDEIRO, { 60, 2, 60 }) M.passar(1) por(M, 1, CORDEIRO, 1) mata(M, 1) M.passar(5)
    FS4.CardEngine.closeTargetPicker("Blue") M.passar(1) eq(almas(M, "Red"), 1, "Red")
end)
local function recarrega(M, o, c) o.setRotation({ 0, M.G.FS4.Config.COLOR_INFO[c].rotY, 0 }) end
local function usa(M, o) M.girar(o, "Blue") M.passar(0.5) for _ = 1, 3 do if pilha(M) > 0 then M.G.FS4.Stack.resolveTop("Blue") end end M.passar(1) end
T("Pa da Mamae: entra desativada, uma vez so; rouba uma alma e e destruida", function(M, FS4)
    daAlma(M, "Red", COM_ALMA) local o = M.darItem("Blue", 4, PA) FS4.HUD.refreshAll() M.passar(3) eq(deitado(M, o, "Blue"), true, "desativada") recarrega(M, o, "Blue") FS4.HUD.refreshAll() M.passar(3) eq(deitado(M, o, "Blue"), false, "recarregada continua")
    usa(M, o) mira(M, "Red") M.passar(3) eq(almas(M, "Blue"), 1, "Blue") eq(almas(M, "Red"), 0, "Red") eq(FS4.CardEngine.hasBoardGuid("Blue", PA), false, "destruida")
end)
T("Pa da Mamae: ninguem com alma, ou desistir, nao destroi a carta", function(M, FS4)
    local o = M.darItem("Blue", 4, PA) FS4.HUD.refreshAll() M.passar(3) recarrega(M, o, "Blue") usa(M, o) eq(alvo(M), nil, "sem alvo") eq(dono(M, PA), "Blue", "fica") eq(deitado(M, o, "Blue"), false, "volta a ficar ativa")
    daAlma(M, "Red", COM_ALMA) M.passar(3) usa(M, o) FS4.CardEngine.closeTargetPicker("Blue") M.passar(1) eq(dono(M, PA), "Blue", "desistiu") eq(almas(M, "Red"), 1, "Red")
end)
T("Mao Morta da Mamae: o jogador ativo rouba o item nao eterno que escolher", function(M, FS4)
    M.darItem("Red", 4, "33bd1b") M.darItem("Red", 5, "79568f") M.passar(2) por(M, 1, MAO) mata(M, 1, "Green") M.passar(5) eq(#alvo(M).players, 1, "so quem tem item") mira(M, "Red") eq(#escolha(M).choices, 2, "itens")
    local g = escolha(M).choices[1].targetGuid FS4.CardEngine.pickChoice("Blue", 1) M.passar(2) eq(dono(M, g), "Blue", "roubado")
end, TRES)
T("Mao Morta da Mamae: sem item para roubar nao abre janela", function(M) por(M, 1, MAO) mata(M, 1) M.passar(5) eq(alvo(M), nil, "alvo") end)

-- Tesouros com nome de Maldicao -----------------------------------------------------------------------------
T("Morte do dono: Olho Amaldicoado, Alma Amaldicoada e Maldicao da Torre ficam; Maldicao de verdade sai", function(M, FS4)
    local t = { "f6cf06", "38091b", "5d6998", "abc178" } for i, g in ipairs(t) do M.darItem("Blue", 3 + i, g) end M.passar(2) FS4.Combat.handleCursesOnDeath("Blue") M.passar(2)
    for i = 1, 3 do eq(FS4.CardEngine.hasBoardGuid("Blue", t[i]), true, t[i]) end eq(FS4.CardEngine.hasBoardGuid("Blue", t[4]), false, "Maldicao da Caca")
end)
T("Destruir Maldicao: so oferece Maldicoes de verdade", function(M, FS4)
    M.darItem("Blue", 4, "5d6998") M.darItem("Blue", 5, "abc178") M.passar(2) FS4.CardEngine.executeEffect({ kind = "destroyCurse" }, "Blue", "teste") M.passar(2) eq(escolha(M), nil, "uma so") eq(FS4.CardEngine.hasBoardGuid("Blue", "5d6998"), true, "Torre") eq(FS4.CardEngine.hasBoardGuid("Blue", "abc178"), false, "Caca")
end)

print(ok .. " ok, " .. falhas .. " falhas")
if falhas > 0 then error(falhas .. " teste(s) falharam", 0) end
