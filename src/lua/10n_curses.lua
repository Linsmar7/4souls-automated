-- ============================================================================
-- 10n_curses.lua — Maldicoes: destruir uma que esta com um jogador
-- ============================================================================

FS4 = FS4 or {}

do
    local CardEngine = FS4.CardEngine
    local KINDS = CardEngine.KINDS
    local Common = FS4.Common
    local say = Common.say

    -- Maldicoes em jogo, com o dono. Os espacos delas (15 e 16) vem primeiro; sem lugar neles, a carta fica entre os itens
    local CURSE_SPOTS = { 15, 16, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14 }
    local function cursesInPlay()
        local list, seen = {}, {}
        for _, color in ipairs(Common.playersOrColors()) do
            for _, spot in ipairs(CURSE_SPOTS) do
                local card = FS4.TableAPI.cardAtSpot(color, spot)
                local guid = card and card.getGUID()
                if card and not seen[guid] then
                    seen[guid] = true
                    local name = Common.nameOf(card, "")
                    if FS4.Combat.isCurse(guid, name, card) then table.insert(list, { guid = guid, name = name, owner = color }) end
                end
            end
        end
        return list
    end

    KINDS.destroyCurse = function(_, color, cardName)
        local curses, opts = cursesInPlay(), {}
        if not curses[1] then
            say("LOOT", cardName .. ": nenhuma maldicao em jogo", "Nenhuma carta de Maldicao encontrada na mesa dos jogadores.", color)
            return true
        end
        if #curses == 1 then return KINDS.destroyCurseGuid({ targetGuid = curses[1].guid }, color, cardName) end
        for _, curse in ipairs(curses) do
            table.insert(opts, { label = curse.name .. " (" .. Common.colorName(curse.owner) .. ")", kind = "destroyCurseGuid", targetGuid = curse.guid })
        end
        return CardEngine.openChoiceModal(color, cardName .. " — Destruir Maldicao", opts)
    end

    KINDS.destroyCurseGuid = function(effect, color, cardName)
        local card = Common.cardOf(effect.targetGuid)
        if card then
            local name = Common.nameOf(card, "Maldicao")
            FS4.TableAPI.discardCard(card, "MONSTER", false)
            say("TRIGGER", cardName .. ": destruiu maldicao " .. name .. "!", "Maldicao enviada ao Descarte de Monstros por " .. cardName .. ".", color)
        end
        return true
    end
end
