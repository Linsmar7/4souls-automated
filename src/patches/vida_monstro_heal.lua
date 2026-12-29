-- ============================================================================
-- Patch para os 5 contadores de Vida do Monstro (cura, consulta, dano e derrota)
-- ============================================================================

-- params.quanto cura so essa quantia (sem passar do maximo); sem ele, cura tudo
function FS4_curarMonstro(params)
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
        local quanto = type(params) == "table" and tonumber(params.quanto) or vidaMax
        local para = math.min(vidaMax, anterior + quanto)
        setValue(para)
        return { curado = true, de = anterior, para = para }
    end

    return { curado = false }
end

-- Quando um monstro cobre outro, as cartas viram um Deck com GUID proprio:
-- o banco de cartas precisa do GUID da carta visivel, nao o do monte.
local function guidVisivel(top)
    if not top then return nil end
    local guid = cartaVisivel(top)
    return guid
end

local function nomeVisivel(top)
    if not top then return "" end
    if top.tag == "Deck" then
        local cartas = top.getObjects() or {}
        return cartas[#cartas] and (cartas[#cartas].name or "") or ""
    end
    return top.getName()
end

function FS4_obterInfoMonstro()
    local top = hasMonster() and getTopCard() or nil
    local stats = top and statsFor(top) or nil
    return {
        ativo = zone_unlocked == true,
        ocupado = top ~= nil,
        vida = val,
        stats = stats,
        guid = guidVisivel(top),
        name = nomeVisivel(top)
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
        guid = guidVisivel(top),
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
