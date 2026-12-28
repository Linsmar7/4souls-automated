-- ============================================================================
-- 06_hud_controller.lua — Controlador da HUD com visibilidade INDIVIDUAL por cor
-- ============================================================================

FS4 = FS4 or {}

do
    local HUD = {}

    local LOG_ROWS = 16        -- linhas fs4_log_row_N em global_ui.xml
    local LOG_ROW_HEIGHT = 66  -- altura de cada linha + espaco

    -- So envia ao TTS o que mudou: cada atualizacao de UI trafega para todos os jogadores
    local sent = {}

    function HUD.clearCache()
        sent = {}
    end

    local function send(key, val, fn)
        if sent[key] == val then return end
        local ok = pcall(fn)
        -- Enquanto o XML carrega o TTS ignora as chamadas; nao marca como enviado
        if ok and not UI.loading then sent[key] = val end
    end

    local function setAttr(id, attr, val)
        val = tostring(val)
        send(id .. "." .. attr, val, function() UI.setAttribute(id, attr, val) end)
    end

    local function setVal(id, text)
        text = tostring(text or "")
        send(id, text, function() UI.setValue(id, text) end)
    end

    -- Helper: calcula string "Blue|Red" de cores que tem um painel aberto individualmente
    local function buildVisibilityString(colorMap)
        local list = {}
        for _, c in ipairs(FS4.Config.COLORS) do
            if colorMap and colorMap[c] == true then
                table.insert(list, c)
            end
        end
        return table.concat(list, "|"), #list > 0
    end

    -- ------------------------------------------------------------------------
    -- BANNER RAPIDO DE AVISO (APENAS TITULO, 1.5s; MOTIVO FICA NO LOG/CHAT)
    -- ------------------------------------------------------------------------
    function HUD.showToast(category, title, accentHex, reason)
        reason = tostring(reason or ""):gsub("^Motivo%s*%b():%s*", ""):gsub("^Motivo:%s*", "")
        setVal("fs4_toast_reason", reason)
        setAttr("fs4_toast_accent", "color", accentHex or "#F4C542")
        setVal("fs4_toast_cat", tostring(category or "INFO"))
        setAttr("fs4_toast_cat", "color", accentHex or "#F4C542")
        setVal("fs4_toast_title", tostring(title or ""))
        setAttr("fs4_toast_panel", "active", "true")
    end

    function HUD.hideToast()
        setAttr("fs4_toast_panel", "active", "false")
    end

    -- Proxima acao de quem esta na vez, para ninguem precisar adivinhar o que falta
    local function nextActionHint(d)
        if FS4.Stack and FS4.Stack.count() > 0 then return "Resolva a Pilha" end
        if FS4.Combat and FS4.Combat.isActive() then return "Role o ataque" end
        if type(d.pendingRoomChoice) == "table" then return "Troque ou mantenha a Sala" end
        if (tonumber(d.mandatoryAttacksRemaining) or 0) > 0 or FS4.Combat.getRequiredTarget() then return "Ataque obrigatorio!" end
        local left = {}
        if (tonumber(d.lootPlaysRemaining) or 0) > 0 then table.insert(left, "jogue Loot") end
        if (tonumber(d.shopBuysRemaining) or 0) > 0 then table.insert(left, "compre") end
        if (tonumber(d.attacksRemaining) or 0) > 0 or d.freeDeckAttacks or FS4.TreasuresExtra.hasUnlimitedAttacks(d.activeColor) then table.insert(left, "ataque") end
        if #left == 0 then return "Passe o turno", true end
        return "Pode: " .. table.concat(left, ", ")
    end

    -- ------------------------------------------------------------------------
    -- FAIXA COMPACTA DE TURNO (ABAIXO DO MENU NATIVO DO TTS)
    -- ------------------------------------------------------------------------
    function HUD.refreshTopBar()
        local d = FS4.State.data

        -- Mostra AutoLoot SOMENTE para o dono da sala (Host)
        local hostVis = {}
        for _, p in ipairs(Player.getPlayers()) do
            if p.host and p.color and p.color ~= "" then
                table.insert(hostVis, p.color)
            end
        end
        if #hostVis > 0 then
            setAttr("fs4_btn_autodraw", "visibility", table.concat(hostVis, "|"))
            setAttr("fs4_btn_autodraw", "active", "true")
        else
            setAttr("fs4_btn_autodraw", "active", "false")
        end

        if FS4.CharDraft and FS4.CharDraft.isGameDraftActive and FS4.CharDraft.isGameDraftActive() then
            local statusText = FS4.CharDraft.getGameDraftStatusText()
            setAttr("fs4_turn_badge", "color", "#C084FC")
            setVal("fs4_turn_title", "ESCOLHA DE PERSONAGENS")
            setVal("fs4_counters_text", statusText)
            setAttr("fs4_btn_start", "active", "false")
            setAttr("fs4_btn_endturn", "active", "false")
        elseif not d.started then
            setAttr("fs4_turn_badge", "color", "#6E5A48")
            setVal("fs4_turn_title", "FOUR SOULS PT-BR  •  PRONTO")
            setVal("fs4_counters_text", "Host: clique em 'Iniciar Partida' (sorteia 3 personagens)")
            setAttr("fs4_btn_start", "active", "true")
            setAttr("fs4_btn_endturn", "active", "false")
        else
            local activeColor = d.activeColor
            local hex = FS4.Config.getColorHex(activeColor)
            local playerLabel = FS4.Config.getPlayerLabel(activeColor)

            setAttr("fs4_turn_badge", "color", hex)
            setVal("fs4_turn_title", "T#" .. tostring(d.turnNumber) .. " • " .. string.upper(playerLabel))
            local roomNote = (d.roomsEnabled and d.monsterDiedThisTurn) and "  •  Sala!" or ""
            local atkRem = math.max(0, tonumber(d.attacksRemaining) or 0)
            local atkMax = math.max(1, tonumber(d.attacksMax) or 1)
            local mandNote = ((tonumber(d.mandatoryAttacksRemaining) or 0) > 0 or FS4.Combat.getRequiredTarget()) and " (Obrig.!)" or ""
            setVal(
                "fs4_counters_text",
                "Loot " .. tostring(math.max(0, tonumber(d.lootPlaysRemaining) or 0)) .. "/" .. tostring(d.lootPlaysMax) ..
                "  •  Loja " .. tostring(d.shopBuysRemaining) .. "/" .. tostring(d.shopBuysMax) ..
                "  •  Ataque " .. (FS4.TreasuresExtra.hasUnlimitedAttacks(activeColor) and "livre" or (tostring(atkRem) .. "/" .. tostring(atkMax))) .. mandNote .. roomNote
            )
            setAttr("fs4_btn_start", "active", "false")
            setAttr("fs4_btn_endturn", "active", "true")
            local hint, done = nextActionHint(d)
            setVal("fs4_hint_text", hint)
            setAttr("fs4_btn_endturn", "colors", done and "#2B7A34|#369440|#1E5A25|#2C3A2E" or "#B86B28|#D47D32|#8E501C|#4A3A2E")
        end
        setAttr("fs4_hint_text", "active", d.started and "true" or "false")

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
        -- Desligado sem querer, o Loot do turno para de vir: deixa o botao vermelho
        setAttr("fs4_btn_autodraw", "colors", d.autoDrawOnTurnStart and "#2A2320|#3D332E|#1D1816|#181412" or "#9E2A2B|#BC3637|#7A1F20|#3D2626")
    end

    -- ------------------------------------------------------------------------
    -- PAINEL VISUAL DA PILHA (LIFO — SLOT 1 = TOPO, COM X INDIVIDUAL)
    -- ------------------------------------------------------------------------
    function HUD.refreshStack()
        local d = FS4.State.data
        local items = d.stack or {}
        local count = #items
        local vis, isOpen = buildVisibilityString(d.stackOpenByColor)

        setAttr("fs4_stack_panel", "visibility", vis)
        setAttr("fs4_stack_panel", "active", isOpen and "true" or "false")
        if not isOpen then return end

        setVal("fs4_stack_header", "PILHA (" .. tostring(count) .. ") • TOPO RESOLVE PRIMEIRO")
        setAttr("fs4_stack_empty", "active", (count == 0) and "true" or "false")

        local topItem = count > 0 and items[count] or nil
        local topIsRoll = topItem ~= nil and topItem.type == "ROLAGEM"
        setAttr("fs4_stack_roll_bar", "active", topIsRoll and "true" or "false")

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
                setAttr("fs4_stack_up_" .. tostring(slotIdx), "active", (itemIdx < count) and "true" or "false")
                setAttr("fs4_stack_dn_" .. tostring(slotIdx), "active", (itemIdx > 1) and "true" or "false")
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

    -- Cada jogador abre e fecha a propria janela da Pilha
    function HUD.toggleStack(color)
        if not FS4.Config.isValidPlayerColor(color) then return end
        local open = FS4.State.data.stackOpenByColor
        open[color] = not open[color]
        HUD.refreshStack()
    end

    function HUD.refreshShop()
        if FS4.BoardButtons and FS4.BoardButtons.refreshShop then
            FS4.BoardButtons.refreshShop()
        end
    end

    -- ------------------------------------------------------------------------
    -- PAINEL DE LOG INDIVIDUAL POR JOGADOR (visibility="Blue|Red...")
    -- ------------------------------------------------------------------------
    function HUD.refreshLog()
        local d = FS4.State.data
        local vis, anyOpen = buildVisibilityString(d.logOpenByColor)
        setAttr("fs4_log_panel", "visibility", vis)
        setAttr("fs4_log_panel", "active", anyOpen and "true" or "false")
        if not anyOpen then return end

        local entries = d.log or {}
        local shown = math.min(#entries, LOG_ROWS)
        setAttr("fs4_log_empty", "active", (shown == 0) and "true" or "false")
        setAttr("fs4_log_list", "height", math.max(1, shown) * LOG_ROW_HEIGHT)

        for i = 1, LOG_ROWS do
            local e = entries[i]
            local n = tostring(i)
            setAttr("fs4_log_row_" .. n, "active", e and "true" or "false")
            if e then
                local cat = tostring(e.category or "INFO")
                local accent = e.accentHex or "#F4C542"
                -- O painel ja separa titulo e motivo; o prefixo "Motivo:" so repetiria a informacao
                local reason = tostring(e.reason or ""):gsub("^Motivo%s*%b():%s*", ""):gsub("^Motivo:%s*", "")
                setAttr("fs4_log_row_" .. n, "color", (cat == "TURNO") and "#3A2C1CFF" or "#1E1916FF")
                setAttr("fs4_log_bar_" .. n, "color", accent)
                setAttr("fs4_log_meta_" .. n, "color", accent)
                setVal("fs4_log_meta_" .. n, ((e.turn and e.turn > 0) and ("Turno " .. tostring(e.turn) .. "\n") or "") .. cat)
                setVal("fs4_log_title_" .. n, e.title)
                setVal("fs4_log_reason_" .. n, reason)
            end
        end
    end

    -- ------------------------------------------------------------------------
    -- COMBATE ATIVO, RECOMPENSA (SO PRO KILLER), SALA (SO PRO ATIVO), MALDICAO
    -- ------------------------------------------------------------------------
    function HUD.refreshCombat()
        if FS4.Combat and FS4.Combat.syncMonsterHP then FS4.Combat.syncMonsterHP() end
        local c = FS4.Combat and FS4.Combat.getCurrent() or { active = false }
        local active = c.active == true
        setAttr("fs4_combat_bar", "active", active and "true" or "false")
        if active then
            local attacker = FS4.Config.getPlayerLabel(c.attackerColor)
            local needed, monsterAtk = FS4.Combat.getShownStats(c)
            setVal(
                "fs4_combat_info",
                attacker .. " vs " .. tostring(c.monsterName or "Monstro") ..
                "  •  HP " .. tostring(c.monsterHP or "?") ..
                "  •  Precisa " .. tostring(needed) .. "+" ..
                "  •  ATK " .. tostring(monsterAtk)
            )
        end
    end

    -- "Atacar Jogador": so aparece quando o jogador da vez pode atacar alguem
    function HUD.refreshAttackPlayer()
        local color = FS4.State.data.activeColor
        local show = FS4.PlayerFights.canDeclare(color)
        if show then
            -- Cor da vez sem ninguem sentado: qualquer um ve (o Host joga por ela)
            setAttr("fs4_pvp_bar", "visibility", Player[color] and Player[color].seated and color or "")
        end
        setAttr("fs4_pvp_bar", "active", show and "true" or "false")
    end

    function HUD.refreshReward()
        local pr = FS4.State.data.pendingReward
        local active = type(pr) == "table" and FS4.Config.isValidPlayerColor(pr.playerColor)
        setAttr("fs4_reward_panel", "visibility", active and pr.playerColor or "")
        setAttr("fs4_reward_panel", "active", active and "true" or "false")
        if active then
            local who = FS4.Config.getPlayerLabel(pr.playerColor)
            setVal("fs4_reward_title", "RECOMPENSA: " .. tostring(pr.monsterName or "Monstro") .. "  ->  " .. who)
        end
    end

    function HUD.refreshRoomPrompt()
        local prc = FS4.State.data.pendingRoomChoice
        local active = type(prc) == "table" and FS4.Config.isValidPlayerColor(prc.playerColor)
        setAttr("fs4_room_prompt", "visibility", active and prc.playerColor or "")
        setAttr("fs4_room_prompt", "active", active and "true" or "false")
        if active then
            local who = FS4.Config.getPlayerLabel(prc.playerColor)
            setVal("fs4_room_prompt_title", "FIM DO TURNO (" .. who .. ") • SALA: " .. tostring(prc.roomName or "Sala") .. " — TROCAR?")
        end
    end

    function HUD.refreshCursePicker()
        local pc = FS4.State.data.pendingCurse
        local active = type(pc) == "table" and FS4.Config.isValidPlayerColor(pc.ownerColor)
        setAttr("fs4_curse_panel", "visibility", active and pc.ownerColor or "")
        setAttr("fs4_curse_panel", "active", active and "true" or "false")
        if not active then return end

        setVal("fs4_curse_title", "MALDICAO: " .. tostring(pc.curseName or "Maldicao") .. " — ESCOLHA O ALVO")
        local players = (#(FS4.State.data.activePlayers or {}) > 0) and FS4.State.data.activePlayers or FS4.Config.COLORS
        for i = 1, 6 do
            local color = players[i]
            local btnId = "fs4_curse_btn_" .. tostring(i)
            if color and FS4.Config.isValidPlayerColor(color) then
                setAttr(btnId, "active", "true")
                local selfTag = (color == pc.ownerColor) and " (Voce)" or ""
                setVal("fs4_curse_txt_" .. tostring(i), FS4.Config.getPlayerLabel(color) .. selfTag)
            else
                setAttr(btnId, "active", "false")
            end
        end
    end

    -- ------------------------------------------------------------------------
    -- PENALIDADE DE MORTE INDIVIDUAL (6 PAINEIS SEPARADOS — 1 POR COR!)
    -- ------------------------------------------------------------------------
    function HUD.refreshDeathForColor(color)
        if not FS4.Config.isValidPlayerColor(color) then return end
        local pd = FS4.State.data.pendingDeaths and FS4.State.data.pendingDeaths[color]
        local panelId = "fs4_death_panel_" .. color
        local active = type(pd) == "table"

        setAttr(panelId, "active", active and "true" or "false")
        if not active then return end

        local who = FS4.Config.getPlayerLabel(color)
        setVal("fs4_death_title_" .. color, "PENALIDADE DE MORTE  •  " .. string.upper(who))
        local itemSt = pd.destroyedItem and "OK: Item destruido" or "Escolha 1 Item abaixo"
        if not pd.destroyedItem and FS4.Treasures.isShadowChoosing(color) then itemSt = "Sombra: " .. FS4.Config.getPlayerLabel(pd.shadow) .. " escolhe o item" end
        if pd.giveTo then
            itemSt = pd.itemPaid and ("OK: Item dado a " .. FS4.Config.getPlayerLabel(pd.giveTo)) or pd.destroyedItem and "OK: Sem item para dar"
                or ("Escolha 1 Item para dar a " .. FS4.Config.getPlayerLabel(pd.giveTo))
        end
        local lootSt = pd.discardedLoot and "OK: Loot descartado" or "Escolha 1 Loot abaixo"
        setVal("fs4_death_status_" .. color, "OK: Virado e -1c  |  " .. itemSt .. "  |  " .. lootSt)

        -- 5 botoes por linha; linhas extras (ate 3) so aparecem quando precisa
        local extraRows = 0
        for kind, list in pairs({ item = pd.items or {}, loot = pd.loots or {} }) do
            for row = 2, 3 do
                local show = #list > (row - 1) * 5
                if show then extraRows = extraRows + 1 end
                setAttr("fs4_death_" .. kind .. "row_" .. color .. "_" .. tostring(row), "active", show and "true" or "false")
            end
        end
        setAttr(panelId, "height", 216 + extraRows * 33)

        local items = pd.items or {}
        setAttr("fs4_death_noitems_" .. color, "active", (#items == 0) and "true" or "false")
        for i = 1, 15 do
            local bId = "fs4_death_item_" .. color .. "_" .. tostring(i)
            if items[i] then
                setAttr(bId, "active", "true")
                setVal("fs4_death_item_txt_" .. color .. "_" .. tostring(i), items[i].name)
            else
                setAttr(bId, "active", "false")
            end
        end

        local loots = pd.loots or {}
        setAttr("fs4_death_noloots_" .. color, "active", (#loots == 0) and "true" or "false")
        for i = 1, 15 do
            local bId = "fs4_death_loot_" .. color .. "_" .. tostring(i)
            if loots[i] then
                setAttr(bId, "active", "true")
                setVal("fs4_death_loot_txt_" .. color .. "_" .. tostring(i), loots[i].name)
            else
                setAttr(bId, "active", "false")
            end
        end
    end

    function HUD.refreshAllDeaths()
        for _, color in ipairs(FS4.Config.COLORS) do
            HUD.refreshDeathForColor(color)
        end
    end

    -- ------------------------------------------------------------------------
    -- ESCOLHA DE 3 PERSONAGENS ALEATORIOS (6 PAINEIS INDIVIDUAIS — 1 POR COR!)
    -- ------------------------------------------------------------------------
    function HUD.refreshDraftForColor(color)
        if not FS4.Config.isValidPlayerColor(color) then return end
        local draft = FS4.State.data.pendingDrafts and FS4.State.data.pendingDrafts[color]
        local panelId = "fs4_draft_panel_" .. color
        local active = type(draft) == "table" and type(draft.options) == "table" and #draft.options > 0

        setAttr(panelId, "active", active and "true" or "false")
        if not active then return end

        for i = 1, 3 do
            local opt = draft.options[i]
            local btnId = "fs4_draft_opt_" .. color .. "_" .. tostring(i)
            if opt then
                setAttr(btnId, "active", "true")
                setVal("fs4_draft_txt_" .. color .. "_" .. tostring(i), tostring(i) .. ") " .. opt.nome .. "  •  Item: " .. tostring(opt.item))
            else
                setAttr(btnId, "active", "false")
            end
        end
    end

    function HUD.refreshAllDrafts()
        for _, color in ipairs(FS4.Config.COLORS) do
            HUD.refreshDraftForColor(color)
        end
    end

    -- ------------------------------------------------------------------------
    -- PLACAR INDIVIDUAL POR JOGADOR (visibility="Blue|Red...")
    -- ------------------------------------------------------------------------
    function HUD.refreshScore()
        local d = FS4.State.data
        local vis, anyOpen = buildVisibilityString(d.scoreOpenByColor)
        setAttr("fs4_score_panel", "visibility", vis)
        setAttr("fs4_score_panel", "active", anyOpen and "true" or "false")
        if not anyOpen then return end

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

    function HUD.refreshChoiceForColor(color)
        if not FS4.Config.isValidPlayerColor(color) then return end
        local pc = FS4.State.data.pendingChoices and FS4.State.data.pendingChoices[color]
        local panelId = "fs4_choice_panel_" .. color
        local active = type(pc) == "table" and type(pc.choices) == "table" and #pc.choices > 0
        setAttr(panelId, "active", active and "true" or "false")
        if not active then return end

        setVal("fs4_choice_title_" .. color, string.upper(tostring(pc.cardName or "CARTA")) .. " — ESCOLHA")
        for i = 1, 4 do
            local ch = pc.choices[i]
            local btnId = "fs4_choice_btn_" .. color .. "_" .. tostring(i)
            if ch then
                setAttr(btnId, "active", "true")
                setVal("fs4_choice_txt_" .. color .. "_" .. tostring(i), tostring(ch.label or ("Opcao " .. tostring(i))))
            else
                setAttr(btnId, "active", "false")
            end
        end
    end

    function HUD.refreshAllChoices()
        for _, color in ipairs(FS4.Config.COLORS) do
            HUD.refreshChoiceForColor(color)
        end
    end

    -- Janela de olhar cartas (10d_deck_look)
    local LOOK_ROWS = 15
    function HUD.refreshLookForColor(color)
        if not FS4.Config.isValidPlayerColor(color) then return end
        local look = (FS4.State.data.looks or {})[color]
        local panelId = "fs4_look_panel_" .. color
        setAttr(panelId, "active", look and "true" or "false")
        if not look then return end

        setAttr(panelId, "height", tostring(118 + 32 * #look.cards))
        setVal("fs4_look_title_" .. color, string.upper(tostring(look.title)))
        local hint = "Olhe as cartas na mesa (ALT aumenta)."
        if look.pick and look.pick.optional then hint = "Clique no botao de uma carta para escolhe-la, se quiser."
        elseif look.pick then hint = "Clique no botao da carta que voce quer escolher."
        elseif look.reorder then hint = "A 1a fica no topo. Use as setas para mudar a ordem."
        elseif #(look.dests or {}) > 1 then hint = "Clique no destino para trocar." end
        setVal("fs4_look_hint_" .. color, hint)
        for i = 1, LOOK_ROWS do
            local card = look.cards[i]
            local s = "_" .. color .. "_" .. tostring(i)
            setAttr("fs4_look_row" .. s, "active", card and "true" or "false")
            if card then
                setVal("fs4_look_name" .. s, tostring(i) .. ". " .. tostring(card.name))
                setAttr("fs4_look_up" .. s, "active", (look.reorder and i > 1) and "true" or "false")
                setAttr("fs4_look_down" .. s, "active", (look.reorder and i < #look.cards) and "true" or "false")
                local label = FS4.DeckLook.destLabel(look, card)
                setAttr("fs4_look_dest" .. s, "active", (label ~= "" and card.dest ~= "KEEP" or FS4.DeckLook.canToggle(look, card)) and "true" or "false")
                setAttr("fs4_look_dest" .. s, "interactable", FS4.DeckLook.canToggle(look, card) and "true" or "false")
                setVal("fs4_look_dtxt" .. s, label)
            end
        end
    end

    function HUD.refreshAllLooks()
        for _, color in ipairs(FS4.Config.COLORS) do HUD.refreshLookForColor(color) end
    end

    function HUD.refreshTargetForColor(color)
        if not FS4.Config.isValidPlayerColor(color) then return end
        local pt = FS4.State.data.pendingTargets and FS4.State.data.pendingTargets[color]
        local panelId = "fs4_target_panel_" .. color
        local active = type(pt) == "table"
        setAttr(panelId, "active", active and "true" or "false")
        if not active then return end

        setVal("fs4_target_title_" .. color, string.upper(tostring(pt.cardName or "CARTA")) .. " — ESCOLHA O ALVO")
        local mons = pt.monsters or {}
        setAttr("fs4_target_nomon_" .. color, "active", (#mons == 0) and "true" or "false")
        for i = 1, 5 do
            local btnId = "fs4_target_m_" .. color .. "_" .. tostring(i)
            if mons[i] then
                setAttr(btnId, "active", "true")
                setVal("fs4_target_m_txt_" .. color .. "_" .. tostring(i), mons[i].name)
            else
                setAttr(btnId, "active", "false")
            end
        end

        local pls = pt.players or {}
        for i = 1, 6 do
            local btnId = "fs4_target_p_" .. color .. "_" .. tostring(i)
            if pls[i] then
                setAttr(btnId, "active", "true")
                setVal("fs4_target_p_txt_" .. color .. "_" .. tostring(i), pls[i].name)
            else
                setAttr(btnId, "active", "false")
            end
        end
    end

    function HUD.refreshAllTargets()
        for _, color in ipairs(FS4.Config.COLORS) do
            HUD.refreshTargetForColor(color)
        end
    end

    local function refreshEverything()
        if FS4.CardEngine and FS4.CardEngine.checkGainedItems then FS4.Notifier.guard("Itens ganhos", FS4.CardEngine.checkGainedItems) end
        HUD.refreshTopBar()
        if FS4.MonstersExtra and FS4.MonstersExtra.forgetAbsent then FS4.MonstersExtra.forgetAbsent() end
        if FS4.GroupFights then FS4.GroupFights.sync() end
        if FS4.TreasuresExtra and FS4.TreasuresExtra.syncLifeBonus then FS4.TreasuresExtra.syncLifeBonus() end
        HUD.refreshCombat()
        HUD.refreshAttackPlayer()
        if FS4.Combat and FS4.Combat.refreshAttackCounters then FS4.Combat.refreshAttackCounters() end
        HUD.refreshStack()
        HUD.refreshReward()
        HUD.refreshRoomPrompt()
        HUD.refreshCursePicker()
        HUD.refreshAllDeaths()
        HUD.refreshAllDrafts()
        HUD.refreshAllChoices()
        HUD.refreshAllTargets()
        HUD.refreshAllLooks()
        HUD.refreshScore()
        HUD.refreshLog()
        if FS4.BoardButtons and FS4.BoardButtons.refreshAll then
            FS4.BoardButtons.refreshAll()
        end
    end

    function HUD.refreshAll()
        FS4.TableAPI.withScanCache(refreshEverything)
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
    local color = player and player.color or nil
    if FS4.TurnEngine.canAct(color, FS4.State.data.activeColor) then FS4.TurnEngine.passTurn(color) end
end

function FS4_UI_ToggleStack(player)
    FS4.HUD.toggleStack(player and player.color or nil)
end

function FS4_UI_ToggleLog(player)
    local color = player and player.color or nil
    if not FS4.Config.isValidPlayerColor(color) then return end
    FS4.State.data.logOpenByColor[color] = not FS4.State.data.logOpenByColor[color]
    FS4.HUD.refreshLog()
end

function FS4_UI_RemoveLastLog(player)
    FS4.State.removeLastLogEntry()
    FS4.HUD.refreshLog()
end

function FS4_UI_ClearLog(player)
    FS4.State.data.log = {}
    FS4.HUD.refreshLog()
end

function FS4_UI_ToggleAutoDraw(player)
    if player and not player.host then
        FS4.Notifier.warnPlayer(player.color, "Apenas o Host", "Somente o dono da sala pode alterar AutoLoot.")
        return
    end
    FS4.State.data.autoDrawOnTurnStart = not FS4.State.data.autoDrawOnTurnStart
    local status = FS4.State.data.autoDrawOnTurnStart and "ATIVADO" or "DESATIVADO"
    FS4.Notifier.notify({
        category = "SISTEMA",
        title = "Auto-Loot no Inicio do Turno: " .. status,
        reason = "Motivo: Alterado por " .. FS4.Config.getPlayerLabel(player and player.color or nil) .. "."
    })
    FS4.HUD.refreshTopBar()
end

-- Pilha (Stack)
function FS4_UI_StackResolveTop(player) FS4.Stack.resolveTop(player and player.color or nil) end
function FS4_UI_StackPauseAuto(player) FS4.Stack.cancelAutoResolve(false, player and player.color or nil) end
function FS4_UI_StackResolveAll(player) FS4.Stack.resolveAll(player and player.color or nil) end
function FS4_UI_StackCancelTop(player) FS4.Stack.cancelTop(player and player.color or nil) end
function FS4_UI_StackUndoTop(player) FS4.Stack.undoTop(player and player.color or nil) end
function FS4_UI_StackClearAll(player) FS4.Stack.clearAll(player and player.color or nil) end
function FS4_UI_StackRollMinus1(player) FS4.Stack.modifyTopRoll(-1, player and player.color or nil) end
function FS4_UI_StackRollPlus1(player) FS4.Stack.modifyTopRoll(1, player and player.color or nil) end
function FS4_UI_StackRollPlus2(player) FS4.Stack.modifyTopRoll(2, player and player.color or nil) end
function FS4_UI_StackReroll(player) FS4.Stack.rerollTop(player and player.color or nil) end

function FS4_UI_StackRemoveSlot(player, _, id)
    local slotIdx = tonumber(string.match(tostring(id or ""), "(%d+)$"))
    if slotIdx then
        FS4.Stack.removeByVisualSlot(slotIdx, player and player.color or nil)
    end
end

function FS4_UI_StackMoveUpSlot(player, _, id)
    local slotIdx = tonumber(string.match(tostring(id or ""), "(%d+)$"))
    if slotIdx then
        FS4.Stack.moveByVisualSlot(slotIdx, "up", player and player.color or nil)
    end
end

function FS4_UI_StackMoveDownSlot(player, _, id)
    local slotIdx = tonumber(string.match(tostring(id or ""), "(%d+)$"))
    if slotIdx then
        FS4.Stack.moveByVisualSlot(slotIdx, "down", player and player.color or nil)
    end
end

function FS4_UI_CycleAutoCombatRoll(player)
    local cur = tonumber(FS4.State.data.combatRollAutoSec) or 0
    local nextVal = (cur == 2.5) and 4 or ((cur >= 4) and 0 or 2.5)
    FS4.State.data.combatRollAutoSec = nextVal
    local label = (nextVal > 0) and (tostring(nextVal) .. "s") or "Manual (OFF)"
    FS4.Notifier.notify({
        category = "PILHA",
        title = "Auto-resolucao de rolagem: " .. label,
        reason = "Motivo: Alterado por " .. FS4.Config.getPlayerLabel(player and player.color or nil) .. "."
    })
    FS4.HUD.refreshStack()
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

-- Combate e Recompensas
function FS4_UI_CombatRoll(player)
    local color = player and player.color or nil
    if FS4.TurnEngine.canAct(color, FS4.Combat.getCurrent().attackerColor) then FS4.Combat.rollAttackDie(color) end
end
function FS4_UI_AttackPlayer(player)
    local color, active = player and player.color or nil, FS4.State.data.activeColor
    if FS4.TurnEngine.canAct(color, active) then FS4.PlayerFights.openAttackMenu(active) end
end
function FS4_UI_CombatEnd(player)
    local color = player and player.color or nil
    if FS4.TurnEngine.canAct(color, FS4.Combat.getCurrent().attackerColor) then
        FS4.Combat.endCombat("Encerrado por " .. FS4.Config.getPlayerLabel(color))
    end
end
function FS4_UI_RewardCoins3(player) FS4.Combat.claimQuickReward("moedas", 3, player and player.color or nil) end
function FS4_UI_RewardCoins5(player) FS4.Combat.claimQuickReward("moedas", 5, player and player.color or nil) end
function FS4_UI_RewardCoins7(player) FS4.Combat.claimQuickReward("moedas", 7, player and player.color or nil) end
function FS4_UI_RewardLoot1(player) FS4.Combat.claimQuickReward("loots", 1, player and player.color or nil) end
function FS4_UI_RewardLoot2(player) FS4.Combat.claimQuickReward("loots", 2, player and player.color or nil) end
function FS4_UI_RewardTreasure1(player) FS4.Combat.claimQuickReward("tesouros", 1, player and player.color or nil) end
function FS4_UI_RewardClose(player) FS4.Combat.closeRewardPanel() end

-- Penalidade de Morte Individual (por cor!)
function FS4_UI_DeathDestroyItem(player, _, id)
    local color, idx = string.match(tostring(id or ""), "^fs4_death_item_([A-Za-z]+)_(%d+)$")
    if color and idx then
        FS4.Combat.destroyItemForDeath(color, tonumber(idx))
    end
end

function FS4_UI_DeathDiscardLoot(player, _, id)
    local color, idx = string.match(tostring(id or ""), "^fs4_death_loot_([A-Za-z]+)_(%d+)$")
    if color and idx then
        FS4.Combat.discardChosenLootForDeath(color, tonumber(idx))
    end
end

function FS4_UI_DeathRefresh(player, _, id)
    local color = string.match(tostring(id or ""), "([A-Za-z]+)$") or (player and player.color)
    if color and FS4.State.data.pendingDeaths and FS4.State.data.pendingDeaths[color] then
        local pd = FS4.State.data.pendingDeaths[color]
        pd.items = FS4.Combat.getDeathItems(color)
        if pd.giveTo then pd.items = FS4.Combat.withoutCurses(pd.items) end
        pd.loots = FS4.Combat.getHandLootCards(color)
        FS4.HUD.refreshDeathForColor(color)
    end
end

function FS4_UI_DeathEndTurn(player, _, id)
    local color = string.match(tostring(id or ""), "([A-Za-z]+)$") or (player and player.color)
    if color and not FS4.Treasures.waitsForShadow(color) then FS4.Combat.closeDeathAssistant(color, true) end
end

function FS4_UI_DeathClose(player, _, id)
    local color = string.match(tostring(id or ""), "([A-Za-z]+)$") or (player and player.color)
    if color and not FS4.Treasures.waitsForShadow(color) then FS4.Combat.closeDeathAssistant(color, false) end
end

-- Draft de 3 Personagens Aleatorios (individual por cor!)
function FS4_UI_OpenDraft(player)
    local color = player and player.color or nil
    FS4.CharDraft.openDraft(color)
end

function FS4_UI_DraftPick(player, _, id)
    local color, idx = string.match(tostring(id or ""), "^fs4_draft_opt_([A-Za-z]+)_(%d+)$")
    if color and idx then
        FS4.CharDraft.pickOption(color, tonumber(idx))
    end
end

function FS4_UI_DraftReroll(player, _, id)
    local color = string.match(tostring(id or ""), "([A-Za-z]+)$") or (player and player.color)
    if color then FS4.CharDraft.openDraft(color) end
end

function FS4_UI_DraftClose(player, _, id)
    local color = string.match(tostring(id or ""), "([A-Za-z]+)$") or (player and player.color)
    if color then FS4.CharDraft.closeDraft(color) end
end

-- Placar Individual
function FS4_UI_ToggleScore(player)
    local color = player and player.color or nil
    if not FS4.Config.isValidPlayerColor(color) then return end
    FS4.State.data.scoreOpenByColor[color] = not FS4.State.data.scoreOpenByColor[color]
    FS4.HUD.refreshScore()
end

function FS4_UI_RefreshScore(player)
    FS4.TableAPI.checkVictory(nil)
    FS4.HUD.refreshScore()
end

-- Sala (somente jogador ativo)
function FS4_UI_RoomSwap(player) FS4.Rooms.resolveRoomChoice(true, player and player.color or nil) end
function FS4_UI_RoomKeep(player) FS4.Rooms.resolveRoomChoice(false, player and player.color or nil) end

-- Maldicao (somente jogador ativo escolhendo alvo, inclusive a si mesmo)
function FS4_UI_CursePickTarget(player, _, id)
    local idx = tonumber(string.match(tostring(id or ""), "(%d+)$"))
    if not idx then return end
    local players = (#(FS4.State.data.activePlayers or {}) > 0) and FS4.State.data.activePlayers or FS4.Config.COLORS
    local targetColor = players[idx]
    if targetColor then
        FS4.Combat.applyCurseToTarget(targetColor, player and player.color or nil)
    end
end

function FS4_UI_CurseClose(player)
    FS4.Combat.closeCursePicker()
end

-- Modal Individual de Multipla Escolha de Carta
function FS4_UI_ChoicePick(player, _, id)
    local color, idx = string.match(tostring(id or ""), "^fs4_choice_btn_([A-Za-z]+)_(%d+)$")
    if color and idx then
        FS4.CardEngine.pickChoice(color, tonumber(idx))
    end
end

function FS4_UI_ChoiceClose(player, _, id)
    local color = string.match(tostring(id or ""), "([A-Za-z]+)$") or (player and player.color)
    if color then FS4.CardEngine.closeChoice(color) end
end

-- Modal Individual de Escolha de Alvo (Monstro ou Jogador — ex: Bomba!)
function FS4_UI_TargetPick(player, _, id)
    local tType, color, idx = string.match(tostring(id or ""), "^fs4_target_([mp])_([A-Za-z]+)_(%d+)$")
    if tType and color and idx then
        FS4.CardEngine.applyPickedTarget(color, tType, tonumber(idx))
    end
end

function FS4_UI_TargetClose(player, _, id)
    local color = string.match(tostring(id or ""), "([A-Za-z]+)$") or (player and player.color)
    if color then FS4.CardEngine.closeTargetPicker(color) end
end

-- Ativar Personagem (gira fisicamente 90 graus e dispara habilidade automatica!)
function FS4_UI_ActivateChar(player)
    local color = player and player.color or FS4.State.data.activeColor
    if not FS4.Config.isValidPlayerColor(color) then return end
    local charObj = nil
    if type(PONTOS) == "table" and PONTOS[color] and PONTOS[color][1] then
        local p1 = PONTOS[color][1]
        charObj = FS4.TableAPI.getTopCardAt({ x = p1[1], y = p1[2], z = p1[3] }, 1.4)
        if FS4.TableAPI.isValid(charObj) then
            local rotY = (FS4.Config.COLOR_INFO[color] and FS4.Config.COLOR_INFO[color].rotY) or 0
            charObj.setRotationSmooth({ 0, (rotY + 90) % 360, FS4.TableAPI.sideZ(charObj) }, false, false)
        end
    end
    FS4.CardEngine.activateCharacter(color, charObj)
end
