-- ============================================================================
-- 02b_player_cards.lua — O que cada jogador tem: loots na mao, itens e maldicoes na mesa.
-- Quem procura uma carta de um jogador por um destes tipos usa estas listas
-- ============================================================================

FS4 = FS4 or {}

do
    local PlayerCards = {}

    local FIRST_ITEM, LAST_ITEM = 3, 14 -- espacos dos itens que nao sao o inicial (TableAPI.cardAtSpot)
    -- Os espacos das maldicoes (15 e 16) vem primeiro; sem lugar neles, a carta fica entre os itens
    local CURSE_SPOTS = { 15, 16, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14 }

    -- O tipo no banco decide: "Bau Amaldicoado", "Olho Amaldicoado" e "Maldicao da Torre" nao sao Maldicoes.
    -- Nome e etiqueta so valem para cartas fora do banco
    function PlayerCards.isCurse(guid, name, card)
        local db = guid and FS4.CardsDB[guid] or nil
        if db then return db.tipo == "MALDICAO" end
        local lower = tostring(name or ""):lower()
        return lower:find("curse", 1, true) ~= nil or lower:find("maldi", 1, true) ~= nil
            or (FS4.TableAPI.isValid(card) and card.hasTag("M_CURSE"))
    end

    -- Personagem, pelo sorteio do mod ou pelo cadastro
    function PlayerCards.isCharacter(guid)
        local db = FS4.CardsDB[guid]
        return PERSONAGENS[guid] ~= nil or (db ~= nil and db.tipo == "PERSONAGEM")
    end

    -- Eterno: personagem, item inicial ou carta com a marca. Uma copia de item eterno nao e eterna
    function PlayerCards.isEternal(obj)
        local g = obj.getGUID()
        return PERSONAGENS[g] ~= nil or ITENS[g] ~= nil
            or obj.hasTag("Eternal") or obj.hasTag("Character")
    end

    -- Cartas nos espacos de item que algo pode destruir: { guid, name }. Uma maldicao sem lugar proprio tambem aparece
    function PlayerCards.destroyable(color)
        local list, seen = {}, {}
        if (FS4.State.data.eternalItemsThisTurn or {})[color] then return list end -- Algiz: tudo eterno ate o fim do turno
        for idx = FIRST_ITEM, LAST_ITEM do
            local card = FS4.TableAPI.cardAtSpot(color, idx)
            local guid = card and card.getGUID()
            if card and not seen[guid] and not PlayerCards.isEternal(card) then
                seen[guid] = true
                table.insert(list, { guid = guid, name = FS4.TableAPI.getCardDisplayName(card, "Item (Slot " .. idx .. ")") })
            end
        end
        return list
    end

    -- Maldicao na mesa nao e item: nao pode ser entregue nem roubada
    function PlayerCards.withoutCurses(items)
        local list = {}
        for _, it in ipairs(items) do
            if not PlayerCards.isCurse(it.guid, it.name, getObjectFromGUID(it.guid)) then table.insert(list, it) end
        end
        return list
    end

    -- Itens nao eternos do jogador
    function PlayerCards.items(color) return PlayerCards.withoutCurses(PlayerCards.destroyable(color)) end

    function PlayerCards.findItem(color, guid)
        for _, it in ipairs(PlayerCards.items(color)) do if it.guid == guid then return it end end
        return nil
    end

    -- O que da para destruir na mesa de cada jogador, comecando por first: { guid, name, ownerColor }
    function PlayerCards.destroyableOfAll(first)
        local list, owners = {}, { first }
        for _, c in ipairs(FS4.Common.playersOrColors()) do if c ~= first then table.insert(owners, c) end end
        for _, owner in ipairs(owners) do
            for _, it in ipairs(PlayerCards.destroyable(owner)) do table.insert(list, { guid = it.guid, name = it.name, ownerColor = owner }) end
        end
        return list
    end

    -- "Enxofre (Azul)": o dono so aparece quando nao e quem esta escolhendo
    function PlayerCards.itemLabel(it, color)
        return it.name .. (it.ownerColor == color and "" or (" (" .. FS4.Config.getColorName(it.ownerColor) .. ")"))
    end

    -- Maldicoes que estao com o jogador: { guid, name, card }
    function PlayerCards.curses(color)
        local list, seen = {}, {}
        for _, idx in ipairs(CURSE_SPOTS) do
            local card = FS4.TableAPI.cardAtSpot(color, idx)
            local guid = card and card.getGUID()
            if card and not seen[guid] then
                seen[guid] = true
                local name = FS4.TableAPI.getCardDisplayName(card, "")
                if PlayerCards.isCurse(guid, name, card) then table.insert(list, { guid = guid, name = name, card = card }) end
            end
        end
        return list
    end

    -- Itens nao eternos em jogo: os dos jogadores, comecando por color, e os da Loja.
    -- { guid, name, label, ownerColor } ou { guid, name, label, slotId }
    function PlayerCards.inPlay(color)
        local list = {}
        for _, c in ipairs(FS4.Common.everyone(color)) do
            for _, it in ipairs(PlayerCards.items(c)) do
                table.insert(list, { guid = it.guid, name = it.name, ownerColor = c, label = it.name .. " (" .. FS4.Config.getColorName(c) .. ")" })
            end
        end
        for _, it in ipairs(FS4.Shop.cards()) do
            if not PlayerCards.isEternal(getObjectFromGUID(it.guid)) then
                table.insert(list, { guid = it.guid, name = it.name, slotId = it.slotId, label = it.name .. " (Loja)" })
            end
        end
        return list
    end
    function PlayerCards.findInPlay(color, guid)
        for _, it in ipairs(PlayerCards.inPlay(color)) do if it.guid == guid then return it end end
        return nil
    end

    -- Loots na mao: { guid, name }
    function PlayerCards.hand(color)
        local list = {}
        local ok, hand = pcall(function() return Player[color].getHandObjects(1) end)
        if not ok or type(hand) ~= "table" or #hand == 0 then
            ok, hand = pcall(function() return Player[color].getHandObjects() end)
        end
        if not ok or type(hand) ~= "table" then return list end
        for _, card in ipairs(hand) do
            if FS4.TableAPI.isValid(card) and card.tag == "Card" then
                table.insert(list, { guid = card.getGUID(), name = FS4.TableAPI.getCardDisplayName(card, "Loot") })
            end
        end
        return list
    end

    FS4.PlayerCards = PlayerCards
end
