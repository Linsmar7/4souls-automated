-- ============================================================================
-- test_salas8e.lua — Etapa 8e: as Salas que test_salas4.lua e test_jogador6.lua nao cobrem, as Maldicoes e as Almas Bonus.
-- Uso: python tests/run_real.py test_salas8e.lua [parte do nome, ou 1/4, 2/4...]   (ajudantes em apoio_monstros.lua)
-- ============================================================================
local ITEM_A, ITEM_B, ITEM_C = "004a9d", "120f83", "33bd1b" -- nao eternos; o 1o e o 3o ativam
local COM_ALMA, ALMA_A, ALMA_B, ALMA_C = "a0bbdd", "91d04a", "c5df93", "9604ef"
local NEUTRA = "1daf45" -- Bencao do Saque: nao mexe com nada no fim do turno

local function posSala(M) return M.G.FS4.Config.DECKS.ROOM.slotPos end
local function atual(M) return M.G.FS4.Rooms.getActiveRoomGuid() end
local function sala(M, guid)
    D(M).roomsEnabled = true
    local antiga = M.G.FS4.Rooms.getActiveRoomCard()
    if antiga then M.G.FS4.TableAPI.discardCard(antiga, "ROOM", false) M.passar(1.5) end
    local p = posSala(M) M.trazer(guid, { p.x, 2.2, p.z }, 180) M.passar(2.5) eq(atual(M), guid, "preparo da Sala")
end
local function entra(M, guid) sala(M, guid) M.G.FS4.Rooms.onRoomRevealed(M.obj(guid), D(M).activeColor) M.passar(8) end
local function daAlma(M, c, guid, i) local p = M.G.PONTOS[c][i or 17] M.trazer(guid, { p[1], 1.9, p[3] }, 180) M.passar(1.5) end
local function temNaMesa(M, c, g) return (M.G.FS4.CardEngine.hasBoardGuid(c, g)) end
local function maldicao(M, c, g) local p = M.G.PONTOS[c][15] M.trazer(g, { p[1], 1.9, p[3] }, M.G.FS4.Config.COLOR_INFO[c].rotY) M.passar(1) eq(temNaMesa(M, c, g), true, "preparo da Maldicao") end
local function bonus(M, guid) local p = M.G.FS4.Config.DECKS.SOUL.bonusSlots[1] local o = M.G.FS4.TableAPI.getTopCardAt(p, 1.2) if o then o.setPosition({ 60, 2, 70 }) end M.trazer(guid, { p.x, 1.8, p.z }, 180) M.passar(1.5) end
local function daMoedas(M, c, v) M.contador(c, "Moedas").call("FS4_alterarMoedas", { delta = v - moedas(M, c) }) M.passar(0.3) eq(moedas(M, c), v, "preparo das moedas") end
local function esvazia(M, c) for _, o in ipairs(M.Player[c].getHandObjects()) do M.G.FS4.TableAPI.discardCard(o, "LOOT", true) end M.passar(1) eq(mao(M, c), 0, "mao vazia") end
local function naMao(M, c, g) M.trazer(g, { 60, 2, 50 }) M.passar(0.5) M.obj(g).deal(1, c) M.passar(1) end
local function paga(M, g, i, cor) M.G.FS4.CardButtons.handlePayClick(M.obj(g), cor or "Blue", i or 1) M.passar(1) end
local function resolveTudo(M) for _ = 1, 9 do if pilha(M) == 0 then return end resolve(M) end end
local function passa(M) M.G.FS4_UI_EndTurn(M.Player[D(M).activeColor]) M.passar(1.5) end
local function dano(M, c, n, fonte) M.G.FS4.CardEngine.dealNonCombatDamageToPlayer(c, n, fonte or "teste") M.passar(1) end
local function ativa(M, g, c) M.G.FS4.CardButtons.handleActivateClick(M.obj(g), c or "Blue") M.passar(1) end
local function encheLoja(M) for i = 1, 2 do M.G.FS4.Shop.refillSlot(i, true) M.passar(1.5) end eq(M.G.FS4.Shop.getCardInSlot(2) ~= nil, true, "preparo da Loja") end
local function loja(M) if not M.G.FS4.Shop.getCardInSlot(1) then encheLoja(M) end local l = {} for i = 1, 2 do local c = M.G.FS4.Shop.getCardInSlot(i) l[i] = c and c.getGUID() or nil end return l end
local function monstros(M) return { info(M, 1).guid, info(M, 2).guid } end
local function deitado(M, g, c) local d = math.abs((M.obj(g).getRotation().y - M.G.FS4.Config.COLOR_INFO[c].rotY) % 360) return math.min(d, 360 - d) > 55 end
local ISAAC = "05415d"
local function personagem(M, c) M.darItem(c, 1, ISAAC) M.passar(1) end
local function semJanela(M, c) eq(escolha(M, c), nil, "janela") eq(mira(M, c), nil, "alvo") end

