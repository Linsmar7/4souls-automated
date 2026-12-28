-- ============================================================================
-- 10c_loot_effects.lua — Efeitos que compram, dao, roubam e trocam cartas de loot.
-- O descarte de loot fica em 10c_loot_discard.lua; olhar a mao de alguem, em 10d_deck_look.lua
-- ============================================================================

FS4 = FS4 or {}

do
    local CardEngine = FS4.CardEngine
    local KINDS = CardEngine.KINDS
    local Common = FS4.Common
    local D, say, label, colorName, plain, warn, valid, cardOf, players = Common.data, Common.say, Common.label, Common.colorName, Common.plain, Common.warn, Common.valid, Common.cardOf, Common.players
    local everyone, others, modal, catalogName = Common.everyone, Common.others, Common.modal, Common.catalogName
    local amountOf = CardEngine.amountOf
    local TableAPI = FS4.TableAPI
    local PlayerCards = FS4.PlayerCards

    -- ------------------------------------------------------------------------
    -- COMPRAR
    -- ------------------------------------------------------------------------
    -- "Efeito automatico de X (texto do efeito)."
    local function automatic(effect, cardName) return "Efeito automatico de " .. cardName .. " (" .. tostring(effect.desc or "") .. ")." end

    KINDS.drawLoot = function(effect, color, cardName)
        local amount = amountOf(effect)
        TableAPI.drawLootToPlayer(color, amount)
        say("TRIGGER", cardName .. ": +" .. amount .. " Loot (" .. label(color) .. ")", automatic(effect, cardName), color)
        return true
    end
    KINDS.jeraLoot = function(_, color, cardName)
        local hand = TableAPI.getHandCount(color)
        if hand > 0 then TableAPI.drawLootToPlayer(color, hand) end
        say("LOOT", cardName .. ": +" .. hand .. " Loot (" .. label(color) .. ")", "Jera comprou " .. hand .. " carta(s) de loot (igual ao numero na mao).", color)
        return true
    end

    -- Dois de espadas: X = mao do escolhido, e quem compra e quem jogou
    KINDS.lootLikeHand = function(effect, target, cardName)
        local caster, n = effect.casterColor or target, TableAPI.getHandCount(target)
        if n > 0 then TableAPI.drawLootToPlayer(caster, n) end
        say("LOOT", cardName .. ": +" .. n .. " Loot (" .. label(caster) .. ")", label(target) .. " tem " .. n .. " carta(s) na mao.", caster)
        return true
    end
    -- Premio de Consolacao: um loot por alma que falta para alcancar o lider
    KINDS.consolationPrize = function(_, color, cardName)
        local mine = TableAPI.countPlayerSouls(color)
        local most = mine
        for _, c in ipairs(players()) do most = math.max(most, TableAPI.countPlayerSouls(c)) end
        if most > mine then
            TableAPI.drawLootToPlayer(color, most - mine)
            say("LOOT", cardName .. ": +" .. most - mine .. " Loot (" .. label(color) .. ")", "Diferenca de almas para o lider (" .. most .. " - " .. mine .. ").", color)
        end
        return true
    end
    -- Dois de Paus: ate o fim do turno
    KINDS.setDoubleLootColor = function(_, color)
        D().doubleLootColor = color
        say("LOOT", "Dois de Paus: saques dobrados para " .. colorName(color) .. "!", "Ate o fim do turno, saques de Loot sao dobrados.", color)
        return true
    end
    KINDS.polaroidEnd = function(_, color, cardName)
        if TableAPI.getHandCount(color) == 0 then
            TableAPI.drawLootToPlayer(color, 2)
            say("LOOT", cardName .. ": +2 Loot (mao vazia)!", "Polaroid disparou no fim do turno.", color)
        end
        return true
    end
    KINDS.starterDeckEnd = function(_, color, cardName)
        if TableAPI.getHandCount(color) >= 8 then
            TableAPI.drawLootToPlayer(color, 2)
            say("LOOT", cardName .. ": +2 Loot (8+ cartas)!", "Deck Inicial disparou no fim do turno.", color)
        end
        return true
    end

    -- ------------------------------------------------------------------------
    -- TROCAR COM O TOPO DO BARALHO
    -- ------------------------------------------------------------------------
    -- Compra 3 e devolve amount ao topo, uma por vez
    KINDS.lootAndPutTop = function(effect, color, cardName)
        local amount = amountOf(effect)
        TableAPI.drawLootToPlayer(color, 3, function()
            Wait.time(function() KINDS.promptPutHandTopLoot({ amount = amount }, color, cardName) end, 0.4)
        end)
        say("LOOT", cardName .. ": +3 Loot (devolva " .. amount .. " ao topo)", label(color) .. " comprou 3 Loots e escolhera " .. amount .. " carta(s) para o topo do deck.", color)
        return true
    end
    -- Incubo, 2a opcao: ganha 1 loot e poe 1 carta da mao no topo do baralho
    KINDS.incubusLoot = function(_, color, cardName)
        TableAPI.drawLootToPlayer(color, 1, function()
            Wait.time(function() KINDS.promptPutHandTopLoot({ amount = 1 }, color, cardName) end, 0.8)
        end)
        return true
    end
    -- Bauzinho, 3-4: loot 2 e uma carta da mao volta ao topo
    KINDS.lootTwoTopOne = function(_, color, cardName)
        TableAPI.drawLootToPlayer(color, 2, function()
            Wait.time(function() KINDS.promptPutHandTopLoot({ amount = 1 }, color, cardName) end, 0.8)
        end)
        return true
    end
    KINDS.promptPutHandTopLoot = function(effect, color, cardName)
        local amount, opts = amountOf(effect), {}
        for _, h in ipairs(PlayerCards.hand(color)) do
            table.insert(opts, { label = "Topo Loot: " .. h.name, kind = "putHandCardTopLoot", targetGuid = h.guid, remainingPutBack = amount, mustChoose = true })
        end
        if not opts[1] then return true end
        return modal(color, plain(cardName) .. " — Devolver ao Topo (" .. amount .. ")", opts)
    end
    -- Pilulas: devolver ao topo do baralho uma carta da mao
    KINDS.putHandCardTopLoot = function(effect, color, cardName)
        local left, inHand = tonumber(effect.remainingPutBack) or 1, false
        for _, h in ipairs(PlayerCards.hand(color)) do inHand = inHand or h.guid == effect.targetGuid end
        if not inHand then return KINDS.promptPutHandTopLoot({ amount = left }, color, cardName) end
        FS4.DeckLook.whenFree("LOOT", function()
            local card = getObjectFromGUID(effect.targetGuid)
            if not valid(card) then return end
            TableAPI.putInDeck(card, "LOOT", false)
            say("LOOT", label(color) .. " devolveu 1 carta ao topo de Loot", plain(cardName) .. ".", color)
            if left > 1 then
                Wait.time(function() KINDS.promptPutHandTopLoot({ amount = left - 1 }, color, cardName) end, 0.6)
            end
        end)
        return true
    end

    -- ------------------------------------------------------------------------
    -- DO DESCARTE PARA A MAO
    -- ------------------------------------------------------------------------
    local function takeFromDiscard(playerColor, guid, sourceName)
        local disc = TableAPI.getDiscardObject("LOOT")
        if not valid(disc) then return false end
        if disc.tag == "Card" then
            if disc.getGUID() ~= guid then return false end
            disc.deal(1, playerColor)
        else
            local found = false
            for _, info in ipairs(disc.getObjects()) do if info.guid == guid then found = true end end
            if not found then return false end
            disc.takeObject({ guid = guid, smooth = false, callback_function = function(c) if valid(c) then c.deal(1, playerColor) end end })
        end
        say("LOOT", sourceName .. ": recuperou " .. catalogName(guid), "Inicio do turno; veio do descarte de loot.", playerColor)
        return true
    end
    -- "Ponha uma carta X do descarte na sua mao" (Remedios da Mamae, Bomba Bob): se houver cartas diferentes, o
    -- jogador escolhe qual
    local function pullLootMatchingFromDiscard(playerColor, keyword, sourceName)
        local disc = TableAPI.getDiscardObject("LOOT")
        if not valid(disc) then return false end
        local opts, seen = {}, {}
        for _, info in ipairs(disc.tag == "Deck" and disc.getObjects() or { { guid = disc.getGUID() } }) do
            local db = FS4.CardsDB[info.guid]
            local text = db and (tostring(db.nome) .. " " .. tostring(db.descricao)) or ""
            if db and db.subtipo == keyword and not seen[text] then
                seen[text] = true
                local short = tostring(db.descricao or ""):gsub("%s+", " ")
                if #short > 45 then short = (short:sub(1, 45):match("^(.*) ") or "") .. "..." end
                table.insert(opts, { label = db.nome .. ": " .. short, kind = "pullFromDiscard", targetGuid = info.guid, keyword = keyword, mustChoose = true })
            end
        end
        if #opts <= 1 then return opts[1] ~= nil and takeFromDiscard(playerColor, opts[1].targetGuid, sourceName) end
        return modal(playerColor, sourceName .. " — Pegar qual carta do descarte?", opts)
    end

    KINDS.pullFromDiscard = function(effect, color, cardName)
        cardName = plain(cardName)
        if not effect.targetGuid or not takeFromDiscard(color, effect.targetGuid, cardName) then pullLootMatchingFromDiscard(color, effect.keyword, cardName) end
        return true
    end

    -- Terra Sagrada: a carta de cima do descarte (o monte do descarte fica com a face para cima)
    KINDS.topDiscardToHand = function(_, color, cardName)
        FS4.ItemAsks.takeTopDiscard(color)
        say("LOOT", cardName .. ": " .. label(color) .. " pegou o topo do descarte de loot", "Removeu 3 pontos.", color)
        return true
    end

    -- ------------------------------------------------------------------------
    -- DE MAO EM MAO
    -- ------------------------------------------------------------------------
    KINDS.stealCardGuid = function(effect, thief, cardName)
        local card, victim = cardOf(effect.targetGuid), effect.victimColor
        if not card then return false end
        local name = Common.nameOf(card, "Loot")
        pcall(function() card.deal(1, thief) end)
        say("LOOT", label(thief) .. " roubou 1 Loot de " .. label(victim), cardName .. ": " .. name .. " saiu da mao de " .. label(victim) .. ".", thief)
        return true
    end
    -- Alvo ja escolhido: a vitima e ownerColor e o ladrao e casterColor
    KINDS.stealRandomLoot = function(effect, victim, cardName)
        local thief = effect.casterColor or victim
        local hand = PlayerCards.hand(victim)
        if #hand == 0 or thief == victim then
            say("LOOT", cardName .. ": " .. label(victim) .. " sem cartas na mao", "Nada para roubar.", thief)
            return true
        end
        return KINDS.stealCardGuid({ targetGuid = hand[math.random(1, #hand)].guid, victimColor = victim }, thief, cardName)
    end
    -- A vitima (ownerColor) escolhe qual carta entregar
    KINDS.victimGivesLoot = function(effect, victim, cardName)
        local dest = effect.casterColor or effect.destColor
        if #PlayerCards.hand(victim) == 0 or dest == victim then
            say("LOOT", cardName .. ": " .. label(victim) .. " sem cartas na mao", "Nada para dar.", dest)
            return true
        end
        return KINDS.secondHandPick({ destColor = dest, page = 0 }, victim, cardName)
    end

    -- Moeda grudada, 1 a 3: a carta ja foi para o descarte ao resolver; daqui vai para a mao do vizinho
    KINDS.giveCardToLeftPlayer = function(effect, color, cardName)
        local left = others(color)[1] or color
        TableAPI.withCard(effect.sourceCardGuid, "LOOT", function(card) card.deal(1, left) end)
        say("LOOT", cardName .. " foi para a mao de " .. label(left), "O jogador a esquerda recebe a carta.", left)
        return true
    end

    -- Cada jogador da a mao inteira para o da esquerda, todos ao mesmo tempo (Entupidor, Caos)
    KINDS.passHandsLeft = function(_, color, cardName)
        local list, hands = everyone(), {}
        if #list < 2 then return true end
        for i, c in ipairs(list) do hands[i] = PlayerCards.hand(c) end
        for i in ipairs(list) do
            for _, h in ipairs(hands[i]) do
                local card = cardOf(h.guid)
                if card then pcall(function() card.deal(1, list[i % #list + 1]) end) end
            end
        end
        say("LOOT", cardName .. ": todos passaram a mao para a esquerda!", "Habilidade de " .. cardName .. ".", color)
        return true
    end

    -- Roupas de Segunda Mao: cada outro jogador pode ganhar 1 loot e dar 1 a quem ofereceu
    KINDS.secondHandOffer = function(_, color, cardName)
        for _, c in ipairs(players()) do
            if c ~= color then
                modal(c, cardName .. " (" .. colorName(color) .. ")", {
                    { label = "Ganhar 1 Loot e dar 1 carta", kind = "secondHandAccept", destColor = color },
                    { label = "Recusar", kind = "reminder", desc = "Recusou o Loot de " .. cardName }
                })
            end
        end
        return true
    end
    -- Roupas de Segunda Mao: compra 1 loot e depois da 1 a quem ofereceu
    KINDS.secondHandAccept = function(effect, color, cardName)
        TableAPI.drawLootToPlayer(color, 1, function()
            -- Espera a carta comprada chegar na mao para ela tambem poder ser escolhida
            Wait.time(function() KINDS.secondHandPick({ destColor = effect.destColor, page = 0 }, color, cardName) end, 0.8)
        end)
        return true
    end
    KINDS.secondHandPick = function(effect, color, cardName)
        local hand = PlayerCards.hand(color)
        if #hand == 0 then return true end
        -- O painel tem 4 botoes: 3 cartas por pagina quando a mao nao cabe
        local perPage = (#hand <= 4) and 4 or 3
        local first = (tonumber(effect.page) or 0) * perPage
        if first >= #hand then first = 0 end
        local opts = {}
        for i = first + 1, math.min(#hand, first + perPage) do
            table.insert(opts, { label = "Dar: " .. hand[i].name, kind = "giveLootCard", cardGuid = hand[i].guid, destColor = effect.destColor })
        end
        if #hand > perPage then
            table.insert(opts, { label = "Ver outras cartas", kind = "secondHandPick", destColor = effect.destColor, page = first / perPage + 1, onClose = true })
        else
            opts[1].onClose = true
        end
        return modal(color, "Dar 1 Loot a " .. colorName(effect.destColor), opts)
    end
    KINDS.giveLootCard = function(effect, color, cardName)
        local card = cardOf(effect.cardGuid)
        if not card then
            warn(color, "Carta nao encontrada", "Entregue 1 Loot manualmente.")
            return true
        end
        card.deal(1, effect.destColor)
        say("LOOT", label(color) .. " deu 1 Loot a " .. label(effect.destColor), "Aceitou o Loot de " .. cardName .. ".", color)
        return true
    end
    KINDS.admirerAsk = function(effect, giver, cardName)
        cardName = plain(cardName)
        local caster, opts = effect.casterColor, {}
        for _, h in ipairs(PlayerCards.hand(giver)) do
            table.insert(opts, { label = "Dar: " .. h.name, kind = "admirerGive", targetGuid = h.guid, casterColor = caster, mustChoose = true })
        end
        if not opts[1] then warn(caster, cardName, label(giver) .. " nao tem carta de loot.") return true end
        return modal(giver, cardName .. " — Dar uma carta a " .. label(caster), opts)
    end
    KINDS.admirerGive = function(effect, giver, cardName)
        local caster, inHand = effect.casterColor, nil
        for _, h in ipairs(PlayerCards.hand(giver)) do if h.guid == effect.targetGuid then inHand = h end end
        if not inHand then return KINDS.admirerAsk({ casterColor = caster }, giver, cardName) end
        local card, silenced = getObjectFromGUID(effect.targetGuid), D().silencedExceptColor
        say("LOOT", plain(cardName) .. ": " .. label(giver) .. " deu " .. inHand.name, "Carta revelada; " .. label(caster) .. " deve joga-la se puder.", caster)
        if (silenced and silenced ~= caster) or not FS4.Stack.registerLootPlay(caster) then card.deal(1, caster) return true end
        local p = FS4.Config.LOOT_PLAY_POS
        card.setPositionSmooth({ p.x, p.y or 2.6, p.z }, false, false)
        card.setRotationSmooth({ 0, 180, 0 }, false, false)
        FS4.Stack.push({ type = "LOOT", ownerColor = caster, title = inHand.name, cardGuid = effect.targetGuid, deductedLootPlay = false,
            details = "Motivo: " .. plain(cardName) .. " — nao gasta a jogada de loot." })
        return true
    end

    -- ------------------------------------------------------------------------
    -- LIVRO DA VIRTUDE
    -- ------------------------------------------------------------------------
    KINDS.bookShare = function(_, color, cardName)
        local list = others(color)
        if #list < 2 then return KINDS.bookShareLoot({ casterColor = color }, list[1] or color, cardName) end
        return CardEngine.openTargetPicker(color, cardName .. " — Quem ganha 1 loot com voce?", { kind = "bookShareLoot", mustChoose = true }, "chooseOtherPlayer")
    end
    KINDS.bookShareLoot = function(effect, color, cardName)
        TableAPI.drawLootToPlayer(effect.casterColor, 1)
        if color ~= effect.casterColor then TableAPI.drawLootToPlayer(color, 1) end
        say("LOOT", plain(cardName) .. ": +1 Loot para " .. label(effect.casterColor) .. (color ~= effect.casterColor and " e " .. label(color) or ""), "Matou um monstro.", effect.casterColor)
        return true
    end
end
