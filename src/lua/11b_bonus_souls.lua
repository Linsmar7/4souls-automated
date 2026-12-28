-- ============================================================================
-- 11b_bonus_souls.lua — Automacao completa das 8 Almas Bonus do Four Souls!
-- Monitora automaticamente as 3 Almas Bonus reveladas no topo da mesa:
--   • Alma da Ganancia (a47b4a): 1o jogador com >= 25c
--   • Alma da Gula     (7dc856): 1o jogador com >= 10 cartas de Loot na mao
--   • Alma do Guppy    (e5e8e2): 1o jogador com >= 2 itens do Guppy
--   • Alma do Orgulho  (46aebd): +1 pt a cada Tesouro ganho; no 6o -> ativo ganha
--   • Alma da Ira      (dc8111): +1 pt a cada morte de jogador; no 6o -> ativo ganha
--   • Alma de Luxuria  (f20590): +1 pt a cada monstro morto; no 6o -> ativo ganha
--   • Alma de Inveja   (586c41): 1a vez que alguem chega a 3 Almas -> menor Almas ganha
--   • Alma da Preguica (b80341): 1a vez que alguem chega a 4 Itens -> menor Itens ganha
-- ============================================================================

FS4 = FS4 or {}

do
    local BonusSouls = {}

    local function getActiveBonusSoulCards()
        local cfg = FS4.Config.DECKS and FS4.Config.DECKS.SOUL
        if not cfg or not cfg.bonusSlots then return {} end
        local found = {}
        for _, slotPos in ipairs(cfg.bonusSlots) do
            local card = FS4.TableAPI.getTopCardAt(slotPos, FS4.Config.SLOT_RADIUS)
            if FS4.TableAPI.isValid(card) and card.tag == "Card" then
                found[card.getGUID()] = card
            end
        end
        return found
    end

    local function getActivePlayers()
        if FS4.State and FS4.State.data and #(FS4.State.data.activePlayers or {}) > 0 then
            return FS4.State.data.activePlayers
        end
        return FS4.TableAPI.getSeatedColors()
    end

    local GUPPYS_HAIRBALL = "8ff53f"

    local function countPlayerItems(color)
        if type(PONTOS) ~= "table" or not PONTOS[color] then return 0, 0 end
        local total, guppy = 0, 0
        for idx = 2, 14 do
            local pt = PONTOS[color][idx]
            if pt then
                local obj = FS4.TableAPI.getTopCardAt({ x = pt[1], y = pt[2], z = pt[3] }, 1.35)
                if FS4.TableAPI.isValid(obj) and obj.tag == "Card" then
                    local g = obj.getGUID()
                    local db = FS4.CardsDB and FS4.CardsDB[g] or nil
                    local isChar = (type(PERSONAGENS) == "table" and PERSONAGENS[g] ~= nil) or (db and db.tipo == "PERSONAGEM")
                    local isCurse = (db and db.tipo == "MALDICAO")
                    if not isChar and not isCurse then
                        total = total + 1
                        -- Itens com a marca do Guppy; a Bola de Pelo e um trinket, que na mesa tambem e item
                        local rule = FS4.CardEngine.ruleGuid(g)
                        if FS4.CardEngine.GUPPY_ITEMS[rule] or rule == GUPPYS_HAIRBALL then guppy = guppy + 1 end
                    end
                end
            end
        end
        return total, guppy
    end

    BonusSouls.countPlayerItems = countPlayerItems

    local function findFreeSoulSlot(color)
        if type(PONTOS) ~= "table" or not PONTOS[color] then return nil end
        local rotY = (FS4.Config.COLOR_INFO[color] and FS4.Config.COLOR_INFO[color].rotY) or 180
        local pos = FS4.TableAPI.freeSpot(color, { 17, 18, 19, 20 }, 1.2)
        if pos then return { x = pos.x, y = pos.y + 0.5, z = pos.z }, { 0, rotY, 0 } end
        local last = PONTOS[color][20]
        return last and { x = last[1], y = last[2] + 0.9, z = last[3] } or nil, { 0, rotY, 0 }
    end

    local function updateSoulCounterBadge(card, count)
        if not FS4.TableAPI.isValid(card) then return end
        pcall(function() card.clearButtons() end)
        pcall(function()
            card.createButton({
                click_function = "FS4_BS_Noop",
                function_owner = Global,
                label = "Pts: " .. tostring(count) .. "/6",
                tooltip = "Contador automatico da Alma Bonus (ao chegar em 6, o jogador ativo ganha esta Alma!)",
                position = { 0, 0.28, -1.73 }, -- no vao acima da carta, sem cobrir o texto
                rotation = { 0, 0, 0 },
                width = 760,
                height = 170,
                font_size = 130,
                color = { 0.48, 0.22, 0.72, 0.96 },
                font_color = { 1, 1, 1 }
            })
        end)
    end

    local lastAward = {} -- [guid] = Time.time: a carta ainda esta voando ate o jogador

    -- Algo impede este jogador de ganhar almas? Avisa a mesa e devolve true
    function BonusSouls.isSoulBlocked(winnerColor)
        -- Respeita Sala Vespera de Todas as Bencaos (081a9a) e Maldicao dos Sem Almas (6fd940)
        if FS4.Rooms and FS4.Rooms.getActiveRule then
            local rRule, rName = FS4.Rooms.getActiveRule()
            if rRule and rRule.noSoulsAllowed then
                FS4.Notifier.notify({
                    category = "AVISO",
                    title = "Alma bloqueada pela Sala: " .. tostring(rName),
                    reason = "Motivo: Vespera de Todas as Bencaos impede jogadores de ganharem almas."
                })
                return true
            end
        end
        if FS4.CardEngine and FS4.CardEngine.hasBoardGuid and FS4.CardEngine.hasBoardGuid(winnerColor, "6fd940") then
            FS4.Notifier.notify({
                category = "AVISO",
                title = "Alma bloqueada: Maldicao dos Sem Almas!",
                reason = "Motivo: " .. FS4.Config.getPlayerLabel(winnerColor) .. " esta sob Maldicao dos Sem Almas e nao pode ganhar almas.",
                color = winnerColor
            })
            return true
        end
        return false
    end

    -- given = veio de outro jogador (roubada ou dada): pelo livro de regras isso nao e ganhar
    function BonusSouls.awardCard(card, winnerColor, reason, given)
        if not FS4.TableAPI.isValid(card) or not FS4.Config.isValidPlayerColor(winnerColor) then return false end
        local last = lastAward[card.getGUID()]
        if last and (Time.time or 0) - last < 3 then return false end
        if not given and BonusSouls.isSoulBlocked(winnerColor) then return false end

        local destPos, destRot = findFreeSoulSlot(winnerColor)
        if not destPos then return false end

        local soulName = FS4.TableAPI.getCardDisplayName(card, "Alma Bonus")
        lastAward[card.getGUID()] = Time.time or 0
        pcall(function() card.clearButtons() end)
        card.setPositionSmooth(destPos, false, false)
        card.setRotationSmooth(destRot, false, false)

        FS4.Notifier.notify({
            category = "TURNO",
            title = FS4.Config.getPlayerLabel(winnerColor) .. " ganhou " .. soulName .. "!",
            reason = "Motivo (Alma Bonus): " .. tostring(reason or "Condicao da Alma Bonus atingida automaticamente!"),
            color = winnerColor,
            duration = 3.5
        })

        -- Sala Assombracao (b38e58): quem ganha alma pula o proximo turno!
        if not given then FS4.Rooms.onSoulGained(winnerColor) end

        Wait.time(function()
            FS4.TableAPI.checkVictory(winnerColor)
            BonusSouls.checkAll(winnerColor)
            if FS4.HUD and FS4.HUD.refreshScore then FS4.HUD.refreshScore() end
        end, 0.75)
        return true
    end

    local function bumpCounterSoul(guid, labelReason, actorColor)
        if not FS4.State or not FS4.State.data or not FS4.State.data.started then return end
        local cards = getActiveBonusSoulCards()
        local card = cards[guid]
        if not FS4.TableAPI.isValid(card) then return end

        FS4.State.data.cardCounters = FS4.State.data.cardCounters or {}
        local nextVal = (tonumber(FS4.State.data.cardCounters[guid]) or 0) + 1
        FS4.State.data.cardCounters[guid] = nextVal
        updateSoulCounterBadge(card, nextVal)

        if nextVal >= 6 then
            local winner = FS4.State.data.activeColor or actorColor
            if FS4.Config.isValidPlayerColor(winner) then
                BonusSouls.awardCard(card, winner, labelReason .. " (6/6 pontos atingidos!)")
            end
        end
    end

    function BonusSouls.onTreasureGained(actorColor)
        bumpCounterSoul("46aebd", "Alma do Orgulho", actorColor)
        Wait.time(function() BonusSouls.checkAll(actorColor) end, 0.6)
    end

    function BonusSouls.onPlayerDeath(deadColor)
        bumpCounterSoul("dc8111", "Alma da Ira", deadColor)
    end

    function BonusSouls.onMonsterKilled(killerColor)
        bumpCounterSoul("f20590", "Alma de Luxuria", killerColor)
    end

    function BonusSouls.awardByGuid(guid, winnerColor, reason)
        return BonusSouls.awardCard(getActiveBonusSoulCards()[guid], winnerColor, reason)
    end

    -- Entrega ao unico da lista; em empate, o jogador ativo escolhe entre os empatados
    local function awardLowest(card, lowest, active, reason)
        if #lowest == 1 then return BonusSouls.awardCard(card, lowest[1], reason) end
        local guid = card.getGUID()
        local last = lastAward[guid]
        if last and (Time.time or 0) - last < 3 then return false end
        local d = FS4.State.data
        for _, pt in pairs(d.pendingTargets or {}) do
            if pt.effect and pt.effect.soulGuid == guid then return false end
        end
        for _, queue in pairs(d.pendingTargetQueue or {}) do
            for _, q in ipairs(queue) do
                if q.effect and q.effect.soulGuid == guid then return false end
            end
        end
        local name = FS4.TableAPI.getCardDisplayName(card, "Alma Bonus")
        return FS4.CardEngine.openTargetPicker(active, name .. " (empate)", {
            kind = "awardBonusSoul", soulGuid = guid, soulReason = reason, onlyColors = lowest
        }, "choosePlayer")
    end

    -- Verifica todas as condicoes instantaneas das Almas Bonus reveladas na mesa
    function BonusSouls.checkAll(actorColor)
        if not FS4.State or not FS4.State.data or not FS4.State.data.started then return end
        local cards = getActiveBonusSoulCards()
        if next(cards) == nil then return end

        local players = getActivePlayers()
        local active = FS4.State.data.activeColor or actorColor or players[1]

        -- 1) Alma da Ganancia (a47b4a): >= 25c
        if cards["a47b4a"] then
            for _, c in ipairs(players) do
                if FS4.TableAPI.getCoins(c) >= 25 then
                    BonusSouls.awardCard(cards["a47b4a"], c, "Atingiu 25¢ ou mais!")
                    break
                end
            end
        end

        -- 2) Alma da Gula (7dc856): >= 10 cartas de loot na mao
        if cards["7dc856"] then
            for _, c in ipairs(players) do
                if FS4.TableAPI.getHandCount(c) >= 10 then
                    BonusSouls.awardCard(cards["7dc856"], c, "Atingiu 10 ou mais cartas de Loot na mao!")
                    break
                end
            end
        end

        -- 3) Alma do Guppy (e5e8e2): >= 2 itens do Guppy
        if cards["e5e8e2"] then
            for _, c in ipairs(players) do
                local _, guppyCount = countPlayerItems(c)
                if guppyCount >= 2 then
                    BonusSouls.awardCard(cards["e5e8e2"], c, "Possui 2 ou mais itens do Guppy!")
                    break
                end
            end
        end

        -- 4) Alma de Inveja (586c41): 1a vez que alguem chega a 3 Almas -> menor n de Almas ganha
        if cards["586c41"] then
            local triggered = false
            local minS = 999
            local lowest = {}
            for _, c in ipairs(players) do
                local s = FS4.TableAPI.countPlayerSouls(c)
                if s >= 3 then triggered = true end
                if s < minS then
                    minS = s
                    lowest = { c }
                elseif s == minS then
                    table.insert(lowest, c)
                end
            end
            if triggered and #lowest > 0 then
                awardLowest(cards["586c41"], lowest, active, "Um jogador alcancou 3 Almas; menor numero de Almas (" .. tostring(minS) .. ") recebe Alma de Inveja!")
            end
        end

        -- 5) Alma da Preguica (b80341): 1a vez que alguem chega a 4 Itens -> menor n de Itens ganha
        if cards["b80341"] then
            local triggered = false
            local minI = 999
            local lowest = {}
            for _, c in ipairs(players) do
                local it = countPlayerItems(c)
                if it >= 4 then triggered = true end
                if it < minI then
                    minI = it
                    lowest = { c }
                elseif it == minI then
                    table.insert(lowest, c)
                end
            end
            if triggered and #lowest > 0 then
                awardLowest(cards["b80341"], lowest, active, "Um jogador alcancou 4 Itens; menor numero de Itens (" .. tostring(minI) .. ") recebe Alma da Preguica!")
            end
        end
    end

    -- Empate na Preguica ou na Inveja: o jogador ativo escolheu
    FS4.CardEngine.KINDS.awardBonusSoul = function(effect, color) return BonusSouls.awardByGuid(effect.soulGuid, color, effect.soulReason) end

    -- A cada segundo: a condicao de uma alma pode chegar por um caminho que nao avisa (item trocado, carta dada,
    -- Sala que bloqueava almas saindo). So confere quando algo que elas contam mudou
    local lastSeen = nil
    function BonusSouls.watch()
        if not FS4.State.data.started or next(getActiveBonusSoulCards()) == nil then return end
        FS4.TableAPI.withScanCache(function()
            local seen = { tostring(FS4.Rooms.getActiveRoomGuid()) }
            for guid in pairs(getActiveBonusSoulCards()) do table.insert(seen, guid) end
            table.sort(seen)
            for _, c in ipairs(getActivePlayers()) do
                local items, guppy = countPlayerItems(c)
                table.insert(seen, table.concat({ c, FS4.TableAPI.getCoins(c), FS4.TableAPI.getHandCount(c), items, guppy, FS4.TableAPI.countPlayerSouls(c) }, ","))
            end
            local now = table.concat(seen, ";")
            if now == lastSeen then return end
            lastSeen = now
            BonusSouls.checkAll()
        end)
    end

    FS4.BonusSouls = BonusSouls
end

function FS4_BS_Noop() end
