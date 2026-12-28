-- ============================================================================
-- 10e_item_recharge.lua — Recarregar (por em pe) e desativar itens e personagens
-- ============================================================================

FS4 = FS4 or {}

do
    local CardEngine = FS4.CardEngine
    local KINDS = CardEngine.KINDS
    local Common = FS4.Common
    local say, label, colorName, plain, nameOf, valid, cardOf, everyone, modal = Common.say, Common.label, Common.colorName, Common.plain, Common.nameOf, Common.valid, Common.cardOf, Common.everyone, Common.modal
    local nothingToDo = FS4.CustomCards.nothingToDo
    local TableAPI = FS4.TableAPI

    local CAR_BATTERY = "07e928" -- Bateria de Carro: so ela mesma se recarrega

    -- So itens que ativam (↷): personagem nao e item e passivo nao tem o que recarregar
    function CardEngine.isRechargeableItem(guid)
        guid = CardEngine.ruleGuid(guid)
        if guid == CAR_BATTERY then return false end
        local db = FS4.CardsDB[guid]
        if PERSONAGENS[guid] or (db and (db.tipo == "PERSONAGEM" or db.tipo == "MALDICAO")) then return false end
        return db == nil or FS4.CardButtons.isActivatable(guid)
    end
    KINDS.rechargeCardGuid = function(effect, color, cardName)
        local card = cardOf(effect.targetGuid)
        if not card then return false end
        TableAPI.standUp(card, effect.itemOwnerColor or color)
        say("TRIGGER", cardName .. ": recarregou " .. nameOf(card, "Item"), "Item escolhido recarregado automaticamente por " .. cardName .. ".", color)
        return true
    end
    KINDS.rechargeSelf = function(effect, color, cardName)
        local card = cardOf(effect.cardGuid)
        if card then
            TableAPI.standUp(card, color)
            say("TRIGGER", cardName .. " recarregado (" .. label(color) .. ")", "Efeito automatico de recarga de " .. cardName .. ".", color)
        end
        return true
    end
    -- Saco de Moedas, Mosca Inteligente: "voce pode recarregar isso"
    KINDS.mayRechargeSelf = function(effect, color, cardName)
        local card = cardOf(effect.cardGuid)
        if not card or not FS4.CardButtons.isCardTapped(card, color) then return true end
        return modal(color, plain(cardName) .. " — Recarregar?", { { label = "Recarregar " .. plain(cardName), kind = "rechargeSelf", cardGuid = effect.cardGuid }, Common.decline("Nao recarregar") })
    end

    -- Feijao Branco
    KINDS.whiteBeanRoll = function(effect, color)
        if effect.roll == 6 then
            local obj = cardOf(effect.cardGuid)
            if obj then obj.setRotationSmooth({ 0, FS4.Config.COLOR_INFO[color].rotY, 0 }, false, false) end
            say("TRIGGER", "Feijao Branco (6!): recarregado!", "Rolou 6 — Feijao Branco recarregou automaticamente.", color)
        else
            say("TRIGGER", "Feijao Branco (" .. tostring(effect.roll) .. "): nao recarregou", "Precisava de 6 para recarregar.", color)
        end
        return true
    end

    -- ------------------------------------------------------------------------
    -- ITENS DE UM OU DE TODOS OS JOGADORES
    -- ------------------------------------------------------------------------
    -- Itens que ativam, na mesa deste jogador (personagem e maldicao nao sao itens)
    local function rechargeable(color)
        local list = {}
        for _, c in ipairs(CardEngine.scanPlayerBoard(color)) do
            if valid(c.obj) and CardEngine.isRechargeableItem(c.realGuid) then table.insert(list, c) end
        end
        return list
    end
    KINDS.rechargeAll = function(_, color, cardName)
        local items = rechargeable(color)
        for _, c in ipairs(items) do TableAPI.standUp(c.obj, color) end
        say("TRIGGER", cardName .. ": recarregou " .. #items .. " item(ns) de " .. label(color), "Efeito automatico de " .. cardName .. ".", color)
        return true
    end
    -- Um item desativado de qualquer jogador; os de quem escolhe vem primeiro
    KINDS.rechargeChosenItem = function(effect, color, cardName)
        cardName = plain(cardName)
        local opts, owners = {}, { color }
        for _, c in ipairs(Common.playersOrColors()) do if c ~= color then table.insert(owners, c) end end
        for _, owner in ipairs(owners) do
            for _, c in ipairs(rechargeable(owner)) do
                if FS4.CardButtons.isCardTapped(c.obj, owner) then
                    table.insert(opts, { label = "Recarregar: " .. c.name .. (owner == color and "" or (" (" .. colorName(owner) .. ")")),
                        kind = "rechargeCardGuid", targetGuid = c.realGuid, itemOwnerColor = owner })
                end
            end
        end
        if not opts[1] then
            say("TRIGGER", cardName .. ": nenhum item virado para recarregar", "Todos os itens na mesa ja estao recarregados.", color)
            return true
        end
        if #opts == 1 and opts[1].itemOwnerColor == color then return KINDS.rechargeCardGuid(opts[1], color, cardName) end
        return modal(color, cardName .. " — Escolha Item", opts)
    end

    -- own = so os do dono; except = guid que nao entra; optional = "pode"; amount = quantos ("ate")
    local function tappedItems(color, own, except)
        local list = {}
        for _, c in ipairs(own and { color } or everyone(color)) do
            for _, e in ipairs(CardEngine.scanPlayerBoard(c)) do
                if e.realGuid ~= except and valid(e.obj) and CardEngine.isRechargeableItem(e.realGuid) and FS4.CardButtons.isCardTapped(e.obj, c) then
                    table.insert(list, { guid = e.realGuid, name = e.name, owner = c })
                end
            end
        end
        return list
    end
    KINDS.rechargeItems = function(effect, color, cardName)
        cardName = plain(cardName)
        local list, opts = tappedItems(color, effect.own, effect.except), {}
        for _, it in ipairs(list) do
            table.insert(opts, { label = "Recarregar: " .. it.name .. (it.owner == color and "" or " (" .. colorName(it.owner) .. ")"), kind = "rechargeItemPick",
                targetGuid = it.guid, itemOwnerColor = it.owner, own = effect.own, except = effect.except, optional = effect.optional, amount = effect.amount })
        end
        if not opts[1] then
            if effect.rechargeIfNone then return nothingToDo(effect.except, color, cardName, "Nenhum item desativado para recarregar.") end
            return true
        end
        -- Obrigatorio, um item so, e seu: nada a escolher. "Pode" sempre pergunta
        if not effect.optional and #opts == 1 and list[1].owner == color then return KINDS.rechargeItemPick(opts[1], color, cardName) end
        if effect.optional then table.insert(opts, Common.decline("Nao recarregar nada"))
        else for _, o in ipairs(opts) do o.mustChoose = true end end
        local n = tonumber(effect.amount) or 1
        return modal(color, cardName .. " — Recarregar" .. (n > 1 and " ate " .. n .. " itens" or " um item"), opts)
    end
    KINDS.rechargeItemPick = function(effect, color, cardName)
        local still = false
        for _, it in ipairs(tappedItems(color, effect.own, effect.except)) do still = still or it.guid == effect.targetGuid end
        if not still then return KINDS.rechargeItems(effect, color, cardName) end
        KINDS.rechargeCardGuid({ targetGuid = effect.targetGuid, itemOwnerColor = effect.itemOwnerColor }, color, plain(cardName))
        local left = (tonumber(effect.amount) or 1) - 1
        if left > 0 then
            -- A carta leva um instante para voltar a ficar em pe
            Wait.time(function() KINDS.rechargeItems({ own = effect.own, except = effect.except, optional = effect.optional, amount = left }, color, cardName) end, 0.6)
        end
        return true
    end
    -- Nomes usados no cadastro (os gatilhos da Pilha so levam kind, amount e cardGuid)
    KINDS.rechargeOtherItem = function(e, color, name) return KINDS.rechargeItems({ except = e.cardGuid, amount = 1, rechargeIfNone = true }, color, name) end -- Bateria
    KINDS.rechargeOwnItem = function(_, color, name) return KINDS.rechargeItems({ amount = 1, own = true }, color, name) end -- Cocozinho Encantado
    KINDS.rechargeOtherOwnItem = function(e, color, name) return KINDS.rechargeItems({ except = e.cardGuid, amount = 1, own = true }, color, name) end -- Bauzinho
    KINDS.mayRechargeItem = function(e, color, name) return KINDS.rechargeItems({ amount = 1, optional = true }, color, name) end -- Bateria Bebe, O Habito
    KINDS.mayRechargeOwnItems = function(e, color, name) return KINDS.rechargeItems({ amount = e.amount or 2, optional = true, own = true }, color, name) end -- 9 Volts
    KINDS.mayRechargeOtherItems = function(e, color, name) return KINDS.rechargeItems({ except = e.cardGuid, amount = e.amount, optional = true }, color, name) end -- Bateria de Carro
    -- Ampulheta: desativa um item de qualquer jogador
    KINDS.hourglass = function(_, color, cardName)
        local opts = {}
        for _, c in ipairs(everyone(color)) do
            for _, e in ipairs(CardEngine.scanPlayerBoard(c)) do
                if CardEngine.isRechargeableItem(e.realGuid) and valid(e.obj) and not FS4.CardButtons.isCardTapped(e.obj, c) then
                    table.insert(opts, { label = "Desativar: " .. e.name .. " (" .. colorName(c) .. ")", kind = "hourglassPick", targetGuid = e.realGuid, itemOwnerColor = c })
                end
            end
        end
        if not opts[1] then return true end
        table.insert(opts, Common.decline("Nao desativar nada"))
        return modal(color, plain(cardName) .. " — Desativar um item?", opts)
    end
    KINDS.hourglassPick = function(effect, color, cardName)
        local card, owner = getObjectFromGUID(effect.targetGuid), effect.itemOwnerColor
        if not valid(card) or FS4.CardButtons.findCardOwner(card) ~= owner or FS4.CardButtons.isCardTapped(card, owner) then return KINDS.hourglass({}, color, cardName) end
        card.setRotationSmooth({ 0, (FS4.Config.COLOR_INFO[owner].rotY + 90) % 360, TableAPI.sideZ(card) }, false, false)
        say("TRIGGER", plain(cardName) .. ": desativou " .. nameOf(card, "Item"), "Escolha de " .. label(color) .. "; o item e de " .. label(owner) .. ".", color)
        return true
    end

    -- ------------------------------------------------------------------------
    -- PERSONAGENS
    -- ------------------------------------------------------------------------
    -- O Perdido: o de qualquer jogador
    KINDS.rechargeCharacter = function(_, color, cardName)
        local opts, onlyMine = {}, true
        for _, c in ipairs(everyone(color)) do
            local char = TableAPI.characterOf(c)
            if char and FS4.CardButtons.isCardTapped(char, c) then
                onlyMine = onlyMine and c == color
                table.insert(opts, { label = "Recarregar " .. nameOf(char, "Personagem") .. " (" .. colorName(c) .. ")", kind = "rechargeCardGuid", targetGuid = char.getGUID(), itemOwnerColor = c })
            end
        end
        if not opts[1] then return true end
        if onlyMine then return CardEngine.executeEffect(opts[1], color, cardName) end
        table.insert(opts, 1, Common.decline("Nenhum"))
        return modal(color, cardName .. " — Recarregar 1 personagem?", opts)
    end
    -- UMBIGO: "voce pode recarregar seu personagem" ao sofrer dano
    KINDS.rechargeOwnCharacter = function(effect, color, cardName)
        local card = TableAPI.characterOf(color)
        if not card or not FS4.CardButtons.isCardTapped(card, color) then return true end
        if not effect.accept then
            return modal(color, plain(cardName) .. " — Recarregar seu personagem?", {
                { label = "Recarregar " .. nameOf(card), kind = "rechargeOwnCharacter", accept = true }, Common.decline("Nao recarregar")
            })
        end
        card.setRotationSmooth({ 0, FS4.Config.COLOR_INFO[color].rotY, TableAPI.sideZ(card) }, false, false)
        say("TRIGGER", plain(cardName) .. ": " .. label(color) .. " recarregou o personagem", "Sofreu dano.", color)
        return true
    end
end
