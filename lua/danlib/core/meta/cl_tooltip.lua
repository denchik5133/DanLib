/***
 *   @addon         DanLib
 *   @component     Panel Tooltip
 *   @license       MIT License
 *   @version       2.0.0
 *
 *   @description   Client-side tooltip extension for VGUI panels.
 *                  Supports markup, optional icons, automatic placement,
 *                  edge flipping, and cached shadow rendering.
 *
 *   @notes         For feature requests or contributions, please open an issue on GitHub.
 */



local DBase = DanLib.Func
local DUtils = DanLib.Utils
local DMetaPanel = DanLib.MetaPanel
local DCustomUtils = DanLib.CustomUtils.Create

DanLib.UI = DanLib.UI or { }
local DUI = DanLib.UI

local _max = math.max
local _min = math.min
local _floor = math.floor
local _Clamp = math.Clamp
local _sqrt = math.sqrt
local _type = type
local _pcall = pcall
local _Color = Color
local _IsColor = IsColor
local _ScrW, _ScrH = ScrW, ScrH
local _MouseX = gui.MouseX
local _MouseY = gui.MouseY
local defaultFont = 'danlib_font_18'
local tooltipImageMaxSize = 256
local tooltipShadowCache = { id = 'DanLib.ApplyTooltip.SharedShadow' }
local _SetMeshMaterial = render.SetMaterial
local _meshBegin = mesh.Begin
local _meshEnd = mesh.End
local _meshPosition = mesh.Position
local _meshColor = mesh.Color
local _meshAdvanceVertex = mesh.AdvanceVertex

local tooltipArrowAAMaterial = CreateMaterial('DanLib.ApplyTooltip.ArrowAA', 'UnlitGeneric', {
    ['$basetexture'] = 'color/white',
    ['$translucent'] = '1',
    ['$vertexalpha'] = '1',
    ['$vertexcolor'] = '1',
    ['$nocull'] = '1'
})

local function _AddTooltipArrowVertex(x, y, r, g, b, alpha)
    _meshPosition(x, y, 0)
    _meshColor(r, g, b, alpha)
    _meshAdvanceVertex()
end

local function _DrawTooltipArrowAA(vertices, innerVertices, baseStart, baseEnd, color, meshOffsetX, meshOffsetY)
    if (not vertices or (color.a or 255) <= 0) then
        return
    end

    local r, g, b, alpha = color.r, color.g, color.b, color.a or 255
    local centerX = (vertices[1].x + vertices[2].x + vertices[3].x) / 3
    local centerY = (vertices[1].y + vertices[2].y + vertices[3].y) / 3
    local inset = 1
    meshOffsetX, meshOffsetY = meshOffsetX or 0, meshOffsetY or 0

    for i = 1, 3 do
        local vertex = vertices[i]
        local towardCenterX = centerX - vertex.x
        local towardCenterY = centerY - vertex.y
        local length = _sqrt(towardCenterX * towardCenterX + towardCenterY * towardCenterY)

        if (length > 0) then
            innerVertices[i].x = vertex.x + towardCenterX / length * inset
            innerVertices[i].y = vertex.y + towardCenterY / length * inset
        else
            innerVertices[i].x, innerVertices[i].y = vertex.x, vertex.y
        end
    end
    DUtils:DrawPoly(innerVertices, color)

    _SetMeshMaterial(tooltipArrowAAMaterial)
    _meshBegin(MATERIAL_TRIANGLES, 4)

    for edgeStart = 1, 3 do
        local edgeEnd = edgeStart % 3 + 1
        local isBaseEdge = (edgeStart == baseStart and edgeEnd == baseEnd) or (edgeStart == baseEnd and edgeEnd == baseStart)

        if (not isBaseEdge) then
            local innerStart = innerVertices[edgeStart]
            local innerEnd = innerVertices[edgeEnd]
            local outerStart = vertices[edgeStart]
            local outerEnd = vertices[edgeEnd]

            _AddTooltipArrowVertex(innerStart.x + meshOffsetX, innerStart.y + meshOffsetY, r, g, b, alpha)
            _AddTooltipArrowVertex(innerEnd.x + meshOffsetX, innerEnd.y + meshOffsetY, r, g, b, alpha)
            _AddTooltipArrowVertex(outerEnd.x + meshOffsetX, outerEnd.y + meshOffsetY, r, g, b, 0)
            _AddTooltipArrowVertex(innerStart.x + meshOffsetX, innerStart.y + meshOffsetY, r, g, b, alpha)
            _AddTooltipArrowVertex(outerEnd.x + meshOffsetX, outerEnd.y + meshOffsetY, r, g, b, 0)
            _AddTooltipArrowVertex(outerStart.x + meshOffsetX, outerStart.y + meshOffsetY, r, g, b, 0)
        end
    end

    _meshEnd()
