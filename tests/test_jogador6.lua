-- Etapa 6 do plano: jogador ataca jogador, no save compilado com os contadores reais.
-- O texto da carta e a regra.   python tests/run_real.py test_jogador6.lua [parte do nome]
local FACADA, SATAN, SEREIA, LUXURIA = "5a83e1", "75f5ab", "7b3f82", "a0f6af"
local BR3, BR4, BR5, NEUTRA, TAXA, SALALUX, OLHO, DIVINA, GUERRA = "acbda9", "f22bf0", "752abe", "1daf45", "37ced0", "3471e4", "6b1bc9", "ca240a", "fb5660"
local COMUM, COMUM2, KRAMPUS, ASSOMBRA, RIVAL, SOBRA, GAPER = "f198c7", "c8a342", "2196fc", "bebd38", "398bf0", "3003de", "fa258e"
local ALMA1, ALMA2 = "91d04a", "9604ef"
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
local ITEM1, ITEM2, ITEM3 = "004a9d", "33bd1b", "0a5c97"
local MAGICO, FOGO, BANDAID, FOLHA, ROSA, ABADDON, SACOLA = "8f2d43", "93e5b2", "888900", "51ccef", "4da4b2", "e78eb0", "e53888"
local function daAlma(M, c, guid, i) local p = M.G.PONTOS[c][i or 17] M.trazer(guid, { p[1], 1.9, p[3] }, 180) M.passar(1) end
local function daMoedas(M, c, n) M.contador(c, "Moedas").call("FS4_alterarMoedas", { delta = n - moedas(M, c) }) M.passar(0.5) end
-- O botao da tela: aparece so quando da para atacar alguem
local function botao(M) M.G.FS4.HUD.refreshAll() return M.ui["fs4_pvp_bar.active"] == "true" end
local function clica(M, c) M.G.FS4_UI_AttackPlayer(M.Player[c or "Blue"]) M.passar(0.3) end
local function atacaJ(M, quem, c) clica(M, c) if mira(M, c) and mira(M, c).effect.kind == "attackPlayer" then aponta(M, quem, c) end end
local function emLuta(M) return lutando(M) and D(M).combat.targetColor or nil end
local function precisa(M) return (M.G.FS4.Combat.getShownStats(D(M).combat)) end
local function morte(M, c) return D(M).pendingDeaths[c] end
local function escolheItem(M, c, i) M.G.FS4_UI_DeathDestroyItem(M.Player[c], nil, "fs4_death_item_" .. c .. "_" .. (i or 1)) M.passar(1.5) end
local function dono(M, g) local o = M.obj(g) return o and M.G.FS4.CardButtons.findCardOwner(o) or nil end
local function bomba(M, de, em, n) M.G.FS4.CardEngine.applyEffectToPlayer(de, em, { kind = "dealDamage", amount = n or 1 }, "Bomba!") M.passar(0.5) end
local function executa(M, de, em) M.G.FS4.CardEngine.applyEffectToPlayer(de, em, { kind = "killPlayer" }, "XIII. Morte") M.passar(0.5) end
local function evento(M, s) M.porMonstro(s or 2, LUXURIA) M.passar(1) M.G.FS4.Combat.startAttack(s or 2, "Blue") M.passar(2.5) end
local function espada(M, c) return tonumber(M.mostra(c, "Ataque")) end

