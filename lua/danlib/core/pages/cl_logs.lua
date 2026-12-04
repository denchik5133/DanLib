/***
 *   @addon         DanLib
 *   @component     Logs Page
 *   @license       MIT License
 *   @version       2.1.0
 *   @release_date  26/11/2026
 *   @author        denchik, CastleKeeper
 *
 *   @description   Client-side UI for Discord logging configuration.
 *                  Uses the public metadata of DanLib.Logs.Registry.
 */

local DBase = DanLib.Func
local DUI = DanLib.UI
local DNet = DanLib.Net
local DTable = DanLib.Table
local DTimer = DanLib.Timer
local DMaterial = DanLib.Config.Materials
local DCustomUtils = DanLib.CustomUtils.Create
local LOGS = DanLib.UiPanel()
local DUtils = DanLib.Utils

local _IsValid = IsValid
local _type = type
local _pairs = pairs
local _ipairs = ipairs
local _lower = string.lower
local _ostime = os.time
local _CurTime = CurTime
local _Color = Color
local _drawSimpleText = draw.SimpleText
local _stringFormat = string.format
local _floor = math.floor
local _tonumber = tonumber

local defaultFont = 'danlib_font_18'
local secondaryFont = 'danlib_font_16'
local CONFIG_POPUP_WIDTH = 650
local CONFIG_POPUP_HEIGHT = 400
local MODULE_OPTION_ROW_HEIGHT = 55

local WEBHOOK_CHECK = {
    VERIFIED = 0,
    INVALID = 1,
    RATE_LIMITED = 2,
    UNAVAILABLE = 3,
    DENIED = 4,
    BAD_FORMAT = 5
}

-- Registry synchronization protocol.
-- The matching server handler is documented after the file.
local REGISTRY_REQUEST = 'DanLib.Logs.RequestRegistry'
local REGISTRY_RESPONSE = 'DanLib.Logs.RegistryResponse'
local REGISTRY_REQUEST_TIMEOUT = 15

local configContainer
local activeConfigPopup
local nextWebhookCheckID = 0
local pendingWebhookChecks = { }
local registryRequestPending = false
local registryRequestTime = 0

DanLib.Logs = DanLib.Logs or { }
DanLib.Logs.ClientRegistry = DanLib.Logs.ClientRegistry or { }
local ClientRegistry = DanLib.Logs.ClientRegistry

local function _removeVirtualRowChildren(panel)
    if (not _IsValid(panel)) then return end

    local children = panel:GetChildren()
    for index = #children, 1, -1 do
        local child = children[index]
        if _IsValid(child) then
            local linkedPanel = child.con
            if (_IsValid(linkedPanel) and linkedPanel ~= child) then
                linkedPanel:Remove()
            end

            local shadowState = child._danlibShadowState
            if (shadowState and _IsValid(shadowState.panel)) then
                shadowState.panel:Remove()
            end

            child.con = nil
            _removeVirtualRowChildren(child)
            child:Remove()
        end
    end
end

