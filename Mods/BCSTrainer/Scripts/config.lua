-- BCSTrainer configuration.
-- Key constants are provided by the UE4SS Lua environment.
-- Change the hotkeys or values here; changes take effect on the next game launch.

return {
    keys = {
        playerNeverBust = Key.F1,   -- toggle: player alcohol max -> 9999
        playerSober = Key.F2,       -- toggle: keep player alcohol current at 0
        famInstantBust = Key.F3,    -- one-shot: bust the bartender immediately
        famFillAlcohol = Key.F4,    -- one-shot: fill bartender alcohol to max
        addCoins = Key.F5,          -- one-shot: add coins (capped by the game)
        addLP = Key.F6,             -- one-shot: add one life point
        printStatus = Key.F7,       -- one-shot: print current status
        disableAll = Key.F8,        -- one-shot: disable all toggles
        glassEsp = Key.F9,          -- toggle: reveal every glass and show hand values
    },
    playerMaxAlcohol = 9999,
    coinAmount = 1000,
    lpAmount = 1,
    tickMs = 200,
    espTickMs = 500,
    espMessageSeconds = 2.0,
    coinLockMax = 999,
}
