-- ============================================================================
-- 10j_treasure_passives.lua — Tesouros pagos e passivos conferidos carta por carta (etapa 8c)
-- Chamado pelos ganchos de 04 (Loja), 05 (turno), 09 (luta e morte), 10 e 10c. Cada janela confere a mesa
-- de novo ao ser respondida.
-- ============================================================================

FS4 = FS4 or {}

do
    local Treasures = FS4.Treasures
    local CardEngine = FS4.CardEngine
    local KINDS = CardEngine.KINDS
    local DEFS = FS4.CustomCards.DEFS

    local function D() return FS4.State.data end
    local function label(c) return FS4.Config.getPlayerLabel(c) end
    local function colorName(c) return FS4.Config.getColorName(c) end
    local function valid(o) return FS4.TableAPI.isValid(o) end
    local function plain(name) return (tostring(name):gsub(" — .*$", "")) end
    local function has(color, guid)
        if not CardEngine.isAround(guid) then return false end
        return CardEngine.hasBoardGuid(color, guid)
    end
    local function modal(color, title, opts) return CardEngine.openChoiceModal(color, title, opts) end
    local function say(category, title, reason, color)
        FS4.Notifier.notify({ category = category, title = title, reason = "Motivo: " .. reason, color = color })
    end
    local function others(color) return FS4.Combat.playersAfter(color) end
    local itemsOf = Treasures.itemsOf
    local function findItem(color, guid)
        for _, it in ipairs(itemsOf(color)) do if it.guid == guid then return it end end
        return nil
    end

    -- ------------------------------------------------------------------------
    -- ITENS PAGOS
    -- ------------------------------------------------------------------------
    DEFS["31526c"].paid[1].effect = { kind = "forceDiscardLoot", target = "choosePlayer", amount = 2, mustChoose = true } -- Athame: um jogador

    -- Bateria de Carro: ate 3 outros itens em jogo
    Treasures.onActivate("07e928", function(ctx)
        KINDS.rechargeItems({ except = ctx.guid, optional = true, amount = 3 }, ctx.ownerColor, ctx.name)
    end)

    -- "Roube um item nao eterno de um jogador" (Contrato de Baixo, Pague para Jogar). Roubar nao e ganhar
    local function stealable(color)
        local list = {}
        for _, c in ipairs(others(color)) do
            for _, it in ipairs(itemsOf(c)) do table.insert(list, { guid = it.guid, name = it.name, owner = c }) end
        end
        return list
    end
    KINDS.stealPlayerItem = function(_, color, cardName)
        local opts = {}
        for _, it in ipairs(stealable(color)) do
            table.insert(opts, { label = "Roubar: " .. it.name .. " (" .. colorName(it.owner) .. ")", kind = "stealPlayerItemPick", targetGuid = it.guid, victimColor = it.owner, mustChoose = true })
        end
        if not opts[1] then
            say("TRIGGER", plain(cardName) .. ": nao ha item para roubar", "Nenhum outro jogador tem item nao eterno.", color)
            return true
        end
        return modal(color, plain(cardName) .. " — Roubar qual item?", opts)
    end
    KINDS.stealPlayerItemPick = function(effect, color, cardName)
        local it = findItem(effect.victimColor, effect.targetGuid)
        if not it then return KINDS.stealPlayerItem({}, color, cardName) end
        CardEngine.receivedNotGained(effect.targetGuid, color)
        return CardEngine.executeEffect({ kind = "transferCardGuidToPlayer", targetGuid = effect.targetGuid, destColor = color }, color, it.name)
    end
    local function refuseSteal(ctx) return not stealable(ctx.ownerColor)[1] and "Nenhum outro jogador tem item nao eterno para roubar." or nil end

    DEFS["990df1"].paid[1].handler = function(ctx) KINDS.stealPlayerItem({}, ctx.ownerColor, ctx.name) end -- Pague para Jogar
    DEFS["990df1"].paid[1].refuse = refuseSteal

    -- Contrato de Baixo: o custo sao DOIS itens seus
    DEFS["c90829"].paid[1].effect = nil
    DEFS["c90829"].paid[1].oneAtATime = true
    DEFS["c90829"].paid[1].refuse = function(ctx)
        if #itemsOf(ctx.ownerColor) < 2 then return "Voce precisa ter 2 itens que possam ser destruidos." end
        return refuseSteal(ctx)
    end
    DEFS["c90829"].paid[1].handler = function(ctx) KINDS.contractPick({ left = 2 }, ctx.ownerColor, ctx.name) end
    KINDS.contractPick = function(effect, color, cardName)
        local opts = {}
        for _, it in ipairs(itemsOf(color)) do
            if it.guid ~= effect.first then
                -- Antes de destruir o primeiro ainda da para desistir
                table.insert(opts, { label = "Destruir: " .. it.name, kind = "contractDestroy", targetGuid = it.guid, left = effect.left, first = effect.first, mustChoose = effect.left < 2 })
            end
        end
        if #opts < effect.left then
            FS4.Notifier.warnPlayer(color, plain(cardName), "Faltam itens para destruir: nada foi roubado.")
            return true
        end
        return modal(color, plain(cardName) .. " — Destruir 2 itens seus (falta" .. (effect.left > 1 and "m " or " ") .. effect.left .. ")", opts)
    end
    KINDS.contractDestroy = function(effect, color, cardName)
        local it = findItem(color, effect.targetGuid)
        if not it then return KINDS.contractPick(effect, color, cardName) end
        if CardEngine.tryInterceptDestroy(it.guid, color, it.name) then -- nao foi destruido: nao conta como pago
            return KINDS.contractPick({ left = effect.left, first = effect.first }, color, cardName)
        end
        FS4.TableAPI.discardCard(getObjectFromGUID(it.guid), "TREASURE", false)
        CardEngine.onCardDestroyed(it.guid, color, it.name)
        say("TRIGGER", plain(cardName) .. ": " .. label(color) .. " destruiu " .. it.name, "Custo de " .. plain(cardName) .. ".", color)
        if effect.left > 1 then return KINDS.contractPick({ left = effect.left - 1, first = it.guid }, color, cardName) end
        return KINDS.stealPlayerItem({}, color, cardName)
    end

    -- Maquina de Doacao: entregar outro item nao eterno seu e o custo dos 8c
    local function donations(color, machine)
        local list = {}
        for _, it in ipairs(itemsOf(color)) do if it.guid ~= machine then table.insert(list, it) end end
        return list
    end
    DEFS["b740cd"].paid[1].effect = nil
    DEFS["b740cd"].paid[1].refuse = function(ctx) return not donations(ctx.ownerColor, ctx.guid)[1] and "Voce nao tem outro item nao eterno para dar." or nil end
    DEFS["b740cd"].paid[1].handler = function(ctx) KINDS.donatePick({ cardGuid = ctx.guid }, ctx.ownerColor, ctx.name) end
    KINDS.donatePick = function(effect, color, cardName)
        local opts = {}
        for _, it in ipairs(donations(color, effect.cardGuid)) do table.insert(opts, { label = "Dar: " .. it.name, kind = "donateTo", targetGuid = it.guid, cardGuid = effect.cardGuid }) end
        if not opts[1] then return true end
        return modal(color, plain(cardName) .. " — Dar qual item?", opts)
    end
    KINDS.donateTo = function(effect, color, cardName)
        local opts = {}
        for _, c in ipairs(others(color)) do table.insert(opts, { label = "Dar para " .. colorName(c), kind = "donateDone", targetGuid = effect.targetGuid, cardGuid = effect.cardGuid, destColor = c }) end
        if #opts == 1 then return KINDS.donateDone(opts[1], color, cardName) end
        return modal(color, plain(cardName) .. " — Dar a quem?", opts)
    end
    KINDS.donateDone = function(effect, color, cardName)
        local it = findItem(color, effect.targetGuid)
        if not it then return KINDS.donatePick(effect, color, cardName) end
        CardEngine.receivedNotGained(it.guid, effect.destColor)
        CardEngine.executeEffect({ kind = "transferCardGuidToPlayer", targetGuid = it.guid, destColor = effect.destColor }, color, it.name)
        return CardEngine.executeEffect({ kind = "gainCoins", amount = 8 }, color, plain(cardName))
    end

    -- O Pote: um jogador ou um monstro
    DEFS["fbc3d2"].paid[1].effect = { kind = "preventDamage", target = "chooseMonsterOrPlayer", amount = 1, mustChoose = true }
    function Treasures.shieldMonster(guid, amount, name, color, cardName)
        local shield = D().treasureTurn.monsterShield
        shield[guid] = (shield[guid] or 0) + amount
        say("TRIGGER", plain(cardName) .. ": previne " .. amount .. " de dano em " .. name, "O proximo dano que ele sofreria neste turno.", color)
    end
    -- Combat: quanto do dano em um monstro sobra depois do escudo
    function Treasures.monsterDamage(guid, amount, name)
        local shield = D().treasureTurn.monsterShield
        local blocked = math.min(shield[guid or ""] or 0, amount)
        if blocked <= 0 then return amount end
        shield[guid] = shield[guid] - blocked
        say("TRIGGER", "O Pote preveniu " .. blocked .. " de dano em " .. tostring(name), "Era o proximo dano neste turno.", D().activeColor)
        return amount - blocked
    end

    -- Terra Sagrada: a carta de cima do descarte (o monte do descarte fica com a face para cima)
    DEFS["be894c"].paid[1].refuse = function() return not valid(FS4.TableAPI.getDiscardObject("LOOT")) and "O descarte de loot esta vazio." or nil end
    DEFS["be894c"].paid[1].handler = function(ctx)
        FS4.ItemAsks.takeTopDiscard(ctx.ownerColor)
        say("LOOT", ctx.name .. ": " .. label(ctx.ownerColor) .. " pegou o topo do descarte de loot", "Removeu 3 pontos.", ctx.ownerColor)
    end

    -- Moeda Trapaceira: itens "$" custam 1c a menos para ativar. Salas nao sao itens
    function Treasures.activationCost(color, cost, isItemCard)
        return math.max(0, cost - (isItemCard and has(color, "fbd4db") and 1 or 0))
    end
end
