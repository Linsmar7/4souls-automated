-- ============================================================================
-- 10d_deck_effects.lua — Efeitos que levam cartas dos baralhos para os descartes e de volta. Olhar cartas fica em 10d_deck_look.lua
-- ============================================================================

FS4 = FS4 or {}

do
    local DeckEffects = {}
    local CardEngine = FS4.CardEngine
    local KINDS = CardEngine.KINDS
    local Common = FS4.Common
    local D, say, label, plain, nameOf, valid, modal = Common.data, Common.say, Common.label, Common.plain, Common.nameOf, Common.valid, Common.modal
    local nothingToDo = FS4.CustomCards.nothingToDo
    local TableAPI = FS4.TableAPI

    local DECKS = { "LOOT", "TREASURE", "MONSTER", "ROOM" }
    local function deckOptions(kind, verb, getPile, cardGuid)
        local opts = {}
        for _, key in ipairs(DECKS) do
            if (key ~= "ROOM" or D().roomsEnabled) and valid(getPile(key)) then
                table.insert(opts, { label = verb .. FS4.Config.DECKS[key].nome, kind = kind, deckKey = key, cardGuid = cardGuid, mustChoose = kind == "millDeckPick" })
            end
        end
        return opts
    end
    KINDS.millDeck = function(effect, color, cardName)
        local opts = deckOptions("millDeckPick", "Descartar o topo de: ", TableAPI.getDeckObject)
        if not opts[1] then return true end
        return modal(color, cardName .. " — Inicio do turno", opts)
    end
    KINDS.millDeckPick = function(effect, color, cardName)
        local key = effect.deckKey
        local pos = FS4.Config.DECKS[key].discardPos
        TableAPI.drawTopToPosition(key, { x = pos.x, y = pos.y + 3, z = pos.z }, { 0, 180, 0 }, function(card)
            if not valid(card) then return end
            say("TRIGGER", plain(cardName) .. ": " .. nameOf(card, "carta") .. " foi para o descarte", "Topo do baralho de " .. FS4.Config.DECKS[key].nome .. ".", color)
            TableAPI.discardCard(card, key, true)
        end)
        return true
    end

    -- Descascador de Batata: o topo de cada baralho
    KINDS.millAllDecks = function(_, color, cardName)
        for _, key in ipairs(DECKS) do
            if key ~= "ROOM" or D().roomsEnabled then KINDS.millDeckPick({ deckKey = key }, color, cardName) end
        end
        return true
    end

    -- A Maldicao
    KINDS.raiseDiscard = function(effect, color, cardName)
        local opts = deckOptions("raiseDiscardPick", "Descarte de ", TableAPI.getDiscardObject, effect.cardGuid)
        if not opts[1] then return nothingToDo(effect.cardGuid, color, cardName, "Nao ha carta em nenhum descarte.", "Descartes vazios") end
        return modal(color, cardName .. " — Topo do descarte volta ao baralho", opts)
    end
    KINDS.raiseDiscardPick = function(effect, color, cardName)
        local key = effect.deckKey
        local pile = TableAPI.getDiscardObject(key)
        if not valid(pile) then return KINDS.raiseDiscard(effect, color, plain(cardName)) end
        FS4.DeckLook.whenFree(key, function()
            local function put(card)
                if not valid(card) then return end
                TableAPI.putInDeck(card, key, false)
                say("TRIGGER", plain(cardName) .. ": topo do descarte voltou ao baralho", "Baralho de " .. FS4.Config.DECKS[key].nome .. ".", color)
            end
            if pile.tag ~= "Deck" then return put(pile) end
            local pos = pile.getPosition()
            pile.takeObject({ position = { pos.x, pos.y + 3, pos.z }, smooth = false, callback_function = put })
        end)
        return true
    end

    -- ------------------------------------------------------------------------
    -- MONSTROS DO DESCARTE
    -- ------------------------------------------------------------------------
    -- Monstros no descarte (evento nao conta): { guid, name }
    function DeckEffects.deadMonsters()
        local pile, list = TableAPI.getDiscardObject("MONSTER"), {}
        if not valid(pile) then return list end
        local cards = pile.tag == "Deck" and pile.getObjects() or { { guid = pile.getGUID(), name = pile.getName() } }
        for _, info in ipairs(cards) do
            local db = FS4.CardsDB[info.guid]
            if db and db.tipo == "MONSTRO" then table.insert(list, { guid = info.guid, name = db.nome }) end
        end
        return list
    end

    -- A Pa: um monstro para o topo do baralho
    -- many = quantos quiser, um de cada vez (Vamos Ir Mais Fundo!)
    KINDS.shovelMonster = function(effect, color, cardName)
        local opts = {}
        for _, m in ipairs(DeckEffects.deadMonsters()) do
            table.insert(opts, { label = "Por no topo: " .. m.name, kind = "shovelPick", targetGuid = m.guid, cardGuid = effect.cardGuid, many = effect.many, mustChoose = not effect.many })
        end
        if not opts[1] then return nothingToDo(effect.cardGuid, color, cardName, "Nao ha monstro no descarte (evento nao conta).") end
        if effect.many then table.insert(opts, 1, Common.decline("Pronto, mais nenhum")) end
        return modal(color, plain(cardName) .. " — Monstro do descarte", opts)
    end
    KINDS.shovelPick = function(effect, color, cardName)
        local there = false
        for _, m in ipairs(DeckEffects.deadMonsters()) do there = there or m.guid == effect.targetGuid end
        if not there then return KINDS.shovelMonster(effect, color, cardName) end
        TableAPI.withCard(effect.targetGuid, "MONSTER", function()
            FS4.DeckLook.whenFree("MONSTER", function()
                local card = getObjectFromGUID(effect.targetGuid)
                if not valid(card) then return end
                say("MONSTRO", plain(cardName) .. ": " .. nameOf(card, "Monstro") .. " foi para o topo", "Escolha de " .. label(color) .. ".", color)
                TableAPI.putInDeck(card, "MONSTER", false)
                if effect.many then Wait.time(function() if DeckEffects.deadMonsters()[1] then KINDS.shovelMonster(effect, color, cardName) end end, 0.6) end
            end)
        end)
        return true
    end

    -- Chave Vermelha: "Isto nao pode ser ativado durante um ataque"
    KINDS.redKey = function(effect, color, cardName)
        if FS4.Combat.isActive() then return nothingToDo(effect.cardGuid, color, cardName, "Nao pode ser ativada durante um ataque.") end
        for _, ef in ipairs(CardEngine.markedEffects(effect.cardGuid, FS4.CardsDB["cade6e"].efeitos)) do
            if ef.trigger == "onActivate" then CardEngine.runEffectDef(ef, color, cardName) end
        end
        return true
    end

    FS4.DeckEffects = DeckEffects
end
