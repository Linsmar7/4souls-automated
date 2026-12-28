-- ============================================================================
-- 05_turn_engine.lua — Motor de Partida, Fluxo de Turno e Triggers Automaticos
-- ============================================================================

FS4 = FS4 or {}

do
    local TurnEngine = {}
    local lastStartedTurnKey = nil
    local startingLock = false
    local passLock = nil       -- { key, at }: evita passar o mesmo turno duas vezes (clique duplo, troca de Sala)
    local approvedPass = nil   -- { from, to }: troca de turn_color que o proprio mod ja validou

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

            local slotId = idx
            idx = idx + 1

            if not FS4.MonsterSlots.isEmpty(slotId) then
                step()
            else
                local mdeck = FS4.TableAPI.getDeckObject("MONSTER")
                local realGuid = pickRealMonsterGuid(mdeck)
                if realGuid and FS4.TableAPI.isValid(mdeck) then
                    local real = FS4.MonsterSlots.reserve(realGuid, slotId)
                    if real ~= slotId then idx = slotId end -- um Indomavel abriu outro slot: este continua vazio
                    local pos = FS4.Config.MONSTER_SLOTS[real].pos
                    mdeck.takeObject({
                        guid = realGuid,
                        position = { pos.x, pos.y + 0.6, pos.z },
                        rotation = { 0, 180, 0 },
                        smooth = true,
                        callback_function = function(card)
                            if FS4.TableAPI.isValid(card) then placed = placed + 1 end
                            Wait.time(step, 0.30)
                        end
                    })
                else
                    FS4.MonsterSlots.draw(slotId, function(card)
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

        FS4.State.resetForNewGame()
        FS4.State.data.started = false
        FS4.State.data.activePlayers = seated
        FS4.State.data.phase = "PREPARACAO"
        FS4.State.data.turnNumber = 0
        FS4.State.data.endedTurnKey = nil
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
                seated = FS4.StarterItems.startingOrder(seated) -- Cain vai primeiro
                FS4.State.data.activePlayers = seated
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
        local count = 0

        -- Peso Pesado e Maldicao da Fadiga: com 2 ou mais itens virados, o jogador escolhe qual recarrega
        local skip = {}
        if maxOneItem or FS4.Rooms.limitsRecharge(playerColor) then
            local tapped = FS4.Rooms.tappedItems(playerColor)
            if #tapped > 1 then
                for _, it in ipairs(tapped) do skip[it.guid] = true end
                FS4.Rooms.askRecharge(playerColor, tapped, maxOneItem and "Maldicao da Fadiga" or FS4.Rooms.getActiveRoomName())
            end
        end

        for idx = 1, 14 do
            local pt = PONTOS[playerColor][idx]
            if pt then
                local obj = FS4.TableAPI.getTopCardAt({ x = pt[1], y = pt[2], z = pt[3] }, 1.40)
                if FS4.TableAPI.isValid(obj) and obj.tag == "Card" then
                    local isChar = (idx == 1)
                    if FS4.CardEngine.ruleGuid(obj.getGUID()) == "07e928" then
                        -- Bateria de Carro: so as habilidades dela a recarregam
                    elseif isChar and noCharRecharge then
                        -- Mamae Assombrada: personagem nao recarrega
                    elseif skip[obj.getGUID()] then
                        -- Espera a escolha do jogador
                    else
                        obj.setRotationSmooth({ 0, rotY, FS4.TableAPI.sideZ(obj) }, false, false)
                        count = count + 1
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
        local waiting = FS4.GroupFights.getPassBlock(color)
        if waiting then return true, waiting end
        -- "Se puder": sem moedas para a Taxa para os Grandiosos, nao ha como atacar
        if not FS4.Rooms.canPayAttack(color) then return false, nil end
        if FS4.State.data.peekedAttack == color and FS4.Combat.hasAttackLeft(color) then
            return true, "Voce declarou um ataque e olhou o baralho: escolha o que atacar antes de passar a vez!"
        end

        if (tonumber(FS4.State.data.mandatoryAttacksRemaining) or 0) > 0 then
            local reason = FS4.State.data.mandatoryAttackReason or "Voce ainda tem 1 ataque OBRIGATORIO para fazer neste turno!"
            return true, reason
        end
        local boss, isDeck, isPlayer = FS4.Combat.getRequiredTarget()
        if isPlayer then return true, "Luxuria de Sangue!: voce DEVE atacar " .. boss .. " neste turno (botao Atacar Jogador)!" end
        if isDeck then return true, "Ataque obrigatorio: voce DEVE atacar " .. boss .. " neste turno!" end
        if boss then return true, "Ataque obrigatorio: voce DEVE atacar " .. boss .. (#FS4.State.data.mustAttackGuids > 1 and " (ou o outro monstro revelado)" or "") .. " neste turno!" end

        if (tonumber(FS4.State.data.attacksDeclaredThisTurn) or 0) == 0 then
            -- Maldicao Luxuria de Sangue (00df77)
            -- (atacar o baralho e revelar um evento tambem cumpre)
            if not FS4.State.data.deckAttackedThisTurn and FS4.Combat.hasAttackLeft(color)
               and FS4.CardEngine and FS4.CardEngine.hasBoardGuid and FS4.CardEngine.hasBoardGuid(color, "00df77") then
                return true, "Maldicao Luxuria de Sangue: voce DEVE atacar neste turno antes de passar a vez!"
            end
        end
        -- Krampus: atacar outro monstro nao cumpre; sem ataque sobrando, nao prende
        local _, forced = FS4.GroupFights.getForcedMonster(color)
        if forced then return true, forced .. " esta na mesa: voce DEVE atacar " .. forced .. " neste turno!" end
        return false, nil
    end

    -- ------------------------------------------------------------------------
    -- FIM DE TURNO (Triggers + Curar Monstros + Checar Limite de Mao)
    -- ------------------------------------------------------------------------
    function TurnEngine.runEndOfTurn(endingColor)
        if not FS4.Config.isValidPlayerColor(endingColor) then return 0 end

        local key = tostring(FS4.State.data.turnNumber) .. ":" .. tostring(endingColor)
        if FS4.State.data.endedTurnKey == key then return 0 end
        FS4.State.data.endedTurnKey = key

        -- Combate e rolagens de ataque pendentes nao passam para o turno seguinte
        if FS4.Combat and FS4.Combat.isActive() then
            FS4.Combat.endCombat("Fim do turno", true)
        end
        if FS4.Stack and FS4.Stack.fizzleCombatRolls then
            FS4.Stack.fizzleCombatRolls("Fim do turno")
        end
        FS4.GroupFights.onTurnEnding()
        FS4.State.data.phase = "FIM"

        -- 1. Triggers manuais + triggers automaticos de cartas na mesa + Sala ativa no fim do turno
        local guard = FS4.Notifier.guard
        guard("Lembretes do fim do turno", runTriggers, "onTurnEnd", endingColor)
        if FS4.CardEngine and FS4.CardEngine.triggerBoardHook then
            guard("Cartas da mesa (fim do turno)", FS4.CardEngine.triggerBoardHook, "onTurnEnd", endingColor)
        end
        guard("Itens iniciais (fim do turno)", FS4.StarterItems.onTurnEnd, endingColor)
        guard("Tesouros (fim do turno)", FS4.Treasures.onOwnerTurnEnd, endingColor)
        if FS4.Rooms and FS4.Rooms.onTurnEnd then
            guard("Sala (fim do turno)", FS4.Rooms.onTurnEnd, endingColor)
        end

        -- 2. Curar todos os monstros danificados
        local healedMonsters = 0
        if FS4.State.data.autoHealOnTurnEnd then
            healedMonsters = FS4.TableAPI.healAllMonsters()
        end

        -- 3. Checar limite de mao, so de quem termina o turno (livro: End Phase, passo 2). Maldicao das Maozinhas: 2 cartas
        if FS4.CardEngine.hasBoardGuid(endingColor, "b00de2") then
            guard("Maldicao das Maozinhas", FS4.CardEngine.executeEffect, { kind = "discardDownTo", limit = 2 }, endingColor, "Maldicao das Maozinhas")
        else
            guard("Limite de cartas na mao", FS4.Loots.handLimit, endingColor)
        end

        -- Maldicao do Impulso (1eb7e5): no fim do turno, desativa todos os itens e o personagem!
        if FS4.CardEngine and FS4.CardEngine.hasBoardGuid and FS4.CardEngine.hasBoardGuid(endingColor, "1eb7e5") then
            if type(PONTOS) == "table" and PONTOS[endingColor] then
                local rotY = (FS4.Config.COLOR_INFO[endingColor] and FS4.Config.COLOR_INFO[endingColor].rotY) or 180
                for idx = 1, 14 do
                    local pt = PONTOS[endingColor][idx]
                    if pt then
                        local obj = FS4.TableAPI.getTopCardAt({ x = pt[1], y = pt[2], z = pt[3] }, 1.35)
                        -- Maldicao nao e item: fica como esta
                        if FS4.TableAPI.isValid(obj) and obj.tag == "Card" and not FS4.PlayerCards.isCurse(obj.getGUID(), "", obj) then
                            obj.setRotationSmooth({ 0, (rotY + 90) % 360, FS4.TableAPI.sideZ(obj) }, false, false)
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

        guard("Tesouros conferidos (fim do turno)", FS4.Treasures.onTurnEnd, endingColor)
        if FS4.MonstersExtra and FS4.MonstersExtra.onTurnEnd then
            guard("Monstros (fim do turno)", FS4.MonstersExtra.onTurnEnd, endingColor)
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
        local guard = FS4.Notifier.guard
        if FS4.Stack and FS4.Stack.pruneTrinketsInPlay then guard("Trinkets", FS4.Stack.pruneTrinketsInPlay) end

        -- Checa se este jogador deve PULAR o turno (Sala Assombracao b38e58 ou Evento Transbordar! 22b47f)
        if FS4.State.data.skipNextTurn and FS4.State.data.skipNextTurn[newColor] then
            FS4.State.data.skipNextTurn[newColor] = nil
            -- O turno pulado nao acontece: ninguem ataca, compra nem joga loot ate a vez passar, e nao ha efeitos de fim
            local d = FS4.State.data
            d.endedTurnKey, d.phase = startKey, "FIM"
            d.attacksRemaining, d.shopBuysRemaining, d.lootPlaysRemaining = 0, 0, 0
            FS4.Notifier.notify({
                category = "TURNO",
                title = FS4.Config.getPlayerLabel(newColor) .. " PULOU O TURNO!",
                reason = "Motivo: Efeito de Assombracao / Transbordar! — passando a vez automaticamente.",
                color = newColor
            })
            Wait.time(function()
                TurnEngine.passTurn(newColor, true)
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
            -- Cada etapa e protegida: um erro em uma carta ou Sala nao pode impedir o Loot do turno
            guard("Glitch (inicio do turno)", FS4.StarterItems.beforeTurnStart, newColor)
            guard("Recarga do inicio do turno", TurnEngine.rechargePlayerCards, newColor)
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
            guard("Lembretes do inicio do turno", runTriggers, "onTurnStart", newColor)
            if FS4.CardEngine and FS4.CardEngine.triggerBoardHook then
                guard("Cartas da mesa (inicio do turno)", FS4.CardEngine.triggerBoardHook, "onTurnStart", newColor)
            end
            guard("Itens iniciais (inicio do turno)", FS4.StarterItems.onTurnStart, newColor)
            if FS4.Rooms and FS4.Rooms.onTurnStart then
                guard("Sala (inicio do turno)", FS4.Rooms.onTurnStart, newColor)
            end
            if FS4.TreasuresExtra and FS4.TreasuresExtra.onTurnStart then
                guard("Tesouros (inicio do turno)", FS4.TreasuresExtra.onTurnStart, newColor)
            end

            local function finalizeStart(drewCount)
                if drewCount and drewCount > 0 then
                    table.insert(reasons, "+" .. tostring(drewCount) .. " Loot automatico")
                elseif not FS4.State.data.autoDrawOnTurnStart then
                    table.insert(reasons, "AutoLoot DESLIGADO: puxe 1 Loot pelo botao da mesa")
                else
                    table.insert(reasons, "Loot do turno NAO entregue: puxe 1 pelo botao da mesa")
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
                FS4.TableAPI.drawLootToPlayer(newColor, 1 + FS4.Treasures.extraLootStep(newColor) + FS4.Rooms.extraLootStep(), function(drawn)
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
    -- Comeca o turno de alguem fora da ordem do TTS
    local function beginTurnOf(color, current, healedMonsters)
        if type(encerrarTurnoIsaac) == "function" then encerrarTurnoIsaac() end
        Wait.frames(function()
            if type(iniciarTurnoIsaac) == "function" then iniciarTurnoIsaac(color) end
            TurnEngine.onTurnStart(color, current, healedMonsters)
            if Turns.enable and Turns.turn_color ~= color then Turns.turn_color = color end
        end, 5)
    end

    -- XIX. O Sol: se houver turno extra agendado, inicia-o e devolve true
    local function startExtraTurnIfAny(current, healedMonsters)
        local extraColor = FS4.State.data.extraTurnForColor
        if not extraColor or not FS4.Config.isValidPlayerColor(extraColor) then return false end
        local d = FS4.State.data
        d.extraTurnForColor = d.extraTurnQueue[1] and table.remove(d.extraTurnQueue, 1) or nil
        -- Depois do extra, a vez segue de quem estava jogando: quem usou O Sol fora da vez nao perde o turno normal
        d.extraTurnFrom = d.extraTurnFrom or current
        FS4.Notifier.notify({
            category = "TURNO",
            title = "TURNO EXTRA para " .. FS4.Config.getPlayerLabel(extraColor) .. " (XIX. O Sol)!",
            reason = "Motivo: Efeito de turno extra ativado: agora joga " .. FS4.Config.getPlayerLabel(extraColor) .. ".",
            color = extraColor
        })
        beginTurnOf(extraColor, current, healedMonsters)
        return true
    end

    -- Acabou um turno extra de quem nao estava na vez: devolve quem joga agora pela ordem da mesa
    -- (nil = a ordem do TTS ja esta certa)
    local function nextAfterExtra(current)
        local d = FS4.State.data
        local from = d.extraTurnFrom
        d.extraTurnFrom = nil
        if not from or from == current then return nil end
        local nextColor = FS4.Combat.playersAfter(from)[1]
        return nextColor ~= FS4.Combat.playersAfter(current)[1] and nextColor or nil
    end

    function TurnEngine.completePassTurnAfterRoom(current)
        -- So quem esta com a vez pode passa-la, e uma unica vez por turno. Sem isso, um segundo
        -- clique (ou o fim da troca de Sala) avancava a vez de novo e ela voltava para o jogador.
        local active = FS4.State.data.activeColor
        if active and active ~= current then return end
        local key = tostring(FS4.State.data.turnNumber) .. ":" .. tostring(current)
        local now = Time.time or 0
        if passLock and passLock.key == key and (now - passLock.at) < 5 then return end
        passLock = { key = key, at = now }

        local healedMonsters = TurnEngine.runEndOfTurn(current)
        if startExtraTurnIfAny(current, healedMonsters) then return end
        local after = nextAfterExtra(current)
        if after then return beginTurnOf(after, current, healedMonsters) end

        -- Atualiza lista de jogadores caso alguem tenha entrado ou saido no multiplayer
        local seated = FS4.TableAPI.getSeatedColors()
        if #seated >= 2 then
            FS4.State.data.activePlayers = seated
        end

        -- Se o sistema de turnos do TTS estiver ativo com >= 2 jogadores, avanca por ele
        if Turns.enable and Turns.turn_color == current then
            local nextColor = Turns.getNextTurnColor()
            if nextColor and nextColor ~= "" and nextColor ~= current then
                approvedPass = { from = current, to = nextColor }
                local turnBefore = FS4.State.data.turnNumber
                Turns.turn_color = nextColor
                -- Se o TTS nao disparar onPlayerTurn, inicia o turno assim mesmo (senao nao ha recarga nem Loot)
                Wait.time(function()
                    local d = FS4.State.data
                    if d.turnNumber == turnBefore and d.activeColor == current and Turns.turn_color == nextColor then
                        onPlayerTurn(Player[nextColor], Player[current])
                    end
                end, 1.5)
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

        -- Livro, End Phase: efeitos de fim de turno e limite da mao; depois, se um monstro morreu, trocar ou manter a Sala
        TurnEngine.runEndOfTurn(current)
        if FS4.Rooms.checkEndOfTurnRoomChoice(current) then return end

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
        local silenced = FS4.State.data.silencedExceptColor
        if silenced and silenced ~= playerColor then
            FS4.Notifier.warnPlayer(playerColor, "Silenciado!", "Cartao de Saida da Cadeia impede jogar loots neste turno.")
            return
        end
        if not FS4.Stack.canPlayLoot(playerColor) then return FS4.Stack.refuseLoot(playerColor) end
        local deducted = FS4.Stack.spendLootPlay(playerColor)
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
        FS4.Stack.grantLootPlay(playerColor, 1)
        FS4.Notifier.notify({
            category = "LOOT",
            title = "+1 Jogada de Loot disponivel",
            reason = "Motivo: " .. FS4.Config.getPlayerLabel(playerColor) .. " ativou Personagem ou efeito de Loot extra.",
            color = playerColor
        })
        if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
    end

    -- Hook chamado pelo wrapper de onPlayerTurn no bootstrap (botao nativo End Turn do TTS!)
    -- runBase executa o onPlayerTurn do script base; so roda quando o turno realmente muda.
    function TurnEngine.handleTTSPlayerTurn(player, previous_player, runBase)
        local function base()
            if type(runBase) == "function" then FS4.Notifier.guard("Turno do mod base", runBase) end
        end
        if not player or not FS4.Config.isValidPlayerColor(player.color) then
            base()
            return
        end

        local d = FS4.State.data
        local running = d.started and (d.turnNumber or 0) > 0
        local prevColor = (previous_player and FS4.Config.isValidPlayerColor(previous_player.color) and previous_player.color)
            or d.activeColor

        local healedMonsters = 0
        if running and prevColor then
            -- A vez no TTS voltou para quem ja esta jogando: foi o proprio mod que a devolveu
            if prevColor ~= player.color and player.color == d.activeColor then return end

            local approved = approvedPass ~= nil and approvedPass.from == prevColor and approvedPass.to == player.color
            approvedPass = nil
            if not approved then
                local function giveTurnBack()
                    if Turns.enable and prevColor ~= player.color then
                        Turns.turn_color = prevColor
                    end
                end

                -- 1) Bloqueia End Turn nativo do TTS se houver ataque obrigatorio pendente!
                local blocked, blockReason = TurnEngine.checkMandatoryAttackBlock(prevColor)
                if blocked then
                    FS4.Notifier.warnPlayer(prevColor, "Ataque Obrigatorio!", blockReason)
                    giveTurnBack()
                    return
                end

                -- 2) Fim do turno e, se um monstro morreu, a pergunta de trocar ou manter a Sala
                healedMonsters = TurnEngine.runEndOfTurn(prevColor)
                if FS4.Rooms.checkEndOfTurnRoomChoice(prevColor) then
                    giveTurnBack()
                    return
                end

                -- 3) Turno extra (XIX. O Sol)
                if d.extraTurnForColor and startExtraTurnIfAny(prevColor, healedMonsters) then
                    return
                end
                local after = nextAfterExtra(prevColor)
                if after then return beginTurnOf(after, prevColor, healedMonsters) end
            end
        end

        -- Os efeitos de fim de turno ja rodaram, aqui ou no botao "Passar Turno", antes de o script base curar os jogadores
        base()
        TurnEngine.onTurnStart(player.color, prevColor, healedMonsters)
    end

    -- Botoes e comandos: so o dono da acao; o Host (ou o Mestre, em Black) pode agir por alguem ausente
    function TurnEngine.canAct(clickerColor, ownerColor)
        if not clickerColor or not ownerColor or clickerColor == ownerColor or clickerColor == "Black" then return true end
        if Player[clickerColor] and Player[clickerColor].host then return true end
        FS4.Notifier.warnPlayer(clickerColor, "Nao e sua vez", "So " .. FS4.Config.getPlayerLabel(ownerColor) .. " (ou o Host) pode fazer isso agora.")
        return false
    end

    -- Quem ja passou a vez nao ataca nem compra (a troca de Sala e o fim do turno levam alguns segundos), e quem
    -- pulou o turno tambem nao. true = ja avisou
    function TurnEngine.warnTurnOver(color)
        if FS4.State.data.phase ~= "FIM" then return false end
        FS4.Notifier.warnPlayer(color, "Turno terminando", "A vez ja foi passada: espere o proximo turno.")
        return true
    end

    FS4.TurnEngine = TurnEngine
end
