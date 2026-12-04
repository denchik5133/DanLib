/***
 *   @addon         DanLib
 *   @component     Notification System
 *   @license       MIT License
 *   @version       3.0.0
 *   @release_date  30/11/2025
 *   @author        denchik, CastleKeeper
 *
 *   @contact       
 *                  Discord: denchik_gm
 *                  Steam: https://steamcommunity.com/profiles/76561199493672657/
 *                  GitHub: https://github.com/denchik5133
 *   
 *   @description   
 *                  Comprehensive notification system with multiple display modes:
 *                  - Center-screen toast notifications (ScreenNotification)
 *                  - Side-stacked popup notifications (SidePopupNotification)
 *                  - Multi-position support (TOP_LEFT, TOP_RIGHT, BOTTOM_LEFT, BOTTOM_RIGHT)
 *                  - Smooth fade animations with separate alpha channels
 *                  - Markup tag support for colored text
 *                  - Automatic text wrapping and size calculation
 *                  - Shadow caching for performance optimization
 *   
 *   @functions     
 *                  - Center notifications use a short priority queue and suppress repeats
 *                  - Unlimited side notifications with auto-stacking
 *                  - Position-based notification grouping
 *                  - Smooth repositioning on notification close
 *                  - Custom easing functions for professional animations
 *                  - Icon type system (ERROR, SUCCESS, WARNING, INFO, ADMIN)
 *                  - Adaptive icon sizing based on notification dimensions
 *                  - Markup tag support with proper size calculation
 *   
 *   @example     
 *                  -- Center notification:
 *                  DBase:ScreenNotification('Title', 'Message', 'SUCCESS', 5)
 *   
 *                  -- Side notification (default top-left):
 *                  DBase:SidePopupNotification('Message', 'INFO', 3)
 *   
 *                  -- Side notification with position:
 *                  DBase:SidePopupNotification('Achievement!', 'ADMIN', 4, 'BOTTOM_RIGHT')
 *   
 *   
 *   @commands      
 *                  danlib_close_side_notifications - Force close all side notifications
 *                  danlib_close_notification - Force close center notification
 *                  danlib_test_side_notifications - Test side notification system
 *                  danlib_popup_debugtest - Test center notification
 *                  danlib_debug_adaptive - Toggle debug mode
 *   
 *   @notes         
 *                  - Markup tags are removed through DUtils:CleanMarkupText() for text sizing
 *                  - Side notifications are grouped and stacked by screen position
 *                  - Center notification queue avoids interrupting active messages
 *                  - Markup tags: {color:red}, {font:name}, {bg:color}, {url:https://example.com}
 *                  - Position presets include custom X/Y offsets per anchor
 */
 
 

local DBase = DanLib.Func
local ui = DanLib.UI
local DUtils = DanLib.Utils
local DTable = DanLib.Table
local DTimer = DanLib.Timer
local DConcommand = DanLib.Concommand
local DCustomUtils = DanLib.CustomUtils.Create

local _IsValid = IsValid
local _ipairs = ipairs
local _pairs = pairs
local _Color = Color
local _mathMax = math.max
local _mathMin = math.min
local _upper = string.upper
local _strformat = string.format
local _tostring = tostring
local _drawText = draw.DrawText
local _drawSimpleText = draw.SimpleText
local _ColorAlpha = ColorAlpha
local _tonumber = tonumber
local _SetAlphaMultiplier = surface.SetAlphaMultiplier

-- CONSTANTS
local NOTIFICATION_WIDTH = 420
local NOTIFICATION_MIN_HEIGHT = 6
local NOTIFICATION_CLOSED_HEIGHT = 0
local ICON_ALPHA_OFFSET = 230
local TEXT_WRAP_WIDTH = 370
local ANIMATION_DURATION = 0.5
local TEXT_ANIMATION_DELAY = 0.1
local TEXT_ANIMATION_DURATION = 0.3
local TEXT_FADE_DURATION = 0.16
local CLOSE_ANIMATION_DURATION = 0.4
local notificationShadowSequence = 0

local function _setupNotificationShadow(panel)
    notificationShadowSequence = notificationShadowSequence + 1
    panel._notificationShadowCacheID = 'danlib_notification_shadow_' .. notificationShadowSequence
    panel:ApplyEvent('OnRemove', function(sl)
        local cacheID = sl._notificationShadowCacheID
        if cacheID then
            DanLib.DrawShadow:Remove(cacheID)
            sl._notificationShadowCacheID = nil
        end
    end)
end

