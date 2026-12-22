-- ============================================================================
-- 11_rooms.lua — Sistema completo de Cartas de Sala (Room Deck / Requiem)
-- Segue o Extended Rulebook oficial:
--   • 1 Sala revelada no setup (ligado por padrao).
--   • Na End Phase, se algum monstro morreu no turno, o jogador ativo pode
--     escolher descartar e trocar a Sala ativa (repondo imediatamente do deck)
--     ou manter a Sala atual.
--   • Aplica automaticamente efeitos das Salas ativas (descontos, rolagens,
--     triggers de inicio de turno, ao matar monstros e Dice Rooms 1..6).
-- ============================================================================

FS4 = FS4 or {}

do
    local Rooms = {}

    local function normName(name)
        return tostring(name or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    end

    -- Efeitos automatizados das principais Cartas de Sala (Requiem)
    local ROOM_RULES = {
        ["blessing of steam"] = {
            shopDiscount = 5,
            desc = "Itens da Loja custam 5c a menos para todos os jogadores!"
        },
        ["blessing of greed"] = {
            onTurnStart = { kind = "gainCoins", amount = 1, desc = "Sala Blessing of Greed: +1c no inicio do turno" }
        },
        ["blessing of gluttony"] = {
            onTurnStart = { kind = "drawLoot", amount = 1, desc = "Sala Blessing of Gluttony: +1 Loot no inicio do turno" }
        },
        ["blessing of the sack"] = {
            onTurnStart = { kind = "extraLootPlay", amount = 1, desc = "Sala Blessing of the Sack: +1 jogada de Loot no turno" }
        },
        ["blessing of the inner eye"] = {
            onTurnStart = { kind = "extraAttack", amount = 1, desc = "Sala Blessing of the Inner Eye: +1 ataque extra no turno" }
        },
        ["isaac's blessing"] = {
            onTurnStart = { kind = "drawLoot", amount = 1, desc = "Sala Isaac's Blessing: +1 Loot extra no inicio do turno" }
        },
        ["maggy's blessing"] = {
            onTurnStart = { kind = "addTempLife", amount = 1, desc = "Sala Maggy's Blessing: +1 Vida ate o fim do turno" }
        },
        ["samson's blessing"] = {
            combatRollBonus = 1,
            desc = "Sala Samson's Blessing: +1 nas rolagens de ataque"
        },
        ["blind rage"] = {
            combatRollBonus = 1,
            desc = "Sala Blind Rage: +1 nas rolagens de ataque"
        },
        ["blood money"] = {
            onMonsterKilled = { kind = "gainCoins", amount = 2, desc = "Sala Blood Money: +2c quando um monstro morre" }
        },
        ["spoils of war"] = {
            onMonsterKilled = { kind = "drawLoot", amount = 1, desc = "Sala Spoils of War: +1 Loot quando um monstro morre" }
        },
        ["black champions"] = {
            onMonsterKilled = { kind = "reminder", desc = "Sala Black Champions: confira recompensa extra de campeoes!" }
        },
        ["red champions"] = {
            onMonsterKilled = { kind = "reminder", desc = "Sala Red Champions: confira recompensa extra de campeoes!" }
        },
        ["white champions"] = {
            onMonsterKilled = { kind = "reminder", desc = "Sala White Champions: confira recompensa extra de campeoes!" }
        },
        ["dice room!"]       = { onRollNumber = 1, desc = "Dice Room! (1): efeito disparado ao resolver uma rolagem 1!" },
        ["dice room!!"]      = { onRollNumber = 2, desc = "Dice Room!! (2): efeito disparado ao resolver uma rolagem 2!" },
        ["dice room!!!"]     = { onRollNumber = 3, desc = "Dice Room!!! (3): efeito disparado ao resolver uma rolagem 3!" },
        ["dice room!!!!"]    = { onRollNumber = 4, desc = "Dice Room!!!! (4): efeito disparado ao resolver uma rolagem 4!" },
        ["dice room!!!!!"]   = { onRollNumber = 5, desc = "Dice Room!!!!! (5): efeito disparado ao resolver uma rolagem 5!" },
        ["dice room!!!!!!"]  = { onRollNumber = 6, desc = "Dice Room!!!!!! (6): efeito disparado ao resolver uma rolagem 6!" },
        ["restock machine"]  = { onTurnStart = { kind = "reminder", desc = "Sala Restock Machine ativa — voce pode pagar para trocar itens da loja" } },
        ["greed looms"]      = { onTurnStart = { kind = "reminder", desc = "Sala Greed Looms ativa — verifique a condicao de moedas" } },
        ["heavy is the head"]= { onTurnStart = { kind = "reminder", desc = "Sala Heavy is the Head ativa — quem tem mais almas sofre efeito" } },
        ["pity for the poor"]= { onTurnStart = { kind = "reminder", desc = "Sala Pity for the Poor ativa — verifique quem tem menos moedas" } },
        ["tax for the mighty"]= { onTurnStart = { kind = "reminder", desc = "Sala Tax for the Mighty ativa — verifique quem tem mais moedas/itens" } }
    }

    function Rooms.isEnabled()
        return FS4.State.data.roomsEnabled ~= false
    end

    function Rooms.getActiveRoomCard()
        local cfg = FS4.Config.DECKS.ROOM
        if not cfg or not cfg.slotPos then return nil end
        return FS4.TableAPI.getTopCardAt(cfg.slotPos, FS4.Config.SLOT_RADIUS)
    end

    function Rooms.getActiveRoomName()
        local card = Rooms.getActiveRoomCard()
        if not FS4.TableAPI.isValid(card) then return nil end
        return FS4.TableAPI.getCardDisplayName(card, "Sala")
    end

    function Rooms.getActiveRule()
        if not Rooms.isEnabled() then return nil, nil end
        local name = Rooms.getActiveRoomName()
        if not name then return nil, nil end
        return ROOM_RULES[normName(name)], name
    end

    -- Revela 1 carta de Sala no slot ativo se estiver vazio
    function Rooms.revealInitialRoom(silent, callback)
        if not Rooms.isEnabled() then
            if callback then callback(nil) end
            return
        end
        local existing = Rooms.getActiveRoomCard()
        if FS4.TableAPI.isValid(existing) then
            if callback then callback(existing) end
            return
        end

        local cfg = FS4.Config.DECKS.ROOM
        FS4.TableAPI.drawTopToPosition("ROOM", cfg.slotPos, { 0, 180, 0 }, function(card)
            if FS4.TableAPI.isValid(card) and not silent then
                FS4.Notifier.notify({
                    category = "SISTEMA",
                    title = "Sala revelada: " .. FS4.TableAPI.getCardDisplayName(card, "Sala"),
                    reason = "Motivo: Baralho de Salas ativo — nova carta revelada no slot de Sala."
                })
            end
            if callback then callback(card) end
        end)
    end

    -- Descarta a Sala ativa atual e repoe imediatamente com a proxima do baralho
    function Rooms.discardAndReplace(clickedByColor, customReason, callback)
        local current = Rooms.getActiveRoomCard()
        local oldName = current and FS4.TableAPI.getCardDisplayName(current, "Sala") or nil
        if FS4.TableAPI.isValid(current) then
            FS4.TableAPI.discardCard(current, "ROOM", false)
        end

        Wait.time(function()
            local cfg = FS4.Config.DECKS.ROOM
            FS4.TableAPI.drawTopToPosition("ROOM", cfg.slotPos, { 0, 180, 0 }, function(newCard)
                local newName = FS4.TableAPI.getCardDisplayName(newCard, "Sala")
                local who = clickedByColor and FS4.Config.getPlayerLabel(clickedByColor) or "Mesa"
                FS4.Notifier.notify({
                    category = "SISTEMA",
                    title = "Nova Sala: " .. newName,
                    reason = customReason or (
                        "Motivo: " .. who .. (oldName and (" descartou " .. oldName .. " e") or "") ..
                        " revelou " .. newName .. "."
                    ),
                    color = clickedByColor
                })
                if callback then callback(newCard) end
            end)
        end, FS4.TableAPI.isValid(current) and 0.45 or 0.05)
    end

    -- Regra oficial do Extended Rulebook (End Phase):
    -- Se um monstro morreu neste turno, oferece ao jogador ativo escolher Trocar ou Manter a Sala!
    function Rooms.checkEndOfTurnRoomChoice(endingColor)
        if not Rooms.isEnabled() then return false end
        if not FS4.State.data.monsterDiedThisTurn then return false end

        local roomName = Rooms.getActiveRoomName() or "Sala Atual"
        FS4.State.data.pendingRoomChoice = {
            playerColor = endingColor,
            roomName = roomName
        }

        FS4.Notifier.notify({
            category = "SISTEMA",
            title = "Fim do Turno: pode trocar a Sala (" .. roomName .. ")",
            reason = "Motivo (Extended Rulebook): Como um monstro morreu neste turno, " ..
                     FS4.Config.getPlayerLabel(endingColor) .. " pode descartar a Sala atual ou mante-la.",
            color = endingColor
        })

        if FS4.HUD and FS4.HUD.refreshRoomPrompt then
            FS4.HUD.refreshRoomPrompt()
        end
        return true
    end

    function Rooms.resolveRoomChoice(shouldSwap, clickedByColor)
        local prc = FS4.State.data.pendingRoomChoice
        local ownerColor = (prc and prc.playerColor) or clickedByColor or FS4.State.data.activeColor
        FS4.State.data.pendingRoomChoice = nil
        FS4.State.data.monsterDiedThisTurn = false
        if FS4.HUD and FS4.HUD.refreshRoomPrompt then FS4.HUD.refreshRoomPrompt() end

        if shouldSwap then
            Rooms.discardAndReplace(
                ownerColor,
                "Motivo (End Phase): Um monstro morreu no turno e " .. FS4.Config.getPlayerLabel(ownerColor) .. " escolheu trocar a Sala.",
                function()
                    FS4.TurnEngine.completePassTurnAfterRoom(ownerColor)
                end
            )
        else
            FS4.Notifier.notify({
                category = "SISTEMA",
                title = "Sala mantida: " .. tostring((prc and prc.roomName) or Rooms.getActiveRoomName() or "Sala"),
                reason = "Motivo (End Phase): " .. FS4.Config.getPlayerLabel(ownerColor) .. " optou por manter a Sala atual.",
                color = ownerColor
            })
            FS4.TurnEngine.completePassTurnAfterRoom(ownerColor)
        end
    end

    function Rooms.toggleEnabled(clickedByColor)
        FS4.State.data.roomsEnabled = not Rooms.isEnabled()
        local status = Rooms.isEnabled() and "ATIVADO" or "DESATIVADO"
        FS4.Notifier.notify({
            category = "SISTEMA",
            title = "Baralho de Salas: " .. status,
            reason = "Motivo: Alterado por " .. FS4.Config.getPlayerLabel(clickedByColor) .. "."
        })
        if Rooms.isEnabled() then
            Rooms.revealInitialRoom(true)
        end
        if FS4.BoardButtons and FS4.BoardButtons.refreshCenterAndTurn then
            FS4.BoardButtons.refreshCenterAndTurn()
        end
    end

    -- ------------------------------------------------------------------------
    -- GANCHOS DE EFEITOS DA SALA ATIVA (LOJA, COMBATE, TURNO, DADOS)
    -- ------------------------------------------------------------------------
    function Rooms.getShopDiscount()
        local rule, name = Rooms.getActiveRule()
        if rule and rule.shopDiscount then
            return rule.shopDiscount, name
        end
        return 0, nil
    end

    function Rooms.getCombatRollBonus()
        local rule, name = Rooms.getActiveRule()
        if rule and rule.combatRollBonus then
            return rule.combatRollBonus, name
        end
        return 0, nil
    end

    function Rooms.onTurnStart(playerColor)
        local rule, name = Rooms.getActiveRule()
        if not rule or not rule.onTurnStart then return end
        local eff = rule.onTurnStart
        FS4.Stack.push({
            type = "TRIGGER",
            ownerColor = playerColor,
            title = "Sala: " .. name,
            details = "Motivo: Trigger de Inicio do Turno da Sala ativa (" .. name .. ") — " .. tostring(eff.desc or "") .. ".",
            effect = {
                kind = eff.kind,
                amount = eff.amount or 1,
                desc = eff.desc,
                targetColor = playerColor
            }
        })
    end

    function Rooms.onMonsterKilled(playerColor, monsterName)
        local rule, name = Rooms.getActiveRule()
        if not rule or not rule.onMonsterKilled then return end
        if FS4.CardEngine and FS4.CardEngine.executeEffect then
            FS4.CardEngine.executeEffect(rule.onMonsterKilled, playerColor, "Sala: " .. name)
        end
    end

    function Rooms.onRollResolved(playerColor, finalVal)
        local rule, name = Rooms.getActiveRule()
        if not rule or not rule.onRollNumber then return end
        if tonumber(finalVal) == tonumber(rule.onRollNumber) then
            FS4.Notifier.notify({
                category = "TRIGGER",
                title = "Sala disparada: " .. name .. " (rolagem " .. tostring(finalVal) .. ")",
                reason = "Motivo: " .. tostring(rule.desc or "Efeito da Dice Room ativado pelo resultado do dado."),
                color = playerColor
            })
        end
    end

    FS4.Rooms = Rooms
end
