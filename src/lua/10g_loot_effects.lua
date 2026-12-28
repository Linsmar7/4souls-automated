-- ============================================================================
-- 10g_loot_effects.lua — Loots que precisam de regra propria (etapa 8b): Perthro, Runa Negra,
-- Carta "?", Carta do papai, Chave, Contato de emergencia, Hagalaz, Ehwaz, Julgamento, O Diabo,
-- Marcador magico, Acessorio de ouro, Alma Perdida, O Magico, Fragmento de dado...
--
-- Um kind registrado aqui vale no lugar do antigo que ainda esteja em CardEngine.executeEffect.
-- O que dura ate o fim do turno fica em FS4.State.data (vai no save).
-- ============================================================================

FS4 = FS4 or {}

do
    local Loots = {}
    local CardEngine = FS4.CardEngine
    local KINDS = CardEngine.KINDS

    local function D() return FS4.State.data end
    local function label(color) return FS4.Config.getPlayerLabel(color) end
    local function valid(obj) return FS4.TableAPI.isValid(obj) end
    local function plain(name) return (tostring(name):gsub(" — .*$", "")) end
    local function nameOf(card, other) return FS4.TableAPI.getCardDisplayName(card, other or "Carta") end
    local function isAlive(color) return FS4.TableAPI.getLife(color) > 0 end

    local function say(category, title, reason, color)
        FS4.Notifier.notify({ category = category, title = title, reason = "Motivo: " .. reason, color = color })
    end

    -- ------------------------------------------------------------------------
    -- PILHA: cancelar e mudar rolagens
    -- ------------------------------------------------------------------------
    -- Feijao Branco: so habilidade ativada ou comprada de item, ou loot sendo jogado
    KINDS.cancelItemOrLoot = function(_, color, cardName) return KINDS.cancelOnStack({ what = "ability" }, color, cardName) end
    KINDS.cancelLoot = function(_, color, cardName) return KINDS.cancelOnStack({ what = "loot" }, color, cardName) end

    local function stackItem(id)
        for _, it in ipairs(FS4.Stack.getItems()) do if it.id == id then return it end end
        return nil
    end

    -- Uma rolagem da Pilha: com varias, o jogador escolhe. kind = o que fazer com ela
    local function pickRoll(kind, color, cardName)
        local opts, items = {}, FS4.Stack.getItems()
        for i = #items, 1, -1 do
            if items[i].type == "ROLAGEM" then table.insert(opts, { label = FS4.Stack.formatItemLabel(items[i]), kind = kind, stackId = items[i].id }) end
        end
        if not opts[1] then
            FS4.Notifier.warnPlayer(color, "Sem rolagem na Pilha", plain(cardName) .. " precisa de uma rolagem esperando na Pilha.")
            return true
        end
        if #opts == 1 then return KINDS[kind](opts[1], color, cardName) end
        return CardEngine.openChoiceModal(color, plain(cardName) .. " — Qual rolagem?", opts)
    end

    -- Fragmento de dado, O D6
    KINDS.rerollNextOnStack = function(_, color, cardName) return pickRoll("rerollRollId", color, cardName) end
    KINDS.rerollRollId = function(effect, color, cardName)
        local it = stackItem(effect.stackId)
        if not it then return pickRoll("rerollRollId", color, cardName) end -- resolveu com a janela aberta
        FS4.Stack.rerollTop(color, it)
        return true
    end

    -- I. O Magico
    KINDS.magicianSetRoll = function(_, color, cardName) return pickRoll("magicianNumber", color, cardName) end
    KINDS.magicianNumber = function(effect, color, cardName)
        local opts = {}
        for n = 1, 6 do table.insert(opts, { label = "Mudar o resultado para " .. n, kind = "magicianApplyNum", amount = n, stackId = effect.stackId }) end
        return CardEngine.openChoiceModal(color, plain(cardName) .. " — Novo resultado", opts)
    end
    KINDS.magicianApplyNum = function(effect, color, cardName)
        -- Libra e Divindade ja trazem o numero
        if not effect.stackId then return pickRoll("magicianApplyTo" .. effect.amount, color, cardName) end
        local it = stackItem(effect.stackId)
        if not it then return pickRoll("magicianNumber", color, cardName) end
        FS4.Stack.setRollResult(it, effect.amount)
        say("PILHA", plain(cardName) .. ": rolagem mudada para " .. tostring(effect.amount), "Escolha de " .. label(color) .. ".", color)
        FS4.HUD.refreshStack()
        return true
    end

    for n = 1, 6 do
        KINDS["magicianApplyTo" .. n] = function(effect, color, cardName) return KINDS.magicianApplyNum({ stackId = effect.stackId, amount = n }, color, cardName) end
    end

    -- 0. O Tolo: um ataque obrigatorio nao impede, porque nao e o jogador que passa a vez
    KINDS.foolEndTurn = function(_, color, cardName)
        return CardEngine.executeEffect({ kind = "theFoolEndTurn", force = true }, color, cardName)
    end

    -- ------------------------------------------------------------------------
    -- MOEDAS E MAO
    -- ------------------------------------------------------------------------
    -- Dois de espadas: X = mao do escolhido, e quem compra e quem jogou
    KINDS.lootLikeHand = function(effect, target, cardName)
        local caster, n = effect.casterColor or target, FS4.TableAPI.getHandCount(target)
        if n > 0 then FS4.TableAPI.drawLootToPlayer(caster, n) end
        say("LOOT", cardName .. ": +" .. n .. " Loot (" .. label(caster) .. ")", label(target) .. " tem " .. n .. " carta(s) na mao.", caster)
        return true
    end

    -- Costela do greed: habilidades nao fazem descartar loot nem perder dinheiro
    local function isShielded(color, cardName, what)
        local has, card = CardEngine.hasBoardEffect(color, "greedProtection")
        if has then say("TRIGGER", card.name .. " protegeu " .. label(color), "Habilidades nao fazem " .. label(color) .. " " .. what .. " (" .. tostring(cardName) .. ").", color) end
        return has
    end
    Loots.isShielded = isShielded

    -- Descarta a mao toda; devolve quantas cartas sairam
    local function dropHand(color, cardName)
        local hand = FS4.Combat.getHandLootCards(color)
        if hand[1] and isShielded(color, cardName, "descartar loot") then return 0 end
        for _, h in ipairs(hand) do
            local card = getObjectFromGUID(h.guid)
            if valid(card) then FS4.TableAPI.discardCard(card, "LOOT", true) end
        end
        return #hand
    end

    KINDS.discardHandAndDraw = function(effect, color, cardName)
        local gone, n = dropHand(color, cardName), tonumber(effect.amount) or 3
        Wait.time(function() FS4.TableAPI.drawLootToPlayer(color, n) end, 0.35)
        say("LOOT", cardName .. ": descartou " .. gone .. " e +" .. n .. " Loot (" .. label(color) .. ")", "Descarta a mao, depois compra.", color)
        return true
    end

    KINDS.discardHandAndDrawSame = function(_, color, cardName)
        local gone = dropHand(color, cardName)
        if gone > 0 then Wait.time(function() FS4.TableAPI.drawLootToPlayer(color, gone) end, 0.35) end
        say("LOOT", cardName .. ": trocou " .. gone .. " carta(s) da mao", label(color) .. " descartou " .. gone .. " e comprou " .. gone .. ".", color)
        return true
    end

    KINDS.discardAllHand = function(_, color, cardName)
        local gone = dropHand(color, cardName)
        say("LOOT", cardName .. ": " .. label(color) .. " descartou a mao (" .. gone .. ")", "Efeito de " .. cardName .. ".", color)
        return true
    end

    -- Moeda grudada, 1 a 3: a carta ja foi para o descarte ao resolver; daqui vai para a mao do vizinho
    KINDS.giveCardToLeftPlayer = function(effect, color, cardName)
        local left = FS4.Combat.playersAfter(color)[1] or color
        FS4.TableAPI.withCard(effect.sourceCardGuid, "LOOT", function(card) card.deal(1, left) end)
        say("LOOT", cardName .. " foi para a mao de " .. label(left), "O jogador a esquerda recebe a carta.", left)
        return true
    end

    -- Pilulas: devolver ao topo do baralho uma carta da mao
    KINDS.putHandCardTopLoot = function(effect, color, cardName)
        local left, inHand = tonumber(effect.remainingPutBack) or 1, false
        for _, h in ipairs(FS4.Combat.getHandLootCards(color)) do inHand = inHand or h.guid == effect.targetGuid end
        if not inHand then return CardEngine.executeEffect({ kind = "promptPutHandTopLoot", amount = left }, color, cardName) end
        FS4.DeckLook.whenFree("LOOT", function()
            local card = getObjectFromGUID(effect.targetGuid)
            if not valid(card) then return end
            FS4.TableAPI.putInDeck(card, "LOOT", false)
            say("LOOT", label(color) .. " devolveu 1 carta ao topo de Loot", plain(cardName) .. ".", color)
            if left > 1 then
                Wait.time(function() CardEngine.executeEffect({ kind = "promptPutHandTopLoot", amount = left - 1 }, color, cardName) end, 0.6)
            end
        end)
        return true
    end

    -- ------------------------------------------------------------------------
    -- VIDA E ATAQUE
    -- ------------------------------------------------------------------------
    -- Coracao negro: previne o proximo 1 de dano, e a marca vale ate o fim do turno
    KINDS.blackHeartProtect = function(effect, color, cardName)
        local caster = effect.casterColor or color
        CardEngine.executeEffect({ kind = "preventDamage", amount = 1 }, color, cardName)
        D().blackHeartMark[color] = caster
        say("LOOT", cardName .. ": " .. label(color) .. " esta marcado", "Se morrer neste turno, os outros (menos " .. label(caster) .. ") sofrem 2 de dano.", color)
        return true
    end

    -- XI. Forca: o ataque a mais e do escolhido. Fora da vez dele, nao ha como usar
    KINDS.strengthBuff = function(_, color, cardName)
        local d = D()
        CardEngine.executeEffect({ kind = "tempAttackBonus", amount = 1 }, color, cardName)
        if color ~= d.activeColor then
            FS4.Notifier.warnPlayer(color, cardName, "O ataque a mais so serviria na sua vez: voce ganhou apenas +1 de ataque.")
        else
            d.attacksMax, d.attacksRemaining = (d.attacksMax or 1) + 1, (d.attacksRemaining or 0) + 1
            say("TRIGGER", cardName .. ": +1 ataque neste turno (" .. label(color) .. ")", "Pode atacar mais uma vez.", color)
        end
        FS4.HUD.refreshAll()
        return true
    end

    -- Tenia: o dono TEM de escolher um jogador vivo
    function Loots.tapeworm(color, cardName, amount)
        local alive = {}
        for _, c in ipairs(FS4.Combat.playersAfter(color)) do if isAlive(c) then table.insert(alive, c) end end
        if not alive[1] then return end
        CardEngine.openTargetPicker(color, cardName .. " (Errou Ataque)", { kind = "dealDamage", amount = amount, onlyColors = alive, mustChoose = true }, "chooseOtherPlayer")
    end

    -- ------------------------------------------------------------------------
    -- ESPACOS DE MONSTRO
    -- ------------------------------------------------------------------------
    local function openSlots() return math.min(5, math.max(1, tonumber(D().monsterSlotsCount) or FS4.Config.DEFAULT_MONSTER_SLOTS)) end
    local function isAttacked(slotId) return FS4.Combat.isActive() and FS4.Combat.getCurrent().slotId == slotId end
    local function freeSlots()
        local list = {}
        for i = 1, openSlots() do if not isAttacked(i) then table.insert(list, i) end end
        return list
    end
    local function slotLabel(i)
        local kind, _, name = FS4.Combat.classifyMonsterSlot(i)
        return "Espaco " .. i .. (kind == "VAZIO" and " (vazio)" or ": cobrir " .. tostring(name))
    end
    local function refreshSlots() Wait.time(function() FS4.BoardButtons.refreshMonsterAttackButtons() end, 0.6) end

    -- Chave, O D10: a carta do topo vai para um espaco a escolha
    KINDS.placeTopMonsterNonCombat = function(_, color, cardName)
        local opts = {}
        for _, i in ipairs(freeSlots()) do table.insert(opts, { label = slotLabel(i), kind = "placeTopMonsterAt", slotId = i }) end
        if not opts[1] then
            FS4.Notifier.warnPlayer(color, cardName, "Todos os espacos de monstro estao sendo atacados.")
            return true
        end
        if #opts == 1 then return KINDS.placeTopMonsterAt(opts[1], color, cardName) end
        return CardEngine.openChoiceModal(color, plain(cardName) .. " — Em qual espaco?", opts)
    end

    KINDS.placeTopMonsterAt = function(effect, color, cardName)
        if isAttacked(effect.slotId) then return KINDS.placeTopMonsterNonCombat({}, color, cardName) end
        FS4.TableAPI.drawTopToPosition("MONSTER", FS4.Config.MONSTER_SLOTS[effect.slotId].pos, { 0, 180, 0 }, function(card)
            if not valid(card) then return end
            say("MONSTRO", plain(cardName) .. ": " .. nameOf(card, "Monstro") .. " no espaco " .. effect.slotId, "Topo do baralho de monstros, sem ataque.", color)
            refreshSlots()
        end)
        return true
    end

    -- Hagalaz, Controle Quebrado, Aranha Robo, Vacuo. noRoom = so monstro; onlyMonster = sem evento nem
    -- maldicao que estejam no espaco; optional = "pode"
    KINDS.discardMonsterOrRoom = function(effect, color, cardName)
        cardName = plain(cardName)
        local opts, fight = {}, FS4.Combat.isActive() and FS4.Combat.getCurrent() or {}
        local room = D().roomsEnabled and FS4.Rooms.getActiveRoomGuid() or nil
        local function add(text, e)
            e.label, e.kind, e.noRoom, e.onlyMonster, e.optional = text, "discardSlotCard", effect.noRoom, effect.onlyMonster, effect.optional
            table.insert(opts, e)
        end
        if room and not effect.noRoom and fight.itemGuid ~= room then add("Descartar Sala Ativa", { slotKind = "ROOM", targetGuid = room }) end
        for i = 1, 5 do
            local kind, info, name = FS4.Combat.classifyMonsterSlot(i)
            if (kind == "MONSTRO" or kind ~= "VAZIO" and not effect.onlyMonster) and not isAttacked(i) then
                add("Descartar: " .. tostring(name), { slotKind = "MONSTER", slotId = i, targetGuid = info.guid })
            end
        end
        if not opts[1] then return true end
        if effect.optional then table.insert(opts, { label = "Nao descartar nada", kind = "nothing", onClose = true }) end
        return CardEngine.openChoiceModal(color, cardName .. " — Descartar Carta", opts)
    end

    -- Entrega a carta de cima do espaco. Um monstro que cobre outro forma um monte com ele no TTS, e a carta
    -- de dentro do monte nao existe para getObjectFromGUID. false = a carta de cima ja nao e guid
    function Loots.withSlotCard(slotId, guid, callback)
        local slot = FS4.Config.MONSTER_SLOTS[slotId]
        local top = slot and FS4.TableAPI.getTopCardAt(slot.pos, FS4.Config.SLOT_RADIUS) or nil
        if not valid(top) then return false end
        if top.tag ~= "Deck" then
            if guid and top.getGUID() ~= guid then return false end
            callback(top)
            return true
        end
        local info = FS4.Combat.getMonsterInfo(slotId)
        guid = guid or (info and info.guid)
        if not info or info.guid ~= guid then return false end
        local p = top.getPosition()
        top.takeObject({ guid = guid, position = { p.x, p.y + 2, p.z }, smooth = false, callback_function = function(card)
            if valid(card) then callback(card) end
        end })
        return true
    end

    KINDS.discardSlotCard = function(effect, color, cardName)
        cardName = plain(cardName)
        local fight = FS4.Combat.isActive() and FS4.Combat.getCurrent() or {}
        local function again() return KINDS.discardMonsterOrRoom(effect, color, cardName) end
        if effect.slotKind == "ROOM" then
            local room = FS4.Rooms.getActiveRoomGuid()
            if effect.targetGuid and (room ~= effect.targetGuid or fight.itemGuid == room) then return again() end
            FS4.Rooms.swapRoom(color, "Motivo: " .. cardName .. " descartou a Sala ativa.")
            return true
        end
        -- O monstro saiu ou foi atacado com a janela aberta: escolhe de novo
        if isAttacked(effect.slotId) or not Loots.withSlotCard(effect.slotId, effect.targetGuid, function(card)
            say("MONSTRO", cardName .. ": descartou " .. nameOf(card, "Monstro"), label(color) .. " descartou a carta do espaco " .. effect.slotId .. ".", color)
            FS4.TableAPI.discardCard(card, "MONSTER", false)
        end) then return again() end
        Wait.time(function() FS4.Combat.refillSlot(effect.slotId) end, 0.7)
        return true
    end

    -- Ehwaz: so monstros (evento e maldicao parados no espaco nao sao monstros)
    KINDS.ehwazReplaceMonsters = function(_, color, cardName)
        local n = 0
        for i = 1, 5 do
            local kind = FS4.Combat.classifyMonsterSlot(i)
            if kind == "MONSTRO" and not isAttacked(i) then
                local slot = FS4.Config.MONSTER_SLOTS[i]
                FS4.TableAPI.discardCard(FS4.TableAPI.getTopCardAt(slot.pos, FS4.Config.SLOT_RADIUS), "MONSTER", false)
                n = n + 1
                Wait.time(function() FS4.TableAPI.drawTopToPosition("MONSTER", slot.pos, { 0, 180, 0 }, refreshSlots) end, 0.7 + n * 0.25)
            end
        end
        say("MONSTRO", cardName .. ": " .. n .. " monstro(s) trocados", "Todos os que nao estao sendo atacados.", color)
        return true
    end

    KINDS.emergencyContact = function(_, color, cardName)
        local c = FS4.Combat.isActive() and FS4.Combat.getCurrent() or nil
        if not c or c.targetColor or c.itemGuid then
            FS4.Notifier.warnPlayer(color, cardName, "Nao ha ataque a um monstro para cancelar.")
            return true
        end
        local slot, name = FS4.Config.MONSTER_SLOTS[c.slotId], tostring(c.monsterName)
        FS4.Combat.endCombat("Cancelado por " .. cardName, true)
        FS4.Stack.fizzleCombatRolls(cardName .. " cancelou o ataque")
        local card = slot and FS4.TableAPI.getTopCardAt(slot.pos, FS4.Config.SLOT_RADIUS) or nil
        if valid(card) then
            local guid = card.getGUID()
            FS4.DeckLook.whenFree("MONSTER", function()
                local still = getObjectFromGUID(guid)
                if not valid(still) then return end
                FS4.TableAPI.putInDeck(still, "MONSTER", true)
                Wait.time(function() FS4.Combat.refillSlot(c.slotId) end, 0.8)
            end)
        end
        say("MONSTRO", cardName .. ": ataque cancelado, " .. name .. " foi para o fundo", "Fundo do baralho de monstros.", color)
        return true
    end

    -- ------------------------------------------------------------------------
    -- CARTA DO PAPAI: ate 3 monstros do descarte, um de cada vez, cada um em um espaco a escolha
    -- ------------------------------------------------------------------------
    local function deadMonsters()
        local pile, list = FS4.TableAPI.getDiscardObject("MONSTER"), {}
        if not valid(pile) then return list end
        local cards = pile.tag == "Deck" and pile.getObjects() or { { guid = pile.getGUID(), name = pile.getName() } }
        for _, info in ipairs(cards) do
            local db = FS4.CardsDB[info.guid]
            if db and db.tipo == "MONSTRO" then table.insert(list, { guid = info.guid, name = db.nome }) end
        end
        return list
    end

    Loots.freeSlots, Loots.isAttacked, Loots.slotLabel, Loots.deadMonsters, Loots.refreshSlots = freeSlots, isAttacked, slotLabel, deadMonsters, refreshSlots

    KINDS.reviveDiscardMonsters = function(effect, color, cardName)
        cardName = plain(cardName)
        local left, opts = tonumber(effect.amount) or 3, {}
        for _, m in ipairs(freeSlots()[1] and deadMonsters() or {}) do
            table.insert(opts, { label = "Por em jogo: " .. m.name, kind = "revivePick", targetGuid = m.guid, amount = left })
        end
        if not opts[1] then
            FS4.Notifier.warnPlayer(color, cardName, "Nao ha monstro no descarte, ou nenhum espaco livre de ataque.")
            return true
        end
        table.insert(opts, 1, { label = "Pronto, mais nenhum", kind = "nothing", onClose = true })
        return CardEngine.openChoiceModal(color, cardName .. " — Monstro do descarte (ate " .. left .. ")", opts)
    end

    KINDS.revivePick = function(effect, color, cardName)
        cardName = plain(cardName)
        local opts = {}
        for _, i in ipairs(freeSlots()) do
            table.insert(opts, { label = slotLabel(i), kind = "revivePlace", slotId = i, targetGuid = effect.targetGuid, amount = effect.amount, mustChoose = true })
        end
        if not opts[1] then return true end
        if #opts == 1 then return KINDS.revivePlace(opts[1], color, cardName) end
        return CardEngine.openChoiceModal(color, cardName .. " — Em qual espaco?", opts)
    end

    KINDS.revivePlace = function(effect, color, cardName)
        cardName = plain(cardName)
        if isAttacked(effect.slotId) then return KINDS.revivePick(effect, color, cardName) end
        local there, left = false, (tonumber(effect.amount) or 1) - 1
        for _, m in ipairs(deadMonsters()) do there = there or m.guid == effect.targetGuid end
        if not there then return KINDS.reviveDiscardMonsters({ amount = left + 1 }, color, cardName) end
        FS4.TableAPI.withCard(effect.targetGuid, "MONSTER", function(card)
            local pos = FS4.Config.MONSTER_SLOTS[effect.slotId].pos
            card.setPositionSmooth({ pos.x, pos.y + 0.9, pos.z }, false, false)
            card.setRotationSmooth({ 0, 180, 0 }, false, false)
            say("MONSTRO", cardName .. ": " .. nameOf(card, "Monstro") .. " voltou no espaco " .. effect.slotId, "Escolha de " .. label(color) .. ".", color)
            refreshSlots()
        end)
        if left > 0 then
            Wait.time(function() if deadMonsters()[1] then KINDS.reviveDiscardMonsters({ amount = left }, color, cardName) end end, 0.9)
        end
        return true
    end

    -- ------------------------------------------------------------------------
    -- ITENS: rerolar, copiar, trocar
    -- ------------------------------------------------------------------------
    local function inPlay(guid, color)
        for _, it in ipairs(FS4.ItemAsks.itemsInPlay(color)) do if it.guid == guid then return it end end
        return nil
    end

    -- Perthro, Runa Negra: qualquer item nao eterno em jogo, tambem os da Loja
    KINDS.rerollAnyItem = function(_, color, cardName)
        local opts = {}
        for _, it in ipairs(FS4.ItemAsks.itemsInPlay(color)) do
            table.insert(opts, { label = "Rerolar: " .. it.label, kind = "rerollItemGuid", targetGuid = it.guid, itemOwnerColor = it.ownerColor, slotId = it.slotId, any = true })
        end
        if not opts[1] then
            FS4.Notifier.warnPlayer(color, plain(cardName), "Nao ha item nao eterno em jogo para rerolar.")
            return true
        end
        return CardEngine.openChoiceModal(color, plain(cardName) .. " — Rerolar 1 item", opts)
    end

    -- Destroi o item; se foi destruido, o topo dos tesouros entra no lugar (do dono, ou na Loja)
    KINDS.rerollItemGuid = function(effect, color, cardName)
        cardName = plain(cardName)
        local it = inPlay(effect.targetGuid, color)
        if not it then return CardEngine.executeEffect({ kind = effect.any and "rerollAnyItem" or "rerollItem" }, color, cardName) end
        if it.ownerColor and CardEngine.tryInterceptDestroy(it.guid, it.ownerColor, it.name) then return true end
        FS4.TableAPI.discardCard(getObjectFromGUID(it.guid), "TREASURE", false)
        say("LOJA", cardName .. ": rerolou " .. it.label, "O item foi destruido e o topo dos tesouros entra no lugar.", color)
        if it.slotId then
            Wait.time(function() FS4.Shop.refillSlot(it.slotId, true) FS4.HUD.refreshAll() end, 0.6)
            return true
        end
        CardEngine.onCardDestroyed(it.guid, it.ownerColor, it.name)
        Wait.time(function() FS4.Shop.gainTopDeck(it.ownerColor, "Motivo: Entrou no lugar de " .. it.name .. " (" .. cardName .. ").") end, 0.6)
        return true
    end

    -- CARTA "?": a habilidade <ativar> de um item em jogo (tambem eterno ou da Loja). O custo nao se paga.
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
        for _, c in ipairs(FS4.GroupFights.turnOrderFrom(color)) do
            for _, e in ipairs(CardEngine.scanPlayerBoard(c)) do if e.slot >= 2 and e.slot <= 14 then add(e.realGuid, e.name, FS4.Config.getColorName(c)) end end
        end
        for i = 1, 5 do
            local card = FS4.Shop.getCardInSlot(i)
            if valid(card) and card.tag == "Card" then add(card.getGUID(), nameOf(card, "Tesouro"), "Loja") end
        end
        return list
    end

    -- notEternal: Placebo so copia item nao eterno (e nunca a si mesmo)
    KINDS.copyTapAbility = function(effect, color, cardName)
        local opts = {}
        for _, it in ipairs(tapItems(color)) do
            if not effect.notEternal or (it.guid ~= effect.cardGuid and it.rule ~= "c44ff2" and not FS4.Combat.isEternal(getObjectFromGUID(it.guid))) then
                table.insert(opts, { label = "Copiar: " .. it.label, kind = "copyTapAbilityOf", targetGuid = it.guid, notEternal = effect.notEternal, cardGuid = effect.cardGuid })
            end
        end
        if not opts[1] then
            if effect.cardGuid then CardEngine.executeEffect({ kind = "rechargeSelf", cardGuid = effect.cardGuid }, color, plain(cardName)) end
            FS4.Notifier.warnPlayer(color, plain(cardName), "Nenhum item em jogo tem habilidade de ativar.")
            return true
        end
        return CardEngine.openChoiceModal(color, plain(cardName) .. " — Copiar qual item?", opts)
    end

    KINDS.copyTapAbilityOf = function(effect, color, cardName)
        for _, it in ipairs(tapItems(color)) do
            if it.guid == effect.targetGuid then
                say("TRIGGER", plain(cardName) .. " copiou " .. it.label, "A habilidade age por " .. label(color) .. ".", color)
                return CardEngine.executeEffect({ kind = "resolveCardActivation", cardGuid = COPY, ruleGuid = it.rule }, color, cardName)
            end
        end
        return KINDS.copyTapAbility(effect, color, cardName) -- o item saiu com a janela aberta
    end

    -- XV. O DIABO: destrua um item seu; se destruiu, roube um de um jogador ou da Loja
    local function mine(color) return FS4.Combat.withoutCurses(FS4.Combat.getDestroyableItems(color)) end

    KINDS.theDevilSwap = function(_, color, cardName)
        local opts = {}
        for _, it in ipairs(mine(color)) do table.insert(opts, { label = "Destruir: " .. it.name, kind = "devilDestroyOwnThenSteal", targetGuid = it.guid, itemName = it.name, mustChoose = true }) end
        if not opts[1] then
            FS4.Notifier.warnPlayer(color, plain(cardName), "Voce nao tem item que possa ser destruido.")
            return true
        end
        return CardEngine.openChoiceModal(color, plain(cardName) .. " — Destruir Seu Item", opts)
    end

    KINDS.devilDestroyOwnThenSteal = function(effect, color, cardName)
        local still = false
        for _, it in ipairs(mine(color)) do still = still or it.guid == effect.targetGuid end
        if not still then return KINDS.theDevilSwap({}, color, cardName) end
        if CardEngine.tryInterceptDestroy(effect.targetGuid, color, effect.itemName) then return true end -- nao foi destruido: nao rouba
        FS4.TableAPI.discardCard(getObjectFromGUID(effect.targetGuid), "TREASURE", false)
        CardEngine.onCardDestroyed(effect.targetGuid, color, effect.itemName)
        return KINDS.devilSteal({}, color, cardName)
    end

    KINDS.devilSteal = function(_, color, cardName)
        local opts = {}
        for _, it in ipairs(FS4.ItemAsks.itemsInPlay(color)) do
            if it.ownerColor ~= color then table.insert(opts, { label = "Roubar: " .. it.label, kind = "devilStealPick", targetGuid = it.guid, mustChoose = true }) end
        end
        if not opts[1] then return true end
        return CardEngine.openChoiceModal(color, plain(cardName) .. " — Roubar Item", opts)
    end

    KINDS.devilStealPick = function(effect, color, cardName)
        local it = inPlay(effect.targetGuid, color)
        if not it or it.ownerColor == color then return KINDS.devilSteal({}, color, cardName) end
        if it.slotId then return KINDS.stealFromShopPick({ targetGuid = it.guid, slotId = it.slotId }, color, cardName) end
        CardEngine.receivedNotGained(it.guid, color) -- roubar nao e ganhar
        return CardEngine.executeEffect({ kind = "transferCardGuidToPlayer", targetGuid = it.guid, destColor = color }, color, it.name)
    end

    KINDS.devilStealCardGuid = KINDS.devilStealPick -- Pague para Jogar

    -- ------------------------------------------------------------------------
    -- ALMAS: Julgamento e Alma Perdida
    -- ------------------------------------------------------------------------
    KINDS.judgementDestroySoul = function(_, color, cardName)
        local counts, least, most = {}, 99, 0
        local players = FS4.GroupFights.turnOrderFrom(color)
        for _, c in ipairs(players) do
            counts[c] = FS4.TableAPI.countPlayerSouls(c)
            least, most = math.min(least, counts[c]), math.max(most, counts[c])
        end
        local opts = {}
        for _, c in ipairs(players) do
            if counts[c] == most or counts[c] == least then
                local tag = most == least and "empate" or counts[c] == most and "mais almas" or "menos almas"
                table.insert(opts, { label = label(c) .. ": " .. counts[c] .. " (" .. tag .. ")", kind = "destroySoulOfPlayer", targetColor = c, mustChoose = true })
            end
        end
        return CardEngine.openChoiceModal(color, cardName .. " — Quem destroi 1 alma?", opts)
    end

    -- Quem perde escolhe qual das suas almas
    KINDS.destroySoulOfPlayer = function(effect, color, cardName)
        cardName = plain(cardName)
        local owner, opts = effect.targetColor or color, {}
        for _, soul in ipairs(CardEngine.soulsOf(owner)) do
            table.insert(opts, { label = "Destruir: " .. tostring(soul.name), kind = "destroySoulGuid", targetGuid = soul.guid, mustChoose = true })
        end
        if not opts[1] then
            say("LOOT", cardName .. ": " .. label(owner) .. " nao tem alma para destruir", "Nenhuma carta na area de almas.", owner)
            return true
        end
        if #opts == 1 then return KINDS.destroySoulGuid(opts[1], owner, cardName) end
        return CardEngine.openChoiceModal(owner, cardName .. " — Destruir 1 alma sua", opts)
    end

    KINDS.destroySoulGuid = function(effect, owner, cardName)
        cardName = plain(cardName)
        local function out(card)
            local db = FS4.CardsDB[card.getGUID()]
            say("MORTE", cardName .. ": alma destruida (" .. nameOf(card, "Alma") .. ")", "Escolha de " .. label(owner) .. ".", owner)
            -- Alma bonus so pode ser ganha uma vez por partida: sai de jogo
            if db and db.tipo == "ALMA_BONUS" then FS4.TableAPI.putInDeck(card, "SOUL", true)
            else FS4.TableAPI.discardCard(card, db and ({ TESOURO = "TREASURE", LOOT = "LOOT", SALA = "ROOM" })[db.tipo] or "MONSTER", false) end
            Wait.time(function() FS4.HUD.refreshScore() end, 0.8)
        end
        for _, soul in ipairs(CardEngine.soulsOf(owner)) do
            if soul.guid == effect.targetGuid then
                if soul.card then out(soul.card) return true end
                local p = soul.pile.getPosition()
                soul.pile.takeObject({ guid = soul.guid, position = { p.x, p.y + 2, p.z }, smooth = false, callback_function = out })
                return true
            end
        end
        return KINDS.destroySoulOfPlayer({ targetColor = owner }, owner, cardName)
    end

    -- Alma Perdida: a propria carta vira alma. Sem poder ganhar almas, vai para o descarte
    KINDS.lostSoul = function(effect, color, cardName)
        local db = FS4.CardsDB[effect.sourceCardGuid]
        if not db or db.tipo ~= "LOOT" then -- Bau Sagrado (6): ainda e o jogador quem poe a carta
            say("MONSTRO", cardName .. ": +1 Alma para " .. label(color) .. "!", "Coloque esta carta na sua area de Almas.", color)
            return true
        end
        FS4.TableAPI.withCard(effect.sourceCardGuid, "LOOT", function(card)
            if not FS4.BonusSouls.awardCard(card, color, cardName .. " entrou em jogo e virou alma.") then FS4.TableAPI.discardCard(card, "LOOT", false) end
        end)
        return true
    end

    -- ------------------------------------------------------------------------
    -- LOJA E TURNO
    -- ------------------------------------------------------------------------
    -- Cartao de credito: so um item da Loja (o topo do baralho nao e), e so se for o primeiro do turno.
    -- Quem compra e o jogador da vez
    KINDS.freeFirstShopBuyThisTurn = function(_, color, cardName)
        local d = D()
        local buyer = d.activeColor or color
        if (d.shopItemsBought or {})[buyer] then
            FS4.Notifier.warnPlayer(color, cardName, label(buyer) .. " ja comprou um item da Loja neste turno: o proximo nao e o primeiro.")
            return true
        end
        d.freeShopBuyThisTurn[buyer] = "SHOP"
        say("LOJA", cardName .. ": o 1o item da Loja custa 0c (" .. label(buyer) .. ")", "So neste turno, e nao vale para o topo do baralho.", buyer)
        return true
    end

    -- Chave de ouro: ataques ao BARALHO sem limite; os outros alvos continuam gastando ataque
    KINDS.goldenKey = function(_, color, cardName)
        D().freeDeckAttacks = true
        say("TRIGGER", cardName .. ": ataques ao baralho de monstros sem limite", "O jogador da vez, ate o fim do turno.", color)
        FS4.HUD.refreshAll()
        return true
    end

    -- XIX. O Sol: turno extra de quem usou, depois deste. A carta vai para o fundo do baralho
    KINDS.theSunExtraTurn = function(effect, color, cardName)
        local d = D()
        if d.extraTurnForColor then table.insert(d.extraTurnQueue, color) else d.extraTurnForColor = color end
        FS4.TableAPI.withCard(effect.sourceCardGuid, "LOOT", function(card)
            local guid = card.getGUID()
            FS4.DeckLook.whenFree("LOOT", function()
                local still = getObjectFromGUID(guid)
                if valid(still) then FS4.TableAPI.putInDeck(still, "LOOT", true) end
            end)
        end)
        say("TURNO", cardName .. ": " .. label(color) .. " ganhou um turno extra", "Logo depois deste turno. A carta foi para o fundo do baralho.", color)
        return true
    end

    -- Regra do livro (nao e habilidade): no fim do turno, so o jogador da vez descarta ate ter 10.
    -- Efeitos de fim de turno ainda podem entregar cartas: confere de novo um pouco depois
    function Loots.handLimit(color)
        local limit = FS4.Config.HAND_LIMIT
        local function ask()
            local open = { D().pendingChoices[color] }
            for _, e in ipairs(D().pendingChoiceQueue[color] or {}) do table.insert(open, e) end
            for _, e in ipairs(open) do if e.choices[1].kind == "discardDownToCard" then return end end
            if FS4.TableAPI.getHandCount(color) > limit then KINDS.discardDownTo({ limit = limit, isRule = true }, color, "Limite de " .. limit .. " cartas na mao") end
        end
        ask()
        local turn = D().turnNumber
        Wait.time(function()
            local d = D()
            if d.activeColor ~= color and (d.turnNumber == turn + 1 or d.turnNumber == turn) then ask() end
        end, 1.8)
    end

    -- ------------------------------------------------------------------------
    -- ACESSORIO DE OURO: tem as habilidades do item com o ponto dourado, enquanto ele estiver em jogo
    -- d.goldTrinketLinkedGuid = { [guid do acessorio] = guid do item marcado }
    -- ------------------------------------------------------------------------
    KINDS.goldTrinketMark = function(effect, color, cardName)
        local opts, own = {}, effect.sourceCardGuid
        for _, it in ipairs(mine(color)) do
            if it.guid ~= own then table.insert(opts, { label = "Ponto dourado: " .. it.name, kind = "setGoldTrinketTarget", targetGuid = it.guid, sourceCardGuid = own, mustChoose = true }) end
        end
        if not opts[1] then
            FS4.Notifier.warnPlayer(color, plain(cardName), "Voce nao tem outro item nao eterno para receber o ponto dourado.")
            return true
        end
        return CardEngine.openChoiceModal(color, plain(cardName) .. " — Ponto Dourado", opts)
    end

    local function refreshGold(guid)
        FS4.CardButtons.refreshCardByGuid(guid)
        FS4.TreasuresExtra.syncLifeBonus()
        FS4.Combat.refreshAttackCounters()
    end

    KINDS.setGoldTrinketTarget = function(effect, color, cardName)
        local still, own = false, effect.sourceCardGuid
        for _, it in ipairs(mine(color)) do still = still or it.guid == effect.targetGuid end
        if not still then return KINDS.goldTrinketMark(effect, color, cardName) end
        local rule = CardEngine.ruleGuid(effect.targetGuid)
        D().goldTrinketLinkedGuid[own], D().permanentCopies[own] = effect.targetGuid, rule
        say("TRIGGER", plain(cardName) .. ": ponto dourado em " .. FS4.CardsDB[rule].nome, "O acessorio tem as habilidades dele enquanto os dois estiverem em jogo.", color)
        refreshGold(own)
        return true
    end

    local gone = {}
    function Loots.watchGold()
        local d = D()
        for own, target in pairs(d.goldTrinketLinkedGuid) do
            local card, item = getObjectFromGUID(own), getObjectFromGUID(target)
            local held = valid(item) and (item.isSmoothMoving() or (type(item.held_by_color) == "string" and item.held_by_color ~= ""))
            if held or (valid(item) and FS4.CardButtons.findCardOwner(item)) then gone[own] = nil else gone[own] = (gone[own] or 0) + 1 end
            if (gone[own] or 0) >= 3 or not d.permanentCopies[own] then
                -- O item marcado saiu de jogo, ou o proprio acessorio saiu (watchCopies ja desfez a copia)
                d.goldTrinketLinkedGuid[own], d.permanentCopies[own], gone[own] = nil, nil, nil
                if valid(card) then pcall(CardEngine.refreshCopyNote, card) refreshGold(own) end
                return
            end
            local rule = CardEngine.ruleGuid(target) -- o item marcado pode ter virado copia de outro
            if not held and rule ~= own and d.permanentCopies[own] ~= rule then d.permanentCopies[own] = rule refreshGold(own) end
        end
    end

    -- ------------------------------------------------------------------------
    -- MARCADOR MAGICO: soma ou tira 1 de um numero do texto, ate o fim do turno (de 1 a 6)
    -- Vale para loot na Pilha e carta na mesa dos jogadores cujo numero esta no cadastro (amount) e aparece no texto.
    -- d.markedNumbers = { [guid] = { [caminho do numero] = quanto mudou } }
    -- ------------------------------------------------------------------------
    local NUMBERS = {}
    for _, k in ipairs({ "gainCoins", "loseCoins", "dealDamage", "damageSelf", "damageAllPlayers", "damageAllMonsters", "drawLoot", "gainTreasure", "preventDamage", "addTempLife",
        "healPlayer", "stealCoins", "tempAttackBonus", "tempRollBonus", "tempMonsterRollMod", "forceDiscardLoot", "lootThenDiscard", "shopDiscount", "combatRollBonus",
        "firstRollOfTurnBonus", "firstAttackDamageBonus", "lookDeck", "discardHandAndDraw", "hangedMan", "theWorldReveal", "rollPreventDamage" }) do NUMBERS[k] = true end

    -- Cada numero mudavel de uma lista de efeitos: { path, ef }
    local function eachNumber(efeitos, desc)
        local list = {}
        local function add(ef, path)
            local n = math.abs(tonumber(ef.amount) or 0)
            -- As moedas nao tem texto no cadastro: vale o numero da descricao do efeito
            local text = (desc or "") ~= "" and desc or tostring(ef.desc)
            if NUMBERS[ef.kind] and n >= 1 and text:find("%f[%d]" .. n .. "%f[%D]") then table.insert(list, { path = path, ef = ef }) end
        end
        for i, ef in ipairs(efeitos or {}) do
            add(ef, tostring(i))
            for j, r in ipairs(ef.rollTable or {}) do add(r, i .. ".r" .. j) end
            for j, c in ipairs(ef.choices or {}) do add(c, i .. ".c" .. j) end
        end
        return list
    end

    local function copyOf(t)
        if type(t) ~= "table" then return t end
        local c = {}
        for k, v in pairs(t) do c[k] = copyOf(v) end
        return c
    end

    local function shift(ef, delta)
        local n = tonumber(ef.amount) or 1
        local old = math.abs(n)
        local new = math.min(6, math.max(1, old + delta))
        ef.amount = n < 0 and -new or new
        if type(ef.desc) == "string" then ef.desc = ef.desc:gsub("%f[%d]" .. old .. "%f[%D]", tostring(new), 1) end
    end

    -- Efeitos da carta com os numeros mudados (a propria lista, se ninguem mudou nada)
    function CardEngine.markedEffects(guid, efeitos)
        local marks = guid and (D().markedNumbers or {})[guid]
        if not marks or type(efeitos) ~= "table" then return efeitos end
        local own = copyOf(efeitos)
        local byPath = {}
        for i, ef in ipairs(own) do
            byPath[tostring(i)] = ef
            for j, r in ipairs(ef.rollTable or {}) do byPath[i .. ".r" .. j] = r end
            for j, c in ipairs(ef.choices or {}) do byPath[i .. ".c" .. j] = c end
        end
        for path, delta in pairs(marks) do if byPath[path] then shift(byPath[path], delta) end end
        return own
    end

    local function descOf(rule) return FS4.CardsDB[rule] and FS4.CardsDB[rule].descricao or "" end

    -- Numeros de um alvo: carta (targetGuid + ruleGuid) ou tabela de dado ja rolada na Pilha (stackId)
    local function numbersOf(target)
        if target.stackId then
            local it = stackItem(target.stackId)
            if not it or type(it.rollTable) ~= "table" then return {} end
            local list = {}
            for j, r in ipairs(it.rollTable) do
                local n = math.abs(tonumber(r.amount) or 0)
                if NUMBERS[r.kind] and n >= 1 and tostring(r.desc or ""):find("%f[%d]" .. n .. "%f[%D]") then table.insert(list, { path = tostring(j), ef = r }) end
            end
            return list
        end
        local db = FS4.CardsDB[target.ruleGuid]
        return eachNumber(CardEngine.markedEffects(target.targetGuid, db and db.efeitos), Loots.markedText(target.targetGuid, target.ruleGuid))
    end

    -- Texto da carta e os numeros ja mudados (um segundo Marcador no mesmo turno ainda acha o numero)
    function Loots.markedText(guid, rule)
        local text, db = descOf(rule), FS4.CardsDB[rule]
        if text == "" then return "" end
        for path in pairs((D().markedNumbers or {})[guid] or {}) do
            for _, e in ipairs(CardEngine.markedEffects(guid, db and db.efeitos) or {}) do
                text = text .. " " .. tostring(e.amount)
                for _, r in ipairs(e.rollTable or {}) do text = text .. " " .. tostring(r.amount) end
                for _, c in ipairs(e.choices or {}) do text = text .. " " .. tostring(c.amount) end
            end
        end
        return text
    end

    local function markable(color)
        local list = {}
        local function add(target)
            if numbersOf(target)[1] then table.insert(list, target) end
        end
        local items = FS4.Stack.getItems()
        for i = #items, 1, -1 do
            local it = items[i]
            if it.type == "LOOT" and it.cardGuid then add({ label = "Na Pilha: " .. it.title, targetGuid = it.cardGuid, ruleGuid = it.cardGuid })
            elseif it.type == "ROLAGEM" and it.rollSource == "CARD_ROLL" and it.rollTable then add({ label = "Na Pilha: " .. it.title, stackId = it.id }) end
        end
        for _, c in ipairs(FS4.GroupFights.turnOrderFrom(color)) do
            for _, e in ipairs(CardEngine.scanPlayerBoard(c)) do add({ label = e.name .. " (" .. FS4.Config.getColorName(c) .. ")", targetGuid = e.realGuid, ruleGuid = e.guid }) end
        end
        return list
    end

    KINDS.numberMarker = function(_, color, cardName)
        local opts = markable(color)
        for _, o in ipairs(opts) do o.kind = "numberMarkerCard" end
        if not opts[1] then
            FS4.Notifier.warnPlayer(color, plain(cardName), "Nenhum loot na Pilha nem carta na mesa dos jogadores tem um numero que o mod saiba mudar.")
            return true
        end
        return CardEngine.openChoiceModal(color, plain(cardName) .. " — Mudar qual carta?", opts)
    end

    KINDS.numberMarkerCard = function(effect, color, cardName)
        local opts = {}
        for _, e in ipairs(numbersOf(effect)) do
            local n = math.abs(e.ef.amount)
            for _, delta in ipairs({ 1, -1 }) do
                if n + delta >= 1 and n + delta <= 6 then
                    table.insert(opts, { label = n .. " vira " .. (n + delta) .. ": " .. tostring(e.ef.desc or e.ef.kind), kind = "numberMarkerApply", amount = delta, path = e.path,
                        targetGuid = effect.targetGuid, ruleGuid = effect.ruleGuid, stackId = effect.stackId })
                end
            end
        end
        if not opts[1] then return KINDS.numberMarker({}, color, cardName) end
        return CardEngine.openChoiceModal(color, plain(cardName) .. " — Qual numero?", opts)
    end

    KINDS.numberMarkerApply = function(effect, color, cardName)
        local still = nil
        for _, e in ipairs(numbersOf(effect)) do if e.path == effect.path then still = e end end
        local there = effect.stackId ~= nil
        if effect.targetGuid then
            for _, t in ipairs(markable(color)) do there = there or t.targetGuid == effect.targetGuid end
        end
        if not still or not there then return KINDS.numberMarker({}, color, cardName) end -- a carta saiu com a janela aberta
        local d = D()
        if effect.stackId then
            local it = stackItem(effect.stackId)
            it.rollTable = copyOf(it.rollTable) -- nunca mexer no cadastro
            shift(it.rollTable[tonumber(effect.path)], effect.amount)
        else
            local marks = d.markedNumbers[effect.targetGuid] or {}
            marks[effect.path] = (marks[effect.path] or 0) + effect.amount
            d.markedNumbers[effect.targetGuid] = marks
        end
        say("PILHA", plain(cardName) .. ": numero mudado em " .. (effect.amount > 0 and "+1" or "-1"), "Ate o fim do turno. Escolha de " .. label(color) .. ".", color)
        FS4.Combat.refreshAttackCounters()
        FS4.HUD.refreshAll()
        return true
    end

    FS4.Loots = Loots
end
