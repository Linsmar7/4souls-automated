-- ============================================================================
-- 11e_player_fights.lua — Jogador ataca jogador: Facada nas Costas, Mega Satan, A Sereia,
-- Battle Royale (3 Salas) e o evento Luxuria de Sangue!.
--
-- A luta e a mesma de 09_combat.lua, com um jogador como alvo (c.targetColor). Aqui fica quem pode
-- atacar quem e com que dado, quem matou cada jogador, e quem entrega o item da pena de morte.
-- ============================================================================

FS4 = FS4 or {}

do
    local Duel = {}
    local KINDS = FS4.CardEngine.KINDS
    local BACKSTABBER, BLOODLUST = "5a83e1", "a0f6af"
    local BACKSTABBER_ROLL, BLOODLUST_ROLL = 3, 4

    local function D() return FS4.State.data end
    local function label(color) return FS4.Config.getPlayerLabel(color) end
    local function refresh() if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end end

    local function say(category, title, reason, color)
        FS4.Notifier.notify({ category = category, title = title, reason = "Motivo: " .. reason, color = color })
    end

    -- Esta na partida e vivo?
    function Duel.isAlive(color)
        for _, c in ipairs(D().activePlayers or {}) do
            if c == color then return FS4.TableAPI.getLife(color) > 0 end
        end
        return false
    end

    local function aliveOthers(color)
        local list = {}
        for _, c in ipairs(FS4.Combat.playersAfter(color)) do if Duel.isAlive(c) then table.insert(list, c) end end
        return list
    end

    -- ------------------------------------------------------------------------
    -- QUEM PERMITE ATACAR JOGADORES. Com varios efeitos, vale o criado por ultimo (livro de regras):
    -- d.duelSources guarda a ordem em que eles entraram em jogo e vai no save.
    -- ------------------------------------------------------------------------
    -- Todos os efeitos em jogo agora: [chave] = { roll, applies(atacante, alvo) }
    local function readSources()
        local d, list = D(), {}
        for _, color in ipairs(d.activePlayers or {}) do
            if FS4.CardEngine.hasBoardGuid(color, BACKSTABBER) then
                list[BACKSTABBER] = { roll = BACKSTABBER_ROLL, applies = function(attacker, target)
                    return attacker == color and FS4.TableAPI.countPlayerSouls(target) > FS4.TableAPI.countPlayerSouls(attacker)
                end }
            end
        end
        for i = 1, 5 do
            local info = FS4.Combat.getMonsterInfo(i)
            local roll = info and info.ocupado and info.guid and (tonumber(info.vida) or 0) > 0 and FS4.MonstersExtra.getDef(info.guid).attackPlayersRoll
            if roll then list[info.guid] = { roll = roll } end
        end
        local rule = FS4.Rooms.getActiveRule()
        if rule and rule.battleRoyaleRoll then list[FS4.Rooms.getActiveRoomGuid()] = { roll = rule.battleRoyaleRoll } end
        for color in pairs(d.bloodlustTargets) do
            -- O evento manda fazer UM ataque: depois dele o dado continua valendo, mas sozinho nao permite outro
            local owed = false
            for _, c in ipairs(d.mustAttackPlayers) do if c == color then owed = true end end
            list[BLOODLUST .. ":" .. color] = { roll = BLOODLUST_ROLL, rollOnly = not owed, applies = function(_, target) return target == color end }
        end
        return list
    end

    local function trackSources()
        local d, now, known = D(), readSources(), {}
        for i = #d.duelSources, 1, -1 do
            if now[d.duelSources[i]] then known[d.duelSources[i]] = true else table.remove(d.duelSources, i) end
        end
        local new = {}
        for key in pairs(now) do if not known[key] then table.insert(new, key) end end
        table.sort(new)
        for _, key in ipairs(new) do table.insert(d.duelSources, key) end
        return now
    end

    -- Dado para acertar target, ou nil se nenhum efeito permite este ataque
    local function rollAgainst(sources, attacker, target)
        local d, roll, allowed = D(), nil, false
        for i = #d.duelSources, 1, -1 do
            local s = sources[d.duelSources[i]]
            if s and (not s.applies or s.applies(attacker, target)) then
                roll = roll or s.roll
                allowed = allowed or not s.rollOnly
            end
        end
        return allowed and roll or nil
    end

    function Duel.getRoll(attacker, target)
        if attacker == target or attacker ~= D().activeColor or not Duel.isAlive(attacker) or not Duel.isAlive(target) then return nil end
        return rollAgainst(trackSources(), attacker, target)
    end

    -- Quem o jogador da vez pode atacar agora: lista de { color, roll }
    function Duel.getTargets(attacker)
        local list = {}
        if not FS4.Config.isValidPlayerColor(attacker) or attacker ~= D().activeColor or not Duel.isAlive(attacker) then return list end
        local sources = trackSources()
        for _, c in ipairs(aliveOthers(attacker)) do
            local roll = rollAgainst(sources, attacker, c)
            if roll then table.insert(list, { color = c, roll = roll }) end
        end
        return list
    end

    -- ------------------------------------------------------------------------
    -- DECLARAR (botao "Atacar Jogador", embaixo da faixa do turno)
    -- ------------------------------------------------------------------------
    function Duel.hasAttackLeft(color)
        return (tonumber(D().attacksRemaining) or 0) > 0 or FS4.CombatPassives.hasUnlimitedAttacks(color) == true
    end

    function Duel.canDeclare(color)
        local d = D()
        return d.started and d.phase ~= "FIM" and not FS4.Combat.isActive() and Duel.hasAttackLeft(color) and #Duel.getTargets(color) > 0
    end

    local function isAttackWindow(entry) return entry.effect ~= nil and entry.effect.kind == "attackPlayer" end

    function Duel.openAttackMenu(color)
        if FS4.TurnEngine.warnTurnOver(color) then return false end
        local targets = Duel.getTargets(color)
        if not targets[1] then
            FS4.Notifier.warnPlayer(color, "Ninguem para atacar", "Nenhuma carta em jogo permite atacar outro jogador agora.")
            return false
        end
        if not targets[2] then return FS4.Combat.startPlayerAttack(targets[1].color, color) end
        local open = D().pendingTargets[color]
        if open and isAttackWindow(open) then return true end
        local colors, notes = {}, {}
        for _, t in ipairs(targets) do
            table.insert(colors, t.color)
            table.insert(notes, FS4.Config.getColorName(t.color) .. " " .. tostring(t.roll) .. "+")
        end
        return FS4.CardEngine.openTargetPicker(color, "Atacar jogador (" .. table.concat(notes, ", ") .. ")",
            { kind = "attackPlayer", onlyColors = colors, turn = D().turnNumber }, "chooseOtherPlayer")
    end

    KINDS.attackPlayer = function(effect, target)
        if effect.turn ~= D().turnNumber then return false end
        return FS4.Combat.startPlayerAttack(target, effect.casterColor)
    end

    -- ------------------------------------------------------------------------
    -- LUXURIA DE SANGUE! (evento): ataque adicional que so vale contra o escolhido
    -- ------------------------------------------------------------------------
    local function markBloodlust(target, color, cardName)
        local d = D()
        d.bloodlustTargets[target] = true
        table.insert(d.mustAttackPlayers, target)
        d.attacksMax = (tonumber(d.attacksMax) or 1) + 1
        d.attacksRemaining = (tonumber(d.attacksRemaining) or 0) + 1
        -- Criado agora: passa na frente dos outros efeitos
        local key = BLOODLUST .. ":" .. target
        for i = #d.duelSources, 1, -1 do if d.duelSources[i] == key then table.remove(d.duelSources, i) end end
        trackSources()
        say("MONSTRO", cardName .. ": +1 ataque OBRIGATORIO em " .. label(target) .. "!",
            "Acerta com " .. BLOODLUST_ROLL .. " ou mais. Se " .. label(target) .. " morrer neste turno, da a " .. label(color) .. " o item da pena de morte.", color)
        refresh()
    end

    function Duel.startBloodlust(color)
        local d, cardName = D(), FS4.CardsDB[BLOODLUST].nome
        local others = aliveOthers(color)
        if d.phase == "FIM" or not Duel.isAlive(color) or not others[1] then
            say("MONSTRO", cardName .. ": sem ninguem para atacar", "Nao ha outro jogador vivo ou o turno ja acabou.", color)
            return
        end
        if not others[2] then return markBloodlust(others[1], color, cardName) end
        d.askSeq = (tonumber(d.askSeq) or 0) + 1
        table.insert(d.bloodlustPicks, { key = d.askSeq, color = color })
        say("MONSTRO", cardName .. ": escolha um jogador para atacar", label(color) .. " deve fazer um ataque adicional contra o escolhido.", color)
        refresh()
        FS4.GroupFights.sync()
    end

    -- Pergunta em aberto, no formato de GroupFights.pendingQuestions
    function Duel.getQuestion()
        local pick = D().bloodlustPicks[1]
        if not pick then return nil end
        return { color = pick.color, kind = "bloodlustTarget", key = pick.key, open = function()
            FS4.CardEngine.openTargetPicker(pick.color, FS4.CardsDB[BLOODLUST].nome .. " — Quem voce vai atacar?",
                { kind = "bloodlustTarget", key = pick.key, onlyColors = aliveOthers(pick.color), mustChoose = true }, "chooseOtherPlayer")
        end }
    end

    KINDS.bloodlustTarget = function(effect, target)
        local d = D()
        local pick = d.bloodlustPicks[1]
        if not pick or pick.key ~= effect.key then return false end
        if not Duel.isAlive(target) then -- morreu com a janela aberta: pergunta de novo, com outra chave
            d.askSeq = (tonumber(d.askSeq) or 0) + 1
            pick.key = d.askSeq
            FS4.GroupFights.sync()
            return false
        end
        table.remove(d.bloodlustPicks, 1)
        markBloodlust(target, pick.color, FS4.CardsDB[BLOODLUST].nome)
        FS4.GroupFights.sync()
        return true
    end

    -- Quem ainda deve ser atacado. O escolhido que morreu ou saiu leva junto o ataque adicional
    function Duel.getOwed()
        local d = D()
        for i = #d.mustAttackPlayers, 1, -1 do
            if not Duel.isAlive(d.mustAttackPlayers[i]) then
                table.remove(d.mustAttackPlayers, i)
                d.attacksRemaining = math.max(0, (tonumber(d.attacksRemaining) or 0) - 1)
                d.attacksMax = math.max(1, (tonumber(d.attacksMax) or 1) - 1)
            end
        end
        return d.mustAttackPlayers
    end

    function Duel.isOwed(target)
        for _, c in ipairs(Duel.getOwed()) do if c == target then return true end end
        return false
    end

    -- Ataque declarado contra target
    function Duel.onPlayerAttacked(target)
        local d = D()
        d.playersAttackedThisTurn[target] = true
        for i, c in ipairs(d.mustAttackPlayers) do
            if c == target then table.remove(d.mustAttackPlayers, i) break end
        end
    end

    function Duel.getPassBlock(color)
        local pick = D().bloodlustPicks[1]
        if pick and pick.color == color then return "Escolha quem voce vai atacar (" .. FS4.CardsDB[BLOODLUST].nome .. ")." end
        return nil
    end

    -- ------------------------------------------------------------------------
    -- QUEM MATOU: vale so para o golpe que esta sendo aplicado agora
    -- ------------------------------------------------------------------------
    local killer = nil

    function Duel.withKiller(color, f)
        local before = killer
        killer = color
        local ok, res = pcall(f)
        killer = before
        if not ok then error(res, 0) end
        return res
    end

    -- Le e limpa: o que a propria morte causar depois nao e obra de quem matou
    function Duel.takeKiller()
        local color = killer
        killer = nil
        return color
    end

    -- Nomes chegam com e sem acento e com sobras ("Satan! (6) — Escolha Jogador p/ Morrer")
    local ACCENTS = { ["á"] = "a", ["à"] = "a", ["â"] = "a", ["ã"] = "a", ["é"] = "e", ["ê"] = "e", ["í"] = "i", ["ó"] = "o", ["ô"] = "o", ["õ"] = "o", ["ú"] = "u", ["ç"] = "c",
        ["Á"] = "a", ["À"] = "a", ["Â"] = "a", ["Ã"] = "a", ["É"] = "e", ["Ê"] = "e", ["Í"] = "i", ["Ó"] = "o", ["Ô"] = "o", ["Õ"] = "o", ["Ú"] = "u", ["Ç"] = "c" }
    local function plainName(name)
        name = tostring(name or ""):gsub("^Sala: ", ""):gsub(" — .*$", ""):gsub(" %([^%)]*%)$", "")
        for from, to in pairs(ACCENTS) do name = name:gsub(from, to) end
        return name:lower()
    end

    local NOT_FROM_PLAYERS = { MONSTRO = true, EVENTO_MONSTRO = true, SALA = true, MALDICAO = true, ALMA_BONUS = true }
    local cardsByName = nil

    -- O jogador color usou cardName em outro: a morte e obra dele? O dano de um monstro ou Sala e deles,
    -- e "esse jogador morre" nao e "mate um jogador" (Satan!, Almas Ligadas). Mas "o jogador ativo causa dano" e dele (Mulliboom, Peste)
    function Duel.getCredit(color, cardName, kind)
        if not cardsByName then
            cardsByName = {}
            for _, card in pairs(FS4.CardsDB or {}) do
                local name = plainName(card.nome)
                if not cardsByName[name] or NOT_FROM_PLAYERS[cardsByName[name].tipo] then cardsByName[name] = card end
            end
        end
        local card = cardsByName[plainName(cardName)]
        if not card then return color end
        if kind == "killPlayer" then return tostring(card.descricao):find("[Mm]at[ae]") and color or nil end
        local text = tostring(card.descricao)
        local byPlayer = text:find("jogador ativo causa ") or text:find("jogador ativo dar ")
        return (not NOT_FROM_PLAYERS[card.tipo] or byPlayer) and color or nil
    end

    -- ------------------------------------------------------------------------
    -- MORTE DE JOGADOR
    -- ------------------------------------------------------------------------
    -- Antes da pena: Facada nas Costas
    function Duel.onPlayerKilled(dead, killerColor)
        FS4.CombatPassives.onPlayerKilled(dead, killerColor)
        if not killerColor or not FS4.CardEngine.hasBoardGuid(killerColor, BACKSTABBER) then return end
        FS4.TableAPI.drawLootToPlayer(killerColor, 1)
        say("LOOT", FS4.CardsDB[BACKSTABBER].nome .. ": +1 Loot para " .. label(killerColor), "Matou " .. label(dead) .. ".", killerColor)
    end

    -- Quem recebe o item que dead destruiria pela pena de morte (nil = destroi normalmente)
    function Duel.getItemReceiver(dead)
        local d = D()
        local active = d.activeColor
        if not FS4.Config.isValidPlayerColor(active) or dead == active then return nil end
        if d.bloodlustTargets[dead] then return active, FS4.CardsDB[BLOODLUST].nome end
        local rule, name = FS4.Rooms.getActiveRule()
        if rule and rule.battleRoyaleRoll and d.playersAttackedThisTurn[dead] then return active, name end
        return nil
    end

    -- Mega Satan, no fim do turno e antes da cura: o jogador da vez e o unico vivo?
    function Duel.isLastAlive(color)
        return #(D().activePlayers or {}) >= 2 and Duel.isAlive(color) and not aliveOthers(color)[1]
    end

    -- ------------------------------------------------------------------------
    -- A cada segundo e no fim do turno
    -- ------------------------------------------------------------------------
    function Duel.sync()
        local d = D()
        if not d.started then return end
        FS4.TableAPI.withScanCache(function()
            trackSources()
            Duel.getOwed()
            local pick = d.bloodlustPicks[1]
            if pick and (not Duel.isAlive(pick.color) or not aliveOthers(pick.color)[1]) then d.bloodlustPicks = {} end
            FS4.Combat.endIfPlayerGone()
            for _, color in ipairs(FS4.Config.COLORS) do
                FS4.CardEngine.dropWindows(color, function(entry)
                    return isAttackWindow(entry) and (entry.effect.turn ~= d.turnNumber or not Duel.canDeclare(color))
                end)
            end
            if FS4.HUD and FS4.HUD.refreshAttackPlayer then FS4.HUD.refreshAttackPlayer() end
        end)
    end

    function Duel.onTurnEnding()
        D().bloodlustPicks, D().mustAttackPlayers = {}, {}
    end

    FS4.PlayerFights = Duel
end
