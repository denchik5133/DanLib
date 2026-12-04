/***
 *   @addon         DanLib
 *   @component     UI GridPanel
 *   @license       MIT License
 *   @version       1.1.0
 *   @description   Scrollable grid panel with automatic layout, sorting, and optional cell animations.
 *
 *   @api            DanLib.UI.GridPanel
 *                   DanLib.Func.CreateUIGridPanel(parent, options)
 *                   DanLib.Func.CreateGridPanel(parent, options) -- legacy factory
 */



local DBase = DanLib.Func
local DTable = DanLib.Table
local DTimer = DanLib.Timer
local DCustomUtils = DanLib.CustomUtils.Create
local PANEL, Constructor = DanLib.UiPanel()

local _IsValid = IsValid
local _pairs = pairs
local _ipairs = ipairs
local _insert = table.insert
local _remove = table.remove
local _max = math.max
local _abs = math.abs
local _floor = math.floor
local _CurTime = CurTime
local _Lerp = Lerp
local _pow = math.pow
local _isfunction = isfunction
local _isnumber = isnumber
local _isstring = isstring
local _istable = istable
local _ErrorNoHalt = ErrorNoHalt
local _math = math

local GridAnimationCounter = 0
local gridClassRegistered = false

local function GetGridAnimationTimerName()
    local timerName
    repeat
        GridAnimationCounter = GridAnimationCounter + 1
        timerName = 'DanLibGrid_Animation_' .. GridAnimationCounter
    until (not DTimer:Exists(timerName))

    return timerName
end

local AnimationEasing = {
    Linear = function(t)
        return t
    end,
    EaseIn = function(t)
        return t * t
    end,
    EaseOut = function(t)
        return 1 - (1 - t) * (1 - t)
    end,
    EaseInOut = function(t)
        return t < 0.5 and 2 * t * t or 1 - _pow(-2 * t + 2, 2) / 2
    end
}

PANEL:Accessor('HorizontalMargin', Constructor.Number, {
    default = 4,
    validate = function(_, value)
        return _isnumber(value) and value >= 0
    end
})
PANEL:Accessor('VerticalMargin', Constructor.Number, {
    default = 4,
    validate = function(_, value) return
        _isnumber(value) and value >= 0
    end
})
PANEL:Accessor('Columns', Constructor.Number, {
    default = 1,
    validate = function(_, value) return
        _isnumber(value) and value >= 1 and value % 1 == 0
    end
})
PANEL:Accessor('MaxHeight', Constructor.Number, {
    default = 0,
    validate = function(_, value) return
        _isnumber(value) and value >= 0
    end
})
PANEL:Accessor('AnimationDuration', Constructor.Number, {
    default = 0.4,
    validate = function(_, value) return
        _isnumber(value) and value >= 0
    end
})
PANEL:Accessor('AnimationDelay', Constructor.Number, {
    default = 0.08,
    validate = function(_, value) return
        _isnumber(value) and value >= 0
    end
})
PANEL:Accessor('AnimationEasing', Constructor.String, {
    default = 'EaseOut'
})

function PANEL:Init()
    self.Rows = { }
    self.Cells = { }
    self.AnimationQueue = { }
    self.SortFunction = nil
    self.ScrollbarWidth = 0
    self.LastContentHeight = 0
    self.ContentHeightCache = nil
    self.NextContentHeightCheck = 0
    self.AnimationTimerName = GetGridAnimationTimerName()

    -- Accessor defaults are assigned explicitly so initialization also works
    -- with DanLib builds that do not pre-populate accessor defaults.
    self:SetHorizontalMargin(4)
    self:SetVerticalMargin(4)
    self:SetColumns(1)
    self:SetMaxHeight(0)
    self:SetAnimationDuration(0.4)
    self:SetAnimationDelay(0.08)
    self:SetAnimationEasing('EaseOut')
end

