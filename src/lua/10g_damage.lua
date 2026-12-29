-- ============================================================================
-- 10g_damage.lua — Dano em jogadores: quem sofre, o que previne e o que muda
-- ============================================================================

FS4 = FS4 or {}

do
    local Damage = {}
    local CardEngine = FS4.CardEngine
    local KINDS = CardEngine.KINDS
    local Common = FS4.Common
    local D, say, label, colorName, plain, valid, modal, has = Common.data, Common.say, Common.label, Common.colorName, Common.plain, Common.valid, Common.modal, Common.has
    local amountOf = CardEngine.amountOf
    local nothingToDo = FS4.CustomCards.nothingToDo
    local TableAPI = FS4.TableAPI

    -- ------------------------------------------------------------------------
    -- CAUSAR DANO
    -- ------------------------------------------------------------------------
    KINDS.dealDamage = function(effect, color, cardName)
        local amount = amountOf(effect)
        local hasCallus = CardEngine.hasBoardEffect(color, "preventNonCombatDamage") -- o Calo ja avisa que preveniu
        CardEngine.dealNonCombatDamageToPlayer(color, amount, cardName)
        if not hasCallus then
            say("MORTE", cardName .. ": " .. label(color) .. " sofreu " .. amount .. " dano", "Efeito automatico de " .. cardName .. " (" .. tostring(effect.desc or "") .. ").", color)
        end
        return true
    end
    KINDS.damageSelf = KINDS.dealDamage
    KINDS.damageAllPlayers = function(effect, color, cardName)
        local amount = amountOf(effect)
        for _, c in ipairs(Common.players()) do
            FS4.PlayerFights.withKiller(FS4.PlayerFights.getCredit(color, cardName), function() CardEngine.dealNonCombatDamageToPlayer(c, amount, cardName) end)
        end
        say("MORTE", cardName .. ": TODOS sofreram " .. amount .. " dano!", "Efeito em area de " .. cardName .. " (" .. tostring(effect.desc or "") .. ").")
        return true
    end

    -- Dano que nao e de combate, depois de tudo o que previne. O Calo previne todo ele
    function CardEngine.dealNonCombatDamageToPlayer(targetColor, amount, cardName)
        local killer = FS4.PlayerFights.takeKiller()
        amount = tonumber(amount) or 1
        if amount <= 0 then return false end
        local hasCallus, callusCard = CardEngine.hasBoardEffect(targetColor, "preventNonCombatDamage")
        if hasCallus then
            FS4.Notifier.notify({
                category = "TRIGGER",
                title = (callusCard and callusCard.name or "Calo") .. " preveniu " .. tostring(amount) .. " dano!",
                reason = "Motivo: Calo previne todo dano que nao seja de origem de combate em " ..
                         label(targetColor) .. " (fonte: " .. tostring(cardName or "efeito") .. ").",
                color = targetColor
            })
            return true
        end
        amount = CardEngine.consumeDamagePrevention(targetColor, amount, cardName)
        if amount <= 0 then return true end
        local vc = TableAPI.getPlayerCounter(targetColor, "Vida")
        if valid(vc) then
            pcall(FS4.PlayerFights.withKiller, killer, function() vc.call("FS4_causarDanoJogador", { dano = amount }) end)
        end
        FS4.CombatPassives.onDamageDealt(killer, amount)
        CardEngine.onPlayerTookDamage(targetColor, amount)
        return true
    end

    -- Cartas que so valem na PRIMEIRA vez que o dono sofre dano em cada turno
    local FIRST_DAMAGE_ONLY = { ["a19804"] = true } -- O Habito
    -- Trigger ao jogador sofrer dano (ex: Moeda Cuspida: +1c; ou qualquer carta com trigger onTakeDamage)
    function CardEngine.onPlayerTookDamage(playerColor, amount)
        if not FS4.Config.isValidPlayerColor(playerColor) or (tonumber(amount) or 0) <= 0 then return end
        local d = D()
        d.damageTakenThisTurn = d.damageTakenThisTurn or {}
        local hits = (tonumber(d.damageTakenThisTurn[playerColor]) or 0) + 1
        d.damageTakenThisTurn[playerColor] = hits
        local cards = CardEngine.scanPlayerBoard(playerColor)
        for _, c in ipairs(cards) do
            if c.customEffects then
                for _, ef in ipairs(c.customEffects) do
                    if ef.trigger == "onTakeDamage" and (hits == 1 or not FIRST_DAMAGE_ONLY[c.guid]) then
                        CardEngine.runEffectDef(CardEngine.withGuid(ef, c.realGuid), playerColor, c.name)
                    end
                end
            end
        end
    end
    -- Resolucao da rolagem de II. A Alta Sacerdotisa (dano igual ao numero rolado no alvo escolhido)
    function CardEngine.resolveHighPriestessRoll(ownerColor, finalVal, hpTarget, cardName)
        local dmg = math.max(1, tonumber(finalVal) or 1)
        local cName = tostring(cardName or "II. A Alta Sacerdotisa")
        if hpTarget.kind == "m" and hpTarget.slotId then
            FS4.Combat.hitMonster({ slotId = hpTarget.slotId, amount = dmg, color = ownerColor, source = cName .. " (" .. tostring(dmg) .. ")", name = hpTarget.name })
        elseif hpTarget.kind == "p" and hpTarget.color then
            FS4.PlayerFights.withKiller(FS4.PlayerFights.getCredit(ownerColor, cName), function() CardEngine.dealNonCombatDamageToPlayer(hpTarget.color, dmg, cName) end)
            say("MORTE", cName .. " (" .. tostring(dmg) .. "): " .. label(hpTarget.color) .. " -" .. tostring(dmg) .. " Vida", "Dano igual ao numero rolado (" .. tostring(dmg) .. ") aplicado em " .. label(hpTarget.color) .. ".", hpTarget.color)
        end
    end

    -- Cerebro do Bob, ao declarar um ataque. effect.roll = o resultado (Stack.rollThen)
    KINDS.bobsBrainRoll = function(effect, color)
        local roll = effect.roll
        if roll <= 2 then
            CardEngine.openTargetPicker(color, "Cerebro do Bob (" .. tostring(roll) .. ") — 1 Dano em Monstro", { kind = "damageMonster", amount = 1 }, "chooseMonster")
        elseif roll <= 4 then
            CardEngine.openTargetPicker(color, "Cerebro do Bob (" .. tostring(roll) .. ") — 1 Dano em Jogador", { kind = "dealDamage", amount = 1 }, "choosePlayer")
        else
            say("MORTE", "Cerebro do Bob rolou " .. tostring(roll) .. ": voce sofre 1 de dano", "Ao declarar um ataque, 5-6 no dado do Cerebro do Bob (nao e o dado do ataque).", color)
            CardEngine.dealNonCombatDamageToPlayer(color, 1, "Cerebro do Bob")
        end
        return true
    end

    -- Barbeador da Mamae
    KINDS.hurtRoller = function(effect, color, cardName)
        local roller = effect.rollerColor
        if not roller or TableAPI.getLife(roller) <= 0 then return true end
        return modal(color, plain(cardName) .. " — " .. label(roller) .. " rolou 6", { { label = "Causar 1 de dano a " .. colorName(roller), kind = "hurtRollerNow", rollerColor = roller }, Common.decline("Nao causar dano") })
    end
    KINDS.hurtRollerNow = function(effect, color, cardName)
        return CardEngine.applyEffectToPlayer(color, effect.rollerColor, { kind = "dealDamage", amount = 1 }, plain(cardName))
    end

    -- Pagar vida nao e sofrer dano: nenhuma prevencao vale e nada que reage a dano dispara
    function Damage.payLife(color, n)
        if TableAPI.getLife(color) < n then return false end
        local counter = TableAPI.getPlayerCounter(color, "Vida")
        return pcall(function() counter.call("FS4_causarDanoJogador", { dano = n }) end)
    end

    -- Pata do Guppy
    KINDS.guppysPaw = function(effect, color, cardName)
        if not Damage.payLife(color, 1) then return nothingToDo(effect.cardGuid, color, cardName, "Voce nao tem 1 de vida para pagar.") end
        return CardEngine.openTargetPicker(color, cardName .. " — Prevenir ate 2 de dano", { kind = "preventDamage", amount = 2, mustChoose = true }, "choosePlayer")
    end

    -- ------------------------------------------------------------------------
    -- PROTECOES QUE AS CARTAS DAO, ATE O FIM DO TURNO
    -- ------------------------------------------------------------------------
    KINDS.preventDamage = function(effect, color, cardName)
        local amount = amountOf(effect)
        local total = Common.addTo("damagePreventByColor", color, amount)
        say("LOOT", cardName .. ": previne proximo " .. amount .. " dano (" .. label(color) .. ")",
            "Escudo real de prevencao de dano ativo em " .. label(color) .. " ate o fim do turno (total: " .. total .. ").", color)
        return true
    end

    -- Coracao Mordido, Sede de Sangue
    KINDS.preventNextDamage = function(_, color, cardName)
        Common.addTo("preventNextByColor", color, 1)
        say("TRIGGER", cardName .. ": o proximo dano em " .. label(color) .. " sera prevenido", "O dano inteiro, uma vez, neste turno.", color)
        return true
    end
    -- mapa = "preventNextByColor" ou "preventNextMonster". true = este dano foi prevenido
    function Damage.preventsNext(map, key, name, amount, source)
        local n = tonumber(D()[map][key]) or 0
        if n <= 0 then return false end
        D()[map][key] = n > 1 and n - 1 or nil
        say("TRIGGER", "Dano prevenido em " .. name .. " (" .. tostring(amount) .. ")", "Coracao Mordido prevenia o proximo dano inteiro (fonte: " .. tostring(source or "efeito") .. ").", D().activeColor)
        return true
    end

    -- Coracao negro: previne o proximo 1 de dano, e a marca vale ate o fim do turno
    KINDS.blackHeartProtect = function(effect, color, cardName)
        local caster = effect.casterColor or color
        KINDS.preventDamage({ amount = 1 }, color, cardName)
        D().blackHeartMark[color] = caster
        say("LOOT", cardName .. ": " .. label(color) .. " esta marcado", "Se morrer neste turno, os outros (menos " .. label(caster) .. ") sofrem 2 de dano.", color)
        return true
    end

    -- O jogador marcado morreu
    function Damage.fireBlackHeart(dead)
        local caster = D().blackHeartMark[dead]
        if not caster then return end
        D().blackHeartMark[dead] = nil
        for _, c in ipairs(Common.players()) do
            if c ~= dead and c ~= caster then
                FS4.PlayerFights.withKiller(caster, function() CardEngine.dealNonCombatDamageToPlayer(c, 2, "Coracao Negro") end)
            end
        end
        say("MORTE", "Coracao Negro disparou: 2 dano nos outros jogadores!", label(dead) .. " morreu no turno em que foi alvo de Coracao Negro.", caster)
    end

    -- Sutia da Mamae
    KINDS.reduceNextDamage = function(_, color, cardName)
        Common.addTo("reduceNextDamage", color, 1)
        say("TRIGGER", plain(cardName) .. ": o proximo dano em " .. label(color) .. " vira 1", "So neste turno.", color)
        return true
    end
    -- Chapeu de Anfitriao
    KINDS.hatShield = function(_, color, cardName)
        Common.addTo("hatShield", color, 1)
        say("TRIGGER", plain(cardName) .. ": previne o proximo 1 de dano (" .. label(color) .. ")", "Ao prevenir, causa 1 de dano a um jogador.", color)
        return true
    end
    function Damage.hatPrevents(color, dmg, source)
        local d = D()
        if dmg <= 0 or (d.hatShield[color] or 0) <= 0 then return dmg end
        d.hatShield[color] = d.hatShield[color] - 1
        say("TRIGGER", "Chapeu de Anfitriao preveniu 1 de dano (" .. label(color) .. ")", "Fonte: " .. tostring(source or "efeito") .. ".", color)
        CardEngine.openTargetPicker(color, "Chapeu de Anfitriao — 1 de dano a um jogador", { kind = "dealDamage", amount = 1, mustChoose = true }, "choosePlayer")
        return dmg - 1
    end

    -- ------------------------------------------------------------------------
    -- O QUE MUDA O DANO ANTES DE ELE ACONTECER
    -- ------------------------------------------------------------------------
    -- Chamado por CardEngine.consumeDamagePrevention; 99 = efeito que mata, nao e dano
    function Damage.changeDamage(color, dmg, source)
        local d = D()
        if dmg <= 0 or dmg >= 99 then return dmg end
        if has(color, "8b2bea") then
            say("TRIGGER", "Papai Assombrado: " .. dmg .. " de dano vira " .. (dmg + 1), label(color) .. " sofre 1 a mais.", color)
            dmg = dmg + 1
        end
        if (d.reduceNextDamage[color] or 0) > 0 then
            d.reduceNextDamage[color] = nil
            if dmg > 1 then say("TRIGGER", "Sutia da Mamae: " .. dmg .. " de dano vira 1 (" .. label(color) .. ")", "Fonte: " .. tostring(source or "efeito") .. ".", color) end
            dmg = 1
        end
        return dmg
    end
    -- Bebe Ossudo (99 = efeito que mata, nao e dano)
    local DRY_BABY = "4796c8"
    function Damage.capDamage(color, dmg)
        if dmg > 1 and dmg < 99 and has(color, DRY_BABY) then
            say("TRIGGER", "Bebe Ossudo: " .. tostring(dmg) .. " de dano vira 1!", "O dano que " .. label(color) .. " recebe e reduzido a 1.", color)
            return 1
        end
        return dmg
    end

    local BITTEN_LEAF = "51ccef"
    -- Consome escudo de prevencao de dano (ex: V. O Hierofante, Coracao da Alma)
    function CardEngine.consumeDamagePrevention(targetColor, dmg, sourceName)
        dmg = tonumber(dmg) or 0
        if dmg <= 0 then return 0 end
        dmg = Damage.changeDamage(targetColor, dmg, sourceName)
        dmg = Damage.capDamage(targetColor, dmg)

        -- Folha Mordida: fora do proprio turno, previne todo dano (99 = efeito que mata, nao e dano)
        if dmg < 99 and D().activeColor ~= targetColor and CardEngine.hasBoardGuid(targetColor, BITTEN_LEAF) then
            say("TRIGGER", "Folha Mordida preveniu " .. tostring(dmg) .. " dano!", label(targetColor) .. " nao sofre dano fora do proprio turno (fonte: " .. tostring(sourceName or "efeito") .. ").", targetColor)
            return 0
        end

        -- Trinkets que rolam ao receber dano (Bola de pelo do Guppy: 6 previne 1)
        for _, c in ipairs(CardEngine.scanPlayerBoard(targetColor)) do
            for _, ef in ipairs(c.customEffects or {}) do
                if ef.kind == "rollPreventDamage" and dmg > 0 then
                    local need = tonumber(ef.rollNumber) or 6
                    local d6 = FS4.GroupFights.instantRoll(targetColor, function(v) return v == need end)
                    local ok = d6 == need
                    if ok then dmg = math.max(0, dmg - (tonumber(ef.amount) or 1)) end
                    FS4.Notifier.notify({
                        category = "TRIGGER",
                        title = c.name .. " (" .. tostring(d6) .. "): " .. (ok and "preveniu 1 de dano!" or "nao preveniu"),
                        reason = "Motivo: Rolagem automatica ao receber dano de " .. tostring(sourceName or "efeito") ..
                                 " (precisa de " .. tostring(ef.rollNumber or 6) .. ").",
                        color = targetColor
                    })
                end
            end
        end
        if dmg <= 0 then return 0 end

        -- Coracao Mordido: o proximo dano inteiro (99 = efeito que mata)
        if dmg < 99 and Damage.preventsNext("preventNextByColor", targetColor, label(targetColor), dmg, sourceName) then return 0 end

        dmg = Damage.hatPrevents(targetColor, dmg, sourceName)
        if dmg <= 0 then return 0 end

        local pool = D().damagePreventByColor or {}
        local shield = tonumber(pool[targetColor]) or 0
        if shield <= 0 then return dmg end
        local blocked = math.min(shield, dmg)
        pool[targetColor] = shield - blocked
        local rem = dmg - blocked
        FS4.Notifier.notify({
            category = "TRIGGER",
            title = "Escudo preveniu " .. tostring(blocked) .. " dano em " .. label(targetColor) .. "!",
            reason = "Motivo: Prevencao de dano absorveu " .. tostring(blocked) .. " de " .. tostring(dmg) ..
                     " (restam " .. tostring(pool[targetColor]) .. " de escudo; fonte: " .. tostring(sourceName or "efeito") .. ").",
            color = targetColor
        })
        return rem
    end

    FS4.Damage = Damage
end
