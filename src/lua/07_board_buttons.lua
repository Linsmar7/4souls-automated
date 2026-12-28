-- ============================================================================
-- 07_board_buttons.lua — Botoes 3D integrados diretamente na mesa do jogo
-- ============================================================================

FS4 = FS4 or {}

do
    local BoardButtons = {}

    local function getAnchor(guid)
        local obj = getObjectFromGUID(guid)
        if obj and not obj.isDestroyed() then
            return obj
        end
        return nil
    end

    -- ------------------------------------------------------------------------
    -- ATUALIZACAO DOS BOTOES 3D DA LOJA (TOPO + SLOTS 1..5 + PRECO/REPOR)
    -- ------------------------------------------------------------------------
    function BoardButtons.refreshShop()
        local price = math.max(0, tonumber(FS4.State.data.shopPrice) or 10)
        local activeSlots = math.min(5, math.max(1, FS4.State.data.shopSlotsCount or 2))

        -- 1. Topo do Baralho de Tesouros
        local topAnchor = getAnchor(FS4.Config.BOARD_BUTTONS.TREASURE_TOP)
        if topAnchor then
            topAnchor.clearButtons()
            topAnchor.createButton({
                click_function = "FS4_Board_BuyTopTreasure",
                function_owner = Global,
                label          = "Topo " .. tostring(price) .. "c",
                position       = { 0, 0.08, 0 },
                width          = 1280,
                height         = 400,
                font_size      = 190,
                color          = { 0.62, 0.45, 0.14 },
                font_color     = { 1, 1, 1 },
                tooltip        = "[b]Baralho de Tesouros[/b]\nClique esquerdo: Comprar do topo (" .. tostring(price) .. "c)\nClique direito: Ganhar gratis do topo"
            })
        end

        -- 2. Slots 1..5 da Loja
        for i = 1, 5 do
            local anchor = getAnchor(FS4.Config.BOARD_BUTTONS.SHOP_SLOTS[i])
            if anchor then
                anchor.clearButtons()
                if i <= activeSlots then
                    -- Botao principal acima da carta (z = +3.10)
                    anchor.createButton({
                        click_function = "FS4_Board_ShopSlot_" .. tostring(i),
                        function_owner = Global,
                        label          = "Comprar " .. tostring(price) .. "c",
                        position       = { 0, 0.08, 0 },
                        width          = 1340,
                        height         = 400,
                        font_size      = 175,
                        color          = { 0.66, 0.48, 0.14 },
                        font_color     = { 1, 1, 1 },
                        tooltip        = "[b]Loja — Slot " .. tostring(i) .. "[/b]\nClique esquerdo: Comprar (" .. tostring(price) .. "c)\nClique direito: Ganhar gratis"
                    })
                    -- Botao compacto abaixo da carta (z = -2.95)
                    anchor.createButton({
                        click_function = "FS4_Board_ShopSwap_" .. tostring(i),
                        function_owner = Global,
                        label          = "Trocar",
                        position       = { 0, 0.08, 6.05 },
                        width          = 920,
                        height         = 300,
                        font_size      = 155,
                        color          = { 0.44, 0.16, 0.16 },
                        font_color     = { 0.96, 0.92, 0.88 },
                        tooltip        = "[b]Slot " .. tostring(i) .. "[/b]\nClique esquerdo: Descartar e repor item\nClique direito: Fechar slot extra"
                    })
                else
                    -- Slot inativo: botao discreto para expandir a loja
                    anchor.createButton({
                        click_function = "FS4_Board_ShopUnlock_" .. tostring(i),
                        function_owner = Global,
                        label          = "+ Slot " .. tostring(i),
                        position       = { 0, 0.08, 0 },
                        width          = 1120,
                        height         = 360,
                        font_size      = 165,
                        color          = { 0.25, 0.20, 0.14 },
                        font_color     = { 0.82, 0.76, 0.68 },
                        tooltip        = "[b]Expandir Loja[/b]\nClique esquerdo: Abrir ate o Slot " .. tostring(i) .. " e revelar Tesouros"
                    })
                end
            end
        end

        -- 3. Preco da Loja + Repor Vazios (acima/abaixo da Reserva de Moedas)
        local priceAnchor = getAnchor(FS4.Config.BOARD_BUTTONS.SHOP_PRICE)
        if priceAnchor then
            priceAnchor.clearButtons()
            priceAnchor.createButton({
                click_function = "FS4_Board_ShopPrice",
                function_owner = Global,
                label          = "Loja: " .. tostring(price) .. "c",
                position       = { 0, 0.08, 0 },
                width          = 1180,
                height         = 380,
                font_size      = 175,
                color          = { 0.36, 0.28, 0.16 },
                font_color     = { 0.98, 0.92, 0.76 },
                tooltip        = "[b]Preco da Loja[/b]\nClique esquerdo: -1c (desconto)\nClique direito: +1c"
            })
            priceAnchor.createButton({
                click_function = "FS4_Board_RefillShop",
                function_owner = Global,
                label          = "Repor Loja",
                position       = { 0, 0.08, 6.05 },
                width          = 1180,
                height         = 320,
                font_size      = 155,
                color          = { 0.28, 0.23, 0.19 },
                font_color     = { 0.94, 0.90, 0.85 },
                tooltip        = "[b]Repor Loja[/b]\nPreenche todos os slots vazios ativos da loja"
            })
        end
    end

    -- ------------------------------------------------------------------------
    -- BOTOES 3D DE LOOTS, SALAS, MONSTROS E TURNO NA MESA
    -- ------------------------------------------------------------------------
    function BoardButtons.refreshCenterAndTurn()
        -- Puxar Loot (abaixo do baralho de Loots)
        local lootAnchor = getAnchor(FS4.Config.BOARD_BUTTONS.LOOT_DECK)
        if lootAnchor then
            lootAnchor.clearButtons()
            lootAnchor.createButton({
                click_function = "FS4_Board_DrawLoot",
                function_owner = Global,
                label          = "Puxar Loot",
                position       = { 0, 0.08, 0 },
                width          = 1340,
                height         = 400,
                font_size      = 185,
                color          = { 0.20, 0.46, 0.60 },
                font_color     = { 1, 1, 1 },
                tooltip        = "[b]Baralho de Loots[/b]\nClique esquerdo: +1 Loot para sua mao\nClique direito: +2 Loots para sua mao"
            })
        end

        -- Zona de Jogar Carta na Pilha (separada do Descarte de Loots!)
        local playAnchor = getAnchor(FS4.Config.BOARD_BUTTONS.LOOT_PLAY)
        if playAnchor then
            local rem = FS4.State.data.lootPlaysRemaining or 1
            local mx = FS4.State.data.lootPlaysMax or 1
            playAnchor.clearButtons()
            playAnchor.createButton({
                click_function = "FS4_Board_LootPlay",
                function_owner = Global,
                label          = "Jogar (" .. tostring(rem) .. "/" .. tostring(mx) .. ")",
                position       = { 0, 0.08, 0 },
                width          = 1380,
                height         = 400,
                font_size      = 170,
                color          = { 0.34, 0.24, 0.48 },
                font_color     = { 0.98, 0.96, 1.00 },
                tooltip        = "[b]Zona de Jogar Loot na Pilha[/b]\n• Solte uma carta de Loot AQUI para jogar na Pilha (vai pro descarte ao resolver)\n• Arrastar direto no Descarte de Loots apenas descarta sem empilhar!\n• Clique esquerdo: registrar jogada | Clique direito: +1 jogada extra"
            })
        end

        -- Baralho de Salas (clique esq: Trocar Sala | clique dir: Ligar/Desligar Salas)
        local roomAnchor = getAnchor(FS4.Config.BOARD_BUTTONS.ROOM_DECK)
        if roomAnchor then
            local enabled = (FS4.Rooms and FS4.Rooms.isEnabled()) ~= false
            roomAnchor.clearButtons()
            roomAnchor.createButton({
                click_function = "FS4_Board_NewRoom",
                function_owner = Global,
                label          = enabled and "Trocar Sala" or "Salas: OFF",
                position       = { 0, 0.08, 0 },
                width          = 1300,
                height         = 380,
                font_size      = 170,
                color          = enabled and { 0.42, 0.30, 0.20 } or { 0.24, 0.20, 0.18 },
                font_color     = { 0.96, 0.92, 0.86 },
                tooltip        = "[b]Baralho de Salas (Requiem)[/b]\nClique esquerdo: Descartar Sala atual e revelar nova\nClique direito: Ligar / Desligar Salas"
            })
        end

        -- Baralho de Monstros (+ Monstro no proximo slot vazio)
        local monsterAnchor = getAnchor(FS4.Config.BOARD_BUTTONS.MONSTER_DECK)
        if monsterAnchor then
            monsterAnchor.clearButtons()
            monsterAnchor.createButton({
                click_function = "FS4_Board_RevealMonster",
                function_owner = Global,
                label          = "+ Monstro",
                position       = { 0, 0.08, 0 },
                width          = 1300,
                height         = 400,
                font_size      = 185,
                color          = { 0.56, 0.18, 0.20 },
                font_color     = { 1, 1, 1 },
                tooltip        = "[b]Baralho de Monstros[/b]\nClique esquerdo: Revelar monstro no proximo slot livre"
            })
        end

        -- Atacar Topo do Baralho de Monstros (abaixo do baralho de Monstros)
        local monsterTopAtk = getAnchor(FS4.Config.BOARD_BUTTONS.MONSTER_TOP_ATK)
        if monsterTopAtk then
            monsterTopAtk.clearButtons()
            monsterTopAtk.createButton({
                click_function = "FS4_Board_AttackTopMonster",
                function_owner = Global,
                label          = "Atacar Topo",
                position       = { 0, 0.08, 0 },
                width          = 1360,
                height         = 400,
                font_size      = 175,
                color          = { 0.64, 0.16, 0.24 },
                font_color     = { 1, 1, 1 },
                tooltip        = "[b]Atacar Topo de Monstros[/b]\nRevela a carta do topo em um slot e inicia o combate automaticamente"
            })
        end

        -- Botoes 3D de Atacar abaixo de cada um dos 5 slots de Monstros
        BoardButtons.refreshMonsterAttackButtons()

        -- Botao de Iniciar Partida / Passar Turno integrado na mesa
        local turnAnchor = getAnchor(FS4.Config.BOARD_BUTTONS.TURN_CONTROL)
        if turnAnchor then
            turnAnchor.clearButtons()
            if not FS4.State.data.started then
                turnAnchor.createButton({
                    click_function = "FS4_Board_TurnAction",
                    function_owner = Global,
                    label          = "Iniciar Partida",
                    position       = { 0, 0.08, 0 },
                    width          = 1750,
                    height         = 430,
                    font_size      = 190,
                    color          = { 0.18, 0.52, 0.24 },
                    font_color     = { 1, 1, 1 },
                    tooltip        = "[b]Iniciar Partida[/b]\nEmbaralha decks, da 3c + 3 Loots, abre Loja/Monstros e inicia turnos"
                })
            else
                turnAnchor.createButton({
                    click_function = "FS4_Board_TurnAction",
                    function_owner = Global,
                    label          = "Passar Turno",
                    position       = { 0, 0.08, 0 },
                    width          = 1650,
                    height         = 430,
                    font_size      = 190,
                    color          = { 0.72, 0.42, 0.14 },
                    font_color     = { 1, 1, 1 },
                    tooltip        = "[b]Passar Turno[/b]\nExecuta fim de turno (cura monstros, checa mao) e inicia o proximo jogador"
                })
            end
        end
    end

    function BoardButtons.refreshMonsterAttackButtons()
        local combat = FS4.Combat and FS4.Combat.getCurrent() or { active = false }
        local activeSlots = FS4.State.data.monsterSlotsCount or FS4.Config.DEFAULT_MONSTER_SLOTS

        for i = 1, 5 do
            local anchor = getAnchor(FS4.Config.BOARD_BUTTONS.MONSTER_ATTACK[i])
            if anchor then
                anchor.clearButtons()
                local slotCfg = FS4.Config.MONSTER_SLOTS[i]
                local kind, _, cardName = FS4.Combat and FS4.Combat.classifyMonsterSlot(i) or "VAZIO", nil, nil

                if combat.active and combat.slotId == i then
                    anchor.createButton({
                        click_function = "FS4_Board_AttackMonster_" .. tostring(i),
                        function_owner = Global,
                        label          = "Rolar Ataque",
                        position       = { 0, 0.08, 0 },
                        width          = 1380,
                        height         = 420,
                        font_size      = 170,
                        color          = { 0.85, 0.42, 0.10 },
                        font_color     = { 1, 1, 1 },
                        tooltip        = "[b]Em Combate (Slot " .. tostring(i) .. ")[/b]\nClique esquerdo: Rolar dado de ataque na Pilha\nClique direito: Encerrar combate"
                    })
                elseif kind == "MALDICAO" then
                    anchor.createButton({
                        click_function = "FS4_Board_AttackMonster_" .. tostring(i),
                        function_owner = Global,
                        label          = "Maldicao",
                        position       = { 0, 0.08, 0 },
                        width          = 1320,
                        height         = 400,
                        font_size      = 175,
                        color          = { 0.44, 0.18, 0.58 },
                        font_color     = { 1, 1, 1 },
                        tooltip        = "[b]Maldicao: " .. tostring(cardName) .. "[/b]\nClique esquerdo: Escolher jogador alvo da Maldicao (pode escolher a si mesmo)"
                    })
                elseif kind == "EVENTO" then
                    anchor.createButton({
                        click_function = "FS4_Board_AttackMonster_" .. tostring(i),
                        function_owner = Global,
                        label          = "Resolver",
                        position       = { 0, 0.08, 0 },
                        width          = 1320,
                        height         = 400,
                        font_size      = 180,
                        color          = { 0.24, 0.42, 0.66 },
                        font_color     = { 1, 1, 1 },
                        tooltip        = "[b]Evento: " .. tostring(cardName) .. "[/b]\nClique esquerdo: Resolver evento (rola dado automaticamente em Baus!)\nClique direito: Descartar evento e repor"
                    })
                elseif kind == "MONSTRO" or i <= activeSlots then
                    anchor.createButton({
                        click_function = "FS4_Board_AttackMonster_" .. tostring(i),
                        function_owner = Global,
                        label          = "Atacar",
                        position       = { 0, 0.08, 0 },
                        width          = 1280,
                        height         = 400,
                        font_size      = 185,
                        color          = { 0.66, 0.16, 0.18 },
                        font_color     = { 1, 1, 1 },
                        tooltip        = "[b]Monstro — Slot " .. tostring(i) .. "[/b]\nClique esquerdo: Declarar ataque neste monstro\nClique direito: Causar 1 dano direto (ex: Bomba)"
                    })
                else
                    anchor.createButton({
                        click_function = "FS4_Board_AttackMonster_" .. tostring(i),
                        function_owner = Global,
                        label          = "+ Monstro " .. tostring(i),
                        position       = { 0, 0.08, 0 },
                        width          = 1200,
                        height         = 340,
                        font_size      = 150,
                        color          = { 0.26, 0.16, 0.17 },
                        font_color     = { 0.84, 0.76, 0.76 },
                        tooltip        = "[b]Slot de Monstro " .. tostring(i) .. "[/b]\nClique esquerdo: Revelar monstro neste slot"
                    })
                end
            end
        end
    end

    function BoardButtons.refreshAll()
        BoardButtons.refreshShop()
        BoardButtons.refreshCenterAndTurn()
    end

    FS4.BoardButtons = BoardButtons
