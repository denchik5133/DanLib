/***
 *   @addon         DanLib
 *   @component     Help Page
 *   @license       MIT License
 *   @version       1.0.4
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



local DBase = DanLib.Func
local DUtils = DanLib.Utils
local DTable = DanLib.Table
local DMaterials = DanLib.Config.Materials
local DCustomUtils = DanLib.CustomUtils.Create
local _ipairs = ipairs

local HELP = DBase.CreatePage('help')
HELP:SetName(DBase:L('#help'))
HELP:SetOrder(100)
HELP:SetIcon(DMaterials['Info'])
HELP:SetID('help')

function HELP:Create(container)
    local helpPanel = DCustomUtils(container)
    helpPanel:SetSize(container:GetWide() - 150, 0)

    local buttons = { }
    local buttonHeight = DBase:Scale(100)
    local spacing = DBase:Scale(15)

    local function centerHelpPanel()
        local containerWidth = container:GetWide()
        local containerHeight = container:GetTall()
        local helpPanelWidth = helpPanel:GetWide()
        
        local totalHeight = (buttonHeight * 2) + spacing
        helpPanel:SetTall(totalHeight)
        helpPanel:SetPos((containerWidth - helpPanelWidth) / 2, (containerHeight - totalHeight) / 2)

        if (#buttons >= 3) then
            local btnW = helpPanelWidth / 2 - spacing
            buttons[1]:SetSize(btnW, buttonHeight)
            buttons[1]:SetPos((helpPanelWidth - btnW) / 2, 0)
            
            buttons[2]:SetSize(btnW, buttonHeight)
            buttons[2]:SetPos((helpPanelWidth / 2) - btnW - (spacing / 2), buttonHeight + spacing)
            
            buttons[3]:SetSize(btnW, buttonHeight)
            buttons[3]:SetPos((helpPanelWidth / 2) + (spacing / 2), buttonHeight + spacing)
        end
    end

    local function createButton(title, text, buttonFunc)
        local button = DBase.CreateUIButton(helpPanel, {
            background = false,
            hover = false,
            tall = buttonHeight,
            paint = function(sl, w, h)
                sl:ApplyAlpha(0.3, 255)
                DUtils:DrawDualTextWrap(w / 2, h / 2, title, 'danlib_font_20', DBase:Theme('decor', 200 + sl.alpha), text, 'danlib_font_16', DBase:Theme('text', 180 + sl.alpha), TEXT_ALIGN_CENTER, 6, w - 20)
            end,
            click = buttonFunc
        })

        DTable:Add(buttons, button)
        centerHelpPanel()
    end

    createButton('DOCUMENTATION', 'Explore our documentation to find helpful guides, tips and answers to your questions!', function()
        gui.OpenURL('https://ddi-docs.site/')
    end)

    createButton('DISCORD', 'If you need help or want to share your opinions, join the Discord server!', function()
        gui.OpenURL('https://discord.gg/CND6B5sH3j')
    end)

    if DBase.HasPermission(LocalPlayer(), 'Tutorial') then
        createButton('TUTORIAL', 'Forgot how to do something? Click here to go back to the tutorial and start again!', function()
            DBase:QueriesPopup(DBase:L('#tutorial.reset'), DBase:L('#tutorial.reset.description'), nil, function()
                DanLib.BaseMenu:Toggle()
                DBase:TutorialDelete('DanLib.TutorialCompleted')
            end)
        end)
    end

    if (#buttons < 3) then
        for k, v in _ipairs(buttons) do
            v:SetSize(helpPanel:GetWide(), buttonHeight)
            v:SetPos(0, (k - 1) * (buttonHeight + spacing))
        end
    end

    DBase:TutorialSequence('DanLib', 'settings', 'open_help')
end
