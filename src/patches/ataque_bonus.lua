-- ============================================================================
-- CONTADOR DE ATAQUE COM BONUS | FOUR SOULS PT-BR AUTOMATED
-- "val" continua sendo o ataque base ajustado pelo jogador; o numero exibido soma
-- os bonus que o mod ja aplica no combate (cartas, Salas, 1a rolagem do turno).
-- ============================================================================

bonus = 0
local bonusFontes = ""
local fs4_createAll = createAll
local fs4_updateVal = updateVal

local function mostrarTotal()
    local dica = "Ataque\nClique esquerdo: +1 ⚔\nClique direito: -1 ⚔"
    if bonus ~= 0 then
        dica = dica .. "\nBase " .. tostring(val) .. (bonus > 0 and " +" or " ") .. tostring(bonus) .. ": " .. bonusFontes
    end
    local cor = light_mode and { 1, 1, 1, 95 } or { 0, 0, 0, 100 }
    if bonus > 0 then cor = { 0.35, 0.95, 0.40, 100 } end
    self.editButton({ index = 0, label = tostring(math.max(1, val + bonus)), tooltip = dica, font_color = cor })
end

function createAll()
    fs4_createAll()
    mostrarTotal()
end

function updateVal()
    fs4_updateVal()
    mostrarTotal()
end

function FS4_definirBonus(params)
    bonus = tonumber(params and params.bonus) or 0
    bonusFontes = tostring(params and params.fontes or "")
    mostrarTotal()
    return true
end
