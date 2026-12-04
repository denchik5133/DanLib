/***
 *   @addon         DanLib
 *   @component     File util
 *   @license       MIT License
 *   @version       2.0.2
 *   @release_date  10/04/2023
 *   @author        denchik, CastleKeeper
 *
 *   @contact       
 *                  Discord: denchik_gm
 *                  Steam: https://steamcommunity.com/profiles/76561199493672657/
 *                  GitHub: https://github.com/denchik5133
 *
 *   @description   Interactive welcome tutorial
 */



-- LOCALIZATION
local DBase = DanLib.Func
local DHook = DanLib.Hook
local DUtils = DanLib.Utils
local DTable = DanLib.Table
local DTimer = DanLib.Timer
local DFileUtil = DanLib.FileUtil
local DNetworkUtil = DanLib.NetworkUtil
local DCustomUtils = DanLib.CustomUtils.Create
local DVersionControl = DanLib.VersionControl

local _Lerp = Lerp
local _pairs = pairs
local _ipairs = ipairs
local _osTime = os.time
local _osDate = os.date
local _IsValid = IsValid
local _mathAbs = math.abs
local _mathCeil = math.ceil
local _mathClamp = math.Clamp
local _mathMax = math.max
local _mathMin = math.min
local _mathRound = math.Round
local _FrameTime = FrameTime
local _CurTime = CurTime
local _type = type
local _tostring = tostring
local _Color = Color
local _ColorAlpha = ColorAlpha
local _GetHostName = GetHostName
local _drawDrawText = draw.DrawText
local _drawSimpleText = draw.SimpleText
local _strformat = string.format
local _strlower = string.lower

local function _smoothStep(value)
    value = _mathClamp(value, 0, 1)
    return value * value * (3 - 2 * value)
end

local function _animationFraction(speed)
    return _mathClamp(_FrameTime() * speed, 0, 1)
end

-- CONSTANTS
local POPUP_WIDTH = 550
local POPUP_HEIGHT = 500
local ANIM_SPEED = 3

-- colors
local COLOR_BG = _Color(14, 22, 33, 180)
local COLOR_TEXT = _Color(220, 221, 225)
local COLOR_SEPARATOR = _Color(255, 255, 255, 20)
local COLOR_MUTED = _Color(180, 190, 200)
local COLOR_PROGRESS_TRACK = _Color(255, 255, 255, 24)
local COLOR_DESCRIPTION_PANEL = _Color(30, 40, 55, 150)

-- A SYSTEM FOR ADDING PARTICIPANTS
local TEAM_MEMBERS = {
    {
        steamID = DanLib.Author,
        role = DBase:L('#welcome.role.lead'),
        roleColor = _Color(0, 151, 230),
        gradientStart = _Color(255, 140, 0),
        gradientEnd = _Color(0, 151, 230),
        buttons = {
            { color = _Color(88, 101, 242), text = 'Discord', link = 'https://discord.gg/CND6B5sH3j' },
            { color = _Color(36, 41, 46), text = 'GitHub', link = 'https://github.com/denchik5133' },
            { color = _Color(23, 121, 186), text = 'Steam', link = 'https://steamcommunity.com/profiles/76561199493672657/' },
            { color = _Color(255, 69, 0), text = 'Youtube', link = 'https://www.youtube.com/@denchik3506' }
        },
    },
    {
        steamID = '76561199493672657',
        role = DBase:L('#welcome.role.lead'),
        roleColor = _Color(0, 151, 230),
        gradientStart = _Color(27, 188, 242),
        gradientEnd = _Color(251, 52, 114),
        buttons = {
            { color = _Color(23, 121, 186), text = 'Steam', link = 'https://steamcommunity.com/profiles/76561199493672657/' }
        },
    },
    {
        steamID = '76561198000000000',
        role = DBase:L('#welcome.role.tester'),
        roleColor = _Color(76, 175, 80),
        gradientStart = _Color(76, 175, 80),
        gradientEnd = _Color(67, 156, 242),
        buttons = {
            { color = _Color(23, 121, 186), text = 'Steam', link = 'https://steamcommunity.com/profiles/76561198000000000/' }
        }
    }
}

--- Checks the relevance of the cached version of DanLib
-- @param callback (function): The callback function with the result (latestVersion, isUpToDate, isChecking)
local function _checkVersion(callback)
    if (not DVersionControl or not DVersionControl.CheckForUpdates) then
        callback(nil, nil, false)
        return
    end

    DVersionControl:CheckForUpdates('DanLib', function(hasUpdate, latestVersion, downloadURL, error, isChecking)
        if (isChecking) then
            callback(nil, nil, true)
            return
        end

        local isUpToDate = latestVersion ~= nil and not hasUpdate
        callback(latestVersion, isUpToDate, false)
    end)
end

-- GLOBAL VARIABLES
local currentWidth = DBase:GetSize(POPUP_WIDTH)
local currentHeight = DBase:GetSize(POPUP_HEIGHT)

local function UpdateScreenSize()
    currentWidth = DBase:GetSize(POPUP_WIDTH)
    currentHeight = DBase:GetSize(POPUP_HEIGHT)
end
DHook:Add('OnScreenSizeChanged', 'DanLib.WelcomeResize', UpdateScreenSize)

