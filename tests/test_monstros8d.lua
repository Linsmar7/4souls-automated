-- ============================================================================
-- test_monstros8d.lua — Etapa 8d: os monstros, carta por carta, contra o texto e o livro de regras.
-- 8d1: do 1o ao 99o em ordem de nome (A Fera! ate Monstro).
-- Uso: python tests/run_real.py test_monstros8d.lua [parte do nome, ou 1/4, 2/4...]
-- ============================================================================
local COMUM, COMUM2, HUSH = "89bcb1", "c90503", "f198c7" -- sem texto: Gordo e Gordo Palido (vida 4, ataque 1), Hush (vida 8)
local FILTRO = ARGS[1]
local PARTE, PARTES = tostring(FILTRO):match("^(%d+)/(%d+)$")
PARTE, PARTES = tonumber(PARTE), tonumber(PARTES)
local ok, falhas, contagem = 0, 0, 0

local function T(nome, f, jogadores)
    -- "2/4" roda so a segunda de quatro partes: quatro partes ao mesmo tempo terminam bem antes no Lua do jogo
    if PARTE then
        contagem = contagem + 1
        if contagem % PARTES ~= PARTE % PARTES then return end
    elseif FILTRO and not nome:find(FILTRO, 1, true) then return end
    local M = MESA.nova({ jogadores = jogadores })
    M.comecar("Blue") M.porMonstro(1, COMUM2) M.porMonstro(2, COMUM) M.passar(2.5)
    local certo, e = pcall(f, M, M.G.FS4)
    if certo then M.passar(3) end
    if certo and #M.erros > 0 then certo, e = false, M.erros[1] end
    if certo then ok = ok + 1 else falhas = falhas + 1 end
    print((certo and "ok    " or "FALHA ") .. nome .. (certo and "" or "  -> " .. tostring(e)))
end
local function eq(a, b, m) if a ~= b then error((m or "valor") .. " = " .. tostring(a) .. ", esperado " .. tostring(b), 2) end end

local TRES, QUATRO = { "Blue", "Red", "Green" }, { "Blue", "Red", "Green", "Yellow" } -- a esquerda de Blue e Red; a direita, o ultimo
local function D(M) return M.G.FS4.State.data end
local function vida(M, c) return M.G.FS4.TableAPI.getLife(c) end
local function daVida(M, c, v) M.contador(c, "Vida").call("setValue", v) M.passar(0.3) end
local function moedas(M, c) return M.G.FS4.TableAPI.getCoins(c) end
local function mao(M, c) return #M.Player[c].getHandObjects() end
local function info(M, s) return M.G.FS4.Combat.getMonsterInfo(s) end
local function hp(M, s) return info(M, s).vida end
local longe = 0
local function por(M, s, guid, vidaM) -- troca a carta do espaco, sem deixar outra embaixo
    local antes = info(M, s) if antes.ocupado and M.obj(antes.guid) then longe = longe + 1 M.obj(antes.guid).setPosition({ 60 + 5 * (longe % 20), 2, 60 }) end
    M.porMonstro(s, guid) M.passar(2.5) eq(info(M, s).guid, guid, "preparo do espaco " .. s) if vidaM then info(M, s).counter.call("setValue", vidaM) M.passar(0.2) end
end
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

local function poeMao(M, c, n) while mao(M, c) < n do M.G.FS4.TableAPI.drawLootToPlayer(c, 1) M.passar(2) end end
local function dado(M, c, n) M.dado = n M.G.FS4_onDiceRolled({ color = c, value = n }) M.dado = nil M.passar(0.2) resolve(M) end -- rolagem comum
local function precisa(M) return (M.G.FS4.Combat.getShownStats(M.G.FS4.Combat.getCurrent())) end
local function ataque(M) return select(2, M.G.FS4.Combat.getShownStats(M.G.FS4.Combat.getCurrent())) end
local function slots(M) return M.G.FS4.MonsterSlots.count() end
-- Mata com o golpe final de uma jogada de ataque de valor n
local function mataNoAtaque(M, guid, n) por(M, 1, guid, 1) luta(M) ataca(M, n) M.passar(4) end
local function morre(M, guid, cor) por(M, 1, guid, 1) bate(M, 1, 1, cor) M.passar(4) end
local function vidas(M, a, b, c, m) eq(vida(M, "Blue"), a, (m or "") .. " Blue") eq(vida(M, "Red"), b, (m or "") .. " Red") if c then eq(vida(M, "Green"), c, (m or "") .. " Green") end end
local function todosCom(M, n) for _, c in ipairs(D(M).activePlayers) do daVida(M, c, n) end end
local function dadoDoAtivo(M, n) local t = topo(M) eq(t and t.type, "ROLAGEM", "rola") eq(t.ownerColor, "Blue", "quem rola") resolve(M, n) end

