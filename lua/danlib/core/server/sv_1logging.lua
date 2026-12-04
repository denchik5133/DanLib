/***
 *   @addon         DanLib
 *   @component     Logs
 *   @license       MIT License
 *   @version       2.1.0
 *   @release_date  01/12/2025
 *   @author        denchik, CastleKeeper
 *
 *   @contact       
 *                  Discord: denchik_gm
 *                  Steam: https://steamcommunity.com/profiles/76561199493672657/
 *                  GitHub: https://github.com/denchik5133
 *   
 *   @description   Discord webhook logger built on DanLib.HTTP.
 *                  No external modules required — uses GMod's native HTTP server-side
 *                  (HTTPS works without gmod-chttp on the server realm).
 *                  Supports batch sending, rate-limit retry queue, and priority management.
 *                  Webhook URLs and enabled modules are read from DanLib configuration via
 *                  DanLib.ConfigMeta.BASE:GetValue('Logs').
 */



local DBase = DanLib.Func
local DNet = DanLib.Net
local DTable = DanLib.Table
local DTimer = DanLib.Timer
local DHTTP = DanLib.HTTP
local DNetworkUtil = DanLib.NetworkUtil

local _IsValid = IsValid
local _ostime = os.time
local _osdate = os.date
local _CurTime = CurTime
local _lower = string.lower
local _ipairs = ipairs
local _pairs = pairs
local _Color = Color
local _sub = string.sub
local _tonumber = tonumber
local _tostring = tostring
local _floor = math.floor
local _ceil = math.ceil
local _max = math.max
local _min = math.min
local _pcall = pcall
local _type = type

local WEBHOOK_CHECK = {
    VERIFIED = 0,
    INVALID = 1,
    RATE_LIMITED = 2,
    UNAVAILABLE = 3,
    DENIED = 4,
    BAD_FORMAT = 5
}

local WEBHOOK_CHECK_COOLDOWN = 3
local webhookCheckCooldowns = setmetatable({ }, {
    __mode = 'k'
})

-- Shared state
DanLib.Discord = DanLib.Discord or { }
local DDiscord = DanLib.Discord
DDiscord.Queue = DDiscord.Queue or { }
DDiscord.RateLimitUntil = DDiscord.RateLimitUntil or 0
DDiscord.MaxQueueSize = 100
DDiscord.RetryInterval = 5
DDiscord.BatchQueue = DDiscord.BatchQueue or { }
DDiscord.BatchInterval = 2
DDiscord.MaxBatchSize = 10

-- Registered log sources
DanLib.Logs = DanLib.Logs or { }
DanLib.Logs.Registry = DanLib.Logs.Registry or { }

local Logs = DanLib.Logs
local Registry = Logs.Registry

local SourceMeta = { }
SourceMeta.__index = SourceMeta

--- Sends an embed through the registered source.
-- @param embed (table): DanLib Embed object or raw embed data
-- @return boolean, number
function SourceMeta:Send(embed)
    if (not SERVER) then
        return false, 0
    end

    if (not DBase.SendRegisteredLog) then
        DBase:PrintType('Logs', DBase:GetColor('Red'), 'Log source "', color_white, self.ID, '" cannot send: SendRegisteredLog is unavailable.')
        return false, 0
    end

    return DBase:SendRegisteredLog(self.ID, embed)
end

local function _isValidColorChannel(value)
    return _type(value) == 'number' and value == value and value ~= math.huge and value ~= -math.huge and value >= 0 and value <= 255
end

local function _colorToInteger(value)
    if (_type(value) ~= 'table') then
        return
    end

    local r, g, b = value.r, value.g, value.b
    if (not _isValidColorChannel(r) or not _isValidColorChannel(g) or not _isValidColorChannel(b)) then
        return
    end
    return _floor(b) + (_floor(g) * 256) + (_floor(r) * 65536)
end

