-- ============================================================================
-- 06_hud_controller.lua — Controlador da HUD enxuta (Topo, Toast, Pilha e Log)
-- ============================================================================

FS4 = FS4 or {}

do
    local HUD = {}

    local function setAttr(id, attr, val)
        pcall(function()
            UI.setAttribute(id, attr, tostring(val))
        end)
    end

    local function setVal(id, text)
        pcall(function()
            UI.setValue(id, tostring(text or ""))
        end)
    end

    -- ------------------------------------------------------------------------
    -- BANNER RAPIDO DE AVISO (APENAS TITULO, 1.5s; MOTIVO FICA NO LOG/CHAT)
    -- ------------------------------------------------------------------------
    function HUD.showToast(category, title, accentHex)
        setAttr("fs4_toast_accent", "color", accentHex or "#F4C542")
        setVal("fs4_toast_cat", tostring(category or "INFO"))
        setAttr("fs4_toast_cat", "color", accentHex or "#F4C542")
        setVal("fs4_toast_title", tostring(title or ""))
        setAttr("fs4_toast_panel", "active", "true")
    end

    function HUD.hideToast()
        setAttr("fs4_toast_panel", "active", "false")
    end

    -- ------------------------------------------------------------------------
    -- FAIXA COMPACTA DE TURNO (ABAIXO DO MENU NATIVO DO TTS)
    -- ------------------------------------------------------------------------
    function HUD.refreshTopBar()
        local d = FS4.State.data

        if not d.started then
            setAttr("fs4_turn_badge", "color", "#6E5A48")
            setVal("fs4_turn_title", "FOUR SOULS PT-BR  •  PRONTO")
            setVal("fs4_counters_text", "Use 'Iniciar Partida' aqui ou na mesa")
            setAttr("fs4_btn_start", "active", "true")
            setAttr("fs4_btn_endturn", "active", "false")
        else
            local activeColor = d.activeColor
            local hex = FS4.Config.getColorHex(activeColor)
            local playerLabel = FS4.Config.getPlayerLabel(activeColor)

            setAttr("fs4_turn_badge", "color", hex)
            setVal("fs4_turn_title", "T#" .. tostring(d.turnNumber) .. " • " .. string.upper(playerLabel))
            setVal(
                "fs4_counters_text",
                "Loot " .. tostring(d.lootPlaysRemaining) .. "/" .. tostring(d.lootPlaysMax) ..
                "  •  Loja " .. tostring(d.shopBuysRemaining) .. "/" .. tostring(d.shopBuysMax)
            )
            setAttr("fs4_btn_start", "active", "false")
            setAttr("fs4_btn_endturn", "active", "true")
        end

        local stackCount = FS4.Stack and FS4.Stack.count() or 0
        setVal("fs4_btn_stack_txt", "Pilha (" .. tostring(stackCount) .. ")")
        if stackCount > 0 then
            setAttr("fs4_btn_stack", "colors", "#6E3D94|#884DB5|#522B70|#331C45")
            setAttr("fs4_btn_stack_txt", "color", "#FFFFFF")
        else
            setAttr("fs4_btn_stack", "colors", "#2A2320|#3D332E|#1D1816|#181412")
            setAttr("fs4_btn_stack_txt", "color", "#E6DDD3")
        end

        local autoDrawLabel = d.autoDrawOnTurnStart and "AutoLoot: ON" or "AutoLoot: OFF"
        setVal("fs4_btn_autodraw_txt", autoDrawLabel)
    end

    -- ------------------------------------------------------------------------
    -- PAINEL VISUAL DA PILHA (LIFO — SLOT 1 = TOPO)
    -- ------------------------------------------------------------------------
    function HUD.refreshStack()
        local d = FS4.State.data
        local items = d.stack or {}
        local count = #items
        local isOpen = d.stackOpen == true

        setAttr("fs4_stack_panel", "active", isOpen and "true" or "false")
        if not isOpen then return end

        setVal("fs4_stack_header", "PILHA (" .. tostring(count) .. ") • TOPO RESOLVE PRIMEIRO")
        setAttr("fs4_stack_empty", "active", (count == 0) and "true" or "false")

        local topItem = count > 0 and items[count] or nil
        local topIsRoll = topItem ~= nil and topItem.type == "ROLAGEM"
        setAttr("fs4_stack_roll_bar", "active", topIsRoll and "true" or "false")

        -- Preenche os 8 slots visiveis de cima (topo = items[count]) para baixo
        for slotIdx = 1, 8 do
            local itemIdx = count - (slotIdx - 1)
            local slotId = "fs4_stack_slot_" .. tostring(slotIdx)
            if itemIdx >= 1 then
                local item = items[itemIdx]
                setAttr(slotId, "active", "true")
                setAttr("fs4_stack_bar_" .. tostring(slotIdx), "color", FS4.Config.getColorHex(item.ownerColor))
                local prefix = (slotIdx == 1) and ("TOPO #" .. tostring(itemIdx)) or ("#" .. tostring(itemIdx))
                setVal("fs4_stack_tag_" .. tostring(slotIdx), prefix .. " " .. tostring(item.type or ""))
                setVal("fs4_stack_txt_" .. tostring(slotIdx), FS4.Stack.formatItemLabel(item))
            else
                setAttr(slotId, "active", "false")
            end
        end

        local autoRunning = FS4.Stack and FS4.Stack.isAutoResolving()
        if autoRunning then
            local rem = FS4.Stack.getAutoResolveRemaining()
            setVal("fs4_stack_resolve_txt", "Resolver (" .. tostring(rem) .. "s)")
            setAttr("fs4_btn_stack_pause", "active", "true")
            setAttr("fs4_btn_stack_all", "active", "false")
        else
            setVal("fs4_stack_resolve_txt", "Resolver Topo")
            setAttr("fs4_btn_stack_pause", "active", "false")
            setAttr("fs4_btn_stack_all", "active", "true")
        end

        setVal("fs4_stack_autodice_txt", d.autoStackDice and "Dados: ON" or "Dados: OFF")
        setVal("fs4_stack_autodrop_txt", d.autoStackDrops and "Loot: ON" or "Loot: OFF")
        local sec = tonumber(d.combatRollAutoSec) or 0
        local autoLabel = (sec > 0) and ("Auto-Dado: " .. tostring(sec) .. "s") or "Auto-Dado: OFF"
        setVal("fs4_stack_autocombat_txt", autoLabel)
    end

    function HUD.refreshShop()
        if FS4.BoardButtons and FS4.BoardButtons.refreshShop then
            FS4.BoardButtons.refreshShop()
        end
    end

    -- ------------------------------------------------------------------------
    -- PAINEL RETRATIL DE HISTORICO / LOG DE MOTIVOS (DIREITA)
    -- ------------------------------------------------------------------------
    function HUD.refreshLog()
        local d = FS4.State.data
        local isOpen = d.logOpen == true
        setAttr("fs4_log_panel", "active", isOpen and "true" or "false")
        if not isOpen then return end

        local entries = d.log or {}
        if #entries == 0 then
            setVal("fs4_log_body", "Nenhum evento registrado ainda.\nInicie a partida ou clique em um botao da mesa.")
            return
        end

        local lines = {}
        local limit = math.min(#entries, 15)
        for i = 1, limit do
            local e = entries[i]
            local turnTag = (e.turn and e.turn > 0) and ("T" .. tostring(e.turn) .. " ") or ""
            local line = turnTag .. "[" .. tostring(e.category or "INFO") .. "] " .. tostring(e.title or "")
            if e.reason and e.reason ~= "" then
                line = line .. "\n  " .. tostring(e.reason)
            end
            table.insert(lines, line)
        end

        setVal("fs4_log_body", table.concat(lines, "\n\n"))
    end

    function HUD.refreshCombat()
        local c = FS4.Combat and FS4.Combat.getCurrent() or { active = false }
        local active = c.active == true
        setAttr("fs4_combat_bar", "active", active and "true" or "false")
        if active then
            local attacker = FS4.Config.getPlayerLabel(c.attackerColor)
            setVal(
                "fs4_combat_info",
                attacker .. " vs " .. tostring(c.monsterName or "Monstro") ..
                "  •  HP " .. tostring(c.monsterHP or "?") ..
                "  •  Precisa " .. tostring(c.rollNeeded or 4) .. "+" ..
                "  •  ATK " .. tostring(c.monsterAtk or 1)
            )
        end
    end

    function HUD.refreshReward()
        local pr = FS4.State.data.pendingReward
        local active = type(pr) == "table"
        setAttr("fs4_reward_panel", "active", active and "true" or "false")
        if active then
            local who = FS4.Config.getPlayerLabel(pr.playerColor)
            setVal("fs4_reward_title", "RECOMPENSA: " .. tostring(pr.monsterName or "Monstro") .. "  ->  " .. who)
        end
    end

    function HUD.refreshDeath()
        local pd = FS4.State.data.pendingDeath
        local active = type(pd) == "table"
        setAttr("fs4_death_panel", "active", active and "true" or "false")
        if active then
            local who = FS4.Config.getPlayerLabel(pd.playerColor)
            setVal("fs4_death_title", "PENALIDADE DE MORTE  •  " .. string.upper(who))
            local lootStatus = pd.discardedLoot and "OK: 1 Loot descartado" or "Pendente: 1 Loot"
            setVal("fs4_death_checklist", "OK: Cartas viradas e -1c  |  " .. lootStatus .. "  |  Destrua 1 Item nao-eterno")
        end
    end

    function HUD.refreshScore()
        local d = FS4.State.data
        local isOpen = d.scoreOpen == true
        setAttr("fs4_score_panel", "active", isOpen and "true" or "false")
        if not isOpen then return end

        local goal = tonumber(d.winSouls) or FS4.Config.DEFAULT_WIN_SOULS
        local header = "PLACAR • META: " .. tostring(goal) .. " ALMAS"
        if d.winnerColor then
            header = "VENCEDOR: " .. string.upper(FS4.Config.getPlayerLabel(d.winnerColor))
        end
        setVal("fs4_score_header", header)

        local players = (#(d.activePlayers or {}) > 0) and d.activePlayers or FS4.Config.COLORS
        for i = 1, 6 do
            local color = players[i]
            local rowId = "fs4_score_row_" .. tostring(i)
            if color and FS4.Config.isValidPlayerColor(color) then
                setAttr(rowId, "active", "true")
                setAttr("fs4_score_bar_" .. tostring(i), "color", FS4.Config.getColorHex(color))
                local prefix = (d.activeColor == color) and "> " or ""
                setVal("fs4_score_name_" .. tostring(i), prefix .. FS4.Config.getPlayerLabel(color))

                local hp = FS4.TableAPI.getLife(color)
                local atk = FS4.TableAPI.getAttack(color)
                local coins = FS4.TableAPI.getCoins(color)
                local hand = FS4.TableAPI.getHandCount(color)
                local souls = FS4.TableAPI.countPlayerSouls(color)
                setVal(
                    "fs4_score_stats_" .. tostring(i),
                    "HP:" .. tostring(hp) ..
                    "  ATK:" .. tostring(atk) ..
                    "  " .. tostring(coins) .. "c" ..
                    "  Mao:" .. tostring(hand) ..
                    "  Almas:" .. tostring(souls) .. "/" .. tostring(goal)
                )
            else
                setAttr(rowId, "active", "false")
            end
        end
    end

    function HUD.refreshRoomPrompt()
        local prc = FS4.State.data.pendingRoomChoice
        local active = type(prc) == "table"
        setAttr("fs4_room_prompt", "active", active and "true" or "false")
        if active then
            local who = FS4.Config.getPlayerLabel(prc.playerColor)
            setVal("fs4_room_prompt_title", "FIM DO TURNO (" .. who .. ") • SALA: " .. tostring(prc.roomName or "Sala") .. " — TROCAR?")
        end
    end

    function HUD.refreshAll()
        HUD.refreshTopBar()
        HUD.refreshCombat()
        HUD.refreshStack()
        HUD.refreshReward()
        HUD.refreshDeath()
        HUD.refreshRoomPrompt()
        HUD.refreshScore()
        HUD.refreshLog()
        if FS4.BoardButtons and FS4.BoardButtons.refreshAll then
            FS4.BoardButtons.refreshAll()
        end
    end

    FS4.HUD = HUD
end

-- ============================================================================
-- CALLBACKS GLOBAIS EXPOSTOS PARA A XML UI
-- ============================================================================

function FS4_UI_StartGame(player)
    FS4.TurnEngine.startGame(player and player.color or nil)
end

function FS4_UI_EndTurn(player)
    FS4.TurnEngine.passTurn(player and player.color or nil)
end

function FS4_UI_ToggleStack(player)
    FS4.State.data.stackOpen = not FS4.State.data.stackOpen
    FS4.HUD.refreshStack()
end

function FS4_UI_ToggleLog(player)
    FS4.State.data.logOpen = not FS4.State.data.logOpen
    FS4.HUD.refreshLog()
end

function FS4_UI_ToggleAutoDraw(player)
    FS4.State.data.autoDrawOnTurnStart = not FS4.State.data.autoDrawOnTurnStart
    local status = FS4.State.data.autoDrawOnTurnStart and "ATIVADO" or "DESATIVADO"
    FS4.Notifier.notify({
        category = "SISTEMA",
        title = "Auto-Loot no Inicio do Turno: " .. status,
        reason = "Motivo: Alterado por " .. FS4.Config.getPlayerLabel(player and player.color or nil) .. "."
    })
    FS4.HUD.refreshTopBar()
end

function FS4_UI_ClearLog(player)
    FS4.State.data.log = {}
    FS4.HUD.refreshLog()
end

-- Callbacks da Pilha (Stack)
function FS4_UI_StackResolveTop(player)
    FS4.Stack.resolveTop(player and player.color or nil)
end

function FS4_UI_StackPauseAuto(player)
    FS4.Stack.cancelAutoResolve(false, player and player.color or nil)
end

function FS4_UI_CycleAutoCombatRoll(player)
    local cur = tonumber(FS4.State.data.combatRollAutoSec) or 0
    local nextVal = 2.5
    if cur == 2.5 then
        nextVal = 4
    elseif cur >= 4 then
        nextVal = 0
    else
        nextVal = 2.5
    end
    FS4.State.data.combatRollAutoSec = nextVal
    local label = (nextVal > 0) and (tostring(nextVal) .. "s") or "Manual (OFF)"
    FS4.Notifier.notify({
        category = "PILHA",
        title = "Auto-resolucao de rolagem: " .. label,
        reason = "Motivo: Alterado por " .. FS4.Config.getPlayerLabel(player and player.color or nil) .. "."
    })
    FS4.HUD.refreshStack()
end

function FS4_UI_StackResolveAll(player)
    FS4.Stack.resolveAll(player and player.color or nil)
end

function FS4_UI_StackCancelTop(player)
    FS4.Stack.cancelTop(player and player.color or nil)
end

function FS4_UI_StackUndoTop(player)
    FS4.Stack.undoTop(player and player.color or nil)
end

function FS4_UI_StackRollMinus1(player)
    FS4.Stack.modifyTopRoll(-1, player and player.color or nil)
end

function FS4_UI_StackRollPlus1(player)
    FS4.Stack.modifyTopRoll(1, player and player.color or nil)
end

function FS4_UI_StackRollPlus2(player)
    FS4.Stack.modifyTopRoll(2, player and player.color or nil)
end

function FS4_UI_StackReroll(player)
    FS4.Stack.rerollTop(player and player.color or nil)
end

function FS4_UI_StackAddItem(player)
    local color = player and player.color or FS4.State.data.activeColor
    FS4.Stack.push({
        type = "ITEM",
        ownerColor = color,
        title = "Ativacao de Item / Efeito",
        details = "Motivo: " .. FS4.Config.getPlayerLabel(color) .. " ativou um item ou efeito pago na Pilha."
    })
end

function FS4_UI_StackAddLoot(player)
    local color = player and player.color or FS4.State.data.activeColor
    FS4.Stack.push({
        type = "LOOT",
        ownerColor = color,
        title = "Resposta de Loot",
        details = "Motivo: " .. FS4.Config.getPlayerLabel(color) .. " adicionou uma carta de Loot em resposta na Pilha."
    })
end

function FS4_UI_StackAddTrigger(player)
    local color = player and player.color or FS4.State.data.activeColor
    FS4.Stack.push({
        type = "TRIGGER",
        ownerColor = color,
        title = "Trigger de Carta / Monstro",
        details = "Motivo: " .. FS4.Config.getPlayerLabel(color) .. " empilhou um efeito engatilhado."
    })
end

function FS4_UI_ToggleAutoStackDice(player)
    FS4.State.data.autoStackDice = not FS4.State.data.autoStackDice
    FS4.HUD.refreshStack()
end

function FS4_UI_ToggleAutoStackDrops(player)
    FS4.State.data.autoStackDrops = not FS4.State.data.autoStackDrops
    FS4.HUD.refreshStack()
end

-- Callbacks de Combate, Recompensa e Morte
function FS4_UI_CombatRoll(player)
    FS4.Combat.rollAttackDie(player and player.color or nil)
end

function FS4_UI_CombatEnd(player)
    FS4.Combat.endCombat("Encerrado por " .. FS4.Config.getPlayerLabel(player and player.color or nil))
end

function FS4_UI_RewardCoins3(player) FS4.Combat.claimQuickReward("moedas", 3, player and player.color or nil) end
function FS4_UI_RewardCoins5(player) FS4.Combat.claimQuickReward("moedas", 5, player and player.color or nil) end
function FS4_UI_RewardCoins7(player) FS4.Combat.claimQuickReward("moedas", 7, player and player.color or nil) end
function FS4_UI_RewardLoot1(player) FS4.Combat.claimQuickReward("loots", 1, player and player.color or nil) end
function FS4_UI_RewardLoot2(player) FS4.Combat.claimQuickReward("loots", 2, player and player.color or nil) end
function FS4_UI_RewardTreasure1(player) FS4.Combat.claimQuickReward("tesouros", 1, player and player.color or nil) end
function FS4_UI_RewardClose(player) FS4.Combat.closeRewardPanel() end

function FS4_UI_DeathDiscardLoot(player)
    FS4.Combat.discardOneLootForDeath(player and player.color or nil)
end

function FS4_UI_DeathEndTurn(player)
    FS4.Combat.closeDeathAssistant(true, player and player.color or nil)
end

function FS4_UI_DeathClose(player)
    FS4.Combat.closeDeathAssistant(false, player and player.color or nil)
end

function FS4_UI_ToggleScore(player)
    FS4.State.data.scoreOpen = not FS4.State.data.scoreOpen
    FS4.HUD.refreshScore()
end

function FS4_UI_RefreshScore(player)
    FS4.TableAPI.checkVictory(nil)
    FS4.HUD.refreshScore()
end

function FS4_UI_RoomSwap(player)
    FS4.Rooms.resolveRoomChoice(true, player and player.color or nil)
end

function FS4_UI_RoomKeep(player)
    FS4.Rooms.resolveRoomChoice(false, player and player.color or nil)
end