local function _normalizeWebhook(url)
    if (_type(url) ~= 'string' or #url > 512) then
        return
    end

    url = url:match('^%s*(.-)%s*$')
    local scheme, host, webhookID, token = url:match('^([^:]+)://([^/]+)/api/webhooks/(%d+)/([%w._%-]+)$')
    if (not scheme or _lower(scheme) ~= 'https' or not webhookID or not token) then
        return
    end

    host = _lower(host)
    if (host ~= 'discord.com' and host ~= 'discordapp.com') then
        return
    end

    if (#webhookID < 17 or #webhookID > 20 or #token > 256) then
        return
    end

    return 'https://discord.com/api/webhooks/' .. webhookID .. '/' .. token
end

local function _isValidWebhook(url)
    return _normalizeWebhook(url) ~= nil
end

local function _showWebhookCheckResult(status)
    local message
    local notificationType = 'ERROR'

    if (status == WEBHOOK_CHECK.VERIFIED) then
        message = DBase:L('#logs.webhook.valid')
        notificationType = 'SUCCESS'
    elseif (status == WEBHOOK_CHECK.INVALID) then
        message = DBase:L('#logs.webhook.invalid')
    elseif (status == WEBHOOK_CHECK.RATE_LIMITED) then
        message = DBase:L('#logs.webhook.rate_limited')
        notificationType = 'WARNING'
    elseif (status == WEBHOOK_CHECK.BAD_FORMAT) then
        message = DBase:L('#logs.webhook.invalid_format')
    elseif (status == WEBHOOK_CHECK.DENIED) then
        message = DBase:L('#access.denied')
    else
        message = DBase:L('#logs.webhook.unavailable')
        notificationType = 'WARNING'
    end

    DBase:SidePopupNotification(message, notificationType, 5)
end

DNet:On('DanLib.Logs.WebhookValidationResult', function()
    local requestID = DNet:UInt(16)
    local status = DNet:UInt(8)
    local callback = pendingWebhookChecks[requestID]
    pendingWebhookChecks[requestID] = nil

    if callback then callback(status) end
end)

local function _requestWebhookValidation(url, callback)
    repeat
        nextWebhookCheckID = (nextWebhookCheckID % 65535) + 1
    until not pendingWebhookChecks[nextWebhookCheckID]

    local requestID = nextWebhookCheckID
    pendingWebhookChecks[requestID] = callback

    DTimer:Simple(20, function()
        local pendingCallback = pendingWebhookChecks[requestID]
        if pendingCallback then
            pendingWebhookChecks[requestID] = nil
            pendingCallback(WEBHOOK_CHECK.UNAVAILABLE)
        end
    end)

    DNet:Open('DanLib.Logs.ValidateWebhook'):Str(url):UInt(requestID, 16):Up()
end

local function _verifyWebhookWithDiscord(url, onVerified)
    local normalizedURL = _normalizeWebhook(url)
    if (not normalizedURL) then
        _showWebhookCheckResult(WEBHOOK_CHECK.BAD_FORMAT)
        return
    end

    DBase:SidePopupNotification(DBase:L('#logs.webhook.checking'), 'INFO', 4)
    _requestWebhookValidation(normalizedURL, function(status)
        if (status ~= WEBHOOK_CHECK.VERIFIED) then
            _showWebhookCheckResult(status)
            return
        end

        local result = onVerified(normalizedURL)
        if (result == true) then
            _showWebhookCheckResult(WEBHOOK_CHECK.VERIFIED)
        elseif (result == WEBHOOK_CHECK.DENIED) then
            _showWebhookCheckResult(WEBHOOK_CHECK.DENIED)
        else
            _showWebhookCheckResult(WEBHOOK_CHECK.UNAVAILABLE)
        end
    end)
end

local function _getCurrentLogsValues()
    return DBase:RetrieveUpdatedVariable('BASE', 'Logs') or DanLib.ConfigMeta.BASE:GetValue('Logs') or { }
end

function LOGS:GetLOGSValues()
    return _getCurrentLogsValues()
end

--- Requests the public source metadata from the server.
function LOGS:RequestRegistry()
    if (registryRequestPending and _CurTime() - registryRequestTime < REGISTRY_REQUEST_TIMEOUT) then
        return
    end

    registryRequestPending = true
    registryRequestTime = _CurTime()
    DNet:Open(REGISTRY_REQUEST):Up()

    DTimer:Simple(REGISTRY_REQUEST_TIMEOUT, function()
        if (registryRequestPending and _CurTime() - registryRequestTime >= REGISTRY_REQUEST_TIMEOUT) then
            registryRequestPending = false
            DBase:PrintType('Logs', DBase:GetColor('Yellow'), 'Timed out while requesting registered log sources.')
        end
    end)
end

DNet:On(REGISTRY_RESPONSE, function()
    local count = DNet:UInt(16)
    local received = { }

    -- Defensive cap. The server should enforce the same limit.
    count = math.min(count or 0, 512)

    for _ = 1, count do
        local id = DNet:Str()
        local name = DNet:Str()
        local description = DNet:Str()
        local color = DNet:UInt(24)

        if (_type(id) == 'string' and id ~= '' and #id <= 64) then
            received[id] = {
                ID = id,
                Name = _type(name) == 'string' and name or id,
                Description = _type(description) == 'string' and description or '',
                Color = _type(color) == 'number' and _Color(_floor(color / 65536) % 256, _floor(color / 256) % 256, color % 256) or _Color(23, 100, 200)
            }
        end
    end

    ClientRegistry = received
    DanLib.Logs.ClientRegistry = received
    registryRequestPending = false

    if (_IsValid(LOGS.Panel) and _IsValid(LOGS.grid)) then
        LOGS:Refresh()
    end

    -- If the module popup was opened while the registry was still loading,
    -- rebuild it now that the source metadata has arrived.
    if (activeConfigPopup and _IsValid(configContainer)) then
        local popupData = activeConfigPopup
        configContainer:Remove()
        configContainer = nil
        activeConfigPopup = nil
        LOGS:CreateConfigPopup(popupData.key, popupData.values)
    end
end)

function LOGS:FillPanel()
    local width = DUI:ClampScaleW(self, 700, 700)
    local height = DUI:ClampScaleH(self, 400, 400)

    self:SetHeader(DBase:L('#logs.setup.title'))
    self:SetPopupWide(width)
    self:SetExtraHeight(height)

    self.grid = DBase.CreateGridPanel(self)
    self.grid:Pin(nil, 20)
    self.grid:SetColumns(3)
    self.grid:SetHorizontalMargin(12)
    self.grid:SetVerticalMargin(12)

    self:Refresh()
    self:RequestRegistry()
end

function LOGS:AddNewLog()
    DBase:RequestTextPopup(DBase:L('#webhook.url'), DBase:L('#webhook.url.Description'), '', nil, function(webhook)
        _verifyWebhookWithDiscord(webhook, function(validatedWebhook)
            local values = _getCurrentLogsValues()
            DTable:Add(values, {
                Name = DBase:L('#logs.new.webhook'),
                Webhook = validatedWebhook,
                Time = _ostime(),
                Modules = { }
            })

            if (not DBase:SetConfigVariable('BASE', 'Logs', values)) then
                return WEBHOOK_CHECK.DENIED
            end

            if (_IsValid(self) and _IsValid(self.grid)) then self:Refresh() end
            return true
        end)
    end, nil, nil, _isValidWebhook)
end

function LOGS:Refresh()
    if (not _IsValid(self.grid)) then
        return
    end
    self.grid:Clear()

    local values = self:GetLOGSValues()
    local sorted = { }

    for key, value in _pairs(values) do
        if (_type(value) ~= 'table' or (not value.Webhook and not value.WebhookConfigured)) then
            DBase:PrintType('Logs', _Color(255, 165, 0), ' Found invalid webhook entry in config, removing: ', color_white, value and value.Name or key)
            values[key] = nil
        else
            DTable:Add(sorted, { key, key })
        end
    end

    DTable:SortByMember(sorted, 1, true)

    for _, entry in _ipairs(sorted) do
        local panel = self:CreateLogPanel(entry[1], values)
        self.grid:AddCell(panel, nil, false)
    end

    local addButton = DBase.CreateUIButton(nil, {
        tall = 45,
        text = { DBase:L('#logs.add') },
        click = function()
            self:AddNewLog()
        end
    })
    self.grid:AddCell(addButton, nil, false)
end

function LOGS:CreateLogPanel(key, values)
    local panel = DCustomUtils()
    local logData = values[key]
    local webhookTime = ''
    local nextWebhookTimeUpdate = 0

    panel:PinMargin(TOP, nil, nil, nil, self.Margin10)
    panel:SetTall(45)
    panel:ApplyBackground(DBase:Theme('secondary_dark'), 6)
    panel:ApplyEvent(nil, function(_, w, h)
        local currentTime = _CurTime()
        if (currentTime >= nextWebhookTimeUpdate) then
            webhookTime = DBase:FormatHammerTime(logData.Time) or ''
            nextWebhookTimeUpdate = currentTime + 60
        end
        DUtils:DrawDualText(12, h / 2 - 2, logData.Name or DBase:L('#logs.new.webhook'), secondaryFont, DBase:Theme('title'), webhookTime, secondaryFont, DBase:Theme('text', 150), TEXT_ALIGN_LEFT, nil, w - 30)
    end)

    self:AddLogButtons(panel, key, values)
    return panel
end

function LOGS:AddLogButtons(panel, key, values)
    local size = 30
    local topMargin = (panel:GetTall() - size) / 2

    local buttons = {
        { Name = DBase:L('#edit.name'), Icon = DMaterial['Edit'], Func = function() self:EditLogName(values, key) end },
        { Name = DBase:L('#modules'), Icon = DMaterial['Module'], Func = function() self:CreateConfigPopup(key, values) end },
        { Name = DBase:L('#logs.webhook.label'), Icon = DMaterial['Link'], Func = function() self:EditWebhook(values, key) end },
        { Name = DBase:L('#delete'), Icon = DMaterial['Delete'], Col = DBase:GetColor('Red'), Func = function() self:DeleteLog(values, key) end }
    }

    DBase.CreateUIButton(panel, {
        dock_indent = { RIGHT, nil, topMargin, topMargin, topMargin },
        wide = size,
        icon = { DMaterial['Edit'], 16 },
        tooltip = { DBase:L('#edit'), nil, nil, TOP },
        click = function(sl)
            local context = DBase:UIContextMenu()
            for _, entry in _ipairs(buttons) do
                context:Option(entry.Name, entry.Col or nil, entry.Icon, entry.Func)
            end

            context:Open(gui.MouseX() + 30, gui.MouseY() - 24, nil, sl)
        end
    })
end

function LOGS:EditLogName(values, key)
    DBase:RequestTextPopup(DBase:L('#webhook.name'), DBase:L('#webhook.name.description'), values[key].Name, nil, function(name)
        local currentValues = _getCurrentLogsValues()
        if (not currentValues[key]) then
            return
        end
        currentValues[key].Name = name
        DBase:SetConfigVariable('BASE', 'Logs', currentValues)
    end)
end

function LOGS:DeleteLog(values, key)
    DBase:QueriesPopup(DBase:L('#deletion'), DBase:L('#deletion.description'), nil, function()
        local currentValues = self:GetLOGSValues()
        currentValues[key] = nil
        DBase:SetConfigVariable('BASE', 'Logs', currentValues)
        self:Refresh()
    end)
end

function LOGS:EditWebhook(values, key)
    -- The current webhook URL is intentionally never sent to clients.
    DBase:RequestTextPopup(DBase:L('#webhook.url'), DBase:L('#webhook.url.Description'), '', nil, function(webhook)
        _verifyWebhookWithDiscord(webhook, function(validatedWebhook)
            local currentValues = _getCurrentLogsValues()
            if (not currentValues[key]) then
                return WEBHOOK_CHECK.UNAVAILABLE
            end

            currentValues[key].Webhook = validatedWebhook
            if (not DBase:SetConfigVariable('BASE', 'Logs', currentValues)) then
                return WEBHOOK_CHECK.DENIED
            end
            return true
        end)
    end, nil, nil, _isValidWebhook)
end

function LOGS:CreateConfigPopup(key, values)
    if DUI:Valid(configContainer) then
        return
    end

    local changed = false
    configContainer = DCustomUtils(nil, 'DanLib.UI.PopupBasis')
    activeConfigPopup = { key = key, values = values }
    configContainer:SetHeader(DBase:L('#logs.module.config.title'))
    configContainer:SetPopupWide(CONFIG_POPUP_WIDTH)
    configContainer:SetExtraHeight(CONFIG_POPUP_HEIGHT)
    configContainer.OnClose = function()
        if changed then 
            DBase:SetConfigVariable('BASE', 'Logs', values)
        end
        configContainer = nil
        activeConfigPopup = nil
    end

    self:CreatePopupTitle(configContainer, '#SelectWebhook')

    local fieldsBack = DBase.CreateUIScroll(configContainer)
    fieldsBack:Pin(nil, 5)
    fieldsBack:ToggleScrollBar()

    if (not next(ClientRegistry)) then
        self:RequestRegistry()
        local emptyLabel = DCustomUtils(fieldsBack)
        emptyLabel:Dock(TOP)
        emptyLabel:DockMargin(8, 12, 8, 8)
        emptyLabel:SetTall(48)
        emptyLabel:ApplyEvent(nil, function(_, w, h)
            _drawSimpleText(DBase:L('#logs.registry.loading'), secondaryFont, w / 2, h / 2, DBase:Theme('text', 150), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end)
        return
    end

    self:CreateModuleCheckboxes(fieldsBack, key, values, function()
        changed = true
    end)
end

function LOGS:CreatePopupTitle(parent, titleKey)
    local title = DUtils:TextWrap(DBase:L(titleKey), defaultFont, 500)
    local titleY = DUtils:TextSize(title, defaultFont).y
    local titlePanel = DCustomUtils(parent)
    titlePanel:Pin(TOP, 2)
    titlePanel:SetTall(titleY)
    titlePanel:ApplyEvent(nil, function(_, w)
        draw.DrawText(title, defaultFont, w / 2, 4, DBase:Theme('text'), TEXT_ALIGN_CENTER)
    end)
end

--- Builds the module selection from the synchronized public registry.
function LOGS:CreateModuleCheckboxes(parent, key, values, onChange)
    local moduleEntries = { }

    for sourceID, source in _pairs(ClientRegistry) do
        moduleEntries[#moduleEntries + 1] = {
            ID = sourceID,
            Name = source.Name or sourceID,
            Description = source.Description or '',
            Color = source.Color or DBase:Theme('decor')
        }
    end

    table.sort(moduleEntries, function(a, b)
        local aName = _lower(a.Name)
        local bName = _lower(b.Name)
        if (aName == bName) then
            return a.ID < b.ID
        end
        return aName < bName
    end)

    local virtualItems = { }
    for _, source in _ipairs(moduleEntries) do
        virtualItems[#virtualItems + 1] = {
            kind = 'module',
            source = source
        }
    end

    parent:SetVirtualized(true, {
        items = virtualItems,
        rowHeight = MODULE_OPTION_ROW_HEIGHT,
        overscan = 3,
        createRow = function(canvas)
            local row = DCustomUtils(canvas)
            row:SetPaintBackgroundEnabled(false)
            row:SetPaintBorderEnabled(false)
            return row
        end,
        bindRow = function(row, item)
            local source = item.source
            local sourceID = source.ID
            local modulePanel = DCustomUtils(row)
            modulePanel:PinMargin(TOP, 6, nil, 6)
            modulePanel:SetTall(45)
            modulePanel:ApplyEvent(nil, function(_, w, h)
                local decor = source.Color
                DUtils:DrawRoundedBox(0, 0, w, h, DBase:Theme('secondary_dark'))
                DUtils:DrawRoundedMask(6, 0, 0, w, h, function()
                    DUtils:DrawRect(0, 0, 4, h, decor)
                end)
                DUtils:DrawDualText(14, h / 2 - 2, source.Name, secondaryFont, decor, source.Description, secondaryFont, DBase:Theme('text', 100), TEXT_ALIGN_LEFT, nil, w - 60)
            end)

            local logData = values[key]
            local moduleValues = logData and logData.Modules
            DBase.CreateUICheckbox(modulePanel, {
                dock_indent = { RIGHT, nil, 8, 10, 8 },
                wide = 30,
                value = moduleValues and moduleValues[sourceID] == true or false,
                shadow = { 10, false, 3 },
                change = function(_, value)
                    values[key] = values[key] or { }
                    values[key].Modules = values[key].Modules or { }
                    values[key].Modules[sourceID] = value == true

                    if onChange then
                        onChange()
                    else
                        DBase:SetConfigVariable('BASE', 'Logs', values)
                    end
                end
            })
        end,
        unbindRow = function(row)
            _removeVirtualRowChildren(row)
        end
    })
end

LOGS:SetBase('DanLib.UI.PopupBasis')
LOGS:Register('DanLib.UI.Logs')
