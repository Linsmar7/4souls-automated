-- ============================================================================
-- cenarios_tts.lua — cenarios que rodam DENTRO do Tabletop Simulator, no script Global
-- Quem envia e le o resultado e tests/run_tts.py. Usa so funcoes do proprio TTS, por isso o
-- mesmo arquivo tambem roda na mesa simulada:  python tests/run_real.py cenarios_tts.lua
-- ============================================================================
local SACO, CANTIL, BUMBO, MONSTRO = "120f83", "f9787b", "c35204", "f198c7"
TESTE_AUTO = { fim = false, linhas = {}, falhas = 0 }
local R, S = TESTE_AUTO, FS4.State.data

local function esperar(seg)
    local co = coroutine.running()
    Wait.time(function()
        local vivo, erro = coroutine.resume(co)
        if not vivo then R.erroSolto = tostring(erro) end
    end, seg)
    coroutine.yield()
end
local function eq(a, b, m) if a ~= b then error(m .. " = " .. tostring(a) .. ", esperado " .. tostring(b), 0) end end
-- O que esta escrito na tela do contador (nao a variavel)
local function mostra(cor, nome) return FS4.TableAPI.getPlayerCounter(cor, nome).getButtons()[1].label end
local function mao(cor) return Player[cor].getHandObjects() end

local function pegar(guid, pos, rotY)
    local rot = { 0, rotY or 180, 0 }
    local o = getObjectFromGUID(guid)
    if o then o.setRotation(rot) o.setPosition(pos) return o end
    for _, d in ipairs(getObjects()) do
        if d.type == "Deck" or d.type == "Bag" then
            for _, c in ipairs(d.getObjects()) do
                if c.guid == guid then
                    local achada = d.takeObject({ guid = guid, position = pos, rotation = rot, smooth = false })
                    esperar(0.5)
                    return achada
                end
            end
        end
    end
    error("carta " .. guid .. " nao esta na mesa", 0)
end
local function darItem(cor, slot, guid)
    local p = PONTOS[cor][slot]
    local o = pegar(guid, { p[1], 1.9, p[3] }, FS4.Config.COLOR_INFO[cor].rotY)
    esperar(1)
    onObjectDrop(cor, o) -- o mod so percebe a carta quando alguem a solta
    esperar(3)
    return o
end
local function tirar(guid) pegar(guid, { 0, 3, 60 }) esperar(2.5) end
local function esvaziarMao(cor)
    for _ = 1, 15 do
        local c = mao(cor)[1]
        if not c then return end
        FS4.TableAPI.discardCard(c, "LOOT", true)
        esperar(0.6)
    end
    error("a mao nao esvaziou", 0)
end
-- Recomeca o turno do Azul com dois jogadores, sem Salas
local function recomecar()
    Turns.enable = false
    FS4.Combat.endCombat("teste", true)
    for _, c in ipairs({ "Blue", "Red" }) do
        if S.pendingDeaths[c] then FS4.Combat.closeDeathAssistant(c, false) end
        FS4.TableAPI.getPlayerCounter(c, "Vida").call("setValue", 2)
    end
    S.started, S.turnNumber, S.activeColor, S.activePlayers = true, (S.turnNumber or 0) + 10, "Blue", { "Blue", "Red" }
    S.roomsEnabled, S.phase = false, "ACAO"
    FS4.State.resetTurnCounters()
    esperar(1.5)
end

