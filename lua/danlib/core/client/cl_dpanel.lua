/***
 *   @addon         DanLib
 *   @component     UI Elements Panel
 *   @license       MIT License
 *   @version       1.2.1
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
local DTimer = DanLib.Timer
local DCustomUtils = DanLib.CustomUtils.Create

local _PlaySound = surface.PlaySound
local _SimpleText = draw.SimpleText
local _IsValid = IsValid
local _Vector = Vector
local _abs = math.abs
local _max = math.max
local _select = select
local _Color = Color
local _isnumber = isnumber
local _MouseX = gui.MouseX
local _MouseY = gui.MouseY

function DBase:CreateLabel(parent, text, font, TextColor)
    parent = _IsValid(parent) and parent or nil
    font = font or 'danlib_font_18'

    local PANEL = DCustomUtils(parent, 'DLabel')
    PANEL:SetTextColor(TextColor or DBase:Theme('title'))
    PANEL:SetFont(font)
    PANEL:SetText(text or '')

    function PANEL:CenterText()
        self:SetContentAlignment(5)
    end

    function PANEL:Color(r, g, b, a)
        if _isnumber(r) then
            self:SetTextColor(_Color(r, g, b, a))
        else
            self:SetTextColor(r)
        end
    end

    function PANEL:ShadowS(distance, color)
        distance = distance or 1
        color = color and (_isnumber(color) and _Color(0, 0, 0, color) or color) or _Color(0, 0, 0, 100)
        self:SetExpensiveShadow(distance, color)
    end

    function PANEL:AlignText(a)
        self:SetContentAlignment(a)
    end

    function PANEL:GetContentWidth()
        return _select(1, DanLib.Utils:TextSize(self:GetText(), font).w)
    end

    return PANEL
end

function DBase:CreateHTML(parent, url)
    parent = _IsValid(parent) and parent or nil
    local html = DCustomUtils(parent, 'DHTML')
    if url then
        html:SetScrollbars(false)
        html:SetHTML(url)
    end
    return html
end

--- Creates a model panel to display the 3D model in the user interface.
-- @param parent Panel: The parent panel for the model.
-- @return DModelPanel: The created model panel.
function DBase:CreateModelPanel(parent)
    local Panel = DCustomUtils(parent)

    -- Draws the background and frame around the model.
    Panel:ApplyEvent(nil, function(sl, w, h)
        DanLib.Utils:DrawRoundedBox(0, 0, w, h, DBase:Theme('background'))
        -- sl:DrawOutlinedRoundedRect(6, 0, 0, w, h, 4, DBase:Theme('frame'))
    end)

    -- Panel:ApplyEvent('PaintOver', function(sl, w, h)
    --     DanLib.Utils:DrawGradient(0, h - 50, w, 100, TOP, _Color(93, 180, 255, 30))
    -- end)

    Panel.ModelPanel = DCustomUtils(Panel, 'DModelPanel')
    Panel.ModelPanel:Pin()

    -- Configuring the behaviour of the model during rendering.
    -- function Panel.ModelPanel:LayoutEntity()
        -- Here you can add logic for animation or other actions with the model.
    -- end

    -- Sets the model to be displayed.
    function Panel.ModelPanel:SetModel(sModel)
        if _IsValid(self.Entity) then
            self.Entity:Remove()
            self.Entity = nil
        end

        if (not ClientsideModel) then
            return
        end
        self.Entity = ClientsideModel(sModel, RENDERGROUP_OTHER)

        if (not _IsValid(self.Entity)) then
            return
        end
        self.Entity:SetNoDraw(true)
        self.Entity:SetIK(false)

        -- Set the animation for the model.
        local iSeq = self.Entity:LookupSequence('walk_all')
        if (iSeq <= 0) then
            iSeq = self.Entity:LookupSequence('WalkUnarmed_all')
        end

        if (iSeq <= 0) then
            iSeq = self.Entity:LookupSequence('walk_all_moderate')
        end

        if (iSeq > 0) then
            self.Entity:ResetSequence(iSeq)
        end
    end

    -- Adjusting the model to fit the dimensions of the model.
    function Panel.ModelPanel:CoagulationModel(model)
        self:SetModel(model)

        if (not _IsValid(self.Entity)) then
            return
        end

        local SN, SX = self.Entity:GetRenderBounds()
        local Size = 0

        Size = _max(Size, _abs(SN.x) + _abs(SX.x))
        Size = _max(Size, _abs(SN.y) + _abs(SX.y))
        Size = _max(Size, _abs(SN.z) + _abs(SX.z))

        self:SetFOV(45)
        self:SetCamPos(_Vector(Size, Size, Size))
        self:SetLookAt((SN + SX) * 0.5)
        self:ArrowCursor()
    end

    -- Sets the NPC model and adjusts the camera.
    function Panel.ModelPanel:SetModelNPC(model)
        self:SetModel(model or 'models/breen.mdl')
        self:SetCamPos(self:GetCamPos() + _Vector(40, 0, 0))
        self:SetColor(_Color(255, 255, 255))

        if _IsValid(self.Entity) then
            local pos = self.Entity:GetBonePosition(self.Entity:LookupBone('ValveBiped.Bip01_Head1') or 1) or _Vector(0, 0, 0)
            pos:Add(_Vector(0, 0, 2)) -- Sliding up a little bit
            self:SetLookAt(pos)
            self:SetCamPos(pos - _Vector(-20, 0, 0)) -- Slide the camera in front of your eyes
            self.Entity:SetEyeTarget(pos - _Vector(-12, 0, 0))
        end
        self:ArrowCursor()
    end

    return Panel
end

-- Copies text to the clipboard and displays a notification on the screen.
function DBase:ClipboardText(copyText)
    copyText = copyText or ''
    local text = self:L('#copied.clipboard')
    local pos_x, pos_y = _MouseX(), _MouseY()
    local text_x, text_y = DanLib.Utils:GetTextSize(text, 'danlib_font_20')

    SetClipboardText(copyText)

    local CLIP_BOARD_TEXT = DCustomUtils()
    CLIP_BOARD_TEXT:SetDrawOnTop(true)
    CLIP_BOARD_TEXT:ApplyAttenuation(0.2)
    CLIP_BOARD_TEXT:SetSize(text_x + 1, text_y + 1)
    CLIP_BOARD_TEXT:SetPos(pos_x - CLIP_BOARD_TEXT:GetWide() / 2, pos_y)
    CLIP_BOARD_TEXT:MoveTo(pos_x - CLIP_BOARD_TEXT:GetWide() / 2, -DanLib.ScrH, 4)

    CLIP_BOARD_TEXT:ApplyEvent(nil, function(sl, w, h)
        _SimpleText(text, 'danlib_font_20', (w / 2) + 1, (h / 2) + 1, _Color(34, 40, 49), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        _SimpleText(text, 'danlib_font_20', w / 2, h / 2, self:Theme('text'), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end)

    -- _PlaySound('ddi/error.mp3')
    self:PlaySound('error')

    -- Deleting the panel in 0.4 seconds
    DTimer:Simple(0.4, function()
       if _IsValid(CLIP_BOARD_TEXT) then
            CLIP_BOARD_TEXT:AlphaTo(0, 0.4, 0, function()
                CLIP_BOARD_TEXT:Remove()
            end)
        end 
    end)
end
