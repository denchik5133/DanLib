/***
 *   @addon         DanLib
 *   @component     UI Tutorial
 *   @license       MIT License
 *   @version       2.0.0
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
local defaultFont = 'danlib_font_18'
local statusFont = 'danlib_font_16'
local DUtils = DanLib.Utils
local DHook = DanLib.Hook
local DTable = DanLib.Table
local DCookieUtils = DanLib.CookieUtils
local DCustomUtils = DanLib.CustomUtils.Create

local _IsValid = IsValid
local _Clamp = math.Clamp
local _min = math.min
local _max = math.max
local _floor = math.floor
local _type = type
local _ScrW = ScrW
local _ScrH = ScrH
local _ColorAlpha = ColorAlpha
local _tonumber = tonumber
local _tostring = tostring
local _ipairs = ipairs
local _pairs = pairs
local _next = next
local _SimpleText = draw.SimpleText
local _advanceTutorial
local _getNextCoreTutorial
local _skipTutorial

-- The registry is namespaced by addon, so independent addons can register
-- courses with identical local IDs without sharing their steps or progress.
DanLib.Tutorials = DanLib.Tutorials or { }
DanLib.Tutorials.Registry = DanLib.Tutorials.Registry or { }
local tutorialRegistry = DanLib.Tutorials.Registry
local legacyTutorials = { }

local function _validID(id)
    return (_type(id) == 'string' or _type(id) == 'number') and _tostring(id) ~= ''
end

local function _getTutorial(addonID, tutorialID)
    if (not _validID(addonID) or not _validID(tutorialID)) then
        return
    end

    local addonTutorials = tutorialRegistry[_tostring(addonID)]
    return addonTutorials and addonTutorials[_tostring(tutorialID)]
end

-- Removes one tutorial course and closes its panel if it is currently open.
function DBase:UnregisterTutorial(addonID, tutorialID)
    if (not _validID(addonID) or not _validID(tutorialID)) then
        return false
    end

    addonID, tutorialID = _tostring(addonID), _tostring(tutorialID)
    local addonTutorials = tutorialRegistry[addonID]
    local tutorial = addonTutorials and addonTutorials[tutorialID]
    if (not tutorial) then
        return false
    end

    if (_IsValid(DANLIB_TUTORIAL) and DANLIB_TUTORIAL.tutorialOwner == addonID and DANLIB_TUTORIAL.tutorialID == tutorialID) then
        DANLIB_TUTORIAL:Remove()
        DANLIB_TUTORIAL = nil
    end

    DCookieUtils:Delete(tutorial.CookieName)
    addonTutorials[tutorialID] = nil
    if (_next(addonTutorials) == nil) then
        tutorialRegistry[addonID] = nil
    end
    return true
end

local function _normalizeStep(step, index)
    if (_type(step) == 'string') then
        return { Key = _tostring(index), Text = step }
    end

    if (_type(step) ~= 'table' or not _validID(step.Key)) then
        return
    end

    return {
        Key = _tostring(step.Key),
        Text = step.Text or step.Description or '',
        Data = step.Data
    }
end

--- Registers an addon-owned tutorial. Re-registering the same IDs replaces
-- that course's declared steps and is safe during Lua reloads.
-- @param addonID (string): Stable addon namespace, e.g. 'DDI.Chat'.
-- @param tutorialID (string): Stable course key, e.g. 'getting_started'.
-- @param config (table): { Enabled, Order, Title, Steps, ManualAdvance, CookieName }.
-- @return table|nil: The registered tutorial.
function DBase:RegisterTutorial(addonID, tutorialID, config)
    if (not _validID(addonID) or not _validID(tutorialID) or _type(config) ~= 'table') then
        return
    end

    addonID, tutorialID = _tostring(addonID), _tostring(tutorialID)
    if (config.Enabled == false) then
        self:UnregisterTutorial(addonID, tutorialID)
        return
    end

    tutorialRegistry[addonID] = tutorialRegistry[addonID] or { }

    local tutorial = tutorialRegistry[addonID][tutorialID] or {
        AddonID = addonID,
        ID = tutorialID,
        Steps = { },
        StepLookup = { }
    }

    tutorial.Title = config.Title or tutorial.Title or tutorialID
    tutorial.Order = _tonumber(config.Order)
    tutorial.ManualAdvance = config.ManualAdvance == true
    tutorial.NextText = config.NextText
    tutorial.CookieName = config.CookieName or ('DanLib.Tutorial.' .. addonID .. '.' .. tutorialID)
    tutorial.OnComplete = config.OnComplete
    tutorial.Legacy = config.Legacy == true
    tutorial.LegacyIndex = config.LegacyIndex

    if (_type(config.Steps) == 'table') then
        tutorial.Steps = { }
        tutorial.StepLookup = { }

        for index, rawStep in _ipairs(config.Steps) do
            local step = _normalizeStep(rawStep, index)
            if step then
                local existingIndex = tutorial.StepLookup[step.Key]
                if existingIndex then
                    tutorial.Steps[existingIndex] = step
                else
                    tutorial.Steps[#tutorial.Steps + 1] = step
                    tutorial.StepLookup[step.Key] = #tutorial.Steps
                end
            end
        end
    end

    tutorialRegistry[addonID][tutorialID] = tutorial
    return tutorial
end

--- Registers multiple courses from an addon-owned keyed config table.
-- Set replaceExisting to true when this table is the addon's full course list;
-- courses removed from it are then unregistered safely.
-- @param addonID (string): Stable addon namespace.
-- @param tutorials (table): { [tutorialID] = tutorialConfig, ... }.
-- @param replaceExisting (boolean|nil): Remove courses absent from this table.
-- @return table: Registered courses indexed by tutorialID.
function DBase:RegisterTutorials(addonID, tutorials, replaceExisting)
    if (not _validID(addonID) or _type(tutorials) ~= 'table') then
        return { }
    end

    if (_type(tutorials.Courses) == 'table') then
        if (tutorials.Enabled == false) then
            replaceExisting = true
            tutorials = { }
        else
            replaceExisting = replaceExisting == nil and true or replaceExisting
            tutorials = tutorials.Courses
        end
    end

    addonID = _tostring(addonID)
    if (replaceExisting == true) then
        local existing = tutorialRegistry[addonID]
        if existing then
            local removed = { }
            for tutorialID in _pairs(existing) do
                local config = tutorials[tutorialID]
                if (_type(config) ~= 'table' or config.Enabled == false) then
                    removed[#removed + 1] = tutorialID
                end
            end

            for _, tutorialID in _ipairs(removed) do
                self:UnregisterTutorial(addonID, tutorialID)
            end
        end
    end

    local registered = { }
    for tutorialID, config in _pairs(tutorials) do
        if (_type(config) == 'table') then
            local tutorial = self:RegisterTutorial(addonID, tutorialID, config)
            if tutorial then
                registered[tutorialID] = tutorial
            end
        end
    end
    return registered
end

--- Adds or replaces one keyed step without disturbing other steps.
-- The course must be registered first; a removed/disabled course is never
-- recreated implicitly by a late-loaded module.
-- @param addonID (string): Addon namespace.
-- @param tutorialID (string): Course key.
-- @param stepKey (string): Stable key used by TutorialSequence.
-- @param text (string|table): Step text or { Text = ..., Data = ... }.
-- @return table|nil: The updated tutorial.
function DBase:AddTutorialStep(addonID, tutorialID, stepKey, text)
    if (not _validID(addonID) or not _validID(tutorialID) or not _validID(stepKey)) then
        return
    end

    local tutorial = _getTutorial(addonID, tutorialID)
    if (not tutorial) then
        return
    end

    local rawStep = _type(text) == 'table' and {
        Text = text.Text or text.Description or '',
        Data = text.Data
    } or { Text = text }
    rawStep.Key = _tostring(stepKey)

    local step = _normalizeStep(rawStep, #tutorial.Steps + 1)
    local existingIndex = tutorial.StepLookup[step.Key]
    if existingIndex then
        tutorial.Steps[existingIndex] = step
    else
        tutorial.Steps[#tutorial.Steps + 1] = step
        tutorial.StepLookup[step.Key] = #tutorial.Steps
    end

    return tutorial
end

--- Creates a panel to display a registered tutorial.
-- @param parent (Panel): The parent panel.
-- @return (Panel): The created tutorial panel.
function DBase:CreateUITutorial(parent)
    local PANEL = DCustomUtils(parent)

    PANEL:SetDrawOnTop(true)
    PANEL:ApplyAttenuation(0.2)
    PANEL.headerHeight = _max(DBase:Scale(42), 32)
    PANEL.defaultH = _max(DBase:Scale(180), 112)
    PANEL.cardInset = _max(DBase:Scale(14), 10)
    PANEL.bodyTopInset = _max(DBase:Scale(8), 4)
    PANEL.textInsetX = _max(DBase:Scale(12), 8)
    PANEL.textInsetY = _max(DBase:Scale(10), 7)
    PANEL.buttonHeight = _max(DBase:Scale(38), 28)
    PANEL.buttonGap = _max(DBase:Scale(10), 6)
    PANEL.footerInset = _max(DBase:Scale(12), 8)
    PANEL.headerInset = _max(DBase:Scale(14), 10)
    PANEL.headerGap = _max(DBase:Scale(8), 6)
    PANEL.headerPillPadding = _max(DBase:Scale(10), 7)
    PANEL.headerPillHeight = _max(DBase:Scale(28), 22)
    PANEL.stepTransitionTime = 0.22
    PANEL.progressTransitionTime = 0.3
    PANEL:SetSize(_Clamp(DBase:Scale(460), 290, 360), PANEL.defaultH)

    function PANEL:SetTutorial(tutorial, options)
        if (not tutorial or #tutorial.Steps == 0) then
            return false
        end

        self._animateCourseChange = self._hasRenderedStep == true
        self._hasRenderedStep = false
        options = options or { }
        if _tonumber(options.Width) then
            self:SetWide(_Clamp(_tonumber(options.Width), 300, _max(_ScrW() - 32, 300)))
        end

        self:Clear()
        self.ButtonFurther = nil
        self.ButtonSkip = nil
        self.tutorial = tutorial
        self.tutorialOwner = tutorial.AddonID
        self.tutorialID = tutorial.ID
        self.tutorialKey = tutorial.ID -- Compatibility for code reading the old panel field.
        self.stepIndex = tutorial.StepLookup[tutorial.ActiveStepKey] or 1
        self.stepKey = tutorial.Steps[self.stepIndex].Key
        self.tutorialOptions = options

        self.progressPanel = DCustomUtils(self)
        self.progressPanel:SetPos(0, 0)
        self.progressPanel:SetSize(self:GetWide(), self.headerHeight)
        self.progressPanel.progressFraction = 0
        self.progressPanel:ApplyEvent(nil, function(sl, w, h)
            local currentStep = self.stepIndex or 1
            local stepLabel = 'Step ' .. currentStep .. ' / ' .. #tutorial.Steps
            local pillWidth = DUtils:TextSize(stepLabel, statusFont).w + self.headerPillPadding * 2
            local pillX = w - self.headerInset - pillWidth
            local pillY = (h - self.headerPillHeight) / 2
            local titleWidth = _max(pillX - self.headerInset - self.headerGap, 40)

            DUtils:DrawRoundedTopBox(0, 0, w, h, DBase:Theme('secondary_dark'))
            DUtils:DrawRoundedBox(pillX, pillY, pillWidth, self.headerPillHeight, DBase:Theme('background'))
            local fillWidth = pillWidth * _Clamp(sl.progressFraction or 0, 0, 1)
            if (fillWidth > 2) then
                DUtils:DrawRoundedBox(pillX + 1, pillY + 1, _min(fillWidth - 2, pillWidth - 2), self.headerPillHeight - 2, DBase:Theme('decor', 50))
            end

            local title = DUtils:TruncatedText(titleWidth, tutorial.Title, defaultFont)
            _SimpleText(title, defaultFont, self.headerInset, h / 2 - 1, DBase:Theme('title'), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            _SimpleText(stepLabel, statusFont, pillX + pillWidth / 2, h / 2 - 1, DBase:Theme('text', 220), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end)

        self.scrollPanel = DBase.CreateUIScroll(self)
        self.scrollPanel:SetPos(self.cardInset, self.headerHeight + self.bodyTopInset)

        self.stepInfo = DCustomUtils(self.scrollPanel)
        self.stepInfo:Pin(TOP)
        self.stepInfo:ApplyEvent(nil, function(sl)
            local textWidth = _max(sl:GetWide() - self.textInsetX * 2, 80)
            local textY = self.textInsetY + (sl.textOffsetY or 0)
            DUtils:DrawParseText(sl.stepText or '', defaultFont, self.textInsetX, textY, DBase:Theme('text'), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP, textWidth, TEXT_ALIGN_LEFT, sl)
        end)

        self.SetStepIndex = function(_, index)
            local step = tutorial.Steps[index]
            if (not step) then
                return false
            end

            local animateLayout = self._hasRenderedStep == true
            local animateTransition = animateLayout or self._animateCourseChange == true
            self.stepIndex = index
            self.stepKey = step.Key
            tutorial.ActiveStepKey = step.Key
            self.stepInfo.stepText = step.Text or ''
            self.stepInfo.textOffsetY = animateTransition and DBase:Scale(5) or 0
            if animateTransition then
                if self.stepInfo.ApplyEndAnimations then
                    self.stepInfo:ApplyEndAnimations()
                end
                self.stepInfo:ApplyLerp('textOffsetY', 0, self.stepTransitionTime)
                self.stepInfo:SetAlpha(0)
            else
                self.stepInfo:SetAlpha(255)
            end

            local innerWidth = _max(self:GetWide() - self.cardInset * 2, 80)
            local textWidth = _max(innerWidth - self.textInsetX * 2, 80)
            local wrappedText = DUtils:TextWrap(self.stepInfo.stepText, defaultFont, textWidth, true)
            local textHeight = DUtils:TextSize(wrappedText, defaultFont).h
            local contentHeight = textHeight + self.textInsetY * 2
            local hasButton = self.ButtonSkip ~= nil or self.ButtonFurther ~= nil
            local bottomSpace = hasButton and (self.buttonGap + self.buttonHeight + self.footerInset) or self.footerInset
            local desiredHeight = self.headerHeight + self.bodyTopInset + contentHeight + bottomSpace
            local maxHeight = _max(self.headerHeight + self.bodyTopInset + 48, _floor(_ScrH() * 0.7))
            local panelHeight = _min(desiredHeight, maxHeight)
            local scrollHeight = _max(panelHeight - self.headerHeight - self.bodyTopInset - bottomSpace, 24)

            if (animateTransition and self.ApplyLerpHeight) then
                if self.ApplyEndAnimations then
                    self:ApplyEndAnimations()
                end
                self:ApplyLerpHeight(panelHeight, self.stepTransitionTime)
            else
                self:SetTall(panelHeight)
            end
            self.progressPanel:SetSize(self:GetWide(), self.headerHeight)
            self.scrollPanel:SetPos(self.cardInset, self.headerHeight + self.bodyTopInset)
            self.scrollPanel:SetSize(innerWidth, scrollHeight)
            self.stepInfo:SetWide(innerWidth)
            self.stepInfo:SetTall(contentHeight)
            self.progressPanel:ApplyLerp('progressFraction', _Clamp(index / #tutorial.Steps, 0, 1), self.progressTransitionTime)

            if (self.ButtonSkip and self.ButtonFurther) then
                local buttonY = panelHeight - self.footerInset - self.buttonHeight
                local skipWidth = _floor((innerWidth - self.buttonGap) / 2)
                if (animateLayout and self.ButtonSkip.ApplyLerpMove) then
                    self.ButtonSkip:ApplyEndAnimations()
                    self.ButtonSkip:ApplyLerpMove(self.cardInset, buttonY, self.stepTransitionTime)
                else
                    self.ButtonSkip:SetPos(self.cardInset, buttonY)
                end

                self.ButtonSkip:SetSize(skipWidth, self.buttonHeight)
                if (animateLayout and self.ButtonFurther.ApplyLerpMove) then
                    self.ButtonFurther:ApplyEndAnimations()
                    self.ButtonFurther:ApplyLerpMove(self.cardInset + skipWidth + self.buttonGap, buttonY, self.stepTransitionTime)
                else
                    self.ButtonFurther:SetPos(self.cardInset + skipWidth + self.buttonGap, buttonY)
                end
                self.ButtonFurther:SetSize(innerWidth - skipWidth - self.buttonGap, self.buttonHeight)
            elseif self.ButtonSkip then
                local buttonY = panelHeight - self.footerInset - self.buttonHeight
                if (animateLayout and self.ButtonSkip.ApplyLerpMove) then
                    self.ButtonSkip:ApplyEndAnimations()
                    self.ButtonSkip:ApplyLerpMove(self.cardInset, buttonY, self.stepTransitionTime)
                else
                    self.ButtonSkip:SetPos(self.cardInset, buttonY)
                end
                self.ButtonSkip:SetSize(innerWidth, self.buttonHeight)
            elseif self.ButtonFurther then
                local buttonY = panelHeight - self.footerInset - self.buttonHeight
                if (animateLayout and self.ButtonFurther.ApplyLerpMove) then
                    self.ButtonFurther:ApplyEndAnimations()
                    self.ButtonFurther:ApplyLerpMove(self.cardInset, buttonY, self.stepTransitionTime)
                else
                    self.ButtonFurther:SetPos(self.cardInset, buttonY)
                end
                self.ButtonFurther:SetSize(innerWidth, self.buttonHeight)
            end

            if animateTransition then
                self.stepInfo:AlphaTo(255, self.stepTransitionTime, 0)
            end

            self._hasRenderedStep = true
            self._animateCourseChange = false
            return true
        end

        self.ButtonSkip = DBase.CreateUIButton(self, {
            text = { DBase:L('#tutorial.skip') },
            background = { DBase:Theme('secondary_dark'), 6 },
            hover = { DBase:Theme('button_hovered'), 6, 6 },
            click = function()
                DBase:QueriesPopup(DBase:L('#tutorial.skip.confirm.title'), DBase:L('#tutorial.skip.confirm.description'), nil, function()
                    _skipTutorial(self)
                end)
            end
        })

        local canAdvanceManually = tutorial.ManualAdvance or (tutorial.Legacy and tutorial.Further)
        if canAdvanceManually then
            local isLastLegacyChapter = tutorial.Legacy and not (_getNextCoreTutorial and _getNextCoreTutorial(tutorial.Order))
            self.ButtonFurther = DBase.CreateUIButton(self, {
                text = { tutorial.NextText or (isLastLegacyChapter and 'Close' or 'Further') },
                background = { DBase:Theme('button'), 6 },
                hover = { DBase:Theme('button_hovered'), 6, 6 },
                click = function()
                    _advanceTutorial(self, self.stepKey)
                end
            })
        end

        self:SetStepIndex(self.stepIndex)
        return true
    end

    function PANEL:SetStepKey(stepKey)
        local index = self.tutorial and self.tutorial.StepLookup[_tostring(stepKey)]
        return index and self:SetStepIndex(index) or false
    end

    PANEL:ApplyEvent(nil, function(sl, w, h)
        DanLib.DrawShadow:Begin()
        local x, y = sl:LocalToScreen(0, 0)
        DUtils:DrawRoundedBox(x, y, w, h, DBase:Theme('panel_line_up'))
        DUtils:DrawRoundedBox(x + 1, y + 1, w - 2, h - 2, DBase:Theme('background'))
        DanLib.DrawShadow:End(1, 1, 1, 255, 0, 0, false)
    end)

    return PANEL
end

local function _removeActiveTutorial(panel)
    if _IsValid(panel) then
        panel:Remove()
    end

    if (DANLIB_TUTORIAL == panel) then
        DANLIB_TUTORIAL = nil
    end
end

local function _completeTutorial(panel)
    local tutorial = panel.tutorial
    if (not tutorial) then
        _removeActiveTutorial(panel)
        return
    end

    if tutorial.Legacy then
        DCookieUtils:Set('DanLib.TutorialCompleted', tutorial.LegacyIndex)
        DCookieUtils:Set('DanLib.TutorialProgressOrder', _tonumber(tutorial.Order) or tutorial.LegacyIndex * 10)
        DCookieUtils:Set(tutorial.CookieName, 1)
        tutorial.ActiveStepKey = nil

        local nextTutorial = _getNextCoreTutorial and _getNextCoreTutorial(tutorial.Order) or nil
        if nextTutorial then
            panel:SetTutorial(nextTutorial)
        else
            _removeActiveTutorial(panel)
        end
    else
        DCookieUtils:Set(tutorial.CookieName, 1)
        tutorial.ActiveStepKey = nil
        _removeActiveTutorial(panel)
        if (_type(tutorial.OnComplete) == 'function') then
            tutorial.OnComplete(tutorial)
        end
    end
end

_skipTutorial = function(panel)
    if (not _IsValid(panel) or not panel.tutorial) then
        return false
    end

    local tutorial = panel.tutorial
    if (tutorial.Legacy) then
        local completedIndex = 0
        local completedOrder = 0

        for index, coreTutorial in _ipairs(legacyTutorials) do
            DCookieUtils:Set(coreTutorial.CookieName, 1)
            coreTutorial.ActiveStepKey = nil
            completedIndex = _max(completedIndex, _tonumber(coreTutorial.LegacyIndex) or index)
            completedOrder = _max(completedOrder, _tonumber(coreTutorial.Order) or index * 10)
        end

        DCookieUtils:Set('DanLib.TutorialCompleted', completedIndex)
        DCookieUtils:Set('DanLib.TutorialProgressOrder', completedOrder)
    else
        DCookieUtils:Set(tutorial.CookieName, 1)
        tutorial.ActiveStepKey = nil
    end

    _removeActiveTutorial(panel)
    return true
end

_advanceTutorial = function(panel, expectedStepKey)
    if (not _IsValid(panel) or not panel.tutorial) then
        return false
    end

    if (expectedStepKey and panel.stepKey ~= _tostring(expectedStepKey)) then
        return false
    end

    local nextIndex = panel.stepIndex + 1
    if (nextIndex > #panel.tutorial.Steps) then
        _completeTutorial(panel)
        return true
    end

    return panel:SetStepIndex(nextIndex)
end

--- Starts a registered tutorial. Starting another replaces the visible panel,
-- but progress remains isolated under that course's cookie key.
-- @param addonID (string): Addon namespace.
-- @param tutorialID (string): Course key.
-- @param parent (Panel|nil): Parent panel; defaults to DanLib.MainMenu.
-- @param options (table|nil): Optional { Width = number, Position = { x, y } }.
-- @return (Panel|nil): The panel, or nil if the course/parent is missing.
function DBase:StartTutorial(addonID, tutorialID, parent, options)
    local tutorial = _getTutorial(addonID, tutorialID)
    parent = parent or DanLib.MainMenu
    if (not tutorial or #tutorial.Steps == 0 or not _IsValid(parent)) then
        return
    end

    if _IsValid(DANLIB_TUTORIAL) then
        _removeActiveTutorial(DANLIB_TUTORIAL)
    end

    DANLIB_TUTORIAL = self:CreateUITutorial(parent)
    if (not DANLIB_TUTORIAL:SetTutorial(tutorial, options)) then
        _removeActiveTutorial(DANLIB_TUTORIAL)
        return
    end

    local position = options and options.Position
    local x = _type(position) == 'table' and _tonumber(position.x or position[1]) or 50
    local y = _type(position) == 'table' and _tonumber(position.y or position[2]) or 100
    DANLIB_TUTORIAL:SetPos(x or 50, y or 100)
    DANLIB_TUTORIAL:SetAlpha(0)
    DANLIB_TUTORIAL:AlphaTo(255, 0.18, 0)
    return DANLIB_TUTORIAL
end

-- Returns true when this tutorial has been completed on this client.
function DBase:IsTutorialCompleted(addonID, tutorialID)
    local tutorial = _getTutorial(addonID, tutorialID)
    return tutorial and DCookieUtils:GetNumber(tutorial.CookieName, 0) > 0 or false
end

local function _clearCoreTutorialProgress()
    DCookieUtils:Delete('DanLib.TutorialCompleted')
    DCookieUtils:Delete('DanLib.TutorialProgressOrder')

    local tutorialSettings = (DanLib.BaseConfig.Tutorials or { }).DanLib or { }
    local courses = tutorialSettings.Courses or tutorialSettings
    for tutorialID, config in _pairs(courses) do
        if (_type(config) == 'table') then
            local cookieName = config.CookieName or ('DanLib.Tutorial.DanLib.' .. _tostring(tutorialID))
            DCookieUtils:Delete(cookieName)
        end
    end

    for _, tutorial in _ipairs(legacyTutorials) do
        tutorial.ActiveStepKey = nil
    end
end

-- Clears only the progress cookie for the specified addon tutorial.
function DBase:ResetTutorial(addonID, tutorialID)
    local tutorial = _getTutorial(addonID, tutorialID)
    if (not tutorial) then
        return false
    end

    if tutorial.Legacy then
        _clearCoreTutorialProgress()
    else
        DCookieUtils:Delete(tutorial.CookieName)
    end
    tutorial.ActiveStepKey = nil
    if (_IsValid(DANLIB_TUTORIAL) and DANLIB_TUTORIAL.tutorial == tutorial) then
        DANLIB_TUTORIAL:SetStepIndex(1)
    end
    return true
end

--- Advances only if the active addon, course, and current step key match.
-- This prevents unrelated addon events from stepping on each other.
function DBase:TutorialSequence(addonID, tutorialID, stepKey)
    -- Compatibility bridge for existing DanLib numeric chapter/step calls.
    if (_type(addonID) == 'number' and _type(tutorialID) == 'number' and stepKey == nil) then
        local chapter = legacyTutorials[addonID]
        local step = chapter and chapter.Steps[tutorialID]
        if (not chapter or not step) then
            return false
        end
        addonID, tutorialID, stepKey = chapter.AddonID, chapter.ID, step.Key
    end

    if (not _IsValid(DANLIB_TUTORIAL)) then
        return false
    end

    local panel = DANLIB_TUTORIAL
    if (panel.tutorialOwner ~= _tostring(addonID) or panel.tutorialID ~= _tostring(tutorialID)) then
        return false
    end

    if (panel.stepKey ~= _tostring(stepKey)) then
        return false
    end
    return _advanceTutorial(panel, stepKey)
end

-- Deletes the specified cookie. Retained for compatibility with old callers.
function DBase:TutorialDelete(cookieName)
    if (not cookieName) then
        error('cookieName is missing!')
        return
    end

    if (cookieName == 'DanLib.TutorialCompleted') then
        _clearCoreTutorialProgress()
    else
        DCookieUtils:Delete(cookieName)
    end
end

-- Load the built-in keyed courses. Removing a course or setting Enabled=false
-- leaves later courses in place because progress is stored by stable Order.
local coreTutorialSettings = (DanLib.BaseConfig.Tutorials or { }).DanLib or { }
local coreTutorials = coreTutorialSettings.Courses or coreTutorialSettings
local coreTutorialsEnabled = coreTutorialSettings.Enabled ~= false
DBase:RegisterTutorials('DanLib', coreTutorialsEnabled and coreTutorials or { }, true)

local orderedCoreTutorials = { }
if coreTutorialsEnabled then
    for tutorialID, config in _pairs(coreTutorials) do
        if (_type(config) == 'table' and config.Enabled ~= false) then
            orderedCoreTutorials[#orderedCoreTutorials + 1] = {
                ID = _tostring(tutorialID),
                Config = config,
                Order = _tonumber(config.Order)
            }
        end
    end
end

DTable:Sort(orderedCoreTutorials, function(a, b)
    local orderA = a.Order or math.huge
    local orderB = b.Order or math.huge
    if (orderA == orderB) then
        return a.ID < b.ID
    end
    return orderA < orderB
end)

for index, entry in _ipairs(orderedCoreTutorials) do
    local tutorial = _getTutorial('DanLib', entry.ID)
    if tutorial then
        tutorial.Order = entry.Order or index * 10
        tutorial.Legacy = true
        tutorial.LegacyIndex = index
        tutorial.Further = tutorial.ManualAdvance
        legacyTutorials[index] = tutorial
    end
end

_getNextCoreTutorial = function(completedOrder)
    completedOrder = _tonumber(completedOrder) or 0
    for _, entry in _ipairs(orderedCoreTutorials) do
        local tutorial = _getTutorial('DanLib', entry.ID)
        if (tutorial and tutorial.Order > completedOrder) then
            return tutorial
        end
    end
end

local function _setupTutorial(mainMenu)
    local pPlayer = LocalPlayer()
    if (not DBase.HasPermission(pPlayer, 'Tutorial')) then
        return
    end

    local completedOrder = _tonumber(DCookieUtils:GetString('DanLib.TutorialProgressOrder', nil))
    if (completedOrder == nil) then
        local legacyIndex = DCookieUtils:GetNumber('DanLib.TutorialCompleted', 0)
        completedOrder = legacyIndex * 10
        if (legacyIndex > 0) then
            DCookieUtils:Set('DanLib.TutorialProgressOrder', completedOrder)
            for _, tutorial in _ipairs(legacyTutorials) do
                if (tutorial.Order <= completedOrder) then
                    DCookieUtils:Set(tutorial.CookieName, 1)
                end
            end
        end
    end

    local tutorial = _getNextCoreTutorial(completedOrder)
    if (tutorial and not _IsValid(DANLIB_TUTORIAL)) then
        DBase:StartTutorial(tutorial.AddonID, tutorial.ID, mainMenu)
    end
end

DHook:Add('DanLib.MainMenu', 'DanLib.Menu.SetupTutorial', function(mainMenu)
    _setupTutorial(mainMenu)
end)