-- Declarar ------------------------------------------------------------------------------------------------------------------
T("Declarar: sem carta que permita, nao ha botao nem ataque", function(M, FS4) eq(botao(M), false, "botao") clica(M) eq(lutando(M), false, "luta") eq(FS4.Combat.startPlayerAttack("Red", "Blue"), false, "direto") eq(D(M).attacksRemaining, 1, "ataques") end)
T("Sereia: o botao aparece, o ativo escolhe quem, 4+ e gasta o ataque", function(M)
    por(M, 1, SEREIA) eq(botao(M), true, "botao") clica(M) eq(#mira(M).players, 2, "alvos") aponta(M, "Green") eq(emLuta(M), "Green", "alvo") eq(precisa(M), 4, "evasao") eq(D(M).attacksRemaining, 0, "ataques") eq(D(M).attacksDeclaredThisTurn, 1, "declarados") eq(botao(M), false, "some na luta")
    M.G.FS4.Combat.endCombat("x", true) eq(botao(M), false, "sem ataque sobrando") vira(M) eq(botao(M), true, "volta para o proximo")
end, TRES)
T("Sereia: com 2 jogadores vai direto; 3 erra e 4 acerta", function(M) por(M, 1, SEREIA) clica(M) eq(emLuta(M), "Red", "alvo") ataca(M, 3) eq(vida(M, "Red"), 2, "Red") eq(vida(M, "Blue"), 1, "Blue") ataca(M, 4) eq(vida(M, "Red"), 1, "Red ferido") eq(vida(M, "Blue"), 1, "Blue") end)
T("Mega Satan: jogadores podem ser atacados com 4+", function(M) por(M, 1, SATAN) atacaJ(M, "Red") eq(emLuta(M), "Red", "alvo") eq(precisa(M), 4, "evasao") end)
for g, n in pairs({ [BR3] = 3, [BR4] = 4, [BR5] = 5 }) do
    T("Battle Royale " .. n .. "+: permite atacar com esse numero e o aviso de manual saiu", function(M, FS4)
        sala(M, g) atacaJ(M, "Red") eq(emLuta(M), "Red", "alvo") eq(precisa(M), n, "evasao") daVida(M, "Blue", 9) ataca(M, n - 1) eq(vida(M, "Red"), 2, "errou") ataca(M, n) eq(vida(M, "Red"), 1, "acertou")
        FS4.Rooms.onRoomRevealed(M.obj(g), "Blue") M.passar(1) for _, l in ipairs(D(M).log) do if (tostring(l.title) .. tostring(l.reason)):lower():find("manual", 1, true) then error("aviso: " .. l.title) end end
    end)
end
T("Facada: so o dono, so contra quem tem mais almas, 3+", function(M)
    item(M, "Blue", FACADA) eq(botao(M), false, "empate") daAlma(M, "Green", ALMA1) eq(botao(M), true, "Green tem mais") clica(M) eq(emLuta(M), "Green", "unico alvo") eq(precisa(M), 3, "evasao") M.G.FS4.Combat.endCombat("x", true)
    vira(M) daAlma(M, "Blue", ALMA2) eq(botao(M), false, "Red nao tem a Facada")
end, TRES)
T("Facada: empatou em almas, nao pode", function(M) item(M, "Blue", FACADA) daAlma(M, "Red", ALMA1) daAlma(M, "Blue", ALMA2) eq(botao(M), false, "botao") clica(M) eq(lutando(M), false, "luta") end)
T("Permissao: vale o efeito criado por ultimo, e saindo ele volta o outro", function(M)
    por(M, 1, SEREIA) atacaJ(M, "Red") eq(precisa(M), 4, "Sereia") M.G.FS4.Combat.endCombat("x", true) sala(M, BR5) D(M).attacksRemaining = 9 atacaJ(M, "Red") eq(precisa(M), 5, "Sala depois") M.G.FS4.Combat.endCombat("x", true)
    item(M, "Blue", FACADA) daAlma(M, "Red", ALMA1) M.passar(1.5) atacaJ(M, "Red") eq(precisa(M), 3, "Facada por ultimo") M.G.FS4.Combat.endCombat("x", true) salva(M) atacaJ(M, "Red") eq(precisa(M), 3, "depois de carregar") M.G.FS4.Combat.endCombat("x", true)
    M.trazer(FACADA, { 60, 2, 60 }) M.passar(2) atacaJ(M, "Red") eq(precisa(M), 5, "volta a Sala")
end)
T("Permissao: a Facada so conta para quem tem mais almas; os outros seguem a Sereia", function(M) por(M, 1, SEREIA) M.passar(1.5) item(M, "Blue", FACADA) daAlma(M, "Red", ALMA1) M.passar(1.5) atacaJ(M, "Green") eq(precisa(M), 4, "Green") M.G.FS4.Combat.endCombat("x", true) D(M).attacksRemaining = 1 atacaJ(M, "Red") eq(precisa(M), 3, "Red") end, TRES)
T("Permissao: monstro morto ou coberto e Sala trocada deixam de permitir", function(M)
    por(M, 1, SEREIA) eq(botao(M), true, "Sereia") por(M, 1, COMUM) eq(botao(M), false, "coberta") sala(M, BR3) eq(botao(M), true, "Sala") sala(M, NEUTRA) eq(botao(M), false, "trocada")
    por(M, 2, SEREIA) bate(M, 2, 99) M.passar(5) eq(botao(M), false, "morta")
end)
T("Permissao: a janela de alvo aberta fecha quando a carta sai ou o turno passa", function(M) por(M, 1, SEREIA) clica(M) eq(mira(M) ~= nil, true, "aberta") clica(M) eq(#(D(M).pendingTargetQueue.Blue or {}), 0, "clique duplo") por(M, 1, COMUM) M.passar(2) eq(mira(M), nil, "fechou") por(M, 2, SEREIA) clica(M) vira(M) eq(mira(M), nil, "turno passou") end, TRES)
T("Declarar: morto nao pode ser atacado nem atacar; fora da vez nao", function(M, FS4)
    por(M, 1, SEREIA) daVida(M, "Red", 0) clica(M) eq(emLuta(M), "Green", "so sobra Green") FS4.Combat.endCombat("x", true) D(M).attacksRemaining = 1 eq(FS4.Combat.startPlayerAttack("Red", "Blue"), false, "morto") eq(FS4.Combat.startPlayerAttack("Blue", "Green"), false, "fora da vez") eq(FS4.Combat.startPlayerAttack("Blue", "Blue"), false, "a si")
    daVida(M, "Green", 0) eq(botao(M), false, "ninguem vivo")
end, TRES)
T("Declarar: nao durante outra luta nem depois de passar a vez", function(M, FS4) por(M, 1, SEREIA) por(M, 2, COMUM) luta(M, 2) eq(botao(M), false, "botao") eq(FS4.Combat.startPlayerAttack("Red", "Blue"), false, "outra luta") eq(alvo(M), COMUM, "luta") FS4.Combat.endCombat("x", true) D(M).phase = "FIM" D(M).attacksRemaining = 1 eq(FS4.Combat.startPlayerAttack("Red", "Blue"), false, "FIM") end)
T("Declarar: sem ataque sobrando, nao; na luta com jogador, nao se ataca monstro", function(M, FS4) por(M, 1, SEREIA) por(M, 2, COMUM) D(M).attacksRemaining = 0 clica(M) eq(lutando(M), false, "sem ataque") D(M).attacksRemaining = 2 clica(M) luta(M, 2) eq(emLuta(M), "Red", "continua Red") clica(M) eq(D(M).attacksRemaining, 1, "clique duplo nao gasta") end)

-- A luta --------------------------------------------------------------------------------------------------------------------
T("Luta: o ataque e os bonus de cada um valem, iguais a espadinha", function(M)
    por(M, 1, SEREIA) daVida(M, "Red", 9) daVida(M, "Blue", 9) efeito(M, "Red", { kind = "tempAttackBonus", amount = 2 }) efeito(M, "Blue", { kind = "tempAttackBonus", amount = 1 }) clica(M) M.G.FS4.HUD.refreshAll()
    local r, b = espada(M, "Red"), espada(M, "Blue") eq(r, 3, "espadinha Red") eq(b, 2, "espadinha Blue") ataca(M, 1) eq(vida(M, "Blue"), 9 - r, "Red bate") ataca(M, 6) eq(vida(M, "Red"), 9 - b, "Blue bate")
end)
T("Luta: item de ataque do atacado conta e modificador de monstro nao", function(M) por(M, 1, SEREIA) por(M, 2, "689c91") daVida(M, "Blue", 9) item(M, "Red", "c8a151") clica(M) eq(precisa(M), 4, "Pedro nao muda") M.passar(1.5) local r = espada(M, "Red") ataca(M, 2) eq(vida(M, "Blue"), 9 - r, "dano") eq(r, 2, "Enxofre") end)
T("Luta: o painel mostra o atacado, a vida, o dado e o ataque dele", function(M) por(M, 1, SEREIA) daVida(M, "Red", 5) clica(M) M.G.FS4.HUD.refreshAll() local t = M.ui.fs4_combat_info or "" eq(t:find(M.G.FS4.Config.getPlayerLabel("Red"), 1, true) ~= nil, true, "nome em: " .. t) eq(t:find("HP 5", 1, true) ~= nil, true, "vida em: " .. t) eq(t:find("4+", 1, true) ~= nil, true, "dado em: " .. t) daVida(M, "Red", 3) M.G.FS4.HUD.refreshAll() eq((M.ui.fs4_combat_info):find("HP 3", 1, true) ~= nil, true, "acompanha") end)
T("Luta: escudo previne dos dois lados e gasta", function(M) por(M, 1, SEREIA) D(M).damagePreventByColor = { Red = 1, Blue = 1 } clica(M) ataca(M, 6) eq(vida(M, "Red"), 2, "Red protegido") ataca(M, 6) eq(vida(M, "Red"), 1, "Red sem escudo") ataca(M, 1) eq(vida(M, "Blue"), 2, "Blue protegido") ataca(M, 1) eq(vida(M, "Blue"), 1, "Blue sem escudo") end)
T("Luta: vida temporaria do atacado conta", function(M) por(M, 1, SEREIA) efeito(M, "Red", { kind = "tempLife", amount = 2 }) local v = vida(M, "Red") clica(M) ataca(M, 6) eq(vida(M, "Red"), v - 1, "Red") eq(emLuta(M), "Red", "segue") end)
T("Luta: Folha Mordida protege o atacado; Calo nao (e dano de combate)", function(M) por(M, 1, SEREIA) item(M, "Red", FOLHA) clica(M) ataca(M, 6) eq(vida(M, "Red"), 2, "Folha") M.trazer(FOLHA, { 60, 2, 60 }) M.passar(1) item(M, "Red", "ead2d0", 5) ataca(M, 6) eq(vida(M, "Red"), 1, "Calo") end)
T("Luta: Mente em Chamas dobra no 6 de quem ataca e no 1 contra ela", function(M) por(M, 1, SEREIA) daVida(M, "Red", 9) daVida(M, "Blue", 9) item(M, "Blue", FOGO) clica(M) ataca(M, 6) eq(vida(M, "Red"), 7, "dobrou") ataca(M, 1) eq(vida(M, "Blue"), 7, "dobrou contra") end)
T("Luta: Bola de Band-Aids vale para os dois lados (dado 3)", function(M) sala(M, BR3) item(M, "Red", BANDAID) clica(M) ataca(M, 3) eq(vida(M, "Red"), 2, "acertou com 3") ataca(M, 4) eq(vida(M, "Red"), 1, "4") end)
T("Luta: O Magico, a cada dano de combate, 1 em OUTRO", function(M) por(M, 1, SEREIA) daVida(M, "Red", 9) item(M, "Blue", MAGICO) atacaJ(M, "Red") ataca(M, 6) local t = mira(M) or error("sem janela") for _, p in ipairs(t.players) do if p.color == "Red" then error("pode escolher o proprio atacado") end end aponta(M, "Green") eq(vida(M, "Green"), 1, "Green") end, TRES)
T("Luta: Olho Rosa devolve 1 ao jogador que feriu com 1", function(M) por(M, 1, SEREIA) daVida(M, "Blue", 9) item(M, "Blue", ROSA) clica(M) ataca(M, 1) eq(vida(M, "Red"), 1, "devolveu") ataca(M, 2) eq(vida(M, "Red"), 1, "so no 1") end)
T("Luta: Eutanasia fala de monstro e nao mata jogador", function(M) por(M, 1, SEREIA) daVida(M, "Red", 9) item(M, "Blue", "e0d2d6") clica(M) ataca(M, 5) ataca(M, 5) eq(vida(M, "Red"), 7, "Red") end)
T("Luta: Respingo, recompensa e contagem de monstro morto nao disparam", function(M) por(M, 1, SEREIA) daVida(M, "Red", 1) clica(M) local a, m, h = almas(M, "Blue"), moedas(M, "Blue"), mao(M, "Blue") ataca(M, 6) M.passar(4) eq(vida(M, "Red"), 0, "Red") eq(almas(M, "Blue"), a, "alma") eq(moedas(M, "Blue"), m, "moedas") eq(mao(M, "Blue"), h, "loot") eq(D(M).monsterDiedThisTurn, false, "monstro morreu") end)

-- Morte ---------------------------------------------------------------------------------------------------------------------
T("Morte: o atacado morre, a luta acaba, a pena vem uma vez so", function(M) por(M, 1, SEREIA) daMoedas(M, "Red", 5) item(M, "Red", ITEM1) item(M, "Red", ITEM2, 5) daVida(M, "Red", 1) clica(M) ataca(M, 6) eq(lutando(M), false, "luta") eq(moedas(M, "Red"), 4, "moeda") eq(#morte(M, "Red").items, 2, "itens") eq(D(M).activeColor, "Blue", "turno segue") escolheItem(M, "Red") escolheItem(M, "Red") M.passar(1) eq(tesouros(M, "Red"), 1, "destruiu um so") end)
T("Morte: a Sereia nao faz entregar o item", function(M) por(M, 1, SEREIA) item(M, "Red", ITEM1) daVida(M, "Red", 1) clica(M) ataca(M, 6) escolheItem(M, "Red") eq(dono(M, ITEM1), nil, "destruido") eq(tesouros(M, "Blue"), 0, "Blue") end)
T("Morte: o atacante morre e o turno pode acabar", function(M, FS4) por(M, 1, SEREIA) daVida(M, "Blue", 1) clica(M) ataca(M, 1) eq(vida(M, "Blue"), 0, "Blue") eq(lutando(M), false, "luta") eq(morte(M, "Blue") ~= nil, true, "painel") M.G.FS4_UI_DeathEndTurn(M.Player.Blue, nil, "fs4_death_end_Blue") M.passar(6) eq(D(M).activeColor, "Red", "passou") eq(vida(M, "Blue"), 2, "curou") end)
T("Morte: Carta Santa no atacado evita a morte e a luta segue", function(M) por(M, 1, SEREIA) daMoedas(M, "Red", 5) daVida(M, "Red", 1) D(M).holyCardPreventDeath = { Red = true } clica(M) ataca(M, 6) eq(vida(M, "Red"), 1, "vida") eq(moedas(M, "Red"), 5, "sem pena") eq(emLuta(M), "Red", "segue") ataca(M, 6) eq(vida(M, "Red"), 0, "agora morre") end)
T("Morte: efeito que mata cobra a pena uma vez so, e a Carta Santa segura", function(M) daMoedas(M, "Red", 5) executa(M, "Blue", "Red") eq(vida(M, "Red"), 0, "morreu") eq(moedas(M, "Red"), 4, "uma moeda") executa(M, "Blue", "Red") eq(moedas(M, "Red"), 4, "ja morto") daMoedas(M, "Green", 5) D(M).holyCardPreventDeath = { Green = true } executa(M, "Blue", "Green") eq(vida(M, "Green") > 0, true, "salva") eq(moedas(M, "Green"), 5, "sem pena") end, TRES)
T("Morte: Abaddon no atacado: um dano, uma morte, uma pena", function(M) por(M, 1, SEREIA) daMoedas(M, "Red", 5) item(M, "Red", ABADDON) daVida(M, "Red", 1) clica(M) ataca(M, 6) eq(vida(M, "Red"), 0, "morreu") eq(moedas(M, "Red"), 4, "moeda") eq(lutando(M), false, "luta") end)
T("Morte: o atacado morre por outro motivo no meio: a luta e a rolagem somem", function(M) por(M, 1, SEREIA) clica(M) rola(M, 6) eq(pilha(M), 1, "rolou") bomba(M, "Blue", "Red", 2) M.passar(0.5) eq(lutando(M), false, "luta") eq(pilha(M), 0, "Pilha") eq(D(M).phase, "ACAO", "fase") end)

-- Facada: matar -------------------------------------------------------------------------------------------------------------
T("Facada: matar em luta, com bomba ou com efeito que mata da 1 loot cada", function(M)
    item(M, "Blue", FACADA) daAlma(M, "Red", ALMA1) daVida(M, "Red", 1) local h = mao(M, "Blue") clica(M) ataca(M, 6) M.passar(1) eq(mao(M, "Blue"), h + 1, "luta") bomba(M, "Blue", "Green", 2) M.passar(1) eq(mao(M, "Blue"), h + 2, "bomba") executa(M, "Blue", "Yellow") M.passar(1) eq(mao(M, "Blue"), h + 3, "efeito")
end, QUATRO)
T("Facada: morte causada por outro, por monstro ou por bomba dos outros nao da loot", function(M)
    item(M, "Blue", FACADA) local h = mao(M, "Blue") bomba(M, "Red", "Green", 2) M.G.FS4.CardEngine.applyEffectToPlayer("Blue", "Yellow", { kind = "killPlayer" }, "Satan! (6) — Escolha Jogador p/ Morrer") M.passar(1) eq(vida(M, "Yellow"), 0, "Yellow") eq(mao(M, "Blue"), h, "loot")
end, QUATRO)
T("Facada: dano em area e Coracao Negro contam para quem usou", function(M) item(M, "Blue", FACADA) daVida(M, "Blue", 9) daVida(M, "Red", 1) daVida(M, "Green", 1) local h = mao(M, "Blue") efeito(M, "Blue", { kind = "damageAllPlayers", amount = 1 }) eq(mao(M, "Blue"), h + 2, "dois mortos") end, TRES)
T("Facada: o dono atacado que mata o atacante ganha 1 loot", function(M) por(M, 1, SEREIA) item(M, "Red", FACADA) daVida(M, "Blue", 1) local h = mao(M, "Red") clica(M) ataca(M, 1) M.passar(1) eq(mao(M, "Red"), h + 1, "Red") end)

-- Battle Royale e Luxuria: entrega do item ---------------------------------------------------------------------------------------
T("Battle Royale: o atacado que morre escolhe o item e da ao ativo", function(M)
    sala(M, BR3) item(M, "Red", ITEM1) item(M, "Red", ITEM2, 5) daVida(M, "Red", 1) clica(M) ataca(M, 6) local n = 0 for i, it in ipairs(morte(M, "Red").items) do if it.guid == ITEM2 then n = i end end eq(M.ui["fs4_death_status_Red"]:find("dar", 1, true) ~= nil, true, "texto") escolheItem(M, "Red", n) escolheItem(M, "Red", 1)
    eq(dono(M, ITEM2), "Blue", "entregue") eq(dono(M, ITEM1), "Red", "o outro fica") M.passar(2) eq(tesouros(M, "Blue"), 1, "Blue")
end)
T("Battle Royale: clique duplo entrega um item so", function(M)
    sala(M, BR3) item(M, "Red", ITEM1) item(M, "Red", ITEM2, 5) daVida(M, "Red", 1) clica(M) ataca(M, 6)
    M.G.FS4_UI_DeathDestroyItem(M.Player.Red, nil, "fs4_death_item_Red_1") M.G.FS4_UI_DeathDestroyItem(M.Player.Red, nil, "fs4_death_item_Red_2") M.passar(3)
    eq(tesouros(M, "Blue"), 1, "itens do Blue")
end)
T("Battle Royale: o item que saiu da mesa com o painel aberto nao conta como entregue", function(M)
    sala(M, BR3) item(M, "Red", ITEM1) item(M, "Red", ITEM2, 5) daVida(M, "Red", 1) clica(M) ataca(M, 6)
    local fora = morte(M, "Red").items[1].guid M.trazer(fora, { 60, 2, 60 }) M.passar(1) escolheItem(M, "Red", 1)
    eq(morte(M, "Red").destroyedItem, false, "ainda deve") eq(#morte(M, "Red").items, 1, "lista refeita") escolheItem(M, "Red", 1) eq(tesouros(M, "Blue"), 1, "entregou o outro")
end)
T("Battle Royale: vale para qualquer morte no turno de quem foi atacado, nao dos outros", function(M)
    sala(M, BR3) item(M, "Red", ITEM1) item(M, "Green", ITEM2) atacaJ(M, "Red") M.G.FS4.Combat.endCombat("fugiu", true) salva(M) bomba(M, "Green", "Red", 2) bomba(M, "Red", "Green", 2) escolheItem(M, "Red") escolheItem(M, "Green") eq(dono(M, ITEM1), "Blue", "atacado da") eq(dono(M, ITEM2), nil, "o outro destroi")
end, TRES)
T("Battle Royale: no turno seguinte nao vale mais", function(M) sala(M, BR3) item(M, "Red", ITEM1) atacaJ(M, "Red") vira(M) eq(D(M).activeColor, "Red", "vez") vira(M) bomba(M, "Blue", "Red", 2) escolheItem(M, "Red") eq(dono(M, ITEM1), nil, "destruido") end)
T("Battle Royale: Sala trocada antes da morte: destroi normalmente", function(M) sala(M, BR3) item(M, "Red", ITEM1) atacaJ(M, "Red") M.G.FS4.Combat.endCombat("x", true) sala(M, NEUTRA) bomba(M, "Blue", "Red", 2) escolheItem(M, "Red") eq(dono(M, ITEM1), nil, "destruido") end)
T("Battle Royale: sem item ou so com eterno, nada trava", function(M, FS4) sala(M, BR3) daVida(M, "Red", 1) local et for g in M.G.pairs(M.G.ITENS) do if M.obj(g) or true then et = g break end end item(M, "Red", et, 3) clica(M) ataca(M, 6) eq(#morte(M, "Red").items, 0, "itens") eq(morte(M, "Red").destroyedItem, true, "resolvido") escolheItem(M, "Red") eq(preso(M), false, "turno") vira(M) eq(D(M).activeColor, "Red", "passou") end)
T("Battle Royale: maldicao que fica nao e item", function(M, FS4) sala(M, BR3) local m for g, e in M.G.pairs(FS4.CardsDB) do if e.tipo == "MALDICAO" and e.maldicaoAoMorrer == "manter" then m = m or g end end if not m then return end item(M, "Red", m) daVida(M, "Red", 1) clica(M) ataca(M, 6) eq(#morte(M, "Red").items, 0, "itens") end)
T("Battle Royale: entregar nao e destruir (Sacola do Almoco vai inteira)", function(M) sala(M, BR3) item(M, "Red", SACOLA) daVida(M, "Red", 1) clica(M) ataca(M, 6) escolheItem(M, "Red") eq(dono(M, SACOLA), "Blue", "Sacola") end)
T("Battle Royale: o atacante que morre destroi o dele, nao da", function(M) sala(M, BR3) item(M, "Blue", ITEM1) daVida(M, "Blue", 1) clica(M) ataca(M, 1) escolheItem(M, "Blue") eq(dono(M, ITEM1), nil, "destruido") end)
T("Battle Royale: salvar e carregar com o painel de morte aberto", function(M) sala(M, BR3) item(M, "Red", ITEM1) daVida(M, "Red", 1) clica(M) ataca(M, 6) salva(M) escolheItem(M, "Red") eq(dono(M, ITEM1), "Blue", "entregue") end)

T("Luxuria (evento): escolhe, ataque adicional obrigatorio com 4+", function(M)
    evento(M) eq(vida(M, "Green"), 2, "sem dano de graca") eq(preso(M), true, "falta escolher") aponta(M, "Green") eq(D(M).attacksRemaining, 2, "ataques") eq(preso(M), true, "falta atacar") eq(botao(M), true, "botao") clica(M) eq(emLuta(M), "Green", "so Green") eq(precisa(M), 4, "evasao") eq(preso(M), false, "cumpriu") M.G.FS4.Combat.endCombat("x", true) eq(botao(M), false, "nao permite de novo") vira(M) eq(D(M).activeColor, "Red", "passou")
end, TRES)
T("Luxuria (evento): o ataque adicional nao serve para outro alvo", function(M, FS4)
    evento(M) por(M, 1, COMUM) luta(M, 1) eq(alvo(M), COMUM, "o ataque normal e livre") FS4.Combat.endCombat("x", true) luta(M, 1) eq(lutando(M), false, "o adicional nao") eq(FS4.Combat.attackTopDeck("Blue", 1), false, "nem o baralho") clica(M) eq(emLuta(M), "Red", "Red") eq(D(M).attacksRemaining, 0, "acabou")
end)
T("Luxuria (evento): quem morre neste turno entrega o item, mesmo fora da luta", function(M) item(M, "Red", ITEM1) evento(M) salva(M) bomba(M, "Blue", "Red", 2) escolheItem(M, "Red") eq(dono(M, ITEM1), "Blue", "entregue") M.passar(1.5) eq(preso(M), false, "sem alvo, sem obrigacao") eq(D(M).attacksRemaining, 1, "o adicional some") end)
T("Luxuria (evento): X nao fecha, salvar reabre", function(M, FS4) evento(M) FS4.CardEngine.closeTargetPicker("Blue") eq(mira(M) ~= nil, true, "X") D(M).pendingTargets = {} salva(M) M.passar(3) aponta(M, "Red") eq(D(M).attacksRemaining, 2, "ataques") eq(mira(M), nil, "fechou") end, TRES)
T("Luxuria (evento): ninguem vivo para atacar: nada acontece", function(M) daVida(M, "Red", 0) evento(M) eq(preso(M), false, "preso") eq(D(M).attacksRemaining, 1, "ataques") end)
T("Luxuria (evento): no turno seguinte acabou tudo", function(M, FS4) evento(M) FS4.TurnEngine.passTurn("Blue", true) M.passar(6) eq(D(M).activeColor, "Red", "vez") eq(preso(M, "Red"), false, "Red livre") eq(botao(M), false, "botao") item(M, "Blue", ITEM1) bomba(M, "Red", "Blue", 2) escolheItem(M, "Blue") eq(dono(M, ITEM1), nil, "destruido") end)

-- Mega Satan: vitoria ---------------------------------------------------------------------------------------------------------
T("Mega Satan: unico vivo no fim do turno vence, antes da cura", function(M) por(M, 1, SATAN) daVida(M, "Red", 0) daVida(M, "Green", 0) vira(M) eq(D(M).winnerColor, "Blue", "vencedor") end, TRES)
T("Mega Satan: com outro vivo, ou o ativo morto, ninguem vence", function(M) por(M, 1, SATAN) daVida(M, "Red", 0) vira(M) eq(D(M).winnerColor, nil, "Green vivo") M.passar(1) eq(vida(M, "Red"), 2, "curou") daVida(M, D(M).activeColor, 0) daVida(M, "Green", 0) vira(M) eq(D(M).winnerColor, nil, "ativo morto") end, TRES)
T("Mega Satan: sem ele em jogo ninguem vence por isso", function(M) daVida(M, "Red", 0) vira(M) eq(D(M).winnerColor, nil, "vencedor") end)
T("Mega Satan: matar o ultimo na luta e passar a vez vence", function(M) por(M, 1, SATAN) daVida(M, "Red", 1) clica(M) ataca(M, 6) vira(M) eq(D(M).winnerColor, "Blue", "vencedor") end)

-- Convivencia com as etapas 4 e 5 -----------------------------------------------------------------------------------------------
T("Taxa: atacar jogador tambem paga", function(M) por(M, 1, SEREIA) sala(M, TAXA) daAlma(M, "Blue", ALMA1) daMoedas(M, "Blue", 5) daMoedas(M, "Red", 0) clica(M) eq(moedas(M, "Blue"), 3, "Blue") eq(moedas(M, "Red"), 2, "Red") eq(emLuta(M), "Red", "luta") end)
T("Taxa: sem moedas nao ataca, e o ataque da Luxuria nao prende", function(M) sala(M, TAXA) daAlma(M, "Blue", ALMA1) daMoedas(M, "Blue", 0) evento(M) clica(M) eq(lutando(M), false, "luta") eq(preso(M), false, "preso") end)
T("Bencao do Olho Interior: olha as cartas antes de atacar o jogador", function(M) por(M, 1, SEREIA) sala(M, OLHO) clica(M) eq(lutando(M), false, "olha antes") eq(D(M).looks.Blue ~= nil, true, "olhando") M.G.FS4.DeckLook.confirm("Blue") M.passar(4) clica(M) eq(emLuta(M), "Red", "luta") end)
T("Luxuria de Sangue (Sala): 1o ataque do turno contra jogador tambem da outro", function(M) por(M, 1, SEREIA) sala(M, SALALUX) clica(M) eq(D(M).attacksRemaining, 1, "ataque extra") end)
T("Intervencao Divina e Sobra de Olho nao perguntam no ataque a jogador", function(M) por(M, 1, SEREIA) por(M, 2, COMUM) sala(M, DIVINA) item(M, "Red", SOBRA) clica(M) eq(emLuta(M), "Red", "direto") eq(escolha(M), nil, "Blue") eq(escolha(M, "Red"), nil, "Red") end)
T("Assombracao: a jogada contra jogador sao 2 dados", function(M) por(M, 1, SEREIA) por(M, 2, ASSOMBRA) clica(M) rola(M, { 6, 1 }) opta(M, "6", "Red") resolve(M) eq(vida(M, "Red"), 1, "vale o 6") end)
local function rivaliza(M, quem) M.G.FS4.GroupFights.askRival("Blue", "Rivalidade") M.passar(0.3) aponta(M, quem) end
T("Rivalidade: outro ataca junto o jogador; o proprio atacado nao ataca a si mesmo", function(M)
    por(M, 1, SEREIA) daVida(M, "Red", 9) rivaliza(M, "Green") atacaJ(M, "Red") ataca(M, 6) eq(topo(M) and topo(M).ownerColor, "Green", "Green rola") resolve(M, 6) eq(vida(M, "Red"), 7, "os dois") ataca(M, 6) local v = vida(M, "Green") resolve(M, 1) eq(vida(M, "Green"), v - 1, "Red devolve") M.G.FS4.Combat.endCombat("x", true)
    D(M).attacksRemaining = 1 rivaliza(M, "Red") atacaJ(M, "Red") ataca(M, 6) eq(pilha(M), 0, "Red nao rola")
end, TRES)
T("Krampus: atacar jogador nao cumpre e ele vem primeiro; a Luxuria pode vir antes", function(M) por(M, 1, KRAMPUS) por(M, 2, SEREIA) clica(M) eq(lutando(M), false, "Krampus primeiro") por(M, 3, COMUM) evento(M, 3) atacaJ(M, "Red") eq(emLuta(M), "Red", "devidos em qualquer ordem") eq(preso(M), true, "Krampus continua") M.G.FS4.Combat.endCombat("x", true) luta(M, 1) eq(alvo(M), KRAMPUS, "Krampus") end)
T("Gaper e Luxuria: cada ataque devido tem o seu alvo", function(M, FS4) FS4.Combat.requireDeckAttack("Blue", "Gaper") evento(M) eq(D(M).attacksRemaining, 3, "ataques") D(M).attacksRemaining = 2 por(M, 1, SEREIA) luta(M, 1) eq(lutando(M), false, "monstro nao") clica(M) eq(emLuta(M), "Red", "Red") FS4.Combat.endCombat("x", true) clica(M) eq(lutando(M), false, "o do baralho nao") end)

-- Bordas ----------------------------------------------------------------------------------------------------------------------
T("Bordas: salvar e carregar no meio da luta", function(M) por(M, 1, SEREIA) clica(M) rola(M, 6) salva(M) eq(emLuta(M), "Red", "luta") resolve(M, 6) eq(vida(M, "Red"), 1, "acertou") ataca(M, 6) eq(vida(M, "Red"), 0, "morreu") eq(lutando(M), false, "acabou") end)
T("Bordas: clique duplo em rolar da uma rolagem", function(M) por(M, 1, SEREIA) clica(M) rola(M, 6) rola(M, 6) eq(pilha(M), 1, "Pilha") end)
T("Bordas: fim do turno e fim no meio encerram a luta", function(M, FS4) por(M, 1, SEREIA) clica(M) rola(M, 6) vira(M) eq(lutando(M), false, "luta") eq(pilha(M), 0, "Pilha") eq(vida(M, "Blue"), 2, "Blue") clica(M, "Red") eq(emLuta(M), "Blue", "agora Red ataca") efeito(M, "Red", { kind = "theFoolEndTurn", force = true }) M.passar(6) eq(D(M).activeColor, "Blue", "vez") eq(lutando(M), false, "acabou") end)
T("Bordas: cancelar o ataque devolve; efeito que fala de monstro nao cancela", function(M) por(M, 1, SEREIA) clica(M) efeito(M, "Blue", { kind = "emergencyContact" }) eq(emLuta(M), "Red", "Contato de emergencia") efeito(M, "Blue", { kind = "cancelCombatAndExtraAttack" }) eq(lutando(M), false, "cancelou") eq(D(M).attacksRemaining, 1, "devolveu") eq(info(M, 1).guid, SEREIA, "Sereia no lugar") end)
T("Bordas: o atacado sai da mesa: a luta acaba sozinha", function(M) por(M, 1, SEREIA) atacaJ(M, "Red") D(M).activePlayers = { "Blue", "Green" } M.passar(2.5) eq(lutando(M), false, "luta") end, TRES)
T("Bordas: a permissao sai no meio: a luta ja declarada continua", function(M) por(M, 1, SEREIA) clica(M) bate(M, 1, 99) M.passar(4) eq(emLuta(M), "Red", "luta") eq(precisa(M), 4, "evasao") ataca(M, 6) eq(vida(M, "Red"), 1, "Red") end)
T("Bordas: matar o monstro do lado durante a luta nao confunde", function(M) por(M, 1, SEREIA) por(M, 2, COMUM) clica(M) bate(M, 2, 1) M.passar(0.5) eq(emLuta(M), "Red", "luta") bate(M, 2, 99) M.passar(5) eq(emLuta(M), "Red", "segue") eq(vida(M, "Red"), 2, "Red") end)

print(ok .. " ok, " .. falhas .. " falhas")
if falhas > 0 then error(falhas .. " teste(s) falharam", 0) end
