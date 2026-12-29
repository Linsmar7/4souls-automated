-- ============================================================================
-- 10q_multi_effect_cards.lua — Cartas que oferecem ou juntam efeitos de varios assuntos
-- ============================================================================

FS4 = FS4 or {}

do
    local CardEngine = FS4.CardEngine
    local KINDS = CardEngine.KINDS
    local Common = FS4.Common
    local say, label, everyone, modal = Common.say, Common.label, Common.everyone, Common.modal
    local nothingToDo = FS4.CustomCards.nothingToDo
    local TableAPI = FS4.TableAPI
    local PlayerCards = FS4.PlayerCards
    local monsters = FS4.MonsterSlots.monsters

    -- A Biblia: so as opcoes que da para cumprir agora
    local BIBLE = { ["Mamãe!"] = true, ["Coração da Mamãe"] = true, ["Coração da Mamãe!"] = true, ["Ele vive!"] = true, ["Ele Vive!"] = true }
    KINDS.bible = function(effect, color, cardName)
        local opts = {}
        if FS4.Curses.anyInPlay() then table.insert(opts, { label = "Destruir uma maldicao", kind = "destroyCurse", mustChoose = true }) end
        if not FS4.CancelEffects.refuseCancelAttack({ ownerColor = color }) then table.insert(opts, { label = "Cancelar seu ataque", kind = "cancelOwnAttack", mustChoose = true }) end
        for _, m in ipairs(monsters()) do
            if BIBLE[m.name] then table.insert(opts, { label = "Matar: " .. m.name, kind = "killMonsterAt", slotId = m.slotId, targetGuid = m.guid, mustChoose = true }) end
        end
        if not opts[1] then return nothingToDo(effect.cardGuid, color, cardName, "Nao ha maldicao, ataque seu, nem Mamae!, Coracao da Mamae! ou Ele vive! em jogo.") end
        return modal(color, cardName .. " — Escolha um", opts)
    end

    -- Caixa de Pandora
    KINDS.pandoraRoll = function(effect, color, cardName)
        local roll = effect.roll
        say("LOJA", cardName .. " rolou " .. roll .. "!", "Caixa de Pandora destruida e resolvida.", color)
        if roll == 3 then return KINDS.killAnyMonster({}, color, cardName) end
        if roll == 6 then return KINDS.becomeSoul({ sourceCardGuid = effect.cardGuid }, color, cardName) end
        local coins = ({ [1] = 1, [2] = 6, [5] = 9 })[roll]
        if coins then TableAPI.changeCoins(color, coins) else TableAPI.drawLootToPlayer(color, 3) end
        return true
    end

    -- Carta do Caos
    KINDS.chaosCard = function(_, color, cardName)
        local opts, souls = {}, false
        if monsters()[1] then table.insert(opts, { label = "Matar um monstro", kind = "killAnyMonster", mustChoose = true }) end
        table.insert(opts, { label = "Matar um jogador", kind = "killPlayer", target = "choosePlayer", mustChoose = true })
        if PlayerCards.inPlay(color)[1] then table.insert(opts, { label = "Destruir um item", kind = "chaosItem", mustChoose = true }) end
        for _, c in ipairs(everyone(color)) do souls = souls or FS4.SoulEffects.soulsOf(c)[1] ~= nil end
        if souls then table.insert(opts, { label = "Destruir uma alma", kind = "chaosSoul", mustChoose = true }) end
        return modal(color, cardName .. " — Escolha um", opts)
    end
    KINDS.chaosMonster = KINDS.killAnyMonster -- nome da opcao em partidas salvas com a janela aberta

    -- Tecla R
    KINDS.rKey = function(_, color, cardName)
        say("SISTEMA", cardName .. ": todas as almas destruidas!", label(color) .. " ativou. Cada jogador descarta a mao e ganha 3 loot.", color)
        for _, c in ipairs(everyone(color)) do
            FS4.SoulEffects.wipeSouls(c, cardName, 12)
            KINDS.discardHandAndDraw({ amount = 3 }, c, cardName)
        end
        return true
    end
end