--- THE FILE SYSTEM
local function GetSafeHostname()
    local hostname = _GetHostName()
    local safeName = hostname:gsub('[^%w%s%-_]', ''):gsub('%s+', '_'):lower()

    if (#safeName > 64) then
        safeName = safeName:sub(1, 64)
    end

    if (safeName == '') then
        safeName = 'server_' .. DNetworkUtil:CRC(hostname)
    end

    return safeName
end

local function _getWelcomeFileName()
    return 'danlib/welcome_' .. GetSafeHostname() .. '.txt'
end

local function _wasTutorialShown()
    local welcomeFile = _getWelcomeFileName()
    if (not DFileUtil:Exists(welcomeFile)) then
        return false
    end

    local content = DFileUtil:Read(welcomeFile) or ''
    if (not content:find(_GetHostName(), 1, true)) then
        return false
    end

    return true
end

local function _saveWelcomeFlag(completed)
    local welcomeFile = _getWelcomeFileName()
    local currentLang = DanLib.CONFIG.BASE.Languages or 'English'
    local content = _strformat('Server: %s\nTimestamp: %s\nCompleted: %s\nVersion: %s\nLanguage: %s', _GetHostName(), _osDate('%Y-%m-%d %H:%M:%S'), completed and 'Yes' or 'Skipped', DanLib.Version or '3.1.0', currentLang)
    DFileUtil:Write(welcomeFile, content)
    DBase:Print('Tutorial ' .. (completed and 'completed' or 'skipped'))
end

--- TUTORIAL STEPS
local TUTORIAL_STEPS = {
    { -- STEP 1: Welcome
        title = DBase:L('#welcome.step1.title'),
        lines = {
            { text = DBase:L('#welcome.step1.line1') },
            { text = '' },
            { text = DBase:L('#welcome.step1.line2') },
            { text = DBase:L('#welcome.step1.line3') },
            { text = DBase:L('#welcome.step1.line4') },
            { text = DBase:L('#welcome.step1.line5') },
            { text = '' },
            { text = DBase:L('#welcome.step1.line6') },
            { text = DBase:L('#welcome.step1.line7') },
            { text = '' },
            { text = DBase:L('#welcome.step1.line8') }
        },
        buttons = {
            back = DBase:L('#welcome.button.skip'),
            next = DBase:L('#welcome.button.start')
        }
    },
    { -- STEP 2: About Authors
        title = DBase:L('#welcome.step2.title'),
        lines = {
            { text = DBase:L('#welcome.step2.line1') },
            { text = '' },
            { text = DBase:L('#welcome.step2.line2') },
            { text = DBase:L('#welcome.step2.line3') }
        },
        animation = false,
        interactive = function(parent, settings)
            -- VERSION VERIFICATION PANEL
            local versionPanel = DCustomUtils(parent)
            versionPanel:PinMargin(TOP, nil, nil, nil, 8)
            versionPanel:SetTall(80)
            versionPanel.alpha = 0
            versionPanel.latestVersion = nil
            versionPanel.isUpToDate = nil
            versionPanel.isChecking = true
            local panelColor = _Color(32, 42, 58, 0)
            local titleColor = DBase:Theme('title')
            local versionColor = DBase:GetColor('Blue')
            local mutedColor = _Color(113, 128, 147)
            local checkingColor = _Color(255, 165, 0)
            local currentColor = DBase:GetColor('Green')
            local updateColor = DBase:GetColor('DarkOrange')
            local unavailableColor = _Color(180, 180, 180)
            local titleDrawColor = _Color(titleColor.r, titleColor.g, titleColor.b, 0)
            local versionDrawColor = _Color(versionColor.r, versionColor.g, versionColor.b, 0)
            local mutedDrawColor = _Color(mutedColor.r, mutedColor.g, mutedColor.b, 0)
            local checkingDrawColor = _Color(checkingColor.r, checkingColor.g, checkingColor.b, 0)
            local currentDrawColor = _Color(currentColor.r, currentColor.g, currentColor.b, 0)
            local updateDrawColor = _Color(updateColor.r, updateColor.g, updateColor.b, 0)
            local unavailableDrawColor = _Color(unavailableColor.r, unavailableColor.g, unavailableColor.b, 0)
            local currentVersion = 'v' .. _tostring(DanLib.Version or '3.0.0')

            -- CALLING THE CACHING FUNCTION
            _checkVersion(function(latestVersion, isUpToDate, isChecking)
                if (not _IsValid(versionPanel)) then 
                    return
                end

                versionPanel.latestVersion = latestVersion
                versionPanel.isUpToDate = isUpToDate
                versionPanel.isChecking = isChecking
            end)
            
            versionPanel:ApplyEvent(nil, function(sl, w, h)
                sl.alpha = _Lerp(_animationFraction(ANIM_SPEED), sl.alpha, 255)
                panelColor.a = sl.alpha
                titleDrawColor.a = sl.alpha
                versionDrawColor.a = sl.alpha
                mutedDrawColor.a = sl.alpha
                checkingDrawColor.a = sl.alpha
                currentDrawColor.a = sl.alpha
                updateDrawColor.a = sl.alpha
                unavailableDrawColor.a = sl.alpha
                DUtils:DrawRoundedBox(0, 0, w, h, panelColor)
                
                local leftX = 15
                local rightX = w - 15
                
                -- Name and version
                local line1Y = 8
                _drawSimpleText(DanLib.AddonsName or DBase:L('#welcome.version.default.name'), 'danlib_font_18', leftX, line1Y, titleDrawColor, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
                _drawSimpleText(currentVersion, 'danlib_font_18', rightX, line1Y, versionDrawColor, TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)

                -- Author and release date
                local line2Y = 32
                _drawSimpleText(DBase:L('#welcome.version.released'), 'danlib_font_18', leftX, line2Y, mutedDrawColor, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
                _drawSimpleText(DanLib.ReleaseDate or '10/4/2023', 'danlib_font_18', rightX, line2Y, mutedDrawColor, TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
                
                -- Version status
                local line3Y = 56
                _drawSimpleText(DBase:L('#welcome.version.by'), 'danlib_font_18', leftX, line3Y, mutedDrawColor, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)

                if sl.isChecking then
                    _drawSimpleText(DBase:L('#welcome.version.checking'), 'danlib_font_18', rightX, line3Y, checkingDrawColor, TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
                elseif ((_type(sl.latestVersion) == 'string' or _type(sl.latestVersion) == 'number') and sl.latestVersion ~= '') then
                    if sl.isUpToDate then
                        _drawSimpleText(DBase:L('#welcome.version.current'), 'danlib_font_18', rightX, line3Y, currentDrawColor, TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
                    else
                        _drawSimpleText(DBase:L('#welcome.version.update', { version = _tostring(sl.latestVersion) }), 'danlib_font_18', rightX, line3Y, updateDrawColor, TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
                    end
                else
                    _drawSimpleText(DBase:L('#welcome.version.unavailable'), 'danlib_font_18', rightX, line3Y, unavailableDrawColor, TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
                end
            end)

            local matCircle = Material('vgui/circle')
            -- A FUNCTION FOR CREATING A PARTICIPANT CARD
            local function CreateMemberCard(memberData)
                local avatarSize = 80
                local ID = memberData.steamID
                local playerName = steamworks.GetPlayerName(ID) or DBase:L('#welcome.member.unknown')
                local nameY = 20 + avatarSize + 8
                local badgeY = nameY + 16
                local badgeW = DUtils:TextSize(memberData.role, 'danlib_font_18').w + 10
                local badgeH = 18
                local nameBaseColor = DBase:Theme('text')
                local titleBaseColor = DBase:Theme('title')
                local cardColor = _Color(32, 42, 58, 0)
                local avatarColor = _Color(32, 42, 58, 0)
                local hoverColor = _Color(memberData.roleColor.r, memberData.roleColor.g, memberData.roleColor.b, 0)
                local gradientStartColor = _Color(memberData.gradientStart.r, memberData.gradientStart.g, memberData.gradientStart.b, 0)
                local gradientEndColor = _Color(memberData.gradientEnd.r, memberData.gradientEnd.g, memberData.gradientEnd.b, 0)
                local shadowColor = _Color(0, 0, 0, 0)
                local badgeColor = _Color(memberData.roleColor.r, memberData.roleColor.g, memberData.roleColor.b, 0)
                local nameColor = _Color(nameBaseColor.r, nameBaseColor.g, nameBaseColor.b, 0)
                local titleColor = _Color(titleBaseColor.r, titleBaseColor.g, titleBaseColor.b, 0)
                
                local devCard = DCustomUtils(parent)
                devCard:PinMargin(TOP, nil, nil, nil, 12)
                devCard:SetTall(150)
                devCard.alpha = 0
                devCard.hoverAlpha = 0
                
                devCard:ApplyEvent(nil, function(sl, w, h)
                    -- Animation of appearance
                    sl.alpha = _Lerp(_animationFraction(ANIM_SPEED), sl.alpha, 255)
                    
                    -- Hover effect
                    if sl:IsHovered() then
                        sl.hoverAlpha = _Lerp(_animationFraction(8), sl.hoverAlpha, 10)
                    else
                        sl.hoverAlpha = _Lerp(_animationFraction(8), sl.hoverAlpha, 0)
                    end

                    cardColor.a = sl.alpha
                    avatarColor.a = sl.alpha
                    hoverColor.a = sl.hoverAlpha
                    gradientStartColor.a = sl.alpha
                    gradientEndColor.a = sl.alpha
                    shadowColor.a = sl.alpha * 0.3
                    badgeColor.a = sl.alpha * 0.8
                    nameColor.a = sl.alpha
                    titleColor.a = sl.alpha
                    
                    DUtils:DrawRoundedMask(6, 0, 0, w, h, function()
                        DUtils:DrawRoundedBox(0, 0, w, h, cardColor)
                        
                        -- Hover illumination
                        if (sl.hoverAlpha > 0) then
                            DUtils:DrawRoundedBox(0, 0, w, h, hoverColor)
                        end
                        
                        -- The upper gradient
                        DUtils:DrawGradientBox(0, 0, 0, w, 50, 0, gradientStartColor, gradientEndColor)
                        -- Avatar (background)
                        DUtils:DrawMaterial(20, 16, avatarSize, avatarSize, avatarColor, matCircle)
                        
                        -- Name
                        _drawSimpleText(playerName, 'danlib_font_20', 25, nameY, nameColor, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

                        -- The shadow under the badge
                        DUtils:DrawRoundedBox(22, badgeY + 1, badgeW, badgeH, shadowColor)
                        -- Badge
                        DUtils:DrawRoundedBox(20, badgeY, badgeW, badgeH, badgeColor)
                        _drawSimpleText(memberData.role, 'danlib_font_18', 25, badgeY + badgeH / 2, titleColor, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
                    end)
                end)
                
                -- Avatar
                local avatar = DCustomUtils(devCard)
                avatar:ApplyAvatar(false, 40)
                avatar:SetSteamID(ID, 124)
                avatar:SetPos(25, 22)
                avatar:SetSize(avatarSize - 10, avatarSize - 10)
                
                local buttonSpacing = 6
                local buttonStartX = 25 + avatarSize + 15
                local buttonStartY = 60
                local buttonHeight = 28
                local rowSpacing = 4
                
                -- Getting the actual width of the parent
                DTimer:Simple(nil, function()
                    if (not _IsValid(devCard)) then
                        return
                    end
                    
                    local parentWidth = parent:GetWide()
                    
                    -- Maximum width = width of the parent - margins - starting position - right margin
                    local maxWidth = parentWidth - buttonStartX - 15
                    local currentX = 0
                    local currentY = buttonStartY
                    
                    for i, btnData in _ipairs(memberData.buttons or { }) do
                        local buttonTextWidth = DUtils:TextSize(btnData.text, 'danlib_font_18').w
                        local buttonWidth = 10 + buttonTextWidth
                        
                        -- Checking whether the button will fit in the current row.
                        if (currentX > 0 and (currentX + buttonWidth) > maxWidth) then
                            -- Switching to a new line
                            currentX = 0
                            currentY = currentY + buttonHeight + rowSpacing
                        end
                        
                        -- Creating a button
                        DBase.CreateUIButton(devCard, {
                            pos = { buttonStartX + currentX, currentY },
                            size = { buttonWidth, buttonHeight },
                            text = { btnData.text, 'danlib_font_18' },
                            sound = false,
                            background = { DBase:Theme('secondary_dark'), 6 },
                            hover = { btnData.color, 6 },
                            paint = function(sl, w, h)
                                sl:DrawOutlinedRoundedRect(0, 0, w, h, 6, 1, DBase:Theme('frame'))
                            end,
                            click = function()
                                local context = DBase:UIContextMenu()
                                context:Option(DBase:L('#copy'), nil, nil, function()
                                    DBase:ClipboardText(btnData.link)
                                end)
                                context:Option(DBase:L('#open'), nil, nil, function()
                                    gui.OpenURL(btnData.link)
                                end)
                                context:Open()
                            end
                        })
                        
                        -- Updating the position for the next button
                        currentX = currentX + buttonWidth + buttonSpacing
                    end
                    
                    local requiredHeight = currentY + buttonHeight + 15
                    if (requiredHeight > devCard:GetTall()) then
                        devCard:SetTall(requiredHeight)
                    end
                end)
                
                return devCard
            end
            
            -- WE CREATE CARDS FOR ALL PARTICIPANTS
            for _, memberData in _ipairs(TEAM_MEMBERS) do
                CreateMemberCard(memberData)
            end

            -- AUTOMATIC HEIGHT CALCULATION AFTER ALL ELEMENTS ARE CREATED
            DTimer:Simple(nil, function()
                if (not _IsValid(parent)) then
                    return
                end
                
                local totalHeight = 0
                for _, child in _ipairs(parent:GetChildren()) do
                    if _IsValid(child) then
                        totalHeight = totalHeight + child:GetTall() + 12
                    end
                end
                
                parent:SetTall(totalHeight)
            end)
        end,
        buttons = {
            back = DBase:L('#back'),
            next = DBase:L('Next')
        }
    },
    { -- STEP 3: Language Selection
        title = DBase:L('#welcome.step3.title'),
        lines = {
            { text = DBase:L('#welcome.step3.line1') },
            { text = '' },
            { text = DBase:L('#welcome.step3.line2') },
            { text = DBase:L('#welcome.step3.line3') },
            { text = DBase:L('#welcome.step3.line4') }
        },
        interactiveHeight = 48,
        animation = false,
        interactive = function(parent, settings)
            local langCombo = DBase.CreateUIComboBox(parent)
            langCombo:Pin(TOP)
            langCombo:SetTall(30)
            
            local currentLang = DanLib.CONFIG.BASE.Languages or 'English'
            local languages = DanLib.Temp.Languages or { }
            -- Use English as the stable reference; fall back to the selected language.
            local baseLang = languages['English'] or languages[currentLang] or { }
            local baseCount = DTable:Count(baseLang)
            
            local sortedLangs = { }
            for langID, langData in _pairs(languages) do
                local translatedCount = DTable:Count(langData)
                local percentage = baseCount > 0 and _mathMin(100, _mathRound(translatedCount / baseCount * 100)) or 0

                sortedLangs[#sortedLangs + 1] = {
                    id = langID,
                    data = langData,
                    percentage = percentage
                }
            end
            
            DTable:Sort(sortedLangs, function(a, b)
                if (a.percentage == b.percentage) then
                    return _strlower(_tostring(a.id)) < _strlower(_tostring(b.id))
                end
                return a.percentage > b.percentage
            end)
            
            for _, lang in _ipairs(sortedLangs) do
                local isSelected = (currentLang == lang.id)
                local percentage = lang.percentage
                local displayName = DBase:L('#welcome.language.percent', { language = lang.id, percent = percentage })
                langCombo:AddChoice(displayName, lang.id, isSelected)
            end
            
            langCombo:ApplyEvent('OnSelect', function(_, index, value, data)
                settings.language = data
            end)
        end,
        buttons = {
            back = DBase:L('#back'),
            next = DBase:L('Next')
        }
    },
    { -- STEP 4: Theme Selection
        title = DBase:L('#welcome.step4.title'),
        lines = {
            { text = DBase:L('#welcome.step4.line1') },
            { text = '' },
            { text = DBase:L('#welcome.step4.line2') },
            { text = '' },
            { text = DBase:L('#welcome.step4.line3') }
        },
        interactiveHeight = 48,
        interactive = function(parent, settings)
            local themeCombo = DBase.CreateUIComboBox(parent)
            themeCombo:Pin(TOP)
            themeCombo:SetTall(30)
            
            local currentTheme = DanLib.CONFIG.BASE.Themes or 'DarkTheme'
            local themes = { }
            for themeID, themeData in _pairs(DanLib.Temp.Themes or { }) do
                themes[#themes + 1] = {
                    id = themeID,
                    name = themeData.Name or themeID
                }
            end
            DTable:Sort(themes, function(a, b)
                local left = _strlower(a.name)
                local right = _strlower(b.name)
                return left == right and _tostring(a.id) < _tostring(b.id) or left < right
            end)

            for _, theme in _ipairs(themes) do
                themeCombo:AddChoice(theme.name, theme.id, currentTheme == theme.id)
            end
            
            themeCombo:ApplyEvent('OnSelect', function(_, index, value, data)
                settings.theme = data
            end)
        end,
        buttons = {
            back = DBase:L('#back'),
            next = DBase:L('Next')
        }
    },
    { -- STEP 5: Gamemode Configuration
        title = DBase:L('#welcome.step5.title'),
        lines = {
            { text = DBase:L('#welcome.step5.line1') },
            { text = '' },
            { text = DBase:L('#welcome.step5.line2') },
            { text = DBase:L('#welcome.step5.line3') },
            { text = '' },
            { text = DBase:L('#welcome.step5.line4') }
        },
        interactive = function(parent, settings)
            local modeCombo = DBase.CreateUIComboBox(parent)
            modeCombo:Pin(TOP)
            modeCombo:SetTall(30)
            
            local currentMode = DanLib.CONFIG.BASE.Gamemode or 'blank'
            local gamemodes = { }
            for modeID, modeData in _pairs(DanLib.Temp.Gamemodes or { }) do
                gamemodes[#gamemodes + 1] = {
                    id = modeID,
                    name = modeData.Name or modeID
                }
            end
            DTable:Sort(gamemodes, function(a, b)
                local left = _strlower(a.name)
                local right = _strlower(b.name)
                return left == right and _tostring(a.id) < _tostring(b.id) or left < right
            end)

            for _, mode in _ipairs(gamemodes) do
                modeCombo:AddChoice(mode.name, mode.id, currentMode == mode.id)
            end
            
            -- Panel with description
            local descPanel = DCustomUtils(parent)
            descPanel:PinMargin(TOP, nil, 10, nil, 10)
            descPanel:SetTall(60)
            descPanel:ApplyAttenuation(0.5, 255)
            descPanel.currentHeight = 60
            descPanel.description = nil
            descPanel.wrappedText = ''
            descPanel.targetHeight = 60
            descPanel.measureWidth = 0

            local function UpdateInteractiveHeight()
                if (not _IsValid(parent) or not _IsValid(modeCombo) or not _IsValid(descPanel)) then
                    return
                end

                local targetHeight = modeCombo:GetTall() + descPanel:GetTall() + 40
                if (_mathAbs(parent:GetTall() - targetHeight) > 1) then
                    parent:SetTall(targetHeight)
                    parent:InvalidateLayout(true)
                end
            end
            
            descPanel:ApplyEvent(nil, function(sl, w, h)
                DUtils:DrawRoundedBox(0, 0, w, h, COLOR_DESCRIPTION_PANEL)
                
                local selectedMode = settings.gamemode or currentMode
                local gamemodeData = DanLib.Temp.Gamemodes or { }
                local modeData = gamemodeData[selectedMode]
                local description = (modeData and modeData.Description) or DBase:L('#welcome.gamemode.no.description')
                local textWidth = _mathMax(w - 20, 100)

                -- Wrapping and measuring are only needed when the selected mode
                -- or available width changes, not on every paint.
                if (sl.description ~= description or sl.measureWidth ~= textWidth) then
                    sl.description = description
                    sl.measureWidth = textWidth
                    local wrappedText, lineCount = DUtils:TextWrap(description, 'danlib_font_18', textWidth, true)
                    sl.wrappedText = wrappedText

                    local lineHeight = DUtils:TextSize('A', 'danlib_font_18').h
                    sl.targetHeight = ((_mathMax(lineCount or 1, 1)) * lineHeight) + 20
                end
                
                sl.currentHeight = _Lerp(_animationFraction(5), sl.currentHeight, sl.targetHeight)
                
                if (_mathAbs(sl.currentHeight - sl:GetTall()) > 1) then
                    sl:SetTall(_mathCeil(sl.currentHeight))
                    UpdateInteractiveHeight()
                end
                
                _drawDrawText(sl.wrappedText, 'danlib_font_18', 10, 10, COLOR_MUTED, TEXT_ALIGN_LEFT)
            end)
            
            -- We update the description when the descPanel mode
            modeCombo:ApplyEvent('OnSelect', function(_, index, value, data)
                settings.gamemode = data
            end)
            
            -- AUTOMATIC CALCULATION OF CONTAINER HEIGHT
            DTimer:Simple(0.1, function()
                if (not _IsValid(parent)) then
                    return
                end

                UpdateInteractiveHeight()
            end)
        end,
        buttons = {
            back = DBase:L('#back'),
            next = DBase:L('Next')
        }
    },
    { -- STEP 6: Owner Privileges
        title = DBase:L('#welcome.step6.title'),
        lines = {
            { text = DBase:L('#welcome.step6.line1') },
            { text = '' },
            { text = DBase:L('#welcome.step6.line2') },
            { text = DBase:L('#welcome.step6.line3') },
            { text = DBase:L('#welcome.step6.line4') },
            { text = '' },
            { text = DBase:L('#welcome.step6.line5') },
            { text = DBase:L('#welcome.step6.line6') },
            { text = DBase:L('#welcome.step6.line7') },
            { text = '' },
            { text = DBase:L('#welcome.step6.line8') }
        },
        buttons = {
            back = DBase:L('#back'),
            next = DBase:L('Next')
        }
    },
    { -- STEP 7: Control Panel Navigation
        title = DBase:L('#welcome.step7.title'),
        lines = {
            { text = DBase:L('#welcome.step7.line1') },
            { text = DBase:L('#welcome.step7.line2') },
            { text = '' },
            { text = DBase:L('#welcome.step7.dashboard', { label = DBase:L('#dashboard') }) },
            { text = '' },
            { text = DBase:L('#welcome.step7.commands', { label = DBase:L('#chat.commands') }) },
            { text = '' },
            { text = DBase:L('#welcome.step7.settings', { label = DBase:L('#settings') }) },
            { text = DBase:L('#welcome.step7.help', { label = DBase:L('#help') }) },
        },
        buttons = {
            back = DBase:L('#back'),
            next = DBase:L('Next')
        }
    },
    { -- STEP 8: More Menu Sections
        title = DBase:L('#welcome.step8.title'),
        lines = {
            { text = DBase:L('#welcome.step8.line1') },
            { text = '' },
            { text = DBase:L('#welcome.step8.line2') },
            { text = DBase:L('#welcome.step8.line3') },
            { text = '' },
            { text = DBase:L('#welcome.step8.line4') },
            { text = '' },
            { text = DBase:L('#welcome.step8.line5') },
            { text = DBase:L('#welcome.step8.line6') }
        },
        buttons = {
            back = DBase:L('#back'),
            next = DBase:L('Next')
        }
    },
    { -- STEP 9: Confirm Settings
        title = DBase:L('#welcome.step9.title'),
        lines = {
            { text = DBase:L('#welcome.step9.line1') },
            { text = '' },
            { text = DBase:L('#welcome.step9.line2') },
            { text = '' },
            { text = DBase:L('#welcome.step9.line3') }
        },
        review = function(parent, settings)
            local reviewPanel = DCustomUtils(parent)
            reviewPanel:PinMargin(TOP, nil, 20)
            reviewPanel:SetTall(120)
            reviewPanel.alpha = 0
            local languageText = settings.language or DanLib.CONFIG.BASE.Languages or 'English'
            local themeID = settings.theme or DanLib.CONFIG.BASE.Themes or 'DarkTheme'
            local themeData = (DanLib.Temp.Themes or { })[themeID]
            local themeText = (themeData and themeData.Name) or themeID
            local modeID = settings.gamemode or DanLib.CONFIG.BASE.Gamemode or 'blank'
            local modeData = (DanLib.Temp.Gamemodes or { })[modeID]
            local modeText = (modeData and modeData.Name) or modeID
            local labelColor = DBase:GetColor('Blue')
            local valueColor = DBase:GetColor('Green')
            local titleColor = DBase:Theme('title')
            local labelDrawColor = _Color(labelColor.r, labelColor.g, labelColor.b, 0)
            local valueDrawColor = _Color(valueColor.r, valueColor.g, valueColor.b, 0)
            local titleDrawColor = _Color(titleColor.r, titleColor.g, titleColor.b, 0)
            reviewPanel:ApplyEvent(nil, function(sl, w, h)
                sl.alpha = _Lerp(_animationFraction(ANIM_SPEED * 3), sl.alpha, 255)
                labelDrawColor.a = sl.alpha
                valueDrawColor.a = sl.alpha
                titleDrawColor.a = sl.alpha
                _drawSimpleText(DBase:L('#welcome.review.title'), 'danlib_font_20', 10, 5, titleDrawColor, TEXT_ALIGN_LEFT)
                
                local y = 35
                local spacing = 28
                local labelX = 20
                local valueX = 180
                
                -- Language
                _drawSimpleText(DBase:L('#welcome.review.language'), 'danlib_font_18', labelX, y, labelDrawColor, TEXT_ALIGN_LEFT)
                _drawSimpleText(languageText, 'danlib_font_18', valueX, y, valueDrawColor, TEXT_ALIGN_LEFT)
                y = y + spacing
                
                -- Theme
                _drawSimpleText(DBase:L('#welcome.review.theme'), 'danlib_font_18', labelX, y, labelDrawColor, TEXT_ALIGN_LEFT)
                _drawSimpleText(themeText, 'danlib_font_18', valueX, y, valueDrawColor, TEXT_ALIGN_LEFT)
                y = y + spacing
                
                -- Gamemode
                _drawSimpleText(DBase:L('#welcome.review.gamemode'), 'danlib_font_18', labelX, y, labelDrawColor, TEXT_ALIGN_LEFT)
                _drawSimpleText(modeText, 'danlib_font_18', valueX, y, valueDrawColor, TEXT_ALIGN_LEFT)
            end)
        end,
        buttons = {
            back = DBase:L('#back'),
            next = DBase:L('#welcome.button.finish')
        }
    }
}

-- UI COMPONENTS
local function CreateButton(parent, text, color, onClick)
    local btn = DBase.CreateUIButton(parent, {
        background = { _ColorAlpha(color, 10), 6 },
        dock_indent = { RIGHT, nil, 5, 5, 5 },
        wide = 150,
        hover = { _ColorAlpha(color, 60), nil, 6 },
        text = { text, 'danlib_font_18', nil, nil },
        click = onClick
    })
    return btn
end

-- MAIN FUNCTION
local function RenderTutorialStep(container, stepIndex, onNext, onBack, settings)
    local step = TUTORIAL_STEPS[stepIndex]
    local pPlayer = LocalPlayer()
    local playerName = _IsValid(pPlayer) and pPlayer:Nick() or DBase:L('#welcome.member.unknown')
    playerName = playerName:gsub('[{}\r\n]', '')
    local title = step.title:gsub('{player_name}', function()
        return playerName
    end)
    
    container:Clear()

    local availableWidth = container:GetWide()
    if (availableWidth <= 0) then
        availableWidth = currentWidth - 60
    end

    local maxTextWidth = _mathMax(availableWidth - 28, 240)
    local progress = stepIndex / #TUTORIAL_STEPS
    local progressColor = DBase:Theme('decor')
    local progressDrawColor = _Color(progressColor.r, progressColor.g, progressColor.b, 0)
    local stepLabelColor = DBase:Theme('text')
    local stepLabelDrawColor = _Color(stepLabelColor.r, stepLabelColor.g, stepLabelColor.b, 0)
    
    -- Heading
    local header = DCustomUtils(container)
    header:SetTall(60)
    header:PinMargin(TOP, nil, nil, nil, 10)
    header.alpha = 0
    local titleMarkup = DUtils:CreateMarkup(title, 'danlib_font_26', COLOR_TEXT, maxTextWidth)
    header:ApplyEvent(nil, function(sl, w, h)
        sl.alpha = _Lerp(_animationFraction(ANIM_SPEED * 3), sl.alpha, 255)
        local alpha = sl.alpha / 255

        stepLabelDrawColor.a = sl.alpha
        progressDrawColor.a = sl.alpha
        local progressText = DBase:L('#welcome.progress', {
            current = _strformat('%02d', stepIndex),
            total = _strformat('%02d', #TUTORIAL_STEPS)
        })
        _drawSimpleText(progressText, 'danlib_font_16', w, 3, stepLabelDrawColor, TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
        titleMarkup:DrawRewrite(0, 34, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER, nil, TEXT_ALIGN_LEFT, alpha)

        DUtils:DrawRoundedBox(0, h - 3, w, 3, COLOR_PROGRESS_TRACK)
        DUtils:DrawRoundedBox(0, h - 3, w * progress, 3, progressDrawColor)
    end)
    
    -- Separator
    local sep1 = DCustomUtils(container)
    sep1:SetTall(1)
    sep1:PinMargin(TOP, nil, nil, nil, 12)
    sep1:ApplyEvent(nil, function(sl, w, h)
        DUtils:DrawGradient(0, 0, w, h, LEFT, COLOR_SEPARATOR)
    end)
    
    -- SCROLL PANEL
    local scrollPanel = DBase.CreateUIScroll(container)
    scrollPanel:PinMargin(nil, nil, nil, nil, 12)
    scrollPanel:ToggleScrollBar()
    
    -- Text strings
    if step.lines then
        for i, lineData in _ipairs(step.lines) do
            if (lineData.text == '') then
                local spacer = DCustomUtils(scrollPanel)
                spacer:Pin(TOP)
                spacer:SetTall(8)
            else
                local lineMarkup = DUtils:CreateMarkup(lineData.text, 'danlib_font_18', DBase:Theme('text'), maxTextWidth)
                local linePanel = DCustomUtils(scrollPanel)
                linePanel:Pin(TOP)
                linePanel:SetTall(_mathMax(24, _mathCeil(lineMarkup:GetRewriteHeight()) + 6))
                linePanel.revealAt = _CurTime() + (i - 1) * 0.025
                linePanel:ApplyEvent(nil, function(sl, w, h)
                    local reveal = _smoothStep((_CurTime() - sl.revealAt) / 0.22)
                    if (reveal > 0) then
                        lineMarkup:DrawRewrite(5 + (1 - reveal) * 7, 3, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP, nil, TEXT_ALIGN_LEFT, reveal)
                    end
                end)
            end
        end
    end
    
    -- Interactive elements
    if step.interactive then
        local animation = step.animation
        
        local interactiveContainer = DCustomUtils(scrollPanel)
        interactiveContainer:PinMargin(TOP, nil, 10, nil, 15)
        
        -- If there is a fixed height, we use it.
        if step.interactiveHeight then
            interactiveContainer:SetTall(step.interactiveHeight)
        elseif step.getInteractiveHeight then
            interactiveContainer:SetTall(step.getInteractiveHeight())
        else
            -- Otherwise, we start with the minimum height, which will automatically change.
            interactiveContainer:SetTall(100)
        end
        
        if (animation ~= false) then
            interactiveContainer:ApplyAttenuation(1.1, 255)
        end
        
        step.interactive(interactiveContainer, settings)
    end
    
    -- Review element
    if step.review then
        step.review(scrollPanel, settings)
    end
    
    -- Buttons
    local buttonPanel = DCustomUtils(container)
    buttonPanel:Pin(BOTTOM)
    buttonPanel:SetTall(40)
    
    CreateButton(buttonPanel, step.buttons.next, DBase:GetColor('Blue'), onNext)
    CreateButton(buttonPanel, step.buttons.back, DBase:GetColor('Red'), onBack)
end


local function ApplySeasonalEffect(frame)
    local month = _osDate('!*t', _osTime()).month
    if (month == 12 or month == 1 or month == 2) then
        DBase.CreateSnowPanel(frame)
    else
        DBase.CreateLinePanel(frame)
    end
end

-- A function for saving all settings to the server
local function SaveAllSettings(settings)
    local toSave = { }
    
    if settings.language then
        toSave.BASE = toSave.BASE or { }
        toSave.BASE.Languages = settings.language
    end
    
    if settings.theme then
        toSave.BASE = toSave.BASE or { }
        toSave.BASE.Themes = settings.theme
    end
    
    if settings.gamemode then
        toSave.BASE = toSave.BASE or { }
        toSave.BASE.Gamemode = settings.gamemode
    end
    
    return DBase:SaveSettings(toSave, true) -- skipHookUpdate = true
end

-- THE MAIN FUNCTION OF OPENING THE TUTORIAL
function DanLib.PopupWelcome()
    if _wasTutorialShown() then
        DBase:Print('Tutorial already shown on: ' .. _GetHostName())
        return
    end
    
    if _IsValid(DanLib.WelcomeFrame) then
        DanLib.WelcomeFrame:Remove()
    end
    
    local currentStep = 1
    -- INITIALIZE THE SETTINGS WITH DEFAULT VALUES
    local userSettings = {
        -- We get the current values from the config as default values
        language = DanLib.CONFIG.BASE.Languages or 'English',
        theme = DanLib.CONFIG.BASE.Themes or 'DarkTheme',
        gamemode = DanLib.CONFIG.BASE.Gamemode or 'blank'
    }
    
    -- The main frame
    local MainFrame = DCustomUtils()
    MainFrame:SetSize(ScrW(), ScrH())
    MainFrame:MakePopup()
    MainFrame:ApplyBlur()
    MainFrame:ApplyAttenuation()
    MainFrame:ApplyBackground(COLOR_BG)
    DanLib.WelcomeFrame = MainFrame

    ApplySeasonalEffect(MainFrame)
    
    -- The basic panel
    local basePanel = DCustomUtils(MainFrame)
    basePanel:SetSize(currentWidth, currentHeight)
    basePanel:Center()
    basePanel:ApplyEvent(nil, function(sl, w, h)
        local x, y = sl:LocalToScreen(0, 0)
        DanLib.DrawShadow:Begin()
        DUtils:DrawRoundedBox(x, y, w, h, DBase:Theme('background'))
        DanLib.DrawShadow:End(1, 1, 1, 255, 0, 0, false)
    end)
    
    -- Content container
    local contentContainer = DCustomUtils(basePanel)
    contentContainer:PinMargin(nil, 30, 25, 30, 20)

    local isTransitioning = false
    local isClosing = false

    local function CloseTutorial(completed)
        if isClosing then
            return
        end

        isClosing = true
        MainFrame:AlphaTo(0, 0.18, 0, function()
            if _IsValid(MainFrame) then
                MainFrame:Remove()
            end
            _saveWelcomeFlag(completed)
        end)
    end

    local function ShowCurrentStep(isInitial)
        if (isClosing or not _IsValid(MainFrame)) then
            return
        end

        local function renderCurrent()
            if (not _IsValid(MainFrame)) then
                isTransitioning = false
                return
            end

            RenderTutorialStep(contentContainer, currentStep, function()
                if (isTransitioning or isClosing) then
                    return
                end

                if (currentStep == #TUTORIAL_STEPS) then
                    if (not SaveAllSettings(userSettings)) then
                        DBase:PrintType('Warning', 'DanLib could not save these settings. Check your permissions and try again.')
                        return
                    end
                    CloseTutorial(true)
                else
                    currentStep = currentStep + 1
                    ShowCurrentStep(false)
                end
            end, function()
                if (isTransitioning or isClosing) then
                    return
                end

                if (currentStep == 1) then
                    CloseTutorial(false)
                else
                    currentStep = currentStep - 1
                    ShowCurrentStep(false)
                end
            end, userSettings)
        end

        if isInitial then
            contentContainer:SetAlpha(0)
            renderCurrent()
            contentContainer:AlphaTo(255, 0.24, 0)
            return
        end

        if isTransitioning then
            return
        end

        isTransitioning = true
        contentContainer:AlphaTo(36, 0.12, 0, function()
            if (not _IsValid(MainFrame)) then
                isTransitioning = false
                return
            end

            renderCurrent()
            contentContainer:SetAlpha(0)
            contentContainer:AlphaTo(255, 0.22, 0, function()
                isTransitioning = false
            end)
        end)
    end
    
    ShowCurrentStep(true)
end

DanLib.PopupWelcome()