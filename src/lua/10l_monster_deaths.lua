-- ============================================================================
-- 10l_monster_deaths.lua — O que acontece quando um monstro morre, na ordem do livro de regras:
-- habilidades "quando isso morrer", recompensa, habilidades "depois de ganhar recompensas".
-- A alma, o descarte e a reposicao do espaco ficam em 09_combat e no contador do espaco
-- ============================================================================

FS4 = FS4 or {}

do
    local Deaths = {}
    local KINDS = FS4.CardEngine.KINDS
    local Combat = FS4.Combat

    local function rule(guid) return FS4.MonstersExtra.getDef(guid) end

    -- ------------------------------------------------------------------------
    -- RECOMPENSA
    -- ------------------------------------------------------------------------
    -- rewards: moedas, loots, tesouros. Dobra com o efeito do turno e com a Sala
    function Combat.payRewards(playerColor, rewards, sourceName)
        if not FS4.Config.isValidPlayerColor(playerColor) or type(rewards) ~= "table" then return end
        local mult = math.max(1, tonumber(FS4.State.data.rewardMultiplierThisTurn) or 1)
        if FS4.Rooms and FS4.Rooms.getRewardMultiplier then
            mult = mult * math.max(1, tonumber(FS4.Rooms.getRewardMultiplier()) or 1)
        end
        local parts = {}

        local moedas = (tonumber(rewards.moedas) or 0) * mult
        if moedas > 0 then
            FS4.TableAPI.changeCoins(playerColor, moedas)
            table.insert(parts, "+" .. tostring(moedas) .. "c")
        end

        local loots = (tonumber(rewards.loots) or 0) * mult
        if loots > 0 then
            FS4.TableAPI.drawLootToPlayer(playerColor, loots)
            table.insert(parts, "+" .. tostring(loots) .. " Loot")
        end

        local tesouros = (tonumber(rewards.tesouros) or 0) * mult
        if tesouros > 0 then
            for i = 1, tesouros do
                Wait.time(function()
                    FS4.Shop.gainTopDeck(playerColor, "Motivo: Recompensa de " .. tostring(sourceName or "Monstro") .. ".", i == 1 and tesouros or 0)
                end, (i - 1) * 0.45)
            end
            table.insert(parts, "+" .. tostring(tesouros) .. " Tesouro")
        end

        if #parts > 0 then
            FS4.Notifier.notify({
                category = "LOJA",
                title = "Recompensa: " .. table.concat(parts, ", ") .. " (" .. FS4.Config.getPlayerLabel(playerColor) .. ")",
                reason = "Motivo: Recompensa automatica por derrotar " .. tostring(sourceName or "Monstro") .. ".",
                color = playerColor
            })
        end
    end

    -- Recompensa escrita como rolagem ("Role: ganhe Xc"), no cadastro com o gatilho monsterReward
    local function payRolledRewards(color, card, name, times)
        for _, ef in ipairs(card.efeitos or {}) do
            if ef.trigger == "monsterReward" then FS4.CardEngine.executeEffect({ kind = ef.kind, times = times }, color, name) end
        end
    end

    -- Todas as recompensas do monstro, vezes times (Cocozao). A Rivalidade paga tambem quem atacou junto
    function Deaths.payReward(color, card, name, times)
        local fixed = {}
        for k, v in pairs(card.recompensas or {}) do fixed[k] = (tonumber(v) or 0) * (times or 1) end
        Combat.payRewards(color, fixed, name)
        payRolledRewards(color, card, name, times)
    end

    -- Monstro que nao esta no cadastro: o jogador diz no painel rapido o que ganhou
    local function askReward(color, name, slotId)
        FS4.State.data.pendingReward = { playerColor = color, monsterName = name, slotId = slotId }
        FS4.Notifier.notify({
            category = "MONSTRO",
            title = name .. " DERROTADO!",
            reason = "Motivo: Monstro chegou a 0 HP. Alma/descarte processados; colete a recompensa especial no painel rapido.",
            color = color
        })
    end

    -- Botoes do painel rapido
    function Combat.claimQuickReward(kind, amount, clickedByColor)
        local pr = FS4.State.data.pendingReward
        local targetColor = (pr and pr.playerColor) or clickedByColor or FS4.State.data.activeColor
        local source = (pr and pr.monsterName) or "Monstro"
        if pr then pr.claimed = true end

        if kind == "moedas" then
            Combat.payRewards(targetColor, { moedas = amount }, source)
        elseif kind == "loots" then
            Combat.payRewards(targetColor, { loots = amount }, source)
        elseif kind == "tesouros" then
            Combat.payRewards(targetColor, { tesouros = amount }, source)
        end
    end

    function Combat.closeRewardPanel()
        FS4.State.data.pendingReward = nil
        FS4.HUD.refreshReward()
    end

    -- death: guid, name, slotId, card (cadastro), winner (quem ganha a recompensa), killer, roll (jogada de ataque que matou)
    function Deaths.resolve(death)
        FS4.MonsterEffects.run("onMonsterDeath", death)
        if death.card then
            Deaths.payReward(death.winner, death.card, death.name, Deaths.rewardTimes(death))
            -- Fecha o painel de um monstro anterior que ja foi coletado e ficou aberto
            local old = FS4.State.data.pendingReward
            if type(old) == "table" and old.claimed then FS4.State.data.pendingReward = nil end
        else
            askReward(death.winner, death.name, death.slotId)
        end
        FS4.MonsterEffects.run("afterMonsterRewards", death)
        if death.roll and rule(death.guid).deckAttackIfKilledOn == death.roll then
            FS4.Combat.grantDeckAttack(death.name .. " (" .. death.roll .. ")", true, 1)
        end
    end

    function Deaths.rewardTimes(death)
        return death.roll and rule(death.guid).doublesRewardIfKilledOn == death.roll and 2 or 1
    end

    -- ------------------------------------------------------------------------
    -- EFEITOS AO MORRER
    -- ------------------------------------------------------------------------
    local function players() return FS4.GroupFights.turnOrderFrom(FS4.State.data.activeColor) end

    -- Cada jogador da a mao inteira para o da esquerda, todos ao mesmo tempo
    local function passHandsLeft(name)
        local list, hands = players(), {}
        if #list < 2 then return end
        for i, c in ipairs(list) do hands[i] = FS4.PlayerCards.hand(c) end
        for i in ipairs(list) do
            for _, h in ipairs(hands[i]) do
                local card = getObjectFromGUID(h.guid)
                if FS4.TableAPI.isValid(card) then pcall(function() card.deal(1, list[i % #list + 1]) end) end
            end
        end
        FS4.Notifier.notify({ category = "MONSTRO", title = name .. ": todos passaram a mao para a esquerda!", reason = "Motivo: habilidade ao morrer." })
    end

    -- "Mata ate N outros jogadores": um por vez, e pode parar
    local function askKills(effect, color, name)
        local opts = {}
        for _, c in ipairs(players()) do
            if c ~= color and FS4.TableAPI.getLife(c) > 0 then
                table.insert(opts, { label = "Matar " .. FS4.Config.getPlayerLabel(c), kind = "killOneOfMany", targetColor = c, amount = effect.amount, monster = name })
            end
        end
        if effect.amount < 1 or not opts[1] then return true end
        table.insert(opts, { label = "Nao matar mais ninguem", kind = "nothing", onClose = true })
        return FS4.CardEngine.openChoiceModal(color, name .. " — Matar outro jogador (ate " .. effect.amount .. ")", opts)
    end

    -- O jogador com mais almas vence. Com empate, o jogador ativo escolhe entre os empatados
    local function mostSoulsWins(color, name)
        local best, most = {}, -1
        for _, c in ipairs(players()) do
            local n = FS4.TableAPI.countPlayerSouls(c)
            if n > most then best, most = {}, n end
            if n == most then table.insert(best, c) end
        end
        local opts = {}
        for _, c in ipairs(best) do
            table.insert(opts, { label = FS4.Config.getPlayerLabel(c) .. " (" .. most .. " almas) vence", kind = "winnerByMonster", targetColor = c, monster = name, mustChoose = true })
        end
        if #opts == 1 then return FS4.CardEngine.executeEffect(opts[1], color, name) end
        return FS4.CardEngine.openChoiceModal(color, name .. " — Quem vence a partida?", opts)
    end

    local function rollReward(what)
        return function(effect, color, cardName) return FS4.Stack.rollThen(color, color, cardName, { kind = "rolledReward", what = what, times = effect.times or 1 }) end
    end
    KINDS.rollGainCoins = rollReward("moedas")
    KINDS.rollGainLoots = rollReward("loots")
    KINDS.rolledReward = function(effect, color, cardName)
        Combat.payRewards(color, { [effect.what] = effect.roll * effect.times }, cardName .. " (d6 = " .. effect.roll .. ")")
        return true
    end
    KINDS.passHandsLeft = function(_, _, cardName) passHandsLeft(cardName) return true end
    KINDS.killUpTo = askKills
    KINDS.killOneOfMany = function(effect, color)
        FS4.CardEngine.applyEffectToPlayer(color, effect.targetColor, { kind = "killPlayer" }, effect.monster)
        return askKills({ amount = effect.amount - 1 }, color, effect.monster)
    end
    KINDS.mostSoulsWins = function(_, color, cardName) return mostSoulsWins(color, cardName) end
    KINDS.winnerByMonster = function(effect)
        FS4.TableAPI.declareWinner(effect.targetColor, "TEM MAIS ALMAS", effect.monster .. " foi derrotado")
        return true
    end
    KINDS.mayAttackDeck = function(_, _, cardName) FS4.Combat.grantDeckAttack(cardName, false, 1) return true end
    KINDS.mustAttackDeck = function(effect, _, cardName) FS4.Combat.grantDeckAttack(cardName, true, effect.amount) return true end
    KINDS.mayGainCoins = function(effect, color, cardName)
        return FS4.CardEngine.openChoiceModal(color, cardName .. " — Ganhar " .. effect.amount .. "c?", {
            { label = "Ganhar " .. effect.amount .. "c", kind = "gainCoins", amount = effect.amount },
            { label = "Nao ganhar", kind = "nothing", onClose = true }
        })
    end

    FS4.MonsterDeaths = Deaths
end