local function _drawNotificationBackground(panel, x, y, w, h, cacheAllowed)
    local cacheID = panel._notificationShadowCacheID
    local previousX = panel._notificationShadowX
    local previousY = panel._notificationShadowY
    local previousW = panel._notificationShadowW
    local previousH = panel._notificationShadowH
    local geometryChanged = previousX ~= nil and (previousX ~= x or previousY ~= y or previousW ~= w or previousH ~= h)

    panel._notificationShadowX = x
    panel._notificationShadowY = y
    panel._notificationShadowW = w
    panel._notificationShadowH = h

    if (geometryChanged or not cacheAllowed) then
        DanLib.DrawShadow:InvalidateCache(cacheID)
    end

    if (cacheAllowed and not geometryChanged and DanLib.DrawShadow:DrawCached(cacheID)) then
        -- The cached texture contains only the blurred shadow. Draw the live
        -- panel body normally so theme colors can still change without a rebuild.
        DUtils:DrawRoundedBox(0, 0, w, h, DBase:Theme('primary_notifi'))
        return
    end

    if (cacheAllowed and not geometryChanged) then
        DanLib.DrawShadow:Begin(cacheID)
        DUtils:DrawRoundedBox(x, y, w, h, DBase:Theme('primary_notifi'))
        DanLib.DrawShadow:End(1, 1, 1, 255, 0, 0, false, w, h, cacheID)
    else
        -- Animated or translucent notifications keep the uncached path so the
        -- shadow follows their position, size, and alpha on every frame.
        DanLib.DrawShadow:Begin()
        DUtils:DrawRoundedBox(x, y, w, h, DBase:Theme('primary_notifi'))
        DanLib.DrawShadow:End(1, 1, 1, 255, 0, 0, false)
    end
end

-- Smooth easing function
local function _smoothEase(t, b, c, d)
    t = t / d
    if (t < 0.5) then
        return b + c * (4 * t * t * t)
    else
        local f = ((2 * t) - 2)
        return b + c * (1 + f * f * f / 2)
    end
end

-- One notification can be active while up to three wait in the priority queue.
local SCREEN_NOTIFICATION_QUEUE_LIMIT = 3
local SCREEN_NOTIFICATION_REPEAT_COOLDOWN = 4
local screenNotificationQueue = { }
local recentScreenNotifications = { }
local activeScreenNotification

local function _normalizeNotificationType(notificationType)
    if (notificationType == 'SUCCESS' and not DanLib.TYPE[notificationType]) then
        return 'CONFIRM'
    end
    return notificationType
end

local function _getScreenNotificationPriority(icon)
    if (icon == 'ERROR') then
        return 3
    elseif (icon == 'WARNING' or icon == 'ADMIN') then
        return 2
    end

    return 1
end