end

--- Adds an automatic tooltip to a panel.
-- @param text (string|table): Tooltip text, or a named-options table.
-- @param strColor (Color|nil): Text and icon color; defaults to the theme text color.
-- @param strIcon (string|Material|nil): Optional icon path or material.
-- @param align (number|nil): TOP, BOTTOM, LEFT, RIGHT, or explicit CENTER.
-- @param maxWidth (number|nil): Maximum text width before markup wraps the text.
-- @return Panel: The panel, for method chaining.
local function _ResolveTooltipMaterial(value)
    if (_type(value) == 'string') then
        local materialPath = value:gsub('\\', '/'):gsub('^/+', ''):gsub('^materials/', '')
        if (materialPath == '') then
            return nil
        end

        local success, material = _pcall(Material, materialPath, 'smooth')
        if (not success or not material) then
            return nil
        end
        value = material
    elseif (_type(value) ~= 'IMaterial') then
        return nil
    end

    if (value.IsError) then
        local success, isError = _pcall(value.IsError, value)
        if (success and isError) then
            return nil
        end
    end

    return value
end

local tooltipImageExtensions = {
    png = true,
    jpg = true,
    jpeg = true,
    gif = true,
    webp = true
}

local function _ResolveTooltipImageURL(value)
    if (_type(value) ~= 'string' or value:find('[%c%s<>"]')) then
        return nil
    end

    local path = value:match('^https://[%w%.%-]+/([^?#]*)')
    local extension = path and path:match('%.([%w]+)$')
    if (not extension or not tooltipImageExtensions[extension:lower()]) then
        return nil
    end

    return value
end

local function _EscapeTooltipHTMLAttribute(value)
    return value:gsub('&', '&amp;'):gsub('"', '&quot;'):gsub('<', '&lt;'):gsub('>', '&gt;')
end

local function _CreateTooltipImageHTML(imageURL)
    local safeURL = _EscapeTooltipHTMLAttribute(imageURL)
    return "<!doctype html><html><head><meta charset=\"utf-8\"><meta http-equiv=\"Content-Security-Policy\" content=\"default-src 'none'; img-src https: data:; style-src 'unsafe-inline'; script-src 'unsafe-inline';\"><style>html,body{width:100%;height:100%;margin:0;padding:0;overflow:hidden;background:transparent}body{position:relative;display:flex;align-items:center;justify-content:center;background:#101923;color:#c8d0dc;font:13px Arial,sans-serif}.placeholder{position:absolute;inset:0;display:flex;align-items:center;justify-content:center;gap:9px}.spinner{width:16px;height:16px;border:2px solid rgba(200,208,220,.28);border-top-color:#8fa9cf;border-radius:50%;animation:spin .8s linear infinite}.status{font-size:13px}img{position:relative;display:block;max-width:100%;max-height:100%;width:auto;height:auto;object-fit:contain}body.loaded .placeholder{display:none}body.error .spinner{display:none}@keyframes spin{to{transform:rotate(360deg)}}</style></head><body><div class=\"placeholder\"><span class=\"spinner\"></span><span class=\"status\">Loading image…</span></div><img src=\"" .. safeURL .. "\" alt=\"\" onload=\"document.body.className='loaded'\" onerror=\"document.body.className='error';document.querySelector('.status').textContent='Image unavailable'\"></body></html>"
end

local function _ResolveTooltipIcon(value)
    if (_type(value) == 'IMaterial') then
        return _ResolveTooltipMaterial(value)
    end

    if (_type(value) ~= 'string' or value == '') then
        return nil
    end

    local imgurID = DUtils.ExtractImgurID and DUtils:ExtractImgurID(value)
    if imgurID then
        return imgurID
    end

    if (value:find('/', 1, true) or value:match('%.%w+$')) then
        return _ResolveTooltipMaterial(value)
    end

    -- Bare DanLib image IDs keep using the existing asynchronous image loader.
    return value
