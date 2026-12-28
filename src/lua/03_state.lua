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
            nextAnyAttackRollMod = 0, -- a proxima jogada de ataque de qualquer jogador (Multi-Cerebro -2)
            nextAttackRollMod = 0,   -- so a proxima jogada de ataque do jogador ativo (Mordizita -1, Minhoca Redonda +1)
            rollsByColorThisTurn = {},
            blackHeartMark = {},
            monsterRollModByColor = {},
            monsterRollModByGuid = {},
            monsterRollModAll = 0,
            monsterAtkModByGuid = {},
            monsterSearches = {},    -- procuras no baralho de monstros esperando escolha (Espreitador, Mestre da Chuva)
            mustAttackDeck = 0,      -- ataques obrigatorios ao topo do baralho (Gaper)
            mayAttackDeck = 0,       -- ataques adicionais que so valem contra o topo do baralho (Aranha Grande)
            -- Cartas com varios jogadores na luta (11d_group_fights.lua)
            askSeq = 0,              -- numera as perguntas, para uma janela velha nao responder uma nova
            scourgeVotes = {},       -- danos em O Acoite esperando votacao; a primeira e a que esta aberta
            attackRedirect = nil,    -- ataque declarado esperando o dono da Sobra de Olho da Mamae
            absentOwnerTurn = 0,     -- turno em que o dono da Sobra de Olho nao estava sentado para responder
            rivals = {},             -- quem ataca junto no proximo ataque (Rivalidade Entre Irmaos)
            beastRolls = nil,        -- [color] = resultado: rolagens de A Fera! que ja sairam
            deathBonuses = {},       -- { guid, color }: 1 tesouro se o monstro morrer neste turno (Irmas Vis)
            forcedAttacked = {},     -- [guid] = true: monstro que deve ser atacado todo turno e ja foi (Krampus, Os Cavaleiros)
            -- Jogador ataca jogador (11e_player_fights.lua)
            duelSources = {},        -- efeitos que permitem atacar jogadores, na ordem em que entraram em jogo
            mustAttackPlayers = {},  -- cores com um ataque adicional obrigatorio (evento Luxuria de Sangue!)
            bloodlustTargets = {},   -- [color] = true: escolhido pelo evento neste turno
            bloodlustPicks = {},     -- { key, color }: evento esperando a escolha do jogador
            playersAttackedThisTurn = {}, -- [color] = true
            copiedItems = {},
            glitchCopies = {},       -- [guid] = item da Loja que o Glitch e agora (ate a proxima virada de turno do dono)
            extraLootPlays = {},     -- [color] = jogadas de loot de quem nao e o jogador da vez
            preventNextByColor = {}, -- Coracao Mordido: proximos danos inteiros prevenidos neste turno
            preventNextMonster = {}, -- o mesmo, por GUID de monstro
            monsterAtkSet = {},      -- [guid] = ataque que o monstro passou a ter (Hemoptise)
            mantleProtect = {},      -- [color] = nome da carta que evita a proxima morte (Manto Sagrado)
            reduceNextDamage = {},   -- [color] = quantas vezes o proximo dano vira 1 (Sutia da Mamae)
            hatShield = {},          -- [color] = 1 de dano a prevenir, que causa 1 a um jogador (Chapeu de Anfitriao)
            planC = nil,             -- quem usou o Plano C: no fim deste turno todos morrem
            permanentCopies = {},    -- [guid] = item que a Massa de Modelar ou a Heranca virou, enquanto estiver em jogo
            itemAsks = {},           -- votacao, leilao e entregas que esperam resposta (11f_item_asks.lua)
            destroyDebts = {},       -- cores que destroem 1 item quando o turno delas acabar (Lemegeton)
            spiderDice = {},         -- donos da Aranha Mutante: cada um escolhe entre 4 dados na proxima rolagem
            compost = 0,             -- proximos loots que saem do descarte (Adubo)
            treasureKeep = { balls = {}, crystal = {}, telepathy = {} }, -- Tesouros: dura entre turnos (10i)
            treasureTurn = { blank = {}, candles = {}, lastRolls = {}, monsterShield = {}, granted = {} }, -- Tesouros: ate o fim do turno (10i)
            handHidden = {},         -- [guid] = dono da carta escondida enquanto as maos estao reveladas (Olho do Guppy)
            handsBefore = nil,       -- Hands.hiding de antes do Olho do Guppy
            looks = {},
            lookQueue = {},
            gainedItems = {},
            tempAttackBonusByColor = {},
            tempRollBonusByColor = {},
            tempAllRollsBonusByColor = {},
            damagePreventByColor = {},
            tickUsedThisTurn = false,
            damageTakenThisTurn = {},
            tempLifeByColor = {},
            lifeBonusByColor = {},   -- [color] = vida maxima extra ja somada (Almoco, Jantar, Saco de Pancadas...)
            monsterLifeBonus = 0,    -- vida extra que os monstros em jogo ja tem (Campeoes Vermelhos)
            peekedAttack = nil,      -- cor que ja olhou o baralho e ainda vai escolher o alvo (Bencao do Olho Interior)
            deckAttackedThisTurn = false,
            itemDamage = {},         -- [guid] = dano em itens atacaveis, ate o fim do turno
            bittenLeafUsed = {},
            headlessRevived = false,
            headlessBuff = false,
            extraTurnForColor = nil,
            goldTrinketLinkedGuid = {},
            rewardMultiplierThisTurn = 1,
            coinGainCountThisTurn = {},
            unlimitedTopDeckAttacksThisTurn = false,
            silencedExceptColor = nil,
            eternalItemsThisTurn = {},
            holyCardPreventDeath = {},
            freeShopBuyThisTurn = {},
            roomFreeBuyUsed = false,   -- Pena dos Pobres: a compra por 0c deste turno ja foi feita
            roomExtraAttack = 0,       -- ataque a mais que Grandeza para os Fracos esta dando agora
            roomInPlay = nil,          -- GUID da Sala em jogo, tambem enquanto alguem a levanta
            socialGoals = nil,         -- progresso das metas de Objetivos Sociais!
            endedTurnKey = nil,        -- turno cujos efeitos de fim ja rodaram
            activationsByColorThisTurn = {},
            shopItemsBought = {},       -- [cor] = ja comprou um item da Loja neste turno (Cartao de credito)
            markedNumbers = {},         -- [guid] = numeros mudados pelo Marcador magico ate o fim do turno
            freeDeckAttacks = false,    -- Chave de ouro: ataques ao baralho sem limite
            extraTurnQueue = {},        -- turnos extras alem do primeiro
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
            stackOpenByColor = {},   -- [color] = true/false
            pendingChoiceQueue = {}, -- [color] = escolhas esperando a atual ser respondida
            pendingTargetQueue = {}, -- [color] = alvos esperando o atual ser respondido
            trinketsInPlay = {},     -- [guid] = true (trinket que ja gastou sua jogada de Loot)
            skipNextTurn = {},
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

    -- Nova partida: zera o jogo, mas mantem as opcoes escolhidas pelo host e os paineis abertos
    function State.resetForNewGame()
        local old = State.data
        State.data = defaultData()
        for _, k in ipairs({
            "roomsEnabled", "winSouls", "autoDrawOnTurnStart", "autoHealOnTurnEnd", "autoStackDice",
            "autoStackDrops", "combatRollAutoSec", "logOpenByColor", "scoreOpenByColor", "stackOpenByColor"
        }) do
            if old[k] ~= nil then State.data[k] = old[k] end
        end
    end

    -- Copia apenas dados simples: funcoes e objetos do TTS derrubam o JSON.encode do onSave
    local function plainCopy(value, parents)
        local t = type(value)
        if t == "string" or t == "number" or t == "boolean" then return value end
        if t ~= "table" or parents[value] then return nil end
        parents[value] = true
        local out = {}
        if #value > 0 then
            for _, v in ipairs(value) do
                local copy = plainCopy(v, parents)
                if copy ~= nil then table.insert(out, copy) end
            end
        else
            for k, v in pairs(value) do
                if type(k) == "string" or type(k) == "number" then out[k] = plainCopy(v, parents) end
            end
        end
        parents[value] = nil
        return out
    end

    function State.serialize()
        return plainCopy(State.data, {})
    end

    function State.deserialize(saved)
        State.data = defaultData()
        if type(saved) ~= "table" then return end

        for k, v in pairs(saved) do
            State.data[k] = v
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
        for _, k in ipairs({ "stackOpenByColor", "monsterRollModByGuid", "monsterAtkModByGuid", "monsterSearches", "forcedAttacked", "scourgeVotes", "rivals", "deathBonuses", "duelSources", "mustAttackPlayers", "bloodlustTargets", "bloodlustPicks", "playersAttackedThisTurn", "copiedItems", "permanentCopies", "glitchCopies", "extraLootPlays", "preventNextByColor", "preventNextMonster", "monsterAtkSet", "mantleProtect", "reduceNextDamage", "hatShield", "itemAsks", "destroyDebts", "spiderDice", "handHidden", "looks", "lookQueue", "lifeBonusByColor", "gainedItems", "pendingChoiceQueue", "pendingTargetQueue", "trinketsInPlay", "skipNextTurn", "activationsByColorThisTurn", "shopItemsBought", "markedNumbers", "extraTurnQueue" }) do
            if type(State.data[k]) ~= "table" then State.data[k] = {} end
        end
        for k, fields in pairs({ treasureKeep = { "balls", "crystal", "telepathy" }, treasureTurn = { "blank", "candles", "lastRolls", "monsterShield", "granted" } }) do
            if type(State.data[k]) ~= "table" then State.data[k] = {} end
            for _, f in ipairs(fields) do if type(State.data[k][f]) ~= "table" then State.data[k][f] = {} end end
        end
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
        State.data.mustAttackGuids = nil
        State.data.bossRushOpen = nil
        State.data.attackRollsThisTurn = 0
        State.data.nextAttackRollMod = 0
        State.data.nextAnyAttackRollMod = 0
        State.data.rollsByColorThisTurn = {}
        State.data.blackHeartMark = {}
        State.data.monsterRollModByColor = {}
        State.data.monsterRollModByGuid = {}
        State.data.monsterRollModAll = 0
        State.data.monsterAtkModByGuid = {}
        State.data.mustAttackDeck = 0
        State.data.mayAttackDeck = 0
        State.data.scourgeVotes = {}
        State.data.attackRedirect = nil
        State.data.rivals = {}
        State.data.deathBonuses = {}
        State.data.beastRolls = nil
        State.data.forcedAttacked = {}
        State.data.mustAttackPlayers = {}
        State.data.bloodlustTargets = {}
        State.data.bloodlustPicks = {}
        State.data.playersAttackedThisTurn = {}
        State.data.copiedItems = {}
        State.data.extraLootPlays = {}
        State.data.preventNextByColor = {}
        State.data.preventNextMonster = {}
        State.data.reduceNextDamage = {}
        State.data.hatShield = {}
        State.data.treasureTurn = { blank = {}, candles = {}, lastRolls = {}, monsterShield = {}, granted = {} }
        State.data.tempAttackBonusByColor = {}
        State.data.tempRollBonusByColor = {}
        State.data.tempAllRollsBonusByColor = {}
        State.data.damagePreventByColor = {}
        State.data.tickUsedThisTurn = false
        State.data.damageTakenThisTurn = {}
        State.data.tempLifeByColor = {}
        State.data.itemDamage = {}
        State.data.peekedAttack = nil
        State.data.deckAttackedThisTurn = false
        State.data.bittenLeafUsed = {}
        State.data.headlessBuff = false
        State.data.rewardMultiplierThisTurn = 1
        State.data.coinGainCountThisTurn = {}
        State.data.unlimitedTopDeckAttacksThisTurn = false
        State.data.silencedExceptColor = nil
        State.data.eternalItemsThisTurn = {}
        State.data.holyCardPreventDeath = {}
        State.data.freeShopBuyThisTurn = {}
        State.data.shopItemsBought = {}
        State.data.roomFreeBuyUsed = false
        State.data.roomExtraAttack = 0
        State.data.markedNumbers = {}
        State.data.freeDeckAttacks = false
    end

    FS4.State = State
end
