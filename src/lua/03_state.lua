-- ============================================================================
-- 03_state.lua — Estado central da partida + registro de triggers de turno
-- ============================================================================

FS4 = FS4 or {}

do
    local State = {}

    local function defaultData()
        return {
            started = false,
            turnNumber = 0,
            activeColor = nil,
            phase = "PREPARACAO",
            activePlayers = {},
            lootPlaysRemaining = 1,
            lootPlaysMax = 1,
            shopBuysRemaining = 1,
            shopBuysMax = 1,
            attacksRemaining = 1,
            attacksMax = 1,
            shopSlotsCount = FS4.Config.DEFAULT_SHOP_SLOTS,
            monsterSlotsCount = FS4.Config.DEFAULT_MONSTER_SLOTS,
            shopPrice = FS4.Config.DEFAULT_SHOP_PRICE,
            autoDrawOnTurnStart = true,
            autoHealOnTurnEnd = true,
            roomsEnabled = true,
            monsterDiedThisTurn = false,
            pendingRoomChoice = nil,
            hudMinimized = false,
            shopOpen = false,
            logOpen = false,
            stackOpen = false,
            scoreOpen = false,
            winSouls = FS4.Config.DEFAULT_WIN_SOULS,
            winnerColor = nil,
            autoStackDice = true,
            autoStackDrops = true,
            combatRollAutoSec = 2.5,
            stackSeq = 0,
            stack = {},
            combat = { active = false },
            pendingReward = nil,
            pendingDeath = nil,
            log = {},
            -- Registro extensivel de triggers (Etapa 4 conectara efeitos de cartas aqui)
            triggers = {
                onTurnStart = {},
                onTurnEnd = {}
            }
        }
    end

    State.data = defaultData()

    function State.reset()
        State.data = defaultData()
    end

    function State.serialize()
        return {
            started = State.data.started,
            turnNumber = State.data.turnNumber,
            activeColor = State.data.activeColor,
            phase = State.data.phase,
            activePlayers = State.data.activePlayers,
            lootPlaysRemaining = State.data.lootPlaysRemaining,
            lootPlaysMax = State.data.lootPlaysMax,
            shopBuysRemaining = State.data.shopBuysRemaining,
            shopBuysMax = State.data.shopBuysMax,
            attacksRemaining = State.data.attacksRemaining,
            attacksMax = State.data.attacksMax,
            shopSlotsCount = State.data.shopSlotsCount,
            monsterSlotsCount = State.data.monsterSlotsCount,
            shopPrice = State.data.shopPrice,
            autoDrawOnTurnStart = State.data.autoDrawOnTurnStart,
            autoHealOnTurnEnd = State.data.autoHealOnTurnEnd,
            roomsEnabled = State.data.roomsEnabled,
            monsterDiedThisTurn = State.data.monsterDiedThisTurn,
            pendingRoomChoice = State.data.pendingRoomChoice,
            hudMinimized = State.data.hudMinimized,
            shopOpen = State.data.shopOpen,
            logOpen = State.data.logOpen,
            stackOpen = State.data.stackOpen,
            scoreOpen = State.data.scoreOpen,
            winSouls = State.data.winSouls,
            winnerColor = State.data.winnerColor,
            autoStackDice = State.data.autoStackDice,
            autoStackDrops = State.data.autoStackDrops,
            combatRollAutoSec = State.data.combatRollAutoSec,
            stackSeq = State.data.stackSeq,
            stack = State.data.stack,
            combat = State.data.combat,
            pendingReward = State.data.pendingReward,
            pendingDeath = State.data.pendingDeath,
            log = State.data.log,
            triggers = State.data.triggers
        }
    end

    function State.deserialize(saved)
        State.data = defaultData()
        if type(saved) ~= "table" then return end

        for k, v in pairs(saved) do
            if State.data[k] ~= nil or k == "activeColor" or k == "winnerColor" or k == "pendingReward" or k == "pendingDeath" or k == "pendingRoomChoice" then
                State.data[k] = v
            end
        end

        if type(State.data.triggers) ~= "table" then
            State.data.triggers = { onTurnStart = {}, onTurnEnd = {} }
        end
        State.data.triggers.onTurnStart = State.data.triggers.onTurnStart or {}
        State.data.triggers.onTurnEnd = State.data.triggers.onTurnEnd or {}
        State.data.log = State.data.log or {}
        State.data.stack = State.data.stack or {}
        State.data.stackSeq = tonumber(State.data.stackSeq) or 0
        if type(State.data.combat) ~= "table" then
            State.data.combat = { active = false }
        end
        State.data.activePlayers = State.data.activePlayers or {}
    end

    function State.addLogEntry(entry)
        table.insert(State.data.log, 1, entry)
        while #State.data.log > FS4.Config.MAX_LOG_ENTRIES do
            table.remove(State.data.log)
        end
    end

    -- Registra um trigger de inicio ou fim de turno (pode ser de carta ou lembrete)
    -- trigger: { id, ownerColor, cardName, description, effectType, amount }
    function State.registerTrigger(hookName, trigger)
        if not State.data.triggers[hookName] then
            State.data.triggers[hookName] = {}
        end
        table.insert(State.data.triggers[hookName], trigger)
    end

    function State.removeTrigger(hookName, triggerId)
        local list = State.data.triggers[hookName]
        if not list then return false end
        for i = #list, 1, -1 do
            if list[i].id == triggerId then
                table.remove(list, i)
                return true
            end
        end
        return false
    end

    function State.getTriggersFor(hookName, ownerColor)
        local result = {}
        local list = State.data.triggers[hookName] or {}
        for _, trig in ipairs(list) do
            if not trig.ownerColor or trig.ownerColor == "ALL" or trig.ownerColor == ownerColor then
                table.insert(result, trig)
            end
        end
        return result
    end

    function State.resetTurnCounters()
        State.data.lootPlaysMax = 1
        State.data.lootPlaysRemaining = 1
        State.data.shopBuysMax = 1
        State.data.shopBuysRemaining = 1
        State.data.attacksMax = 1
        State.data.attacksRemaining = 1
    end

    FS4.State = State
end
