-- ============================================================================
-- 14_testlab.lua — Laboratorio de QA & Bots para testar todas as 742 cartas!
-- Injetado APENAS no save TS_Save_FourSouls_TestLab.json (--testlab).
-- Recursos:
--   • Bots simulados (4 jogadores: Azul, Vermelho, Verde, Amarelo)
--   • Forcar resultado do proximo dado d6 (1..6 ou Normal)
--   • Spawn instantaneo de qualquer uma das 742 cartas por nome ou GUID:
--       !dar <nome/guid>     -> puxa Loot p/ mao ou Tesouro/Item p/ mesa
--       !monstro <nome/guid> -> coloca Monstro/Evento/Maldicao no Slot 1
--       !sala <nome/guid>    -> coloca Sala no slot de Sala ativa
--       !d6 <1..6|0>         -> forca proximo d6 (0 = normal)
--       !bots                -> ativa 4 bots com 15c e 5 loots cada
--       !botmorte <Cor>      -> simula morte de um bot (ex: !botmorte Red)
--       !botrolar <Cor> <N>  -> simula bot rolando d6=N na Pilha
--       !demo <LOOT|SALA>    -> dispara demonstracao visual em lote
--       !lab                 -> abre/fecha o painel visual de QA
-- ============================================================================

FS4 = FS4 or {}

