-- ============================================================================
-- 10g_max_life.lua — Vida maxima: soma o que as cartas da mesa dao e mantem os contadores em dia.
-- d.lifeBonusByColor = o bonus que cada jogador ja recebeu
-- ============================================================================

FS4 = FS4 or {}

do
    local MaxLife = {}
    local CardEngine = FS4.CardEngine
    local Common = FS4.Common
    local D, valid = Common.data, Common.valid
    local TableAPI = FS4.TableAPI

    local PUNCHING_BAG, HYPERCOAGULATION, ENIGMA, LUNCH_BAG = "120f83", "682df3", "b9fe1b", "e53888"
    -- Itens que dao vida maxima enquanto estao na mesa do dono: Saco de Pancadas e os que tem o
    -- efeito maxLife no cards_db.json (Almoco, Jantar, Cafe da Manha, Placenta, Banha)
    local lifeItems = nil
    local function getLifeItems()
        if lifeItems then return lifeItems end
        lifeItems = { [PUNCHING_BAG] = 2 }
        for guid, card in pairs(FS4.CardsDB or {}) do
            for _, ef in ipairs(card.efeitos or {}) do
                if ef.kind == "maxLife" then lifeItems[guid] = (lifeItems[guid] or 0) + (tonumber(ef.amount) or 1) end
            end
        end
        return lifeItems
    end

    -- Vida que muda com os pontos ou com o lado da carta
    local VARIABLE_LIFE = { [HYPERCOAGULATION] = true, [ENIGMA] = true, [LUNCH_BAG] = true }
    function MaxLife.changesWithPoints(rule) return VARIABLE_LIFE[rule] == true end

    local function variableLife(entry)
        if entry.guid == HYPERCOAGULATION then return FS4.CustomCards.getCounters(entry.realGuid) end
        if entry.guid == LUNCH_BAG then return FS4.CustomCards.getCounters(entry.realGuid) > 0 and 1 or 0 end
        if entry.guid == ENIGMA and entry.slot == 1 and TableAPI.isFlipped(entry.obj) then return -1 end
        return 0
    end
    local function lifeFromBoard(color)
        local bonus = FS4.Rooms.getPlayerLifeBonus()
        for _, c in ipairs(CardEngine.scanPlayerBoard(color)) do bonus = bonus + (getLifeItems()[c.guid] or 0) + variableLife(c) end
        return bonus
    end
    function MaxLife.getLifeBonus(color)
        return tonumber((D().lifeBonusByColor or {})[color]) or 0
    end
    local function setLife(color, value)
        local counter = TableAPI.getPlayerCounter(color, "Vida")
        if valid(counter) then pcall(function() counter.call("setValue", value) end) end
        return TableAPI.getLife(color) == value
    end
    local function givesLife(rule) return getLifeItems()[rule] ~= nil or MaxLife.changesWithPoints(rule) end
    -- Existe algum item de vida solto na mesa? Algum esta sendo arrastado?
    local function lifeItemState()
        local present, held = false, false
        local d, guids = D(), {}
        for guid in pairs(getLifeItems()) do guids[guid] = true end
        for guid in pairs(VARIABLE_LIFE) do guids[guid] = true end
        for _, map in ipairs({ d.copiedItems or {}, d.permanentCopies or {}, d.glitchCopies or {} }) do
            for guid, rule in pairs(map) do if givesLife(rule) then guids[guid] = true end end
        end
        for guid in pairs(guids) do
            local obj = getObjectFromGUID(guid)
            if obj ~= nil then
                present = true
                if type(obj.held_by_color) == "string" and obj.held_by_color ~= "" then held = true end
            end
        end
        return present, held
    end
    function MaxLife.syncLifeBonus()
        local d = D()
        if not d.started or select(2, lifeItemState()) then return end
        d.lifeBonusByColor = d.lifeBonusByColor or {}
        for _, color in ipairs(FS4.Config.COLORS) do
            local old = tonumber(d.lifeBonusByColor[color]) or 0
            local new = lifeFromBoard(color)
            if new ~= old then
                d.lifeBonusByColor[color] = new
                local life = TableAPI.getLife(color)
                if life > 0 and new > old then
                    setLife(color, life + new - old)
                elseif life > 0 then
                    -- Livro de regras: perder vida maxima tira primeiro os coracoes vazios
                    setLife(color, math.min(life, 2 + new + (tonumber((d.tempLifeByColor or {})[color]) or 0)))
                end
            end
        end
    end
    -- O script base cura todos para 2 no fim do turno; aqui o bonus volta
    local deaths = {} -- quantas vezes cada um ja morreu (so para perceber uma morte durante a espera)
    function MaxLife.onPlayerDeath(color) deaths[color] = (deaths[color] or 0) + 1 end
    function MaxLife.restoreLifeBonus()
        for _, color in ipairs(FS4.Config.COLORS) do
            local bonus = MaxLife.getLifeBonus(color)
            if bonus ~= 0 and not setLife(color, 2 + bonus) then
                -- Coracao ainda girando (o dono estava morto): tenta de novo quando ele parar
                local before = deaths[color]
                Wait.time(function()
                    if deaths[color] ~= before then return end -- morreu de novo: nao reviver
                    local life = TableAPI.getLife(color)
                    if MaxLife.getLifeBonus(color) == bonus and (life == 0 or life == 2) then setLife(color, 2 + bonus) end
                end, 1.2)
            end
        end
    end

    -- 1x por segundo (10r_board_watch.lua): so confere se ha algo que de vida
    function MaxLife.watch()
        local bonusOn = false
        for _, v in pairs(D().lifeBonusByColor or {}) do bonusOn = bonusOn or v ~= 0 end
        if bonusOn or FS4.Rooms.getPlayerLifeBonus() ~= 0 or lifeItemState() then MaxLife.syncLifeBonus() end
    end

    FS4.MaxLife = MaxLife
end
