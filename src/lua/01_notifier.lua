-- ============================================================================
-- 01_notifier.lua — Sistema central de notificacoes (banner + chat + historico)
-- Sempre explica O QUE aconteceu e O MOTIVO da automacao.
-- ============================================================================

FS4 = FS4 or {}

do
    local Notifier = {}
    local toastSeq = 0

    local function escapeRichText(text)
        text = tostring(text or "")
        return text
    end

    -- Envia aviso global (banner central + chat + historico)
    -- opts:
    --   category  : "TURNO" | "LOJA" | "LOOT" | "MONSTRO" | "MORTE" | "TRIGGER" | "SISTEMA" | "AVISO"
    --   title     : titulo curto (ex: "INICIO DO TURNO - AZUL")
    --   reason    : explicacao clara (ex: "Recarregou 3 cartas e puxou +1 Loot automatico")
    --   color     : cor do jogador relacionado (opcional)
    --   duration  : segundos do banner (padrao 4.5)
    --   silentChat: true para nao duplicar no chat
    -- Executa fn protegido: um erro em uma carta nao pode interromper o turno/Pilha nem sumir em silencio
    function Notifier.guard(label, fn, ...)
        local ok, res = pcall(fn, ...)
        if not ok then
            pcall(Notifier.notify, {
                category = "AVISO",
                title = "Erro em: " .. tostring(label or "efeito"),
                reason = "Motivo: " .. tostring(res) .. ". O jogo continua; resolva este efeito manualmente."
            })
            return false, nil
        end
        return true, res
    end

    function Notifier.notify(opts)
        if type(opts) ~= "table" then return end

        local cat = opts.category or "SISTEMA"
        local catStyle = FS4.Config.CATEGORY_COLORS[cat] or FS4.Config.CATEGORY_COLORS.SISTEMA
        local accentHex = opts.accentHex or catStyle.hex
        local title = escapeRichText(opts.title or "Four Souls")
        local reason = escapeRichText(opts.reason or "")
        local duration = tonumber(opts.duration) or FS4.Config.TOAST_DURATION

        -- 1. Registrar no historico do Estado
        if FS4.State and FS4.State.addLogEntry then
            FS4.State.addLogEntry({
                turn = FS4.State.data.turnNumber or 0,
                category = cat,
                title = title,
                reason = reason,
                accentHex = accentHex
            })
        end

        -- 2. Mensagem formatada no chat do TTS
        if not opts.silentChat then
            local msg = "[" .. cat .. "] " .. title
            if reason ~= "" then
                msg = msg .. " — " .. reason
            end
            printToAll(msg, catStyle.rgb)
        end

        -- 3. Banner enxuto no topo-centro da tela (titulo + motivo)
        toastSeq = toastSeq + 1
        local mySeq = toastSeq
        if FS4.HUD and FS4.HUD.showToast then
            FS4.HUD.showToast(cat, title, accentHex, reason)
        end

        Wait.time(function()
            if toastSeq == mySeq and FS4.HUD and FS4.HUD.hideToast then
                FS4.HUD.hideToast()
            end
        end, duration)

        -- 4. Atualizar painel de log se estiver aberto
        if FS4.HUD and FS4.HUD.refreshLog then
            FS4.HUD.refreshLog()
        end
    end

    -- Aviso privado para apenas um jogador (ex: erro de saldo insuficiente)
    function Notifier.warnPlayer(playerColor, title, reason)
        local msg = "[AVISO] " .. tostring(title or "")
        if reason and reason ~= "" then
            msg = msg .. " — " .. tostring(reason)
        end
        if playerColor and Player[playerColor] and Player[playerColor].seated then
            broadcastToColor(msg, playerColor, { 1.0, 0.78, 0.30 })
        else
            broadcastToAll(msg, { 1.0, 0.78, 0.30 })
        end
    end

    FS4.Notifier = Notifier
end
