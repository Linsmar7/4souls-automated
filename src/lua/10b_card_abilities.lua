-- ============================================================================
-- 10b_card_abilities.lua — Pontos nas cartas, cartas que mudam de dono ou viram alma, e a habilidade
-- ativada (girar) ou paga ($) resolvendo na Pilha. O que cada carta faz fica em CustomCards.DEFS (10r_card_table.lua)
-- ============================================================================

FS4 = FS4 or {}

do
    local CustomCards = {}
    local CardEngine = FS4.CardEngine
    local KINDS = CardEngine.KINDS
    local Common = FS4.Common
    local D, say, colorName, plain, nameOf, warn, cardOf, players, modal = Common.data, Common.say, Common.colorName, Common.plain, Common.nameOf, Common.warn, Common.cardOf, Common.players, Common.modal
    local has, catalogName = Common.has, Common.catalogName
    local TableAPI = FS4.TableAPI

    CustomCards.DEFS = {} -- [guid] = { hasCounters, hasLevels, active, onActivate, paid }

    -- ------------------------------------------------------------------------
    -- PONTOS
    -- ------------------------------------------------------------------------
    function CustomCards.getCounters(guid)
        if not guid then return 0 end
        return tonumber((D().cardCounters or {})[guid]) or 0
    end
    function CustomCards.setCounters(guid, val)
        if not guid then return 0 end
        D().cardCounters = D().cardCounters or {}
        val = math.max(0, math.floor(tonumber(val) or 0))
        D().cardCounters[guid] = val
        if FS4.MaxLife.changesWithPoints(CardEngine.ruleGuid(guid)) then FS4.MaxLife.syncLifeBonus() end -- Hipercoagulacao
        FS4.CardButtons.refreshCardByGuid(guid)
        FS4.Combat.refreshAttackCounters()
        return val
    end
    function CustomCards.addCounters(guid, delta, cardName, ownerColor)
        local novo = CustomCards.setCounters(guid, CustomCards.getCounters(guid) + (tonumber(delta) or 1))
        if cardName then
            local s = (delta >= 0) and ("+" .. tostring(delta)) or tostring(delta)
            say("TRIGGER", tostring(cardName) .. ": " .. s .. " pt (total: " .. tostring(novo) .. ")", "Contador de " .. tostring(cardName) .. " atualizado automaticamente.", ownerColor)
        end
        return novo
    end

    -- ------------------------------------------------------------------------
    -- O QUE VARIAS HABILIDADES FAZEM COM A PROPRIA CARTA
    -- ------------------------------------------------------------------------
    -- Nada a fazer: avisa e recarrega a carta, em vez de gastar a ativacao. title = no lugar do nome da carta
    function CustomCards.nothingToDo(guid, color, cardName, text, title)
        warn(color, title or cardName, text)
        if guid then KINDS.rechargeSelf({ cardGuid = guid }, color, plain(cardName)) end
        return true
    end

    -- "Destrua isto". false = nao havia o que destruir (copia feita pela Carta "?")
    function CustomCards.destroySelf(guid)
        local card = cardOf(guid)
        if not card then return false end
        TableAPI.discardCard(card, "TREASURE", false)
        return true
    end

    -- Entrega a carta a outro jogador, a escolha do dono. mustChoose: fechar no X nao cancela (o custo ja foi pago)
    function CustomCards.giveCardToOtherPlayer(cardGuid, fromColor, cardName, mustChoose)
        local opts = {}
        for _, c in ipairs(players()) do
            if c ~= fromColor then
                table.insert(opts, { label = "Dar para " .. colorName(c), kind = "transferCardGuidToPlayer", targetGuid = cardGuid, destColor = c, mustChoose = mustChoose })
            end
        end
        if #opts == 1 then KINDS.transferCardGuidToPlayer(opts[1], fromColor, cardName)
        elseif opts[1] then modal(fromColor, cardName .. " — Entregar a Outro Jogador", opts) end
    end

    -- A carta vira alma e vai para a area de almas do dono
    function CustomCards.turnCardIntoSoul(cardGuid, ownerColor, cardName)
        return FS4.BonusSouls.awardCard(getObjectFromGUID(cardGuid), ownerColor, tostring(cardName) .. " virou uma alma.")
    end

    -- ------------------------------------------------------------------------
    -- RESOLVER NA PILHA: ATIVAR (girar a carta) E PAGAR ($)
    -- ------------------------------------------------------------------------
    -- A regra e a que a carta tinha ao ser ativada (effect.ruleGuid): a copia pode acabar com a Pilha aberta
    local function ruleOf(effect) return effect.ruleGuid or CardEngine.ruleGuid(effect.cardGuid) end

    local function ruleName(rule)
        local name = rule and FS4.CardsDB[rule] and catalogName(rule)
        return name ~= "" and name or nil
    end
    KINDS.resolveCardActivation = function(effect, color, cardName)
        local guid, rule = effect.cardGuid, ruleOf(effect)
        local db, def, card = FS4.CardsDB[rule], CustomCards.DEFS[rule], cardOf(guid)
        local name = ruleName(rule) or (card and nameOf(card, "Item")) or cardName
        if def and def.onActivate then
            def.onActivate({ guid = guid, obj = card, ownerColor = color, name = name })
            return true
        end
        local ran = false
        for _, ef in ipairs(CardEngine.markedEffects(guid, db and db.efeitos or {})) do
            if ef.trigger == "onActivate" and CardEngine.runEffectDef(CardEngine.withGuid(ef, guid), color, name) then ran = true end
        end
        if ran then return true end
        if PERSONAGENS[guid] or (db and db.tipo == "PERSONAGEM") then return CardEngine.activateCharacter(color, card) end
        say("TRIGGER", name .. " ativada (" .. Common.label(color) .. ")", "Habilidade ativada resolvida da Pilha.", color)
        return true
    end
    KINDS.resolvePaidAbility = function(effect, color, cardName)
        local guid, rule = effect.cardGuid, ruleOf(effect)
        local def = CustomCards.DEFS[rule]
        local paid = def and def.paid and def.paid[tonumber(effect.payIndex) or 1]
        if not paid then return false end
        local name = ruleName(rule) or cardName
        if paid.handler then
            paid.handler({ guid = guid, ownerColor = color, name = name })
        elseif paid.rollTable then
            -- Chave Mestre e Vagabundo Explosivo podem rolar 3 vezes
            for _ = 1, effect.times or 1 do CardEngine.runEffectDef({ mode = "rollTable", rollTable = paid.rollTable, sourceCardGuid = guid }, color, name) end
        elseif paid.effect then
            return CardEngine.runEffectDef(CardEngine.withGuid(paid.effect, guid), color, name)
        end
        return true
    end

    -- O custo em cartas de loot foi pago: a habilidade vai para a Pilha
    KINDS.paidAbilityReady = function(effect, color, cardName)
        FS4.CardButtons.pushPaidAbility(effect.cardGuid, effect.ruleGuid, effect.payIndex, color, cardName, effect.discarded)
        return true
    end

    -- Moeda Trapaceira: itens "$" custam 1c a menos para ativar. Salas nao sao itens
    function CustomCards.activationCost(color, cost, isItemCard)
        return math.max(0, cost - (isItemCard and has(color, "fbd4db") and 1 or 0))
    end

    FS4.CustomCards = CustomCards
end
