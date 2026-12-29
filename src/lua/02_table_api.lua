-- ============================================================================
-- 02_table_api.lua — Utilitarios de manipulacao da mesa, baralhos e contadores
-- Lida com edge cases do TTS (deck com 1 carta, reembaralhar descarte, filas).
-- ============================================================================

FS4 = FS4 or {}

do
    local TableAPI = {}
    local counterCache = {}
    local say = FS4.Common.say

    -- Durante uma atualizacao de tela nada se move: varre a mesa uma vez e reaproveita a lista
    local scanCache = nil

    local function buildScan()
        local list = {}
        for _, obj in ipairs(getObjects()) do
            if obj ~= nil and not obj.isDestroyed() and (obj.tag == "Card" or obj.tag == "Deck") then
                table.insert(list, { obj = obj, pos = obj.getPosition(), tag = obj.tag })
            end
        end
        return list
    end

    function TableAPI.withScanCache(fn)
        if scanCache then return fn() end
        scanCache = buildScan()
        local ok, res = pcall(fn)
        scanCache = nil
        if not ok then error(res, 0) end
        return res
    end

    function TableAPI.distXZ(a, b)
        local ax = a.x or a[1] or 0
        local az = a.z or a[3] or 0
        local bx = b.x or b[1] or 0
        local bz = b.z or b[3] or 0
        local dx = ax - bx
        local dz = az - bz
        return math.sqrt(dx * dx + dz * dz)
    end

    function TableAPI.isValid(obj)
        return obj ~= nil and not obj.isDestroyed()
    end

    -- ------------------------------------------------------------------------
    -- Identificacao de cartas (usa Nickname -> PERSONAGENS -> ITENS -> MONSTROS)
    -- ------------------------------------------------------------------------
    function TableAPI.getCardDisplayName(obj, fallbackLabel)
        fallbackLabel = fallbackLabel or "Carta"
        if not TableAPI.isValid(obj) then return fallbackLabel end
        -- Copia de outro item (Massa de Modelar, Heranca, Diplopia): mostra o que ela e agora
        local copyName = FS4.CardEngine.getCopyName(obj.getGUID())
        if copyName then return copyName end
        local nick = obj.getName()
        if nick and nick ~= "" then
            return nick
        end
        local guid = obj.getGUID()
        if PERSONAGENS[guid] then
            return PERSONAGENS[guid].nome or fallbackLabel
        end
        if ITENS[guid] then
            return ITENS[guid].nome or fallbackLabel
        end
        if FS4.CardsDB[guid] and FS4.CardsDB[guid].nome then
            return FS4.CardsDB[guid].nome
        end
        if MONSTROS[guid] then
            local m = MONSTROS[guid]
            if m.especial == "cavaleiros_fera" then
                return "Os Cavaleiros / A Fera"
            end
            return "Monstro (" .. tostring(m.vida) .. " HP)"
        end
        return fallbackLabel
    end

    -- ------------------------------------------------------------------------
    -- Busca de Deck ou Carta unica em uma coordenada
    -- ------------------------------------------------------------------------
    -- O objeto com a maior nota; score(obj, pos) devolve false para quem nao serve
    local function pickBest(score)
        local best, bestScore = nil, nil
        for _, entry in ipairs(scanCache or buildScan()) do
            local points = TableAPI.isValid(entry.obj) and score(entry.obj, entry.pos)
            if points and (not best or points > bestScore) then best, bestScore = entry.obj, points end
        end
        return best
    end

    function TableAPI.findDeckOrCardAt(pos, radius, preferredGuid)
        radius = radius or FS4.Config.DECK_RADIUS

        if preferredGuid then
            local pref = getObjectFromGUID(preferredGuid)
            if TableAPI.isValid(pref) and (pref.tag == "Deck" or pref.tag == "Card") then
                if TableAPI.distXZ(pref.getPosition(), pos) <= radius * 2.2 then
                    return pref
                end
            end
        end

        -- O mais alto, com preferencia para um baralho
        return pickBest(function(obj, at)
            return at.y > -1.0 and TableAPI.distXZ(at, pos) <= radius and at.y + (obj.tag == "Deck" and 10 or 0)
        end)
    end

    -- Retorna a carta ou pilha mais alta em um slot (Loja, Monstro, Jogador)
    function TableAPI.getTopCardAt(pos, radius)
        radius = radius or FS4.Config.SLOT_RADIUS
        return pickBest(function(_, at) return at.y > 0.5 and at.y < 6.0 and TableAPI.distXZ(at, pos) <= radius and at.y end)
    end

    function TableAPI.getDeckObject(deckKey)
        local cfg = FS4.Config.DECKS[deckKey]
        if not cfg then return nil end
        return TableAPI.findDeckOrCardAt(cfg.pos, FS4.Config.DECK_RADIUS, cfg.guid)
    end

    function TableAPI.getDiscardObject(deckKey)
        local cfg = FS4.Config.DECKS[deckKey]
        if not cfg or not cfg.discardPos then return nil end
        return TableAPI.findDeckOrCardAt(cfg.discardPos, FS4.Config.DECK_RADIUS, nil)
    end

    -- Garante que o baralho tem cartas; se vazio, reembaralha o descarte automaticamente
    function TableAPI.ensureDeckAvailable(deckKey, callback, skipHold)
        local cfg = FS4.Config.DECKS[deckKey]
        if not cfg then
            if callback then callback(nil) end
            return
        end
        -- Alguem esta olhando ou devolvendo cartas deste baralho: espera a vez
        if FS4.DeckLook.isHeld(deckKey) and not skipHold then
            FS4.DeckLook.whenFree(deckKey, function() TableAPI.ensureDeckAvailable(deckKey, callback, true) end)
            return
        end

        local deck = TableAPI.getDeckObject(deckKey)
        if TableAPI.isValid(deck) then
            if callback then callback(deck) end
            return
        end

        local discard = TableAPI.getDiscardObject(deckKey)
        if not TableAPI.isValid(discard) then
            FS4.Notifier.notify({
                category = "AVISO",
                title = "Baralho de " .. cfg.nome .. " vazio",
                reason = "Nao ha cartas nem no baralho nem no descarte de " .. cfg.nome .. "."
            })
            if callback then callback(nil) end
            return
        end

        -- Move o descarte de volta para o baralho, vira de costas e embaralha
        discard.setPositionSmooth({ cfg.pos.x, cfg.pos.y + 1.2, cfg.pos.z }, false, true)
        discard.setRotationSmooth({ 0, 180, 180 }, false, true)

        say("SISTEMA", "Baralho de " .. cfg.nome .. " reembaralhado", "O baralho acabou; o descarte foi devolvido e embaralhado automaticamente.")

        Wait.time(function()
            if TableAPI.isValid(discard) then
                if discard.tag == "Deck" then
                    discard.shuffle()
                end
                if callback then callback(discard) end
            else
                local novo = TableAPI.getDeckObject(deckKey)
                if callback then callback(novo) end
            end
        end, 0.65)
    end

    -- O deal() do TTS pode falhar sem erro. Confere se a carta saiu do baralho ou chegou na mao;
    -- se nada aconteceu, leva a carta do topo direto para a area da mao.
    local function deckQuantity(deck)
        local ok, n = pcall(function() return deck.getQuantity() end)
        return ok and tonumber(n) or nil
    end

    local function verifyDeal(deck, playerColor, qtyBefore, handBefore)
        Wait.time(function()
            if not TableAPI.isValid(deck) then return end -- era a ultima carta: o baralho deixou de existir
            local qtyNow = deckQuantity(deck)
            if not qtyBefore or not qtyNow or qtyNow < qtyBefore then return end
            if TableAPI.getHandCount(playerColor) > handBefore then return end

            local ok = pcall(function()
                local hand = Player[playerColor].getHandTransform()
                local pos = { hand.position.x, hand.position.y, hand.position.z }
                if deck.tag == "Deck" then
                    deck.takeObject({ position = pos, rotation = { 0, 180, 0 }, smooth = false })
                else
                    deck.setPosition(pos)
                end
            end)
            FS4.Notifier.notify({
                category = ok and "LOOT" or "AVISO",
                title = ok and ("Loot reenviado para " .. FS4.Config.getPlayerLabel(playerColor))
                    or ("Loot NAO entregue para " .. FS4.Config.getPlayerLabel(playerColor)),
                reason = ok and "Motivo: O TTS nao entregou a carta na primeira tentativa."
                    or "Motivo: O TTS nao entregou a carta. Use o botao 'Puxar Loot'.",
                color = playerColor
            })
        end, 0.9)
    end

    -- Quantas cartas o jogador ganha de verdade: Dedao Sortudo e Dois de Paus
    local function lootAmount(playerColor, count, isLootStep)
        local d, label = FS4.State.data, FS4.Config.getPlayerLabel(playerColor)
        if not isLootStep and d.started then
            local hasThumb, thumb = FS4.CardEngine.hasBoardEffect(playerColor, "luckyThumb")
            if hasThumb then
                count = count + 1
                say("TRIGGER", thumb.name .. ": +1 Loot extra!", "Ao ganhar loot fora do estagio de loot, " .. label .. " ganha +1 loot.", playerColor)
            end
        end
        if d.doubleLootColor == playerColor then
            count = count * 2
            say("LOOT", "Dois de Paus: " .. label .. " ganha " .. count .. " loot", "O loot dele e dobrado ate o fim do turno.", playerColor)
        end
        return count
    end

    -- Compra N cartas do baralho de Loot para a mao do jogador
    -- isLootStep=true evita bonus do Dedao Sortudo ("exceto no estagio de loot")
    -- callback(quantas cartas vieram, true se o Adubo mandou tirar do descarte)
    function TableAPI.drawLootToPlayer(playerColor, count, callback, isLootStep)
        count = math.max(1, tonumber(count) or 1)
        if not FS4.Config.isValidPlayerColor(playerColor) then
            if callback then callback(0) end
            return
        end

        count = lootAmount(playerColor, count, isLootStep)

        -- Alma da Gula: confere a mao depois que as cartas chegam
        Wait.time(function() FS4.BonusSouls.checkAll(playerColor) end, 1 + count * 0.25)

        -- Olho a Laser!: uma vez por "ganhar loot", nao por carta. A mao inicial nao conta
        local whenDone, fromDiscard = callback, nil
        callback = function(n)
            if n > 0 and (tonumber(FS4.State.data.turnNumber) or 0) > 0 then
                FS4.Notifier.guard("Sala (ganhar loot)", FS4.Rooms.onLootGained, playerColor)
            end
            if whenDone then whenDone(n, fromDiscard ~= nil) end
        end

        -- Adubo: este loot inteiro sai do topo do descarte
        fromDiscard = FS4.ItemAsks.claimDiscard(playerColor, count)
        if fromDiscard then count = #fromDiscard end

        local drawn = 0
        local function drawNext()
            if drawn >= count then
                if callback then callback(drawn) end
                return
            end

            local function dealt(ok)
                if ok then
                    drawn = drawn + 1
                else
                    if callback then callback(drawn) end
                    return
                end

                if drawn < count then
                    Wait.time(drawNext, 0.22)
                else
                    Wait.time(function()
                        FS4.CardButtons.refreshAll()
                    end, 0.45)
                    if callback then callback(drawn) end
                end
            end

            if fromDiscard then
                return dealt(TableAPI.withCard(fromDiscard[drawn + 1], "LOOT", function(card) card.deal(1, playerColor) end))
            end

            TableAPI.ensureDeckAvailable("LOOT", function(deck)
                if not TableAPI.isValid(deck) then
                    if callback then callback(drawn) end
                    return
                end

                local qtyBefore = deckQuantity(deck)
                local handBefore = TableAPI.getHandCount(playerColor)
                local ok = pcall(function()
                    deck.deal(1, playerColor)
                end)
                if ok and count == 1 then verifyDeal(deck, playerColor, qtyBefore, handBefore) end
                dealt(ok)
            end)
        end

        drawNext()
    end

    -- Retira a carta do topo de um baralho e posiciona na mesa (lida com Deck e Card unica)
    -- targetPos pode ser uma funcao que devolve lugar e rotacao: so e chamada quando a carta sai mesmo
    -- (o baralho pode estar ocupado com alguem olhando cartas)
    function TableAPI.drawTopToPosition(deckKey, targetPos, targetRot, callback)
        TableAPI.ensureDeckAvailable(deckKey, function(deck)
            if not TableAPI.isValid(deck) then
                if callback then callback(nil) end
                return
            end
            if type(targetPos) == "function" then targetPos, targetRot = targetPos() end
            targetRot = targetRot or { 0, 180, 0 }

            local dest = {
                targetPos.x or targetPos[1],
                (targetPos.y or targetPos[2] or 1.55) + 0.6,
                targetPos.z or targetPos[3]
            }

            if deck.tag == "Deck" then
                deck.takeObject({
                    position = dest,
                    rotation = targetRot,
                    smooth = true,
                    callback_function = function(card)
                        if callback then callback(card) end
                    end
                })
            else
                -- Ultima carta do baralho (ja virou objeto Card)
                deck.setPositionSmooth(dest, false, false)
                deck.setRotationSmooth(targetRot, false, false)
                Wait.time(function()
                    if callback then callback(deck) end
                end, 0.35)
            end
        end)
    end

    -- Move uma carta para o descarte de um baralho (instant=true garante saida limpa da mao)
    function TableAPI.discardCard(card, deckKey, instant)
        if not TableAPI.isValid(card) then return false end
        -- Trinket e loot: destruido, vai para o descarte de Loots, nao para o de Tesouros
        local db = deckKey == "TREASURE" and FS4.CardsDB[card.getGUID()] or nil
        if db and db.tipo == "LOOT" then deckKey = "LOOT" end
        local cfg = FS4.Config.DECKS[deckKey]
        if not cfg or not cfg.discardPos then return false end
        -- Maldicao dos Sem Almas: em vez de ir para o descarte, vai para outro jogador
        if deckKey == "MONSTER" and FS4.Curses.passesOnDiscard(card) then return true end

        local existing = TableAPI.getDiscardObject(deckKey)
        local y = cfg.discardPos.y + 0.8
        if TableAPI.isValid(existing) then
            y = existing.getPosition().y + 1.0
        end

        if instant then
            card.setVelocity({ 0, 0, 0 })
            card.setAngularVelocity({ 0, 0, 0 })
            card.setPosition({ cfg.discardPos.x, y + 0.8, cfg.discardPos.z })
            card.setRotation({ 0, 180, 0 })
        else
            card.setPositionSmooth({ cfg.discardPos.x, y, cfg.discardPos.z }, false, false)
            card.setRotationSmooth({ 0, 180, 0 }, false, false)
        end
        return true
    end

    -- Entrega a carta ao callback mesmo que ela ja tenha se fundido ao monte de descarte
    -- (no TTS uma carta dentro de um Deck deixa de existir para getObjectFromGUID).
    function TableAPI.withCard(guid, deckKey, callback)
        local card = guid and getObjectFromGUID(guid) or nil
        if TableAPI.isValid(card) then
            callback(card)
            return true
        end
        if not guid then return false end
        local piles = {}
        piles[1] = TableAPI.getDiscardObject(deckKey)
        -- Dois loots na Pilha caem um sobre o outro na zona de jogar e tambem viram um monte
        if deckKey == "LOOT" then piles[#piles + 1] = TableAPI.findDeckOrCardAt(FS4.Config.LOOT_PLAY_POS, 1.4) end
        for _, pile in ipairs(piles) do
            for _, info in ipairs(TableAPI.isValid(pile) and pile.tag == "Deck" and pile.getObjects() or {}) do
                if info.guid == guid then
                    local dp = pile.getPosition()
                    pile.takeObject({
                        guid = guid,
                        position = { dp.x, dp.y + 2.0, dp.z },
                        smooth = false,
                        callback_function = function(taken)
                            if TableAPI.isValid(taken) then callback(taken) end
                        end
                    })
                    return true
                end
            end
        end
        return false
    end

    -- Guarda uma carta no topo ou no fundo de um baralho
    function TableAPI.putInDeck(card, deckKey, toBottom)
        if not TableAPI.isValid(card) then return false end
        local cfg = FS4.Config.DECKS[deckKey]
        if not cfg then return false end
        local deck = TableAPI.getDeckObject(deckKey)
        if not TableAPI.isValid(deck) or deck == card then
            card.setPosition({ cfg.pos.x, cfg.pos.y + 0.3, cfg.pos.z })
            card.setRotation({ 0, 180, 180 })
            return true
        end
        -- O TTS insere a carta na ponta do baralho mais proxima dela
        local dp = deck.getPosition()
        local rot = deck.getRotation()
        card.setPosition({ dp.x, dp.y + (toBottom and -1.0 or 1.5), dp.z })
        card.setRotation({ rot.x, rot.y, rot.z })
        deck.putObject(card)
        return true
    end

    -- ------------------------------------------------------------------------
    -- Espacos do jogador: PONTOS[cor][1] personagem, 2 item inicial, 3..14 itens, 15 e 16 maldicoes, 17..20 almas
    -- Prefere slots 4..14 para nao sobrescrever personagem/item inicial (1..3)
    -- ------------------------------------------------------------------------
    -- Uma carta a caminho ainda nao ocupa o espaco: sem reservar, dois tesouros ganhos juntos caiam no
    -- mesmo lugar e viravam um monte, que o mod nao le como item
    local RESERVE_SECONDS = 3
    local reserved = {}

    local ITEM_RADIUS = 1.35

    -- Posicao de um espaco da mesa do jogador
    function TableAPI.spot(playerColor, idx)
        local pt = PONTOS[playerColor] and PONTOS[playerColor][idx]
        return pt and { x = pt[1], y = pt[2], z = pt[3] } or nil
    end

    function TableAPI.freeSpot(playerColor, order, radius)
        local now = Time.time or 0
        for _, idx in ipairs(order) do
            local key = playerColor .. idx
            if (reserved[key] or 0) <= now then
                local pos = TableAPI.spot(playerColor, idx)
                if not TableAPI.getTopCardAt(pos, radius or ITEM_RADIUS) then
                    reserved[key] = now + RESERVE_SECONDS
                    return pos, idx
                end
            end
        end
        return nil
    end

    -- A carta em um espaco da mesa do jogador, ou nil (vazio, ou um monte)
    function TableAPI.cardAtSpot(playerColor, idx, radius)
        local pos = TableAPI.spot(playerColor, idx)
        local card = pos and TableAPI.getTopCardAt(pos, radius or ITEM_RADIUS)
        return TableAPI.isValid(card) and card.tag == "Card" and card or nil
    end

    -- O personagem do jogador, ou nil
    function TableAPI.characterOf(playerColor) return TableAPI.cardAtSpot(playerColor, 1, 1.4) end

    -- Esta sobre algum dos espacos 1..14 (personagem e itens) do jogador?
    function TableAPI.isOnBoard(playerColor, pos, radius)
        for idx = 1, 14 do
            if TableAPI.distXZ(pos, TableAPI.spot(playerColor, idx)) <= (radius or ITEM_RADIUS) then return true, idx end
        end
        return false
    end

    -- Alguem segura a carta, ou ela ainda esta andando pela mesa: nao da para dizer que saiu do lugar
    function TableAPI.isMoving(card)
        return (type(card.held_by_color) == "string" and card.held_by_color ~= "") or card.isSmoothMoving()
    end

    -- Deixa a carta em pe (recarregada) no angulo da mesa do dono
    function TableAPI.standUp(card, playerColor)
        card.setRotationSmooth({ 0, FS4.Config.getRotY(playerColor), TableAPI.sideZ(card) }, false, false)
    end

    -- Deita a carta (ativada)
    function TableAPI.tap(card, playerColor)
        card.setRotationSmooth({ 0, (FS4.Config.getRotY(playerColor) + 90) % 360, TableAPI.sideZ(card) }, false, false)
    end

    function TableAPI.findFreeItemSlot(playerColor)
        if not PONTOS[playerColor] then
            return nil
        end
        local rotY = FS4.Config.getRotY(playerColor)

        local searchOrder = { 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 3, 2, 1 }
        local spot, spotIdx = TableAPI.freeSpot(playerColor, searchOrder)
        if spot then return { index = spotIdx, pos = spot, rot = { 0, rotY, 0 } } end

        -- Se todos os 14 slots estiverem ocupados, empilha no slot 14 um pouco mais alto
        local last = TableAPI.spot(playerColor, 14)
        last.y = last.y + 0.8
        return { index = 14, pos = last, rot = { 0, rotY, 0 } }
    end

    -- Leva a carta (ou a de cima de um monte) a um lugar { pos, rot }, como o que findFreeItemSlot devolve
    function TableAPI.moveToSlot(card, slot)
        local pos = { slot.pos.x, slot.pos.y + 0.6, slot.pos.z }
        if card.tag == "Deck" then
            card.takeObject({ position = pos, rotation = slot.rot, smooth = true })
        else
            card.setPositionSmooth(pos, false, false)
            card.setRotationSmooth(slot.rot, false, false)
        end
    end

    -- Item que muda de dono sem ser ganho (dado, roubado, trocado, leiloado): vai para pos do jeito que estava
    -- (deitado continua deitado, no angulo da mesa nova). Os pontos sao guardados pelo GUID e vao junto.
    -- Carta que nao vinha da mesa de um jogador (Loja) chega em pe
    function TableAPI.handOver(card, playerColor, pos)
        local from, guid = FS4.CardButtons.findCardOwner(card), card.getGUID()
        local tapped = FS4.Config.isValidPlayerColor(from) and FS4.CardButtons.isCardTapped(card, from)
        FS4.CardEngine.receivedNotGained(guid, playerColor)
        FS4.Stack.markTrinket(guid, card)
        card.setPositionSmooth({ pos.x, pos.y + 0.6, pos.z }, false, false)
        card.setRotationSmooth({ 0, (FS4.Config.getRotY(playerColor) + (tapped and 90 or 0)) % 360, TableAPI.sideZ(card) }, false, false)
    end

    -- O mesmo, para um espaco livre da mesa do novo dono
    function TableAPI.sendItemTo(card, playerColor)
        if not TableAPI.isValid(card) then return false end
        TableAPI.handOver(card, playerColor, TableAPI.findFreeItemSlot(playerColor).pos)
        return true
    end

    -- ------------------------------------------------------------------------
    -- API de Contadores (Vida, Ataque, Moedas, Vida dos Monstros)
    -- ------------------------------------------------------------------------
    function TableAPI.getPlayerCounter(playerColor, counterName)
        local key = tostring(playerColor) .. ":" .. tostring(counterName)
        local cached = counterCache[key]
        if TableAPI.isValid(cached) and cached.getName() == counterName and cached.getVar("PLAYER_COLOR") == playerColor then
            return cached
        end
        counterCache[key] = nil

        for _, obj in ipairs(getObjects()) do
            if TableAPI.isValid(obj) and obj.getName() == counterName and obj.getVar("PLAYER_COLOR") == playerColor then
                counterCache[key] = obj
                return obj
            end
        end
        return nil
    end

    function TableAPI.getCoins(playerColor)
        local counter = TableAPI.getPlayerCounter(playerColor, "Moedas")
        if not counter then return 0 end
        local ok, val = pcall(function() return counter.call("FS4_obterMoedas") end)
        if ok and type(val) == "number" then
            return val
        end
        return tonumber(counter.getVar("val")) or 0
    end

    -- isRefund: devolve moeda perdida ou recebe um pagamento (nao conta como ganho)
    -- noShare: roubo, troca ou parte que a Igualdade ja repartiu (a Igualdade nao age de novo)
    function TableAPI.changeCoins(playerColor, delta, skipPokerChip, isRefund, noShare)
        delta = math.floor(tonumber(delta) or 0)
        if delta == 0 then return true end

        -- Igualdade troca o ganho antes de tudo: cada jogador ganha a quantia, com as cartas dele
        if delta > 0 and not isRefund and not noShare and (tonumber(FS4.State.data.turnNumber) or 0) > 0
           and FS4.Rooms.shareCoins(playerColor, delta, skipPokerChip) then
            return true
        end

        -- Ficha de Poker: na 1a vez que ganhar moedas em cada turno, rola d6 (1-3: 1c, 4-6: dobro)
        if delta > 0 and not skipPokerChip and not isRefund and FS4.State.data.started then
            if FS4.CardEngine.interceptFirstCoinGain(playerColor, delta) then
                return true
            end
        end

        -- Moeda Falsificada: ao ganhar c, ganhe +1c
        if delta > 0 and not isRefund and FS4.State.data.started then
            local hasFake, fakeCard = FS4.CardEngine.hasBoardEffect(playerColor, "counterfeitPenny")
            if hasFake then
                delta = delta + 1
                say("TRIGGER", (fakeCard and fakeCard.name or "Moeda Falsificada") .. ": +1c extra!",
                    "Moeda Falsificada adicionou +1c ao ganho de moedas de " .. FS4.Config.getPlayerLabel(playerColor) .. ".", playerColor)
            end
        end

        -- Bum-Bo!: por ultimo, para converter o valor ja ajustado pelas cartas acima
        if delta > 0 and not isRefund and FS4.State.data.started
           and FS4.CombatPassives.coinsToLevels(playerColor, delta) then
            return true
        end

        local counter = TableAPI.getPlayerCounter(playerColor, "Moedas")
        if not counter then return false end

        local ok, res = pcall(function()
            return counter.call("FS4_alterarMoedas", { delta = delta })
        end)
        if ok and res then
            if delta > 0 then
                Wait.time(function() FS4.BonusSouls.checkAll(playerColor) end, 0.25)
            end
            -- Ima: quem ganhou da 1c ao dono. Roubar e receber (isRefund) nao sao ganhar
            if delta > 0 and not isRefund and (tonumber(FS4.State.data.turnNumber) or 0) > 0 then
                FS4.CoinEffects.onOtherGainCoins(playerColor)
            end
            return true
        end
        return false
    end

    function TableAPI.getLife(playerColor)
        local counter = TableAPI.getPlayerCounter(playerColor, "Vida")
        if not counter then return 0 end
        return tonumber(counter.getVar("val")) or 0
    end

    function TableAPI.setLife(playerColor, value)
        local counter = TableAPI.getPlayerCounter(playerColor, "Vida")
        if TableAPI.isValid(counter) then pcall(function() counter.call("setValue", value) end) end
    end

    function TableAPI.getAttack(playerColor)
        local counter = TableAPI.getPlayerCounter(playerColor, "Ataque")
        if not counter then return 1 end
        return tonumber(counter.getVar("val")) or 1
    end

    function TableAPI.getHandCount(playerColor)
        if not FS4.Config.isValidPlayerColor(playerColor) then return 0 end
        local ok, hand = pcall(function() return Player[playerColor].getHandObjects() end)
        if ok and type(hand) == "table" then
            return #hand
        end
        return 0
    end

    -- Cartas com dois lados de jogo (O Enigma e Anima Sola): recarregar nao pode desvirar
    local TWO_SIDED = { ["b9fe1b"] = true, ["3dcef8"] = true }

    function TableAPI.isFlipped(obj)
        return TWO_SIDED[obj.getGUID()] == true and math.abs(((obj.getRotation().z or 0) % 360) - 180) < 60
    end

    -- Rotacao z que mantem o lado que esta para cima
    function TableAPI.sideZ(obj)
        return TableAPI.isFlipped(obj) and 180 or 0
    end

    -- Alma impressa no personagem (O Perdido): vale 1, mas nao e uma carta de alma
    local function characterSouls(playerColor)
        local card = TableAPI.characterOf(playerColor)
        return card and card.getGUID() == "fbf08b" and 1 or 0
    end

    -- Quanto vale uma carta de alma; dentro de um monte, a carta de duas faces (Os Cavaleiros / A Fera) vale 1
    local function soulValue(guid, inPile)
        local monster = MONSTROS[guid]
        if monster and monster.especial == "cavaleiros_fera" and not inPile then return 2 end
        return monster and monster.almas and monster.almas > 0 and monster.almas or 1
    end

    -- Almas do jogador: as cartas nos espacos de alma (17..20), montes inclusive, e a impressa no personagem
    function TableAPI.countPlayerSouls(playerColor)
        if not PONTOS[playerColor] then return 0 end
        local total, seen = characterSouls(playerColor), {}

        for idx = 17, 20 do
            local spot = TableAPI.spot(playerColor, idx)
            for _, obj in ipairs(getObjects()) do
                if TableAPI.isValid(obj) and (obj.tag == "Card" or obj.tag == "Deck") and not seen[obj.getGUID()] then
                    local pos = obj.getPosition()
                    if pos.y > 0.5 and pos.y < 6.0 and TableAPI.distXZ(pos, spot) <= 1.45 then
                        seen[obj.getGUID()] = true
                        if obj.tag == "Card" then total = total + soulValue(obj.getGUID())
                        else for _, card in ipairs(obj.getObjects()) do total = total + soulValue(card.guid, true) end end
                    end
                end
            end
        end
        return total
    end

    -- Checa se algum jogador atingiu a meta de Almas (padrao 4) e anuncia vitoria!
    function TableAPI.declareWinner(color, headline, reason)
        if FS4.State.data.winnerColor then return false end
        FS4.State.data.winnerColor = color
        local label = FS4.Config.getPlayerLabel(color)
        FS4.Notifier.notify({
            category = "TURNO",
            title = "VITORIA! " .. string.upper(label) .. " " .. headline .. "!",
            reason = "Motivo: " .. label .. " " .. reason .. "!",
            color = color,
            accentHex = FS4.Config.getColorHex(color),
            duration = 6.0
        })
        broadcastToAll("VITORIA! " .. label .. " venceu a partida: " .. reason .. "!", FS4.Config.getColorRGB(color))
        FS4.HUD.refreshAll()
        return true
    end

    function TableAPI.checkVictory(playerColor)
        if FS4.State.data.winnerColor then return false end
        local goal = math.max(1, tonumber(FS4.State.data.winSouls) or FS4.Config.DEFAULT_WIN_SOULS)

        local toCheck = playerColor and { playerColor } or (
            FS4.Common.playersOrColors()
        )

        for _, color in ipairs(toCheck) do
            if FS4.Config.isValidPlayerColor(color) then
                local souls = TableAPI.countPlayerSouls(color)
                if souls >= goal then
                    return TableAPI.declareWinner(color, "VENCEU COM " .. tostring(souls) .. " ALMAS", "atingiu a meta de " .. tostring(goal) .. " Almas na area de Souls")
                end
            end
        end
        return false
    end

    -- Cura todos os monstros ativos que tenham sofrido dano no turno
    function TableAPI.healAllMonsters()
        local healedCount = 0
        for _, slot in ipairs(FS4.Config.MONSTER_SLOTS) do
            local counter = getObjectFromGUID(slot.counterGuid)
            if TableAPI.isValid(counter) then
                local ok, res = pcall(function()
                    return counter.call("FS4_curarMonstro")
                end)
                if ok and type(res) == "table" and res.curado then
                    healedCount = healedCount + 1
                end
            end
        end
        return healedCount
    end

    -- Lista jogadores sentados na ordem da mesa (ou todos se modo teste solo)
    function TableAPI.getSeatedColors()
        local seated = {}
        for _, color in ipairs(FS4.Config.COLORS) do
            if Player[color] and Player[color].seated then
                table.insert(seated, color)
            end
        end
        return seated
    end

    -- Embaralha todos os baralhos principais no inicio da partida
    function TableAPI.shuffleMainDecks()
        local keys = { "LOOT", "TREASURE", "MONSTER", "ROOM", "SOUL" }
        for _, key in ipairs(keys) do
            local deck = TableAPI.getDeckObject(key)
            if TableAPI.isValid(deck) and deck.tag == "Deck" then
                deck.shuffle()
            end
        end
    end

    FS4.TableAPI = TableAPI
end
