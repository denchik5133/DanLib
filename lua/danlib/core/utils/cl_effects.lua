/***
 *   @addon         DanLib
 *   @component     UI Effects
 *   @license       MIT License
 *   @version       2.2.0
 *   @release_date  10/04/2023
 *   @author        denchik, CastleKeeper
 *
 *   @contact       
 *                  Discord: denchik_gm
 *                  Steam: https://steamcommunity.com/profiles/76561199493672657/
 *                  GitHub: https://github.com/denchik5133
 *                
 *   @description   This file is designed to enrich the user interface with engaging visual effects,
 *                  providing a more immersive experience for players.
 *
 *   @functions
 *                  - CreateUISnowPanel: Generates a configurable falling-snow panel.
 *                  - CreateUILinePanel: Generates a configurable panel with particles connected by lines.
 *                  - CreateUIFirefliesPanel: Generates a configurable panel with softly glowing fireflies.
 *                  - CreateSnowPanel / CreateLinePanel: Backward-compatible factory aliases.
 *
 *   @example
 *                  -- To create a snow effect on a panel
 *                  local snowPanel = DanLib.Func.CreateUISnowPanel(parentPanel, { speed = 2 })
 *                  -- To customize snow particle behavior
 *                  snowPanel.Speed = 2 -- Adjusts the speed of falling snow
 */



local DBase = DanLib.Func
local DUtils = DanLib.Utils
local DCustomUtils = DanLib.CustomUtils.Create

local _random = math.random
local _Rand = math.Rand
local _sqrt = math.sqrt
local _remove = table.remove
local _type = type
local _floor = math.floor
local _min = math.min
local _max = math.max
local _sin = math.sin
local _cos = math.cos
local _unpack = unpack
local _IsMouseDown = input.IsMouseDown
local _RealFrameTime = RealFrameTime
local _Color = Color
local _SetMaterial = surface.SetMaterial
local _SetDrawColor = surface.SetDrawColor
local _DrawTexturedRect = surface.DrawTexturedRect

local circleMaterial = 'n7dRpXB' -- 16x16  https://www.flaticon.com/free-icon/snowflakes_3887247?term=snowflake&page=1&position=25&origin=search&related_id=3887247
local whiteColor = _Color(255, 255, 255, 255)
local fireflyGlowMaterial = Material('sprites/light_glow02_add')

local DEFAULT_MAX_PARTICLES = 60
local DEFAULT_MIN_PARTICLES = 10
local MAX_PARTICLE_LIMIT = 120
local DEFAULT_MAX_DISTANCE = 100
local EMPTY_OPTIONS = { }

local function _normalizeOptions(options)
    return _type(options) == 'table' and options or EMPTY_OPTIONS
end

local function _getNumberOption(options, key, default)
    local value = options[key]
    return _type(value) == 'number' and value or default
end

local function _getParticleBounds(options, defaultMax, defaultMin, particleLimit)
    defaultMax = defaultMax or DEFAULT_MAX_PARTICLES
    defaultMin = defaultMin or DEFAULT_MIN_PARTICLES
    particleLimit = particleLimit or MAX_PARTICLE_LIMIT

    local maxParticles = _floor(_getNumberOption(options, 'maxParticles', defaultMax))
    maxParticles = _min(_max(maxParticles, 0), particleLimit)

    local minParticles = _floor(_getNumberOption(options, 'minParticles', _min(defaultMin, maxParticles)))
    minParticles = _min(_max(minParticles, 0), maxParticles)

    return minParticles, maxParticles
end

