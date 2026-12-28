-- ============================================================================
-- 10p_turn_passives.lua — Tesouros que agem no inicio, durante e no fim do turno do dono
-- ============================================================================

FS4 = FS4 or {}

do
    local TurnPassives = {}
    local CardEngine = FS4.CardEngine
    local KINDS = CardEngine.KINDS
    local Common = FS4.Common
    local D, say, label, colorName, everyone, others, modal, has, catalogName = Common.data, Common.say, Common.label, Common.colorName, Common.everyone, Common.others, Common.modal, Common.has, Common.catalogName
    local TableAPI = FS4.TableAPI
    local PlayerCards = FS4.PlayerCards

    -- "+1 loot durante sua etapa de saque": Bolsa da Mamae, Porta Moedas da Mae, Cauda do Guppy
    function TurnPassives.extraLootStep(color)
        local n = 0
        for _, g in ipairs({ "b65d5f", "d7afa3", "c4d942" }) do if has(color, g) then n = n + 1 end end
        return n
    end

    -- ------------------------------------------------------------------------
    -- INICIO
    -- ------------------------------------------------------------------------
    -- "+1 ataque / compra / loot / ataque no seu turno" vale tambem se o tesouro chegar no meio do turno.
    -- granted lembra quem ja deu o bonus neste turno
    local function startBonuses(color)
        local list = {}
        for _, e in ipairs(CardEngine.scanPlayerBoard(color)) do
            local rule = CardEngine.ruleGuid(e.realGuid)
            local db = FS4.CardsDB[rule]
            for _, ef in ipairs(db and db.tipo == "TESOURO" and e.customEffects or {}) do
                if ef.trigger == "onTurnStart" and CardEngine.START_BONUSES[ef.kind] then table.insert(list, { key = e.realGuid .. rule, name = e.name, effect = ef }) end
            end
        end
        return list
    end
    function TurnPassives.grantLate()
        local d = D()
        if not d.started or d.phase ~= "ACAO" or not FS4.Config.isValidPlayerColor(d.activeColor) then return end
        for _, b in ipairs(startBonuses(d.activeColor)) do
            if not d.treasureTurn.granted[b.key] then
                d.treasureTurn.granted[b.key] = true
                CardEngine.runEffectDef(b.effect, d.activeColor, b.name)
                FS4.HUD.refreshAll()
            end
        end
    end

    function TurnPassives.onTurnStart(color)
        local d = D()
        d.saltyLemonadeActive, d.doubleLootColor = false, nil
        -- Guarda o resultado para trocar a proxima rolagem
        if has(color, "1b900e") then FS4.Stack.rollThen(color, color, "Telepatia para Leigos", { kind = "telepathyRoll" }) end
        if has(color, "4680f5") then KINDS.pullFromDiscard({ keyword = "PILULA" }, color, "Remedios da Mamae") end
        if has(color, "6dbceb") then KINDS.pullFromDiscard({ keyword = "BOMBA" }, color, "Bomba Bob") end
        for _, b in ipairs(startBonuses(color)) do d.treasureTurn.granted[b.key] = true end
        if has(color, "0a5c97") then KINDS.cookieStart({}, color, catalogName("0a5c97")) end
        if has(color, "7929c3") then
            local all = everyone(color)
            KINDS.toothPick({}, all[math.random(1, #all)], catalogName("7929c3"))
        end
        if has(color, "b6dae7") then KINDS.restock({}, color, catalogName("b6dae7")) end
        local dog, entry = has(color, "e4009a")
        local level = dog and FS4.CustomCards.getCounters(entry.realGuid) or 0
        if level >= 8 then CardEngine.openTargetPicker(color, catalogName("e4009a") .. " — nivel 8+: 1 de dano", { kind = "dealDamage", amount = 1, mustChoose = true }, "chooseMonsterOrPlayer") end
        if level >= 10 then CardEngine.runEffectDef({ mode = "rollTable", rollTable = { { min = 1, max = 3, kind = "killPlayer" } } }, color, catalogName("e4009a")) end
    end

    -- ------------------------------------------------------------------------
    -- FIM
    -- ------------------------------------------------------------------------
    function TurnPassives.onOwnerTurnEnd(color)
        -- Fundo do Poco: menos loots na mao do que pontos nele
        local pit, p = has(color, "fa1f3f")
        if pit and TableAPI.getHandCount(color) < FS4.CustomCards.getCounters(p.realGuid) then
            TableAPI.drawLootToPlayer(color, 2)
            say("LOOT", catalogName("fa1f3f") .. ": +2 Loot (" .. label(color) .. ")", "Menos loots na mao do que pontos no item.", color)
        end
        if has(color, "0141a7") and PlayerCards.hand(color)[1] then -- Pequena Assombracao: obrigatorio
            local opts = {}
            for _, c in ipairs(others(color)) do table.insert(opts, { label = "Dar 1 loot para " .. colorName(c), kind = "secondHandPick", destColor = c, page = 0, mustChoose = true }) end
            if #opts == 1 then KINDS.secondHandPick(opts[1], color, catalogName("0141a7"))
            elseif opts[1] then modal(color, catalogName("0141a7") .. " — Dar 1 loot a quem?", opts) end
        end
        if has(color, "2526ba") and PlayerCards.hand(color)[1] then KINDS.goatHead({}, color, catalogName("2526ba")) end
        local soul, s = has(color, "38091b") -- Alma Amaldicoada: so enquanto ainda e item
        if soul then FS4.CustomCards.giveCardToOtherPlayer(s.realGuid, color, s.name, true) end
    end

    FS4.TurnPassives = TurnPassives
end
