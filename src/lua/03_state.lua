-- ============================================================================
-- 03_state.lua — Estado central da partida (com visibilidade individual por cor)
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
            attacksDeclaredThisTurn = 0,
            mandatoryAttacksRemaining = 0,
            mandatoryAttackReason = nil,
            attackRollsThisTurn = 0,
            nextAttackRollPenalty = 0,
            rollsByColorThisTurn = {},
            blackHeartMark = {},
            monsterRollModByColor = {},
            tempAttackBonusByColor = {},
            tempRollBonusByColor = {},
            tempAllRollsBonusByColor = {},
            damagePreventByColor = {},
            tickUsedThisTurn = false,
            extraTurnForColor = nil,
            goldTrinketLinkedGuid = {},
            rewardMultiplierThisTurn = 1,
            coinGainCountThisTurn = {},
            unlimitedTopDeckAttacksThisTurn = false,
            silencedExceptColor = nil,
            eternalItemsThisTurn = {},
            holyCardPreventDeath = {},
            freeShopBuyThisTurn = {},
            cardCounters = {},
            shopSlotsCount = FS4.Config.DEFAULT_SHOP_SLOTS,
            monsterSlotsCount = FS4.Config.DEFAULT_MONSTER_SLOTS,
            shopPrice = FS4.Config.DEFAULT_SHOP_PRICE,
            autoDrawOnTurnStart = true,
            autoHealOnTurnEnd = true,
            roomsEnabled = true,
            monsterDiedThisTurn = false,
            pendingRoomChoice = nil,
            pendingCurse = nil,
            pendingReward = nil,
            -- Mapas individuais por cor (cada jogador controla sua propria HUD!)
            pendingDeaths = {},      -- [color] = { playerColor, discardedLoot, destroyedItem }
            pendingDrafts = {},      -- [color] = { options = { {guid, nome, item, itemGUID}, ... } }
            pendingChoices = {},     -- [color] = { cardName, choices = { {label, kind, amount, desc}, ... } }
            pendingTargets = {},     -- [color] = { cardName, effect, targets = { {kind, slotId, color, label}, ... } }
            logOpenByColor = {},     -- [color] = true/false
            scoreOpenByColor = {},   -- [color] = true/false
            stackOpen = false,
            winSouls = FS4.Config.DEFAULT_WIN_SOULS,
            winnerColor = nil,
            autoStackDice = true,
            autoStackDrops = true,
            combatRollAutoSec = 0,
            stackSeq = 0,
            stack = {},
            combat = { active = false },
            log = {},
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
        local d = State.data
        return {
            started = d.started,
            turnNumber = d.turnNumber,
            activeColor = d.activeColor,
            phase = d.phase,
            activePlayers = d.activePlayers,
            lootPlaysRemaining = d.lootPlaysRemaining,
            lootPlaysMax = d.lootPlaysMax,
            shopBuysRemaining = d.shopBuysRemaining,
            shopBuysMax = d.shopBuysMax,
            attacksRemaining = d.attacksRemaining,
            attacksMax = d.attacksMax,
            attackRollsThisTurn = d.attackRollsThisTurn,
            nextAttackRollPenalty = d.nextAttackRollPenalty,
            rollsByColorThisTurn = d.rollsByColorThisTurn,
            blackHeartMark = d.blackHeartMark,
            monsterRollModByColor = d.monsterRollModByColor,
            tempAttackBonusByColor = d.tempAttackBonusByColor,
            tempRollBonusByColor = d.tempRollBonusByColor,
            tempAllRollsBonusByColor = d.tempAllRollsBonusByColor,
            damagePreventByColor = d.damagePreventByColor,
            tickUsedThisTurn = d.tickUsedThisTurn,
            extraTurnForColor = d.extraTurnForColor,
            goldTrinketLinkedGuid = d.goldTrinketLinkedGuid,
            rewardMultiplierThisTurn = d.rewardMultiplierThisTurn,
            coinGainCountThisTurn = d.coinGainCountThisTurn,
            unlimitedTopDeckAttacksThisTurn = d.unlimitedTopDeckAttacksThisTurn,
            silencedExceptColor = d.silencedExceptColor,
            eternalItemsThisTurn = d.eternalItemsThisTurn,
            holyCardPreventDeath = d.holyCardPreventDeath,
            freeShopBuyThisTurn = d.freeShopBuyThisTurn,
            cardCounters = d.cardCounters,
            shopSlotsCount = d.shopSlotsCount,
            monsterSlotsCount = d.monsterSlotsCount,
            shopPrice = d.shopPrice,
            autoDrawOnTurnStart = d.autoDrawOnTurnStart,
            autoHealOnTurnEnd = d.autoHealOnTurnEnd,
            roomsEnabled = d.roomsEnabled,
            monsterDiedThisTurn = d.monsterDiedThisTurn,
            pendingRoomChoice = d.pendingRoomChoice,
            pendingCurse = d.pendingCurse,
            pendingReward = d.pendingReward,
            pendingDeaths = d.pendingDeaths,
            pendingDrafts = d.pendingDrafts,
            pendingChoices = d.pendingChoices,
            pendingTargets = d.pendingTargets,
            logOpenByColor = d.logOpenByColor,
            scoreOpenByColor = d.scoreOpenByColor,
            stackOpen = d.stackOpen,
            winSouls = d.winSouls,
            winnerColor = d.winnerColor,
            autoStackDice = d.autoStackDice,
            autoStackDrops = d.autoStackDrops,
            combatRollAutoSec = d.combatRollAutoSec,
            stackSeq = d.stackSeq,
            stack = d.stack,
            combat = d.combat,
            log = d.log,
            triggers = d.triggers
        }
    end

    function State.deserialize(saved)
        State.data = defaultData()
        if type(saved) ~= "table" then return end

        local nullable = {
            activeColor = true, winnerColor = true, pendingReward = true,
            pendingRoomChoice = true, pendingCurse = true, silencedExceptColor = true,
            extraTurnForColor = true
        }
        for k, v in pairs(saved) do
            if State.data[k] ~= nil or nullable[k] then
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
        if type(State.data.combat) ~= "table" then State.data.combat = { active = false } end
        if type(State.data.pendingDeaths) ~= "table" then State.data.pendingDeaths = {} end
        if type(State.data.pendingDrafts) ~= "table" then State.data.pendingDrafts = {} end
        if type(State.data.pendingChoices) ~= "table" then State.data.pendingChoices = {} end
        if type(State.data.pendingTargets) ~= "table" then State.data.pendingTargets = {} end
        if type(State.data.logOpenByColor) ~= "table" then State.data.logOpenByColor = {} end
        if type(State.data.scoreOpenByColor) ~= "table" then State.data.scoreOpenByColor = {} end
        if type(State.data.rollsByColorThisTurn) ~= "table" then State.data.rollsByColorThisTurn = {} end
        if type(State.data.blackHeartMark) ~= "table" then State.data.blackHeartMark = {} end
        if type(State.data.monsterRollModByColor) ~= "table" then State.data.monsterRollModByColor = {} end
        if type(State.data.tempAttackBonusByColor) ~= "table" then State.data.tempAttackBonusByColor = {} end
        if type(State.data.tempRollBonusByColor) ~= "table" then State.data.tempRollBonusByColor = {} end
        if type(State.data.tempAllRollsBonusByColor) ~= "table" then State.data.tempAllRollsBonusByColor = {} end
        if type(State.data.damagePreventByColor) ~= "table" then State.data.damagePreventByColor = {} end
        if type(State.data.goldTrinketLinkedGuid) ~= "table" then State.data.goldTrinketLinkedGuid = {} end
        if type(State.data.coinGainCountThisTurn) ~= "table" then State.data.coinGainCountThisTurn = {} end
        if type(State.data.eternalItemsThisTurn) ~= "table" then State.data.eternalItemsThisTurn = {} end
        if type(State.data.holyCardPreventDeath) ~= "table" then State.data.holyCardPreventDeath = {} end
        if type(State.data.freeShopBuyThisTurn) ~= "table" then State.data.freeShopBuyThisTurn = {} end
        if type(State.data.cardCounters) ~= "table" then State.data.cardCounters = {} end
        State.data.rewardMultiplierThisTurn = tonumber(State.data.rewardMultiplierThisTurn) or 1
        State.data.activePlayers = State.data.activePlayers or {}
    end

    function State.addLogEntry(entry)
        table.insert(State.data.log, 1, entry)
        while #State.data.log > FS4.Config.MAX_LOG_ENTRIES do
            table.remove(State.data.log)
        end
    end

    function State.removeLastLogEntry()
        if #(State.data.log or {}) == 0 then return nil end
        return table.remove(State.data.log, 1)
    end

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
        State.data.attacksDeclaredThisTurn = 0
        State.data.mandatoryAttacksRemaining = 0
        State.data.mandatoryAttackReason = nil
        State.data.attackRollsThisTurn = 0
        State.data.nextAttackRollPenalty = 0
        State.data.rollsByColorThisTurn = {}
        State.data.blackHeartMark = {}
        State.data.monsterRollModByColor = {}
        State.data.tempAttackBonusByColor = {}
        State.data.tempRollBonusByColor = {}
        State.data.tempAllRollsBonusByColor = {}
        State.data.damagePreventByColor = {}
        State.data.tickUsedThisTurn = false
        State.data.rewardMultiplierThisTurn = 1
        State.data.coinGainCountThisTurn = {}
        State.data.unlimitedTopDeckAttacksThisTurn = false
        State.data.silencedExceptColor = nil
        State.data.eternalItemsThisTurn = {}
        State.data.holyCardPreventDeath = {}
        State.data.freeShopBuyThisTurn = {}
    end

    FS4.State = State
end
