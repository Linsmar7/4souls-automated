-- ============================================================================
-- Patch para os 5 contadores de Vida do Monstro (cura, consulta, dano e derrota)
-- ============================================================================

function FS4_curarMonstro()
    if not initialized or rotating or discarding or not zone_unlocked then
        return { curado = false }
    end
    if not hasMonster() then
        return { curado = false }
    end

    local top = getTopCard()
    if not valid(top) then
        return { curado = false }
    end

    local stats = statsFor(top)
    if not stats or not stats.vida then
        return { curado = false }
    end

    local vidaMax = tonumber(stats.vida) or 0
    if vidaMax > 0 and val > 0 and val < vidaMax then
        local anterior = val
        setValue(vidaMax)
        return { curado = true, de = anterior, para = vidaMax }
    end

    return { curado = false }
end

function FS4_obterInfoMonstro()
    local top = hasMonster() and getTopCard() or nil
    local stats = top and statsFor(top) or nil
    return {
        ativo = zone_unlocked == true,
        ocupado = top ~= nil,
        vida = val,
        stats = stats,
        guid = top and top.getGUID() or nil,
        name = top and top.getName() or ""
    }
end

function FS4_causarDanoMonstro(params)
    if not initialized or rotating or discarding then
        return { ok = false, motivo = "Contador ocupado" }
    end
    if not hasMonster() then
        return { ok = false, motivo = "Slot vazio" }
    end
    if not zone_unlocked then
        activateZone()
    end

    local top = getTopCard()
    local stats = top and statsFor(top) or nil
    local dano = (type(params) == "table" and tonumber(params.dano)) or 1
    local vidaAntes = tonumber(val) or 0
    local vidaDepois = math.max(0, vidaAntes - math.max(0, math.floor(dano)))

    setValue(vidaDepois)

    return {
        ok = true,
        vidaAntes = vidaAntes,
        vidaDepois = vidaDepois,
        morreu = vidaDepois <= 0,
        guid = top and top.getGUID() or nil,
        stats = stats
    }
end

function FS4_derrotarMonstro(params)
    local atacante = type(params) == "table" and params.atacante or nil
    if discarding or rotating then
        return false
    end
    discardTopMonster(atacante)
    return true
end
