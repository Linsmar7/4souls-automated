-- ============================================================================
-- apoio_monstros.lua — O que os testes test_monstros8d*.lua e test_salas8e.lua usam em comum. run_real.py carrega este arquivo antes deles.
-- T(nome, funcao, jogadores) roda um teste; no fim, resumo() conta e acusa as falhas
-- ============================================================================
COMUM, COMUM2, HUSH = "89bcb1", "c90503", "f198c7" -- sem texto: Gordo e Gordo Palido (vida 4, ataque 1), Hush (vida 8)
local FILTRO = ARGS[1]
local PARTE, PARTES = tostring(FILTRO):match("^(%d+)/(%d+)$")
PARTE, PARTES = tonumber(PARTE), tonumber(PARTES)
local ok, falhas, contagem = 0, 0, 0

function T(nome, f, jogadores)
    -- "2/4" roda so a segunda de quatro partes: quatro partes ao mesmo tempo terminam bem antes no Lua do jogo
    if PARTE then
        contagem = contagem + 1
        if contagem % PARTES ~= PARTE % PARTES then return end
    elseif FILTRO and not nome:find(FILTRO, 1, true) then return end
    local M = MESA.nova({ jogadores = jogadores })
    M.comecar("Blue") M.porMonstro(1, COMUM2) M.porMonstro(2, COMUM) M.passar(2.5)
    local certo, e = pcall(f, M, M.G.FS4)
    if certo then M.passar(3) end
    if certo and #M.erros > 0 then certo, e = false, M.erros[1] end
    if certo then ok = ok + 1 else falhas = falhas + 1 end
    print((certo and "ok    " or "FALHA ") .. nome .. (certo and "" or "  -> " .. tostring(e)))
end
function eq(a, b, m) if a ~= b then error((m or "valor") .. " = " .. tostring(a) .. ", esperado " .. tostring(b), 2) end end

TRES, QUATRO = { "Blue", "Red", "Green" }, { "Blue", "Red", "Green", "Yellow" } -- a esquerda de Blue e Red; a direita, o ultimo
function D(M) return M.G.FS4.State.data end
function vida(M, c) return M.G.FS4.TableAPI.getLife(c) end
function daVida(M, c, v) M.contador(c, "Vida").call("setValue", v) M.passar(0.3) end
function moedas(M, c) return M.G.FS4.TableAPI.getCoins(c) end
function mao(M, c) return #M.Player[c].getHandObjects() end
function info(M, s) return M.G.FS4.Combat.getMonsterInfo(s) end
function hp(M, s) return info(M, s).vida end
local longe = 0
function por(M, s, guid, vidaM) -- troca a carta do espaco, sem deixar outra embaixo
    local antes = info(M, s) if antes.ocupado and M.obj(antes.guid) then longe = longe + 1 M.obj(antes.guid).setPosition({ 60 + 5 * (longe % 20), 2, 60 }) end
    M.porMonstro(s, guid) M.passar(2.5) eq(info(M, s).guid, guid, "preparo do espaco " .. s) if vidaM then info(M, s).counter.call("setValue", vidaM) M.passar(0.2) end
