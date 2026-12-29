-- ============================================================================
-- 10a_card_points.lua — Cartas que juntam pontos (contadores nelas mesmas) e cartas que viram alma
-- ============================================================================

FS4 = FS4 or {}

do
    local CardEngine = FS4.CardEngine
    local KINDS = CardEngine.KINDS
    local TableAPI = FS4.TableAPI
    local Common = FS4.Common
    local say, label, plain, modal = Common.say, Common.label, Common.plain, Common.modal

    -- Poe n pontos na carta que disparou o efeito. Devolve o total, ou 0 se a carta nao esta em jogo
    local function addPoints(effect, color, cardName, n)
        return effect.cardGuid and FS4.CustomCards.addCounters(effect.cardGuid, n, cardName, color) or 0
    end

    KINDS.addCounterSelf = function(effect, color, cardName)
        addPoints(effect, color, cardName, CardEngine.amountOf(effect))
        return true
    end

    -- Como addCounterSelf, mas vale na hora: no inicio e no fim do turno nao passa pela Pilha
    KINDS.addPoint = function(effect, color, cardName)
        addPoints(effect, color, cardName, 1)
        return true
    end
    -- Hipercoagulacao, no fim do turno
    KINDS.hyperEnd = function(effect, color, cardName)
        if FS4.CustomCards.getCounters(effect.cardGuid) < 3 then return true end
        FS4.CustomCards.setCounters(effect.cardGuid, 0)
        TableAPI.drawLootToPlayer(color, 3)
        say("LOOT", cardName .. ": +3 Loot (" .. label(color) .. ")", "Terminou o turno com 3 pontos ou mais; todos foram removidos.", color)
        return true
    end

    -- Caixa do Alabastro: premio no 2o, 4o e 6o ponto
    KINDS.alabasterBoxTick = function(effect, color, cardName)
        local points = addPoints(effect, color, cardName, 1)
        if points == 2 then
            TableAPI.changeCoins(color, 10)
            say("LOJA", cardName .. " (2 pts): +10c!", "2o ponto na Caixa do Alabastro.", color)
        elseif points == 4 then
            TableAPI.drawLootToPlayer(color, 4)
            say("LOOT", cardName .. " (4 pts): +4 Loot!", "4o ponto na Caixa do Alabastro.", color)
        elseif points == 6 then
            FS4.Shop.gainTopDeck(color, "Motivo: 6o ponto na Caixa do Alabastro (+2 Tesouros).", 2)
            Wait.time(function() FS4.Shop.gainTopDeck(color, "Motivo: 2o tesouro da Caixa do Alabastro.", 0) end, 0.5)
        end
        return true
    end

    -- Achocolatado: 3 pontos viram 1 de dano
    KINDS.chocolateMilkTick = function(effect, color, cardName)
        if addPoints(effect, color, cardName, 1) >= 3 then
            FS4.CustomCards.setCounters(effect.cardGuid, 0)
            CardEngine.openTargetPicker(color, cardName .. " (3 pts -> 1 dano)", { kind = "dealDamage", amount = 1, desc = "Achocolatado: 3 pts removidos -> 1 dano" }, "chooseMonsterOrPlayer")
        end
        return true
    end

    -- Gravidez Demoniaca
    KINDS.cambionTick = function(effect, color, cardName)
        if addPoints(effect, color, cardName, 1) >= 6 then
            FS4.CustomCards.setCounters(effect.cardGuid, 0)
            FS4.Shop.gainTopDeck(color, "Motivo: 6o ponto em Gravidez Demoniaca (+1 Tesouro).")
        end
        return true
    end

    -- Jarro de Moscas: tira 1 ponto para ganhar loot, ou 3 para dar dano
    KINDS.jarOfFlies = function(effect, color, cardName)
        local guid = effect.cardGuid
        local n = FS4.CustomCards.getCounters(guid)
        if n < 1 then return FS4.CustomCards.nothingToDo(guid, color, cardName, "Nao ha ponto nela para remover.") end
        local opts = { { label = "Remover 1 ponto: Loot 1", kind = "jarSpend", amount = 1, cardGuid = guid, mustChoose = true } }
        if n >= 3 and FS4.MonsterSlots.monsters()[1] then
            table.insert(opts, { label = "Remover 3 pontos: 1 de dano a um monstro", kind = "jarSpend", amount = 3, cardGuid = guid, mustChoose = true })
        end
        if #opts == 1 then return KINDS.jarSpend(opts[1], color, cardName) end
        return modal(color, cardName .. " — Remover pontos (tem " .. n .. ")", opts)
    end
    KINDS.jarSpend = function(effect, color, cardName)
        if FS4.CustomCards.getCounters(effect.cardGuid) < effect.amount then return true end
        FS4.CustomCards.addCounters(effect.cardGuid, -effect.amount, plain(cardName), color)
        if effect.amount < 3 then
            TableAPI.drawLootToPlayer(color, 1)
            return true
        end
        return CardEngine.openTargetPicker(color, plain(cardName) .. " — 1 de dano a um monstro", { kind = "dealDamage", amount = 1, mustChoose = true }, "chooseMonster")
    end

    -- Moeda do Keeper: 1c por ponto nela
    KINDS.coinsPerPoint = function(effect, color)
        local points = FS4.CustomCards.getCounters(effect.cardGuid)
        if points > 0 then TableAPI.changeCoins(color, points) end
        return true
    end

    -- ------------------------------------------------------------------------
    -- BISCOITO: no inicio do turno, poe ou tira 1 ponto de um item, ou ganha 1c
    -- ------------------------------------------------------------------------
    KINDS.cookieStart = function(_, color, cardName)
        return modal(color, plain(cardName) .. " — Inicio do turno", {
            { label = "Por ou tirar 1 ponto de um item", kind = "cookieItem" }, { label = "Ganhar 1c", kind = "gainCoins", amount = 1, onClose = true }
        })
    end
    KINDS.cookieItem = function(_, color, cardName)
        local first, rest = {}, {}
        for _, c in ipairs(Common.everyone(color)) do
            for _, it in ipairs(FS4.PlayerCards.items(c)) do
                local n, def = FS4.CustomCards.getCounters(it.guid), FS4.CustomCards.DEFS[CardEngine.ruleGuid(it.guid)]
                local uses = n > 0 or (def and def.hasCounters)
                -- Os itens que usam pontos aparecem primeiro
                table.insert(uses and first or rest, { label = it.name .. (uses and ": " .. n .. " pt" or "") .. " (" .. Common.colorName(c) .. ")",
                    kind = n > 0 and "marblesPick" or "cookieAdd", targetGuid = it.guid, itemName = it.name })
            end
        end
        for _, o in ipairs(rest) do table.insert(first, o) end
        table.insert(first, { label = "Nenhum: ganhar 1c", kind = "gainCoins", amount = 1, onClose = true })
        return modal(color, plain(cardName) .. " — Qual item?", first)
    end
    KINDS.cookieAdd = function(effect, color, cardName)
        local card = Common.cardOf(effect.targetGuid)
        local owner = card and FS4.CardButtons.findCardOwner(card)
        if not owner then return KINDS.cookieItem({}, color, cardName) end
        local db = FS4.CardsDB[CardEngine.ruleGuid(effect.targetGuid)]
        for _, ef in ipairs(db and db.efeitos or {}) do
            if FS4.ItemAsks.COUNTER_TICKS[ef.kind] then return KINDS[ef.kind]({ cardGuid = effect.targetGuid }, owner, effect.itemName) end
        end
        FS4.CustomCards.addCounters(effect.targetGuid, 1, effect.itemName, owner)
        return true
    end

    -- ------------------------------------------------------------------------
    -- VIRAR ALMA
    -- ------------------------------------------------------------------------
    KINDS.becomeSoul = function(effect, color, cardName)
        TableAPI.withCard(effect.sourceCardGuid, "TREASURE", function() FS4.CustomCards.turnCardIntoSoul(effect.sourceCardGuid, color, cardName) end)
        return true
    end

    -- Alma Amaldicoada: 1 de dano e 1 ponto; com 6, vira alma
    KINDS.cursedSoulTick = function(effect, color, cardName)
        if not effect.cardGuid then return true end
        CardEngine.dealNonCombatDamageToPlayer(color, 1, cardName)
        if addPoints(effect, color, cardName, 1) >= 6 then FS4.CustomCards.turnCardIntoSoul(effect.cardGuid, color, cardName) end
        return true
    end

    -- Ultra Garoto de Carne
    KINDS.ultraMeatBoyCheck = function(effect, color, cardName)
        if effect.cardGuid and FS4.CustomCards.getCounters(effect.cardGuid) >= 12 then FS4.CustomCards.turnCardIntoSoul(effect.cardGuid, color, cardName) end
        return true
    end
end
