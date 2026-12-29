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

    -- Botao deitado na mesa. z = distancia da ancora (um 2o botao fica abaixo da carta)
    local function addButton(anchor, b)
        anchor.createButton({
            click_function = b.click, function_owner = Global, label = b.label, tooltip = b.tooltip, position = { 0, 0.08, b.z or 0 },
            width = b.size[1], height = b.size[2], font_size = b.font, color = b.color, font_color = b.fontColor
        })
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
            addButton(topAnchor, { click = "FS4_Board_BuyTopTreasure", label = "Topo " .. tostring(price) .. "c",
                size = { 1280, 400 }, font = 190, color = { 0.62, 0.45, 0.14 }, fontColor = { 1, 1, 1 },
                tooltip = "[b]Baralho de Tesouros[/b]\nClique esquerdo: Comprar do topo (" .. tostring(price) .. "c)\nClique direito: Ganhar gratis do topo" })
        end

        -- 2. Slots 1..5 da Loja
        for i = 1, 5 do
            local anchor = getAnchor(FS4.Config.BOARD_BUTTONS.SHOP_SLOTS[i])
            if anchor then
                anchor.clearButtons()
                if i <= activeSlots then
                    -- Botao principal acima da carta (z = +3.10)
                    addButton(anchor, { click = "FS4_Board_ShopSlot_" .. tostring(i), label = "Comprar " .. tostring(price) .. "c",
                        size = { 1340, 400 }, font = 175, color = { 0.66, 0.48, 0.14 }, fontColor = { 1, 1, 1 },
                        tooltip = "[b]Loja — Slot " .. tostring(i) .. "[/b]\nClique esquerdo: Comprar (" .. tostring(price) .. "c)\nClique direito: Ganhar gratis" })
                    -- Botao compacto abaixo da carta (z = -2.95)
                    addButton(anchor, { click = "FS4_Board_ShopSwap_" .. tostring(i), label = "Trocar",
                        size = { 920, 300 }, font = 155, z = 6.05, color = { 0.44, 0.16, 0.16 }, fontColor = { 0.96, 0.92, 0.88 },
                        tooltip = "[b]Slot " .. tostring(i) .. "[/b]\nClique esquerdo: Descartar e repor item\nClique direito: Fechar slot extra" })
                else
                    -- Slot inativo: botao discreto para expandir a loja
                    addButton(anchor, { click = "FS4_Board_ShopUnlock_" .. tostring(i), label = "+ Slot " .. tostring(i),
                        size = { 1120, 360 }, font = 165, color = { 0.25, 0.20, 0.14 }, fontColor = { 0.82, 0.76, 0.68 },
                        tooltip = "[b]Expandir Loja[/b]\nClique esquerdo: Abrir ate o Slot " .. tostring(i) .. " e revelar Tesouros" })
                end
            end
        end

        -- 3. Preco da Loja + Repor Vazios (acima/abaixo da Reserva de Moedas)
        local priceAnchor = getAnchor(FS4.Config.BOARD_BUTTONS.SHOP_PRICE)
        if priceAnchor then
            priceAnchor.clearButtons()
            addButton(priceAnchor, { click = "FS4_Board_ShopPrice", label = "Loja: " .. tostring(price) .. "c",
                size = { 1180, 380 }, font = 175, color = { 0.36, 0.28, 0.16 }, fontColor = { 0.98, 0.92, 0.76 },
                tooltip = "[b]Preco da Loja[/b]\nClique esquerdo: -1c (desconto)\nClique direito: +1c" })
            addButton(priceAnchor, { click = "FS4_Board_RefillShop", label = "Repor Loja",
                size = { 1180, 320 }, font = 155, z = 6.05, color = { 0.28, 0.23, 0.19 }, fontColor = { 0.94, 0.90, 0.85 },
                tooltip = "[b]Repor Loja[/b]\nPreenche todos os slots vazios ativos da loja" })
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
            addButton(lootAnchor, { click = "FS4_Board_DrawLoot", label = "Puxar Loot",
                size = { 1340, 400 }, font = 185, color = { 0.20, 0.46, 0.60 }, fontColor = { 1, 1, 1 },
                tooltip = "[b]Baralho de Loots[/b]\nClique esquerdo: +1 Loot para sua mao\nClique direito: +2 Loots para sua mao" })
        end

        -- Zona de Jogar Carta na Pilha (separada do Descarte de Loots!)
        local playAnchor = getAnchor(FS4.Config.BOARD_BUTTONS.LOOT_PLAY)
        if playAnchor then
            local rem = FS4.State.data.lootPlaysRemaining or 1
            local mx = FS4.State.data.lootPlaysMax or 1
            playAnchor.clearButtons()
            addButton(playAnchor, { click = "FS4_Board_LootPlay", label = "Jogar (" .. tostring(rem) .. "/" .. tostring(mx) .. ")",
                size = { 1380, 400 }, font = 170, color = { 0.34, 0.24, 0.48 }, fontColor = { 0.98, 0.96, 1.00 },
                tooltip = "[b]Zona de Jogar Loot na Pilha[/b]\n• Solte uma carta de Loot AQUI para jogar na Pilha (vai pro descarte ao resolver)\n• Arrastar direto no Descarte de Loots apenas descarta sem empilhar!\n• Clique esquerdo: registrar jogada | Clique direito: +1 jogada extra" })
        end

        -- Baralho de Salas (clique esq: Trocar Sala | clique dir: Ligar/Desligar Salas)
        local roomAnchor = getAnchor(FS4.Config.BOARD_BUTTONS.ROOM_DECK)
        if roomAnchor then
            local enabled = (FS4.Rooms and FS4.Rooms.isEnabled()) ~= false
            roomAnchor.clearButtons()
            addButton(roomAnchor, { click = "FS4_Board_NewRoom", label = enabled and "Trocar Sala" or "Salas: OFF",
                size = { 1300, 380 }, font = 170, color = enabled and { 0.42, 0.30, 0.20 } or { 0.24, 0.20, 0.18 }, fontColor = { 0.96, 0.92, 0.86 },
                tooltip = "[b]Baralho de Salas (Requiem)[/b]\nClique esquerdo: Descartar Sala atual e revelar nova\nClique direito: Ligar / Desligar Salas" })
        end

        -- Baralho de Monstros (+ Monstro no proximo slot vazio)
        local monsterAnchor = getAnchor(FS4.Config.BOARD_BUTTONS.MONSTER_DECK)
        if monsterAnchor then
            monsterAnchor.clearButtons()
            addButton(monsterAnchor, { click = "FS4_Board_RevealMonster", label = "+ Monstro",
                size = { 1300, 400 }, font = 185, color = { 0.56, 0.18, 0.20 }, fontColor = { 1, 1, 1 },
                tooltip = "[b]Baralho de Monstros[/b]\nClique esquerdo: Revelar monstro no proximo slot livre" })
        end

        -- Atacar Topo do Baralho de Monstros (abaixo do baralho de Monstros)
        local monsterTopAtk = getAnchor(FS4.Config.BOARD_BUTTONS.MONSTER_TOP_ATK)
        if monsterTopAtk then
            monsterTopAtk.clearButtons()
            addButton(monsterTopAtk, { click = "FS4_Board_AttackTopMonster", label = "Atacar Topo",
                size = { 1360, 400 }, font = 175, color = { 0.64, 0.16, 0.24 }, fontColor = { 1, 1, 1 },
                tooltip = "[b]Atacar Topo de Monstros[/b]\nRevela a carta do topo em um slot e inicia o combate automaticamente" })
        end

        -- Botoes 3D de Atacar abaixo de cada um dos 5 slots de Monstros
        BoardButtons.refreshMonsterAttackButtons()

        -- Botao de Iniciar Partida / Passar Turno integrado na mesa
        local turnAnchor = getAnchor(FS4.Config.BOARD_BUTTONS.TURN_CONTROL)
        if turnAnchor then
            turnAnchor.clearButtons()
            if not FS4.State.data.started then
                addButton(turnAnchor, { click = "FS4_Board_TurnAction", label = "Iniciar Partida",
                    size = { 1750, 430 }, font = 190, color = { 0.18, 0.52, 0.24 }, fontColor = { 1, 1, 1 },
                    tooltip = "[b]Iniciar Partida[/b]\nEmbaralha decks, da 3c + 3 Loots, abre Loja/Monstros e inicia turnos" })
            else
                addButton(turnAnchor, { click = "FS4_Board_TurnAction", label = "Passar Turno",
                    size = { 1650, 430 }, font = 190, color = { 0.72, 0.42, 0.14 }, fontColor = { 1, 1, 1 },
                    tooltip = "[b]Passar Turno[/b]\nExecuta fim de turno (cura monstros, checa mao) e inicia o proximo jogador" })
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
                    addButton(anchor, { click = "FS4_Board_AttackMonster_" .. tostring(i), label = "Rolar Ataque",
                        size = { 1380, 420 }, font = 170, color = { 0.85, 0.42, 0.10 }, fontColor = { 1, 1, 1 },
                        tooltip = "[b]Em Combate (Slot " .. tostring(i) .. ")[/b]\nClique esquerdo: Rolar dado de ataque na Pilha\nClique direito: Encerrar combate" })
                elseif kind == "MALDICAO" then
                    addButton(anchor, { click = "FS4_Board_AttackMonster_" .. tostring(i), label = "Maldicao",
                        size = { 1320, 400 }, font = 175, color = { 0.44, 0.18, 0.58 }, fontColor = { 1, 1, 1 },
                        tooltip = "[b]Maldicao: " .. tostring(cardName) .. "[/b]\nClique esquerdo: Escolher jogador alvo da Maldicao (pode escolher a si mesmo)" })
                elseif kind == "EVENTO" then
                    addButton(anchor, { click = "FS4_Board_AttackMonster_" .. tostring(i), label = "Resolver",
                        size = { 1320, 400 }, font = 180, color = { 0.24, 0.42, 0.66 }, fontColor = { 1, 1, 1 },
                        tooltip = "[b]Evento: " .. tostring(cardName) .. "[/b]\nClique esquerdo: Resolver evento (rola dado automaticamente em Baus!)\nClique direito: Descartar evento e repor" })
                elseif kind == "MONSTRO" or i <= activeSlots then
                    addButton(anchor, { click = "FS4_Board_AttackMonster_" .. tostring(i), label = "Atacar",
                        size = { 1280, 400 }, font = 185, color = { 0.66, 0.16, 0.18 }, fontColor = { 1, 1, 1 },
                        tooltip = "[b]Monstro — Slot " .. tostring(i) .. "[/b]\nClique esquerdo: Declarar ataque neste monstro\nClique direito: Causar 1 dano direto (ex: Bomba)" })
                else
                    addButton(anchor, { click = "FS4_Board_AttackMonster_" .. tostring(i), label = "+ Monstro " .. tostring(i),
                        size = { 1200, 340 }, font = 150, color = { 0.26, 0.16, 0.17 }, fontColor = { 0.84, 0.76, 0.76 },
                        tooltip = "[b]Slot de Monstro " .. tostring(i) .. "[/b]\nClique esquerdo: Revelar monstro neste slot" })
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
        if FS4.MonsterSlots.isEmpty(slot.id) then
            FS4.MonsterSlots.draw(slot.id, function(card, slotId)
                if FS4.TableAPI.isValid(card) then
                    FS4.Notifier.notify({
                        category = "MONSTRO",
                        title = "Carta revelada no Slot " .. tostring(slotId) .. ": " .. FS4.TableAPI.getCardDisplayName(card, "Monstro"),
                        reason = "Motivo: " .. FS4.Config.getPlayerLabel(color) .. " puxou " .. FS4.TableAPI.getCardDisplayName(card, "Monstro") .. " do baralho.",
                        color = color
                    })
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

        if FS4.MonsterSlots.isEmpty(slotId) then
            -- Revela monstro diretamente neste slot
            FS4.MonsterSlots.draw(slotId, function(card, realSlot)
                if FS4.TableAPI.isValid(card) then
                    FS4.Notifier.notify({
                        category = "MONSTRO",
                        title = "Monstro revelado no Slot " .. tostring(realSlot),
                        reason = "Motivo: " .. FS4.Config.getPlayerLabel(color) .. " revelou novo monstro.",
                        color = color
                    })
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
                FS4.MonsterSlots.discard(slotId, nil, 0.7)
            else
                FS4.MonsterEvents.resolve(slotId, color)
            end
            return
        end

        if alt_click then
            -- Clique direito: 1 dano direto no monstro (ex: Bomba / carta de dano)
            FS4.Combat.hitMonster({ slotId = slotId, amount = 1, color = color, source = FS4.Config.getPlayerLabel(color) .. " (dano direto)", name = "Monstro (Slot " .. tostring(slotId) .. ")" })
        else
            if FS4.TurnEngine.canAct(color, FS4.State.data.activeColor) then FS4.Combat.startAttack(slotId, color) end
        end
    end
end