end
function luta(M, s, c) M.G.FS4.Combat.startAttack(s or 1, c or "Blue") M.passar(0.2) end
function lutando(M) return M.G.FS4.Combat.isActive() end
function alvo(M) return lutando(M) and D(M).combat.monsterGuid or nil end
function topo(M) return M.G.FS4.Stack.peek() end
function pilha(M) return M.G.FS4.Stack.count() end
function resolve(M, n) local t = topo(M) if not t then error("Pilha vazia", 2) end if n then t.rollBase, t.rollMod = n, 0 end M.G.FS4.Stack.resolveTop("Blue") M.passar(0.4) end
function rola(M, n) M.dado = n M.G.FS4.Combat.rollAttackDie("Blue") M.dado = nil M.passar(0.1) end
function ataca(M, n) rola(M, n) resolve(M, n) end
function salva(M) M.G.onSave() M.G.FS4.State.deserialize(M.G.JSON.decode(M.G.JSON.encode(M.G.FS4.State.serialize()))) M.passar(0.2) end
function vira(M) M.G.FS4_UI_EndTurn(M.Player[D(M).activeColor]) M.passar(6) end
function bate(M, s, n, cor) return M.G.FS4.Combat.hitMonster({ slotId = s, amount = n, color = cor or "Blue", source = "teste", name = "alvo" }) end
function almas(M, c) return M.G.FS4.TableAPI.countPlayerSouls(c) end
function escolha(M, c) return D(M).pendingChoices[c or "Blue"] end
function mira(M, c) return D(M).pendingTargets[c or "Blue"] end
function opta(M, texto, c) c = c or "Blue"
    for _ = 1, 12 do
        local e = escolha(M, c) or error("sem janela para " .. c, 2)
        for i, o in ipairs(e.choices) do if o.label:find(texto, 1, true) then M.G.FS4.CardEngine.pickChoice(c, i) M.passar(0.8) return end end
        if e.choices[#e.choices].kind ~= "choicePage" then break end
        M.G.FS4.CardEngine.pickChoice(c, #e.choices)
    end
    error("sem opcao '" .. texto .. "'", 2) end
function aponta(M, quem, c) local t = mira(M, c) or error("sem alvo para " .. tostring(c or "Blue"), 2)
    for i, p in ipairs(t.players) do if p.color == quem then M.G.FS4.CardEngine.applyPickedTarget(c or "Blue", "p", i) M.passar(0.5) return end end
    error("nao da para escolher " .. quem, 2) end
function miraMonstro(M, s, c) for i, m in ipairs(mira(M, c).monsters) do if m.slotId == s then M.G.FS4.CardEngine.applyPickedTarget(c or "Blue", "m", i) M.passar(0.5) return end end error("nao da para escolher o espaco " .. s, 2) end
function item(M, c, g, i) M.darItem(c, i or 4, g) M.passar(1) end
function preso(M, c) return (M.G.FS4.TurnEngine.checkMandatoryAttackBlock(c or "Blue")) end
function efeito(M, c, e) M.G.FS4.CardEngine.executeEffect(e, c, "teste") M.passar(1) end
function noTopo(M, g) M.trazer(g, { 60, 2, 60 }) M.passar(1) M.G.FS4.TableAPI.putInDeck(M.obj(g), "MONSTER", false) M.passar(1) end
function atacaTopo(M, s) M.G.FS4.Combat.attackTopDeck("Blue", s or 2) M.passar(4) end
function tesouros(M, c) local n = 0 for i = 3, 14 do local p = M.G.PONTOS[c][i] if M.G.FS4.TableAPI.getTopCardAt({ x = p[1], y = p[2], z = p[3] }, 1.35) then n = n + 1 end end return n end

function poeMao(M, c, n) while mao(M, c) < n do M.G.FS4.TableAPI.drawLootToPlayer(c, 1) M.passar(2) end end
function dado(M, c, n) M.dado = n M.G.FS4_onDiceRolled({ color = c, value = n }) M.dado = nil M.passar(0.2) resolve(M) end -- rolagem comum
function precisa(M) return (M.G.FS4.Combat.getShownStats(M.G.FS4.Combat.getCurrent())) end
function ataque(M) return select(2, M.G.FS4.Combat.getShownStats(M.G.FS4.Combat.getCurrent())) end
function slots(M) return M.G.FS4.MonsterSlots.count() end
-- Mata com o golpe final de uma jogada de ataque de valor n
function mataNoAtaque(M, guid, n) por(M, 1, guid, 1) luta(M) ataca(M, n) M.passar(4) end
function morre(M, guid, cor) por(M, 1, guid, 1) bate(M, 1, 1, cor) M.passar(4) end
function vidas(M, a, b, c, m) eq(vida(M, "Blue"), a, (m or "") .. " Blue") eq(vida(M, "Red"), b, (m or "") .. " Red") if c then eq(vida(M, "Green"), c, (m or "") .. " Green") end end
function todosCom(M, n) for _, c in ipairs(D(M).activePlayers) do daVida(M, c, n) end end
function dadoDoAtivo(M, n) local t = topo(M) eq(t and t.type, "ROLAGEM", "rola") eq(t.ownerColor, "Blue", "quem rola") resolve(M, n) end

-- { vida, dado, ataque, almas, moedas, loots, tesouros, recompensa por dado } impressos na carta
function confereNumeros(M, FS4, cartas)
    for guid, n in pairs(cartas) do
        local c, base = FS4.CardsDB[guid], M.G.MONSTROS[guid]
        local r, porDado = c.recompensas or {}, ""
        for _, ef in ipairs(c.efeitos or {}) do if ef.trigger == "monsterReward" then porDado = ef.kind end end
        for i, v in ipairs({ c.vida, tonumber((tostring(c.rolagem or 0):gsub("%D", ""))) or 0, c.ataque, c.almas or 0, r.moedas or 0, r.loots or 0, r.tesouros or 0, porDado }) do eq(v, n[i], c.nome .. " " .. guid .. " campo " .. i) end
        -- O ataque da luta vem do cadastro (o script base diz 1 no Ganancioso Encantado, e a carta diz 0)
        if not base.especial then for i, campo in pairs({ "vida", "rolagem", [4] = "almas" }) do eq(base[campo], n[i], c.nome .. " " .. guid .. " base " .. campo) end end
    end
end

-- Ataque comum: erro fere, acerto fere, morte paga, e nada mais acontece
function confereSemTexto(M, FS4, cartas, guids)
    for _, g in ipairs(guids) do
        local n = cartas[g] D(M).activeColor, D(M).phase, D(M).attacksRemaining = "Blue", "ACAO", 3 D(M).attacksMax = 3 todosCom(M, 9)
        por(M, 1, g, 2) if g == COMUM then por(M, 2, HUSH) end
        local c, l = moedas(M, "Blue"), mao(M, "Blue") luta(M) ataca(M, 1) eq(vida(M, "Blue"), 9 - n[3], g .. " erro") ataca(M, 6) eq(hp(M, 1), 1, g .. " acerto") ataca(M, 6) M.passar(4) eq(lutando(M), false, g .. " morto") eq(moedas(M, "Blue"), c + n[5], g .. " moedas") eq(mao(M, "Blue"), l + n[6], g .. " loots") eq(pilha(M), 0, g .. " nada a mais")
    end
end

function resumo()
    print(ok .. " ok, " .. falhas .. " falhas")
    if falhas > 0 then error(falhas .. " teste(s) falharam", 0) end
end
