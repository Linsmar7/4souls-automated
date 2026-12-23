-- ============================================================================
-- 05_turn_engine.lua — Motor de Partida, Fluxo de Turno e Triggers Automaticos
-- ============================================================================

FS4 = FS4 or {}

do
    local TurnEngine = {}
    local lastEndedTurnKey = nil
    local lastStartedTurnKey = nil
    local startingLock = false

    -- Empilha triggers registrados para onTurnStart ou onTurnEnd na Pilha (LIFO)
    local function runTriggers(hookName, playerColor)
        local triggers = FS4.State.getTriggersFor(hookName, playerColor)
        if #triggers == 0 then return 0 end

        local label = FS4.Config.getPlayerLabel(playerColor)
        local hookLabel = (hookName == "onTurnStart") and "Inicio do Turno" or "Fim do Turno"

        for _, trig in ipairs(triggers) do
            local cardName = trig.cardName or "Trigger"
            local desc = trig.description or ""
            local amount = tonumber(trig.amount) or 1

            if FS4.Stack and FS4.Stack.push then
                FS4.Stack.push({
                    type = "TRIGGER",
                    ownerColor = playerColor,
                    title = cardName .. " (" .. hookLabel .. ")",
                    details = "Motivo: Trigger automatico de " .. hookLabel .. " de " .. label ..
                              (desc ~= "" and (" — " .. desc) or "") .. ".",
                    effect = {
                        kind = trig.effectType or "reminder",
                        amount = amount,
                        targetColor = playerColor
                    }
                })
            else
                FS4.Notifier.notify({
                    category = "TRIGGER",
                    title = "[" .. cardName .. "] Trigger de " .. hookLabel,
                    reason = (desc ~= "" and desc or "Resolva o efeito desta carta.") .. " (" .. label .. ")",
                    color = playerColor
                })
            end
        end

        return #triggers
    end

    -- Revela monstros iniciais nos slots 1..N garantindo que NAO saia Evento nem Maldicao no setup!
    function TurnEngine.fillInitialMonsters(count, callback)
        count = math.min(5, math.max(1, count or FS4.Config.DEFAULT_MONSTER_SLOTS))
        local idx = 1
        local placed = 0

        local function pickRealMonsterGuid(deck)
            if not FS4.TableAPI.isValid(deck) or deck.tag ~= "Deck" then return nil end
            local objs = deck.getObjects()
            for _, info in ipairs(objs) do
                if type(MONSTROS) == "table" and MONSTROS[info.guid] then
                    return info.guid
                end
            end
            return nil
        end

        local function step()
            if idx > count then
                local mdeck = FS4.TableAPI.getDeckObject("MONSTER")
                if FS4.TableAPI.isValid(mdeck) and mdeck.tag == "Deck" then
                    mdeck.shuffle()
                end
                if callback then callback(placed) end
                return
            end

            local slot = FS4.Config.MONSTER_SLOTS[idx]
            idx = idx + 1

            local existing = FS4.TableAPI.getTopCardAt(slot.pos, FS4.Config.SLOT_RADIUS)
            if FS4.TableAPI.isValid(existing) then
                step()
            else
                local counter = getObjectFromGUID(slot.counterGuid)
                if FS4.TableAPI.isValid(counter) then
                    pcall(function() counter.call("activateZone") end)
                end

                local mdeck = FS4.TableAPI.getDeckObject("MONSTER")
                local realGuid = pickRealMonsterGuid(mdeck)
                if realGuid and FS4.TableAPI.isValid(mdeck) then
                    mdeck.takeObject({
                        guid = realGuid,
                        position = { slot.pos.x, slot.pos.y + 0.6, slot.pos.z },
                        rotation = { 0, 180, 0 },
                        smooth = true,
                        callback_function = function(card)
                            if FS4.TableAPI.isValid(card) then placed = placed + 1 end
                            Wait.time(step, 0.30)
                        end
                    })
                else
                    FS4.TableAPI.drawTopToPosition("MONSTER", slot.pos, { 0, 180, 0 }, function(card)
                        if FS4.TableAPI.isValid(card) then placed = placed + 1 end
                        Wait.time(step, 0.30)
                    end)
                end
            end
        end

        step()
    end

    -- Revela 3 Almas Bonus nos slots do topo da mesa (se estiverem vazios)
    function TurnEngine.fillBonusSouls()
        local cfg = FS4.Config.DECKS.SOUL
        if not cfg or not cfg.bonusSlots then return end
        for i, slotPos in ipairs(cfg.bonusSlots) do
            local existing = FS4.TableAPI.getTopCardAt(slotPos, FS4.Config.SLOT_RADIUS)
            if not FS4.TableAPI.isValid(existing) then
                Wait.time(function()
                    FS4.TableAPI.drawTopToPosition("SOUL", slotPos, { 0, 180, 0 })
                end, (i - 1) * 0.28)
            end
        end
    end

    -- ------------------------------------------------------------------------
    -- SETUP INICIAL DA PARTIDA
    -- ------------------------------------------------------------------------
    function TurnEngine.startGame(triggeredByColor)
        -- Apenas o dono da sala (Host) pode iniciar a partida
        if triggeredByColor and Player[triggeredByColor] and not Player[triggeredByColor].host then
            FS4.Notifier.warnPlayer(triggeredByColor, "Apenas o Host", "Somente o dono da sala (Host) pode iniciar a partida.")
            return
        end
        if startingLock then return end
        startingLock = true
        Wait.time(function() startingLock = false end, 2.5)

        local seated = FS4.TableAPI.getSeatedColors()
        local isSoloFallback = false

        if #seated == 0 then
            -- Modo de teste sem ninguem sentado em cor valida (ex: host em Black/Grey)
            seated = { "Blue", "Red" }
            isSoloFallback = true
        end

        FS4.State.reset()
        FS4.State.data.started = false
        FS4.State.data.activePlayers = seated
        FS4.State.data.phase = "PREPARACAO"
        FS4.State.data.turnNumber = 0
        lastEndedTurnKey = nil
        lastStartedTurnKey = nil

        -- 1. Embaralha baralhos principais ANTES do draft (para o Eden puxar Tesouros embaralhados!)
        FS4.TableAPI.shuffleMainDecks()

        -- 2. Se houver CharDraft, abre o draft visual de 3 personagens para TODOS (timer 3 min)
        -- e so inicia o Turno #1 quando todos escolherem (ou o timer de 3 min acabar)!
        local function finishSetup()
            FS4.State.data.started = true
            -- Distribui 3 moedas e 3 Loots para cada jogador ativo
            for i, color in ipairs(seated) do
                local delay = (i - 1) * 0.35
                Wait.time(function()
                    local curCoins = FS4.TableAPI.getCoins(color)
                    local diff = FS4.Config.STARTING_COINS - curCoins
                    if diff > 0 then
                        FS4.TableAPI.changeCoins(color, diff)
                    end
                    FS4.TableAPI.drawLootToPlayer(color, FS4.Config.STARTING_LOOT, nil, true)
                end, delay)
            end

            -- Revela 2 itens na Loja, 2 Monstros, 3 Almas Bonus e 1 Sala (se Salas ON)
            FS4.Shop.refillEmptySlots("Setup inicial da loja", true)
            TurnEngine.fillInitialMonsters(FS4.State.data.monsterSlotsCount)
            TurnEngine.fillBonusSouls()
            if FS4.Rooms and FS4.Rooms.revealInitialRoom then
                FS4.Rooms.revealInitialRoom(true)
            end

            local names = {}
            for _, c in ipairs(seated) do
                table.insert(names, FS4.Config.getColorName(c))
            end

            FS4.Notifier.notify({
                category = "SISTEMA",
                title = "PARTIDA INICIADA (" .. tostring(#seated) .. " jogador(es))",
                reason = "Baralhos embaralhados, " .. tostring(FS4.Config.STARTING_COINS) .. "c e " ..
                         tostring(FS4.Config.STARTING_LOOT) .. " Loots para [" .. table.concat(names, ", ") ..
                         "], 2 Tesouros na Loja e 2 Monstros revelados." ..
                         (isSoloFallback and " (Modo Teste: Azul/Vermelho)" or "")
            })

            -- Ativa o sistema de turnos do TTS apos distribuir as cartas iniciais
            local startDelay = (#seated * 0.35) + 1.2
            Wait.time(function()
                Turns.type = 2
                Turns.order = seated
                Turns.pass_turns = true
                Turns.turn_color = seated[1]
                Turns.enable = true

                Wait.time(function()
                    if FS4.State.data.turnNumber == 0 then
                        TurnEngine.onTurnStart(seated[1], nil)
                    end
                end, 0.5)
            end, startDelay)

            if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
        end

        if FS4.CharDraft and FS4.CharDraft.startGameDraft then
            FS4.CharDraft.startGameDraft(seated, finishSetup)
        else
            finishSetup()
        end
    end

    -- Recarrega explicitamente TODAS as cartas do jogador para sua rotacao correta (rotY de COLOR_INFO)!
    function TurnEngine.rechargePlayerCards(playerColor)
        if type(PONTOS) ~= "table" or not PONTOS[playerColor] then return 0 end
        local rotY = (FS4.Config.COLOR_INFO[playerColor] and FS4.Config.COLOR_INFO[playerColor].rotY) or 180
        local noCharRecharge = FS4.CardEngine and FS4.CardEngine.hasBoardGuid and FS4.CardEngine.hasBoardGuid(playerColor, "2da260")
        local maxOneItem = FS4.CardEngine and FS4.CardEngine.hasBoardGuid and FS4.CardEngine.hasBoardGuid(playerColor, "811653")
        local rechargedItems = 0
        local count = 0

        for idx = 1, 14 do
            local pt = PONTOS[playerColor][idx]
            if pt then
                local obj = FS4.TableAPI.getTopCardAt({ x = pt[1], y = pt[2], z = pt[3] }, 1.40)
                if FS4.TableAPI.isValid(obj) and obj.tag == "Card" then
                    local isChar = (idx == 1)
                    if isChar and noCharRecharge then
                        -- Mamae Assombrada: personagem nao recarrega
                    elseif (not isChar) and maxOneItem and rechargedItems >= 1 then
                        -- Maldicao da Fadiga: maximo 1 item recarregado
                    else
                        obj.setRotationSmooth({ 0, rotY, 0 }, false, false)
                        count = count + 1
                        if not isChar then rechargedItems = rechargedItems + 1 end
                    end
                end
            end
        end
        return count
    end

    -- Verifica se o jogador esta impedido de encerrar o turno por ataque obrigatorio!
    function TurnEngine.checkMandatoryAttackBlock(color)
        if not FS4.Config.isValidPlayerColor(color) then return false, nil end
        -- Se o jogador morreu neste turno (vida <= 0), morte encerra o turno normalmente
        if FS4.TableAPI.getLife(color) <= 0 then return false, nil end

        if (tonumber(FS4.State.data.mandatoryAttacksRemaining) or 0) > 0 then
            local reason = FS4.State.data.mandatoryAttackReason or "Voce ainda tem 1 ataque OBRIGATORIO para fazer neste turno!"
            return true, reason
        end

        if (tonumber(FS4.State.data.attacksDeclaredThisTurn) or 0) == 0 then
            -- Maldicao Luxuria de Sangue (00df77)
            if FS4.CardEngine and FS4.CardEngine.hasBoardGuid and FS4.CardEngine.hasBoardGuid(color, "00df77") then
                return true, "Maldicao Luxuria de Sangue: voce DEVE atacar neste turno antes de passar a vez!"
            end
            -- Krampus (2196fc) ativo na mesa
            for _, slot in ipairs(FS4.Config.MONSTER_SLOTS) do
                local mc = FS4.TableAPI.getTopCardAt(slot.pos, FS4.Config.SLOT_RADIUS)
                if FS4.TableAPI.isValid(mc) and mc.getGUID() == "2196fc" then
                    return true, "Krampus esta na mesa: voce DEVE atacar Krampus neste turno!"
                end
            end
        end
        return false, nil
    end

    -- ------------------------------------------------------------------------
    -- FIM DE TURNO (Triggers + Curar Monstros + Checar Limite de Mao)
    -- ------------------------------------------------------------------------
    function TurnEngine.runEndOfTurn(endingColor)
        if not FS4.Config.isValidPlayerColor(endingColor) then return 0 end

        local key = tostring(FS4.State.data.turnNumber) .. ":" .. tostring(endingColor)
        if lastEndedTurnKey == key then
            return 0
        end
        lastEndedTurnKey = key
        FS4.State.data.phase = "FIM"

        -- 1. Triggers manuais + triggers automaticos de cartas na mesa + Sala ativa no fim do turno
        runTriggers("onTurnEnd", endingColor)
        if FS4.CardEngine and FS4.CardEngine.triggerBoardHook then
            FS4.CardEngine.triggerBoardHook("onTurnEnd", endingColor)
        end
        if FS4.Rooms and FS4.Rooms.onTurnEnd then
            FS4.Rooms.onTurnEnd(endingColor)
        end

        -- 2. Curar todos os monstros danificados
        local healedMonsters = 0
        if FS4.State.data.autoHealOnTurnEnd then
            healedMonsters = FS4.TableAPI.healAllMonsters()
        end

        -- 3. Checar limite de mao (> 10 cartas, ou 2 se estiver com Maldicao das Maozinhas b00de2!)
        local handLimit = FS4.Config.HAND_LIMIT
        if FS4.CardEngine and FS4.CardEngine.hasBoardGuid and FS4.CardEngine.hasBoardGuid(endingColor, "b00de2") then
            handLimit = 2
        end
        local handCount = FS4.TableAPI.getHandCount(endingColor)
        if handCount > handLimit then
            local excess = handCount - handLimit
            FS4.Notifier.notify({
                category = "AVISO",
                title = "Limite de Mao Excedido — " .. FS4.Config.getPlayerLabel(endingColor),
                reason = "Motivo: Voce terminou com " .. tostring(handCount) .. " cartas (limite " ..
                         tostring(handLimit) .. "). Descarte " .. tostring(excess) .. " carta(s).",
                color = endingColor
            })
        end

        -- Maldicao do Impulso (1eb7e5): no fim do turno, desativa todos os itens e o personagem!
        if FS4.CardEngine and FS4.CardEngine.hasBoardGuid and FS4.CardEngine.hasBoardGuid(endingColor, "1eb7e5") then
            if type(PONTOS) == "table" and PONTOS[endingColor] then
                local rotY = (FS4.Config.COLOR_INFO[endingColor] and FS4.Config.COLOR_INFO[endingColor].rotY) or 180
                for idx = 1, 14 do
                    local pt = PONTOS[endingColor][idx]
                    if pt then
                        local obj = FS4.TableAPI.getTopCardAt({ x = pt[1], y = pt[2], z = pt[3] }, 1.35)
                        if FS4.TableAPI.isValid(obj) and obj.tag == "Card" then
                            obj.setRotationSmooth({ 0, (rotY + 90) % 360, 0 }, false, false)
                        end
                    end
                end
                FS4.Notifier.notify({
                    category = "TRIGGER",
                    title = "Maldicao do Impulso: cartas desativadas (" .. FS4.Config.getColorName(endingColor) .. ")",
                    reason = "Motivo: No final do turno, desative cada item que possui e seu personagem.",
                    color = endingColor
                })
            end
        end

        if FS4.TreasuresExtra and FS4.TreasuresExtra.onTurnEnd then
            FS4.TreasuresExtra.onTurnEnd(endingColor)
        end
        if FS4.MonstersExtra and FS4.MonstersExtra.onTurnEnd then
            FS4.MonstersExtra.onTurnEnd(endingColor)
        end

        return healedMonsters
    end

    -- ------------------------------------------------------------------------
    -- INICIO DE TURNO (Recarregar + Puxar 1 Loot + Triggers + Aviso com Motivo)
    -- ------------------------------------------------------------------------
    function TurnEngine.onTurnStart(newColor, previousColor, healedMonstersFromEnd)
        if not FS4.Config.isValidPlayerColor(newColor) then return end

        local nextTurn = (FS4.State.data.turnNumber or 0) + 1
        local startKey = tostring(nextTurn) .. ":" .. tostring(newColor)
        if lastStartedTurnKey == startKey then return end
        lastStartedTurnKey = startKey

        FS4.State.data.started = true
        FS4.State.data.turnNumber = nextTurn
        FS4.State.data.activeColor = newColor
        FS4.State.data.phase = "INICIO"
        FS4.State.data.monsterDiedThisTurn = false
        FS4.State.data.mirrorBonusActive = false
        FS4.State.data.activationsByColorThisTurn = {}
        FS4.State.data.lootsPlayedByColorThisTurn = {}
        FS4.State.data.pendingRoomChoice = nil
        FS4.State.resetTurnCounters()

        -- Checa se este jogador deve PULAR o turno (Sala Assombracao b38e58 ou Evento Transbordar! 22b47f)
        if FS4.State.data.skipNextTurn and FS4.State.data.skipNextTurn[newColor] then
            FS4.State.data.skipNextTurn[newColor] = nil
            FS4.Notifier.notify({
                category = "TURNO",
                title = FS4.Config.getPlayerLabel(newColor) .. " PULOU O TURNO!",
                reason = "Motivo: Efeito de Assombracao / Transbordar! — passando a vez automaticamente.",
                color = newColor
            })
            Wait.time(function()
                TurnEngine.passTurn(newColor)
            end, 1.1)
            return
        end

        -- Garante que a cor esteja na lista de jogadores ativos
        local found = false
        for _, c in ipairs(FS4.State.data.activePlayers) do
            if c == newColor then found = true break end
        end
        if not found then
            table.insert(FS4.State.data.activePlayers, newColor)
        end

        -- Ordem oficial do Extended Rulebook (Start Phase):
        -- 1) Recharge Step (recarrega explicitamente todas as cartas do jogador para rotY correto!)
        -- 2) Start-of-Turn Triggers (manuais + cartas na mesa + Sala ativa)
        -- 3) Loot Step (+1 Loot para o jogador ativo)
        Wait.frames(function()
            TurnEngine.rechargePlayerCards(newColor)
            Wait.time(function()
                if FS4.CardButtons and FS4.CardButtons.refreshAll then FS4.CardButtons.refreshAll() end
            end, 0.45)

            local reasons = {}
            table.insert(reasons, "cartas recarregadas")
            if previousColor then
                table.insert(reasons, "jogadores curados")
            end
            if (healedMonstersFromEnd or 0) > 0 then
                table.insert(reasons, tostring(healedMonstersFromEnd) .. " monstro(s) curado(s)")
            end

            -- Passo 2: Triggers de inicio de turno
            runTriggers("onTurnStart", newColor)
            if FS4.CardEngine and FS4.CardEngine.triggerBoardHook then
                FS4.CardEngine.triggerBoardHook("onTurnStart", newColor)
            end
            if FS4.Rooms and FS4.Rooms.onTurnStart then
                FS4.Rooms.onTurnStart(newColor)
            end
            if FS4.TreasuresExtra and FS4.TreasuresExtra.onTurnStart then
                FS4.TreasuresExtra.onTurnStart(newColor)
            end

            local function finalizeStart(drewCount)
                if drewCount and drewCount > 0 then
                    table.insert(reasons, "+" .. tostring(drewCount) .. " Loot automatico")
                end

                local label = FS4.Config.getPlayerLabel(newColor)
                FS4.Notifier.notify({
                    category = "TURNO",
                    title = "TURNO #" .. tostring(FS4.State.data.turnNumber) .. " — " .. label,
                    reason = "Motivo (Start Phase): " .. table.concat(reasons, ", ") .. ".",
                    color = newColor,
                    accentHex = FS4.Config.getColorHex(newColor)
                })

                FS4.State.data.phase = "ACAO"
                if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
                if FS4.CardButtons and FS4.CardButtons.refreshAll then FS4.CardButtons.refreshAll() end
            end

            -- Passo 3: Loot Step (Loot 1)
            if FS4.State.data.autoDrawOnTurnStart then
                FS4.TableAPI.drawLootToPlayer(newColor, 1, function(drawn)
                    finalizeStart(drawn)
                end, true)
            else
                finalizeStart(0)
            end
        end, 12)

        if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
    end

    -- ------------------------------------------------------------------------
    -- PASSAR TURNO (Botao da HUD/Mesa ou comando !passar)
    -- Segue a End Phase oficial: se um monstro morreu no turno e Salas estao
    -- ligadas, pergunta se deseja Trocar ou Manter a Sala antes de passar!
    -- ------------------------------------------------------------------------
    function TurnEngine.completePassTurnAfterRoom(current)
        local healedMonsters = TurnEngine.runEndOfTurn(current)

        -- XIX. O Sol: turno extra garantido para o jogador!
        if FS4.State.data.extraTurnForColor and FS4.Config.isValidPlayerColor(FS4.State.data.extraTurnForColor) then
            local extraColor = FS4.State.data.extraTurnForColor
            FS4.State.data.extraTurnForColor = nil
            FS4.Notifier.notify({
                category = "TURNO",
                title = "TURNO EXTRA para " .. FS4.Config.getPlayerLabel(extraColor) .. " (XIX. O Sol)!",
                reason = "Motivo: Efeito de turno extra ativado — mantendo o turno com " .. FS4.Config.getPlayerLabel(extraColor) .. ".",
                color = extraColor
            })
            if type(encerrarTurnoIsaac) == "function" then encerrarTurnoIsaac() end
            Wait.frames(function()
                if type(iniciarTurnoIsaac) == "function" then iniciarTurnoIsaac(extraColor) end
                TurnEngine.onTurnStart(extraColor, current, healedMonsters)
            end, 5)
            return
        end

        -- Atualiza lista de jogadores caso alguem tenha entrado ou saido no multiplayer
        local seated = FS4.TableAPI.getSeatedColors()
        if #seated >= 2 then
            FS4.State.data.activePlayers = seated
        end

        -- Se o sistema de turnos do TTS estiver ativo com >= 2 jogadores, avanca por ele
        if Turns.enable then
            local nextColor = Turns.getNextTurnColor()
            if nextColor and nextColor ~= "" and nextColor ~= current then
                Turns.turn_color = nextColor
                return
            end
        end

        -- Fallback para teste solo (1 jogador) ou quando Turns esta desligado
        local list = FS4.State.data.activePlayers
        if #list == 0 then list = { current } end
        local nextIdx = 1
        for i, c in ipairs(list) do
            if c == current then
                nextIdx = (i % #list) + 1
                break
            end
        end
        local nextColor = list[nextIdx]

        -- Executa manualmente cura de jogadores + recarga do script base PT-BR
        if type(encerrarTurnoIsaac) == "function" then
            encerrarTurnoIsaac()
        end
        Wait.frames(function()
            if type(iniciarTurnoIsaac) == "function" then
                iniciarTurnoIsaac(nextColor)
            end
            TurnEngine.onTurnStart(nextColor, current, healedMonsters)
        end, 5)
    end

    function TurnEngine.passTurn(clickedByColor, forceIgnoreMandatory)
        local current = FS4.State.data.activeColor or (Turns.enable and Turns.turn_color) or clickedByColor
        if not FS4.Config.isValidPlayerColor(current) then
            FS4.Notifier.warnPlayer(clickedByColor, "Partida nao iniciada", "Clique em 'Iniciar Partida' primeiro.")
            return
        end

        -- Bloqueia fim de turno se houver ataque obrigatorio pendente (Cego de Raiva, Sala de Desafios 4-6, Luxuria de Sangue, Krampus)
        if not forceIgnoreMandatory then
            local blocked, blockReason = TurnEngine.checkMandatoryAttackBlock(current)
            if blocked then
                FS4.Notifier.warnPlayer(clickedByColor or current, "Ataque Obrigatorio!", blockReason)
                return
            end
        end

        -- Regra oficial de Salas na End Phase: se um monstro morreu neste turno, oferece Trocar/Manter Sala
        if FS4.Rooms and FS4.Rooms.checkEndOfTurnRoomChoice and FS4.Rooms.checkEndOfTurnRoomChoice(current) then
            return
        end

        TurnEngine.completePassTurnAfterRoom(current)
    end

    -- ------------------------------------------------------------------------
    -- ACOES RAPIDAS DO TURNO (Puxar Loot, Registrar jogada de Loot, etc.)
    -- ------------------------------------------------------------------------
    function TurnEngine.actionDrawLoot(playerColor, amount, customReason)
        amount = math.max(1, tonumber(amount) or 1)
        if not FS4.Config.isValidPlayerColor(playerColor) then
            FS4.Notifier.warnPlayer(playerColor, "Cor invalida", "Sente em uma cor de jogador para puxar Loot.")
            return
        end

        FS4.TableAPI.drawLootToPlayer(playerColor, amount, function(drawn)
            if drawn > 0 then
                FS4.Notifier.notify({
                    category = "LOOT",
                    title = FS4.Config.getPlayerLabel(playerColor) .. " puxou +" .. tostring(drawn) .. " Loot",
                    reason = customReason or "Motivo: Acao manual de compra de Loot.",
                    color = playerColor
                })
                if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
            end
        end)
    end

    function TurnEngine.useLootPlay(playerColor)
        local deducted = false
        if FS4.State.data.lootPlaysRemaining > 0 then
            FS4.State.data.lootPlaysRemaining = FS4.State.data.lootPlaysRemaining - 1
            deducted = true
        end
        if FS4.Stack and FS4.Stack.push then
            FS4.Stack.push({
                type = "LOOT",
                ownerColor = playerColor,
                title = "Carta de Loot",
                details = "Motivo: Jogada de Loot registrada por " .. FS4.Config.getPlayerLabel(playerColor) ..
                          " (restantes no turno: " .. tostring(FS4.State.data.lootPlaysRemaining) ..
                          "/" .. tostring(FS4.State.data.lootPlaysMax) .. ").",
                deductedLootPlay = deducted
            })
        else
            FS4.Notifier.notify({
                category = "LOOT",
                title = FS4.Config.getPlayerLabel(playerColor) .. " jogou 1 carta de Loot",
                reason = "Motivo: Jogadas de Loot restantes no turno: " .. tostring(FS4.State.data.lootPlaysRemaining) ..
                         "/" .. tostring(FS4.State.data.lootPlaysMax) .. " (ou vire seu Personagem para +1).",
                color = playerColor
            })
            if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
        end
    end

    function TurnEngine.addExtraLootPlay(playerColor)
        FS4.State.data.lootPlaysMax = FS4.State.data.lootPlaysMax + 1
        FS4.State.data.lootPlaysRemaining = FS4.State.data.lootPlaysRemaining + 1
        FS4.Notifier.notify({
            category = "LOOT",
            title = "+1 Jogada de Loot disponivel",
            reason = "Motivo: " .. FS4.Config.getPlayerLabel(playerColor) .. " ativou Personagem ou efeito de Loot extra.",
            color = playerColor
        })
        if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
    end

    -- Hook chamado pelo wrapper de onPlayerTurn no bootstrap (botao nativo End Turn do TTS!)
    local bouncingTurn = false
    function TurnEngine.handleTTSPlayerTurn(player, previous_player)
        if not player or not FS4.Config.isValidPlayerColor(player.color) then return end
        if bouncingTurn then
            bouncingTurn = false
            return
        end

        local prevColor = (previous_player and FS4.Config.isValidPlayerColor(previous_player.color) and previous_player.color)
            or FS4.State.data.activeColor

        if FS4.State.data.started and FS4.State.data.turnNumber > 0 and prevColor then
            -- 1) Bloqueia End Turn nativo do TTS se houver ataque obrigatorio pendente!
            local blocked, blockReason = TurnEngine.checkMandatoryAttackBlock(prevColor)
            if blocked then
                FS4.Notifier.warnPlayer(prevColor, "Ataque Obrigatorio!", blockReason)
                if Turns.enable and prevColor ~= player.color then
                    bouncingTurn = true
                    Turns.turn_color = prevColor
                end
                return
            end

            -- 2) Se um monstro morreu neste turno e Salas ON, abre modal de Trocar/Manter Sala antes de passar!
            if FS4.Rooms and FS4.Rooms.checkEndOfTurnRoomChoice and FS4.Rooms.checkEndOfTurnRoomChoice(prevColor) then
                if Turns.enable and prevColor ~= player.color then
                    bouncingTurn = true
                    Turns.turn_color = prevColor
                end
                return
            end
        end

        local healedMonsters = 0
        if prevColor and FS4.State.data.turnNumber > 0 then
            healedMonsters = TurnEngine.runEndOfTurn(prevColor)
        end
        TurnEngine.onTurnStart(player.color, prevColor, healedMonsters)
    end

    FS4.TurnEngine = TurnEngine
end
