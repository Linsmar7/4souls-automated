-- ============================================================================
-- 10r_board_watch.lua — Comprar, dar ou mover cartas a mao nao avisa o mod: uma vez por segundo, confere o que mudou na mesa
-- ============================================================================

FS4 = FS4 or {}

do
    local BoardWatch = {}
    local Common = FS4.Common
    local D = Common.data

    function BoardWatch.tick()
        if not D().started then return end
        FS4.TableAPI.withScanCache(function()
            FS4.MaxLife.watch()
            if FS4.CombatPassives.changesAttack() then FS4.Combat.refreshAttackCounters() end
            FS4.MonsterSlotEffects.watchSetAttacks()
            FS4.ItemCopies.watchGold()
            FS4.MonsterSlotEffects.watchBalls()
            FS4.TurnPassives.grantLate()
            FS4.ItemCopies.watchTemporary()
        end)
    end

    FS4.BoardWatch = BoardWatch
end