--- Registers a log source.
-- @param id (string)
-- @param data (table)
-- @return table|nil
function DanLib.RegisterLog(id, data)
    if (_type(id) ~= 'string' or id == '' or #id > 64) then
        DBase:PrintType('Logs', DBase:GetColor('Red'), 'RegisterLog: invalid source ID.')
        return
    end

    if (_type(data) ~= 'table') then
        DBase:PrintType('Logs', DBase:GetColor('Red'), 'RegisterLog: source data must be a table.')
        return
    end

    local existing = Registry[id]
    if (existing) then
        DBase:PrintType('Logs', DBase:GetColor('Yellow'), 'RegisterLog: source "', color_white, id, DBase:GetColor('Yellow'), '" is already registered.')
        return existing
    end

    local source = {
        ID = id,
        Name = _type(data.Name) == 'string' and data.Name or id,
        Description = _type(data.Description) == 'string' and data.Description or '',
        Color = _Color(23, 100, 200),
        Priority = _type(data.Priority) == 'number' and data.Priority == data.Priority and data.Priority ~= math.huge and data.Priority ~= -math.huge and data.Priority or 3
    }

    local color = _colorToInteger(data.Color)
    if (color ~= nil) then
        source.Color = _Color(_floor(data.Color.r), _floor(data.Color.g), _floor(data.Color.b))
    end

    setmetatable(source, SourceMeta)
    Registry[id] = source

    return source
end

DNet:On('DanLib.Logs.RequestRegistry', function(_, pPlayer)
    if (not _IsValid(pPlayer)) then
        return
    end

    local sources = { }

    for id, source in _pairs(Registry) do
        sources[#sources + 1] = source
    end

    table.sort(sources, function(a, b)
        local aName = _lower(a.Name or a.ID)
        local bName = _lower(b.Name or b.ID)

        if (aName == bName) then
            return a.ID < b.ID
        end

        return aName < bName
    end)

    local count = _min(#sources, 512)

    local netMessage = DNet:Open('DanLib.Logs.RegistryResponse')
    netMessage:UInt(count, 16)

    for i = 1, count do
        local source = sources[i]
        local color = source.Color or _Color(23, 100, 200)

        local r = _floor(color.r)
        local g = _floor(color.g)
        local b = _floor(color.b)
        local colorValue = r * 65536 + g * 256 + b

        netMessage
            :Str(source.ID)
            :Str(source.Name or source.ID)
            :Str(source.Description or '')
            :UInt(colorValue, 24)
    end

    netMessage:Send(pPlayer)
end)

--- Normalizes and validates Discord webhook URL format before server verification.
-- @param url (string): Webhook URL to validate
-- @return (string|nil): Canonical HTTPS URL, or nil if the format is invalid
-- 
-- VALID FORMAT:
--   https://discord.com/api/webhooks/{WEBHOOK_ID}/{WEBHOOK_TOKEN}
--   - WEBHOOK_ID: numeric ID (17 to 20 digits)
--   - WEBHOOK_TOKEN: alphanumeric + dot + hyphen + underscore
--
-- EXAMPLES:
--   https://discord.com/api/webhooks/1234567890123456789/abcXYZ123._-token
--   https://discordapp.com/api/webhooks/1234567890123456789/token (the old format) '' (is an empty string)
--   https://example.com/webhook (no Discord)
--   https://discord.com/api/webhooks/123 (no token)
local function _normalizeWebhookURL(url)
    if (_type(url) ~= 'string' or #url > 512) then
        return
    end

    url = url:match('^%s*(.-)%s*$')

    local scheme, host, webhookID, token
    scheme, host, webhookID, token = url:match('^([^:]+)://([^/]+)/api/v10/webhooks/(%d+)/([%w._%-]+)$')

    if (not webhookID) then
        scheme, host, webhookID, token = url:match('^([^:]+)://([^/]+)/api/webhooks/(%d+)/([%w._%-]+)$')
    end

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

    return 'https://discord.com/api/v10/webhooks/' .. webhookID .. '/' .. token
end

local function _sendWebhookCheckResult(pPlayer, requestID, status)
    if (not _IsValid(pPlayer)) then
        return
    end

    DNet:Open('DanLib.Logs.WebhookValidationResult'):UInt(requestID, 16):UInt(status, 8):Send(pPlayer)
end

DNet:On('DanLib.Logs.ValidateWebhook', function(_, pPlayer)
    local url = DNet:Str()
    local requestID = DNet:UInt(16)

    if (not _IsValid(pPlayer)) then
        return
    end
    if (not DBase.HasPermission(pPlayer, 'EditSettings')) then
        _sendWebhookCheckResult(pPlayer, requestID, WEBHOOK_CHECK.DENIED)
        return
    end

    local discordAPIURL = _normalizeWebhookURL(url)
    if (not discordAPIURL) then
        _sendWebhookCheckResult(pPlayer, requestID, WEBHOOK_CHECK.BAD_FORMAT)
        return
    end

    local currentTime = _CurTime()
    if (currentTime < (webhookCheckCooldowns[pPlayer] or 0)) then
        _sendWebhookCheckResult(pPlayer, requestID, WEBHOOK_CHECK.RATE_LIMITED)
        return
    end
    webhookCheckCooldowns[pPlayer] = currentTime + WEBHOOK_CHECK_COOLDOWN

    -- Discord's token-authenticated GET only verifies the webhook; it does not post a message.
    -- The URL has been rebuilt on the fixed Discord host, so client input cannot become an SSRF target.
    DHTTP:Request({
        url = discordAPIURL,
        method = 'GET',
        success = function(code, _, headers)
            local status
            if (code == 200) then
                status = WEBHOOK_CHECK.VERIFIED
            elseif (code == 401 or code == 404) then
                status = WEBHOOK_CHECK.INVALID
            elseif (code == 429) then
                local retryAfter = _tonumber(headers and (headers['Retry-After'] or headers['retry-after']))
                if (not retryAfter or retryAfter ~= retryAfter or retryAfter == math.huge or retryAfter == -math.huge) then
                    retryAfter = WEBHOOK_CHECK_COOLDOWN
                end
                retryAfter = _ceil(_max(WEBHOOK_CHECK_COOLDOWN, _min(retryAfter, 120)))
                webhookCheckCooldowns[pPlayer] = _CurTime() + retryAfter
                status = WEBHOOK_CHECK.RATE_LIMITED
            else
                status = WEBHOOK_CHECK.UNAVAILABLE
            end

            _sendWebhookCheckResult(pPlayer, requestID, status)
        end,
        failed = function()
            -- Do not log the error string: HTTP libraries may include the token-bearing URL.
            _sendWebhookCheckResult(pPlayer, requestID, WEBHOOK_CHECK.UNAVAILABLE)
        end
    })
end)

--- Calculates the approximate character size of an embed object.
-- @param embed (table)
-- @return number
local function _calculateEmbedSize(embed)
    local size = #(embed.description or '') + #(embed.title or '')

    if (embed.author and embed.author.name) then
        size = size + #embed.author.name
    end

    if (embed.fields) then
        for _, field in _ipairs(embed.fields) do
            size = size + #(field.name or '') + #(field.value or '')
        end
    end

    if (embed.footer and embed.footer.text) then
        size = size + #embed.footer.text
    end

    return size
end

--- Adds an existing request entry to the retry queue.
-- @param entry (table)
-- @return boolean
local function _queueLog(entry)
    if (#DDiscord.Queue >= DDiscord.MaxQueueSize) then
        local lowestPriority = nil
        local lowestIndex = nil

        for i, queuedEntry in _ipairs(DDiscord.Queue) do
            local priority = queuedEntry.priority or 3
            if (lowestPriority == nil or priority > lowestPriority) then
                lowestPriority = priority
                lowestIndex = i
            end
        end

        -- Do not replace an entry with one of lower importance.
        if (lowestIndex and (entry.priority or 3) >= lowestPriority) then
            DBase:PrintType('Logs', DBase:GetColor('Red'), 'Queue full — new entry dropped.')
            return false
        end

        if (lowestIndex) then
            DTable:Remove(DDiscord.Queue, lowestIndex)
            DBase:PrintType('Logs', DBase:GetColor('Red'), 'Queue full — evicted entry with priority ', color_white, lowestPriority)
        end
    end

    DTable:Add(DDiscord.Queue, entry)
    return true
end

-- Creates a retry queue entry.
local function _createQueueEntry(url, payload, priority)
    return {
        url = url,
        payload = payload,
        timestamp = _ostime(),
        retries = 0,
        maxRetries = 3,
        priority = priority or 3,
    }
end

-- Processes one queued request at a time.
local function _processQueue()
    if (DDiscord.QueueProcessing or #DDiscord.Queue == 0) then
        return
    end

    if (_ostime() < DDiscord.RateLimitUntil) then
        return
    end

    -- Remove the entry before sending it.
    -- This prevents the timer from sending the same entry twice.
    local logData = DTable:Remove(DDiscord.Queue, 1)
    if (not logData) then
        return
    end

    DDiscord.QueueProcessing = true

    local function finish()
        DDiscord.QueueProcessing = false
    end

    local function onSuccess()
        finish()
    end

    local function onFailed(err, code)
        finish()

        -- HTTP 429 is a rate limit, not a failed delivery attempt.
        if (code ~= 429) then
            logData.retries = (logData.retries or 0) + 1
        end

        if (logData.retries >= logData.maxRetries) then
            DBase:PrintType('Logs', DBase:GetColor('Red'), 'Entry dropped after ', color_white, logData.maxRetries, ' failed attempts.')
            return
        end

        _queueLog(logData)
    end

    DBase:PostWebhook(logData.url, logData.payload, onSuccess, onFailed, logData.priority, true)
end

DTimer:Create('DanLib.Discord.ProcessQueue', DDiscord.RetryInterval, 0, _processQueue)

--- Flushes all queued embeds for one webhook URL as one or more HTTP requests.
-- Splits automatically when Discord's 10-embed / 5 500-char limits are reached.
-- @param webhookURL (string)
local function _flushBatch(webhookURL)
    local currentPriority = nil

    local batch = DDiscord.BatchQueue[webhookURL]
    if (not batch or #batch == 0) then
        return
    end

    local currentEmbeds = { }
    local currentSize = 0
    local maxEmbedsPerMessage = 10
    local maxSizePerMessage = 5500
    local webhookUsername = nil

    for _, log in _ipairs(batch) do
        if (_type(log.embed) ~= 'table') then
            continue
        end

        local footerText = GetHostName() .. ' ➞ ' .. DBase:GetAddress() .. '  ●  ' .. _osdate('%H:%M:%S', log.timestamp)
        local embed = { }

        for key, value in _pairs(log.embed) do
            embed[key] = value
        end

        if (not embed.footer and _calculateEmbedSize(embed) + #footerText <= 6000) then
            embed.footer = {
                text = footerText
            }
        end

        if (not embed.timestamp) then
            embed.timestamp = _osdate('!%Y-%m-%dT%H:%M:%S', log.timestamp)
        end

        local embedSize = _calculateEmbedSize(embed)

        -- Flush the previous batch before adding the current embed.
        if (#currentEmbeds > 0 and (#currentEmbeds >= maxEmbedsPerMessage or currentSize + embedSize > maxSizePerMessage)) then
            DBase:PostWebhook(webhookURL, {
                username = webhookUsername,
                embeds = currentEmbeds
            }, nil, nil, currentPriority)

            currentEmbeds = { }
            currentSize = 0
            currentPriority = nil
            webhookUsername = nil
        end

        currentEmbeds[#currentEmbeds + 1] = embed
        currentSize = currentSize + embedSize

        -- Track the highest priority among embeds actually in this batch.
        local priority = log.priority or 3
        if (currentPriority == nil or priority < currentPriority) then
            currentPriority = priority
        end

        if (log.webhookName and not webhookUsername) then
            webhookUsername = log.webhookName
        end
    end

    if (#currentEmbeds > 0) then
        DBase:PostWebhook(webhookURL, {
            username = webhookUsername,
            embeds = currentEmbeds
        }, nil, nil, currentPriority)
    end

    DDiscord.BatchQueue[webhookURL] = { }
end

DTimer:Create('DanLib.Discord.FlushBatch', DDiscord.BatchInterval, 0, function()
    for webhookURL in _pairs(DDiscord.BatchQueue) do
        _flushBatch(webhookURL)
    end
end)

local function _addEmbedToBatch(webhookURL, webhookName, embedData, priority)
    DDiscord.BatchQueue[webhookURL] = DDiscord.BatchQueue[webhookURL] or { }

    DTable:Add(DDiscord.BatchQueue[webhookURL], {
        webhookName = webhookName,
        embed = embedData,
        priority = priority or 3,
        timestamp = _ostime(),
    })

    if (#DDiscord.BatchQueue[webhookURL] >= DDiscord.MaxBatchSize) then
        _flushBatch(webhookURL)
    end
end

local function _copyTable(data, seen)
    if (_type(data) ~= 'table') then
        return data
    end

    seen = seen or { }

    if (seen[data]) then
        return seen[data]
    end

    local copy = { }
    seen[data] = copy

    for key, value in _pairs(data) do
        copy[key] = _copyTable(value, seen)
    end

    return copy
end

--- Sends one webhook payload to Discord via DanLib.HTTP.
-- @param url (string)
-- @param payload (table)
-- @param onSuccess (function|nil)
-- @param onFailed (function|nil)
-- @param priority (number|nil)
-- @param skipQueue (boolean|nil): Prevents automatic queue insertion.
function DBase:PostWebhook(url, payload, onSuccess, onFailed, priority, skipQueue)
    local function fail(message, code, retryAfter)
        if (_type(onFailed) == 'function') then
            onFailed(message, code, retryAfter)
        end
    end

    -- Normalize and validate the webhook URL.
    local discordURL = _normalizeWebhookURL(url)
    if (not discordURL) then
        DBase:PrintType('Logs', DBase:GetColor('Red'), 'PostWebhook: invalid webhook URL.')
        fail('Invalid webhook URL')
        return
    end

    -- Validate payload.
    if (_type(payload) ~= 'table') then
        fail('Invalid webhook payload')
        return
    end

    -- Queue the request unless queueing is explicitly disabled.
    local function queueRequest()
        if (skipQueue) then
            return
        end
        _queueLog(_createQueueEntry(discordURL, _copyTable(payload), priority))
    end

    -- Respect the global Discord rate limit.
    if (_ostime() < DDiscord.RateLimitUntil) then
        queueRequest()
        fail('Rate limited; request queued.', 429, DDiscord.RateLimitUntil - _ostime())
        return
    end

    -- Serialize the payload.
    local jsonOK, jsonBody = _pcall(DNetworkUtil.TableToJSON, DNetworkUtil, payload)

    if (not jsonOK or _type(jsonBody) ~= 'string' or jsonBody == '') then
        DBase:PrintType('Logs', DBase:GetColor('Red'), 'PostWebhook: failed to serialize payload.')
        fail('Failed to serialize webhook payload')
        return
    end

    -- Prevent oversized requests.
    if (#jsonBody > 8000) then
        DBase:PrintType('Logs', DBase:GetColor('Red'), 'PostWebhook: payload too large (', color_white, #jsonBody, ' bytes).')
        fail('Webhook payload exceeds the local size limit')
        return
    end

    local requestFinished = false

    -- Handle successful HTTP responses.
    local function onHttpSuccess(code, body, headers)
        if (requestFinished) then
            return
        end

        requestFinished = true

        -- Discord rate limit.
        if (code == 429) then
            local retryAfter = _tonumber(headers and (headers['Retry-After'] or headers['retry-after']))
            if (not retryAfter or retryAfter ~= retryAfter or retryAfter == math.huge or retryAfter == -math.huge) then
                retryAfter = 60
            end

            retryAfter = _ceil(_max(1, _min(retryAfter, 3600)))
            DDiscord.RateLimitUntil = _ostime() + retryAfter + 1

            DBase:PrintType('Logs', DBase:GetColor('Yellow'), 'Rate limited — retry in ', color_white, retryAfter, 's')

            queueRequest()
            fail('Discord rate limit exceeded', 429, retryAfter)
            return
        end

        -- Successful response.
        if (code >= 200 and code < 300) then
            if (_type(onSuccess) == 'function') then
                onSuccess(code, body)
            end

            return
        end

        -- Prepare a safe response message.
        local bodyStr

        if (_type(body) == 'table') then
            local ok, serialized = _pcall(util.TableToJSON, body)
            bodyStr = ok and serialized or '[Table — cannot serialize]'
        else
            bodyStr = _tostring(body or '')
        end

        if (#bodyStr > 500) then
            bodyStr = _sub(bodyStr, 1, 500) .. '… (truncated)'
        end

        DBase:PrintType('Logs', DBase:GetColor('Red'), 'Discord returned HTTP ', color_white, code, DBase:GetColor('Red'), ': ', color_white, bodyStr)

        queueRequest()
        fail('Discord returned HTTP ' .. _tostring(code), code)
    end

    -- Handle network failures.
    local function onHttpFailed()
        if (requestFinished) then
            return
        end
        requestFinished = true
        -- Never print the raw error: it may contain the webhook URL and token.
        DBase:PrintType('Logs', DBase:GetColor('Red'), 'PostWebhook: network request failed.')
        queueRequest()
        fail('Network request failed')
    end

    -- Execute the HTTP request safely.
    local requestOK, requestError = _pcall(function()
        DHTTP:Request({
            url = discordURL,
            method = 'POST',
            headers = {
                ['Content-Type'] = 'application/json'
            },
            body = jsonBody,
            success = onHttpSuccess,
            failed = onHttpFailed
        })
    end)

    if (not requestOK) then
        if (not requestFinished) then
            requestFinished = true
            DBase:PrintType('Logs', DBase:GetColor('Red'), 'PostWebhook: failed to start HTTP request.')
            queueRequest()
            fail('Failed to start HTTP request')
        end
    end
end



-- Webhook object
local webhook = {
    params = { }
}

webhook.__index = webhook

function webhook:__call()
    return self.params
end

function webhook:SetURL(value)
    self.params.url = value
    return self
end

function webhook:SetUsername(value)
    self.params.username = value
    return self
end

function webhook:SetAvatar(value)
    self.params.avatar = value
    return self
end

--- Validates an embed against Discord's basic embed limits.
-- @param data (table)
-- @return boolean, string|nil
local function _validateEmbed(data)
    if (_type(data) ~= 'table') then
        return false, 'Invalid embed data'
    end

    local totalSize = 0

    local function checkText(value, maxLength, fieldName, required)
        if (value == nil) then
            if required then
                return false, fieldName .. ' is required'
            end

            return true
        end

        if (_type(value) ~= 'string') then
            return false, fieldName .. ' must be a string'
        end

        if (required and value == '') then
            return false, fieldName .. ' cannot be empty'
        end

        if (#value > maxLength) then
            return false, fieldName .. ' exceeds ' .. maxLength .. ' characters'
        end

        totalSize = totalSize + #value
        return true
    end

    local valid, reason = checkText(data.title, 256, 'Embed title')
    if (not valid) then
        return false, reason
    end

    valid, reason = checkText(data.description, 4096, 'Embed description')
    if (not valid) then
        return false, reason
    end

    local function checkURL(value, fieldName)
        if (_type(value) ~= 'string' or value == '') then
            return false, fieldName .. ' must be a non-empty URL string'
        end

        if (not _lower(value):match('^https?://[^%s]+$')) then
            return false, fieldName .. ' must use HTTP or HTTPS'
        end

        return true
    end

    if (data.url ~= nil) then
        valid, reason = checkURL(data.url, 'Embed URL')
        if (not valid) then
            return false, reason
        end
    end

    local mediaKeys = { 'image', 'thumbnail'}
    for _, key in _ipairs(mediaKeys) do
        local media = data[key]

        if (media ~= nil) then
            if (_type(media) ~= 'table') then
                return false, 'Invalid embed ' .. key
            end

            valid, reason = checkURL(media.url, 'Embed ' .. key .. ' URL')
            if (not valid) then
                return false, reason
            end
        end
    end

    if (data.color ~= nil) then
        if (_type(data.color) ~= 'number' or data.color ~= data.color or data.color == math.huge or data.color == -math.huge or data.color < 0 or data.color > 16777215 or data.color ~= _floor(data.color)) then
            return false, 'Embed color must be a valid RGB integer'
        end
    end

    if (data.fields ~= nil) then
        if (_type(data.fields) ~= 'table') then
            return false, 'Invalid embed fields'
        end

        local fieldCount = 0
        local maxIndex = 0

        for key in _pairs(data.fields) do
            if (_type(key) ~= 'number' or key < 1 or key ~= _floor(key)) then
                return false, 'Invalid embed field index'
            end

            fieldCount = fieldCount + 1
            maxIndex = _max(maxIndex, key)
        end

        if (fieldCount > 25 or maxIndex ~= fieldCount) then
            return false, 'Embed cannot contain more than 25 fields or sparse indexes'
        end

        for i = 1, fieldCount do
            local field = data.fields[i]

            if (_type(field) ~= 'table') then
                return false, 'Invalid embed field'
            end

            valid, reason = checkText(field.name, 256, 'Field name', true)
            if (not valid) then
                return false, reason
            end

            valid, reason = checkText(field.value, 1024, 'Field value', true)
            if (not valid) then
                return false, reason
            end

            if (field.inline ~= nil and _type(field.inline) ~= 'boolean') then
                return false, 'Field inline must be a boolean'
            end
        end
    end

    if (data.footer ~= nil) then
        if (_type(data.footer) ~= 'table') then
            return false, 'Invalid embed footer'
        end

        valid, reason = checkText(data.footer.text, 2048, 'Footer text', true)
        if (not valid) then
            return false, reason
        end

        if (data.footer.icon_url ~= nil) then
            valid, reason = checkURL(data.footer.icon_url, 'Footer icon URL')
            if (not valid) then
                return false, reason
            end
        end
    end

    if (data.author ~= nil) then
        if (_type(data.author) ~= 'table') then
            return false, 'Invalid embed author'
        end

        valid, reason = checkText(data.author.name, 256, 'Author name', true)
        if (not valid) then
            return false, reason
        end

        if (data.author.icon_url ~= nil) then
            valid, reason = checkURL(data.author.icon_url, 'Author icon URL')
            if (not valid) then
                return false, reason
            end
        end

        if (data.author.url ~= nil) then
            valid, reason = checkURL(data.author.url, 'Author URL')
            if (not valid) then
                return false, reason
            end
        end
    end

    if (totalSize > 6000) then
        return false, 'Embed exceeds Discord total text limit of 6000 characters'
    end

    local hasContent = (data.title ~= nil and data.title ~= '') or (data.description ~= nil and data.description ~= '') or (data.fields ~= nil and #data.fields > 0) or (data.author ~= nil) or (data.footer ~= nil) or (data.image ~= nil) or (data.thumbnail ~= nil)
    if (not hasContent) then
        return false, 'Embed must contain at least one visible element'
    end

    return true
end

--- Sends a message or embed to Discord.
-- @param message (string|table): Message or Embed object
-- @param callback (function|nil): callback(failed, code, response)
function webhook:Send(message, callback)
    local params = self.params
    local url = _normalizeWebhookURL(params.url)

    local function fail(code, response)
        if callback then
            callback(true, code, response)
        end
    end

    if (not url) then
        fail(nil, 'Invalid Discord webhook URL')
        return self
    end

    local payload = { }

    if (_type(message) == 'table' and message.IsEmbed) then
        local buildOK, embedData = _pcall(function()
            return message()
        end)

        if (not buildOK) then
            fail(nil, 'Failed to build embed')
            return self
        end

        local valid, reason = _validateEmbed(embedData)
        if (not valid) then
            fail(nil, reason)
            return self
        end

        payload.embeds = { embedData }
    else
        local content = _tostring(message or '')
        if (#content > 2000) then
            fail(nil, 'Webhook message exceeds 2000 characters')
            return self
        end

        payload.content = content
    end

    if (params.username and params.username ~= '') then
        payload.username = params.username
    end

    if (params.avatar and params.avatar ~= '') then
        payload.avatar_url = params.avatar
    end

    DBase:PostWebhook(url, payload, function(code, response)
        if callback then
            callback(false, code, response)
        end
    end, function(message, code)
        if callback then
            callback(true, code, message)
        end
    end)

    return self
end

--- Creates a new webhook object.
-- @param url (string): Discord webhook URL
-- @return table: Webhook object
function DanLib.NewWebhook(url)
    return setmetatable({
        params = {
            url = url
        }
    }, webhook)
end

-- Embed object
local embed = {
    IsEmbed = true,
    Embed = { }
}

embed.__index = embed

function embed:__call()
    return self.Embed
end

function embed:SetTitle(value)
    self.Embed.title = value
    return self
end

function embed:SetDescription(value)
    self.Embed.description = value
    return self
end

function embed:SetURL(value)
    self.Embed.url = value
    return self
end

function embed:SetColor(value)
    if (_type(value) == 'table') then
        value = _colorToInteger(value)
        if (value == nil) then
            ErrorNoHaltWithStack('DanLib: Embed:SetColor received an invalid color!\n')
            return self
        end
    end

    self.Embed.color = value
    return self
end

function embed:SetThumbnail(value)
    self.Embed.thumbnail = value and {
        url = value
    } or nil
    return self
end

function embed:SetImage(value)
    self.Embed.image = value and {
        url = value
    } or nil
    return self
end

function embed:SetAuthor(name, icon, url)
    self.Embed.author = {
        name = name,
        icon_url = icon,
        url = url
    }

    return self
end

function embed:SetFooter(text, icon)
    self.Embed.footer = {
        text = text,
        icon_url = icon
    }

    return self
end

function embed:AddField(name, value, inline)
    if (not name or not value) then
        ErrorNoHaltWithStack('DanLib: Embed:AddField requires both name and value!\n')
        return self
    end

    self.Embed.fields = self.Embed.fields or { }
    self.Embed.fields[#self.Embed.fields + 1] = {
        name = _tostring(name),
        value = _tostring(value),
        inline = inline == true
    }

    return self
end

function embed:JSON()
    return util.TableToJSON(self())
end

function embed:__tostring()
    return self:JSON()
end

--- Creates a new Embed object.
-- @return table: Embed object
function DanLib.NewEmbed()
    return setmetatable({
        Embed = { }
    }, embed)
end

--- Returns the Logs configuration table from the DanLib BASE config block.
-- Shape: { [key] = { Webhook = 'https://...', Name = '...', Modules = { ModID = true } } }
-- @return table
local function _getWebhooks()
    local config = DanLib.ConfigMeta.BASE:GetValue('Logs')
    if (_type(config) ~= 'table') then
        return { }
    end
    return config
end

local function _copyEmbedData(data)
    local copy = { }

    for key, value in _pairs(data) do
        copy[key] = value
    end

    local nestedKeys = {
        'footer',
        'author',
        'image',
        'thumbnail'
    }

    for _, key in _ipairs(nestedKeys) do
        local nested = data[key]

        if (_type(nested) == 'table') then
            local nestedCopy = { }
            for nestedKey, value in _pairs(nested) do
                nestedCopy[nestedKey] = value
            end
            copy[key] = nestedCopy
        end
    end

    if (_type(data.fields) == 'table') then
        local fields = { }
        for i, field in _pairs(data.fields) do
            if (_type(field) == 'table') then
                local fieldCopy = { }
                for key, value in _pairs(field) do
                    fieldCopy[key] = value
                end
                fields[i] = fieldCopy
            else
                fields[i] = field
            end
        end
        copy.fields = fields
    end

    return copy
end

function DBase:SendRegisteredLog(sourceID, embedObject)
    if (not SERVER) then
        return false, 0
    end

    if (_type(sourceID) ~= 'string' or sourceID == '' or #sourceID > 64) then
        DBase:PrintType('Logs', DBase:GetColor('Red'), 'SendRegisteredLog: invalid source ID.')
        return false, 0
    end

    local source = Registry[sourceID]

    if (not source) then
        DBase:PrintType('Logs', DBase:GetColor('Red'), 'SendRegisteredLog: unknown source ID "', color_white, sourceID, '"')
        return false, 0
    end

    if (_type(embedObject) ~= 'table') then
        DBase:PrintType('Logs', DBase:GetColor('Red'), 'SendRegisteredLog: embed must be a table.')
        return false, 0
    end

    local embedData = embedObject

    -- DanLib.NewEmbed() returns a callable object with the IsEmbed flag.
    if (embedObject.IsEmbed) then
        local buildOK, result = _pcall(function()
            return embedObject()
        end)

        if (not buildOK) then
            DBase:PrintType('Logs', DBase:GetColor('Red'), 'SendRegisteredLog: failed to build embed.')
            return false, 0
        end

        embedData = result
    end

    if (_type(embedData) ~= 'table') then
        DBase:PrintType('Logs', DBase:GetColor('Red'), 'SendRegisteredLog: invalid embed data.')
        return false, 0
    end

    -- Copy the top-level table to preserve the original embed.
    local preparedEmbed = _copyEmbedData(embedData)
    local color = preparedEmbed.color
    if (color == nil) then
        color = source.Color or _Color(23, 100, 200)
    end

    if (_type(color) == 'table') then
        local convertedColor = _colorToInteger(color)
        if (convertedColor == nil) then
            DBase:PrintType('Logs', DBase:GetColor('Red'), 'SendRegisteredLog: invalid embed color.')
            return false, 0
        end

        color = convertedColor
    end

    preparedEmbed.color = color

    local valid, reason = _validateEmbed(preparedEmbed)
    if (not valid) then
        DBase:PrintType('Logs', DBase:GetColor('Red'), 'SendRegisteredLog: invalid embed — ', color_white, reason or 'unknown validation error')
        return false, 0
    end

    local webhooks = _getWebhooks()
    local destinations = 0

    for _, config in _pairs(webhooks) do
        if (_type(config) ~= 'table') then
            continue
        end

        if (_type(config.Modules) ~= 'table' or config.Modules[sourceID] ~= true) then
            continue
        end

        local webhookURL = _normalizeWebhookURL(config.Webhook)
        if (not webhookURL) then
            continue
        end

        local webhookName = _type(config.Name) == 'string' and config.Name or 'Webhook'
        _addEmbedToBatch(webhookURL, webhookName, preparedEmbed, source.Priority)
        destinations = destinations + 1
    end

    return destinations > 0, destinations
end