end

-- ============================================================================
-- CALLBACKS GLOBAIS DOS BOTOES 3D DA MESA
-- ============================================================================

function FS4_Board_BuyTopTreasure(_, color, alt_click)
    if alt_click then
        FS4.Shop.gainTopDeck(color)
    else
        FS4.Shop.buyTopDeck(color)
    end
end

for slotIdx = 1, 5 do
    local idx = slotIdx
    _G["FS4_Board_ShopSlot_" .. tostring(idx)] = function(_, color, alt_click)
        if alt_click then
            FS4.Shop.gainSlot(idx, color)
        else
            FS4.Shop.buySlot(idx, color)
        end
    end

    _G["FS4_Board_ShopSwap_" .. tostring(idx)] = function(_, color, alt_click)
        if alt_click then
            if idx > 2 then
                FS4.Shop.setSlotCount(idx - 1)
            else
                FS4.Notifier.warnPlayer(color, "Slots basicos", "A loja mantem no minimo 2 slots (slots 1 e 2).")
            end
        else
            FS4.Shop.discardAndReplace(idx, color)
        end
    end

    _G["FS4_Board_ShopUnlock_" .. tostring(idx)] = function(_, color, alt_click)
        if not alt_click then
            FS4.Shop.setSlotCount(idx)
        end
    end
