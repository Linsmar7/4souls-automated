-- Cenarios da parte 1 com o save compilado e os scripts REAIS dos contadores (ver mesa_real.lua).
-- MUTACAO (opcional): quebra uma regra de proposito para provar que os testes conseguem falhar.
local SACO, CANTIL, BUMBO = "120f83", "f9787b", "c35204"
local ok, falhas = 0, 0
local opcoes = {}

local function T(nome, f)
    local M = MESA.nova(opcoes)
    M.comecar("Blue")
    local certo, e = pcall(f, M, M.G.FS4)
    if certo then M.passar(3) end
    if certo and #M.erros > 0 then certo, e = false, M.erros[1] end
    if certo then ok = ok + 1 else falhas = falhas + 1 end
    if not opcoes.quieto then print((certo and "ok    " or "FALHA ") .. nome .. (certo and "" or "  -> " .. tostring(e))) end
end
local function eq(a, b, m) if a ~= b then error((m or "valor") .. " = " .. tostring(a) .. ", esperado " .. tostring(b), 2) end end
local function passarVez(M) M.G.FS4_UI_EndTurn(M.Player[M.G.FS4.State.data.activeColor]) M.passar(5) end

local TESTES = {
    { "save carrega sem erro e os contadores reais respondem", function(M, FS4)
        for _, c in ipairs({ "Blue", "Red" }) do
            eq(FS4.TableAPI.getLife(c), 2, "vida " .. c)
            eq(M.mostra(c, "Vida"), "2", "coracao " .. c)
            eq(M.mostra(c, "Ataque"), "1", "espadinha " .. c)
        end
        local antes = tonumber(M.mostra("Blue", "Moedas"))
        FS4.TableAPI.changeCoins("Blue", 3)
        eq(M.mostra("Blue", "Moedas"), tostring(antes + 3), "moedas na tela")
    end },
    { "Saco de Pancadas: ferido, o coracao volta para 4 no fim do turno", function(M, FS4)
        M.darItem("Blue", 4, SACO) M.passar(3)
        eq(M.mostra("Blue", "Vida"), "4", "ao entrar")
        FS4.CardEngine.dealNonCombatDamageToPlayer("Blue", 3, "teste") M.passar(1)
        eq(M.mostra("Blue", "Vida"), "1", "ferido")
        passarVez(M)
        eq(FS4.State.data.activeColor, "Red", "vez")
        eq(M.mostra("Blue", "Vida"), "4", "depois do fim do turno")
    end },
    { "Saco de Pancadas: morto, o coracao gira de volta e mostra 4", function(M, FS4)
        M.darItem("Blue", 4, SACO) M.passar(3)
        FS4.CardEngine.dealNonCombatDamageToPlayer("Blue", 9, "teste") M.passar(2)
        eq(M.mostra("Blue", "Vida"), "", "coracao apagado")
        FS4.Combat.closeDeathAssistant("Blue", true) M.passar(6)
        eq(M.mostra("Blue", "Vida"), "4", "depois do fim do turno")
    end },
    { "Saco de Pancadas: morrer e passar a vez na mesma hora (coracao ainda girando)", function(M, FS4)
        M.darItem("Blue", 4, SACO) M.passar(3)
        FS4.CardEngine.dealNonCombatDamageToPlayer("Blue", 9, "teste")
        FS4.Combat.closeDeathAssistant("Blue", true) M.passar(6)
        eq(M.mostra("Blue", "Vida"), "4", "depois do fim do turno")
    end },
    { "Saco de Pancadas: opcao de atacar no menu, e a luta anda pelo clique", function(M, FS4)
        local saco = M.darItem("Red", 4, SACO) M.passar(3)
        eq(M.clicarMenu(saco, "Atacar este item", "Blue"), true, "opcao no menu")
        eq(FS4.Combat.isActive(), true, "luta")
        local antes = tonumber(M.mostra("Blue", "Moedas"))
        M.dado = 6
        for _ = 1, 2 do FS4.Combat.rollAttackDie("Blue") FS4.Stack.resolveTop("Blue") M.passar(1) end
        eq(FS4.Combat.isActive(), false, "acabou")
        eq(M.mostra("Blue", "Moedas"), tostring(antes + 5), "recompensa")
    end },
    { "Cantil Vazio: a espadinha muda quando a mao fica vazia", function(M, FS4)
        for _, c in ipairs(M.Player.Blue.getHandObjects()) do FS4.TableAPI.discardCard(c, "LOOT", true) end
        FS4.TableAPI.changeCoins("Blue", 5) M.passar(1)
        FS4.TableAPI.drawLootToPlayer("Blue", 1, nil, true) M.passar(1)
        M.darItem("Blue", 4, CANTIL) M.passar(3)
        eq(M.mostra("Blue", "Ataque"), "1", "com 1 carta")
        FS4.TableAPI.discardCard(M.Player.Blue.getHandObjects()[1], "LOOT", true) M.passar(2.5)
        eq(#M.Player.Blue.getHandObjects(), 0, "mao")
        eq(M.mostra("Blue", "Ataque"), "2", "mao vazia")
        FS4.TableAPI.drawLootToPlayer("Blue", 1, nil, true) M.passar(2.5)
        eq(M.mostra("Blue", "Ataque"), "1", "comprou de novo")
    end },
    { "Bum-Bo!: marcador Nv acima da borda da carta", function(M, FS4)
        local carta = M.darItem("Blue", 4, BUMBO) M.passar(2)
        FS4.TableAPI.changeCoins("Blue", 2) FS4.CardButtons.refreshAll() M.passar(1)
        local b = carta.getButtons()
        eq(b and #b, 1, "botoes")
        eq(b[1].label, "Nv: 2", "texto")
        local bordaDeBaixo = -b[1].position[3] - b[1].height / 1000
        eq(bordaDeBaixo >= 1.55, true, "borda de baixo do marcador (" .. bordaDeBaixo .. ") fora da carta")
    end },
    { "espadinha igual ao dano tirado do monstro (contador de monstro real)", function(M, FS4)
        FS4.State.data.tempAttackBonusByColor.Blue = 1
        M.porMonstro(1, "f198c7") M.passar(3) -- 8 de vida, 3+
        FS4.HUD.refreshAll()
        local mostra = tonumber(M.mostra("Blue", "Ataque"))
        M.dado = 5
        FS4.Combat.startAttack(1, "Blue") FS4.Combat.rollAttackDie("Blue") FS4.Stack.resolveTop("Blue") M.passar(1)
        eq(mostra, 2, "espadinha")
        eq(M.obj("902fb6").getVar("val"), 8 - mostra, "vida do monstro")
    end },
    { "girar o personagem 90 graus ativa e entra na Pilha", function(M, FS4)
        local guid
        for g, c in M.G.pairs(FS4.CardsDB) do if c.tipo == "PERSONAGEM" and c.nome == "Isaac" then guid = g break end end
        local p = M.darItem("Blue", 1, guid) M.passar(2)
        M.girar(p, "Blue") M.passar(1)
        eq(FS4.Stack.count() + (FS4.State.data.lootPlaysMax - 1) > 0, true, "efeito")
    end },
    { "salvar e carregar no meio da luta", function(M, FS4)
        M.porMonstro(1, "f198c7") M.passar(3)
        M.dado = 5
        FS4.Combat.startAttack(1, "Blue")
        local texto = M.G.onSave()
        eq(type(texto), "string", "save")
        M.G.onLoad(texto) M.passar(4)
        eq(FS4.Combat.isActive(), true, "luta continua")
        FS4.Combat.rollAttackDie("Blue") FS4.Stack.resolveTop("Blue") M.passar(1)
        eq(M.obj("902fb6").getVar("val"), 7, "vida do monstro")
    end },
}

for _, t in ipairs(TESTES) do T(t[1], t[2]) end
print(ok .. " ok, " .. falhas .. " falhas")
if falhas > 0 then error(falhas .. " teste(s) falharam", 0) end

-- ----------------------------------------------------------------------------
-- Prova de que os testes falham: quebra uma regra numa copia em memoria e espera uma falha
-- ----------------------------------------------------------------------------
if ARGS[1] ~= "mutacao" then return end
local MUTACOES = {
    { "Bonus de vida nao volta no fim do turno", 'FS4.Notifier.guard("Bonus de vida", FS4.TreasuresExtra.restoreLifeBonus)', "" },
    { "Sem nova tentativa quando o coracao esta girando", "if TExtra.getLifeBonus(color) == bonus and (life == 0 or life == 2) then", "if false then" },
    { "Menu de atacar nao e criado", "then CardButtons.attachAttackContextMenu(obj) end", "then end" },
    { "Marcador Nv em cima do texto", "{ 0, 0.28, -1.73 }", "{ 0, 0.28, -1.18 }" },
    { "Espadinha nao acompanha a mao", "if getObjectFromGUID(EMPTY_VESSEL) or getObjectFromGUID(BUMBO) then FS4.Combat.refreshAttackCounters() end", "" },
    { "Tela nao atualiza a espadinha", "then FS4.Combat.refreshAttackCounters() end", "then end" },
    { "Luta ignora o bonus da espadinha", "FS4.TableAPI.getAttack(attackerColor) + atkBonus", "FS4.TableAPI.getAttack(attackerColor)" },
}
print("\nMUTACOES (cada regra quebrada tem de ser percebida):")
local escaparam = 0
for _, m in ipairs(MUTACOES) do
    ok, falhas = 0, 0
    opcoes = { quieto = true, trocar = function(src)
        local i, j = src:find(m[2], 1, true)
        if not i then error("trecho da mutacao nao existe mais no codigo: " .. m[1], 0) end
        return src:sub(1, i - 1) .. m[3] .. src:sub(j + 1)
    end }
    for _, t in ipairs(TESTES) do T(t[1], t[2]) end
    print((falhas > 0 and "percebida " or "ESCAPOU   ") .. m[1] .. " (" .. falhas .. " teste(s) falharam)")
    if falhas == 0 then escaparam = escaparam + 1 end
end
if escaparam > 0 then error(escaparam .. " mutacao(oes) escaparam", 0) end
