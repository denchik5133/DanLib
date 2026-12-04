/***
 *   @addon         DanLib
 *   @component     Shadow
 *   @license       MIT License
 *   @version       1.0.4
 *   @release_date  26/11/2025
 *   @author        denchik, CastleKeeper
 *
 *   @contact       
 *                  Discord: denchik_gm
 *                  Steam: https://steamcommunity.com/profiles/76561199493672657/
 *                  GitHub: https://github.com/denchik5133
 *                
 *   @description   Shadow rendering system with per-instance blur caching
 *
 *   @functions     
 *                  - Per-instance texture caching (blur only on size/params change)
 *                  - Automatic cache invalidation on parameter changes
 *                  - Memory cleanup on instance removal
 *                  - Full backward compatibility with v1.0 API
 *
 *   @example     
 *                  -- Basic shadow (no cache):
 *                  DanLib.DrawShadow:Begin()
 *                      draw.RoundedBox(6, x, y, w, h, color)
 *                  DanLib.DrawShadow:End(1, 1, 1, 255, 0, 0, false)
 *
 *                  -- With caching:
 *                  DanLib.DrawShadow:Begin('my_shadow')
 *                      draw.RoundedBox(6, x, y, w, h, color)
 *                  DanLib.DrawShadow:End(1, 1, 1, 255, 0, 0, false, w, h, 'my_shadow')
 *
 *                  -- Automatically clip to a scroll viewport in the panel's ancestry:
 *                  self:ApplyBeginShadow()
 *                      draw.RoundedBox(6, x, y, w, h, color)
 *                  self:ApplyEndShadow(1, 1, 1, 255, 0, 0, false)
 *
 *                  -- For cached panel shadows:
 *                  if self:ApplyDrawCachedShadow('my_button') then return end
 *                  self:ApplyBeginShadow('my_button')
 *                      draw.RoundedBox(6, x, y, w, h, color)
 *                  self:ApplyEndShadow(1, 1, 1, 255, 0, 0, false, w, h, 'my_button')
 */



DanLib.UI = DanLib.UI or { }
local DBase = DanLib.Func
local DTable = DanLib.Table
local DUtils = DanLib.Utils
local DHook = DanLib.Hook

local _RoundedBox = draw.RoundedBox
local _RoundedBoxEx = draw.RoundedBoxEx
local _sin = math.sin
local _cos = math.cos
local _rad = math.rad
local _ceil = math.ceil
local _camstart2D = cam.Start2D
local _camEnd2D = cam.End2D
local _GetRenderTarget = GetRenderTarget
local _CreateMaterial = CreateMaterial
local _renderPushRenderTarget = render.PushRenderTarget
local _renderOverrideAlphaWriteEnable = render.OverrideAlphaWriteEnable
local _renderClear = render.Clear
local _renderCopyRenderTargetToTexture = render.CopyRenderTargetToTexture
local _renderBlurRenderTarget = render.BlurRenderTarget
local _renderPopRenderTarget = render.PopRenderTarget
local _renderSetMaterial = render.SetMaterial
local _renderDrawScreenQuadEx = render.DrawScreenQuadEx
local _renderDrawScreenQuad = render.DrawScreenQuad
local _renderSetScissorRect = render.SetScissorRect
local _renderClearStencil = render.ClearStencil
local _renderSetStencilEnable = render.SetStencilEnable
local _renderSetStencilTestMask = render.SetStencilTestMask
local _renderSetStencilWriteMask = render.SetStencilWriteMask
local _renderSetStencilFailOperation = render.SetStencilFailOperation
local _renderSetStencilZFailOperation = render.SetStencilZFailOperation
local _renderSetStencilReferenceValue = render.SetStencilReferenceValue
local _renderSetStencilCompareFunction = render.SetStencilCompareFunction
local _renderSetStencilPassOperation = render.SetStencilPassOperation
local _CurTime = CurTime
local _tableCount = table.Count
local _tableInsert = table.insert
local _unpack = unpack
local _pairs = pairs
local _ipairs = ipairs
local _max = math.max
local _min = math.min
local _IsValid = IsValid

