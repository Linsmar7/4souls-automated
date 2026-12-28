-- ============================================================================
-- 10o_soul_effects.lua — Dar, roubar e destruir almas
-- ============================================================================

FS4 = FS4 or {}

do
    local SoulEffects = {}
    local CardEngine = FS4.CardEngine
    local KINDS = CardEngine.KINDS
    local Common = FS4.Common
    local D, say, label, colorName, plain, nameOf, valid, players, everyone = Common.data, Common.say, Common.label, Common.colorName, Common.plain, Common.nameOf, Common.valid, Common.players, Common.everyone
    local modal, catalogName = Common.modal, Common.catalogName
    local TableAPI = FS4.TableAPI
    local PlayerCards = FS4.PlayerCards

    -- Almas do jogador, inclusive as que ficaram empilhadas no ultimo espaco
    function SoulEffects.soulsOf(color)
        local list = {}
        for idx = 17, 20 do
            local pt = PONTOS[color][idx]
            local obj = TableAPI.getTopCardAt({ x = pt[1], y = pt[2], z = pt[3] }, 1.2)
            if valid(obj) then
                if obj.tag == "Deck" then
                    for _, info in ipairs(obj.getObjects()) do
                        table.insert(list, { guid = info.guid, name = FS4.CardsDB[info.guid] and catalogName(info.guid) or info.name, pile = obj })
                    end
                else
                    table.insert(list, { guid = obj.getGUID(), name = nameOf(obj, "Alma"), card = obj })
                end
            end
        end
        return list
    end

    -- Tira a alma da mesa, mesmo que ela esteja no meio de um monte, e entrega a carta a use
    local function takeSoul(soul, use)
        if soul.card then return use(soul.card) end
        local p = soul.pile.getPosition()
        soul.pile.takeObject({ guid = soul.guid, position = { p.x, p.y + 2, p.z }, smooth = false, callback_function = use })
        return true
    end
    function SoulEffects.refuseBlockedSoul(ctx)
        return FS4.BonusSouls.isSoulBlocked(ctx.ownerColor) and label(ctx.ownerColor) .. " nao pode ganhar almas agora." or nil
    end
    -- Escolher um jogador que tenha o que dar ("soul" = alma, "item" = item nao eterno). false = ninguem tem
    function CardEngine.pickVictimWith(what, color, title, effect)
        local victims = {}
        for _, p in ipairs(D().activePlayers or {}) do
            local has = false
            if what == "soul" then
                has = #SoulEffects.soulsOf(p) > 0
            else
                for _, it in ipairs(PlayerCards.destroyable(p)) do if not PlayerCards.isCurse(it.guid, it.name) then has = true end end
            end
            if p ~= color and has then table.insert(victims, p) end
        end
        if #victims == 0 then
            say("TRIGGER", plain(title) .. ": nenhum outro jogador tem " .. (what == "soul" and "alma" or "item para roubar"), "Nada acontece.", color)
            return false
        end
        effect.onlyColors = victims
        return CardEngine.openTargetPicker(color, title, effect, "chooseOtherPlayer")
    end

    -- ------------------------------------------------------------------------
    -- DAR E ROUBAR
    -- ------------------------------------------------------------------------
    -- O Cordeiro: quem da (ownerColor) escolhe qual alma entregar
    KINDS.giveChosenSoul = function(effect, victim, cardName)
        local dest, opts = effect.casterColor, {}
        cardName = plain(cardName)
        for _, soul in ipairs(SoulEffects.soulsOf(victim)) do
            table.insert(opts, { label = "Dar: " .. soul.name, kind = "handOverSoul", targetGuid = soul.guid, destColor = dest, onClose = true })
        end
        if #opts == 0 then return true end
        if #opts == 1 then return CardEngine.executeEffect(opts[1], victim, cardName) end
        return modal(victim, cardName .. " — Dar 1 alma para " .. colorName(dest), opts)
    end
    KINDS.handOverSoul = function(effect, victim, cardName)
        return KINDS.stealSoulGuid({ targetGuid = effect.targetGuid, victimColor = victim }, effect.destColor, cardName)
    end
    -- Monstro Encantado: a carta esperou no descarte (que pode ter voltado para o baralho)
    KINDS.gainDeadSoul = function(effect, winner, cardName)
        cardName = plain(cardName)
        local function award(card) FS4.BonusSouls.awardCard(card, winner, cardName .. ": " .. (effect.reason or "o jogador ativo escolheu quem ganha.")) end
        if TableAPI.withCard(effect.soulGuid, "MONSTER", award) then return true end
        TableAPI.ensureDeckAvailable("MONSTER", function()
            FS4.DeckLook.hold("MONSTER", 1)
            FS4.DeckLook.takeFromDeck("MONSTER", effect.soulGuid, award, function() FS4.DeckLook.hold("MONSTER", -1) end)
        end)
        return true
    end

    -- Pa da Mamae: so e destruida se a alma for mesmo roubada
    KINDS.momsShovel = function(effect, color, cardName)
        if CardEngine.pickVictimWith("soul", color, cardName .. " — Roubar 1 alma de:", { kind = "stealChosenSoul", destroyGuid = effect.cardGuid }) then return true end
        return KINDS.rechargeSelf({ cardGuid = effect.cardGuid }, color, cardName)
    end
    KINDS.stealChosenSoul = function(effect, victim, cardName)
        local thief, opts = effect.casterColor, {}
        for _, soul in ipairs(SoulEffects.soulsOf(victim)) do
            table.insert(opts, { label = "Roubar: " .. soul.name, kind = "stealSoulGuid", targetGuid = soul.guid, victimColor = victim, destroyGuid = effect.destroyGuid, onClose = true })
        end
        if #opts == 0 then
            say("TRIGGER", cardName .. ": " .. label(victim) .. " nao tem alma para roubar", "Nenhuma alma na mesa.", thief)
            return true
        end
        if #opts == 1 then return CardEngine.executeEffect(opts[1], thief, cardName) end
        return modal(thief, cardName .. " — Roubar 1 alma", opts)
    end
    KINDS.stealSoulGuid = function(effect, thief)
        local reason = "Alma recebida de " .. label(effect.victimColor) .. "."
        -- "Se fizer isso, destrua esta carta" (Pa da Mamae): so quando a alma mudou mesmo de dono
        local function take(card)
            if not FS4.BonusSouls.awardCard(card, thief, reason, true) then return false end
            if effect.destroyGuid then
                KINDS.destroyCardGuid({ targetGuid = effect.destroyGuid, itemOwnerColor = thief }, thief, catalogName(effect.destroyGuid))
            end
            return true
        end
        for _, soul in ipairs(SoulEffects.soulsOf(effect.victimColor)) do
            if soul.guid == effect.targetGuid then
                return takeSoul(soul, take)
            end
        end
        return false
    end

    -- ------------------------------------------------------------------------
    -- DESTRUIR
    -- ------------------------------------------------------------------------
    KINDS.judgementDestroySoul = function(_, color, cardName)
        local counts, least, most = {}, 99, 0
        local players = everyone(color)
        for _, c in ipairs(players) do
            counts[c] = TableAPI.countPlayerSouls(c)
            least, most = math.min(least, counts[c]), math.max(most, counts[c])
        end
        local opts = {}
        for _, c in ipairs(players) do
            if counts[c] == most or counts[c] == least then
                local tag = most == least and "empate" or counts[c] == most and "mais almas" or "menos almas"
                table.insert(opts, { label = label(c) .. ": " .. counts[c] .. " (" .. tag .. ")", kind = "destroySoulOfPlayer", targetColor = c, mustChoose = true })
            end
        end
        return modal(color, cardName .. " — Quem destroi 1 alma?", opts)
    end
    -- Quem perde escolhe qual das suas almas
    KINDS.destroySoulOfPlayer = function(effect, color, cardName)
        cardName = plain(cardName)
        local owner, opts = effect.targetColor or color, {}
        for _, soul in ipairs(SoulEffects.soulsOf(owner)) do
            table.insert(opts, { label = "Destruir: " .. tostring(soul.name), kind = "destroySoulGuid", targetGuid = soul.guid, mustChoose = true })
        end
        if not opts[1] then
            say("LOOT", cardName .. ": " .. label(owner) .. " nao tem alma para destruir", "Nenhuma carta na area de almas.", owner)
            return true
        end
        if #opts == 1 then return KINDS.destroySoulGuid(opts[1], owner, cardName) end
        return modal(owner, cardName .. " — Destruir 1 alma sua", opts)
    end
    KINDS.destroySoulGuid = function(effect, owner, cardName)
        cardName = plain(cardName)
        local function out(card)
            local db = FS4.CardsDB[card.getGUID()]
            say("MORTE", cardName .. ": alma destruida (" .. nameOf(card, "Alma") .. ")", "Escolha de " .. label(owner) .. ".", owner)
            -- Alma bonus so pode ser ganha uma vez por partida: sai de jogo
            if db and db.tipo == "ALMA_BONUS" then TableAPI.putInDeck(card, "SOUL", true)
            else TableAPI.discardCard(card, db and ({ TESOURO = "TREASURE", LOOT = "LOOT", SALA = "ROOM" })[db.tipo] or "MONSTER", false) end
            Wait.time(function() FS4.HUD.refreshScore() end, 0.8)
        end
        for _, soul in ipairs(SoulEffects.soulsOf(owner)) do
            if soul.guid == effect.targetGuid then
                takeSoul(soul, out)
                return true
            end
        end
        return KINDS.destroySoulOfPlayer({ targetColor = owner }, owner, cardName)
    end

    -- Carta do Caos: a alma de qualquer jogador
    KINDS.chaosSoul = function(_, color, cardName)
        local opts = {}
        for _, c in ipairs(everyone(color)) do
            for _, s in ipairs(SoulEffects.soulsOf(c)) do
                table.insert(opts, { label = "Destruir: " .. tostring(s.name) .. " (" .. colorName(c) .. ")", kind = "chaosSoulPick", targetGuid = s.guid, soulOwner = c, mustChoose = true })
            end
        end
        if not opts[1] then return true end
        return modal(color, plain(cardName) .. " — Destruir uma alma", opts)
    end
    KINDS.chaosSoulPick = function(effect, color, cardName)
        for _, s in ipairs(SoulEffects.soulsOf(effect.soulOwner)) do
            if s.guid == effect.targetGuid then return KINDS.destroySoulGuid({ targetGuid = s.guid }, effect.soulOwner, cardName) end
        end
        return KINDS.chaosSoul({}, color, cardName)
    end

    -- Tecla R: todas as do jogador, uma por vez
    function SoulEffects.wipeSouls(color, cardName, tries)
        local soul = SoulEffects.soulsOf(color)[1]
        if not soul or tries <= 0 then return end
        KINDS.destroySoulGuid({ targetGuid = soul.guid }, color, cardName)
        Wait.time(function() SoulEffects.wipeSouls(color, cardName, tries - 1) end, 0.7)
    end

    -- Me Esquecam Agora: cada jogador destroi uma
    KINDS.everyoneDestroysSoul = function(_, _, cardName)
        for _, c in ipairs(players()) do KINDS.destroySoulOfPlayer({ targetColor = c }, c, cardName) end
        return true
    end

    -- ------------------------------------------------------------------------
    -- CARTAS QUE VIRAM ALMA
    -- ------------------------------------------------------------------------
    -- Alma Perdida: a propria carta vira alma. Sem poder ganhar almas, vai para o descarte
    KINDS.lostSoul = function(effect, color, cardName)
        TableAPI.withCard(effect.sourceCardGuid, "LOOT", function(card)
            if not FS4.BonusSouls.awardCard(card, color, cardName .. " entrou em jogo e virou alma.") then TableAPI.discardCard(card, "LOOT", false) end
        end)
        return true
    end
    -- O Bau: a carta ja esta a caminho do descarte
    KINDS.theChestSoul = function(effect, color, cardName)
        return KINDS.becomeSoul({ sourceCardGuid = effect.cardGuid }, color, cardName)
    end

    FS4.SoulEffects = SoulEffects
end
