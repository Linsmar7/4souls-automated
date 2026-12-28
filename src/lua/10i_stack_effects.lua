-- ============================================================================
-- 10i_stack_effects.lua — Efeitos que mexem no que esta esperando na Pilha: rolagens e habilidades
-- ============================================================================

FS4 = FS4 or {}

do
    local CardEngine = FS4.CardEngine
    local KINDS = CardEngine.KINDS
    local amountOf = CardEngine.amountOf
    local Common = FS4.Common
    local say, label, signed = Common.say, Common.label, Common.signed

    -- Biblia Satanica: soma ou tira 1 de uma rolagem
    KINDS.magicMarker = function(_, color, cardName)
        return CardEngine.openChoiceModal(color, cardName .. " — Modificar Numero (1-6)", {
            { label = "+1 no numero da carta/rolagem", kind = "magicMarkerApply", amount = 1 },
            { label = "-1 no numero da carta/rolagem", kind = "magicMarkerApply", amount = -1 }
        })
    end

    KINDS.magicMarkerApply = function(effect, color, cardName)
        local delta, roll = amountOf(effect), FS4.Stack.findRoll()
        if roll then
            FS4.Stack.modifyTopRoll(delta, color, roll)
        else
            say("PILHA", cardName .. ": " .. signed(delta) .. " no numero de texto da carta alvo (1-6)",
                label(color) .. " aplicou " .. signed(delta) .. " em um numero do texto de efeito (min 1, max 6).", color)
        end
        return true
    end
end
