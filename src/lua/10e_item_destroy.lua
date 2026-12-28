-- ============================================================================
-- 10e_item_destroy.lua — Destruir e rerolar itens
-- ============================================================================

FS4 = FS4 or {}

do
    local CardEngine = FS4.CardEngine
    local KINDS = CardEngine.KINDS
    local Common = FS4.Common
    local D, say, label, colorName, plain, nameOf, warn, cardOf, modal = Common.data, Common.say, Common.label, Common.colorName, Common.plain, Common.nameOf, Common.warn, Common.cardOf, Common.modal
    local catalogName = Common.catalogName
    local nothingToDo = FS4.CustomCards.nothingToDo
    local TableAPI = FS4.TableAPI
    local PlayerCards = FS4.PlayerCards

    -- ------------------------------------------------------------------------
    -- DESTRUIR UM ITEM
    -- ------------------------------------------------------------------------
    -- Sacola do Almoco: intercepta a 1a destruicao e coloca 1 contador (+1 Vida) em vez de destruir
    function CardEngine.tryInterceptDestroy(cardGuid, ownerColor, cardName)
        if not cardGuid then return false end
        local db, hasShield = FS4.CardsDB[CardEngine.ruleGuid(cardGuid)], false
        for _, ef in ipairs(db and db.efeitos or {}) do hasShield = hasShield or ef.kind == "lunchBagShield" end
        if not hasShield or FS4.CustomCards.getCounters(cardGuid) > 0 then return false end
        FS4.CustomCards.setCounters(cardGuid, 1) -- a vida a mais vem do ponto (10g_max_life.lua)
        say("TRIGGER", tostring(cardName or "Sacola do Almoco") .. ": +1 contador (+1 Vida)!", "Em vez de ser destruida, recebeu 1 contador e concede +1 de Vida para " .. label(ownerColor) .. ".", ownerColor)
        return true
    end

    -- Sombra de Judas: ao ser destruida, X moedas e X loots (X = pontos nela)
    local JUDAS_SHADOW = "c7a9e6"
    local function payJudasPoints(guid, owner)
        local pts = FS4.CustomCards.getCounters(guid)
        if pts <= 0 then return end
        FS4.CustomCards.setCounters(guid, 0)
        TableAPI.changeCoins(owner, pts)
        TableAPI.drawLootToPlayer(owner, pts)
        say("TRIGGER", "Sombra de Judas: +" .. pts .. "c e +" .. pts .. " Loot!", "Foi destruida com " .. pts .. " ponto(s).", owner)
    end

    -- Dispara efeitos quando uma carta/item e destruido (ex: Osso da Sorte -> +1 Tesouro)
    function CardEngine.onCardDestroyed(cardGuid, ownerColor, cardName)
        if not cardGuid or not FS4.Config.isValidPlayerColor(ownerColor) then return end
        local ruleGuid = CardEngine.ruleGuid(cardGuid)
        FS4.CombatPassives.onItemDestroyed(cardGuid)
        FS4.Combat.dropDeathItem(ownerColor, cardGuid)
        if ruleGuid == JUDAS_SHADOW then payJudasPoints(cardGuid, ownerColor) end
        local db = FS4.CardsDB[ruleGuid]
        for _, ef in ipairs(db and db.efeitos or {}) do
            if ef.trigger == "onDestroyed" then CardEngine.runEffectDef(CardEngine.withGuid(ef, cardGuid), ownerColor, cardName or db.nome or "Item") end
        end
    end

    -- Destroi um item. false = algo trocou a destruicao por outra coisa (Sacola do Almoco)
    function CardEngine.destroyItem(guid, owner, name)
        if CardEngine.tryInterceptDestroy(guid, owner, name) then return false end
        local card = cardOf(guid)
        if card then TableAPI.discardCard(card, "TREASURE", false) end
        CardEngine.onCardDestroyed(guid, owner, name)
        return true
    end
    -- O dono destroi um item seu, e o aviso diz por que
    function CardEngine.destroyOwnItem(guid, owner, name, reason)
        if CardEngine.destroyItem(guid, owner, name) then say("TRIGGER", label(owner) .. " destruiu " .. name, reason, owner) end
    end
    KINDS.destroyCardGuid = function(effect, color, cardName)
        local owner = effect.itemOwnerColor or color
        local name = nameOf(cardOf(effect.targetGuid), "Item")
        if CardEngine.destroyItem(effect.targetGuid, owner, name) then
            say("TRIGGER", cardName .. ": destruiu " .. name .. " (" .. colorName(owner) .. ")", "Item nao-eterno destruido e enviado ao Descarte de Tesouros.", owner)
        end
        return true
    end

    -- O dono escolhe 1 item dele para destruir (Dente de Monstro, Sombra da Guerra)
    KINDS.destroyItem = function(effect, color, cardName)
        local opts = {}
        for _, it in ipairs(PlayerCards.destroyable(color)) do
            table.insert(opts, { label = "Destruir: " .. it.name, kind = "destroyCardGuid", targetGuid = it.guid, itemOwnerColor = color, mustChoose = effect.mustChoose })
        end
        if #opts == 0 then
            say("TRIGGER", cardName .. ": " .. label(color) .. " nao tem item para destruir", "So ha itens eternos.", color)
            return true
        end
        return modal(color, cardName .. " — Destruir 1 item seu", opts)
    end

    -- Dente de Monstro: o sorteado escolhe qual item seu destruir
    KINDS.toothPick = function(_, victim, cardName)
        local opts = {}
        for _, it in ipairs(PlayerCards.items(victim)) do table.insert(opts, { label = "Destruir: " .. it.name, kind = "toothDestroy", targetGuid = it.guid, mustChoose = true }) end
        say("TRIGGER", plain(cardName) .. ": sorteou " .. label(victim), opts[1] and "Destroi um item que possui." or "Nao tem item que possa ser destruido.", victim)
        if not opts[1] then return true end
        return modal(victim, plain(cardName) .. " — Destrua um item seu", opts)
    end
    KINDS.toothDestroy = function(effect, victim, cardName)
        local it = PlayerCards.findItem(victim, effect.targetGuid)
        if not it then return KINDS.toothPick({}, victim, cardName) end
        CardEngine.destroyOwnItem(it.guid, victim, it.name, "Escolha para " .. plain(cardName) .. ".")
        return true
    end

    -- ------------------------------------------------------------------------
    -- QUALQUER ITEM EM JOGO
    -- ------------------------------------------------------------------------
    -- Carta do Caos
    KINDS.chaosItem = function(_, color, cardName)
        local opts = {}
        for _, it in ipairs(PlayerCards.inPlay(color)) do table.insert(opts, { label = "Destruir: " .. it.label, kind = "destroyInPlay", targetGuid = it.guid, mustChoose = true }) end
        if not opts[1] then return true end
        return modal(color, plain(cardName) .. " — Destruir um item", opts)
    end
    KINDS.destroyInPlay = function(effect, color, cardName)
        local it = PlayerCards.findInPlay(color, effect.targetGuid)
        if not it then return KINDS.chaosItem({}, color, cardName) end
        if it.ownerColor then return KINDS.destroyCardGuid({ targetGuid = it.guid, itemOwnerColor = it.ownerColor }, color, plain(cardName)) end
        return FS4.Shop.discardAndReplace(it.slotId, color)
    end

    -- Dado Marcador: destrua um item; se era de um jogador, ele pode roubar um da Loja
    KINDS.markedDie = function(effect, color, cardName)
        local opts = {}
        for _, it in ipairs(PlayerCards.inPlay(color)) do
            table.insert(opts, { label = "Destruir: " .. it.label, kind = "markedDieHit", targetGuid = it.guid, itemName = it.name, itemOwnerColor = it.ownerColor, slotId = it.slotId, cardGuid = effect.cardGuid })
        end
        if not opts[1] then return nothingToDo(effect.cardGuid, color, cardName, "Nao ha item nao eterno em jogo.", "Nada para destruir") end
        return modal(color, cardName .. " — Destruir 1 item", opts)
    end
    KINDS.markedDieHit = function(effect, color, cardName)
        cardName = plain(cardName)
        local it = PlayerCards.findInPlay(color, effect.targetGuid)
        if not it then return KINDS.markedDie(effect, color, cardName) end
        if it.ownerColor then
            KINDS.destroyCardGuid({ targetGuid = it.guid, itemOwnerColor = it.ownerColor }, color, cardName)
            return KINDS.stealFromShop({}, it.ownerColor, cardName)
        end
        TableAPI.discardCard(getObjectFromGUID(it.guid), "TREASURE", false)
        say("LOJA", cardName .. ": destruiu " .. it.label, "Escolha de " .. label(color) .. ".", color)
        Wait.time(function() FS4.Shop.refillSlot(it.slotId, true) FS4.HUD.refreshAll() end, 0.6)
        return true
    end

    -- Canhao de Vidro: destrua um OUTRO item, entao role
    KINDS.glassCannon = function(effect, color, cardName)
        local opts = {}
        for _, it in ipairs(PlayerCards.destroyableOfAll(color)) do
            if it.guid ~= effect.cannonGuid then
                table.insert(opts, { label = "Destruir: " .. PlayerCards.itemLabel(it, color), kind = "glassCannonShot", targetGuid = it.guid, itemOwnerColor = it.ownerColor, cannonGuid = effect.cannonGuid })
            end
        end
        if not opts[1] then return nothingToDo(effect.cannonGuid, color, cardName, "Nao ha outro item nao-eterno na mesa para o " .. cardName .. " destruir.", "Nenhum outro item") end
        return modal(color, cardName .. " — Destruir outro item", opts)
    end
    KINDS.glassCannonShot = function(effect, color, cardName)
        cardName = plain(cardName)
        KINDS.destroyCardGuid({ targetGuid = effect.targetGuid, itemOwnerColor = effect.itemOwnerColor }, color, cardName)
        return CardEngine.runEffectDef({ mode = "rollTable", sourceCardGuid = effect.cannonGuid, rollTable = {
            { min = 1, max = 5, kind = "glassCannonBreak" },
            { min = 6, max = 6, kind = "glassCannonKeep" }
        } }, color, cardName)
    end
    KINDS.glassCannonKeep = function(effect, color, cardName)
        return KINDS.rechargeSelf({ cardGuid = effect.sourceCardGuid }, color, cardName)
    end
    KINDS.glassCannonBreak = function(effect, color, cardName)
        KINDS.destroyCardGuid({ targetGuid = effect.sourceCardGuid, itemOwnerColor = color }, color, cardName)
        TableAPI.drawLootToPlayer(color, 2)
        return true
    end

    -- Abismo: destrua um item seu; se destruir, 1 ponto
    KINDS.abyss = function(effect, color, cardName)
        local opts = {}
        for _, it in ipairs(PlayerCards.items(color)) do
            table.insert(opts, { label = "Destruir: " .. it.name, kind = "abyssPick", targetGuid = it.guid, itemName = it.name, cardGuid = effect.cardGuid })
        end
        if not opts[1] then return nothingToDo(effect.cardGuid, color, cardName, "Voce nao tem item que possa ser destruido.", "Nada para destruir") end
        return modal(color, cardName .. " — Destruir 1 item seu", opts)
    end
    KINDS.abyssPick = function(effect, color, cardName)
        cardName = plain(cardName)
        if not PlayerCards.findItem(color, effect.targetGuid) then return KINDS.abyss(effect, color, cardName) end
        if not CardEngine.destroyItem(effect.targetGuid, color, effect.itemName) then return true end -- nao foi destruido: sem ponto
        say("TRIGGER", cardName .. ": destruiu " .. effect.itemName, "Escolha de " .. label(color) .. ".", color)
        if effect.targetGuid ~= effect.cardGuid then FS4.CustomCards.addCounters(effect.cardGuid, 1, cardName, color) end
        return true
    end

    -- Pele Magica
    KINDS.magicSkinStart = function(effect, color, cardName)
        if FS4.CustomCards.getCounters(effect.cardGuid) <= 0 then return true end -- o dado nunca e menor que 0
        return FS4.Stack.rollThen(color, color, catalogName("809aa5"), { kind = "magicSkinRoll", cardGuid = effect.cardGuid })
    end
    KINDS.magicSkinRoll = function(effect, color, cardName)
        local points = FS4.CustomCards.getCounters(effect.cardGuid)
        if effect.roll >= points then
            say("TRIGGER", plain(cardName) .. " (" .. effect.roll .. "): nada acontece", "So destroi se der menos que " .. points .. " ponto(s).", color)
            return true
        end
        say("MORTE", plain(cardName) .. " (" .. effect.roll .. "): destroi todos os itens de " .. label(color) .. "!", "Menos que os " .. points .. " pontos dela.", color)
        for _, it in ipairs(PlayerCards.items(color)) do
            KINDS.destroyCardGuid({ targetGuid = it.guid, itemOwnerColor = color }, color, plain(cardName))
        end
        return true
    end

    -- ------------------------------------------------------------------------
    -- REROLAR: o item e destruido e o topo dos tesouros entra no lugar
    -- ------------------------------------------------------------------------
    -- Perthro, Runa Negra: qualquer item nao eterno em jogo, tambem os da Loja
    KINDS.rerollAnyItem = function(_, color, cardName)
        local opts = {}
        for _, it in ipairs(PlayerCards.inPlay(color)) do
            table.insert(opts, { label = "Rerolar: " .. it.label, kind = "rerollItemGuid", targetGuid = it.guid, itemOwnerColor = it.ownerColor, slotId = it.slotId })
        end
        if not opts[1] then
            warn(color, cardName, "Nao ha item nao eterno em jogo para rerolar.")
            return true
        end
        return modal(color, plain(cardName) .. " — Rerolar 1 item", opts)
    end
    -- Destroi o item; se foi destruido, o topo dos tesouros entra no lugar (do dono, ou na Loja)
    KINDS.rerollItemGuid = function(effect, color, cardName)
        cardName = plain(cardName)
        local it = PlayerCards.findInPlay(color, effect.targetGuid)
        if not it then return KINDS.rerollAnyItem({}, color, cardName) end
        if it.ownerColor and CardEngine.tryInterceptDestroy(it.guid, it.ownerColor, it.name) then return true end
        TableAPI.discardCard(getObjectFromGUID(it.guid), "TREASURE", false)
        say("LOJA", cardName .. ": rerolou " .. it.label, "O item foi destruido e o topo dos tesouros entra no lugar.", color)
        if it.slotId then
            Wait.time(function() FS4.Shop.refillSlot(it.slotId, true) FS4.HUD.refreshAll() end, 0.6)
            return true
        end
        CardEngine.onCardDestroyed(it.guid, it.ownerColor, it.name)
        Wait.time(function() FS4.Shop.gainTopDeck(it.ownerColor, "Motivo: Entrou no lugar de " .. it.name .. " (" .. cardName .. ").") end, 0.6)
        return true
    end
    -- Bug do Milenio!: um item de quem rolou
    KINDS.rerollRollerItem = function(effect, color, cardName)
        local opts = {}
        for _, it in ipairs(effect.rollerColor and PlayerCards.items(effect.rollerColor) or {}) do table.insert(opts, { label = "Rerolar: " .. it.name, kind = "rerollRollerPick", targetGuid = it.guid, rollerColor = effect.rollerColor }) end
        if not opts[1] then return true end
        table.insert(opts, Common.decline("Nao rerolar nada"))
        return modal(color, plain(cardName) .. " — Item de " .. label(effect.rollerColor), opts)
    end
    KINDS.rerollRollerPick = function(effect, color, cardName)
        if not PlayerCards.findItem(effect.rollerColor, effect.targetGuid) then return KINDS.rerollRollerItem(effect, color, cardName) end
        return KINDS.rerollItemGuid({ targetGuid = effect.targetGuid }, color, cardName)
    end

    -- O D4: todos os itens do escolhido; ele ganha um tesouro por item destruido
    KINDS.rerollAllOf = function(_, color, cardName)
        local picked = {}
        for i, it in ipairs(PlayerCards.items(color)) do picked[i] = it.guid end
        return KINDS.rerollItemsOf({ picked = picked }, color, cardName)
    end
    -- Destroi juntos estes itens do jogador (picked = guids) e so depois da um tesouro por item destruido
    KINDS.rerollItemsOf = function(effect, color, cardName)
        local isPicked, n = {}, 0
        for _, guid in ipairs(effect.picked) do isPicked[guid] = true end
        for _, it in ipairs(PlayerCards.destroyable(color)) do
            if isPicked[it.guid] and CardEngine.destroyItem(it.guid, color, it.name) then n = n + 1 end
        end
        say("LOJA", plain(cardName) .. ": " .. n .. " item(ns) de " .. label(color) .. " rerolados", "Cada item destruido vira um tesouro novo.", color)
        if n > 0 then Wait.time(function() KINDS.gainTreasure({ amount = n }, color, plain(cardName)) end, 0.8) end
        return true
    end
end
