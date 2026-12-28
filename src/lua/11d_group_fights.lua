-- ============================================================================
-- 11d_group_fights.lua — Cartas em que varios jogadores participam da luta ou da rolagem:
-- O Acoite, Irmas Vis, Ultra Greed, Assombracao Amaldicoada, Sobra de Olho da Mamae,
-- Rivalidade Entre Irmaos e Krampus.
--
-- Tudo o que espera a resposta de alguem fica em State.data (vai no save). As janelas sao so um
-- reflexo disso: Group.sync abre a que falta e fecha a que deixou de valer.
-- ============================================================================

FS4 = FS4 or {}

do
    local Group = {}
    local KINDS = FS4.CardEngine.KINDS
    local LEFTOVER_EYE = "3003de" -- Sobra de Olho da Mamae
    local HAUNT, SPIDER, PHD = "bebd38", "d656ed", "9fdf4b" -- Assombracao Amaldicoada, Aranha Mutante, P.h.d.

    local function D() return FS4.State.data end
    local function label(color) return FS4.Config.getPlayerLabel(color) end
    local function isAlive(color) return FS4.TableAPI.getLife(color) > 0 end
    local function def(guid) return FS4.MonstersExtra.getDef(guid) end

    local function say(category, title, reason, color)
        FS4.Notifier.notify({ category = category, title = title, reason = "Motivo: " .. reason, color = color })
    end

    local function refresh() if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end end

    -- Quem saiu da mesa nao pode responder uma janela
    local function isSeated(color) return Player[color] ~= nil and Player[color].seated == true end

    Group.isSeated = isSeated

    local function nextKey()
        local d = D()
        d.askSeq = (tonumber(d.askSeq) or 0) + 1
        return d.askSeq
    end

    Group.nextKey = nextKey

    -- Jogadores na ordem do turno, comecando por color
    local function turnOrderFrom(color)
        local list = { color }
        for _, c in ipairs(FS4.Combat.playersAfter(color)) do table.insert(list, c) end
        return list
    end

    Group.turnOrderFrom = turnOrderFrom

    local function aliveOthers(color)
        local list = {}
        for _, c in ipairs(FS4.Combat.playersAfter(color)) do if isAlive(c) then table.insert(list, c) end end
        return list
    end

    -- Monstro em jogo (carta visivel e viva) cuja regra passa no teste. Devolve guid e slot
    local function findMonster(test)
        for i = 1, 5 do
            local info = FS4.Combat.getMonsterInfo(i)
            if info and info.ocupado and info.guid and (tonumber(info.vida) or 0) > 0 and test(def(info.guid)) then return info.guid, i end
        end
        return nil
    end

    -- ------------------------------------------------------------------------
    -- JANELAS
    -- ------------------------------------------------------------------------
    local OWNED = { hauntDie = true, scourgeVote = true, redirectAttack = true, sistersHelper = true, bloodlustTarget = true,
        phdAdjust = true, detonatorVote = true, auctionBid = true, divorceGive = true, debtDestroy = true, bargainAnswer = true, glitchCopy = true, classicChooser = true, rollReaction = true }

    -- Tipo e chave da janela, se for uma das daqui
    local function identify(entry)
        if entry.effect then return OWNED[entry.effect.kind] and entry.effect.kind, entry.effect.key end
        local first = entry.choices and entry.choices[1]
        if first and OWNED[first.kind] then return first.kind, first.key end
        return nil
    end

    -- Lista do que esta esperando resposta agora: { color, kind, key, open }
    local function pendingQuestions()
        local d, list = D(), {}
        for _, item in ipairs(d.stack or {}) do
            FS4.Treasures.syncReaction(item)
            if item.react then table.insert(list, FS4.Treasures.getReactionQuestion(item)) end
            if item.dice then
                table.insert(list, { color = item.chooser, kind = "hauntDie", key = item.diceKey, open = function()
                    local opts, seen = {}, {}
                    for _, v in ipairs(item.dice) do
                        if not seen[v] then table.insert(opts, { label = "Usar " .. tostring(v), kind = "hauntDie", key = item.diceKey, value = v, mustChoose = true }) end
                        seen[v] = true
                    end
                    FS4.CardEngine.openChoiceModal(item.chooser, #item.dice .. " dados de " .. FS4.Config.getColorName(item.ownerColor) .. " — Qual vale?", opts)
                end })
            elseif item.classicKey then
                table.insert(list, { color = item.ownerColor, kind = "classicChooser", key = item.classicKey, open = function()
                    FS4.CardEngine.openTargetPicker(item.ownerColor, item.classic.name .. " (" .. table.concat(item.classic.dice, " e ") .. ") — Quem escolhe o dado?",
                        { kind = "classicChooser", key = item.classicKey, onlyColors = FS4.Combat.playersAfter(item.ownerColor), mustChoose = true }, "chooseOtherPlayer")
                end })
            elseif item.adjustKey then
                table.insert(list, { color = item.ownerColor, kind = "phdAdjust", key = item.adjustKey, open = function()
                    FS4.CardEngine.openChoiceModal(item.ownerColor, FS4.CardsDB[PHD].nome .. " — Sua rolagem: " .. FS4.Stack.formatRollValue(item), {
                        { label = "+1", kind = "phdAdjust", key = item.adjustKey, delta = 1 },
                        { label = "-1", kind = "phdAdjust", key = item.adjustKey, delta = -1 },
                        { label = "Deixar como esta", kind = "phdAdjust", key = item.adjustKey, delta = 0, onClose = true }
                    })
                end })
            end
        end
        local vote = d.scourgeVotes[1]
        if vote and vote.waiting[1] then
            local color = vote.waiting[1]
            table.insert(list, { color = color, kind = "scourgeVote", key = vote.key, open = function()
                FS4.CardEngine.openChoiceModal(color, vote.name .. " — Chicote " .. vote.whip .. " x " .. vote.back .. " recuar", {
                    { label = "Chicote: previne o dano, nao ativos sofrem 1", kind = "scourgeVote", key = vote.key, whip = true, mustChoose = true },
                    { label = "Recuar: o dano acontece, ativo ganha 1 loot", kind = "scourgeVote", key = vote.key, whip = false, mustChoose = true }
                })
            end })
        end
        local r = d.attackRedirect
        if r then
            table.insert(list, { color = r.owner, kind = "redirectAttack", key = r.key, open = function()
                local opts = { { label = "Deixar atacar " .. r.name, kind = "redirectAttack", key = r.key, slotId = r.slotId, monsterGuid = r.guid, onClose = true } }
                for _, m in ipairs(Group.attackableMonsters(r.slotId)) do
                    table.insert(opts, { label = "Mudar para " .. m.name, kind = "redirectAttack", key = r.key, slotId = m.slotId, monsterGuid = m.guid })
                end
                FS4.CardEngine.openChoiceModal(r.owner, FS4.CardsDB[LEFTOVER_EYE].nome .. " — " .. FS4.Config.getColorName(r.attacker) .. " ataca", opts)
            end })
        end
        local c = FS4.Combat.getCurrent()
        if c.active and c.needsHelper then
            table.insert(list, { color = c.attackerColor, kind = "sistersHelper", key = c.needsHelper, open = function()
                FS4.CardEngine.openTargetPicker(c.attackerColor, tostring(c.monsterName) .. " — Quem ataca junto?",
                    { kind = "sistersHelper", key = c.needsHelper, onlyColors = aliveOthers(c.attackerColor), mustChoose = true }, "chooseOtherPlayer")
            end })
        end
        local bloodlust = FS4.PlayerFights.getQuestion()
        if bloodlust then table.insert(list, bloodlust) end
        for _, q in ipairs(FS4.ItemAsks.getQuestions()) do table.insert(list, q) end
        return list
    end

    local finishVote

    function Group.sync()
        local d = D()
        -- Um desvio so vale para o ataque que acabou de ser declarado
        local r = d.attackRedirect
        if r and (r.turn ~= d.turnNumber or r.attacker ~= d.activeColor or d.phase == "FIM" or not isAlive(r.attacker)) then d.attackRedirect = nil end
        -- Quem morreu durante a votacao nao vota mais
        local vote = d.scourgeVotes[1]
        if vote then
            for i = #vote.waiting, 1, -1 do if not isAlive(vote.waiting[i]) then table.remove(vote.waiting, i) end end
            if not vote.waiting[1] then finishVote() return Group.sync() end
        end
        local c = FS4.Combat.getCurrent()
        if c.active and c.needsHelper and not aliveOthers(c.attackerColor)[1] then c.needsHelper = nil end

        local questions = pendingQuestions()
        for _, color in ipairs(FS4.Config.COLORS) do
            FS4.CardEngine.dropWindows(color, function(entry)
                local kind, key = identify(entry)
                if not kind then return false end
                for _, q in ipairs(questions) do
                    if q.color == color and q.kind == kind and q.key == key then q.isOpen = true return false end
                end
                return true
            end)
        end
        for _, q in ipairs(questions) do if not q.isOpen then q.open() end end
    end

    -- ------------------------------------------------------------------------
    -- ASSOMBRACAO AMALDICOADA: cada rolagem sao 2 dados, e quem esta a esquerda de quem rolou escolhe
    -- ------------------------------------------------------------------------
    -- Quem escolhe o dado de color (nil = rolagem normal, de 1 dado)
    function Group.getDiceChooser(color)
        if not findMonster(function(rule) return rule.twoDiceRolls end) then return nil end
        return FS4.Combat.playersAfter(color)[1]
    end

    -- ARANHA MUTANTE: a proxima rolagem de qualquer jogador sao 4 dados, e o dono da carta escolhe
    KINDS.mutantSpider = function(_, color, cardName)
        table.insert(D().spiderDice, color)
        say("TRIGGER", cardName .. ": o proximo dado vira 4", label(color) .. " escolhe qual vale, seja de quem for a rolagem.", color)
        return true
    end

    -- P.H.D.: a rolagem e do dono e nao e de ataque?
    local function canAdjust(item)
        if item.rollSource == "COMBATE" or item.rollSource == "MONSTRO" or item.combatSlotId or item.fightRoll == "helper" then return false end
        local c = FS4.Combat.getCurrent()
        if item.rollSource == "JOGADOR" and c.active and c.attackerColor == item.ownerColor then return false end -- dado fisico no meio do ataque
        return FS4.CardEngine.hasBoardGuid(item.ownerColor, PHD)
    end

    -- Com o dado decidido, o dono do P.h.d. pode somar ou tirar 1, uma vez por rolagem
    function Group.offerAdjust(item)
        item.adjustKey = not item.dice and not item.classicKey and canAdjust(item) and nextKey() or nil
        FS4.Treasures.syncReaction(item)
    end

    -- Esta rolagem de carta precisa esperar na Pilha por uma escolha?
    function Group.needsRollChoice(roller)
        return Group.getDiceChooser(roller) ~= nil or D().spiderDice[1] ~= nil or FS4.CardEngine.hasBoardGuid(roller, PHD) == true or FS4.Treasures.mayReact(roller)
    end

    -- Transforma a rolagem em 2 dados (Assombracao) ou 4 (Aranha, que vale no lugar da outra).
    -- O valor provisorio e o 1o; bonus ficam em rollMod e somam depois
    function Group.splitDice(item)
        local spider = item.dice and item.spider or nil -- rerrolou antes da escolha: continuam 4 dados
        item.dice, item.chooser, item.diceKey, item.spider, item.adjustKey = nil, nil, nil, nil, nil
        item.classic, item.classicKey, item.react, item.reactDone = nil, nil, nil, nil
        -- O +1/-1 do P.h.d. era da rolagem antiga
        if item.phdMod then item.rollMod, item.phdMod = item.rollMod - item.phdMod, nil end
        if item.type ~= "ROLAGEM" then return end
        if not spider and D().spiderDice[1] then spider = table.remove(D().spiderDice, 1) end
        local chooser = spider or Group.getDiceChooser(item.ownerColor)
        if chooser then
            local dice, differ = { tonumber(item.rollBase) or math.random(1, 6) }, false
            for i = 2, spider and 4 or 2 do
                dice[i] = math.random(1, 6)
                differ = differ or dice[i] ~= dice[1]
            end
            item.rollBase = dice[1]
            -- Dados iguais: qualquer escolha daria o mesmo
            if differ then item.dice, item.chooser, item.diceKey, item.spider = dice, chooser, nextKey(), spider end
        end
        Group.offerAdjust(item)
    end

    -- ROLAGEM CLASSICA: rola de novo com 2 dados; o dono da rolagem escolhe outro jogador, que escolhe qual vale
    local function letChoose(item, color)
        item.dice, item.chooser, item.diceKey, item.classicKey = item.classic.dice, color, nextKey(), nil
    end

    function Group.classicReroll(item, name)
        FS4.Stack.cancelAutoResolve(true)
        item.dice, item.chooser, item.diceKey, item.spider, item.adjustKey, item.classicKey, item.react, item.reactDone = nil, nil, nil, nil, nil, nil, nil, nil
        if item.phdMod then item.rollMod, item.phdMod = item.rollMod - item.phdMod, nil end
        local dice, others = { math.random(1, 6), math.random(1, 6) }, FS4.Combat.playersAfter(item.ownerColor)
        item.rollBase, item.classic = dice[1], { name = name, dice = dice }
        say("PILHA", name .. ": " .. label(item.ownerColor) .. " rolou " .. dice[1] .. " e " .. dice[2], "Outro jogador, escolhido por " .. label(item.ownerColor) .. ", decide qual vale.", item.ownerColor)
        if dice[1] == dice[2] or not others[1] then item.classic = nil
        elseif #others == 1 then letChoose(item, others[1])
        else item.classicKey = nextKey() end
        Group.offerAdjust(item)
        Group.sync()
        refresh()
    end

    KINDS.classicChooser = function(effect, color)
        for _, item in ipairs(D().stack) do
            if item.classicKey and item.classicKey == effect.key then
                letChoose(item, color)
                Group.sync()
                return true
            end
        end
        return false
    end

    -- Dado que decide morte ou dano na hora (Colar do Guppy, Ankh Quebrado, Bola de Pelo): esses
    -- pontos do jogo nao podem esperar uma janela. O que o DONO escolheria entra sozinho, a favor dele
    function Group.instantRoll(color, isGood)
        local d, dice = D(), { math.random(1, 6) }
        if d.spiderDice[1] == color then
            table.remove(d.spiderDice, 1)
            for i = 2, 4 do dice[i] = math.random(1, 6) end
        end
        local bonus = FS4.Stack.takeRollBonus(color) -- Cancer, Imperatriz
        for i, v in ipairs(dice) do dice[i] = FS4.Treasures.instantValue(math.min(6, math.max(1, v + bonus))) end
        for _, v in ipairs(dice) do if isGood(v) then return v end end
        if isGood(6) and FS4.CardEngine.hasBoardGuid(color, "85ec47") then -- Coracao Sagrado
            for _, v in ipairs(dice) do if v == 1 then return 6 end end
        end
        if FS4.CardEngine.hasBoardGuid(color, PHD) then
            for _, v in ipairs(dice) do
                for _, near in ipairs({ v + 1, v - 1 }) do if near >= 1 and near <= 6 and isGood(near) then return near end end
            end
        end
        return dice[1]
    end

    local function diceSource(item) return item.classic and item.classic.name or FS4.CardsDB[item.spider and SPIDER or HAUNT].nome end

    local function settleDice(item, value, why)
        local source = diceSource(item)
        item.rollBase = value
        item.details = tostring(item.details or "") .. " [" .. source .. ": " .. table.concat(item.dice, " e ") .. " -> " .. tostring(value) .. "]"
        item.dice, item.chooser, item.diceKey, item.spider, item.classic = nil, nil, nil, nil, nil
        Group.offerAdjust(item)
        say("PILHA", source .. ": vale o " .. tostring(value) .. " (" .. FS4.Stack.formatRollValue(item) .. ")", why, item.ownerColor)
    end

    -- A Pilha pode resolver esta rolagem? Se ainda falta escolher o dado, avisa
    function Group.isRollReady(item, clickerColor)
        if item.adjustKey then
            if not isSeated(item.ownerColor) then item.adjustKey = nil Group.sync() return Group.isRollReady(item, clickerColor) end
            FS4.Notifier.warnPlayer(clickerColor, "Esperando o P.h.d.", label(item.ownerColor) .. " pode somar ou tirar 1 desta rolagem.")
            Group.sync()
            return false
        end
        if item.classicKey then
            if not isSeated(item.ownerColor) then
                letChoose(item, FS4.Combat.playersAfter(item.ownerColor)[1])
                return Group.isRollReady(item, clickerColor)
            end
            FS4.Notifier.warnPlayer(clickerColor, "Esperando " .. label(item.ownerColor), "Falta dizer quem escolhe o dado (" .. item.classic.name .. ").")
            Group.sync()
            return false
        end
        if not item.dice then return FS4.Treasures.isReactionDone(item, clickerColor) end
        if not isSeated(item.chooser) then
            settleDice(item, item.dice[1], label(item.chooser) .. " nao esta sentado: vale o primeiro dado.")
            Group.sync()
            return Group.isRollReady(item, clickerColor)
        end
        FS4.Notifier.warnPlayer(clickerColor, "Esperando a escolha do dado", label(item.chooser) .. " escolhe qual dos " .. #item.dice .. " dados vale (" .. diceSource(item) .. ").")
        Group.sync()
        return false
    end

    KINDS.hauntDie = function(effect, color)
        for _, item in ipairs(D().stack) do
            if item.dice and item.diceKey == effect.key then
                settleDice(item, effect.value, label(color) .. (item.classic and " foi quem escolheu." or item.spider and " usou a carta e escolheu." or " esta a esquerda de quem rolou e escolheu."))
                FS4.Stack.startAutoResolve(item)
                return true
            end
        end
        return false
    end

    KINDS.phdAdjust = function(effect, color)
        for _, item in ipairs(D().stack) do
            if item.adjustKey and item.adjustKey == effect.key then
                item.adjustKey = nil
                if effect.delta ~= 0 then
                    item.rollMod, item.phdMod = (tonumber(item.rollMod) or 0) + effect.delta, effect.delta
                    say("PILHA", FS4.CardsDB[PHD].nome .. ": " .. (effect.delta > 0 and "+1" or "-1") .. " -> " .. FS4.Stack.formatRollValue(item), label(color) .. " mudou a propria rolagem.", color)
                end
                Group.sync()
                return true
            end
        end
        return false
    end

    -- ------------------------------------------------------------------------
    -- O ACOITE: "quando isso for sofrer dano", todos votam antes. hit = o dano de Combat.hitMonster
    -- ------------------------------------------------------------------------
    -- true = o dano ficou esperando a votacao
    function Group.askScourge(hit, info, name)
        if not def(info.guid).votesOnDamage or (tonumber(info.vida) or 0) <= 0 then return false end
        local waiting = {}
        for _, c in ipairs(turnOrderFrom(D().activeColor)) do if isAlive(c) then table.insert(waiting, c) end end
        if not waiting[1] then return false end
        table.insert(D().scourgeVotes, { key = nextKey(), hit = hit, guid = info.guid, name = name, waiting = waiting, whip = 0, back = 0 })
        say("MONSTRO", name .. " vai sofrer " .. tostring(hit.amount) .. " de dano: votacao!", "Cada jogador vivo vota entre chicote e recuar, na ordem do turno.", D().activeColor)
        refresh()
        return true
    end

    finishVote = function()
        local vote = table.remove(D().scourgeVotes, 1)
        local active = D().activeColor
        local score = " (chicote " .. vote.whip .. " x " .. vote.back .. " recuar)"
        if vote.whip > vote.back then
            say("MONSTRO", vote.name .. ": chicote" .. score, "O dano foi prevenido e cada jogador nao ativo sofre 1.", active)
            for _, c in ipairs(aliveOthers(active)) do FS4.CardEngine.dealNonCombatDamageToPlayer(c, 1, vote.name) end
        else
            say("MONSTRO", vote.name .. ": recuar" .. score, label(active) .. " ganha 1 loot e o dano acontece.", active)
            FS4.TableAPI.drawLootToPlayer(active, 1)
            FS4.Combat.applyDelayedHit(vote.hit, vote.guid)
        end
        FS4.Combat.continueHelpers()
        refresh()
    end

    KINDS.scourgeVote = function(effect, color)
        local vote = D().scourgeVotes[1]
        if not vote or vote.key ~= effect.key or vote.waiting[1] ~= color then return false end
        table.remove(vote.waiting, 1)
        local side = effect.whip and "whip" or "back"
        vote[side] = vote[side] + 1
        say("MONSTRO", label(color) .. " votou em " .. (effect.whip and "chicote" or "recuar"), "Votacao de " .. vote.name .. ".", color)
        if vote.waiting[1] then vote.key = nextKey() else finishVote() end
        Group.sync()
        return true
    end

    local function dropVotes(test)
        local votes = D().scourgeVotes
        for i = #votes, 1, -1 do if test(votes[i]) then table.remove(votes, i) end end
    end

    -- Fim da luta: o dano que a jogada de ataque ia causar nao existe mais
    function Group.onCombatEnded() dropVotes(function(v) return v.hit.combat ~= nil end) end

    -- Ha votacao em andamento? Quem saiu da mesa perde o voto quando alguem tenta seguir o jogo
    function Group.isVoting(clickerColor)
        local vote = D().scourgeVotes[1]
        if vote and clickerColor then
            while vote.waiting[1] and not isSeated(vote.waiting[1]) do table.remove(vote.waiting, 1) end
            Group.sync()
        end
        return D().scourgeVotes[1] ~= nil
    end

    local function warnVoting(color)
        local vote = D().scourgeVotes[1]
        FS4.Notifier.warnPlayer(color, "Votacao em andamento", "Falta o voto de " .. label(vote.waiting[1]) .. " (" .. vote.name .. ").")
    end

    -- ------------------------------------------------------------------------
    -- IRMAS VIS e ULTRA GREED: quem ataca junto (Combat.addHelper)
    -- ------------------------------------------------------------------------
    local function joinSisters(color)
        local d, c = D(), FS4.Combat.getCurrent()
        c.needsHelper = nil
        FS4.Combat.addHelper(color, c.monsterGuid)
        table.insert(d.deathBonuses, { guid = c.monsterGuid, color = color })
        say("MONSTRO", label(color) .. " ataca junto!", tostring(c.monsterName) .. ": ataca depois de cada jogada do jogador ativo e ganha 1 tesouro se ela morrer neste turno.", color)
    end

    KINDS.sistersHelper = function(effect, color)
        local c = FS4.Combat.getCurrent()
        if not c.active or not c.needsHelper or c.needsHelper ~= effect.key then return false end
        joinSisters(color)
        return true
    end

    -- Ataque declarado contra um monstro que faz outros jogadores atacarem
    function Group.onMonsterAttacked(guid, attackerColor)
        local rule, c = def(guid), FS4.Combat.getCurrent()
        if rule.allPlayersAttack then
            for _, color in ipairs(FS4.Combat.playersAfter(attackerColor)) do FS4.Combat.addHelper(color, guid) end
            say("MONSTRO", tostring(c.monsterName) .. ": todos atacam!", "Depois de cada jogada do jogador ativo, cada outro jogador ataca na ordem do turno. Quem matar ganha as recompensas.", attackerColor)
        elseif rule.picksHelper then
            local others = aliveOthers(attackerColor)
            if #others == 1 then joinSisters(others[1])
            elseif #others > 1 then c.needsHelper = nextKey() end
        end
    end

    -- A jogada de ataque precisa esperar alguem? (ja avisa quem clicou)
    function Group.blocksAttackRoll(clickerColor)
        if Group.isVoting(clickerColor) then warnVoting(clickerColor) return true end
        local c = FS4.Combat.getCurrent()
        if not c.needsHelper then return false end
        Group.sync()
        if not c.needsHelper then return false end
        FS4.Notifier.warnPlayer(clickerColor, "Escolha quem ataca junto", tostring(c.monsterName) .. ": " .. label(c.attackerColor) .. " escolhe outro jogador antes de rolar.")
        return true
    end

    -- ------------------------------------------------------------------------
    -- RIVALIDADE ENTRE IRMAOS
    -- ------------------------------------------------------------------------
    function Group.askRival(ownerColor, cardName)
        local others = FS4.Combat.playersAfter(D().activeColor)
        return FS4.CardEngine.openTargetPicker(ownerColor, cardName .. " — Escolha um jogador nao ativo", { kind = "rivalry", onlyColors = others }, "choosePlayer")
    end

    KINDS.rivalry = function(_, color, cardName)
        local d = D()
        if color == d.activeColor then return false end -- a vez passou com a janela aberta
        table.insert(d.rivals, color)
        say("TRIGGER", label(color) .. " vai atacar junto no proximo ataque", cardName:gsub(" — .*$", "") .. ": ataca depois de cada jogada do jogador ativo e tambem ganha as recompensas se o monstro morrer.", color)
        return true
    end

    -- O jogador ativo declarou um ataque (guid = monstro atacado, nil para item ou Sala)
    function Group.onAttackDeclared(color, guid)
        local d = D()
        if color ~= d.activeColor then return end
        if def(guid).mustBeAttacked then d.forcedMonsterAttacked = true end
        local rivals = d.rivals
        if not rivals[1] then return end
        d.rivals = {}
        if not FS4.Combat.isActive() then return end
        local c = FS4.Combat.getCurrent()
        c.rivals = {}
        for _, rival in ipairs(rivals) do
            if FS4.Combat.addHelper(rival, "398bf0") then table.insert(c.rivals, rival) end
        end
    end

    -- Recompensa escrita no banco como efeito de morte ("role: ganhe Xc"). No Keeper Encantado o dado e de outro jogador
    local REWARD_ROLLS = { rollGainCoins = true, rollGainLoots = true }
    local NOT_A_REWARD = { ["54ac5a"] = true }

    -- O monstro morreu. rivals = escolhidos da Rivalidade neste ataque; winner ja recebeu a dele
    function Group.onMonsterDied(guid, name, winner, rivals, dbEntry)
        dropVotes(function(v) return v.guid == guid end)
        local d, wait = D(), 0
        for _, rival in ipairs(rivals or {}) do
            if rival ~= winner and dbEntry then
                wait = wait + 0.9
                Wait.time(function()
                    FS4.Combat.payRewards(rival, dbEntry.recompensas, name)
                    for _, ef in ipairs(dbEntry.efeitos or {}) do
                        if ef.trigger == "onMonsterDeath" and REWARD_ROLLS[ef.kind] and not NOT_A_REWARD[guid] then FS4.CardEngine.runEffectDef(ef, rival, name) end
                    end
                end, wait)
            end
        end
        for i = #d.deathBonuses, 1, -1 do
            if d.deathBonuses[i].guid == guid then
                local color = table.remove(d.deathBonuses, i).color
                wait = wait + 0.9
                Wait.time(function() FS4.Shop.gainTopDeck(color, "Motivo: " .. name .. " morreu no turno em que " .. label(color) .. " atacou junto.") end, wait)
            end
        end
    end

    -- ------------------------------------------------------------------------
    -- SOBRA DE OLHO DA MAMAE: outro jogador declarou ataque a um monstro; o dono pode mudar o alvo
    -- (o topo do baralho nao e um monstro). Ate a resposta, nada foi gasto.
    -- ------------------------------------------------------------------------
    function Group.attackableMonsters(exceptSlot)
        local list = {}
        for i = 1, 5 do
            local kind, info, name = FS4.Combat.classifyMonsterSlot(i)
            if i ~= exceptSlot and kind == "MONSTRO" and (tonumber(info.vida) or 0) > 0 and FS4.MonstersExtra.canBeAttacked(info.guid) then
                table.insert(list, { slotId = i, guid = info.guid, name = tostring(name) })
            end
        end
        return list
    end

    function Group.offerRedirect(attackerColor, slotId, guid, name)
        local d, owner = D(), nil
        if attackerColor ~= d.activeColor then return false end
        for _, c in ipairs(FS4.Combat.playersAfter(attackerColor)) do
            -- Dono ausente: pergunta uma vez por turno (quem joga sozinho troca de cor para responder)
            if FS4.CardEngine.hasBoardGuid(c, LEFTOVER_EYE) and (isSeated(c) or d.absentOwnerTurn ~= d.turnNumber) then owner = c break end
        end
        if not owner or not Group.attackableMonsters(slotId)[1] then return false end
        d.attackRedirect = { key = nextKey(), attacker = attackerColor, owner = owner, slotId = slotId, guid = guid, name = tostring(name), turn = d.turnNumber }
        say("TRIGGER", label(owner) .. " pode mudar o alvo do ataque", label(attackerColor) .. " declarou ataque em " .. tostring(name) .. " (" .. FS4.CardsDB[LEFTOVER_EYE].nome .. ").", owner)
        refresh()
        return true
    end

    KINDS.redirectAttack = function(effect, color, cardName)
        local d = D()
        local r = d.attackRedirect
        if not r or r.key ~= effect.key then return false end
        d.attackRedirect = nil
        if r.turn ~= d.turnNumber or r.attacker ~= d.activeColor or d.phase == "FIM" or not isAlive(r.attacker) then return false end
        -- O alvo escolhido saiu com a janela aberta: vale o primeiro; se ele tambem saiu, nada foi gasto
        for _, target in ipairs({ { effect.slotId, effect.monsterGuid }, { r.slotId, r.guid } }) do
            for _, m in ipairs(Group.attackableMonsters()) do
                if m.slotId == target[1] and m.guid == target[2] then
                    if m.guid ~= r.guid then
                        say("TRIGGER", label(color) .. " mudou o ataque para " .. m.name, cardName:gsub(" — .*$", "") .. ": " .. label(r.attacker) .. " ia atacar " .. r.name .. ".", color)
                    end
                    return FS4.Combat.startAttack(m.slotId, r.attacker, nil, true)
                end
            end
        end
        FS4.Notifier.warnPlayer(r.attacker, "O alvo saiu", "O monstro saiu antes de o ataque comecar. Escolha outro: nada foi gasto.")
        return true
    end

    -- Ha um ataque declarado esperando o dono da Sobra de Olho?
    function Group.blocksNewAttack(color)
        Group.sync()
        local r = D().attackRedirect
        if not r then return false end
        if not isSeated(r.owner) then
            D().attackRedirect, D().absentOwnerTurn = nil, D().turnNumber
            Group.sync()
            return false
        end
        FS4.Notifier.warnPlayer(color, "Ataque ja declarado", label(r.owner) .. " ainda vai dizer qual monstro sera atacado (" .. FS4.CardsDB[LEFTOVER_EYE].nome .. ").")
        return true
    end

    -- ------------------------------------------------------------------------
    -- KRAMPUS: o jogador ativo deve atacar isso uma vez a cada turno, se possivel
    -- ------------------------------------------------------------------------
    -- MANUAL DO MONSTRO: o monstro escolhido, uma vez
    function Group.getForcedMonster(color)
        local d = D()
        local book, bookName = FS4.Treasures.getBookTarget()
        if d.forcedMonsterAttacked and not book or color ~= d.activeColor or not isAlive(color) then return nil end
        -- Um ataque que so vale contra o baralho ou contra um jogador nao serve
        local free = (tonumber(d.attacksRemaining) or 0) - (tonumber(d.mustAttackDeck) or 0) - #FS4.PlayerFights.getOwed()
        if free <= 0 and not FS4.TreasuresExtra.hasUnlimitedAttacks(color) then return nil end
        if not FS4.Rooms.canPayAttack(color) then return nil end
        if book then return book, bookName end
        local guid = findMonster(function(rule) return rule.mustBeAttacked end)
        return guid, guid and FS4.CardsDB[guid].nome
    end

    -- Recusa declarar outro alvo antes. Entre alvos obrigatorios, o jogador escolhe a ordem
    function Group.owesForcedAttack(color, targetGuid)
        local guid, name = Group.getForcedMonster(color)
        if not guid or targetGuid == guid then return false end
        for _, other in ipairs(D().mustAttackGuids or {}) do if other == targetGuid then return false end end
        if targetGuid and not D().forcedMonsterAttacked and def(targetGuid).mustBeAttacked then return false end
        FS4.Notifier.warnPlayer(color, "Ataque " .. name .. " primeiro", "Voce deve atacar " .. name .. " uma vez neste turno.")
        return true
    end

    -- ------------------------------------------------------------------------
    -- FIM DE TURNO
    -- ------------------------------------------------------------------------
    -- Motivo para a vez nao poder passar ainda, ou nil
    function Group.getPassBlock(color)
        if Group.isVoting(color) then return "A votacao de " .. D().scourgeVotes[1].name .. " ainda nao acabou: falta o voto de " .. label(D().scourgeVotes[1].waiting[1]) .. "." end
        local ask = FS4.ItemAsks.getPassBlock()
        if ask then return ask end
        local pick = FS4.PlayerFights.getPassBlock(color)
        if pick then return pick end
        local r = D().attackRedirect
        if r and r.attacker == color and r.turn == D().turnNumber and isSeated(r.owner) then return "Voce declarou um ataque: espere " .. label(r.owner) .. " dizer qual monstro sera atacado." end
        return nil
    end

    function Group.onTurnEnding()
        D().scourgeVotes, D().attackRedirect, D().rivals = {}, nil, {}
        FS4.PlayerFights.onTurnEnding()
        FS4.ItemAsks.onTurnEnding()
        Group.sync()
    end

    -- ------------------------------------------------------------------------
    -- ROLAGENS DE MONSTRO E EVENTO QUE APLICAM NA HORA (Stack.rollThen): effect.roll e o resultado
    -- ------------------------------------------------------------------------
    KINDS.roll16TopDeck = function(effect)
        FS4.MonstersExtra.onReturnRoll(effect.cardGuid, effect.roll, effect.forColor ~= nil)
        return true
    end

    KINDS.whipperRoll = function(effect, color)
        FS4.MonstersExtra.onWhipperRoll(color, effect.roll)
        return true
    end

    KINDS.beastRoll = function(effect, color)
        local c = FS4.Combat.getCurrent()
        if not c.beastRolls then return false end
        c.beastRolls[color] = effect.roll
        local count = 0
        for _ in pairs(c.beastRolls) do count = count + 1 end
        if count < effect.players then return true end
        local rolls = c.beastRolls
        c.beastRolls = nil
        FS4.MonstersExtra.onBeastRolls(rolls)
        return true
    end

    KINDS.overflowRoll = function(effect, color, cardName)
        if effect.roll > 2 then return true end
        D().skipNextTurn[color] = true
        say("MONSTRO", cardName .. " (" .. tostring(effect.roll) .. "): " .. label(color) .. " pula o proximo turno", "Quem tira 1-2 pula o proximo turno.", color)
        return true
    end

    FS4.GroupFights = Group
end