-- Numeros ----------------------------------------------------------------------------------------------------------------------
-- { vida, dado, ataque, almas, moedas, loots, tesouros, recompensa por dado } impressos na carta
local CARTAS = {
    ["0203de"]={6,4,2,2,0,6,0,""}, ["6d54bd"]={6,4,1,1,0,0,2,""}, ["7b3f82"]={4,3,1,1,0,1,0,""}, ["6c5a93"]={4,2,1,1,0,0,0,"rollGainCoins"},
    ["2a4389"]={3,3,1,0,3,0,0,""}, ["885eb1"]={2,3,2,0,5,0,0,""}, ["853f2c"]={1,4,1,0,0,1,0,""}, ["110fa9"]={3,4,1,0,0,1,0,""},
    ["a28f54"]={2,3,1,0,0,1,0,""}, ["4346c2"]={3,4,1,1,0,0,1,""}, ["bebd38"]={3,3,1,0,0,1,0,""}, ["8437ac"]={1,5,1,0,0,2,0,""},
    ["8b5bcc"]={3,4,1,0,0,2,0,""}, ["6e0fcb"]={5,4,1,1,0,1,0,""}, ["5f8f00"]={6,5,1,1,0,0,1,""}, ["4c505d"]={2,4,1,0,0,0,0,"rollGainCoins"},
    ["08b04f"]={2,0,0,0,0,1,0,""}, ["545a98"]={2,4,1,0,0,0,0,"rollGainCoins"}, ["41445c"]={2,6,1,0,0,2,0,""}, ["be90fb"]={3,3,2,1,0,0,1,""},
    ["5d70ad"]={3,4,1,0,5,0,0,""}, ["a5bd44"]={2,6,1,1,0,2,0,""}, ["583908"]={1,4,1,0,1,0,0,""}, ["f9a269"]={1,4,1,0,2,0,0,""},
    ["76f94c"]={1,4,1,0,1,0,0,""}, ["411ed6"]={2,2,2,1,0,2,0,""}, ["588b10"]={3,3,1,0,0,0,0,"rollGainCoins"}, ["b9664e"]={3,3,1,0,0,0,0,"rollGainCoins"},
    ["dc87c4"]={3,3,1,0,0,1,0,""}, ["1bbe39"]={2,3,1,1,6,0,0,""}, ["a41518"]={8,4,2,2,0,0,0,""}, ["610985"]={2,3,1,0,0,1,0,""},
    ["2b6f3f"]={2,3,1,0,0,1,0,""}, ["716be3"]={2,4,2,0,7,0,0,""}, ["49fe22"]={3,4,2,0,0,0,0,"rollGainCoins"}, ["a82bb7"]={5,4,3,0,0,0,2,""},
    ["713bbd"]={3,5,1,0,0,0,0,"rollGainLoots"}, ["c81874"]={2,3,1,0,0,1,0,""}, ["56b488"]={2,3,1,0,0,2,0,""}, ["8aec20"]={3,3,1,1,6,0,0,""},
    ["7d7490"]={4,3,3,0,0,0,2,""}, ["f43e6c"]={2,4,2,0,7,0,0,""}, ["cd520b"]={5,4,1,1,0,3,0,""}, ["021536"]={4,3,2,0,0,0,1,""},
    ["d7ebe8"]={5,2,1,0,5,0,0,""}, ["f0baa7"]={3,5,1,1,0,0,1,""}, ["2269e1"]={3,4,1,1,0,0,1,""}, ["e9b551"]={3,4,1,0,0,3,0,""},
    ["a099c7"]={4,2,1,1,7,0,0,""}, ["a0bbdd"]={2,3,1,1,0,3,0,""}, ["d9859d"]={3,3,1,1,6,0,0,""}, ["b1918c"]={2,5,1,0,7,0,0,""},
    ["27b894"]={1,6,0,0,6,0,0,""}, ["a88cfa"]={2,3,1,0,0,0,0,"rollGainCoins"}, ["ad2dc1"]={3,4,1,1,9,0,0,""}, ["fa258e"]={2,4,1,0,3,0,0,""},
    ["9bf212"]={2,4,1,0,3,0,0,""}, ["d6a9a9"]={4,4,1,0,0,3,0,""}, ["599c7d"]={3,4,1,0,0,0,0,"rollGainLoots"}, ["bc3287"]={4,3,1,0,0,3,0,""},
    ["819b23"]={2,4,2,0,0,2,0,""}, ["89bcb1"]={4,2,1,0,0,1,0,""}, ["b09eae"]={4,2,1,0,0,2,0,""}, ["5d7ecd"]={5,3,1,0,0,0,1,""},
    ["6459f8"]={5,2,1,0,0,2,0,""}, ["1d90f2"]={3,4,1,0,0,2,0,""}, ["c90503"]={4,3,1,0,6,0,0,""}, ["d47ce6"]={4,3,2,0,0,2,0,""},
    ["707f6b"]={3,3,1,1,0,2,0,""}, ["d40082"]={3,3,1,0,0,3,0,""}, ["bf2184"]={1,4,1,0,3,0,0,""}, ["384f02"]={1,4,1,0,3,0,0,""},
    ["b14f19"]={1,5,1,0,0,2,0,""}, ["12225d"]={1,5,1,0,0,1,0,""}, ["1623b6"]={3,3,1,1,8,0,0,""}, ["fc7368"]={4,3,1,1,0,1,0,""},
    ["6f8f7e"]={5,4,1,1,7,0,0,""}, ["b080e7"]={2,5,1,1,0,0,1,""}, ["efa0f2"]={3,5,2,0,0,0,1,""}, ["cca464"]={3,4,1,1,5,0,0,""},
    ["7d6d63"]={2,5,1,1,0,0,1,""}, ["f198c7"]={8,3,2,2,0,0,2,""}, ["725374"]={2,5,1,1,1,0,0,""}, ["1bbbee"]={6,4,2,1,0,0,1,""},
    ["d5bfdb"]={7,3,1,2,0,0,1,""}, ["d457a2"]={2,4,1,0,0,0,0,"rollGainCoins"}, ["54ac5a"]={2,3,2,0,0,0,0,"rollGainCoins"}, ["2196fc"]={4,4,2,1,0,0,1,""},
    ["de2275"]={4,3,1,1,6,0,0,""}, ["c8a342"]={4,3,1,1,7,0,0,""}, ["f4bb15"]={2,4,1,1,0,2,0,""}, ["657de3"]={7,3,2,1,0,0,0,"rollGainLoots"},
    ["7dda0b"]={8,1,8,2,0,0,1,""}, ["a546cc"]={5,4,2,2,0,0,1,""}, ["6ccf23"]={5,5,1,1,0,0,1,""}, ["75f5ab"]={6,6,6,2,0,0,2,""},
    ["f0b63e"]={1,4,1,0,4,0,0,""}, ["2bea83"]={1,5,1,0,4,0,0,""}, ["8aa375"]={4,4,1,1,6,0,0,""}
}
T("Numeros: vida, dado, ataque, alma e recompensa das 99 cartas, no cadastro e no script base", function(M, FS4)
    for guid, n in pairs(CARTAS) do
        local c, base = FS4.CardsDB[guid], M.G.MONSTROS[guid]
        local r, porDado = c.recompensas or {}, ""
        for _, ef in ipairs(c.efeitos or {}) do if ef.trigger == "monsterReward" then porDado = ef.kind end end
        for i, v in ipairs({ c.vida, tonumber((tostring(c.rolagem or 0):gsub("%D", ""))) or 0, c.ataque, c.almas or 0, r.moedas or 0, r.loots or 0, r.tesouros or 0, porDado }) do eq(v, n[i], c.nome .. " " .. guid .. " campo " .. i) end
        -- O ataque da luta vem do cadastro (o script base diz 1 no Ganancioso Encantado, e a carta diz 0)
        if not base.especial then for i, campo in pairs({ "vida", "rolagem", [4] = "almas" }) do eq(base[campo], n[i], c.nome .. " " .. guid .. " base " .. campo) end end
    end
    por(M, 1, "27b894") luta(M) eq(ataque(M), 0, "Ganancioso Encantado")
end)
T("Cartas sem texto: ataque comum, erro fere, acerto fere, morte paga", function(M)
    for _, g in ipairs({ "6d54bd", "885eb1", "853f2c", "8437ac", "a5bd44", "583908", "c81874", "89bcb1", "c90503", "d47ce6", "6f8f7e", "f198c7", "8aa375" }) do
        local n = CARTAS[g] D(M).activeColor, D(M).phase, D(M).attacksRemaining = "Blue", "ACAO", 3 D(M).attacksMax = 3 todosCom(M, 9)
        por(M, 1, g, 2) if g == COMUM then por(M, 2, HUSH) end
        local c = moedas(M, "Blue") luta(M) ataca(M, 1) eq(vida(M, "Blue"), 9 - n[3], g .. " erro") ataca(M, 6) eq(hp(M, 1), 1, g .. " acerto") ataca(M, 6) M.passar(4) eq(lutando(M), false, g .. " morto") eq(moedas(M, "Blue"), c + n[5], g .. " moedas") eq(pilha(M), 0, g .. " nada a mais")
    end
end)
T("Mama Gurdy: ao morrer rola e ganha X loots", function(M) local n = mao(M, "Blue") M.dado = 3 morre(M, "657de3") M.dado = nil eq(mao(M, "Blue"), n + 3, "loots") end)