-- Salas pagas ------------------------------------------------------------------------------------------------------------------
T("Salas pagas: so o jogador ativo ativa, e o botao fica no desenho", function(M, FS4)
    for _, g in ipairs({ "e3d4ba", "67f876", "1ed9b0" }) do
        sala(M, g) daMoedas(M, "Red", 9) todosCom(M, 2) M.Player.Red.host = false paga(M, g, 1, "Red") eq(moedas(M, "Red"), 9, g .. " moedas") eq(vida(M, "Red"), 2, g .. " vida") eq(pilha(M), 0, g .. " Pilha")
        FS4.CardButtons.refreshAll() M.passar(1) local b = M.obj(g)._d.botoes[1] eq((b.position[3] or b.position.z) < 0.1, true, g .. " botao fora do texto")
    end
end)
-- Rola a sala com o numero n; antes(M) prepara o pagamento
local function rolaSala(M, g, n) paga(M, g) resolve(M) eq(topo(M).type, "ROLAGEM", g .. " rola") resolve(M, n) M.passar(3) end
local PREMIOS = { -- { preco em moedas, [numero] = { moedas, loots, tesouros, sai } }
    ["e3d4ba"] = { 3, { 0, 0, 0 }, { 0, 0, 0 }, { 0, 1, 0 }, { 0, 2, 0 }, { 0, 3, 0 }, { 0, 6, 0, true } },
    ["c33df6"] = { 3, { 0, 0, 0 }, { 1, 0, 0 }, { 2, 0, 0 }, { 5, 0, 0 }, { 7, 0, 0 }, { 15, 0, 0, true } },
    ["e19fc7"] = { 3, { 0, 0, 0 }, { 0, 0, 0 }, { 1, 0, 0 }, { 0, 1, 0 }, { 5, 0, 0 }, { 0, 0, 1, true } },
    ["ab57ca"] = { 3, { 0, 0, 0 }, { 0, 0, 0 }, { 2, 0, 0 }, { 2, 0, 0 }, { 0, 2, 0 }, { 0, 0, 1, true } }
}
for _, g in ipairs({ "e3d4ba", "c33df6", "e19fc7", "ab57ca" }) do T("Sala paga de moedas " .. g .. ": cada numero, e o 6 tira a Sala", function(M, FS4)
    local p = PREMIOS[g] sala(M, g)
    for n = 1, 6 do
        esvazia(M, "Blue") daMoedas(M, "Blue", 4) local t, e = tesouros(M, "Blue"), p[n + 1]
        rolaSala(M, g, n) eq(moedas(M, "Blue"), 1 + e[1], n .. " moedas") eq(mao(M, "Blue"), e[2], n .. " loots") eq(tesouros(M, "Blue"), t + e[3], n .. " tesouros") eq(atual(M) ~= g, e[4] == true, n .. " saiu")
    end
    eq(atual(M) ~= nil, true, "entrou outra Sala")
    sala(M, g) daMoedas(M, "Blue", 2) paga(M, g) eq(pilha(M), 0, "sem moedas") eq(moedas(M, "Blue"), 2, "nada pago")
end) end
T("Bau Eterno: sem loot na mao nao paga", function(M)
    sala(M, "7d2509") esvazia(M, "Blue") paga(M, "7d2509") eq(pilha(M), 0, "sem loot")
end)
T("Bau Eterno: 1-2, 3, 4-5 e 6 (tesouro e loot)", function(M)
    sala(M, "7d2509")
    for n, e in pairs({ [2] = { 0, 0, 0 }, [3] = { 4, 0, 0 }, [5] = { 7, 0, 0 }, [6] = { 0, 1, 1 } }) do
        esvazia(M, "Blue") poeMao(M, "Blue", 1) local c, t = moedas(M, "Blue"), tesouros(M, "Blue") rolaSala(M, "7d2509", n)
        eq(moedas(M, "Blue"), c + e[1], n .. " moedas") eq(mao(M, "Blue"), e[2], n .. " loots") eq(tesouros(M, "Blue"), t + e[3], n .. " tesouros") eq(atual(M), "7d2509", "a Sala fica")
    end
end)
T("Doacao de Sangue: pagar vida nao e dano", function(M, FS4)
    sala(M, "67f876") todosCom(M, 2) D(M).damagePreventByColor.Blue = 1 local c = moedas(M, "Blue") paga(M, "67f876") eq(vida(M, "Blue"), 1, "perdeu") eq(D(M).damagePreventByColor.Blue, 1, "nada foi prevenido") resolve(M) eq(moedas(M, "Blue"), c + 3, "3c")
end)
T("Mendigo Sombrio: 1-2, 3-5 e 6", function(M)
    sala(M, "b93ee4") D(M).damagePreventByColor.Blue = 1 daVida(M, "Blue", 3) paga(M, "b93ee4") eq(vida(M, "Blue"), 2, "pagar nao e dano") D(M).damagePreventByColor.Blue = nil resolve(M) resolve(M, 3) for n, e in pairs({ [1] = { 2, 8 }, [4] = { 1, 8 }, [6] = { 0, 7 } }) do esvazia(M, "Blue") daVida(M, "Blue", 9) rolaSala(M, "b93ee4", n) eq(mao(M, "Blue"), e[1], n .. " loots") eq(vida(M, "Blue"), e[2], n .. " vida") end
end)
T("Maquina de Reciclagem: escolhe a Loja ou os monstros sem ataque", function(M)
    sala(M, "1ed9b0") daMoedas(M, "Blue", 4) local l, m = loja(M), monstros(M) paga(M, "1ed9b0") eq(moedas(M, "Blue"), 2, "2c") resolve(M) eq(#escolha(M).choices, 2, "duas opcoes") opta(M, "Loja") M.passar(3)
    local l2 = loja(M) eq(l2[1] ~= l[1] and l2[2] ~= l[2] and l2[1] ~= nil and l2[2] ~= nil, true, "Loja trocada") eq(info(M, 1).guid, m[1], "monstro 1 fica")
    luta(M, 1) paga(M, "1ed9b0") resolve(M) opta(M, "monstro") M.passar(4) eq(info(M, 1).guid, m[1], "o atacado fica") eq(info(M, 2).guid ~= m[2] and info(M, 2).ocupado, true, "o outro saiu") eq(lutando(M), true, "a luta segue") eq(loja(M)[1], l2[1], "Loja igual")
end)
T("Chave Mestre: loot com Chave no nome rola 3 vezes", function(M)
    sala(M, "5449ef") esvazia(M, "Blue") naMao(M, "Blue", "2deca2") paga(M, "5449ef") resolve(M) eq(pilha(M), 1, "uma rolagem") resolve(M, 4) M.passar(2) eq(tesouros(M, "Blue"), 0, "4 nada")
    naMao(M, "Blue", "78ac26") paga(M, "5449ef") resolve(M) eq(pilha(M), 3, "tres rolagens") local t = tesouros(M, "Blue") resolve(M, 5) resolve(M, 6) resolve(M, 1) M.passar(4) eq(tesouros(M, "Blue"), t + 2, "2 tesouros")
end)
T("Vagabundo Explosivo: loot com Bomba no nome rola 3 vezes", function(M)
    sala(M, "141ed4") daVida(M, "Blue", 5) esvazia(M, "Blue") naMao(M, "Blue", "78ac26") paga(M, "141ed4") resolve(M) eq(pilha(M), 1, "uma") resolve(M, 5) eq(vida(M, "Blue"), 4, "sofre 1")
    naMao(M, "Blue", "2deca2") naMao(M, "Blue", "78ac26") paga(M, "141ed4") opta(M, "Bomba") resolve(M) eq(pilha(M), 3, "tres") local h = hp(M, 1) resolve(M, 1) miraMonstro(M, 1) eq(hp(M, 1), h - 1, "1 de dano") resolve(M, 6) eq(vida(M, "Blue"), 3, "de novo") resolve(M, 6) eq(vida(M, "Blue"), 2, "3a")
end)

-- Salas de Dados ---------------------------------------------------------------------------------------------------------------
T("Sala de Dados 1: so o jogador ativo rerola cada item", function(M)
    item(M, "Blue", ITEM_A, 4) item(M, "Blue", ITEM_B, 5) item(M, "Red", ITEM_C, 4) entra(M, "259a08") eq(temNaMesa(M, "Blue", ITEM_A) or temNaMesa(M, "Blue", ITEM_B), false, "sairam") eq(tesouros(M, "Blue"), 2, "vieram 2") eq(temNaMesa(M, "Red", ITEM_C), true, "Red nao")
end)
T("Sala de Dados 2: maos novas para todos", function(M) for _, c in ipairs(TRES) do poeMao(M, c, 4) end entra(M, "96e9b1") for _, c in ipairs(TRES) do eq(mao(M, c), 3, c) end end, TRES)
T("Sala de Dados 3: cada item da Loja", function(M) local l = loja(M) entra(M, "eb37c9") local n = loja(M) eq(n[1] ~= l[1] and n[2] ~= l[2] and n[1] ~= nil and n[2] ~= nil, true, "Loja nova") end)
T("Sala de Dados 4: cada jogador rerola cada item", function(M)
    item(M, "Blue", ITEM_A) item(M, "Red", ITEM_C) entra(M, "4024c5") eq(temNaMesa(M, "Blue", ITEM_A) or temNaMesa(M, "Red", ITEM_C), false, "sairam") eq(tesouros(M, "Blue") >= 1 and tesouros(M, "Red") >= 1, true, "vieram")
end)
T("Sala de Dados 5: cada monstro, tambem o atacado", function(M) local m = monstros(M) luta(M, 1) entra(M, "85b08d") local n = monstros(M) eq(n[1] ~= m[1] and n[2] ~= m[2], true, "monstros novos") eq(alvo(M) ~= m[1], true, "luta cancelada") end)
T("Sala de Dados 6: itens (e Loja), maos e monstros", function(M)
    item(M, "Blue", ITEM_A) item(M, "Red", ITEM_C) local m, l = monstros(M), loja(M) entra(M, "7e4933") eq(temNaMesa(M, "Blue", ITEM_A) or temNaMesa(M, "Red", ITEM_C), false, "itens") eq(loja(M)[1] ~= l[1] and loja(M)[2] ~= l[2], true, "Loja")
    eq(mao(M, "Blue"), 3, "mao Blue") eq(mao(M, "Red"), 3, "mao Red") eq(monstros(M)[1] ~= m[1] and monstros(M)[2] ~= m[2], true, "monstros")
end)
T("Salas de Dados: saem no fim do turno; se um monstro morreu, a pergunta e sobre a Sala nova", function(M, FS4)
    sala(M, "eb37c9") vira(M) eq(atual(M) ~= "eb37c9" and atual(M) ~= nil, true, "trocou") eq(D(M).activeColor, "Red", "passou")
    sala(M, "eb37c9") D(M).monsterDiedThisTurn = true passa(M) M.passar(3) local p = D(M).pendingRoomChoice eq(p ~= nil, true, "pergunta") eq(p.roomName, FS4.Rooms.getActiveRoomName(), "Sala nova") eq(atual(M) ~= "eb37c9", true, "a de dados saiu") FS4.Rooms.resolveRoomChoice(false, "Red") M.passar(6) eq(D(M).activeColor, "Blue", "passou")
end)

-- Inicio do turno --------------------------------------------------------------------------------------------------------------
T("Eu Sou Um Erro: 1-2 troca um monstro escolhido pelo topo", function(M)
    sala(M, "040f76") passa(M) M.passar(5) eq(D(M).activeColor, "Red", "vez") local m, x = monstros(M), info(M, 2).guid eq(topo(M).ownerColor, "Red", "quem rola") resolve(M, 2) M.G.FS4.CardEngine.closeChoice("Red") eq(escolha(M, "Red") ~= nil, true, "obrigatorio")
    M.G.FS4.CardEngine.pickChoice("Red", 2) M.passar(4) eq(info(M, 2).guid ~= x and info(M, 2).ocupado, true, "trocou") eq(info(M, 1).guid, m[1], "o outro fica")
end)
T("Eu Sou Um Erro: 3-4 so item seu; 5 mao nova; 6 tudo", function(M)
    sala(M, "040f76") item(M, "Red", ITEM_A) item(M, "Blue", ITEM_C) passa(M) M.passar(5) resolve(M, 4) eq(#escolha(M, "Red").choices, 1, "so o dele") opta(M, "Rerolar", "Red") M.passar(3) eq(temNaMesa(M, "Red", ITEM_A), false, "saiu") eq(temNaMesa(M, "Blue", ITEM_C), true, "o do outro fica")
    vira(M) resolve(M, 5) M.passar(2) eq(mao(M, "Blue"), 3, "mao nova") vira(M) M.G.FS4.CardEngine.closeChoice("Red") item(M, "Red", ITEM_B, 9) local t, m = tesouros(M, "Red"), monstros(M) resolve(M, 6) M.passar(1) opta(M, "Descartar", "Red") opta(M, "Rerolar", "Red") M.passar(4) eq(mao(M, "Red"), 3, "mao") eq(tesouros(M, "Red") >= t, true, "item no lugar") eq(monstros(M)[1] ~= m[1] or monstros(M)[2] ~= m[2], true, "monstro")
end)
T("Bencao do Eden: pode rerolar um item seu, e a janela nao passa do turno", function(M)
    sala(M, "8e720b") item(M, "Red", ITEM_A) item(M, "Blue", ITEM_C) vira(M) eq(#escolha(M, "Red").choices, 2, "o dele e recusar") M.G.FS4.CardEngine.closeChoice("Red") M.passar(1) eq(temNaMesa(M, "Red", ITEM_A), true, "recusou")
    vira(M) eq(escolha(M, "Blue") ~= nil, true, "Blue") vira(M) eq(escolha(M, "Blue"), nil, "fechou com o turno") opta(M, "Rerolar", "Red") M.passar(3) eq(temNaMesa(M, "Red", ITEM_A), false, "rerolou")
end)
T("Planetario: pode ganhar +1 tesouro", function(M) sala(M, "127898") vira(M) opta(M, "Nao ganhar", "Red") eq(tesouros(M, "Red"), 0, "recusou") vira(M) opta(M, "Ganhar", "Blue") M.passar(2) eq(tesouros(M, "Blue"), 1, "ganhou") vira(M) eq(escolha(M, "Red") ~= nil, true, "pergunta") vira(M) eq(escolha(M, "Red"), nil, "fechou com o turno") end)
T("Bencao da Ganancia: +3c no inicio do turno", function(M) sala(M, "57d425") local c = moedas(M, "Red") vira(M) resolveTudo(M) eq(moedas(M, "Red"), c + 3, "3c") end)
T("Bencao da Gula: 2 loots na etapa de loot, sem Pilha", function(M) sala(M, "d9aecf") local n = mao(M, "Red") vira(M) eq(mao(M, "Red"), n + 2, "loots") eq(pilha(M), 0, "Pilha") end)
T("O Espelho: paga ate 1, sem dano; cada monstro da 1 tesouro; com 1 de vida nao pergunta", function(M)
    sala(M, "86a9ff") vira(M) D(M).damagePreventByColor.Red = 5 opta(M, "Pagar", "Red") eq(vida(M, "Red"), 1, "vida") local t = tesouros(M, "Red") morre(M, COMUM, "Blue") M.passar(2) eq(tesouros(M, "Red") - t, 1 + ((M.G.FS4.CardsDB[COMUM].recompensas or {}).tesouros or 0), "tesouro ao ativo") D(M).monsterDiedThisTurn = false
    vira(M) M.G.FS4.CardEngine.closeChoice("Blue") eq(D(M).mirrorBonusActive, false, "so naquele turno") M.G.FS4.CardEngine.executeEffect({ kind = "mirrorOffer" }, "Red", "O Espelho") eq(escolha(M, "Red") ~= nil, vida(M, "Red") > 1, "pergunta")
    M.G.FS4.CardEngine.closeChoice("Red") daVida(M, "Red", 1) M.G.FS4.CardEngine.executeEffect({ kind = "mirrorOffer" }, "Red", "O Espelho") eq(escolha(M, "Red"), nil, "nada a pagar")
end)

-- Estaticas --------------------------------------------------------------------------------------------------------------------
T("Bencao da Maggy: +1 de vida que chega e sai com a Sala, sem curar ferida", function(M, FS4)
    todosCom(M, 2) daVida(M, "Red", 1) entra(M, "fc7b93") vidas(M, 3, 2, nil, "chegou") sala(M, NEUTRA) M.passar(2) vidas(M, 2, 2, nil, "saiu")
    entra(M, "fc7b93") vira(M) M.passar(2) vidas(M, 3, 3, nil, "cura do turno") salva(M) M.passar(2) vidas(M, 3, 3, nil, "carregou")
    M.obj("fc7b93").held_by_color = "Blue" M.obj("fc7b93").setPosition({ 30, 6, 30 }) M.passar(2) vidas(M, 3, 3, nil, "carta na mao de alguem")
end)
T("Bencao de Sansao: +1 de ataque para todos", function(M, FS4) sala(M, "1ec28f") eq((FS4.Combat.getAttackBonus("Blue")), 1, "Blue") eq((FS4.Combat.getAttackBonus("Red")), 1, "Red") por(M, 1, "f198c7") luta(M) ataca(M, 6) eq(hp(M, 1), 6, "2 de dano") end)
T("Bencao do Saque: dobra moedas, loots e tesouros", function(M) sala(M, "1daf45") local c = moedas(M, "Blue") M.G.FS4.Combat.payRewards("Blue", { moedas = 3, tesouros = 1 }, "teste") M.passar(4) eq(moedas(M, "Blue"), c + 6, "moedas") eq(tesouros(M, "Blue"), 2, "tesouros") end)
T("Bencao do Desconto: item da Loja por 5c, so o ativo; o topo continua 10c", function(M, FS4)
    sala(M, "d2c802") encheLoja(M) daMoedas(M, "Blue", 20) daMoedas(M, "Red", 9) eq(FS4.Shop.buySlot(1, "Blue"), true, "comprou") M.passar(2) eq(moedas(M, "Blue"), 15, "5c") FS4.Shop.buyTopDeck("Blue") M.passar(2) eq(moedas(M, "Blue"), 5, "topo 10c") eq(FS4.Shop.buySlot(1, "Red"), false, "fora da vez 10c")
end)
T("Campeoes Brancos e Sombrios: +1 de dado e +1 de ataque", function(M) por(M, 1, COMUM2) luta(M) local r, a = precisa(M), ataque(M) sala(M, "1c6994") eq(precisa(M), r + 1, "dado") sala(M, "ddfc2f") eq(precisa(M), r, "sem dado") eq(ataque(M), a + 1, "ataque") end)
T("Grandeza para os Fracos: menos almas tem +1 de ataque (tambem fora da vez) e ataca mais uma vez", function(M, FS4)
    local n = D(M).attacksRemaining sala(M, "dfb4b2") eq(D(M).attacksRemaining, n + 1, "+1 ataque") eq((FS4.Combat.getAttackBonus("Red")), 1, "Red fora da vez") salva(M) M.passar(2) eq(D(M).attacksRemaining, n + 1, "nao soma de novo")
    daAlma(M, "Blue", ALMA_A) M.passar(2) eq((FS4.Combat.getAttackBonus("Blue")), 0, "Blue tem mais") eq((FS4.Combat.getAttackBonus("Red")), 1, "Red") eq(D(M).attacksRemaining, n, "perdeu o ataque")
end)
T("Pena dos Pobres: um item da Loja por 0c por turno; o topo nao", function(M, FS4)
    sala(M, "8071aa") encheLoja(M) daMoedas(M, "Blue", 10) FS4.Shop.buyTopDeck("Blue") M.passar(2) eq(moedas(M, "Blue"), 0, "topo pago") eq(FS4.Shop.buySlot(1, "Red"), false, "fora da vez") eq(FS4.Shop.buySlot(1, "Blue"), true, "0c") M.passar(2) eq(FS4.Shop.buySlot(1, "Blue"), false, "so um")
    daAlma(M, "Red", ALMA_A) vira(M) daMoedas(M, "Red", 0) eq(FS4.Shop.buySlot(1, "Red"), false, "Red tem mais almas")
end)
T("Cego de Raiva: deve atacar o baralho, e atacar o espaco nao serve", function(M, FS4)
    sala(M, "59c316") eq(preso(M), true, "deve") luta(M, 1) eq(lutando(M), false, "guarda o ataque para o baralho") noTopo(M, "f198c7") atacaTopo(M) eq(lutando(M), true, "atacou o topo") FS4.Combat.endCombat("teste", true) eq(preso(M), false, "cumpriu")
    vira(M) eq(preso(M, "Red"), true, "o proximo tambem") D(M).attacksRemaining = 0 eq(preso(M, "Red"), false, "sem ataque nao prende")
end)
T("Luxuria de Sangue! (Sala): deve atacar e, ao atacar, mais uma vez", function(M, FS4) sala(M, "3471e4") vira(M) eq(preso(M, "Red"), true, "deve") luta(M, 1, "Red") eq(D(M).attacksRemaining, 1, "mais um") FS4.Combat.endCombat("teste", true) eq(preso(M, "Red"), true, "o 2o") luta(M, 1, "Red") FS4.Combat.endCombat("teste", true) eq(preso(M, "Red"), false, "livre") end)
T("Vespera: nem alma bonus, nem carta que vira alma; roubar continua valendo", function(M, FS4)
    sala(M, "081a9a") bonus(M, "a47b4a") daMoedas(M, "Blue", 25) FS4.BonusSouls.checkAll("Blue") M.passar(2) eq(almas(M, "Blue"), 0, "bonus") item(M, "Blue", ITEM_A) FS4.CustomCards.turnCardIntoSoul(ITEM_A, "Blue", "teste") M.passar(2) eq(almas(M, "Blue"), 0, "virar alma")
    daAlma(M, "Red", ALMA_A) efeito(M, "Blue", { kind = "stealSoulGuid", targetGuid = ALMA_A, victimColor = "Red" }) M.passar(2) eq(almas(M, "Blue"), 1, "roubada: nao e ganhar") sala(M, NEUTRA) M.passar(3) eq(almas(M, "Blue"), 2, "a Sala saiu: agora ganha a bonus")
end)
T("Assombracao: qualquer alma ganha pula o turno, sem efeitos de fim; roubada nao", function(M, FS4)
    sala(M, "b38e58") item(M, "Red", ITEM_A) FS4.CustomCards.turnCardIntoSoul(ITEM_A, "Red", "teste") M.passar(2) eq(D(M).skipNextTurn.Red, true, "virou alma") maldicao(M, "Red", "06ddef") daMoedas(M, "Red", 9) passa(M) M.passar(9) eq(D(M).activeColor, "Blue", "voltou") resolveTudo(M) eq(moedas(M, "Red"), 9, "turno pulado nao tem fim")
    efeito(M, "Blue", { kind = "stealSoulGuid", targetGuid = ITEM_A, victimColor = "Red" }) M.passar(1) eq(D(M).skipNextTurn.Blue, nil, "roubada")
end)

-- Dados, ativar, dano e morte --------------------------------------------------------------------------------------------------
T("Bencao do Isaac: 1 e 6 podem ser rolados de novo, quantas vezes sairem; ataque tambem", function(M, FS4)
    sala(M, "374660") por(M, 1, "f198c7") luta(M) rola(M, 1) M.passar(1.5) M.dado = 6 opta(M, "Rolar de novo") M.dado = nil M.passar(1.5) eq(topo(M).rollBase, 6, "novo dado") opta(M, "Deixar") resolve(M) eq(hp(M, 1), 7, "acertou") eq(vida(M, "Blue"), 2, "sem erro")
    rola(M, 3) M.passar(1.5) eq(escolha(M), nil, "3 nao")
end)
T("Bencao do Isaac: quem rolou decide, mesmo fora da vez", function(M) sala(M, "374660") M.dado = 1 M.G.FS4_onDiceRolled({ color = "Red", value = 1 }) M.dado = nil M.passar(1.5) eq(escolha(M), nil, "Blue nao") eq(escolha(M, "Red") ~= nil, true, "Red") end)
T("Chao com Espinhos: rolar 1 fere quem rolou", function(M) sala(M, "d6967c") todosCom(M, 3) dado(M, "Red", 1) M.passar(1) vidas(M, 3, 2) dado(M, "Red", 2) vidas(M, 3, 2) end)
T("Choque Estatico: item fere, tambem com $; personagem nao", function(M, FS4)
    sala(M, "59d77c") daVida(M, "Blue", 5) personagem(M, "Blue") ativa(M, ISAAC) eq(vida(M, "Blue"), 5, "personagem") eq(deitado(M, ISAAC, "Blue"), true, "ativou") item(M, "Blue", ITEM_C) ativa(M, ITEM_C) eq(vida(M, "Blue"), 4, "item") item(M, "Blue", "110acb", 5) FS4.CustomCards.setCounters("110acb", 2) paga(M, "110acb") eq(vida(M, "Blue"), 3, "$ de item")
end)
T("Sombra da Fome: uma habilidade por turno, contando as de $, e um loot", function(M, FS4)
    item(M, "Blue", ITEM_C) ativa(M, ITEM_C) sala(M, "57a51f") item(M, "Blue", "110acb", 5) FS4.CustomCards.setCounters("110acb", 4) paga(M, "110acb") eq(FS4.CustomCards.getCounters("110acb"), 4, "ja ativou antes de a Sala chegar") vira(M) vira(M) paga(M, "110acb") eq(FS4.CustomCards.getCounters("110acb"), 2, "1a") personagem(M, "Blue") ativa(M, ISAAC) eq(deitado(M, ISAAC, "Blue"), false, "2a nao")
    eq(FS4.Stack.registerLootPlay("Blue"), true, "1o loot") eq(FS4.Stack.registerLootPlay("Blue"), false, "2o loot")
end)
T("Respingo: todo dano de jogador em monstro respinga no da esquerda", function(M)
    sala(M, "9a69fd") todosCom(M, 5) por(M, 1, "f198c7") luta(M) ataca(M, 6) vidas(M, 5, 4, 5, "ataque") bate(M, 1, 1, "Green") vidas(M, 4, 4, 5, "bomba de Green") daVida(M, "Red", 0) bate(M, 1, 1, "Blue") vidas(M, 4, 0, 5, "vizinho morto")
end, TRES)
T("Dinheiro Sujo e Espolios de Guerra: cada outro jogador", function(M)
    sala(M, "593995") local b, g = moedas(M, "Blue"), moedas(M, "Green") dano(M, "Red", 9) M.passar(2) eq(moedas(M, "Blue"), b + 4, "Blue") eq(moedas(M, "Green"), g + 4, "Green") sala(M, "fc9eaa") b, g = mao(M, "Blue"), mao(M, "Red") dano(M, "Green", 9) M.passar(2) eq(mao(M, "Blue"), b + 1, "loot Blue") eq(mao(M, "Red"), g + 1, "loot Red")
end, TRES)
T("Gemeos Siameses: quem matou mata outro, obrigatorio e so entre os vivos", function(M, FS4)
    sala(M, "839639") daVida(M, "Green", 0) morre(M, "f198c7", "Red") eq(mira(M, "Blue"), nil, "nao e o ativo") eq(#mira(M, "Red").players, 2, "Blue e Yellow") FS4.CardEngine.closeTargetPicker("Red") eq(mira(M, "Red") ~= nil, true, "obrigatorio") aponta(M, "Yellow", "Red") M.passar(2) eq(vida(M, "Yellow"), 0, "morreu")
end, QUATRO)
T("Sala de Desafios: o jogador ativo rola, mesmo se outro matou; 4-6 da um ataque a fazer", function(M)
    sala(M, "ce6d9c") morre(M, "f198c7", "Red") eq(topo(M).ownerColor, "Blue", "quem rola") local n = D(M).attacksRemaining resolve(M, 3) eq(D(M).attacksRemaining, n, "3 nada") morre(M, COMUM, "Blue") resolve(M, 4) eq(D(M).attacksRemaining, n + 1, "+1") eq(preso(M), true, "deve")
end)
T("Sombra da Guerra: destroi um item antes da pena, e ele sai da lista dela", function(M)
    sala(M, "fb5660") item(M, "Red", ITEM_A, 4) item(M, "Red", ITEM_B, 5) dano(M, "Red", 9) M.G.FS4.CardEngine.closeChoice("Red") eq(#escolha(M, "Red").choices, 2, "obrigatorio") opta(M, "Destruir", "Red") M.passar(1) local pd = D(M).pendingDeaths.Red eq(#pd.items, 1, "resta um na pena") eq(temNaMesa(M, "Red", pd.items[1].guid), true, "e ele esta na mesa")
    M.G.FS4.Combat.destroyItemForDeath("Red", 1) M.passar(2) eq(tesouros(M, "Red"), 0, "os dois")
end)

-- Fim do turno -----------------------------------------------------------------------------------------------------------------
T("Fim do turno: efeitos e limite da mao antes de trocar a Sala, pelo botao e pelo TTS; uma vez so, tambem ao carregar", function(M, FS4)
    sala(M, "7597da") daMoedas(M, "Blue", 9) D(M).monsterDiedThisTurn = true passa(M) eq(D(M).pendingRoomChoice ~= nil, true, "pergunta") eq(moedas(M, "Blue"), 7, "2c antes da pergunta") salva(M) FS4.Rooms.resolveRoomChoice(true, "Blue") M.passar(8) eq(moedas(M, "Blue"), 7, "nao repete") eq(D(M).activeColor, "Red", "passou")
    sala(M, "7597da") daMoedas(M, "Red", 9) D(M).monsterDiedThisTurn = true M.G.Turns.turn_color = "Blue" M.passar(2) eq(D(M).activeColor, "Red", "espera") eq(moedas(M, "Red"), 7, "2c") eq(D(M).pendingRoomChoice ~= nil, true, "pergunta") FS4.Rooms.resolveRoomChoice(false, "Red") M.passar(8) eq(D(M).activeColor, "Blue", "passou") eq(moedas(M, "Red"), 7, "uma vez")
end)
T("Fim do turno: monstro morto pelo efeito de fim tambem deixa trocar a Sala", function(M, FS4) sala(M, NEUTRA) local f = FS4.Rooms.onTurnEnd FS4.Rooms.onTurnEnd = function(c) f(c) D(M).monsterDiedThisTurn = true end passa(M) eq(D(M).pendingRoomChoice ~= nil, true, "pergunta") end)
T("Mao de Alface: descarta 1 loot", function(M) sala(M, "91e2f0") esvazia(M, "Blue") poeMao(M, "Blue", 1) vira(M) eq(mao(M, "Blue"), 0, "descartou") poeMao(M, "Red", 3) passa(M) opta(M, "Descartar", "Red") M.passar(1) eq(mao(M, "Red") <= 3, true, "escolheu") end)
T("Torno Vermelho: com 1 carta ou menos sofre 1", function(M) sala(M, "a210f0") daVida(M, "Blue", 5) esvazia(M, "Blue") poeMao(M, "Blue", 1) M.G.FS4.Rooms.onTurnEnd("Blue") eq(vida(M, "Blue"), 4, "1 carta") poeMao(M, "Blue", 2) M.G.FS4.Rooms.onTurnEnd("Blue") eq(vida(M, "Blue"), 4, "2 cartas") end)
T("Sala do Greed: so item da Loja livra", function(M, FS4)
    sala(M, "ef6f9d") encheLoja(M) daMoedas(M, "Blue", 20) poeMao(M, "Blue", 3) FS4.Shop.buyTopDeck("Blue") M.passar(2) FS4.Rooms.onTurnEnd("Blue") M.passar(1) eq(mao(M, "Blue"), 0, "o topo nao e item da Loja") poeMao(M, "Blue", 2) FS4.Shop.buySlot(1, "Blue") M.passar(2) FS4.Rooms.onTurnEnd("Blue") M.passar(1) eq(mao(M, "Blue") >= 2, true, "comprou da Loja")
end)
T("Teia de Aranha: desativa o personagem", function(M) sala(M, "bd3f5d") personagem(M, "Blue") M.G.FS4.Rooms.onTurnEnd("Blue") M.passar(1) eq(deitado(M, ISAAC, "Blue"), true, "virado") end)

-- Objetivos Sociais! -----------------------------------------------------------------------------------------------------------
T("Objetivos Sociais: 4 de 5 metas liberam a Sala e dao 2 tesouros a cada um", function(M, FS4)
    sala(M, "17b048") encheLoja(M) local R = FS4.Rooms R.discardAndReplace("Blue") M.passar(2) eq(atual(M), "17b048", "presa") D(M).monsterDiedThisTurn = true eq(R.checkEndOfTurnRoomChoice("Blue"), false, "nem pergunta") D(M).monsterDiedThisTurn = false
    for _ = 1, 5 do R.recordSocialGoal("loots") end for _ = 1, 3 do morre(M, COMUM) end daMoedas(M, "Blue", 50) for i = 1, 3 do if i == 2 then FS4.Shop.buyTopDeck("Blue") else FS4.Shop.buySlot(1, "Blue") end M.passar(2.5) end salva(M)
    local r, t, v = moedas(M, "Red"), tesouros(M, "Blue"), tesouros(M, "Red") M.clicarMenu(M.obj("17b048"), "Dar 6", "Blue") M.passar(0.5) aponta(M, "Red") eq(moedas(M, "Red"), r + 6, "deu 6c") M.passar(6) eq(tesouros(M, "Blue"), t + 2, "Blue") eq(tesouros(M, "Red"), v + 2, "Red")
    for _ = 1, 3 do dado(M, "Blue", 6) end M.passar(4) eq(tesouros(M, "Red"), v + 2, "uma vez so") R.discardAndReplace("Blue") M.passar(2) eq(atual(M) ~= "17b048", true, "solta") sala(M, "17b048") eq(R.isRoomLocked(), true, "volta sem anotacoes")
end)

-- Maldicoes --------------------------------------------------------------------------------------------------------------------
T("Maldicoes de fim de turno: Ganancia, Amnesia e Vazio (X almas), e nada com 0 almas", function(M)
    maldicao(M, "Blue", "06ddef") daMoedas(M, "Blue", 9) vira(M) resolveTudo(M) eq(moedas(M, "Blue"), 5, "Ganancia 4c") M.obj("06ddef").setPosition({ 60, 2, 60 })
    maldicao(M, "Red", "98ef48") esvazia(M, "Red") poeMao(M, "Red", 2) vira(M) resolveTudo(M) M.passar(1) eq(mao(M, "Red"), 0, "Amnesia 2 loots") M.obj("98ef48").setPosition({ 60, 2, 64 })
    maldicao(M, "Blue", "08e85e") esvazia(M, "Blue") poeMao(M, "Blue", 2) vira(M) resolveTudo(M) M.passar(1) semJanela(M) eq(mao(M, "Blue"), 2, "0 almas") eq(moedas(M, "Blue"), 5, "0 almas") daAlma(M, "Blue", ALMA_A, 17) daAlma(M, "Blue", ALMA_B, 18) vira(M) esvazia(M, "Blue") poeMao(M, "Blue", 2) vira(M) resolveTudo(M) M.passar(1) eq(moedas(M, "Blue"), 3, "2c") eq(mao(M, "Blue"), 0, "2 loots")
end)
for _, g in ipairs({ "08e85e", "65ccdb", "bf404e", "06ddef" }) do T("Maldicao " .. g .. ": vai para o descarte quando o dono morre", function(M) maldicao(M, "Red", g) dano(M, "Red", 9) M.passar(2) eq(temNaMesa(M, "Red", g), false, "saiu") end) end
T("Maldicao da Dor: 1 de dano no inicio do turno", function(M) maldicao(M, "Red", "53d973") daVida(M, "Red", 2) vira(M) resolveTudo(M) eq(vida(M, "Red"), 1, "dano") end)
T("Maldicao da Empatia: qualquer monstro que morrer, nao importa quem matou", function(M) maldicao(M, "Red", "65ccdb") daMoedas(M, "Red", 5) esvazia(M, "Red") poeMao(M, "Red", 1) morre(M, "f198c7", "Blue") resolveTudo(M) eq(moedas(M, "Red"), 4, "1c") eq(mao(M, "Red"), 0, "1 loot") end)
T("Maldicao do Cego: +1 de dado so no turno do dono, mesmo chegando no meio dele", function(M) por(M, 1, COMUM2) luta(M) local r = precisa(M) maldicao(M, "Red", "bf404e") eq(precisa(M), r, "turno de Blue") M.obj("bf404e").setPosition({ 60, 2, 60 }) M.passar(1) maldicao(M, "Blue", "bf404e") eq(precisa(M), r + 1, "turno do dono") end)
T("Maldicao da Perda: ao morrer, destroi uma alma sua, e a Maldicao sai", function(M)
    maldicao(M, "Red", "de84f6") daAlma(M, "Red", ALMA_A, 17) dano(M, "Red", 9) M.passar(1) if escolha(M, "Red") then opta(M, "Destruir", "Red") end M.passar(2) eq(almas(M, "Red"), 0, "alma destruida") eq(temNaMesa(M, "Red", "de84f6"), false, "Maldicao saiu")
end)

-- Almas Bonus ------------------------------------------------------------------------------------------------------------------
T("Alma da Ganancia e da Gula: 25c e 10 loots, por qualquer caminho", function(M) bonus(M, "a47b4a") daMoedas(M, "Red", 24) M.passar(2) eq(almas(M, "Red"), 0, "24c") daMoedas(M, "Red", 25) M.passar(3) eq(almas(M, "Red"), 1, "25c") bonus(M, "7dc856") poeMao(M, "Blue", 9) M.passar(2) eq(almas(M, "Blue"), 0, "9") poeMao(M, "Blue", 10) M.passar(3) eq(almas(M, "Blue"), 1, "10") end)
T("Alma do Guppy: 2 itens com a marca, tambem recebidos de outro", function(M) bonus(M, "e5e8e2") item(M, "Blue", "33bd1b", 4) M.passar(2) eq(almas(M, "Blue"), 0, "1 item") item(M, "Blue", "e2eef2", 5) M.passar(3) eq(almas(M, "Blue"), 1, "2 itens") end)
T("Alma do Orgulho: um ponto por tesouro ganho (efeito, recompensa, reroll); comprar nao conta", function(M, FS4)
    bonus(M, "46aebd") local function pts() return FS4.CustomCards.getCounters("46aebd") end efeito(M, "Red", { kind = "gainTreasure", amount = 2 }) M.passar(3) eq(pts(), 2, "dois tesouros") FS4.Combat.payRewards("Blue", { tesouros = 1 }, "teste") M.passar(3) eq(pts(), 3, "recompensa")
    daMoedas(M, "Blue", 10) FS4.Shop.buyTopDeck("Blue") M.passar(2) eq(pts(), 3, "compra") item(M, "Red", ITEM_A, 9) efeito(M, "Red", { kind = "rerollItemsOf", picked = { ITEM_A } }) M.passar(3) eq(pts(), 4, "reroll") local b = M.obj("46aebd")._d.botoes[1] eq((b.position[3] or b.position.z) < -1.5, true, "pontos fora do texto") salva(M)
    efeito(M, "Red", { kind = "gainTreasure", amount = 2 }) M.passar(4) eq(almas(M, "Blue"), 1, "o ativo ganha no 6o") eq(almas(M, "Red"), 0, "Red nao")
end)
T("Alma da Ira e de Luxuria: no 6o ponto, o jogador ativo", function(M, FS4)
    bonus(M, "dc8111") FS4.CustomCards.setCounters("dc8111", 4) dano(M, "Red", 9) M.passar(2) eq(FS4.CustomCards.getCounters("dc8111"), 5, "5") eq(almas(M, "Blue"), 0, "ainda nao") local b = M.obj("dc8111")._d.botoes[1] eq((b.position[3] or b.position.z) < -1.5, true, "pontos fora do texto") daVida(M, "Red", 2) M.passar(3) dano(M, "Red", 9) M.passar(3) eq(almas(M, "Blue"), 1, "Ira")
    bonus(M, "f20590") FS4.CustomCards.setCounters("f20590", 5) morre(M, COMUM, "Red") M.passar(3) eq(almas(M, "Blue"), 2, "Luxuria: ativo, nao quem matou")
end)
T("Alma de Inveja e da Preguica: 3a alma e 4 itens; em empate o ativo escolhe entre os que tem menos", function(M)
    bonus(M, "586c41") daAlma(M, "Red", ALMA_A, 17) daAlma(M, "Red", ALMA_B, 18) M.passar(2) eq(mira(M), nil, "2 almas") daAlma(M, "Red", ALMA_C, 19) M.passar(2) eq(#mira(M).players, 2, "Blue e Green") aponta(M, "Green") M.passar(3) eq(almas(M, "Green"), 1, "Green")
    bonus(M, "b80341") for i, g in ipairs({ ITEM_A, ITEM_B, ITEM_C, "e2eef2" }) do item(M, "Red", g, 3 + i) end M.passar(3) eq(#mira(M).players, 2, "Blue e Green") aponta(M, "Blue") M.passar(3) eq(almas(M, "Blue"), 1, "Blue")
end, TRES)

-- Turno pulado: nos 1,1 s ate a vez passar, ninguem age, e nada passa para o turno seguinte -------------------------------------
local LIVRE = "7b3f82" -- A Sereia: em jogo, deixa atacar jogadores
local function pulando(M)
    por(M, 2, LIVRE) encheLoja(M) daMoedas(M, "Red", 20) daMoedas(M, "Blue", 20) poeMao(M, "Red", 1)
    D(M).skipNextTurn.Red = true M.G.FS4_UI_EndTurn(M.Player.Blue)
    for _ = 1, 80 do if D(M).activeColor == "Red" then break end M.passar(0.1) end
    eq(D(M).activeColor, "Red", "preparo: a janela do turno pulado")
end
local function semRestos(M)
    M.passar(8) eq(D(M).activeColor ~= "Red", true, "a vez passou") eq(lutando(M), false, "luta") eq(pilha(M), 0, "Pilha")
    luta(M, 1, D(M).activeColor) eq(lutando(M), true, "quem joga agora ataca normalmente")
end
for _, caso in ipairs({
    { "atacar um espaco", function(M, FS4) luta(M, 1, "Red") eq(lutando(M), false, "luta") rola(M, 6) eq(pilha(M), 0, "rolagem") end },
    { "atacar o topo", function(M, FS4) FS4.Combat.attackTopDeck("Red", 1) eq(D(M).deckAttackedThisTurn == true, false, "ataque") eq(escolha(M, "Red"), nil, "janela") end },
    { "atacar jogador", function(M, FS4) FS4.Combat.startPlayerAttack("Blue", "Red") eq(lutando(M), false, "luta") FS4.PlayerFights.openAttackMenu("Red") semJanela(M, "Red") end },
    { "comprar da Loja", function(M, FS4) eq(FS4.Shop.buySlot(1, "Red"), false, "compra") eq(moedas(M, "Red"), 20, "moedas") end },
    { "comprar o topo", function(M, FS4) eq(FS4.Shop.buyTopDeck("Red"), false, "compra") eq(moedas(M, "Red"), 20, "moedas") end },
    { "jogar loot", function(M, FS4) eq(FS4.Stack.canPlayLoot("Red"), false, "loot") end }
}) do T("Turno pulado: nao da para " .. caso[1], function(M, FS4) pulando(M) caso[2](M, FS4) semRestos(M) end, TRES) end
T("Turno pulado: nao da para pagar a Sala", function(M, FS4)
    sala(M, "e3d4ba") pulando(M) paga(M, "e3d4ba", 1, "Red") eq(moedas(M, "Red"), 20, "moedas") eq(pilha(M), 0, "Pilha")
end, TRES)
T("Turno pulado: carregar no meio dele, com ataque obrigatorio na mesa, nao prende a vez", function(M) sala(M, "59c316") atacaTopo(M) M.G.FS4.Combat.endCombat("teste", true) pulando(M) salva(M) eq(preso(M, "Red"), false, "preso") end, TRES)

T("Nomes e numeros do cadastro iguais aos impressos", function(M, FS4)
    for g, nome in pairs({ ["7597da"] = "Bum-Bo está solto!", ["259a08"] = "Sala de Dados!", ["85b08d"] = "Sala de Dados!!!!!", ["f22bf0"] = "Battle Royale!!!!", ["752abe"] = "Battle Royale!!!!!" }) do eq(FS4.CardsDB[g].nome, nome, g) end
    for _, g in ipairs({ "3471e4", "b93ee4", "1c6994", "141ed4" }) do for _, k in ipairs({ "vida", "ataque", "rolagem", "almas" }) do eq(FS4.CardsDB[g][k], nil, g .. " " .. k) end end
end)

resumo()
