-- ============================================================================
-- 10j_gained_items.lua — Itens ganhos: "quando voce ganhar ou comprar isto", entrar em jogo desativado, e procurar um
-- item do Guppy. d.gainedItems = { [guid] = dono que ja recebeu o premio }
-- ============================================================================

FS4 = FS4 or {}

do
    local CardEngine = FS4.CardEngine
    local KINDS = CardEngine.KINDS
    local Common = FS4.Common
    local D, say, label, valid, modal, catalogName = Common.data, Common.say, Common.label, Common.valid, Common.modal, Common.catalogName
    local TableAPI = FS4.TableAPI
    local PlayerCards = FS4.PlayerCards

    -- "Quando voce ganhar ou comprar isto": Remedios da Mamae e Bomba Bob
    local ON_GAIN = { ["4680f5"] = "PILULA", ["6dbceb"] = "BOMBA" }
    -- O que acontece quando a carta e ganha ou comprada. Receber ou roubar nao e ganhar.
    -- fn(dono, guid) roda uma vez, quando a carta entra em jogo na mesa de alguem. anyway = tambem vale para
    -- quem a recebeu sem ganhar ("comeca com", "quando isto for jogado")
    local ON_ENTER = {
        ["6a71c9"] = { fn = function(owner, guid) -- Sacola do Keeper
            TableAPI.changeCoins(owner, 14)
            say("LOJA", catalogName(guid) .. ": +14c", label(owner) .. " ganhou ou comprou a carta.", owner)
        end },
        ["3888a4"] = { fn = function(owner, guid) -- Moeda do Keeper
            FS4.CustomCards.setCounters(guid, 0)
            TableAPI.changeCoins(owner, 9)
            say("LOJA", catalogName(guid) .. ": +9c", label(owner) .. " ganhou ou comprou a carta.", owner)
        end },
        ["fa1f3f"] = { fn = function(owner, guid) -- Fundo do Poco
            local n = #PlayerCards.hand(owner)
            FS4.CustomCards.setCounters(guid, n)
            say("TRIGGER", catalogName(guid) .. ": " .. n .. " ponto(s)", "Um por carta de loot na mao de " .. label(owner) .. ".", owner)
        end },
        ["79568f"] = { anyway = true, fn = function(owner, guid) -- Gato Morto
            FS4.CustomCards.setCounters(guid, 9)
            say("TRIGGER", catalogName(guid) .. ": 9 pontos", "Este item comeca com 9 pontos.", owner)
        end },
        ["932532"] = { anyway = true, fn = function(owner, guid) -- Caixa do Keeper
            FS4.Shop.changeSlotCount(2)
            say("LOJA", catalogName(guid) .. ": a Loja cresceu 2 espacos", "O maximo da mesa e de 5 espacos.", owner)
        end }
    }
    local function checkEnter(d, guid, rule)
        local card = getObjectFromGUID(guid)
        if not valid(card) then d.gainedItems[guid] = nil return end
        if TableAPI.isMoving(card) then return end
        local owner = FS4.CardButtons.findCardOwner(card)
        if not FS4.Config.isValidPlayerColor(owner) then
            -- Unica carta do descarte: saiu de jogo, e o proximo ganho conta de novo
            local pile = TableAPI.getDiscardObject("TREASURE")
            if valid(pile) and pile.getGUID() == guid then d.gainedItems[guid] = nil end
            return
        end
        local before = d.gainedItems[guid]
        d.gainedItems[guid] = owner
        if not before then rule.fn(owner, guid) end
    end
    -- A carta muda de dono sem ser ganha: os efeitos de "quando ganhar isto" nao disparam
    function CardEngine.receivedNotGained(guid, color)
        if ON_GAIN[guid] or ON_ENTER[guid] and not ON_ENTER[guid].anyway then D().gainedItems[guid] = color end
    end
    -- "Isso entra no jogo desativado"
    local ENTERS_DEACTIVATED = { "99e4f7", "1ee418" } -- Pa da Mamae, Tecla R
    local function checkEntersDeactivated(d)
        for _, guid in ipairs(ENTERS_DEACTIVATED) do
            local card = getObjectFromGUID(guid)
            local owner = valid(card) and FS4.CardButtons.findCardOwner(card) or nil
            if FS4.Config.isValidPlayerColor(owner) then
                if not d.gainedItems[guid] then
                    -- Espera a carta pousar: a animacao de compra termina com ela em pe
                    Wait.time(function()
                        if valid(card) then card.setRotationSmooth({ 0, (FS4.Config.COLOR_INFO[owner].rotY + 90) % 360, TableAPI.sideZ(card) }, false, false) end
                    end, 1)
                end
                d.gainedItems[guid] = owner -- trocar de dono nao e entrar em jogo de novo
            elseif not valid(card) then
                d.gainedItems[guid] = nil -- voltou para um monte. So levantada da mesa, continua em jogo
            end
        end
    end
    function CardEngine.checkGainedItems()
        local d = D()
        if not d.started then return end
        CardEngine.watchCopies()
        checkEntersDeactivated(d)
        if type(d.gainedItems) ~= "table" then d.gainedItems = {} end
        for guid, rule in pairs(ON_ENTER) do checkEnter(d, guid, rule) end
        for guid, match in pairs(ON_GAIN) do
            for _, color in ipairs(d.activePlayers or {}) do
                local on, entry = CardEngine.hasBoardGuid(color, guid)
                if d.gainedItems[guid] ~= color and on and entry.realGuid == guid then -- virar copia nao e ganhar
                    d.gainedItems[guid] = color
                    KINDS.revealTenKeep({ match = match }, color, catalogName(guid))
                end
            end
        end
    end

    -- ------------------------------------------------------------------------
    -- ITENS DO GUPPY
    -- ------------------------------------------------------------------------
    local function shuffleTreasures()
        local deck = TableAPI.getDeckObject("TREASURE")
        if valid(deck) and deck.tag == "Deck" then deck.shuffle() end
    end
    -- Tesouros com a marca do Guppy (a Bola de Pelo e loot e nao fica neste baralho)
    CardEngine.GUPPY_ITEMS = { ["33bd1b"] = true, ["79568f"] = true, ["975ef5"] = true, ["c4d942"] = true, ["de9ea1"] = true, ["e2eef2"] = true }
    -- Procura um item do Guppy no baralho de tesouro (quem procura escolhe qual) e embaralha
    KINDS.searchGuppy = function(_, color, cardName)
        TableAPI.ensureDeckAvailable("TREASURE", function()
            local opts = {}
            for guid in pairs((FS4.DeckLook.deckOrder("TREASURE"))) do
                if CardEngine.GUPPY_ITEMS[guid] then
                    table.insert(opts, { label = "Ganhar: " .. catalogName(guid), kind = "gainGuppy", targetGuid = guid, onClose = true })
                end
            end
            if #opts == 0 then
                shuffleTreasures()
                say("LOJA", cardName .. ": nenhum item do Guppy no baralho", "O baralho de tesouro foi embaralhado.", color)
                return
            end
            table.sort(opts, function(a, b) return a.label < b.label end)
            modal(color, cardName .. " — Procurar item do Guppy", opts)
        end)
        return true
    end
    KINDS.gainGuppy = function(effect, color, cardName)
        cardName = Common.plain(cardName)
        TableAPI.ensureDeckAvailable("TREASURE", function()
            -- A carta saiu do baralho enquanto a janela estava aberta: procura de novo
            if not FS4.DeckLook.deckOrder("TREASURE")[effect.targetGuid] then return KINDS.searchGuppy({}, color, cardName) end
            local slot = TableAPI.findFreeItemSlot(color)
            FS4.DeckLook.hold("TREASURE", 1)
            FS4.DeckLook.takeFromDeck("TREASURE", effect.targetGuid, function(card)
                card.setPositionSmooth({ slot.pos.x, slot.pos.y + 0.6, slot.pos.z }, false, false)
                card.setRotationSmooth(slot.rot, false, false)
                say("LOJA", label(color) .. " ganhou " .. catalogName(effect.targetGuid), cardName .. " procurou no baralho de tesouro e embaralhou.", color)
                FS4.BonusSouls.onTreasureGained(color)
            end, function()
                shuffleTreasures()
                FS4.DeckLook.hold("TREASURE", -1)
                FS4.HUD.refreshAll()
            end)
        end)
        return true
    end
end
