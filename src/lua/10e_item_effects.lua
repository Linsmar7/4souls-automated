-- ============================================================================
-- 10e_item_effects.lua — Efeitos de itens que as cartas citavam e ninguem executava
-- (Canhao de Vidro, Diplopia, roubar/dar loot)
-- ============================================================================

FS4 = FS4 or {}

do
    local CardEngine = FS4.CardEngine
    local KINDS = CardEngine.KINDS
    local DIPLOPIA = "de35a9"

    local function say(category, title, reason, color)
        FS4.Notifier.notify({ category = category, title = title, reason = "Motivo: " .. reason, color = color })
    end

    local function itemLabel(it, color)
        return it.name .. (it.ownerColor == color and "" or (" (" .. FS4.Config.getColorName(it.ownerColor) .. ")"))
    end

    -- ------------------------------------------------------------------------
    -- CANHAO DE VIDRO: destrua um OUTRO item, entao role
    -- ------------------------------------------------------------------------
    KINDS.glassCannon = function(effect, color, cardName)
        local opts = {}
        for _, it in ipairs(CardEngine.collectDestroyableItems(color)) do
            if it.guid ~= effect.cannonGuid then
                table.insert(opts, { label = "Destruir: " .. itemLabel(it, color), kind = "glassCannonShot", targetGuid = it.guid, itemOwnerColor = it.ownerColor, cannonGuid = effect.cannonGuid })
            end
        end
        if #opts == 0 then
            FS4.Notifier.warnPlayer(color, "Nenhum outro item", "Nao ha outro item nao-eterno na mesa para o " .. cardName .. " destruir.")
            return CardEngine.executeEffect({ kind = "rechargeSelf", cardGuid = effect.cannonGuid }, color, cardName)
        end
        return CardEngine.openChoiceModal(color, cardName .. " — Destruir outro item", opts)
    end

    KINDS.glassCannonShot = function(effect, color, cardName)
        cardName = cardName:gsub(" — Destruir outro item$", "")
        CardEngine.executeEffect({ kind = "destroyCardGuid", targetGuid = effect.targetGuid, itemOwnerColor = effect.itemOwnerColor }, color, cardName)
        return CardEngine.runEffectDef({ mode = "rollTable", sourceCardGuid = effect.cannonGuid, rollTable = {
            { min = 1, max = 5, kind = "glassCannonBreak" },
            { min = 6, max = 6, kind = "glassCannonKeep" }
        } }, color, cardName)
    end

    KINDS.glassCannonKeep = function(effect, color, cardName)
        return CardEngine.executeEffect({ kind = "rechargeSelf", cardGuid = effect.sourceCardGuid }, color, cardName)
    end

    KINDS.glassCannonBreak = function(effect, color, cardName)
        CardEngine.executeEffect({ kind = "destroyCardGuid", targetGuid = effect.sourceCardGuid, itemOwnerColor = color }, color, cardName)
        FS4.TableAPI.drawLootToPlayer(color, 2)
        return true
    end

    -- ------------------------------------------------------------------------
    -- DIPLOPIA: vira copia de um item passivo nao-eterno ate o fim do turno
    -- ------------------------------------------------------------------------
    KINDS.diplopia = function(_, color, cardName)
        local opts = {}
        for _, it in ipairs(CardEngine.collectDestroyableItems(color)) do
            local db = FS4.CardsDB[it.guid]
            if db and (db.subtipo == "PASSIVO" or db.subtipo == "TRINKET") and db.tipo ~= "MALDICAO" then
                table.insert(opts, { label = "Copiar: " .. itemLabel(it, color), kind = "diplopiaCopy", targetGuid = it.guid, itemName = it.name })
            end
        end
        if #opts == 0 then
            FS4.Notifier.warnPlayer(color, "Nada para copiar", "Nao ha item passivo nao-eterno na mesa.")
            return CardEngine.executeEffect({ kind = "rechargeSelf", cardGuid = DIPLOPIA }, color, cardName)
        end
        return CardEngine.openChoiceModal(color, cardName .. " — Copiar item passivo", opts)
    end

    KINDS.diplopiaCopy = function(effect, color)
        FS4.State.data.copiedItems = { [DIPLOPIA] = effect.targetGuid }
        say("TRIGGER", "Diplopia virou " .. tostring(effect.itemName) .. " ate o fim do turno", "Copia de um item passivo em jogo.", color)
        -- O inicio do turno ja passou: aplica agora o que o item daria para usar neste turno
        if FS4.State.data.activeColor == color then
            for _, ef in ipairs(FS4.CardsDB[effect.targetGuid].efeitos or {}) do
                if ef.trigger == "onTurnStart" and (ef.kind == "extraAttack" or ef.kind == "extraShopBuy" or ef.kind == "extraLootPlay") then
                    CardEngine.runEffectDef(ef, color, "Diplopia -> " .. tostring(effect.itemName))
                end
            end
        end
        return true
    end

    -- ------------------------------------------------------------------------
    -- ITENS E LOOTS ENTRE JOGADORES
    -- ------------------------------------------------------------------------
    -- O dono escolhe 1 item dele para destruir (Dente de Monstro, Sombra da Guerra)
    KINDS.destroyItem = function(_, color, cardName)
        local opts = {}
        for _, it in ipairs(FS4.Combat.getDestroyableItems(color)) do
            table.insert(opts, { label = "Destruir: " .. it.name, kind = "destroyCardGuid", targetGuid = it.guid, itemOwnerColor = color })
        end
        if #opts == 0 then
            say("TRIGGER", cardName .. ": " .. FS4.Config.getPlayerLabel(color) .. " nao tem item para destruir", "So ha itens eternos.", color)
            return true
        end
        return CardEngine.openChoiceModal(color, cardName .. " — Destruir 1 item seu", opts)
    end

    -- Alvo ja escolhido: a vitima e ownerColor e o ladrao e casterColor
    KINDS.stealRandomLoot = function(effect, victim, cardName)
        local thief = effect.casterColor or victim
        local hand = FS4.Combat.getHandLootCards(victim)
        if #hand == 0 or thief == victim then
            say("LOOT", cardName .. ": " .. FS4.Config.getPlayerLabel(victim) .. " sem cartas na mao", "Nada para roubar.", thief)
            return true
        end
        return CardEngine.executeEffect({ kind = "stealCardGuid", targetGuid = hand[math.random(1, #hand)].guid, victimColor = victim }, thief, cardName)
    end

    -- A vitima (ownerColor) escolhe qual carta entregar
    KINDS.victimGivesLoot = function(effect, victim, cardName)
        local dest = effect.casterColor or effect.destColor
        if #FS4.Combat.getHandLootCards(victim) == 0 or dest == victim then
            say("LOOT", cardName .. ": " .. FS4.Config.getPlayerLabel(victim) .. " sem cartas na mao", "Nada para dar.", dest)
            return true
        end
        return CardEngine.executeEffect({ kind = "secondHandPick", destColor = dest, page = 0 }, victim, cardName)
    end

    -- Incubo, 2a opcao: ganha 1 loot e poe 1 carta da mao no topo do baralho
    KINDS.incubusLoot = function(_, color, cardName)
        FS4.TableAPI.drawLootToPlayer(color, 1, function()
            Wait.time(function() CardEngine.executeEffect({ kind = "promptPutHandTopLoot", amount = 1 }, color, cardName) end, 0.8)
        end)
        return true
    end

    -- "Quando voce ganhar ou comprar isto": Remedios da Mamae e Bomba Bob
    local ON_GAIN = { ["4680f5"] = "PILULA", ["6dbceb"] = "BOMBA" }

    function CardEngine.checkGainedItems()
        local d = FS4.State.data
        if not d.started then return end
        if type(d.gainedItems) ~= "table" then d.gainedItems = {} end
        for guid, match in pairs(ON_GAIN) do
            for _, color in ipairs(d.activePlayers or {}) do
                if d.gainedItems[guid] ~= color and CardEngine.hasBoardGuid(color, guid) then
                    d.gainedItems[guid] = color
                    CardEngine.executeEffect({ kind = "revealTenKeep", match = match }, color, FS4.CardsDB[guid].nome)
                end
            end
        end
    end
end
