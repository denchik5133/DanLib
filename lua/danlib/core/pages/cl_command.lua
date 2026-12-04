/***
 *   @addon         DanLib
 *   @component     Command Page
 *   @license       MIT License
 *   @version       2.2.0
 *   @release_date  10/04/2023
 *   @author        denchik, CastleKeeper
 *
 *   @description   Searchable command directory with access-aware visibility.
 */



local DBase = DanLib.Func
local DUtils = DanLib.Utils
local DTimer = DanLib.Timer
local DTable = DanLib.Table
local DCustomUtils = DanLib.CustomUtils.Create

local _type = type
local _pairs = pairs
local _Color = Color
local _find = string.find
local _lower = string.lower
local _Trim = string.Trim
local _tostring = tostring
local _LocalPlayer = LocalPlayer
local _IsValid = IsValid
local _ipairs = ipairs

local _TEXT_ALIGN_LEFT = TEXT_ALIGN_LEFT
local _TEXT_ALIGN_CENTER = TEXT_ALIGN_CENTER

local COMMAND = DBase.CreatePage('commands')
COMMAND:SetName(DBase:L('#chat.commands'))
COMMAND:SetOrder(3)
COMMAND:SetIcon('5Rr8I1N')
COMMAND:SetID('commands')

local function _ScheduleRefresh(panel)
    panel._commandRefreshRevision = (panel._commandRefreshRevision or 0) + 1
    local revision = panel._commandRefreshRevision
    DTimer:Simple(0.12, function()
        if (panel:IsValid() and panel._commandRefreshRevision == revision) then
            panel:Refresh()
        end
    end)
end

local function _GetCommandRows(pPlayer, searchText)
    local rows = { }
    local registry = DanLib.Temp and DanLib.Temp.Command or { }
    local hasSearch = searchText ~= ''

    for registryName, command in _pairs(registry) do
        if (_type(command) == 'table' and _type(command.CanRun) == 'function' and command:CanRun(pPlayer)) then
            local commandName = _type(command.command) == 'string' and command.command or _tostring(registryName or '')
            local description = _type(command.description) == 'string' and command.description or ''
            local searchableText = _lower('/' .. commandName .. ' ' .. commandName .. ' ' .. description)

            if (not hasSearch or _find(searchableText, searchText, 1, true)) then
                local accessLabel = 'Restricted'
                if (_type(command.GetAccessLabel) == 'function') then
                    accessLabel = command:GetAccessLabel()
                end

                rows[#rows + 1] = {
                    name = commandName,
                    description = description,
                    access = accessLabel
                }
            end
        end
    end

    DTable:Sort(rows, function(a, b)
        return _lower(a.name) < _lower(b.name)
    end)

    return rows
end

function COMMAND:Create(container)
    local PANEL = DCustomUtils(container)
    PANEL:Pin()
    PANEL:ApplyEvent('FillPanel', function(self)
        local searchWide = DBase:Scale(240)
        local header = DCustomUtils(self)
        header:PinMargin(TOP, nil, nil, nil, 12)
        header:SetTall(46)
        header.icon = 32
        header:ApplyBackground(DBase:Theme('secondary_dark'), 6)
        header:ApplyEvent(nil, function(sl, w, h)
            DUtils:DrawSquareWithIcon(10, h / 2 - sl.icon / 2, _Color(36, 47, 61), sl.icon, '5Rr8I1N', 6)
            DUtils:DrawDualText(54, h / 2, DBase:L('#chat.commands'), 'danlib_font_18', DBase:Theme('decor'), DBase:L('#chat.commands.description'), 'danlib_font_16', DBase:Theme('text'), _TEXT_ALIGN_LEFT, nil, w - searchWide - 82)
        end)

        local dockMargin = (header:GetTall() - 30) * 0.5
        self.textEntry = DBase.CreateTextEntry(header, {
            dock = { RIGHT, dockMargin },
            icon = DanLib.Config.Materials['Search'],
            wide = 235,
            placeholder = DBase:L('#search'),
            onChange = function()
                _ScheduleRefresh(self)
            end
        })

        self.Scroll = DBase.CreateUIScroll(self)
        self.Scroll:Pin()
        self:Refresh()
    end)

    PANEL:ApplyEvent('Refresh', function(self)
        if (not self.Scroll:IsValid() or not self.textEntry:IsValid()) then
            return
        end

        self.Scroll:Clear()
        local pPlayer = _LocalPlayer()
        if (not _IsValid(pPlayer)) then
            return
        end

        local searchText = _lower(_Trim(self.textEntry:GetValue() or ''))
        local rows = _GetCommandRows(pPlayer, searchText)
        local colorBG = DBase:Theme('secondary_dark')
        local colorTitle = DBase:Theme('title')
        local colorText = DBase:Theme('text', 190)
        local colorGreen = _Color(39, 174, 96)
        local colorMuted = DBase:Theme('text', 125)
        local publicLabel = DBase:L('#command.access.public')
        local noResults = (searchText ~= '') and DBase:L('#command.search.empty') or DBase:L('#command.none.available')

        if (#rows == 0) then
            local emptyState = DCustomUtils(self.Scroll)
            emptyState:PinMargin(TOP, nil, nil, 2, DBase:Scale(12))
            emptyState:SetTall(DBase:Scale(64))
            emptyState:ApplyText(noResults, 'danlib_font_20', nil, nil, colorMuted, _TEXT_ALIGN_CENTER, _TEXT_ALIGN_CENTER)
            return
        end

        for _, entry in _ipairs(rows) do
            local displayName = '/' .. entry.name
            local description = entry.description
            if (description == '') then
                description = DBase:L('#no.information.available')
            end
            local descriptionWidth = self.Scroll:GetWide() - 28
            local cleanDescription = DUtils:CleanMarkupText(description)
            local descriptionMarkup = DUtils:CreateMarkup(cleanDescription, 'danlib_font_16', colorText, descriptionWidth)
            local descriptionHeight = descriptionMarkup:GetHeight()

            DBase.CreateUIButton(self.Scroll, {
                background = false,
                hover = false,
                dock_indent = { TOP, nil, nil, 4, 6 },
                tall = 34 + descriptionHeight,
                tooltip = { DBase:L('#copy') },
                paint = function(sl, w, h)
                    DUtils:DrawRoundedBox(0, 0, w, h, colorBG)
                    DUtils:DrawTextCard(12, 16, displayName, {
                        font = 'danlib_font_16',
                        anchor = 'left',
                        paddingY = 1,
                        backgroundColor = DBase:GetColor('Green', 20),
                        textColor = DBase:GetColor('Green'),
                        outlineColor = DBase:GetColor('Green', 30),
                        centerY = true,
                        panel = sl
                    })
                    DUtils:DrawParseText(description, 'danlib_font_16', 14, 30, colorText, TEXT_ALIGN_LEFT, TEXT_ALIGN_LEFT, w - 14, TEXT_ALIGN_LEFT)
                end,
                click = function()
                    DBase:ClipboardText('/' .. entry.name)
                    DBase:TutorialSequence('DanLib', 'chat_commands', 'copy_command')
                end
            })
        end
    end)

    PANEL:FillPanel()
    DBase:TutorialSequence('DanLib', 'dashboard', 'chat_commands_opened')
end
