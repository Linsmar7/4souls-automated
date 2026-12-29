-- ============================================================================
-- 01b_common.lua — Ajudantes pequenos que todos os modulos usam: avisar, nomear, listar jogadores, copiar tabela.
-- Cada modulo pega so o que usa: local say, label = FS4.Common.say, FS4.Common.label
-- ============================================================================

FS4 = FS4 or {}

do
    local Common = {}

    -- ------------------------------------------------------------------------
    -- AVISOS E NOMES
    -- ------------------------------------------------------------------------
    -- Aviso para todos: o que aconteceu e por que
    function Common.say(category, title, reason, color)
        FS4.Notifier.notify({ category = category, title = title, reason = "Motivo: " .. reason, color = color })
    end

    -- "Azul (Nome do jogador)"
    function Common.label(color) return FS4.Config.getPlayerLabel(color) end
    function Common.colorName(color) return FS4.Config.getColorName(color) end

    -- "Bateria — Escolha Item" vira "Bateria"
    function Common.plain(name) return (tostring(name):gsub(" — .*$", "")) end

    -- Nome da carta no cadastro
    function Common.catalogName(guid) return FS4.CardsDB[guid].nome end

    function Common.nameOf(card, fallback) return FS4.TableAPI.getCardDisplayName(card, fallback or "Carta") end

    -- So quem clicou ve. title pode ser o nome de uma janela
    function Common.warn(color, title, text) FS4.Notifier.warnPlayer(color, Common.plain(title), text) end

    -- "+2" ou "-1"
    function Common.signed(n) return (n > 0 and "+" or "") .. n end

    -- Motivo de um efeito do cadastro: "Efeito automatico de X (texto do efeito)."
    function Common.autoReason(effect, cardName) return "Efeito automatico de " .. cardName .. " (" .. tostring(effect.desc or "") .. ")." end

    -- ------------------------------------------------------------------------
    -- ESTADO E CARTAS
    -- ------------------------------------------------------------------------
    function Common.data() return FS4.State.data end
    function Common.valid(obj) return FS4.TableAPI.isValid(obj) end

    -- A carta com este guid, ou nil se ela nao existe na mesa (dentro de um monte tambem nao)
    function Common.cardOf(guid)
        local card = guid and getObjectFromGUID(guid) or nil
        return FS4.TableAPI.isValid(card) and card or nil
    end

    -- Copia rasa: para mudar um efeito sem mexer no cadastro
    function Common.copyOf(t)
        local copy = {}
        for k, v in pairs(t) do copy[k] = v end
        return copy
    end

    -- Soma n ao valor de key em State.data[name] (bonus do turno por jogador ou por monstro). Devolve o total
    function Common.addTo(name, key, n)
        local d = FS4.State.data
        d[name] = d[name] or {}
        d[name][key] = (tonumber(d[name][key]) or 0) + n
        return d[name][key]
    end

    -- ------------------------------------------------------------------------
    -- JOGADORES
    -- ------------------------------------------------------------------------
    -- Quem esta na partida; antes de comecar, quem esta sentado
    function Common.players()
        local active = FS4.State.data.activePlayers or {}
        return #active > 0 and active or FS4.TableAPI.getSeatedColors()
    end

    -- Quem esta na partida; antes de comecar, todas as cores da mesa
    function Common.playersOrColors()
        local active = FS4.State.data.activePlayers or {}
        return #active > 0 and active or FS4.Config.COLORS
    end

    -- Na ordem do turno, a partir de from (sem from: de quem esta na vez)
    function Common.everyone(from) return FS4.GroupFights.turnOrderFrom(from or FS4.State.data.activeColor) end
    -- Os outros, na ordem do turno, a partir do vizinho da esquerda
    function Common.others(color) return FS4.Combat.playersAfter(color) end
    function Common.isAlive(color) return FS4.TableAPI.getLife(color) > 0 end

    function Common.livingOthers(color)
        local list = {}
        for _, c in ipairs(Common.others(color)) do if Common.isAlive(c) then table.insert(list, c) end end
        return list
    end

    -- O jogador tem esta carta na mesa (ou uma copia dela)? O 2o retorno e a carta (CardEngine.scanPlayerBoard)
    function Common.has(color, guid)
        if not FS4.CardEngine.isAround(guid) then return false end -- fora da mesa: evita varrer tudo
        return FS4.CardEngine.hasBoardGuid(color, guid)
    end

    -- Janela de escolha: options = efeitos, cada um com o label do botao
    function Common.modal(color, title, options) return FS4.CardEngine.openChoiceModal(color, title, options) end
    -- Opcao de nao fazer nada; fechar a janela no X vale como ela
    function Common.decline(text) return { label = text or "Nao fazer nada", kind = "nothing", onClose = true } end

    FS4.Common = Common
end
