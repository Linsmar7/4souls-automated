-- ============================================================================
-- 10i_treasure_table.lua — Tesouros que mexem na mesa e reagem a dados, turnos e mortes (etapa 8c)
-- d.treasureKeep = o que dura entre turnos; d.treasureTurn = o que acaba com o turno. Os dois vao no save.
-- ============================================================================

FS4 = FS4 or {}

do
    local Treasures = FS4.Treasures
    local CardEngine = FS4.CardEngine
    local KINDS = CardEngine.KINDS
    local DEFS = FS4.CustomCards.DEFS
    local UNDEFINED, FRIEND_BALL, FRUIT_CAKE = "529d4e", "77d4fb", "8182f8"
    local SACRED_HEART, TELEPATHY, DADS_COIN, LOST_PAGE = "85ec47", "1b900e", "d6a951", "f52fb7"

    local function D() return FS4.State.data end
    local function label(c) return FS4.Config.getPlayerLabel(c) end
    local function colorName(c) return FS4.Config.getColorName(c) end
    local function valid(o) return FS4.TableAPI.isValid(o) end
    local function plain(name) return (tostring(name):gsub(" — .*$", "")) end
    local function nameOf(card, def) return FS4.TableAPI.getCardDisplayName(card, def or "Carta") end
    local function has(color, guid)
        if not CardEngine.isAround(guid) then return false end
        return CardEngine.hasBoardGuid(color, guid)
    end
    local function isAlive(color) return FS4.TableAPI.getLife(color) > 0 end
    local function everyone(from) return FS4.GroupFights.turnOrderFrom(from or D().activeColor) end
    local function modal(color, title, opts) return CardEngine.openChoiceModal(color, title, opts) end
    local function warn(color, title, text) FS4.Notifier.warnPlayer(color, plain(title), text) end
    local function say(category, title, reason, color)
        FS4.Notifier.notify({ category = category, title = title, reason = "Motivo: " .. reason, color = color })
    end
    local nothingToDo, destroySelf, onActivate, monsterSlots = Treasures.nothingToDo, Treasures.destroySelf, Treasures.onActivate, Treasures.monsterSlots

    -- Itens nao eternos de um jogador, sem maldicoes
    local function itemsOf(color) return FS4.Combat.withoutCurses(FS4.Combat.getDestroyableItems(color)) end
    Treasures.itemsOf = itemsOf
    local function findItem(color, guid)
        for _, it in ipairs(itemsOf(color)) do if it.guid == guid then return it end end
        return nil
    end
    local function shopCards()
        local list = {}
        for i = 1, 5 do
            local card = FS4.Shop.getCardInSlot(i)
            if valid(card) and card.tag == "Card" then table.insert(list, { slotId = i, guid = card.getGUID(), name = nameOf(card, "Tesouro") }) end
        end
        return list
    end
    Treasures.shopCards = shopCards
    local function anyRollWaiting()
        for _, it in ipairs(FS4.Stack.getItems()) do if it.type == "ROLAGEM" then return true end end
        return false
    end

    -- ------------------------------------------------------------------------
    -- MANUAL DO MONSTRO: o jogador ativo deve atacar aquele monstro neste turno, se puder
    -- ------------------------------------------------------------------------
    onActivate("363693", function(ctx) KINDS.manualAsk({ cardGuid = ctx.guid }, ctx.ownerColor, ctx.name) end)
    KINDS.manualAsk = function(effect, color, cardName)
        local opts = {}
        for _, m in ipairs(monsterSlots()) do
            if FS4.MonstersExtra.canBeAttacked(m.guid) then table.insert(opts, { label = m.name .. " (espaco " .. m.slotId .. ")", kind = "manualPick", targetGuid = m.guid, itemName = m.name, cardGuid = effect.cardGuid, mustChoose = true }) end
        end
        if not opts[1] then return nothingToDo(effect.cardGuid, color, cardName, "Nao ha monstro que possa ser atacado.") end
        return modal(color, plain(cardName) .. " — Qual monstro deve ser atacado?", opts)
    end
    KINDS.manualPick = function(effect, color, cardName)
        for _, m in ipairs(monsterSlots()) do
            if m.guid == effect.targetGuid then
                D().treasureTurn.book = m.guid
                say("MONSTRO", plain(cardName) .. ": " .. label(D().activeColor) .. " deve atacar " .. m.name .. "!", "Neste turno, se ainda puder atacar.", D().activeColor)
                FS4.HUD.refreshAll()
                return true
            end
        end
        return KINDS.manualAsk(effect, color, cardName)
    end
    -- Monstro que o Manual mandou atacar e que ainda esta em jogo: guid, nome
    function Treasures.getBookTarget()
        local guid = D().treasureTurn.book
        for _, m in ipairs(guid and monsterSlots() or {}) do
            if m.guid == guid and FS4.MonstersExtra.canBeAttacked(guid) then return guid, m.name end
        end
        return nil
    end
    function Treasures.onAttackDeclared(guid)
        if guid and guid == D().treasureTurn.book then D().treasureTurn.book = nil end
    end

    -- ------------------------------------------------------------------------
    -- TROCAS: Isca, Dedo!
    -- ------------------------------------------------------------------------
    -- Cada carta vai para o lugar da outra. Trocar nao e ganhar
    function Treasures.swapCards(guidA, colorA, guidB, colorB, cardName)
        local a, b = getObjectFromGUID(guidA), getObjectFromGUID(guidB)
        if not valid(a) or not valid(b) then return false end
        local pa, pb, ra, rb = a.getPosition(), b.getPosition(), a.getRotation(), b.getRotation()
        CardEngine.receivedNotGained(guidA, colorB)
        CardEngine.receivedNotGained(guidB, colorA)
        -- A carta girada continua girada na mesa do outro
        local turn = FS4.Config.COLOR_INFO[colorB].rotY - FS4.Config.COLOR_INFO[colorA].rotY
        a.setPositionSmooth({ pb.x, pb.y + 0.6, pb.z }, false, false)
        b.setPositionSmooth({ pa.x, pa.y + 1.4, pa.z }, false, false)
        a.setRotationSmooth({ 0, (ra.y + turn) % 360, FS4.TableAPI.sideZ(a) }, false, false)
        b.setRotationSmooth({ 0, (rb.y - turn) % 360, FS4.TableAPI.sideZ(b) }, false, false)
        say("TRIGGER", plain(cardName) .. ": " .. nameOf(a) .. " por " .. nameOf(b), label(colorA) .. " e " .. label(colorB) .. " trocaram de item.", colorA)
        Wait.time(function() FS4.CardButtons.refreshAll() FS4.TreasuresExtra.syncLifeBonus() FS4.Combat.refreshAttackCounters() end, 1)
        return true
    end

    onActivate("769a3d", function(ctx) KINDS.decoyAsk({ cardGuid = ctx.guid }, ctx.ownerColor, ctx.name) end)
    KINDS.decoyAsk = function(effect, color, cardName)
        local opts, card = {}, getObjectFromGUID(effect.cardGuid)
        if not valid(card) or FS4.CardButtons.findCardOwner(card) ~= color then return true end -- copia da Carta "?", ou a Isca ja saiu
        for _, c in ipairs(FS4.Combat.playersAfter(color)) do
            for _, it in ipairs(itemsOf(c)) do
                table.insert(opts, { label = "Trocar por: " .. it.name .. " (" .. colorName(c) .. ")", kind = "decoyPick", targetGuid = it.guid, victimColor = c, cardGuid = effect.cardGuid, mustChoose = true })
            end
        end
        if not opts[1] then return nothingToDo(effect.cardGuid, color, cardName, "Nenhum outro jogador tem item nao eterno.") end
        return modal(color, plain(cardName) .. " — Trocar por qual item?", opts)
    end
    KINDS.decoyPick = function(effect, color, cardName)
        local card = getObjectFromGUID(effect.cardGuid)
        if not findItem(effect.victimColor, effect.targetGuid) or not valid(card) or FS4.CardButtons.findCardOwner(card) ~= color then return KINDS.decoyAsk(effect, color, cardName) end
        return Treasures.swapCards(effect.cardGuid, color, effect.targetGuid, effect.victimColor, cardName)
    end

    -- ------------------------------------------------------------------------
    -- INDEFINIDO: copia de um item da Loja ate o comeco do proximo turno do dono
    -- ------------------------------------------------------------------------
    onActivate(UNDEFINED, function(ctx) KINDS.undefinedAsk({ cardGuid = ctx.guid }, ctx.ownerColor, ctx.name) end)
    KINDS.undefinedAsk = function(effect, color, cardName)
        local opts = {}
        for _, it in ipairs(shopCards()) do table.insert(opts, { label = "Copiar: " .. it.name, kind = "undefinedPick", targetGuid = it.guid, cardGuid = effect.cardGuid, mustChoose = true }) end
        if not opts[1] then return nothingToDo(effect.cardGuid, color, cardName, "Nao ha item na Loja para copiar.") end
        return modal(color, plain(cardName) .. " — Copiar item da Loja", opts)
    end
    KINDS.undefinedPick = function(effect, color, cardName)
        for _, it in ipairs(shopCards()) do
            if it.guid == effect.targetGuid then
                KINDS.becomeCopy({ targetGuid = it.guid, cardGuid = effect.cardGuid, glitch = true }, color, plain(cardName))
                return CardEngine.executeEffect({ kind = "rechargeSelf", cardGuid = effect.cardGuid }, color, plain(cardName))
            end
        end
        return KINDS.undefinedAsk(effect, color, cardName)
    end
    local function isUndefined(guid)
        local d = D()
        return (d.copiedItems[guid] or d.permanentCopies[guid] or guid) == UNDEFINED
    end
    -- Uma copia temporaria continua valendo? (Starter.watch). Fora da mesa, a carta volta a ser ela mesma
    function Treasures.keepsCopy(guid)
        if not isUndefined(guid) then return false end
        local card = getObjectFromGUID(guid)
        if not valid(card) then return false end
        return (type(card.held_by_color) == "string" and card.held_by_color ~= "") or card.isSmoothMoving() or FS4.CardButtons.findCardOwner(card) ~= nil
    end
    -- Antes da recarga e dos efeitos de inicio de turno
    function Treasures.beforeTurnStart(color)
        for _, e in ipairs(CardEngine.scanPlayerBoard(color)) do if isUndefined(e.realGuid) then FS4.StarterItems.stopCopying(e.realGuid) end end
    end
    KINDS.mayDiscardShopItem = function(_, color, cardName)
        local opts = {}
        for _, it in ipairs(shopCards()) do table.insert(opts, { label = "Descartar: " .. it.name, kind = "mayDiscardShopPick", slotId = it.slotId, targetGuid = it.guid }) end
        if not opts[1] then return true end
        table.insert(opts, { label = "Nao descartar nada", kind = "nothing", onClose = true })
        return modal(color, plain(cardName) .. " — Descartar item da Loja?", opts)
    end
    KINDS.mayDiscardShopPick = function(effect, color, cardName)
        local card = FS4.Shop.getCardInSlot(effect.slotId)
        if not valid(card) or card.getGUID() ~= effect.targetGuid then return KINDS.mayDiscardShopItem({}, color, cardName) end
        return FS4.Shop.discardAndReplace(effect.slotId, color)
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

    onActivate(FRIEND_BALL, function(ctx) KINDS.friendBall({ cardGuid = ctx.guid }, ctx.ownerColor, ctx.name) end)
    KINDS.friendBall = function(effect, color, cardName)
        if not valid(getObjectFromGUID(effect.cardGuid)) then return true end -- copia da Carta "?": nao ha carta para guardar embaixo
        local inside, opts = D().treasureKeep.balls[effect.cardGuid], {}
        if inside then
            local free = FS4.Loots.freeSlots()
            for _, i in ipairs(free) do
                table.insert(opts, { label = "Soltar em: " .. FS4.Loots.slotLabel(i), kind = "friendBallDrop", slotId = i, cardGuid = effect.cardGuid, mustChoose = true })
            end
            if #opts == 1 then return KINDS.friendBallDrop(opts[1], color, cardName) end
            if not opts[1] then return nothingToDo(effect.cardGuid, color, cardName, "Todos os espacos de monstro estao sendo atacados.") end
            return modal(color, plain(cardName) .. " — Soltar " .. inside.name, opts)
        end
        for _, m in ipairs(monsterSlots()) do
            if not FS4.Loots.isAttacked(m.slotId) then table.insert(opts, { label = "Guardar: " .. m.name, kind = "friendBallCatch", slotId = m.slotId, targetGuid = m.guid, cardGuid = effect.cardGuid, mustChoose = true }) end
        end
        if not opts[1] then return nothingToDo(effect.cardGuid, color, cardName, "Nao ha monstro sem ataque para guardar.") end
        return modal(color, plain(cardName) .. " — Guardar qual monstro?", opts)
    end
    KINDS.friendBallCatch = function(effect, color, cardName)
        local balls, card = D().treasureKeep.balls, nil
        for _, m in ipairs(monsterSlots()) do if m.guid == effect.targetGuid and m.slotId == effect.slotId then card = getObjectFromGUID(m.guid) end end
        if balls[effect.cardGuid] or not valid(card) or FS4.Loots.isAttacked(effect.slotId) then return KINDS.friendBall(effect, color, cardName) end
        balls[effect.cardGuid] = { guid = effect.targetGuid, name = nameOf(card, "Monstro") }
        card.setLock(true)
        card.setPosition({ HOLD_POS.x + 4 * effect.slotId, HOLD_POS.y, HOLD_POS.z })
        ballNote(effect.cardGuid, balls[effect.cardGuid])
        say("MONSTRO", plain(cardName) .. ": guardou " .. balls[effect.cardGuid].name, "Esta embaixo da carta. Ative de novo para solta-lo.", color)
        Wait.time(function() FS4.Combat.refillSlot(effect.slotId) end, 0.6)
        return true
    end
    KINDS.friendBallDrop = function(effect, color, cardName)
        local balls = D().treasureKeep.balls
        local inside = balls[effect.cardGuid]
        if not inside or FS4.Loots.isAttacked(effect.slotId) then return KINDS.friendBall(effect, color, cardName) end
        balls[effect.cardGuid] = nil
        ballNote(effect.cardGuid, nil)
        local card, active = getObjectFromGUID(inside.guid), D().activeColor
        if not valid(card) then warn(color, cardName, "O monstro guardado saiu de baixo da carta.") return true end
        local p = FS4.Config.MONSTER_SLOTS[effect.slotId].pos
        card.setLock(false)
        card.setPosition({ p.x, p.y + 1.5, p.z })
        card.setRotation({ 0, 180, 0 })
        say("MONSTRO", plain(cardName) .. ": soltou " .. inside.name, label(active) .. " deve atacar esse monstro.", active)
        FS4.Loots.refreshSlots()
        FS4.Combat.requireAttackOn({ inside.guid }, active, plain(cardName))
        return true
    end
    -- A Bola saiu de jogo: a carta que estava embaixo vai para o descarte
    local function watchBalls()
        for guid, inside in pairs(D().treasureKeep.balls) do
            local ball = getObjectFromGUID(guid)
            local moving = valid(ball) and ((type(ball.held_by_color) == "string" and ball.held_by_color ~= "") or ball.isSmoothMoving())
            if not moving and not (valid(ball) and FS4.CardButtons.findCardOwner(ball)) then
                D().treasureKeep.balls[guid] = nil
                ballNote(guid, nil)
                local card = getObjectFromGUID(inside.guid)
                if valid(card) then card.setLock(false) FS4.TableAPI.discardCard(card, "MONSTER", true) end
                return
            end
        end
    end

    -- ------------------------------------------------------------------------
    -- CONTROLE REMOTO: troca de personagem e de item inicial
    -- ------------------------------------------------------------------------
    onActivate("d3d6f7", function(ctx)
        if not destroySelf(ctx.guid) then return end
        KINDS.clickerAsk({}, ctx.ownerColor, ctx.name)
    end)
    KINDS.clickerAsk = function(_, color, cardName)
        local opts, pool = {}, FS4.CharDraft.getAvailable(color)
        table.sort(pool, function(a, b) return tostring(a.nome) < tostring(b.nome) end)
        for _, c in ipairs(pool) do table.insert(opts, { label = c.nome .. " (" .. tostring(c.item) .. ")", kind = "clickerPick", targetGuid = c.guid, mustChoose = true }) end
        if not opts[1] then warn(color, cardName, "Nao ha personagem fora de jogo.") return true end
        return modal(color, plain(cardName) .. " — Virar qual personagem?", opts)
    end
    KINDS.clickerPick = function(effect, color, cardName)
        if not FS4.CharDraft.swapCharacter(color, effect.targetGuid) then return KINDS.clickerAsk({}, color, cardName) end
        return true
    end

    -- ------------------------------------------------------------------------
    -- CARTA EM BRANCO: o proximo loot que voce jogar neste turno (menos acessorio) entra copiado na Pilha
    -- ------------------------------------------------------------------------
    onActivate("c2303f", function(ctx)
        local blank = D().treasureTurn.blank
        blank[ctx.ownerColor] = (blank[ctx.ownerColor] or 0) + 1
        say("LOOT", ctx.name .. " pronta (" .. label(ctx.ownerColor) .. ")", "O proximo loot que voce jogar neste turno, menos acessorio, e copiado.", ctx.ownerColor)
    end)
    -- Stack.push chama depois de empilhar um loot jogado
    function Treasures.onLootPlayed(item)
        local blank, color = D().treasureTurn.blank, item.ownerColor
        local db = FS4.CardsDB[item.cardGuid or ""]
        if not item.cardGuid or not blank[color] or blank[color] <= 0 or (db and db.subtipo == "TRINKET") then return end
        blank[color] = blank[color] - 1
        FS4.Stack.push({ type = "LOOT", ownerColor = color, title = item.title, copyOf = item.cardGuid, details = "Motivo: Copia da Carta em Branco. Os alvos e as escolhas dela sao outros." })
    end

    -- ------------------------------------------------------------------------
    -- NUMEROS ESCOLHIDOS: Bola de Cristal, Vela Vermelha
    -- ------------------------------------------------------------------------
    local function askNumber(ctx, kind)
        if anyRollWaiting() then return nothingToDo(ctx.guid, ctx.ownerColor, ctx.name, "So antes de o dado ser lancado: ja ha uma rolagem na Pilha.") end
        local opts = {}
        for n = 1, 6 do table.insert(opts, { label = "Numero " .. n, kind = kind, amount = n, mustChoose = true }) end
        return modal(ctx.ownerColor, ctx.name .. " — Escolha um numero", opts)
    end
    onActivate("de60c0", function(ctx) askNumber(ctx, "crystalPick") end)
    onActivate("768a68", function(ctx) askNumber(ctx, "candlePick") end)
    KINDS.crystalPick = function(effect, color, cardName)
        table.insert(D().treasureKeep.crystal, { owner = color, n = effect.amount })
        say("TRIGGER", plain(cardName) .. ": " .. label(color) .. " escolheu " .. effect.amount, "Se o proximo dado der esse numero, ganha 3 loot.", color)
        return true
    end
    KINDS.candlePick = function(effect, color, cardName)
        table.insert(D().treasureTurn.candles, { owner = color, n = effect.amount })
        say("TRIGGER", plain(cardName) .. ": " .. label(color) .. " escolheu " .. effect.amount, "Ate o fim do turno, cada dado com esse numero causa 1 de dano a escolha.", color)
        return true
    end

    -- Um dado foi resolvido, de qualquer jogador (Stack.fireRollHooks)
    function Treasures.onRollResolved(roller, value)
        local d = D()
        local crystal = d.treasureKeep.crystal
        d.treasureKeep.crystal = {}
        for _, c in ipairs(crystal) do
            local hit = c.n == value
            say("LOOT", "Bola de Cristal: " .. (hit and "acertou! +3 loot para " or "errou (") .. label(c.owner) .. (hit and "" or ")"), "Escolheu " .. c.n .. " e o dado deu " .. value .. ".", c.owner)
            if hit then FS4.TableAPI.drawLootToPlayer(c.owner, 3) end
        end
        for _, c in ipairs(d.treasureTurn.candles) do
            if c.n == value then CardEngine.openTargetPicker(c.owner, "Vela Vermelha (" .. value .. ") — 1 de dano", { kind = "dealDamage", amount = 1, mustChoose = true }, "chooseMonsterOrPlayer") end
        end
        -- Bolo de Frutas: o mesmo jogador tirou o mesmo numero duas vezes seguidas neste turno
        local last = d.treasureTurn.lastRolls
        if last[roller] == value and CardEngine.isAround(FRUIT_CAKE) then
            for _, c in ipairs(everyone()) do
                local on, e = has(c, FRUIT_CAKE)
                if on and FS4.CardButtons.isCardTapped(e.obj, c) then CardEngine.executeEffect({ kind = "rechargeSelf", cardGuid = e.realGuid }, c, e.name) end
            end
        end
        last[roller] = value
    end

    -- ------------------------------------------------------------------------
    -- ANTES DE O RESULTADO VALER: D6 Eterno, Coracao Sagrado, Telepatia, Moeda Perdida do Pai, Pagina Perdida
    -- ------------------------------------------------------------------------
    KINDS.eternalD6 = function(_, color, cardName)
        D().treasureTurn.eternalD6 = true
        say("TRIGGER", plain(cardName) .. ": 2 e 3 viram 1 ate o fim do turno!", "Vale para as rolagens de todos os jogadores.", color)
        FS4.GroupFights.sync()
        return true
    end
    DEFS["21c6f7"].paid[1].effect = { kind = "eternalD6" }

    local function valueOf(item) return math.min(6, math.max(1, (tonumber(item.rollBase) or 1) + (tonumber(item.rollMod) or 0))) end

    -- Rolagem feita na hora por uma carta (Stack.rollThen, dado que decide morte)
    function Treasures.instantValue(value) return D().treasureTurn.eternalD6 and (value == 2 or value == 3) and 1 or value end

    -- Alguem pode querer mexer no resultado das rolagens de roller?
    function Treasures.mayReact(roller)
        if has(roller, SACRED_HEART) or D().treasureKeep.telepathy[roller] then return true end
        if not CardEngine.isAround(DADS_COIN) and not CardEngine.isAround(LOST_PAGE) then return false end
        for _, c in ipairs(everyone()) do if has(c, DADS_COIN) or has(c, LOST_PAGE) then return true end end
        return false
    end

    -- Quem pode mexer nesta rolagem agora: guid da carta, cor
    local function nextReaction(item, value)
        local done, roller = item.reactDone or {}, item.ownerColor
        local function open(guid, color) return not done[guid .. color] and FS4.GroupFights.isSeated(color) end
        if value == 1 and has(roller, SACRED_HEART) and open(SACRED_HEART, roller) then return SACRED_HEART, roller end
        local told = D().treasureKeep.telepathy[roller]
        if told and told ~= value and open(TELEPATHY, roller) then return TELEPATHY, roller end
        local guid = value == 1 and DADS_COIN or value == 5 and LOST_PAGE or nil
        for _, c in ipairs(guid and CardEngine.isAround(guid) and everyone() or {}) do
            if has(c, guid) and open(guid, c) then return guid, c end
        end
        return nil
    end

    -- Atualiza item.react = { key, guid, color, value }. Chamado a cada conferida das janelas
    function Treasures.syncReaction(item)
        if item.type ~= "ROLAGEM" or item.rollSource == "MONSTRO" or item.dice or item.classicKey or item.adjustKey then item.react = nil return end
        local value = valueOf(item)
        if Treasures.instantValue(value) ~= value then
            item.rollBase, item.rollMod, item.phdMod = 1, 0, nil
            item.details = tostring(item.details or "") .. " [D6 Eterno: " .. value .. " -> 1]"
            say("PILHA", "D6 Eterno: o " .. value .. " de " .. label(item.ownerColor) .. " vira 1", "Ate o fim do turno, 2 e 3 viram 1.", item.ownerColor)
            value = 1
        end
        local guid, color = nextReaction(item, value)
        local r = item.react
        if not guid then item.react = nil
        elseif not r or r.guid ~= guid or r.color ~= color or r.value ~= value then item.react = { key = FS4.GroupFights.nextKey(), guid = guid, color = color, value = value } end
    end

    local REACTIONS = {
        [SACRED_HEART] = function() return "Mudar o resultado para 6" end,
        [TELEPATHY] = function(item) return "Mudar o resultado para " .. tostring(D().treasureKeep.telepathy[item.ownerColor]) end,
        [DADS_COIN] = function(item) return colorName(item.ownerColor) .. " rola de novo" end,
        [LOST_PAGE] = function(item) return colorName(item.ownerColor) .. " rola de novo" end
    }
    function Treasures.getReactionQuestion(item)
        local r = item.react
        return { color = r.color, kind = "rollReaction", key = r.key, open = function()
            modal(r.color, FS4.CardsDB[r.guid].nome .. " — " .. colorName(item.ownerColor) .. " rolou " .. r.value, {
                { label = REACTIONS[r.guid](item), kind = "rollReaction", key = r.key, accept = true },
                { label = "Deixar o " .. r.value, kind = "rollReaction", key = r.key, onClose = true }
            })
        end }
    end
    KINDS.rollReaction = function(effect, color)
        for _, item in ipairs(FS4.Stack.getItems()) do
            local r = item.react
            if r and r.key == effect.key and r.color == color then
                item.reactDone = item.reactDone or {}
                item.reactDone[r.guid .. color], item.react = true, nil
                local told = D().treasureKeep.telepathy[item.ownerColor]
                if r.guid == TELEPATHY then D().treasureKeep.telepathy[item.ownerColor] = nil end -- so a proxima rolagem
                if not effect.accept then FS4.GroupFights.sync()
                elseif r.guid == DADS_COIN or r.guid == LOST_PAGE then FS4.Stack.rerollTop(color, item)
                else
                    FS4.Stack.setRollResult(item, r.guid == SACRED_HEART and 6 or told)
                    say("PILHA", FS4.CardsDB[r.guid].nome .. ": rolagem de " .. label(item.ownerColor) .. " vira " .. FS4.Stack.formatRollValue(item), "Escolha de " .. label(color) .. ".", color)
                end
                FS4.Stack.startAutoResolve(item)
                FS4.HUD.refreshAll()
                return true
            end
        end
        return false
    end
    -- A rolagem pode ser resolvida? Quem saiu da mesa nao trava o jogo
    function Treasures.isReactionDone(item, clickerColor)
        Treasures.syncReaction(item)
        if not item.react then return true end
        FS4.Notifier.warnPlayer(clickerColor, "Esperando " .. FS4.CardsDB[item.react.guid].nome, label(item.react.color) .. " pode mudar esta rolagem.")
        FS4.GroupFights.sync()
        return false
    end
    -- A proxima rolagem passou: a Telepatia guardada nao vale para outra. Dados do mesmo numero tambem contam
    function Treasures.onRollUsed(roller) D().treasureKeep.telepathy[roller] = nil end

    -- ------------------------------------------------------------------------
    -- MOEDA DO KEEPER, PELE MAGICA: ativar poe um ponto e a entrega e obrigatoria
    -- ------------------------------------------------------------------------
    local function pointAndGive(ctx, reward)
        local card = getObjectFromGUID(ctx.guid)
        if not valid(card) then return reward(0) end -- copia da Carta "?": sem carta para ponto nem entrega
        reward(FS4.CustomCards.addCounters(ctx.guid, 1, ctx.name, ctx.ownerColor))
        FS4.CustomCards.giveCardToOtherPlayer(ctx.guid, ctx.ownerColor, ctx.name, true)
    end
    onActivate("3888a4", function(ctx) pointAndGive(ctx, function(points) if points > 0 then FS4.TableAPI.changeCoins(ctx.ownerColor, points) end end) end)
    onActivate("809aa5", function(ctx) pointAndGive(ctx, function() CardEngine.executeEffect({ kind = "gainTreasure", amount = 1 }, ctx.ownerColor, ctx.name) end) end)

    KINDS.magicSkinStart = function(effect, color, cardName)
        if FS4.CustomCards.getCounters(effect.cardGuid) <= 0 then return true end -- o dado nunca e menor que 0
        return FS4.Stack.rollThen(color, color, FS4.CardsDB["809aa5"].nome, { kind = "magicSkinRoll", cardGuid = effect.cardGuid })
    end
    KINDS.magicSkinRoll = function(effect, color, cardName)
        local points = FS4.CustomCards.getCounters(effect.cardGuid)
        if effect.roll >= points then
            say("TRIGGER", plain(cardName) .. " (" .. effect.roll .. "): nada acontece", "So destroi se der menos que " .. points .. " ponto(s).", color)
            return true
        end
        say("MORTE", plain(cardName) .. " (" .. effect.roll .. "): destroi todos os itens de " .. label(color) .. "!", "Menos que os " .. points .. " pontos dela.", color)
        for _, it in ipairs(itemsOf(color)) do
            CardEngine.executeEffect({ kind = "destroyCardGuid", targetGuid = it.guid, itemOwnerColor = color }, color, plain(cardName))
        end
        return true
    end

    -- UMBIGO: "voce pode recarregar seu personagem" ao sofrer dano
    KINDS.rechargeOwnCharacter = function(effect, color, cardName)
        local p = PONTOS[color][1]
        local card = FS4.TableAPI.getTopCardAt({ x = p[1], y = p[2], z = p[3] }, 1.4)
        if not valid(card) or not FS4.CardButtons.isCardTapped(card, color) then return true end
        if not effect.accept then
            return modal(color, plain(cardName) .. " — Recarregar seu personagem?", {
                { label = "Recarregar " .. nameOf(card), kind = "rechargeOwnCharacter", accept = true }, { label = "Nao recarregar", kind = "nothing", onClose = true }
            })
        end
        card.setRotationSmooth({ 0, FS4.Config.COLOR_INFO[color].rotY, FS4.TableAPI.sideZ(card) }, false, false)
        say("TRIGGER", plain(cardName) .. ": " .. label(color) .. " recarregou o personagem", "Sofreu dano.", color)
        return true
    end

    -- Uma vez por segundo, com a mesa ja varrida
    function Treasures.watch()
        if next(D().treasureKeep.balls) then watchBalls() end
        Treasures.grantLate()
    end
end
