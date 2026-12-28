-- ============================================================================
-- 09_combat.lua — Motor de Combate, Eventos (Bau/Bau Sombrio), Maldicoes,
-- Recompensas e Penalidade de Morte individual (escolher item + loot!)
-- ============================================================================

FS4 = FS4 or {}

do
    local Combat = {}

    function Combat.isActive()
        return type(FS4.State.data.combat) == "table" and FS4.State.data.combat.active == true
    end

    function Combat.getCurrent()
        return FS4.State.data.combat or { active = false }
    end

    function Combat.getMonsterInfo(slotId)
        local slot = FS4.Config.MONSTER_SLOTS[slotId]
        if not slot then return nil end
        local counter = getObjectFromGUID(slot.counterGuid)
        if not FS4.TableAPI.isValid(counter) then return nil end

        local ok, info = pcall(function() return counter.call("FS4_obterInfoMonstro") end)
        if ok and type(info) == "table" then
            info.slotId = slotId
            info.counter = counter
            return info
        end
        return nil
    end

    local function getMonsterDisplayName(info)
        if not info then return "Monstro" end
        if info.guid and FS4.CardsDB and FS4.CardsDB[info.guid] and FS4.CardsDB[info.guid].nome and FS4.CardsDB[info.guid].nome ~= "" then
            return FS4.CardsDB[info.guid].nome
        end
        if info.name and info.name ~= "" then return info.name end
        local card = info.guid and getObjectFromGUID(info.guid) or nil
        if FS4.TableAPI.isValid(card) and card.getName() ~= "" then return card.getName() end
        if info.stats and info.stats.especial == "cavaleiros_fera" then
            return "Os Cavaleiros / A Fera"
        end
        return "Monstro (Slot " .. tostring(info.slotId or "?") .. ")"
    end

    -- O tipo no banco decide: "Bau Amaldicoado", "Olho Amaldicoado" e "Maldicao da Torre" nao sao Maldicoes.
    -- Nome e etiqueta so valem para cartas fora do banco
    function Combat.isCurse(guid, name, card)
        local db = guid and FS4.CardsDB and FS4.CardsDB[guid] or nil
        if db then return db.tipo == "MALDICAO" end
        local lower = tostring(name or ""):lower()
        return lower:find("curse", 1, true) ~= nil or lower:find("maldi", 1, true) ~= nil
            or (FS4.TableAPI.isValid(card) and card.hasTag("M_CURSE"))
    end

    -- Classifica a carta em um slot de Monstro: "MONSTRO" | "MALDICAO" | "EVENTO" | "VAZIO"
    function Combat.classifyMonsterSlot(slotId)
        local info = Combat.getMonsterInfo(slotId)
        if not info or not info.ocupado then
            -- O contador de um slot fechado nao enxerga a carta; Eventos e Maldicoes nao dependem dele
            local slot = FS4.Config.MONSTER_SLOTS[slotId]
            local card = slot and FS4.TableAPI.getTopCardAt(slot.pos, FS4.Config.SLOT_RADIUS) or nil
            local guid = FS4.TableAPI.isValid(card) and card.getGUID() or nil
            local cardDb = guid and FS4.CardsDB and FS4.CardsDB[guid] or nil
            if not cardDb or (cardDb.tipo ~= "EVENTO_MONSTRO" and cardDb.tipo ~= "MALDICAO") then
                return "VAZIO", nil, nil
            end
            info = { ocupado = true, slotId = slotId, guid = guid, vida = 0 }
        end
        local name = getMonsterDisplayName(info)

        if Combat.isCurse(info.guid, name) then
            return "MALDICAO", info, name
        end

        if info.stats then
            return "MONSTRO", info, name
        end

        return "EVENTO", info, name
    end

    -- Slots de Monstro abertos na partida (os demais estao bloqueados e ficam vazios)
    local function activeSlotCount()
        return math.min(5, math.max(1, tonumber(FS4.State.data.monsterSlotsCount) or FS4.Config.DEFAULT_MONSTER_SLOTS))
    end

    -- ------------------------------------------------------------------------
    -- RESOLVER CARTA DE EVENTO EM UM SLOT DE MONSTRO (ex: Bau Sombrio, Bau)
    -- ------------------------------------------------------------------------
    function Combat.resolveEventSlot(slotId, playerColor)
        local kind, info, cardName = Combat.classifyMonsterSlot(slotId)
        if kind == "VAZIO" then
            FS4.Notifier.warnPlayer(playerColor, "Slot " .. tostring(slotId) .. " vazio", "Nao ha carta neste slot.")
            return false
        end
        if kind == "MALDICAO" then
            return Combat.openCurseTargetPicker(slotId, playerColor)
        end

        local lower = tostring(cardName or ""):lower()
        local db = info and info.guid and FS4.CardsDB and FS4.CardsDB[info.guid] or nil

        -- Se o Evento tem efeitos cadastrados no Revisor HTML (cards_db.json), executa TODOS!
        if db and type(db.efeitos) == "table" and #db.efeitos > 0 and FS4.CardEngine and FS4.CardEngine.runEffectDef then
            local ran = false
            for _, ef in ipairs(db.efeitos) do
                if ef.trigger == "onResolve" then
                    if FS4.CardEngine.runEffectDef(ef, playerColor, cardName) then ran = true end
                end
            end
            if ran then
                Combat.discardEventAndRefill(slotId, playerColor)
                return true
            end
        end

        local effKind = (db and type(db.efeito) == "table" and db.efeito.kind) or nil

        if not effKind then
            if lower:find("dark chest", 1, true) or lower:find("baú sombrio", 1, true) or lower:find("bau sombrio", 1, true) then
                effKind = "darkChestRoll"
            elseif lower == "chest" or lower == "baú" or lower == "bau" or lower:find("holy chest", 1, true) or lower:find("baú sagrado", 1, true) then
                effKind = "chestRoll"
            end
        end

        if effKind == "darkChestRoll" or effKind == "chestRoll" then
            local d6 = math.random(1, 6)
            FS4.Stack.push({
                type = "ROLAGEM",
                ownerColor = playerColor,
                title = cardName .. " (Evento)",
                details = "Motivo: " .. FS4.Config.getPlayerLabel(playerColor) .. " ativou " .. cardName ..
                          " (d6 = " .. tostring(d6) .. "). Resolva na Pilha para aplicar o efeito automatico!",
                rollBase = d6,
                rollMod = 0,
                rollSource = "EVENTO",
                eventKind = effKind,
                eventSlotId = slotId
            })
            return true
        end

        -- Eventos de Monstro especiais (Transbordar!, Sombra da Mamae!, Luxuria de Sangue!)
        local evGuid = info and info.guid or nil
        if evGuid == "22b47f" then -- Transbordar!
            local players = (#(FS4.State.data.activePlayers or {}) > 0) and FS4.State.data.activePlayers or FS4.TableAPI.getSeatedColors()
            local skipped = {}
            FS4.State.data.skipNextTurn = FS4.State.data.skipNextTurn or {}
            local anyChoice = false
            for _, c in ipairs(players) do anyChoice = anyChoice or FS4.GroupFights.needsRollChoice(c) end
            if anyChoice then
                for _, c in ipairs(players) do FS4.Stack.rollThen(c, c, cardName, { kind = "overflowRoll" }) end
                Combat.discardEventAndRefill(slotId, playerColor)
                return true
            end
            for _, c in ipairs(players) do
                local d6 = math.random(1, 6)
                if d6 <= 2 then
                    FS4.State.data.skipNextTurn[c] = true
                    table.insert(skipped, FS4.Config.getColorName(c) .. "(" .. tostring(d6) .. ")")
                end
            end
            FS4.Notifier.notify({
                category = "MONSTRO",
                title = "Transbordar!: pulam proximo turno -> " .. (#skipped > 0 and table.concat(skipped, ", ") or "ninguem!"),
                reason = "Motivo: Cada jogador rolou d6; quem tirou 1-2 pula o proximo turno automaticamente."
            })
            Combat.discardEventAndRefill(slotId, playerColor)
            return true
        elseif evGuid == "80e52a" then -- Sombra da Mamae!
            local players = (#(FS4.State.data.activePlayers or {}) > 0) and FS4.State.data.activePlayers or FS4.TableAPI.getSeatedColors()
            local maxItems, counts = 0, {}
            for _, c in ipairs(players) do
                local n = 0
                if type(PONTOS) == "table" and PONTOS[c] then
                    for i = 2, 14 do
                        local pt = PONTOS[c][i]
                        if pt and FS4.TableAPI.getTopCardAt({ x = pt[1], y = pt[2], z = pt[3] }, 1.35) then n = n + 1 end
                    end
                end
                counts[c] = n
                if n > maxItems then maxItems = n end
            end
            local victims = {}
            for _, c in ipairs(players) do
                if counts[c] == maxItems and maxItems > 0 then
                    table.insert(victims, FS4.Config.getColorName(c))
                    FS4.CardEngine.dealNonCombatDamageToPlayer(c, 99, "Sombra da Mamae!")
                end
            end
            FS4.Notifier.notify({
                category = "MORTE",
                title = "Sombra da Mamae!: " .. (#victims > 0 and table.concat(victims, ", ") .. " morreu!" or "ninguem tinha itens!"),
                reason = "Motivo: Jogadores com mais itens (" .. tostring(maxItems) .. ") morrem; carta volta ao deck de Monstros."
            })
            -- Devolve a carta ao deck de Monstros
            local slotCfg = FS4.Config.MONSTER_SLOTS[slotId]
            local evCard = slotCfg and FS4.TableAPI.getTopCardAt(slotCfg.pos, FS4.Config.SLOT_RADIUS) or nil
            local mPos = FS4.Config.DECKS.MONSTER.pos
            if FS4.TableAPI.isValid(evCard) then
                evCard.setPositionSmooth({ mPos.x, mPos.y + 0.3, mPos.z }, false, false)
                evCard.setRotationSmooth({ 0, 180, 180 }, false, false)
            end
            return true
        elseif evGuid == "a0f6af" then -- Luxuria de Sangue!
            FS4.PlayerFights.startBloodlust(FS4.State.data.activeColor or playerColor)
            Combat.discardEventAndRefill(slotId, playerColor)
            return true
        end

        -- Evento generico: empilha na Pilha e descarta o slot (repondo novo card)
        FS4.Stack.push({
            type = "EVENTO",
            ownerColor = playerColor,
            title = cardName,
            details = "Motivo: Evento revelado no Slot " .. tostring(slotId) ..
                      (db and db.descricao and (" — " .. db.descricao) or " — resolva o texto da carta.")
        })

        Combat.discardEventAndRefill(slotId, playerColor)
        return true
    end

    -- Chamado pela Pilha quando a rolagem de um Evento (Bau Sombrio / Bau) resolve!
    function Combat.onEventRollResolved(stackItem, finalVal)
        local owner = stackItem.ownerColor
        local label = FS4.Config.getPlayerLabel(owner)
        local kind = stackItem.eventKind
        local slotId = stackItem.eventSlotId

        if kind == "darkChestRoll" then
            if finalVal <= 2 then
                FS4.TableAPI.drawLootToPlayer(owner, 1)
                FS4.Notifier.notify({
                    category = "LOOT",
                    title = "Bau Sombrio (" .. tostring(finalVal) .. "): +1 Loot para " .. label,
                    reason = "Motivo: Resultado 1-2 no Bau Sombrio concede +1 carta de Loot.",
                    color = owner
                })
            elseif finalVal <= 4 then
                FS4.TableAPI.changeCoins(owner, 3)
                FS4.Notifier.notify({
                    category = "LOJA",
                    title = "Bau Sombrio (" .. tostring(finalVal) .. "): +3c para " .. label,
                    reason = "Motivo: Resultado 3-4 no Bau Sombrio concede +3 moedas.",
                    color = owner
                })
            else
                FS4.CardEngine.dealNonCombatDamageToPlayer(owner, 2, "Bau Sombrio")
                FS4.Notifier.notify({
                    category = "MORTE",
                    title = "Bau Sombrio (" .. tostring(finalVal) .. "): " .. label .. " sofreu 2 de dano!",
                    reason = "Motivo: Resultado 5-6 no Bau Sombrio causa 2 de dano ao jogador.",
                    color = owner
                })
            end
            if slotId then Combat.discardEventAndRefill(slotId, owner) end

        elseif kind == "chestRoll" then
            if finalVal <= 2 then
                FS4.TableAPI.drawLootToPlayer(owner, 1)
                FS4.Notifier.notify({
                    category = "LOOT",
                    title = "Bau (" .. tostring(finalVal) .. "): +1 Loot para " .. label,
                    reason = "Motivo: Resultado 1-2 no Bau concede +1 carta de Loot.",
                    color = owner
                })
            elseif finalVal <= 4 then
                FS4.TableAPI.changeCoins(owner, 3)
                FS4.Notifier.notify({
                    category = "LOJA",
                    title = "Bau (" .. tostring(finalVal) .. "): +3c para " .. label,
                    reason = "Motivo: Resultado 3-4 no Bau concede +3 moedas.",
                    color = owner
                })
            else
                FS4.Shop.gainTopDeck(owner, "Motivo: Resultado 5-6 no Bau concede +1 Tesouro gratis!")
            end
            if slotId then Combat.discardEventAndRefill(slotId, owner) end
        end
    end

    -- Repoe um slot aberto que ficou vazio. O baralho pode estar ocupado (alguem olhando cartas): confere de novo na hora
    local refilling = {} -- slots com uma carta a caminho: um segundo pedido nao tira outra
    function Combat.refillSlot(slotId, notice)
        local slot = FS4.Config.MONSTER_SLOTS[slotId]
        if not slot or slotId > activeSlotCount() then return end
        FS4.TableAPI.ensureDeckAvailable("MONSTER", function(deck)
            if not FS4.TableAPI.isValid(deck) or FS4.State.data.bossRushOpen or FS4.MonstersExtra.isSearching() or refilling[slotId] then return end
            if FS4.TableAPI.isValid(FS4.TableAPI.getTopCardAt(slot.pos, FS4.Config.SLOT_RADIUS)) then return end
            refilling[slotId] = true
            FS4.TableAPI.drawTopToPosition("MONSTER", slot.pos, { 0, 180, 0 }, function(newCard)
                if notice and FS4.TableAPI.isValid(newCard) then
                    FS4.Notifier.notify({
                        category = "MONSTRO",
                        title = "Nova carta no Slot " .. tostring(slotId) .. ": " .. FS4.TableAPI.getCardDisplayName(newCard, "Monstro"),
                        reason = notice
                    })
                end
                Wait.time(function()
                    refilling[slotId] = nil
                    if FS4.BoardButtons and FS4.BoardButtons.refreshMonsterAttackButtons then
                        FS4.BoardButtons.refreshMonsterAttackButtons()
                    end
                end, 0.5)
            end)
        end)
    end

    -- Ataque adicional que so vale contra um destes monstros (Rushar o Chefe!)
    function Combat.requireAttackOn(guids, color, cardName)
        local d = FS4.State.data
        if #guids == 0 or d.activeColor ~= color then return true end
        d.attacksMax = (tonumber(d.attacksMax) or 1) + 1
        d.attacksRemaining = (tonumber(d.attacksRemaining) or 0) + 1
        d.mustAttackGuids = guids
        FS4.Notifier.notify({
            category = "MONSTRO",
            title = cardName .. ": +1 ataque OBRIGATORIO!",
            reason = "Motivo: " .. FS4.Config.getPlayerLabel(color) .. " deve atacar " .. (#guids > 1 and "um dos monstros revelados" or "esse monstro") .. " antes de encerrar o turno.",
            color = color
        })
        if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
        return true
    end

    -- Ataque adicional que so vale contra o topo do baralho (Gaper)
    function Combat.requireDeckAttack(color, cardName)
        local d = FS4.State.data
        if d.phase == "FIM" or not FS4.Config.isValidPlayerColor(color) then return end
        d.attacksMax = (tonumber(d.attacksMax) or 1) + 1
        d.attacksRemaining = (tonumber(d.attacksRemaining) or 0) + 1
        d.mustAttackDeck = (tonumber(d.mustAttackDeck) or 0) + 1
        FS4.Notifier.notify({
            category = "MONSTRO",
            title = cardName .. " (6): +1 ataque OBRIGATORIO no baralho!",
            reason = "Motivo: " .. FS4.Config.getPlayerLabel(color) .. " deve atacar o topo do baralho de monstros antes de encerrar o turno.",
            color = color
        })
        if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
    end

    -- So restam ataques com alvo certo (baralho, jogador da Luxuria de Sangue!): nao podem ser gastos em outro
    -- target = "DECK", a cor do jogador atacado, ou nil (monstro, item, Sala)
    local function owesReservedAttack(color, target)
        local d = FS4.State.data
        local deck, players = tonumber(d.mustAttackDeck) or 0, FS4.PlayerFights.getOwed()
        if target == "DECK" and d.freeDeckAttacks then return false end -- Chave de ouro
        if deck + #players == 0 or color ~= d.activeColor or (tonumber(d.attacksRemaining) or 0) > deck + #players
           or FS4.TreasuresExtra.hasUnlimitedAttacks(color) then return false end
        local isPlayer = target ~= nil and target ~= "DECK"
        if d.unlimitedTopDeckAttacksThisTurn and not isPlayer then return false end
        if (target == "DECK" and deck > 0) or (isPlayer and FS4.PlayerFights.isOwed(target)) then return false end
        if deck > 0 then
            FS4.Notifier.warnPlayer(color, "Ataque o topo do baralho", "O ataque adicional do Gaper so vale contra o baralho de monstros.")
        else
            FS4.Notifier.warnPlayer(color, "Ataque " .. FS4.Config.getPlayerLabel(players[1]), "O ataque adicional da Luxuria de Sangue! so vale contra o jogador escolhido.")
        end
        return true
    end

    -- Nome do alvo que ainda precisa ser atacado (true no 2o valor = baralho, no 3o = jogador); nil se nenhum continua em jogo
    function Combat.getRequiredTarget()
        if (tonumber(FS4.State.data.mustAttackDeck) or 0) > 0 then return "o topo do baralho de Monstros", true end
        for _, guid in ipairs(FS4.State.data.mustAttackGuids or {}) do
            for i = 1, 5 do
                local kind, info, name = Combat.classifyMonsterSlot(i)
                if kind == "MONSTRO" and info.guid == guid and FS4.MonstersExtra.canBeAttacked(guid) then return name end
            end
        end
        local player = FS4.PlayerFights.getOwed()[1]
        if player then return FS4.Config.getPlayerLabel(player), false, true end
        return nil
    end

    function Combat.discardEventAndRefill(slotId, playerColor)
        local slot = FS4.Config.MONSTER_SLOTS[slotId]
        if not slot then return end
        local top = FS4.TableAPI.getTopCardAt(slot.pos, FS4.Config.SLOT_RADIUS)
        if FS4.TableAPI.isValid(top) then
            FS4.TableAPI.discardCard(top, "MONSTER", false)
        end
        Wait.time(function() Combat.refillSlot(slotId) end, 0.7)
    end

    -- ------------------------------------------------------------------------
    -- MALDICAO: MODAL INDIVIDUAL PRO JOGADOR ATIVO ESCOLHER O ALVO (INCLUINDO A SI)
    -- ------------------------------------------------------------------------
    function Combat.openCurseTargetPicker(slotId, clickedByColor)
        local _, info, cardName = Combat.classifyMonsterSlot(slotId)
        local activeColor = FS4.State.data.activeColor or clickedByColor
        if not FS4.Config.isValidPlayerColor(activeColor) then
            activeColor = clickedByColor or "Blue"
        end

        FS4.State.data.pendingCurse = {
            slotId = slotId,
            ownerColor = activeColor,
            curseName = cardName or "Maldicao",
            cardGuid = info and info.guid or nil
        }

        FS4.Notifier.notify({
            category = "TRIGGER",
            title = "Maldicao: " .. tostring(cardName) .. " — escolha o alvo",
            reason = "Motivo: " .. FS4.Config.getPlayerLabel(activeColor) .. " deve escolher qual jogador recebe a Maldicao (pode escolher a si mesmo).",
            color = activeColor
        })

        if FS4.HUD and FS4.HUD.refreshCursePicker then
            FS4.HUD.refreshCursePicker()
        end
        return true
    end

    -- Poe a Maldicao em um slot de Pilula/Maldicao (15..16) ou, sem espaco, em um slot livre da mesa
    function Combat.placeCurse(card, targetColor)
        local destPos, destRot = nil, { 0, (FS4.Config.COLOR_INFO[targetColor] and FS4.Config.COLOR_INFO[targetColor].rotY) or 0, 0 }
        if type(PONTOS) == "table" and PONTOS[targetColor] then
            for _, idx in ipairs({ 15, 16 }) do
                local pt = PONTOS[targetColor][idx]
                if pt then
                    local p = { x = pt[1], y = pt[2], z = pt[3] }
                    if not FS4.TableAPI.getTopCardAt(p, 1.35) then
                        destPos = p
                        break
                    end
                end
            end
        end
        if not destPos then
            local free = FS4.TableAPI.findFreeItemSlot(targetColor)
            if free then destPos, destRot = free.pos, free.rot end
        end
        if not destPos then return end
        if card.tag == "Deck" then
            card.takeObject({
                position = { destPos.x, destPos.y + 0.6, destPos.z },
                rotation = destRot,
                smooth = true
            })
        else
            card.setPositionSmooth({ destPos.x, destPos.y + 0.6, destPos.z }, false, false)
            card.setRotationSmooth(destRot, false, false)
        end
    end

    function Combat.applyCurseToTarget(targetColor, clickedByColor)
        local pc = FS4.State.data.pendingCurse
        if not pc then return false end
        if not FS4.Config.isValidPlayerColor(targetColor) then return false end

        local slot = FS4.Config.MONSTER_SLOTS[pc.slotId]
        local curseName = pc.curseName or "Maldicao"
        local chosenBy = FS4.Config.getPlayerLabel(pc.ownerColor or clickedByColor)
        local targetLabel = FS4.Config.getPlayerLabel(targetColor)

        FS4.State.data.pendingCurse = nil
        if FS4.HUD and FS4.HUD.refreshCursePicker then FS4.HUD.refreshCursePicker() end

        if slot then
            local card = FS4.TableAPI.getTopCardAt(slot.pos, FS4.Config.SLOT_RADIUS)
            if FS4.TableAPI.isValid(card) then
                Combat.placeCurse(card, targetColor)
            end

            -- Repoe o slot de Monstro apos mover a Maldicao
            Wait.time(function()
                if pc.slotId > activeSlotCount() then return end
                local still = FS4.TableAPI.getTopCardAt(slot.pos, FS4.Config.SLOT_RADIUS)
                if not FS4.TableAPI.isValid(still) then
                    FS4.TableAPI.drawTopToPosition("MONSTER", slot.pos, { 0, 180, 0 }, function()
                        Wait.time(function()
                            if FS4.BoardButtons and FS4.BoardButtons.refreshMonsterAttackButtons then
                                FS4.BoardButtons.refreshMonsterAttackButtons()
                            end
                        end, 0.5)
                    end)
                end
            end, 0.65)
        end

        FS4.Notifier.notify({
            category = "TRIGGER",
            title = curseName .. " aplicada em " .. targetLabel,
            reason = "Motivo: " .. chosenBy .. " escolheu " .. targetLabel .. " como alvo da Maldicao.",
            color = targetColor
        })
        return true
    end

    function Combat.closeCursePicker()
        FS4.State.data.pendingCurse = nil
        if FS4.HUD and FS4.HUD.refreshCursePicker then FS4.HUD.refreshCursePicker() end
    end

    -- ------------------------------------------------------------------------
    -- DECLARAR ATAQUE EM UM SLOT DE MONSTRO (1..5)
    -- ------------------------------------------------------------------------
    -- Bonus de dano somado ao contador de Ataque. A luta e a espadinha usam esta mesma conta.
    function Combat.getAttackBonus(color, isFirstRoll)
        local d = FS4.State.data
        local total, sources = 0, {}
        local function add(n, name)
            n = tonumber(n) or 0
            if n == 0 then return end
            total = total + n
            table.insert(sources, name .. " (" .. (n > 0 and "+" or "") .. tostring(n) .. ")")
        end
        add(d.tempAttackBonusByColor and d.tempAttackBonusByColor[color], "ate o fim do turno")
        if FS4.Rooms and FS4.Rooms.getPlayerAttackBonus then
            local n, name = FS4.Rooms.getPlayerAttackBonus()
            add(n, "Sala " .. tostring(name))
        end
        for _, b in ipairs(FS4.TreasuresExtra.getAttackBonuses(color)) do add(b[1], b[2]) end
        if isFirstRoll and FS4.CardEngine and FS4.CardEngine.getFirstAttackDamageBonus then
            local n, names = FS4.CardEngine.getFirstAttackDamageBonus(color)
            if n > 0 then
                total = total + n
                for _, name in ipairs(names) do table.insert(sources, "1a rolagem: " .. name) end
            end
        end
        return total, sources
    end

    local shownBonus = {} -- [color] = ultimo texto enviado ao contador

    local function refreshAttackCounters()
        local d = FS4.State.data
        for _, color in ipairs(FS4.Config.COLORS) do
            local first = d.started and d.activeColor == color and (tonumber(d.attackRollsThisTurn) or 0) == 0
            local bonus, sources = Combat.getAttackBonus(color, first)
            local text = table.concat(sources, ", ")
            local key = tostring(bonus) .. "|" .. text
            if shownBonus[color] ~= key then
                local counter = FS4.TableAPI.getPlayerCounter(color, "Ataque")
                if FS4.TableAPI.isValid(counter)
                   and pcall(function() counter.call("FS4_definirBonus", { bonus = bonus, fontes = text }) end) then
                    shownBonus[color] = key
                end
            end
        end
    end

    function Combat.refreshAttackCounters()
        FS4.TableAPI.withScanCache(refreshAttackCounters)
    end

    -- Item atacavel (Saco de Pancadas) na mesa de algum jogador: devolve a carta e o dono.
    -- Sala atacavel (Gus) em jogo: o dono e "ROOM"
    local function findItemInPlay(guid)
        if FS4.Rooms.isAttackable(guid) then return FS4.Rooms.getActiveRoomCard(), "ROOM" end
        local card = getObjectFromGUID(guid)
        local owner = FS4.TableAPI.isValid(card) and FS4.CardButtons.findCardOwner(card) or nil
        if FS4.Config.isValidPlayerColor(owner) then return card, owner end
        return nil, nil
    end

    -- Ha uma luta em andamento contra um alvo que continua na mesa?
    local function isFightOngoing()
        if not Combat.isActive() then return false end
        local c = Combat.getCurrent()
        if c.itemGuid then return findItemInPlay(c.itemGuid) ~= nil end
        if c.targetColor then return FS4.PlayerFights.isAlive(c.targetColor) end
        local kind, info = Combat.classifyMonsterSlot(c.slotId)
        return kind == "MONSTRO" and info.guid == c.monsterGuid
    end

    local function warnFightOngoing(color)
        FS4.Notifier.warnPlayer(color, "Combate em andamento", "Termine ou encerre a luta contra " ..
            tostring(Combat.getCurrent().monsterName) .. " antes de atacar outro monstro.")
        return false
    end

    -- Quem ja passou a vez nao declara mais ataques (a troca de Sala e o fim do turno levam alguns segundos)
    local function warnTurnOver(color)
        if FS4.State.data.phase ~= "FIM" then return false end
        FS4.Notifier.warnPlayer(color, "Turno terminando", "A vez ja foi passada: espere o proximo turno para atacar.")
        return true
    end

    -- O jogador atacado morreu ou saiu da mesa: a luta acaba
    function Combat.endIfPlayerGone()
        local c = Combat.getCurrent()
        if not Combat.isActive() or not c.targetColor or FS4.PlayerFights.isAlive(c.targetColor) then return false end
        Combat.endCombat("O jogador atacado morreu ou saiu")
        FS4.Stack.fizzleCombatRolls("O jogador atacado morreu ou saiu")
        return true
    end

    -- O item ou a Sala que estava sendo atacado saiu de jogo: a luta acaba
    function Combat.endIfTargetGone()
        if Combat.endIfPlayerGone() then return true end
        local c = Combat.getCurrent()
        if not Combat.isActive() or not c.itemGuid or findItemInPlay(c.itemGuid) then return false end
        Combat.endCombat(tostring(c.monsterName) .. " saiu de jogo")
        FS4.Stack.fizzleCombatRolls(tostring(c.monsterName) .. " saiu de jogo")
        return true
    end

    function Combat.hasAttackLeft(color)
        local d = FS4.State.data
        return (tonumber(d.attacksRemaining) or 0) > 0 or d.unlimitedTopDeckAttacksThisTurn or d.freeDeckAttacks or FS4.TreasuresExtra.hasUnlimitedAttacks(color)
    end

    -- Modificador de dado de UM monstro neste turno: do jogador, do proprio monstro, de todos e da Sala
    function Combat.getMonsterRollMod(color, guid)
        local d = FS4.State.data
        local mod = (tonumber((d.monsterRollModByColor or {})[color]) or 0)
            + (guid and tonumber((d.monsterRollModByGuid or {})[guid]) or 0)
            + (tonumber(d.monsterRollModAll) or 0)
        mod = mod + FS4.MonstersExtra.getMonstersRollMod(guid)
        if FS4.Rooms and FS4.Rooms.getMonsterRollMod then mod = mod + (tonumber((FS4.Rooms.getMonsterRollMod())) or 0) end
        return mod
    end

    -- Le o HP real do contador (bombas e ajustes manuais tambem mudam a vida do monstro)
    -- Cavaleiro Sem-Cabeca: depois de evitar a morte, +1 dado e -1 ataque ate o fim do turno
    local HEADLESS_GUID = "be90fb"
    local function headlessBuffed(guid)
        return guid == HEADLESS_GUID and FS4.State.data.headlessBuff == true
    end

    function Combat.syncMonsterHP()
        if not Combat.isActive() then return end
        local c = Combat.getCurrent()
        if c.targetColor then c.monsterHP = FS4.TableAPI.getLife(c.targetColor) return end
        local info = Combat.getMonsterInfo(c.slotId)
        if info and info.ocupado and info.guid == c.monsterGuid and tonumber(info.vida) then
            c.monsterHP = tonumber(info.vida)
        end
    end

    -- Ataque de um jogador como a luta usa: contador + bonus
    local function getPlayerAttack(color, isFirstRoll)
        local bonus, sources = Combat.getAttackBonus(color, isFirstRoll)
        return math.max(1, FS4.TableAPI.getAttack(color) + bonus), bonus, sources
    end

    -- Dado que o alvo exige agora. Item atacavel e jogador nao sao monstro: nada que fale de monstros vale para eles
    local function effectiveRollNeeded(c)
        local mod = 0
        if not c.itemGuid and not c.targetColor then
            local guid, hp = c.monsterGuid, tonumber(c.monsterHP) or 2
            mod = Combat.getMonsterRollMod(c.attackerColor, guid) + FS4.TreasuresExtra.getMonsterRollMod()
            if headlessBuffed(guid) then mod = mod + 1 end
            -- Modificadores de dado por HP do monstro (Larry Jr., Mascara da Infamia, Tripinhas)
            if guid == "de2275" and hp <= 2 then mod = mod + 1
            elseif guid == "123428" and hp <= 1 then mod = mod + 2
            elseif guid == "01306f" and hp <= 2 then mod = mod - 1 end
        end
        return math.min(6, math.max(1, (tonumber(c.rollNeeded) or 4) + mod))
    end

    -- Dano que o alvo causa no erro. roll = nil mostra o valor sem os efeitos que dependem do dado
    local function effectiveMonsterAtk(c, roll)
        local atk, guid = tonumber(c.monsterAtk) or 1, c.monsterGuid
        if c.itemGuid then return atk end
        if guid then atk = tonumber(FS4.StarterItems.getSetAttack(guid)) or atk end -- Hemoptise
        if c.targetColor then
            atk = getPlayerAttack(c.targetColor, false)
            return roll and (FS4.TreasuresExtra.modifyCombatDamageDealt(c.targetColor, roll, atk)) or atk
        end
        atk = math.max(0, atk - (headlessBuffed(guid) and 1 or 0))
        if (guid == "8b5bcc" or guid == "cca464") and (tonumber(c.monsterHP) or 2) <= 1 then atk = atk + 1 end
        if (guid == "a546cc" or guid == "e6f216") and roll == 1 then atk = atk * 2 end
        if guid == "bf2184" and roll == 2 then atk = atk + 1 end
        if FS4.Rooms and FS4.Rooms.getMonsterAttackBonus then
            atk = atk + math.max(0, tonumber((FS4.Rooms.getMonsterAttackBonus())) or 0)
        end
        return atk + FS4.TreasuresExtra.getMonsterAttackBonus() + FS4.MonstersExtra.getMonstersAtkMod(guid)
    end

    -- Dado e ataque do alvo como a luta vai usar (barra de combate)
    function Combat.getShownStats(c)
        return effectiveRollNeeded(c), effectiveMonsterAtk(c, nil)
    end

    -- Gasta o ataque do turno e avisa as cartas que reagem a declaracao
    -- guid = monstro atacado; nil se foi um item, uma Sala ou um jogador
    -- fromDeck = o ataque foi ao topo do baralho (com a Chave de ouro, nao gasta)
    local function commitAttack(attackerColor, guid, fromDeck)
        FS4.State.data.phase = "COMBATE"
        if FS4.State.data.activeColor == attackerColor then
            for _, guid in ipairs(FS4.State.data.mustAttackGuids or {}) do
                if guid == Combat.getCurrent().monsterGuid then FS4.State.data.mustAttackGuids = nil break end
            end
            FS4.State.data.attacksDeclaredThisTurn = (FS4.State.data.attacksDeclaredThisTurn or 0) + 1
            if (FS4.State.data.mandatoryAttacksRemaining or 0) > 0 then
                FS4.State.data.mandatoryAttacksRemaining = FS4.State.data.mandatoryAttacksRemaining - 1
            end
            local target = Combat.getCurrent().targetColor
            if target then FS4.PlayerFights.onPlayerAttacked(target) end
            if (FS4.State.data.attacksRemaining or 0) > 0 and not (fromDeck and FS4.State.data.freeDeckAttacks) and (target or not FS4.State.data.unlimitedTopDeckAttacksThisTurn)
               and not FS4.TreasuresExtra.hasUnlimitedAttacks(attackerColor) then
                FS4.State.data.attacksRemaining = FS4.State.data.attacksRemaining - 1
            end
            if FS4.Rooms and FS4.Rooms.onAttackDeclared then FS4.Rooms.onAttackDeclared() end
        end
        if FS4.State.data.peekedAttack == attackerColor then FS4.State.data.peekedAttack = nil end
        if FS4.TreasuresExtra and FS4.TreasuresExtra.onDeclareAttack then
            FS4.TreasuresExtra.onDeclareAttack(attackerColor)
        end
        FS4.Treasures.onAttackDeclared(guid)
        FS4.GroupFights.onAttackDeclared(attackerColor, guid)
    end

    function Combat.startItemAttack(guid, attackerColor)
        if not FS4.Config.isValidPlayerColor(attackerColor) or attackerColor ~= FS4.State.data.activeColor then
            FS4.Notifier.warnPlayer(attackerColor, "Nao e sua vez", "So o jogador da vez pode declarar um ataque.")
            return false
        end
        local _, owner = findItemInPlay(guid)
        local db = FS4.StarterItems.getAttackStats(guid) or FS4.CardsDB and FS4.CardsDB[FS4.CardEngine.ruleGuid(guid)] or nil
        if not owner or not db then
            FS4.Notifier.warnPlayer(attackerColor, "Item fora da mesa", "O item precisa estar na mesa de um jogador para ser atacado.")
            return false
        end
        if warnTurnOver(attackerColor) then return false end
        if isFightOngoing() then return warnFightOngoing(attackerColor) end
        if owesReservedAttack(attackerColor) or FS4.GroupFights.blocksNewAttack(attackerColor) then return false end
        if FS4.GroupFights.owesForcedAttack(attackerColor, guid) or not FS4.Rooms.allowsAttack(attackerColor) then return false end

        local hp = math.max(0, (tonumber(db.vida) or 1) - (tonumber((FS4.State.data.itemDamage or {})[guid]) or 0))
        FS4.State.data.combat = {
            active = true,
            itemGuid = guid,
            itemOwner = owner,
            attackerColor = attackerColor,
            monsterName = db.nome,
            monsterHP = hp,
            rollNeeded = tonumber(db.rolagem) or 4,
            monsterAtk = tonumber(db.ataque) or 1,
            monsterSouls = 0
        }
        FS4.Rooms.payAttackTax(attackerColor)
        commitAttack(attackerColor)
        FS4.Notifier.notify({
            category = "MONSTRO",
            title = FS4.Config.getPlayerLabel(attackerColor) .. " declarou ataque em " .. tostring(db.nome) .. " (" .. tostring(db.rolagem) .. "+)",
            reason = "Motivo: " .. (owner == "ROOM" and "Sala que pode ser atacada" or "Item de " .. FS4.Config.getPlayerLabel(owner) .. " que pode ser atacado") .. " | HP: " .. tostring(hp) ..
                     " | ATK: " .. tostring(db.ataque) .. ". Clique em 'Rolar Ataque' quando estiver pronto.",
            color = attackerColor
        })
        if owner == "ROOM" then FS4.Rooms.onRoomAttacked(db.nome) end
        if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
        return true
    end

    -- Atacar outro jogador (11e_player_fights.lua diz quem pode ser atacado e com que dado)
    function Combat.startPlayerAttack(targetColor, attackerColor)
        if not FS4.Config.isValidPlayerColor(attackerColor) or attackerColor ~= FS4.State.data.activeColor then
            FS4.Notifier.warnPlayer(attackerColor, "Nao e sua vez", "So o jogador da vez pode declarar um ataque.")
            return false
        end
        if warnTurnOver(attackerColor) then return false end
        if isFightOngoing() then return warnFightOngoing(attackerColor) end
        local roll = FS4.PlayerFights.getRoll(attackerColor, targetColor)
        if not roll then
            FS4.Notifier.warnPlayer(attackerColor, "Nao pode atacar este jogador", "Nenhuma carta em jogo permite, ou um dos dois esta morto.")
            return false
        end
        if not FS4.PlayerFights.hasAttackLeft(attackerColor) then
            FS4.Notifier.warnPlayer(attackerColor, "Sem ataques", "Voce ja usou os ataques deste turno.")
            return false
        end
        if owesReservedAttack(attackerColor, targetColor) or FS4.GroupFights.blocksNewAttack(attackerColor) then return false end
        if not FS4.PlayerFights.isOwed(targetColor) and FS4.GroupFights.owesForcedAttack(attackerColor) then return false end
        if not FS4.Rooms.allowsAttack(attackerColor) then return false end

        local name = FS4.Config.getPlayerLabel(targetColor)
        local c = {
            active = true,
            targetColor = targetColor,
            attackerColor = attackerColor,
            monsterName = name,
            monsterHP = FS4.TableAPI.getLife(targetColor),
            rollNeeded = roll,
            monsterSouls = 0
        }
        FS4.State.data.combat = c
        FS4.Rooms.payAttackTax(attackerColor)
        commitAttack(attackerColor)
        FS4.Notifier.notify({
            category = "MONSTRO",
            title = FS4.Config.getPlayerLabel(attackerColor) .. " declarou ataque em " .. name .. " (" .. tostring(roll) .. "+)",
            reason = "Motivo: Uma carta em jogo permite atacar jogadores | Vida: " .. tostring(c.monsterHP) .. " | ATK: " .. tostring(effectiveMonsterAtk(c)) ..
                     ". Clique em 'Rolar Ataque' quando estiver pronto.",
            color = attackerColor
        })
        if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
        return true
    end

    -- Item atacavel sem HP: destruido, e a recompensa sai em onCardDestroyed. killer = quem deu o golpe final
    local function handleItemDefeated(c, killer)
        Combat.endCombat(tostring(c.monsterName) .. " derrotado", true)
        if FS4.Stack and FS4.Stack.fizzleCombatRolls then
            FS4.Stack.fizzleCombatRolls(tostring(c.monsterName) .. " foi destruido em combate")
        end
        local card, owner = findItemInPlay(c.itemGuid)
        if not card then return end
        if owner == "ROOM" then return FS4.Rooms.onRoomKilled(c.itemGuid, killer) end
        if FS4.StarterItems.onDefeated(c, owner) then return end
        if (FS4.State.data.eternalItemsThisTurn or {})[owner] then return end -- Eterno nao morre
        FS4.TableAPI.discardCard(card, "TREASURE", false)
        FS4.CardEngine.onCardDestroyed(c.itemGuid, owner, c.monsterName)
        FS4.Notifier.notify({
            category = "MORTE",
            title = tostring(c.monsterName) .. " DESTRUIDO!",
            reason = "Motivo: " .. FS4.Config.getPlayerLabel(c.attackerColor) .. " derrotou o item de " .. FS4.Config.getPlayerLabel(owner) .. ".",
            color = c.attackerColor
        })
        if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
    end

    -- Aplica dano ao alvo da luta. Devolve o mesmo formato do contador de monstro, ou nil
    local function damageTarget(c, dmg)
        if c.itemGuid then
            local before = tonumber(c.monsterHP) or 1
            local after = math.max(0, before - dmg)
            local d = FS4.State.data
            d.itemDamage = d.itemDamage or {}
            d.itemDamage[c.itemGuid] = (tonumber(d.itemDamage[c.itemGuid]) or 0) + before - after
            return { ok = true, vidaAntes = before, vidaDepois = after, morreu = after <= 0 }
        end
        local slot = FS4.Config.MONSTER_SLOTS[c.slotId]
        local counter = slot and getObjectFromGUID(slot.counterGuid) or nil
        if not FS4.TableAPI.isValid(counter) then return nil end
        local ok, res = pcall(function()
            return counter.call("FS4_causarDanoMonstro", { dano = dmg, atacante = c.attackerColor })
        end)
        return ok and type(res) == "table" and res.ok and res or nil
    end

    -- ------------------------------------------------------------------------
    -- DANO EM MONSTRO: toda fonte (ataque, bomba, area, clique direito) passa por aqui
    -- hit e so dados, para poder esperar na Pilha a rolagem de O Duque das Moscas:
    --   slotId, amount (99 = efeito que mata: nao e dano), color, source, name
    --   triggers = o monstro reage a este dano; inFight = e golpe da luta (recompensa de quem ataca)
    --   silent = sem aviso proprio (dano em area avisa uma vez so); combat = { roll, needed, note } quando vem do ataque
    -- Devolve o resultado do contador, ou { pending = true } se o dano ficou esperando a rolagem
    -- ------------------------------------------------------------------------
    local KILL = 99
    -- "Ao sofrer dano DE COMBATE": bombas e outros efeitos nao disparam (Mordizita, Luxuria)
    local COMBAT_DAMAGE_ONLY = { ["0b8284"] = true, ["f4bb15"] = true }

    local function fightingThis(hit, guid)
        local c = Combat.getCurrent()
        return Combat.isActive() and c.slotId == hit.slotId and c.monsterGuid == guid
    end

    -- O jogador ativo rola por uma habilidade do monstro; monsterRoll e resolvido em onMonsterAbilityRoll
    local function askMonsterRoll(name, reason, monsterRoll)
        local roller = FS4.State.data.activeColor
        FS4.Stack.push({
            type = "ROLAGEM",
            ownerColor = roller,
            title = name .. " (d6)",
            details = "Motivo: " .. reason,
            rollBase = math.random(1, 6),
            rollMod = 0,
            rollSource = "MONSTER_ABILITY",
            monsterRoll = monsterRoll
        })
    end

    -- "Jogador atacante" e o jogador ativo da luta, mesmo quando quem feriu so ataca junto.
    -- A Cabeca do Keeper fala de quem causou o dano
    local HURTS_THE_DEALER = { ["545a98"] = true }

    local function afterCombatHit(hit, res)
        local c = Combat.getCurrent()
        local color, k = hit.color, hit.combat
        c.monsterHP = res.vidaDepois
        FS4.Notifier.notify({
            category = "MONSTRO",
            title = "ACERTO (" .. tostring(k.roll) .. " vs " .. tostring(k.needed) .. "+) • -" .. tostring(hit.amount) .. " HP",
            reason = "Motivo: " .. FS4.Config.getPlayerLabel(color) .. " acertou " .. tostring(c.monsterName) .. k.note ..
                     " (HP: " .. tostring(res.vidaAntes) .. " -> " .. tostring(res.vidaDepois) .. ").",
            color = color
        })
        if not c.itemGuid and FS4.Rooms and FS4.Rooms.onMonsterDamaged then FS4.Rooms.onMonsterDamaged(color) end

        if c.itemGuid then
            if res.morreu then
                handleItemDefeated(c, color)
            elseif FS4.HUD and FS4.HUD.refreshAll then
                FS4.HUD.refreshAll()
            end
        elseif res.morreu then
            if Combat.handleMonsterDefeated(c, res.guid, res.stats, color) ~= false then
                FS4.MonstersExtra.onKilledByAttackRoll(res.guid, k.roll)
            end
        else
            -- Dispara efeitos do monstro ao sofrer dano de combate (ex: Mordizita / Parabite: -1 na proxima rolagem!)
            if FS4.CardEngine and FS4.CardEngine.onMonsterCombatDamaged then
                FS4.CardEngine.onMonsterCombatDamaged(res.guid, c.monsterName, HURTS_THE_DEALER[res.guid] and color or c.attackerColor)
            end
            if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
        end
        FS4.TreasuresExtra.onCombatDamageDealt(color, c.slotId, nil, k.roll)
    end

    local function afterEffectHit(hit, res)
        local shown = hit.amount
        if not hit.silent then
            FS4.Notifier.notify({
                category = "MONSTRO",
                title = tostring(hit.source) .. ": -" .. tostring(shown) .. " HP em " .. tostring(hit.name),
                reason = "Motivo: Dano de " .. tostring(hit.source) .. " (HP: " .. tostring(res.vidaAntes) .. " -> " .. tostring(res.vidaDepois) .. ").",
                color = hit.color
            })
        end
        if fightingThis(hit, res.guid) then Combat.getCurrent().monsterHP = res.vidaDepois end
        if res.morreu then
            local c = hit.inFight and fightingThis(hit, res.guid) and Combat.getCurrent() or nil
            Combat.handleMonsterDefeated({ slotId = hit.slotId, attackerColor = c and c.attackerColor or hit.color, monsterGuid = res.guid, monsterName = c and c.monsterName or hit.name }, res.guid, res.stats, hit.color)
        elseif hit.triggers and hit.amount > 0 and not COMBAT_DAMAGE_ONLY[res.guid] then
            FS4.CardEngine.onMonsterCombatDamaged(res.guid, hit.name, hit.color)
        end
        if FS4.HUD and FS4.HUD.refreshCombat then FS4.HUD.refreshCombat() end
    end

    local function applyHit(hit)
        if not hit.itemGuid and hit.amount > 0 and hit.amount < KILL then
            local info = Combat.getMonsterInfo(hit.slotId)
            if info and info.guid and FS4.StarterItems.preventsNext("preventNextMonster", info.guid, getMonsterDisplayName(info), hit.amount, hit.source or FS4.Config.getPlayerLabel(hit.color)) then return { prevented = true } end
            if info and info.guid then
                hit.amount = FS4.Treasures.monsterDamage(info.guid, hit.amount, getMonsterDisplayName(info))
                if hit.amount <= 0 then return { prevented = true } end
            end
        end
        local res = damageTarget(hit.itemGuid and Combat.getCurrent() or { slotId = hit.slotId, attackerColor = hit.color }, hit.amount)
        if not res then return nil end
        FS4.Treasures.onDamageDealt(hit.combat and hit.color or FS4.PlayerFights.getCredit(hit.color, hit.source, "dealDamage"), hit.amount)
        if hit.combat then afterCombatHit(hit, res) else afterEffectHit(hit, res) end
        FS4.MonstersExtra.onDamaged(hit.slotId, res, askMonsterRoll)
        return res
    end

    function Combat.hitMonster(hit)
        if not hit.itemGuid and (tonumber(hit.amount) or 0) > 0 and hit.amount < KILL then
            local info = Combat.getMonsterInfo(hit.slotId)
            if info and info.ocupado and FS4.GroupFights.askScourge(hit, info, getMonsterDisplayName(info)) then return { pending = true } end
            if info and info.ocupado and FS4.MonstersExtra.rollsToPreventDamage(info.guid) and FS4.Config.isValidPlayerColor(FS4.State.data.activeColor) then
                askMonsterRoll(getMonsterDisplayName(info), "Ia sofrer " .. tostring(hit.amount) .. " de dano: com 1, o dano e prevenido.",
                    { kind = "preventOn1", slotId = hit.slotId, guid = info.guid, hit = hit })
                return { pending = true }
            end
        end
        return applyHit(hit)
    end

    -- O monstro continua vivo no slot e, se o dano e da luta, ela continua? Devolve os dados dele
    local function stillThere(slotId, guid, hit)
        local info = Combat.getMonsterInfo(slotId)
        local alive = info and info.ocupado and info.guid == guid and (tonumber(info.vida) or 0) > 0
        if not alive or (hit and hit.combat and not fightingThis(hit, guid)) then return nil end
        return info
    end

    -- Dano que esperou a votacao de O Acoite
    function Combat.applyDelayedHit(hit, guid)
        if stillThere(hit.slotId, guid, hit) then return applyHit(hit) end
    end

    function Combat.onMonsterAbilityRoll(mr, finalVal)
        local info = stillThere(mr.slotId, mr.guid, mr.hit)
        if not info then return end
        local name = getMonsterDisplayName(info)
        if mr.kind == "preventOn1" then
            if finalVal ~= 1 then return applyHit(mr.hit) end
            FS4.Notifier.notify({
                category = "MONSTRO",
                title = name .. " (1): preveniu " .. tostring(mr.hit.amount) .. " de dano!",
                reason = "Motivo: O jogador ativo rolou 1.",
                color = FS4.State.data.activeColor
            })
        elseif mr.kind == "globin" then
            if finalVal <= 4 then
                applyHit({ slotId = mr.slotId, amount = 1, color = FS4.State.data.activeColor, source = name .. " (" .. tostring(finalVal) .. ")", name = name })
            else
                Combat.healMonster(mr.slotId, 2, name .. " (" .. tostring(finalVal) .. ")")
            end
        end
    end

    -- Cura parcial, sem passar da vida maxima
    function Combat.healMonster(slotId, amount, source)
        local info = Combat.getMonsterInfo(slotId)
        if not info or (tonumber(info.vida) or 0) <= 0 then return false end -- ja morreu
        local counter = getObjectFromGUID(FS4.Config.MONSTER_SLOTS[slotId].counterGuid)
        if not FS4.TableAPI.isValid(counter) then return false end
        local ok, res = pcall(function() return counter.call("FS4_curarMonstro", { quanto = amount }) end)
        if not ok or type(res) ~= "table" or not res.curado then return false end
        Combat.syncMonsterHP()
        FS4.Notifier.notify({
            category = "MONSTRO",
            title = source .. ": curou " .. tostring(res.para - res.de) .. " de vida",
            reason = "Motivo: " .. source .. " (HP: " .. tostring(res.de) .. " -> " .. tostring(res.para) .. ").",
            color = FS4.State.data.activeColor
        })
        if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
        return true
    end

    -- topDeckTurn: turno em que o ataque ao topo do baralho foi declarado (nil = ataque direto ao slot)
    -- answered: a janela sobre este ataque ja foi respondida (Intervencao Divina, Sobra de Olho da Mamae)
    function Combat.startAttack(slotId, attackerColor, topDeckTurn, answered)
        if not FS4.Config.isValidPlayerColor(attackerColor) then
            FS4.Notifier.warnPlayer(attackerColor, "Cor invalida", "Sente em uma cor de jogador para atacar.")
            return false
        end

        local kind, info, monsterName = Combat.classifyMonsterSlot(slotId)
        if kind == "VAZIO" then
            FS4.Notifier.warnPlayer(attackerColor, "Slot " .. tostring(slotId) .. " vazio", "Revele um monstro neste slot primeiro.")
            return false
        end
        if kind == "MALDICAO" then
            return Combat.openCurseTargetPicker(slotId, attackerColor)
        end
        if kind == "EVENTO" then
            return Combat.resolveEventSlot(slotId, attackerColor)
        end

        -- O monstro do topo chegou depois de a vez passar: fica no slot, sem luta
        if topDeckTurn and topDeckTurn ~= FS4.State.data.turnNumber then return false end
        if warnTurnOver(attackerColor) then return false end
        if isFightOngoing() then return warnFightOngoing(attackerColor) end
        if not topDeckTurn and (owesReservedAttack(attackerColor) or FS4.GroupFights.blocksNewAttack(attackerColor)) then return false end
        if FS4.MonstersExtra and not FS4.MonstersExtra.canBeAttacked(info.guid) then
            -- Livro de regras: revelado por um ataque ao topo, ele fica no slot e o ataque (ja declarado) e cancelado
            if topDeckTurn then Combat.cancelDeckAttack(attackerColor, info.guid) end
            FS4.Notifier.warnPlayer(attackerColor, tostring(monsterName) .. " nao pode ser atacado",
                topDeckTurn and "O ataque ao topo do baralho foi cancelado." or "Escolha outro monstro ou o topo do baralho.")
            return false
        end
        if topDeckTurn then
            if not answered and FS4.Rooms.offerCancelDeckAttack(attackerColor, slotId, info.guid, monsterName, topDeckTurn) then return false end
        else
            if not answered and FS4.GroupFights.owesForcedAttack(attackerColor, info.guid) then return false end
            if not FS4.Rooms.allowsAttack(attackerColor) then return false end
            if not answered and FS4.GroupFights.offerRedirect(attackerColor, slotId, info.guid, monsterName) then return false end
        end

        local stats = info.stats
        local vidaAtual = tonumber(info.vida) or tonumber(stats.vida) or 1
        local rollNeeded = tonumber(stats.rolagem) or 4
        -- O banco revisado manda: a tabela do script base nao tem o ATK 0 de alguns monstros
        local cardDb = info.guid and FS4.CardsDB and FS4.CardsDB[info.guid] or nil
        local dbAtk = cardDb and tonumber(cardDb.ataque) or nil
        if stats.especial then dbAtk = nil end -- Cavaleiros/A Fera: o ATK depende da face
        local monsterAtk = dbAtk or tonumber(stats.ataque) or 1
        local monsterSouls = tonumber(stats.almas) or 0

        FS4.State.data.combat = {
            active = true,
            slotId = slotId,
            attackerColor = attackerColor,
            monsterGuid = info.guid,
            monsterName = monsterName,
            monsterHP = vidaAtual,
            rollNeeded = rollNeeded,
            monsterAtk = monsterAtk,
            monsterSouls = monsterSouls
        }
        if not topDeckTurn then FS4.Rooms.payAttackTax(attackerColor) end -- no topo, ja pagou ao declarar
        commitAttack(attackerColor, info.guid, topDeckTurn ~= nil)
        if FS4.MonstersExtra and FS4.MonstersExtra.onDeclareAttack and info and info.guid then
            FS4.MonstersExtra.onDeclareAttack(info.guid, attackerColor)
        end
        if Combat.isActive() then FS4.GroupFights.onMonsterAttacked(info.guid, attackerColor) end

        local attackerLabel = FS4.Config.getPlayerLabel(attackerColor)
        FS4.Notifier.notify({
            category = "MONSTRO",
            title = attackerLabel .. " declarou ataque em " .. monsterName .. " (" .. tostring(rollNeeded) .. "+)",
            reason = "Motivo: Intencao de ataque declarada no Slot " .. tostring(slotId) ..
                     " | HP: " .. tostring(vidaAtual) ..
                     " | Rolagem: " .. tostring(rollNeeded) .. "+" ..
                     " | ATK: " .. tostring(monsterAtk) ..
                     (monsterSouls > 0 and (" | Almas: " .. tostring(monsterSouls)) or "") ..
                     ". Clique em 'Rolar Ataque' ou use o Lancador de Dados quando estiver pronto.",
            color = attackerColor
        })

        if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
        -- Triggers ao declarar ataque no monstro (ex: Orgulho: escolhe jogador para descartar 2 loots)
        local mDb = info.guid and FS4.CardsDB and FS4.CardsDB[info.guid] or nil
        if mDb and type(mDb.efeitos) == "table" and FS4.CardEngine and FS4.CardEngine.runEffectDef then
            for _, ef in ipairs(mDb.efeitos) do
                if ef.trigger == "onAttackDeclared" then
                    FS4.CardEngine.runEffectDef(ef, attackerColor, monsterName)
                end
            end
        end
        return true
    end

    -- Ataque ao topo cancelado depois de declarado: conta como feito, e o monstro fica no slot
    function Combat.cancelDeckAttack(attackerColor, monsterGuid)
        commitAttack(attackerColor, monsterGuid, true)
        FS4.State.data.phase = "ACAO"
        if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
    end

    -- declaredTurn: turno em que o jogador abriu a escolha do slot (nil = agora)
    function Combat.attackTopDeck(attackerColor, coverSlotId, declaredTurn)
        if not FS4.Config.isValidPlayerColor(attackerColor) then
            FS4.Notifier.warnPlayer(attackerColor, "Cor invalida", "Sente em uma cor de jogador para atacar.")
            return false
        end

        local turn = FS4.State.data.turnNumber
        if declaredTurn and declaredTurn ~= turn then
            FS4.Notifier.warnPlayer(attackerColor, "Ataque cancelado", "O turno em que voce atacou o topo ja acabou.")
            return false
        end
        if warnTurnOver(attackerColor) then return false end
        if isFightOngoing() then return warnFightOngoing(attackerColor) end
        if FS4.GroupFights.blocksNewAttack(attackerColor) then return false end
        if owesReservedAttack(attackerColor, "DECK") then return false end
        if (tonumber(FS4.State.data.mustAttackDeck) or 0) == 0 and FS4.GroupFights.owesForcedAttack(attackerColor) then return false end

        if not FS4.Rooms.allowsAttack(attackerColor) then return false end

        -- Usa um slot aberto e vazio; se todos estiverem ocupados, o jogador escolhe qual cobrir
        local targetSlot = nil
        local options = {}
        local fighting = Combat.isActive() and Combat.getCurrent().slotId or nil
        for i = 1, activeSlotCount() do
            local slot = FS4.Config.MONSTER_SLOTS[i]
            local existing = FS4.TableAPI.getTopCardAt(slot.pos, FS4.Config.SLOT_RADIUS)
            if i == coverSlotId then
                targetSlot = slot
                break
            elseif not coverSlotId and not FS4.TableAPI.isValid(existing) then
                targetSlot = slot
                break
            elseif i ~= fighting then
                local _, _, name = Combat.classifyMonsterSlot(i)
                table.insert(options, { label = "Slot " .. tostring(i) .. ": cobrir " .. tostring(name or "carta"), kind = "attackTopCoverSlot", slotId = i, turn = turn })
            end
        end
        if not targetSlot then
            if #options == 0 then
                FS4.Notifier.warnPlayer(attackerColor, "Sem slot livre", "Termine o combate atual antes de atacar o topo.")
                return false
            end
            if #options > 1 then
                return FS4.CardEngine.openChoiceModal(attackerColor, "Atacar o Topo", options)
            end
            targetSlot = FS4.Config.MONSTER_SLOTS[options[1].slotId]
        end

        local counter = getObjectFromGUID(targetSlot.counterGuid)
        if FS4.TableAPI.isValid(counter) then
            pcall(function() counter.call("activateZone") end)
        end

        FS4.Rooms.payAttackTax(attackerColor)
        FS4.State.data.peekedAttack = nil
        FS4.State.data.deckAttackedThisTurn = true
        local attackerLabel = FS4.Config.getPlayerLabel(attackerColor)
        FS4.TableAPI.drawTopToPosition("MONSTER", targetSlot.pos, { 0, 180, 0 }, function(card)
            if not FS4.TableAPI.isValid(card) then return end
            -- Atacar o baralho cumpre a obrigacao, seja qual for a carta revelada
            local owed = tonumber(FS4.State.data.mustAttackDeck) or 0
            if owed > 0 and FS4.State.data.turnNumber == turn then FS4.State.data.mustAttackDeck = owed - 1 end

            FS4.Notifier.notify({
                category = "MONSTRO",
                title = attackerLabel .. " revelou do Topo de Monstros (Slot " .. tostring(targetSlot.id) .. ")",
                reason = "Motivo: Carta revelada do topo do baralho de Monstros no Slot " .. tostring(targetSlot.id) .. ".",
                color = attackerColor
            })

            Wait.time(function()
                Combat.startAttack(targetSlot.id, attackerColor, turn)
            end, 1.15)
        end)

        return true
    end

    -- ------------------------------------------------------------------------
    -- JOGADORES QUE ATACAM JUNTO (Gus, Irmas Vis, Ultra Greed, Rivalidade): depois de cada jogada de ataque do jogador ativo, cada um deles
    -- faz a sua, na ordem de turno. Ficam na propria luta (c.helpers), entao somem com ela e vao no save.
    -- ------------------------------------------------------------------------
    local function isAlive(color) return FS4.TableAPI.getLife(color) > 0 end

    -- Os outros jogadores, a partir da esquerda de quem ataca
    local function playersAfter(color)
        local players, start, list = FS4.State.data.activePlayers or {}, 0, {}
        for i, c in ipairs(players) do if c == color then start = i end end
        for i = 1, #players do
            local c = players[(start + i - 1) % #players + 1]
            if c ~= color then table.insert(list, c) end
        end
        return list
    end

    Combat.playersAfter = playersAfter

    -- source = a carta que manda atacar junto. Duas cartas no mesmo jogador sao duas jogadas por rodada
    function Combat.addHelper(color, source)
        local c = Combat.getCurrent()
        -- O proprio jogador atacado nao se ataca
        if not Combat.isActive() or color == c.attackerColor or color == c.targetColor then return false end
        local key = color .. ":" .. tostring(source)
        c.helpers, c.helperSources = c.helpers or {}, c.helperSources or {}
        if c.helperSources[key] then return false end
        c.helperSources[key] = true
        table.insert(c.helpers, color)
        return true
    end

    -- Cada jogador que nao ataca rola: minRoll ou mais = ataca junto ate a luta acabar
    function Combat.askHelpers(name, minRoll)
        local list = playersAfter(Combat.getCurrent().attackerColor)
        for i = #list, 1, -1 do -- a Pilha resolve de cima para baixo: o primeiro na ordem de turno fica no topo
            if isAlive(list[i]) then
                FS4.Stack.push({
                    type = "ROLAGEM",
                    ownerColor = list[i],
                    title = name .. " (d6)",
                    details = "Motivo: " .. FS4.Config.getPlayerLabel(list[i]) .. " rola: com " .. tostring(minRoll) .. " ou mais, deve atacar junto.",
                    rollBase = math.random(1, 6),
                    rollMod = 0,
                    rollSource = "CARD_ROLL",
                    rollTable = {
                        { min = 1, max = minRoll - 1, kind = "reminder", desc = "Nao ataca junto." },
                        { min = minRoll, max = 6, kind = "joinAttack" }
                    },
                    cardName = name,
                    fightRoll = "join"
                })
            end
        end
    end

    local pushAttackRoll

    -- Rola o ataque do proximo da fila. false = ninguem mais nesta rodada
    local function nextHelperRoll()
        local c = Combat.getCurrent()
        if FS4.GroupFights.isVoting() then return false end
        for _, it in ipairs(FS4.Stack.getItems()) do if it.monsterRoll or it.fightRoll then return false end end
        while c.helperQueue and c.helperQueue[1] do
            local color = table.remove(c.helperQueue, 1)
            if isAlive(color) then
                pushAttackRoll(c, color, true)
                return true
            end
        end
        return false
    end

    -- O dano da jogada anterior ficou esperando (dado do Duque das Moscas, votacao de O Acoite) e ja se resolveu
    function Combat.continueHelpers()
        if Combat.isActive() then nextHelperRoll() end
    end

    -- ------------------------------------------------------------------------
    -- ROLAR DADO DE ATAQUE (EMPURRA DIRETO PARA A PILHA COM PASSIVOS/PENALIDADES)
    -- ------------------------------------------------------------------------
    function Combat.rollAttackDie(clickedByColor)
        if not Combat.isActive() then
            FS4.Notifier.warnPlayer(clickedByColor, "Sem combate ativo", "Clique em 'Atacar' abaixo de um Monstro primeiro.")
            return false
        end

        if Combat.endIfTargetGone() then return false end
        if FS4.GroupFights.blocksAttackRoll(clickedByColor) or not Combat.isActive() then return false end

        local c = Combat.getCurrent()
        local rollerColor = c.attackerColor or clickedByColor

        local top = FS4.Stack.peek()
        if top and top.type == "ROLAGEM" and FS4.Stack.count() == 1 and FS4.Stack.isAutoResolving() then
            FS4.Stack.resolveTop(rollerColor)
            Wait.time(function()
                if Combat.isActive() then
                    Combat.rollAttackDie(rollerColor)
                end
            end, 0.15)
            return true
        end

        -- Uma rolagem de ataque por vez: o clique duplo colocava dois ataques na Pilha
        for _, it in ipairs(FS4.Stack.getItems()) do
            if it.fightRoll then
                FS4.Notifier.warnPlayer(clickedByColor, "Outros jogadores rolando", "Resolva a rolagem de " .. FS4.Config.getPlayerLabel(it.ownerColor) .. " antes de atacar de novo.")
                return false
            elseif it.rollSource == "COMBATE" then
                FS4.Notifier.warnPlayer(clickedByColor, "Ataque ja rolado", "Resolva a rolagem que esta na Pilha antes de rolar de novo.")
                return false
            elseif it.monsterRoll then
                FS4.Notifier.warnPlayer(clickedByColor, "Habilidade do monstro na Pilha", "Resolva a rolagem de " .. tostring(it.title) .. " antes de atacar de novo.")
                return false
            end
        end

        if nextHelperRoll() then return true end
        pushAttackRoll(c, rollerColor, false)
        return true
    end

    pushAttackRoll = function(c, rollerColor, isHelper)
        local d6 = math.random(1, 6)
        local passiveBonus, bonusSources = 0, {}
        if FS4.CardEngine and FS4.CardEngine.getCombatRollBonus then
            passiveBonus, bonusSources = FS4.CardEngine.getCombatRollBonus(rollerColor)
        end
        if FS4.Rooms and FS4.Rooms.getCombatRollBonus then
            local rBonus, rName = FS4.Rooms.getCombatRollBonus()
            if rBonus > 0 and rName then
                passiveBonus = passiveBonus + rBonus
                table.insert(bonusSources, "Sala " .. rName .. " (+" .. tostring(rBonus) .. ")")
            end
        end

        for _, b in ipairs(FS4.TreasuresExtra.getAttackRollBonuses(rollerColor)) do
            passiveBonus = passiveBonus + b[1]
            table.insert(bonusSources, b[2] .. " (+" .. tostring(b[1]) .. ")")
        end

        -- Aplica penalidade acumulada na proxima rolagem (ex: Mordizita / Parabite: -1 por dano de combate!)
        local penalty = isHelper and 0 or tonumber(FS4.State.data.nextAttackRollPenalty) or 0
        if penalty > 0 then
            passiveBonus = passiveBonus - penalty
            table.insert(bonusSources, "Penalidade de monstro (-" .. tostring(penalty) .. ")")
            FS4.State.data.nextAttackRollPenalty = 0
        end

        local tempRollBonus = (FS4.State.data.tempRollBonusByColor and tonumber(FS4.State.data.tempRollBonusByColor[rollerColor])) or 0
        if tempRollBonus ~= 0 then
            passiveBonus = passiveBonus + tempRollBonus
            table.insert(bonusSources, "Bonus temporario (" .. (tempRollBonus > 0 and "+" or "") .. tostring(tempRollBonus) .. ")")
        end

        Combat.syncMonsterHP()
        local rollNeeded = effectiveRollNeeded(c)
        local bonusNote = (#bonusSources > 0) and (" | Modificadores: " .. table.concat(bonusSources, ", ")) or ""

        FS4.Stack.push({
            type = "ROLAGEM",
            ownerColor = rollerColor,
            title = "Ataque (" .. tostring(rollNeeded) .. "+)",
            details = "Motivo: Rolagem de ataque de " .. FS4.Config.getPlayerLabel(rollerColor) ..
                      " contra " .. tostring(c.monsterName) ..
                      " (d6 = " .. tostring(d6) .. ", precisa " .. tostring(rollNeeded) .. "+)" ..
                      bonusNote .. ". Aplique +1/-1/Rerolar ou Pause para responder.",
            rollBase = d6,
            rollMod = passiveBonus,
            rollSource = "COMBATE",
            combatSlotId = c.slotId,
            fightRoll = isHelper and "helper" or nil
        })
    end

    -- ------------------------------------------------------------------------
    -- RESOLUCAO DA ROLAGEM DE COMBATE QUANDO SAI DO TOPO DA PILHA
    -- ------------------------------------------------------------------------
    local resolveAttackRoll

    function Combat.onRollResolved(stackItem, finalVal)
        if not Combat.isActive() then return end
        local c = Combat.getCurrent()
        local isAttackRoll = (stackItem.rollSource == "COMBATE")
            or (stackItem.combatSlotId ~= nil)
            or (stackItem.ownerColor == c.attackerColor and stackItem.rollSource == "JOGADOR")
        if not isAttackRoll then
            if stackItem.monsterRoll then Combat.continueHelpers() end
            return
        end
        if Combat.endIfTargetGone() then return end

        local isHelper = stackItem.fightRoll == "helper"
        -- Quem morreu com a rolagem na Pilha nao ataca mais
        if not isHelper or isAlive(stackItem.ownerColor) then
            resolveAttackRoll(c, stackItem, finalVal, isHelper and stackItem.ownerColor or c.attackerColor, isHelper)
        end
        if not Combat.isActive() or Combat.getCurrent() ~= c then return end
        if not isHelper and c.helpers then
            c.helperQueue = {}
            for _, h in ipairs(playersAfter(c.attackerColor)) do
                for _, joined in ipairs(c.helpers) do if joined == h then table.insert(c.helperQueue, h) end end
            end
        end
        nextHelperRoll()
    end

    -- O ataque acertou o jogador atacado. Quem morre encerra a luta em openDeathAssistant
    local function hitPlayer(c, dealer, amount, roll, needed, note)
        local victim, who = c.targetColor, FS4.Config.getPlayerLabel(dealer)
        local dmg, immuneBy = FS4.TreasuresExtra.modifyCombatDamageTaken(victim, roll, amount)
        if dmg > 0 then dmg = FS4.CardEngine.consumeDamagePrevention(victim, dmg, who) end
        local counter = FS4.TableAPI.getPlayerCounter(victim, "Vida")
        local res = nil
        if dmg > 0 and FS4.TableAPI.isValid(counter) then
            local ok, r = pcall(FS4.PlayerFights.withKiller, dealer, function() return counter.call("FS4_causarDanoJogador", { dano = dmg }) end)
            if ok and type(r) == "table" and r.ok then res = r end
        end
        if not res then
            FS4.Notifier.notify({
                category = "TRIGGER",
                title = "ACERTO (" .. tostring(roll) .. " vs " .. tostring(needed) .. "+) • sem dano em " .. c.monsterName,
                reason = "Motivo: " .. (immuneBy and (immuneBy .. " evita o dano de combate em rolagens de " .. tostring(roll)) or "O dano foi prevenido") .. ".",
                color = victim
            })
            if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
            return
        end
        c.monsterHP = FS4.TableAPI.getLife(victim)
        FS4.Notifier.notify({
            category = "MORTE",
            title = "ACERTO (" .. tostring(roll) .. " vs " .. tostring(needed) .. "+) • " .. c.monsterName .. " -" .. tostring(dmg) .. " Vida",
            reason = "Motivo: " .. who .. " acertou " .. c.monsterName .. note .. " (Vida: " .. tostring(res.vidaAntes) .. " -> " .. tostring(c.monsterHP) .. ").",
            color = dealer
        })
        FS4.CardEngine.onPlayerTookDamage(victim, dmg)
        FS4.Treasures.onDamageDealt(dealer, dmg)
        FS4.TreasuresExtra.onCombatDamageDealt(dealer, nil, victim, roll)
        if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
    end

    -- attackerColor = quem fez ESTA jogada (o jogador ativo ou alguem que ataca junto)
    resolveAttackRoll = function(c, stackItem, finalVal, attackerColor, isHelper)
        -- "Jogada de ataque do turno" e a do jogador ativo; a de quem ataca junto nao entra na conta
        if not isHelper then FS4.State.data.attackRollsThisTurn = (tonumber(FS4.State.data.attackRollsThisTurn) or 0) + 1 end
        Combat.syncMonsterHP()
        local isFirstRollOfTurn = not isHelper and FS4.State.data.attackRollsThisTurn == 1

        local attackerLabel = FS4.Config.getPlayerLabel(attackerColor)
        local mGuid = c.monsterGuid

        -- Eutanasia resolve antes do dano: se o monstro morre, o dano desta rolagem some com a luta
        local targetDied = false
        if not isHelper and FS4.TreasuresExtra.isEuthanasiaKill(c, finalVal) then
            FS4.Notifier.notify({
                category = "TRIGGER",
                title = "Eutanasia: " .. tostring(finalVal) .. " duas vezes seguidas!",
                reason = "Motivo: " .. attackerLabel .. " repetiu o resultado e mata " .. tostring(c.monsterName) .. ".",
                color = attackerColor
            })
            local res = damageTarget(c, 99)
            if res and res.morreu then
                targetDied = Combat.handleMonsterDefeated(c, res.guid, res.stats) ~= false
            end
        end

        local rollNeeded = effectiveRollNeeded(c)
        -- Resolvem antes do dano, mas nao mudam a propria rolagem (Anel de Moscas, Larvao, Pernas Longas)
        if not isHelper then FS4.MonstersExtra.onAttackRoll(c, finalVal) end

        -- Todos dizem "jogador atacante": a jogada de quem so ataca junto nao dispara (livro de regras)
        -- Triggers especiais de rolagem de ataque em monstros (Satan!, Mao da Mamae, Enxame de Moscas, Steven, Cerebro, Ossudo, Ossudo Encantado)
        if isHelper then
            -- nada
        elseif mGuid == "97f9c8" and finalVal == 6 then
            FS4.CardEngine.openTargetPicker(attackerColor, "Satan! (6) — Escolha Jogador p/ Morrer", { kind = "killPlayer" }, "choosePlayer")
        elseif (mGuid == "be93fc" or mGuid == "e40983") and finalVal == 6 then
            FS4.CardEngine.executeEffect({ kind = "theFoolEndTurn" }, attackerColor, c.monsterName)
            return
        elseif mGuid == "e40983" and finalVal == 2 then
            FS4.CardEngine.dealNonCombatDamageToPlayer(attackerColor, 2, c.monsterName)
        elseif mGuid == "610985" and finalVal == 6 then
            FS4.Notifier.notify({ category = "MONSTRO", title = "Cerebro: " .. attackerLabel .. " sofre 1 de dano", reason = "Motivo: O resultado do ataque foi 6" .. ((tonumber(stackItem.rollMod) or 0) ~= 0 and " (ja com os bonus)" or "") .. ".", color = attackerColor })
            FS4.CardEngine.dealNonCombatDamageToPlayer(attackerColor, 1, c.monsterName)
        elseif mGuid == "d7ebe8" and finalVal == 5 then
            FS4.CardEngine.dealNonCombatDamageToPlayer(attackerColor, 1, c.monsterName)
        elseif mGuid == "0e753c" and finalVal == 6 then
            FS4.CardEngine.openTargetPicker(attackerColor, "Ossudo Encantado (6) — 1 Dano", { kind = "dealDamage", amount = 1 }, "choosePlayer")
        elseif mGuid == "933247" and finalVal == 1 then
            c.monsterAtk = (tonumber(c.monsterAtk) or 1) + 2
        end

        -- O efeito acima encerrou a luta (Steven, Cerebro ou Ossudo mataram quem atacava): nao ha golpe
        if not targetDied and (not Combat.isActive() or Combat.getCurrent() ~= c) then return end

        -- Olho Amaldicoado: o turno acaba antes do dano desta rolagem
        if not isHelper and FS4.TreasuresExtra.endsTurnOnAttackRoll(attackerColor, finalVal) then
            FS4.CardEngine.executeEffect({ kind = "theFoolEndTurn", force = true }, attackerColor, "Olho Amaldicoado")
            return
        end
        if targetDied then return end

        -- Imunidades e acertos especiais de rolagem
        local immuneHit = ((mGuid == "ae9fce" or mGuid == "2f5aff" or mGuid == "fcce35") and finalVal == 6)
            or (mGuid == "c5df93" and (finalVal == 4 or finalVal == 5))
            or (mGuid == "411ed6" and finalVal ~= 2)
        if FS4.MonstersExtra.dodgesAttackRoll(c) then immuneHit = true end
        local forcedHit = not isHelper and mGuid == "41445c" and finalVal == 1

        local isHit = finalVal >= rollNeeded or forcedHit
        if isHit and not immuneHit then
            -- ACERTOU O MONSTRO!
            local baseAtk, atkBonus, atkSources = getPlayerAttack(attackerColor, isFirstRollOfTurn)
            local playerAtk, dmgNotes = FS4.TreasuresExtra.modifyCombatDamageDealt(attackerColor, finalVal, baseAtk)
            local extraDmgNote = (atkBonus ~= 0)
                and (" [" .. (atkBonus > 0 and "+" or "") .. tostring(atkBonus) .. " ATK: " .. table.concat(atkSources, ", ") .. "]") or ""
            if #dmgNotes > 0 then extraDmgNote = extraDmgNote .. " [" .. table.concat(dmgNotes, ", ") .. "]" end

            if c.targetColor then return hitPlayer(c, attackerColor, playerAtk, finalVal, rollNeeded, extraDmgNote) end
            Combat.hitMonster({ slotId = c.slotId, itemGuid = c.itemGuid, amount = playerAtk, color = attackerColor, name = c.monsterName,
                combat = { roll = finalVal, needed = rollNeeded, note = extraDmgNote } })
        elseif isHit then
            FS4.Notifier.notify({
                category = "MONSTRO",
                title = tostring(c.monsterName) .. " IMUNE na rolagem " .. tostring(finalVal) .. "!",
                reason = "Motivo: Habilidade passiva de " .. tostring(c.monsterName) .. " impede dano nesta rolagem.",
                color = attackerColor
            })
        else
            -- ERROU O ATAQUE -> MONSTRO CAUSA DANO AO JOGADOR (respeitando Peso Morto em 1, Campeoes Sombrios, Monstros especiais e Escudo!)
            local monsterAtk, immuneBy = FS4.TreasuresExtra.modifyCombatDamageTaken(attackerColor, finalVal, effectiveMonsterAtk(c, finalVal))
            -- Hornfel: o dano de combate no jogador ativo e prevenido antes de qualquer escudo
            local redirected = not isHelper and monsterAtk > 0 and FS4.MonstersExtra.redirectsDamage(c)
            if redirected then monsterAtk = 0 end
            local rawMonsterAtk = monsterAtk
            if monsterAtk > 0 and FS4.CardEngine and FS4.CardEngine.consumeDamagePrevention then
                monsterAtk = FS4.CardEngine.consumeDamagePrevention(attackerColor, monsterAtk, tostring(c.monsterName))
            end
            local vidaCounter = FS4.TableAPI.getPlayerCounter(attackerColor, "Vida")
            local ok, res = false, nil
            if FS4.TableAPI.isValid(vidaCounter) and monsterAtk > 0 then
                ok, res = pcall(FS4.PlayerFights.withKiller, c.targetColor, function()
                    return vidaCounter.call("FS4_causarDanoJogador", { dano = monsterAtk })
                end)
            end

            if ok and type(res) == "table" and res.ok then
                FS4.Notifier.notify({
                    category = "MORTE",
                    title = "ERRO (" .. tostring(finalVal) .. " vs " .. tostring(rollNeeded) .. "+) • " .. attackerLabel .. " -" .. tostring(monsterAtk) .. " Vida",
                    reason = "Motivo: " .. tostring(c.monsterName) .. " contra-atacou " .. attackerLabel ..
                             " (Vida: " .. tostring(res.vidaAntes) .. " -> " .. tostring(res.vidaDepois) .. ").",
                    color = attackerColor
                })

                if res.morreu and not isHelper then
                    Combat.endCombat("Jogador derrotado em combate", true)
                else
                    if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
                end
                if FS4.CardEngine and FS4.CardEngine.onPlayerTookDamage then
                    FS4.CardEngine.onPlayerTookDamage(attackerColor, monsterAtk)
                end
                if c.targetColor then
                    FS4.Treasures.onDamageDealt(c.targetColor, monsterAtk)
                    FS4.TreasuresExtra.onCombatDamageDealt(c.targetColor, nil, attackerColor)
                end
                -- Efeitos do monstro ao causar dano de combate ao jogador (Escolex, O Inchado, Cogumelo, Gordo Encantado, Keeper Encantado, Redondinho, Fantasma Vermelho, Minhoca Redonda)
                if (mGuid == "f0baa7" or mGuid == "6459f8") and FS4.CardEngine then
                    FS4.CardEngine.executeEffect({ kind = "forceDiscardLoot", amount = 1 }, attackerColor, c.monsterName)
                elseif (mGuid == "91d04a" or (mGuid == "dc87c4" and not isHelper)) and FS4.CardEngine then
                    -- O Inchado: cada jogador nao ativo
                    for _, pColor in ipairs(FS4.State.data.activePlayers or FS4.Config.COLORS) do
                        if pColor ~= c.attackerColor then
                            FS4.CardEngine.dealNonCombatDamageToPlayer(pColor, 1, c.monsterName)
                        end
                    end
                elseif mGuid == "54ac5a" and FS4.CardEngine then
                    FS4.CardEngine.executeEffect({ kind = "loseCoins", amount = 2 }, attackerColor, c.monsterName)
                elseif mGuid == "096f51" and FS4.CardEngine then
                    FS4.CardEngine.executeEffect({ kind = "damageAllMonsters", amount = 1 }, attackerColor, c.monsterName)
                elseif mGuid == "e9b551" and FS4.CardEngine then
                    FS4.CardEngine.openTargetPicker(c.attackerColor, c.monsterName .. " — 1 Dano", { kind = "dealDamage", amount = 1 }, "chooseOtherPlayer")
                elseif mGuid == "2bea83" then
                    FS4.State.data.tempRollBonusByColor = FS4.State.data.tempRollBonusByColor or {}
                    FS4.State.data.tempRollBonusByColor[c.attackerColor] = (tonumber(FS4.State.data.tempRollBonusByColor[c.attackerColor]) or 0) + 1
                end
            elseif rawMonsterAtk > 0 and monsterAtk == 0 then
                FS4.Notifier.notify({
                    category = "TRIGGER",
                    title = "ERRO (" .. tostring(finalVal) .. ") • Dano prevenido em " .. attackerLabel .. "!",
                    reason = "Motivo: Escudo de prevencao absorveu todo o dano (" .. tostring(rawMonsterAtk) .. ") de " .. tostring(c.monsterName) .. ".",
                    color = attackerColor
                })
                if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
            end

            if redirected then
                FS4.MonstersExtra.damageRandomPlayer(c.monsterName, 1)
            elseif rawMonsterAtk == 0 then
                FS4.Notifier.notify({
                    category = "MONSTRO",
                    title = "ERRO (" .. tostring(finalVal) .. " vs " .. tostring(rollNeeded) .. "+) • sem dano",
                    reason = immuneBy and ("Motivo: " .. immuneBy .. " evita o dano de combate em rolagens de " .. tostring(finalVal) .. ".")
                             or ("Motivo: " .. tostring(c.monsterName) .. " nao causa dano neste ataque (ATK 0)."),
                    color = attackerColor
                })
            end

            -- Triggers ao errar rolagem de ataque (ex: Tenia, Olho Rosa em rolagem 1!)
            if FS4.CardEngine and FS4.CardEngine.onMissedAttackRoll then
                FS4.CardEngine.onMissedAttackRoll(attackerColor, finalVal, c, monsterAtk > 0)
            end
        end

        -- Cocozinhos: depois do dano da 2a jogada de ataque do turno, o ataque e cancelado
        if not isHelper and FS4.State.data.attackRollsThisTurn == 2 and FS4.MonstersExtra.cancelsSecondRoll(mGuid)
           and Combat.isActive() and Combat.getCurrent() == c then
            Combat.endCombat(tostring(c.monsterName) .. " cancelou o ataque na 2a jogada do turno")
            FS4.Stack.fizzleCombatRolls(tostring(c.monsterName) .. " cancelou o ataque")
            if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
        end
    end

    -- Acha o monstro no banco pelo GUID; copias coladas na mesa ganham GUID novo, entao tenta pelo nome
    local function findMonsterEntry(guid, combatGuid, name)
        local db = FS4.CardsDB or {}
        local entry = (guid and db[guid]) or (combatGuid and db[combatGuid])
        if entry then return entry end
        for _, e in pairs(db) do
            if e.tipo == "MONSTRO" and e.nome == name then return e end
        end
        return nil
    end

    -- ------------------------------------------------------------------------
    -- MONSTRO DERROTADO: ALMA/DESCARTE + RECOMPENSAS + REPOSICAO DO SLOT
    -- ------------------------------------------------------------------------
    -- "O jogador que o matou" (Preguica, Negro Ossudo): quem deu o golpe, mesmo atacando junto. A recompensa nao entra
    local PUNISHES_KILLER = { ["9604ef"] = true, ["8e9ce3"] = true }
    local PUNISHMENTS = { discardAllHand = true, damageSelf = true }

    -- killerColor = quem deu o golpe final (nil = quem ataca)
    function Combat.handleMonsterDefeated(combatData, monsterGuid, stats, killerColor)
        local slotId = combatData.slotId
        local attackerColor = combatData.attackerColor
        killerColor = FS4.Config.isValidPlayerColor(killerColor) and killerColor or attackerColor
        local attackerLabel = FS4.Config.getPlayerLabel(killerColor)
        local monsterName = combatData.monsterName or ("Monstro (Slot " .. tostring(slotId) .. ")")
        local slot = FS4.Config.MONSTER_SLOTS[slotId]
        local counter = slot and getObjectFromGUID(slot.counterGuid) or nil
        -- Livro de regras: recompensa e alma sao do jogador ativo, nao importa quem matou (Ultra Greed diz o contrario)
        local winner = not FS4.MonstersExtra.killerGetsRewards(monsterGuid or combatData.monsterGuid)
            and FS4.Config.isValidPlayerColor(FS4.State.data.activeColor) and FS4.State.data.activeColor or killerColor

        if (monsterGuid or combatData.monsterGuid) == HEADLESS_GUID then
            local d = FS4.State.data
            if not d.headlessRevived and FS4.TableAPI.isValid(counter) then
                d.headlessRevived = true
                d.headlessBuff = true
                pcall(function() counter.call("setValue", 2) end)
                Combat.syncMonsterHP()
                FS4.Notifier.notify({
                    category = "MONSTRO",
                    title = "Cavaleiro Sem-Cabeca evitou a morte!",
                    reason = "Motivo: Na 1a vez que morreria, cura 2 de vida e fica com +1 dado e -1 ataque ate o fim do turno.",
                    color = attackerColor
                })
                if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
                return false
            end
            d.headlessRevived = false
            d.headlessBuff = false
        end

        FS4.State.data.monsterDiedThisTurn = true
        FS4.MonstersExtra.onMonsterDying(monsterGuid or combatData.monsterGuid)
        local fight = Combat.getCurrent()
        local rivals = fight.active and fight.slotId == slotId and fight.rivals or nil
        -- So encerra a luta se o monstro morto era o que estava sendo atacado
        if not Combat.isActive() or Combat.getCurrent().slotId == slotId then
            Combat.endCombat(monsterName .. " derrotado", true)
            if FS4.Stack and FS4.Stack.fizzleCombatRolls then
                FS4.Stack.fizzleCombatRolls(monsterName .. " morreu em combate")
            end
        end

        if FS4.TableAPI.isValid(counter) then
            Wait.time(function()
                if FS4.TableAPI.isValid(counter) then
                    pcall(function() counter.call("FS4_derrotarMonstro", { atacante = winner }) end)
                end
            end, 0.35)
        end

        local dbEntry = findMonsterEntry(monsterGuid, combatData.monsterGuid, monsterName)
        if dbEntry and type(dbEntry.recompensas) == "table" and (
            (dbEntry.recompensas.moedas or 0) > 0
            or (dbEntry.recompensas.loots or 0) > 0
            or (dbEntry.recompensas.tesouros or 0) > 0
        ) then
            Combat.payRewards(winner, dbEntry.recompensas, monsterName)
            -- Fecha o painel de um monstro anterior que ja foi coletado e ficou aberto
            local old = FS4.State.data.pendingReward
            if type(old) == "table" and old.claimed then FS4.State.data.pendingReward = nil end
        else
            FS4.State.data.pendingReward = {
                playerColor = winner,
                monsterName = monsterName,
                slotId = slotId
            }
            FS4.Notifier.notify({
                category = "MONSTRO",
                title = monsterName .. " DERROTADO! (" .. attackerLabel .. ")",
                reason = "Motivo: Monstro chegou a 0 HP. Alma/descarte processados; colete a recompensa especial no painel rapido.",
                color = attackerColor
            })
        end

        if FS4.CardEngine and FS4.CardEngine.onMonsterKilled then
            FS4.CardEngine.onMonsterKilled(killerColor, monsterName)
        end
        -- Efeitos proprios do monstro ao morrer (onMonsterDeath em cards_db.json!)
        if dbEntry and type(dbEntry.efeitos) == "table" and FS4.CardEngine and FS4.CardEngine.runEffectDef then
            for _, ef in ipairs(dbEntry.efeitos) do
                if ef.trigger == "onMonsterDeath" then
                    local punished = PUNISHES_KILLER[monsterGuid or combatData.monsterGuid] and PUNISHMENTS[ef.kind]
                    FS4.CardEngine.runEffectDef(ef, punished and killerColor or attackerColor, monsterName)
                end
            end
        end
        FS4.GroupFights.onMonsterDied(monsterGuid or combatData.monsterGuid, monsterName, winner, rivals, dbEntry)
        if FS4.Rooms and FS4.Rooms.onMonsterKilled then
            FS4.Rooms.onMonsterKilled(attackerColor, monsterName)
        end

        Wait.time(function() Combat.refillSlot(slotId, "Motivo: Reposicao automatica apos derrota do monstro anterior.") end, 2.2)

        if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
    end

    function Combat.payRewards(playerColor, rewards, sourceName)
        if not FS4.Config.isValidPlayerColor(playerColor) or type(rewards) ~= "table" then return end
        local mult = math.max(1, tonumber(FS4.State.data.rewardMultiplierThisTurn) or 1)
        if FS4.Rooms and FS4.Rooms.getRewardMultiplier then
            mult = mult * math.max(1, tonumber(FS4.Rooms.getRewardMultiplier()) or 1)
        end
        local parts = {}

        local moedas = (tonumber(rewards.moedas) or 0) * mult
        if moedas > 0 then
            FS4.TableAPI.changeCoins(playerColor, moedas)
            table.insert(parts, "+" .. tostring(moedas) .. "c")
        end

        local loots = (tonumber(rewards.loots) or 0) * mult
        if loots > 0 then
            FS4.TableAPI.drawLootToPlayer(playerColor, loots)
            table.insert(parts, "+" .. tostring(loots) .. " Loot")
        end

        local tesouros = (tonumber(rewards.tesouros) or 0) * mult
        if tesouros > 0 then
            for i = 1, tesouros do
                Wait.time(function()
                    FS4.Shop.gainTopDeck(playerColor, "Motivo: Recompensa de " .. tostring(sourceName or "Monstro") .. ".", i == 1 and tesouros or 0)
                end, (i - 1) * 0.45)
            end
            table.insert(parts, "+" .. tostring(tesouros) .. " Tesouro")
        end

        if #parts > 0 then
            FS4.Notifier.notify({
                category = "LOJA",
                title = "Recompensa: " .. table.concat(parts, ", ") .. " (" .. FS4.Config.getPlayerLabel(playerColor) .. ")",
                reason = "Motivo: Recompensa automatica por derrotar " .. tostring(sourceName or "Monstro") .. ".",
                color = playerColor
            })
        end
    end

    function Combat.endCombat(reason, silent)
        local wasActive = Combat.isActive()
        local c = Combat.getCurrent()
        FS4.State.data.combat = { active = false }
        if FS4.Stack and FS4.Stack.dropPendingCombatDamage then FS4.Stack.dropPendingCombatDamage() end
        FS4.GroupFights.onCombatEnded()
        if FS4.State.data.started and FS4.State.data.phase == "COMBATE" then
            FS4.State.data.phase = "ACAO"
        end

        if wasActive and not silent then
            FS4.Notifier.notify({
                category = "MONSTRO",
                title = "Combate encerrado",
                reason = "Motivo: " .. tostring(reason or "Combate finalizado manualmente") ..
                         (c.monsterName and (" (" .. c.monsterName .. ")") or "") .. ".",
                color = c.attackerColor
            })
        end

        if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
    end

    -- ------------------------------------------------------------------------
    -- ASSISTENTE INDIVIDUAL DE PENALIDADE DE MORTE (EXTENDED RULEBOOK!)
    -- Suporta ate 6 jogadores morrendo ao mesmo tempo!
    -- O jogador ESCOLHE qual Item nao-eterno destruir e qual Loot descartar!
    -- ------------------------------------------------------------------------
    -- Eterno: personagem, item inicial ou carta com a marca. Uma copia de item eterno nao e eterna
    function Combat.isEternal(obj)
        local g = obj.getGUID()
        return (type(PERSONAGENS) == "table" and PERSONAGENS[g] ~= nil)
            or (type(ITENS) == "table" and ITENS[g] ~= nil)
            or obj.hasTag("Eternal") or obj.hasTag("Character")
    end

    function Combat.getDestroyableItems(playerColor)
        local list = {}
        -- Algiz: todos os itens deste jogador sao eternos ate o fim do turno!
        if FS4.State and FS4.State.data and FS4.State.data.eternalItemsThisTurn
           and FS4.State.data.eternalItemsThisTurn[playerColor] then
            return list
        end
        if type(PONTOS) ~= "table" or not PONTOS[playerColor] then return list end
        local seen = {}
        local pontos = PONTOS[playerColor]
        for idx = 3, 14 do
            local pt = pontos[idx]
            if pt then
                local obj = FS4.TableAPI.getTopCardAt({ x = pt[1], y = pt[2], z = pt[3] }, 1.35)
                if FS4.TableAPI.isValid(obj) and obj.tag == "Card" then
                    local g = obj.getGUID()
                    if not Combat.isEternal(obj) and not seen[g] then
                        seen[g] = true
                        table.insert(list, {
                            guid = g,
                            name = FS4.TableAPI.getCardDisplayName(obj, "Item (Slot " .. tostring(idx) .. ")")
                        })
                    end
                end
            end
        end
        return list
    end

    function Combat.getHandLootCards(playerColor)
        local list = {}
        local ok, hand = pcall(function() return Player[playerColor].getHandObjects(1) end)
        if not ok or type(hand) ~= "table" or #hand == 0 then
            ok, hand = pcall(function() return Player[playerColor].getHandObjects() end)
        end
        if not ok or type(hand) ~= "table" then return list end
        for _, obj in ipairs(hand) do
            if FS4.TableAPI.isValid(obj) and obj.tag == "Card" then
                table.insert(list, {
                    guid = obj.getGUID(),
                    name = FS4.TableAPI.getCardDisplayName(obj, "Loot")
                })
            end
        end
        return list
    end

    -- Descarta automaticamente Maldicoes vinculadas ao jogador ao morrer (Extended Rulebook),
    -- respeitando maldicoes especiais marcadas como "manter" ou "passar" no Revisor HTML!
    function Combat.handleCursesOnDeath(playerColor)
        if type(PONTOS) ~= "table" or not PONTOS[playerColor] then return end
        local pontos = PONTOS[playerColor]
        local seen = {}
        local slotsToCheck = { 15, 16, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14 }

        for _, idx in ipairs(slotsToCheck) do
            local pt = pontos[idx]
            if pt then
                local obj = FS4.TableAPI.getTopCardAt({ x = pt[1], y = pt[2], z = pt[3] }, 1.35)
                if FS4.TableAPI.isValid(obj) and obj.tag == "Card" then
                    local g = obj.getGUID()
                    if not seen[g] then
                        seen[g] = true
                        local db = FS4.CardsDB and FS4.CardsDB[g] or nil
                        local name = FS4.TableAPI.getCardDisplayName(obj, "")
                        if Combat.isCurse(g, name, obj) then
                            local behavior = db and db.maldicaoAoMorrer or ""
                            if behavior == "manter" then
                                FS4.Notifier.notify({
                                    category = "TRIGGER",
                                    title = "Maldicao mantida ao morrer: " .. name,
                                    reason = "Motivo: Esta maldicao esta marcada para permanecer na mesa ao morrer.",
                                    color = playerColor
                                })
                            elseif behavior == "passar" then
                                FS4.Notifier.notify({
                                    category = "TRIGGER",
                                    title = "Maldicao vai para outro jogador: " .. name,
                                    reason = "Motivo: Em vez de ir para o descarte, " .. FS4.Config.getPlayerLabel(playerColor) .. " a da a outro jogador.",
                                    color = playerColor
                                })
                                FS4.TableAPI.discardCard(obj, "MONSTER", false)
                            else
                                FS4.TableAPI.discardCard(obj, "MONSTER", false)
                                FS4.Notifier.notify({
                                    category = "MORTE",
                                    title = "Maldicao descartada ao morrer: " .. name,
                                    reason = "Motivo (Extended Rulebook): Maldicoes vinculadas a " ..
                                             FS4.Config.getPlayerLabel(playerColor) .. " sao descartadas ao morrer.",
                                    color = playerColor
                                })
                            end
                        end
                    end
                end
            end
        end
    end

    -- Maldicao na mesa nao e item: nao pode ser entregue
    function Combat.withoutCurses(items)
        local list = {}
        for _, it in ipairs(items) do
            if not Combat.isCurse(it.guid, it.name, getObjectFromGUID(it.guid)) then table.insert(list, it) end
        end
        return list
    end

    -- Carta que tira o dinheiro e o loot da pena de morte (Costela do Greed, Almas Ligadas), ou nil
    local function deathShield(color)
        for _, kind in ipairs({ "greedProtection", "deathPenaltyProtection" }) do
            local has, card = FS4.CardEngine.hasBoardEffect(color, kind)
            if has then return card.name end
        end
        return nil
    end

    -- A mao mudou por um efeito da propria morte (Vire): a pena escolhe entre as cartas de agora
    function Combat.refreshDeathLoots(color)
        local pd = (FS4.State.data.pendingDeaths or {})[color]
        if not pd or pd.lootPaid or deathShield(color) then return end
        pd.loots = Combat.getHandLootCards(color)
        pd.discardedLoot = #pd.loots == 0
        FS4.HUD.refreshDeathForColor(color)
    end

    -- Itens que podem pagar a pena: os que saem ANTES dela (Damocles, Assombradas) ja nao contam
    function Combat.getDeathItems(color)
        return FS4.Treasures.withoutLeaving(Combat.getDestroyableItems(color))
    end

    -- lostCoins = moedas que a pena de morte tirou agora
    function Combat.openDeathAssistant(playerColor, lostCoins)
        if not FS4.Config.isValidPlayerColor(playerColor) then return end

        if Combat.isActive() and Combat.getCurrent().attackerColor == playerColor then
            Combat.endCombat("Atacante morreu em combate", true)
            if FS4.Stack and FS4.Stack.fizzleCombatRolls then
                FS4.Stack.fizzleCombatRolls(FS4.Config.getPlayerLabel(playerColor) .. " morreu em combate")
            end
        elseif Combat.isActive() and Combat.getCurrent().targetColor == playerColor then
            Combat.endCombat("O jogador atacado morreu")
            FS4.Stack.fizzleCombatRolls(FS4.Config.getPlayerLabel(playerColor) .. " morreu em combate")
        end
        local receiver, receiverCard = FS4.PlayerFights.getItemReceiver(playerColor)

        -- Descarta maldicoes vinculadas ao jogador morto (regra oficial, respeitando excecoes!)
        Combat.handleCursesOnDeath(playerColor)

        FS4.State.data.pendingDeaths = FS4.State.data.pendingDeaths or {}
        local items = Combat.getDeathItems(playerColor)
        if receiver then items = Combat.withoutCurses(items) end
        local loots = Combat.getHandLootCards(playerColor)
        local shield = deathShield(playerColor)
        local hasGreedProt = shield ~= nil
        if hasGreedProt then
            if (lostCoins or 0) > 0 then FS4.TableAPI.changeCoins(playerColor, lostCoins, true, true) end
            FS4.Notifier.notify({
                category = "TRIGGER",
                title = shield .. " protegeu " .. FS4.Config.getPlayerLabel(playerColor) .. "!",
                reason = "Motivo: Penalidade de morte nao removeu moedas nem exigiu descarte de loot.",
                color = playerColor
            })
        end

        FS4.State.data.pendingDeaths[playerColor] = {
            playerColor = playerColor,
            discardedLoot = (#loots == 0) or (hasGreedProt == true),
            destroyedItem = (#items == 0),
            items = items,
            loots = hasGreedProt and {} or loots,
            shield = shield,
            lost = shield and 0 or (lostCoins or 0), -- moedas que ficaram perdidas (Sombra)
            giveTo = receiver, -- em vez de destruir, da o item a este jogador (Battle Royale, Luxuria de Sangue!)
            giveCard = receiverCard
        }

        if FS4.HUD and FS4.HUD.refreshDeathForColor then
            FS4.HUD.refreshDeathForColor(playerColor)
        end
    end

    -- Destroi o Item escolhido pelo jogador morto (envia pro Descarte de Tesouros)
    -- byShadow = a escolha veio do dono de Sombra (838851)
    function Combat.destroyItemForDeath(playerColor, index, byShadow)
        local pd = FS4.State.data.pendingDeaths and FS4.State.data.pendingDeaths[playerColor]
        if not byShadow and FS4.Treasures.isShadowChoosing(playerColor) then
            FS4.Notifier.warnPlayer(playerColor, "Sombra escolhe o item", FS4.Config.getPlayerLabel(pd.shadow) .. " decide qual item voce destroi.")
            return false
        end
        if not pd or not pd.items or not pd.items[index] or pd.itemPaid then return false end -- clique duplo: a pena e uma so
        local target = pd.items[index]
        if pd.giveTo and not FS4.CardEngine.hasBoardGuid(playerColor, target.guid) then
            -- O item saiu da mesa com o painel aberto: escolhe outro
            pd.items = Combat.withoutCurses(Combat.getDeathItems(playerColor))
            if #pd.items == 0 then pd.destroyedItem = true end
            if FS4.HUD and FS4.HUD.refreshDeathForColor then FS4.HUD.refreshDeathForColor(playerColor) end
            return false
        end
        pd.itemPaid = true

        local card = getObjectFromGUID(target.guid)
        if pd.giveTo then
            FS4.CardEngine.executeEffect({ kind = "transferCardGuidToPlayer", targetGuid = target.guid, destColor = pd.giveTo }, playerColor, target.name)
            pd.destroyedItem = true
            FS4.Notifier.notify({
                category = "MORTE",
                title = FS4.Config.getPlayerLabel(playerColor) .. " deu " .. target.name .. " a " .. FS4.Config.getPlayerLabel(pd.giveTo),
                reason = "Motivo: " .. tostring(pd.giveCard) .. " — o item que seria destruido pela pena de morte vai para o jogador ativo.",
                color = playerColor
            })
            if FS4.HUD and FS4.HUD.refreshDeathForColor then FS4.HUD.refreshDeathForColor(playerColor) end
            return true
        end
        -- Sacola do Almoco (e53888): na 1a vez que seria destruida, recebe 1 contador e +1 Vida em vez de destruir!
        if FS4.CardEngine and FS4.CardEngine.tryInterceptDestroy and FS4.CardEngine.tryInterceptDestroy(target.guid, playerColor, target.name) then
            pd.destroyedItem = true
            pd.items = Combat.getDeathItems(playerColor)
            if FS4.HUD and FS4.HUD.refreshDeathForColor then
                FS4.HUD.refreshDeathForColor(playerColor)
            end
            return true
        end
        if FS4.TableAPI.isValid(card) then
            FS4.TableAPI.discardCard(card, "TREASURE", false)
        end
        if FS4.CardEngine and FS4.CardEngine.onCardDestroyed then
            FS4.CardEngine.onCardDestroyed(target.guid, playerColor, target.name)
        end

        pd.destroyedItem = true
        pd.items = Combat.getDeathItems(playerColor)
        FS4.Notifier.notify({
            category = "MORTE",
            title = FS4.Config.getPlayerLabel(playerColor) .. " destruiu " .. target.name,
            reason = "Motivo: Penalidade de morte — item nao-eterno escolhido e enviado ao Descarte de Tesouros.",
            color = playerColor
        })
        if FS4.HUD and FS4.HUD.refreshDeathForColor then
            FS4.HUD.refreshDeathForColor(playerColor)
        end
        return true
    end

    -- Descarta a carta de Loot escolhida da mao pelo jogador morto (Extended Rulebook: escolha do jogador!)
    function Combat.discardChosenLootForDeath(playerColor, index)
        local pd = FS4.State.data.pendingDeaths and FS4.State.data.pendingDeaths[playerColor]
        if not pd or not pd.loots or not pd.loots[index] or pd.lootPaid then return false end -- clique duplo: a pena e uma so
        pd.lootPaid = true

        local target = pd.loots[index]
        local card = getObjectFromGUID(target.guid)
        if FS4.TableAPI.isValid(card) then
            if pd.shadow then card.deal(1, pd.shadow) else FS4.TableAPI.discardCard(card, "LOOT", true) end
        end

        pd.discardedLoot = true
        pd.loots = Combat.getHandLootCards(playerColor)
        FS4.Notifier.notify({
            category = "MORTE",
            title = FS4.Config.getPlayerLabel(playerColor) .. (pd.shadow and " perdeu 1 loot para " .. FS4.Config.getPlayerLabel(pd.shadow) or " descartou " .. target.name),
            reason = pd.shadow and "Motivo: Sombra — quem tem a carta ganha o loot perdido na morte." or "Motivo: Penalidade de morte — carta de Loot escolhida da mao e enviada ao Descarte de Loots.",
            color = playerColor
        })
        if FS4.HUD and FS4.HUD.refreshDeathForColor then
            FS4.HUD.refreshDeathForColor(playerColor)
        end
        return true
    end

    function Combat.closeDeathAssistant(playerColor, andEndTurn)
        FS4.Treasures.onDeathClosed(playerColor)
        if FS4.State.data.pendingDeaths then
            FS4.State.data.pendingDeaths[playerColor] = nil
        end
        if FS4.HUD and FS4.HUD.refreshDeathForColor then
            FS4.HUD.refreshDeathForColor(playerColor)
        end

        if andEndTurn and playerColor == FS4.State.data.activeColor then
            FS4.TurnEngine.passTurn(playerColor)
        end
    end

    function Combat.claimQuickReward(kind, amount, clickedByColor)
        local pr = FS4.State.data.pendingReward
        local targetColor = (pr and pr.playerColor) or clickedByColor or FS4.State.data.activeColor
        local source = (pr and pr.monsterName) or "Monstro"
        if pr then pr.claimed = true end

        if kind == "moedas" then
            Combat.payRewards(targetColor, { moedas = amount }, source)
        elseif kind == "loots" then
            Combat.payRewards(targetColor, { loots = amount }, source)
        elseif kind == "tesouros" then
            Combat.payRewards(targetColor, { tesouros = amount }, source)
        end
    end

    function Combat.closeRewardPanel()
        FS4.State.data.pendingReward = nil
        if FS4.HUD and FS4.HUD.refreshReward then FS4.HUD.refreshReward() end
    end

    FS4.Combat = Combat
end
