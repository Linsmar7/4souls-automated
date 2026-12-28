-- ============================================================================
-- 09c_monster_slots.lua — Espacos (slots) de monstro: quais estao abertos, quais podem ser cobertos,
-- por carta neles, abrir mais e repor os vazios. Toda carta que entra em um espaco passa por aqui
-- ============================================================================

FS4 = FS4 or {}

do
    local Slots = {}
    local MAX = 5
    local FACE_UP = { 0, 180, 0 }

    local function valid(obj) return FS4.TableAPI.isValid(obj) end
    local function config(slotId) return FS4.Config.MONSTER_SLOTS[slotId] end

    function Slots.count()
        return math.min(MAX, math.max(1, tonumber(FS4.State.data.monsterSlotsCount) or FS4.Config.DEFAULT_MONSTER_SLOTS))
    end

    function Slots.topCard(slotId) return FS4.TableAPI.getTopCardAt(config(slotId).pos, FS4.Config.SLOT_RADIUS) end
    function Slots.isEmpty(slotId) return not valid(Slots.topCard(slotId)) end
    function Slots.isAttacked(slotId) return FS4.Combat.isActive() and FS4.Combat.getCurrent().slotId == slotId end

    -- Monstros em jogo: { slotId, guid, name }
    function Slots.monsters()
        local list = {}
        for i = 1, MAX do
            local kind, info, name = FS4.Combat.classifyMonsterSlot(i)
            if kind == "MONSTRO" and info then table.insert(list, { slotId = i, guid = info.guid, name = tostring(name) }) end
        end
        return list
    end

    -- INDOMAVEL (livro de regras): nao pode ser coberto, e ao entrar em um espaco abre outro e fica nele
    local function isIndomitable(guid) return FS4.MonstersExtra.getDef(guid).indomitable == true end

    -- Espacos que podem receber uma carta agora
    function Slots.free()
        local list = {}
        for i = 1, Slots.count() do
            local info = FS4.Combat.getMonsterInfo(i)
            if not Slots.isAttacked(i) and not (info and info.ocupado and isIndomitable(info.guid)) then table.insert(list, i) end
        end
        return list
    end

    function Slots.label(slotId)
        local kind, _, name = FS4.Combat.classifyMonsterSlot(slotId)
        return "Slot " .. slotId .. (kind == "VAZIO" and " (vazio)" or ": cobrir " .. tostring(name))
    end

    -- Opcoes de janela, uma por espaco livre. fields = o que mais cada opcao leva (kind, mustChoose...)
    function Slots.options(fields, prefix)
        local opts = {}
        for _, i in ipairs(Slots.free()) do
            local opt = { label = (prefix or "") .. Slots.label(i), slotId = i }
            for k, v in pairs(fields) do opt[k] = v end
            table.insert(opts, opt)
        end
        return opts
    end

    function Slots.refreshSoon(delay)
        Wait.time(function()
            FS4.BoardButtons.refreshMonsterAttackButtons()
            if FS4.HUD and FS4.HUD.refreshAll then FS4.HUD.refreshAll() end
        end, delay or 0.6)
    end

    -- Abre mais espacos. O espaco novo e reposto como qualquer outro, menos quando ja ha carta para ele (reserved)
    function Slots.expand(amount, reserved)
        local before = Slots.count()
        FS4.State.data.monsterSlotsCount = math.min(MAX, before + amount)
        if not reserved then
            Wait.time(function() for i = before + 1, Slots.count() do Slots.refill(i) end end, 0.6)
        end
        Slots.refreshSoon(0)
        return Slots.count()
    end

    -- O espaco em que esta carta vai ficar de verdade, com o contador de vida ja ligado
    function Slots.reserve(guid, slotId)
        if guid and isIndomitable(guid) and Slots.count() < MAX then
            slotId = Slots.expand(1, true)
            FS4.Notifier.notify({
                category = "MONSTRO",
                title = "Indomavel: +1 Slot de Monstro",
                reason = "Motivo: " .. FS4.CardsDB[guid].nome .. " abre um slot (" .. slotId .. ") e entra nele."
            })
        end
        local counter = getObjectFromGUID(config(slotId).counterGuid)
        if valid(counter) then pcall(function() counter.call("activateZone") end) end
        return slotId
    end

    -- O Indomavel foi para outro espaco: o que ele ocuparia, se estiver vazio, recebe outra carta
    local function refillSkipped(wanted, slotId)
        if slotId ~= wanted then Wait.time(function() Slots.refill(wanted) end, 1) end
    end

    -- Carta que ja esta na mesa
    function Slots.put(card, slotId)
        local real = Slots.reserve(card.getGUID(), slotId)
        local p = config(real).pos
        card.setPositionSmooth({ p.x, p.y + 0.9, p.z }, false, false)
        card.setRotationSmooth(FACE_UP, false, false)
        refillSkipped(slotId, real)
        Slots.refreshSoon()
        return real
    end

    local function topGuid()
        for guid, i in pairs((FS4.DeckLook.deckOrder("MONSTER"))) do if i == 1 then return guid end end
    end

    -- Carta do topo do baralho. callback(carta ou nil, espaco em que ela ficou)
    function Slots.draw(slotId, callback)
        local real = slotId
        FS4.TableAPI.drawTopToPosition("MONSTER", function()
            real = Slots.reserve(topGuid(), slotId)
            return config(real).pos, FACE_UP
        end, nil, function(card)
            refillSkipped(slotId, real)
            Slots.refreshSoon()
            if callback then callback(card, real) end
        end)
    end

    -- Repoe um espaco aberto que ficou vazio. O baralho pode estar ocupado (alguem olhando cartas): confere de novo na hora
    local refilling = {} -- espacos com uma carta a caminho: um segundo pedido nao tira outra
    function Slots.refill(slotId, notice)
        if not config(slotId) or slotId > Slots.count() then return end
        FS4.TableAPI.ensureDeckAvailable("MONSTER", function(deck)
            if not valid(deck) or FS4.State.data.bossRushOpen or FS4.MonstersExtra.isSearching() or refilling[slotId] or not Slots.isEmpty(slotId) then return end
            refilling[slotId] = true
            Slots.draw(slotId, function(card, real)
                if notice and valid(card) then
                    FS4.Notifier.notify({
                        category = "MONSTRO",
                        title = "Nova carta no Slot " .. tostring(real) .. ": " .. FS4.TableAPI.getCardDisplayName(card, "Monstro"),
                        reason = notice
                    })
                end
                Wait.time(function() refilling[slotId] = nil end, 0.5)
            end)
        end)
    end

    -- Entrega a carta de cima do espaco. Um monstro que cobre outro forma um monte com ele no TTS, e a carta
    -- de dentro do monte nao existe para getObjectFromGUID. false = a carta de cima ja nao e guid
    function Slots.withCard(slotId, guid, callback)
        local top = config(slotId) and Slots.topCard(slotId) or nil
        if not valid(top) then return false end
        if top.tag ~= "Deck" then
            if guid and top.getGUID() ~= guid then return false end
            callback(top)
            return true
        end
        local info = FS4.Combat.getMonsterInfo(slotId)
        guid = guid or (info and info.guid)
        if not info or info.guid ~= guid then return false end
        local p = top.getPosition()
        top.takeObject({ guid = guid, position = { p.x, p.y + 2, p.z }, smooth = false, callback_function = function(card)
            if valid(card) then callback(card) end
        end })
        return true
    end

    -- Descarta a carta de cima e, se nao havia outra embaixo, repoe o espaco
    function Slots.discard(slotId, guid, refillDelay)
        if not Slots.withCard(slotId, guid, function(card) FS4.TableAPI.discardCard(card, "MONSTER", false) end) then return false end
        Wait.time(function() Slots.refill(slotId) end, refillDelay)
        return true
    end

    FS4.MonsterSlots = Slots
end