local function _applyLayoutOptions(panel, options)
    local dock = options.dock
    if (_type(dock) == 'table') then
        if (dock[1]) then
            panel:Pin(dock[1], dock[2] or 0)
        end
    elseif (dock ~= nil) then
        panel:Pin(dock)
    end

    local dockIndent = options.dock_indent
    if (_type(dockIndent) == 'table') then
        panel:PinMargin(dockIndent[1] or FILL, dockIndent[2] or 0, dockIndent[3] or 0, dockIndent[4] or 0, dockIndent[5] or 0)
    end

    if (_type(options.pos) == 'table') then
        panel:SetPos(_unpack(options.pos))
    end

    if (_type(options.size) == 'table') then
        panel:SetSize(_unpack(options.size))
    end

    if (_type(options.wide) == 'number') then
        panel:SetWide(options.wide)
    end

    if (_type(options.tall) == 'number') then
        panel:SetTall(options.tall)
    end
end


-- Creates a falling-snow panel.
-- @param parent (Panel): Parent VGUI panel.
-- @param options (table): speed, maxParticles, minParticles, maxDistance,
--                         cursorInteraction, fpsAdaptive, and layout options.
-- @return Panel: DanLib snow effect panel.
-- Function for creating a snow panel
function DBase.CreateUISnowPanel(parent, options)
    options = _normalizeOptions(options)
    local panel = DCustomUtils(parent)
    panel:SetSize(parent:GetWide(), parent:GetTall())
    local drawIcon = DUtils.DrawIcon
    local drawLine = DUtils.DrawLine

    panel.Speed = _getNumberOption(options, 'speed', 1)
    local cursorInteraction = options.cursorInteraction ~= false
    local fpsAdaptive = options.fpsAdaptive ~= false
    local minParticles, maxParticles = _getParticleBounds(options)
    local particles = { }
    local particleConfig = {
        startSpeed = 0.05,
        size = {
            min = 3,
            max = 8
        },
        gravity = {
            min = 12,
            max = 30
        },
        acceleration = {
            min = -0.3,
            max = 0.3
        },
        inDecay = 0.01,
        inertiaDecay = 1
    }
    local maxDistance = _max(_getNumberOption(options, 'maxDistance', DEFAULT_MAX_DISTANCE), 1)
    local maxDistanceSquared = maxDistance * maxDistance
    local cursorDistanceScale = 1 / (maxDistance * 10)
    local lineColor = _Color(255, 255, 255, 0)

    local function generateParticle()
        local randCol = _random(0, 45)
        return {
            gravity = _random(particleConfig.gravity.min, particleConfig.gravity.max),
            acceleration = _random(particleConfig.acceleration.min, particleConfig.acceleration.max),
            size = _random(particleConfig.size.min, particleConfig.size.max),
            color = _Color(255 - randCol, 255 - randCol, 255, 255 - _random(0, 200)),
            x = _random(panel:GetWide()),
            y = _random(panel:GetTall()),
            xT = 0,
            yT = 0
        }
    end

    -- Particle initialisation
    for i = 1, maxParticles do
        particles[i] = generateParticle()
    end

    panel:ApplyEvent(nil, function(self, w, h)
        local suspension = _RealFrameTime() * 100
        local particleCount = #particles

        -- Remove or add particles depending on FPS
        if fpsAdaptive then
            if (suspension > 1.6 and particleCount > minParticles) then
                _remove(particles)
                particleCount = particleCount - 1
            elseif (suspension < 0.6 and particleCount < maxParticles) then
                particleCount = particleCount + 1
                particles[particleCount] = generateParticle()
            end
        end

        local movementScale = self.Speed * suspension
        local cursorX, cursorY
        local cursorModifier
        if cursorInteraction then
            cursorX, cursorY = self:CursorPos()
            cursorModifier = particleConfig.inertiaDecay * suspension
            if _IsMouseDown(MOUSE_LEFT) then
                cursorModifier = -cursorModifier
            end
        end

        -- Update and draw particles
        for i = 1, particleCount do
            local particle = particles[i]
            drawIcon(DUtils, particle.x, particle.y, particle.size, particle.size, circleMaterial, particle.color)

            -- Update particle positions
            particle.x = particle.x + particle.acceleration * movementScale
            particle.y = particle.y + particleConfig.startSpeed * particle.gravity * movementScale

            -- Handling out of bounds
            if (particle.x < 0) then 
                particle.x = w
            elseif (particle.x > w) then 
                particle.x = 0 
            end

            if (particle.y < 0) then 
                particle.y = h - 3
                particle.x = _random(10, w - 10)
            elseif (particle.y > h) then 
                particle.y = 3
                particle.x = _random(10, w - 10) 
            end

            -- Controlling particles with the cursor
            if cursorInteraction then
                local cursorDX = particle.x - cursorX
                local cursorDY = particle.y - cursorY
                local distanceSquared = cursorDX * cursorDX + cursorDY * cursorDY

                if (distanceSquared < maxDistanceSquared) then
                    local distance = _sqrt(distanceSquared)

                    -- Renewing the inertia of particles
                    particle.xT = particle.xT + cursorDX * cursorDistanceScale * cursorModifier
                    particle.yT = particle.yT + cursorDY * cursorDistanceScale * cursorModifier

                    lineColor.a = 110 - distance
                    drawLine(DUtils, cursorX, cursorY, particle.x + particle.size * 0.5, particle.y + particle.size * 0.5, lineColor)
                end

                -- Update particle positions depending on their inertia
                particle.x = particle.x + particle.xT
                particle.y = particle.y + particle.yT

                -- Reduce particle inertia
                particle.xT = particle.xT + (particle.xT > 0 and -particleConfig.inDecay * suspension or particleConfig.inDecay * suspension)
                particle.yT = particle.yT + (particle.yT > 0 and -particleConfig.inDecay * suspension or particleConfig.inDecay * suspension)
            end
        end
    end)

    _applyLayoutOptions(panel, options)
    return panel
