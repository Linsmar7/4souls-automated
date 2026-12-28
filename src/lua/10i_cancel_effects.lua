-- ============================================================================
-- 10i_cancel_effects.lua — Cancelar o que esta na Pilha, ou o proprio ataque
-- ============================================================================

FS4 = FS4 or {}

do
    local CancelEffects = {}
    local CardEngine = FS4.CardEngine
    local KINDS = CardEngine.KINDS
    local Common = FS4.Common
    local D, say, label, plain, warn, valid, modal = Common.data, Common.say, Common.label, Common.plain, Common.warn, Common.valid, Common.modal
    local nothingToDo = FS4.CustomCards.nothingToDo
    local PlayerCards = FS4.PlayerCards

    -- ------------------------------------------------------------------------
    -- O SEU ATAQUE
    -- ------------------------------------------------------------------------
    local function ownAttack(color)
        local c = FS4.Combat.getCurrent()
        return FS4.Combat.isActive() and c.attackerColor == color and c.slotId ~= nil
    end
    function CancelEffects.refuseCancelAttack(ctx)
        return not ownAttack(ctx.ownerColor) and "So cancela o seu ataque a um monstro." or nil
    end
    KINDS.cancelOwnAttack = function(_, color, cardName)
        if not ownAttack(color) then return true end
        FS4.Combat.endCombat("Cancelado por " .. cardName, true)
        FS4.Stack.fizzleCombatRolls("Ataque cancelado por " .. cardName)
        say("MONSTRO", cardName .. ": ataque cancelado", label(color) .. " cancelou o proprio ataque.", color)
        return true
    end

    -- ------------------------------------------------------------------------
    -- O QUE ESTA NA PILHA
    -- ------------------------------------------------------------------------
    local function isCharacter(guid)
        local db = FS4.CardsDB[guid]
        return db ~= nil and db.tipo == "PERSONAGEM"
    end
    -- Habilidade disparada (nao ativada nem paga) de um monstro ou item nao eterno?
    local triggeredByName = nil
    local function isTriggered(item)
        if item.monsterRoll then return true end
        local card = item.cardGuid and getObjectFromGUID(item.cardGuid)
        if item.type == "TRIGGER" then return valid(card) and not PlayerCards.isEternal(card) end
        if item.rollSource ~= "CARD_ROLL" then return false end
        if not triggeredByName then
            triggeredByName = {}
            for guid, db in pairs(FS4.CardsDB) do
                if db.tipo == "MONSTRO" or db.tipo == "TESOURO" or db.subtipo == "TRINKET" then
                    local byHand = db.subtipo == "ATIVO" or db.subtipo == "PAGO"
                    for _, ef in ipairs(db.efeitos or {}) do byHand = byHand or ef.trigger == "onActivate" end
                    if not byHand then triggeredByName[db.nome] = true end
                end
            end
        end
        return triggeredByName[tostring(item.cardName)] == true
    end
    -- item (NAO!): <ativar> ou <pagar> de um item. mine (Eu nao posso acreditar...): o mesmo, ou loot, de quem
    -- mira item ou rolagem do dono. O alvo so e escolhido quando o efeito resolve, entao vale o que o texto da
    -- carta diz mirar, e o dono precisa ter um item (ou uma rolagem na Pilha) que possa ser o alvo
    local function isItemAbility(it)
        local kind = it.effect and it.effect.kind
        if kind ~= "resolvePaidAbility" and kind ~= "resolveCardActivation" then return false end
        local db = FS4.CardsDB[it.effect.ruleGuid or CardEngine.ruleGuid(it.effect.cardGuid)]
        return not db or (db.tipo ~= "PERSONAGEM" and db.tipo ~= "SALA" and db.tipo ~= "MALDICAO")
    end
    local function mayTarget(it, color)
        if it.type ~= "LOOT" and not isItemAbility(it) then return false end
        local guid = it.effect and (it.effect.ruleGuid or it.effect.cardGuid) or it.cardGuid
        local text = string.lower(FS4.CardsDB[guid] and FS4.CardsDB[guid].descricao or "")
        if text:find("item", 1, true) or text:find("itens", 1, true) then
            for _, e in ipairs(CardEngine.scanPlayerBoard(color)) do
                local db = FS4.CardsDB[e.guid]
                if db and (db.tipo == "TESOURO" or db.tipo == "ITEM_INICIAL" or db.subtipo == "TRINKET") then return true end
            end
        end
        if text:find("rolagem", 1, true) or text:find("jogada de", 1, true) or text:find("jogada do", 1, true) or text:find("resultado", 1, true) or text:find("um dado", 1, true) then
            for _, r in ipairs(FS4.Stack.getItems()) do if r.type == "ROLAGEM" and r.ownerColor == color then return true end end
        end
        return false
    end
    local function cancelable(what, color)
        local list, items = {}, FS4.Stack.getItems()
        for i = #items, 1, -1 do
            local it = items[i]
            local kind = it.effect and it.effect.kind
            if what == "trigger" and isTriggered(it)
               or what == "item" and isItemAbility(it)
               or what == "mine" and mayTarget(it, color)
               or what == "loot" and it.type == "LOOT"
               or what == "ability" and (it.type == "LOOT" or kind == "resolvePaidAbility" or (kind == "resolveCardActivation" and not isCharacter(it.effect.cardGuid))) then
                table.insert(list, it)
            end
        end
        return list
    end
    function CancelEffects.refuseCancelAbility()
        return not cancelable("ability")[1] and "Nao ha habilidade de item nem loot na Pilha para cancelar." or nil
    end

    -- what = "trigger" | "loot" | "item" | "mine" | "ability"
    local NOTHING_TO_CANCEL = {
        trigger = "Nao ha habilidade de resposta de monstro ou item nao eterno na Pilha.",
        loot = "Nao ha loot na Pilha para cancelar.",
        item = "Nao ha habilidade de item na Pilha para cancelar.",
        mine = "Nada na Pilha pode ter como alvo um item ou uma rolagem sua.",
        ability = "A habilidade ja saiu da Pilha."
    }
    KINDS.cancelOnStack = function(effect, color, cardName)
        local list, opts = cancelable(effect.what, color), {}
        for _, it in ipairs(list) do table.insert(opts, { label = "Cancelar: " .. FS4.Stack.formatItemLabel(it), kind = "cancelStackItem", stackId = it.id }) end
        if not opts[1] then
            return nothingToDo(effect.cardGuid, color, cardName, NOTHING_TO_CANCEL[effect.what], "Nada para cancelar")
        end
        if #opts == 1 then return KINDS.cancelStackItem(opts[1], color, cardName) end
        return modal(color, cardName .. " — O que cancelar?", opts)
    end
    KINDS.cancelTriggered = function(effect, color, cardName)
        return KINDS.cancelOnStack({ what = "trigger", cardGuid = effect.cardGuid }, color, cardName)
    end

    -- Feijao Branco: so habilidade ativada ou comprada de item, ou loot sendo jogado
    KINDS.cancelItemOrLoot = function(_, color, cardName) return KINDS.cancelOnStack({ what = "ability" }, color, cardName) end
    KINDS.cancelLoot = function(_, color, cardName) return KINDS.cancelOnStack({ what = "loot" }, color, cardName) end
    KINDS.cancelStackItem = function(effect, color, cardName)
        local it = FS4.Stack.find(effect.stackId)
        if not it then
            warn(color, "Ja saiu da Pilha", plain(cardName) .. ": o efeito escolhido ja foi resolvido.")
            return false
        end
        FS4.Stack.cancelTop(color, it)
        -- A habilidade era "previna este dano": sem ela, o dano acontece
        local mr = it.monsterRoll
        if mr and mr.kind == "preventOn1" then FS4.MonstersExtra.onAbilityRoll(mr, 6) end
        FS4.GroupFights.sync()
        return true
    end

    -- ------------------------------------------------------------------------
    -- FOLHA MORDIDA: no 1o loot de outro jogador que mirar o dono em cada turno, ele pode cancelar
    -- ------------------------------------------------------------------------
    local BITTEN_LEAF = "51ccef"
    function CancelEffects.offerBittenLeaf(casterColor, targetColor, eff, cardName)
        if casterColor == targetColor or not CardEngine.hasBoardGuid(targetColor, BITTEN_LEAF) then return false end
        local isLoot = false
        for _, e in pairs(FS4.CardsDB) do
            if e.tipo == "LOOT" and e.subtipo ~= "TRINKET" and e.nome == cardName then isLoot = true break end
        end
        if not isLoot then return false end
        local d = D()
        d.bittenLeafUsed = d.bittenLeafUsed or {}
        if d.bittenLeafUsed[targetColor] then return false end
        d.bittenLeafUsed[targetColor] = true
        return modal(targetColor, "Folha Mordida — " .. cardName .. " mirou voce", {
            { label = "Cancelar " .. cardName, kind = "bittenLeafCancel", lootName = cardName },
            { label = "Deixar acontecer", kind = "bittenLeafAllow", lootName = cardName, casterColor = casterColor, leafEffect = eff, onClose = true }
        })
    end
    KINDS.bittenLeafCancel = function(effect, color)
        say("TRIGGER", "Folha Mordida: " .. label(color) .. " cancelou " .. tostring(effect.lootName) .. "!", "1a vez no turno em que o loot de outro jogador escolheu " .. label(color) .. " como alvo.", color)
        return true
    end
    KINDS.bittenLeafAllow = function(effect, color) return CardEngine.applyEffectToPlayer(effect.casterColor, color, effect.leafEffect or {}, effect.lootName) end

    FS4.CancelEffects = CancelEffects
end