-- Ao sofrer dano ----------------------------------------------------------------------------------------------------------------
T("Ameixa Bebe: o ativo rola a cada dano: ele, a esquerda ou a direita", function(M)
    por(M, 1, "6c5a93") todosCom(M, 5) bate(M, 1, 1, "Red") dadoDoAtivo(M, 2) vidas(M, 4, 5, 5) bate(M, 1, 1) dadoDoAtivo(M, 3) vidas(M, 4, 4, 5) bate(M, 1, 1) dadoDoAtivo(M, 6) vidas(M, 4, 4, 4)
end, TRES)
T("Ameixa Bebe: o golpe que mata tambem conta, e a recompensa e o dado", function(M) todosCom(M, 5) local c = moedas(M, "Blue") M.dado = 4 morre(M, "6c5a93") M.dado = nil eq(moedas(M, "Blue"), c + 4, "Xc") dadoDoAtivo(M, 1) vidas(M, 4, 5) end)
T("Copia: o mesmo dano no jogador a direita do ativo, inclusive no golpe final", function(M) por(M, 1, "716be3") todosCom(M, 5) bate(M, 1, 2, "Red") M.passar(1) vidas(M, 5, 5, 3) end, TRES)
T("Copia: com 2 jogadores a direita e o outro; ataque tambem conta", function(M) por(M, 1, "716be3") todosCom(M, 5) luta(M) ataca(M, 6) vidas(M, 5, 4) end)
T("Gemeo do Mal: o mesmo dano no jogador a esquerda do ativo", function(M) por(M, 1, "efa0f2") todosCom(M, 5) bate(M, 1, 2) vidas(M, 5, 3, 5) luta(M) ataca(M, 6) vidas(M, 5, 2, 5) end, TRES)
T("Guloso: so o dano de uma jogada de ataque 6 fere a esquerda", function(M) por(M, 1, "fc7368") todosCom(M, 5) bate(M, 1, 1) vidas(M, 5, 5, 5, "bomba") luta(M) ataca(M, 5) vidas(M, 5, 5, 5, "5") ataca(M, 6) vidas(M, 5, 4, 5, "6") end, TRES)
T("Copia Amaldicoada: 1 em cada jogador nao ativo a cada dano, mesmo se outro causou", function(M) por(M, 1, "49fe22") todosCom(M, 5) bate(M, 1, 1, "Red") vidas(M, 5, 4, 4) luta(M) ataca(M, 6) vidas(M, 5, 3, 3) M.dado = 2 ataca(M, 6) M.passar(3) vidas(M, 5, 2, 2, "golpe final") end, TRES)
T("Ganancia: cada jogador perde 4c a cada dano, tambem no ultimo", function(M, FS4)
    for _, c in ipairs(TRES) do FS4.TableAPI.changeCoins(c, 20) end local b, r, g = moedas(M, "Blue"), moedas(M, "Red"), moedas(M, "Green")
    por(M, 1, "ad2dc1", 2) bate(M, 1, 1) eq(moedas(M, "Blue"), b - 4, "Blue") eq(moedas(M, "Green"), g - 4, "Green") bate(M, 1, 1) M.passar(3) eq(moedas(M, "Red"), r - 8, "Red") eq(moedas(M, "Blue"), b - 8 + 9, "Blue com a recompensa")
end, TRES)
T("Isaac!: o ativo escolhe um vivo, sem poder recusar", function(M, FS4)
    por(M, 1, "d5bfdb") todosCom(M, 5) daVida(M, "Green", 0) bate(M, 1, 1, "Red") eq(#mira(M).players, 2, "so os vivos") FS4.CardEngine.closeTargetPicker("Blue") M.passar(1) eq(mira(M) ~= nil, true, "nao fecha") aponta(M, "Red") vidas(M, 5, 4, 0)
end, TRES)
T("Fistula, Assombracao e Mamae!: +1 dado a cada dano, ate o fim do turno; Brownie: -1", function(M)
    for g, passo in pairs({ a099c7 = 1, ["4346c2"] = 1, ["7dda0b"] = 1, ["5f8f00"] = -1 }) do
        por(M, 1, g) todosCom(M, 9) luta(M) local n = precisa(M) bate(M, 1, 1) eq(precisa(M), n + passo, g) ataca(M, 6) eq(precisa(M), n + 2 * passo, g .. " de novo") M.G.FS4.Combat.endCombat("x", true) D(M).attacksRemaining = 3 D(M).phase = "ACAO"
    end
    vira(M) eq(next(D(M).monsterRollModByGuid), nil, "acabou")
end)
T("Guerra: +1 de ataque a cada dano, so ela, ate o fim do turno", function(M) por(M, 1, "1623b6") todosCom(M, 9) bate(M, 1, 1) luta(M) eq(ataque(M), 2, "ataque") ataca(M, 1) eq(vida(M, "Blue"), 7, "vida") M.G.FS4.Combat.endCombat("x", true) D(M).attacksRemaining = 1 D(M).phase = "ACAO" luta(M, 2) eq(ataque(M), 1, "o outro nao") end)
T("Cabeca do Keeper: quem causou o dano perde 2c; dano de monstro nao conta", function(M, FS4)
    for _, c in ipairs({ "Blue", "Red" }) do FS4.TableAPI.changeCoins(c, 10) end local b, r = moedas(M, "Blue"), moedas(M, "Red") por(M, 1, "545a98", 9)
    bate(M, 1, 1, "Red") eq(moedas(M, "Red"), r - 2, "Red") eq(moedas(M, "Blue"), b, "Blue") luta(M) ataca(M, 6) eq(moedas(M, "Blue"), b - 2, "atacante")
    FS4.Combat.hitMonster({ slotId = 1, amount = 1, color = "Blue", source = "Redondinho", name = "x" }) M.passar(1) eq(moedas(M, "Blue"), b - 2, "monstro")
end)
T("Dingle: so dano do jogador ativo; 1-2 ele, 3-4 todos, 5-6 o Dingle", function(M)
    por(M, 1, "8aec20", 6) todosCom(M, 5) bate(M, 1, 1, "Red") eq(pilha(M), 0, "Red nao faz rolar") bate(M, 1, 1) dadoDoAtivo(M, 1) vidas(M, 4, 5) bate(M, 1, 1) dadoDoAtivo(M, 4) vidas(M, 3, 4) bate(M, 1, 1) dadoDoAtivo(M, 5) eq(hp(M, 1), 1, "Dingle") eq(pilha(M), 0, "o dano dele mesmo nao rola")
end)
T("Dingle: 5-6 pode matar, sem luta contra ele, e paga o ativo", function(M) por(M, 1, "8aec20", 2) local c = moedas(M, "Blue") bate(M, 1, 1) dadoDoAtivo(M, 6) M.passar(4) eq(moedas(M, "Blue"), c + 6, "recompensa") end)
T("Luxuria: dano de combate fere o atacante, tambem no golpe final; bomba nao", function(M) por(M, 1, "f4bb15") todosCom(M, 5) bate(M, 1, 1) vidas(M, 5, 5) luta(M) ataca(M, 6) M.passar(3) vidas(M, 4, 5) end)

-- Ao causar dano ou errar ---------------------------------------------------------------------------------------------------------
T("Escolex e Gordo Encantado: quem sofre o dano descarta 1 loot", function(M)
    for _, g in ipairs({ "f0baa7", "6459f8" }) do por(M, 1, g) todosCom(M, 9) poeMao(M, "Blue", 2) D(M).attacksRemaining, D(M).phase = 3, "ACAO" luta(M) local n = mao(M, "Blue") ataca(M, 1) if escolha(M) then M.G.FS4.CardEngine.pickChoice("Blue", 1) end M.passar(2) eq(mao(M, "Blue"), n - 1, g) M.G.FS4.Combat.endCombat("x", true) end
end)
T("Fantasma Vermelho: o ativo escolhe outro vivo, obrigatorio", function(M, FS4) por(M, 1, "e9b551") todosCom(M, 5) luta(M) ataca(M, 1) FS4.CardEngine.closeTargetPicker("Blue") M.passar(1) aponta(M, "Green") vidas(M, 4, 5, 4) daVida(M, "Green", 0) ataca(M, 1) vidas(M, 3, 4, 0, "um so: direto") end, TRES)
T("Cogumelo: 1 em cada outro jogador quando fere o atacante", function(M) por(M, 1, "dc87c4") todosCom(M, 5) luta(M) ataca(M, 1) vidas(M, 4, 4, 4) end, TRES)
T("Gordao: cura 1 ao causar dano; dano prevenido nao", function(M, FS4) por(M, 1, "707f6b", 1) todosCom(M, 5) luta(M) ataca(M, 1) eq(hp(M, 1), 2, "curou") efeito(M, "Blue", { kind = "preventDamage", amount = 1 }) ataca(M, 1) eq(vida(M, "Blue"), 4, "prevenido") eq(hp(M, 1), 2, "nao curou") end)
T("Minhoca Redonda: +1 so na proxima jogada de ataque", function(M) por(M, 1, "2bea83", 9) por(M, 2, HUSH) todosCom(M, 9) luta(M) ataca(M, 1) rola(M, 3) eq(topo(M).rollMod or 0, 1, "proxima") resolve(M, 6) rola(M, 3) eq(topo(M).rollMod or 0, 0, "depois") end)
T("Keeper Encantado: quem sofre perde 2c", function(M, FS4) FS4.TableAPI.changeCoins("Blue", 10) local b = moedas(M, "Blue") por(M, 1, "54ac5a") todosCom(M, 9) luta(M) ataca(M, 1) eq(moedas(M, "Blue"), b - 2, "2c") end)
T("Globin Encantado: cura 1 cada vez que o atacante erra, mesmo sem dano", function(M) por(M, 1, "bc3287", 1) todosCom(M, 9) luta(M) ataca(M, 1) eq(hp(M, 1), 2, "errou") efeito(M, "Blue", { kind = "preventDamage", amount = 1 }) ataca(M, 1) eq(hp(M, 1), 3, "prevenido") end)
T("Cavaleiro: com 1 o atacante fere e e ferido", function(M) por(M, 1, "41445c") todosCom(M, 5) luta(M) ataca(M, 1) eq(hp(M, 1), 1, "monstro") eq(vida(M, "Blue"), 4, "Blue") ataca(M, 2) eq(vida(M, "Blue"), 3, "2 e so erro") eq(hp(M, 1), 1, "2 nao fere") end)
T("Cavaleiro: os dois no ultimo coracao: o monstro morre e paga", function(M) por(M, 1, "41445c", 1) daVida(M, "Blue", 1) luta(M) ataca(M, 1) eq(vida(M, "Blue"), 0, "Blue") M.passar(4) eq(info(M, 1).guid ~= "41445c", true, "monstro morto") end)
T("Mamae! (5 de vida): dano dobrado no 1, depois dos bonus", function(M) por(M, 1, "a546cc") todosCom(M, 9) luta(M) ataca(M, 1) eq(vida(M, "Blue"), 5, "2 x 2") ataca(M, 2) eq(vida(M, "Blue"), 3, "2") D(M).monsterAtkModByGuid["a546cc"] = 1 daVida(M, "Blue", 9) ataca(M, 1) eq(vida(M, "Blue"), 3, "(2 + 1) x 2") end)
T("Gorfador: +1 de dano no 2", function(M) por(M, 1, "bf2184", 9) todosCom(M, 9) luta(M) ataca(M, 2) eq(vida(M, "Blue"), 7, "2") ataca(M, 1) eq(vida(M, "Blue"), 6, "1") end)
T("Begotten e Gemeos: +1 de ataque com 1 de vida; Larry Jr.: +1 dado com 2 ou menos", function(M)
    for _, g in ipairs({ "8b5bcc", "cca464" }) do por(M, 1, g, 2) D(M).attacksRemaining, D(M).phase = 3, "ACAO" luta(M) eq(ataque(M), 1, g) bate(M, 1, 1) eq(ataque(M), 2, g .. " com 1") M.G.FS4.Combat.endCombat("x", true) end
    por(M, 1, "de2275", 3) D(M).attacksRemaining, D(M).phase = 3, "ACAO" luta(M) local n = precisa(M) bate(M, 1, 1) eq(precisa(M), n + 1, "Larry com 2")
end)
T("Diabrete: jogada de ataque 3 da +1 dado a ele, depois dela", function(M) por(M, 1, "713bbd", 9) todosCom(M, 9) luta(M) local n = precisa(M) ataca(M, 3) eq(precisa(M), n + 1, "3") ataca(M, 4) eq(precisa(M), n + 1, "4 nao") dado(M, "Red", 3) eq(precisa(M), n + 1, "so jogada de ataque") end)
T("Cerebro e Enxame de Moscas: 6 ou 5 em jogada de ataque fere o atacante", function(M)
    for g, n in pairs({ ["610985"] = 6, d7ebe8 = 5 }) do por(M, 1, g, 9) todosCom(M, 5) D(M).attacksRemaining, D(M).phase = 3, "ACAO" luta(M) ataca(M, n) M.passar(1) eq(vida(M, "Blue"), 4, g) dado(M, "Red", n) eq(vida(M, "Red"), 5, g .. " rolagem comum") M.G.FS4.Combat.endCombat("x", true) end
end)

-- Rolagens de qualquer jogador --------------------------------------------------------------------------------------------------------
T("Rolagem 4 ganha 2c, 6 cura 1, 1 perde 2c, 1 ganha 1c, 5 loot, 2 sofre 2: so quem rolou", function(M, FS4)
    FS4.TableAPI.changeCoins("Red", 10) local c = moedas(M, "Red")
    por(M, 1, "4c505d") dado(M, "Red", 4) eq(moedas(M, "Red"), c + 2, "Cabeca Sagrada do Keeper") dado(M, "Red", 3) eq(moedas(M, "Red"), c + 2, "3 nao")
    por(M, 1, "d457a2") dado(M, "Red", 1) eq(moedas(M, "Red"), c, "Keeper Amaldicoado") por(M, 1, "76f94c") dado(M, "Red", 1) eq(moedas(M, "Red"), c + 1, "Cocozinho Sagrado")
    por(M, 1, "b9664e") daVida(M, "Red", 1) dado(M, "Red", 6) eq(vida(M, "Red"), 2, "Cocozao Sagrado") dado(M, "Red", 5) eq(vida(M, "Red"), 2, "5 nao")
    por(M, 1, "56b488") local n = mao(M, "Red") dado(M, "Red", 5) M.passar(2) eq(mao(M, "Red"), n + 1, "Diarreia Sagrada") por(M, 1, "384f02") daVida(M, "Red", 5) dado(M, "Red", 2) eq(vida(M, "Red"), 3, "Gorfador Amaldicoado")
    por(M, 1, "b09eae") n = mao(M, "Red") dado(M, "Red", 5) if escolha(M, "Red") then FS4.CardEngine.pickChoice("Red", 1) end M.passar(2) eq(mao(M, "Red"), n - 1, "Gordo Amaldicoado")
end)
T("Globin Amaldicoado: 3 de qualquer jogador cura 2 de cada monstro", function(M) por(M, 1, "599c7d", 1) por(M, 2, HUSH, 3) dado(M, "Red", 3) eq(hp(M, 1), 3, "ele") eq(hp(M, 2), 5, "o outro") dado(M, "Red", 3) eq(hp(M, 1), 3, "maximo") end)

-- Ao morrer ----------------------------------------------------------------------------------------------------------------------------
T("Aranha Grande e Blastocisto: podem atacar o baralho, so ele, e sem obrigacao", function(M)
    for _, g in ipairs({ "110fa9", "6e0fcb" }) do local antes = slots(M) D(M).attacksRemaining, D(M).phase, D(M).mayAttackDeck = 0, "ACAO", 0 morre(M, g, "Red") eq(D(M).attacksRemaining, 1, g .. " ataque") eq(preso(M), false, g .. " pode") eq(slots(M), g == "110fa9" and antes or math.min(5, antes + 2), g .. " espacos") M.G.FS4.Combat.startAttack(2, "Blue") M.passar(1) eq(lutando(M), false, g .. " so vale no baralho") end
    vira(M) eq(D(M).mayAttackDeck, 0, "acaba no fim do turno")
end)
T("Aranha Grande: atacar o baralho gasta o ataque; com ataque comum sobrando, o espaco continua livre", function(M) D(M).attacksRemaining = 1 morre(M, "110fa9") noTopo(M, HUSH) atacaTopo(M) eq(D(M).mayAttackDeck, 0, "gastou o do baralho") eq(D(M).attacksRemaining, 1, "sobra o comum") end)
T("Conquistadores e Inveja: o ataque ao baralho e obrigatorio", function(M)
    for _, g in ipairs({ "1bbe39", "725374" }) do D(M).attacksRemaining, D(M).phase, D(M).mustAttackDeck = 0, "ACAO", 0 morre(M, g) eq(preso(M), true, g .. " deve") end D(M).mustAttackDeck = 1 noTopo(M, HUSH) atacaTopo(M) eq(preso(M) and not lutando(M), false, "cumpriu")
end)
T("Gordo Dilacerado: +1 espaco e ataque adicional obrigatorio em qualquer monstro", function(M) D(M).attacksRemaining = 0 local n = slots(M) morre(M, "5d7ecd") eq(slots(M), n + 1, "espaco") eq(preso(M), true, "deve") luta(M, 2) eq(lutando(M), true, "qualquer monstro") end)
T("Enxame, Mamae! e Mamae!: espacos novos ja vem com monstro", function(M)
    for g, n in pairs({ ["021536"] = 2, ["7dda0b"] = 2, a546cc = 1 }) do D(M).monsterSlotsCount = 2 morre(M, g) M.passar(5) eq(slots(M), 2 + n, g) for i = 1, 2 + n do eq(info(M, i).ocupado, true, g .. " espaco " .. i) end for i = 3, 5 do local o = info(M, i) if o.ocupado then M.obj(o.guid).setPosition({ 60 + i, 2, 60 }) end end M.passar(1) end
end)
T("Enforcado: +1 espaco na Loja", function(M, FS4) local n = tonumber(D(M).shopSlotsCount) or FS4.Config.DEFAULT_SHOP_SLOTS morre(M, "f43e6c") eq(D(M).shopSlotsCount, n + 1, "loja") end)
T("Aranha Mumificada: com 1 ou 6 volta ao topo e a reposicao a traz de volta; com 3 fica no descarte", function(M, FS4)
    M.dado = 6 morre(M, "a28f54") M.dado = nil M.passar(3) eq(info(M, 1).guid, "a28f54", "6") M.dado = 3 bate(M, 1, 9) M.passar(4) M.dado = nil M.passar(2) eq(info(M, 1).guid ~= "a28f54" and info(M, 1).ocupado, true, "3") eq(FS4.DeckLook.isHeld("MONSTER"), false, "baralho livre")
end)
T("Cocozinho Encantado: o outro escolhido recarrega um item dele", function(M, FS4) item(M, "Red", "a1d84e", 4) item(M, "Green", "de35a9", 4) M.obj("de35a9").setRotation({ 0, (FS4.Config.COLOR_INFO.Green.rotY + 90) % 360, 0 }) M.passar(0.5) local c = moedas(M, "Blue") morre(M, "f9a269") eq(moedas(M, "Blue"), c + 2, "recompensa antes") aponta(M, "Green") if escolha(M, "Green") then FS4.CardEngine.pickChoice("Green", 1) end M.passar(2) eq(math.floor(M.obj("de35a9").getRotation().y - FS4.Config.COLOR_INFO.Green.rotY + 0.5) % 360, 0, "recarregou") end, TRES)
T("Cocozao: morto em ataque 6 paga o dobro; com 5 ou bomba, nao", function(M)
    local c = moedas(M, "Blue") por(M, 1, "588b10", 1) luta(M) rola(M, 6) M.dado = 4 resolve(M) M.dado = nil M.passar(3) eq(moedas(M, "Blue"), c + 8, "6")
    c = moedas(M, "Blue") D(M).attacksRemaining = 1 por(M, 1, "588b10", 1) luta(M) rola(M, 5) M.dado = 4 resolve(M) M.dado = nil M.passar(3) eq(moedas(M, "Blue"), c + 4, "5") c = moedas(M, "Blue") M.dado = 2 morre(M, "588b10") M.dado = nil eq(moedas(M, "Blue"), c + 2, "bomba")
end)
T("Coracao da Mamae: quem tem mais almas vence; empate, o ativo escolhe", function(M, FS4)
    local venceu FS4.TableAPI.declareWinner = function(c) venceu = c end FS4.TableAPI.countPlayerSouls = function(c) return ({ Blue = 2, Red = 2, Green = 1 })[c] end morre(M, "a41518", "Red") M.passar(2) eq(venceu, nil, "espera") eq(#escolha(M).choices, 2, "empatados") FS4.CardEngine.closeChoice("Blue") M.passar(1) opta(M, FS4.Config.getPlayerLabel("Red")) eq(venceu, "Red", "escolhido")
end, TRES)
T("Coracao da Mamae: so quando a alma e ganha; sozinho na frente vence direto", function(M, FS4) local venceu FS4.TableAPI.declareWinner = function(c) venceu = c end morre(M, "a41518") M.passar(2) eq(venceu, "Blue", "ele mesmo, com 2 almas") eq(D(M).pendingReward, nil, "sem painel de recompensa") end)
T("Entupidor: maos passam para a esquerda antes da recompensa", function(M) poeMao(M, "Blue", 1) poeMao(M, "Red", 3) poeMao(M, "Green", 2) local b, r, g = mao(M, "Blue"), mao(M, "Red"), mao(M, "Green") morre(M, "cd520b") M.passar(3) eq(mao(M, "Red"), b, "Red") eq(mao(M, "Green"), r, "Green") eq(mao(M, "Blue"), g + 3, "Blue") end, TRES)
T("Fome: o ativo mata outro vivo, mesmo se outro matou o monstro", function(M) todosCom(M, 5) morre(M, "a0bbdd", "Red") eq(#mira(M).players, 2, "outros") aponta(M, "Green") vidas(M, 5, 5, 0) end, TRES)
T("Fome: ninguem vivo para matar nao trava", function(M) daVida(M, "Red", 0) morre(M, "a0bbdd") eq(mira(M), nil, "sem janela") end)
T("Furia: o ativo rola: 1-3 um de dano em todos, 4-6 dois", function(M) todosCom(M, 5) morre(M, "d9859d") dadoDoAtivo(M, 3) vidas(M, 4, 4) morre(M, "d9859d") dadoDoAtivo(M, 4) vidas(M, 2, 2) end)
T("Ganancioso: o escolhido perde 7c; pode ser o proprio ativo", function(M, FS4) FS4.TableAPI.changeCoins("Red", 20) local r = moedas(M, "Red") morre(M, "b1918c") eq(#mira(M).players, 2, "todos") aponta(M, "Red") eq(moedas(M, "Red"), r - 7, "Red") end)
T("Ganancioso Encantado: a recompensa e do ativo e o outro ganha 10c", function(M) local b, r = moedas(M, "Blue"), moedas(M, "Red") morre(M, "27b894", "Red") eq(moedas(M, "Blue"), b + 6, "Blue") eq(moedas(M, "Red"), r + 10, "Red") end)
T("Ganancioso Sagrado: a cada morte, a dele tambem, o ativo pode ganhar 3c", function(M)
    por(M, 2, "a88cfa") local b = moedas(M, "Blue") por(M, 1, "853f2c", 1) bate(M, 1, 1, "Red") M.passar(4) opta(M, "Ganhar 3c") eq(moedas(M, "Blue"), b + 3, "outro morreu") M.dado = 2 bate(M, 2, 9) M.dado = nil M.passar(4) opta(M, "Nao ganhar") eq(moedas(M, "Blue"), b + 5, "so a recompensa")
end)
T("Globin, Gordo e Keeper Encantados: depois da recompensa, outro escolhido ganha 3 loots, 2 loots, Xc", function(M)
    local b, r = mao(M, "Blue"), mao(M, "Green") morre(M, "bc3287") aponta(M, "Green") M.passar(3) eq(mao(M, "Blue"), b + 3, "Blue 3") eq(mao(M, "Green"), r + 3, "Green 3") morre(M, "6459f8") aponta(M, "Green") M.passar(3) eq(mao(M, "Blue"), b + 5, "Blue 2") eq(mao(M, "Green"), r + 5, "Green 2")
    b, r = moedas(M, "Blue"), moedas(M, "Green") M.dado = { 5, 2 } morre(M, "54ac5a") aponta(M, "Green") M.dado = nil eq(moedas(M, "Blue"), b + 5, "Blue 5c") eq(moedas(M, "Green"), r + 2, "Green 2c")
end, TRES)
T("Goblin Gosmento: o escolhido descarta 2", function(M, FS4) poeMao(M, "Red", 3) local n = mao(M, "Red") morre(M, "819b23") aponta(M, "Red") for _ = 1, 2 do if escolha(M, "Red") then FS4.CardEngine.pickChoice("Red", 1) end M.passar(1.5) end eq(mao(M, "Red"), n - 2, "descartou 2") end)
T("Gordo Espiador: olha 5 do baralho de loot antes de ganhar os 2", function(M) local n = mao(M, "Blue") morre(M, "1d90f2") eq(D(M).deckLook ~= nil or escolha(M) ~= nil or M.G.FS4.DeckLook.isHeld("LOOT"), true, "olhando") eq(mao(M, "Blue"), n, "o loot espera") end)
T("Gorfador Psiquico: recarrega os itens do ativo, nao os de quem matou", function(M, FS4)
    for c, g in pairs({ Blue = "a1d84e", Red = "de35a9" }) do item(M, c, g, 4) M.obj(g).setRotation({ 0, (FS4.Config.COLOR_INFO[c].rotY + 90) % 360, 0 }) end M.passar(0.5) morre(M, "12225d", "Red") M.passar(1)
    local function virado(c, g) return math.floor(M.obj(g).getRotation().y - FS4.Config.COLOR_INFO[c].rotY + 0.5) % 360 == 90 end eq(virado("Blue", "a1d84e"), false, "Blue") eq(virado("Red", "de35a9"), true, "Red")
end)
T("Milhoso: 2 de dano em um nao ativo vivo sorteado, sem escolha", function(M) todosCom(M, 5) daVida(M, "Red", 0) morre(M, "f0b63e") eq(mira(M), nil, "sem escolha") vidas(M, 5, 0, 3) end, TRES)
T("Mega Mumia: ataque declarado descarta 1 de cada outro; morta, o ativo mata ate 3, um por vez", function(M, FS4)
    poeMao(M, "Red", 1) poeMao(M, "Green", 1) local r, g, b = mao(M, "Red"), mao(M, "Green"), mao(M, "Blue") por(M, 1, "6ccf23", 1) luta(M) for _, c in ipairs({ "Red", "Green", "Yellow" }) do if escolha(M, c) then FS4.CardEngine.pickChoice(c, 1) end M.passar(1.5) end eq(mao(M, "Red"), r - 1, "Red") eq(mao(M, "Green"), g - 1, "Green") eq(mao(M, "Blue"), b, "Blue")
    todosCom(M, 5) ataca(M, 6) M.passar(3) opta(M, FS4.Config.getPlayerLabel("Red")) eq(vida(M, "Red"), 0, "1o") opta(M, FS4.Config.getPlayerLabel("Yellow")) eq(vida(M, "Yellow"), 0, "2o") opta(M, "Nao matar") eq(vida(M, "Green"), 5, "parou")
end, QUATRO)

-- Ataques ---------------------------------------------------------------------------------------------------------------------------------
T("Chicoteador: qualquer ataque declarado, tambem ao topo do baralho; 1-2 fere quem atacou", function(M)
    por(M, 1, "5d70ad") todosCom(M, 5) D(M).attacksRemaining = 3 M.dado = 2 luta(M, 2) M.dado = nil eq(vida(M, "Blue"), 4, "outro monstro") M.G.FS4.Combat.endCombat("x", true) D(M).phase = "ACAO" M.dado = 3 luta(M, 1) M.dado = nil eq(vida(M, "Blue"), 4, "3 nada")
    M.G.FS4.Combat.endCombat("x", true) D(M).phase = "ACAO" noTopo(M, HUSH) M.dado = 1 atacaTopo(M) M.dado = nil eq(vida(M, "Blue"), 3, "topo, uma vez so")
end)
T("Chicoteador: o ataque ao topo que o revelou nao conta", function(M) todosCom(M, 5) noTopo(M, "5d70ad") M.dado = 1 atacaTopo(M) M.dado = nil eq(alvo(M), "5d70ad", "atacado") eq(vida(M, "Blue"), 5, "sem dano") end)

-- Indomavel, Os Cavaleiros e A Fera! ------------------------------------------------------------------------------------------------------
local FERA, SATAN, DOGMA = "0203de", "75f5ab", "7d7490"
local function porCavaleiros(M, vidaM) M.porMonstro(1, FERA) M.obj(FERA).setRotation({ 0, 180, 180 }) M.passar(2.5) if vidaM then info(M, 1).counter.call("setValue", vidaM) M.passar(0.2) end end
T("Mega Satan (Indomavel): revelado do baralho abre um espaco para ele", function(M) noTopo(M, SATAN) local a, b, n = info(M, 1).guid, info(M, 2).guid, slots(M) atacaTopo(M, 2) M.passar(4) eq(slots(M), n + 1, "espacos") eq(info(M, n + 1).guid, SATAN, "no novo") eq(info(M, 1).guid, a, "1") eq(info(M, 2).guid, b, "2 nao foi coberto") eq(alvo(M), SATAN, "atacado") end)
T("Mega Satan (Indomavel): ninguem pode cobrir ele", function(M, FS4) por(M, 1, SATAN) for _, s in ipairs(FS4.MonsterSlots.free()) do eq(s ~= 1, true, "livre") end end)
T("Os Cavaleiros: em vez de morrer, +1 ponto, 1 tesouro para o ativo, ataque cancelado e vida cheia", function(M, FS4)
    porCavaleiros(M, 1) eq(FS4.MonstersExtra.getDef(FERA).name, "Os Cavaleiros", "face") local n, a = tesouros(M, "Blue"), almas(M, "Blue") luta(M) ataca(M, 6) M.passar(4) eq(info(M, 1).guid, FERA, "continua") eq(info(M, 1).vida, info(M, 1).stats.vida, "vida cheia") eq(FS4.CustomCards.getCounters(FERA), 1, "ponto") eq(tesouros(M, "Blue"), n + 1, "tesouro") eq(lutando(M), false, "cancelado") eq(almas(M, "Blue"), a, "sem alma")
    salva(M) eq(FS4.CustomCards.getCounters(FERA), 1, "salvo")
end)
T("Os Cavaleiros: bomba tambem conta e o tesouro e do ativo; deve ser atacado 1 vez por turno", function(M, FS4) porCavaleiros(M, 1) eq(preso(M), true, "deve") local n = tesouros(M, "Blue") bate(M, 1, 5, "Red") M.passar(3) eq(tesouros(M, "Blue"), n + 1, "ativo") luta(M) FS4.Combat.endCombat("x", true) eq(preso(M), false, "ja atacou") end)
T("Os Cavaleiros: no 4o ponto viram A Fera!, com vida dela, e cada jogador rola", function(M, FS4)
    porCavaleiros(M, 1) FS4.CustomCards.setCounters(FERA, 3) todosCom(M, 5) M.dado = { 4, 2, 2 } bate(M, 1, 5) M.passar(4) M.dado = nil eq(M.obj(FERA).is_face_down, false, "virou") eq(info(M, 1).vida, 6, "vida da Fera") eq(FS4.CustomCards.getCounters(FERA), 0, "pontos") vidas(M, 5, 0, 0, "os empatados no menor morrem")
end, TRES)
T("A Fera!: atacada, todos rolam e o menor morre; morta, vira alma", function(M) por(M, 1, FERA) todosCom(M, 5) M.dado = { 5, 2, 4 } luta(M) M.dado = nil M.passar(1) vidas(M, 5, 0, 5) bate(M, 1, 9) M.passar(5) eq(almas(M, "Blue") > 0, true, "alma") end, TRES)
T("Dogma: descarta so os outros monstros, repoe, e morto chama Os Cavaleiros para um espaco deles", function(M, FS4)
    por(M, 1, DOGMA) por(M, 2, COMUM) luta(M) M.passar(5) eq(info(M, 2).guid ~= COMUM and info(M, 2).ocupado, true, "trocado") eq(alvo(M), DOGMA, "luta continua") local n = slots(M) bate(M, 1, 99) M.passar(8)
    eq(slots(M), n + 1, "espaco deles") eq(info(M, n + 1).guid, FERA, "Os Cavaleiros") eq(M.obj(FERA).is_face_down, true, "face") eq(info(M, 1).ocupado, true, "o do Dogma foi reposto")
end)

-- Rivalidade e limites -----------------------------------------------------------------------------------------------------------------------
T("Krampus e Os Cavaleiros juntos: um ataque para cada", function(M, FS4) por(M, 2, "2196fc") porCavaleiros(M) D(M).attacksRemaining = 2 luta(M, 2) FS4.Combat.endCombat("x", true) D(M).phase = "ACAO" eq(preso(M), true, "falta o outro") luta(M, 1) FS4.Combat.endCombat("x", true) eq(preso(M), false, "os dois") end)
T("Zerar o mais rico: empate de 5 jogadores lista os 5", function(M, FS4) for _, c in ipairs(D(M).activePlayers) do FS4.TableAPI.changeCoins(c, 50 - moedas(M, c)) end efeito(M, "Blue", { kind = "greedWipeRichest" }) opta(M, FS4.Config.getColorName("Teal")) eq(moedas(M, "Teal"), 0, "o 5o da lista") end, { "Blue", "Red", "Green", "Yellow", "Teal" })

print(ok .. " ok, " .. falhas .. " falhas")
if falhas > 0 then error(falhas .. " teste(s) falharam", 0) end
