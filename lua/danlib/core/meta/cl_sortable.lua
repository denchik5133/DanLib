/***
 *   @addon         DanLib
 *   @component     Sortable panels
 *   @license       MIT License
 *   @version       1.0.0
 *   @description   Reusable drag sorting and multi-item movement for VGUI panels.
 */



local DBase = DanLib.Func
local DHook = DanLib.Hook
local DTheme = DanLib.Theme
local DUtils = DanLib.Utils
local DTable = DanLib.Table
local DMetaPanel = DanLib.MetaPanel

local SORTABLE_GROUPS = DanLib._SortableGroups or { }
DanLib._SortableGroups = SORTABLE_GROUPS

local _IsValid = IsValid
local _isfunction = isfunction
local _IsNumber = isnumber
local _tostring = tostring
local _tonumber = tonumber
local _Max = math.max
local _Min = math.min
local _Floor = math.floor
local _Clamp = math.Clamp
local _Lerp = Lerp
local _ScrW = ScrW
local _ScrH = ScrH
local _Color = Color
local _pairs = pairs
local _ErrorNoHalt = ErrorNoHalt
local _MOUSE_LEFT = MOUSE_LEFT
local _IsMouseDown = input.IsMouseDown
local _RenderSetScissorRect = render.SetScissorRect
local _RoundedBox = draw.RoundedBox
local _SimpleText = draw.SimpleText
local _guiMouseX = gui.MouseX
local _guiMouseY = gui.MouseY
local _pcall = pcall

local DEFAULT_DROP_COLOR = _Color(255, 165, 0, 230)

local function _reportError(message)
    _ErrorNoHalt('[DanLib.Sortable] ' .. message .. '\n')
end

local function _getSurface(container)
    if _IsValid(container.pnlCanvas) then
        return container.pnlCanvas
    end

    if _IsValid(container.canvas) then
        return container.canvas
    end

    return container
end

