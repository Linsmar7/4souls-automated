-- ============================================================================
-- 10k_monster_effects.lua — Efeitos dos monstros escritos no cadastro (cards_db.json), por gatilho.
-- Quem decide e quem rola e sempre o jogador ativo (livro de regras: as habilidades de monstro sao dele)
--   onAttackDeclared     alguem declarou ataque contra o monstro
--   onDamageTaken        o monstro sofreu dano de qualquer fonte, tambem no golpe que o mata
--   onCombatDamageTaken  so dano de combate
--   onDamagedByActive    so dano causado pelo jogador ativo
--   onDamageDealt        o monstro causou dano de combate a um jogador
--   onAttackerDamaged    o mesmo, mas so ao jogador atacante (nao a quem ataca junto)
--   onAttackRoll         a jogada de ataque do jogador atacante deu um numero, antes do dano dela
--   onAttackMissed       o jogador atacante errou uma jogada de ataque
--   onMonsterDeath, monsterReward, afterMonsterRewards   (10l_monster_deaths.lua)
--   onResolve            carta de evento que entrou em jogo (10m_monster_events.lua)
-- rollNumber no efeito: so vale quando a jogada de ataque deu esse numero
-- ============================================================================

FS4 = FS4 or {}

do
    local Effects = {}
    local CardEngine = FS4.CardEngine
    local KINDS = CardEngine.KINDS
    local Common = FS4.Common

    local function active() return FS4.State.data.activeColor end

    local function say(name, title, reason)
        FS4.Notifier.notify({ category = "MONSTRO", title = name .. ": " .. title, reason = "Motivo: " .. reason, color = active() })
    end

    -- ------------------------------------------------------------------------
    -- ESCOLHAS: em carta de monstro sao obrigatorias, e so entre quem pode sofrer o efeito
    -- ------------------------------------------------------------------------
    local PICKS_PLAYER = { choosePlayer = true, chooseOtherPlayer = true, chooseMonsterOrPlayer = true }

    local function isAlive(color) return FS4.TableAPI.getLife(color) > 0 end
    local function hasLoot(color) return #FS4.PlayerCards.hand(color) > 0 end
    local ONLY_IF = { dealDamage = isAlive, killPlayer = isAlive, lightBarrel = isAlive, splitDamage = isAlive, stealRandomLoot = hasLoot }

    local function candidates(ef, color)
        local list, fits = {}, ONLY_IF[ef.kind]
        for _, c in ipairs(FS4.GroupFights.turnOrderFrom(color)) do
            if (c ~= color or ef.target ~= "chooseOtherPlayer") and (not fits or fits(c)) then table.insert(list, c) end
        end
        return list
    end

    local function monstersInPlay()
        local list = {}
        for i = 1, FS4.MonsterSlots.count() do
            local kind, info = FS4.Combat.classifyMonsterSlot(i)
            if kind == "MONSTRO" then table.insert(list, { slotId = i, guid = info.guid }) end
        end
        return list
    end

    local function anyMonster(excludeSlotId)
        for _, m in ipairs(monstersInPlay()) do if m.slotId ~= excludeSlotId then return true end end
        return false
    end

    local function pickTarget(ef, color, name)
        local list = candidates(ef, color)
        local monsters = ef.target == "chooseMonsterOrPlayer" and anyMonster(ef.excludeSlotId)
        if #list == 0 and not monsters then return say(name, "ninguem para escolher", tostring(ef.desc) .. ".") end
        if #list == 1 and not monsters then return FS4.CardEngine.applyEffectToPlayer(color, list[1], ef, name) end
        ef.onlyColors, ef.mustChoose = list, true
        return FS4.CardEngine.openTargetPicker(color, name .. " — " .. tostring(ef.desc), ef, ef.target)
    end

    -- Dano em um alvo ja escolhido: { guid } de um monstro, se ele continua em jogo, ou { color }
    function Effects.hurt(target, amount, color, name)
        if target.color then return FS4.CardEngine.applyEffectToPlayer(color, target.color, { kind = "dealDamage", amount = amount }, name) end
        local slotId = Effects.slotOf(target.guid)
        return slotId ~= nil and FS4.Combat.hitMonster({ slotId = slotId, amount = amount, color = color, source = name, name = FS4.CardsDB[target.guid].nome }) ~= nil
    end

    -- ------------------------------------------------------------------------
    -- RODAR OS EFEITOS DE UM GATILHO
    -- ctx: guid, name e, conforme o gatilho, roll, amount (dano), victim (quem sofreu), dealer (jogador que causou), died
    -- ------------------------------------------------------------------------
    local LASTS_ON_MONSTER = { tempMonsterRollMod = true, monsterTempAtkPlus = true } -- so mudam o proprio monstro

    local function runOne(ef, ctx)
        local own, color = FS4.CardEngine.withGuid(ef, ctx.guid), active()
        own.monsterGuid, own.monsterName, own.damage = ctx.guid, ctx.name, ctx.amount
        if ef.target == "victim" or ef.target == "dealer" or ef.target == "killer" then
            color, own.target = ctx[ef.target], "self"
            if not color then return end -- a fonte do dano nao foi um jogador
        elseif PICKS_PLAYER[ef.target] then
            return pickTarget(own, color, ctx.name)
        end
        return FS4.CardEngine.runEffectDef(own, color, ctx.name)
    end

    -- Devolve se a carta tem algum efeito deste gatilho
    function Effects.run(trigger, ctx)
        local card, any = ctx.guid and FS4.CardsDB[ctx.guid], false
        if not FS4.Config.isValidPlayerColor(active()) then return false end
        for _, ef in ipairs(card and card.efeitos or {}) do
            if ef.trigger == trigger then
                any = true
                if (not ef.rollNumber or ef.rollNumber == ctx.roll) and not (ctx.died and LASTS_ON_MONSTER[ef.kind]) then runOne(ef, ctx) end
            end
        end
        return any
    end

    -- ctx.combat = dano de uma jogada de ataque
    function Effects.onDamageTaken(ctx)
        Effects.run("onDamageTaken", ctx)
        if ctx.combat then Effects.run("onCombatDamageTaken", ctx) end
        if ctx.dealer and ctx.dealer == active() then Effects.run("onDamagedByActive", ctx) end
    end

    function Effects.onDamageDealt(ctx)
        Effects.run("onDamageDealt", ctx)
        if ctx.toAttacker then Effects.run("onAttackerDamaged", ctx) end
    end

    -- ------------------------------------------------------------------------
    -- EFEITOS QUE SO MONSTROS TEM
    -- ------------------------------------------------------------------------
    -- Espaco em que o monstro esta em jogo, ou nil
    local function slotOf(guid)
        for i = 1, 5 do
            local info = FS4.Combat.getMonsterInfo(i)
            if info and info.ocupado and info.guid == guid then return i end
        end
    end
    Effects.slotOf = slotOf

    KINDS.monsterTempAtkPlus = function(effect, _, cardName)
        local mods = FS4.State.data.monsterAtkModByGuid
        mods[effect.monsterGuid] = (tonumber(mods[effect.monsterGuid]) or 0) + effect.amount
        say(cardName, "+" .. effect.amount .. " de ataque", "so este monstro, ate o fim do turno (total +" .. mods[effect.monsterGuid] .. ")")
        return true
    end

    KINDS.healThisMonster = function(effect, _, cardName)
        local slotId = slotOf(effect.cardGuid)
        return slotId ~= nil and FS4.Combat.healMonster(slotId, effect.amount, cardName)
    end

    KINDS.damageThisMonster = function(effect, color, cardName)
        local slotId = slotOf(effect.cardGuid)
        if not slotId then return false end
        local name = FS4.CardsDB[effect.cardGuid].nome
        return FS4.Combat.hitMonster({ slotId = slotId, amount = effect.amount, color = color, source = name, name = name }) ~= nil
    end

    -- Ate o fim do turno: o dado de todos, ou o ataque dos que estao em jogo agora
    local function signed(n) return (n > 0 and "+" or "") .. n end

    KINDS.allMonstersRollMod = function(effect, _, cardName)
        local d = FS4.State.data
        d.monsterRollModAll = (tonumber(d.monsterRollModAll) or 0) + effect.amount
        say(cardName, "todos os monstros tem " .. signed(effect.amount) .. " de dado neste turno", "total " .. signed(d.monsterRollModAll) .. ".")
        return true
    end

    KINDS.activeMonstersAtkMod = function(effect, _, cardName)
        local mods = FS4.State.data.monsterAtkModByGuid
        for _, m in ipairs(monstersInPlay()) do mods[m.guid] = (tonumber(mods[m.guid]) or 0) + effect.amount end
        say(cardName, "monstros ativos tem " .. signed(effect.amount) .. " de ataque neste turno", "quem chegar depois nao ganha.")
        return true
    end

    KINDS.healAllMonsters = function(effect, _, cardName)
        for _, m in ipairs(monstersInPlay()) do FS4.Combat.healMonster(m.slotId, effect.amount, cardName) end
        return true
    end

    -- Mudam so a proxima jogada de ataque deste turno (amount negativo = penalidade)
    local function changesNextRoll(key, whose)
        return function(effect, _, cardName)
            local d = FS4.State.data
            d[key] = (tonumber(d[key]) or 0) + effect.amount
            say(cardName, signed(effect.amount) .. " na proxima jogada de ataque" .. whose, tostring(effect.desc))
            return true
        end
    end
    KINDS.nextAttackRollMod = changesNextRoll("nextAttackRollMod", " do jogador ativo")
    KINDS.nextAnyAttackRollMod = changesNextRoll("nextAnyAttackRollMod", "")

    -- isHelper = a jogada e de quem ataca junto
    function Effects.takeNextAttackRollMod(isHelper)
        local d, mod = FS4.State.data, 0
        for _, key in ipairs({ "nextAnyAttackRollMod", not isHelper and "nextAttackRollMod" or nil }) do
            mod, d[key] = mod + (tonumber(d[key]) or 0), 0
        end
        return mod
    end

    -- Peste: escolhe o alvo de cada ponto de dano; no fim, os pontos do mesmo alvo sao um golpe so
    local function askSplit(effect, color, name)
        local n = #(effect.hits or {}) + 1
        return pickTarget({ kind = "splitDamage", target = "chooseMonsterOrPlayer", amount = effect.amount, hits = effect.hits, cardGuid = effect.cardGuid,
            excludeSlotId = Effects.slotOf(effect.cardGuid), desc = "quem sofre o dano " .. n .. " de " .. effect.amount }, color, name)
    end

    local function addSplitHit(target, color, cardName, effect)
        local name, hits = tostring(cardName):gsub(" — .*$", ""), { target }
        for i, hit in ipairs(effect.hits or {}) do hits[i + 1] = hit end
        if #hits < effect.amount then
            return askSplit({ amount = effect.amount, hits = hits, cardGuid = effect.cardGuid }, color, name)
        end
        local totals, order = {}, {}
        for _, hit in ipairs(hits) do
            local key = hit.color or hit.guid
            if not totals[key] then table.insert(order, hit) end
            totals[key] = (totals[key] or 0) + 1
        end
        for _, hit in ipairs(order) do Effects.hurt(hit, totals[hit.color or hit.guid], color, name) end
        return true
    end
    KINDS.splitDamage = function(effect, color, cardName)
        if not effect.casterColor then return askSplit(effect, color, cardName) end -- ainda nao escolheu ninguem
        return addSplitHit({ color = color }, effect.casterColor, cardName, effect)
    end
    FS4.CardEngine.ON_MONSTER.splitDamage = addSplitHit

    KINDS.damageRandomPlayer = function(effect, _, cardName)
        FS4.MonstersExtra.damageRandomPlayer(cardName, effect.amount, "um monstro morreu.")
        return true
    end

    KINDS.damageRandomOther = function(effect, color, cardName)
        FS4.MonstersExtra.damageRandomPlayer(cardName, effect.amount, tostring(effect.desc), color)
        return true
    end

    -- Procurar no baralho de monstros: a carta escolhida, e o espaco em que ela entra
    KINDS.searchedCard = function(effect) return FS4.MonstersExtra.onSearchPicked(effect.targetGuid) end
    KINDS.searchedToSlot = function(effect) return FS4.MonstersExtra.onSearchPicked(effect.targetGuid, effect.slotId) end

    -- ------------------------------------------------------------------------
    -- DANO EM MONSTROS, ESPACOS E ATAQUE
    -- ------------------------------------------------------------------------
    KINDS.damageAllMonsters = function(effect, color, cardName)
        local amount, hit = CardEngine.amountOf(effect), 0
        for i = 1, 5 do
            local kind, _, name = FS4.Combat.classifyMonsterSlot(i)
            if kind == "MONSTRO" and i ~= effect.excludeSlotId
                and FS4.Combat.hitMonster({ slotId = i, amount = amount, color = color, source = cardName, name = name, silent = true }) then
                hit = hit + 1
            end
        end
        if hit == 0 and effect.excludeSlotId then return true end
        Common.say("MONSTRO", cardName .. ": -" .. amount .. " HP em " .. hit .. " monstro(s)!", "Dano em area aplicado a todos os monstros ativos na mesa.", color)
        FS4.HUD.refreshCombat()
        return true
    end

    KINDS.damageCombatMonster = function(effect, color, cardName)
        local amount, fight = CardEngine.amountOf(effect), FS4.Combat.isActive() and FS4.Combat.getCurrent() or {}
        if fight.slotId and FS4.Combat.hitMonster({ slotId = fight.slotId, amount = amount, color = color, source = cardName, name = fight.monsterName, inFight = true }) then return true end
        Common.say("LOOT", cardName .. " resolvida (" .. amount .. " dano)", "Sem combate ativo — clique direito no botao 'Atacar' de um monstro ou ajuste a vida do alvo.", color)
        return true
    end

    KINDS.expandMonsterSlots = function(effect, color, cardName)
        local count = FS4.MonsterSlots.expand(CardEngine.amountOf(effect))
        Common.say("MONSTRO", cardName .. ": Slots de Monstros expandidos para " .. count .. "!", "Efeito automatico de " .. cardName .. ".", color)
        return true
    end

    -- Atacar o topo do baralho: o jogador escolheu em que espaco a carta entra
    KINDS.attackTopCoverSlot = function(effect, color) return FS4.Combat.attackTopDeck(color, effect.slotId, effect.turn) end

    KINDS.cancelCombatAndExtraAttack = function(effect, color, cardName)
        if not FS4.Combat.isActive() then return true end
        local fight = FS4.Combat.getCurrent()
        if effect.monsterOnly and fight.targetColor then
            FS4.Notifier.warnPlayer(color, cardName, "So cancela um ataque a um monstro.")
            return true
        end
        local attacker, d = fight.attackerColor or color, FS4.State.data
        FS4.Combat.endCombat("Cancelado por " .. cardName, true)
        FS4.Stack.fizzleCombatRolls("Ataque cancelado por " .. cardName)
        d.attacksRemaining = (d.attacksRemaining or 0) + 1
        Common.say("MONSTRO", cardName .. ": ataque cancelado (+1 ataque extra)!", Common.label(attacker) .. " pode atacar novamente neste turno.", attacker)
        FS4.HUD.refreshAll()
        return true
    end

    FS4.MonsterEffects = Effects
end
