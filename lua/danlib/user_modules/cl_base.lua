/***
 *   @addon         DanLib
 *   @component     Module User Settings Base
 *   @license       MIT License
 *   @version       1.0.1
 *   @release_date  10/04/2023
 *   @author        denchik, CastleKeeper
 *
 *   @contact       
 *                  Discord: denchik_gm
 *                  Steam: https://steamcommunity.com/profiles/76561199493672657/
 *                  GitHub: https://github.com/denchik5133
 *                
 *   @description   Universal library for GMod Lua, combining all the necessary features to simplify script development. 
 *                  Avoid code duplication and speed up the creation process with this powerful and convenient library.
 */



local BASE = DanLib.CreateUserModule('BASE')
BASE:SetTitle('Base')
    :SetIcon('5DdEMRb')
    :SetDescription('Basic client-side settings for the game')
    :SetColor(Color(255, 165, 0))
    :SetSortOrder(1)

-- Add some example configuration options
BASE:AddOption('OpenMenu', 'Open menu', 'Choose the key that opens the DanLib menu.', DanLib.Type.Key, 0)
BASE:AddOption('ChatCommand', 'Chat command', 'Choose your personal chat command for opening the DanLib menu. Do not include !.', DanLib.Type.String, 'danlibmenu')
    :SetValidation(function(value)
        return value == '' or (#value <= 64 and string.match(value, '^[A-Za-z]+$') ~= nil), 'Use English letters only; leave blank to disable the chat command.'
    end)
BASE:AddOption('ShowParticles', 'Particles', 'The particles interact with mouse movements to create visual effects.', DanLib.Type.Bool, true)

-- Register the module
BASE:Register()
