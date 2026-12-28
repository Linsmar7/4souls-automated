-- ============================================================================
-- 10j_shop_effects.lua — Efeitos da Loja e do baralho de tesouros: ganhar, trocar o que esta a venda, abrir espacos
-- ============================================================================

FS4 = FS4 or {}

do
    local ShopEffects = {}
    local CardEngine = FS4.CardEngine
    local KINDS = CardEngine.KINDS
    local Common = FS4.Common
    local D, say, label, colorName, plain, warn, valid, players, modal = Common.data, Common.say, Common.label, Common.colorName, Common.plain, Common.warn, Common.valid, Common.players, Common.modal
    local has, catalogName = Common.has, Common.catalogName
    local amountOf = CardEngine.amountOf
    local TableAPI = FS4.TableAPI

    local MAX_SLOTS = 5

    KINDS.gainTreasure = function(effect, color, cardName)
        local count = math.max(1, amountOf(effect))
        for i = 1, count do
            -- Espera a carta anterior pousar, senao as duas vao para o mesmo slot
            Wait.time(function() FS4.Shop.gainTopDeck(color, "Motivo: Efeito automatico de " .. cardName .. ".", i == 1 and count or 0) end, (i - 1) * 0.9)
        end
        return true
    end

    -- Cartao de credito: so um item da Loja (o topo do baralho nao e), e so se for o primeiro do turno.
    -- Quem compra e o jogador da vez
    KINDS.freeFirstShopBuyThisTurn = function(_, color, cardName)
        local d = D()
        local buyer = d.activeColor or color
        if (d.shopItemsBought or {})[buyer] then
            warn(color, cardName, label(buyer) .. " ja comprou um item da Loja neste turno: o proximo nao e o primeiro.")
            return true
        end
        d.freeShopBuyThisTurn[buyer] = "SHOP"
        say("LOJA", cardName .. ": o 1o item da Loja custa 0c (" .. label(buyer) .. ")", "So neste turno, e nao vale para o topo do baralho.", buyer)
        return true
    end
    KINDS.expandShopSlots = function(effect, _, cardName)
        local d = D()
        d.shopSlotsCount = math.min(MAX_SLOTS, (tonumber(d.shopSlotsCount) or FS4.Config.DEFAULT_SHOP_SLOTS) + amountOf(effect))
        FS4.Shop.refillEmptySlots("Slots da loja expandidos por " .. cardName, false)
        return true
    end

    -- ------------------------------------------------------------------------
    -- TROCAR O QUE ESTA A VENDA
    -- ------------------------------------------------------------------------
    KINDS.discardShopSlot = function(_, color, cardName)
        local opts = {}
        for _, it in ipairs(FS4.Shop.cards()) do table.insert(opts, { label = "Descartar Loja " .. it.slotId .. ": " .. it.name, kind = "swapShopSlotId", slotId = it.slotId }) end
        if not opts[1] then return true end
        return modal(color, cardName .. " — Descartar Item da Loja", opts)
    end
    KINDS.swapShopSlotId = function(effect, color) return FS4.Shop.discardAndReplace(tonumber(effect.slotId) or 1, color) end
    -- Descarta tudo o que esta a venda e repoe
    KINDS.flushShop = function()
        for i = 1, math.min(MAX_SLOTS, math.max(2, D().shopSlotsCount or 2)) do
            local card = FS4.Shop.getCardInSlot(i)
            if valid(card) then TableAPI.discardCard(card, "TREASURE", false) end
        end
        Wait.time(function() FS4.Shop.refillEmptySlots("Reposicao apos Descarga!", true) end, 0.7)
        return true
    end
    -- Descarga!: os itens da Loja vao para o fundo do baralho
    KINDS.flushTreasures = function(_, color, cardName)
        FS4.DeckLook.whenFree("TREASURE", function()
            local n = 0
            for i = 1, MAX_SLOTS do
                local card = FS4.Shop.getCardInSlot(i)
                if valid(card) and card.tag == "Card" and TableAPI.putInDeck(card, "TREASURE", true) then n = n + 1 end
            end
            say("LOJA", plain(cardName) .. ": " .. n .. " item(ns) da Loja no fundo do baralho", "Escolha de " .. label(color) .. ".", color)
            Wait.time(function() FS4.Shop.refillEmptySlots("Motivo: " .. plain(cardName) .. ".", true) end, 1)
        end)
        return true
    end

    local function shopChoices(kind, mustChoose)
        local opts = {}
        for _, it in ipairs(FS4.Shop.cards()) do table.insert(opts, { label = "Descartar: " .. it.name, kind = kind, slotId = it.slotId, targetGuid = it.guid, mustChoose = mustChoose }) end
        return opts
    end

    -- O item escolhido vai para o descarte. false = ele saiu da Loja com a janela aberta
    local function discardChosen(effect, color)
        local card = FS4.Shop.getCardInSlot(effect.slotId)
        if not valid(card) or card.getGUID() ~= effect.targetGuid then return false end
        FS4.Shop.discardAndReplace(effect.slotId, color)
        return true
    end

    -- Cartao de Fidelidade: depois de olhar, por um item da Loja no descarte e obrigatorio
    KINDS.mustDiscardShopItem = function(_, color, cardName)
        local opts = shopChoices("discardShopCard", true)
        return not opts[1] or modal(color, plain(cardName) .. " — Descartar item da Loja", opts)
    end
    KINDS.discardShopCard = function(effect, color, cardName) return discardChosen(effect, color) or KINDS.mustDiscardShopItem({}, color, cardName) end

    -- Indefinido, no inicio do turno
    KINDS.mayDiscardShopItem = function(_, color, cardName)
        local opts = shopChoices("mayDiscardShopPick")
        if not opts[1] then return true end
        table.insert(opts, Common.decline("Nao descartar nada"))
        return modal(color, plain(cardName) .. " — Descartar item da Loja?", opts)
    end
    KINDS.mayDiscardShopPick = function(effect, color, cardName) return discardChosen(effect, color) or KINDS.mayDiscardShopItem({}, color, cardName) end
    -- Reabastecer: qualquer numero de itens da Loja; o que entra no lugar nao pode ser descartado de novo
    KINDS.restock = function(effect, color, cardName)
        local skip, opts = {}, {}
        for _, s in ipairs(effect.skip or {}) do skip[s] = true end
        for _, it in ipairs(FS4.Shop.cards()) do
            if not skip[it.slotId] then table.insert(opts, { label = "Descartar: " .. it.name, kind = "restockPick", slotId = it.slotId, targetGuid = it.guid, skip = effect.skip }) end
        end
        if not opts[1] then return true end
        table.insert(opts, Common.decline(effect.skip and "Parar" or "Nao descartar nada"))
        return modal(color, plain(cardName) .. " — Descartar itens da Loja?", opts)
    end
    KINDS.restockPick = function(effect, color, cardName)
        local skip = { effect.slotId }
        for _, s in ipairs(effect.skip or {}) do table.insert(skip, s) end
        local card = FS4.Shop.getCardInSlot(effect.slotId)
        if valid(card) and card.getGUID() == effect.targetGuid then FS4.Shop.discardAndReplace(effect.slotId, color) end
        return KINDS.restock({ skip = skip }, color, cardName)
    end

    -- ------------------------------------------------------------------------
    -- ALGUEM COMPROU OU GANHOU UM TESOURO
    -- ------------------------------------------------------------------------
    -- Caixa do Keeper: outro jogador comprou da Loja
    function ShopEffects.onShopBuy(buyer)
        for _, c in ipairs(players()) do
            if c ~= buyer and has(c, "932532") then
                TableAPI.changeCoins(c, 2)
                TableAPI.drawLootToPlayer(c, 1)
                say("LOJA", "Caixa do Keeper (" .. colorName(c) .. "): +2c e +1 Loot!", colorName(buyer) .. " comprou um item da Loja.", c)
            end
        end
    end

    -- Moeda Trapaceira: comprar da Loja ou do topo da 1c
    function ShopEffects.onPurchase(color)
        FS4.Rooms.recordSocialGoal("buys")
        if not has(color, "fbd4db") then return end
        TableAPI.changeCoins(color, 1)
        say("LOJA", catalogName("fbd4db") .. ": +1c (" .. label(color) .. ")", "Comprou um tesouro.", color)
    end
    -- Damocles: +1 por ganho, nao importa quantos. Comprar, roubar e receber nao sao ganhar tesouro (livro de regras, p. 22)
    function ShopEffects.onTreasuresGained(color, howMany)
        if not has(color, "9939fc") then return end
        Wait.time(function() FS4.Shop.gainTopDeck(color, "Motivo: Damocles da +1 tesouro a cada ganho.", 0) end, 0.95 * howMany)
    end

    FS4.ShopEffects = ShopEffects
end
