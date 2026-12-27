local settings = downloadOptions or {}
local macroName = 'Exeta Res';
local macroDelay = 100;


macro(macroDelay, macroName, function()
    if g_game.isAttacking() and 
    distanceFromPlayer(g_game.getAttackingCreature():getPosition()) <= 1 and 
    manapercent() > (settings.mana or 30) then
        say(settings.spell or "Exeta Res")
        delay(settings.cooldown or 5000)
    end
end)
