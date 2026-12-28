-- ============================================================================
-- 10f_starter_items.lua — Personagens e itens iniciais que precisam de regra propria:
-- Glitch, Anima Sola, O Enigma, O Perdido, Cain, Abismo, Hipercoagulacao, Livro da Virtude, Dado
-- Marcador, Gello, Ibs, Peso Morto, Rolagem Classica, A Maldicao, Vire, Almas Ligadas... e o
-- descarte de loot escolhido pelo jogador, que varias cartas usam.
--
-- O que dura mais que um clique fica em FS4.State.data (vai no save).
-- ============================================================================

FS4 = FS4 or {}

do
    local Starter = {}
    local CardEngine = FS4.CardEngine
    local KINDS = CardEngine.KINDS
    local ANIMA, GLITCH, ABYSS, HYPER, BOOK = "3dcef8", "40d0f5", "0c2bf7", "682df3", "43d6b0"
    local ENIGMA, LAMENTABLE, CAIN, LUNCH = "b9fe1b", "37a273", "6e60b6", "e53888"

    local function D() return FS4.State.data end
    local function label(color) return FS4.Config.getPlayerLabel(color) end
    local function valid(obj) return FS4.TableAPI.isValid(obj) end
    local function plain(name) return (tostring(name):gsub(" — .*$", "")) end

    local function say(category, title, reason, color)
        FS4.Notifier.notify({ category = category, title = title, reason = "Motivo: " .. reason, color = color })
    end

    local function characterOf(color)
        local pt = PONTOS[color][1]
        local card = FS4.TableAPI.getTopCardAt({ x = pt[1], y = pt[2], z = pt[3] }, 1.4)
        return valid(card) and card.tag == "Card" and card or nil
    end

    local function recharge(guid, color, cardName)
        return CardEngine.executeEffect({ kind = "rechargeSelf", cardGuid = guid }, color, cardName)
    end

    -- A ativacao nao teve em que agir: avisa e devolve a carta pronta
    local function nothingToDo(effect, color, cardName, title, reason)
        FS4.Notifier.warnPlayer(color, title, reason)
        return recharge(effect.cardGuid, color, cardName)
    end

    -- Fim e inicio de turno: estes agem na hora, sem esperar alguem resolver a Pilha
    local IMMEDIATE = { rechargeCharacter = true, lootThenDiscard = true, addPoint = true, hyperEnd = true, millDeck = true }
    function Starter.isImmediate(kind) return IMMEDIATE[kind] == true end

    -- ------------------------------------------------------------------------
    -- DESCARTAR LOOT A ESCOLHA DE QUEM DESCARTA
    -- amount = quantos; after = efeito que vem depois; isCost = e o pagamento de uma habilidade
    -- (fechar a janela desiste, e nada e pago)
    -- ------------------------------------------------------------------------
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
        for _, h in ipairs(FS4.Combat.getHandLootCards(color)) do if not gone[h.guid] then table.insert(hand, h) end end

        -- "Descarte 1, entao ganhe 1": a segunda parte acontece mesmo sem ter o que descartar
        local discarded = {}
        for _, g in ipairs(effect.done or {}) do table.insert(discarded, g) end
        local function finish() return runAfter(effect.after, discarded, color, cardName) end
        if left < 1 then return finish() end
        local _, shield = CardEngine.hasBoardEffect(color, "greedProtection")
        if shield and not effect.isCost then
            say("TRIGGER", shield.name .. " impediu o descarte de " .. label(color), "Habilidades nao fazem " .. label(color) .. " descartar loot (" .. cardName .. ").", color)
            return finish()
        end
        if #hand < left and effect.isCost then
            FS4.Notifier.warnPlayer(color, cardName .. ": nada foi pago", "Faltam cartas de loot na mao.")
            return false
        end
        if #hand <= left then
            if not hand[1] then say("LOOT", cardName .. ": " .. label(color) .. " sem cartas na mao", "Nenhum loot para descartar.", color) end
            for _, h in ipairs(hand) do
                CardEngine.executeEffect({ kind = "discardHandCardGuid", targetGuid = h.guid }, color, cardName)
                table.insert(discarded, h.guid)
            end
            return finish()
        end
        local opts = {}
        for _, h in ipairs(hand) do
            table.insert(opts, { label = "Descartar: " .. h.name, kind = "discardPick", targetGuid = h.guid, amount = left, done = effect.done, after = effect.after,
                isCost = effect.isCost, mustChoose = not effect.isCost or effect.done ~= nil })
        end
        return CardEngine.openChoiceModal(color, cardName .. " — Descarte " .. left .. " loot", opts)
    end

    KINDS.discardPick = function(effect, color, cardName)
        local inHand = false
        for _, h in ipairs(FS4.Combat.getHandLootCards(color)) do inHand = inHand or h.guid == effect.targetGuid end
        local rest = { amount = effect.amount, done = effect.done, after = effect.after, isCost = effect.isCost }
        if inHand then -- senao a carta saiu da mao com a janela aberta: pergunta de novo
            CardEngine.executeEffect({ kind = "discardHandCardGuid", targetGuid = effect.targetGuid }, color, plain(cardName))
            rest.amount, rest.done = effect.amount - 1, { effect.targetGuid }
            for _, g in ipairs(effect.done or {}) do table.insert(rest.done, g) end
            if rest.amount <= 0 then
                return runAfter(rest.after, rest.done, color, plain(cardName))
            end
        end
        return KINDS.forceDiscardLoot(rest, color, cardName)
    end

    KINDS.paidAbilityReady = function(effect, color, cardName)
        FS4.CardButtons.pushPaidAbility(effect.cardGuid, effect.ruleGuid, effect.payIndex, color, cardName, effect.discarded)
        return true
    end

    -- Infestacao, Gimpy, Lamina Cerimonial: ganhe amount, depois descarte 1
    KINDS.lootThenDiscard = function(effect, color, cardName)
        FS4.TableAPI.drawLootToPlayer(color, tonumber(effect.amount) or 1, function()
            Wait.time(function() CardEngine.executeEffect({ kind = "forceDiscardLoot", amount = 1 }, color, cardName) end, 0.8)
        end)
        say("LOOT", plain(cardName) .. ": +" .. tostring(effect.amount or 1) .. " Loot (" .. label(color) .. ")", "Depois descarta 1 loot a escolha.", color)
        return true
    end

    -- ------------------------------------------------------------------------
    -- EFEITOS EM UM MONSTRO QUE NAO SAO DANO (Coracao Mordido, Sede de Sangue, Hemoptise)
    -- ------------------------------------------------------------------------
    KINDS.preventNextDamage = function(_, color, cardName)
        local map = D().preventNextByColor
        map[color] = (map[color] or 0) + 1
        say("TRIGGER", cardName .. ": o proximo dano em " .. label(color) .. " sera prevenido", "O dano inteiro, uma vez, neste turno.", color)
        return true
    end

    -- Devolve nil se o efeito e dano comum
    function Starter.applyToMonster(eff, target, color, cardName)
        if eff.kind ~= "preventDamage" and eff.kind ~= "preventNextDamage" and eff.kind ~= "tempAttackBonus" and eff.kind ~= "setMonsterAttack" then return nil end
        local _, info = FS4.Combat.classifyMonsterSlot(target.slotId)
        if not info or not info.guid then return false end
        local d, n = D(), tonumber(eff.amount) or 1
        if eff.kind == "preventDamage" then
            FS4.Treasures.shieldMonster(info.guid, n, target.rawName, color, cardName)
        elseif eff.kind == "preventNextDamage" then
            d.preventNextMonster[info.guid] = (d.preventNextMonster[info.guid] or 0) + 1
            say("TRIGGER", cardName .. ": o proximo dano em " .. target.rawName .. " sera prevenido", "O dano inteiro, uma vez, neste turno.", color)
        elseif eff.kind == "tempAttackBonus" then
            d.monsterAtkModByGuid[info.guid] = (tonumber(d.monsterAtkModByGuid[info.guid]) or 0) + n
            say("TRIGGER", cardName .. ": " .. target.rawName .. " tem +" .. n .. " de ataque", "So este monstro, ate o fim do turno.", color)
        else
            d.monsterAtkSet[info.guid] = n
            say("TRIGGER", cardName .. ": o ataque de " .. target.rawName .. " agora e " .. n, "Vale enquanto ele estiver em jogo.", color)
        end
        return true
    end

    -- mapa = "preventNextByColor" ou "preventNextMonster". true = este dano foi prevenido
    function Starter.preventsNext(map, key, name, amount, source)
        local n = tonumber(D()[map][key]) or 0
        if n <= 0 then return false end
        D()[map][key] = n > 1 and n - 1 or nil
        say("TRIGGER", "Dano prevenido em " .. name .. " (" .. tostring(amount) .. ")", "Coracao Mordido prevenia o proximo dano inteiro (fonte: " .. tostring(source or "efeito") .. ").", D().activeColor)
        return true
    end

    function Starter.getSetAttack(guid) return D().monsterAtkSet[guid] end

    -- O monstro saiu de jogo ou foi coberto: o ataque dele volta ao normal
    local missing = {}
    local function watchSetAttacks()
        local map = D().monsterAtkSet
        if next(map) == nil then return end
        local seen, lost = {}, {}
        for i = 1, 5 do
            local info = FS4.Combat.getMonsterInfo(i)
            if info and info.guid then seen[info.guid] = true end
        end
        for guid in pairs(map) do
            missing[guid] = not seen[guid] and (missing[guid] or 0) + 1 or nil
            if (missing[guid] or 0) >= 3 then table.insert(lost, guid) end
        end
        for _, guid in ipairs(lost) do map[guid], missing[guid] = nil, nil end
    end

    -- "Ate 2 monstros ou jogadores": depois do primeiro alvo, pergunta o outro. Fechar no X = so um
    function Starter.askSecondTarget(picked, targetType, idx, color)
        local eff = picked.effect
        if not eff or (tonumber(eff.upTo) or 1) < 2 then return end
        local chosen = targetType == "m" and picked.monsters[idx] or picked.players[idx]
        if not chosen then return end
        local more = { kind = eff.kind, amount = eff.amount, desc = eff.desc }
        if targetType == "m" then more.excludeSlotId = chosen.slotId
        else
            more.onlyColors = {}
            for _, c in ipairs(FS4.GroupFights.turnOrderFrom(color)) do if c ~= chosen.color then table.insert(more.onlyColors, c) end end
        end
        CardEngine.openTargetPicker(color, tostring(picked.cardName) .. " (outro alvo, ou X)", more, "chooseMonsterOrPlayer")
    end

    -- ------------------------------------------------------------------------
    -- ATAQUE E VIDA QUE VEM DO PERSONAGEM OU DOS PONTOS
    -- ------------------------------------------------------------------------
    -- Lista de { valor, nome } (TreasuresExtra.getAttackBonuses)
    function Starter.getAttackBonuses(color)
        local list = {}
        for _, c in ipairs(CardEngine.scanPlayerBoard(color)) do
            if c.guid == ABYSS then
                local n = math.floor(FS4.CustomCards.getCounters(c.realGuid) / 2)
                if n > 0 then table.insert(list, { n, c.name }) end
            elseif c.slot == 1 and c.guid == LAMENTABLE then
                local souls = FS4.TableAPI.countPlayerSouls(color)
                if souls > 0 then table.insert(list, { souls >= 3 and 2 or 1, c.name }) end
            elseif c.slot == 1 and c.guid == ENIGMA and FS4.TableAPI.isFlipped(c.obj) then
                table.insert(list, { 1, "O Enigma virado" }) -- AMGINE O: vida 1, ataque 2
            end
        end
        return list
    end

    function Starter.changesAttack()
        for _, guid in ipairs({ LAMENTABLE, ENIGMA, ABYSS }) do if CardEngine.isAround(guid) then return true end end
        return false
    end

    -- Vida maxima a mais (ou a menos) desta carta da mesa, alem do efeito maxLife do cadastro
    function Starter.getCardLife(entry)
        if entry.guid == HYPER then return FS4.CustomCards.getCounters(entry.realGuid) end
        if entry.guid == LUNCH then return FS4.CustomCards.getCounters(entry.realGuid) > 0 and 1 or 0 end -- Sacola do Almoco
        if entry.guid == ENIGMA and entry.slot == 1 and FS4.TableAPI.isFlipped(entry.obj) then return -1 end
        return 0
    end

    Starter.LIFE_CARDS = { HYPER, ENIGMA, LUNCH }
    function Starter.changesLife(rule) return rule == HYPER or rule == ENIGMA or rule == LUNCH end

    -- Hipercoagulacao (inicio do turno), Fistula (ao sofrer dano)
    KINDS.addPoint = function(effect, color, cardName)
        FS4.CustomCards.addCounters(effect.cardGuid, 1, cardName, color)
        return true
    end

    KINDS.hyperEnd = function(effect, color, cardName)
        if FS4.CustomCards.getCounters(effect.cardGuid) < 3 then return true end
        FS4.CustomCards.setCounters(effect.cardGuid, 0)
        FS4.TableAPI.drawLootToPlayer(color, 3)
        say("LOOT", cardName .. ": +3 Loot (" .. label(color) .. ")", "Terminou o turno com 3 pontos ou mais; todos foram removidos.", color)
        return true
    end

    -- ------------------------------------------------------------------------
    -- ABISMO: destrua um item seu; se destruir, 1 ponto
    -- ------------------------------------------------------------------------
    local function ownItems(color) return FS4.Combat.withoutCurses(FS4.Combat.getDestroyableItems(color)) end

    KINDS.abyss = function(effect, color, cardName)
        local opts = {}
        for _, it in ipairs(ownItems(color)) do
            table.insert(opts, { label = "Destruir: " .. it.name, kind = "abyssPick", targetGuid = it.guid, itemName = it.name, cardGuid = effect.cardGuid })
        end
        if not opts[1] then return nothingToDo(effect, color, cardName, "Nada para destruir", "Voce nao tem item que possa ser destruido.") end
        return CardEngine.openChoiceModal(color, cardName .. " — Destruir 1 item seu", opts)
    end

    KINDS.abyssPick = function(effect, color, cardName)
        cardName = plain(cardName)
        local mine = false
        for _, it in ipairs(ownItems(color)) do mine = mine or it.guid == effect.targetGuid end
        if not mine then return KINDS.abyss(effect, color, cardName) end
        if CardEngine.tryInterceptDestroy(effect.targetGuid, color, effect.itemName) then return true end -- nao foi destruido: sem ponto
        FS4.TableAPI.discardCard(getObjectFromGUID(effect.targetGuid), "TREASURE", false)
        CardEngine.onCardDestroyed(effect.targetGuid, color, effect.itemName)
        say("TRIGGER", cardName .. ": destruiu " .. effect.itemName, "Escolha de " .. label(color) .. ".", color)
        if effect.targetGuid ~= effect.cardGuid then FS4.CustomCards.addCounters(effect.cardGuid, 1, cardName, color) end
        return true
    end

    -- ------------------------------------------------------------------------
    -- DADO MARCADOR: destrua um item; se era de um jogador, ele pode roubar um da Loja
    -- ------------------------------------------------------------------------
    KINDS.markedDie = function(effect, color, cardName)
        local opts = {}
        for _, it in ipairs(FS4.ItemAsks.itemsInPlay(color)) do
            table.insert(opts, { label = "Destruir: " .. it.label, kind = "markedDieHit", targetGuid = it.guid, itemName = it.name, itemOwnerColor = it.ownerColor, slotId = it.slotId, cardGuid = effect.cardGuid })
        end
        if not opts[1] then return nothingToDo(effect, color, cardName, "Nada para destruir", "Nao ha item nao eterno em jogo.") end
        return CardEngine.openChoiceModal(color, cardName .. " — Destruir 1 item", opts)
    end

    KINDS.markedDieHit = function(effect, color, cardName)
        cardName = plain(cardName)
        local still = nil
        for _, it in ipairs(FS4.ItemAsks.itemsInPlay(color)) do if it.guid == effect.targetGuid then still = it end end
        if not still then return KINDS.markedDie(effect, color, cardName) end
        if still.ownerColor then
            CardEngine.executeEffect({ kind = "destroyCardGuid", targetGuid = still.guid, itemOwnerColor = still.ownerColor }, color, cardName)
            return KINDS.stealFromShop({}, still.ownerColor, cardName)
        end
        FS4.TableAPI.discardCard(getObjectFromGUID(still.guid), "TREASURE", false)
        say("LOJA", cardName .. ": destruiu " .. still.label, "Escolha de " .. label(color) .. ".", color)
        Wait.time(function() FS4.Shop.refillSlot(still.slotId, true) FS4.HUD.refreshAll() end, 0.6)
        return true
    end

    KINDS.stealFromShop = function(_, color, cardName)
        local opts = {}
        for i = 1, 5 do
            local card = FS4.Shop.getCardInSlot(i)
            if valid(card) and card.tag == "Card" then
                table.insert(opts, { label = "Roubar: " .. FS4.TableAPI.getCardDisplayName(card, "Tesouro"), kind = "stealFromShopPick", targetGuid = card.getGUID(), slotId = i })
            end
        end
        if not opts[1] then return true end
        table.insert(opts, 1, { label = "Nao roubar nada", kind = "nothing", onClose = true })
        return CardEngine.openChoiceModal(color, plain(cardName) .. " — Roubar item da Loja?", opts)
    end

    KINDS.stealFromShopPick = function(effect, color, cardName)
        local card = FS4.Shop.getCardInSlot(effect.slotId)
        if not valid(card) or card.getGUID() ~= effect.targetGuid then return KINDS.stealFromShop({}, color, cardName) end
        FS4.TableAPI.sendItemTo(card, color)
        say("LOJA", label(color) .. " roubou " .. FS4.TableAPI.getCardDisplayName(card, "Tesouro") .. " da Loja", plain(cardName) .. ".", color)
        Wait.time(function() FS4.Shop.refillSlot(effect.slotId, true) FS4.HUD.refreshAll() FS4.CardButtons.refreshAll() end, 0.8)
        return true
    end

    KINDS.nothing = function() return true end

    -- Vacuo: so monstro (o texto nao fala de Sala)
    KINDS.discardMonster = function(_, color, cardName)
        return CardEngine.executeEffect({ kind = "discardMonsterOrRoom", noRoom = true }, color, cardName)
    end

    -- ------------------------------------------------------------------------
    -- GLITCH: vira um item da Loja no inicio do turno, e outro no fim (ate o proximo turno do dono)
    -- A pergunta fica em itemAsks (11f_item_asks.lua)
    -- ------------------------------------------------------------------------
    local function glitchesOf(color)
        local d, list = D(), {}
        for _, c in ipairs(CardEngine.scanPlayerBoard(color)) do
            if (d.copiedItems[c.realGuid] or d.permanentCopies[c.realGuid] or c.realGuid) == GLITCH then table.insert(list, c.realGuid) end
        end
        return list
    end

    local function stopCopying(guid)
        if not D().glitchCopies[guid] then return end
        D().glitchCopies[guid] = nil
        FS4.CardButtons.refreshCardByGuid(guid)
        FS4.TreasuresExtra.syncLifeBonus()
        FS4.Combat.refreshAttackCounters()
    end

    Starter.stopCopying = stopCopying

    local function askGlitch(color)
        for _, guid in ipairs(glitchesOf(color)) do FS4.ItemAsks.askGlitch(color, guid, FS4.CardsDB[GLITCH].nome) end
    end

    -- Antes da recarga e dos efeitos de inicio de turno: a copia do turno passado acabou
    function Starter.beforeTurnStart(color)
        FS4.Treasures.beforeTurnStart(color)
        for _, guid in ipairs(glitchesOf(color)) do
            FS4.ItemAsks.dropGlitch(guid)
            stopCopying(guid)
        end
    end

    function Starter.onTurnStart(color) askGlitch(color) end

    function Starter.onTurnEnd(color)
        for _, guid in ipairs(glitchesOf(color)) do
            FS4.ItemAsks.dropGlitch(guid)
            stopCopying(guid)
            recharge(guid, color, FS4.CardsDB[GLITCH].nome)
        end
        askGlitch(color)
    end

    -- ------------------------------------------------------------------------
    -- ANIMA SOLA: a frente vira; o verso (O Renascido) pode ser atacado
    -- ------------------------------------------------------------------------
    local REBORN = { nome = "O Renascido (Anima Sola)", vida = 2, rolagem = 3, ataque = 2, loots = 2 }

    function Starter.isReborn(guid)
        if guid ~= ANIMA then return false end
        local card = getObjectFromGUID(guid)
        return valid(card) and FS4.TableAPI.isFlipped(card)
    end

    function Starter.getAttackStats(guid) return Starter.isReborn(guid) and REBORN or nil end

    local function flip(card)
        local rot = card.getRotation()
        local toBack = not FS4.TableAPI.isFlipped(card)
        card.setRotationSmooth({ 0, rot.y, toBack and 180 or 0 }, false, false)
        Wait.time(function() if valid(card) then FS4.CardButtons.refreshCard(card, nil) FS4.HUD.refreshAll() end end, 0.8)
        return toBack
    end

    local function flipAnima(color)
        if flip(getObjectFromGUID(ANIMA)) then
            say("TRIGGER", "Anima Sola virou: O Renascido", "Agora pode ser atacado (clique direito): vida 2, dado 3+, ataque 2, recompensa 2 loot.", color)
        else
            FS4.TableAPI.drawLootToPlayer(color, 1)
            say("LOOT", "Anima Sola voltou: +1 Loot (" .. label(color) .. ")", "Este lado foi virado para cima.", color)
        end
    end

    KINDS.animaSola = function(effect, color, cardName)
        if effect.cardGuid ~= ANIMA then
            say("TRIGGER", cardName .. " nao vira", "Esta copia nao tem verso de O Renascido.", color)
            return true
        end
        flipAnima(color)
        return true
    end

    -- Item atacado chegou a 0 de vida (Combat). true = ja foi resolvido aqui
    function Starter.onDefeated(fight, owner)
        if not Starter.isReborn(fight.itemGuid) then return false end
        local d = D()
        d.itemDamage[fight.itemGuid] = nil
        FS4.TableAPI.drawLootToPlayer(fight.attackerColor, REBORN.loots)
        d.attacksRemaining = (d.attacksRemaining or 0) + 1
        say("MORTE", "O Renascido foi derrotado!", label(fight.attackerColor) .. " ganha 2 loot e pode atacar mais uma vez neste turno.", fight.attackerColor)
        flipAnima(owner)
        FS4.HUD.refreshAll()
        return true
    end

    -- ------------------------------------------------------------------------
    -- LIVRO DA VIRTUDE
    -- ------------------------------------------------------------------------
    function Starter.onCombatDamageDealt(color)
        local has, card = CardEngine.hasBoardGuid(color, BOOK)
        if not has then return end
        CardEngine.runEffectDef({ mode = "rollTable", rollTable = {
            { min = 1, max = 4, kind = "nothing" },
            { min = 5, max = 6, kind = "dealDamage", amount = 1, target = "chooseMonsterOrPlayer", desc = card.name }
        } }, color, card.name)
    end

    KINDS.bookShare = function(_, color, cardName)
        local others = FS4.Combat.playersAfter(color)
        if #others < 2 then return KINDS.bookShareLoot({ casterColor = color }, others[1] or color, cardName) end
        return CardEngine.openTargetPicker(color, cardName .. " — Quem ganha 1 loot com voce?", { kind = "bookShareLoot", mustChoose = true }, "chooseOtherPlayer")
    end

    KINDS.bookShareLoot = function(effect, color, cardName)
        FS4.TableAPI.drawLootToPlayer(effect.casterColor, 1)
        if color ~= effect.casterColor then FS4.TableAPI.drawLootToPlayer(color, 1) end
        say("LOOT", plain(cardName) .. ": +1 Loot para " .. label(effect.casterColor) .. (color ~= effect.casterColor and " e " .. label(color) or ""), "Matou um monstro.", effect.casterColor)
        return true
    end

    -- ------------------------------------------------------------------------
    -- GELLO: cura o monstro atacado e fere outro com o tanto que curou
    -- ------------------------------------------------------------------------
    KINDS.gello = function(effect, color, cardName)
        local c = FS4.Combat.getCurrent()
        if not FS4.Combat.isActive() or not c.slotId then
            return nothingToDo(effect, color, cardName, "Nenhum monstro sendo atacado", cardName .. " so vale durante um ataque a um monstro.")
        end
        local slot = c.slotId
        local before = tonumber(FS4.Combat.getMonsterInfo(slot).vida) or 0
        FS4.Combat.healMonster(slot, 99, cardName)
        local healed = (tonumber(FS4.Combat.getMonsterInfo(slot).vida) or 0) - before
        if color ~= D().activeColor then
            FS4.Combat.endCombat("Cancelado por " .. cardName, true)
            FS4.Stack.fizzleCombatRolls("Ataque cancelado por " .. cardName)
            D().attacksRemaining = (D().attacksRemaining or 0) + 1
            say("MONSTRO", cardName .. ": ataque cancelado (+1 ataque)", label(D().activeColor) .. " pode atacar mais uma vez neste turno.", color)
        end
        local other = false
        for i = 1, 5 do other = other or (i ~= slot and FS4.Combat.classifyMonsterSlot(i) == "MONSTRO") end
        if healed <= 0 or not other then
            say("TRIGGER", cardName .. ": nenhum dano", healed <= 0 and "O monstro ja estava com a vida cheia." or "Nao ha outro monstro.", color)
            return true
        end
        return CardEngine.openTargetPicker(color, cardName .. " — " .. healed .. " de dano em outro monstro", { kind = "damageMonster", amount = healed, excludeSlotId = slot }, "chooseMonster")
    end

    -- ------------------------------------------------------------------------
    -- IBS e PESO MORTO: cancelar o que esta na Pilha
    -- ------------------------------------------------------------------------
    local function ownAttack(color)
        local c = FS4.Combat.getCurrent()
        return FS4.Combat.isActive() and c.attackerColor == color and c.slotId ~= nil
    end

    function Starter.refuseCancelAttack(ctx)
        return not ownAttack(ctx.ownerColor) and "So cancela o seu ataque a um monstro." or nil
    end

    KINDS.cancelOwnAttack = function(_, color, cardName)
        if not ownAttack(color) then return true end
        FS4.Combat.endCombat("Cancelado por " .. cardName, true)
        FS4.Stack.fizzleCombatRolls("Ataque cancelado por " .. cardName)
        say("MONSTRO", cardName .. ": ataque cancelado", label(color) .. " cancelou o proprio ataque.", color)
        return true
    end

    local function isCharacter(guid)
        local db = FS4.CardsDB[guid]
        return db ~= nil and db.tipo == "PERSONAGEM"
    end

    -- Habilidade disparada (nao ativada nem paga) de um monstro ou item nao eterno?
    local triggeredByName = nil
    local function isTriggered(item)
        if item.monsterRoll then return true end
        local card = item.cardGuid and getObjectFromGUID(item.cardGuid)
        if item.type == "TRIGGER" then return valid(card) and not FS4.Combat.isEternal(card) end
        if item.rollSource ~= "CARD_ROLL" then return false end
        if not triggeredByName then
            triggeredByName = {}
            for guid, db in pairs(FS4.CardsDB) do
                if db.tipo == "MONSTRO" or db.tipo == "TESOURO" or db.subtipo == "TRINKET" then
                    local byHand = db.subtipo == "ATIVO" or db.subtipo == "PAGO"
                    for _, ef in ipairs(db.efeitos or {}) do byHand = byHand or ef.trigger == "onActivate" end
                    if not byHand then triggeredByName[db.nome] = true end
                end
            end
        end
        return triggeredByName[tostring(item.cardName)] == true
    end

    -- item (NAO!): <ativar> ou <pagar> de um item. mine (Eu nao posso acreditar...): o mesmo, ou loot, de quem
    -- mira item ou rolagem do dono. O alvo so e escolhido quando o efeito resolve, entao vale o que o texto da
    -- carta diz mirar, e o dono precisa ter um item (ou uma rolagem na Pilha) que possa ser o alvo
    local function isItemAbility(it)
        local kind = it.effect and it.effect.kind
        if kind ~= "resolvePaidAbility" and kind ~= "resolveCardActivation" then return false end
        local db = FS4.CardsDB[it.effect.ruleGuid or CardEngine.ruleGuid(it.effect.cardGuid)]
        return not db or (db.tipo ~= "PERSONAGEM" and db.tipo ~= "SALA" and db.tipo ~= "MALDICAO")
    end
    local function mayTarget(it, color)
        if it.type ~= "LOOT" and not isItemAbility(it) then return false end
        local guid = it.effect and (it.effect.ruleGuid or it.effect.cardGuid) or it.cardGuid
        local text = string.lower(FS4.CardsDB[guid] and FS4.CardsDB[guid].descricao or "")
        if text:find("item", 1, true) or text:find("itens", 1, true) then
            for _, e in ipairs(CardEngine.scanPlayerBoard(color)) do
                local db = FS4.CardsDB[e.guid]
                if db and (db.tipo == "TESOURO" or db.tipo == "ITEM_INICIAL" or db.subtipo == "TRINKET") then return true end
            end
        end
        if text:find("rolagem", 1, true) or text:find("jogada de", 1, true) or text:find("jogada do", 1, true) or text:find("resultado", 1, true) or text:find("um dado", 1, true) then
            for _, r in ipairs(FS4.Stack.getItems()) do if r.type == "ROLAGEM" and r.ownerColor == color then return true end end
        end
        return false
    end

    local function cancelable(what, color)
        local list, items = {}, FS4.Stack.getItems()
        for i = #items, 1, -1 do
            local it = items[i]
            local kind = it.effect and it.effect.kind
            if what == "trigger" and isTriggered(it)
               or what == "item" and isItemAbility(it)
               or what == "mine" and mayTarget(it, color)
               or what == "loot" and it.type == "LOOT"
               or what == "ability" and (it.type == "LOOT" or kind == "resolvePaidAbility" or (kind == "resolveCardActivation" and not isCharacter(it.effect.cardGuid))) then
                table.insert(list, it)
            end
        end
        return list
    end

    function Starter.refuseCancelAbility()
        return not cancelable("ability")[1] and "Nao ha habilidade de item nem loot na Pilha para cancelar." or nil
    end

    KINDS.cancelOnStack = function(effect, color, cardName)
        local list, opts = cancelable(effect.what, color), {}
        for _, it in ipairs(list) do table.insert(opts, { label = "Cancelar: " .. FS4.Stack.formatItemLabel(it), kind = "cancelStackItem", stackId = it.id }) end
        if not opts[1] then
            return nothingToDo(effect, color, cardName, "Nada para cancelar", effect.what == "trigger" and "Nao ha habilidade de resposta de monstro ou item nao eterno na Pilha."
                or effect.what == "loot" and "Nao ha loot na Pilha para cancelar." or effect.what == "item" and "Nao ha habilidade de item na Pilha para cancelar."
                or effect.what == "mine" and "Nada na Pilha pode ter como alvo um item ou uma rolagem sua." or "A habilidade ja saiu da Pilha.")
        end
        if #opts == 1 then return KINDS.cancelStackItem(opts[1], color, cardName) end
        return CardEngine.openChoiceModal(color, cardName .. " — O que cancelar?", opts)
    end

    KINDS.cancelTriggered = function(effect, color, cardName)
        return KINDS.cancelOnStack({ what = "trigger", cardGuid = effect.cardGuid }, color, cardName)
    end

    local function findStackItem(id)
        for _, it in ipairs(FS4.Stack.getItems()) do if it.id == id then return it end end
        return nil
    end

    KINDS.cancelStackItem = function(effect, color, cardName)
        local it = findStackItem(effect.stackId)
        if not it then
            FS4.Notifier.warnPlayer(color, "Ja saiu da Pilha", plain(cardName) .. ": o efeito escolhido ja foi resolvido.")
            return false
        end
        FS4.Stack.cancelTop(color, it)
        -- A habilidade era "previna este dano": sem ela, o dano acontece
        local mr = it.monsterRoll
        if mr and mr.kind == "preventOn1" then FS4.Combat.onMonsterAbilityRoll(mr, 6) end
        FS4.GroupFights.sync()
        return true
    end

    -- ------------------------------------------------------------------------
    -- ROLAGEM CLASSICA: a escolha dos dados fica na propria rolagem (11d_group_fights.lua)
    -- ------------------------------------------------------------------------
    KINDS.classicRoll = function(effect, color, cardName)
        local opts, items = {}, FS4.Stack.getItems()
        for i = #items, 1, -1 do
            if items[i].type == "ROLAGEM" then table.insert(opts, { label = FS4.Stack.formatItemLabel(items[i]), kind = "classicRollPick", stackId = items[i].id, cardGuid = effect.cardGuid }) end
        end
        if not opts[1] then return nothingToDo(effect, color, cardName, "Sem rolagem na Pilha", cardName .. " precisa de uma rolagem esperando na Pilha.") end
        if #opts == 1 then return KINDS.classicRollPick(opts[1], color, cardName) end
        return CardEngine.openChoiceModal(color, cardName .. " — Qual rolagem?", opts)
    end

    KINDS.classicRollPick = function(effect, color, cardName)
        local it = findStackItem(effect.stackId)
        if not it then return KINDS.classicRoll(effect, color, plain(cardName)) end
        FS4.GroupFights.classicReroll(it, plain(cardName))
        return true
    end

    -- O Osso: so gasta o ponto se houver rolagem
    function Starter.refuseWithoutRoll()
        return not FS4.Stack.findRoll() and "Nao ha rolagem de dado na Pilha." or nil
    end

    function Starter.refuseBlockedSoul(ctx)
        return FS4.BonusSouls.isSoulBlocked(ctx.ownerColor) and label(ctx.ownerColor) .. " nao pode ganhar almas agora." or nil
    end

    -- ------------------------------------------------------------------------
    -- A MALDICAO: topo de um baralho para o descarte; topo de um descarte para o baralho
    -- ------------------------------------------------------------------------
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
        local opts = deckOptions("millDeckPick", "Descartar o topo de: ", FS4.TableAPI.getDeckObject)
        if not opts[1] then return true end
        return CardEngine.openChoiceModal(color, cardName .. " — Inicio do turno", opts)
    end

    KINDS.millDeckPick = function(effect, color, cardName)
        local key = effect.deckKey
        local pos = FS4.Config.DECKS[key].discardPos
        FS4.TableAPI.drawTopToPosition(key, { x = pos.x, y = pos.y + 3, z = pos.z }, { 0, 180, 0 }, function(card)
            if not valid(card) then return end
            say("TRIGGER", plain(cardName) .. ": " .. FS4.TableAPI.getCardDisplayName(card, "carta") .. " foi para o descarte", "Topo do baralho de " .. FS4.Config.DECKS[key].nome .. ".", color)
            FS4.TableAPI.discardCard(card, key, true)
        end)
        return true
    end

    KINDS.raiseDiscard = function(effect, color, cardName)
        local opts = deckOptions("raiseDiscardPick", "Descarte de ", FS4.TableAPI.getDiscardObject, effect.cardGuid)
        if not opts[1] then return nothingToDo(effect, color, cardName, "Descartes vazios", "Nao ha carta em nenhum descarte.") end
        return CardEngine.openChoiceModal(color, cardName .. " — Topo do descarte volta ao baralho", opts)
    end

    KINDS.raiseDiscardPick = function(effect, color, cardName)
        local key = effect.deckKey
        local pile = FS4.TableAPI.getDiscardObject(key)
        if not valid(pile) then return KINDS.raiseDiscard(effect, color, plain(cardName)) end
        FS4.DeckLook.whenFree(key, function()
            local function put(card)
                if not valid(card) then return end
                FS4.TableAPI.putInDeck(card, key, false)
                say("TRIGGER", plain(cardName) .. ": topo do descarte voltou ao baralho", "Baralho de " .. FS4.Config.DECKS[key].nome .. ".", color)
            end
            if pile.tag ~= "Deck" then return put(pile) end
            local pos = pile.getPosition()
            pile.takeObject({ position = { pos.x, pos.y + 3, pos.z }, smooth = false, callback_function = put })
        end)
        return true
    end

    -- ------------------------------------------------------------------------
    -- MORTE: Vire e Almas Ligadas
    -- ------------------------------------------------------------------------
    KINDS.vireDeath = function(_, color, cardName)
        local char = characterOf(color)
        if char and char.getGUID() == ENIGMA then
            local toBack = flip(char)
            say("TRIGGER", cardName .. ": " .. label(color) .. " virou o personagem", toBack and "AMGINE O: vida 1, ataque 2." or "O Enigma: vida 2, ataque 1.", color)
            Wait.time(function() FS4.TreasuresExtra.syncLifeBonus() FS4.Combat.refreshAttackCounters() end, 0.8)
        else
            say("TRIGGER", cardName .. ": o personagem nao tem verso", "Carta sem verso nao vira (livro de regras). O resto do efeito acontece.", color)
        end
        CardEngine.executeEffect({ kind = "discardHandAndDraw", amount = 3 }, color, cardName)
        -- A pena de morte vem depois: escolhe entre as cartas novas
        Wait.time(function() FS4.Combat.refreshDeathLoots(color) end, 1.6)
        return true
    end

    KINDS.linkedSouls = function(_, color, cardName)
        local alive = {}
        for _, c in ipairs(FS4.Combat.playersAfter(color)) do if FS4.TableAPI.getLife(c) > 0 then table.insert(alive, c) end end
        if not alive[1] then return true end
        return CardEngine.openTargetPicker(color, cardName .. " — Quem morre junto?", { kind = "killPlayer", onlyColors = alive, mustChoose = true }, "chooseOtherPlayer")
    end

    -- Manto Sagrado: o texto nao diz "neste turno", entao a protecao espera a morte
    KINDS.mantleProtect = function(_, color, cardName)
        D().mantleProtect[color] = cardName
        say("TRIGGER", cardName .. ": a proxima morte de " .. label(color) .. " sera evitada", "Se for a vez de " .. label(color) .. ", tambem cancela a Pilha e encerra o turno.", color)
        return true
    end

    -- ------------------------------------------------------------------------
    -- O PERDIDO e CAIN
    -- ------------------------------------------------------------------------
    KINDS.rechargeCharacter = function(_, color, cardName)
        local opts, onlyMine = {}, true
        for _, c in ipairs(FS4.GroupFights.turnOrderFrom(color)) do
            local char = characterOf(c)
            if char and FS4.CardButtons.isCardTapped(char, c) then
                onlyMine = onlyMine and c == color
                table.insert(opts, { label = "Recarregar " .. FS4.TableAPI.getCardDisplayName(char, "Personagem") .. " (" .. FS4.Config.getColorName(c) .. ")", kind = "rechargeCardGuid", targetGuid = char.getGUID(), itemOwnerColor = c })
            end
        end
        if not opts[1] then return true end
        if onlyMine then return CardEngine.executeEffect(opts[1], color, cardName) end
        table.insert(opts, 1, { label = "Nenhum", kind = "nothing", onClose = true })
        return CardEngine.openChoiceModal(color, cardName .. " — Recarregar 1 personagem?", opts)
    end

    -- "Quando o jogo comecar, voce vai primeiro": a ordem da mesa e a mesma, comecando por Cain
    function Starter.startingOrder(seated)
        for i, c in ipairs(seated) do
            local char = characterOf(c)
            if char and char.getGUID() == CAIN then
                local order = {}
                for k = 0, #seated - 1 do table.insert(order, seated[(i - 1 + k) % #seated + 1]) end
                return order
            end
        end
        return seated
    end

    -- 1x por segundo (TreasuresExtra.watchBoard)
    function Starter.watch()
        watchSetAttacks()
        FS4.Loots.watchGold()
        FS4.Treasures.watch()
        -- A copia do Glitch (Massa de Modelar) deixou de ser Glitch
        local d, gone = D(), {}
        for guid in pairs(d.glitchCopies) do
            if (d.copiedItems[guid] or d.permanentCopies[guid] or guid) ~= GLITCH and not FS4.Treasures.keepsCopy(guid) then table.insert(gone, guid) end
        end
        for _, guid in ipairs(gone) do stopCopying(guid) end
    end

    FS4.StarterItems = Starter
end
