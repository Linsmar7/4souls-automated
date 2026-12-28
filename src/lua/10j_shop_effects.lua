-- ============================================================================
-- 10j_shop_effects.lua — Efeitos da Loja e do baralho de tesouros: ganhar, trocar o que esta a venda, abrir espacos
-- ============================================================================

FS4 = FS4 or {}

do
    local CardEngine = FS4.CardEngine
    local KINDS = CardEngine.KINDS
    local amountOf = CardEngine.amountOf
    local Common = FS4.Common
    local MAX_SLOTS = 5

    KINDS.gainTreasure = function(effect, color, cardName)
        local count = math.max(1, amountOf(effect))
        for i = 1, count do
            -- Espera a carta anterior pousar, senao as duas vao para o mesmo slot
            Wait.time(function() FS4.Shop.gainTopDeck(color, "Motivo: Efeito automatico de " .. cardName .. ".", i == 1 and count or 0) end, (i - 1) * 0.9)
        end
        return true
    end

    -- ------------------------------------------------------------------------
    -- TROCAR O QUE ESTA A VENDA
    -- ------------------------------------------------------------------------
    KINDS.discardShopSlot = function(_, color, cardName)
        local opts = {}
        for i = 1, MAX_SLOTS do
            local card = FS4.Shop.getCardInSlot(i)
            if Common.valid(card) then
                table.insert(opts, { label = "Descartar Loja " .. i .. ": " .. Common.nameOf(card, "Tesouro"), kind = "swapShopSlotId", slotId = i })
            end
        end
        if not opts[1] then return true end
        return CardEngine.openChoiceModal(color, cardName .. " — Descartar Item da Loja", opts)
    end

    KINDS.swapShopSlotId = function(effect, color) return FS4.Shop.discardAndReplace(tonumber(effect.slotId) or 1, color) end

    -- Descarta tudo o que esta a venda e repoe
    KINDS.flushShop = function()
        for i = 1, math.min(MAX_SLOTS, math.max(2, FS4.State.data.shopSlotsCount or 2)) do
            local card = FS4.Shop.getCardInSlot(i)
            if Common.valid(card) then FS4.TableAPI.discardCard(card, "TREASURE", false) end
        end
        Wait.time(function() FS4.Shop.refillEmptySlots("Reposicao apos Descarga!", true) end, 0.7)
        return true
    end

    KINDS.expandShopSlots = function(effect, _, cardName)
        local d = FS4.State.data
        d.shopSlotsCount = math.min(MAX_SLOTS, (tonumber(d.shopSlotsCount) or FS4.Config.DEFAULT_SHOP_SLOTS) + amountOf(effect))
        FS4.Shop.refillEmptySlots("Slots da loja expandidos por " .. cardName, false)
        return true
    end
end
