-- ============================================================================
-- 10c_loot_discard.lua — Descartar loot: escolhido por quem descarta, a mao inteira, como custo, e o limite de cartas
-- ============================================================================

FS4 = FS4 or {}

do
    local LootDiscard = {}
    local CardEngine = FS4.CardEngine
    local KINDS = CardEngine.KINDS
    local Common = FS4.Common
    local D, say, label, plain, warn, cardOf, modal = Common.data, Common.say, Common.label, Common.plain, Common.warn, Common.cardOf, Common.modal
    local TableAPI = FS4.TableAPI
    local PlayerCards = FS4.PlayerCards

    -- Costela do Greed: habilidades nao fazem descartar loot nem perder dinheiro
    function LootDiscard.isShielded(color, cardName, what)
        local on, card = CardEngine.hasBoardEffect(color, "greedProtection")
        if on then say("TRIGGER", card.name .. " protegeu " .. label(color), "Habilidades nao fazem " .. label(color) .. " " .. what .. " (" .. tostring(cardName) .. ").", color) end
        return on
    end

    KINDS.discardHandCardGuid = function(effect, color, cardName)
        local card = cardOf(effect.targetGuid)
        if not card then return false end
        local name = Common.nameOf(card, "Loot")
        TableAPI.discardCard(card, "LOOT", true)
        say("LOOT", label(color) .. " descartou " .. name, "Descarte forcado por " .. cardName .. ".", color)
        return true
    end

    -- ------------------------------------------------------------------------
    -- A ESCOLHA DE QUEM DESCARTA
    -- ------------------------------------------------------------------------
    -- amount = quantos; after = efeito que vem depois; isCost = e o pagamento de uma habilidade
    -- (fechar a janela desiste, e nada e pago)

    -- A segunda parte recebe em discarded o que foi descartado
    local function runAfter(after, discarded, color, cardName)
        if not after then return true end
        local own = { discarded = discarded }
        for k, v in pairs(after) do own[k] = v end
        return CardEngine.runEffectDef(own, color, cardName)
    end
    KINDS.forceDiscardLoot = function(effect, color, cardName)
        cardName = plain(cardName)
        local left, gone, hand = tonumber(effect.amount) or 1, {}, {}
        for _, g in ipairs(effect.done or {}) do gone[g] = true end
        for _, h in ipairs(PlayerCards.hand(color)) do if not gone[h.guid] then table.insert(hand, h) end end

        -- "Descarte 1, entao ganhe 1": a segunda parte acontece mesmo sem ter o que descartar
        local discarded = {}
        for _, g in ipairs(effect.done or {}) do table.insert(discarded, g) end
        local function finish() return runAfter(effect.after, discarded, color, cardName) end
        if left < 1 then return finish() end
        if not effect.isCost and LootDiscard.isShielded(color, cardName, "descartar loot") then return finish() end
        if #hand < left and effect.isCost then
            warn(color, cardName .. ": nada foi pago", "Faltam cartas de loot na mao.")
            return false
        end
        if #hand <= left then
            if not hand[1] then say("LOOT", cardName .. ": " .. label(color) .. " sem cartas na mao", "Nenhum loot para descartar.", color) end
            for _, h in ipairs(hand) do
                KINDS.discardHandCardGuid({ targetGuid = h.guid }, color, cardName)
                table.insert(discarded, h.guid)
            end
            return finish()
        end
        local opts = {}
        for _, h in ipairs(hand) do
            table.insert(opts, { label = "Descartar: " .. h.name, kind = "discardPick", targetGuid = h.guid, amount = left, done = effect.done, after = effect.after,
                isCost = effect.isCost, mustChoose = not effect.isCost or effect.done ~= nil })
        end
        return modal(color, cardName .. " — Descarte " .. left .. " loot", opts)
    end
    KINDS.discardPick = function(effect, color, cardName)
        local inHand = false
        for _, h in ipairs(PlayerCards.hand(color)) do inHand = inHand or h.guid == effect.targetGuid end
        local rest = { amount = effect.amount, done = effect.done, after = effect.after, isCost = effect.isCost }
        if inHand then -- senao a carta saiu da mao com a janela aberta: pergunta de novo
            KINDS.discardHandCardGuid({ targetGuid = effect.targetGuid }, color, plain(cardName))
            rest.amount, rest.done = effect.amount - 1, { effect.targetGuid }
            for _, g in ipairs(effect.done or {}) do table.insert(rest.done, g) end
            if rest.amount <= 0 then
                return runAfter(rest.after, rest.done, color, plain(cardName))
            end
        end
        return KINDS.forceDiscardLoot(rest, color, cardName)
    end
    -- Infestacao, Gimpy, Lamina Cerimonial: ganhe amount, depois descarte 1
    KINDS.lootThenDiscard = function(effect, color, cardName)
        TableAPI.drawLootToPlayer(color, tonumber(effect.amount) or 1, function()
            Wait.time(function() KINDS.forceDiscardLoot({ amount = 1 }, color, cardName) end, 0.8)
        end)
        say("LOOT", plain(cardName) .. ": +" .. tostring(effect.amount or 1) .. " Loot (" .. label(color) .. ")", "Depois descarta 1 loot a escolha.", color)
        return true
    end
    -- Caixa da Mamae
    KINDS.mayLootThenDiscard = function(_, color, cardName)
        return modal(color, plain(cardName) .. " — Pegar 1 loot e descartar 1?", { { label = "Loot 1, depois descartar 1", kind = "lootThenDiscard", amount = 1 }, Common.decline() })
    end
    -- Cabeca da Cabra: descarta quantos quiser e ganha o mesmo numero
    KINDS.goatHead = function(effect, color, cardName)
        local done, gone, opts = effect.done or {}, {}, {}
        for _, g in ipairs(done) do gone[g] = true end
        for _, h in ipairs(PlayerCards.hand(color)) do
            if not gone[h.guid] then table.insert(opts, { label = "Descartar: " .. h.name, kind = "goatDiscard", targetGuid = h.guid, done = done }) end
        end
        if not opts[1] then return KINDS.goatDone({ done = done }, color, cardName) end
        table.insert(opts, { label = #done == 0 and "Nao descartar" or ("Parar e ganhar " .. #done .. " loot"), kind = "goatDone", done = done, onClose = true })
        return modal(color, plain(cardName) .. " — Descartar loots (" .. #done .. " ate agora)", opts)
    end
    KINDS.goatDiscard = function(effect, color, cardName)
        local done, held = {}, false
        for _, g in ipairs(effect.done or {}) do table.insert(done, g) end
        for _, h in ipairs(PlayerCards.hand(color)) do if h.guid == effect.targetGuid then held = true end end
        if held then
            KINDS.discardHandCardGuid({ targetGuid = effect.targetGuid }, color, plain(cardName))
            table.insert(done, effect.targetGuid)
        end
        return KINDS.goatHead({ done = done }, color, cardName)
    end
    KINDS.goatDone = function(effect, color, cardName)
        if #(effect.done or {}) > 0 then KINDS.drawLoot({ amount = #effect.done }, color, plain(cardName)) end
        return true
    end

    -- ------------------------------------------------------------------------
    -- A MAO INTEIRA
    -- ------------------------------------------------------------------------
    -- Descarta a mao toda; devolve quantas cartas sairam
    local function dropHand(color, cardName)
        local hand = PlayerCards.hand(color)
        if hand[1] and LootDiscard.isShielded(color, cardName, "descartar loot") then return 0 end
        for _, h in ipairs(hand) do
            local card = cardOf(h.guid)
            if card then TableAPI.discardCard(card, "LOOT", true) end
        end
        return #hand
    end
    KINDS.discardHandAndDraw = function(effect, color, cardName)
        local gone, n = dropHand(color, cardName), tonumber(effect.amount) or 3
        Wait.time(function() TableAPI.drawLootToPlayer(color, n) end, 0.35)
        say("LOOT", cardName .. ": descartou " .. gone .. " e +" .. n .. " Loot (" .. label(color) .. ")", "Descarta a mao, depois compra.", color)
        return true
    end
    KINDS.discardHandAndDrawSame = function(_, color, cardName)
        local gone = dropHand(color, cardName)
        if gone > 0 then Wait.time(function() TableAPI.drawLootToPlayer(color, gone) end, 0.35) end
        say("LOOT", cardName .. ": trocou " .. gone .. " carta(s) da mao", label(color) .. " descartou " .. gone .. " e comprou " .. gone .. ".", color)
        return true
    end
    KINDS.discardAllHand = function(_, color, cardName)
        local gone = dropHand(color, cardName)
        say("LOOT", cardName .. ": " .. label(color) .. " descartou a mao (" .. gone .. ")", "Efeito de " .. cardName .. ".", color)
        return true
    end

    -- ------------------------------------------------------------------------
    -- LIMITE DE CARTAS NA MAO
    -- ------------------------------------------------------------------------
    -- Regra do livro (nao e habilidade): no fim do turno, so o jogador da vez descarta ate ter 10.
    -- Efeitos de fim de turno ainda podem entregar cartas: confere de novo um pouco depois
    function LootDiscard.handLimit(color)
        if FS4.Curses.shrinksHand(color) then return KINDS.discardDownTo({ limit = 2 }, color, "Maldicao das Maozinhas") end
        local limit = FS4.Config.HAND_LIMIT
        local function ask()
            local open = { D().pendingChoices[color] }
            for _, e in ipairs(D().pendingChoiceQueue[color] or {}) do table.insert(open, e) end
            for _, e in ipairs(open) do if e.choices[1].kind == "discardDownToCard" then return end end
            if TableAPI.getHandCount(color) > limit then KINDS.discardDownTo({ limit = limit, isRule = true }, color, "Limite de " .. limit .. " cartas na mao") end
        end
        ask()
        local turn = D().turnNumber
        Wait.time(function()
            local d = D()
            if d.activeColor ~= color and (d.turnNumber == turn + 1 or d.turnNumber == turn) then ask() end
        end, 1.8)
    end

    FS4.LootDiscard = LootDiscard
end
