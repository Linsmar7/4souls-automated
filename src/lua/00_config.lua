-- ============================================================================
-- 00_config.lua — Configuracoes da mesa PT-BR (3832076756) e constantes do jogo
-- ============================================================================

FS4 = FS4 or {}

do
    local Config = {}

    Config.VERSION = "1.0.0-WIP"

    Config.COLORS = {
        "Red", "Blue", "Green", "Yellow", "Teal", "Orange"
    }

    Config.COLOR_INFO = {
        Red    = { nome = "Vermelho", hex = "#E03A3E", rgb = { 0.88, 0.23, 0.24 }, rotY = 180 },
        Blue   = { nome = "Azul",     hex = "#3B9EFF", rgb = { 0.23, 0.62, 1.00 }, rotY = 180 },
        Green  = { nome = "Verde",    hex = "#3CCF4E", rgb = { 0.24, 0.81, 0.31 }, rotY = 0 },
        Yellow = { nome = "Amarelo",  hex = "#F4D03F", rgb = { 0.96, 0.82, 0.25 }, rotY = 0 },
        Teal   = { nome = "Ciano",    hex = "#2EC4B6", rgb = { 0.18, 0.77, 0.71 }, rotY = 270 },
        Orange = { nome = "Laranja",  hex = "#F58231", rgb = { 0.96, 0.51, 0.19 }, rotY = 90 }
    }

    -- Posicoes exatas baseadas nos SnapPoints do mod PT-BR 3832076756
    Config.DECKS = {
        LOOT = {
            nome = "Loots",
            guid = "4b9dbb",
            pos = { x = -1.67, y = 1.60, z = 0.01 },
            discardPos = { x = 1.71, y = 1.60, z = 0.00 }
        },
        TREASURE = {
            nome = "Tesouros",
            guid = "f637f7",
            pos = { x = -34.49, y = 1.60, z = 0.00 },
            discardPos = { x = -31.09, y = 1.60, z = 0.02 }
        },
        MONSTER = {
            nome = "Monstros",
            guid = "bb2509",
            pos = { x = 31.30, y = 1.60, z = 0.00 },
            discardPos = { x = 34.69, y = 1.60, z = 0.00 }
        },
        ROOM = {
            nome = "Salas",
            guid = "96e8ac",
            pos = { x = 6.00, y = 1.80, z = 1.50 },
            slotPos = { x = 6.00, y = 1.55, z = -1.15 },
            discardPos = { x = 6.00, y = 1.55, z = 3.45 }
        },
        SOUL = {
            nome = "Almas Bonus",
            guid = "08f4c0",
            pos = { x = -7.15, y = 1.60, z = 20.36 },
            bonusSlots = {
                { x = -3.50, y = 1.60, z = 20.41 },
                { x =  0.00, y = 1.60, z = 20.41 },
                { x =  3.50, y = 1.60, z = 20.41 }
            }
        }
    }

    -- 5 slots de Loja (esquerda -> direita, da pilha de Tesouros ate a Reserva de Moedas)
    Config.SHOP_SLOTS = {
        { id = 1, pos = { x = -27.71, y = 1.52, z = 0.00 } },
        { id = 2, pos = { x = -24.32, y = 1.52, z = 0.00 } },
        { id = 3, pos = { x = -20.92, y = 1.51, z = 0.00 } },
        { id = 4, pos = { x = -17.54, y = 1.51, z = 0.00 } },
        { id = 5, pos = { x = -14.15, y = 1.50, z = 0.00 } }
    }

    -- 5 slots de Monstro + GUIDs dos contadores "Vida do Monstro 1..5"
    Config.MONSTER_SLOTS = {
        { id = 1, pos = { x = 27.91, y = 1.44, z = 0.00 }, counterGuid = "902fb6" },
        { id = 2, pos = { x = 24.53, y = 1.45, z = 0.00 }, counterGuid = "4f243d" },
        { id = 3, pos = { x = 21.14, y = 1.45, z = 0.00 }, counterGuid = "ca64a9" },
        { id = 4, pos = { x = 17.75, y = 1.46, z = 0.00 }, counterGuid = "fd29fc" },
        { id = 5, pos = { x = 14.36, y = 1.46, z = 0.00 }, counterGuid = "cb5952" }
    }

    Config.COIN_BANK_GUID = "d4d74a"

    -- Ancoras 3D (ScriptingTrigger) injetadas pelo build para botoes direto na mesa
    Config.BOARD_BUTTONS = {
        TREASURE_TOP   = "f40001",
        SHOP_SLOTS     = { "f40002", "f40003", "f40004", "f40005", "f40006" },
        SHOP_PRICE     = "f40007",
        LOOT_DECK      = "f40008",
        LOOT_PLAY      = "f40009",
        ROOM_DECK      = "f40010",
        MONSTER_DECK   = "f40011",
        TURN_CONTROL   = "f40012",
        MONSTER_ATTACK = { "f40013", "f40014", "f40015", "f40016", "f40017" },
        MONSTER_TOP_ATK = "f40018"
    }

    -- Regras padrao do Four Souls
    Config.STARTING_COINS = 3
    Config.STARTING_LOOT = 3
    Config.DEFAULT_SHOP_SLOTS = 2
    Config.DEFAULT_MONSTER_SLOTS = 2
    Config.DEFAULT_SHOP_PRICE = 10
    Config.HAND_LIMIT = 10
    Config.LOOT_PLAY_POS = { x = 1.71, y = 1.60, z = -2.95 } -- onde ficam os loots que estao na Pilha
    Config.DEFAULT_WIN_SOULS = 4

    -- UI
    Config.TOAST_DURATION = 3
    Config.MAX_LOG_ENTRIES = 35
    Config.SLOT_RADIUS = 1.45
    Config.DECK_RADIUS = 1.75

    Config.PHASES = {
        PREPARACAO = "Preparacao",
        INICIO     = "Inicio do Turno",
        ACAO       = "Fase de Acao",
        COMBATE    = "Combate",
        FIM        = "Fim do Turno"
    }

    Config.CATEGORY_COLORS = {
        TURNO   = { hex = "#F4C542", rgb = { 0.96, 0.77, 0.26 } },
        LOJA    = { hex = "#F2994A", rgb = { 0.95, 0.60, 0.29 } },
        LOOT    = { hex = "#56CCF2", rgb = { 0.34, 0.80, 0.95 } },
        MONSTRO = { hex = "#EB5757", rgb = { 0.92, 0.34, 0.34 } },
        MORTE   = { hex = "#D63031", rgb = { 0.84, 0.19, 0.19 } },
        TRIGGER = { hex = "#BB6BD9", rgb = { 0.73, 0.42, 0.85 } },
        PILHA   = { hex = "#C084FC", rgb = { 0.75, 0.52, 0.99 } },
        SISTEMA = { hex = "#6FCF97", rgb = { 0.44, 0.81, 0.59 } },
        AVISO   = { hex = "#F2C94C", rgb = { 0.95, 0.79, 0.30 } }
    }

    function Config.getColorName(color)
        local info = Config.COLOR_INFO[color]
        return info and info.nome or tostring(color or "Jogador")
    end

    function Config.getColorHex(color)
        local info = Config.COLOR_INFO[color]
        return info and info.hex or "#EAE5DE"
    end

    function Config.getColorRGB(color)
        local info = Config.COLOR_INFO[color]
        return info and info.rgb or { 0.92, 0.90, 0.87 }
    end

    function Config.getPlayerLabel(color)
        local nomeCor = Config.getColorName(color)
        if color and Player[color] and Player[color].seated and Player[color].steam_name and Player[color].steam_name ~= "" then
            return Player[color].steam_name .. " (" .. nomeCor .. ")"
        end
        return nomeCor
    end

    function Config.isValidPlayerColor(color)
        return color ~= nil and Config.COLOR_INFO[color] ~= nil
    end

    FS4.Config = Config
end
