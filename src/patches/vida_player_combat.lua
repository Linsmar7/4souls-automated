-- ============================================================================
-- Patch para os 6 contadores de Vida dos jogadores (dano automatico e leitura)
-- ============================================================================

function FS4_obterVida()
    return tonumber(val) or 0
end

function FS4_causarDanoJogador(params)
    if not initialized then
        return { ok = false, motivo = "Contador nao inicializado" }
    end
    local dano = (type(params) == "table" and tonumber(params.dano)) or 1
    dano = math.max(0, math.floor(dano))
    local antes = tonumber(val) or 0
    local depois = clamp(antes - dano)

    if depois ~= antes then
        setValue(depois)
    end

    return {
        ok = true,
        vidaAntes = antes,
        vidaDepois = depois,
        morreu = (antes > 0 and depois <= 0)
    }
end
