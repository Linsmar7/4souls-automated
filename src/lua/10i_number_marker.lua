-- ============================================================================
-- 10i_number_marker.lua — Marcador Magico: soma ou tira 1 de um numero do texto, ate o fim do turno (de 1 a 6).
-- Vale para loot na Pilha e carta na mesa dos jogadores cujo numero esta no cadastro (amount) e aparece no texto.
-- d.markedNumbers = { [guid] = { [caminho do numero] = quanto mudou } }
-- ============================================================================

FS4 = FS4 or {}

do
    local CardEngine = FS4.CardEngine
    local KINDS = CardEngine.KINDS
    local Common = FS4.Common
    local D, say, label, colorName, plain, warn, everyone, modal = Common.data, Common.say, Common.label, Common.colorName, Common.plain, Common.warn, Common.everyone, Common.modal

    local NUMBERS = {}
    for _, k in ipairs({ "gainCoins", "loseCoins", "dealDamage", "damageSelf", "damageAllPlayers", "damageAllMonsters", "drawLoot", "gainTreasure", "preventDamage", "addTempLife",
        "healPlayer", "stealCoins", "tempAttackBonus", "tempRollBonus", "tempMonsterRollMod", "forceDiscardLoot", "lootThenDiscard", "shopDiscount", "combatRollBonus",
        "firstRollOfTurnBonus", "firstAttackDamageBonus", "lookDeck", "discardHandAndDraw", "hangedMan", "theWorldReveal", "rollPreventDamage" }) do NUMBERS[k] = true end
    -- Cada numero mudavel de uma lista de efeitos: { path, ef }
    local function eachNumber(efeitos, desc)
        local list = {}
        local function add(ef, path)
            local n = math.abs(tonumber(ef.amount) or 0)
            -- As moedas nao tem texto no cadastro: vale o numero da descricao do efeito
            local text = (desc or "") ~= "" and desc or tostring(ef.desc)
            if NUMBERS[ef.kind] and n >= 1 and text:find("%f[%d]" .. n .. "%f[%D]") then table.insert(list, { path = path, ef = ef }) end
        end
        for i, ef in ipairs(efeitos or {}) do
            add(ef, tostring(i))
            for j, r in ipairs(ef.rollTable or {}) do add(r, i .. ".r" .. j) end
            for j, c in ipairs(ef.choices or {}) do add(c, i .. ".c" .. j) end
        end
        return list
    end
    local function deepCopy(t)
        if type(t) ~= "table" then return t end
        local c = {}
        for k, v in pairs(t) do c[k] = deepCopy(v) end
        return c
    end
    local function shift(ef, delta)
        local n = tonumber(ef.amount) or 1
        local old = math.abs(n)
        local new = math.min(6, math.max(1, old + delta))
        ef.amount = n < 0 and -new or new
        if type(ef.desc) == "string" then ef.desc = ef.desc:gsub("%f[%d]" .. old .. "%f[%D]", tostring(new), 1) end
    end
    -- Efeitos da carta com os numeros mudados (a propria lista, se ninguem mudou nada)
    function CardEngine.markedEffects(guid, efeitos)
        local marks = guid and (D().markedNumbers or {})[guid]
        if not marks or type(efeitos) ~= "table" then return efeitos end
        local own = deepCopy(efeitos)
        local byPath = {}
        for i, ef in ipairs(own) do
            byPath[tostring(i)] = ef
            for j, r in ipairs(ef.rollTable or {}) do byPath[i .. ".r" .. j] = r end
            for j, c in ipairs(ef.choices or {}) do byPath[i .. ".c" .. j] = c end
        end
        for path, delta in pairs(marks) do if byPath[path] then shift(byPath[path], delta) end end
        return own
    end
    -- Texto da carta e os numeros ja mudados (um segundo Marcador no mesmo turno ainda acha o numero)
    local function markedText(guid, rule)
        local db = FS4.CardsDB[rule]
        local text = db and db.descricao or ""
        if text == "" then return "" end
        for path in pairs((D().markedNumbers or {})[guid] or {}) do
            for _, e in ipairs(CardEngine.markedEffects(guid, db and db.efeitos) or {}) do
                text = text .. " " .. tostring(e.amount)
                for _, r in ipairs(e.rollTable or {}) do text = text .. " " .. tostring(r.amount) end
                for _, c in ipairs(e.choices or {}) do text = text .. " " .. tostring(c.amount) end
            end
        end
        return text
    end
    -- Numeros de um alvo: carta (targetGuid + ruleGuid) ou tabela de dado ja rolada na Pilha (stackId)
    local function numbersOf(target)
        if target.stackId then
            local it = FS4.Stack.find(target.stackId)
            if not it or type(it.rollTable) ~= "table" then return {} end
            local list = {}
            for j, r in ipairs(it.rollTable) do
                local n = math.abs(tonumber(r.amount) or 0)
                if NUMBERS[r.kind] and n >= 1 and tostring(r.desc or ""):find("%f[%d]" .. n .. "%f[%D]") then table.insert(list, { path = tostring(j), ef = r }) end
            end
            return list
        end
        local db = FS4.CardsDB[target.ruleGuid]
        return eachNumber(CardEngine.markedEffects(target.targetGuid, db and db.efeitos), markedText(target.targetGuid, target.ruleGuid))
    end
    local function markable(color)
        local list = {}
        local function add(target)
            if numbersOf(target)[1] then table.insert(list, target) end
        end
        local items = FS4.Stack.getItems()
        for i = #items, 1, -1 do
            local it = items[i]
            if it.type == "LOOT" and it.cardGuid then add({ label = "Na Pilha: " .. it.title, targetGuid = it.cardGuid, ruleGuid = it.cardGuid })
            elseif it.type == "ROLAGEM" and it.rollSource == "CARD_ROLL" and it.rollTable then add({ label = "Na Pilha: " .. it.title, stackId = it.id }) end
        end
        for _, c in ipairs(everyone(color)) do
            for _, e in ipairs(CardEngine.scanPlayerBoard(c)) do add({ label = e.name .. " (" .. colorName(c) .. ")", targetGuid = e.realGuid, ruleGuid = e.guid }) end
        end
        return list
    end
    KINDS.numberMarker = function(_, color, cardName)
        local opts = markable(color)
        for _, o in ipairs(opts) do o.kind = "numberMarkerCard" end
        if not opts[1] then
            warn(color, cardName, "Nenhum loot na Pilha nem carta na mesa dos jogadores tem um numero que o mod saiba mudar.")
            return true
        end
        return modal(color, plain(cardName) .. " — Mudar qual carta?", opts)
    end
    KINDS.numberMarkerCard = function(effect, color, cardName)
        local opts = {}
        for _, e in ipairs(numbersOf(effect)) do
            local n = math.abs(e.ef.amount)
            for _, delta in ipairs({ 1, -1 }) do
                if n + delta >= 1 and n + delta <= 6 then
                    table.insert(opts, { label = n .. " vira " .. (n + delta) .. ": " .. tostring(e.ef.desc or e.ef.kind), kind = "numberMarkerApply", amount = delta, path = e.path,
                        targetGuid = effect.targetGuid, ruleGuid = effect.ruleGuid, stackId = effect.stackId })
                end
            end
        end
        if not opts[1] then return KINDS.numberMarker({}, color, cardName) end
        return modal(color, plain(cardName) .. " — Qual numero?", opts)
    end
    KINDS.numberMarkerApply = function(effect, color, cardName)
        local still = false
        for _, e in ipairs(numbersOf(effect)) do still = still or e.path == effect.path end
        local there = effect.stackId ~= nil
        if effect.targetGuid then
            for _, t in ipairs(markable(color)) do there = there or t.targetGuid == effect.targetGuid end
        end
        if not still or not there then return KINDS.numberMarker({}, color, cardName) end -- a carta saiu com a janela aberta
        local d = D()
        if effect.stackId then
            local it = FS4.Stack.find(effect.stackId)
            it.rollTable = deepCopy(it.rollTable) -- nunca mexer no cadastro
            shift(it.rollTable[tonumber(effect.path)], effect.amount)
        else
            local marks = d.markedNumbers[effect.targetGuid] or {}
            marks[effect.path] = (marks[effect.path] or 0) + effect.amount
            d.markedNumbers[effect.targetGuid] = marks
        end
        say("PILHA", plain(cardName) .. ": numero mudado em " .. (effect.amount > 0 and "+1" or "-1"), "Ate o fim do turno. Escolha de " .. label(color) .. ".", color)
        FS4.Combat.refreshAttackCounters()
        FS4.HUD.refreshAll()
        return true
    end
end