end

function FS4_Board_ShopPrice(_, color, alt_click)
    if alt_click then
        FS4.Shop.changePrice(1)
    else
        FS4.Shop.changePrice(-1)
    end
end

function FS4_Board_RefillShop(_, color)
    FS4.Shop.refillEmptySlots("Motivo: Reposicao da loja solicitada na mesa por " .. FS4.Config.getPlayerLabel(color) .. ".", false)
end

function FS4_Board_DrawLoot(_, color, alt_click)
    local qty = alt_click and 2 or 1
    FS4.TurnEngine.actionDrawLoot(color, qty, "Motivo: Botao Puxar Loot na mesa.")
end

function FS4_Board_LootPlay(_, color, alt_click)
    if alt_click then
        FS4.TurnEngine.addExtraLootPlay(color)
    else
        FS4.TurnEngine.useLootPlay(color)
    end
end

function FS4_Board_NewRoom(_, color, alt_click)
    if alt_click then
        FS4.Rooms.toggleEnabled(color)
    else
        FS4.Rooms.discardAndReplace(color)
    end
end

function FS4_Board_RevealMonster(_, color)
    for _, slot in ipairs(FS4.Config.MONSTER_SLOTS) do
        local existing = FS4.TableAPI.getTopCardAt(slot.pos, FS4.Config.SLOT_RADIUS)
        if not FS4.TableAPI.isValid(existing) then
            local counter = getObjectFromGUID(slot.counterGuid)
            if FS4.TableAPI.isValid(counter) then
                pcall(function() counter.call("activateZone") end)
            end
            FS4.TableAPI.drawTopToPosition("MONSTER", slot.pos, { 0, 180, 0 }, function(card)
                if FS4.TableAPI.isValid(card) then
                    FS4.Notifier.notify({
                        category = "MONSTRO",
                        title = "Carta revelada no Slot " .. tostring(slot.id) .. ": " .. FS4.TableAPI.getCardDisplayName(card, "Monstro"),
                        reason = "Motivo: " .. FS4.Config.getPlayerLabel(color) .. " puxou " .. FS4.TableAPI.getCardDisplayName(card, "Monstro") .. " do baralho.",
                        color = color
                    })
                    Wait.time(function() FS4.BoardButtons.refreshMonsterAttackButtons() end, 0.9)
                end
            end)
            return
        end
    end

    FS4.Notifier.warnPlayer(color, "Slots de Monstro cheios", "Todos os 5 slots de Monstro ja estao ocupados.")
