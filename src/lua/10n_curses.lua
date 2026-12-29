-- ============================================================================
-- 10n_curses.lua — Maldicoes: escolher quem recebe a que foi revelada, po-la na mesa dele e destruir uma em jogo.
-- Ao morrer: 09d. O que cada maldicao faz: gatilhos do cadastro
-- ============================================================================

FS4 = FS4 or {}

do
    local Curses = {}
    local CardEngine = FS4.CardEngine
    local KINDS = CardEngine.KINDS
    local Common = FS4.Common
    local say = Common.say
    local Combat = FS4.Combat

    -- ------------------------------------------------------------------------
    -- QUEM RECEBE A MALDICAO: o jogador ativo escolhe, e pode escolher a si mesmo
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

        FS4.HUD.refreshCursePicker()
        return true
    end

    -- Poe a Maldicao em um slot de Pilula/Maldicao (15..16) ou, sem espaco, em um slot livre da mesa
    function Combat.placeCurse(card, targetColor)
        local destPos, destRot = nil, { 0, (FS4.Config.COLOR_INFO[targetColor] and FS4.Config.COLOR_INFO[targetColor].rotY) or 0, 0 }
        if type(PONTOS) == "table" and PONTOS[targetColor] then
            destPos = FS4.TableAPI.freeSpot(targetColor, { 15, 16 })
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
        FS4.HUD.refreshCursePicker()

        if slot then
            local card = FS4.TableAPI.getTopCardAt(slot.pos, FS4.Config.SLOT_RADIUS)
            if FS4.TableAPI.isValid(card) then
                Combat.placeCurse(card, targetColor)
            end

            -- Repoe o slot de Monstro apos mover a Maldicao
            Wait.time(function() FS4.MonsterSlots.refill(pc.slotId) end, 0.65)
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
        FS4.HUD.refreshCursePicker()
    end

    -- ------------------------------------------------------------------------
    -- DESTRUIR UMA MALDICAO
    -- ------------------------------------------------------------------------
    local function cursesInPlay()
        local list = {}
        for _, color in ipairs(Common.playersOrColors()) do
            for _, curse in ipairs(FS4.PlayerCards.curses(color)) do table.insert(list, { guid = curse.guid, name = curse.name, owner = color }) end
        end
        return list
    end

    function Curses.anyInPlay() return cursesInPlay()[1] ~= nil end

    KINDS.destroyCurse = function(_, color, cardName)
        local curses, opts = cursesInPlay(), {}
        if not curses[1] then
            say("LOOT", cardName .. ": nenhuma maldicao em jogo", "Nenhuma carta de Maldicao encontrada na mesa dos jogadores.", color)
            return true
        end
        if #curses == 1 then return KINDS.destroyCurseGuid({ targetGuid = curses[1].guid }, color, cardName) end
        for _, curse in ipairs(curses) do
            table.insert(opts, { label = curse.name .. " (" .. Common.colorName(curse.owner) .. ")", kind = "destroyCurseGuid", targetGuid = curse.guid })
        end
        return CardEngine.openChoiceModal(color, cardName .. " — Destruir Maldicao", opts)
    end

    KINDS.destroyCurseGuid = function(effect, color, cardName)
        local card = Common.cardOf(effect.targetGuid)
        if card then
            local name = Common.nameOf(card, "Maldicao")
            FS4.TableAPI.discardCard(card, "MONSTER", false)
            say("TRIGGER", cardName .. ": destruiu maldicao " .. name .. "!", "Maldicao enviada ao Descarte de Monstros por " .. cardName .. ".", color)
        end
        return true
    end

    -- ------------------------------------------------------------------------
    -- FIM DO TURNO
    -- ------------------------------------------------------------------------
    -- Maozinhas: 2 cartas na mao em vez de 10 (LootDiscard.handLimit)
    local TINY_HANDS, IMPULSE = "b00de2", "1eb7e5"
    function Curses.shrinksHand(color) return CardEngine.hasBoardGuid(color, TINY_HANDS) end

    -- Impulso: no fim do turno, desativa todos os itens e o personagem
    function Curses.onTurnEnd(color)
        if not CardEngine.hasBoardGuid(color, IMPULSE) then return end
        for idx = 1, 14 do
            local card = FS4.TableAPI.cardAtSpot(color, idx)
            -- Maldicao nao e item: fica como esta
            if card and not FS4.PlayerCards.isCurse(card.getGUID(), "", card) then
                card.setRotationSmooth({ 0, (FS4.Config.COLOR_INFO[color].rotY + 90) % 360, FS4.TableAPI.sideZ(card) }, false, false)
            end
        end
        say("TRIGGER", "Maldicao do Impulso: cartas desativadas (" .. Common.colorName(color) .. ")", "No final do turno, desative cada item que possui e seu personagem.", color)
    end

    -- ------------------------------------------------------------------------
    -- "SE ISTO SERIA DESCARTADO, DE A OUTRO JOGADOR"
    -- ------------------------------------------------------------------------
    -- true = a maldicao vai para outro jogador em vez do descarte (ou o dono esta escolhendo quem)
    function Curses.passesOnDiscard(card)
        if not FS4.TableAPI.isValid(card) or card.tag ~= "Card" then return false end
        local guid = card.getGUID()
        local db = FS4.CardsDB[guid]
        if not db or db.maldicaoAoMorrer ~= "passar" then return false end
        local holder, opts = nil, {}
        for _, c in ipairs(Common.players()) do
            if not holder and CardEngine.hasBoardGuid(c, guid) then holder = c end
        end
        if not holder then return false end
        for _, c in ipairs(Common.players()) do
            if c ~= holder then
                table.insert(opts, { label = "Dar para " .. Common.colorName(c), kind = "passCurse", targetGuid = guid, fromColor = holder, destColor = c, onClose = true })
            end
        end
        if not opts[1] then return false end
        if #opts == 1 then return KINDS.passCurse(opts[1]) end
        -- Uma pergunta so, mesmo que outro efeito tente descartar a carta antes da resposta
        local d = Common.data()
        local waiting = { (d.pendingChoices or {})[holder] }
        for _, q in ipairs((d.pendingChoiceQueue or {})[holder] or {}) do table.insert(waiting, q) end
        for _, w in ipairs(waiting) do if w.choices[1] and w.choices[1].kind == "passCurse" then return true end end
        return Common.modal(holder, db.nome .. " — Dar a outro jogador", opts)
    end
    KINDS.passCurse = function(effect)
        local card = Common.cardOf(effect.targetGuid)
        if not card or not CardEngine.hasBoardGuid(effect.fromColor, effect.targetGuid) then return false end
        Combat.placeCurse(card, effect.destColor)
        say("TRIGGER", Common.catalogName(effect.targetGuid) .. " foi para " .. Common.label(effect.destColor),
            "Seria descartada; em vez disso, " .. Common.label(effect.fromColor) .. " a deu a outro jogador.", effect.destColor)
        return true
    end

    FS4.Curses = Curses
end