local function _getPanelItems(state)
    local items = { }
    for i = 1, #state.items do
        local entry = state.items[i]
        if _IsValid(entry.panel) then
            items[#items + 1] = entry.panel
        end
    end

    return items
end

local function _getSelectionForState(state)
    local items = { }
    for i = 1, #state.manager.selection do
        local entry = state.manager.selection[i]
        if (entry.state == state and _IsValid(entry.panel)) then
            items[#items + 1] = entry.panel
        end
    end

    return items
end

local function _callCallback(callback, ...)
    if (not _isfunction(callback)) then
        return
    end

    local ok, err = _pcall(callback, ...)
    if (not ok) then
        _reportError('Callback failed: ' .. _tostring(err))
    end
end

local function _notifySelection(state)
    if _IsValid(state.container) then
        _callCallback(state.options.onSelectionChanged, state.container, _getSelectionForState(state))
    end
end

local function _clearSelection(manager, notify)
    local statesToNotify = { }
    for i = 1, #manager.selection do
        local entry = manager.selection[i]
        entry.selected = false
        statesToNotify[entry.state] = true
    end

    manager.selection = { }
    manager.anchor = nil

    if notify then
        for state in _pairs(statesToNotify) do
            _notifySelection(state)
        end
    end

    return statesToNotify
end

local function _entryIndex(items, entry)
    for i = 1, #items do
        if (items[i] == entry) then
            return i
        end
    end
end

local function _selectEntry(manager, entry, controlDown, shiftDown)
    local state = entry.state
    local firstSelection = manager.selection[1]
    if (firstSelection and firstSelection.state ~= state) then
        -- A selection is scoped to one container. Starting a selection in a
        -- connected column clears the old one instead of creating a group that
        -- cannot be moved as a single ordered block.
        controlDown = false
        shiftDown = false
    end
    if (not state.options.multiSelect) then
        controlDown = false
        shiftDown = false
    end

    if (shiftDown and manager.anchor and manager.anchor.state == state) then
        local anchor = manager.anchor
        _clearSelection(manager, false)
        local first = _entryIndex(state.items, anchor)
        local last = _entryIndex(state.items, entry)
        if (first and last) then
            if (first > last) then
                first, last = last, first
            end

            for i = first, last do
                local selected = state.items[i]
                selected.selected = true
                DTable:Add(manager.selection, selected)
            end
        end
        manager.anchor = anchor
    elseif (controlDown and state.options.multiSelect) then
        local index = _entryIndex(manager.selection, entry)
        if index then
            DTable:Remove(manager.selection, index)
            entry.selected = false
        else
            entry.selected = true
            DTable:Add(manager.selection, entry)
        end
        manager.anchor = entry
    elseif (entry.selected and not controlDown) then
        -- Keep a selected group intact when the user presses one of its rows.
        manager.anchor = entry
    else
        local changedStates = _clearSelection(manager, false)
        entry.selected = true
        manager.selection = { entry }
        manager.anchor = entry
        for changedState in _pairs(changedStates) do
            if (changedState ~= state) then
                _notifySelection(changedState)
            end
        end
    end

    _notifySelection(state)
end

local function _releaseCapture(press)
    if (press and _IsValid(press.entry.handle)) then
        press.entry.handle:MouseCapture(false)
    end
end

local function _removeEntryFromSelection(manager, entry)
    local index = _entryIndex(manager.selection, entry)
    if index then
        DTable:Remove(manager.selection, index)
    end
    entry.selected = false
    if (manager.anchor == entry) then
        manager.anchor = nil
    end
end

local getVisibleBounds
local setEntryAlpha

local function _setEntryPosition(entry, state, x, y, immediate)
    local panel = entry.panel
    if (not _IsValid(panel)) then
        return
    end

    entry.layoutX = x
    entry.layoutY = y
    local duration = state.options.reflowDuration
    local motion = entry.motion
    local currentX, currentY = panel:GetPos()

    if immediate then
        if motion then
            motion.targetX = x
            motion.targetY = y
            motion.immediate = true
        end
        panel:SetPos(x, y)
    elseif entry.snapNextLayout then
        entry.snapNextLayout = nil
        if motion then
            motion.targetX = x
            motion.targetY = y
            motion.immediate = true
        end
        panel:SetPos(x, y)
    elseif (motion and motion.targetX == x and motion.targetY == y) then
        -- The panel is already animating to this layout slot.
    elseif (duration <= 0 or not _isfunction(panel.NewAnimation)) then
        if motion then
            motion.targetX = x
            motion.targetY = y
            motion.immediate = true
        end
        panel:SetPos(x, y)
    elseif motion then
        motion.startX = currentX
        motion.startY = currentY
        motion.startFraction = motion.lastFraction or 0
        motion.targetX = x
        motion.targetY = y
        motion.immediate = nil
    elseif (currentX ~= x or currentY ~= y) then
        local animationState = {
            startX = currentX,
            startY = currentY,
            startFraction = 0,
            lastFraction = 0,
            targetX = x,
            targetY = y
        }
        entry.motion = animationState

        local animation = panel:NewAnimation(duration)
        animation.Think = function(_, animatedPanel, fraction)
            if (animationState.cancelled or not _IsValid(animatedPanel) or entry.dragging) then
                return
            end
            animationState.lastFraction = fraction
            if (animationState.immediate) then
                animatedPanel:SetPos(animationState.targetX, animationState.targetY)
                return
            end

            local remaining = 1 - animationState.startFraction
            local progress = remaining > 0 and _Clamp((fraction - animationState.startFraction) / remaining, 0, 1) or 1
            local eased = progress * progress * (3 - 2 * progress)
            animatedPanel:SetPos(_Lerp(eased, animationState.startX, animationState.targetX), _Lerp(eased, animationState.startY, animationState.targetY))
        end
        animation.OnEnd = function()
            if (animationState.cancelled or entry.dragging) then
                return
            end

            if _IsValid(panel) then
                panel:SetPos(animationState.targetX, animationState.targetY)
            end

            if (entry.motion == animationState) then
                entry.motion = nil
            end
        end
    end
end

local function _arrange(state, immediate)
    if (not _IsValid(state.surface)) then
        return
    end

    local x = state.options.x
    local y = state.options.y
    for i = 1, #state.items do
        local entry = state.items[i]
        local panel = entry.panel
        if (_IsValid(panel) and panel:GetParent() == state.surface) then
            _setEntryPosition(entry, state, x, y, immediate)
            if (state.axis == 'x') then
                x = x + panel:GetWide() + state.options.gap
            else
                y = y + panel:GetTall() + state.options.gap
            end
        end
    end
end

local function _insertIndexAt(state, screenX, screenY, movingSet)
    local axisPosition = state.axis == 'x' and screenX or screenY
    local remaining = { }

    for i = 1, #state.items do
        local entry = state.items[i]
        if (not movingSet[entry] and _IsValid(entry.panel)) then
            DTable:Add(remaining, entry)
        end
    end

    for i = 1, #remaining do
        local entry = remaining[i]
        local panel = entry.panel
        local x, y
        if (entry.layoutX ~= nil and _IsValid(state.surface)) then
            x, y = state.surface:LocalToScreen(entry.layoutX, entry.layoutY)
        else
            x, y = panel:LocalToScreen(0, 0)
        end

        local midpoint
        if (state.axis == 'x') then
            midpoint = x + panel:GetWide() * 0.5
        else
            midpoint = y + panel:GetTall() * 0.5
        end

        if (axisPosition < midpoint) then
            return i, remaining
        end
    end

    return #remaining + 1, remaining
end

local function _reflowDragState(state, remaining, placeholderEntries, insertAt)
    if (not _IsValid(state.surface)) then
        return
    end

    local x = state.options.x
    local y = state.options.y
    local placeholderIndex = placeholderEntries and _Clamp(insertAt or (#remaining + 1), 1, #remaining + 1)

    for i = 1, #remaining + 1 do
        if (placeholderEntries and i == placeholderIndex) then
            for j = 1, #placeholderEntries do
                local entry = placeholderEntries[j]
                local panel = entry.panel
                if _IsValid(panel) then
                    if (panel:GetParent() == state.surface and not entry.dragging) then
                        _setEntryPosition(entry, state, x, y, true)
                    end

                    if (state.axis == 'x') then
                        x = x + panel:GetWide() + state.options.gap
                    else
                        y = y + panel:GetTall() + state.options.gap
                    end
                end
            end
        end

        local entry = remaining[i]
        local panel = entry and entry.panel
        if (_IsValid(panel) and panel:GetParent() == state.surface and not entry.dragging) then
            _setEntryPosition(entry, state, x, y)
            if (state.axis == 'x') then
                x = x + panel:GetWide() + state.options.gap
            else
                y = y + panel:GetTall() + state.options.gap
            end
        end
    end

    if (placeholderEntries and #placeholderEntries > 0 and getVisibleBounds) then
        local bounds = getVisibleBounds(state.container)
        if (bounds) then
            local minX, minY = math.huge, math.huge
            local maxX, maxY = -math.huge, -math.huge
            for i = 1, #placeholderEntries do
                local panel = placeholderEntries[i].panel
                if (_IsValid(panel) and panel:GetParent() == state.surface and not placeholderEntries[i].dragging) then
                    local screenX, screenY = panel:LocalToScreen(0, 0)
                    minX = _Min(minX, screenX)
                    minY = _Min(minY, screenY)
                    maxX = _Max(maxX, screenX + panel:GetWide())
                    maxY = _Max(maxY, screenY + panel:GetTall())
                end
            end

            if (minX ~= math.huge and minY ~= math.huge) then
                local offsetX, offsetY = 0, 0
                if (minX < bounds.left) then
                    offsetX = bounds.left - minX
                elseif (maxX > bounds.right) then
                    offsetX = bounds.right - maxX
                end
                if (minY < bounds.top) then
                    offsetY = bounds.top - minY
                elseif (maxY > bounds.bottom) then
                    offsetY = bounds.bottom - maxY
                end

                if (offsetX ~= 0 or offsetY ~= 0) then
                    for i = 1, #placeholderEntries do
                        local entry = placeholderEntries[i]
                        local panel = entry.panel
                        if (_IsValid(panel) and panel:GetParent() == state.surface and not entry.dragging) then
                            local screenX, screenY = panel:LocalToScreen(0, 0)
                            local localX, localY = state.surface:ScreenToLocal(screenX + offsetX, screenY + offsetY)
                            _setEntryPosition(entry, state, localX, localY, true)
                        end
                    end
                end
            end
        end
    end
end

local function _reflowDragLayouts(drag, previousTarget)
    local source = drag.source
    if (not source) then
        return
    end

    local movingSet = { }
    for i = 1, #drag.entries do
        local entry = drag.entries[i]
        movingSet[entry] = true
    end

    if (previousTarget and previousTarget ~= source and previousTarget ~= drag.target and _IsValid(previousTarget.surface)) then
        _arrange(previousTarget)
    end

    local sourceRemaining = { }
    for i = 1, #source.items do
        local entry = source.items[i]
        if (not movingSet[entry] and _IsValid(entry.panel)) then
            DTable:Add(sourceRemaining, entry)
        end
    end

    if (drag.target == source) then
        _reflowDragState(source, sourceRemaining, drag.entries, drag.index)
        return
    end

    _reflowDragState(source, sourceRemaining)
    local target = drag.target
    if (target and target ~= source and _IsValid(target.surface)) then
        local targetItems = { }
        for i = 1, #target.items do
            local entry = target.items[i]
            if (not movingSet[entry] and _IsValid(entry.panel)) then
                DTable:Add(targetItems, entry)
            end
        end
        _reflowDragState(target, targetItems, drag.entries, drag.index)
    end
end

local function _stateContainsCursor(state, screenX, screenY)
    if (not state.enabled or not _IsValid(state.container) or not _IsValid(state.surface)) then
        return false
    end

    local x, y = state.surface:LocalToScreen(0, 0)
    local right = x + state.surface:GetWide()
    local bottom = y + state.surface:GetTall()

    -- Scroll canvases can extend beyond the visible viewport. Clip hit-testing
    -- to the owning scroll panel so off-screen rows are never drop targets.
    if (state.container ~= state.surface) then
        local cx, cy = state.container:LocalToScreen(0, 0)
        x = _Max(x, cx)
        y = _Max(y, cy)
        right = _Min(right, cx + state.container:GetWide())
        bottom = _Min(bottom, cy + state.container:GetTall())
    end

    return screenX >= x and screenX <= right and screenY >= y and screenY <= bottom
end

local function _findDropTarget(manager, screenX, screenY)
    for i = #manager.states, 1, -1 do
        local state = manager.states[i]
        if (_stateContainsCursor(state, screenX, screenY)) then
            return state
        end
    end
end

local function _insertionSlotSize(drag)
    local state = drag.target
    local width, height = 0, 0
    local count = 0
    for i = 1, #drag.entries do
        local panel = drag.entries[i].panel
        if (_IsValid(panel)) then
            count = count + 1
            if (state.axis == 'x') then
                width = width + panel:GetWide() + state.options.gap
                height = _Max(height, panel:GetTall())
            else
                width = _Max(width, panel:GetWide())
                height = height + panel:GetTall() + state.options.gap
            end
        end
    end

    if (state.axis == 'x') then
        width = width - (count > 0 and state.options.gap or 0)
    else
        height = height - (count > 0 and state.options.gap or 0)
    end

    return _Max(1, width), _Max(1, height)
end

local function _insertionSlot(drag)
    local state = drag.target
    if (not state or not _IsValid(state.surface)) then
        return
    end

    local slotWidth, slotHeight = _insertionSlotSize(drag)
    local nextEntry = drag.remaining[drag.index]
    if (_IsValid(nextEntry and nextEntry.panel)) then
        local panel = nextEntry.panel
        local x = nextEntry.layoutX
        local y = nextEntry.layoutY
        if (x == nil or y == nil) then
            x, y = panel:GetPos()
        end
        if (state.axis == 'x') then
            return x - slotWidth - state.options.gap, state.options.y
        end
        return state.options.x, y - slotHeight - state.options.gap
    end

    local lastEntry = drag.remaining[#drag.remaining]
    if (_IsValid(lastEntry and lastEntry.panel)) then
        local panel = lastEntry.panel
        local x = lastEntry.layoutX
        local y = lastEntry.layoutY
        if (x == nil or y == nil) then
            x, y = panel:GetPos()
        end

        if (state.axis == 'x') then
            return x + panel:GetWide() + state.options.gap, state.options.y
        end
        return state.options.x, y + panel:GetTall() + state.options.gap
    end

    return state.options.x, state.options.y
end

local function _moveEntries(manager, drag)
    local source = drag.source
    local target = drag.target
    if (not target or not target.enabled or not _IsValid(target.surface)) then
        return false
    end

    local movingSet = { }
    for i = 1, #drag.entries do
        local entry = drag.entries[i]
        if (entry.state == source and _IsValid(entry.panel)) then
            movingSet[entry] = true
        end
    end

    local moving = { }
    -- Use the source order, not selection click order, to keep grouped rows
    -- together in their original relative order.
    for i = 1, #source.items do
        local entry = source.items[i]
        if (movingSet[entry]) then
            DTable:Add(moving, entry)
        end
    end

    if (#moving == 0) then
        return false
    end

    local remaining = { }
    for i = 1, #target.items do
        local entry = target.items[i]
        if (not movingSet[entry] and _IsValid(entry.panel)) then
            DTable:Add(remaining, entry)
        end
    end

    local insertAt = _Max(1, _Min(drag.index or (#remaining + 1), #remaining + 1))
    for i = 1, #moving do
        DTable:Add(remaining, insertAt + i - 1, moving[i])
    end

    if (source == target) then
        local changed = #remaining ~= #target.items
        if (not changed) then
            for i = 1, #remaining do
                if (remaining[i] ~= target.items[i]) then
                    changed = true
                    break
                end
            end
        end
        if (not changed) then
            return false
        end
        source.items = remaining
    else
        local sourceRemaining = { }
        for i = 1, #source.items do
            local entry = source.items[i]
            if (not movingSet[entry]) then
                DTable:Add(sourceRemaining, entry)
            end
        end

        source.items = sourceRemaining
        target.items = remaining
        for i = 1, #moving do
            moving[i].state = target
            moving[i].panel:SetParent(target.surface)
        end
    end

    for i = 1, #moving do
        moving[i].snapNextLayout = true
    end

    _arrange(source, true)
    if (target ~= source) then
        _arrange(target, true)
    end

    for i = 1, #source.items do
        local handle = source.items[i].handle
        if (_IsValid(handle) and handle.SetMouseInputEnabled) then
            handle:SetMouseInputEnabled(true)
        end
    end

    if (target ~= source) then
        for i = 1, #target.items do
            local handle = target.items[i].handle
            if (_IsValid(handle) and handle.SetMouseInputEnabled) then
                handle:SetMouseInputEnabled(true)
            end
        end
    end

    local panels = { }
    for i = 1, #moving do
        panels[i] = moving[i].panel
    end

    local info = {
        from = source.container,
        to = target.container,
        reason = source == target and 'reorder' or 'transfer',
        count = #panels
    }

    if _IsValid(source.container) then
        _callCallback(source.options.onChange, source.container, _getPanelItems(source), info)
        _callCallback(source.options.onDrop, source.container, panels, info)
    end

    if (target ~= source and _IsValid(target.container)) then
        _callCallback(target.options.onChange, target.container, _getPanelItems(target), info)
        _callCallback(target.options.onDrop, target.container, panels, info)
    end

    return true
end

local function _captureDragVisualTree(panel, entry)
    entry.dragVisuals = { }
    entry.dragVisualLookup = { }

    local function capture(current)
        if (not _IsValid(current) or entry.dragVisualLookup[current]) then
            return
        end

        local visual = {
            panel = current,
            alpha = current.GetAlpha and current:GetAlpha() or 255,
            paintedManually = current.GetPaintedManually and current:GetPaintedManually() or false
        }
        DTable:Add(entry.dragVisuals, visual)
        entry.dragVisualLookup[current] = visual

        if (current.GetChildren) then
            local children = current:GetChildren()
            for i = 1, #children do
                capture(children[i])
            end
        end
    end

    capture(panel)
end

setEntryAlpha = function(entry, rootAlpha)
    local panel = entry.panel
    if (not _IsValid(panel)) then
        return
    end

    local originalAlpha = entry.dragOriginalAlpha
    if (originalAlpha == nil) then
        originalAlpha = panel.GetAlpha and panel:GetAlpha() or 255
    end
    rootAlpha = _Clamp(rootAlpha or 0, 0, originalAlpha)
    local factor = originalAlpha > 0 and rootAlpha / originalAlpha or 0

    if (entry.dragVisuals) then
        for i = 1, #entry.dragVisuals do
            local visual = entry.dragVisuals[i]
            if (_IsValid(visual.panel) and visual.panel.SetAlpha) then
                visual.panel:SetAlpha(_Clamp(_Floor(visual.alpha * factor), 0, 255))
            end
        end
    else
        panel:SetAlpha(rootAlpha)
    end
end

local function _restoreEntryVisuals(entry)
    if (not entry.dragVisuals) then
        if (_IsValid(entry.panel) and entry.dragOriginalAlpha ~= nil) then
            entry.panel:SetAlpha(entry.dragOriginalAlpha)
        end

        if (_IsValid(entry.panel) and entry.dragOriginalPaintedManually ~= nil and entry.panel.SetPaintedManually) then
            entry.panel:SetPaintedManually(entry.dragOriginalPaintedManually)
        end
        return
    end

    for i = #entry.dragVisuals, 1, -1 do
        local visual = entry.dragVisuals[i]
        local panel = visual.panel
        if _IsValid(panel) then
            if (panel.SetAlpha) then
                panel:SetAlpha(visual.alpha)
            end

            if (panel.SetPaintedManually) then
                panel:SetPaintedManually(visual.paintedManually)
            end
        end
    end
    entry.dragVisuals = nil
    entry.dragVisualLookup = nil
end

local function _restoreDragVisuals(drag)
    if (not drag) then
        return
    end

    for i = 1, #drag.entries do
        local entry = drag.entries[i]
        _restoreEntryVisuals(entry)
        entry.dragging = nil
        entry.dragged = false
        entry.dragOriginalAlpha = nil
        entry.dragOriginalPaintedManually = nil
        entry.dragAtPaint = nil
        entry.dragAtPaintError = nil
        entry.dragOffsetX = nil
        entry.dragOffsetY = nil
        entry.dragCursorX = nil
        entry.dragCursorY = nil
        entry.dragOriginalX = nil
        entry.dragOriginalY = nil
        entry.dragOriginalZPos = nil
    end

    if (_IsValid(drag.handle) and drag.handle.SetCursor) then
        drag.handle:SetCursor(drag.originalCursor or 'arrow')
    end
end

local function _restoreDragPanels(drag, state)
    state = state or drag.source
    if (not state or not _IsValid(state.surface)) then
        return
    end

    for i = 1, #drag.entries do
        local entry = drag.entries[i]
        local panel = entry.panel
        if (_IsValid(panel)) then
            if (panel:GetParent() ~= state.surface) then
                panel:SetParent(state.surface)
            end
            if (entry.dragOriginalZPos ~= nil) then
                panel:SetZPos(entry.dragOriginalZPos)
            end
            if (entry.dragOriginalX ~= nil and entry.dragOriginalY ~= nil) then
                panel:SetPos(entry.dragOriginalX, entry.dragOriginalY)
            end
        end
    end
end

local updateDrag
local createDragLayer

local function _hideDragLayers(manager)
    if _IsValid(manager.dragLayer) then
        manager.dragLayer:SetVisible(false)
    end
end

local function _finishInteraction(manager)
    local press = manager.press
    if (not press) then
        return
    end

    local drag = manager.drag
    if drag then
        updateDrag(manager, _guiMouseX(), _guiMouseY())
    end

    if (drag and press.entry) then
        -- DanLib and Derma buttons often invoke DoClick from OnMouseReleased.
        -- Suppress that click for a drag, without replacing the button's release
        -- handler or leaving its depressed state stuck.
        press.entry.suppressClick = true
    end

    manager.press = nil
    manager.drag = nil
    _releaseCapture(press)
    if drag then
        _restoreDragPanels(drag, drag.target or drag.source)
        _hideDragLayers(manager)
    end
    _restoreDragVisuals(drag)

    local moved
    if (drag and drag.target) then
        moved = _moveEntries(manager, drag)
    end

    if drag then
        if (not moved) then
            _arrange(drag.source, true)
            if (drag.target and drag.target ~= drag.source) then
                _arrange(drag.target, true)
            end
        end
        _clearSelection(manager, false)
        _notifySelection(drag.source)
        if (drag.target and drag.target ~= drag.source) then
            _notifySelection(drag.target)
        end
    end
end

local function _cancelInteraction(manager)
    local press = manager.press
    local drag = manager.drag
    manager.press = nil
    manager.drag = nil
    _releaseCapture(press)

    if drag then
        _restoreDragPanels(drag, drag.source)
        _hideDragLayers(manager)
    end
    _restoreDragVisuals(drag)

    if drag then
        _arrange(drag.source, true)
        if (drag.target and drag.target ~= drag.source) then
            _arrange(drag.target, true)
        end
        _clearSelection(manager, false)
        _notifySelection(drag.source)
        if (drag.target and drag.target ~= drag.source) then
            _notifySelection(drag.target)
        end
    end

    if (press and press.entry) then
        press.entry.dragged = false
        press.entry.suppressClick = drag ~= nil
    end
end

local function _setDragCursor(drag)
    local handle = drag.handle
    if (not _IsValid(handle) or not handle.SetCursor) then
        return
    end

    local state = drag.target
    local cursor = state and state.options.dragCursor or drag.source.options.invalidDropCursor
    if (drag.currentCursor ~= cursor) then
        handle:SetCursor(cursor)
        drag.currentCursor = cursor
    end
end

updateDrag = function(manager, screenX, screenY)
    local drag = manager.drag
    if (not drag) then
        return
    end

    local previousTarget = drag.target
    local target = _findDropTarget(manager, screenX, screenY)
    local dragLayer = manager.dragLayer
    if (_IsValid(dragLayer)) then
        local screenWide, screenTall = _ScrW(), _ScrH()
        if (dragLayer:GetWide() ~= screenWide or dragLayer:GetTall() ~= screenTall) then
            dragLayer:SetSize(screenWide, screenTall)
        end
        dragLayer:SetVisible(true)
    else
        dragLayer = drag.source.surface
    end

    if (_IsValid(dragLayer)) then
        local baseX = screenX - manager.press.grabOffsetX
        local baseY = screenY - manager.press.grabOffsetY
        for i = 1, #drag.entries do
            local entry = drag.entries[i]
            if (_IsValid(entry.panel)) then
                entry.dragCursorX = baseX + entry.dragOffsetX
                entry.dragCursorY = baseY + entry.dragOffsetY
                if (entry.panel:GetParent() ~= dragLayer) then
                    entry.panel:SetParent(dragLayer)
                end
                local localX, localY = dragLayer:ScreenToLocal(entry.dragCursorX, entry.dragCursorY)
                entry.panel:SetPos(localX, localY)
                entry.panel:SetZPos(32000 + i)
            end
        end
    end
    drag.layer = dragLayer

    if (not target) then
        local changed = drag.target ~= nil or drag.index ~= nil
        drag.target = nil
        drag.remaining = { }
        drag.index = nil
        if changed then
            _reflowDragLayouts(drag, previousTarget)
        end
        _setDragCursor(drag)
        return
    end

    local movingSet = { }
    for i = 1, #drag.entries do
        movingSet[drag.entries[i]] = true
    end

    local index, remaining = _insertIndexAt(target, screenX, screenY, movingSet)
    local changed = drag.target ~= target or drag.index ~= index
    drag.target = target
    drag.index = index
    drag.remaining = remaining
    if changed then
        _reflowDragLayouts(drag, previousTarget)
    end
    _setDragCursor(drag)
end

local function _startInteraction(manager, entry, screenX, screenY)
    if (not entry.state.enabled or manager.press or not _IsValid(entry.panel)) then
        return
    end

    local controlDown = input.IsKeyDown(KEY_LCONTROL) or input.IsKeyDown(KEY_RCONTROL)
    local shiftDown = input.IsKeyDown(KEY_LSHIFT) or input.IsKeyDown(KEY_RSHIFT)
    _selectEntry(manager, entry, controlDown, shiftDown)

    entry.dragged = false
    entry.suppressClick = false
    local itemX, itemY = entry.panel:LocalToScreen(0, 0)
    manager.press = {
        entry = entry,
        x = screenX,
        y = screenY,
        grabOffsetX = screenX - itemX,
        grabOffsetY = screenY - itemY,
        originalCursor = _IsValid(entry.handle) and entry.handle.GetCursor and entry.handle:GetCursor() or nil
    }

    if _IsValid(entry.handle) then
        entry.handle:MouseCapture(true)
    end
end

local function _beginDrag(manager, press, screenX, screenY)
    local entry = press.entry
    if (not entry.selected) then
        _clearSelection(manager, false)
        entry.selected = true
        manager.selection = { entry }
        manager.anchor = entry
        _notifySelection(entry.state)
    end

    local entries = { }
    for i = 1, #entry.state.items do
        local item = entry.state.items[i]
        if (item.selected and _IsValid(item.panel)) then
            DTable:Add(entries, item)
        end
    end

    if (#entries == 0) then
        entries[1] = entry
    end

    local offset = 0
    local grabbedOffset = 0
    local dragLayer = _IsValid(manager.dragLayer) and manager.dragLayer or entry.state.surface
    for i = 1, #entries do
        local movingEntry = entries[i]
        local panel = movingEntry.panel
        movingEntry.dragOriginalAlpha = panel:GetAlpha()
        movingEntry.dragOriginalPaintedManually = panel.GetPaintedManually and panel:GetPaintedManually() or false
        _captureDragVisualTree(panel, movingEntry)
        movingEntry.dragAtPaint = _isfunction(panel.PaintAt)

        if movingEntry.dragAtPaint then
            setEntryAlpha(movingEntry, 0)
        else
            setEntryAlpha(movingEntry, _Min(movingEntry.dragOriginalAlpha, entry.state.options.previewAlpha))
        end

        movingEntry.dragOriginalX, movingEntry.dragOriginalY = panel:GetPos()
        movingEntry.dragOriginalZPos = panel:GetZPos()
        movingEntry.dragging = true

        if movingEntry.motion then
            movingEntry.motion.cancelled = true
            movingEntry.motion = nil
        end

        movingEntry.dragOffsetX = entry.state.axis == 'x' and offset or 0
        movingEntry.dragOffsetY = entry.state.axis == 'y' and offset or 0

        if (movingEntry == entry) then
            grabbedOffset = offset
        end

        if (entry.state.axis == 'x') then
            offset = offset + panel:GetWide() + entry.state.options.gap
        else
            offset = offset + panel:GetTall() + entry.state.options.gap
        end
    end

    for i = 1, #entries do
        entries[i].dragOffsetX = entries[i].dragOffsetX - (entry.state.axis == 'x' and grabbedOffset or 0)
        entries[i].dragOffsetY = entries[i].dragOffsetY - (entry.state.axis == 'y' and grabbedOffset or 0)
    end

    entry.dragged = true
    if (dragLayer == manager.dragLayer and _IsValid(dragLayer)) then
        dragLayer:SetVisible(true)
    end

    manager.drag = {
        source = entry.state,
        target = entry.state,
        entries = entries,
        handle = press.entry.handle,
        originalCursor = press.originalCursor,
        layer = dragLayer,
        activeEntry = entry,
        index = nil,
        remaining = { }
    }

    updateDrag(manager, screenX, screenY)
end

local restoreEntry
local unregisterEntry

local function _cleanupInvalidStates(manager)
    for i = #manager.states, 1, -1 do
        local state = manager.states[i]
        if (not _IsValid(state.container) or not _IsValid(state.surface)) then
            for j = #state.items, 1, -1 do
                unregisterEntry(state, state.items[j], false)
            end
            DTable:Remove(manager.states, i)
        else
            for j = #state.items, 1, -1 do
                local entry = state.items[j]
                local beingDragged = manager.drag and _entryIndex(manager.drag.entries, entry) ~= nil
                if (not _IsValid(entry.panel) or not _IsValid(entry.handle) or (entry.panel:GetParent() ~= state.surface and not beingDragged)) then
                    unregisterEntry(state, entry, true)
                end
            end
        end
    end

    if (#manager.states == 0) then
        manager.removed = true
        DHook:Remove('Think', manager.hookID)
        DHook:Remove('DrawOverlay', manager.paintHookID)
        if _IsValid(manager.dragLayer) then
            manager.dragLayer:Remove()
        end
        SORTABLE_GROUPS[manager.groupKey] = nil
    end
end

local function _paintDragBadge(manager)
    local drag = manager.drag
    local entry = drag and drag.activeEntry
    local panel = entry and entry.panel
    if (not drag or #drag.entries <= 1 or not _IsValid(panel)) then
        return
    end

    local x, y = entry.dragCursorX, entry.dragCursorY
    if (x == nil or y == nil) then
        x, y = panel:LocalToScreen(0, 0)
    end

    local badgeX = x + panel:GetWide() - 14
    local badgeY = y - 11

    if (badgeX + 28 > _ScrW()) then
        badgeX = x - 14
    end

    if (badgeY < 2) then
        badgeY = y + panel:GetTall() - 11
    end

    badgeX = _Clamp(badgeX, 2, _ScrW() - 30)
    badgeY = _Clamp(badgeY, 2, _ScrH() - 24)
    _RoundedBox(10, badgeX, badgeY, 28, 22, DBase:Theme('decor'))
    _SimpleText(_tostring(#drag.entries), 'danlib_font_18', badgeX + 14, badgeY + 11, color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

local function _setRenderClip(bounds)
    if _isfunction(_RenderSetScissorRect) then
        _RenderSetScissorRect(bounds.left, bounds.top, bounds.right, bounds.bottom, true)
    end
end

local function _clearRenderClip()
    if _isfunction(_RenderSetScissorRect) then
        _RenderSetScissorRect(0, 0, 0, 0, false)
    end
end

getVisibleBounds = function(panel)
    local left, top = 0, 0
    local right, bottom = _ScrW(), _ScrH()
    local current = panel

    while _IsValid(current) do
        local x, y = current:LocalToScreen(0, 0)
        left = _Max(left, x)
        top = _Max(top, y)
        right = _Min(right, x + current:GetWide())
        bottom = _Min(bottom, y + current:GetTall())
        current = current:GetParent()
    end

    if (right <= left or bottom <= top) then
        return
    end

    return {
        left = left,
        top = top,
        right = right,
        bottom = bottom
    }
end

local function _paintEntryAt(entry, screenX, screenY, alpha, bounds)
    local panel = entry.panel
    if (not _IsValid(panel) or not entry.dragAtPaint) then
        return false
    end

    if bounds then
        _setRenderClip(bounds)
    end

    local childZPositions = { }
    local children = panel.GetChildren and panel:GetChildren() or { }
    for i = 1, #children do
        local child = children[i]
        if (_IsValid(child)) then
            childZPositions[i] = {
                panel = child,
                z = child:GetZPos()
            }
        end
    end

    setEntryAlpha(entry, alpha)
    local originalDragging = panel.PaintingDragging
    panel.PaintingDragging = true
    local clippingWasEnabled = DisableClipping(true)
    local ok, err = _pcall(panel.PaintAt, panel, screenX, screenY)
    DisableClipping(clippingWasEnabled)
    panel.PaintingDragging = originalDragging
    for i = 1, #childZPositions do
        local child = childZPositions[i]
        if _IsValid(child.panel) then
            child.panel:SetZPos(child.z)
        end
    end
    setEntryAlpha(entry, 0)

    if bounds then
        _clearRenderClip()
    end

    if (not ok) then
        if (not entry.dragAtPaintError) then
            _reportError('Could not paint a sortable drag preview with Panel:PaintAt: ' .. _tostring(err))
            entry.dragAtPaintError = true
        end
        return false
    end

    return true
end

local function _paintDropPreview(manager)
    local drag = manager.drag
    if (not drag) then
        return
    end

    local state = drag.target
    if (state and state.options.dropPreview and _IsValid(state.surface)) then
        local slotX, slotY = _insertionSlot(drag)
        local slotWidth, slotHeight = _insertionSlotSize(drag)
        local bounds = getVisibleBounds(state.container)
        if (slotX ~= nil and slotY ~= nil and bounds) then
            local screenX, screenY = state.surface:LocalToScreen(slotX, slotY)
            local minOffsetX, minOffsetY = math.huge, math.huge
            for i = 1, #drag.entries do
                local entry = drag.entries[i]
                minOffsetX = _Min(minOffsetX, entry.dragOffsetX or 0)
                minOffsetY = _Min(minOffsetY, entry.dragOffsetY or 0)
            end

            local previewAlpha = drag.source.options.previewAlpha
            for i = 1, #drag.entries do
                local entry = drag.entries[i]
                local x = screenX + (entry.dragOffsetX or 0) - minOffsetX
                local y = screenY + (entry.dragOffsetY or 0) - minOffsetY
                _paintEntryAt(entry, x, y, previewAlpha, bounds)
            end

            _setRenderClip(bounds)
            DUtils:DrawOutlinedRect(screenX, screenY, slotWidth, slotHeight, DBase:Theme('decor', state.options.dropPreviewAlpha), 1)
            _clearRenderClip()
        end
    end

    for i = 1, #drag.entries do
        local entry = drag.entries[i]
        if (entry.dragCursorX ~= nil and entry.dragCursorY ~= nil) then
            _paintEntryAt(entry, entry.dragCursorX, entry.dragCursorY, drag.source.options.previewAlpha)
        end
    end
end

createDragLayer = function()
    if (not vgui.GetWorldPanel or not vgui.Create) then
        return
    end

    local worldPanel = vgui.GetWorldPanel()
    if (not _IsValid(worldPanel)) then
        return
    end

    local layer = vgui.Create('DPanel', worldPanel)
    if (not _IsValid(layer)) then
        return
    end

    layer:SetPos(0, 0)
    layer:SetSize(_ScrW(), _ScrH())
    layer:SetZPos(32767)
    layer:SetMouseInputEnabled(false)
    layer:SetKeyboardInputEnabled(false)
    if layer.SetPaintBackgroundEnabled then
        layer:SetPaintBackgroundEnabled(false)
    end
    layer.Paint = function() end
    layer:SetVisible(false)
    return layer
end

local function _makeManager(groupKey, axis)
    local manager = {
        groupKey = groupKey,
        axis = axis,
        states = { },
        selection = { },
        anchor = nil,
        dragLayer = nil
    }
    manager.dragLayer = createDragLayer()
    manager.hookID = 'DanLib.Sortable.' .. _tostring(manager):gsub('[^%w_]', '')
    manager.paintHookID = manager.hookID .. '.Preview'
    SORTABLE_GROUPS[groupKey] = manager

    DHook:Add('Think', manager.hookID, function()
        if (manager.removed) then
            return
        end

        _cleanupInvalidStates(manager)
        if (manager.removed) then
            return
        end

        local press = manager.press
        if (not press) then
            return
        end

        local entry = press.entry
        if (not _IsValid(entry.panel) or not _IsValid(entry.handle)) then
            _finishInteraction(manager)
            return
        end

        if (not _IsMouseDown(_MOUSE_LEFT)) then
            _finishInteraction(manager)
            return
        end

        local screenX, screenY = _guiMouseX(), _guiMouseY()
        if (not manager.drag) then
            local dx = screenX - press.x
            local dy = screenY - press.y
            local threshold = entry.state.options.dragThreshold
            if (dx * dx + dy * dy >= threshold * threshold) then
                _beginDrag(manager, press, screenX, screenY)
            end
        end

        updateDrag(manager, screenX, screenY)
    end)
    DHook:Add('DrawOverlay', manager.paintHookID, function()
        if (not manager.removed and manager.drag) then
            _paintDropPreview(manager)
            _paintDragBadge(manager)
        end
    end)

    return manager
end

restoreEntry = function(entry)
    local handle = entry.handle
    if _IsValid(handle) then
        if (handle.OnMousePressed == entry.wrappedPressed) then
            handle.OnMousePressed = entry.originalPressed
        end

        if (handle.OnMouseReleased == entry.wrappedReleased) then
            handle.OnMouseReleased = entry.originalReleased
        end

        if (handle.DoClick == entry.wrappedClick) then
            handle.DoClick = entry.originalClick
        end

        if (handle._DanLibSortableHandleEntry == entry) then
            handle._DanLibSortableHandleEntry = nil
        end

        if (entry.originalMouseInput ~= nil and handle.SetMouseInputEnabled) then
            handle:SetMouseInputEnabled(entry.originalMouseInput)
        end
    end

    local item = entry.panel
    if _IsValid(item) then
        if (entry.dragOriginalAlpha ~= nil and _IsValid(entry.state.surface)) then
            if (item:GetParent() ~= entry.state.surface) then
                item:SetParent(entry.state.surface)
            end

            if (entry.dragOriginalZPos ~= nil) then
                item:SetZPos(entry.dragOriginalZPos)
            end

            if (entry.dragOriginalX ~= nil and entry.dragOriginalY ~= nil) then
                item:SetPos(entry.dragOriginalX, entry.dragOriginalY)
            end
        end

        if entry.motion then
            local x, y = item:GetPos()
            entry.motion.targetX = x
            entry.motion.targetY = y
            entry.motion.immediate = true
            entry.motion = nil
        end

        _restoreEntryVisuals(entry)
        entry.dragOriginalAlpha = nil
        entry.dragOriginalPaintedManually = nil
        entry.dragAtPaint = nil
        entry.dragAtPaintError = nil

        if (item.PaintOver == entry.wrappedItemPaintOver) then
            item.PaintOver = entry.originalItemPaintOver
        end

        if (item._DanLibSortableEntry == entry) then
            item._DanLibSortableEntry = nil
        end
    end
end

unregisterEntry = function(state, entry, updateLayout)
    local manager = state.manager
    if (manager.press and manager.press.entry == entry) then
        _cancelInteraction(manager)
    end

    if manager.drag then
        local movingIndex = _entryIndex(manager.drag.entries, entry)
        if movingIndex then
            DTable:Remove(manager.drag.entries, movingIndex)
            if (#manager.drag.entries == 0) then
                _cancelInteraction(manager)
            end
        end
    end

    local index = _entryIndex(state.items, entry)
    if index then
        DTable:Remove(state.items, index)
    end
    _removeEntryFromSelection(manager, entry)
    restoreEntry(entry)

    if (_IsValid(entry.panel) and entry.panel._DanLibSortableEntry == entry) then
        entry.panel._DanLibSortableEntry = nil
    end

    if updateLayout then
        _arrange(state)
        _notifySelection(state)
    end
end

local function _restoreState(state)
    if _IsValid(state.surface) then
        if (state.surface.PaintOver == state.wrappedPaintOver) then
            state.surface.PaintOver = state.originalPaintOver
        end
    end

    if (_IsValid(state.container) and state.container.OnRemove == state.wrappedOnRemove) then
        state.container.OnRemove = state.originalOnRemove
    end
end

local function _destroyState(state)
    if (not state or state.destroyed) then
        return
    end
    state.destroyed = true

    local manager = state.manager
    state.enabled = false
    if (manager.press and manager.press.entry.state == state) then
        _cancelInteraction(manager)
    elseif (manager.drag and manager.drag.target == state) then
        manager.drag.target = nil
    end

    for i = #state.items, 1, -1 do
        unregisterEntry(state, state.items[i], false)
    end
    _restoreState(state)

    local index = _entryIndex(manager.states, state)
    if index then
        DTable:Remove(manager.states, index)
    end

    if (#manager.states == 0) then
        _clearSelection(manager, false)
        manager.removed = true
        DHook:Remove('Think', manager.hookID)
        DHook:Remove('DrawOverlay', manager.paintHookID)

        if _IsValid(manager.dragLayer) then
            manager.dragLayer:Remove()
        end

        if (SORTABLE_GROUPS[manager.groupKey] == manager) then
            SORTABLE_GROUPS[manager.groupKey] = nil
        end
    end
end

local function _bindState(state)
    local surfacePanel = state.surface
    state.originalPaintOver = surfacePanel.PaintOver
    state.wrappedPaintOver = function(panel, width, height, ...)
        if (state.originalPaintOver) then
            state.originalPaintOver(panel, width, height, ...)
        end
    end
    surfacePanel.PaintOver = state.wrappedPaintOver
    state.originalOnRemove = state.container.OnRemove
    state.wrappedOnRemove = function(panel, ...)
        _destroyState(state)
        if state.originalOnRemove then
            return state.originalOnRemove(panel, ...)
        end
    end
    state.container.OnRemove = state.wrappedOnRemove
end

--- Turns this panel (or its scroll canvas) into a reusable sortable container.
-- @param options table: axis, gap, x/y, group, drag-preview options, multiSelect and callbacks.
-- @return Panel|false: The panel for chaining, or false when the options conflict.
function DMetaPanel:MakeSortable(options)
    options = options or { }
    if self._DanLibSortableState then
        self:DestroySortable()
    end

    local axis
    if (options.axis == 'x' or options.axis == 'horizontal') then
        axis = 'x'
    else
        axis = 'y'
    end

    local groupKey = options.group or options.groupId or { }
    local manager = SORTABLE_GROUPS[groupKey]
    if (manager and manager.axis ~= axis) then
        _reportError('Containers in the same group must use the same axis.')
        return false
    end

    if (not manager) then
        manager = _makeManager(groupKey, axis)
    elseif (not _IsValid(manager.dragLayer)) then
        manager.dragLayer = createDragLayer()
    end

    local state = {
        container = self,
        surface = _getSurface(self),
        manager = manager,
        axis = axis,
        items = { },
        enabled = options.enabled ~= false,
        destroyed = false,
        options = {
            axis = axis,
            x = _tonumber(options.x) or 0,
            y = _tonumber(options.y) or 0,
            gap = _Max(0, _tonumber(options.gap) or 6),
            multiSelect = options.multiSelect ~= false,
            dragThreshold = _Max(1, _tonumber(options.dragThreshold) or 6),
            previewAlpha = _Clamp(_tonumber(options.previewAlpha) or 255, 0, 255),
            dragVisualStyle = options.dragVisualStyle == 'gradient' and 'gradient' or 'uniform',
            dragFadeStart = _Clamp(_tonumber(options.dragFadeStart) or 0.5, 0, 0.95),
            dragFadeSteps = _Clamp(_Floor(_tonumber(options.dragFadeSteps) or 16), 4, 32),
            dragAccent = options.dragAccent ~= false,
            dropPreview = options.dropPreview ~= false,
            dropPreviewAlpha = _Clamp(_tonumber(options.dropPreviewAlpha) or 180, 0, 255),
            reflowDuration = _Max(0, _tonumber(options.reflowDuration) or 0.16),
            dropColor = options.dropColor,
            dragCursor = options.dragCursor or 'sizeall',
            invalidDropCursor = options.invalidDropCursor or 'no',
            onChange = options.onChange,
            onDrop = options.onDrop,
            onSelectionChanged = options.onSelectionChanged,
            handle = options.handle
        }
    }

    self._DanLibSortableState = state
    DTable:Add(manager.states, state)
    _bindState(state)
    return self
end

--- Registers a direct child panel as a sortable item.
-- @param item Panel: The row/card panel to move.
-- @param id any: Optional caller-owned identifier, stored on the entry.
-- @param options table: Optional { handle = Panel } drag handle.
-- @return Panel|false: The container for chaining, or false on invalid input.
function DMetaPanel:RegisterSortableItem(item, id, options)
    local state = self._DanLibSortableState
    if (not state or state.destroyed) then
        _reportError('Call MakeSortable(options) before registering items.')
        return false
    end

    if (not _IsValid(item)) then
        _reportError('RegisterSortableItem received an invalid item panel.')
        return false
    end

    if (item:GetParent() ~= state.surface) then
        _reportError('Sortable items must be direct children of the container surface.')
        return false
    end

    if item._DanLibSortableEntry then
        _reportError('This panel is already registered as a sortable item.')
        return false
    end

    options = options or { }
    local handle = options.handle or state.options.handle or item
    if _isfunction(handle) then
        handle = handle(item)
    end

    if (not _IsValid(handle)) then
        _reportError('The sortable drag handle is invalid.')
        return false
    end

    if (handle._DanLibSortableHandleEntry and handle._DanLibSortableHandleEntry ~= item._DanLibSortableEntry) then
        _reportError('This drag handle is already assigned to another item.')
        return false
    end

    local entry = {
        panel = item,
        handle = handle,
        id = id,
        state = state,
        selected = false
    }

    entry.originalPressed = handle.OnMousePressed
    entry.originalReleased = handle.OnMouseReleased
    entry.originalClick = handle.DoClick

    if handle.IsMouseInputEnabled then
        entry.originalMouseInput = handle:IsMouseInputEnabled()
    end

    entry.wrappedPressed = function(panel, mouseCode, ...)
        local result
        if entry.originalPressed then
            result = entry.originalPressed(panel, mouseCode, ...)
        end

        if (mouseCode == _MOUSE_LEFT and _IsValid(item) and entry.state.enabled) then
            _startInteraction(entry.state.manager, entry, _guiMouseX(), _guiMouseY())
        end
        return result
    end
    entry.wrappedReleased = function(panel, mouseCode, ...)
        local manager = entry.state.manager
        if (mouseCode == _MOUSE_LEFT and manager.press and manager.press.entry == entry) then
            _finishInteraction(manager)
        end

        local result
        if (entry.originalReleased) then
            result = entry.originalReleased(panel, mouseCode, ...)
        end

        if (entry.suppressClick) then
            entry.suppressClick = false
        end
        return result
    end
    entry.wrappedClick = function(panel, ...)
        if (entry.suppressClick) then
            return
        end
        if (entry.originalClick) then
            return entry.originalClick(panel, ...)
        end
    end

    handle.OnMousePressed = entry.wrappedPressed
    handle.OnMouseReleased = entry.wrappedReleased

    if handle.SetMouseInputEnabled then
        handle:SetMouseInputEnabled(true)
    end

    if entry.originalClick then
        handle.DoClick = entry.wrappedClick
    end

    item._DanLibSortableEntry = entry
    handle._DanLibSortableHandleEntry = entry
    DTable:Add(state.items, entry)
    _arrange(state)
    return self
end

-- Registers an ordered array of direct child panels, replacing current items.
function DMetaPanel:SetSortableItems(items)
    local state = self._DanLibSortableState
    if (not state) then
        _reportError('Call MakeSortable(options) before setting items.')
        return false
    end

    if (type(items) ~= 'table') then
        _reportError('SetSortableItems expects an array of panels.')
        return false
    end

    local seen = { }
    for i = 1, #items do
        local item = items[i]
        if (not _IsValid(item) or item:GetParent() ~= state.surface) then
            _reportError('SetSortableItems expects direct child panels of the container surface.')
            return false
        end

        if (seen[item]) then
            _reportError('SetSortableItems cannot contain the same panel more than once.')
            return false
        end
        seen[item] = true

        local existing = item._DanLibSortableEntry
        if (existing and existing.state ~= state) then
            _reportError('An item is already registered in another sortable container.')
            return false
        end
    end

    for i = #state.items, 1, -1 do
        unregisterEntry(state, state.items[i], false)
    end
    state.items = { }

    for i = 1, #(items or { }) do
        if (not self:RegisterSortableItem(items[i])) then
            _arrange(state)
            return false
        end
    end
    _arrange(state)
    return self
end

-- Removes one sortable item by panel or optional id.
function DMetaPanel:RemoveSortableItem(itemOrID)
    local state = self._DanLibSortableState
    if (not state) then
        return false
    end

    for i = #state.items, 1, -1 do
        local entry = state.items[i]
        if (entry.panel == itemOrID or entry.id == itemOrID) then
            unregisterEntry(state, entry, true)
            return self
        end
    end
    return false
end

-- Returns registered item panels in their current visual order.
function DMetaPanel:GetSortableItems()
    local state = self._DanLibSortableState
    return state and _getPanelItems(state) or { }
end

-- Returns selected item panels belonging to this container.
function DMetaPanel:GetSortableSelection()
    local state = self._DanLibSortableState
    return state and _getSelectionForState(state) or { }
end

-- Returns the id supplied when this panel was registered, or nil.
function DMetaPanel:GetSortableID()
    local entry = self._DanLibSortableEntry
    return entry and entry.id
end

-- Returns whether this registered item is currently selected.
function DMetaPanel:IsSortableSelected()
    local entry = self._DanLibSortableEntry
    return entry and entry.selected == true or false
end

-- Replaces the current selection with panels registered in this container.
function DMetaPanel:SetSortableSelection(items)
    local state = self._DanLibSortableState
    if (not state) then
        return false
    end

    local changedStates = _clearSelection(state.manager, false)
    for i = 1, #(items or { }) do
        local panel = items[i]
        local entry = _IsValid(panel) and panel._DanLibSortableEntry
        if (entry and entry.state == state and not entry.selected) then
            entry.selected = true
            DTable:Add(state.manager.selection, entry)
            state.manager.anchor = entry
        end
    end

    for changedState in _pairs(changedStates) do
        if (changedState ~= state) then
            _notifySelection(changedState)
        end
    end
    _notifySelection(state)
    return self
end

-- Clears the current group's selection.
function DMetaPanel:ClearSortableSelection()
    local state = self._DanLibSortableState
    if (not state) then
        return false
    end
    _clearSelection(state.manager, true)
    return self
end

-- Enables or disables pointer interaction for this sortable container.
function DMetaPanel:SetSortableEnabled(enabled)
    local state = self._DanLibSortableState
    if (not state) then
        return false
    end

    state.enabled = enabled ~= false
    if (not state.enabled and state.manager.press and state.manager.press.entry.state == state) then
        _cancelInteraction(state.manager)
    end
    return self
end

-- Removes sorting hooks and restores the panel callbacks wrapped by this API.
function DMetaPanel:DestroySortable()
    local state = self._DanLibSortableState
    if (not state) then
        return self
    end

    self._DanLibSortableState = nil
    _destroyState(state)
    return self
end