end

local function _GetTooltipMaterialSize(material)
    if (not material) then
        return 0, 0
    end

    local width, height = 64, 64
    if (material and material.GetTexture) then
        local success, texture = _pcall(material.GetTexture, material, '$basetexture')
        if (success and texture and texture.Width and texture.Height) then
            local sizeSuccess, textureWidth, textureHeight = _pcall(function()
                return texture:Width(), texture:Height()
            end)

            if (sizeSuccess and textureWidth and textureHeight and textureWidth > 0 and textureHeight > 0) then
                width, height = textureWidth, textureHeight
            end
        end
    end

    local scale = _min(1, tooltipImageMaxSize / width, tooltipImageMaxSize / height)
    return width * scale, height * scale
end

local function _ResolveTooltipImageSource(options)
    local order = { }
    local added = { }
    local requestedOrder = options.imageOrder

    if (_type(requestedOrder) == 'table') then
        for index = 1, #requestedOrder do
            local source = requestedOrder[index]
            if ((source == 'image' or source == 'imageUrl') and not added[source]) then
                order[#order + 1] = source
                added[source] = true
            end
        end
    end

    -- Lua table key order is undefined. Keep a stable fallback for omitted sources.
    local defaultOrder = { 'imageUrl', 'image' }
    for index = 1, #defaultOrder do
        local source = defaultOrder[index]
        if (not added[source]) then
            order[#order + 1] = source
            added[source] = true
        end
    end

    for index = 1, #order do
        local source = order[index]
        if (source == 'imageUrl') then
            local imageURL = _ResolveTooltipImageURL(options.imageUrl)
            if imageURL then
                return nil, imageURL
            end
        else
            local image = _ResolveTooltipMaterial(options.image)
            if image then
                return image, nil
            end
        end
    end

    return nil, nil
end

local function _NormalizeRichTooltip(options)
    local title = _type(options.title) == 'string' and options.title or nil
    local description = _type(options.description) == 'string' and options.description or nil
    local image, imageURL = _ResolveTooltipImageSource(options)
    
    if (title == '') then
        title = nil
    end

    if (description == '') then
        description = nil
    end

    local icon = _ResolveTooltipIcon(options.icon)
    if (not title and not description and not image and not imageURL and not icon) then
        return nil
    end

    local align = options.align
    if (align ~= nil and align ~= TOP and align ~= BOTTOM and align ~= LEFT and align ~= RIGHT and align ~= CENTER) then
        align = nil
    end

    local maxWidth = options.maxWidth
    if (_type(maxWidth) ~= 'number' or maxWidth ~= maxWidth or maxWidth == math.huge or maxWidth <= 0) then
        maxWidth = 280
    else
        maxWidth = _Clamp(maxWidth, 32, _max(32, (_ScrW() or 800) - 40))
    end

    local color = _IsColor(options.color) and options.color or DBase:Theme('text')
    local imageWidth, imageHeight = _GetTooltipMaterialSize(image)
    if imageURL then
        imageWidth, imageHeight = tooltipImageMaxSize, tooltipImageMaxSize
    end

    if ((image or imageURL) and imageWidth > maxWidth) then
        local imageScale = maxWidth / imageWidth
        imageWidth, imageHeight = imageWidth * imageScale, imageHeight * imageScale
    end

    return {
        title = title,
        description = description,
        image = image,
        imageURL = imageURL,
        imageWidth = imageWidth,
        imageHeight = imageHeight,
        icon = icon,
        color = color,
        align = align,
        maxWidth = maxWidth
    }
end

function DMetaPanel:ApplyTooltip(text, strColor, strIcon, align, maxWidth)
    local richContent
    if (_type(text) == 'table') then
        richContent = _NormalizeRichTooltip(text)
        if (not richContent) then
            return self
        end

        strColor = richContent.color
        strIcon = richContent.icon
        align = richContent.align
        maxWidth = richContent.maxWidth
        text = nil
    elseif (_type(text) ~= 'string') then
        return self
    end

    strIcon = _ResolveTooltipIcon(strIcon)

    local explicitAlign = align ~= nil
    align = align or CENTER
    strColor = strColor or DBase:Theme('text')

    local hasPanelArrow = align == TOP or align == BOTTOM or align == LEFT or align == RIGHT
    local hasCursorArrow = explicitAlign and align == CENTER
    local hasArrow = hasPanelArrow or hasCursorArrow
    local arrowSize = hasArrow and 6 or 0
    local arrowBaseHalf = 5
    local oppositeSide
    local fallbackSideA, fallbackSideB

    if hasPanelArrow then
        if (align == TOP) then
            oppositeSide, fallbackSideA, fallbackSideB = BOTTOM, LEFT, RIGHT
        elseif (align == BOTTOM) then
            oppositeSide, fallbackSideA, fallbackSideB = TOP, LEFT, RIGHT
        elseif (align == LEFT) then
            oppositeSide, fallbackSideA, fallbackSideB = RIGHT, TOP, BOTTOM
        else
            oppositeSide, fallbackSideA, fallbackSideB = LEFT, TOP, BOTTOM
        end
    end

    local cachedTooltipData
    local arrowVertices = hasArrow and { { }, { }, { } } or nil
    local arrowInnerVertices = hasArrow and { { }, { }, { } } or nil

    local function _CalculateTooltipData()
        if cachedTooltipData then
            return cachedTooltipData
        end

        if richContent then
            local iconSize = 18
            local iconGutter = strIcon and 32 or 0
            local textMaxWidth = _max(1, richContent.maxWidth - iconGutter)
            local titleMarkup = richContent.title and DUtils:CreateMarkup(richContent.title, defaultFont, strColor, textMaxWidth) or nil
            local descriptionColor = _Color(strColor.r, strColor.g, strColor.b, _floor((strColor.a or 255) * 0.72))
            local descriptionMarkup = richContent.description and DUtils:CreateMarkup(richContent.description, 'danlib_font_16', descriptionColor, textMaxWidth) or nil
            local titleWidth = titleMarkup and titleMarkup:GetWidth() or 0
            local titleHeight = titleMarkup and titleMarkup:GetHeight() or 0
            local descriptionWidth = descriptionMarkup and descriptionMarkup:GetWidth() or 0
            local descriptionHeight = descriptionMarkup and descriptionMarkup:GetHeight() or 0
            local textWidth = _max(titleWidth, descriptionWidth)
            local textHeight = titleHeight + descriptionHeight
            local textGap = titleMarkup and descriptionMarkup and 4 or 0
            textHeight = textHeight + textGap
            local contentHeight = _max(textHeight, strIcon and iconSize or 0)

            local hasImage = richContent.image or richContent.imageURL
            local imageHeight = hasImage and richContent.imageHeight or 0
            local imageGap = hasImage and contentHeight > 0 and 8 or 0
            local contentWidth = iconGutter + textWidth
            local innerWidth = _max(contentWidth, richContent.imageWidth or 0)
            local imageX = 10 + (innerWidth - (richContent.imageWidth or 0)) * 0.5
            local contentY = 10 + imageHeight + imageGap
            local textX = 10 + iconGutter
            local titleY = contentY
            local descriptionY = contentY + titleHeight + textGap

            cachedTooltipData = {
                rich = true,
                titleMarkup = titleMarkup,
                descriptionMarkup = descriptionMarkup,
                image = richContent.image,
                imageURL = richContent.imageURL,
                imageX = imageX,
                imageY = 10,
                imageWidth = richContent.imageWidth or 0,
                imageHeight = imageHeight,
                iconX = 14,
                iconY = contentY + _max(0, contentHeight * 0.5 - iconSize * 0.5),
                iconSize = iconSize,
                titleX = textX,
                titleY = titleY,
                descriptionX = textX,
                descriptionY = descriptionY,
                width = innerWidth + 20,
                height = 10 + imageHeight + imageGap + contentHeight + 10,
                textX = textX
            }
        else
            local markup = DUtils:CreateMarkup(text, defaultFont, strColor, maxWidth)
            local textWidth = markup:GetWidth()
            local textHeight = markup:GetHeight()
            if (textHeight <= 0) then
                textHeight = DUtils:TextSize('Test', defaultFont).h or 16
            end

            local padding = strIcon and 50 or 20
            cachedTooltipData = {
                markup = markup,
                width = textWidth + padding,
                height = textHeight + 10,
                textX = strIcon and 38 or 10
            }
        end

        return cachedTooltipData
    end

    local function Tooltip(Panel)
        if (not DUI:Valid(Panel)) then
            return
        end

        local data = _CalculateTooltipData()
        local horizontalWidth, horizontalHeight = data.width + arrowSize, data.height
        local verticalWidth, verticalHeight = data.width, data.height + arrowSize

        local function _GetAvailableSpace(side, targetX, targetY, targetWide, targetTall, screenW, screenH, spacing)
            if (side == RIGHT) then
                return screenW - targetX - targetWide - spacing
            elseif (side == LEFT) then
                return targetX - spacing
            elseif (side == TOP) then
                return targetY - spacing
            end
            return screenH - targetY - targetTall - spacing
        end

        local tooltipWidth, tooltipHeight = data.width, data.height
        if hasPanelArrow then
            if (align == LEFT or align == RIGHT) then
                tooltipWidth, tooltipHeight = horizontalWidth, horizontalHeight
            else
                tooltipWidth, tooltipHeight = verticalWidth, verticalHeight
            end
        elseif hasCursorArrow then
            tooltipWidth, tooltipHeight = horizontalWidth, horizontalHeight
        end

        local bodyOffsetX, bodyOffsetY = 0, 0
        local lbl = DCustomUtils(self)
        lbl:SetSize(tooltipWidth, tooltipHeight)
        lbl:SetMouseInputEnabled(false)
        lbl:SetAlpha(0)
        lbl:AlphaTo(255, 0.1)
        lbl:SetDrawOnTop(true)
        lbl:MakePopup()

        local remoteImagePanel
        if data.imageURL then
            remoteImagePanel = DCustomUtils(lbl, 'DHTML')
            if DUI:Valid(remoteImagePanel) then
                remoteImagePanel:SetPos(data.imageX, data.imageY)
                remoteImagePanel:SetSize(data.imageWidth, data.imageHeight)
                remoteImagePanel:SetMouseInputEnabled(false)
                remoteImagePanel:SetKeyboardInputEnabled(false)
                if remoteImagePanel.SetAllowLua then
                    remoteImagePanel:SetAllowLua(false)
                end

                if remoteImagePanel.SetScrollbars then
                    remoteImagePanel:SetScrollbars(false)
                end
                remoteImagePanel:SetHTML(_CreateTooltipImageHTML(data.imageURL))
            else
                remoteImagePanel = nil
            end
        end

        local lastX, lastY
        local lastRemoteImageX, lastRemoteImageY
        local cachedPanelX, cachedPanelY, cachedPanelWide, cachedPanelTall
        local cachedScreenW, cachedScreenH, cachedMouseX, cachedMouseY
        local hasCachedLayout = false
        local arrowOffsetX, arrowOffsetY = data.width * 0.5, data.height * 0.5
        local arrowAlign = hasCursorArrow and RIGHT or align
        local currentTooltipWidth, currentTooltipHeight = tooltipWidth, tooltipHeight

        -- The render-target path uses screen coordinates; the cache-hit path uses panel-local coordinates.
        local function _DrawTooltipShape(originX, originY, meshOffsetX, meshOffsetY, backgroundColor)
            local bodyX, bodyY = originX + bodyOffsetX, originY + bodyOffsetY
            DUtils:DrawRoundedBox(bodyX, bodyY, data.width, data.height, backgroundColor)

            if (not hasArrow) then
                return
            end

            local centerX, centerY = bodyX + arrowOffsetX, bodyY + arrowOffsetY
            local arrowBaseStart, arrowBaseEnd
            if (arrowAlign == TOP) then
                local baseY = bodyY + data.height - 1
                arrowVertices[1].x, arrowVertices[1].y = centerX - arrowBaseHalf, baseY
                arrowVertices[2].x, arrowVertices[2].y = centerX + arrowBaseHalf, baseY
                arrowVertices[3].x, arrowVertices[3].y = centerX, bodyY + data.height + arrowSize
                arrowBaseStart, arrowBaseEnd = 1, 2
            elseif (arrowAlign == BOTTOM) then
                local baseY = bodyY + 1
                arrowVertices[1].x, arrowVertices[1].y = centerX - arrowBaseHalf, baseY
                arrowVertices[2].x, arrowVertices[2].y = centerX, originY
                arrowVertices[3].x, arrowVertices[3].y = centerX + arrowBaseHalf, baseY
                arrowBaseStart, arrowBaseEnd = 1, 3
            elseif (arrowAlign == LEFT) then
                local baseX = bodyX + data.width - 1
                arrowVertices[1].x, arrowVertices[1].y = baseX, centerY - arrowBaseHalf
                arrowVertices[2].x, arrowVertices[2].y = bodyX + data.width + arrowSize, centerY
                arrowVertices[3].x, arrowVertices[3].y = baseX, centerY + arrowBaseHalf
                arrowBaseStart, arrowBaseEnd = 1, 3
            elseif (arrowAlign == RIGHT) then
                local baseX = bodyX + 1
                arrowVertices[1].x, arrowVertices[1].y = baseX, centerY - arrowBaseHalf
                arrowVertices[2].x, arrowVertices[2].y = baseX, centerY + arrowBaseHalf
                arrowVertices[3].x, arrowVertices[3].y = originX, centerY
                arrowBaseStart, arrowBaseEnd = 1, 2
            end

            _DrawTooltipArrowAA(arrowVertices, arrowInnerVertices, arrowBaseStart, arrowBaseEnd, backgroundColor, meshOffsetX, meshOffsetY)
        end

        local function GetArrowOffset(target, origin, length)
            local inset = 10
            local maxOffset = length - inset
            if (maxOffset < inset) then
                return length * 0.5
            end
            return _Clamp(target - origin, inset, maxOffset)
        end

        lbl:ApplyEvent('Think', function(sl)
            if (not DUI:Valid(Panel) or not Panel:IsVisible()) then
                sl:Remove()
                return
            end

            local mouse_x, mouse_y = _MouseX(), _MouseY()
            local screenW, screenH = DanLib.ScrW or _ScrW(), DanLib.ScrH or _ScrH()

            if (mouse_x < 0 or mouse_x > screenW or mouse_y < 0 or mouse_y > screenH) then
                sl:Remove()
                return
            end

            local pos_x, pos_y = Panel:LocalToScreen(0, 0)
            local PanelWide, PanelTall = Panel:GetWide(), Panel:GetTall()
            if (not PanelWide or not PanelTall or PanelWide <= 0 or PanelTall <= 0) then
                sl:Remove()
                return
            end

            if (mouse_x < pos_x or mouse_x > pos_x + PanelWide or mouse_y < pos_y or mouse_y > pos_y + PanelTall) then
                sl:Remove()
                return
            end

            if (hasCachedLayout and pos_x == cachedPanelX and pos_y == cachedPanelY and PanelWide == cachedPanelWide and PanelTall == cachedPanelTall and screenW == cachedScreenW and screenH == cachedScreenH and (hasPanelArrow or (mouse_x == cachedMouseX and mouse_y == cachedMouseY))) then
                return
            end

            local x, y
            local spacing = hasArrow and 4 or 10

            if hasPanelArrow then
                local firstFallback, secondFallback = fallbackSideA, fallbackSideB
                local firstSpace = _max(0, _GetAvailableSpace(firstFallback, pos_x, pos_y, PanelWide, PanelTall, screenW, screenH, spacing))
                local secondSpace = _max(0, _GetAvailableSpace(secondFallback, pos_x, pos_y, PanelWide, PanelTall, screenW, screenH, spacing))
                if (secondSpace > firstSpace) then
                    firstFallback, secondFallback = secondFallback, firstFallback
                end

                local selectedSide, selectedWidth, selectedHeight
                local bestScore = -1
                for candidateIndex = 1, 4 do
                    local candidate
                    if (candidateIndex == 1) then
                        candidate = align
                    elseif (candidateIndex == 2) then
                        candidate = oppositeSide
                    elseif (candidateIndex == 3) then
                        candidate = firstFallback
                    else
                        candidate = secondFallback
                    end

                    local isHorizontal = candidate == LEFT or candidate == RIGHT
                    local candidateWidth = isHorizontal and horizontalWidth or verticalWidth
                    local candidateHeight = isHorizontal and horizontalHeight or verticalHeight
                    local available = _max(0, _GetAvailableSpace(candidate, pos_x, pos_y, PanelWide, PanelTall, screenW, screenH, spacing))
                    local required = isHorizontal and candidateWidth or candidateHeight
                    local score = available / _max(required, 1)

                    if (score > bestScore) then
                        bestScore = score
                        selectedSide, selectedWidth, selectedHeight = candidate, candidateWidth, candidateHeight
                    end

                    if (available >= required and candidateWidth <= screenW and candidateHeight <= screenH) then
                        selectedSide, selectedWidth, selectedHeight = candidate, candidateWidth, candidateHeight
                        break
                    end
                end

                arrowAlign = selectedSide
                tooltipWidth, tooltipHeight = selectedWidth, selectedHeight
                bodyOffsetX = arrowAlign == RIGHT and arrowSize or 0
                bodyOffsetY = arrowAlign == BOTTOM and arrowSize or 0

                if (tooltipWidth ~= currentTooltipWidth or tooltipHeight ~= currentTooltipHeight) then
                    currentTooltipWidth, currentTooltipHeight = tooltipWidth, tooltipHeight
                    sl:SetSize(tooltipWidth, tooltipHeight)
                end

                if (arrowAlign == RIGHT) then
                    x = pos_x + PanelWide + spacing
                    y = pos_y + PanelTall * 0.5 - tooltipHeight * 0.5
                elseif (arrowAlign == LEFT) then
                    x = pos_x - tooltipWidth - spacing
                    y = pos_y + PanelTall * 0.5 - tooltipHeight * 0.5
                elseif (arrowAlign == TOP) then
                    x = pos_x + PanelWide * 0.5 - tooltipWidth * 0.5
                    y = pos_y - tooltipHeight - spacing
                else
                    x = pos_x + PanelWide * 0.5 - tooltipWidth * 0.5
                    y = pos_y + PanelTall + spacing
                end
            elseif hasCursorArrow then
                local cursorSpacing = 4
                local rightSpace = _max(0, screenW - mouse_x - cursorSpacing)
                local leftSpace = _max(0, mouse_x - cursorSpacing)
                local useRight

                if (rightSpace >= horizontalWidth and horizontalWidth <= screenW and horizontalHeight <= screenH) then
                    useRight = true
                elseif (leftSpace >= horizontalWidth and horizontalWidth <= screenW and horizontalHeight <= screenH) then
                    useRight = false
                else
                    useRight = rightSpace >= leftSpace
                end

                arrowAlign = useRight and RIGHT or LEFT
                tooltipWidth, tooltipHeight = horizontalWidth, horizontalHeight
                bodyOffsetX = useRight and arrowSize or 0
                bodyOffsetY = 0

                if (tooltipWidth ~= currentTooltipWidth or tooltipHeight ~= currentTooltipHeight) then
                    currentTooltipWidth, currentTooltipHeight = tooltipWidth, tooltipHeight
                    sl:SetSize(tooltipWidth, tooltipHeight)
                end

                x = useRight and (mouse_x + cursorSpacing) or (mouse_x - tooltipWidth - cursorSpacing)
                y = mouse_y - tooltipHeight * 0.5
            else
                arrowAlign = align
                tooltipWidth, tooltipHeight = data.width, data.height
                bodyOffsetX, bodyOffsetY = 0, 0

                if (tooltipWidth ~= currentTooltipWidth or tooltipHeight ~= currentTooltipHeight) then
                    currentTooltipWidth, currentTooltipHeight = tooltipWidth, tooltipHeight
                    sl:SetSize(tooltipWidth, tooltipHeight)
                end

                x = mouse_x + 14
                y = mouse_y + 14
            end

            x = _Clamp(x, 0, _max(0, screenW - tooltipWidth))
            y = _Clamp(y, 0, _max(0, screenH - tooltipHeight))

            if hasArrow then
                local bodyX, bodyY = x + bodyOffsetX, y + bodyOffsetY
                if (arrowAlign == TOP or arrowAlign == BOTTOM) then
                    arrowOffsetX = GetArrowOffset(pos_x + PanelWide * 0.5, bodyX, data.width)
                    arrowOffsetY = data.height * 0.5
                else
                    local targetY = hasCursorArrow and mouse_y or pos_y + PanelTall * 0.5
                    arrowOffsetY = GetArrowOffset(targetY, bodyY, data.height)
                    arrowOffsetX = data.width * 0.5
                end
            end

            if (x ~= lastX or y ~= lastY) then
                lastX, lastY = x, y
                sl:SetPos(x, y)
            end

            if (remoteImagePanel and DUI:Valid(remoteImagePanel)) then
                local remoteImageX = data.imageX + bodyOffsetX
                local remoteImageY = data.imageY + bodyOffsetY
                if (remoteImageX ~= lastRemoteImageX or remoteImageY ~= lastRemoteImageY) then
                    lastRemoteImageX, lastRemoteImageY = remoteImageX, remoteImageY
                    remoteImagePanel:SetPos(remoteImageX, remoteImageY)
                end
            end

            cachedPanelX, cachedPanelY = pos_x, pos_y
            cachedPanelWide, cachedPanelTall = PanelWide, PanelTall
            cachedScreenW, cachedScreenH = screenW, screenH
            cachedMouseX, cachedMouseY = mouse_x, mouse_y
            hasCachedLayout = true
        end)

        lbl:ApplyEvent(nil, function(sl, w, h)
            local backgroundColor = DBase:Theme('primary_notifi')
            local panelAlpha = sl:GetAlpha()
            local x, y = sl:LocalToScreen(0, 0)
            local cache = tooltipShadowCache
            local shadowChanged = cache.x ~= x or cache.y ~= y or cache.w ~= w or cache.h ~= h or cache.align ~= arrowAlign or cache.hasArrow ~= hasArrow or cache.arrowOffsetX ~= arrowOffsetX or cache.arrowOffsetY ~= arrowOffsetY or cache.alpha ~= backgroundColor.a or cache.panelAlpha ~= panelAlpha

            if shadowChanged then
                DanLib.DrawShadow:InvalidateCache(cache.id)
                cache.x, cache.y, cache.w, cache.h = x, y, w, h
                cache.align, cache.hasArrow = arrowAlign, hasArrow
                cache.arrowOffsetX, cache.arrowOffsetY = arrowOffsetX, arrowOffsetY
                cache.alpha, cache.panelAlpha = backgroundColor.a, panelAlpha
            end

            -- Reuse the full-screen shadow texture when geometry is unchanged; repaint only the local shape.
            local usedShadowCache = not shadowChanged and DanLib.DrawShadow:DrawCached(cache.id)
            if usedShadowCache then
                _DrawTooltipShape(0, 0, x, y, backgroundColor)
            else
                DanLib.DrawShadow:Begin(cache.id)
                _DrawTooltipShape(x, y, 0, 0, backgroundColor)
                DanLib.DrawShadow:End(1, 1, 1, 255, 0, 0, false, w, h, cache.id)
            end

            if data.image then
                DUtils:DrawMaterial(data.imageX + bodyOffsetX, data.imageY + bodyOffsetY, data.imageWidth, data.imageHeight, _Color(255, 255, 255, 255), data.image)
            end

            if strIcon then
                local iconX = data.rich and data.iconX or 14
                local iconY = data.rich and data.iconY or (data.height * 0.5 - 9)
                local iconSize = data.rich and data.iconSize or 18
                DUtils:DrawIconOrMaterial(iconX + bodyOffsetX, iconY + bodyOffsetY, iconSize, strIcon, strColor)
            end

            if data.rich then
                if data.titleMarkup then
                    data.titleMarkup:Draw(data.titleX + bodyOffsetX, data.titleY + bodyOffsetY, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
                end

                if data.descriptionMarkup then
                    data.descriptionMarkup:Draw(data.descriptionX + bodyOffsetX, data.descriptionY + bodyOffsetY, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
                end
            else
                data.markup:Draw(data.textX + bodyOffsetX, 5 + bodyOffsetY, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
            end
        end)

        return lbl
    end

    self:CustomUtils()
    self:ApplyEvent('OnCursorEntered', function(sl)
        if DUI:Valid(sl.tooltip) then
            sl.tooltip:Remove()
        end
        sl.tooltip = Tooltip(sl)
    end)

    self:ApplyEvent('OnCursorExited', function(sl)
        if DUI:Valid(sl.tooltip) then
            sl.tooltip:Remove()
        end
    end)

    return self
end
