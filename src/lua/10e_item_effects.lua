-- ============================================================================
-- 10e_item_effects.lua — Efeitos de itens que as cartas citavam e ninguem executava
-- (Canhao de Vidro, Diplopia, roubar/dar loot)
-- ============================================================================

FS4 = FS4 or {}

do
    local CardEngine = FS4.CardEngine
    local KINDS = CardEngine.KINDS
    local KEEPERS_SACK = "6a71c9"

    local Common = FS4.Common
    local say, label, colorName, plain, valid, nameOf, cardOf = Common.say, Common.label, Common.colorName, Common.plain, Common.valid, Common.nameOf, Common.cardOf

    -- Itens nao eternos de todos os jogadores (maldicoes tambem), os de first na frente
    local function destroyableItems(first)
        local list, owners = {}, { first }
        for _, c in ipairs(Common.playersOrColors()) do if c ~= first then table.insert(owners, c) end end
        for _, owner in ipairs(owners) do
            for _, it in ipairs(FS4.Combat.getDestroyableItems(owner)) do table.insert(list, { guid = it.guid, name = it.name, ownerColor = owner }) end
        end
        return list
    end

    local function itemLabel(it, color)
        return it.name .. (it.ownerColor == color and "" or (" (" .. FS4.Config.getColorName(it.ownerColor) .. ")"))
    end

    -- ------------------------------------------------------------------------
    -- CANHAO DE VIDRO: destrua um OUTRO item, entao role
    -- ------------------------------------------------------------------------
    KINDS.glassCannon = function(effect, color, cardName)
        local opts = {}
        for _, it in ipairs(destroyableItems(color)) do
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
    KINDS.diplopia = function(effect, color, cardName)
        local opts = {}
        for _, it in ipairs(destroyableItems(color)) do
            local db = FS4.CardsDB[CardEngine.ruleGuid(it.guid)]
            if db and it.guid ~= effect.cardGuid and (db.subtipo == "PASSIVO" or db.subtipo == "TRINKET") and db.tipo ~= "MALDICAO" then
                table.insert(opts, { label = "Copiar: " .. itemLabel(it, color), kind = "becomeCopy", targetGuid = it.guid, cardGuid = effect.cardGuid })
            end
        end
        if #opts == 0 then
            FS4.Notifier.warnPlayer(color, "Nada para copiar", "Nao ha item passivo nao-eterno na mesa.")
            return CardEngine.executeEffect({ kind = "rechargeSelf", cardGuid = effect.cardGuid }, color, cardName)
        end
        return CardEngine.openChoiceModal(color, cardName .. " — Copiar item passivo", opts)
    end

    -- MASSA DE MODELAR: copia qualquer item nao eterno em jogo, sem volta
    KINDS.becomeAnyItem = function(effect, color, cardName)
        local opts = {}
        for _, it in ipairs(FS4.ItemAsks.itemsInPlay(color)) do
            if it.guid ~= effect.cardGuid then
                table.insert(opts, { label = "Copiar: " .. it.label, kind = "becomeCopy", targetGuid = it.guid, cardGuid = effect.cardGuid, permanent = true })
            end
        end
        if #opts == 0 then
            FS4.Notifier.warnPlayer(color, "Nada para copiar", "Nao ha outro item nao-eterno em jogo.")
            return CardEngine.executeEffect({ kind = "rechargeSelf", cardGuid = effect.cardGuid }, color, cardName)
        end
        return CardEngine.openChoiceModal(color, cardName .. " — Copiar para sempre", opts)
    end

    -- HERANCA: copia um item eterno do dono, mas a copia nao e eterna (personagem nao e item)
    KINDS.becomeEternalItem = function(effect, color, cardName)
        local opts, seen = {}, {}
        for idx = 2, 14 do
            local pt = PONTOS[color][idx]
            local obj = FS4.TableAPI.getTopCardAt({ x = pt[1], y = pt[2], z = pt[3] }, 1.35)
            if FS4.TableAPI.isValid(obj) and obj.tag == "Card" and FS4.Combat.isEternal(obj) and not seen[obj.getGUID()] then
                local guid = obj.getGUID()
                local db = FS4.CardsDB[guid]
                seen[guid] = true
                if db and db.tipo ~= "PERSONAGEM" and db.tipo ~= "MALDICAO" and not (type(PERSONAGENS) == "table" and PERSONAGENS[guid]) then
                    table.insert(opts, { label = "Copiar: " .. db.nome, kind = "becomeCopy", targetGuid = guid, cardGuid = effect.cardGuid, permanent = true })
                end
            end
        end
        if #opts == 0 then
            FS4.Notifier.warnPlayer(color, "Nada para copiar", "Voce nao tem item eterno.")
            return CardEngine.executeEffect({ kind = "rechargeSelf", cardGuid = effect.cardGuid }, color, cardName)
        end
        return CardEngine.openChoiceModal(color, cardName .. " — Copiar item eterno seu", opts)
    end

    -- O que o item daria no inicio do turno, que ja passou: vale agora
    local START_BONUSES = { extraAttack = true, extraShopBuy = true, extraLootPlay = true, tempAttackBonus = true, silenceOthersThisTurn = true }
    CardEngine.START_BONUSES = START_BONUSES

    KINDS.becomeCopy = function(effect, color, cardName)
        local d = FS4.State.data
        local card, target = getObjectFromGUID(effect.cardGuid), getObjectFromGUID(effect.targetGuid)
        local inShop = false
        for i = 1, 5 do
            local c = FS4.Shop.getCardInSlot(i)
            inShop = inShop or (FS4.TableAPI.isValid(c) and c.getGUID() == effect.targetGuid)
        end
        local rule = CardEngine.ruleGuid(effect.targetGuid) -- copia de uma copia: vale o item que ela e agora
        if not FS4.CardButtons.findCardOwner(card) or not (inShop or FS4.CardButtons.findCardOwner(target)) or not FS4.CardsDB[rule] then
            FS4.Notifier.warnPlayer(color, "Nao copiou", "Uma das duas cartas saiu de jogo antes da escolha.")
            return false
        end
        local own, name = FS4.CardsDB[effect.cardGuid].nome, FS4.CardsDB[rule].nome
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
                if ef.trigger == "onTurnStart" and START_BONUSES[ef.kind] then CardEngine.runEffectDef(ef, color, own .. " -> " .. name) end
            end
        end
        FS4.CardButtons.refreshCardByGuid(effect.cardGuid)
        FS4.TreasuresExtra.syncLifeBonus()
        FS4.Combat.refreshAttackCounters()
        return true
    end

    -- Nota na descricao da carta (aparece ao passar o mouse), sem cobrir o texto dela
    function CardEngine.refreshCopyNote(card)
        local guid = card.getGUID()
        local old = card.getDescription() or ""
        local rule = CardEngine.ruleGuid(guid)
        local new = old:gsub("^%[Copia de [^%]]*%]\n?", "")
        if rule ~= guid then new = "[Copia de " .. FS4.CardsDB[rule].nome .. "]\n" .. new end
        if new ~= old then card.setDescription(new) end
    end

    -- Ao sair de jogo, a carta volta a ser ela mesma e perde os pontos. Uma carta em movimento ou na
    -- mao de alguem ainda nao saiu: so depois de 3 conferidas seguidas fora do lugar
    local away = {}
    function CardEngine.watchCopies()
        local copies = FS4.State.data.permanentCopies
        local gone = {}
        for guid in pairs(copies) do
            local card = getObjectFromGUID(guid)
            if not FS4.TableAPI.isValid(card) then table.insert(gone, guid)
            elseif (type(card.held_by_color) == "string" and card.held_by_color ~= "") or card.isSmoothMoving()
                or FS4.CardButtons.findCardOwner(card) then away[guid] = nil
            else
                away[guid] = (away[guid] or 0) + 1
                if away[guid] >= 3 then table.insert(gone, guid) end
            end
        end
        for _, guid in ipairs(gone) do
            away[guid], copies[guid] = nil, nil
            FS4.State.data.cardCounters[guid] = nil
            local card = getObjectFromGUID(guid)
            if FS4.TableAPI.isValid(card) then pcall(CardEngine.refreshCopyNote, card) pcall(function() card.clearButtons() end) end
        end
    end

    -- ------------------------------------------------------------------------
    -- DESTRUIR, RECARREGAR E ENTREGAR
    -- ------------------------------------------------------------------------
    -- Destroi um item. false = algo trocou a destruicao por outra coisa (Sacola do Almoco)
    function CardEngine.destroyItem(guid, owner, name)
        if CardEngine.tryInterceptDestroy(guid, owner, name) then return false end
        local card = cardOf(guid)
        if card then FS4.TableAPI.discardCard(card, "TREASURE", false) end
        CardEngine.onCardDestroyed(guid, owner, name)
        return true
    end

    KINDS.destroyCardGuid = function(effect, color, cardName)
        local owner = effect.itemOwnerColor or color
        local name = nameOf(cardOf(effect.targetGuid), "Item")
        if CardEngine.destroyItem(effect.targetGuid, owner, name) then
            say("TRIGGER", cardName .. ": destruiu " .. name .. " (" .. colorName(owner) .. ")", "Item nao-eterno destruido e enviado ao Descarte de Tesouros.", owner)
        end
        return true
    end

    KINDS.rechargeCardGuid = function(effect, color, cardName)
        local card = cardOf(effect.targetGuid)
        if not card then return false end
        FS4.TableAPI.standUp(card, effect.itemOwnerColor or color)
        say("TRIGGER", cardName .. ": recarregou " .. nameOf(card, "Item"), "Item escolhido recarregado automaticamente por " .. cardName .. ".", color)
        return true
    end

    KINDS.rechargeSelf = function(effect, color, cardName)
        local card = cardOf(effect.cardGuid)
        if card then
            FS4.TableAPI.standUp(card, color)
            say("TRIGGER", cardName .. " recarregado (" .. label(color) .. ")", "Efeito automatico de recarga de " .. cardName .. ".", color)
        end
        return true
    end

    -- Itens que ativam, na mesa deste jogador (personagem e maldicao nao sao itens)
    local function rechargeable(color)
        local list = {}
        for _, c in ipairs(CardEngine.scanPlayerBoard(color)) do
            if valid(c.obj) and CardEngine.isRechargeableItem(c.realGuid) then table.insert(list, c) end
        end
        return list
    end

    KINDS.rechargeAll = function(_, color, cardName)
        local items = rechargeable(color)
        for _, c in ipairs(items) do FS4.TableAPI.standUp(c.obj, color) end
        say("TRIGGER", cardName .. ": recarregou " .. #items .. " item(ns) de " .. label(color), "Efeito automatico de " .. cardName .. ".", color)
        return true
    end

    -- Um item desativado de qualquer jogador; os de quem escolhe vem primeiro
    KINDS.rechargeChosenItem = function(effect, color, cardName)
        cardName = plain(cardName)
        local opts, owners = {}, { color }
        for _, c in ipairs(Common.playersOrColors()) do if c ~= color then table.insert(owners, c) end end
        for _, owner in ipairs(owners) do
            for _, c in ipairs(rechargeable(owner)) do
                if FS4.CardButtons.isCardTapped(c.obj, owner) then
                    table.insert(opts, { label = "Recarregar: " .. c.name .. (owner == color and "" or (" (" .. colorName(owner) .. ")")),
                        kind = "rechargeCardGuid", targetGuid = c.realGuid, itemOwnerColor = owner })
                end
            end
        end
        if not opts[1] then
            say("TRIGGER", cardName .. ": nenhum item virado para recarregar", "Todos os itens na mesa ja estao recarregados.", color)
            return true
        end
        if #opts == 1 and opts[1].itemOwnerColor == color then return KINDS.rechargeCardGuid(opts[1], color, cardName) end
        return CardEngine.openChoiceModal(color, cardName .. " — Escolha Item", opts)
    end

    KINDS.transferCardGuidToPlayer = function(effect, _, cardName)
        local card, dest = cardOf(effect.targetGuid), effect.destColor
        if card and FS4.Config.isValidPlayerColor(dest) then
            FS4.TableAPI.sendItemTo(card, dest)
            say("TRIGGER", cardName .. " entregue para " .. label(dest), "Carta transferida para a mesa de " .. label(dest) .. ".", dest)
            Wait.time(function() FS4.CardButtons.refreshAll() end, 0.7)
        end
        return true
    end

    -- ------------------------------------------------------------------------
    -- ITENS E LOOTS ENTRE JOGADORES
    -- ------------------------------------------------------------------------
    -- O dono escolhe 1 item dele para destruir (Dente de Monstro, Sombra da Guerra)
    KINDS.destroyItem = function(effect, color, cardName)
        local opts = {}
        for _, it in ipairs(FS4.Combat.getDestroyableItems(color)) do
            table.insert(opts, { label = "Destruir: " .. it.name, kind = "destroyCardGuid", targetGuid = it.guid, itemOwnerColor = color, mustChoose = effect.mustChoose })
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

    -- ------------------------------------------------------------------------
    -- EVENTOS DE MONSTRO (Bau Amaldicoado, Demonio da Troca, Traicao!, Rushar o Chefe!)
    -- ------------------------------------------------------------------------
    KINDS.sequence = function(effect, color, cardName)
        for _, ef in ipairs(effect.effects or {}) do CardEngine.runEffectDef(ef, color, cardName) end
        return true
    end

    local function shuffleTreasures()
        local deck = FS4.TableAPI.getDeckObject("TREASURE")
        if FS4.TableAPI.isValid(deck) and deck.tag == "Deck" then deck.shuffle() end
    end

    -- Tesouros com a marca do Guppy (a Bola de Pelo e loot e nao fica neste baralho)
    CardEngine.GUPPY_ITEMS = { ["33bd1b"] = true, ["79568f"] = true, ["975ef5"] = true, ["c4d942"] = true, ["de9ea1"] = true, ["e2eef2"] = true }

    -- Procura um item do Guppy no baralho de tesouro (quem procura escolhe qual) e embaralha
    KINDS.searchGuppy = function(_, color, cardName)
        FS4.TableAPI.ensureDeckAvailable("TREASURE", function()
            local opts = {}
            for guid in pairs((FS4.DeckLook.deckOrder("TREASURE"))) do
                if CardEngine.GUPPY_ITEMS[guid] then
                    table.insert(opts, { label = "Ganhar: " .. FS4.CardsDB[guid].nome, kind = "gainGuppy", targetGuid = guid, onClose = true })
                end
            end
            if #opts == 0 then
                shuffleTreasures()
                say("LOJA", cardName .. ": nenhum item do Guppy no baralho", "O baralho de tesouro foi embaralhado.", color)
                return
            end
            table.sort(opts, function(a, b) return a.label < b.label end)
            CardEngine.openChoiceModal(color, cardName .. " — Procurar item do Guppy", opts)
        end)
        return true
    end

    KINDS.gainGuppy = function(effect, color, cardName)
        cardName = cardName:gsub(" — Procurar item do Guppy$", "")
        FS4.TableAPI.ensureDeckAvailable("TREASURE", function()
            -- A carta saiu do baralho enquanto a janela estava aberta: procura de novo
            if not FS4.DeckLook.deckOrder("TREASURE")[effect.targetGuid] then return KINDS.searchGuppy({}, color, cardName) end
            local slot = FS4.TableAPI.findFreeItemSlot(color)
            FS4.DeckLook.hold("TREASURE", 1)
            FS4.DeckLook.takeFromDeck("TREASURE", effect.targetGuid, function(card)
                card.setPositionSmooth({ slot.pos.x, slot.pos.y + 0.6, slot.pos.z }, false, false)
                card.setRotationSmooth(slot.rot, false, false)
                say("LOJA", FS4.Config.getPlayerLabel(color) .. " ganhou " .. FS4.CardsDB[effect.targetGuid].nome, cardName .. " procurou no baralho de tesouro e embaralhou.", color)
                FS4.BonusSouls.onTreasureGained(color)
            end, function()
                shuffleTreasures()
                FS4.DeckLook.hold("TREASURE", -1)
                FS4.HUD.refreshAll()
            end)
        end)
        return true
    end

    -- Alvo ja escolhido (ownerColor); quem escolheu (casterColor) rola, e a tabela age sobre o alvo
    KINDS.rollAgainstTarget = function(effect, victim, cardName)
        local rows = {}
        for i, row in ipairs(effect.table or {}) do
            rows[i] = { min = row.min, max = row.max, kind = "applyToTarget", victimColor = victim, effect = row }
        end
        return CardEngine.runEffectDef({ mode = "rollTable", rollTable = rows }, effect.casterColor or victim, cardName .. " contra " .. FS4.Config.getColorName(victim))
    end

    KINDS.applyToTarget = function(effect, color, cardName)
        return CardEngine.applyEffectToPlayer(color, effect.victimColor, effect.effect, cardName)
    end

    KINDS.stealChosenItem = function(effect, victim, cardName)
        local thief, opts = effect.casterColor, {}
        for _, it in ipairs(FS4.Combat.getDestroyableItems(victim)) do
            local db = FS4.CardsDB[it.guid]
            if not db or db.tipo ~= "MALDICAO" then
                table.insert(opts, { label = "Roubar: " .. it.name, kind = "transferCardGuidToPlayer", targetGuid = it.guid, destColor = thief, onClose = true })
            end
        end
        if #opts == 0 then
            say("TRIGGER", cardName .. ": " .. FS4.Config.getPlayerLabel(victim) .. " nao tem item para roubar", "So itens nao eternos podem ser roubados.", thief)
            return true
        end
        return CardEngine.openChoiceModal(thief, cardName .. " — Roubar 1 item", opts)
    end

    -- Almas do jogador, inclusive as que ficaram empilhadas no ultimo espaco
    local function soulsOf(color)
        local list = {}
        for idx = 17, 20 do
            local pt = PONTOS[color][idx]
            local obj = FS4.TableAPI.getTopCardAt({ x = pt[1], y = pt[2], z = pt[3] }, 1.2)
            if FS4.TableAPI.isValid(obj) then
                if obj.tag == "Deck" then
                    for _, info in ipairs(obj.getObjects()) do
                        table.insert(list, { guid = info.guid, name = FS4.CardsDB[info.guid] and FS4.CardsDB[info.guid].nome or info.name, pile = obj })
                    end
                else
                    table.insert(list, { guid = obj.getGUID(), name = FS4.TableAPI.getCardDisplayName(obj, "Alma"), card = obj })
                end
            end
        end
        return list
    end

    CardEngine.soulsOf = soulsOf

    -- Escolher um jogador que tenha o que dar ("soul" = alma, "item" = item nao eterno). false = ninguem tem
    function CardEngine.pickVictimWith(what, color, title, effect)
        local victims = {}
        for _, p in ipairs(FS4.State.data.activePlayers or {}) do
            local has = false
            if what == "soul" then
                has = #soulsOf(p) > 0
            else
                for _, it in ipairs(FS4.Combat.getDestroyableItems(p)) do if not FS4.Combat.isCurse(it.guid, it.name) then has = true end end
            end
            if p ~= color and has then table.insert(victims, p) end
        end
        if #victims == 0 then
            say("TRIGGER", title:gsub(" — .*$", "") .. ": nenhum outro jogador tem " .. (what == "soul" and "alma" or "item para roubar"), "Nada acontece.", color)
            return false
        end
        effect.onlyColors = victims
        return CardEngine.openTargetPicker(color, title, effect, "chooseOtherPlayer")
    end

    -- O Cordeiro: quem da (ownerColor) escolhe qual alma entregar
    KINDS.giveChosenSoul = function(effect, victim, cardName)
        local dest, opts = effect.casterColor, {}
        cardName = cardName:gsub(" — .*$", "")
        for _, soul in ipairs(soulsOf(victim)) do
            table.insert(opts, { label = "Dar: " .. soul.name, kind = "handOverSoul", targetGuid = soul.guid, destColor = dest, onClose = true })
        end
        if #opts == 0 then return true end
        if #opts == 1 then return CardEngine.executeEffect(opts[1], victim, cardName) end
        return CardEngine.openChoiceModal(victim, cardName .. " — Dar 1 alma para " .. FS4.Config.getColorName(dest), opts)
    end

    KINDS.handOverSoul = function(effect, victim, cardName)
        return CardEngine.executeEffect({ kind = "stealSoulGuid", targetGuid = effect.targetGuid, victimColor = victim }, effect.destColor, cardName)
    end

    -- Monstro Encantado: a carta esperou no descarte (que pode ter voltado para o baralho)
    KINDS.gainDeadSoul = function(effect, winner, cardName)
        cardName = cardName:gsub(" — .*$", "")
        local function award(card) FS4.BonusSouls.awardCard(card, winner, cardName .. ": " .. (effect.reason or "o jogador ativo escolheu quem ganha.")) end
        if FS4.TableAPI.withCard(effect.soulGuid, "MONSTER", award) then return true end
        FS4.TableAPI.ensureDeckAvailable("MONSTER", function()
            FS4.DeckLook.hold("MONSTER", 1)
            FS4.DeckLook.takeFromDeck("MONSTER", effect.soulGuid, award, function() FS4.DeckLook.hold("MONSTER", -1) end)
        end)
        return true
    end

    -- Escolhas das cartas que procuram no baralho de monstros ao morrer (09b_monsters_extra)
    KINDS.searchedCard = function(effect) return FS4.MonstersExtra.onSearchPicked(effect.targetGuid) end
    KINDS.searchedToSlot = function(effect) return FS4.MonstersExtra.onSearchPicked(effect.targetGuid, effect.slotId) end

    KINDS.stealChosenSoul = function(effect, victim, cardName)
        local thief, opts = effect.casterColor, {}
        for _, soul in ipairs(soulsOf(victim)) do
            table.insert(opts, { label = "Roubar: " .. soul.name, kind = "stealSoulGuid", targetGuid = soul.guid, victimColor = victim, destroyGuid = effect.destroyGuid, onClose = true })
        end
        if #opts == 0 then
            say("TRIGGER", cardName .. ": " .. FS4.Config.getPlayerLabel(victim) .. " nao tem alma para roubar", "Nenhuma alma na mesa.", thief)
            return true
        end
        if #opts == 1 then return CardEngine.executeEffect(opts[1], thief, cardName) end
        return CardEngine.openChoiceModal(thief, cardName .. " — Roubar 1 alma", opts)
    end

    KINDS.stealSoulGuid = function(effect, thief)
        local reason = "Alma recebida de " .. FS4.Config.getPlayerLabel(effect.victimColor) .. "."
        -- "Se fizer isso, destrua esta carta" (Pa da Mamae): so quando a alma mudou mesmo de dono
        local function take(card)
            if not FS4.BonusSouls.awardCard(card, thief, reason, true) then return false end
            if effect.destroyGuid then
                CardEngine.executeEffect({ kind = "destroyCardGuid", targetGuid = effect.destroyGuid, itemOwnerColor = thief }, thief, FS4.CardsDB[effect.destroyGuid].nome)
            end
            return true
        end
        for _, soul in ipairs(soulsOf(effect.victimColor)) do
            if soul.guid == effect.targetGuid then
                if soul.card then return take(soul.card) end
                local p = soul.pile.getPosition()
                soul.pile.takeObject({ guid = soul.guid, position = { p.x, p.y + 2, p.z }, smooth = false, callback_function = take })
                return true
            end
        end
        return false
    end

    -- Rushar o Chefe!: tira do topo tudo o que vier antes do 2o chefe; os chefes esperam no topo do
    -- baralho ate o jogador escolher os slots (se a partida for salva no meio, nada se perde)
    local function isBoss(guid)
        local db, base = FS4.CardsDB[guid], type(MONSTROS) == "table" and MONSTROS[guid] or nil
        return db ~= nil and db.tipo == "MONSTRO" and base ~= nil and (tonumber(base.almas) or 0) >= 1
    end

    KINDS.bossRush = function(effect, color, cardName)
        local bosses = effect.bosses or {}
        FS4.TableAPI.ensureDeckAvailable("MONSTER", function(deck)
            local order, byPos = FS4.DeckLook.deckOrder("MONSTER"), {}
            for guid, i in pairs(order) do byPos[i] = guid end
            local rest, found = {}, {}
            for _, guid in ipairs(byPos) do
                if #bosses + #found >= 2 then break end
                table.insert(isBoss(guid) and found or rest, guid)
            end
            for _, guid in ipairs(found) do table.insert(bosses, guid) end

            FS4.DeckLook.hold("MONSTER", 1)
            local i = 0
            local function nextCard()
                i = i + 1
                if rest[i] then
                    return FS4.DeckLook.takeFromDeck("MONSTER", rest[i], function(card) FS4.TableAPI.discardCard(card, "MONSTER", true) end, nextCard)
                end
                local names = {}
                for _, guid in ipairs(bosses) do table.insert(names, FS4.CardsDB[guid].nome) end
                say("MONSTRO", cardName .. ": " .. (#names > 0 and table.concat(names, " e ") or "nenhum chefe") .. "!",
                    tostring(#rest) .. " carta(s) reveladas foram para o descarte.", color)
                -- Espera o Evento sair do slot antes de oferecer os lugares
                Wait.time(function() KINDS.bossRushAsk({ bosses = bosses, index = 1 }, color, cardName) end, 0.8)
            end
            nextCard()
        end)
        return true
    end

    KINDS.bossRushAsk = function(effect, color, cardName)
        local guid = effect.bosses[effect.index]
        local function finish()
            FS4.State.data.bossRushOpen = nil
            FS4.DeckLook.hold("MONSTER", -1)
            for i = 1, 5 do FS4.MonsterSlots.refill(i) end
        end
        if not guid then
            finish()
            return FS4.Combat.requireAttackOn(effect.bosses, color, cardName)
        end
        local opts = FS4.MonsterSlots.options({ kind = "bossRushPlace", bosses = effect.bosses, index = effect.index, rushName = cardName, onClose = true })
        if #opts == 0 then
            finish()
            FS4.Notifier.warnPlayer(color, "Sem slot livre", "Os chefes ficaram no topo do baralho de Monstros.")
            return true
        end
        FS4.State.data.bossRushOpen = true
        return CardEngine.openChoiceModal(color, cardName .. " — Onde colocar " .. FS4.CardsDB[guid].nome, opts)
    end

    KINDS.bossRushPlace = function(effect, color)
        FS4.DeckLook.takeFromDeck("MONSTER", effect.bosses[effect.index], function(card) FS4.MonsterSlots.put(card, effect.slotId) end, function()
            Wait.time(function()
                KINDS.bossRushAsk({ bosses = effect.bosses, index = effect.index + 1 }, color, effect.rushName)
                FS4.HUD.refreshAll()
            end, 0.6)
        end)
        return true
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

    -- "Isso entra no jogo desativado"
    local ENTERS_DEACTIVATED = { "99e4f7", "1ee418" } -- Pa da Mamae, Tecla R

    local function checkEntersDeactivated(d)
        for _, guid in ipairs(ENTERS_DEACTIVATED) do
            local card = getObjectFromGUID(guid)
            local owner = FS4.TableAPI.isValid(card) and FS4.CardButtons.findCardOwner(card) or nil
            if FS4.Config.isValidPlayerColor(owner) then
                if not d.gainedItems[guid] then
                    -- Espera a carta pousar: a animacao de compra termina com ela em pe
                    Wait.time(function()
                        if FS4.TableAPI.isValid(card) then card.setRotationSmooth({ 0, (FS4.Config.COLOR_INFO[owner].rotY + 90) % 360, FS4.TableAPI.sideZ(card) }, false, false) end
                    end, 1)
                end
                d.gainedItems[guid] = owner -- trocar de dono nao e entrar em jogo de novo
            elseif not FS4.TableAPI.isValid(card) then
                d.gainedItems[guid] = nil -- voltou para um monte. So levantada da mesa, continua em jogo
            end
        end
    end

    -- Sacola do Keeper e outras: "quando voce ganhar ou comprar isto, ganhe 14c". Receber ou roubar nao e ganhar
    -- fn(dono, guid) roda uma vez, quando a carta entra em jogo na mesa de alguem. anyway = tambem vale para
    -- quem a recebeu sem ganhar ("comeca com", "quando isto for jogado")
    local ON_ENTER = {
        [KEEPERS_SACK] = { fn = function(owner)
            FS4.TableAPI.changeCoins(owner, 14)
            say("LOJA", FS4.CardsDB[KEEPERS_SACK].nome .. ": +14c", FS4.Config.getPlayerLabel(owner) .. " ganhou ou comprou a carta.", owner)
        end },
        ["3888a4"] = { fn = function(owner, guid) -- Moeda do Keeper
            FS4.CustomCards.setCounters(guid, 0)
            FS4.TableAPI.changeCoins(owner, 9)
            say("LOJA", FS4.CardsDB[guid].nome .. ": +9c", FS4.Config.getPlayerLabel(owner) .. " ganhou ou comprou a carta.", owner)
        end },
        ["fa1f3f"] = { fn = function(owner, guid) -- Fundo do Poco
            local n = #FS4.Combat.getHandLootCards(owner)
            FS4.CustomCards.setCounters(guid, n)
            say("TRIGGER", FS4.CardsDB[guid].nome .. ": " .. n .. " ponto(s)", "Um por carta de loot na mao de " .. FS4.Config.getPlayerLabel(owner) .. ".", owner)
        end },
        ["79568f"] = { anyway = true, fn = function(owner, guid) -- Gato Morto
            FS4.CustomCards.setCounters(guid, 9)
            say("TRIGGER", FS4.CardsDB[guid].nome .. ": 9 pontos", "Este item comeca com 9 pontos.", owner)
        end },
        ["932532"] = { anyway = true, fn = function(owner, guid) -- Caixa do Keeper
            FS4.Shop.changeSlotCount(2)
            say("LOJA", FS4.CardsDB[guid].nome .. ": a Loja cresceu 2 espacos", "O maximo da mesa e de 5 espacos.", owner)
        end }
    }

    local function checkEnter(d, guid, rule)
        local card = getObjectFromGUID(guid)
        if not FS4.TableAPI.isValid(card) then d.gainedItems[guid] = nil return end
        if (type(card.held_by_color) == "string" and card.held_by_color ~= "") or card.isSmoothMoving() then return end
        local owner = FS4.CardButtons.findCardOwner(card)
        if not FS4.Config.isValidPlayerColor(owner) then
            -- Unica carta do descarte: saiu de jogo, e o proximo ganho conta de novo
            local pile = FS4.TableAPI.getDiscardObject("TREASURE")
            if FS4.TableAPI.isValid(pile) and pile.getGUID() == guid then d.gainedItems[guid] = nil end
            return
        end
        local before = d.gainedItems[guid]
        d.gainedItems[guid] = owner
        if not before then rule.fn(owner, guid) end
    end

    -- A carta muda de dono sem ser ganha: os efeitos de "quando ganhar isto" nao disparam
    function CardEngine.receivedNotGained(guid, color)
        if ON_GAIN[guid] or ON_ENTER[guid] and not ON_ENTER[guid].anyway then FS4.State.data.gainedItems[guid] = color end
    end

    function CardEngine.checkGainedItems()
        local d = FS4.State.data
        if not d.started then return end
        CardEngine.watchCopies()
        checkEntersDeactivated(d)
        if type(d.gainedItems) ~= "table" then d.gainedItems = {} end
        for guid, rule in pairs(ON_ENTER) do checkEnter(d, guid, rule) end
        for guid, match in pairs(ON_GAIN) do
            for _, color in ipairs(d.activePlayers or {}) do
                local has, entry = CardEngine.hasBoardGuid(color, guid)
                if d.gainedItems[guid] ~= color and has and entry.realGuid == guid then -- virar copia nao e ganhar
                    d.gainedItems[guid] = color
                    CardEngine.executeEffect({ kind = "revealTenKeep", match = match }, color, FS4.CardsDB[guid].nome)
                end
            end
        end
    end
end