local CENARIOS = {
    { "Saco de Pancadas: ferido, o coracao volta para 4 no fim do turno", function()
        darItem("Blue", 4, SACO)
        eq(mostra("Blue", "Vida"), "4", "coracao ao entrar")
        FS4.CardEngine.dealNonCombatDamageToPlayer("Blue", 3, "teste") esperar(1.5)
        eq(mostra("Blue", "Vida"), "1", "coracao ferido")
        FS4_UI_EndTurn(Player.Blue) esperar(7)
        eq(S.activeColor, "Red", "vez")
        eq(mostra("Blue", "Vida"), "4", "coracao depois do turno")
    end },
    { "Saco de Pancadas: morto, o coracao volta para 4 no fim do turno", function()
        darItem("Blue", 4, SACO)
        FS4.CardEngine.dealNonCombatDamageToPlayer("Blue", 9, "teste") esperar(3)
        eq(FS4.TableAPI.getLife("Blue"), 0, "vida")
        FS4.Combat.closeDeathAssistant("Blue", true) esperar(8)
        eq(S.activeColor, "Red", "vez")
        eq(mostra("Blue", "Vida"), "4", "coracao depois do turno")
    end },
    { "Cantil Vazio: a espadinha muda quando a mao fica vazia", function()
        tirar(SACO)
        esvaziarMao("Blue")
        FS4.TableAPI.changeCoins("Blue", 5) esperar(1)
        FS4.TableAPI.drawLootToPlayer("Blue", 1, nil, true) esperar(2.5)
        eq(#mao("Blue"), 1, "cartas na mao")
        darItem("Blue", 4, CANTIL)
        eq(mostra("Blue", "Ataque"), "1", "espadinha com 1 carta")
        esvaziarMao("Blue") esperar(3)
        eq(mostra("Blue", "Ataque"), "2", "espadinha de mao vazia")
        FS4.TableAPI.drawLootToPlayer("Blue", 1, nil, true) esperar(4)
        eq(mostra("Blue", "Ataque"), "1", "espadinha depois de comprar")
        tirar(CANTIL)
    end },
    { "Espadinha igual ao dano tirado do monstro", function()
        local s = FS4.Config.MONSTER_SLOTS[1]
        pegar(MONSTRO, { s.pos.x, 2.6, s.pos.z }) esperar(4)
        S.tempAttackBonusByColor.Blue = 1
        FS4.HUD.refreshAll() esperar(1)
        local espadinha = tonumber(mostra("Blue", "Ataque"))
        eq(espadinha, 2, "espadinha")
        local antes = FS4.Combat.getMonsterInfo(1).vida
        local sorteio = math.random
        math.random = function(a, b) if a == 1 and b == 6 then return 6 end if b then return sorteio(a, b) elseif a then return sorteio(a) end return sorteio() end
        FS4.Combat.startAttack(1, "Blue")
        FS4.Combat.rollAttackDie("Blue")
        math.random = sorteio
        FS4.Stack.resolveTop("Blue") esperar(1.5)
        eq(antes - FS4.Combat.getMonsterInfo(1).vida, espadinha, "dano")
    end },
    -- Os dois ultimos deixam as cartas na mesa: run_tts.py abre o menu de verdade e tira a foto
    { "Bum-Bo!: marcador Nv fora da carta (por numero)", function()
        FS4.TableAPI.changeCoins("Blue", 2)
        local carta = darItem("Blue", 4, BUMBO)
        FS4.CardButtons.refreshAll() esperar(1.5)
        local b = carta.getButtons()
        eq(b and #b, 1, "quantidade de marcadores")
        eq(tostring(b[1].label):sub(1, 3), "Nv:", "texto do marcador")
        local z = b[1].position.z or b[1].position[3]
        eq(-z - b[1].height / 1000 >= 1.55, true, "marcador fora da carta (posicao " .. tostring(z) .. ")")
    end },
    { "Saco de Pancadas na mesa do Vermelho, para abrir o menu", function()
        local o = darItem("Red", 4, SACO)
        eq(FS4.CardButtons.findCardOwner(o), "Red", "dono")
    end },
}

local co = coroutine.create(function()
    local eu = Player.getPlayers()[1]
    if eu and eu.color ~= "Blue" then eu.changeColor("Blue") esperar(1.5) end
    for _, c in ipairs(CENARIOS) do if not TESTE_SO or c[1]:find(TESTE_SO, 1, true) then
        -- Um coroutine por cenario: o erro de um nao derruba os outros
        local acabou, certo, erro = false, false, nil
        local filho = coroutine.create(function() recomecar() c[2]() acabou, certo = true, true end)
        local vivo, e = coroutine.resume(filho)
        if not vivo then acabou, erro = true, e end
        local limite = 90
        while not acabou and limite > 0 do
            esperar(0.5)
            limite = limite - 0.5
            if R.erroSolto then acabou, erro, R.erroSolto = true, R.erroSolto, nil end
        end
        if not certo then R.falhas = R.falhas + 1 end
        table.insert(R.linhas, (certo and "ok    " or "FALHA ") .. c[1] .. (certo and "" or "  -> " .. tostring(erro or "nao terminou em 90 s")))
    end end
    R.fim = true
end)
local vivo, erro = coroutine.resume(co)
if not vivo then error(erro, 0) end