end

function FS4_Board_TurnAction(_, color)
    if not FS4.State.data.started then
        FS4.TurnEngine.startGame(color)
    elseif FS4.TurnEngine.canAct(color, FS4.State.data.activeColor) then
        FS4.TurnEngine.passTurn(color)
    end
end

function FS4_Board_AttackTopMonster(_, color)
    if FS4.TurnEngine.canAct(color, FS4.State.data.activeColor) then FS4.Combat.attackTopDeck(color) end
end

for mIdx = 1, 5 do
    local slotId = mIdx
    _G["FS4_Board_AttackMonster_" .. tostring(slotId)] = function(_, color, alt_click)
        local combat = FS4.Combat.getCurrent()
        if combat.active and combat.slotId == slotId then
            if not FS4.TurnEngine.canAct(color, combat.attackerColor) then return end
            if alt_click then
                FS4.Combat.endCombat("Combate encerrado na mesa por " .. FS4.Config.getPlayerLabel(color))
            else
                FS4.Combat.rollAttackDie(color)
            end
            return
        end

        local slotCfg = FS4.Config.MONSTER_SLOTS[slotId]
        local hasCard = slotCfg and FS4.TableAPI.isValid(FS4.TableAPI.getTopCardAt(slotCfg.pos, FS4.Config.SLOT_RADIUS))
        if not hasCard then
            -- Revela monstro diretamente neste slot
            local counter = getObjectFromGUID(slotCfg.counterGuid)
            if FS4.TableAPI.isValid(counter) then
                pcall(function() counter.call("activateZone") end)
            end
            FS4.TableAPI.drawTopToPosition("MONSTER", slotCfg.pos, { 0, 180, 0 }, function(card)
                if FS4.TableAPI.isValid(card) then
                    FS4.Notifier.notify({
                        category = "MONSTRO",
                        title = "Monstro revelado no Slot " .. tostring(slotId),
                        reason = "Motivo: " .. FS4.Config.getPlayerLabel(color) .. " revelou novo monstro.",
                        color = color
                    })
                    Wait.time(function() FS4.BoardButtons.refreshMonsterAttackButtons() end, 0.4)
                end
            end)
            return
        end

        local kind = FS4.Combat.classifyMonsterSlot(slotId)
        if kind == "MALDICAO" then
            FS4.Combat.openCurseTargetPicker(slotId, color)
            return
        elseif kind == "EVENTO" then
            if alt_click then
                FS4.Combat.discardEventAndRefill(slotId, color)
            else
                FS4.Combat.resolveEventSlot(slotId, color)
            end
            return
        end

        if alt_click then
            -- Clique direito: 1 dano direto no monstro (ex: Bomba / carta de dano)
            local counter = getObjectFromGUID(slotCfg.counterGuid)
            if FS4.TableAPI.isValid(counter) then
                local ok, res = pcall(function()
                    return counter.call("FS4_causarDanoMonstro", { dano = 1, atacante = color })
                end)
                if ok and type(res) == "table" and res.ok then
                    FS4.Notifier.notify({
                        category = "MONSTRO",
                        title = FS4.Config.getPlayerLabel(color) .. " causou 1 dano direto (Slot " .. tostring(slotId) .. ")",
                        reason = "Motivo: Dano fora de rolagem (ex: Bomba/Item) — HP: " ..
                                 tostring(res.vidaAntes) .. " -> " .. tostring(res.vidaDepois) .. ".",
                        color = color
                    })
                    if res.morreu then
                        FS4.Combat.handleMonsterDefeated({
                            slotId = slotId,
                            attackerColor = color,
                            monsterName = "Monstro (Slot " .. tostring(slotId) .. ")"
                        }, res.guid, res.stats)
                    end
                end
            end
        else
            if FS4.TurnEngine.canAct(color, FS4.State.data.activeColor) then FS4.Combat.startAttack(slotId, color) end
        end
    end
end
