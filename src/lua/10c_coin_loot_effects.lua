-- ============================================================================
-- 10c_coin_loot_effects.lua — Efeitos de moedas e de cartas de Loot: ganhar, perder, roubar, dar, comprar,
-- descartar e devolver ao baralho. Quem recebe o efeito e sempre color
-- ============================================================================

FS4 = FS4 or {}

do
    local CardEngine = FS4.CardEngine
    local KINDS = CardEngine.KINDS
    local amountOf = CardEngine.amountOf
    local Common = FS4.Common
    local say, label, plain, valid, cardOf = Common.say, Common.label, Common.plain, Common.valid, Common.cardOf
    local TableAPI = FS4.TableAPI

    -- "Efeito automatico de X (texto do efeito)."
    local function automatic(effect, cardName) return "Efeito automatico de " .. cardName .. " (" .. tostring(effect.desc or "") .. ")." end

    -- ------------------------------------------------------------------------
    -- MOEDAS
    -- ------------------------------------------------------------------------
    KINDS.gainCoins = function(effect, color, cardName)
        local amount = amountOf(effect)
        TableAPI.changeCoins(color, amount)
        say("TRIGGER", cardName .. ": +" .. amount .. "c (" .. label(color) .. ")", automatic(effect, cardName), color)
        return true
    end

    KINDS.loseCoins = function(effect, color, cardName)
        if CardEngine.hasBoardEffect(color, "greedProtection") then
            say("TRIGGER", "Costela do Greed protegeu moedas de " .. label(color) .. "!", "Habilidades nao podem fazer " .. label(color) .. " perder dinheiro (" .. cardName .. ").", color)
            return true
        end
        local amount = amountOf(effect)
        TableAPI.changeCoins(color, -amount)
        say("TRIGGER", cardName .. ": -" .. amount .. "c (" .. label(color) .. ")", automatic(effect, cardName), color)
        return true
    end

    KINDS.doubleCoins = function(_, color, cardName)
        local coins = TableAPI.getCoins(color)
        if coins > 0 then TableAPI.changeCoins(color, coins) end
        say("LOOT", cardName .. ": moedas dobradas (" .. coins .. "c -> " .. coins * 2 .. "c)", "Efeito automatico de " .. cardName .. " para " .. label(color) .. ".", color)
        return true
    end

    -- A vitima e color; o ladrao e quem usou a carta
    KINDS.stealCoins = function(effect, victim, cardName)
        local thief = effect.casterColor or FS4.State.data.activeColor or victim
        local stolen = math.min(TableAPI.getCoins(victim), math.max(0, amountOf(effect)))
        if stolen > 0 then
            TableAPI.changeCoins(victim, -stolen)
            TableAPI.changeCoins(thief, stolen, false, true) -- roubar nao e ganhar
        end
        say("LOOT", label(thief) .. " roubou " .. stolen .. "c de " .. label(victim), "Efeito automatico de " .. cardName .. ".", thief)
        return true
    end

    -- Moeda Torta: quem ativou rola; o escolhido dobra ou perde tudo
    KINDS.crookedPennyTarget = function(effect, color, cardName)
        local roll = effect.roll
        if not roll then return FS4.Stack.rollThen(effect.casterColor or color, color, cardName, effect) end
        local coins, name = TableAPI.getCoins(color), Common.colorName(color)
        if roll <= 3 then
            TableAPI.changeCoins(color, coins)
            say("LOJA", "Moeda Torta (" .. roll .. "): dobrou moedas de " .. name .. "!", "1-3 dobra moedas.", color)
        elseif not FS4.Loots.isShielded(color, cardName, "perder dinheiro") then
            TableAPI.changeCoins(color, -coins)
            say("LOJA", "Moeda Torta (" .. roll .. "): " .. name .. " perdeu todas as moedas!", "4-6 perde todas as moedas.", color)
        end
        return true
    end

    -- Moeda de Madeira: quem ativou rola; o escolhido ganha
    KINDS.woodenNickelRoll = function(effect, color, cardName)
        local roll = effect.roll
        if not roll then return FS4.Stack.rollThen(effect.casterColor or color, color, cardName, effect) end
        TableAPI.changeCoins(color, roll)
        say("TRIGGER", cardName .. " (" .. roll .. "): +" .. roll .. "c (" .. label(color) .. ")", "Moeda de Madeira rolou " .. roll .. " e concedeu +" .. roll .. "c.", color)
        return true
    end

    KINDS.aceOfDiamonds = function(_, color, cardName)
        local slots = tonumber(FS4.State.data.monsterSlotsCount) or FS4.Config.DEFAULT_MONSTER_SLOTS
        local hand = TableAPI.getHandCount(color)
        local total = slots + hand
        if total > 0 then TableAPI.changeCoins(color, total) end
        say("LOOT", cardName .. ": +" .. total .. "c (" .. label(color) .. ")", slots .. " espaco(s) de monstro + " .. hand .. " loot(s) na mao = +" .. total .. "c.", color)
        return true
    end

    -- XIV. Equilibrio: 1 de dano por 4c, ou 2 por 8c
    KINDS.temperanceChoice = function(effect, color, cardName)
        local damage = amountOf(effect) == 2 and 2 or 1
        local coins = damage * 4
        CardEngine.dealNonCombatDamageToPlayer(color, damage, cardName)
        TableAPI.changeCoins(color, coins)
        say("LOOT", cardName .. ": -" .. damage .. " Vida e +" .. coins .. "c (" .. label(color) .. ")", "XIV. Equilibrio aplicado em " .. label(color) .. ".", color)
        return true
    end

    -- VIII. Justica: quem usou iguala as moedas e os loots aos do escolhido
    KINDS.justiceMatch = function(effect, target, cardName)
        local caster = effect.casterColor or FS4.State.data.activeColor or target
        local coins = math.max(0, TableAPI.getCoins(target) - TableAPI.getCoins(caster))
        local loots = math.max(0, TableAPI.getHandCount(target) - TableAPI.getHandCount(caster))
        if coins > 0 then TableAPI.changeCoins(caster, coins) end
        if loots > 0 then TableAPI.drawLootToPlayer(caster, loots) end
        say("LOOT", cardName .. ": +" .. coins .. "c e +" .. loots .. " Loot (" .. label(caster) .. ")",
            "VIII. Justica igualou moedas e loots de " .. label(caster) .. " aos de " .. label(target) .. ".", caster)
        return true
    end

    -- ------------------------------------------------------------------------
    -- COMPRAR LOOT
    -- ------------------------------------------------------------------------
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

    -- Premio de Consolacao: um loot por alma que falta para alcancar o lider
    KINDS.consolationPrize = function(_, color, cardName)
        local mine = TableAPI.countPlayerSouls(color)
        local most = mine
        for _, c in ipairs(Common.players()) do most = math.max(most, TableAPI.countPlayerSouls(c)) end
        if most > mine then
            TableAPI.drawLootToPlayer(color, most - mine)
            say("LOOT", cardName .. ": +" .. most - mine .. " Loot (" .. label(color) .. ")", "Diferenca de almas para o lider (" .. most .. " - " .. mine .. ").", color)
        end
        return true
    end

    -- Dois de Paus: ate o fim do turno
    KINDS.setDoubleLootColor = function(_, color)
        FS4.State.data.doubleLootColor = color
        say("LOOT", "Dois de Paus: saques dobrados para " .. Common.colorName(color) .. "!", "Ate o fim do turno, saques de Loot sao dobrados.", color)
        return true
    end

    -- ------------------------------------------------------------------------
    -- NO FIM DO TURNO, CONFORME AS MOEDAS E A MAO
    -- ------------------------------------------------------------------------
    KINDS.edenBlessingEnd = function(_, color, cardName)
        if TableAPI.getCoins(color) == 0 then
            TableAPI.changeCoins(color, 6)
            say("LOJA", cardName .. ": +6c (0 moedas)!", "Bencao do Eden disparou no fim do turno.", color)
        end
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
    -- LOOT DE MAO EM MAO
    -- ------------------------------------------------------------------------
    KINDS.stealCardGuid = function(effect, thief, cardName)
        local card, victim = cardOf(effect.targetGuid), effect.victimColor
        if not card then return false end
        local name = Common.nameOf(card, "Loot")
        pcall(function() card.deal(1, thief) end)
        say("LOOT", label(thief) .. " roubou 1 Loot de " .. label(victim), cardName .. ": " .. name .. " saiu da mao de " .. label(victim) .. ".", thief)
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
        local hand = FS4.Combat.getHandLootCards(color)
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
        return CardEngine.openChoiceModal(color, "Dar 1 Loot a " .. Common.colorName(effect.destColor), opts)
    end

    KINDS.giveLootCard = function(effect, color, cardName)
        local card = cardOf(effect.cardGuid)
        if not card then
            FS4.Notifier.warnPlayer(color, "Carta nao encontrada", "Entregue 1 Loot manualmente.")
            return true
        end
        card.deal(1, effect.destColor)
        say("LOOT", label(color) .. " deu 1 Loot a " .. label(effect.destColor), "Aceitou o Loot de " .. cardName .. ".", color)
        return true
    end

    -- ------------------------------------------------------------------------
    -- DA MAO PARA O DESCARTE OU PARA O BARALHO
    -- ------------------------------------------------------------------------
    KINDS.discardHandCardGuid = function(effect, color, cardName)
        local card = cardOf(effect.targetGuid)
        if not card then return false end
        local name = Common.nameOf(card, "Loot")
        TableAPI.discardCard(card, "LOOT", true)
        say("LOOT", label(color) .. " descartou " .. name, "Descarte forcado por " .. cardName .. ".", color)
        return true
    end

    -- Compra 3 e devolve amount ao topo, uma por vez
    KINDS.lootAndPutTop = function(effect, color, cardName)
        local amount = amountOf(effect)
        TableAPI.drawLootToPlayer(color, 3, function()
            Wait.time(function() KINDS.promptPutHandTopLoot({ amount = amount }, color, cardName) end, 0.4)
        end)
        say("LOOT", cardName .. ": +3 Loot (devolva " .. amount .. " ao topo)", label(color) .. " comprou 3 Loots e escolhera " .. amount .. " carta(s) para o topo do deck.", color)
        return true
    end

    KINDS.promptPutHandTopLoot = function(effect, color, cardName)
        local amount, opts = amountOf(effect), {}
        for _, h in ipairs(FS4.Combat.getHandLootCards(color)) do
            table.insert(opts, { label = "Topo Loot: " .. h.name, kind = "putHandCardTopLoot", targetGuid = h.guid, remainingPutBack = amount, mustChoose = true })
        end
        if not opts[1] then return true end
        return CardEngine.openChoiceModal(color, plain(cardName) .. " — Devolver ao Topo (" .. amount .. ")", opts)
    end
end