end

DBase.CreateSnowPanel = DBase.CreateUISnowPanel


-- Creates a connected-particle panel.
-- @param parent (Panel): Parent VGUI panel.
-- @param options (table): speed, maxParticles, minParticles, maxDistance,
--                         cursorInteraction, fpsAdaptive, and layout options.
-- @return Panel: DanLib connected-particle effect panel.
-- Function for creating a panel with lines
function DBase.CreateUILinePanel(parent, options)
    options = _normalizeOptions(options)
    local panel = DCustomUtils(parent)
    panel:SetSize(parent:GetWide(), parent:GetTall())
    local drawRect = DUtils.DrawRect
    local drawLine = DUtils.DrawLine

    panel.Speed = _getNumberOption(options, 'speed', 1)
    local cursorInteraction = options.cursorInteraction ~= false
    local fpsAdaptive = options.fpsAdaptive ~= false
    local minParticles, maxParticles = _getParticleBounds(options)
    local particles = { }
    local particleConfig = {
        startSpeed = 0.05,
        gravity = {
            min = -10,
            max = 10
        },
        acceleration = {
            min = -0.3,
            max = 0.3
        },
        inDecay = 0.04,
        inertiaDecay = 3
    }
    local maxDistance = _max(_getNumberOption(options, 'maxDistance', DEFAULT_MAX_DISTANCE), 1)
    local maxDistanceSquared = maxDistance * maxDistance
    local cursorDistanceScale = 1 / (maxDistance * 10)
    local lineColor = _Color(255, 255, 255, 0)

    local function generateParticle(x, y)
        return {
            gravity = _random(particleConfig.gravity.min, particleConfig.gravity.max),
            acceleration = _random(particleConfig.acceleration.min, particleConfig.acceleration.max),
            size = 3,
            color = whiteColor,
            x = x or _random(panel:GetWide()),
            y = y or _random(panel:GetTall()),
            xT = 0,
            yT = 0
        }
    end

    -- Particle initialisation
    for i = 1, maxParticles do
        particles[i] = generateParticle()
    end

    panel:ApplyEvent(nil, function(self, w, h)
        local suspension = _RealFrameTime() * 100
        local particleCount = #particles

        -- Remove or add particles depending on FPS
        if fpsAdaptive then
            if (suspension > 1.4 and particleCount > minParticles) then
                _remove(particles)
                particleCount = particleCount - 1
            elseif (suspension < 0.7 and particleCount < maxParticles) then
                local x = _random(self:GetWide())
                local y = _random(1, 2) == 1 and 3 or self:GetTall() - 3
                particleCount = particleCount + 1
                particles[particleCount] = generateParticle(x, y)
            end
        end

        local movementScale = self.Speed * suspension
        local cursorX, cursorY
        local cursorModifier
        if cursorInteraction then
            cursorX, cursorY = self:CursorPos()
            cursorModifier = particleConfig.inertiaDecay * suspension
            if _IsMouseDown(MOUSE_LEFT) then
                cursorModifier = -cursorModifier
            end
        end

        -- Update and draw particles
        for id = 1, particleCount do
            local particle = particles[id]
            drawRect(DUtils, particle.x, particle.y, particle.size, particle.size, particle.color)

            -- Update particle positions
            particle.x = particle.x + particle.acceleration * movementScale
            particle.y = particle.y + particleConfig.startSpeed * particle.gravity * movementScale

            -- Handling out of bounds
            if (particle.x < 0) then
                particle.x = w - 3
                particle.y = _random(10, h - 10)
            elseif (particle.x > w) then
                particle.x = 3
                particle.y = _random(10, h - 10)
            end

            if (particle.y < 0) then
                particle.y = h - 3
                particle.x = _random(10, w - 10)
            elseif (particle.y > h) then
                particle.y = 3
                particle.x = _random(10, w - 10)
            end

            -- Draw each particle pair once; the adjusted alpha preserves the former double-draw strength.
            for k = 1, id - 1 do
                local otherParticle = particles[k]
                local dx = otherParticle.x - particle.x
                local dy = otherParticle.y - particle.y
                local distanceSquared = dx * dx + dy * dy

                if (distanceSquared < maxDistanceSquared) then
                    local distance = _sqrt(distanceSquared)
                    local alpha = 110 - distance
                    lineColor.a = alpha * (2 - alpha / 255)
                    drawLine(DUtils, particle.x + particle.size * 0.5, particle.y + particle.size * 0.5, otherParticle.x + otherParticle.size * 0.5, otherParticle.y + otherParticle.size * 0.5, lineColor)
                end
            end

            -- Controlling particles with the cursor
            if cursorInteraction then
                local cursorDX = particle.x - cursorX
                local cursorDY = particle.y - cursorY
                local cursorDistanceSquared = cursorDX * cursorDX + cursorDY * cursorDY

                if (cursorDistanceSquared < maxDistanceSquared) then
                    local cursorDistance = _sqrt(cursorDistanceSquared)

                    particle.xT = particle.xT + cursorDX * cursorDistanceScale * cursorModifier
                    particle.yT = particle.yT + cursorDY * cursorDistanceScale * cursorModifier

                    lineColor.a = 110 - cursorDistance
                    drawLine(DUtils, cursorX, cursorY, particle.x + particle.size * 0.5, particle.y + particle.size * 0.5, lineColor)
                end

                -- Update the positions of the particles depending on their inertia
                particle.x = particle.x + particle.xT
                particle.y = particle.y + particle.yT

                if (particle.xT > 0) then
                    particle.xT = particle.xT - particleConfig.inDecay * suspension
                elseif (particle.xT < 0) then
                    particle.xT = particle.xT + particleConfig.inDecay * suspension
                end

                if (particle.yT > 0) then
                    particle.yT = particle.yT - particleConfig.inDecay * suspension
                elseif (particle.yT < 0) then
                    particle.yT = particle.yT + particleConfig.inDecay * suspension
                end
            end
        end
    end)

    _applyLayoutOptions(panel, options)
    return panel
end

DBase.CreateLinePanel = DBase.CreateUILinePanel
