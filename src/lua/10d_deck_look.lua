-- ============================================================================
-- 10d_deck_look.lua — Olhar / revelar cartas de baralhos e maos
-- Mostra COPIAS temporarias das cartas, flutuando sobre a area de quem olha e escondidas dos
-- outros jogadores. O baralho so e mexido quando a pessoa confirma na janela: se alguem cair
-- ou a partida for salva no meio, nenhuma carta se perde.
-- ============================================================================

FS4 = FS4 or {}

do
    local Look = {}
    local KINDS = FS4.CardEngine.KINDS

    Look.MAX_CARDS = 15
    local ALL_DECKS = { "LOOT", "TREASURE", "MONSTER", "ROOM" }
    local DEST_LABEL = {
        TOP = "Topo", BOTTOM = "Fundo", DISCARD = "Descarte", HAND = "Sua mao", SLOT = "Por na mesa",
        GIVE = "Outro jogador", CURSE = "Dar a alguem", KEEP = "Deixar", STEAL = "Roubar"
    }
    local MOVE_DELAY = 0.3
    local HOLD_LIMIT = 60 -- segundos que uma compra espera alguem devolver as cartas

    local busy = {}       -- [deckKey] = quantas devolucoes estao em andamento

    local function looks()
        local d = FS4.State.data
        if type(d.looks) ~= "table" then d.looks = {} end
        if type(d.lookQueue) ~= "table" then d.lookQueue = {} end
        return d.looks, d.lookQueue
    end

    local function deckName(deckKey) return FS4.Config.DECKS[deckKey].nome end

    local function nameOf(guid, fallback)
        local db = guid and FS4.CardsDB and FS4.CardsDB[guid] or nil
        if db and db.nome and db.nome ~= "" then return db.nome end
        return (fallback and fallback ~= "") and fallback or "Carta"
    end

    -- ------------------------------------------------------------------------
    -- COPIAS NA MESA
    -- ------------------------------------------------------------------------
    local function displayPos(color, index, total)
        local pontos = type(PONTOS) == "table" and PONTOS[color] or nil
        if not pontos then return nil end
        local x, z = 0, 0
        for i = 1, 14 do x, z = x + pontos[i][1] / 14, z + pontos[i][3] / 14 end
        local yaw = math.rad((FS4.Config.COLOR_INFO[color].rotY or 180) - 180)
        local perRow = 5
        local row = math.floor((index - 1) / perRow)
        local inRow = math.min(perRow, total - row * perRow)
        local side = ((index - 1) % perRow - (inRow - 1) / 2) * 3.5
        local ahead = (total > perRow) and (2.5 - row * 5) or 0
        return { x + side * math.cos(yaw) + ahead * math.sin(yaw), 7.5, z - side * math.sin(yaw) + ahead * math.cos(yaw) }
    end

    local function faceUp(color) return { 0, FS4.Config.COLOR_INFO[color].rotY or 180, 0 } end

    local function hideFromOthers(obj, viewer)
        local others = {}
        for _, c in ipairs(FS4.Config.COLORS) do if c ~= viewer then table.insert(others, c) end end
        local ok = pcall(function() obj.setHiddenFrom(others) end)
        table.insert(others, "Grey") -- espectadores
        pcall(function() obj.setHiddenFrom(others) end)
        return ok
    end

    Look.hideFromOthers = hideFromOthers

    local function destroyCopies(look)
        for _, c in ipairs(look.cards) do
            local copy = c.copyGuid and getObjectFromGUID(c.copyGuid) or nil
            if FS4.TableAPI.isValid(copy) then copy.destruct() end
            c.copyGuid = nil
        end
    end

    local function arrangeCopies(color, look)
        for i, c in ipairs(look.cards) do
            local copy = c.copyGuid and getObjectFromGUID(c.copyGuid) or nil
            local pos = displayPos(color, i, #look.cards)
            if FS4.TableAPI.isValid(copy) and pos then copy.setPositionSmooth(pos, false, true) end
        end
    end

    local function spawnCopy(color, look, card, index, data)
        local pos = displayPos(color, index, #look.cards)
        if type(data) ~= "table" or not pos then return end
        local copyData = {}
        for k, v in pairs(data) do copyData[k] = v end
        copyData.GUID = nil
        copyData.LuaScript, copyData.LuaScriptState, copyData.XmlUI = "", "", ""
        copyData.Locked, copyData.Hands = true, false
        copyData.GMNotes = "FS4_COPIA"
        local rot = faceUp(color)
        pcall(function()
            spawnObjectData({
                data = copyData,
                position = pos,
                rotation = { rot[1], rot[2], 180 }, -- nasce virada; so mostra a frente depois de escondida
                callback_function = function(obj)
                    if looks()[color] ~= look then obj.destruct() return end
                    card.copyGuid = obj.getGUID()
                    obj.setLock(true)
                    if look.public or hideFromOthers(obj, color) then obj.setRotation(rot) end
                    arrangeCopies(color, look)
                end
            })
        end)
    end

    -- Dados (para copiar) das cartas pedidas de um baralho; o topo e a primeira
    local function readTop(deckKey, amount)
        local deck = FS4.TableAPI.getDeckObject(deckKey)
        if not FS4.TableAPI.isValid(deck) then return {}, {} end
        if deck.tag ~= "Deck" then
            local g = deck.getGUID()
            return { { guid = g, name = FS4.TableAPI.getCardDisplayName(deck, "Carta"), deckKey = deckKey } }, { [g] = deck.getData() }
        end
        local cards, wanted, data = {}, {}, {}
        for i, info in ipairs(deck.getObjects() or {}) do
            if i > amount then break end
            table.insert(cards, { guid = info.guid, name = nameOf(info.guid, info.name), deckKey = deckKey })
            wanted[info.guid] = true
        end
        for _, cd in ipairs(deck.getData().ContainedObjects or {}) do
            if wanted[cd.GUID] and not data[cd.GUID] then data[cd.GUID] = cd end
        end
        return cards, data
    end

    -- ------------------------------------------------------------------------
    -- ABRIR
    -- opts: title, deckKey+amount | deckKeys (topo de cada um) | handOf (cor)
    --   dests = destinos permitidos por carta (o 1o e o inicial)
    --   pick  = { dest, rest, optional } quando so UMA carta vai para um destino diferente
    --   reorder, public, giveColor, before, after
    -- ------------------------------------------------------------------------
    local function show(color, opts)
        local cards, data = {}, {}
        if opts.handOf then
            for _, h in ipairs(FS4.Combat.getHandLootCards(opts.handOf)) do
                if #cards < Look.MAX_CARDS then
                    local obj = getObjectFromGUID(h.guid)
                    table.insert(cards, { guid = h.guid, name = h.name })
                    data[h.guid] = FS4.TableAPI.isValid(obj) and obj.getData() or nil
                end
            end
        else
            for _, dk in ipairs(opts.deckKeys or { opts.deckKey }) do
                local c, d = readTop(dk, opts.deckKeys and 1 or math.min(Look.MAX_CARDS, tonumber(opts.amount) or 1))
                for _, x in ipairs(c) do table.insert(cards, x) end
                for g, x in pairs(d) do data[g] = x end
            end
        end
        if #cards == 0 then
            FS4.Notifier.warnPlayer(color, opts.handOf and "Mao vazia" or "Baralho vazio", tostring(opts.title) .. ": nao ha cartas para olhar.")
            if opts.after then FS4.CardEngine.runEffectDef(opts.after, color, opts.title) end
            return
        end

        local look = {
            title = opts.title, cards = cards, dests = opts.dests, pick = opts.pick, reorder = opts.reorder and #cards > 1,
            public = opts.public, giveColor = opts.giveColor, handOf = opts.handOf, after = opts.after
        }
        for i, c in ipairs(cards) do
            local db = FS4.CardsDB and FS4.CardsDB[c.guid] or {}
            c.dest = opts.pick and opts.pick.rest or opts.dests[1]
            if opts.pick and not opts.pick.optional and i == 1 then c.dest = opts.pick.dest end
            -- Cartas de certo tipo tem destino obrigatorio (ex: maldicoes da Vela Preta)
            if opts.match and (db.tipo == opts.match or db.subtipo == opts.match) then c.dest = opts.matchDest; c.fixed = true end
            if opts.pick and opts.pick.onlyType and db.tipo ~= opts.pick.onlyType then c.fixed = true end
        end
        looks()[color] = look
        for i, c in ipairs(cards) do spawnCopy(color, look, c, i, data[c.guid]) end

        local whose = opts.handOf and ("a mao de " .. FS4.Config.getPlayerLabel(opts.handOf))
            or (opts.deckKeys and "o topo de cada baralho" or (tostring(#cards) .. " carta(s) do topo de " .. deckName(opts.deckKey)))
        FS4.Notifier.notify({
            category = "TRIGGER",
            title = FS4.Config.getPlayerLabel(color) .. (opts.public and " revelou " or " esta olhando ") .. whose,
            reason = "Motivo: " .. tostring(opts.title) .. ".",
            color = color
        })
        if FS4.HUD and FS4.HUD.refreshLookForColor then FS4.HUD.refreshLookForColor(color) end
    end

    function Look.open(color, opts)
        if not FS4.Config.isValidPlayerColor(color) then return false end
        local open, queue = looks()
        if open[color] then
            queue[color] = queue[color] or {}
            table.insert(queue[color], opts)
            return true
        end
        if opts.deckKey then
            -- Embaralha o descarte de volta se o baralho acabou e espera quem ja esta olhando nele
            FS4.TableAPI.ensureDeckAvailable(opts.deckKey, function()
                if looks()[color] then return Look.open(color, opts) end
                show(color, opts)
            end)
        else
            show(color, opts)
        end
        return true
    end

    -- ------------------------------------------------------------------------
    -- BOTOES DA JANELA
    -- ------------------------------------------------------------------------
    function Look.move(color, index, delta)
        local look = looks()[color]
        local other = index + delta
        if not look or not look.reorder or not look.cards[index] or not look.cards[other] then return false end
        look.cards[index], look.cards[other] = look.cards[other], look.cards[index]
        arrangeCopies(color, look)
        FS4.HUD.refreshLookForColor(color)
        return true
    end

    function Look.toggle(color, index)
        local look = looks()[color]
        local card = look and look.cards[index]
        if not card or card.fixed then return false end
        if look.pick then
            local was = card.dest == look.pick.dest
            if was and not look.pick.optional then return false end
            for _, c in ipairs(look.cards) do if not c.fixed then c.dest = look.pick.rest end end
            if not was then card.dest = look.pick.dest end
        else
            local n = 1
            for i, dest in ipairs(look.dests) do if dest == card.dest then n = i end end
            card.dest = look.dests[n % #look.dests + 1]
        end
        FS4.HUD.refreshLookForColor(color)
        return true
    end

    function Look.destLabel(look, card)
        if card.dest == "GIVE" and look.giveColor then return FS4.Config.getColorName(look.giveColor) end
        return DEST_LABEL[card.dest] or ""
    end

    function Look.canToggle(look, card)
        return not card.fixed and (look.pick ~= nil or #(look.dests or {}) > 1)
    end

    -- ------------------------------------------------------------------------
    -- DEVOLVER
    -- ------------------------------------------------------------------------
    local function deckOrder(deckKey)
        local deck = FS4.TableAPI.getDeckObject(deckKey)
        local order = {}
        if FS4.TableAPI.isValid(deck) then
            if deck.tag == "Deck" then
                for i, info in ipairs(deck.getObjects() or {}) do order[info.guid] = i end
            else
                order[deck.getGUID()] = 1
            end
        end
        return order, deck
    end

    -- Tira UMA carta do baralho e entrega a place(card). Sem a carta la dentro, segue adiante.
    local function takeFromDeck(deckKey, guid, place, done)
        local order, deck = deckOrder(deckKey)
        if not order[guid] then return done() end
        if deck.tag ~= "Deck" then
            place(deck)
            return Wait.time(done, MOVE_DELAY)
        end
        local dp, rot = deck.getPosition(), deck.getRotation()
        local ok = pcall(function()
            deck.takeObject({
                guid = guid,
                position = { dp.x, dp.y + 3, dp.z },
                rotation = { rot.x, rot.y, rot.z },
                smooth = false,
                callback_function = function(card)
                    if FS4.TableAPI.isValid(card) then FS4.Notifier.guard("Devolver carta olhada", place, card) end
                    Wait.time(done, MOVE_DELAY)
                end
            })
        end)
        if not ok then done() end
    end
    Look.takeFromDeck = takeFromDeck
    Look.deckOrder = deckOrder

    -- Poe uma carta que esta na mesa ou no descarte como a carta numero position a partir do topo
    function Look.insertAt(deckKey, guid, position, done)
        local above, order = {}, deckOrder(deckKey)
        for g, i in pairs(order) do if i < position then above[i] = g end end
        -- Espera a carta terminar de cair no descarte
        Wait.time(function()
            local found = FS4.TableAPI.withCard(guid, deckKey, function(card)
                FS4.TableAPI.putInDeck(card, deckKey, false)
                -- Ela entra em cima; as que estavam no topo voltam por cima dela, uma por vez
                local i = #above + 1
                local function nextCard()
                    i = i - 1
                    if not above[i] then return done() end
                    takeFromDeck(deckKey, above[i], function(c) FS4.TableAPI.putInDeck(c, deckKey, false) end, nextCard)
                end
                Wait.time(nextCard, 0.3)
            end)
            if not found then done() end
        end, 0.5)
    end

    -- Segura as compras deste baralho enquanto um efeito mexe nele (delta +1 segura, -1 solta)
    function Look.hold(deckKey, delta) busy[deckKey] = math.max(0, (busy[deckKey] or 0) + delta) end

    local function runSteps(steps, done)
        local i = 0
        local function nextStep()
            i = i + 1
            if not steps[i] then return done() end
            steps[i](nextStep)
        end
        nextStep()
    end

    local function dealTo(card, color)
        local ok = pcall(function() card.deal(1, color) end)
        if not ok then
            local hand = Player[color].getHandTransform()
            card.setPosition({ hand.position.x, hand.position.y, hand.position.z })
        end
    end

    local function returnToDeck(color, look, deckKey, done)
        local steps, tops, slotCard, curses = {}, {}, nil, {}
        local function step(guid, place)
            table.insert(steps, function(nextStep) takeFromDeck(deckKey, guid, place, nextStep) end)
        end
        local single = select(2, deckOrder(deckKey))
        local onlyCard = FS4.TableAPI.isValid(single) and single.tag ~= "Deck"

        for _, c in ipairs(look.cards) do
            if c.deckKey == deckKey then
                if c.dest == "TOP" then
                    table.insert(tops, c.guid)
                elseif c.dest == "BOTTOM" then
                    if not onlyCard then step(c.guid, function(card) FS4.TableAPI.putInDeck(card, deckKey, true) end) end
                elseif c.dest == "DISCARD" then
                    step(c.guid, function(card) FS4.TableAPI.discardCard(card, deckKey, true) end)
                elseif c.dest == "HAND" then
                    step(c.guid, function(card) dealTo(card, color) end)
                elseif c.dest == "GIVE" then
                    step(c.guid, function(card) dealTo(card, look.giveColor) end)
                elseif c.dest == "SLOT" then
                    slotCard = c.guid
                elseif c.dest == "CURSE" then
                    table.insert(curses, c)
                end
            end
        end

        -- O que fica no topo so e mexido se a ordem mudou (a ultima a entrar fica em cima)
        local order, last, changed = deckOrder(deckKey), 0, false
        for _, g in ipairs(tops) do
            if order[g] then
                if order[g] < last then changed = true end
                last = order[g]
            end
        end
        if changed then
            for i = #tops, 1, -1 do step(tops[i], function(card) FS4.TableAPI.putInDeck(card, deckKey, false) end) end
        end
        if slotCard and not onlyCard then step(slotCard, function(card) FS4.TableAPI.putInDeck(card, deckKey, false) end) end

        busy[deckKey] = (busy[deckKey] or 0) + 1
        runSteps(steps, function()
            Wait.time(function()
                busy[deckKey] = math.max(0, (busy[deckKey] or 1) - 1)
                if changed then
                    local now, wrong = deckOrder(deckKey), false
                    for i, g in ipairs(tops) do if now[g] and now[g] ~= i then wrong = true end end
                    if wrong and not slotCard then
                        FS4.Notifier.warnPlayer(color, "Confira a ordem", "O TTS pode ter devolvido as cartas de " .. deckName(deckKey) .. " em outra ordem. Confira com Search no baralho.")
                    end
                end
                for _, c in ipairs(curses) do
                    FS4.CardEngine.openTargetPicker(color, look.title .. ": " .. c.name, { kind = "giveDeckCurse", cardGuid = c.guid, deckKey = deckKey }, "choosePlayer")
                end
                if slotCard then FS4.CardEngine.executeEffect({ kind = "placeLookedTop", deckKey = deckKey }, color, look.title) end
                done()
            end, MOVE_DELAY)
        end)
    end

    function Look.confirm(color)
        local open, queue = looks()
        local look = open[color]
        if not look then return false end
        open[color] = nil
        destroyCopies(look)
        if FS4.HUD and FS4.HUD.refreshLookForColor then FS4.HUD.refreshLookForColor(color) end

        local keys, seen = {}, {}
        for _, c in ipairs(look.cards) do
            if c.deckKey and not seen[c.deckKey] then seen[c.deckKey] = true; table.insert(keys, c.deckKey) end
            if c.dest == "STEAL" then
                FS4.CardEngine.executeEffect({ kind = "stealCardGuid", targetGuid = c.guid, victimColor = look.handOf }, color, look.title)
                if look.after then look.after.stole = true end
            end
        end
        local left = #keys
        local function finished()
            left = left - 1
            if left > 0 then return end
            if look.after then FS4.CardEngine.runEffectDef(look.after, color, look.title) end
            if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
        end
        for _, dk in ipairs(keys) do returnToDeck(color, look, dk, finished) end
        if #keys == 0 then left = 1; finished() end

        local nextLook = queue[color] and queue[color][1] and table.remove(queue[color], 1) or nil
        if nextLook then Look.open(color, nextLook) end
        return true
    end

    -- ------------------------------------------------------------------------
    -- COMPRAS ESPERAM: quem olha decide antes de alguem comprar daquele baralho
    -- ------------------------------------------------------------------------
    local function holder(deckKey)
        for color, look in pairs((looks())) do
            for _, c in ipairs(look.cards) do if c.deckKey == deckKey then return color end end
        end
        return nil
    end

    function Look.isHeld(deckKey)
        return (busy[deckKey] or 0) > 0 or holder(deckKey) ~= nil
    end

    function Look.whenFree(deckKey, fn)
        local waited, warned = 0, false
        local function check()
            if not Look.isHeld(deckKey) or waited >= HOLD_LIMIT then return fn() end
            local who = holder(deckKey)
            if who and not warned then
                warned = true
                FS4.Notifier.notify({
                    category = "SISTEMA",
                    title = "Esperando " .. FS4.Config.getPlayerLabel(who) .. " devolver as cartas",
                    reason = "Motivo: o baralho de " .. deckName(deckKey) .. " esta sendo olhado; a compra acontece em seguida.",
                    color = who
                })
            end
            waited = waited + 0.4
            Wait.time(check, 0.4)
        end
        check()
    end

    -- ------------------------------------------------------------------------
    -- EFEITOS DAS CARTAS
    -- ------------------------------------------------------------------------
    local STYLES = {
        order   = { dests = { "TOP" }, reorder = true },
        view    = { dests = { "TOP" } },
        bottom  = { dests = { "TOP", "BOTTOM" } },
        discard = { dests = { "TOP", "DISCARD" } },
        keep1   = { dests = { "BOTTOM", "TOP" }, pick = { dest = "TOP", rest = "BOTTOM" }, reorder = true },
        toTable = { dests = { "TOP" }, pick = { dest = "SLOT", rest = "TOP", optional = true } }
    }

    -- Olha X cartas do topo. Sem deckKey, o jogador escolhe o baralho (effect.decks limita quais)
    KINDS.lookDeck = function(effect, color, cardName)
        if effect.before then FS4.CardEngine.runEffectDef(effect.before, color, cardName) end
        local amount = tonumber(effect.amount) or 1
        if not effect.deckKey then
            local opts = {}
            for _, dk in ipairs(effect.decks or ALL_DECKS) do
                if dk ~= "ROOM" or FS4.State.data.roomsEnabled then
                    table.insert(opts, { label = "Baralho de " .. deckName(dk), kind = "lookDeck", deckKey = dk, amount = amount, look = effect.look, public = effect.public, after = effect.after })
                end
            end
            return FS4.CardEngine.openChoiceModal(color, cardName .. " — Olhar " .. tostring(amount) .. " do topo", opts)
        end
        local style = STYLES[effect.look or "order"]
        return Look.open(color, {
            title = cardName, deckKey = effect.deckKey, amount = amount, dests = style.dests, pick = style.pick,
            reorder = style.reorder, public = effect.public, after = effect.after
        })
    end

    -- XII. O Enforcado: topo de cada baralho, cada um pode ir para o fundo; depois 2 loots
    KINDS.hangedMan = function(effect, color, cardName)
        return Look.open(color, { title = cardName, deckKeys = FS4.State.data.roomsEnabled and ALL_DECKS or { "LOOT", "TREASURE", "MONSTER" },
            dests = { "TOP", "BOTTOM" }, after = { kind = "drawLoot", amount = tonumber(effect.amount) or 2 } })
    end

    -- Alvo ja escolhido: ownerColor e o dono da mao e casterColor e quem olha
    KINDS.lookHand = function(effect, victim, cardName)
        local viewer = effect.casterColor or victim
        return Look.open(viewer, { title = cardName, handOf = victim, dests = { "KEEP" },
            pick = effect.steal and { dest = "STEAL", rest = "KEEP", optional = true } or nil, after = effect.after })
    end

    KINDS.stealHandLoot = function(effect, victim, cardName)
        return KINDS.lookHand({ casterColor = effect.casterColor, steal = true }, victim, cardName)
    end

    -- XXI. O Mundo
    KINDS.theWorldReveal = function(effect, color, cardName)
        for _, c in ipairs(FS4.State.data.activePlayers or {}) do
            if c ~= color and #FS4.Combat.getHandLootCards(c) > 0 then
                Look.open(color, { title = cardName .. " (" .. FS4.Config.getColorName(c) .. ")", handOf = c, dests = { "KEEP" } })
            end
        end
        FS4.TableAPI.drawLootToPlayer(color, tonumber(effect.amount) or 2)
        return true
    end

    -- Incubo: olhou a mao e pegou uma carta -> da uma das suas em troca
    KINDS.incubusSwap = function(effect, color, cardName)
        if not effect.stole then return true end
        Wait.time(function()
            FS4.CardEngine.executeEffect({ kind = "secondHandPick", destColor = effect.victimColor, page = 0 }, color, cardName)
        end, 0.8)
        return true
    end

    KINDS.incubusLook = function(effect, victim, cardName)
        return KINDS.lookHand({ casterColor = effect.casterColor, steal = true, after = { kind = "incubusSwap", victimColor = victim } }, victim, cardName)
    end

    -- Sacola da Amizade: 1 das 3 na sua mao e o resto na mao do jogador escolhido
    KINDS.friendBag = function(effect, target, cardName)
        return Look.open(effect.casterColor, { title = cardName, deckKey = "LOOT", amount = 3, giveColor = target,
            dests = { "GIVE" }, pick = { dest = "HAND", rest = "GIVE" } })
    end

    -- Tabuleiro Ouija: revela 4 monstros; pode por 1 evento em um slot, o resto vai para o fundo
    KINDS.ouijaBoard = function(_, color, cardName)
        return Look.open(color, { title = cardName, deckKey = "MONSTER", amount = 4, public = true, dests = { "BOTTOM" },
            pick = { dest = "SLOT", rest = "BOTTOM", optional = true, onlyType = "EVENTO_MONSTRO" } })
    end

    -- Vela Preta: revela 6 monstros; maldicoes vao para jogadores e o resto para o fundo em qualquer ordem
    KINDS.blackCandle = function(_, color, cardName)
        return Look.open(color, { title = cardName, deckKey = "MONSTER", amount = 6, public = true, dests = { "BOTTOM" },
            reorder = true, match = "MALDICAO", matchDest = "CURSE" })
    end

    -- Remedios da Mamae / Bomba Bob ao entrar na mesa: revela 10, as que combinam vao para a mao
    KINDS.revealTenKeep = function(effect, color, cardName)
        return Look.open(color, { title = cardName, deckKey = "LOOT", amount = 10, public = true, dests = { "BOTTOM" },
            match = effect.match, matchDest = "HAND" })
    end

    KINDS.giveDeckCurse = function(effect, target, cardName)
        local dest = FS4.TableAPI.freeSpot(target, { 15, 16 })
        local free = not dest and FS4.TableAPI.findFreeItemSlot(target) or nil
        dest = dest or (free and free.pos)
        if not dest then
            FS4.Notifier.warnPlayer(target, "Sem espaco", "Coloque a maldicao na mesa manualmente.")
            return true
        end
        takeFromDeck(effect.deckKey, effect.cardGuid, function(card)
            card.setPosition({ dest.x, dest.y + 0.6, dest.z })
            card.setRotation(faceUp(target))
        end, function() if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end end)
        FS4.Notifier.notify({ category = "TRIGGER", title = cardName .. " foi para " .. FS4.Config.getPlayerLabel(target), reason = "Motivo: Maldicao revelada do baralho de Monstros.", color = target })
        return true
    end

    -- A carta escolhida ja esta no topo do baralho: vai para a Sala ou para um slot fora da luta
    KINDS.placeLookedTop = function(effect, color, cardName)
        if effect.deckKey == "ROOM" then return FS4.Rooms.swapRoom(color, "Motivo: " .. cardName .. ".") end
        if effect.slotId then
            FS4.MonsterSlots.draw(effect.slotId)
            return true
        end
        local opts = FS4.MonsterSlots.options({ kind = "placeLookedTop", deckKey = "MONSTER" })
        if #opts == 0 then
            FS4.Notifier.warnPlayer(color, "Sem slot livre", "A carta ficou no topo do baralho de Monstros.")
            return true
        end
        return FS4.CardEngine.openChoiceModal(color, cardName .. " — Onde colocar", opts)
    end

    FS4.DeckLook = Look
end

function FS4_UI_LookMove(player, _, id)
    local dir, color, idx = string.match(tostring(id or ""), "^fs4_look_(%a+)_([A-Za-z]+)_(%d+)$")
    if color then FS4.DeckLook.move(color, tonumber(idx), dir == "up" and -1 or 1) end
end

function FS4_UI_LookDest(player, _, id)
    local color, idx = string.match(tostring(id or ""), "^fs4_look_dest_([A-Za-z]+)_(%d+)$")
    if color then FS4.DeckLook.toggle(color, tonumber(idx)) end
end

function FS4_UI_LookConfirm(player, _, id)
    local color = string.match(tostring(id or ""), "([A-Za-z]+)$")
    if color then FS4.DeckLook.confirm(color) end
end
