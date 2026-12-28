-- ============================================================================
-- 10k_monster_slot_effects.lua — Efeitos sobre os monstros em jogo e os espacos deles: matar, trocar, trazer do descarte, guardar.
-- A escolha do espaco e a reposicao ficam em 09c_monster_slots.lua
-- ============================================================================

FS4 = FS4 or {}

do
    local MonsterSlotEffects = {}
    local CardEngine = FS4.CardEngine
    local KINDS = CardEngine.KINDS
    local Common = FS4.Common
    local D, say, label, plain, nameOf, warn, valid, modal, catalogName = Common.data, Common.say, Common.label, Common.plain, Common.nameOf, Common.warn, Common.valid, Common.modal, Common.catalogName
    local amountOf = CardEngine.amountOf
    local nothingToDo = FS4.CustomCards.nothingToDo
    local TableAPI = FS4.TableAPI
    local Slots, ON_MONSTER = FS4.MonsterSlots, CardEngine.ON_MONSTER
    local monsters = Slots.monsters

    -- ------------------------------------------------------------------------
    -- MATAR
    -- ------------------------------------------------------------------------
    KINDS.killMonsterAt = function(effect, color, cardName)
        for _, m in ipairs(monsters()) do
            if m.slotId == effect.slotId and m.guid == effect.targetGuid then
                return FS4.Combat.hitMonster({ slotId = m.slotId, amount = 99, color = color, source = plain(cardName), name = m.name }) ~= nil
            end
        end
        warn(color, cardName, "O monstro escolhido ja saiu do espaco.")
        return true
    end
    -- Escolha obrigatoria entre os monstros em jogo; sem nenhum, so avisa
    KINDS.killAnyMonster = function(_, color, cardName)
        local opts = {}
        for _, m in ipairs(monsters()) do
            table.insert(opts, { label = "Matar: " .. m.name .. " (espaco " .. m.slotId .. ")", kind = "killMonsterAt", slotId = m.slotId, targetGuid = m.guid, mustChoose = true })
        end
        if not opts[1] then
            warn(color, cardName, "Nao ha monstro em jogo para matar.")
            return true
        end
        return modal(color, plain(cardName) .. " — Matar um monstro", opts)
    end

    -- ------------------------------------------------------------------------
    -- EFEITOS EM UM MONSTRO QUE NAO SAO DANO, quando ele e o alvo escolhido
    -- ------------------------------------------------------------------------
    -- O Pote: previne parte do dano
    ON_MONSTER.preventDamage = function(monster, color, cardName, effect)
        local shield, n = D().treasureTurn.monsterShield, amountOf(effect)
        shield[monster.guid] = (shield[monster.guid] or 0) + n
        say("TRIGGER", plain(cardName) .. ": previne " .. n .. " de dano em " .. monster.name, "O proximo dano que ele sofreria neste turno.", color)
        return true
    end
    -- Combat: quanto do dano em um monstro sobra depois do escudo
    function MonsterSlotEffects.monsterDamage(guid, amount, name)
        local shield = D().treasureTurn.monsterShield
        local blocked = math.min(shield[guid or ""] or 0, amount)
        if blocked <= 0 then return amount end
        shield[guid] = shield[guid] - blocked
        say("TRIGGER", "O Pote preveniu " .. blocked .. " de dano em " .. tostring(name), "Era o proximo dano neste turno.", D().activeColor)
        return amount - blocked
    end

    -- Coracao Mordido: o proximo dano inteiro
    ON_MONSTER.preventNextDamage = function(monster, color, cardName)
        Common.addTo("preventNextMonster", monster.guid, 1)
        say("TRIGGER", cardName .. ": o proximo dano em " .. monster.name .. " sera prevenido", "O dano inteiro, uma vez, neste turno.", color)
        return true
    end

    -- Sede de Sangue
    ON_MONSTER.tempAttackBonus = function(monster, color, cardName, effect)
        local n = amountOf(effect)
        Common.addTo("monsterAtkModByGuid", monster.guid, n)
        say("TRIGGER", cardName .. ": " .. monster.name .. " tem +" .. n .. " de ataque", "So este monstro, ate o fim do turno.", color)
        return true
    end

    ON_MONSTER.tempMonsterRollMod = function(monster, color, cardName, effect)
        return KINDS.tempMonsterRollMod({ amount = effect.amount, monsterGuid = monster.guid, monsterName = monster.name }, color, cardName)
    end

    -- ------------------------------------------------------------------------
    -- HEMOPTISE: o ataque do monstro vira 1 enquanto ele estiver em jogo
    -- ------------------------------------------------------------------------
    ON_MONSTER.setMonsterAttack = function(monster, color, cardName, effect)
        local n = amountOf(effect)
        D().monsterAtkSet[monster.guid] = n
        say("TRIGGER", cardName .. ": o ataque de " .. monster.name .. " agora e " .. n, "Vale enquanto ele estiver em jogo.", color)
        return true
    end
    function MonsterSlotEffects.getSetAttack(guid) return D().monsterAtkSet[guid] end
    -- O monstro saiu de jogo ou foi coberto: o ataque dele volta ao normal
    local missing = {}
    function MonsterSlotEffects.watchSetAttacks()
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

    -- Gello
    KINDS.gello = function(effect, color, cardName)
        local c = FS4.Combat.getCurrent()
        if not FS4.Combat.isActive() or not c.slotId then
            return nothingToDo(effect.cardGuid, color, cardName, cardName .. " so vale durante um ataque a um monstro.", "Nenhum monstro sendo atacado")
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
    -- TROCAR AS CARTAS DOS ESPACOS
    -- ------------------------------------------------------------------------
    -- Chave, O D10: a carta do topo vai para um espaco a escolha
    KINDS.placeTopMonsterNonCombat = function(_, color, cardName)
        local opts = Slots.options({ kind = "placeTopMonsterAt" })
        if not opts[1] then
            warn(color, cardName, "Todos os espacos de monstro estao sendo atacados.")
            return true
        end
        if #opts == 1 then return KINDS.placeTopMonsterAt(opts[1], color, cardName) end
        return modal(color, plain(cardName) .. " — Em qual espaco?", opts)
    end
    KINDS.placeTopMonsterAt = function(effect, color, cardName)
        if Slots.isAttacked(effect.slotId) then return KINDS.placeTopMonsterNonCombat({}, color, cardName) end
        Slots.draw(effect.slotId, function(card, slotId)
            if not valid(card) then return end
            say("MONSTRO", plain(cardName) .. ": " .. nameOf(card, "Monstro") .. " no Slot " .. slotId, "Topo do baralho de monstros, sem ataque.", color)
        end)
        return true
    end
    -- O D10
    KINDS.mayPlaceTopMonster = function(_, color, cardName)
        if not Slots.free()[1] then return true end
        return modal(color, plain(cardName) .. " — Por o topo dos monstros em jogo?", { { label = "Escolher o espaco", kind = "placeTopMonsterNonCombat" }, Common.decline() })
    end
    -- Hagalaz, Controle Quebrado, Aranha Robo, Vacuo. noRoom = so monstro; onlyMonster = sem evento nem
    -- maldicao que estejam no espaco; optional = "pode"
    KINDS.discardMonsterOrRoom = function(effect, color, cardName)
        cardName = plain(cardName)
        local opts, fight = {}, FS4.Combat.isActive() and FS4.Combat.getCurrent() or {}
        local room = D().roomsEnabled and FS4.Rooms.getActiveRoomGuid() or nil
        local function add(text, e)
            e.label, e.kind, e.noRoom, e.onlyMonster, e.optional = text, "discardSlotCard", effect.noRoom, effect.onlyMonster, effect.optional
            e.replace, e.mustChoose = effect.replace, effect.mustChoose
            table.insert(opts, e)
        end
        if room and not effect.noRoom and fight.itemGuid ~= room then add("Descartar Sala Ativa", { slotKind = "ROOM", targetGuid = room }) end
        for i = 1, 5 do
            local kind, info, name = FS4.Combat.classifyMonsterSlot(i)
            if (kind == "MONSTRO" or kind ~= "VAZIO" and not effect.onlyMonster) and not Slots.isAttacked(i) then
                add("Descartar: " .. tostring(name), { slotKind = "MONSTER", slotId = i, targetGuid = info.guid })
            end
        end
        if not opts[1] then return true end
        if effect.optional then table.insert(opts, Common.decline("Nao descartar nada")) end
        return modal(color, cardName .. " — Descartar Carta", opts)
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
        if Slots.isAttacked(effect.slotId) or not Slots.withCard(effect.slotId, effect.targetGuid, function(card)
            say("MONSTRO", cardName .. ": descartou " .. nameOf(card, "Monstro"), label(color) .. " descartou a carta do espaco " .. effect.slotId .. ".", color)
            TableAPI.discardCard(card, "MONSTER", false)
        end) then return again() end
        -- replace = o topo do baralho entra no lugar, mesmo que o monstro cobrisse outro (Eu Sou Um Erro)
        Wait.time(function() if effect.replace then Slots.draw(effect.slotId) else Slots.refill(effect.slotId) end end, 0.7)
        return true
    end
    -- Vacuo: so monstro (o texto nao fala de Sala)
    KINDS.discardMonster = function(_, color, cardName)
        return KINDS.discardMonsterOrRoom({ noRoom = true }, color, cardName)
    end
    -- Aranha Robo: so monstro sem ataque; a carta do topo entra no lugar
    KINDS.roboSpider = function(_, color, cardName) return KINDS.discardMonsterOrRoom({ noRoom = true, onlyMonster = true, optional = true }, color, cardName) end
    -- Ehwaz: so monstros (evento e maldicao parados no espaco nao sao monstros)
    KINDS.ehwazReplaceMonsters = function(_, color, cardName)
        local n = 0
        for i = 1, 5 do
            local kind = FS4.Combat.classifyMonsterSlot(i)
            -- So o monstro de cima esta em jogo: o que ele cobre continua embaixo
            if kind == "MONSTRO" and not Slots.isAttacked(i) and Slots.withCard(i, nil, function(card) TableAPI.discardCard(card, "MONSTER", false) end) then
                n = n + 1
                Wait.time(function() Slots.draw(i) end, 0.7 + n * 0.25)
            end
        end
        say("MONSTRO", cardName .. ": " .. n .. " monstro(s) trocados", "Todos os que nao estao sendo atacados.", color)
        return true
    end
    -- Descarga!: os monstros vao para o fundo do baralho.
    -- Um monstro que cobre outro forma um monte com ele: so o de cima sai, e o aviso conta o que saiu mesmo
    KINDS.flushMonsters = function(_, color, cardName)
        FS4.DeckLook.whenFree("MONSTER", function()
            local slots = {}
            for _, m in ipairs(monsters()) do
                if not Slots.isAttacked(m.slotId) and Slots.withCard(m.slotId, m.guid, function(card) TableAPI.putInDeck(card, "MONSTER", true) end) then
                    table.insert(slots, m.slotId)
                end
            end
            say("MONSTRO", plain(cardName) .. ": " .. #slots .. " monstro(s) no fundo do baralho", "Escolha de " .. label(color) .. ".", color)
            Wait.time(function() for _, i in ipairs(slots) do Slots.refill(i) end end, 1)
        end)
        return true
    end
    -- Contato de Emergencia
    KINDS.emergencyContact = function(_, color, cardName)
        local c = FS4.Combat.isActive() and FS4.Combat.getCurrent() or nil
        if not c or c.targetColor or c.itemGuid then
            warn(color, cardName, "Nao ha ataque a um monstro para cancelar.")
            return true
        end
        local slotId, guid, name = c.slotId, c.monsterGuid, tostring(c.monsterName)
        FS4.Combat.endCombat("Cancelado por " .. cardName, true)
        FS4.Stack.fizzleCombatRolls(cardName .. " cancelou o ataque")
        FS4.DeckLook.whenFree("MONSTER", function()
            if not Slots.withCard(slotId, guid, function(card) TableAPI.putInDeck(card, "MONSTER", true) end) then return end
            Wait.time(function() Slots.refill(slotId) end, 0.8)
        end)
        say("MONSTRO", cardName .. ": ataque cancelado, " .. name .. " foi para o fundo", "Fundo do baralho de monstros.", color)
        return true
    end

    -- ------------------------------------------------------------------------
    -- CARTA DO PAPAI: ate 3 monstros do descarte, um de cada vez, cada um em um espaco a escolha
    -- ------------------------------------------------------------------------
    KINDS.reviveDiscardMonsters = function(effect, color, cardName)
        cardName = plain(cardName)
        local left, opts = tonumber(effect.amount) or 3, {}
        for _, m in ipairs(Slots.free()[1] and FS4.DeckEffects.deadMonsters() or {}) do
            table.insert(opts, { label = "Por em jogo: " .. m.name, kind = "revivePick", targetGuid = m.guid, amount = left })
        end
        if not opts[1] then
            warn(color, cardName, "Nao ha monstro no descarte, ou nenhum espaco livre de ataque.")
            return true
        end
        table.insert(opts, 1, Common.decline("Pronto, mais nenhum"))
        return modal(color, cardName .. " — Monstro do descarte (ate " .. left .. ")", opts)
    end
    KINDS.revivePick = function(effect, color, cardName)
        cardName = plain(cardName)
        local opts = Slots.options({ kind = "revivePlace", targetGuid = effect.targetGuid, amount = effect.amount, mustChoose = true })
        if not opts[1] then return true end
        if #opts == 1 then return KINDS.revivePlace(opts[1], color, cardName) end
        return modal(color, cardName .. " — Em qual espaco?", opts)
    end
    KINDS.revivePlace = function(effect, color, cardName)
        cardName = plain(cardName)
        if Slots.isAttacked(effect.slotId) then return KINDS.revivePick(effect, color, cardName) end
        local there, left = false, (tonumber(effect.amount) or 1) - 1
        for _, m in ipairs(FS4.DeckEffects.deadMonsters()) do there = there or m.guid == effect.targetGuid end
        if not there then return KINDS.reviveDiscardMonsters({ amount = left + 1 }, color, cardName) end
        TableAPI.withCard(effect.targetGuid, "MONSTER", function(card)
            say("MONSTRO", cardName .. ": " .. nameOf(card, "Monstro") .. " voltou no Slot " .. Slots.put(card, effect.slotId), "Escolha de " .. label(color) .. ".", color)
        end)
        if left > 0 then
            Wait.time(function() if FS4.DeckEffects.deadMonsters()[1] then KINDS.reviveDiscardMonsters({ amount = left }, color, cardName) end end, 0.9)
        end
        return true
    end

    -- ------------------------------------------------------------------------
    -- BOLA DA AMIZADE: guarda um monstro e depois o solta
    -- ------------------------------------------------------------------------
    -- Duas cartas no mesmo lugar viram um baralho no TTS. O monstro guardado fica travado fora da mesa,
    -- e o nome dele aparece ao passar o mouse na Bola
    local HOLD_POS = { x = 0, y = -4, z = 70 }
    local function ballNote(guid, monster)
        local ball = getObjectFromGUID(guid)
        if not valid(ball) then return end
        local text = (ball.getDescription() or ""):gsub("^%[Embaixo: [^%]]*%]\n?", "")
        ball.setDescription(monster and "[Embaixo: " .. monster.name .. "]\n" .. text or text)
    end
    KINDS.friendBall = function(effect, color, cardName)
        if not valid(getObjectFromGUID(effect.cardGuid)) then return true end -- copia da Carta "?": nao ha carta para guardar embaixo
        local inside, opts = D().treasureKeep.balls[effect.cardGuid], {}
        if inside then
            opts = Slots.options({ kind = "friendBallDrop", cardGuid = effect.cardGuid, mustChoose = true }, "Soltar em: ")
            if #opts == 1 then return KINDS.friendBallDrop(opts[1], color, cardName) end
            if not opts[1] then return nothingToDo(effect.cardGuid, color, cardName, "Todos os espacos de monstro estao sendo atacados.") end
            return modal(color, plain(cardName) .. " — Soltar " .. inside.name, opts)
        end
        for _, m in ipairs(monsters()) do
            if not Slots.isAttacked(m.slotId) then table.insert(opts, { label = "Guardar: " .. m.name, kind = "friendBallCatch", slotId = m.slotId, targetGuid = m.guid, cardGuid = effect.cardGuid, mustChoose = true }) end
        end
        if not opts[1] then return nothingToDo(effect.cardGuid, color, cardName, "Nao ha monstro sem ataque para guardar.") end
        return modal(color, plain(cardName) .. " — Guardar qual monstro?", opts)
    end
    KINDS.friendBallCatch = function(effect, color, cardName)
        local balls = D().treasureKeep.balls
        if balls[effect.cardGuid] or Slots.isAttacked(effect.slotId) or not Slots.withCard(effect.slotId, effect.targetGuid, function(card)
            balls[effect.cardGuid] = { guid = effect.targetGuid, name = nameOf(card, "Monstro") }
            card.setLock(true)
            card.setPosition({ HOLD_POS.x + 4 * effect.slotId, HOLD_POS.y, HOLD_POS.z })
            ballNote(effect.cardGuid, balls[effect.cardGuid])
            say("MONSTRO", plain(cardName) .. ": guardou " .. balls[effect.cardGuid].name, "Esta embaixo da carta. Ative de novo para solta-lo.", color)
        end) then return KINDS.friendBall(effect, color, cardName) end
        Wait.time(function() Slots.refill(effect.slotId) end, 0.6)
        return true
    end
    KINDS.friendBallDrop = function(effect, color, cardName)
        local balls = D().treasureKeep.balls
        local inside = balls[effect.cardGuid]
        if not inside or Slots.isAttacked(effect.slotId) then return KINDS.friendBall(effect, color, cardName) end
        balls[effect.cardGuid] = nil
        ballNote(effect.cardGuid, nil)
        local card, active = getObjectFromGUID(inside.guid), D().activeColor
        if not valid(card) then warn(color, cardName, "O monstro guardado saiu de baixo da carta.") return true end
        card.setLock(false)
        local p = FS4.Config.MONSTER_SLOTS[effect.slotId].pos
        card.setPosition({ p.x, p.y + 1.5, p.z }) -- sai de fora da mesa: aparece em cima do espaco e so desce
        Slots.put(card, effect.slotId)
        say("MONSTRO", plain(cardName) .. ": soltou " .. inside.name, label(active) .. " deve atacar esse monstro.", active)
        FS4.Combat.requireAttackOn({ inside.guid }, active, plain(cardName))
        return true
    end
    -- A Bola saiu de jogo: a carta que estava embaixo vai para o descarte
    function MonsterSlotEffects.watchBalls()
        for guid, inside in pairs(D().treasureKeep.balls) do
            local ball = getObjectFromGUID(guid)
            if not (valid(ball) and (TableAPI.isMoving(ball) or FS4.CardButtons.findCardOwner(ball))) then
                D().treasureKeep.balls[guid] = nil
                ballNote(guid, nil)
                local card = getObjectFromGUID(inside.guid)
                if valid(card) then card.setLock(false) TableAPI.discardCard(card, "MONSTER", true) end
                return
            end
        end
    end

    -- ------------------------------------------------------------------------
    -- RUSHAR O CHEFE!
    -- ------------------------------------------------------------------------
    -- Tira do topo tudo o que vier antes do 2o chefe; os chefes esperam no topo do
    -- baralho ate o jogador escolher os slots (se a partida for salva no meio, nada se perde)
    local function isBoss(guid)
        local db, base = FS4.CardsDB[guid], type(MONSTROS) == "table" and MONSTROS[guid] or nil
        return db ~= nil and db.tipo == "MONSTRO" and base ~= nil and (tonumber(base.almas) or 0) >= 1
    end
    KINDS.bossRush = function(effect, color, cardName)
        local bosses = effect.bosses or {}
        TableAPI.ensureDeckAvailable("MONSTER", function(deck)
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
                    return FS4.DeckLook.takeFromDeck("MONSTER", rest[i], function(card) TableAPI.discardCard(card, "MONSTER", true) end, nextCard)
                end
                local names = {}
                for _, guid in ipairs(bosses) do table.insert(names, catalogName(guid)) end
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
            D().bossRushOpen = nil
            FS4.DeckLook.hold("MONSTER", -1)
            for i = 1, 5 do Slots.refill(i) end
        end
        if not guid then
            finish()
            return FS4.Combat.requireAttackOn(effect.bosses, color, cardName)
        end
        local opts = Slots.options({ kind = "bossRushPlace", bosses = effect.bosses, index = effect.index, rushName = cardName, onClose = true })
        if #opts == 0 then
            finish()
            warn(color, "Sem slot livre", "Os chefes ficaram no topo do baralho de Monstros.")
            return true
        end
        D().bossRushOpen = true
        return modal(color, cardName .. " — Onde colocar " .. catalogName(guid), opts)
    end
    KINDS.bossRushPlace = function(effect, color)
        FS4.DeckLook.takeFromDeck("MONSTER", effect.bosses[effect.index], function(card) Slots.put(card, effect.slotId) end, function()
            Wait.time(function()
                KINDS.bossRushAsk({ bosses = effect.bosses, index = effect.index + 1 }, color, effect.rushName)
                FS4.HUD.refreshAll()
            end, 0.6)
        end)
        return true
    end

    FS4.MonsterSlotEffects = MonsterSlotEffects
end
