-- ============================================================================
-- 10i_roll_reactions.lua — Cartas que reagem a um dado: antes de o resultado valer (item.react, na rolagem da Pilha) e depois.
-- d.treasureKeep = o que dura entre turnos; d.treasureTurn = o que acaba com o turno
-- ============================================================================

FS4 = FS4 or {}

do
    local RollReactions = {}
    local CardEngine = FS4.CardEngine
    local KINDS = CardEngine.KINDS
    local Common = FS4.Common
    local D, say, label, colorName, plain, warn, players, everyone, modal = Common.data, Common.say, Common.label, Common.colorName, Common.plain, Common.warn, Common.players, Common.everyone, Common.modal
    local has, catalogName = Common.has, Common.catalogName
    local nothingToDo = FS4.CustomCards.nothingToDo
    local TableAPI = FS4.TableAPI

    local SACRED_HEART, TELEPATHY, DADS_COIN, LOST_PAGE, FRUIT_CAKE = "85ec47", "1b900e", "d6a951", "f52fb7", "8182f8"

    -- ------------------------------------------------------------------------
    -- ANTES DE O RESULTADO VALER: D6 Eterno, Coracao Sagrado, Telepatia, Moeda Perdida do Pai, Pagina Perdida
    -- ------------------------------------------------------------------------
    KINDS.eternalD6 = function(_, color, cardName)
        D().treasureTurn.eternalD6 = true
        say("TRIGGER", plain(cardName) .. ": 2 e 3 viram 1 ate o fim do turno!", "Vale para as rolagens de todos os jogadores.", color)
        FS4.GroupFights.sync()
        return true
    end
    KINDS.telepathyRoll = function(effect, color)
        D().treasureKeep.telepathy[color] = effect.roll
        say("TRIGGER", "Telepatia para Leigos: guardou d6 = " .. tostring(effect.roll), "Pode alterar sua proxima rolagem neste turno para " .. tostring(effect.roll) .. ".", color)
        return true
    end
    local function valueOf(item) return math.min(6, math.max(1, (tonumber(item.rollBase) or 1) + (tonumber(item.rollMod) or 0))) end
    -- Rolagem feita na hora por uma carta (Stack.rollThen, dado que decide morte)
    function RollReactions.instantValue(value) return D().treasureTurn.eternalD6 and (value == 2 or value == 3) and 1 or value end
    -- Bencao do Isaac: quem rolou 1 ou 6 pode rolar de novo, quantas vezes sair
    local ISAACS_BLESSING = "374660"
    local function rerollsByRoom()
        local rule = FS4.Rooms.getActiveRule()
        return rule ~= nil and rule.rerolls1And6 == true
    end
    -- Alguem pode querer mexer no resultado das rolagens de roller?
    function RollReactions.mayReact(roller)
        if has(roller, SACRED_HEART) or D().treasureKeep.telepathy[roller] or rerollsByRoom() then return true end
        if not CardEngine.isAround(DADS_COIN) and not CardEngine.isAround(LOST_PAGE) then return false end
        for _, c in ipairs(everyone()) do if has(c, DADS_COIN) or has(c, LOST_PAGE) then return true end end
        return false
    end
    -- Quem pode mexer nesta rolagem agora: guid da carta, cor
    local function nextReaction(item, value)
        local done, roller = item.reactDone or {}, item.ownerColor
        local function open(guid, color) return not done[guid .. color] and FS4.GroupFights.isSeated(color) end
        if value == 1 and has(roller, SACRED_HEART) and open(SACRED_HEART, roller) then return SACRED_HEART, roller end
        local told = D().treasureKeep.telepathy[roller]
        if told and told ~= value and open(TELEPATHY, roller) then return TELEPATHY, roller end
        if (value == 1 or value == 6) and rerollsByRoom() and open(ISAACS_BLESSING, roller) then return ISAACS_BLESSING, roller end
        local guid = value == 1 and DADS_COIN or value == 5 and LOST_PAGE or nil
        for _, c in ipairs(guid and CardEngine.isAround(guid) and everyone() or {}) do
            if has(c, guid) and open(guid, c) then return guid, c end
        end
        return nil
    end
    -- Atualiza item.react = { key, guid, color, value }. Chamado a cada conferida das janelas
    function RollReactions.syncReaction(item)
        if item.type ~= "ROLAGEM" or item.rollSource == "MONSTRO" or item.dice or item.classicKey or item.adjustKey then item.react = nil return end
        local value = valueOf(item)
        if RollReactions.instantValue(value) ~= value then
            item.rollBase, item.rollMod, item.phdMod = 1, 0, nil
            item.details = tostring(item.details or "") .. " [D6 Eterno: " .. value .. " -> 1]"
            say("PILHA", "D6 Eterno: o " .. value .. " de " .. label(item.ownerColor) .. " vira 1", "Ate o fim do turno, 2 e 3 viram 1.", item.ownerColor)
            value = 1
        end
        local guid, color = nextReaction(item, value)
        local r = item.react
        if not guid then item.react = nil
        elseif not r or r.guid ~= guid or r.color ~= color or r.value ~= value then item.react = { key = FS4.GroupFights.nextKey(), guid = guid, color = color, value = value } end
    end
    local REACTIONS = {
        [SACRED_HEART] = function() return "Mudar o resultado para 6" end,
        [TELEPATHY] = function(item) return "Mudar o resultado para " .. tostring(D().treasureKeep.telepathy[item.ownerColor]) end,
        [DADS_COIN] = function(item) return colorName(item.ownerColor) .. " rola de novo" end,
        [LOST_PAGE] = function(item) return colorName(item.ownerColor) .. " rola de novo" end,
        [ISAACS_BLESSING] = function() return "Rolar de novo" end
    }
    function RollReactions.getReactionQuestion(item)
        local r = item.react
        return { color = r.color, kind = "rollReaction", key = r.key, open = function()
            modal(r.color, catalogName(r.guid) .. " — " .. colorName(item.ownerColor) .. " rolou " .. r.value, {
                { label = REACTIONS[r.guid](item), kind = "rollReaction", key = r.key, accept = true },
                { label = "Deixar o " .. r.value, kind = "rollReaction", key = r.key, onClose = true }
            })
        end }
    end
    KINDS.rollReaction = function(effect, color)
        for _, item in ipairs(FS4.Stack.getItems()) do
            local r = item.react
            if r and r.key == effect.key and r.color == color then
                item.reactDone = item.reactDone or {}
                item.reactDone[r.guid .. color], item.react = true, nil
                local told = D().treasureKeep.telepathy[item.ownerColor]
                if r.guid == TELEPATHY then D().treasureKeep.telepathy[item.ownerColor] = nil end -- so a proxima rolagem
                if not effect.accept then FS4.GroupFights.sync()
                elseif r.guid == DADS_COIN or r.guid == LOST_PAGE or r.guid == ISAACS_BLESSING then FS4.Stack.rerollTop(color, item)
                else
                    FS4.Stack.setRollResult(item, r.guid == SACRED_HEART and 6 or told)
                    say("PILHA", catalogName(r.guid) .. ": rolagem de " .. label(item.ownerColor) .. " vira " .. FS4.Stack.formatRollValue(item), "Escolha de " .. label(color) .. ".", color)
                end
                FS4.Stack.startAutoResolve(item)
                FS4.HUD.refreshAll()
                return true
            end
        end
        return false
    end
    -- A rolagem pode ser resolvida? Quem saiu da mesa nao trava o jogo
    function RollReactions.isReactionDone(item, clickerColor)
        RollReactions.syncReaction(item)
        if not item.react then return true end
        warn(clickerColor, "Esperando " .. catalogName(item.react.guid), label(item.react.color) .. " pode mudar esta rolagem.")
        FS4.GroupFights.sync()
        return false
    end
    -- A proxima rolagem passou: a Telepatia guardada nao vale para outra. Dados do mesmo numero tambem contam
    function RollReactions.onRollUsed(roller) D().treasureKeep.telepathy[roller] = nil end

    -- ------------------------------------------------------------------------
    -- NUMEROS ESCOLHIDOS ANTES DO DADO: Bola de Cristal, Vela Vermelha
    -- ------------------------------------------------------------------------
    local function anyRollWaiting()
        for _, it in ipairs(FS4.Stack.getItems()) do if it.type == "ROLAGEM" then return true end end
        return false
    end

    -- pick = o que fazer com o numero escolhido
    KINDS.askNumber = function(effect, color, cardName)
        if anyRollWaiting() then return nothingToDo(effect.cardGuid, color, cardName, "So antes de o dado ser lancado: ja ha uma rolagem na Pilha.") end
        local opts = {}
        for n = 1, 6 do table.insert(opts, { label = "Numero " .. n, kind = effect.pick, amount = n, mustChoose = true }) end
        return modal(color, cardName .. " — Escolha um numero", opts)
    end
    KINDS.crystalPick = function(effect, color, cardName)
        table.insert(D().treasureKeep.crystal, { owner = color, n = effect.amount })
        say("TRIGGER", plain(cardName) .. ": " .. label(color) .. " escolheu " .. effect.amount, "Se o proximo dado der esse numero, ganha 3 loot.", color)
        return true
    end
    KINDS.candlePick = function(effect, color, cardName)
        table.insert(D().treasureTurn.candles, { owner = color, n = effect.amount })
        say("TRIGGER", plain(cardName) .. ": " .. label(color) .. " escolheu " .. effect.amount, "Ate o fim do turno, cada dado com esse numero causa 1 de dano a escolha.", color)
        return true
    end
    -- Um dado foi resolvido, de qualquer jogador (Stack.fireRollHooks)
    function RollReactions.onRollResolved(roller, value)
        local d = D()
        local crystal = d.treasureKeep.crystal
        d.treasureKeep.crystal = {}
        for _, c in ipairs(crystal) do
            local hit = c.n == value
            say("LOOT", "Bola de Cristal: " .. (hit and "acertou! +3 loot para " or "errou (") .. label(c.owner) .. (hit and "" or ")"), "Escolheu " .. c.n .. " e o dado deu " .. value .. ".", c.owner)
            if hit then TableAPI.drawLootToPlayer(c.owner, 3) end
        end
        for _, c in ipairs(d.treasureTurn.candles) do
            if c.n == value then CardEngine.openTargetPicker(c.owner, "Vela Vermelha (" .. value .. ") — 1 de dano", { kind = "dealDamage", amount = 1, mustChoose = true }, "chooseMonsterOrPlayer") end
        end
        -- Bolo de Frutas: o mesmo jogador tirou o mesmo numero duas vezes seguidas neste turno
        local last = d.treasureTurn.lastRolls
        if last[roller] == value and CardEngine.isAround(FRUIT_CAKE) then
            for _, c in ipairs(everyone()) do
                local on, e = has(c, FRUIT_CAKE)
                if on and FS4.CardButtons.isCardTapped(e.obj, c) then KINDS.rechargeSelf({ cardGuid = e.realGuid }, c, e.name) end
            end
        end
        last[roller] = value
    end

    -- ------------------------------------------------------------------------
    -- DEPOIS DO RESULTADO
    -- ------------------------------------------------------------------------
    KINDS.saltyLemonade = function(_, color, cardName)
        D().saltyLemonadeActive = color
        say("TRIGGER", cardName .. " ativa ate o fim do turno!", "Cada vez que alguem rolar 1 ou 2 em ataque, todos os monstros sofrem 1 dano.", color)
        return true
    end

    -- Cartas que qualquer jogador pode ter e que olham o numero do dado dos outros
    local function onOtherRolled(owner, roller, value)
        if value == 6 and has(owner, "30c6bb") then KINDS.lookDeck({ amount = 1, look = "discard", public = true }, owner, "Ralador de Queijo") end
        if owner == roller then return end
        if value == 3 and has(owner, "60785a") then KINDS.stealHandLoot({ casterColor = owner }, roller, "Passaro Morto") end
        if value == 4 and has(owner, "9dcc0a") then KINDS.victimGivesLoot({ casterColor = owner }, roller, "Pano de Taro") end
    end

    -- Um dado foi resolvido, de qualquer jogador (Stack.fireRollHooks)
    function RollReactions.onAnyRollResolved(roller, value, isAttack)
        local d = D()
        if d.saltyLemonadeActive and isAttack and (value == 1 or value == 2) then
            local caster = FS4.Config.isValidPlayerColor(d.saltyLemonadeActive) and d.saltyLemonadeActive or roller
            KINDS.damageAllMonsters({ amount = 1 }, caster, "Limonada Salgada")
        end
        for _, c in ipairs(everyone()) do
            if value == 2 and has(c, "37fc48") then KINDS.hourglass({}, c, catalogName("37fc48")) end
            if value == 2 and c ~= roller and has(c, "d95f7b") then KINDS.fingerSwap({ rollerColor = roller }, c, catalogName("d95f7b")) end
        end
        -- Ipecac: "cada vez que voce rolar uma jogada de ataque de 6"
        if isAttack and value == 6 and has(roller, "8a36dc") then
            CardEngine.runEffectDef({ kind = "dealDamage", amount = 1, target = "otherPlayers" }, roller, catalogName("8a36dc"))
        end
        for _, c in ipairs(players()) do onOtherRolled(c, roller, value) end
    end

    FS4.RollReactions = RollReactions
end
