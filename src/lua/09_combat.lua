-- ============================================================================
-- 09_combat.lua — Motor de Combate, Rolagem na Pilha, Dano, Morte e Recompensas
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
        if info.name and info.name ~= "" then return info.name end
        if info.guid and FS4.CardsDB and FS4.CardsDB[info.guid] and FS4.CardsDB[info.guid].nome then
            return FS4.CardsDB[info.guid].nome
        end
        if info.stats and info.stats.especial == "cavaleiros_fera" then
            return "Os Cavaleiros / A Fera"
        end
        return "Monstro (Slot " .. tostring(info.slotId or "?") .. ")"
    end

    -- ------------------------------------------------------------------------
    -- DECLARAR ATAQUE EM UM SLOT DE MONSTRO (1..5)
    -- ------------------------------------------------------------------------
    function Combat.startAttack(slotId, attackerColor)
        if not FS4.Config.isValidPlayerColor(attackerColor) then
            FS4.Notifier.warnPlayer(attackerColor, "Cor invalida", "Sente em uma cor de jogador para atacar.")
            return false
        end

        local info = Combat.getMonsterInfo(slotId)
        if not info or not info.ocupado then
            FS4.Notifier.warnPlayer(attackerColor, "Slot " .. tostring(slotId) .. " vazio", "Revele um monstro neste slot primeiro.")
            return false
        end

        -- Se a carta no slot nao e um monstro cadastrado (Evento / Maldicao)
        if not info.stats then
            local cardName = getMonsterDisplayName(info)
            FS4.Stack.push({
                type = "EVENTO",
                ownerColor = attackerColor,
                title = "Evento / Maldicao (Slot " .. tostring(slotId) .. ")",
                details = "Motivo: Carta sem atributos de combate no Slot " .. tostring(slotId) ..
                          " (" .. cardName .. "). Resolva o texto e clique com botao direito no coracao para descartar."
            })
            return false
        end

        local stats = info.stats
        local vidaAtual = tonumber(info.vida) or tonumber(stats.vida) or 1
        local rollNeeded = tonumber(stats.rolagem) or 4
        local monsterAtk = tonumber(stats.ataque) or 1
        local monsterSouls = tonumber(stats.almas) or 0
        local monsterName = getMonsterDisplayName(info)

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
        FS4.State.data.phase = "COMBATE"

        if FS4.State.data.activeColor == attackerColor and (FS4.State.data.attacksRemaining or 0) > 0 then
            FS4.State.data.attacksRemaining = FS4.State.data.attacksRemaining - 1
        end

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
        return true
    end

    -- ------------------------------------------------------------------------
    -- ATACAR O TOPO DO BARALHO DE MONSTROS (Regra oficial)
    -- ------------------------------------------------------------------------
    function Combat.attackTopDeck(attackerColor)
        if not FS4.Config.isValidPlayerColor(attackerColor) then
            FS4.Notifier.warnPlayer(attackerColor, "Cor invalida", "Sente em uma cor de jogador para atacar.")
            return false
        end

        -- Encontra primeiro slot vazio; se todos estiverem ocupados, empilha no Slot 1
        local targetSlot = FS4.Config.MONSTER_SLOTS[1]
        for _, slot in ipairs(FS4.Config.MONSTER_SLOTS) do
            local existing = FS4.TableAPI.getTopCardAt(slot.pos, FS4.Config.SLOT_RADIUS)
            if not FS4.TableAPI.isValid(existing) then
                targetSlot = slot
                break
            end
        end

        local counter = getObjectFromGUID(targetSlot.counterGuid)
        if FS4.TableAPI.isValid(counter) then
            pcall(function() counter.call("activateZone") end)
        end

        local attackerLabel = FS4.Config.getPlayerLabel(attackerColor)
        FS4.TableAPI.drawTopToPosition("MONSTER", targetSlot.pos, { 0, 180, 0 }, function(card)
            if not FS4.TableAPI.isValid(card) then return end

            FS4.Notifier.notify({
                category = "MONSTRO",
                title = attackerLabel .. " atacou o Topo de Monstros (Slot " .. tostring(targetSlot.id) .. ")",
                reason = "Motivo: Carta revelada do topo do baralho de Monstros no Slot " .. tostring(targetSlot.id) .. ".",
                color = attackerColor
            })

            -- Aguarda o contador Vida do Monstro sincronizar a nova carta (~1.2s) e inicia combate
            Wait.time(function()
                Combat.startAttack(targetSlot.id, attackerColor)
            end, 1.15)
        end)

        return true
    end

    -- ------------------------------------------------------------------------
    -- ROLAR DADO DE ATAQUE (EMPURRA DIRETO PARA O TOPO DA PILHA LIFO)
    -- ------------------------------------------------------------------------
    function Combat.rollAttackDie(clickedByColor)
        if not Combat.isActive() then
            FS4.Notifier.warnPlayer(clickedByColor, "Sem combate ativo", "Clique em 'Atacar' abaixo de um Monstro primeiro.")
            return false
        end

        local c = Combat.getCurrent()
        local rollerColor = c.attackerColor or clickedByColor

        -- Se ja existe uma rolagem de combate sozinha no topo aguardando auto-resolucao,
        -- resolve ela imediatamente e ja rola a proxima (combate rapido sem clique extra!)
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
        local bonusNote = (#bonusSources > 0) and (" | Passivos aplicados: " .. table.concat(bonusSources, ", ")) or ""

        FS4.Stack.push({
            type = "ROLAGEM",
            ownerColor = rollerColor,
            title = "Ataque (" .. tostring(c.rollNeeded) .. "+)",
            details = "Motivo: Rolagem de ataque de " .. FS4.Config.getPlayerLabel(rollerColor) ..
                      " contra " .. tostring(c.monsterName) ..
                      " (d6 = " .. tostring(d6) .. ", precisa " .. tostring(c.rollNeeded) .. "+)" ..
                      bonusNote .. ". Aplique +1/-1/Rerolar ou Pause para responder.",
            rollBase = d6,
            rollMod = passiveBonus,
            rollSource = "COMBATE",
            combatSlotId = c.slotId
        })
        return true
    end

    -- ------------------------------------------------------------------------
    -- RESOLUCAO DA ROLAGEM DE COMBATE QUANDO SAI DO TOPO DA PILHA
    -- ------------------------------------------------------------------------
    function Combat.onRollResolved(stackItem, finalVal)
        if not Combat.isActive() then return end
        local c = Combat.getCurrent()

        -- So trata como ataque se a rolagem for de combate OU feita pelo atacante durante combate ativo
        local isAttackRoll = (stackItem.rollSource == "COMBATE")
            or (stackItem.combatSlotId ~= nil)
            or (stackItem.ownerColor == c.attackerColor and stackItem.rollSource == "JOGADOR")
        if not isAttackRoll then return end

        local attackerColor = c.attackerColor
        local attackerLabel = FS4.Config.getPlayerLabel(attackerColor)
        local rollNeeded = tonumber(c.rollNeeded) or 4
        local slot = FS4.Config.MONSTER_SLOTS[c.slotId]
        local counter = slot and getObjectFromGUID(slot.counterGuid) or nil

        if finalVal >= rollNeeded then
            -- ACERTOU O MONSTRO!
            local playerAtk = math.max(1, FS4.TableAPI.getAttack(attackerColor))
            local ok, res = false, nil
            if FS4.TableAPI.isValid(counter) then
                ok, res = pcall(function()
                    return counter.call("FS4_causarDanoMonstro", { dano = playerAtk, atacante = attackerColor })
                end)
            end

            if ok and type(res) == "table" and res.ok then
                c.monsterHP = res.vidaDepois
                FS4.Notifier.notify({
                    category = "MONSTRO",
                    title = "ACERTO (" .. tostring(finalVal) .. " vs " .. tostring(rollNeeded) .. "+) • -" .. tostring(playerAtk) .. " HP",
                    reason = "Motivo: " .. attackerLabel .. " acertou " .. tostring(c.monsterName) ..
                             " (HP: " .. tostring(res.vidaAntes) .. " -> " .. tostring(res.vidaDepois) .. ").",
                    color = attackerColor
                })

                if res.morreu then
                    Combat.handleMonsterDefeated(c, res.guid, res.stats)
                else
                    if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
                end
            else
                FS4.Notifier.notify({
                    category = "MONSTRO",
                    title = "ACERTO (" .. tostring(finalVal) .. " vs " .. tostring(rollNeeded) .. "+)",
                    reason = "Motivo: " .. attackerLabel .. " acertou (dano " .. tostring(playerAtk) .. ").",
                    color = attackerColor
                })
            end
        else
            -- ERROU O ATAQUE -> MONSTRO CAUSA DANO AO JOGADOR!
            local monsterAtk = math.max(0, tonumber(c.monsterAtk) or 1)
            local vidaCounter = FS4.TableAPI.getPlayerCounter(attackerColor, "Vida")
            local ok, res = false, nil
            if FS4.TableAPI.isValid(vidaCounter) and monsterAtk > 0 then
                ok, res = pcall(function()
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

                if res.morreu then
                    Combat.endCombat("Jogador derrotado em combate", true)
                else
                    if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
                end
            else
                FS4.Notifier.notify({
                    category = "AVISO",
                    title = "ERRO (" .. tostring(finalVal) .. " vs " .. tostring(rollNeeded) .. "+)",
                    reason = "Motivo: " .. attackerLabel .. " errou o ataque contra " .. tostring(c.monsterName) ..
                             " (ATK do monstro = " .. tostring(monsterAtk) .. ").",
                    color = attackerColor
                })
            end
        end
    end

    -- ------------------------------------------------------------------------
    -- MONSTRO DERROTADO: ALMA/DESCARTE + RECOMPENSAS + REPOSICAO DO SLOT
    -- ------------------------------------------------------------------------
    function Combat.handleMonsterDefeated(combatData, monsterGuid, stats)
        local slotId = combatData.slotId
        local attackerColor = combatData.attackerColor
        local attackerLabel = FS4.Config.getPlayerLabel(attackerColor)
        local monsterName = combatData.monsterName or ("Monstro (Slot " .. tostring(slotId) .. ")")
        local slot = FS4.Config.MONSTER_SLOTS[slotId]
        local counter = slot and getObjectFromGUID(slot.counterGuid) or nil

        -- 1. Registra que um monstro morreu neste turno (regra oficial de Salas!) e encerra combate + fizzle
        FS4.State.data.monsterDiedThisTurn = true
        Combat.endCombat(monsterName .. " derrotado", true)
        if FS4.Stack and FS4.Stack.fizzleCombatRolls then
            FS4.Stack.fizzleCombatRolls(monsterName .. " morreu em combate")
        end

        -- 2. Aciona descarte/envio de alma do contador Vida do Monstro
        if FS4.TableAPI.isValid(counter) then
            Wait.time(function()
                if FS4.TableAPI.isValid(counter) then
                    pcall(function() counter.call("FS4_derrotarMonstro", { atacante = attackerColor }) end)
                end
            end, 0.35)
        end

        -- 3. Verifica se ha recompensa cadastrada no CardsDB (Etapa 4)
        local dbEntry = (monsterGuid and FS4.CardsDB) and FS4.CardsDB[monsterGuid] or nil
        if dbEntry and type(dbEntry.recompensas) == "table" and (
            (dbEntry.recompensas.moedas or 0) > 0
            or (dbEntry.recompensas.loots or 0) > 0
            or (dbEntry.recompensas.tesouros or 0) > 0
        ) then
            Combat.payRewards(attackerColor, dbEntry.recompensas, monsterName)
        else
            -- Monstro com recompensa especial/variavel -> abre mini-painel rapido de 1 clique
            FS4.State.data.pendingReward = {
                playerColor = attackerColor,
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

        -- 3b. Dispara passivos da mesa do jogador e da Sala ativa ao derrotar monstro
        if FS4.CardEngine and FS4.CardEngine.onMonsterKilled then
            FS4.CardEngine.onMonsterKilled(attackerColor, monsterName)
        end
        if FS4.Rooms and FS4.Rooms.onMonsterKilled then
            FS4.Rooms.onMonsterKilled(attackerColor, monsterName)
        end

        -- 4. Repoe o slot de Monstro se ficou vazio (ex: apos animacao de descarte/alma)
        Wait.time(function()
            local s = FS4.Config.MONSTER_SLOTS[slotId]
            if not s then return end
            local activeMonsterSlots = FS4.State.data.monsterSlotsCount or FS4.Config.DEFAULT_MONSTER_SLOTS
            if slotId <= activeMonsterSlots then
                local stillThere = FS4.TableAPI.getTopCardAt(s.pos, FS4.Config.SLOT_RADIUS)
                if not FS4.TableAPI.isValid(stillThere) then
                    FS4.TableAPI.drawTopToPosition("MONSTER", s.pos, { 0, 180, 0 }, function(newCard)
                        if FS4.TableAPI.isValid(newCard) then
                            FS4.Notifier.notify({
                                category = "MONSTRO",
                                title = "Novo Monstro revelado (Slot " .. tostring(slotId) .. ")",
                                reason = "Motivo: Reposicao automatica apos derrota do monstro anterior."
                            })
                        end
                    end)
                end
            end
        end, 2.2)

        if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
    end

    -- Entrega recompensas estruturadas { moedas = N, loots = N, tesouros = N }
    function Combat.payRewards(playerColor, rewards, sourceName)
        if not FS4.Config.isValidPlayerColor(playerColor) or type(rewards) ~= "table" then return end
        local parts = {}

        local moedas = tonumber(rewards.moedas) or 0
        if moedas > 0 then
            FS4.TableAPI.changeCoins(playerColor, moedas)
            table.insert(parts, "+" .. tostring(moedas) .. "c")
        end

        local loots = tonumber(rewards.loots) or 0
        if loots > 0 then
            FS4.TableAPI.drawLootToPlayer(playerColor, loots)
            table.insert(parts, "+" .. tostring(loots) .. " Loot")
        end

        local tesouros = tonumber(rewards.tesouros) or 0
        if tesouros > 0 then
            for i = 1, tesouros do
                Wait.time(function()
                    FS4.Shop.gainTopDeck(playerColor, "Motivo: Recompensa de " .. tostring(sourceName or "Monstro") .. ".")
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

    -- Encerra o estado de combate (fuga, morte ou derrota do monstro)
    function Combat.endCombat(reason, silent)
        local wasActive = Combat.isActive()
        local c = Combat.getCurrent()
        FS4.State.data.combat = { active = false }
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
    -- ASSISTENTE GUIADO DE MORTE DO JOGADOR
    -- ------------------------------------------------------------------------
    function Combat.openDeathAssistant(playerColor)
        if not FS4.Config.isValidPlayerColor(playerColor) then return end

        -- Se o jogador que morreu estava em combate, encerra o combate e aplica fizzle nas rolagens de ataque
        if Combat.isActive() and Combat.getCurrent().attackerColor == playerColor then
            Combat.endCombat("Atacante morreu em combate", true)
            if FS4.Stack and FS4.Stack.fizzleCombatRolls then
                FS4.Stack.fizzleCombatRolls(FS4.Config.getPlayerLabel(playerColor) .. " morreu em combate")
            end
        end

        FS4.State.data.pendingDeath = {
            playerColor = playerColor,
            discardedLoot = false
        }
        if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
    end

    -- Descarta 1 carta aleatoria da mao do jogador morto diretamente para o Descarte de Loots
    function Combat.discardOneLootForDeath(clickedByColor)
        local pd = FS4.State.data.pendingDeath
        local targetColor = (pd and pd.playerColor) or clickedByColor
        if not FS4.Config.isValidPlayerColor(targetColor) then return false end

        local hand = nil
        local ok, objs = pcall(function() return Player[targetColor].getHandObjects(1) end)
        if ok and type(objs) == "table" and #objs > 0 then
            hand = objs
        else
            local ok2, objs2 = pcall(function() return Player[targetColor].getHandObjects() end)
            if ok2 and type(objs2) == "table" and #objs2 > 0 then
                hand = objs2
            end
        end

        if not hand or #hand == 0 then
            FS4.Notifier.warnPlayer(clickedByColor, "Mao vazia", FS4.Config.getPlayerLabel(targetColor) .. " nao tem cartas de Loot na mao.")
            if pd then pd.discardedLoot = true end
            if FS4.HUD and FS4.HUD.refreshDeath then FS4.HUD.refreshDeath() end
            return false
        end

        -- Filtra apenas cartas validas da mao
        local cards = {}
        for _, obj in ipairs(hand) do
            if FS4.TableAPI.isValid(obj) and (obj.tag == "Card" or obj.tag == "Deck") then
                table.insert(cards, obj)
            end
        end

        if #cards == 0 then
            FS4.Notifier.warnPlayer(clickedByColor, "Sem cartas na mao", "Nenhuma carta de Loot encontrada na mao.")
            return false
        end

        local card = cards[math.random(1, #cards)]
        local cardName = FS4.TableAPI.getCardDisplayName(card, "Loot")
        -- instant = true teleporta a carta para fora da HandZone sem o ima da mao puxar de volta!
        FS4.TableAPI.discardCard(card, "LOOT", true)

        if pd then pd.discardedLoot = true end
        FS4.Notifier.notify({
            category = "MORTE",
            title = "Penalidade: 1 Loot descartado (" .. FS4.Config.getPlayerLabel(targetColor) .. ")",
            reason = "Motivo: Penalidade de morte — " .. cardName .. " enviada da mao para o Descarte de Loots.",
            color = targetColor
        })
        if FS4.HUD and FS4.HUD.refreshDeath then FS4.HUD.refreshDeath() end
        return true
    end

    function Combat.closeDeathAssistant(andEndTurn, clickedByColor)
        local pd = FS4.State.data.pendingDeath
        local deadColor = pd and pd.playerColor or clickedByColor
        FS4.State.data.pendingDeath = nil
        if FS4.HUD and FS4.HUD.refreshDeath then FS4.HUD.refreshDeath() end

        if andEndTurn and deadColor == FS4.State.data.activeColor then
            FS4.TurnEngine.passTurn(clickedByColor or deadColor)
        end
    end

    -- Coleta rapida de recompensa no mini-painel (1 clique)
    function Combat.claimQuickReward(kind, amount, clickedByColor)
        local pr = FS4.State.data.pendingReward
        local targetColor = (pr and pr.playerColor) or clickedByColor or FS4.State.data.activeColor
        local source = (pr and pr.monsterName) or "Monstro"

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
