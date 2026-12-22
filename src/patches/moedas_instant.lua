-- ============================================================================
-- CONTADOR DE MOEDAS INSTANTANEO | FOUR SOULS PT-BR AUTOMATED
-- Sem animacao lenta: atualiza saldo na hora + botao rapido de +10/-10 moedas.
-- ============================================================================

PLAYER_COLOR = "__PLAYER_COLOR__"
MASTER_COLOR = "Black"
MIN_VALUE = 0
MAX_VALUE = 99

local TOOLTIP_ONE = "Moedas\nClique esquerdo: +1 c\nClique direito: -1 c"
local TOOLTIP_TEN = "Moedas (x10)\nClique esquerdo: +10 c\nClique direito: -10 c"

light_mode = false
val = 0

local function hasPermission(color)
    return color == PLAYER_COLOR or color == MASTER_COLOR
end

local function clamp(n)
    n = math.floor(tonumber(n) or 0)
    return math.min(math.max(n, MIN_VALUE), MAX_VALUE)
end

function updateSave()
    self.script_state = JSON.encode({ light_mode = light_mode, val = val })
end

function updateVal()
    val = clamp(val)
    self.editButton({ index = 0, label = tostring(val), tooltip = TOOLTIP_ONE })
end

function createAll()
    self.clearButtons()
    local f_color = light_mode and { 1, 1, 1, 95 } or { 0, 0, 0, 100 }
    self.createButton({
        label = tostring(val),
        click_function = "add_subtract",
        tooltip = TOOLTIP_ONE,
        function_owner = self,
        position = { 0, 0.05, -0.10 },
        height = 600,
        width = 1000,
        alignment = 3,
        scale = { x = 1.5, y = 1.5, z = 1.5 },
        font_size = 600,
        font_color = f_color,
        color = { 0, 0, 0, 0 }
    })
    self.createButton({
        label = "Moedas",
        click_function = "null",
        tooltip = TOOLTIP_ONE,
        function_owner = self,
        position = { 0, 0.05, 1.0 },
        height = 400,
        width = 1200,
        alignment = 3,
        scale = { x = 1, y = 1, z = 1 },
        font_size = 400,
        font_color = f_color,
        color = { 0, 0, 0, 0 }
    })
    self.createButton({
        label = "±10",
        click_function = "add_subtract_ten",
        tooltip = TOOLTIP_TEN,
        function_owner = self,
        position = { 1.45, 0.08, 0.15 },
        height = 460,
        width = 760,
        alignment = 3,
        scale = { x = 1, y = 1, z = 1 },
        font_size = 280,
        font_color = { 1, 0.96, 0.85 },
        color = { 0.45, 0.34, 0.12, 0.95 }
    })
end

function onLoad(saved_data)
    self.setName("Moedas")
    light_mode = false
    val = 0

    if saved_data and saved_data ~= "" then
        local ok, data = pcall(JSON.decode, saved_data)
        if ok and type(data) == "table" then
            light_mode = data.light_mode == true or data[1] == true
            if type(data.val) == "number" then
                val = clamp(data.val)
            elseif type(data.coins) == "table" then
                val = clamp(#data.coins)
            end
        end
    end

    createAll()
    updateSave()
end

local function applyDelta(delta)
    local nextVal = clamp(val + delta)
    if nextVal == val then return val end
    val = nextVal
    updateVal()
    updateSave()
    return val
end

function add_subtract(_obj, color, alt_click)
    if not hasPermission(color) then return end
    applyDelta(alt_click and -1 or 1)
end

function add_subtract_ten(_obj, color, alt_click)
    if not hasPermission(color) then return end
    applyDelta(alt_click and -10 or 10)
end

function perderMoedaMorte()
    applyDelta(-1)
    return true
end

function reset_val()
    val = 0
    updateVal()
    updateSave()
end

function FS4_obterMoedas()
    return clamp(val)
end

function FS4_alterarMoedas(params)
    local delta = type(params) == "table" and math.floor(tonumber(params.delta) or 0) or 0
    local novo = applyDelta(delta)
    return { ok = true, saldoProjetado = novo }
end

function null() end
