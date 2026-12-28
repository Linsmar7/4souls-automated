-- ============================================================================
-- 10f_item_copies.lua — Cartas que copiam outras. A copia vale por CardEngine.ruleGuid:
-- d.copiedItems (ate o fim do turno), d.glitchCopies (ate o proximo turno do dono) e d.permanentCopies (enquanto em jogo)
-- ============================================================================

FS4 = FS4 or {}

do
    local ItemCopies = {}
    local CardEngine = FS4.CardEngine
    local KINDS = CardEngine.KINDS
    local Common = FS4.Common
    local D, say, label, colorName, plain, nameOf, warn, valid, cardOf = Common.data, Common.say, Common.label, Common.colorName, Common.plain, Common.nameOf, Common.warn, Common.valid, Common.cardOf
    local everyone, modal, catalogName = Common.everyone, Common.modal, Common.catalogName
    local nothingToDo = FS4.CustomCards.nothingToDo
    local TableAPI = FS4.TableAPI
    local PlayerCards = FS4.PlayerCards

    local GLITCH, UNDEFINED, PLACEBO = "40d0f5", "529d4e", "c44ff2"

    -- ------------------------------------------------------------------------
    -- VIRAR COPIA
    -- ------------------------------------------------------------------------
    local function refreshAfterCopy(guid)
        FS4.CardButtons.refreshCardByGuid(guid)
        FS4.MaxLife.syncLifeBonus()
        FS4.Combat.refreshAttackCounters()
    end

    -- O que o item daria no inicio do turno, que ja passou: vale agora
    CardEngine.START_BONUSES = { extraAttack = true, extraShopBuy = true, extraLootPlay = true, tempAttackBonus = true, silenceOthersThisTurn = true }
    KINDS.becomeCopy = function(effect, color, cardName)
        local d = D()
        local card, target = getObjectFromGUID(effect.cardGuid), getObjectFromGUID(effect.targetGuid)
        local inShop = false
        for i = 1, 5 do
            local c = FS4.Shop.getCardInSlot(i)
            inShop = inShop or (valid(c) and c.getGUID() == effect.targetGuid)
        end
        local rule = CardEngine.ruleGuid(effect.targetGuid) -- copia de uma copia: vale o item que ela e agora
        if not FS4.CardButtons.findCardOwner(card) or not (inShop or FS4.CardButtons.findCardOwner(target)) or not FS4.CardsDB[rule] then
            warn(color, "Nao copiou", "Uma das duas cartas saiu de jogo antes da escolha.")
            return false
        end
        local own, name = catalogName(effect.cardGuid), catalogName(rule)
        if effect.glitch then
            d.glitchCopies[effect.cardGuid] = rule
        elseif effect.permanent then
            d.permanentCopies[effect.cardGuid] = rule
            d.cardCounters[effect.cardGuid] = nil -- pontos nao sao copiados
        else
            d.copiedItems[effect.cardGuid] = rule
        end
        say("TRIGGER", own .. " virou " .. name .. (effect.permanent and "" or effect.glitch and d.phase == "FIM" and " ate o proximo turno do dono" or " ate o fim do turno"), "Copia de um item em jogo. O nome aparece ao passar o mouse na carta.", color)
        if d.activeColor == color and d.phase ~= "FIM" then
            d.treasureTurn.granted[effect.cardGuid .. rule] = true
            for _, ef in ipairs(FS4.CardsDB[rule].efeitos or {}) do
                if ef.trigger == "onTurnStart" and CardEngine.START_BONUSES[ef.kind] then CardEngine.runEffectDef(ef, color, own .. " -> " .. name) end
            end
        end
        refreshAfterCopy(effect.cardGuid)
        return true
    end
    -- Nota na descricao da carta (aparece ao passar o mouse), sem cobrir o texto dela
    function CardEngine.refreshCopyNote(card)
        local guid = card.getGUID()
        local old = card.getDescription() or ""
        local rule = CardEngine.ruleGuid(guid)
        local new = old:gsub("^%[Copia de [^%]]*%]\n?", "")
        if rule ~= guid then new = "[Copia de " .. catalogName(rule) .. "]\n" .. new end
        if new ~= old then card.setDescription(new) end
    end

    -- Ao sair de jogo, a carta volta a ser ela mesma e perde os pontos. Uma carta em movimento ou na
    -- mao de alguem ainda nao saiu: so depois de 3 conferidas seguidas fora do lugar
    local away = {}
    function CardEngine.watchCopies()
        local copies = D().permanentCopies
        local gone = {}
        for guid in pairs(copies) do
            local card = getObjectFromGUID(guid)
            if not valid(card) then table.insert(gone, guid)
            elseif TableAPI.isMoving(card) or FS4.CardButtons.findCardOwner(card) then away[guid] = nil
            else
                away[guid] = (away[guid] or 0) + 1
                if away[guid] >= 3 then table.insert(gone, guid) end
            end
        end
        for _, guid in ipairs(gone) do
            away[guid], copies[guid] = nil, nil
            D().cardCounters[guid] = nil
            local card = getObjectFromGUID(guid)
            if valid(card) then pcall(CardEngine.refreshCopyNote, card) pcall(function() card.clearButtons() end) end
        end
    end

    -- ------------------------------------------------------------------------
    -- ESCOLHER O QUE COPIAR
    -- ------------------------------------------------------------------------
    KINDS.diplopia = function(effect, color, cardName)
        local opts = {}
        for _, it in ipairs(PlayerCards.destroyableOfAll(color)) do
            local db = FS4.CardsDB[CardEngine.ruleGuid(it.guid)]
            if db and it.guid ~= effect.cardGuid and (db.subtipo == "PASSIVO" or db.subtipo == "TRINKET") and db.tipo ~= "MALDICAO" then
                table.insert(opts, { label = "Copiar: " .. PlayerCards.itemLabel(it, color), kind = "becomeCopy", targetGuid = it.guid, cardGuid = effect.cardGuid })
            end
        end
        if not opts[1] then return nothingToDo(effect.cardGuid, color, cardName, "Nao ha item passivo nao-eterno na mesa.", "Nada para copiar") end
        return modal(color, cardName .. " — Copiar item passivo", opts)
    end
    -- MASSA DE MODELAR: copia qualquer item nao eterno em jogo, sem volta
    KINDS.becomeAnyItem = function(effect, color, cardName)
        local opts = {}
        for _, it in ipairs(PlayerCards.inPlay(color)) do
            if it.guid ~= effect.cardGuid then
                table.insert(opts, { label = "Copiar: " .. it.label, kind = "becomeCopy", targetGuid = it.guid, cardGuid = effect.cardGuid, permanent = true })
            end
        end
        if not opts[1] then return nothingToDo(effect.cardGuid, color, cardName, "Nao ha outro item nao-eterno em jogo.", "Nada para copiar") end
        return modal(color, cardName .. " — Copiar para sempre", opts)
    end
    -- HERANCA: copia um item eterno do dono, mas a copia nao e eterna (personagem nao e item)
    KINDS.becomeEternalItem = function(effect, color, cardName)
        local opts, seen = {}, {}
        for idx = 2, 14 do
            local obj = TableAPI.cardAtSpot(color, idx)
            if obj and PlayerCards.isEternal(obj) and not seen[obj.getGUID()] then
                local guid = obj.getGUID()
                local db = FS4.CardsDB[guid]
                seen[guid] = true
                if db and db.tipo ~= "PERSONAGEM" and db.tipo ~= "MALDICAO" and not (type(PERSONAGENS) == "table" and PERSONAGENS[guid]) then
                    table.insert(opts, { label = "Copiar: " .. db.nome, kind = "becomeCopy", targetGuid = guid, cardGuid = effect.cardGuid, permanent = true })
                end
            end
        end
        if not opts[1] then return nothingToDo(effect.cardGuid, color, cardName, "Voce nao tem item eterno.", "Nada para copiar") end
        return modal(color, cardName .. " — Copiar item eterno seu", opts)
    end

    -- INDEFINIDO: copia de um item da Loja ate o comeco do proximo turno do dono
    KINDS.undefinedAsk = function(effect, color, cardName)
        local opts = {}
        for _, it in ipairs(FS4.Shop.cards()) do table.insert(opts, { label = "Copiar: " .. it.name, kind = "undefinedPick", targetGuid = it.guid, cardGuid = effect.cardGuid, mustChoose = true }) end
        if not opts[1] then return nothingToDo(effect.cardGuid, color, cardName, "Nao ha item na Loja para copiar.") end
        return modal(color, plain(cardName) .. " — Copiar item da Loja", opts)
    end
    KINDS.undefinedPick = function(effect, color, cardName)
        for _, it in ipairs(FS4.Shop.cards()) do
            if it.guid == effect.targetGuid then
                KINDS.becomeCopy({ targetGuid = it.guid, cardGuid = effect.cardGuid, glitch = true }, color, plain(cardName))
                return KINDS.rechargeSelf({ cardGuid = effect.cardGuid }, color, plain(cardName))
            end
        end
        return KINDS.undefinedAsk(effect, color, cardName)
    end

    -- ------------------------------------------------------------------------
    -- GLITCH E INDEFINIDO: copias que duram ate o proximo turno do dono
    -- ------------------------------------------------------------------------
    -- Glitch vira um item da Loja no inicio do turno, e outro no fim. A pergunta fica em itemAsks (11f_item_asks.lua)
    -- O que a carta e sem contar a copia temporaria
    local function baseRule(guid)
        local d = D()
        return d.copiedItems[guid] or d.permanentCopies[guid] or guid
    end

    local function glitchesOf(color)
        local list = {}
        for _, c in ipairs(CardEngine.scanPlayerBoard(color)) do if baseRule(c.realGuid) == GLITCH then table.insert(list, c.realGuid) end end
        return list
    end

    local function stopCopying(guid)
        if not D().glitchCopies[guid] then return end
        D().glitchCopies[guid] = nil
        refreshAfterCopy(guid)
    end
    local function askGlitch(color)
        for _, guid in ipairs(glitchesOf(color)) do FS4.ItemAsks.askGlitch(color, guid, catalogName(GLITCH)) end
    end

    -- Antes da recarga e dos efeitos de inicio de turno: a copia do turno passado acabou
    function ItemCopies.beforeTurnStart(color)
        for _, e in ipairs(CardEngine.scanPlayerBoard(color)) do if baseRule(e.realGuid) == UNDEFINED then stopCopying(e.realGuid) end end
        for _, guid in ipairs(glitchesOf(color)) do
            FS4.ItemAsks.dropGlitch(guid)
            stopCopying(guid)
        end
    end
    function ItemCopies.onTurnStart(color) askGlitch(color) end
    function ItemCopies.onTurnEnd(color)
        for _, guid in ipairs(glitchesOf(color)) do
            FS4.ItemAsks.dropGlitch(guid)
            stopCopying(guid)
            KINDS.rechargeSelf({ cardGuid = guid }, color, catalogName(GLITCH))
        end
        askGlitch(color)
    end

    -- Fora da mesa, a copia de Indefinido acaba e a carta volta a ser ela mesma
    local function keepsUndefined(guid)
        if baseRule(guid) ~= UNDEFINED then return false end
        local card = cardOf(guid)
        return card ~= nil and (TableAPI.isMoving(card) or FS4.CardButtons.findCardOwner(card) ~= nil)
    end

    -- A carta deixou de ser Glitch ou Indefinido (era copia deles): a copia temporaria acaba junto
    function ItemCopies.watchTemporary()
        local gone = {}
        for guid in pairs(D().glitchCopies) do if baseRule(guid) ~= GLITCH and not keepsUndefined(guid) then table.insert(gone, guid) end end
        for _, guid in ipairs(gone) do stopCopying(guid) end
    end

    -- ------------------------------------------------------------------------
    -- CARTA "?" E PLACEBO: usar a habilidade <ativar> de outro item
    -- ------------------------------------------------------------------------
    -- A Carta "?" copia a habilidade <ativar> de um item em jogo (tambem eterno ou da Loja). O custo nao se paga.
    -- A copia roda sem carta na mesa: "destrua isto", "ponha um ponto nisto" e "vire copia" nao fazem nada
    local COPY = "copia?"
    FS4.CardsDB[COPY] = FS4.CardsDB[COPY] or { nome = "Carta \"?\"", tipo = "LOOT" }
    local function tapItems(color)
        local list = {}
        local function add(guid, name, where)
            local rule = CardEngine.ruleGuid(guid)
            local db = FS4.CardsDB[rule]
            if db and db.tipo ~= "PERSONAGEM" and db.tipo ~= "MALDICAO" and FS4.CardButtons.isActivatable(guid) then
                table.insert(list, { guid = guid, rule = rule, label = name .. " (" .. where .. ")" })
            end
        end
        for _, c in ipairs(everyone(color)) do
            for _, e in ipairs(CardEngine.scanPlayerBoard(c)) do if e.slot >= 2 and e.slot <= 14 then add(e.realGuid, e.name, colorName(c)) end end
        end
        for _, it in ipairs(FS4.Shop.cards()) do add(it.guid, it.name, "Loja") end
        return list
    end
    -- notEternal: Placebo so copia item nao eterno (e nunca a si mesmo)
    KINDS.copyTapAbility = function(effect, color, cardName)
        local opts = {}
        for _, it in ipairs(tapItems(color)) do
            if not effect.notEternal or (it.guid ~= effect.cardGuid and it.rule ~= PLACEBO and not PlayerCards.isEternal(getObjectFromGUID(it.guid))) then
                table.insert(opts, { label = "Copiar: " .. it.label, kind = "copyTapAbilityOf", targetGuid = it.guid, notEternal = effect.notEternal, cardGuid = effect.cardGuid })
            end
        end
        if not opts[1] then return nothingToDo(effect.cardGuid, color, cardName, "Nenhum item em jogo tem habilidade de ativar.") end
        return modal(color, plain(cardName) .. " — Copiar qual item?", opts)
    end
    KINDS.copyTapAbilityOf = function(effect, color, cardName)
        for _, it in ipairs(tapItems(color)) do
            if it.guid == effect.targetGuid then
                say("TRIGGER", plain(cardName) .. " copiou " .. it.label, "A habilidade age por " .. label(color) .. ".", color)
                return KINDS.resolveCardActivation({ cardGuid = COPY, ruleGuid = it.rule }, color, cardName)
            end
        end
        return KINDS.copyTapAbility(effect, color, cardName) -- o item saiu com a janela aberta
    end

    -- ------------------------------------------------------------------------
    -- ACESSORIO DE OURO: tem as habilidades do item com o ponto dourado, enquanto ele estiver em jogo
    -- ------------------------------------------------------------------------
    -- d.goldTrinketLinkedGuid = { [guid do acessorio] = guid do item marcado }
    KINDS.goldTrinketMark = function(effect, color, cardName)
        local opts, own = {}, effect.sourceCardGuid
        for _, it in ipairs(PlayerCards.items(color)) do
            if it.guid ~= own then table.insert(opts, { label = "Ponto dourado: " .. it.name, kind = "setGoldTrinketTarget", targetGuid = it.guid, sourceCardGuid = own, mustChoose = true }) end
        end
        if not opts[1] then
            warn(color, cardName, "Voce nao tem outro item nao eterno para receber o ponto dourado.")
            return true
        end
        return modal(color, plain(cardName) .. " — Ponto Dourado", opts)
    end
    KINDS.setGoldTrinketTarget = function(effect, color, cardName)
        local own = effect.sourceCardGuid
        if not PlayerCards.findItem(color, effect.targetGuid) then return KINDS.goldTrinketMark(effect, color, cardName) end
        local rule = CardEngine.ruleGuid(effect.targetGuid)
        D().goldTrinketLinkedGuid[own], D().permanentCopies[own] = effect.targetGuid, rule
        say("TRIGGER", plain(cardName) .. ": ponto dourado em " .. catalogName(rule), "O acessorio tem as habilidades dele enquanto os dois estiverem em jogo.", color)
        refreshAfterCopy(own)
        return true
    end

    local goldGone = {} -- conferidas seguidas com o item marcado fora de jogo
    function ItemCopies.watchGold()
        local d = D()
        for own, target in pairs(d.goldTrinketLinkedGuid) do
            local card, item = cardOf(own), cardOf(target)
            local moving = item ~= nil and TableAPI.isMoving(item)
            if moving or (item and FS4.CardButtons.findCardOwner(item)) then goldGone[own] = nil else goldGone[own] = (goldGone[own] or 0) + 1 end
            if (goldGone[own] or 0) >= 3 or not d.permanentCopies[own] then
                -- O item marcado saiu de jogo, ou o proprio acessorio saiu (watchCopies ja desfez a copia)
                d.goldTrinketLinkedGuid[own], d.permanentCopies[own], goldGone[own] = nil, nil, nil
                if card then
                    pcall(CardEngine.refreshCopyNote, card)
                    refreshAfterCopy(own)
                end
                return
            end
            local rule = CardEngine.ruleGuid(target) -- o item marcado pode ter virado copia de outro
            if not moving and rule ~= own and d.permanentCopies[own] ~= rule then
                d.permanentCopies[own] = rule
                refreshAfterCopy(own)
            end
        end
    end

    -- ------------------------------------------------------------------------
    -- CARTA EM BRANCO: o proximo loot que voce jogar neste turno (menos acessorio) entra copiado na Pilha
    -- ------------------------------------------------------------------------
    KINDS.blankCard = function(_, color, cardName)
        local blank = D().treasureTurn.blank
        blank[color] = (blank[color] or 0) + 1
        say("LOOT", cardName .. " pronta (" .. label(color) .. ")", "O proximo loot que voce jogar neste turno, menos acessorio, e copiado.", color)
        return true
    end
    -- Stack.push chama depois de empilhar um loot jogado
    function ItemCopies.onLootPlayed(item)
        local blank, color = D().treasureTurn.blank, item.ownerColor
        local db = FS4.CardsDB[item.cardGuid or ""]
        if not item.cardGuid or not blank[color] or blank[color] <= 0 or (db and db.subtipo == "TRINKET") then return end
        blank[color] = blank[color] - 1
        FS4.Stack.push({ type = "LOOT", ownerColor = color, title = item.title, copyOf = item.cardGuid, details = "Motivo: Copia da Carta em Branco. Os alvos e as escolhas dela sao outros." })
    end

    FS4.ItemCopies = ItemCopies
end
