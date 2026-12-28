-- ============================================================================
-- 11f_item_asks.lua — Itens em que alguem precisa responder antes de o jogo seguir, e o que fica
-- valendo entre turnos: Detonador Remoto, Martelo de Leilao, Papeis do Divorcio, Lemegeton,
-- Bolinhas de Gude, Sacola do Keeper, Adubo e Olho do Guppy.
--
-- d.itemAsks guarda o que espera resposta (vai no save). As janelas sao so um reflexo disso:
-- GroupFights.sync abre a que falta e fecha a que deixou de valer.
-- ============================================================================

FS4 = FS4 or {}

do
    local Asks = {}
    local CardEngine = FS4.CardEngine
    local KINDS = CardEngine.KINDS
    local HAMMER, LEMEGETON, GUPPYS_EYE = "d36db6", "792bca", "975ef5"

    local function D() return FS4.State.data end
    local function label(color) return FS4.Config.getPlayerLabel(color) end
    local function isSeated(color) return FS4.GroupFights.isSeated(color) end
    local function nextKey() return FS4.GroupFights.nextKey() end
    local function sync() FS4.GroupFights.sync() end

    local function say(category, title, reason, color)
        FS4.Notifier.notify({ category = category, title = title, reason = "Motivo: " .. reason, color = color })
    end

    local function push(ask)
        ask.key = nextKey()
        table.insert(D().itemAsks, ask)
        sync()
        return true
    end

    local function find(kind, key)
        for i, ask in ipairs(D().itemAsks) do if ask.kind == kind and ask.key == key then return ask, i end end
        return nil
    end

    local function close(ask)
        for i, a in ipairs(D().itemAsks) do if a == ask then table.remove(D().itemAsks, i) return end end
    end

    -- Itens nao eternos de um jogador (Maldicao fica na mesa dele, mas nao e item)
    local function itemsOf(color)
        local list = {}
        for _, it in ipairs(FS4.Combat.getDestroyableItems(color)) do
            if not FS4.Combat.isCurse(it.guid, it.name) then table.insert(list, { guid = it.guid, name = it.name, ownerColor = color }) end
        end
        return list
    end

    local function shopItems()
        local list = {}
        for i = 1, 5 do
            local card = FS4.Shop.getCardInSlot(i)
            if FS4.TableAPI.isValid(card) and card.tag == "Card" then
                table.insert(list, { guid = card.getGUID(), name = FS4.TableAPI.getCardDisplayName(card, "Item da Loja"), slotId = i, eternal = FS4.Combat.isEternal(card) })
            end
        end
        return list
    end

    -- Itens nao eternos em jogo: os dos jogadores, comecando por color, e os da Loja
    function Asks.itemsInPlay(color)
        local list = {}
        for _, c in ipairs(FS4.GroupFights.turnOrderFrom(color)) do
            for _, it in ipairs(itemsOf(c)) do
                it.label = it.name .. " (" .. FS4.Config.getColorName(c) .. ")"
                table.insert(list, it)
            end
        end
        for _, it in ipairs(shopItems()) do
            if not it.eternal then
                it.label = it.name .. " (Loja)"
                table.insert(list, it)
            end
        end
        return list
    end

    local function findIn(list, guid)
        for _, it in ipairs(list) do if it.guid == guid then return it end end
        return nil
    end

    -- ------------------------------------------------------------------------
    -- DETONADOR REMOTO: cada jogador vota em um item em jogo; o mais votado e destruido
    -- ------------------------------------------------------------------------
    KINDS.detonator = function(_, color, cardName)
        if not Asks.itemsInPlay(color)[1] then
            say("TRIGGER", cardName .. ": nada para votar", "Nao ha item nao eterno em jogo.", color)
            return true
        end
        say("TRIGGER", cardName .. ": votacao!", "Cada jogador vota em 1 item em jogo, na ordem do turno. Empate nao faz nada.", color)
        return push({ kind = "detonatorVote", owner = color, name = cardName, waiting = FS4.GroupFights.turnOrderFrom(color), votes = {} })
    end

    local function finishVote(ask)
        close(ask)
        local tally, best, tied = {}, nil, false
        for _, guid in ipairs(ask.votes) do
            tally[guid] = (tally[guid] or 0) + 1
        end
        for guid, n in pairs(tally) do
            if not best or n > tally[best] then best, tied = guid, false
            elseif n == tally[best] then tied = true end
        end
        if not best or tied then
            say("TRIGGER", ask.name .. ": " .. (tied and "empate" or "ninguem votou"), "Nada acontece.", ask.owner)
            return
        end
        local it = findIn(Asks.itemsInPlay(ask.owner), best)
        if not it then
            say("TRIGGER", ask.name .. ": o item votado saiu de jogo", "Nada acontece.", ask.owner)
        elseif it.ownerColor then
            CardEngine.executeEffect({ kind = "destroyCardGuid", targetGuid = best, itemOwnerColor = it.ownerColor }, ask.owner, ask.name)
        else
            FS4.TableAPI.discardCard(getObjectFromGUID(best), "TREASURE", false)
            say("LOJA", ask.name .. ": destruiu " .. it.label, "Foi o item mais votado.", ask.owner)
            Wait.time(function() FS4.Shop.refillSlot(it.slotId, true) FS4.HUD.refreshAll() end, 0.6)
        end
    end

    KINDS.detonatorVote = function(effect, color)
        local ask = find("detonatorVote", effect.key)
        if not ask or ask.waiting[1] ~= color then return false end
        local it = findIn(Asks.itemsInPlay(color), effect.targetGuid)
        ask.key = nextKey()
        if it then
            table.remove(ask.waiting, 1)
            table.insert(ask.votes, it.guid)
            say("TRIGGER", label(color) .. " votou em " .. it.label, ask.name .. ".", color)
        else
            FS4.Notifier.warnPlayer(color, "O item saiu de jogo", "Vote em outro.")
        end
        sync()
        return true
    end

    -- ------------------------------------------------------------------------
    -- MARTELO DE LEILAO: os outros jogadores disputam um item da Loja
    -- ------------------------------------------------------------------------
    KINDS.auction = function(effect, color, cardName)
        local opts = {}
        for _, it in ipairs(shopItems()) do
            table.insert(opts, { label = "Leiloar: " .. it.name, kind = "auctionStart", targetGuid = it.guid, slotId = it.slotId, itemName = it.name, cardGuid = effect.cardGuid, mustChoose = true })
        end
        if not opts[1] then
            FS4.Notifier.warnPlayer(color, "Loja vazia", "Nao ha item na Loja para leiloar.")
            return CardEngine.executeEffect({ kind = "rechargeSelf", cardGuid = effect.cardGuid }, color, cardName)
        end
        return CardEngine.openChoiceModal(color, cardName .. " — Escolha o item", opts)
    end

    KINDS.auctionStart = function(effect, color, cardName)
        cardName = cardName:gsub(" — .*$", "")
        if not findIn(shopItems(), effect.targetGuid) then return KINDS.auction(effect, color, cardName) end
        say("LOJA", cardName .. ": leilao de " .. effect.itemName .. "!", "Os outros jogadores dao lances na ordem do turno, a partir de 1c. Termina quando ninguem cobrir.", color)
        -- queue = quem ainda pode cobrir o lance atual, na ordem do turno
        return push({ kind = "auctionBid", owner = color, name = cardName, guid = effect.targetGuid, slotId = effect.slotId, itemName = effect.itemName, bid = 0, queue = FS4.Combat.playersAfter(color) })
    end

    -- O item continua no espaco dele da Loja (ou alguem so o levantou para ler)?
    local function auctionedCard(ask)
        local card = getObjectFromGUID(ask.guid)
        if not FS4.TableAPI.isValid(card) then return nil end
        if type(card.held_by_color) == "string" and card.held_by_color ~= "" then return card end
        local inSlot = FS4.Shop.getCardInSlot(ask.slotId)
        return FS4.TableAPI.isValid(inSlot) and inSlot.getGUID() == ask.guid and card or nil
    end

    local function finishAuction(ask)
        close(ask)
        local card, winner = auctionedCard(ask), ask.leader
        if not card then
            say("LOJA", ask.name .. ": leilao cancelado", ask.itemName .. " saiu da Loja.", ask.owner)
            return
        end
        if not winner then
            say("LOJA", ask.name .. ": ninguem deu lance", ask.itemName .. " continua na Loja.", ask.owner)
            return
        end
        local slot = FS4.TableAPI.findFreeItemSlot(winner)
        if FS4.TableAPI.getCoins(winner) < ask.bid or not slot then
            say("LOJA", ask.name .. ": venda cancelada", label(winner) .. " nao tem mais " .. ask.bid .. "¢ ou espaco na mesa.", ask.owner)
            return
        end
        FS4.TableAPI.changeCoins(winner, -ask.bid)
        FS4.TableAPI.changeCoins(ask.owner, ask.bid, false, true) -- receber pagamento nao e ganhar
        CardEngine.receivedNotGained(ask.guid, winner)
        card.setPositionSmooth({ slot.pos.x, slot.pos.y + 0.6, slot.pos.z }, false, false)
        card.setRotationSmooth(slot.rot, false, false)
        say("LOJA", label(winner) .. " levou " .. ask.itemName .. " por " .. ask.bid .. "¢", ask.name .. ": pagou o lance a " .. label(ask.owner) .. ".", winner)
        Wait.time(function() FS4.Shop.refillSlot(ask.slotId, true) FS4.HUD.refreshAll() FS4.CardButtons.refreshAll() end, 0.8)
    end

    KINDS.auctionBid = function(effect, color)
        local ask = find("auctionBid", effect.key)
        if not ask or ask.queue[1] ~= color then return false end
        ask.key = nextKey()
        local bid = tonumber(effect.bid)
        if not bid then
            table.remove(ask.queue, 1)
            say("LOJA", label(color) .. " passou", "Leilao de " .. ask.itemName .. ".", color)
        elseif bid > ask.bid and bid <= FS4.TableAPI.getCoins(color) then
            ask.bid, ask.leader, ask.queue = bid, color, {}
            -- Lance novo: todos os outros podem cobrir, inclusive quem ja tinha passado
            for _, c in ipairs(FS4.Combat.playersAfter(color)) do if c ~= ask.owner then table.insert(ask.queue, c) end end
            say("LOJA", label(color) .. " ofereceu " .. bid .. "¢", "Leilao de " .. ask.itemName .. ".", color)
        end
        sync()
        return true
    end

    local function bidOptions(ask, color)
        local opts = { { label = "Passar", kind = "auctionBid", key = ask.key, mustChoose = true } }
        for bid = ask.bid + 1, FS4.TableAPI.getCoins(color) do
            table.insert(opts, { label = "Oferecer " .. bid .. "¢", kind = "auctionBid", key = ask.key, bid = bid, mustChoose = true })
        end
        return opts
    end

    -- ------------------------------------------------------------------------
    -- PAPEIS DO DIVORCIO: o outro jogador da metade das moedas e dos loots, e 1 item; ele escolhe quais
    -- ------------------------------------------------------------------------
    KINDS.divorcePapers = function(effect, victim, cardName)
        local taker = effect.casterColor
        cardName = cardName:gsub(" — .*$", "")
        if not FS4.Config.isValidPlayerColor(taker) or taker == victim then return false end
        local coins = math.floor(FS4.TableAPI.getCoins(victim) / 2)
        local loots = math.floor(#FS4.Combat.getHandLootCards(victim) / 2)
        if coins > 0 then
            FS4.TableAPI.changeCoins(victim, -coins)
            FS4.TableAPI.changeCoins(taker, coins, false, true) -- receber nao e ganhar
        end
        say("TRIGGER", cardName .. ": " .. label(victim) .. " da " .. coins .. "¢, " .. loots .. " loot(s) e 1 item", "Metade, arredondada para baixo. " .. label(victim) .. " escolhe os loots e o item.", taker)
        return push({ kind = "divorceGive", color = victim, taker = taker, name = cardName, loots = loots, given = {} })
    end

    -- O que falta entregar: opcoes da janela, ou nil se acabou
    local function giveOptions(ask)
        local opts = {}
        if ask.loots > 0 then
            for _, h in ipairs(FS4.Combat.getHandLootCards(ask.color)) do
                if not ask.given[h.guid] then table.insert(opts, { label = "Dar: " .. h.name, kind = "divorceGive", key = ask.key, targetGuid = h.guid, mustChoose = true }) end
            end
            if opts[1] then return opts, ask.loots .. " loot(s)" end
            ask.loots = 0
        end
        for _, it in ipairs(itemsOf(ask.color)) do
            table.insert(opts, { label = "Dar: " .. it.name, kind = "divorceGive", key = ask.key, targetGuid = it.guid, itemName = it.name, mustChoose = true })
        end
        return opts[1] and opts or nil, "1 item"
    end

    KINDS.divorceGive = function(effect, color)
        local ask = find("divorceGive", effect.key)
        if not ask or ask.color ~= color then return false end
        local isItem = ask.loots == 0
        local still = findIn(isItem and itemsOf(color) or FS4.Combat.getHandLootCards(color), effect.targetGuid)
        ask.key = nextKey()
        if still and isItem then
            close(ask)
            CardEngine.receivedNotGained(still.guid, ask.taker)
            CardEngine.executeEffect({ kind = "transferCardGuidToPlayer", targetGuid = still.guid, destColor = ask.taker }, color, still.name)
        elseif still then
            ask.loots, ask.given[still.guid] = ask.loots - 1, true
            getObjectFromGUID(still.guid).deal(1, ask.taker)
            say("LOOT", label(color) .. " deu 1 loot a " .. label(ask.taker), ask.name .. ".", ask.taker)
        end
        sync()
        return true
    end

    -- ------------------------------------------------------------------------
    -- LEMEGETON: "a proxima vez que seu turno acabar, destrua um item que voce possui"
    -- ------------------------------------------------------------------------
    KINDS.lemegetonDebt = function(_, color)
        table.insert(D().destroyDebts, color)
        return true
    end

    KINDS.debtDestroy = function(effect, color)
        local ask = find("debtDestroy", effect.key)
        if not ask or ask.color ~= color then return false end
        local it = findIn(itemsOf(color), effect.targetGuid)
        ask.key = nextKey()
        if it then
            close(ask)
            CardEngine.executeEffect({ kind = "destroyCardGuid", targetGuid = it.guid, itemOwnerColor = color }, color, ask.name)
        end
        sync()
        return true
    end

    -- ------------------------------------------------------------------------
    -- BARGANHA DE KEEPER: os outros escolhem se ganham 1c; o dono ganha 1c, e mais 1c por quem aceitou
    -- ------------------------------------------------------------------------
    KINDS.keeperBargain = function(_, color, cardName)
        return push({ kind = "bargainAnswer", owner = color, name = cardName, waiting = FS4.Combat.playersAfter(color), accepted = 0 })
    end

    local function finishBargain(ask)
        close(ask)
        FS4.TableAPI.changeCoins(ask.owner, 1)
        if ask.accepted > 0 then FS4.TableAPI.changeCoins(ask.owner, ask.accepted) end
        say("TRIGGER", ask.name .. ": +" .. (1 + ask.accepted) .. "¢ para " .. label(ask.owner), "1¢, e mais 1¢ por jogador que escolheu ganhar (" .. ask.accepted .. ").", ask.owner)
    end

    KINDS.bargainAnswer = function(effect, color)
        local ask = find("bargainAnswer", effect.key)
        if not ask or ask.waiting[1] ~= color then return false end
        ask.key = nextKey()
        table.remove(ask.waiting, 1)
        if effect.accept then
            ask.accepted = ask.accepted + 1
            FS4.TableAPI.changeCoins(color, 1)
        end
        say("TRIGGER", label(color) .. (effect.accept and " ganhou 1¢" or " nao quis 1¢"), ask.name .. ".", color)
        sync()
        return true
    end

    -- ------------------------------------------------------------------------
    -- GLITCH: qual item da Loja copiar
    -- ------------------------------------------------------------------------
    function Asks.askGlitch(color, guid, name)
        return push({ kind = "glitchCopy", color = color, guid = guid, name = name, turn = D().turnNumber })
    end

    function Asks.dropGlitch(guid)
        local asks = D().itemAsks
        for i = #asks, 1, -1 do if asks[i].kind == "glitchCopy" and asks[i].guid == guid then table.remove(asks, i) end end
        sync()
    end

    KINDS.glitchCopy = function(effect, color)
        local ask = find("glitchCopy", effect.key)
        if not ask or ask.color ~= color then return false end
        ask.key = nextKey()
        if findIn(shopItems(), effect.targetGuid) then
            close(ask)
            KINDS.becomeCopy({ targetGuid = effect.targetGuid, cardGuid = ask.guid, glitch = true }, color, ask.name)
        end
        sync()
        return true
    end

    -- ------------------------------------------------------------------------
    -- JANELAS QUE FALTAM (GroupFights.sync)
    -- ------------------------------------------------------------------------
    -- Responde sozinho o que ja nao depende de ninguem. Devolve quem responde agora, ou nil se acabou
    local function settle(ask)
        if ask.kind == "detonatorVote" then
            if not ask.waiting[1] or not Asks.itemsInPlay(ask.owner)[1] then finishVote(ask) return nil end
            return ask.waiting[1]
        elseif ask.kind == "auctionBid" then
            while ask.queue[1] and FS4.TableAPI.getCoins(ask.queue[1]) <= ask.bid do table.remove(ask.queue, 1) end
            if not ask.queue[1] or not auctionedCard(ask) then finishAuction(ask) return nil end
            return ask.queue[1]
        elseif ask.kind == "divorceGive" then
            if giveOptions(ask) then return ask.color end
        elseif ask.kind == "bargainAnswer" then
            if not ask.waiting[1] then finishBargain(ask) end
            return ask.waiting[1]
        elseif ask.kind == "glitchCopy" then
            if shopItems()[1] then return ask.color end
            close(ask)
            say("TRIGGER", ask.name .. ": Loja vazia", "Nao ha item para copiar.", ask.color)
            return nil
        elseif itemsOf(ask.color)[1] then
            return ask.color
        end
        close(ask)
        say("TRIGGER", ask.name .. ": " .. label(ask.color) .. " nao tem item para " .. (ask.kind == "divorceGive" and "dar" or "destruir"), "So itens nao eternos contam.", ask.color)
        return nil
    end

    -- Chamado antes de cada sync: devolve { color, kind, key, open } de cada pergunta aberta
    function Asks.getQuestions()
        local list, asks = {}, {}
        for _, ask in ipairs(D().itemAsks) do table.insert(asks, ask) end
        for _, ask in ipairs(asks) do
            local color = settle(ask)
            if color then
                table.insert(list, { color = color, kind = ask.kind, key = ask.key, open = function()
                    local title, opts = ask.name, {}
                    if ask.kind == "detonatorVote" then
                        title = title .. " — Vote em 1 item"
                        for _, it in ipairs(Asks.itemsInPlay(color)) do
                            table.insert(opts, { label = it.label, kind = ask.kind, key = ask.key, targetGuid = it.guid, mustChoose = true })
                        end
                    elseif ask.kind == "auctionBid" then
                        title = ask.itemName .. " — " .. (ask.leader and (ask.bid .. "¢ de " .. FS4.Config.getColorName(ask.leader)) or "Lance a partir de 1¢")
                        opts = bidOptions(ask, color)
                    elseif ask.kind == "divorceGive" then
                        local what
                        opts, what = giveOptions(ask)
                        title = title .. " — Dar " .. what .. " a " .. FS4.Config.getColorName(ask.taker)
                    elseif ask.kind == "bargainAnswer" then
                        title = title .. " de " .. FS4.Config.getColorName(ask.owner) .. " — Quer ganhar 1¢?"
                        opts = {
                            { label = "Ganhar 1¢ (o dono tambem ganha 1¢)", kind = ask.kind, key = ask.key, accept = true, mustChoose = true },
                            { label = "Nao ganhar", kind = ask.kind, key = ask.key, accept = false, mustChoose = true }
                        }
                    elseif ask.kind == "glitchCopy" then
                        title = title .. " — Virar qual item da Loja?"
                        for _, it in ipairs(shopItems()) do
                            table.insert(opts, { label = "Copiar: " .. it.name, kind = ask.kind, key = ask.key, targetGuid = it.guid, mustChoose = true })
                        end
                    else
                        title = title .. " — Destruir 1 item seu"
                        for _, it in ipairs(itemsOf(color)) do
                            table.insert(opts, { label = "Destruir: " .. it.name, kind = ask.kind, key = ask.key, targetGuid = it.guid, mustChoose = true })
                        end
                    end
                    if opts and opts[1] then CardEngine.openChoiceModal(color, title, opts) end
                end })
            end
        end
        return list
    end

    local WAITING = { detonatorVote = "votar", auctionBid = "responder ao leilao", divorceGive = "escolher o que dar", debtDestroy = "escolher o item que vai destruir",
        bargainAnswer = "dizer se quer 1¢", glitchCopy = "escolher o item da Loja" }

    -- Motivo para a vez nao poder passar ainda, ou nil. Quem saiu da mesa nao trava o jogo: perde o
    -- voto ou o lance, da a primeira carta, e a divida do Lemegeton espera a volta
    function Asks.getPassBlock()
        for _ = 1, 200 do
            local again = false
            for _, q in ipairs(Asks.getQuestions()) do
                local ask = find(q.kind, q.key)
                if isSeated(q.color) then return ask.name .. ": espere " .. label(q.color) .. " " .. WAITING[q.kind] .. "." end
                if q.kind == "detonatorVote" or q.kind == "bargainAnswer" then table.remove(ask.waiting, 1) again = true
                elseif q.kind == "auctionBid" then table.remove(ask.queue, 1) again = true
                elseif q.kind == "glitchCopy" then close(ask) again = true
                elseif q.kind == "divorceGive" then KINDS.divorceGive(giveOptions(ask)[1], q.color) again = true end
                if again then break end
            end
            if not again then break end
        end
        sync()
        return nil
    end

    function Asks.onTurnEnding()
        local d = D()
        -- A vez acabou a forca: votacao e leilao param. O que alguem ja deve continua devendo
        for i = #d.itemAsks, 1, -1 do
            local kind = d.itemAsks[i].kind
            if kind == "bargainAnswer" then finishBargain(d.itemAsks[i])
            elseif kind == "detonatorVote" or kind == "auctionBid" then table.remove(d.itemAsks, i) end
        end
        for i = #d.destroyDebts, 1, -1 do
            if d.destroyDebts[i] == d.activeColor then
                table.remove(d.destroyDebts, i)
                table.insert(d.itemAsks, { kind = "debtDestroy", key = nextKey(), color = d.activeColor, name = FS4.CardsDB[LEMEGETON].nome })
            end
        end
    end

    -- ------------------------------------------------------------------------
    -- BOLINHAS DE GUDE: poe ou tira 1 ponto de uma carta nao eterna que ja tem ponto
    -- ------------------------------------------------------------------------
    -- Carta em jogo (mesa de um jogador ou Sala) com ponto, que nao seja eterna. Devolve carta e dono
    local function markedCard(guid)
        local card = getObjectFromGUID(guid)
        if FS4.CustomCards.getCounters(guid) <= 0 or not FS4.TableAPI.isValid(card) or FS4.Combat.isEternal(card) then return nil end
        local owner = FS4.CardButtons.findCardOwner(card)
        return owner and card or nil, owner
    end

    KINDS.marbles = function(effect, color, cardName)
        local guids, opts = {}, {}
        for guid in pairs(D().cardCounters) do table.insert(guids, guid) end
        table.sort(guids)
        for _, guid in ipairs(guids) do
            local card, owner = markedCard(guid)
            if card then
                local name = FS4.TableAPI.getCardDisplayName(card, "Carta")
                table.insert(opts, { label = name .. ": " .. FS4.CustomCards.getCounters(guid) .. " pt (" .. (owner == "ROOM" and "Sala" or FS4.Config.getColorName(owner)) .. ")", kind = "marblesPick", targetGuid = guid, itemName = name })
            end
        end
        if not opts[1] then
            FS4.Notifier.warnPlayer(color, "Nenhuma carta com ponto", "So vale para carta nao eterna em jogo que ja tenha ponto.")
            return CardEngine.executeEffect({ kind = "rechargeSelf", cardGuid = effect.cardGuid }, color, cardName)
        end
        return CardEngine.openChoiceModal(color, cardName .. " — Escolha a carta", opts)
    end

    KINDS.marblesPick = function(effect, color, cardName)
        return CardEngine.openChoiceModal(color, cardName:gsub(" — .*$", "") .. " — " .. effect.itemName, {
            { label = "Colocar 1 ponto", kind = "marblesApply", targetGuid = effect.targetGuid, delta = 1 },
            { label = "Tirar 1 ponto", kind = "marblesApply", targetGuid = effect.targetGuid, delta = -1 }
        })
    end

    -- Cartas em que o ponto novo pode disparar algo: o efeito delas poe o ponto e confere
    local COUNTER_TICKS = { cambionTick = true, alabasterBoxTick = true, chocolateMilkTick = true }
    Asks.COUNTER_TICKS = COUNTER_TICKS

    KINDS.marblesApply = function(effect, color)
        local card, owner = markedCard(effect.targetGuid)
        if not card then
            FS4.Notifier.warnPlayer(color, "A carta saiu de jogo", "Nenhum ponto mudou.")
            return false
        end
        local rule = CardEngine.ruleGuid(effect.targetGuid)
        local name, db = FS4.TableAPI.getCardDisplayName(card, "Carta"), FS4.CardsDB[rule]
        for _, ef in ipairs(effect.delta > 0 and owner ~= "ROOM" and db and db.efeitos or {}) do
            if COUNTER_TICKS[ef.kind] then return CardEngine.executeEffect({ kind = ef.kind, cardGuid = effect.targetGuid }, owner, name) end
        end
        local points = FS4.CustomCards.addCounters(effect.targetGuid, effect.delta, name, owner ~= "ROOM" and owner or color)
        if rule == "38091b" and points >= 6 then FS4.CustomCards.turnCardIntoSoul(effect.targetGuid, owner, name) end -- Alma Amaldicoada
        return true
    end

    -- ------------------------------------------------------------------------
    -- SACOLA DO KEEPER, fim do turno: descarte 1 loot; se nao puder, sofra 2 de dano
    -- ------------------------------------------------------------------------
    KINDS.keeperSack = function(_, color, cardName)
        cardName = cardName:gsub(" — .*$", "")
        local hand = FS4.Combat.getHandLootCards(color)
        if not hand[1] or CardEngine.hasBoardEffect(color, "greedProtection") then
            say("TRIGGER", cardName .. ": " .. label(color) .. " nao pode descartar loot", "Sofre 2 de dano em vez disso.", color)
            return CardEngine.dealNonCombatDamageToPlayer(color, 2, cardName)
        end
        if #hand == 1 then return CardEngine.executeEffect({ kind = "discardHandCardGuid", targetGuid = hand[1].guid }, color, cardName) end
        local opts = {}
        for _, h in ipairs(hand) do table.insert(opts, { label = "Descartar: " .. h.name, kind = "keeperSackDiscard", targetGuid = h.guid, mustChoose = true }) end
        return CardEngine.openChoiceModal(color, cardName .. " — Descarte 1 loot", opts)
    end

    KINDS.keeperSackDiscard = function(effect, color, cardName)
        -- A carta saiu da mao com a janela aberta: pergunta de novo
        if not findIn(FS4.Combat.getHandLootCards(color), effect.targetGuid) then return KINDS.keeperSack({}, color, cardName) end
        return CardEngine.executeEffect({ kind = "discardHandCardGuid", targetGuid = effect.targetGuid }, color, (cardName:gsub(" — .*$", "")))
    end

    -- ------------------------------------------------------------------------
    -- ADUBO: a proxima acao de loot de um jogador, inteira (loot 3 = 3 cartas), vem do topo do descarte
    -- ------------------------------------------------------------------------
    KINDS.compost = function(_, color, cardName)
        D().compost = (tonumber(D().compost) or 0) + 1
        say("LOOT", cardName .. ": o proximo loot vem do descarte", "Vale para o proximo jogador que for pegar loot, e para todas as cartas daquele loot.", color)
        return true
    end

    -- A carta de cima do descarte de loot vai para a mao. false = descarte vazio
    function Asks.takeTopDiscard(color)
        local pile = FS4.TableAPI.getDiscardObject("LOOT")
        if not FS4.TableAPI.isValid(pile) then return false end
        if pile.tag == "Card" then
            pile.deal(1, color)
        else
            local p = pile.getPosition()
            pile.takeObject({ position = { p.x, p.y + 2, p.z }, smooth = false, callback_function = function(card)
                if FS4.TableAPI.isValid(card) then card.deal(1, color) end
            end })
        end
        return true
    end

    -- TableAPI.drawLootToPlayer pergunta uma vez por loot. nil = sem Adubo; senao, as cartas (GUID) que saem
    -- do descarte, a de cima primeiro. Com menos cartas la, sao so as que houver, e o efeito acaba
    function Asks.claimDiscard(color, count)
        local d = D()
        if (tonumber(d.compost) or 0) <= 0 then return nil end
        d.compost = d.compost - 1
        local pile, list = FS4.TableAPI.getDiscardObject("LOOT"), {}
        if FS4.TableAPI.isValid(pile) then
            local cards = pile.tag == "Deck" and pile.getObjects() or { { guid = pile.getGUID() } }
            local first, step = #cards, -1 -- no TTS, a ultima da lista e a de cima de um monte virado para cima
            if pile.is_face_down then first, step = 1, 1 end
            for i = first, first + step * (math.min(count, #cards) - 1), step do table.insert(list, cards[i].guid) end
        end
        say("LOOT", "Adubo: " .. label(color) .. " pega " .. #list .. " loot(s) do topo do descarte",
            #list < count and ("O descarte so tinha " .. #list .. " de " .. count .. ". O efeito acabou.") or "O loot viria do baralho.", color)
        return list
    end

    -- ------------------------------------------------------------------------
    -- OLHO DO GUPPY: os outros jogadores jogam com a mao revelada
    -- ------------------------------------------------------------------------
    -- O TTS so abre todas as maos de uma vez (Hands.hiding = 3). A mao do dono continua secreta
    -- escondendo as cartas dela, uma a uma, dos outros jogadores.
    local OPEN_HANDS = 3

    local function getHidden() return D().handHidden end

    local function reveal(guid)
        getHidden()[guid] = nil
        local card = getObjectFromGUID(guid)
        if FS4.TableAPI.isValid(card) then pcall(function() card.setHiddenFrom({}) end) end
    end

    function Asks.syncHands()
        local d = D()
        local owners = {}
        if d.started and CardEngine.isAround(GUPPYS_EYE) then
            for _, c in ipairs(d.activePlayers or {}) do if CardEngine.hasBoardGuid(c, GUPPYS_EYE) then table.insert(owners, c) end end
        end
        if not owners[1] and not d.handsBefore then return end
        if type(Hands) ~= "table" and type(Hands) ~= "userdata" then return end

        local secret = #owners == 1 and owners[1] or nil -- com dois donos, um ve a mao do outro
        local inHand = {}
        for _, card in ipairs(secret and Player[secret].getHandObjects() or {}) do inHand[card.getGUID()] = card end
        for guid, card in pairs(inHand) do
            if getHidden()[guid] ~= secret and FS4.DeckLook.hideFromOthers(card, secret) then getHidden()[guid] = secret end
        end
        local left = {}
        for guid in pairs(getHidden()) do if not inHand[guid] then table.insert(left, guid) end end

        if owners[1] then
            if not d.handsBefore then
                d.handsBefore = tonumber(Hands.hiding) or 1
                say("TRIGGER", "Olho do Guppy: maos reveladas!", secret and ("Os outros jogadores jogam com a mao aberta enquanto a carta de " .. label(secret) .. " estiver em jogo.") or "Ha mais de um Olho do Guppy em jogo.", owners[1])
            end
            Hands.hiding = OPEN_HANDS
        else
            Hands.hiding = d.handsBefore
            d.handsBefore = nil
        end
        for _, guid in ipairs(left) do reveal(guid) end
    end

    FS4.ItemAsks = Asks
end