local function _getScreenNotificationKey(title, text, icon, color)
    return _strformat('%d:%s|%d:%s|%d:%s|%s|%s|%s|%s', #title, title, #text, text, #icon, icon, _tostring(color.r), _tostring(color.g), _tostring(color.b), _tostring(color.a))
end

-- Refresh the last-seen time and prune expired signatures so the cache stays
-- limited to notifications seen during the cooldown window.
local function _markScreenNotificationSeen(key, now)
    for notificationKey, lastSeen in _pairs(recentScreenNotifications) do
        if (now - lastSeen >= SCREEN_NOTIFICATION_REPEAT_COOLDOWN) then
            recentScreenNotifications[notificationKey] = nil
        end
    end

    local lastSeen = recentScreenNotifications[key]
    recentScreenNotifications[key] = now
    return lastSeen ~= nil and now - lastSeen < SCREEN_NOTIFICATION_REPEAT_COOLDOWN
end

local function _pruneScreenNotificationQueue()
    for i = #screenNotificationQueue, 1, -1 do
        if (not _IsValid(screenNotificationQueue[i])) then
            DTable:Remove(screenNotificationQueue, i)
        end
    end
end

local function _canQueueScreenNotification(priority)
    if (#screenNotificationQueue < SCREEN_NOTIFICATION_QUEUE_LIMIT) then
        return true
    end

    local lowestPriority = math.huge
    for _, queuedToast in _ipairs(screenNotificationQueue) do
        lowestPriority = _mathMin(lowestPriority, queuedToast._notificationPriority or 1)
    end

    -- A full queue only makes room for a strictly more important notification.
    -- Equal-priority messages keep their original FIFO order.
    return priority > lowestPriority
end

local function _enqueueScreenNotification(toast)
    local insertAt = #screenNotificationQueue + 1
    for i, queuedToast in _ipairs(screenNotificationQueue) do
        if (toast._notificationPriority > (queuedToast._notificationPriority or 1)) then
            insertAt = i
            break
        end
    end
    DTable:Add(screenNotificationQueue, insertAt, toast)

    if (#screenNotificationQueue <= SCREEN_NOTIFICATION_QUEUE_LIMIT) then
        return true
    end

    -- Evict the oldest notification among the lowest-priority entries.
    local dropIndex = 1
    local lowestPriority = screenNotificationQueue[1]._notificationPriority or 1
    for i = 2, #screenNotificationQueue do
        local priority = screenNotificationQueue[i]._notificationPriority or 1
        if (priority < lowestPriority) then
            lowestPriority = priority
            dropIndex = i
        end
    end

    local droppedToast = DTable:Remove(screenNotificationQueue, dropIndex)
    if (_IsValid(droppedToast)) then
        droppedToast._isQueued = false
        droppedToast:OldRemove()
    end

    return droppedToast ~= toast
end

local function scheduleScreenNotificationExpiry(toast, duration)
    toast._lifetimeToken = (toast._lifetimeToken or 0) + 1
    local lifetimeToken = toast._lifetimeToken
    toast._lifetimeDuration = duration
    toast._expiresAt = CurTime() + duration

    DTimer:Simple(duration, function()
        if (_IsValid(toast) and not toast.isRemoving and toast._lifetimeToken == lifetimeToken) then
            toast:Remove()
        end
    end)
end

local startNextScreenNotification

local function _removeQueuedScreenNotification(toast)
    for i = #screenNotificationQueue, 1, -1 do
        if (screenNotificationQueue[i] == toast) then
            DTable:Remove(screenNotificationQueue, i)
            toast._isQueued = false
            toast:OldRemove()
            return true
        end
    end

    return false
end

local function _isSameScreenNotification(toast, title, text, icon, notificationColor)
    local currentColor = toast._notificationColor
    return toast._notificationTitle == title and toast._notificationBody == text and toast._notificationType == icon and currentColor and currentColor.r == notificationColor.r and currentColor.g == notificationColor.g and currentColor.b == notificationColor.b and currentColor.a == notificationColor.a
end

local function _activateScreenNotification(toast)
    activeScreenNotification = toast
    ON_SCREEN_POPUP_NOTIFI = toast
    toast._isQueued = false
    toast._lifetimeStarted = false
    toast.isRemoving = false
    toast.drawtext = false
    toast.alpha = 0
    toast.textAlpha = 0
    toast.ProgressSize = 0
    toast:SetVisible(true)
    toast:SetSize(NOTIFICATION_WIDTH, NOTIFICATION_MIN_HEIGHT)
    toast:SetPos(toast._startX, 100)
    toast:Create()

    -- Start the reading time after the opening animation. Repeated identical
    -- notifications received during the opening update toast.time and are
    -- therefore coalesced into this single timer.
    DTimer:Simple(ANIMATION_DURATION, function()
        if (_IsValid(toast) and activeScreenNotification == toast and not toast.isRemoving) then
            toast._lifetimeStarted = true
            scheduleScreenNotificationExpiry(toast, toast.time)
        end
    end)
end

startNextScreenNotification = function()
    if _IsValid(activeScreenNotification) then
        return
    end

    activeScreenNotification = nil
    while (#screenNotificationQueue > 0) do
        local toast = DTable:Remove(screenNotificationQueue, 1)
        if _IsValid(toast) then
            _activateScreenNotification(toast)
            return
        end
    end

    ON_SCREEN_POPUP_NOTIFI = nil
end

local previousScreenNotification = ON_SCREEN_POPUP_NOTIFI
if _IsValid(previousScreenNotification) then
    local remove = previousScreenNotification.OldRemove or previousScreenNotification.Remove
    if remove then
        remove(previousScreenNotification)
    end
end
ON_SCREEN_POPUP_NOTIFI = nil

local previousUIPopupNotification = ON_UI_POPUP_NOTIFI
if _IsValid(previousUIPopupNotification) then
    previousUIPopupNotification:Remove()
end
ON_UI_POPUP_NOTIFI = nil

--- Function for creating notifications on the screen
-- Displays a smooth animated notification toast at the top center of the screen.
-- Notifications are shown one at a time; higher-priority messages move ahead
-- of lower-priority queued messages, and identical active/queued messages merge.
--
-- @param title (string): Notification title text (shown in bold)
-- @param text (string): Notification message body (supports multi-line text)
-- @param icon (string): Notification icon type - one of:
--   • 'ERROR'   - Red notification for errors and failures
--   • 'SUCCESS' - Green notification for successful operations
--   • 'WARNING' - Yellow/Orange notification for warnings
--   • 'INFO'    - Blue notification for informational messages
--   • 'ADMIN'   - Purple notification for admin actions
-- @param time (number): Display duration in seconds (default: 5)
--   • Minimum recommended: 3 seconds
--   • Maximum recommended: 15 seconds
-- @param color (Color): Custom notification color (optional)
--   • If not specified, uses the default color for the icon type
--   • Overrides the icon type color scheme
-- @return toast (EditablePanel|nil): The active or queued notification panel.
--   Returns nil when the message is suppressed as a recent repeat or dropped
--   because the queue is full of equally or more important messages.
--   • Can be used to manually close the notification early
--   • Example: local notif = DBase:ScreenNotification(...); notif:Remove()
--
-- @usage
--      - Manually close notification early
--      local notif = DBase:ScreenNotification('Processing', 'Please wait...', 'INFO', 999)
--      DTimer:Simple(2, function()
--          if IsValid(notif) then
--              notif:Remove() -- Close after 2 seconds instead of 999
--          end
--      end)
--
-- @usage
--      - Custom color notification (overrides icon color)
--      DBase:ScreenNotification('Custom', 'This is purple!', 'INFO', 5, Color(150, 0, 255))
--
-- @usage
--      - Notification in a hook
--      hook.Add('PlayerDeath', 'NotifyDeath', function(victim, inflictor, attacker)
--          if attacker:IsPlayer() and attacker ~= victim then
--              DBase:ScreenNotification('Kill', attacker:Nick() .. ' eliminated ' .. victim:Nick(), 'INFO', 4)
--          end
--      end)
--
-- @usage
--      Notification with validation
--      local function SaveConfig()
--          local success, err = pcall(function()
--              -- Save logic here
--          end)
--     
--          if success then
--              DBase:ScreenNotification('Saved', 'Configuration saved!', 'SUCCESS', 3)
--          else
--              DBase:ScreenNotification('Error', 'Failed to save: ' .. tostring(err), 'ERROR', 8)
--          end
--      end
--
-- @usage
--      Clickable URL in the notification body
--      DBase:ScreenNotification('Help', '{url:https://example.com}Open docs{/url}', 'INFO', 5)
--
-- @note Only one notification is displayed at a time, with up to three waiting.
--       ERROR messages have highest queue priority; WARNING and ADMIN are next.
--       INFO and other types wait behind them. The active toast is not interrupted.
-- @note Identical active or queued messages are merged. Repeats are suppressed
--       for four seconds after the last matching call.
--
-- @note Available icon types and their default colors:
--       ERROR   → Red (#E74C3C)
--       SUCCESS → Green (#2ECC71)
--       WARNING → Orange (#F39C12)
--       INFO    → Blue (#3498DB)
--       ADMIN   → Purple (#9B59B6)
function DBase:ScreenNotification(title, text, icon, time, color)
    title = title or DBase:L('#no.data')
    text = text or ''
    icon = _normalizeNotificationType(icon or 'ERROR')
    local duration = _mathMax(0.1, _tonumber(time) or 5)
    local notificationColor = color or DanLib.TYPE_COLOR[icon] or DanLib.TYPE_COLOR['ERROR']
    local notificationPriority = _getScreenNotificationPriority(icon)
    local notificationKey = _getScreenNotificationKey(title, text, icon, notificationColor)
    local now = CurTime()

    if (not _IsValid(activeScreenNotification)) then
        activeScreenNotification = nil
        startNextScreenNotification()
    end

    if (_IsValid(activeScreenNotification) and not activeScreenNotification.isRemoving and _isSameScreenNotification(activeScreenNotification, title, text, icon, notificationColor)) then
        _markScreenNotificationSeen(notificationKey, now)
        -- Reuse the visible toast without restarting its lifetime; repeated
        -- events must not keep the same notification on screen indefinitely.
        return activeScreenNotification
    end

    _pruneScreenNotificationQueue()
    for _, queuedToast in _ipairs(screenNotificationQueue) do
        if (_IsValid(queuedToast) and _isSameScreenNotification(queuedToast, title, text, icon, notificationColor)) then
            _markScreenNotificationSeen(notificationKey, now)
            queuedToast.time = _mathMax(queuedToast.time, duration)
            return queuedToast
        end
    end

    if (_markScreenNotificationSeen(notificationKey, now)) then
        return nil
    end

    if (_IsValid(activeScreenNotification) and not _canQueueScreenNotification(notificationPriority)) then
        return nil
    end

    -- Creating a new notification toast
    local toast = DCustomUtils()
    _setupNotificationShadow(toast)
    local defaultFont18 = 'danlib_font_18'
    
    -- Setting the title, text and icon
    toast.title = title
    toast._titleUpperSource = title
    toast._titleUpper = _upper(title)
    toast.text = DUtils:TextWrap(text, defaultFont18, TEXT_WRAP_WIDTH, true)
    -- Compile markup once; per-frame DrawParseText with animated alpha bypasses its cache.
    toast._markupSource = toast.text
    toast.markup = DUtils:CreateMarkup(toast.text, defaultFont18, DBase:Theme('text'), TEXT_WRAP_WIDTH, toast)
    toast.icon = (DanLib.TYPE[icon] or DanLib.TYPE['ERROR'])
    toast.color = notificationColor
    toast.time = duration
    toast._notificationTitle = title
    toast._notificationBody = text
    toast._notificationType = icon
    toast._notificationColor = notificationColor
    toast._notificationPriority = notificationPriority
    toast.text_h = DUtils:TextSize(toast.text, defaultFont18).h

    -- Initial position and size
    local startX = DanLib.ScrW / 2 - NOTIFICATION_WIDTH / 2
    toast._startX = startX
    local finalHeight = 44 + toast.text_h
    
    toast:SetSize(NOTIFICATION_WIDTH, NOTIFICATION_MIN_HEIGHT) -- The initial size is small
    toast:SetPos(startX, 100) -- Starting position at the bottom
    toast:SetDrawOnTop(true)
    toast.alpha = 0
    toast.textAlpha = 0
    toast.drawtext = false
    toast.ProgressSize = 0
    toast.isRemoving = false

    -- Enhanced Paint function
    toast:ApplyEvent(nil, function(sl, w, h)
        local x, y = sl:LocalToScreen(0, 0)
        _drawNotificationBackground(sl, x, y, w, h, true)
        
        -- Draw colored borders
        DUtils:DrawRoundedMask(6, 0, 0, w, h, function()
            DUtils:DrawRoundedBox(0, 0, 4, h, sl.color)
            DUtils:DrawRoundedBox(w - 4, 0, 4, h, sl.color)
        end)
        
        -- Calculate adaptive icon size and position
        local iconSize = DUtils:CalculateAdaptiveIconSize(w, h, 32, 124)
    
        -- Center icon in the right area of notification
        local iconX = w - iconSize - 15
        local iconY = h * 0.5 - iconSize * 0.5
        
        -- The icon is dim (textAlpha - 230)
        local iconAlpha = _mathMax(0, sl.textAlpha - ICON_ALPHA_OFFSET)
        if (iconAlpha > 0) then
            DUtils:DrawIcon(iconX, iconY, iconSize, iconSize, sl.icon, _ColorAlpha(sl.color, iconAlpha))
        end
        
        -- Draw text content
        if (sl.textAlpha > 0) then
            if (sl._titleUpperSource ~= sl.title) then
                sl._titleUpperSource = sl.title
                sl._titleUpper = _upper(sl.title)
            end

            if (sl._markupSource ~= sl.text) then
                if (sl.markup and sl.markup.UnbindFromPanel) then
                    sl.markup:UnbindFromPanel()
                end
                sl._markupSource = sl.text
                sl.markup = DUtils:CreateMarkup(sl.text, defaultFont18, DBase:Theme('text'), TEXT_WRAP_WIDTH, sl)
            end

            _drawText(sl._titleUpper, 'danlib_font_20', 30, 8, _ColorAlpha(sl.color, sl.textAlpha))
            if sl.markup then
                sl.markup:Draw(30, 32, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP, sl.textAlpha, TEXT_ALIGN_LEFT)
            end
        end
        
        -- Debug info
        if DanLib.DEBUG_MODE then
            _drawSimpleText(_strformat('BG: %d | Text: %d | Icon: %d', sl.alpha, sl.textAlpha, iconAlpha), 'danlib_font_16', 5, h - 15, _Color(255, 255, 255, 100))
        end
    end)

    -- ANIMATION OF THE OPENING
    toast:ApplyEvent('Create', function(sl)
        sl.drawtext = false
        sl.ProgressSize = 0
        sl.alpha = 0
        sl.textAlpha = 0
        -- Height animation (5 → finalHeight)
        sl:ApplyLerpHeight(finalHeight, 0.5, function()
            if (not _IsValid(sl)) then
                return
            end
            sl.drawtext = true
        end, _smoothEase)
        sl:ApplyLerpMoveY(40, 0.5) -- Y position animation (120 → 40)
        sl:ApplyLerp('alpha', 255, 0.5) -- Background animation (0 → 255)
        
        -- Text animation with a delay (so that the window grows first)
        DTimer:Simple(0.1, function()
            if _IsValid(sl) then
                sl:ApplyLerp('textAlpha', 255, 0.3)
            end
        end)
    end)

    -- CLOSING ANIMATION
    toast.OldRemove = toast.Remove
    function toast:Remove()
        if self._isQueued then
            _removeQueuedScreenNotification(self)
            return
        end

        if self.isRemoving then
            return
        end

        if (activeScreenNotification ~= self) then
            self:OldRemove()
            return
        end

        self.isRemoving = true
        self._lifetimeToken = (self._lifetimeToken or 0) + 1
        self.ProgressSize = 0
        self.drawtext = false
        
        self:ApplyLerp('textAlpha', 0, TEXT_FADE_DURATION)
        -- Roll the panel closed in place: keep its top edge fixed and collapse
        -- the height to zero instead of translating the whole toast.
        self:ApplyLerpHeight(NOTIFICATION_CLOSED_HEIGHT, CLOSE_ANIMATION_DURATION, nil, _smoothEase)
        self:ApplyLerp('alpha', 0, CLOSE_ANIMATION_DURATION, function()
            if _IsValid(self) then
                local wasActive = (activeScreenNotification == self)
                self:OldRemove()
                if wasActive then
                    activeScreenNotification = nil
                end

                if (ON_SCREEN_POPUP_NOTIFI == self) then
                    ON_SCREEN_POPUP_NOTIFI = nil
                end

                if wasActive then
                    startNextScreenNotification()
                end
            end
        end)
    end

    if _IsValid(activeScreenNotification) then
        toast._isQueued = true
        toast:SetVisible(false)
        if (not _enqueueScreenNotification(toast)) then
            return nil
        end
    else
        _activateScreenNotification(toast)
    end

    return toast
end

DConcommand:Add('danlib_popup_debugtest', function(pPlayer)
    if (pPlayer:SteamID64() ~= '76561198405398290' and pPlayer:SteamID64() ~= '76561199493672657') then
        return false, print 'This command is intended for the developer only. It is only used for testing purposes.'
    end

    DBase:ScreenNotification('CONFIG FILED', "The ability to save data about how a user wants to use an application is an important part of programming. Fortunately, it's a common task for programmers, so much of the work has probably already been done. Find a good library for encoding and decoding into an open format, and you can provide a persistent and consistent user experience.", 'ADMIN')
end)


-- ============================================
-- SIDE POPUP NOTIFICATION SYSTEM
-- ============================================

-- Constants for side notifications
local SIDE_NOTIFICATION_SPACING = 10
local SIDE_NOTIFICATION_START_Y = 10
local SIDE_NOTIFICATION_START_X = 15
local SIDE_NOTIFICATION_ICON_MIN_SIZE = 32
local SIDE_NOTIFICATION_PADDING_Y = 8
local SIDE_NOTIFICATION_TEXT_PADDING_X = 15
local SIDE_NOTIFICATION_SINGLE_LINE_ICON_MIN_SIZE = 24
local SIDE_NOTIFICATION_SINGLE_LINE_PADDING_Y = 6
local SIDE_NOTIFICATION_MIN_WIDTH = 60
local SIDE_NOTIFICATION_MAX_WIDTH = 420
local SIDE_NOTIFICATION_TEXT_WRAP = 390
local SIDE_NOTIFICATION_FADE_IN = 0.5
local SIDE_NOTIFICATION_FADE_OUT = 0.5
local SIDE_NOTIFICATION_REPOSITION_DURATION = 0.3

-- Storage for active side notifications
-- Position presets
local NOTIFICATION_POSITIONS = {
    TOP_LEFT = {
        x = 15,
        y = 10,
        anchorX = 'left',
        anchorY = 'top'
    },
    TOP_RIGHT = {
        x = 15,
        y = 10,
        anchorX = 'right',
        anchorY = 'top'
    },
    BOTTOM_LEFT = {
        x = 15,
        y = 40,
        anchorX = 'left',
        anchorY = 'bottom'
    },
    BOTTOM_RIGHT = {
        x = 15,
        y = 80,
        anchorX = 'right',
        anchorY = 'bottom'
    }
}

-- Storage for active notifications (separated by position)
local NotificationPanels = {
    TOP_LEFT = { },
    TOP_RIGHT = { },
    BOTTOM_LEFT = { },
    BOTTOM_RIGHT = { }
}

-- Helper: Calculate position based on anchor
local function CalculateNotificationPosition(totalWidth, totalHeight, position, stackOffset)
    local posConfig = NOTIFICATION_POSITIONS[position]
    if (not posConfig) then
        posConfig = NOTIFICATION_POSITIONS.TOP_LEFT
    end
    
    local x, y
    local scrW, scrH = DanLib.ScrW, DanLib.ScrH
    
    -- Calculate X
    if (posConfig.anchorX == 'right') then
        x = scrW - totalWidth - posConfig.x
    else
        x = posConfig.x
    end
    
    -- Calculate Y
    if (posConfig.anchorY == 'bottom') then
        y = scrH - totalHeight - posConfig.y - stackOffset
    else
        y = posConfig.y + stackOffset
    end
    
    return x, y
end

-- Helper: Reposition notifications for a specific position
local function RepositionNotifications(position)
    local panels = NotificationPanels[position] or { }
    local currentOffset = 0
    
    for i, panel in _ipairs(panels) do
        if _IsValid(panel) then
            local x, y = CalculateNotificationPosition(panel:GetWide(), panel:GetTall(), position, currentOffset)
            panel:ApplyLerpMove(x, y, SIDE_NOTIFICATION_REPOSITION_DURATION)
            currentOffset = currentOffset + panel:GetTall() + SIDE_NOTIFICATION_SPACING
        end
    end
end

--- Side Pop-up Notification
-- Displays a notification message at the side of the screen (top-left by default).
-- Multiple notifications can be shown simultaneously and will stack vertically.
-- Long text automatically wraps to multiple lines with a maximum width limit.
-- When a notification is removed, remaining notifications smoothly reposition themselves.
--
-- @param text (string): The text message to display (supports markup tags and multi-line text)
-- @param type (string): The type of notification which determines its color and icon
--   • 'ERROR'   - Red notification for errors
--   • 'SUCCESS' - Green notification for success
--   • 'WARNING' - Yellow/Orange notification for warnings
--   • 'INFO'    - Blue notification for information
--   • 'ADMIN'   - Purple notification for admin actions
-- @param time (number): Display duration in seconds (default: 5)
-- @param position (string): Screen position (default: 'TOP_LEFT')
--   • 'TOP_LEFT'     - Top-left corner (default)
--   • 'TOP_RIGHT'    - Top-right corner (popular)
--   • 'BOTTOM_LEFT'  - Bottom-left corner
--   • 'BOTTOM_RIGHT' - Bottom-right corner (Steam-style)
--
-- @usage DBase:SidePopupNotification('File saved successfully!', 'SUCCESS', 3)
--        DBase:SidePopupNotification('This is a very long message that will automatically wrap', 'INFO', 8)
--        DBase:SidePopupNotification('{color:red}Error:{/color:} Connection failed!', 'ERROR', 5)
--        DBase:SidePopupNotification('{url:https://example.com}Open docs{/url}', 'INFO', 5)
--        DBase:SidePopupNotification('Achievement!', 'INFO', 4, 'BOTTOM_RIGHT')
--
-- @note Multiple notifications can be displayed simultaneously and will stack vertically.
-- @note Long text automatically wraps to prevent notifications from extending across the screen.
-- @note Use 'danlib_close_side_notifications' console command to force close all notifications.
function DBase:SidePopupNotification(text, type, time, position)
    text = text or ''
    type = _normalizeNotificationType(type or 'ERROR')
    time = _mathMax(0.1, _tonumber(time) or 5)
    position = position or 'TOP_LEFT'
    
    -- Validate position
    if (not NOTIFICATION_POSITIONS[position]) then
        position = 'TOP_LEFT'
    end
    
    local defaultFont = 'danlib_font_18'
    local textWithoutTags = DUtils:CleanMarkupText(text)
    local wrappedText = DUtils:TextWrap(textWithoutTags, defaultFont, SIDE_NOTIFICATION_TEXT_WRAP, false)
    local textSize = DUtils:TextSize(wrappedText, defaultFont)
    local isSingleLine = not wrappedText:find('\n', 1, true)
    local iconMinSize = isSingleLine and SIDE_NOTIFICATION_SINGLE_LINE_ICON_MIN_SIZE or SIDE_NOTIFICATION_ICON_MIN_SIZE
    local paddingY = isSingleLine and SIDE_NOTIFICATION_SINGLE_LINE_PADDING_Y or SIDE_NOTIFICATION_PADDING_Y
    
    -- Width is based only on the text and its side padding; the watermark reserves no layout space.
    local totalWidth = _mathMax(_mathMin(textSize.w + SIDE_NOTIFICATION_TEXT_PADDING_X * 2, SIDE_NOTIFICATION_MAX_WIDTH), SIDE_NOTIFICATION_MIN_WIDTH)
    local textHeightWithPadding = textSize.h + (paddingY * 2)
    local iconHeightWithPadding = iconMinSize + (paddingY * 2)
    local totalHeight = _mathMax(textHeightWithPadding, iconHeightWithPadding)
    
    -- Calculate stack offset
    local stackOffset = 0
    for _, p in _ipairs(NotificationPanels[position]) do
        if _IsValid(p) then
            stackOffset = stackOffset + p:GetTall() + SIDE_NOTIFICATION_SPACING
        end
    end
    
    -- Calculate position
    local startX, startY = CalculateNotificationPosition(totalWidth, totalHeight, position, stackOffset)
    
    -- Create panel
    local panel = DCustomUtils()
    _setupNotificationShadow(panel)
    panel:SetSize(totalWidth, totalHeight)
    panel:SetPos(startX, startY)
    panel:SetDrawOnTop(true)
    panel.alpha = 0
    panel.position = position -- Store position for repositioning
    
    panel.Icon = (DanLib.TYPE[type] or DanLib.TYPE['ERROR'])
    panel.Color = (DanLib.TYPE_COLOR[type] or DanLib.TYPE_COLOR['ERROR'])
    panel.isRemoving = false
    panel.iconMinSize = iconMinSize
    
    -- Markup
    local textColor = DBase:Theme('text')
    panel.markup = DUtils:CreateMarkup(text, defaultFont, textColor, SIDE_NOTIFICATION_TEXT_WRAP, panel)
    panel.textHeight = textSize.h
    
    -- Paint
    panel:ApplyEvent(nil, function(sl, w, h)
        if (sl.alpha and sl.alpha < 255) then
            _SetAlphaMultiplier(sl.alpha / 255)
        end
        
        local x, y = sl:LocalToScreen(0, 0)
        _drawNotificationBackground(sl, x, y, w, h, sl.alpha >= 255)
        
        DUtils:DrawRoundedMask(6, 0, 0, w, h, function()
            DUtils:DrawRoundedBox(0, 0, 4, h, sl.Color)
            DUtils:DrawRoundedBox(w - 4, 0, 4, h, sl.Color)
        end)
        
        -- Draw the type icon as a low-alpha watermark, using the center toast's scaling rule.
        local iconSize = DUtils:CalculateAdaptiveIconSize(w, h, sl.iconMinSize, 124)
        local iconY = (h - iconSize) / 2
        local iconX = w - iconSize - 15
        local iconAlpha = _mathMax(0, 255 - ICON_ALPHA_OFFSET)
        DUtils:DrawIcon(iconX, iconY, iconSize, iconSize, sl.Icon, _ColorAlpha(sl.Color, iconAlpha))
        
        if (sl.markup and sl.textHeight) then
            local textY = (h - sl.textHeight) / 2
            sl.markup:Draw(SIDE_NOTIFICATION_TEXT_PADDING_X, textY, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP, nil, TEXT_ALIGN_LEFT)
        end
        
        if (sl.alpha and sl.alpha < 255) then
            _SetAlphaMultiplier(1)
        end
    end)
    
    -- Add to position-specific list
    DTable:Add(NotificationPanels[position], panel)
    
    -- Fade in
    panel:ApplyLerp('alpha', 255, SIDE_NOTIFICATION_FADE_IN)
    
    -- Auto-close
    DTimer:Simple(time, function()
        if (not _IsValid(panel) or panel.isRemoving) then
            return
        end
        
        panel.isRemoving = true
        panel:ApplyLerp('alpha', 0, SIDE_NOTIFICATION_FADE_OUT, function()
            if (not _IsValid(panel)) then
                return
            end
            
            -- Remove from position-specific list
            for i, p in _ipairs(NotificationPanels[position]) do
                if (p == panel) then
                    DTable:Remove(NotificationPanels[position], i)
                    panel:Remove()
                    
                    -- Reposition remaining notifications
                    RepositionNotifications(position)
                    break
                end
            end
        end)
    end)
    
    return panel
end

-- THE COMMAND TO CLOSE ALL NOTIFICATIONS URGENTLY
DConcommand:Add('danlib_close_side_notifications', function(pPlayer)
    local count = 0

    for _, panels in _pairs(NotificationPanels) do
        for i = #panels, 1, -1 do
            local panel = panels[i]
            if _IsValid(panel) then
                panel:Remove()
                count = count + 1
            end
            _tableRemove(panels, i)
        end
    end
    
    print('[DanLib] All side notifications closed (' .. count .. ' removed)')
end)

-- THE COMMAND FOR THE TEST
DConcommand:Add('danlib_test_side_notifications', function(pPlayer)
    if (pPlayer:SteamID64() ~= '76561198405398290' and pPlayer:SteamID64() ~= '76561199493672657') then
        return false, print 'This command is intended for the developer only.'
    end
    
    -- Test 1: Short Message
    DBase:SidePopupNotification('Short message', 'INFO', 3)
    
    -- Test 2: Long message (hyphenation)
    DTimer:Simple(0.5, function()
        DBase:SidePopupNotification('This is a very long message that will automatically wrap to multiple lines instead of extending across the entire screen', 'SUCCESS', 5)
    end)
    
    -- Test 3: With markup
    DTimer:Simple(1, function()
        DBase:SidePopupNotification('{color:red}Error:{/color:} Connection failed!', 'ERROR', 4)
    end)
    
    -- Test 4: Spam (10 notifications)
    for i = 1, 10 do
        DTimer:Simple(1.5 + i * 0.2, function()
            DBase:SidePopupNotification('Message #' .. i, 'ADMIN', 3, 'TOP_RIGHT')
        end)
    end
    
    print('[DanLib] Side notification test started!')
end)


-- Debug mode toggle
DConcommand:Add('danlib_debug_adaptive', function(pPlayer, cmd, args)
    if (not _IsValid(pPlayer)) then
        return
    end
    
    DanLib.DEBUG_MODE = not DanLib.DEBUG_MODE
    print('DanLib Adaptive Scaling Debug Mode: ' .. (DanLib.DEBUG_MODE and 'ON' or 'OFF'))
end)

-- EMERGENCY CLOSURE COMMAND
DConcommand:Add('danlib_close_notification', function(pPlayer, cmd, args)
    local count = 0

    if _IsValid(activeScreenNotification) then
        activeScreenNotification._lifetimeToken = (activeScreenNotification._lifetimeToken or 0) + 1
        activeScreenNotification:OldRemove()
        activeScreenNotification = nil
        count = count + 1
    end

    if (ON_SCREEN_POPUP_NOTIFI) then
        ON_SCREEN_POPUP_NOTIFI = nil
    end

    for i = #screenNotificationQueue, 1, -1 do
        local toast = _tableRemove(screenNotificationQueue, i)
        if _IsValid(toast) then
            toast._isQueued = false
            toast:OldRemove()
            count = count + 1
        end
    end

    print('[DanLib] Center notifications forcefully closed (' .. count .. ' removed)')
end)
