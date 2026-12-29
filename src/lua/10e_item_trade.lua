-- ============================================================================
-- 10e_item_trade.lua — Itens que mudam de dono: roubar, dar e trocar. Roubar e receber nao e ganhar
-- ============================================================================

FS4 = FS4 or {}

do
    local ItemTrade = {}
    local CardEngine = FS4.CardEngine
    local KINDS = CardEngine.KINDS
    local Common = FS4.Common
    local say, label, colorName, plain, nameOf, warn, valid, cardOf, others = Common.say, Common.label, Common.colorName, Common.plain, Common.nameOf, Common.warn, Common.valid, Common.cardOf, Common.others
    local modal = Common.modal
    local nothingToDo = FS4.CustomCards.nothingToDo
    local TableAPI = FS4.TableAPI
    local PlayerCards = FS4.PlayerCards

    KINDS.transferCardGuidToPlayer = function(effect, _, cardName)
        local card, dest = cardOf(effect.targetGuid), effect.destColor
        if card and FS4.Config.isValidPlayerColor(dest) then
            TableAPI.sendItemTo(card, dest)
            say("TRIGGER", cardName .. " entregue para " .. label(dest), "Carta transferida para a mesa de " .. label(dest) .. ".", dest)
            Wait.time(function() FS4.CardButtons.refreshAll() end, 0.7)
        end
        return true
    end

    -- ------------------------------------------------------------------------
    -- ROUBAR DE UM JOGADOR
    -- ------------------------------------------------------------------------
    KINDS.stealChosenItem = function(effect, victim, cardName)
        local thief, opts = effect.casterColor, {}
        for _, it in ipairs(PlayerCards.destroyable(victim)) do
            local db = FS4.CardsDB[it.guid]
            if not db or db.tipo ~= "MALDICAO" then
                table.insert(opts, { label = "Roubar: " .. it.name, kind = "transferCardGuidToPlayer", targetGuid = it.guid, destColor = thief, onClose = true })
            end
        end
        if #opts == 0 then
            say("TRIGGER", cardName .. ": " .. label(victim) .. " nao tem item para roubar", "So itens nao eternos podem ser roubados.", thief)
            return true
        end
        return modal(thief, cardName .. " — Roubar 1 item", opts)
    end
    -- "Roube um item nao eterno de um jogador" (Contrato de Baixo, Pague para Jogar). Roubar nao e ganhar
    local function stealable(color)
        local list = {}
        for _, c in ipairs(others(color)) do
            for _, it in ipairs(PlayerCards.items(c)) do table.insert(list, { guid = it.guid, name = it.name, owner = c }) end
        end
        return list
    end
    KINDS.stealPlayerItem = function(_, color, cardName)
        local opts = {}
        for _, it in ipairs(stealable(color)) do
            table.insert(opts, { label = "Roubar: " .. it.name .. " (" .. colorName(it.owner) .. ")", kind = "stealPlayerItemPick", targetGuid = it.guid, victimColor = it.owner, mustChoose = true })
        end
        if not opts[1] then
            say("TRIGGER", plain(cardName) .. ": nao ha item para roubar", "Nenhum outro jogador tem item nao eterno.", color)
            return true
        end
        return modal(color, plain(cardName) .. " — Roubar qual item?", opts)
    end
    KINDS.stealPlayerItemPick = function(effect, color, cardName)
        local it = PlayerCards.findItem(effect.victimColor, effect.targetGuid)
        if not it then return KINDS.stealPlayerItem({}, color, cardName) end
        return KINDS.transferCardGuidToPlayer({ targetGuid = effect.targetGuid, destColor = color }, color, it.name)
    end

    -- Pague para Jogar: ha o que roubar? (antes de cobrar)
    function ItemTrade.refuseSteal(ctx) return not stealable(ctx.ownerColor)[1] and "Nenhum outro jogador tem item nao eterno para roubar." or nil end

    -- Contrato de Baixo: o custo sao DOIS itens seus
    function ItemTrade.refuseContract(ctx)
        if #PlayerCards.items(ctx.ownerColor) < 2 then return "Voce precisa ter 2 itens que possam ser destruidos." end
        return ItemTrade.refuseSteal(ctx)
    end
    KINDS.contractPick = function(effect, color, cardName)
        local opts = {}
        for _, it in ipairs(PlayerCards.items(color)) do
            if it.guid ~= effect.first then
                -- Antes de destruir o primeiro ainda da para desistir
                table.insert(opts, { label = "Destruir: " .. it.name, kind = "contractDestroy", targetGuid = it.guid, left = effect.left, first = effect.first, mustChoose = effect.left < 2 })
            end
        end
        if #opts < effect.left then
            warn(color, cardName, "Faltam itens para destruir: nada foi roubado.")
            return true
        end
        return modal(color, plain(cardName) .. " — Destruir 2 itens seus (falta" .. (effect.left > 1 and "m " or " ") .. effect.left .. ")", opts)
    end
    KINDS.contractDestroy = function(effect, color, cardName)
        local it = PlayerCards.findItem(color, effect.targetGuid)
        if not it then return KINDS.contractPick(effect, color, cardName) end
        if not CardEngine.destroyItem(it.guid, color, it.name) then -- nao foi destruido: nao conta como pago
            return KINDS.contractPick({ left = effect.left, first = effect.first }, color, cardName)
        end
        say("TRIGGER", plain(cardName) .. ": " .. label(color) .. " destruiu " .. it.name, "Custo de " .. plain(cardName) .. ".", color)
        if effect.left > 1 then return KINDS.contractPick({ left = effect.left - 1, first = it.guid }, color, cardName) end
        return KINDS.stealPlayerItem({}, color, cardName)
    end

    -- ------------------------------------------------------------------------
    -- ROUBAR DA LOJA
    -- ------------------------------------------------------------------------
    KINDS.stealFromShop = function(_, color, cardName)
        local opts = {}
        for _, it in ipairs(FS4.Shop.cards()) do table.insert(opts, { label = "Roubar: " .. it.name, kind = "stealFromShopPick", targetGuid = it.guid, slotId = it.slotId }) end
        if not opts[1] then return true end
        table.insert(opts, 1, Common.decline("Nao roubar nada"))
        return modal(color, plain(cardName) .. " — Roubar item da Loja?", opts)
    end
    KINDS.stealFromShopPick = function(effect, color, cardName)
        local card = FS4.Shop.getCardInSlot(effect.slotId)
        if not valid(card) or card.getGUID() ~= effect.targetGuid then return KINDS.stealFromShop({}, color, cardName) end
        TableAPI.sendItemTo(card, color)
        say("LOJA", label(color) .. " roubou " .. nameOf(card, "Tesouro") .. " da Loja", plain(cardName) .. ".", color)
        Wait.time(function() FS4.Shop.refillSlot(effect.slotId, true) FS4.HUD.refreshAll() FS4.CardButtons.refreshAll() end, 0.8)
        return true
    end

    -- ------------------------------------------------------------------------
    -- XV. O DIABO: destrua um item seu; se destruiu, roube um de um jogador ou da Loja
    -- ------------------------------------------------------------------------
    KINDS.theDevilSwap = function(_, color, cardName)
        local opts = {}
        for _, it in ipairs(PlayerCards.items(color)) do table.insert(opts, { label = "Destruir: " .. it.name, kind = "devilDestroyOwnThenSteal", targetGuid = it.guid, itemName = it.name, mustChoose = true }) end
        if not opts[1] then
            warn(color, cardName, "Voce nao tem item que possa ser destruido.")
            return true
        end
        return modal(color, plain(cardName) .. " — Destruir Seu Item", opts)
    end
    KINDS.devilDestroyOwnThenSteal = function(effect, color, cardName)
        if not PlayerCards.findItem(color, effect.targetGuid) then return KINDS.theDevilSwap({}, color, cardName) end
        if not CardEngine.destroyItem(effect.targetGuid, color, effect.itemName) then return true end -- nao foi destruido: nao rouba
        return KINDS.devilSteal({}, color, cardName)
    end
    KINDS.devilSteal = function(_, color, cardName)
        local opts = {}
        for _, it in ipairs(PlayerCards.inPlay(color)) do
            if it.ownerColor ~= color then table.insert(opts, { label = "Roubar: " .. it.label, kind = "devilStealPick", targetGuid = it.guid, mustChoose = true }) end
        end
        if not opts[1] then return true end
        return modal(color, plain(cardName) .. " — Roubar Item", opts)
    end
    KINDS.devilStealPick = function(effect, color, cardName)
        local it = PlayerCards.findInPlay(color, effect.targetGuid)
        if not it or it.ownerColor == color then return KINDS.devilSteal({}, color, cardName) end
        if it.slotId then return KINDS.stealFromShopPick({ targetGuid = it.guid, slotId = it.slotId }, color, cardName) end
        return KINDS.transferCardGuidToPlayer({ targetGuid = it.guid, destColor = color }, color, it.name)
    end
    KINDS.devilStealCardGuid = KINDS.devilStealPick -- nome da opcao em partidas salvas com a janela aberta

    -- ------------------------------------------------------------------------
    -- MAQUINA DE DOACAO: entregar outro item nao eterno seu e o custo dos 8c
    -- ------------------------------------------------------------------------
    local function donations(color, machine)
        local list = {}
        for _, it in ipairs(PlayerCards.items(color)) do if it.guid ~= machine then table.insert(list, it) end end
        return list
    end

    function ItemTrade.refuseDonation(ctx) return not donations(ctx.ownerColor, ctx.guid)[1] and "Voce nao tem outro item nao eterno para dar." or nil end
    KINDS.donatePick = function(effect, color, cardName)
        local opts = {}
        for _, it in ipairs(donations(color, effect.cardGuid)) do table.insert(opts, { label = "Dar: " .. it.name, kind = "donateTo", targetGuid = it.guid, cardGuid = effect.cardGuid }) end
        if not opts[1] then return true end
        return modal(color, plain(cardName) .. " — Dar qual item?", opts)
    end
    KINDS.donateTo = function(effect, color, cardName)
        local opts = {}
        for _, c in ipairs(others(color)) do table.insert(opts, { label = "Dar para " .. colorName(c), kind = "donateDone", targetGuid = effect.targetGuid, cardGuid = effect.cardGuid, destColor = c }) end
        if #opts == 1 then return KINDS.donateDone(opts[1], color, cardName) end
        return modal(color, plain(cardName) .. " — Dar a quem?", opts)
    end
    KINDS.donateDone = function(effect, color, cardName)
        local it = PlayerCards.findItem(color, effect.targetGuid)
        if not it then return KINDS.donatePick(effect, color, cardName) end
        KINDS.transferCardGuidToPlayer({ targetGuid = it.guid, destColor = effect.destColor }, color, it.name)
        return KINDS.gainCoins({ amount = 8 }, color, plain(cardName))
    end

    -- ------------------------------------------------------------------------
    -- TROCAR
    -- ------------------------------------------------------------------------
    -- Cada carta vai para o lugar da outra. Trocar nao e ganhar
    function ItemTrade.swapCards(guidA, colorA, guidB, colorB, cardName)
        local a, b = getObjectFromGUID(guidA), getObjectFromGUID(guidB)
        if not valid(a) or not valid(b) then return false end
        local pa, pb = a.getPosition(), b.getPosition()
        TableAPI.handOver(a, colorB, pb)
        TableAPI.handOver(b, colorA, { x = pa.x, y = pa.y + 0.8, z = pa.z }) -- mais alto: as duas se cruzam no caminho
        say("TRIGGER", plain(cardName) .. ": " .. nameOf(a) .. " por " .. nameOf(b), label(colorA) .. " e " .. label(colorB) .. " trocaram de item.", colorA)
        Wait.time(function() FS4.CardButtons.refreshAll() FS4.MaxLife.syncLifeBonus() FS4.Combat.refreshAttackCounters() end, 1)
        return true
    end

    -- Isca
    KINDS.decoyAsk = function(effect, color, cardName)
        local opts, card = {}, getObjectFromGUID(effect.cardGuid)
        if not valid(card) or FS4.CardButtons.findCardOwner(card) ~= color then return true end -- copia da Carta "?", ou a Isca ja saiu
        for _, c in ipairs(others(color)) do
            for _, it in ipairs(PlayerCards.items(c)) do
                table.insert(opts, { label = "Trocar por: " .. it.name .. " (" .. colorName(c) .. ")", kind = "decoyPick", targetGuid = it.guid, victimColor = c, cardGuid = effect.cardGuid, mustChoose = true })
            end
        end
        if not opts[1] then return nothingToDo(effect.cardGuid, color, cardName, "Nenhum outro jogador tem item nao eterno.") end
        return modal(color, plain(cardName) .. " — Trocar por qual item?", opts)
    end
    KINDS.decoyPick = function(effect, color, cardName)
        local card = getObjectFromGUID(effect.cardGuid)
        if not PlayerCards.findItem(effect.victimColor, effect.targetGuid) or not valid(card) or FS4.CardButtons.findCardOwner(card) ~= color then return KINDS.decoyAsk(effect, color, cardName) end
        return ItemTrade.swapCards(effect.cardGuid, color, effect.targetGuid, effect.victimColor, cardName)
    end
    -- Dedo!: um item seu por um de quem rolou
    KINDS.fingerSwap = function(effect, color, cardName)
        local roller, opts = effect.rollerColor, {}
        if not PlayerCards.items(color)[1] then return true end
        for _, it in ipairs(PlayerCards.items(roller)) do table.insert(opts, { label = "Pegar: " .. it.name, kind = "fingerMine", rollerColor = roller, targetGuid = it.guid }) end
        if not opts[1] then return true end
        table.insert(opts, Common.decline("Nao trocar"))
        return modal(color, plain(cardName) .. " — Trocar com " .. label(roller) .. "?", opts)
    end
    KINDS.fingerMine = function(effect, color, cardName)
        local opts = {}
        for _, it in ipairs(PlayerCards.items(color)) do table.insert(opts, { label = "Dar: " .. it.name, kind = "fingerDone", rollerColor = effect.rollerColor, targetGuid = effect.targetGuid, mine = it.guid }) end
        table.insert(opts, Common.decline("Nao trocar"))
        return modal(color, plain(cardName) .. " — Dar qual item em troca?", opts)
    end
    KINDS.fingerDone = function(effect, color, cardName)
        if not PlayerCards.findItem(color, effect.mine) or not PlayerCards.findItem(effect.rollerColor, effect.targetGuid) then return KINDS.fingerSwap(effect, color, cardName) end
        return ItemTrade.swapCards(effect.mine, color, effect.targetGuid, effect.rollerColor, cardName)
    end

    FS4.ItemTrade = ItemTrade
end
