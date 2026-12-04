/***
 *   @addon         DanLib
 *   @component     UI Sidenav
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

local NAVIGATION = DanLib.UiPanel()

local _IsValid = IsValid
local _floor = math.floor
local _Color = Color
local _max = math.max
local _min = math.min

local ICON_SIZE = 24
local INACTIVE_ICON_COLOR = _Color(100, 100, 100)

--- Initializes the navigation panel
function NAVIGATION:Init()
	-- Layout configuration
	self:Dock(LEFT)
	self:DockPadding(6, 8, 6, 8)
	self:SetWide(52)

	-- Container for the icons
	self.container = self:Add('EditablePanel')
	self.container:Dock(FILL)

	-- Layout for the pages
	self.pages = self.container:Add('DIconLayout')
	self.pages:Dock(FILL)
	self.pages:SetSpaceY(4)

	self.activeTab = nil
	self._lastActiveTab = nil

	-- Close button with functionality
	self.closeButton = self:AddIcon(DanLib.Config.Materials['Close'], DBase:L('#close'), function()
		self.Container:SetAlpha(180)
		self.Container:AlphaTo(0, 0.3)
        self.MainMenu:SetAlpha(255)
        self.MainMenu:AlphaTo(0, 0.2, 0, function()
            DBase:TutorialSequence('DanLib', 'conclusion', 'menu_closed')
            self.MainMenu:Remove()
        end)

        if _IsValid(DANLIB_TUTORIAL) then
            DANLIB_TUTORIAL:SetAlpha(255)
            DANLIB_TUTORIAL:AlphaTo(0, 0.2)
        end
	end)
	self.closeButton:Dock(BOTTOM)
end

--- Shows or hides the built-in close button.
-- @param visible (boolean): Whether the close button should be visible.
-- @return (Panel): Returns self for method chaining.
function NAVIGATION:SetCloseButtonVisible(visible)
	if _IsValid(self.closeButton) then
		self.closeButton:SetVisible(visible == true)
	end

	return self
end

--- Adds a new tab to the navigation
-- @param ico: The icon for the tab
-- @param name: The display name of the tab
-- @param cback: The callback function when the tab is clicked
function NAVIGATION:AddTab(ico, name, cback)
	return self:AddIcon(ico, name, cback, self.pages)
end

--- Adds an icon to the navigation
-- @param ico: The icon to display
-- @param name: The tooltip text
-- @param cback: The callback function on click
-- @param parent: The parent panel for the icon
-- @return The created icon panel
function NAVIGATION:AddIcon(ico, name, cback, parent)
	local isPageTab = parent == self.pages
	local buttonParent = parent or self.container
	local initialIconColor = isPageTab and INACTIVE_ICON_COLOR or DBase:Theme('mat', 150)
	local button = DBase.CreateUIButton(buttonParent, {
		background = false,
		hover = { DBase:Theme('button_hovered', 40), nil, 6 },
		size = { 40, 40 },
		icon = { ico, initialIconColor, ICON_SIZE },
		tooltip = { name, nil, nil, LEFT },
		think = function(sl)
			local availableSize = buttonParent:GetWide()
			if (availableSize <= 0) then
				return
			end

			local targetSize = _floor(availableSize)
			if (sl:GetWide() ~= targetSize or sl:GetTall() ~= targetSize) then
				sl:SetSize(targetSize, targetSize)
			end

			local targetIconSize = _max(1, _min(ICON_SIZE, targetSize - 12))
			if (sl._navigationIconSize ~= targetIconSize) then
				sl._navigationIconSize = targetIconSize
				if sl._navigationIcon then
					sl:SetIcon(sl._navigationIcon, sl._iconColor, targetIconSize)
				end
			end
		end,
		paint = isPageTab and function(sl, w, h)
			if sl._navigationActive then
				DUtils:DrawRoundedBox(0, 0, w, h, DBase:Theme('button_hovered', 50))
				local indicatorHeight = _max(0, _min(22, h - 12))
				if (indicatorHeight > 0) then
					DUtils:DrawRoundedBox(0, (h - indicatorHeight) * 0.5, 3, indicatorHeight, DBase:Theme('decor'))
				end
			end
		end or nil,
		click = cback and function(sl)
			cback(sl)

			if (self.activeTab ~= sl) then
				self.activeTab = sl
				self:UpdateActiveTab()
			end
		end or nil
	})

	button._navigationIcon = ico
	button._navigationIconSize = ICON_SIZE
	button.Click = cback

	return button
end

-- Updates the visual state of the active tab
function NAVIGATION:UpdateActiveTab()
	local activeTab = self.activeTab
	local previousTab = self._lastActiveTab

	if (_IsValid(previousTab) and previousTab ~= activeTab and previousTab._navigationIcon) then
		previousTab._navigationActive = false
		previousTab:SetIcon(previousTab._navigationIcon, INACTIVE_ICON_COLOR, previousTab._navigationIconSize)
	end

	if (_IsValid(activeTab) and activeTab._navigationIcon) then
		activeTab._navigationActive = true
		activeTab:SetIcon(activeTab._navigationIcon, DBase:Theme('mat', 150), activeTab._navigationIconSize)
	end

	self._lastActiveTab = activeTab
end

-- Paint function for custom drawing
function NAVIGATION:Paint(w, h)
	DUtils:DrawRoundedLeftBox(0, 0, w, h, DBase:Theme('secondary_dark'))
end

NAVIGATION:Register('DanLib.UI.Sidenav')