-- Invalidates the short-lived row-height cache after content changes.
function PANEL:InvalidateContentHeight()
    self.ContentHeightCache = nil
    self.NextContentHeightCheck = 0
end

function PANEL:OnHorizontalMarginChange()
    if self._gridInitializingOptions then
        return
    end

    self:RecalculateLayout()
end

function PANEL:OnVerticalMarginChange()
    if self._gridInitializingOptions then
        return
    end

    for _, row in _pairs(self.Rows or { }) do
        if _IsValid(row) then
            row:PinMargin(TOP, nil, nil, nil, DBase:Scale(self:GetVerticalMargin()))
        end
    end
    self:InvalidateContentHeight()
    self:InvalidateLayout()
end

function PANEL:OnColumnsChange()
    if self._gridInitializingOptions then
        return
    end

    self:RecalculateLayout()
end

-- Returns the width reserved by the vertical scrollbar when one is needed.
function PANEL:GetScrollbarWidth()
    if (self:GetContentHeight() <= self:GetTall()) then
        return 0
    end

    local vbar = self:GetVBar()
    if _IsValid(vbar) then
        return vbar:GetWide()
    end

    return 16
end

-- Updates the cached scrollbar width and relayouts only when it changes.
function PANEL:UpdateScrollbarWidth()
    local oldWidth = self.ScrollbarWidth
    local contentHeight = self:GetContentHeight()
    local vbar = self:GetVBar()

    if (contentHeight > self:GetTall()) then
        if (_IsValid(vbar) and vbar:IsVisible()) then
            self.ScrollbarWidth = vbar:GetWide()
        else
            self.ScrollbarWidth = _IsValid(vbar) and vbar:GetWide() or 16
        end
    else
        self.ScrollbarWidth = 0
    end

    if (oldWidth ~= self.ScrollbarWidth) then
        self:RecalculateLayout()
    end
end

-- Returns the width available to grid cells after scrollbar spacing.
function PANEL:GetAvailableWidth()
    local scrollbarWidth = self:GetScrollbarWidth()
    local safetyMargin = scrollbarWidth > 0 and 4 or 0
    return _max(50, self:GetWide() - scrollbarWidth - safetyMargin)
end

-- Gets the total height of all rows, cached briefly to avoid repeated scans.
function PANEL:GetContentHeight()
    local currentTime = _CurTime()
    if (self.ContentHeightCache ~= nil and currentTime < self.NextContentHeightCheck) then
        return self.ContentHeightCache
    end

    local totalHeight = 0
    local verticalMargin = DBase:Scale(self:GetVerticalMargin())
    for _, row in _pairs(self.Rows) do
        if _IsValid(row) then
            totalHeight = totalHeight + row:GetTall() + verticalMargin
        end
    end

    self.ContentHeightCache = _max(0, totalHeight - verticalMargin)
    self.NextContentHeightCheck = currentTime + 0.1
    return self.ContentHeightCache
end

-- Recalculates auto-width cells and their row margins.
function PANEL:RecalculateLayout()
    local slots = _max(1, self:GetColumns())
    local margin = self:GetHorizontalMargin()
    local cellWidth = _max(10, (self:GetAvailableWidth() - margin * (slots - 1)) / slots)

    for _, row in _pairs(self.Rows) do
        if _IsValid(row) then
            for index, cell in _ipairs(row.Items) do
                if _IsValid(cell) then
                    cell:PinMargin(LEFT, nil, nil, (index < slots) and margin or 0)
                    if (not cell.CustomWidth and _abs(cell:GetWide() - cellWidth) >= 1) then
                        cell:SetWide(cellWidth)
                    end
                end
            end
        end
    end

    self:InvalidateLayout(true)
    return self
end

