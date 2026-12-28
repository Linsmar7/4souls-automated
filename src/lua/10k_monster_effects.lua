-- ============================================================================
-- 10k_monster_effects.lua — Efeitos dos monstros escritos no cadastro (cards_db.json), por gatilho.
-- Quem decide e quem rola e sempre o jogador ativo (livro de regras: as habilidades de monstro sao dele)
--   onAttackDeclared     alguem declarou ataque contra o monstro
--   onDamageTaken        o monstro sofreu dano de qualquer fonte, tambem no golpe que o mata
--   onCombatDamageTaken  so dano de combate
--   onDamagedByActive    so dano causado pelo jogador ativo
--   onDamageDealt        o monstro causou dano de combate a um jogador
--   onAttackerDamaged    o mesmo, mas so ao jogador atacante (nao a quem ataca junto)
--   onAttackMissed       o jogador atacante errou uma jogada de ataque
--   onMonsterDeath, monsterReward, afterMonsterRewards   (10l_monster_deaths.lua)
-- rollNumber no efeito: so vale quando a jogada de ataque deu esse numero
-- ============================================================================

FS4 = FS4 or {}

do
    local Effects = {}
    local KINDS = FS4.CardEngine.KINDS

    local function active() return FS4.State.data.activeColor end

    local function say(name, title, reason)
        FS4.Notifier.notify({ category = "MONSTRO", title = name .. ": " .. title, reason = "Motivo: " .. reason, color = active() })
    end

    -- ------------------------------------------------------------------------
    -- ESCOLHAS: em carta de monstro sao obrigatorias, e dano ou morte so vale para quem esta vivo
    -- ------------------------------------------------------------------------
    local PICKS_PLAYER = { choosePlayer = true, chooseOtherPlayer = true }
    local NEEDS_ALIVE = { dealDamage = true, killPlayer = true }

    local function candidates(ef, color)
        local list = {}
        for _, c in ipairs(FS4.GroupFights.turnOrderFrom(color)) do
            if (c ~= color or ef.target == "choosePlayer") and (not NEEDS_ALIVE[ef.kind] or FS4.TableAPI.getLife(c) > 0) then table.insert(list, c) end
        end
        return list
    end

    local function pickPlayer(ef, color, name)
        local list = candidates(ef, color)
        if #list == 0 then return say(name, "ninguem para escolher", tostring(ef.desc) .. ".") end
        if #list == 1 then return FS4.CardEngine.applyEffectToPlayer(color, list[1], ef, name) end
        ef.onlyColors, ef.mustChoose = list, true
        return FS4.CardEngine.openTargetPicker(color, name .. " — " .. tostring(ef.desc), ef, ef.target)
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
            return pickPlayer(own, color, ctx.name)
        end
        return FS4.CardEngine.runEffectDef(own, color, ctx.name)
    end

    function Effects.run(trigger, ctx)
        local card = ctx.guid and FS4.CardsDB[ctx.guid]
        if not FS4.Config.isValidPlayerColor(active()) then return end
        for _, ef in ipairs(card and card.efeitos or {}) do
            if ef.trigger == trigger and (not ef.rollNumber or ef.rollNumber == ctx.roll) and not (ctx.died and LASTS_ON_MONSTER[ef.kind]) then runOne(ef, ctx) end
        end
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

    -- Muda so a proxima jogada de ataque do jogador ativo neste turno (amount negativo = penalidade)
    KINDS.nextAttackRollMod = function(effect, _, cardName)
        local d = FS4.State.data
        d.nextAttackRollMod = (tonumber(d.nextAttackRollMod) or 0) + effect.amount
        say(cardName, (effect.amount > 0 and "+" or "") .. effect.amount .. " na proxima jogada de ataque", tostring(effect.desc))
        return true
    end

    KINDS.damageRandomOther = function(effect, color, cardName)
        FS4.MonstersExtra.damageRandomPlayer(cardName, effect.amount, tostring(effect.desc), color)
        return true
    end

    FS4.MonsterEffects = Effects
end
