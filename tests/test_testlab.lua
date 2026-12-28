-- Roda os 8 cenarios visuais do TestLab na mesa simulada e acusa os passos que dao erro (o TestLab engole).
--   python scripts/build_mod.py --testlab
--   SAVE=dist/TS_Save_FourSouls_TestLab.json python tests/run_real.py test_testlab.lua
local falhas = 0
for id = 1, 8 do
    local passos, erros = 0, {}
    local M = MESA.nova({ semente = id, jogadores = { "Blue", "Red", "Green", "Yellow" }, trocar = function(src)
        local i, j = src:find("pcall(st.fn)", 1, true)
        if not i then error("este save nao tem o TestLab", 0) end
        return src:sub(1, i - 1) .. "TESTLAB_PASSO(st.fn)" .. src:sub(j + 1)
    end })
    M.G.TESTLAB_PASSO = function(f)
        passos = passos + 1
        local ok, e = pcall(f)
        if not ok then erros[#erros + 1] = "passo " .. passos .. ": " .. tostring(e) end
        return ok, e
    end
    M.G.FS4.TestLab.setSpeed(0.9)
    M.G.FS4.TestLab.runScenario(id)
    M.passar(60)
    for _, e in ipairs(M.erros) do erros[#erros + 1] = e end
    print(string.format("%s cenario %d: %d passos", #erros == 0 and passos > 0 and "ok    " or "FALHA ", id, passos))
    for i = 1, math.min(#erros, 5) do print("    " .. erros[i]) end
    if #erros > 0 or passos == 0 then falhas = falhas + 1 end
end
if falhas > 0 then error(falhas .. " cenario(s) do TestLab com erro", 0) end
