/***
 *   @addon         DanLib
 *   @component     SV Commands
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



local DNet = DanLib.Net
local DHook = DanLib.Hook
local DConcommand = DanLib.Concommand

DConcommand:Add('danlibmenu', function(pPlayer)
    DNet:Open('DanLib:BaseMenu'):Send(pPlayer)
end)

local playerChatCommands = { }

DNet:On('DanLib:SetChatCommand', function(_, pPlayer)
    if (not IsValid(pPlayer) or not pPlayer:IsPlayer()) then
        return
    end

    local command = string.lower(string.Trim(DNet:Str() or ''))
    if (#command > 64 or not string.match(command, '^[a-z]*$')) then
        return
    end

    playerChatCommands[pPlayer] = (command ~= '') and command or nil
end)

DHook:Add('PlayerSay', 'DanLib.hooksOpenConfig', function(pPlayer, text)
    local command = playerChatCommands[pPlayer]
    if (not command or text:lower():sub(1, 1) ~= '!' or text:lower():sub(2, #command + 1) ~= command) then
        return
    end
    
    DNet:Open('DanLib:BaseMenu'):Send(pPlayer)
    return ''
end)

DHook:Add('PlayerDisconnected', 'DanLib.ClearChatCommand', function(pPlayer)
    playerChatCommands[pPlayer] = nil
end)

DConcommand:Add('ddi_player_coordinates', function(pPlayer)
    local pos, ang = pPlayer:GetPos(), pPlayer:GetAngles()
    pPlayer:PrintMessage(HUD_PRINTCONSOLE, string.format('{pos = Vector(%g, %g, %g), ang = Angle(%g, %g, %g)},', pos.x, pos.y, pos.z, ang.x, ang.y, ang.z))
end)