-- Starts a staggered fade-in animation using a single timer per grid.
function PANEL:StartAnimation()
    self:StopAnimation()

    local animDuration = self:GetAnimationDuration()
    local animDelay = self:GetAnimationDelay()
    local easingFunc = AnimationEasing[self:GetAnimationEasing()] or AnimationEasing.EaseOut

    for index, cell in _ipairs(self.Cells) do
        if _IsValid(cell) then
            local startTime = _CurTime() + (index - 1) * animDelay
            local originalAlpha = cell:GetAlpha()
            cell.OriginalAlpha = originalAlpha
            cell:SetAlpha(0)

            _insert(self.AnimationQueue, {
                cell = cell,
                startTime = startTime,
                endTime = startTime + animDuration,
                startAlpha = 0,
                endAlpha = originalAlpha,
                easingFunc = easingFunc
            })
        end
    end

    if (#self.AnimationQueue == 0) then
        return self
    end

    local timerName = self.AnimationTimerName
    DTimer:Create(timerName, 0, 0, function()
        if (not _IsValid(self)) then
            DTimer:Remove(timerName)
            return
        end

        local currentTime = _CurTime()
        for index = #self.AnimationQueue, 1, -1 do
            local animData = self.AnimationQueue[index]
            local cell = animData.cell

            if (not _IsValid(cell)) then
                _remove(self.AnimationQueue, index)
            elseif (currentTime >= animData.endTime or animDuration <= 0) then
                cell:SetAlpha(animData.endAlpha)
                _remove(self.AnimationQueue, index)
            elseif (currentTime >= animData.startTime) then
                local progress = (currentTime - animData.startTime) / animDuration
                local easedProgress = animData.easingFunc(progress)
                cell:SetAlpha(_Lerp(easedProgress, animData.startAlpha, animData.endAlpha))
            end
        end

        if (#self.AnimationQueue == 0) then
            DTimer:Remove(timerName)
        end
    end)

    return self
end

-- Stops an active fade-in and restores each cell's original alpha.
function PANEL:StopAnimation()
    if self.AnimationTimerName then
        DTimer:Remove(self.AnimationTimerName)
    end

    for _, animData in _pairs(self.AnimationQueue or { }) do
        if _IsValid(animData.cell) then
            local originalAlpha = animData.cell.OriginalAlpha
            animData.cell:SetAlpha(originalAlpha ~= nil and originalAlpha or 255)
        end
    end
    self.AnimationQueue = { }
    return self
end

function PANEL:SetSortFunction(sortFunc)
    self.SortFunction = _isfunction(sortFunc) and sortFunc or nil
    return self
end

-- Sorts cells by their associated sort data and rebuilds the rows.
function PANEL:Sort(sortFunc)
    local actualSortFunc = sortFunc or self.SortFunction
    if (not _isfunction(actualSortFunc)) then
        DBase:PrintType('DanLib Grid', 'No sort function provided')
        return self
    end

    local sortableData = { }
    for index, cell in _ipairs(self.Cells) do
        _insert(sortableData, {
            cell = cell,
            data = cell.SortData or { },
            index = index
        })
    end

    DTable:Sort(sortableData, function(a, b)
        return actualSortFunc(a.data, b.data, a.cell, b.cell)
    end)

    local sortedCells = { }
    for _, item in _ipairs(sortableData) do
        _insert(sortedCells, item.cell)
    end

    self:RebuildGrid(sortedCells)
    return self
end

-- Rebuilds the grid without destroying the cells being reordered.
function PANEL:RebuildGrid(newCellOrder, animate)
    local orderedCells = newCellOrder or self.Cells
    local cells = { }

    for _, cell in _ipairs(orderedCells) do
        if _IsValid(cell) then
            _insert(cells, {
                panel = cell,
                customWidth = cell.CustomWidth == true,
                customHeight = cell.CustomHeight == true
            })
        end
    end

    for _, row in _pairs(self.Rows) do
        if _IsValid(row) then
            for _, cell in _ipairs(row.Items or { }) do
                if _IsValid(cell) then
                    cell:SetParent(nil)
                end
            end
            row:Remove()
        end
    end

    self.Rows = { }
    self.Cells = { }
    self:InvalidateContentHeight()

    for _, entry in _ipairs(cells) do
        self:AddCellToGrid(entry.panel, entry.customWidth, entry.customHeight)
    end

    self:UpdateScrollbarWidth()
    if (animate ~= false) then
        self:StartAnimation()
    end

    return self
end

-- Internal helper that places one cell in the correct row.
function PANEL:AddCellToGrid(panel, customWidth, customHeight)
    if (not _IsValid(panel)) then
        return self
    end

    local slots = _max(1, self:GetColumns())
    local index = _floor(#self.Cells / slots) + 1
    local margin = self:GetHorizontalMargin()
    local row = self.Rows[index]
    if (not _IsValid(row)) then
        row = self:CreateRow()
        self.Rows[index] = row
    end

    panel:CustomUtils()
    panel:SetParent(row)
    panel:PinMargin(LEFT, nil, nil, (#row.Items + 1 < slots) and margin or 0)

    if customWidth then
        panel.CustomWidth = true
    else
        panel.CustomWidth = false
    end

    panel.CustomHeight = customHeight == true
    if (panel.SortData == nil) then
        panel.SortData = { }
    end

    _insert(row.Items, panel)
    _insert(self.Cells, panel)

    local availableWidth = self:GetAvailableWidth()
    local cellWidth = _max(10, (availableWidth - margin * _max(0, slots - 1)) / slots)
    if (not panel.CustomWidth) then
        panel:SetWide(cellWidth)
    end

    self:CalculateRowHeight(row)
    self:InvalidateContentHeight()
    return self
end

-- Adds a panel cell; width and height arguments are legacy boolean flags.
function PANEL:AddCell(panel, keepCustomWidth, keepCustomHeight, sortData)
    if (not _IsValid(panel)) then
        return self
    end

    if (sortData ~= nil) then
        panel.SortData = sortData
    end

    self:AddCellToGrid(panel, keepCustomWidth, keepCustomHeight)
    self:UpdateScrollbarWidth()
    return self
end

-- Recalculates the height of every existing row.
function PANEL:CalculateRows()
    for _, row in _pairs(self.Rows) do
        if _IsValid(row) then
            self:CalculateRowHeight(row)
        end
    end
    self:InvalidateContentHeight()
    self:UpdateScrollbarWidth()
    return self
end

-- Sizes the grid to its content, optionally capped by MaxHeight.
function PANEL:AutoSize()
    local totalHeight = self:GetContentHeight()
    local maxHeight = self:GetMaxHeight()
    if (maxHeight > 0) then
        totalHeight = _math.min(totalHeight, DBase:Scale(maxHeight))
    end

    self:SetTall(totalHeight)

    local parent = self:GetParent()
    if (_IsValid(parent) and parent:GetName() == 'EditablePanel') then
        parent:SetTall(totalHeight + (self:GetTopMargin() or 0))
    end

    self:UpdateScrollbarWidth()
    return totalHeight
end

-- Creates one row in the scroll canvas.
function PANEL:CreateRow()
    local row = self:Add('EditablePanel'):CustomUtils()
    row:PinMargin(TOP, nil, nil, nil, DBase:Scale(self:GetVerticalMargin()))
    row.Items = { }
    return row
end

-- Recalculates and applies the row height from its tallest cell.
function PANEL:CalculateRowHeight(row)
    if (not _IsValid(row)) then
        return self
    end

    local height = 0
    for _, cell in _ipairs(row.Items) do
        if _IsValid(cell) then
            height = _max(height, cell:GetTall())
        end
    end

    if (row:GetTall() ~= height) then
        row:SetTall(height)
        self:InvalidateContentHeight()
    end
    return self
end

-- Adds an empty cell to leave a blank grid position.
function PANEL:Skip()
    self:AddCell(DCustomUtils())
    return self
end

-- Removes all cells and rows from the grid.
function PANEL:Clear()
    self:StopAnimation()

    for _, row in _pairs(self.Rows) do
        if _IsValid(row) then
            for _, cell in _ipairs(row.Items or { }) do
                if _IsValid(cell) then
                    cell:Remove()
                end
            end
            row:Remove()
        end
    end

    self.Cells = { }
    self.Rows = { }
    self.ScrollbarWidth = 0
    self.LastContentHeight = 0
    self:InvalidateContentHeight()
    self:InvalidateLayout(true)
    return self
end

function PANEL:Think()
    local scrollClass = vgui.GetControlTable('DanLib.UI.Scroll')
    if (scrollClass and scrollClass.Think) then
        scrollClass.Think(self)
    end

    local currentContentHeight = self:GetContentHeight()
    if (self.LastContentHeight ~= currentContentHeight) then
        self.LastContentHeight = currentContentHeight
        self:UpdateScrollbarWidth()
    end
end

function PANEL:PerformLayout(width, height)
    local scrollClass = vgui.GetControlTable('DanLib.UI.Scroll')
    if (scrollClass and scrollClass.PerformLayout) then
        scrollClass.PerformLayout(self, width, height)
    end

    self:UpdateScrollbarWidth()
end

function PANEL:OnRemove()
    self:Clear()
end

local function RegisterGridClass()
    if gridClassRegistered then
        return true
    end

    -- cl_dgtid.lua is loaded alphabetically before cl_scrollpanel.lua.
    -- Register immediately when possible, otherwise on first factory call.
    if (not vgui.GetControlTable('DanLib.UI.Scroll')) then
        return false
    end

    PANEL:SetBase('DanLib.UI.Scroll')
    PANEL:Register('DanLib.UI.GridPanel')
    gridClassRegistered = true
    return true
end

RegisterGridClass()

--- Creates a scrollable grid panel.
-- @param parent (Panel|nil): Parent VGUI panel.
-- @param options (table|nil): Initial columns, margins, height, and animation settings.
-- @return Panel: DanLib.UI.GridPanel instance.
function DBase.CreateUIGridPanel(parent, options)
    parent = _IsValid(parent) and parent or nil
    if (not RegisterGridClass()) then
        _ErrorNoHalt('[DanLib.UI.GridPanel] DanLib.UI.Scroll must be loaded before creating a grid.\n')
        return
    end

    local grid = DCustomUtils(parent, 'DanLib.UI.GridPanel')
    if (not _IsValid(grid) or not _istable(options)) then
        return grid
    end

    -- Apply initial values as a batch so layout is recalculated just once.
    grid._gridInitializingOptions = true
    local layoutChanged = false

    if (_isnumber(options.columns) and options.columns >= 1 and options.columns % 1 == 0) then
        grid:SetColumns(options.columns)
        layoutChanged = true
    end

    if (_isnumber(options.horizontalMargin) and options.horizontalMargin >= 0) then
        grid:SetHorizontalMargin(options.horizontalMargin)
        layoutChanged = true
    end

    if (_isnumber(options.verticalMargin) and options.verticalMargin >= 0) then
        grid:SetVerticalMargin(options.verticalMargin)
        layoutChanged = true
    end

    if (_isnumber(options.maxHeight) and options.maxHeight >= 0) then
        grid:SetMaxHeight(options.maxHeight)
    end

    if (_isnumber(options.animationDuration) and options.animationDuration >= 0) then
        grid:SetAnimationDuration(options.animationDuration)
    end

    if (_isnumber(options.animationDelay) and options.animationDelay >= 0) then
        grid:SetAnimationDelay(options.animationDelay)
    end

    if _isstring(options.animationEasing) then
        grid:SetAnimationEasing(options.animationEasing)
    end

    grid._gridInitializingOptions = nil
    if layoutChanged then
        grid:RecalculateLayout()
    end

    return grid
end

-- Backwards-compatible factory used throughout DanLib 3.5.x.
function DBase.CreateGridPanel(parent, options)
    return DBase.CreateUIGridPanel(parent, options)
end