do
    local SW = ScrW
    local SH = ScrH

    local function Load()
        -- Main render targets
        local RenderTarget, RenderTarget2
        
        -- Per-instance cache storage
        local ShadowInstances = { }
        local NextPoolID = 1
        local CurrentInstance = nil
        local CurrentClip = nil
        local MaxCacheSize = 100 -- Increased for many UI elements
        local LastCacheCleanup = 0
        local CleanupInterval = 300 -- Cleanup every 5 minutes
        
        -- Performance optimization for many shadows
        local BatchRenderMode = false
        local BatchQueue = { }
        local LastBatchRender = 0
        local BatchInterval = 0.016 -- Max 60 FPS for batch rendering

        local function IsPanel(panel)
            return _IsValid(panel) and panel.GetParent ~= nil and panel.LocalToScreen ~= nil and panel.GetSize ~= nil
        end

        -- Match the rounded-rectangle panel helper: a panel's ancestors define
        -- its visible viewport, including nested scroll panels.
        local function GetParentClip(panel)
            if (not IsPanel(panel)) then
                return nil
            end

            local clipLeft, clipTop, clipRight, clipBottom
            local parent = panel:GetParent()

            while _IsValid(parent) do
                local x, y = parent:LocalToScreen(0, 0)
                local width, height = parent:GetSize()

                if clipLeft then
                    clipLeft = _max(clipLeft, x)
                    clipTop = _max(clipTop, y)
                    clipRight = _min(clipRight, x + width)
                    clipBottom = _min(clipBottom, y + height)
                else
                    clipLeft = x
                    clipTop = y
                    clipRight = x + width
                    clipBottom = y + height
                end

                if (clipRight <= clipLeft or clipBottom <= clipTop) then
                    return false
                end

                parent = parent:GetParent()
            end

            if clipLeft then
                return { clipLeft, clipTop, clipRight, clipBottom }
            end

            return nil
        end

        local function IntersectClipRect(clip, left, top, right, bottom)
            if (right <= left or bottom <= top) then
                return false
            end

            if (not clip) then
                return { left, top, right, bottom }
            end

            left = _max(left, clip[1])
            top = _max(top, clip[2])
            right = _min(right, clip[3])
            bottom = _min(bottom, clip[4])

            if (right <= left or bottom <= top) then
                return false
            end

            return { left, top, right, bottom }
        end

        -- Prefer the actual scroll viewport over intermediate row wrappers.
        -- DanLib scroll panels expose their content canvas as pnlCanvas; the
        -- canvas is the direct ancestor of rows and its width excludes VBar.
        local function GetAutomaticClip(panel)
            if (not IsPanel(panel)) then
                return nil
            end

            local clip
            local foundScroll = false
            local child = panel
            local parent = panel:GetParent()

            while _IsValid(parent) do
                local canvas = parent.pnlCanvas
                if (not _IsValid(canvas) and type(parent.GetCanvas) == 'function') then
                    canvas = parent:GetCanvas()
                end

                if (_IsValid(canvas) and canvas == child) then
                    foundScroll = true

                    local canvasX = canvas:LocalToScreen(0, 0)
                    local _, viewportY = parent:LocalToScreen(0, 0)
                    local canvasWidth = canvas:GetWide()
                    local viewportHeight = parent:GetTall()
                    clip = IntersectClipRect(clip, canvasX, viewportY, canvasX + canvasWidth, viewportY + viewportHeight)
                    if (clip == false) then
                        return false
                    end

                    -- Include outer parent clips, but skip row wrappers
                    -- between this panel and the scroll canvas.
                    local outerClip = GetParentClip(parent)
                    if (outerClip == false) then
                        return false
                    elseif outerClip then
                        clip = IntersectClipRect(clip, outerClip[1], outerClip[2], outerClip[3], outerClip[4])
                        if (clip == false) then
                            return false
                        end
                    end
                end

                child = parent
                parent = parent:GetParent()
            end

            if foundScroll then
                return clip or false
            end

            return GetParentClip(panel)
        end

        local function FinishDrawing(instance)
            _renderPopRenderTarget()
            _camEnd2D()

            if instance then
                instance.isDrawing = false
            end

            CurrentInstance = nil
            CurrentClip = nil
        end

        local function load_render_targets()
            local w, h = SW(), SH()
            RenderTarget = _GetRenderTarget('ddi_shadows_original' .. w .. h, w, h)
            RenderTarget2 = _GetRenderTarget('ddi_shadows_shadow' .. w .. h, w, h)
            
            -- Clear instance cache on resolution change
            ShadowInstances = { }
            NextPoolID = 1
        end

        load_render_targets()
        DHook:Add('OnScreenSizeChanged', 'BShadows.RenderTargets', load_render_targets)

        -- Base material for original content
        local ShadowMaterial = _CreateMaterial('bshadows', 'UnlitGeneric', {
            ['$translucent'] = 1,
            ['$vertexalpha'] = 1,
            ['alpha'] = 1
        })

        -- Grayscale material for shadow
        local ShadowMaterialGrayscale = _CreateMaterial('bshadows_grayscale', 'UnlitGeneric', {
            ['$translucent'] = 1,
            ['$vertexalpha'] = 1,
            ['$alpha'] = 1,
            ['$color'] = '0 0 0',
            ['$color2'] = '0 0 0'
        })

        local set_texture = ShadowMaterial.SetTexture
        
        --- Get or create shadow instance for caching
        -- @param instanceID (string): Unique identifier
        -- @return (table): Instance data
        local function GetShadowInstance(instanceID)
            if (not ShadowInstances[instanceID]) then
                -- Cleanup old cache if size limit exceeded
                if _tableCount(ShadowInstances) >= MaxCacheSize then
                    local curTime = _CurTime()
                    if (curTime - LastCacheCleanup > CleanupInterval) then
                        for id, instance in _pairs(ShadowInstances) do
                            if (instance.lastUsed and curTime - instance.lastUsed > CleanupInterval) then
                                ShadowInstances[id] = nil
                            end
                        end
                        LastCacheCleanup = curTime
                    end
                end
                
                local poolID = NextPoolID
                NextPoolID = NextPoolID + 1
                
                local w, h = SW(), SH()
                local rt = _GetRenderTarget('danlib_shadow_cache_' .. poolID .. '_' .. w .. h, w, h)
                
                ShadowInstances[instanceID] = {
                    rt = rt,
                    poolID = poolID,
                    
                    -- Cache state
                    isCached = false,
                    cachedIntensity = nil,
                    cachedSpread = nil,
                    cachedBlur = nil,
                    cachedOpacity = nil,
                    cachedWidth = nil,
                    cachedHeight = nil,
                    
                    isDrawing = false,
                    lastUsed = _CurTime()
                }
            else
                ShadowInstances[instanceID].lastUsed = _CurTime()
            end
            
            return ShadowInstances[instanceID]
        end

        local SHADOWS = { }

        --- Begin shadow drawing context
        -- @param instanceID (string|Panel|nil): Unique ID for caching, or the panel whose ancestors should clip the shadow (optional)
        -- @param clipPanel (Panel|nil): Panel whose ancestors define the clip
        -- @param clipLeft/clipTop/clipRight/clipBottom (number|nil): Explicit screen-space clip rectangle; takes precedence over panel bounds.
        -- @usage DanLib.DrawShadow:Begin()
        -- @usage DanLib.DrawShadow:Begin('my_button')
        -- @usage self:ApplyBeginShadow()
        -- @usage self:ApplyBeginShadow('my_button')
        function SHADOWS:Begin(instanceID, clipPanel, clipLeft, clipTop, clipRight, clipBottom)
            if IsPanel(instanceID) then
                clipPanel = instanceID
                instanceID = nil
            end

            if instanceID then
                local instance = GetShadowInstance(instanceID)
                if instance.isDrawing then
                    ErrorNoHaltWithStack('[DanLib.DrawShadow] Begin() called twice for: ' .. instanceID)
                    return
                end
                instance.isDrawing = true
                CurrentInstance = instanceID
            else
                CurrentInstance = nil
            end

            if (clipLeft ~= nil and clipTop ~= nil and clipRight ~= nil and clipBottom ~= nil) then
                if (clipRight <= clipLeft or clipBottom <= clipTop) then
                    CurrentClip = false
                else
                    CurrentClip = { clipLeft, clipTop, clipRight, clipBottom }
                end
            elseif IsPanel(clipPanel) then
                CurrentClip = GetAutomaticClip(clipPanel)
            else
                CurrentClip = nil
            end
            
            _renderPushRenderTarget(RenderTarget)
            _renderOverrideAlphaWriteEnable(true, true)
            _renderClear(0, 0, 0, 0)
            _renderOverrideAlphaWriteEnable(false, false)
            _camstart2D()
        end

        --- End shadow drawing and render
        -- @param intensity (number): Shadow layer count (default: 1)
        -- @param spread (number): Blur spread multiplier (default: 1)
        -- @param blur (number): Blur iteration count (default: 1)
        -- @param opacity (number): Shadow opacity 0-255 (default: 255)
        -- @param direction (number): Shadow direction in degrees (default: 0)
        -- @param distance (number): Shadow offset in pixels (default: 0)
        -- @param shadowOnly (boolean): Only draw shadow, not original (default: false)
        -- @param forceWidth (number|nil): Width for cache check (optional)
        -- @param forceHeight (number|nil): Height for cache check (optional)
        -- @param instanceID (string|nil): Instance ID for caching (optional)
        -- @usage DanLib.DrawShadow:End(1, 1, 1, 255, 0, 0, false)
        -- @usage DanLib.DrawShadow:End(1, 1, 1, 255, 0, 0, false, w, h, 'my_button')
        --- Enable batch rendering mode for many UI elements
        -- @usage DanLib.DrawShadow:EnableBatchMode(true)
        function SHADOWS:EnableBatchMode(enable)
            BatchRenderMode = enable or false
            if (not enable) then
                -- Render any pending shadows
                SHADOWS:FlushBatch()
            end
        end
        
        -- Flush all pending shadows in batch
        function SHADOWS:FlushBatch()
            if (#BatchQueue > 0) then
                -- Process all queued shadows
                for _, shadowData in _ipairs(BatchQueue) do
                    SHADOWS:End(_unpack(shadowData))
                end
                BatchQueue = { }
            end
            LastBatchRender = _CurTime()
        end
        
        --- End shadow drawing with batch support
        -- @param intensity (number): Shadow layer count (default: 1)
        -- @param spread (number): Blur spread multiplier (default: 1)
        -- @param blur (number): Blur iteration count (default: 1)
        -- @param opacity (number): Shadow opacity 0-255 (default: 255)
        -- @param direction (number): Shadow direction in degrees (default: 0)
        -- @param distance (number): Shadow offset in pixels (default: 0)
        -- @param shadowOnly (boolean): Only draw shadow, not original (default: false)
        -- @param forceWidth (number|nil): Width for cache check (optional)
        -- @param forceHeight (number|nil): Height for cache check (optional)
        -- @param instanceID (string|nil): Instance ID for caching (optional)
        function SHADOWS:End(intensity, spread, blur, opacity, direction, distance, shadowOnly, forceWidth, forceHeight, instanceID)
            if (BatchRenderMode and instanceID) then
                -- Queue for batch rendering
                _tableInsert(BatchQueue, { intensity, spread, blur, opacity, direction, distance, shadowOnly, forceWidth, forceHeight, instanceID })
                
                -- Auto-flush if too many queued or time elapsed
                if #BatchQueue >= 10 or (_CurTime() - LastBatchRender > BatchInterval) then
                    SHADOWS:FlushBatch()
                end
                return
            end
            
            intensity = intensity or 1
            spread = spread or 1
            blur = blur or 1
            opacity = opacity or 255
            direction = direction or 0
            distance = distance or 0
            shadowOnly = shadowOnly or false
            instanceID = instanceID or CurrentInstance
            
            local useCache = (instanceID ~= nil)
            local instance = useCache and ShadowInstances[instanceID] or nil
            local clip = CurrentClip

            -- The panel is completely outside its ancestor viewport.
            if (clip == false) then
                FinishDrawing(instance)
                return
            end
            
            -- Early exit for zero opacity
            if (opacity <= 0) then
                FinishDrawing(instance)
                return
            end
            
            -- Check if we can use cached blur
            local needsBlur = true
            if (useCache and instance.isCached) then
                local paramsMatch = instance.cachedIntensity == intensity and instance.cachedSpread == spread and instance.cachedBlur == blur and instance.cachedOpacity == opacity and (not forceWidth or instance.cachedWidth == forceWidth) and (not forceHeight or instance.cachedHeight == forceHeight)
                if paramsMatch then
                    needsBlur = false
                end
            end
            
            if needsBlur then
                -- Clear RenderTarget2 before copying
                _renderPushRenderTarget(RenderTarget2)
                _renderOverrideAlphaWriteEnable(true, true)
                _renderClear(0, 0, 0, 0)
                _renderOverrideAlphaWriteEnable(false, false)
                _renderPopRenderTarget()
                
                _renderCopyRenderTargetToTexture(RenderTarget2)

                if (blur > 0) then
                    _renderOverrideAlphaWriteEnable(true, true)
                    _renderBlurRenderTarget(RenderTarget2, spread, spread, blur)
                    _renderOverrideAlphaWriteEnable(false, false)
                end
                
                -- Cache the blurred result if using instanceID
                if useCache then
                    -- Copy from the blurred target, not from the original
                    -- source target that is still active from Begin().
                    _renderPushRenderTarget(RenderTarget2)
                    _renderCopyRenderTargetToTexture(instance.rt)
                    _renderPopRenderTarget()
                    instance.isCached = true
                    instance.cachedIntensity = intensity
                    instance.cachedSpread = spread
                    instance.cachedBlur = blur
                    instance.cachedOpacity = opacity
                    instance.cachedWidth = forceWidth
                    instance.cachedHeight = forceHeight
                end
            end

            _renderPopRenderTarget()

            -- Match the working shadow path: apply the viewport scissor after
            -- returning from the render target and before setting the material.
            if clip then
                _renderSetScissorRect(clip[1], clip[2], clip[3], clip[4], true)
            end

            _renderSetMaterial(ShadowMaterialGrayscale)

            if (useCache and not needsBlur) then
                -- Use cached blur
                set_texture(ShadowMaterialGrayscale, '$basetexture', instance.rt)
            else
                -- Use fresh blur
                set_texture(ShadowMaterialGrayscale, '$basetexture', RenderTarget2)
            end

            -- Pre-calculate offset values
            local xOffset = _sin(_rad(direction)) * distance
            local yOffset = _cos(_rad(direction)) * distance
            local intensityCount = _ceil(intensity)

            for i = 1, intensityCount do
                _renderDrawScreenQuadEx(xOffset, yOffset, SW(), SH())
            end

            -- Draw original content
            if (not shadowOnly) then
                -- Some render paths reset scissoring between materials.
                -- Reapply the viewport before drawing the original shape.
                if clip then
                    _renderSetScissorRect(0, 0, 0, 0, false)
                    _renderSetScissorRect(clip[1], clip[2], clip[3], clip[4], true)
                end

                _renderSetMaterial(ShadowMaterial)
                set_texture(ShadowMaterial, '$basetexture', RenderTarget)
                _renderDrawScreenQuad()
            end

            if clip then
                _renderSetScissorRect(0, 0, 0, 0, false)
            end

            _camEnd2D()
            
            if useCache then
                instance.isDrawing = false
            end
            CurrentInstance = nil
            CurrentClip = nil
        end
        
        --- Draw a previously cached shadow without rebuilding its render target
        -- @param instanceID (string): Unique identifier used when caching
        -- @param clipPanel (Panel|nil): Panel whose ancestors define the clip
        -- @return (boolean): Whether a cached shadow was available
        function SHADOWS:DrawCached(instanceID, clipPanel)
            if (not instanceID) then
                return false
            end

            local instance = ShadowInstances[instanceID]
            if (not instance or not instance.isCached or instance.isDrawing) then
                return false
            end

            instance.lastUsed = _CurTime()

            local clip
            if IsPanel(clipPanel) then
                clip = GetAutomaticClip(clipPanel)
            end
            if (clip == false) then
                return true
            end

            _camstart2D()
            if clip then
                _renderSetScissorRect(clip[1], clip[2], clip[3], clip[4], true)
            end

            _renderSetMaterial(ShadowMaterialGrayscale)
            set_texture(ShadowMaterialGrayscale, '$basetexture', instance.rt)
            _renderDrawScreenQuad()

            if clip then
                _renderSetScissorRect(0, 0, 0, 0, false)
            end

            _camEnd2D()
            return true
        end

        --- Invalidate cache for specific instance
        -- @param instanceID (string): Instance ID to invalidate
        -- @usage DanLib.DrawShadow:InvalidateCache('my_button')
        function SHADOWS:InvalidateCache(instanceID)
            if ShadowInstances[instanceID] then
                ShadowInstances[instanceID].isCached = false
            end
        end
        
        --- Get cache statistics for performance monitoring
        -- @return (table): Cache stats
        function SHADOWS:GetCacheStats()
            return {
                totalInstances = _tableCount(ShadowInstances),
                maxCacheSize = MaxCacheSize,
                batchQueueSize = #BatchQueue,
                batchModeEnabled = BatchRenderMode
            }
        end
        
        --- Clear all shadow caches
        -- @usage DanLib.DrawShadow:ClearAllCaches()
        function SHADOWS:ClearAllCaches()
            ShadowInstances = { }
            BatchQueue = { }
            NextPoolID = 1
        end
        
        --- Remove instance and free memory
        -- @param instanceID (string): Instance ID to remove
        -- @usage DanLib.DrawShadow:Remove('my_button')
        function SHADOWS:Remove(instanceID)
            if ShadowInstances[instanceID] then
                ShadowInstances[instanceID] = nil
            end
        end

        DanLib.DrawShadow = SHADOWS

        -- Panel wrappers carry the panel context without making every caller
        -- pass the panel as an argument to DrawShadow:Begin/DrawCached. Resolve
        -- DanLib.DrawShadow dynamically because Load() replaces it after a
        -- screen-size change.
        local PanelMeta = FindMetaTable('Panel')
        if PanelMeta then
            -- ApplyBeginShadow accepts an optional explicit screen-space
            -- rectangle for scroll viewports whose bounds differ from row bounds.
            function PanelMeta:ApplyBeginShadow(instanceID, clipLeft, clipTop, clipRight, clipBottom)
                local shadow = DanLib.DrawShadow
                if shadow then
                    return shadow:Begin(instanceID, self, clipLeft, clipTop, clipRight, clipBottom)
                end
            end

            function PanelMeta:ApplyEndShadow(...)
                local shadow = DanLib.DrawShadow
                if shadow then
                    return shadow:End(...)
                end
            end

            function PanelMeta:ApplyDrawCachedShadow(instanceID)
                local shadow = DanLib.DrawShadow
                if shadow then
                    return shadow:DrawCached(instanceID, self)
                end
            end

            -- Keep the shorter names from the previous API revision.
            PanelMeta.BeginShadow = PanelMeta.ApplyBeginShadow
            PanelMeta.EndShadow = PanelMeta.ApplyEndShadow
            PanelMeta.DrawCachedShadow = PanelMeta.ApplyDrawCachedShadow
        end

        -- Auto-flush batch at end of frame
        DHook:Add('PostDrawHUD', 'BShadows.FlushBatch', function()
            if (BatchRenderMode and #BatchQueue > 0) then
                SHADOWS:FlushBatch()
            end
        end)
        
        -- Stencil helpers
        local function _startStencil()
            _renderClearStencil()
            _renderSetStencilEnable(true)
            _renderSetStencilWriteMask(1)
            _renderSetStencilTestMask(1)
            _renderSetStencilFailOperation(STENCILOPERATION_REPLACE)
            _renderSetStencilPassOperation(STENCILOPERATION_ZERO)
            _renderSetStencilZFailOperation(STENCILOPERATION_ZERO)
            _renderSetStencilCompareFunction(STENCILCOMPARISONFUNCTION_NEVER)
            _renderSetStencilReferenceValue(1)
        end

        local function _middleStencil()
            _renderSetStencilFailOperation(STENCILOPERATION_ZERO)
            _renderSetStencilPassOperation(STENCILOPERATION_REPLACE)
            _renderSetStencilZFailOperation(STENCILOPERATION_ZERO)
            _renderSetStencilCompareFunction(STENCILCOMPARISONFUNCTION_EQUAL)
            _renderSetStencilReferenceValue(1)
        end

        local function _endStencil()
            _renderSetStencilEnable(false)
            _renderClearStencil()
        end

        -- Draw partially rounded rectangle
        function DUtils:DrawPartialRoundedBox(cornerRadius, x, y, w, h, color, roundedBoxW, roundedBoxH, roundedBoxX, roundedBoxY)
            _startStencil()
            self:DrawRect(x, y, w, h, color_white)
            _middleStencil()
            _RoundedBox(cornerRadius, roundedBoxX or x, roundedBoxY or y, roundedBoxW or w, roundedBoxH or h, color)
            _endStencil()
        end

        --- Draw partially rounded rectangle with corner control
        function DUtils:DrawPartialRoundedBoxEx(cornerRadius, x, y, w, h, color, roundedBoxW, roundedBoxH, roundedBoxX, roundedBoxY, roundTopLeft, roundTopRight, roundBottomLeft, roundBottomRight)
            _startStencil()
            self:DrawRect(x, y, w, h, color_white)
            _middleStencil()
            _RoundedBoxEx(cornerRadius, roundedBoxX or x, roundedBoxY or y, roundedBoxW or w, roundedBoxH or h, color, roundTopLeft, roundTopRight, roundBottomLeft, roundBottomRight)
            _endStencil()
        end
    end

    Load()

    DHook:Add('OnScreenSizeChanged', 'BShadows.ResolutionChange', function()
        SW, SH = ScrW(), ScrH()
        Load()
    end)
end
