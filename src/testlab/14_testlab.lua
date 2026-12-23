-- ============================================================================
-- 14_testlab.lua — Diretor de Cenarios & Laboratorio QA Visual (Bots + UI)
-- Injetado APENAS no save TS_Save_FourSouls_TestLab.json (--testlab).
-- Permite clicar em cenarios reais completos e assistir os 4 bots jogarem
-- passo a passo na mesa, testando cartas, Pilha, Combate, Salas, Morte e 3D!
-- ============================================================================

FS4 = FS4 or {}

do
    local TestLab = {}
    local forcedD6 = nil
    local labOpen = true
    local stepDelay = 1.8
    local runToken = 0
    local isRunning = false
    local _orig_math_random = math.random

    math.random = function(a, b)
        if forcedD6 and a == 1 and b == 6 then
            return forcedD6
        end
        if b ~= nil then
            return _orig_math_random(a, b)
        elseif a ~= nil then
            return _orig_math_random(a)
        else
            return _orig_math_random()
        end
    end

    local function setStatus(title, detail)
        pcall(function()
            UI.setValue("fs4_lab_status_title", tostring(title or "Pronto — escolha um cenario abaixo"))
            UI.setValue("fs4_lab_status_detail", tostring(detail or "Os 4 bots executarao as acoes passo a passo na mesa."))
        end)
    end

    function TestLab.refreshUI()
        pcall(function()
            UI.setAttribute("fs4_lab_panel", "active", labOpen and "true" or "false")
            UI.setValue("fs4_lab_d6_lbl", forcedD6 and ("Dado: FORCADO=" .. tostring(forcedD6)) or "Dado: Normal")
            local spd = (stepDelay >= 2.5) and "Lento (3s)" or ((stepDelay <= 1.0) and "Rapido (0.9s)" or "Normal (1.8s)")
            UI.setValue("fs4_lab_speed_lbl", "Velocidade: " .. spd)
        end)
    end

    function TestLab.togglePanel()
        labOpen = not labOpen
        TestLab.refreshUI()
    end

    function TestLab.setSpeed(sec)
        stepDelay = tonumber(sec) or 1.8
        TestLab.refreshUI()
    end

    function TestLab.setForcedD6(val)
        val = tonumber(val)
        if val and val >= 1 and val <= 6 then
            forcedD6 = math.floor(val)
        else
            forcedD6 = nil
        end
        TestLab.refreshUI()
    end

    function TestLab.stopScenario()
        runToken = runToken + 1
        isRunning = false
        forcedD6 = nil
        setStatus("Cenario interrompido", "Clique em qualquer cenario para iniciar uma nova simulacao.")
        TestLab.refreshUI()
    end

    -- Helper: busca carta nas 742 por GUID ou nome
    local function findCardInDB(query, preferTipo)
        query = tostring(query or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
        if query == "" or type(FS4.CardsDB) ~= "table" then return nil, nil end
        if FS4.CardsDB[query] then return query, FS4.CardsDB[query] end
        local fbG, fbE = nil, nil
        for g, e in pairs(FS4.CardsDB) do
            local n = tostring(e.nome or ""):lower()
            if n == query then
                if not preferTipo or e.tipo == preferTipo then return g, e end
                fbG, fbE = g, e
            elseif n:find(query, 1, true) then
                if not preferTipo or e.tipo == preferTipo then
                    if not fbG then fbG, fbE = g, e end
                elseif not fbG then fbG, fbE = g, e end
            end
        end
        return fbG, fbE
    end

    local function extractCardByGuid(guid, destPos, destRot, dealToColor, callback)
        local direct = getObjectFromGUID(guid)
        if FS4.TableAPI.isValid(direct) then
            if dealToColor then
                pcall(function() direct.deal(1, dealToColor) end)
            else
                direct.setPositionSmooth(destPos, false, false)
                direct.setRotationSmooth(destRot or { 0, 180, 0 }, false, false)
            end
            if callback then Wait.time(function() callback(direct) end, 0.35) end
            return true
        end
        for _, obj in ipairs(getObjects()) do
            if FS4.TableAPI.isValid(obj) and (obj.tag == "Deck" or obj.tag == "Bag") then
                local ok, items = pcall(function() return obj.getObjects() end)
                if ok and type(items) == "table" then
                    for _, it in ipairs(items) do
                        if it.guid == guid then
                            obj.takeObject({
                                guid = guid,
                                position = destPos or { 0, 3, 0 },
                                rotation = destRot or { 0, 180, 0 },
                                smooth = false,
                                callback_function = function(spawned)
                                    if dealToColor and FS4.TableAPI.isValid(spawned) then
                                        Wait.frames(function() pcall(function() spawned.deal(1, dealToColor) end) end, 3)
                                    end
                                    if callback then Wait.time(function() callback(spawned) end, 0.35) end
                                end
                            })
                            return true
                        end
                    end
                end
            end
        end
        return false
    end

    function TestLab.spawnCard(query, targetMode, playerColor, onSpawned)
        playerColor = FS4.Config.isValidPlayerColor(playerColor) and playerColor or (FS4.State.data.activeColor or "Blue")
        local prefer = (targetMode == "MONSTER") and "MONSTRO" or ((targetMode == "ROOM") and "SALA" or nil)
        local guid, entry = findCardInDB(query, prefer)
        if not guid then return nil, nil end

        local destPos, destRot, dealColor = { 0, 2.5, 0 }, { 0, 180, 0 }, nil
        if targetMode == "MONSTER" then
            local slot = FS4.Config.MONSTER_SLOTS[1]
            destPos = { slot.pos.x, slot.pos.y + 1.2, slot.pos.z }
        elseif targetMode == "ROOM" then
            local cfg = FS4.Config.DECKS.ROOM
            destPos = { cfg.slotPos.x, cfg.slotPos.y + 1.2, cfg.slotPos.z }
        elseif targetMode == "HAND" or (targetMode == "GIVE" and entry.tipo == "LOOT") then
            dealColor = playerColor
            destPos = { 1.71, 3.0, -2.95 }
        else
            local free = FS4.TableAPI.findFreeItemSlot(playerColor)
            if free then
                destPos = { free.pos.x, free.pos.y + 0.8, free.pos.z }
                destRot = free.rot
            end
        end

        extractCardByGuid(guid, destPos, destRot, dealColor, function(card)
            if targetMode == "ROOM" and FS4.Rooms and FS4.Rooms.onRoomRevealed then
                FS4.Rooms.onRoomRevealed(card, playerColor)
            end
            if FS4.CardButtons and FS4.CardButtons.refreshAll then FS4.CardButtons.refreshAll() end
            if FS4.BoardButtons and FS4.BoardButtons.refreshMonsterAttackButtons then FS4.BoardButtons.refreshMonsterAttackButtons() end
            if onSpawned then onSpawned(card, guid, entry) end
        end)
        return guid, entry
    end

    -- Ativa 4 bots com recursos prontos para os cenarios
    function TestLab.setup4Bots(silent)
        local bots = { "Blue", "Red", "Green", "Yellow" }
        FS4.State.data.started = true
        FS4.State.data.activePlayers = bots
        FS4.State.data.activeColor = "Blue"
        FS4.State.data.turnNumber = math.max(1, tonumber(FS4.State.data.turnNumber) or 1)
        FS4.State.data.phase = "ACAO"
        FS4.State.data.combatRollAutoSec = 0 -- desliga auto-resolve durante cenarios para ver a Pilha claramente!
        FS4.State.resetTurnCounters()

        for _, c in ipairs(bots) do
            local cur = FS4.TableAPI.getCoins(c)
            if cur < 15 then FS4.TableAPI.changeCoins(c, 15 - cur, true) end
            local vc = FS4.TableAPI.getPlayerCounter(c, "Vida")
            if FS4.TableAPI.isValid(vc) then pcall(function() vc.call("setValue", 2) end) end
            if FS4.TableAPI.getHandCount(c) < 3 then
                FS4.TableAPI.drawLootToPlayer(c, 3, nil, true)
            end
        end
        FS4.Shop.refillEmptySlots("Setup TestLab", true)
        if FS4.Rooms and FS4.Rooms.revealInitialRoom then FS4.Rooms.revealInitialRoom(true) end
        Wait.time(function()
            if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
            if FS4.CardButtons and FS4.CardButtons.refreshAll then FS4.CardButtons.refreshAll() end
        end, 0.7)
        if not silent then
            setStatus("4 Bots Prontos!", "Azul, Vermelho, Verde e Amarelo com 15c, 2 HP e Loots.")
        end
    end

    -- Executor generico de cenarios passo a passo (com pausa/cancelamento limpo!)
    local function runSteps(scenarioTitle, steps, onComplete)
        runToken = runToken + 1
        local myToken = runToken
        isRunning = true
        local total = #steps

        local function execStep(idx)
            if runToken ~= myToken then return end
            if idx > total then
                isRunning = false
                forcedD6 = nil
                setStatus("✓ Concluido: " .. scenarioTitle, "Todos os " .. tostring(total) .. " passos foram executados!")
                TestLab.refreshUI()
                if onComplete then onComplete() end
                return
            end
            local st = steps[idx]
            setStatus(scenarioTitle .. " (" .. tostring(idx) .. "/" .. tostring(total) .. ")", st.msg or "")
            pcall(st.fn)
            Wait.time(function() execStep(idx + 1) end, st.wait or stepDelay)
        end

        execStep(1)
    end

    -- ========================================================================
    -- 8 CENARIOS REAIS COMPLETOS COM BOTS!
    -- ========================================================================
    local SCENARIOS = {}

    -- CENARIO 1: Combate Completo + Passivos (Cancer + Chifre Curvo vs Mordizita)
    SCENARIOS[1] = {
        name = "C1: Combate + Passivos",
        steps = function() return {
            { msg = "Preparando 4 bots e equipando Cancer + Chifre Curvo em Azul...", fn = function()
                TestLab.setup4Bots(true)
                TestLab.spawnCard("57417c", "BOARD", "Blue") -- Cancer (+1 na 1a rolagem)
                TestLab.spawnCard("d50cd2", "BOARD", "Blue") -- Chifre Curvo (+1 ATK na 1a rolagem)
                TestLab.spawnCard("0b8284", "MONSTER", "Blue") -- Mordizita (2 HP, 3+, -1 na prox rolagem)
            end, wait = stepDelay + 0.6 },
            { msg = "Azul declara ataque em Mordizita (intencao de ataque)...", fn = function()
                FS4.Combat.startAttack(1, "Blue")
            end },
            { msg = "Azul rola d6=2 -> Cancer (+1) transforma em 3+! Empilhado na Pilha...", fn = function()
                TestLab.setForcedD6(2)
                FS4.Combat.rollAttackDie("Blue")
            end },
            { msg = "Resolvendo topo da Pilha: ACERTO com Chifre Curvo (+1 ATK = 2 dano -> derrota Mordizita!)...", fn = function()
                FS4.Stack.resolveTop("Blue")
                TestLab.setForcedD6(0)
            end }
        } end
    }

    -- CENARIO 2: Guerra na Pilha (Bomba! + Feijao Branco! + Dado)
    SCENARIOS[2] = {
        name = "C2: Guerra na Pilha (LIFO)",
        steps = function() return {
            { msg = "Preparando 4 bots e entregando Bomba!, Feijao Branco! e Fragmento de Dados...", fn = function()
                TestLab.setup4Bots(true)
                TestLab.spawnCard("93262e", "HAND", "Blue")   -- Bomba!
                TestLab.spawnCard("fb0fd4", "HAND", "Red")    -- Feijao Branco!
                TestLab.spawnCard("7ad3ad", "HAND", "Green")  -- Fragmento de Dados
            end, wait = stepDelay + 0.5 },
            { msg = "Azul joga Bomba! na Pilha (Pilha #1)...", fn = function()
                local c = getObjectFromGUID("93262e")
                if FS4.TableAPI.isValid(c) then FS4.CardButtons.playLootFromHand(c, "Blue") end
            end },
            { msg = "Vermelho RESPONDE em cima com Feijao Branco! (Pilha #2 — LIFO)...", fn = function()
                local c = getObjectFromGUID("fb0fd4")
                if FS4.TableAPI.isValid(c) then FS4.CardButtons.playLootFromHand(c, "Red") end
            end },
            { msg = "Resolvendo Pilha #2: Feijao Branco! ANULA a Bomba! de Azul!", fn = function()
                FS4.Stack.resolveTop("Red")
            end },
            { msg = "Verde rola d6=2 na Pilha e usa +1/-1 ou Fragmento de Dados para rerolar!", fn = function()
                TestLab.setForcedD6(2)
                FS4.Stack.push({ type = "ROLAGEM", ownerColor = "Green", title = "Rolagem de Verde", rollBase = 2, rollMod = 0, rollSource = "JOGADOR" })
                TestLab.setForcedD6(5)
            end },
            { msg = "Verde joga Fragmento de Dados e resolve -> rerola o 2 para 5!", fn = function()
                local c = getObjectFromGUID("7ad3ad")
                if FS4.TableAPI.isValid(c) then FS4.CardButtons.playLootFromHand(c, "Green") end
                Wait.time(function() FS4.Stack.resolveTop("Green") end, 0.6)
                Wait.time(function() FS4.Stack.resolveTop("Green"); TestLab.setForcedD6(0) end, 1.3)
            end, wait = stepDelay + 0.8 }
        } end
    }

    -- CENARIO 3: Morte em Cadeia + Protecoes (Coracao Negro, Mao Esquerda, Carta Santa, Ankh)
    SCENARIOS[3] = {
        name = "C3: Mortes & Protecoes",
        steps = function() return {
            { msg = "Equipando Mao Esquerda (Verde), Costela do Greed (Vermelho) e Ankh Quebrado (Amarelo)...", fn = function()
                TestLab.setup4Bots(true)
                TestLab.spawnCard("0af1f9", "BOARD", "Green")  -- Mao Esquerda
                TestLab.spawnCard("9dcf56", "BOARD", "Red")    -- Costela do Greed
                TestLab.spawnCard("3e5afa", "BOARD", "Yellow") -- Ankh Quebrado
            end, wait = stepDelay + 0.5 },
            { msg = "Azul aplica Escudo Real (V. O Hierofante: previne 2 dano) em si mesmo...", fn = function()
                FS4.CardEngine.executeEffect({ kind = "preventDamage", amount = 2 }, "Blue", "V. O Hierofante")
            end },
            { msg = "Azul sofre 2 dano de Bomba Troll -> Escudo absorve 100% (Vida intacta!)...", fn = function()
                FS4.CardEngine.dealNonCombatDamageToPlayer("Blue", 2, "Bombas Troll!")
            end },
            { msg = "Azul ativa Carta Santa em Amarelo e Coracao Negro em Vermelho...", fn = function()
                FS4.CardEngine.executeEffect({ kind = "holyCardProtect" }, "Yellow", "Carta Santa")
                FS4.CardEngine.executeEffect({ kind = "blackHeartProtect", casterColor = "Blue" }, "Red", "Coracao Negro")
            end },
            { msg = "Vermelho MORRE! Coracao Negro da 2 dano nos outros + Costela protege Vermelho + Carta Santa salva Amarelo!", fn = function()
                local vc = FS4.TableAPI.getPlayerCounter("Red", "Vida")
                if FS4.TableAPI.isValid(vc) then pcall(function() vc.call("setValue", 0) end) end
                if type(processarMorteIsaac) == "function" then processarMorteIsaac({ cor = "Red" }) end
            end }
        } end
    }

    -- CENARIO 4: Botoes 3D nas Cartas (Ativar, Pagar $, Contadores Pts)
    SCENARIOS[4] = {
        name = "C4: Botoes 3D (Ativar/Pagar/Pts)",
        steps = function() return {
            { msg = "Colocando O Osso, Saco-de-Lixo, Caixa do Alabastro em Azul e Caca-Niqueis na Sala...", fn = function()
                TestLab.setup4Bots(true)
                TestLab.spawnCard("6436b0", "BOARD", "Blue") -- O Osso (Ativar + Pts + 3 pagos)
                TestLab.spawnCard("acd5b0", "BOARD", "Blue") -- Saco-de-Lixo ($3c / $4c / $6c)
                TestLab.spawnCard("841f52", "BOARD", "Blue") -- Caixa do Alabastro (Pts)
                TestLab.spawnCard("c33df6", "ROOM", "Blue")  -- Sala Paga: Caca-Niqueis ($3c)
            end, wait = stepDelay + 0.7 },
            { msg = "Bot Azul clica no botao 3D 'Ativar' de O Osso -> vira 90° e entra na Pilha!", fn = function()
                local o = getObjectFromGUID("6436b0")
                if FS4.TableAPI.isValid(o) then FS4.CardButtons.handleActivateClick(o, "Blue") end
            end },
            { msg = "Resolvendo Pilha -> O Osso ganha +1 Ponto (badge 'Pts: 1' atualiza na carta!)...", fn = function()
                FS4.Stack.resolveTop("Blue")
            end },
            { msg = "Bot Azul clica no botao 3D '$ 3c' da Sala Caca-Niqueis (dado forcado=5 -> +7c!)...", fn = function()
                TestLab.setForcedD6(5)
                local r = getObjectFromGUID("c33df6")
                if FS4.TableAPI.isValid(r) then FS4.CardButtons.handlePayClick(r, "Blue", 1) end
            end },
            { msg = "Resolvendo Caca-Niqueis na Pilha -> +7c automatico!", fn = function()
                FS4.Stack.resolveTop("Blue")
                Wait.time(function() FS4.Stack.resolveTop("Blue"); TestLab.setForcedD6(0) end, 0.7)
            end, wait = stepDelay + 0.6 },
            { msg = "Bot Azul clica no botao 3D '$ 4c (Loot)' de Saco-de-Lixo e resolve!", fn = function()
                local s = getObjectFromGUID("acd5b0")
                if FS4.TableAPI.isValid(s) then FS4.CardButtons.handlePayClick(s, "Blue", 2) end
                Wait.time(function() FS4.Stack.resolveTop("Blue") end, 0.7)
            end }
        } end
    }

    -- CENARIO 5: Salas Dinamicas (Desconto, Espinhos, Dinheiro Sujo, Sala de Dados!!)
    SCENARIOS[5] = {
        name = "C5: Salas & Triggers de Turno",
        steps = function() return {
            { msg = "Revelando Sala 'Bencao do Desconto' (-5c na Loja) -> Azul compra item por 5c!", fn = function()
                TestLab.setup4Bots(true)
                TestLab.spawnCard("d2c802", "ROOM", "Blue") -- Bencao do Desconto (-5c)
            end, wait = stepDelay + 0.5 },
            { msg = "Bot Azul compra Slot 1 da Loja com desconto automatico de -5c!", fn = function()
                FS4.Shop.buySlot(1, "Blue")
            end },
            { msg = "Trocando Sala para 'Chao com Espinhos' -> Vermelho rola 1 e sofre 1 dano!", fn = function()
                TestLab.spawnCard("d6967c", "ROOM", "Blue") -- Chao com Espinhos
            end, wait = stepDelay + 0.5 },
            { msg = "Vermelho rola 1 na Pilha e resolve -> Chao com Espinhos causa 1 dano!", fn = function()
                FS4.Stack.push({ type = "ROLAGEM", ownerColor = "Red", title = "Dado Vermelho", rollBase = 1, rollMod = 0, rollSource = "JOGADOR" })
                Wait.time(function() FS4.Stack.resolveTop("Red") end, 0.7)
            end },
            { msg = "Revelando 'Sala de Dados!!' -> TODOS descartam a mao e compram 3 Loot automaticamente!", fn = function()
                TestLab.spawnCard("96e9b1", "ROOM", "Blue") -- Sala de Dados!!
            end }
        } end
    }

    -- CENARIO 6: Economia Maluca (Ficha de Poker + Moeda Falsificada + Cartao de Credito + Jera)
    SCENARIOS[6] = {
        name = "C6: Economia & Combo de Moedas",
        steps = function() return {
            { msg = "Equipando Ficha de Poker + Moeda Falsificada em Azul...", fn = function()
                TestLab.setup4Bots(true)
                TestLab.spawnCard("4ff95c", "BOARD", "Blue") -- Ficha de Poker
                TestLab.spawnCard("0792fd", "BOARD", "Blue") -- Moeda Falsificada (+1c)
            end, wait = stepDelay + 0.5 },
            { msg = "Azul joga Cartao de Credito -> 1a compra na Loja custa 0c!", fn = function()
                FS4.CardEngine.executeEffect({ kind = "freeFirstShopBuyThisTurn" }, "Blue", "Cartao de Credito")
                Wait.time(function() FS4.Shop.buySlot(1, "Blue") end, 0.6)
            end },
            { msg = "1o ganho de moedas (+5c) dispara Ficha de Poker (d6=5 -> DOBRA p/ 10c + Moeda Falsificada = 11c!)...", fn = function()
                TestLab.setForcedD6(5)
                FS4.TableAPI.changeCoins("Blue", 5)
                Wait.time(function() FS4.Stack.resolveTop("Blue"); TestLab.setForcedD6(0) end, 0.8)
            end },
            { msg = "Azul joga Jera (compra X Loots = cartas na mao) e As de Ouros!", fn = function()
                FS4.CardEngine.executeEffect({ kind = "jeraLoot" }, "Blue", "Jera")
                Wait.time(function() FS4.CardEngine.executeEffect({ kind = "aceOfDiamonds" }, "Blue", "As de Ouros") end, 0.7)
            end }
        } end
    }

    -- CENARIO 7: Chefes, Eventos & Maldicoes (Bau Sombrio, Maldicao da Dor, Pin, Satan!)
    SCENARIOS[7] = {
        name = "C7: Eventos, Maldicoes & Chefes",
        steps = function() return {
            { msg = "Revelando Evento 'Bau Sombrio' no Slot 1 e clicando em Resolver (d6=4 -> +3c!)...", fn = function()
                TestLab.setup4Bots(true)
                TestLab.setForcedD6(4)
                TestLab.spawnCard("19e9ea", "MONSTER", "Blue") -- Bau Sombrio
            end, wait = stepDelay + 0.5 },
            { msg = "Resolvendo Bau Sombrio no Slot 1 -> rola d6 e paga +3c!", fn = function()
                FS4.Combat.resolveEventSlot(1, "Blue")
                Wait.time(function() FS4.Stack.resolveTop("Blue"); TestLab.setForcedD6(0) end, 0.8)
            end },
            { msg = "Colocando 'Pin' no Slot 1 -> Azul ataca e rola 6 (Pin e IMUNE em 6!)...", fn = function()
                TestLab.spawnCard("ae9fce", "MONSTER", "Blue") -- Pin (imune em 6)
            end, wait = stepDelay + 0.6 },
            { msg = "Azul ataca Pin com d6=6 -> motor detecta imunidade de Pin automaticamente!", fn = function()
                TestLab.setForcedD6(6)
                FS4.Combat.startAttack(1, "Blue")
                Wait.time(function() FS4.Combat.rollAttackDie("Blue") end, 0.5)
                Wait.time(function() FS4.Stack.resolveTop("Blue"); TestLab.setForcedD6(0) end, 1.2)
            end, wait = stepDelay + 0.8 }
        } end
    }

    -- CENARIO 8: Tarots Classicos (Justica, Caos, O Sol, Morte)
    SCENARIOS[8] = {
        name = "C8: Tarots (Justica, Caos, O Sol)",
        steps = function() return {
            { msg = "Preparando bots com moedas diferentes: Azul=3c, Vermelho=20c...", fn = function()
                TestLab.setup4Bots(true)
                local bc = FS4.TableAPI.getCoins("Blue")
                if bc > 3 then FS4.TableAPI.changeCoins("Blue", 3 - bc, true) end
                FS4.TableAPI.changeCoins("Red", 10, true)
            end },
            { msg = "Azul joga VIII. Justica mirando Vermelho -> iguala moedas e loots automaticamente!", fn = function()
                FS4.CardEngine.executeEffect({ kind = "justiceMatch", casterColor = "Blue" }, "Red", "VIII. Justica")
            end },
            { msg = "Verde ativa Caos -> TODOS os 4 bots passam suas maos para o jogador a esquerda!", fn = function()
                local def = FS4.CustomCards and FS4.CustomCards.DEFS["41089d"]
                if def and def.onActivate then def.onActivate({ guid = "41089d", ownerColor = "Green", name = "Caos" }) end
            end },
            { msg = "Azul joga XIX. O Sol -> agenda TURNO EXTRA para Azul!", fn = function()
                FS4.CardEngine.executeEffect({ kind = "theSunExtraTurn" }, "Blue", "XIX. O Sol")
            end }
        } end
    }

    function TestLab.runScenario(id)
        local sc = SCENARIOS[tonumber(id)]
        if not sc then return end
        runSteps(sc.name, sc.steps())
    end

    function TestLab.runAllScenarios()
        local idx = 1
        local function nextOne()
            if idx > #SCENARIOS then
                setStatus("✓ SHOWCASE COMPLETO (8/8 cenarios)!", "Todos os cenarios de QA foram executados com sucesso.")
                return
            end
            local sc = SCENARIOS[idx]
            idx = idx + 1
            runSteps("[ALL] " .. sc.name, sc.steps(), function()
                Wait.time(nextOne, 1.2)
            end)
        end
        nextOne()
    end

    -- Comandos de chat continuam funcionando tambem!
    local _orig_onChat_lab = onChat
    function onChat(message, player)
        local color = player and player.color or "Blue"
        local msg = tostring(message or "")
        local lower = msg:lower()

        if lower == "!lab" then TestLab.togglePanel() return false
        elseif lower == "!bots" then TestLab.setup4Bots() return false
        elseif lower:sub(1, 5) == "!dar " then TestLab.spawnCard(msg:sub(6), "GIVE", color) return false
        elseif lower:sub(1, 9) == "!monstro " then TestLab.spawnCard(msg:sub(10), "MONSTER", color) return false
        elseif lower:sub(1, 6) == "!sala " then TestLab.spawnCard(msg:sub(7), "ROOM", color) return false
        elseif lower:sub(1, 4) == "!d6 " then TestLab.setForcedD6(msg:sub(5)) return false
        end

        if type(_orig_onChat_lab) == "function" then return _orig_onChat_lab(message, player) end
    end

    Wait.time(function() TestLab.refreshUI() end, 1.0)
    FS4.TestLab = TestLab
end

-- Callbacks XML do Diretor de Cenarios QA TestLab
function FS4_LAB_Toggle() if FS4 and FS4.TestLab then FS4.TestLab.togglePanel() end end
function FS4_LAB_Bots() if FS4 and FS4.TestLab then FS4.TestLab.setup4Bots() end end
function FS4_LAB_Stop() if FS4 and FS4.TestLab then FS4.TestLab.stopScenario() end end
function FS4_LAB_RunAll() if FS4 and FS4.TestLab then FS4.TestLab.runAllScenarios() end end
function FS4_LAB_C1() if FS4 and FS4.TestLab then FS4.TestLab.runScenario(1) end end
function FS4_LAB_C2() if FS4 and FS4.TestLab then FS4.TestLab.runScenario(2) end end
function FS4_LAB_C3() if FS4 and FS4.TestLab then FS4.TestLab.runScenario(3) end end
function FS4_LAB_C4() if FS4 and FS4.TestLab then FS4.TestLab.runScenario(4) end end
function FS4_LAB_C5() if FS4 and FS4.TestLab then FS4.TestLab.runScenario(5) end end
function FS4_LAB_C6() if FS4 and FS4.TestLab then FS4.TestLab.runScenario(6) end end
function FS4_LAB_C7() if FS4 and FS4.TestLab then FS4.TestLab.runScenario(7) end end
function FS4_LAB_C8() if FS4 and FS4.TestLab then FS4.TestLab.runScenario(8) end end
function FS4_LAB_SpdSlow() if FS4 and FS4.TestLab then FS4.TestLab.setSpeed(3.0) end end
function FS4_LAB_SpdNorm() if FS4 and FS4.TestLab then FS4.TestLab.setSpeed(1.8) end end
function FS4_LAB_SpdFast() if FS4 and FS4.TestLab then FS4.TestLab.setSpeed(0.9) end end
function FS4_LAB_D6_1() if FS4 and FS4.TestLab then FS4.TestLab.setForcedD6(1) end end
function FS4_LAB_D6_2() if FS4 and FS4.TestLab then FS4.TestLab.setForcedD6(2) end end
function FS4_LAB_D6_3() if FS4 and FS4.TestLab then FS4.TestLab.setForcedD6(3) end end
function FS4_LAB_D6_4() if FS4 and FS4.TestLab then FS4.TestLab.setForcedD6(4) end end
function FS4_LAB_D6_5() if FS4 and FS4.TestLab then FS4.TestLab.setForcedD6(5) end end
function FS4_LAB_D6_6() if FS4 and FS4.TestLab then FS4.TestLab.setForcedD6(6) end end
function FS4_LAB_D6_0() if FS4 and FS4.TestLab then FS4.TestLab.setForcedD6(0) end end
