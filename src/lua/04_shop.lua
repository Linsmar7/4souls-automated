-- ============================================================================
-- 04_shop.lua — Automacao completa da Loja (compra, ganho gratis, reposicao)
-- ============================================================================

FS4 = FS4 or {}

do
    local Shop = {}
    local say, label = FS4.Common.say, FS4.Common.label

    function Shop.getSlotConfig(slotId)
        return FS4.Config.SHOP_SLOTS[slotId]
    end

    function Shop.getCardInSlot(slotId)
        local cfg = Shop.getSlotConfig(slotId)
        if not cfg then return nil end
        return FS4.TableAPI.getTopCardAt(cfg.pos, FS4.Config.SLOT_RADIUS)
    end

    -- Itens a venda: { slotId, guid, name }
    function Shop.cards()
        local list = {}
        for i = 1, 5 do
            local card = Shop.getCardInSlot(i)
            if FS4.TableAPI.isValid(card) and card.tag == "Card" then
                table.insert(list, { slotId = i, guid = card.getGUID(), name = FS4.TableAPI.getCardDisplayName(card, "Tesouro") })
            end
        end
        return list
    end

    -- Repoe um slot especifico da loja se estiver vazio
    function Shop.refillSlot(slotId, silent, callback)
        local cfg = Shop.getSlotConfig(slotId)
        if not cfg then
            if callback then callback(false) end
            return
        end

        local existing = Shop.getCardInSlot(slotId)
        if FS4.TableAPI.isValid(existing) then
            if callback then callback(false) end
            return
        end

        FS4.TableAPI.drawTopToPosition("TREASURE", cfg.pos, { 0, 180, 0 }, function(card)
            if FS4.TableAPI.isValid(card) then
                if not silent then
                    say("LOJA", "Slot " .. tostring(slotId) .. " da Loja reposto",
                        "Novo tesouro revelado do baralho (" .. FS4.TableAPI.getCardDisplayName(card, "Tesouro") .. ").")
                end
                Wait.time(function()
                    FS4.HUD.refreshShop()
                end, 0.35)
                if callback then callback(true, card) end
            else
                if callback then callback(false) end
            end
        end)
    end

    -- Repoe todos os slots ativos vazios (padrao 2, ate 5)
    function Shop.refillEmptySlots(reason, silent, callback)
        local maxSlots = math.min(5, math.max(1, FS4.State.data.shopSlotsCount or 2))
        local refilled = 0
        local idx = 1

        local function step()
            if idx > maxSlots then
                if refilled > 0 and not silent then
                    FS4.Notifier.notify({
                        category = "LOJA",
                        title = "Loja atualizada (+" .. tostring(refilled) .. " item(ns))",
                        reason = reason or "Motivo: Slots vazios da loja foram preenchidos com Tesouros."
                    })
                end
                Wait.time(function()
                    FS4.HUD.refreshShop()
                end, 0.4)
                if callback then callback(refilled) end
                return
            end

            local currentSlot = idx
            idx = idx + 1
            local existing = Shop.getCardInSlot(currentSlot)
            if FS4.TableAPI.isValid(existing) then
                step()
            else
                Shop.refillSlot(currentSlot, true, function(ok)
                    if ok then refilled = refilled + 1 end
                    Wait.time(step, 0.25)
                end)
            end
        end

        step()
    end

    -- Quanto o jogador paga agora. fromSlot: item a venda na Loja (falso = topo do baralho)
    -- Devolve o preco, os textos dos descontos e quem deu a compra de graca ("room" ou "creditCard")
    local function priceOf(playerColor, fromSlot)
        local d = FS4.State.data
        local base = math.max(0, tonumber(d.shopPrice) or FS4.Config.DEFAULT_SHOP_PRICE)
        local discount, sources = FS4.CardEngine.getShopDiscount(playerColor)
        -- Cartao de credito, Bencao do Desconto e Pena dos Pobres falam de item da Loja: no topo nao valem
        if not fromSlot then return math.max(0, base - discount), sources end

        local roomDiscount, discountRoom = FS4.Rooms.getShopDiscount(playerColor)
        if roomDiscount > 0 and discountRoom then
            discount = discount + roomDiscount
            table.insert(sources, "Sala " .. discountRoom .. " (-" .. roomDiscount .. "c)")
        end
        local freeByRoom, freeRoom = FS4.Rooms.hasFreeShopBuy(playerColor)
        if freeByRoom then
            table.insert(sources, "Sala " .. freeRoom .. " (0c)")
            return 0, sources, "room"
        elseif d.freeShopBuyThisTurn[playerColor] then
            table.insert(sources, "Cartao de Credito (0c)")
            return 0, sources, "creditCard"
        end
        return math.max(0, base - discount), sources
    end

    local function canPay(playerColor, price, what)
        local coins = FS4.TableAPI.getCoins(playerColor)
        if coins >= price then return true end
        FS4.Notifier.warnPlayer(playerColor, "Moedas insuficientes", "Voce tem " .. coins .. "c e precisa de " .. price .. "c para " .. what .. ".")
        return false
    end

    -- Modo agil: o contador de compras nunca bloqueia, so mostra quantas faltam
    local function countBuy(playerColor)
        local d = FS4.State.data
        if d.activeColor == playerColor and d.shopBuysRemaining > 0 then d.shopBuysRemaining = d.shopBuysRemaining - 1 end
    end

    -- Compra um item de um slot da loja (cobra moedas, move para mesa do jogador, repoe slot)
    function Shop.buySlot(slotId, playerColor)
        if not FS4.Config.isValidPlayerColor(playerColor) then
            FS4.Notifier.warnPlayer(playerColor, "Cor invalida", "Sente em uma cor de jogador para comprar na loja.")
            return false
        end
        if FS4.TurnEngine.warnTurnOver(playerColor) then return false end

        local card = Shop.getCardInSlot(slotId)
        if not FS4.TableAPI.isValid(card) then
            FS4.Notifier.warnPlayer(playerColor, "Slot " .. tostring(slotId) .. " vazio", "Use 'Repor Loja' para revelar um novo tesouro.")
            return false
        end

        local price, discSources, free = priceOf(playerColor, true)
        if not canPay(playerColor, price, "comprar na loja") then return false end

        local slotDest = FS4.TableAPI.findFreeItemSlot(playerColor)
        local cardName = FS4.TableAPI.getCardDisplayName(card, "Tesouro")
        local playerLabel = label(playerColor)

        -- Debita moedas
        if free == "creditCard" then FS4.State.data.freeShopBuyThisTurn[playerColor] = nil end
        if free == "room" then FS4.State.data.roomFreeBuyUsed = true end
        FS4.State.data.shopItemsBought[playerColor] = true
        if price > 0 then
            FS4.TableAPI.changeCoins(playerColor, -price)
        end

        FS4.TableAPI.moveToSlot(card, slotDest)

        countBuy(playerColor)

        local discNote = (#discSources > 0) and (" [Desconto: " .. table.concat(discSources, ", ") .. "]") or ""
        FS4.Notifier.notify({
            category = "LOJA",
            title = playerLabel .. " comprou " .. cardName .. " (" .. tostring(price) .. "c)",
            reason = "Pagou " .. tostring(price) .. "c por " .. cardName .. discNote .. " — item enviado para sua mesa e slot reposto.",
            color = playerColor
        })
        FS4.ShopEffects.onShopBuy(playerColor)
        FS4.ShopEffects.onPurchase(playerColor)

        -- Repoe o slot apos a carta sair da zona
        Wait.time(function()
            Shop.refillSlot(slotId, true)
            FS4.HUD.refreshAll()
        end, 0.55)

        return true
    end

    -- Lugar para uma carta que ainda vai sair do baralho: escolhido na hora em que ela sai
    local function freeItemSpot(playerColor)
        return function()
            local slot = FS4.TableAPI.findFreeItemSlot(playerColor)
            return slot.pos, slot.rot
        end
    end

    -- Compra cega do topo do baralho de Tesouros (regra oficial: 10c pelo topo do deck)
    function Shop.buyTopDeck(playerColor)
        if not FS4.Config.isValidPlayerColor(playerColor) then
            FS4.Notifier.warnPlayer(playerColor, "Cor invalida", "Sente em uma cor de jogador para comprar.")
            return false
        end
        if FS4.TurnEngine.warnTurnOver(playerColor) then return false end

        local price = priceOf(playerColor, false)
        if not canPay(playerColor, price, "comprar do topo") then return false end

        if price > 0 then
            FS4.TableAPI.changeCoins(playerColor, -price)
        end

        FS4.TableAPI.drawTopToPosition("TREASURE", freeItemSpot(playerColor), nil, function(card)
            local cardName = FS4.TableAPI.getCardDisplayName(card, "Tesouro")
            local playerLabel = label(playerColor)

            countBuy(playerColor)

            FS4.Notifier.notify({
                category = "LOJA",
                title = playerLabel .. " comprou do Topo de Tesouros",
                reason = "Pagou " .. tostring(price) .. "c e recebeu " .. cardName .. " na mesa.",
                color = playerColor
            })
            FS4.ShopEffects.onPurchase(playerColor)

            FS4.HUD.refreshAll()
        end)

        return true
    end

    -- Ganhar item da loja GRATIS (recompensa de monstro / efeito de carta)
    function Shop.gainSlot(slotId, playerColor)
        if not FS4.Config.isValidPlayerColor(playerColor) then
            FS4.Notifier.warnPlayer(playerColor, "Cor invalida", "Sente em uma cor de jogador.")
            return false
        end

        local card = Shop.getCardInSlot(slotId)
        if not FS4.TableAPI.isValid(card) then
            FS4.Notifier.warnPlayer(playerColor, "Slot " .. tostring(slotId) .. " vazio", "Nao ha tesouro neste slot.")
            return false
        end

        local slotDest = FS4.TableAPI.findFreeItemSlot(playerColor)

        local cardName = FS4.TableAPI.getCardDisplayName(card, "Tesouro")
        local playerLabel = label(playerColor)

        FS4.TableAPI.moveToSlot(card, slotDest)

        say("LOJA", playerLabel .. " ganhou Tesouro (Gratis)", "Item " .. cardName .. " (Slot " .. tostring(slotId) .. ") ganho sem custo; slot reposto.", playerColor)

        Wait.time(function()
            Shop.refillSlot(slotId, true)
            FS4.HUD.refreshAll()
        end, 0.55)

        return true
    end

    -- Ganhar 1 tesouro GRATIS direto do topo do baralho (muito comum como recompensa!)
    -- howMany = quantos tesouros este ganho tem ao todo (1 se nao disser); 0 = continuacao de um ganho ja contado
    function Shop.gainTopDeck(playerColor, reason, howMany)
        if not FS4.Config.isValidPlayerColor(playerColor) then return false end
        if howMany ~= 0 then FS4.ShopEffects.onTreasuresGained(playerColor, howMany or 1) end
        FS4.TableAPI.drawTopToPosition("TREASURE", freeItemSpot(playerColor), nil, function(card)
            local cardName = FS4.TableAPI.getCardDisplayName(card, "Tesouro")
            local playerLabel = label(playerColor)
            FS4.Notifier.notify({
                category = "LOJA",
                title = playerLabel .. " ganhou Tesouro do Topo",
                reason = reason or ("Motivo: Recebeu " .. cardName .. " gratuitamente na mesa."),
                color = playerColor
            })
            FS4.HUD.refreshAll()
            FS4.BonusSouls.onTreasureGained(playerColor)
        end)
        return true
    end

    -- Descarta um item da loja e repoe com outro do baralho (Restock / efeito de carta)
    function Shop.discardAndReplace(slotId, playerColor)
        local card = Shop.getCardInSlot(slotId)
        if not FS4.TableAPI.isValid(card) then
            Shop.refillSlot(slotId, false)
            return true
        end

        local cardName = FS4.TableAPI.getCardDisplayName(card, "Tesouro")
        local who = label(playerColor)
        FS4.TableAPI.discardCard(card, "TREASURE")

        say("LOJA", "Loja (Slot " .. tostring(slotId) .. ") trocada", who .. " descartou " .. cardName .. " e revelou novo Tesouro.")

        Wait.time(function()
            Shop.refillSlot(slotId, true)
        end, 0.55)
        return true
    end

    function Shop.setSlotCount(targetCount)
        local current = FS4.State.data.shopSlotsCount or 2
        local nextCount = math.min(5, math.max(1, tonumber(targetCount) or current))
        if nextCount == current then return end
        FS4.State.data.shopSlotsCount = nextCount

        if nextCount > current then
            Shop.refillEmptySlots("Motivo: Loja expandida para " .. tostring(nextCount) .. " slots.", false)
        else
            say("LOJA", "Slots da Loja: " .. tostring(nextCount), "Numero de slots ativos da loja ajustado.")
        end

        FS4.BoardButtons.refreshShop()
    end

    function Shop.changeSlotCount(delta)
        Shop.setSlotCount((FS4.State.data.shopSlotsCount or 2) + delta)
    end

    function Shop.changePrice(delta)
        local current = tonumber(FS4.State.data.shopPrice) or 10
        local nextPrice = math.min(25, math.max(0, current + delta))
        if nextPrice == current then return end
        FS4.State.data.shopPrice = nextPrice

        say("LOJA", "Preco da Loja alterado para " .. tostring(nextPrice) .. "c", "Modificador de preco aplicado (ex: Liquidacao / Steam Sale).")

        FS4.BoardButtons.refreshShop()
    end

    FS4.Shop = Shop
end
