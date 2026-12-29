-- ============================================================================
-- 10i_roll_effects.lua — Mudar uma rolagem que espera na Pilha: somar, trocar o resultado, rolar de novo
-- ============================================================================

FS4 = FS4 or {}

do
    local RollEffects = {}
    local CardEngine = FS4.CardEngine
    local KINDS = CardEngine.KINDS
    local Common = FS4.Common
    local D, say, label, plain, warn, signed, modal = Common.data, Common.say, Common.label, Common.plain, Common.warn, Common.signed, Common.modal
    local amountOf = CardEngine.amountOf
    local nothingToDo = FS4.CustomCards.nothingToDo

    local function isAttackRoll(it)
        local c = D().combat or {}
        return it.rollSource == "COMBATE" or it.combatSlotId ~= nil or it.fightRoll == "helper"
            or (it.rollSource == "JOGADOR" and c.active and it.ownerColor == c.attackerColor) or false
    end

    -- O Osso: so gasta o ponto se houver rolagem
    function RollEffects.refuseWithoutRoll()
        return not FS4.Stack.findRoll() and "Nao ha rolagem de dado na Pilha." or nil
    end

    -- Rolagens na Pilha, a de cima primeiro. what = "attack" | "other" | nil (qualquer uma)
    local function rollsOnStack(what)
        local list, items = {}, FS4.Stack.getItems()
        for i = #items, 1, -1 do
            local it = items[i]
            if it.type == "ROLAGEM" and (not what or isAttackRoll(it) == (what == "attack")) then table.insert(list, it) end
        end
        return list
    end

    -- Uma rolagem da Pilha: com varias, o jogador escolhe. kind = o que fazer com ela
    local function pickRoll(kind, color, cardName)
        local opts = {}
        for _, it in ipairs(rollsOnStack()) do table.insert(opts, { label = FS4.Stack.formatItemLabel(it), kind = kind, stackId = it.id }) end
        if not opts[1] then
            warn(color, "Sem rolagem na Pilha", plain(cardName) .. " precisa de uma rolagem esperando na Pilha.")
            return true
        end
        if #opts == 1 then return KINDS[kind](opts[1], color, cardName) end
        return modal(color, plain(cardName) .. " — Qual rolagem?", opts)
    end

    -- ------------------------------------------------------------------------
    -- SOMAR E TROCAR O RESULTADO
    -- ------------------------------------------------------------------------
    -- Biblia Satanica: soma ou tira 1 de uma rolagem
    KINDS.magicMarker = function(_, color, cardName)
        return modal(color, cardName .. " — Modificar Numero (1-6)", {
            { label = "+1 no numero da carta/rolagem", kind = "magicMarkerApply", amount = 1 },
            { label = "-1 no numero da carta/rolagem", kind = "magicMarkerApply", amount = -1 }
        })
    end
    KINDS.magicMarkerApply = function(effect, color, cardName)
        local delta, roll = amountOf(effect), FS4.Stack.findRoll()
        if roll then
            FS4.Stack.modifyTopRoll(delta, color, roll)
        else
            say("PILHA", cardName .. ": " .. signed(delta) .. " no numero de texto da carta alvo (1-6)",
                label(color) .. " aplicou " .. signed(delta) .. " em um numero do texto de efeito (min 1, max 6).", color)
        end
        return true
    end

    -- 20/20, Pe da Sorte, Dobrador de Colher, Mini Cogumelo, Divindade, Libra
    -- what = quais rolagens; adds = quanto somar, ou sets = resultados possiveis
    KINDS.treasureDice = function(effect, color, cardName)
        cardName = plain(cardName)
        local list, picked = rollsOnStack(effect.what), nil
        for _, it in ipairs(list) do if it.id == effect.stackId then picked = it end end
        if not list[1] then
            return nothingToDo(effect.cardGuid, color, cardName, effect.what == "attack" and "Nao ha jogada de ataque esperando na Pilha."
                or effect.what == "other" and "Nao ha rolagem de fora do ataque esperando na Pilha." or "Nao ha rolagem esperando na Pilha.")
        end
        local function with(text, more)
            local o = { label = text, kind = "treasureDice", what = effect.what, cardGuid = effect.cardGuid, adds = effect.adds, sets = effect.sets, stackId = effect.stackId, value = effect.value }
            for k, v in pairs(more) do o[k] = v end
            return o
        end
        if not picked and #list == 1 then picked = list[1] end
        if not picked then
            local opts = {}
            for _, it in ipairs(list) do table.insert(opts, with(FS4.Stack.formatItemLabel(it), { stackId = it.id })) end
            return modal(color, cardName .. " — Qual rolagem?", opts)
        end
        local values = effect.adds or effect.sets
        local value = effect.value or (#values == 1 and values[1]) or nil
        if not value then
            local opts = {}
            for _, v in ipairs(values) do
                table.insert(opts, with(effect.adds and ((v > 0 and "+" or "") .. v .. " na rolagem") or ("Mudar o resultado para " .. v), { stackId = picked.id, value = v }))
            end
            return modal(color, cardName .. " — Rolagem de " .. label(picked.ownerColor), opts)
        end
        if effect.adds then FS4.Stack.modifyTopRoll(value, color, picked)
        else
            FS4.Stack.setRollResult(picked, value)
            say("PILHA", cardName .. ": rolagem mudada para " .. value, "Escolha de " .. label(color) .. ".", color)
        end
        FS4.HUD.refreshStack()
        return true
    end
    -- I. O Magico
    KINDS.magicianSetRoll = function(_, color, cardName) return pickRoll("magicianNumber", color, cardName) end
    KINDS.magicianNumber = function(effect, color, cardName)
        local opts = {}
        for n = 1, 6 do table.insert(opts, { label = "Mudar o resultado para " .. n, kind = "magicianApplyNum", amount = n, stackId = effect.stackId }) end
        return modal(color, plain(cardName) .. " — Novo resultado", opts)
    end
    KINDS.magicianApplyNum = function(effect, color, cardName)
        -- Libra e Divindade ja trazem o numero
        if not effect.stackId then return pickRoll("magicianApplyTo" .. effect.amount, color, cardName) end
        local it = FS4.Stack.find(effect.stackId)
        if not it then return pickRoll("magicianNumber", color, cardName) end
        FS4.Stack.setRollResult(it, effect.amount)
        say("PILHA", plain(cardName) .. ": rolagem mudada para " .. tostring(effect.amount), "Escolha de " .. label(color) .. ".", color)
        FS4.HUD.refreshStack()
        return true
    end
    -- O numero vai no nome do efeito: pickRoll so repassa a rolagem escolhida
    for n = 1, 6 do
        KINDS["magicianApplyTo" .. n] = function(effect, color, cardName) return KINDS.magicianApplyNum({ stackId = effect.stackId, amount = n }, color, cardName) end
    end

    -- ------------------------------------------------------------------------
    -- ROLAR DE NOVO
    -- ------------------------------------------------------------------------
    -- Fragmento de dado, O D6
    KINDS.rerollNextOnStack = function(_, color, cardName) return pickRoll("rerollRollId", color, cardName) end
    KINDS.rerollRollId = function(effect, color, cardName)
        local it = FS4.Stack.find(effect.stackId)
        if not it then return pickRoll("rerollRollId", color, cardName) end -- resolveu com a janela aberta
        FS4.Stack.rerollTop(color, it)
        return true
    end

    -- Rolagem Classica: a escolha dos dados fica na propria rolagem (11d_group_fights.lua)
    KINDS.classicRoll = function(effect, color, cardName)
        local opts = {}
        for _, it in ipairs(rollsOnStack()) do table.insert(opts, { label = FS4.Stack.formatItemLabel(it), kind = "classicRollPick", stackId = it.id, cardGuid = effect.cardGuid }) end
        if not opts[1] then return nothingToDo(effect.cardGuid, color, cardName, cardName .. " precisa de uma rolagem esperando na Pilha.", "Sem rolagem na Pilha") end
        if #opts == 1 then return KINDS.classicRollPick(opts[1], color, cardName) end
        return modal(color, cardName .. " — Qual rolagem?", opts)
    end
    KINDS.classicRollPick = function(effect, color, cardName)
        local it = FS4.Stack.find(effect.stackId)
        if not it then return KINDS.classicRoll(effect, color, plain(cardName)) end
        FS4.GroupFights.classicReroll(it, plain(cardName))
        return true
    end

    FS4.RollEffects = RollEffects
end
