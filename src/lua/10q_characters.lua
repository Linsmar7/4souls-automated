-- ============================================================================
-- 10q_characters.lua — Personagens com regra propria: Anima Sola, O Enigma, Cain, e trocar de personagem
-- ============================================================================

FS4 = FS4 or {}

do
    local Characters = {}
    local CardEngine = FS4.CardEngine
    local KINDS = CardEngine.KINDS
    local Common = FS4.Common
    local D, say, label, plain, warn, valid, modal = Common.data, Common.say, Common.label, Common.plain, Common.warn, Common.valid, Common.modal
    local TableAPI = FS4.TableAPI

    local ANIMA, ENIGMA, CAIN = "3dcef8", "b9fe1b", "6e60b6"
    local function flip(card)
        local rot = card.getRotation()
        local toBack = not TableAPI.isFlipped(card)
        card.setRotationSmooth({ 0, rot.y, toBack and 180 or 0 }, false, false)
        Wait.time(function() if valid(card) then FS4.CardButtons.refreshCard(card, nil) FS4.HUD.refreshAll() end end, 0.8)
        return toBack
    end

    -- ------------------------------------------------------------------------
    -- ANIMA SOLA: a frente vira; o verso (O Renascido) pode ser atacado
    -- ------------------------------------------------------------------------
    local REBORN = { nome = "O Renascido (Anima Sola)", vida = 2, rolagem = 3, ataque = 2, loots = 2 }
    function Characters.isReborn(guid)
        if guid ~= ANIMA then return false end
        local card = getObjectFromGUID(guid)
        return valid(card) and TableAPI.isFlipped(card)
    end
    function Characters.getAttackStats(guid) return Characters.isReborn(guid) and REBORN or nil end
    local function flipAnima(color)
        if flip(getObjectFromGUID(ANIMA)) then
            say("TRIGGER", "Anima Sola virou: O Renascido", "Agora pode ser atacado (clique direito): vida 2, dado 3+, ataque 2, recompensa 2 loot.", color)
        else
            TableAPI.drawLootToPlayer(color, 1)
            say("LOOT", "Anima Sola voltou: +1 Loot (" .. label(color) .. ")", "Este lado foi virado para cima.", color)
        end
    end
    KINDS.animaSola = function(effect, color, cardName)
        if effect.cardGuid ~= ANIMA then
            say("TRIGGER", cardName .. " nao vira", "Esta copia nao tem verso de O Renascido.", color)
            return true
        end
        flipAnima(color)
        return true
    end
    -- Item atacado chegou a 0 de vida (Combat). true = ja foi resolvido aqui
    function Characters.onDefeated(fight, owner)
        if not Characters.isReborn(fight.itemGuid) then return false end
        local d = D()
        d.itemDamage[fight.itemGuid] = nil
        TableAPI.drawLootToPlayer(fight.attackerColor, REBORN.loots)
        d.attacksRemaining = (d.attacksRemaining or 0) + 1
        say("MORTE", "O Renascido foi derrotado!", label(fight.attackerColor) .. " ganha 2 loot e pode atacar mais uma vez neste turno.", fight.attackerColor)
        flipAnima(owner)
        FS4.HUD.refreshAll()
        return true
    end

    -- ------------------------------------------------------------------------
    -- VIRE: ao morrer, vira o personagem (so O Enigma tem verso)
    -- ------------------------------------------------------------------------
    KINDS.vireDeath = function(_, color, cardName)
        local char = TableAPI.characterOf(color)
        if char and char.getGUID() == ENIGMA then
            local toBack = flip(char)
            say("TRIGGER", cardName .. ": " .. label(color) .. " virou o personagem", toBack and "AMGINE O: vida 1, ataque 2." or "O Enigma: vida 2, ataque 1.", color)
            Wait.time(function() FS4.MaxLife.syncLifeBonus() FS4.Combat.refreshAttackCounters() end, 0.8)
        else
            say("TRIGGER", cardName .. ": o personagem nao tem verso", "Carta sem verso nao vira (livro de regras). O resto do efeito acontece.", color)
        end
        KINDS.discardHandAndDraw({ amount = 3 }, color, cardName)
        -- A pena de morte vem depois: escolhe entre as cartas novas
        Wait.time(function() FS4.Combat.refreshDeathLoots(color) end, 1.6)
        return true
    end

    -- ------------------------------------------------------------------------
    -- CAIN
    -- ------------------------------------------------------------------------
    -- "Quando o jogo comecar, voce vai primeiro": a ordem da mesa e a mesma, comecando por Cain
    function Characters.startingOrder(seated)
        for i, c in ipairs(seated) do
            local char = TableAPI.characterOf(c)
            if char and char.getGUID() == CAIN then
                local order = {}
                for k = 0, #seated - 1 do table.insert(order, seated[(i - 1 + k) % #seated + 1]) end
                return order
            end
        end
        return seated
    end

    -- ------------------------------------------------------------------------
    -- CONTROLE REMOTO: troca de personagem e de item inicial
    -- ------------------------------------------------------------------------
    KINDS.clickerAsk = function(_, color, cardName)
        local opts, pool = {}, FS4.CharDraft.getAvailable(color)
        table.sort(pool, function(a, b) return tostring(a.nome) < tostring(b.nome) end)
        for _, c in ipairs(pool) do table.insert(opts, { label = c.nome .. " (" .. tostring(c.item) .. ")", kind = "clickerPick", targetGuid = c.guid, mustChoose = true }) end
        if not opts[1] then warn(color, cardName, "Nao ha personagem fora de jogo.") return true end
        return modal(color, plain(cardName) .. " — Virar qual personagem?", opts)
    end
    KINDS.clickerPick = function(effect, color, cardName)
        if not FS4.CharDraft.swapCharacter(color, effect.targetGuid) then return KINDS.clickerAsk({}, color, cardName) end
        return true
    end

    FS4.Characters = Characters
end