do
    local TestLab = {}
    local forcedD6 = nil
    local labOpen = true
    local _orig_math_random = math.random

    -- Intercepta math.random(1, 6) quando o QA forca um valor de d6!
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

    function TestLab.setForcedD6(val)
        val = tonumber(val)
        if val and val >= 1 and val <= 6 then
            forcedD6 = math.floor(val)
            FS4.Notifier.notify({
                category = "SISTEMA",
                title = "[TESTLAB] Dado d6 FORCADO = " .. tostring(forcedD6),
                reason = "Todas as rolagens d6 sairao " .. tostring(forcedD6) .. " ate voce clicar em 'Normal'."
            })
        else
            forcedD6 = nil
            FS4.Notifier.notify({
                category = "SISTEMA",
                title = "[TESTLAB] Dado d6 voltou ao Normal (aleatorio)",
                reason = "Rolagens d6 voltaram a ser aleatorias (1..6)."
            })
        end
        TestLab.refreshUI()
    end

    function TestLab.refreshUI()
        pcall(function()
            UI.setAttribute("fs4_lab_panel", "active", labOpen and "true" or "false")
            UI.setValue("fs4_lab_d6_lbl", forcedD6 and ("Dado d6: FORCADO = " .. tostring(forcedD6)) or "Dado d6: Normal (1-6)")
        end)
    end

    function TestLab.togglePanel()
        labOpen = not labOpen
        TestLab.refreshUI()
    end

    -- Ativa 4 jogadores/bots simulados (Azul, Vermelho, Verde, Amarelo) mesmo jogando solo!
    function TestLab.setup4Bots()
        local bots = { "Blue", "Red", "Green", "Yellow" }
        FS4.State.data.started = true
        FS4.State.data.activePlayers = bots
        FS4.State.data.activeColor = "Blue"
        FS4.State.data.turnNumber = math.max(1, tonumber(FS4.State.data.turnNumber) or 1)
        FS4.State.data.phase = "ACAO"
        FS4.State.resetTurnCounters()

        for i, c in ipairs(bots) do
            local delay = (i - 1) * 0.25
            Wait.time(function()
                local cur = FS4.TableAPI.getCoins(c)
                if cur < 15 then FS4.TableAPI.changeCoins(c, 15 - cur, true) end
                local vc = FS4.TableAPI.getPlayerCounter(c, "Vida")
                if FS4.TableAPI.isValid(vc) then pcall(function() vc.call("setValue", 2) end) end
                FS4.TableAPI.drawLootToPlayer(c, 4, nil, true)
            end, delay)
        end

        FS4.Shop.refillEmptySlots("Setup TestLab", true)
        if FS4.Rooms and FS4.Rooms.revealInitialRoom then FS4.Rooms.revealInitialRoom(true) end
        Wait.time(function()
            if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
            if FS4.CardButtons and FS4.CardButtons.refreshAll then FS4.CardButtons.refreshAll() end
        end, 1.5)

        FS4.Notifier.notify({
            category = "SISTEMA",
            title = "[TESTLAB] 4 Bots ativados (Azul, Vermelho, Verde, Amarelo)!",
            reason = "Cada bot recebeu 15c, 2 HP e 4 Loots. Use !dar, !monstro, !sala ou os botoes do painel QA."
        })
    end

    function TestLab.simBotDeath(botColor)
        botColor = FS4.Config.isValidPlayerColor(botColor) and botColor or "Red"
        local vc = FS4.TableAPI.getPlayerCounter(botColor, "Vida")
        if FS4.TableAPI.isValid(vc) then pcall(function() vc.call("setValue", 0) end) end
        if type(processarMorteIsaac) == "function" then
            processarMorteIsaac({ cor = botColor })
        end
    end

    function TestLab.simBotDamage(botColor, dmg)
        botColor = FS4.Config.isValidPlayerColor(botColor) and botColor or "Red"
        FS4.CardEngine.dealNonCombatDamageToPlayer(botColor, tonumber(dmg) or 1, "TestLab Bot Dano")
    end

    function TestLab.simBotRoll(botColor, val)
        botColor = FS4.Config.isValidPlayerColor(botColor) and botColor or "Red"
        val = math.min(6, math.max(1, tonumber(val) or 6))
        FS4.Stack.push({
            type = "ROLAGEM",
            ownerColor = botColor,
            title = "Bot " .. FS4.Config.getColorName(botColor) .. " (Teste)",
            details = "Rolagem simulada pelo TestLab (d6 = " .. tostring(val) .. ").",
            rollBase = val,
            rollMod = 0,
            rollSource = "JOGADOR"
        })
    end

    -- Busca qualquer carta nas 742 pelo GUID ou parte do nome PT-BR
    local function findCardInDB(query, preferTipo)
        query = tostring(query or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
        if query == "" or type(FS4.CardsDB) ~= "table" then return nil, nil end
        if FS4.CardsDB[query] then return query, FS4.CardsDB[query] end
        local fallbackG, fallbackE = nil, nil
        for g, e in pairs(FS4.CardsDB) do
            local n = tostring(e.nome or ""):lower()
            if n == query then
                if not preferTipo or e.tipo == preferTipo then return g, e end
                fallbackG, fallbackE = g, e
            elseif n:find(query, 1, true) then
                if not preferTipo or e.tipo == preferTipo then
                    if not fallbackG then fallbackG, fallbackE = g, e end
                elseif not fallbackG then
                    fallbackG, fallbackE = g, e
                end
            end
        end
        return fallbackG, fallbackE
    end

    -- Localiza a carta em qualquer Deck/Bag da mesa e move para destino
    local function extractCardByGuid(guid, destPos, destRot, dealToColor, callback)
        local direct = getObjectFromGUID(guid)
        if FS4.TableAPI.isValid(direct) then
            if dealToColor then
                pcall(function() direct.deal(1, dealToColor) end)
            else
                direct.setPositionSmooth(destPos, false, false)
                direct.setRotationSmooth(destRot or { 0, 180, 0 }, false, false)
            end
            if callback then Wait.time(function() callback(direct) end, 0.4) end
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
                                    if callback then Wait.time(function() callback(spawned) end, 0.4) end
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

    function TestLab.spawnCard(query, targetMode, playerColor)
        playerColor = FS4.Config.isValidPlayerColor(playerColor) and playerColor or (FS4.State.data.activeColor or "Blue")
        local prefer = (targetMode == "MONSTER") and "MONSTRO" or ((targetMode == "ROOM") and "SALA" or nil)
        local guid, entry = findCardInDB(query, prefer)
        if not guid then
            FS4.Notifier.warnPlayer(playerColor, "Carta nao encontrada", "Nenhuma carta bateu com '" .. tostring(query) .. "'.")
            return false
        end

        local destPos, destRot, dealColor = { 0, 2.5, 0 }, { 0, 180, 0 }, nil
        if targetMode == "MONSTER" then
            local slot = FS4.Config.MONSTER_SLOTS[1]
            destPos = { slot.pos.x, slot.pos.y + 1.2, slot.pos.z }
        elseif targetMode == "ROOM" then
            local cfg = FS4.Config.DECKS.ROOM
            destPos = { cfg.slotPos.x, cfg.slotPos.y + 1.2, cfg.slotPos.z }
        elseif entry.tipo == "LOOT" then
            dealColor = playerColor
            destPos = { 1.71, 3.0, -2.95 }
        else
            local free = FS4.TableAPI.findFreeItemSlot(playerColor)
            if free then
                destPos = { free.pos.x, free.pos.y + 0.8, free.pos.z }
                destRot = free.rot
            end
        end

        local ok = extractCardByGuid(guid, destPos, destRot, dealColor, function(card)
            if targetMode == "ROOM" and FS4.Rooms and FS4.Rooms.onRoomRevealed then
                FS4.Rooms.onRoomRevealed(card, playerColor)
            end
            if FS4.CardButtons and FS4.CardButtons.refreshAll then FS4.CardButtons.refreshAll() end
            if FS4.BoardButtons and FS4.BoardButtons.refreshMonsterAttackButtons then FS4.BoardButtons.refreshMonsterAttackButtons() end
        end)

        if ok then
            FS4.Notifier.notify({
                category = "SISTEMA",
                title = "[TESTLAB] Spawnou: " .. tostring(entry.nome) .. " (#" .. guid .. ")",
                reason = "Tipo: " .. tostring(entry.tipo) .. " | " .. tostring(entry.descricao or ""),
                color = playerColor
            })
        else
            FS4.Notifier.warnPlayer(playerColor, "Nao localizada nos decks", "Carta #" .. guid .. " pode ja estar fora dos baralhos.")
        end
        return ok
    end

    -- Demonstracao visual automatica de 5 cartas aleatorias de um tipo
    function TestLab.runVisualDemo(tipoFilter, playerColor)
        playerColor = FS4.Config.isValidPlayerColor(playerColor) and playerColor or "Blue"
        tipoFilter = tostring(tipoFilter or "LOOT"):upper()
        local list = {}
        for g, e in pairs(FS4.CardsDB or {}) do
            if e.tipo == tipoFilter and type(e.efeitos) == "table" and #e.efeitos > 0 then
                table.insert(list, { guid = g, nome = e.nome })
            end
        end
        if #list == 0 then return end
        FS4.Notifier.notify({
            category = "SISTEMA",
            title = "[TESTLAB] Demo Visual: 5 cartas de " .. tipoFilter .. "...",
            reason = "Spawnando e disparando 5 cartas em sequencia para voce acompanhar na mesa."
        })
        for i = 1, math.min(5, #list) do
            local pick = list[_orig_math_random(1, #list)]
            Wait.time(function()
                TestLab.spawnCard(pick.guid, (tipoFilter == "SALA") and "ROOM" or ((tipoFilter == "MONSTRO") and "MONSTER" or "GIVE"), playerColor)
            end, (i - 1) * 2.0)
        end
    end

    -- Intercepta chat para adicionar comandos do TestLab
    local _orig_onChat_lab = onChat
    function onChat(message, player)
        local color = player and player.color or "Blue"
        local msg = tostring(message or "")
        local lower = msg:lower()

        if lower == "!lab" then
            TestLab.togglePanel()
            return false
        elseif lower == "!bots" then
            TestLab.setup4Bots()
            return false
        elseif lower:sub(1, 5) == "!dar " then
            TestLab.spawnCard(msg:sub(6), "GIVE", color)
            return false
        elseif lower:sub(1, 9) == "!monstro " then
            TestLab.spawnCard(msg:sub(10), "MONSTER", color)
            return false
        elseif lower:sub(1, 6) == "!sala " then
            TestLab.spawnCard(msg:sub(7), "ROOM", color)
            return false
        elseif lower:sub(1, 4) == "!d6 " then
            TestLab.setForcedD6(msg:sub(5))
            return false
        elseif lower:sub(1, 10) == "!botmorte " then
            TestLab.simBotDeath(msg:sub(11))
            return false
        elseif lower:sub(1, 10) == "!botrolar " then
            local c, n = msg:match("^!botrolar%s+(%S+)%s+(%d+)")
            TestLab.simBotRoll(c, n)
            return false
        elseif lower:sub(1, 6) == "!demo " then
            TestLab.runVisualDemo(msg:sub(7), color)
            return false
        end

        if type(_orig_onChat_lab) == "function" then
            return _orig_onChat_lab(message, player)
        end
    end

    Wait.time(function() TestLab.refreshUI() end, 1.0)
    FS4.TestLab = TestLab
end

-- Callbacks XML do Painel QA TestLab
function FS4_LAB_Toggle() if FS4 and FS4.TestLab then FS4.TestLab.togglePanel() end end
function FS4_LAB_Bots() if FS4 and FS4.TestLab then FS4.TestLab.setup4Bots() end end
function FS4_LAB_BotDeath() if FS4 and FS4.TestLab then FS4.TestLab.simBotDeath("Red") end end
function FS4_LAB_BotDmg() if FS4 and FS4.TestLab then FS4.TestLab.simBotDamage("Red", 1) end end
function FS4_LAB_BotRoll6() if FS4 and FS4.TestLab then FS4.TestLab.simBotRoll("Red", 6) end end
function FS4_LAB_D6_1() if FS4 and FS4.TestLab then FS4.TestLab.setForcedD6(1) end end
function FS4_LAB_D6_2() if FS4 and FS4.TestLab then FS4.TestLab.setForcedD6(2) end end
function FS4_LAB_D6_3() if FS4 and FS4.TestLab then FS4.TestLab.setForcedD6(3) end end
function FS4_LAB_D6_4() if FS4 and FS4.TestLab then FS4.TestLab.setForcedD6(4) end end
function FS4_LAB_D6_5() if FS4 and FS4.TestLab then FS4.TestLab.setForcedD6(5) end end
function FS4_LAB_D6_6() if FS4 and FS4.TestLab then FS4.TestLab.setForcedD6(6) end end
function FS4_LAB_D6_0() if FS4 and FS4.TestLab then FS4.TestLab.setForcedD6(0) end end
function FS4_LAB_Give10c(player)
    local c = (player and FS4.Config.isValidPlayerColor(player.color)) and player.color or "Blue"
    FS4.TableAPI.changeCoins(c, 10, true)
end
function FS4_LAB_Give3Loot(player)
    local c = (player and FS4.Config.isValidPlayerColor(player.color)) and player.color or "Blue"
    FS4.TableAPI.drawLootToPlayer(c, 3, nil, true)
end
function FS4_LAB_RefreshBtns()
    if FS4 and FS4.CardButtons then FS4.CardButtons.refreshAll() end
end
function FS4_LAB_DemoLoots(player)
    local c = (player and FS4.Config.isValidPlayerColor(player.color)) and player.color or "Blue"
    if FS4 and FS4.TestLab then FS4.TestLab.runVisualDemo("LOOT", c) end
end
