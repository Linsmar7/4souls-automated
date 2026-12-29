-- ============================================================================
-- 10p_death_passives.lua — Cartas que agem quando o dono (ou outro jogador) morre, em volta da pena de morte (09d_death_penalty.lua)
-- ============================================================================

FS4 = FS4 or {}

do
    local DeathPassives = {}
    local CardEngine = FS4.CardEngine
    local KINDS = CardEngine.KINDS
    local Common = FS4.Common
    local D, say, label, plain, warn, others, modal, has, catalogName = Common.data, Common.say, Common.label, Common.plain, Common.warn, Common.others, Common.modal, Common.has, Common.catalogName
    local TableAPI = FS4.TableAPI
    local PlayerCards = FS4.PlayerCards

    -- Antes da pena, Damocles e destruido e estas sao entregues: Pequena, Papai e Bebe Assombrados
    local DAMOCLES, GIVEN_BEFORE = "9939fc", { "0141a7", "8b2bea", "b6af15" }
    local LEAVES = { [DAMOCLES] = true }
    for _, guid in ipairs(GIVEN_BEFORE) do LEAVES[guid] = true end
    -- Combat.getDeathItems: estes ja sairam quando a pena e paga
    function DeathPassives.withoutLeaving(items)
        local list = {}
        for _, it in ipairs(items) do if not LEAVES[CardEngine.ruleGuid(it.guid)] then table.insert(list, it) end end
        return list
    end

    local function deathOf(color) return (D().pendingDeaths or {})[color] end
    -- Antes da pena (o painel do morto acabou de abrir)
    function DeathPassives.onDeath(dead)
        local pd = deathOf(dead)
        -- Saco da Ganancia: os 8c vem antes da pena, entao quem tinha 0c perde 1 deles
        if pd and has(dead, "2a6bac") and pd.lost == 0 and not pd.shield and TableAPI.getCoins(dead) > 0 then
            TableAPI.changeCoins(dead, -1)
            pd.lost = 1
        end
        -- Rei Suicida: os 3 loots tambem podem pagar a pena
        if has(dead, "a283a6") then Wait.time(function() FS4.Combat.refreshDeathLoots(dead) end, 1.5) end
        local sword, e = has(dead, DAMOCLES)
        if sword then CardEngine.destroyOwnItem(e.realGuid, dead, e.name, "Damocles e destruido antes da pena de morte.") end
        for _, g in ipairs(GIVEN_BEFORE) do
            local haunt, h = has(dead, g)
            if haunt then FS4.CustomCards.giveCardToOtherPlayer(h.realGuid, dead, h.name, true) end
        end
        if not pd then return end
        for _, c in ipairs(others(dead)) do
            if has(c, "838851") then
                pd.shadow = c
                if pd.lost > 0 then
                    TableAPI.changeCoins(c, pd.lost)
                    say("TRIGGER", catalogName("838851") .. ": +" .. pd.lost .. "c (" .. label(c) .. ")", "Moedas que " .. label(dead) .. " perdeu ao morrer.", c)
                end
                KINDS.shadowPick({ victimColor = dead }, c, catalogName("838851"))
                break
            end
        end
        FS4.HUD.refreshDeathForColor(dead)
    end

    -- ------------------------------------------------------------------------
    -- SOMBRA: o dono escolhe o item que o morto destroi
    -- ------------------------------------------------------------------------
    local function isShadowWindow(victim)
        return function(entry)
            local o = entry.choices and entry.choices[1]
            return o ~= nil and o.kind == "shadowDestroy" and o.victimColor == victim
        end
    end
    function DeathPassives.isShadowChoosing(victim)
        local pd = deathOf(victim)
        if not pd or not pd.shadow or pd.itemPaid or not Player[pd.shadow].seated then return false end
        local test, d = isShadowWindow(victim), D()
        if d.pendingChoices[pd.shadow] and test(d.pendingChoices[pd.shadow]) then return true end
        for _, e in ipairs(d.pendingChoiceQueue[pd.shadow] or {}) do if test(e) then return true end end
        return false
    end
    -- true (com aviso) = o morto nao pode escolher o item nem fechar o painel antes do dono de Sombra
    function DeathPassives.waitsForShadow(victim)
        if not DeathPassives.isShadowChoosing(victim) then return false end
        warn(victim, "Sombra escolhe o item", label(deathOf(victim).shadow) .. " decide qual item voce destroi.")
        return true
    end
    KINDS.shadowPick = function(effect, color, cardName)
        local pd, opts = deathOf(effect.victimColor), {}
        if not pd or pd.itemPaid or pd.destroyedItem then return true end
        for _, it in ipairs(pd.items) do table.insert(opts, { label = "Destruir: " .. it.name, kind = "shadowDestroy", victimColor = effect.victimColor, targetGuid = it.guid, mustChoose = true }) end
        if not opts[1] then return true end
        return modal(color, plain(cardName) .. " — Item de " .. label(effect.victimColor), opts)
    end
    KINDS.shadowDestroy = function(effect, color, cardName)
        local pd = deathOf(effect.victimColor)
        if not pd or pd.itemPaid then return true end
        for i, it in ipairs(pd.items) do
            if it.guid == effect.targetGuid and PlayerCards.findItem(effect.victimColor, it.guid) then return FS4.Combat.destroyItemForDeath(effect.victimColor, i, true) end
        end
        pd.items = PlayerCards.withoutCurses(FS4.Combat.getDeathItems(effect.victimColor))
        pd.destroyedItem = #pd.items == 0
        return KINDS.shadowPick(effect, color, cardName)
    end

    -- Painel do morto fechado: a pena foi paga. So agora Mamae Assombrada muda de dono
    function DeathPassives.onDeathClosed(dead)
        local pd = deathOf(dead)
        if not pd then return end
        if pd.shadow then CardEngine.dropWindows(pd.shadow, isShadowWindow(dead)) end
        local mom, e = has(dead, "2da260")
        if mom then FS4.CustomCards.giveCardToOtherPlayer(e.realGuid, dead, e.name, true) end
    end

    FS4.DeathPassives = DeathPassives
end
