-- Etapa 2 do plano, bloco A: quatro eventos de monstro, no save compilado com os contadores reais.
-- O texto da carta e a regra.   python tests/run_real.py test_parte2.lua
local BAU, DEMONIO, TRAICAO, RUSHAR = "afd3ae", "f7773b", "6d97a6", "27049c"
local GUPPY = { ["33bd1b"] = true, ["79568f"] = true, ["975ef5"] = true, ["c4d942"] = true, ["de9ea1"] = true, ["e2eef2"] = true }
local ok, falhas = 0, 0

local function T(nome, f, jogadores)
    local M = MESA.nova({ jogadores = jogadores })
    M.comecar("Blue")
    local certo, e = pcall(f, M, M.G.FS4)
    if certo then M.passar(3) end
    if certo and #M.erros > 0 then certo, e = false, M.erros[1] end
    if certo then ok = ok + 1 else falhas = falhas + 1 end
    print((certo and "ok    " or "FALHA ") .. nome .. (certo and "" or "  -> " .. tostring(e)))
end
local function eq(a, b, m) if a ~= b then error((m or "valor") .. " = " .. tostring(a) .. ", esperado " .. tostring(b), 2) end end

local function vida(M, c) return M.G.FS4.TableAPI.getLife(c) end
local function daVida(M, c, v) M.contador(c, "Vida").call("setValue", v) end
local function maoDe(M, c) return #M.Player[c].getHandObjects() end
local function itensDe(M, c) -- guids nos lugares 4 a 14
    local t = {}
    for i = 4, 14 do
        local p = M.G.PONTOS[c][i]
        local o = M.G.FS4.TableAPI.getTopCardAt({ x = p[1], y = p[2], z = p[3] }, 1.35)
        if o then t[#t + 1] = o.getGUID() end
    end
    return t
end
local function evento(M, slot, guid) M.porMonstro(slot, guid) M.passar(2) M.G.FS4.MonsterEvents.resolve(slot, "Blue") end
local function resolve(M, dado) M.dado = nil local top = M.G.FS4.Stack.peek() if not top then error("nada na Pilha", 2) end if dado then top.rollBase = dado end M.G.FS4.Stack.resolveTop("Blue") end
local function janela(M, c) return M.G.FS4.State.data.pendingChoices[c] end
local escolhe
function escolhe(M, c, texto)
    local pc = janela(M, c)
    if not pc then error("nao abriu janela para " .. c, 2) end
    for i, ch in ipairs(pc.choices) do if ch.label:find(texto, 1, true) then M.G.FS4.CardEngine.pickChoice(c, i) return ch end end
    local ult = pc.choices[#pc.choices] -- mais de 4 opcoes: proxima pagina
    if ult.kind == "choicePage" and ult.offset < #ult.all then M.G.FS4.CardEngine.pickChoice(c, #pc.choices) return escolhe(M, c, texto) end
    error("janela sem a opcao " .. texto, 2)
end
local function mira(M, c, alvo)
    local pt = M.G.FS4.State.data.pendingTargets[c]
    if not pt then error("nao abriu escolha de jogador", 2) end
    for i, p in ipairs(pt.players) do if p.color == alvo then M.G.FS4.CardEngine.applyPickedTarget(c, "p", i) return end end
    error(alvo .. " nao pode ser escolhido", 2)
end
local function ordem(M, chave) local t = {} for _, c in ipairs(M.G.FS4.TableAPI.getDeckObject(chave).getObjects()) do t[#t + 1] = c.guid end return t end
-- Poe as cartas no topo, na ordem pedida
local function topo(M, chave, lista)
    for i = #lista, 1, -1 do
        local c = M.trazer(lista[i], { 0, 9, 40 })
        M.G.FS4.TableAPI.putInDeck(c, chave, false)
        M.passar(0.3)
    end
    local o = ordem(M, chave)
    for i, g in ipairs(lista) do eq(o[i], g, "preparo do baralho, posicao " .. i) end
end
local function noMonte(o, guid)
    if not o then return false end
    if o.tag ~= "Deck" then return o.getGUID() == guid end
    for _, c in ipairs(o.getObjects()) do if c.guid == guid then return true end end
    return false
end
local function descartado(M, guid) return noMonte(M.G.FS4.TableAPI.getDiscardObject("MONSTER"), guid) end
local function noSlot(M, i) local info = M.G.FS4.Combat.getMonsterInfo(i) return info and info.guid end
local function embaralhou(M, f)
    local d = M.G.FS4.TableAPI.getDeckObject("TREASURE")
    local n, original = 0, d.shuffle
    d.shuffle = function(...) n = n + 1 return original(...) end
    f()
    return n
end
local function soGuppyNovo(M, c, antes)
    local tem, novos = {}, {}
    for _, g in ipairs(antes) do tem[g] = true end
    for _, g in ipairs(itensDe(M, c)) do if not tem[g] then novos[#novos + 1] = g end end
    eq(#novos, 1, "itens ganhos")
    eq(GUPPY[novos[1]], true, "e item do Guppy (" .. novos[1] .. ")")
    return novos[1]
end

-- Bau Amaldicoado -------------------------------------------------------------
for _, x in ipairs({ { 1, 1 }, { 3, 1 }, { 4, 2 }, { 5, 2 } }) do
    T("Bau Amaldicoado: rolou " .. x[1] .. ", sofre " .. x[2], function(M)
        daVida(M, "Blue", 5) M.passar(0.5)
        evento(M, 1, BAU) resolve(M, x[1]) M.passar(3)
        eq(vida(M, "Blue"), 5 - x[2], "vida") eq(#itensDe(M, "Blue"), 0, "itens") eq(descartado(M, BAU), true, "evento descartado")
    end)
end
T("Bau Amaldicoado: rolou 6, escolhe um item do Guppy do baralho e embaralha", function(M)
    evento(M, 1, BAU)
    local antes = itensDe(M, "Blue")
    local n = embaralhou(M, function()
        resolve(M, 6) M.passar(1)
        escolhe(M, "Blue", M.G.FS4.CardsDB["79568f"].nome) M.passar(3)
    end)
    eq(soGuppyNovo(M, "Blue", antes), "79568f", "o escolhido")
    eq(n, 1, "embaralhou") eq(vida(M, "Blue"), 2, "vida")
    eq(noMonte(M.G.FS4.TableAPI.getDeckObject("TREASURE"), "79568f"), false, "saiu do baralho")
end)
T("Bau Amaldicoado: fechar a janela nao perde o item", function(M)
    evento(M, 1, BAU) local antes = itensDe(M, "Blue")
    resolve(M, 6) M.passar(1) M.G.FS4.CardEngine.closeChoice("Blue") M.passar(3)
    soGuppyNovo(M, "Blue", antes)
end)
T("Bau Amaldicoado: sem item do Guppy no baralho, nao ganha nada e embaralha", function(M)
    for g in pairs(GUPPY) do local o = M.trazer(g, { 60, 2, 60 }) o.destruct() end
    M.passar(1) evento(M, 1, BAU) local antes = #itensDe(M, "Blue")
    eq(embaralhou(M, function() resolve(M, 6) M.passar(3) end), 1, "embaralhou")
    eq(#itensDe(M, "Blue"), antes, "itens")
end)

T("monstro com Amaldicoado no nome e monstro, nao maldicao", function(M, FS4)
    M.porMonstro(1, "b14f19") M.passar(2) FS4.Combat.startAttack(1, "Blue")
    eq(FS4.Combat.isActive(), true, "luta") eq(FS4.State.data.pendingCurse, nil, "janela de maldicao")
end)

-- Demonio da Troca --------------------------------------------------------------
T("Demonio da Troca: descartar nao faz mais nada", function(M)
    evento(M, 1, DEMONIO) local m = maoDe(M, "Blue")
    escolhe(M, "Blue", "Descartar") M.passar(3)
    eq(vida(M, "Blue"), 2, "vida") eq(maoDe(M, "Blue"), m, "mao") eq(#itensDe(M, "Blue"), 0, "itens") eq(descartado(M, DEMONIO), true, "descarte")
end)
T("Demonio da Troca: 2 loot e sofre 1", function(M)
    evento(M, 1, DEMONIO) local m = maoDe(M, "Blue")
    escolhe(M, "Blue", "2 Loot") M.passar(3)
    eq(maoDe(M, "Blue"), m + 2, "mao") eq(vida(M, "Blue"), 1, "vida")
end)
T("Demonio da Troca: sofre 2 e ganha item do Guppy", function(M)
    daVida(M, "Blue", 4) M.passar(0.5) evento(M, 1, DEMONIO) local antes = itensDe(M, "Blue")
    local n = embaralhou(M, function() escolhe(M, "Blue", "Guppy") M.passar(1) eq(vida(M, "Blue"), 2, "vida") escolhe(M, "Blue", M.G.FS4.CardsDB["e2eef2"].nome) M.passar(3) end)
    eq(soGuppyNovo(M, "Blue", antes), "e2eef2", "item") eq(n, 1, "embaralhou")
end)
T("Demonio da Troca: escolha salva e carregada no meio continua", function(M, FS4)
    daVida(M, "Blue", 4) M.passar(0.5) evento(M, 1, DEMONIO) local antes = itensDe(M, "Blue")
    escolhe(M, "Blue", "Guppy") M.passar(1)
    FS4.State.deserialize(FS4.State.serialize())
    escolhe(M, "Blue", M.G.FS4.CardsDB["e2eef2"].nome) M.passar(3)
    soGuppyNovo(M, "Blue", antes)
end)

-- Traicao! ------------------------------------------------------------------------
local TRES = { "Blue", "Red", "Green" }
local function trai(M, alvo, dado) evento(M, 1, TRAICAO) eq(M.G.FS4.Stack.count(), 0, "escolhe antes de rolar") mira(M, "Blue", alvo) resolve(M, dado) M.passar(1) end
for _, n in ipairs({ 1, 2 }) do
    T("Traicao!: rolou " .. n .. ", rouba 5c do escolhido", function(M, FS4)
        FS4.TableAPI.changeCoins("Green", 20 - FS4.TableAPI.getCoins("Green")) local a, r = FS4.TableAPI.getCoins("Blue"), FS4.TableAPI.getCoins("Red")
        trai(M, "Green", n)
        eq(FS4.TableAPI.getCoins("Green"), 15, "Green") eq(FS4.TableAPI.getCoins("Blue"), a + 5, "Blue") eq(FS4.TableAPI.getCoins("Red"), r, "Red")
    end, TRES)
end
T("Traicao!: rolou 3, rouba 1 loot do escolhido", function(M, FS4)
    FS4.TableAPI.drawLootToPlayer("Green", 3, nil, true) M.passar(2) local a, g, r = maoDe(M, "Blue"), maoDe(M, "Green"), maoDe(M, "Red")
    trai(M, "Green", 3)
    eq(maoDe(M, "Green"), g - 1, "Green") eq(maoDe(M, "Blue"), a + 1, "Blue") eq(maoDe(M, "Red"), r, "Red")
end, TRES)
T("Traicao!: rolou 5, escolhe qual item nao eterno do outro roubar", function(M, FS4)
    M.darItem("Green", 4, "79568f") M.darItem("Green", 5, "e2eef2") M.darItem("Red", 4, "33bd1b") M.passar(2)
    trai(M, "Green", 5)
    eq(#janela(M, "Blue").choices, 2, "so os itens do Green")
    escolhe(M, "Blue", FS4.CardsDB["e2eef2"].nome) M.passar(2)
    eq(table.concat(itensDe(M, "Blue"), ","), "e2eef2", "Blue") eq(table.concat(itensDe(M, "Green"), ","), "79568f", "Green")
end, TRES)
T("Traicao!: rolou 6, rouba a alma (sem destruir)", function(M, FS4)
    local p = M.G.PONTOS.Green[17] M.trazer("c8a342", { p[1], 1.9, p[3] }, 180) M.passar(1)
    eq(FS4.TableAPI.countPlayerSouls("Green"), 1, "preparo")
    trai(M, "Green", 6) M.passar(2)
    eq(FS4.TableAPI.countPlayerSouls("Green"), 0, "Green") eq(FS4.TableAPI.countPlayerSouls("Blue"), 1, "Blue")
end, TRES)
T("Traicao!: rolou 6 com duas almas, quem rouba escolhe", function(M, FS4)
    for i, g in ipairs({ "c8a342", "7853da" }) do local p = M.G.PONTOS.Green[16 + i] M.trazer(g, { p[1], 1.9, p[3] }, 180) end M.passar(1)
    trai(M, "Green", 6) escolhe(M, "Blue", FS4.CardsDB["7853da"].nome) M.passar(2)
    local p = M.G.PONTOS.Blue[17]
    eq(FS4.TableAPI.getTopCardAt({ x = p[1], y = p[2], z = p[3] }, 1.2).getGUID(), "7853da", "alma roubada") eq(FS4.TableAPI.countPlayerSouls("Green"), 1, "Green")
end, TRES)
T("Traicao!: vale o resultado mudado e nada para roubar nao da erro", function(M, FS4)
    evento(M, 1, TRAICAO) M.passar(0.5) -- um alvo so: a escolha obrigatoria nao abre janela
    FS4.Stack.peek().rollBase = 4 FS4.Stack.modifyTopRoll(1, "Blue")
    local m = maoDe(M, "Red") FS4.Stack.resolveTop("Blue") M.passar(1)
    eq(maoDe(M, "Red"), m, "4+1 = item, nao loot") eq(janela(M, "Blue"), nil, "sem itens")
end)

-- Rushar o Chefe! --------------------------------------------------------------------
-- dois monstros comuns e uma maldicao/evento no caminho; Delirio (sem alma) nao e chefe
local COMUM1, COMUM2, CHEFE1, CHEFE2, DELIRIO = "2a4389", "45c819", "c8a342", "b080e7", "a82bb7"
local function rushar(M, slot) topo(M, "MONSTER", { COMUM1, CHEFE1, DELIRIO, BAU, CHEFE2, COMUM2 }) evento(M, slot or 1, RUSHAR) M.passar(4) end
T("Rushar o Chefe!: para no 2o chefe, descarta o resto e o jogador escolhe os slots", function(M, FS4)
    FS4.State.data.monsterSlotsCount = 3 M.porMonstro(2, "f198c7") M.porMonstro(3, "d41fb9") M.passar(2)
    rushar(M)
    escolhe(M, "Blue", "Slot 3") M.passar(2) escolhe(M, "Blue", "Slot 1") M.passar(5)
    eq(noSlot(M, 3), CHEFE1, "slot 3") eq(noSlot(M, 1), CHEFE2, "slot 1") eq(noSlot(M, 2), "f198c7", "slot 2 intacto")
    for _, g in ipairs({ COMUM1, DELIRIO, BAU, RUSHAR }) do eq(descartado(M, g), true, "descarte " .. g) end
    eq(ordem(M, "MONSTER")[1], COMUM2, "nao revelou alem do 2o chefe")
end)
T("Rushar o Chefe!: os dois chefes podem ir para o mesmo slot", function(M)
    M.porMonstro(2, "f198c7") M.passar(1) rushar(M)
    escolhe(M, "Blue", "Slot 2") M.passar(2) escolhe(M, "Blue", "Slot 2") M.passar(5)
    eq(noSlot(M, 2), CHEFE2, "slot 2") eq(noSlot(M, 1), COMUM2, "slot do evento reposto")
end)
T("Rushar o Chefe!: nao poe chefe no slot que esta em luta", function(M, FS4)
    M.porMonstro(2, "f198c7") M.passar(2) FS4.Combat.startAttack(2, "Blue") eq(FS4.Combat.isActive(), true, "luta") rushar(M)
    local pc = janela(M, "Blue")
    if pc then for _, ch in ipairs(pc.choices) do eq(ch.label:find("Slot 2", 1, true), nil, "oferece o slot em luta") end escolhe(M, "Blue", "Slot 1") M.passar(2) if janela(M, "Blue") then escolhe(M, "Blue", "Slot 1") end end
    M.passar(4)
    eq(noSlot(M, 2), "f198c7", "slot em luta") eq(noSlot(M, 1), CHEFE2, "slot 1") eq(FS4.Combat.getCurrent().monsterGuid, "f198c7", "a luta segue")
end)
T("Rushar o Chefe!: ataque adicional obrigatorio em um dos chefes", function(M, FS4)
    M.porMonstro(2, "f198c7") M.passar(1)
    local a = FS4.State.data.attacksRemaining
    rushar(M) escolhe(M, "Blue", "Slot 1") M.passar(2) escolhe(M, "Blue", "Slot 1") M.passar(5)
    eq(FS4.State.data.attacksRemaining, a + 1, "ataque adicional")
    eq(FS4.TurnEngine.checkMandatoryAttackBlock("Blue"), true, "obrigatorio")
    FS4.State.deserialize(FS4.State.serialize())
    FS4.Combat.startAttack(2, "Blue") FS4.Combat.endCombat("teste", true)
    eq(FS4.TurnEngine.checkMandatoryAttackBlock("Blue"), true, "atacar outro monstro nao cumpre")
    FS4.Combat.startAttack(1, "Blue") FS4.Combat.endCombat("teste", true)
    eq(FS4.TurnEngine.checkMandatoryAttackBlock("Blue"), false, "atacou o chefe")
end)
T("Rushar o Chefe!: chefe que saiu de jogo nao prende o turno", function(M, FS4)
    M.porMonstro(2, "f198c7") M.passar(1) rushar(M)
    escolhe(M, "Blue", "Slot 1") M.passar(2) escolhe(M, "Blue", "Slot 2") M.passar(5)
    FS4.CardEngine.executeEffect({ kind = "damageAllMonsters", amount = 99 }, "Blue", "teste") M.passar(6)
    eq((FS4.TurnEngine.checkMandatoryAttackBlock("Blue")), false, "livre")
end)

print(ok .. " ok, " .. falhas .. " falhas")
if falhas > 0 then error(falhas .. " teste(s) falharam", 0) end
