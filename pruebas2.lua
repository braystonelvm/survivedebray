-- ==============================================================================
-- PILOTO AÉREO PARABÓLICO V14.2 (SUBIR BORDE CERCANO 10S + RETORNO AL PUNTO INICIAL)
-- ==============================================================================

local Players = game:GetService("Players")
local CoreGui = game:GetService("CoreGui")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local VirtualInputManager = game:GetService("VirtualInputManager")
local lp = Players.LocalPlayer

-- Limpiar instancias previas si se re-ejecuta en plena partida
if _G.PilotV14_RenderConn then _G.PilotV14_RenderConn:Disconnect() end
if _G.PilotV14_HeartConn then _G.PilotV14_HeartConn:Disconnect() end
_G.PilotV14_Running = false
task.wait(0.05)
_G.PilotV14_Running = true

_G.PilotV14_RenderConn = RunService.RenderStepped:Connect(function()
    pcall(function()
        UserInputService.MouseIconEnabled = true
    end)
end)

local Config = {
    Active = false,
    Direction = "ESTE",         -- "NORTE", "SUR", "ESTE", "OESTE"
    Pattern = "Círculo",        -- "Círculo", "Cuadrado", "Zigzag", "Rombo", "I Invertida", "Solo Adelante"

    -- Visualización del cuadrado del edificio (Tile_120 en ApartmentBroken)
    ShowApartmentBoxDefault = true,

    -- Despegue Vertical y Alturas Controladas (Cero Filos + Cero Y=200)
    VerticalTakeoffStuds = 18,  -- Salta recto hacia arriba +18 studs en el sitio inicial antes de avanzar
    MinCruiseY = 115,           -- Por encima del techo máx de Spit (92.6)
    MaxCruiseY = 138,           -- Evita subir hasta Y=200 donde se pierde velocidad lateral contra misiles
    ForwardStuds = 34,          -- Studs hacia delante desde el ancla inicial
    PatternRadius = 35,         -- Radio / amplitud óptima para romper giro de misiles
    VerticalDipStuds = 2.0,
    FlySpeed = 30.0,            -- Velocidad crucero segura
    ReturnSpeed = 30.0,

    -- Física Parabólica
    JumpImpulseY = 53.0,        -- Fuerza Y
    JumpPulseInterval = 0.40,   -- Intervalo entre pulsos

    -- Escudo Anti-Pisada de otros techos
    AvoidOtherRoofs = true,
    FloorClearanceStuds = 8.5,
    WallDetectStuds = 10.0,

    -- Modos Anti-Rubberband
    AntiRubberMode = "WaitRubber", -- "WaitRubber" o "ReturnAndStep"
    MaxAirTimeBeforeReturn = 4.8,
    TouchRoofHoldTime = 1.2,
    RubberbandDetectDist = 12,
    PostRubberWaitTime = 0.35,

    -- Subida manual al borde más cercano (límite 10s automático)
    ClimbToRoofTimeout = 10.0,

    -- Radar Forense (Missile, Spit, BlightSpit, Boulder, AcidPool, StalkerSlash)
    AutoDodgeObjects = true,
    BossExtraHeight = 8,
    RadarHorizRadius = 32,
    RadarDownDepth = 60,
    DodgeTriggerDist = 30,
    DodgeBurstSpeed = 58,
    DodgeSideStuds = 18,
    DodgeUpStuds = 10,
    DodgeHoldSeconds = 1.3,

    -- Poder 5 ("Anulación del Sistema") vinculado al Reloj de Noche Larga
    AutoWeaponCycle = true,
    Weapon2Mode = "NightOnly",       -- "NightOnly" (solo de noche con Poder 5) o "Always" (todo el tiempo con Poder 5)
    Power5Mode = "EternalNightStop", -- "EternalNightStop" o "TimerFixed"
    TimeCheckInterval = 1.0,
    TimeStopDelay = 15,
    Power5Interval = 120,
    Power5CastWait = 0.18,
    EquipSlot2Default = true
}

local State = {
    AnchorOrigin = nil,         -- Punto inicial FIJO en el techo (siempre vuelve aquí tras rubber)
    StartOrigin = nil,
    RoofPart = nil,
    ClimbRoofTarget = nil,      -- Borde superior de la caja Tile_120 más cercana
    ClimbStartTime = 0,         -- Marca de tiempo para auto-stop de 10 segundos
    Waypoints = {},
    CurrentWpIndex = 1,
    LastRealPos = nil,
    Phase = "Idle",             -- "ReturningToStart", "ClimbingInPlace", "Advancing", "Pattern", "ReturningToRoof", "SteppingOnRoof", "RubberCooldown", "ClimbToRoof_Up", "ClimbToRoof_Move", "ClimbToRoof_Land"
    AirStartTime = 0,
    LastJumpPulse = 0,
    GroundedConfirmedSince = nil,
    RubberWaitUntil = 0,
    RubberbandCount = 0,
    StatusText = "En espera (Detenido)",

    -- Escudo Techos / Paredes
    RoofAvoidJumpNeeded = false,
    WallSideDodge = Vector3.zero,

    -- Jefes Cyborg / Experiment / Tyrant bajo demanda
    HasBossActive = false,
    ActiveBossLabel = "Ninguno",

    -- Radar
    DodgeOffset = Vector3.zero,
    DodgeUntil = 0,
    IsBurstDodging = false,
    MissileJinkSign = 1,
    LastThreatName = "Ninguno",
    DetectedBelowCount = 0,

    -- Reloj Noche Larga & Poder 5
    DetectedHudTime = "Buscando...",
    Power5StatusText = "Esperando reloj detenido"
}

local DIRECTION_VECTORS = {
    NORTE = Vector3.new(0, 0, -1),
    SUR   = Vector3.new(0, 0, 1),
    ESTE  = Vector3.new(1, 0, 0),
    OESTE = Vector3.new(-1, 0, 0)
}

-- Referencia adelantada para sincronizar el botón Subir/Stop
local updateClimbButtonVisual = nil

-- ==============================================================================
-- 1. VISUALIZADOR Y LOCALIZADOR DEL BORDE MÁS CERCANO DE TILE_120
-- ==============================================================================

local function findNearestApartmentRoofEdge(fromPos)
    local tilesFolder = workspace:FindFirstChild("Map") and workspace.Map:FindFirstChild("Tiles")
    if not tilesFolder then return nil end

    local bestTarget = nil
    local minHorizDist = math.huge

    for _, desc in ipairs(tilesFolder:GetDescendants()) do
        if desc:IsA("BasePart") then
            local isBuildingBox = (desc.Name == "Tile_120")
                and (desc.Parent and desc.Parent.Name == "Collision")
                and (desc.Parent.Parent and desc.Parent.Parent.Name == "ApartmentBroken")
                and (desc.Size.X >= 50 and desc.Size.Z >= 50)

            if isBuildingBox then
                local cf = desc.CFrame
                local halfX = desc.Size.X * 0.5
                local halfZ = desc.Size.Z * 0.5
                local topLocalY = desc.Size.Y * 0.5

                -- Convertir tu posición al espacio local de esta caja Tile_120
                local rel = cf:PointToObjectSpace(fromPos)

                -- Punto más cercano en el perímetro de la caja
                local clampedX = math.clamp(rel.X, -halfX, halfX)
                local clampedZ = math.clamp(rel.Z, -halfZ, halfZ)

                -- Si ya estuvieras dentro en XZ, proyectar al borde más cercano
                if math.abs(rel.X) < halfX and math.abs(rel.Z) < halfZ then
                    local distX = halfX - math.abs(rel.X)
                    local distZ = halfZ - math.abs(rel.Z)
                    if distX < distZ then
                        clampedX = (rel.X >= 0) and halfX or -halfX
                    else
                        clampedZ = (rel.Z >= 0) and halfZ or -halfZ
                    end
                end

                -- Meter 5 studs hacia adentro del borde para asegurar pisada firme sobre el techo
                local insetX = clampedX - (math.sign(clampedX) * math.min(5.0, halfX * 0.2))
                local insetZ = clampedZ - (math.sign(clampedZ) * math.min(5.0, halfZ * 0.2))

                local worldEdgePos = cf:PointToWorldSpace(Vector3.new(insetX, topLocalY + 3.0, insetZ))
                local horizDist = (Vector3.new(worldEdgePos.X, 0, worldEdgePos.Z) - Vector3.new(fromPos.X, 0, fromPos.Z)).Magnitude

                if horizDist < minHorizDist then
                    minHorizDist = horizDist
                    bestTarget = worldEdgePos
                    State.RoofPart = desc
                end
            end
        end
    end

    return bestTarget
end

local function setApartmentBoxesVisible(show)
    local tilesFolder = workspace:FindFirstChild("Map") and workspace.Map:FindFirstChild("Tiles")
    if not tilesFolder then return 0 end

    local count = 0
    for _, desc in ipairs(tilesFolder:GetDescendants()) do
        if desc:IsA("BasePart") then
            local isBuildingBox = (desc.Name == "Tile_120")
                and (desc.Parent and desc.Parent.Name == "Collision")
                and (desc.Parent.Parent and desc.Parent.Parent.Name == "ApartmentBroken")
                and (desc.Size.X >= 50 and desc.Size.Z >= 50)

            if isBuildingBox then
                State.RoofPart = desc

                if show then
                    desc.Transparency = 0.65
                    desc.Color = Color3.fromRGB(0, 235, 255)
                    desc.Material = Enum.Material.ForceField

                    if not desc:FindFirstChild("CollisionBoxOutline") then
                        local box = Instance.new("SelectionBox")
                        box.Name = "CollisionBoxOutline"
                        box.Adornee = desc
                        box.Color3 = Color3.fromRGB(0, 255, 190)
                        box.LineThickness = 0.05
                        box.Parent = desc
                    end
                else
                    local oldBox = desc:FindFirstChild("CollisionBoxOutline")
                    if oldBox then oldBox:Destroy() end
                    desc.Transparency = 1
                    desc.Material = Enum.Material.Concrete
                end
                count = count + 1
            else
                local stray = desc:FindFirstChild("CollisionBoxOutline") or desc:FindFirstChild("InvisibleBoxView")
                if stray then
                    stray:Destroy()
                    desc.Transparency = 1
                end
            end
        end
    end
    return count
end

if Config.ShowApartmentBoxDefault then
    task.spawn(function()
        task.wait(0.3)
        setApartmentBoxesVisible(true)
    end)
end

-- ==============================================================================
-- 2. FILTROS OPTIMIZADOS + RADAR QUIRÚRGICO DE PROYECTILES
-- ==============================================================================

local envRayParams = RaycastParams.new()
envRayParams.FilterType = Enum.RaycastFilterType.Exclude
envRayParams.IgnoreWater = true

local function refreshStaticFilter()
    local ignore = {}
    if lp.Character then table.insert(ignore, lp.Character) end
    local charsFolder = workspace:FindFirstChild("Characters")
    if charsFolder then table.insert(ignore, charsFolder) end
    local holstered = workspace:FindFirstChild("HolsteredWeapons")
    if holstered then table.insert(ignore, holstered) end
    envRayParams.FilterDescendantsInstances = ignore
end

local overlapParams = OverlapParams.new()
overlapParams.FilterType = Enum.RaycastFilterType.Exclude

local function refreshOverlapFilter()
    local ignore = {}
    if lp.Character then table.insert(ignore, lp.Character) end
    local charsFolder = workspace:FindFirstChild("Characters")
    if charsFolder then table.insert(ignore, charsFolder) end
    local mapFolder = workspace:FindFirstChild("Map")
    if mapFolder then table.insert(ignore, mapFolder) end
    local droppedFolder = workspace:FindFirstChild("DroppedItems")
    if droppedFolder then table.insert(ignore, droppedFolder) end
    local holstered = workspace:FindFirstChild("HolsteredWeapons")
    if holstered then table.insert(ignore, holstered) end
    local rainFolder = workspace:FindFirstChild("RainEffect")
    if rainFolder then table.insert(ignore, rainFolder) end
    if State.RoofPart then table.insert(ignore, State.RoofPart) end
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr.Character then table.insert(ignore, plr.Character) end
    end
    overlapParams.FilterDescendantsInstances = ignore
end

local function classifyCapturedHazard(part)
    if not part or not part:IsA("BasePart") then return nil end
    if lp.Character and part:IsDescendantOf(lp.Character) then return nil end

    local pName = part.Name
    local parentName = part.Parent and part.Parent.Name or ""
    if parentName:find("HolsteredWeapons", 1, true) or pName:find("_Back", 1, true) or parentName:find("RainEffect", 1, true) then
        return nil
    end

    if pName == "Missile" or parentName == "Missile" then
        return "Missile"
    elseif pName == "Spit" or parentName == "Spit" or pName == "BlightSpit" or parentName == "BlightSpit" then
        return "Spit"
    elseif pName == "Boulder" or parentName == "Boulder" then
        return "Boulder"
    elseif pName == "AcidPool" or parentName == "AcidPool" then
        return "AcidPool"
    elseif pName == "StalkerSlash" or parentName == "StalkerSlash" then
        return "StalkerSlash"
    end

    return nil
end

local trackedBossModels = {}
local function refreshBossFlag()
    local foundCyborg, foundExp, foundTyrant = false, false, false
    for m, kind in pairs(trackedBossModels) do
        local hum = m and m.Parent and m:FindFirstChildOfClass("Humanoid")
        if hum and hum.Health > 0 and m:GetAttribute("Dead") ~= true then
            if kind == "Cyborg" then foundCyborg = true end
            if kind == "Experiment" then foundExp = true end
            if kind == "Tyrant" then foundTyrant = true end
        else
            trackedBossModels[m] = nil
        end
    end
    State.HasBossActive = (foundCyborg or foundExp or foundTyrant)
    local names = {}
    if foundCyborg then table.insert(names, "Cyborg") end
    if foundExp then table.insert(names, "Experiment") end
    if foundTyrant then table.insert(names, "Tyrant") end
    State.ActiveBossLabel = (#names > 0) and table.concat(names, "+") or "Ninguno"
end

task.spawn(function()
    local cFolder = workspace:FindFirstChild("Characters") or workspace
    local function checkModel(m)
        if m and m:IsA("Model") then
            local low = m.Name:lower()
            if low:find("cyborg", 1, true) then
                trackedBossModels[m] = "Cyborg"
                refreshBossFlag()
            elseif low:find("experiment", 1, true) then
                trackedBossModels[m] = "Experiment"
                refreshBossFlag()
            elseif low:find("tyrant", 1, true) then
                trackedBossModels[m] = "Tyrant"
                refreshBossFlag()
            end
        end
    end
    for _, ch in ipairs(cFolder:GetChildren()) do checkModel(ch) end
    cFolder.ChildAdded:Connect(checkModel)
    cFolder.ChildRemoved:Connect(function(ch)
        if trackedBossModels[ch] then
            trackedBossModels[ch] = nil
            refreshBossFlag()
        end
    end)
end)

task.spawn(function()
    local filterTick = 0
    local jinkTick = 0
    local prevPositions = setmetatable({}, {__mode = "k"})

    while _G.PilotV14_Running do
        task.wait(0.10)
        if not Config.Active or State.Phase:find("ClimbToRoof", 1, true) then
            State.DodgeOffset = Vector3.zero
            State.IsBurstDodging = false
            State.RoofAvoidJumpNeeded = false
            State.WallSideDodge = Vector3.zero
            State.DetectedBelowCount = 0
            continue
        end

        local char = lp.Character
        local root = char and char:FindFirstChild("HumanoidRootPart")
        if not root then continue end

        local now = tick()
        if (now - filterTick) >= 2.0 then
            filterTick = now
            refreshStaticFilter()
            refreshOverlapFilter()
            refreshBossFlag()
        end

        local myPos = root.Position

        -- A. Escudo anti-pisada de techos vecinos
        if Config.AvoidOtherRoofs and (State.Phase == "Advancing" or State.Phase == "Pattern") then
            local floorHit = workspace:Raycast(myPos, Vector3.new(0, -Config.FloorClearanceStuds, 0), envRayParams)
            State.RoofAvoidJumpNeeded = (floorHit ~= nil)

            local velH = Vector3.new(root.AssemblyLinearVelocity.X, 0, root.AssemblyLinearVelocity.Z)
            if velH.Magnitude > 2.0 then
                local fwdU = velH.Unit
                local wallHit = workspace:Raycast(myPos, fwdU * Config.WallDetectStuds, envRayParams)
                if wallHit then
                    State.RoofAvoidJumpNeeded = true
                    State.WallSideDodge = Vector3.new(-fwdU.Z, 0, fwdU.X) * 14
                else
                    State.WallSideDodge = Vector3.zero
                end
            else
                State.WallSideDodge = Vector3.zero
            end
        else
            State.RoofAvoidJumpNeeded = false
            State.WallSideDodge = Vector3.zero
        end

        -- B. Radar Forense de Proyectiles CFrame
        if Config.AutoDodgeObjects then
            local maxHoriz = math.max(Config.RadarHorizRadius, Config.DodgeTriggerDist)
            local downDepth = Config.RadarDownDepth
            local boxSize = Vector3.new(maxHoriz * 2, downDepth + 22, maxHoriz * 2)
            local boxCenter = myPos - Vector3.new(0, (downDepth - 22) * 0.5, 0)
            local partsInBox = workspace:GetPartBoundsInBox(CFrame.new(boxCenter), boxSize, overlapParams)

            local closestThreatPos = nil
            local closestEstimatedVel = Vector3.zero
            local closestDist = math.huge
            local closestType = nil
            local belowAlerts = 0

            for _, part in ipairs(partsInBox) do
                local hazardType = classifyCapturedHazard(part)
                if hazardType then
                    local pPos = part.Position
                    local prevP = prevPositions[part]
                    prevPositions[part] = pPos

                    local estVel = prevP and ((pPos - prevP) / 0.10) or part.AssemblyLinearVelocity
                    local dist = (pPos - myPos).Magnitude

                    if pPos.Y < myPos.Y and (myPos.Y - pPos.Y) <= downDepth then
                        belowAlerts = belowAlerts + 1
                    end

                    local effectiveDist = (hazardType == "Missile") and (dist * 0.8) or dist
                    if dist <= Config.DodgeTriggerDist and effectiveDist < closestDist then
                        closestDist = effectiveDist
                        closestThreatPos = pPos
                        closestEstimatedVel = estVel
                        closestType = hazardType
                    end
                end
            end

            State.DetectedBelowCount = belowAlerts

            if closestThreatPos and closestType then
                local awayVec = Vector3.new(myPos.X - closestThreatPos.X, 0, myPos.Z - closestThreatPos.Z)
                local sideDir

                if closestEstimatedVel.Magnitude > 2.0 then
                    local velHoriz = Vector3.new(closestEstimatedVel.X, 0, closestEstimatedVel.Z)
                    if velHoriz.Magnitude > 0.2 then
                        local perp = Vector3.new(-velHoriz.Z, 0, velHoriz.X).Unit
                        if closestType == "Missile" then
                            if (now - jinkTick) >= 0.35 then
                                jinkTick = now
                                State.MissileJinkSign = -State.MissileJinkSign
                            end
                            sideDir = perp * State.MissileJinkSign
                        else
                            sideDir = (perp:Dot(awayVec) >= 0) and perp or -perp
                        end
                    end
                end

                if not sideDir then
                    sideDir = (awayVec.Magnitude > 0.2) and awayVec.Unit or Vector3.new(1, 0, 0)
                end

                local extraUp = (closestType == "Spit") and (Config.DodgeUpStuds + 6) or Config.DodgeUpStuds
                State.DodgeOffset = (sideDir * Config.DodgeSideStuds) + Vector3.new(0, extraUp, 0)
                State.DodgeUntil = now + Config.DodgeHoldSeconds
                State.IsBurstDodging = true
                State.LastThreatName = string.format("%s (%.0fm)", closestType, (closestThreatPos - myPos).Magnitude)
            elseif now >= State.DodgeUntil then
                State.DodgeOffset = Vector3.zero
                State.IsBurstDodging = false
            end
        else
            State.DodgeOffset = Vector3.zero
            State.IsBurstDodging = false
            State.DetectedBelowCount = 0
        end
    end
end)

-- ==============================================================================
-- 3. DETECCIÓN FÍSICA DE SUELO SÓLIDO
-- ==============================================================================

local function detectFloorBelow(root)
    refreshStaticFilter()
    local hit = workspace:Raycast(root.Position, Vector3.new(0, -25, 0), envRayParams)
    if hit and hit.Instance and hit.Instance:IsA("BasePart") and hit.Instance.CanCollide then
        State.RoofPart = hit.Instance
        return hit.Position
    end
    return nil
end

local function isActuallyStandingOnSolid(root, hum)
    if not root or not hum then return false end
    if hum.FloorMaterial ~= Enum.Material.Air then
        return true
    end

    local footHit = workspace:Raycast(root.Position, Vector3.new(0, -4.2, 0), envRayParams)
    if footHit and footHit.Instance and footHit.Instance:IsA("BasePart") and footHit.Instance.CanCollide then
        return true
    end

    return false
end

-- ==============================================================================
-- 4. GENERADOR DE COORDENADAS PRECALCULADAS DESDE EL ANCLA FIJA
-- ==============================================================================

local function buildPatternWaypoints(anchorPos)
    local fwd = DIRECTION_VECTORS[Config.Direction] or Vector3.new(1, 0, 0)
    local right = Vector3.new(-fwd.Z, 0, fwd.X)
    local baseY = math.max(anchorPos.Y + Config.VerticalTakeoffStuds, Config.MinCruiseY)
    local center = Vector3.new(anchorPos.X, baseY, anchorPos.Z) + (fwd * Config.ForwardStuds)
    local r = Config.PatternRadius
    local dip = Config.VerticalDipStuds
    local pts = {}

    if Config.Pattern == "Solo Adelante" then
        table.insert(pts, center + Vector3.new(0, -dip, 0))
        table.insert(pts, center)

    elseif Config.Pattern == "Círculo" then
        local segments = 12
        for i = 0, segments - 1 do
            local theta = (i / segments) * (math.pi * 2)
            local yOff = -math.abs(math.sin(theta)) * dip
            local p = center + (fwd * (math.cos(theta) * r)) + (right * (math.sin(theta) * r)) + Vector3.new(0, yOff, 0)
            table.insert(pts, p)
        end

    elseif Config.Pattern == "Cuadrado" then
        table.insert(pts, center + (fwd * r) + (right * r) + Vector3.new(0, -dip, 0))
        table.insert(pts, center + (fwd * r) - (right * r))
        table.insert(pts, center - (fwd * r) - (right * r) + Vector3.new(0, -dip, 0))
        table.insert(pts, center - (fwd * r) + (right * r))

    elseif Config.Pattern == "Zigzag" then
        local steps = 4
        for i = 0, steps do
            local t = (i / steps) * 2 - 1
            local side = ((i % 2 == 0) and 1 or -1) * r
            local yOff = ((i % 2 == 0) and -dip or 0)
            table.insert(pts, center + (fwd * (t * (r * 0.75))) + (right * side) + Vector3.new(0, yOff, 0))
        end
        for i = steps - 1, 1, -1 do
            local t = (i / steps) * 2 - 1
            local side = ((i % 2 == 0) and -1 or 1) * r
            table.insert(pts, center + (fwd * (t * (r * 0.75))) + (right * side))
        end

    elseif Config.Pattern == "Rombo" then
        table.insert(pts, center + (fwd * r) + Vector3.new(0, -dip, 0))
        table.insert(pts, center + (right * r))
        table.insert(pts, center - (fwd * r) + Vector3.new(0, -dip, 0))
        table.insert(pts, center - (right * r))

    elseif Config.Pattern == "I Invertida" then
        table.insert(pts, center)
        table.insert(pts, center + (right * r) + Vector3.new(0, -dip, 0))
        table.insert(pts, center)
        table.insert(pts, center - (right * r) + Vector3.new(0, -dip, 0))
    end

    State.Waypoints = pts
    State.CurrentWpIndex = 1
end

-- ==============================================================================
-- 5. CICLO ESTRICTO: ARMA 2 (SOLO DE NOCHE O TODO EL TIEMPO) + PODER 5
-- ==============================================================================

local function pressNumberKey(num)
    local kc = (num == 2 and Enum.KeyCode.Two) or (num == 5 and Enum.KeyCode.Five)
    if kc then
        pcall(function()
            VirtualInputManager:SendKeyEvent(true, kc, false, game)
            task.wait(0.05)
            VirtualInputManager:SendKeyEvent(false, kc, false, game)
        end)
    end
end

local function simulateMouseClick()
    pcall(function()
        VirtualInputManager:SendMouseButtonEvent(0, 0, 0, true, game, 1)
        task.wait(0.04)
        VirtualInputManager:SendMouseButtonEvent(0, 0, 0, false, game, 1)
    end)
end

local function findSystemOverrideTool()
    local char = lp.Character
    local bp = lp:FindFirstChild("Backpack")
    local pg = lp:FindFirstChild("PlayerGui")
    local bpg = pg and pg:FindFirstChild("BackpackGui")

    local slot5Frame = nil
    if bpg then
        local hotbar = bpg:FindFirstChild("Hotbar", true)
        local rootSearch = hotbar or bpg
        for _, child in ipairs(rootSearch:GetChildren()) do
            if child:IsA("GuiObject") and (child.Name == "5" or child.Name == "Slot5") then
                slot5Frame = child
                break
            end
        end
    end

    for _, container in ipairs({char, bp}) do
        if container then
            for _, item in ipairs(container:GetChildren()) do
                if item:IsA("Tool") then
                    local low = item.Name:lower()
                    if low:find("anulaci", 1, true) or low:find("sistema", 1, true) or low:find("override", 1, true) then
                        return item
                    end
                end
            end
        end
    end

    if slot5Frame then
        for _, desc in ipairs(slot5Frame:GetDescendants()) do
            if desc:IsA("ObjectValue") and desc.Value and desc.Value:IsA("Tool") then
                return desc.Value
            elseif desc:IsA("TextLabel") and desc.Text ~= "" and desc.Text ~= "5" and not desc.Text:match("^[%d:%.s]+$") then
                local tName = desc.Text
                if char and char:FindFirstChild(tName) then return char[tName] end
                if bp and bp:FindFirstChild(tName) then return bp[tName] end
            end
        end
    end

    local all = {}
    if char then for _, t in ipairs(char:GetChildren()) do if t:IsA("Tool") then table.insert(all, t) end end end
    if bp then for _, t in ipairs(bp:GetChildren()) do if t:IsA("Tool") then table.insert(all, t) end end end
    return all[5]
end

local function findSlot2Tool()
    local char = lp.Character
    local bp = lp:FindFirstChild("Backpack")
    local pg = lp:FindFirstChild("PlayerGui")
    local bpg = pg and pg:FindFirstChild("BackpackGui")

    if bpg then
        local hotbar = bpg:FindFirstChild("Hotbar", true)
        local rootSearch = hotbar or bpg
        for _, child in ipairs(rootSearch:GetChildren()) do
            if child:IsA("GuiObject") and (child.Name == "2" or child.Name == "Slot2") then
                for _, desc in ipairs(child:GetDescendants()) do
                    if desc:IsA("ObjectValue") and desc.Value and desc.Value:IsA("Tool") then
                        return desc.Value
                    elseif desc:IsA("TextLabel") and desc.Text ~= "" and desc.Text ~= "2" and not desc.Text:match("^[%d:%.s]+$") then
                        local tName = desc.Text
                        if char and char:FindFirstChild(tName) then return char[tName] end
                        if bp and bp:FindFirstChild(tName) then return bp[tName] end
                    end
                end
            end
        end
    end

    for _, container in ipairs({char, bp}) do
        if container and container:FindFirstChild("LMG") then
            return container.LMG
        end
    end

    local all = {}
    if char then for _, t in ipairs(char:GetChildren()) do if t:IsA("Tool") then table.insert(all, t) end end end
    if bp then for _, t in ipairs(bp:GetChildren()) do if t:IsA("Tool") then table.insert(all, t) end end end
    return all[2]
end

local function equipSlot2Only()
    local char = lp.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not char or not hum or hum.Health <= 0 then return end

    local tool2 = findSlot2Tool()
    if tool2 then
        if char:FindFirstChildOfClass("Tool") ~= tool2 then
            hum:EquipTool(tool2)
        end
    else
        pressNumberKey(2)
    end
end

local function unequipSlot2OnceIfEquipped()
    local char = lp.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not char or not hum then return end

    local equipped = char:FindFirstChildOfClass("Tool")
    local tool2 = findSlot2Tool()
    if equipped and (equipped == tool2 or equipped.Name:lower():find("lmg")) then
        pcall(function() hum:UnequipTools() end)
    end
end

local function activatePower5Only()
    local char = lp.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not char or not hum or hum.Health <= 0 then return end

    local tool5 = findSystemOverrideTool()
    if tool5 then
        hum:EquipTool(tool5)
        task.wait(0.08)
        pcall(function() tool5:Activate() end)
        simulateMouseClick()
        for _, desc in ipairs(tool5:GetDescendants()) do
            if desc:IsA("RemoteEvent") then
                pcall(function() desc:FireServer() end)
            elseif desc:IsA("RemoteFunction") then
                task.spawn(function() pcall(function() desc:InvokeServer() end) end)
            end
        end
        task.wait(Config.Power5CastWait)
    else
        pressNumberKey(5)
        task.wait(0.08)
        simulateMouseClick()
        task.wait(Config.Power5CastWait)
    end
end

local function getSurvivalTimeSecondsAndLabel()
    local attrSec = workspace:GetAttribute("EternalNightTime")
    local pg = lp:FindFirstChild("PlayerGui")
    local topUI = pg and pg:FindFirstChild("TopUI")
    local dayCounter = topUI and topUI:FindFirstChild("DayCounter")

    local displayStr = nil
    if dayCounter and dayCounter:IsA("TextLabel") and dayCounter.Text ~= "" then
        displayStr = dayCounter.Text:gsub("Survived:%s*", "")
    elseif type(attrSec) == "number" then
        local mins = math.floor(attrSec / 60)
        local secs = math.floor(attrSec % 60)
        displayStr = string.format("%02d:%02d", mins, secs)
    end

    if type(attrSec) == "number" then
        return attrSec, displayStr
    end

    if displayStr then
        local m, s = displayStr:match("(%d+):(%d+)")
        if m and s then
            return (tonumber(m) * 60) + tonumber(s), displayStr
        end
    end

    return nil, "N/A"
end

task.spawn(function()
    local lastSeconds = nil
    local didUnequipOnRunStart = false
    local lastFixedTimerTick = 0

    while _G.PilotV14_Running do
        task.wait(Config.TimeCheckInterval)
        local curSec, labelStr = getSurvivalTimeSecondsAndLabel()
        State.DetectedHudTime = labelStr

        if not Config.Active or not Config.AutoWeaponCycle or State.Phase:find("ClimbToRoof", 1, true) then
            lastSeconds = nil
            didUnequipOnRunStart = false
            continue
        end

        if Config.Power5Mode == "EternalNightStop" then
            if not curSec then
                State.Power5StatusText = "Buscando reloj Survived..."
                if Config.Weapon2Mode == "Always" then
                    equipSlot2Only()
                end
                continue
            end

            if lastSeconds then
                local isClockFrozen = (math.abs(curSec - lastSeconds) < 0.01)

                if isClockFrozen then
                    didUnequipOnRunStart = false

                    if Config.EquipSlot2Default then
                        equipSlot2Only()
                    end

                    local waitEnd = tick() + Config.TimeStopDelay
                    local abortedByClock = false
                    while tick() < waitEnd do
                        task.wait(0.25)
                        if not Config.Active or not Config.AutoWeaponCycle or Config.Power5Mode ~= "EternalNightStop" then
                            abortedByClock = true
                            break
                        end
                        if Config.EquipSlot2Default then
                            equipSlot2Only()
                        end
                        local nowSec = getSurvivalTimeSecondsAndLabel()
                        if nowSec and math.abs(nowSec - curSec) >= 0.01 then
                            abortedByClock = true
                            break
                        end
                        local rem = math.max(0, math.ceil(waitEnd - tick()))
                        State.Power5StatusText = string.format("Reloj quieto (%s): Poder 5 en %ds", labelStr, rem)
                    end

                    while not abortedByClock and Config.Active and Config.AutoWeaponCycle and Config.Power5Mode == "EternalNightStop" do
                        local checkBeforeCast = getSurvivalTimeSecondsAndLabel()
                        if not checkBeforeCast or math.abs(checkBeforeCast - curSec) >= 0.01 then
                            break
                        end

                        State.Power5StatusText = "⚡ Activando Poder 5..."
                        activatePower5Only()

                        local checkAfterCast = getSurvivalTimeSecondsAndLabel()
                        if checkAfterCast and math.abs(checkAfterCast - curSec) >= 0.01 then
                            if Config.Weapon2Mode == "NightOnly" then
                                unequipSlot2OnceIfEquipped()
                                didUnequipOnRunStart = true
                                State.Power5StatusText = "Reloj corriendo: Arma 2 liberada"
                            else
                                equipSlot2Only()
                                State.Power5StatusText = "Reloj corriendo: Arma 2 activa"
                            end
                            break
                        end

                        if Config.EquipSlot2Default then
                            equipSlot2Only()
                        end

                        local rechargeEnd = tick() + Config.Power5Interval
                        local clockStartedDuringCd = false
                        while tick() < rechargeEnd do
                            task.wait(0.5)
                            if not Config.Active or not Config.AutoWeaponCycle or Config.Power5Mode ~= "EternalNightStop" then
                                clockStartedDuringCd = true
                                break
                            end
                            local stillFrozen = getSurvivalTimeSecondsAndLabel()
                            if not stillFrozen or math.abs(stillFrozen - curSec) >= 0.01 then
                                clockStartedDuringCd = true
                                break
                            end
                            local remCd = math.max(0, math.ceil(rechargeEnd - tick()))
                            State.Power5StatusText = string.format("Noche (%s): Recarga 5to (%ds) -> Arma 2", labelStr, remCd)
                        end

                        if clockStartedDuringCd then
                            local nowClock = getSurvivalTimeSecondsAndLabel()
                            if nowClock and math.abs(nowClock - curSec) >= 0.01 then
                                if Config.Weapon2Mode == "NightOnly" then
                                    unequipSlot2OnceIfEquipped()
                                    didUnequipOnRunStart = true
                                    State.Power5StatusText = "Reloj corriendo: Arma 2 liberada"
                                else
                                    equipSlot2Only()
                                    State.Power5StatusText = "Reloj corriendo: Arma 2 activa"
                                end
                            end
                            break
                        end
                    end
                else
                    -- Reloj corriendo (Día / Post-Noche)
                    if Config.Weapon2Mode == "NightOnly" then
                        if not didUnequipOnRunStart then
                            unequipSlot2OnceIfEquipped()
                            didUnequipOnRunStart = true
                        end
                        State.Power5StatusText = string.format("Tiempo corriendo (%s) - Solo Noche", labelStr)
                    else
                        didUnequipOnRunStart = false
                        equipSlot2Only()
                        State.Power5StatusText = string.format("Tiempo corriendo (%s) - Arma 2 Siempre", labelStr)
                    end
                end
            else
                if Config.Weapon2Mode == "Always" then
                    equipSlot2Only()
                end
            end

            lastSeconds = curSec
        else
            local elapsed = tick() - lastFixedTimerTick
            if lastFixedTimerTick == 0 or elapsed >= Config.Power5Interval then
                lastFixedTimerTick = tick()
                State.Power5StatusText = "⚡ Activando Poder 5 -> Arma 2"
                activatePower5Only()
                if Config.EquipSlot2Default then
                    equipSlot2Only()
                end
            else
                State.Power5StatusText = string.format("Timer fijo: %ds / %ds", math.floor(Config.Power5Interval - elapsed), Config.Power5Interval)
                if Config.EquipSlot2Default then
                    equipSlot2Only()
                end
            end
        end
    end
end)

-- ==============================================================================
-- 6. FÍSICA PARABÓLICA V14.2 (SUBIR BORDE 10S + RETORNO AL PUNTO INICIAL)
-- ==============================================================================

local function resetPhysicsCompletely()
    State.Phase = "Idle"
    State.AnchorOrigin = nil
    State.StartOrigin = nil
    State.ClimbRoofTarget = nil
    State.ClimbStartTime = 0
    State.LastRealPos = nil
    State.GroundedConfirmedSince = nil
    State.DodgeOffset = Vector3.zero
    State.RoofAvoidJumpNeeded = false
    State.WallSideDodge = Vector3.zero
    State.IsBurstDodging = false
    State.DodgeUntil = 0

    if updateClimbButtonVisual then
        updateClimbButtonVisual(false, 0)
    end

    local char = lp.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")

    if root then
        root.Anchored = false
        root.AssemblyLinearVelocity = Vector3.zero
        root.AssemblyAngularVelocity = Vector3.zero
    end

    if char then
        for _, p in ipairs(char:GetDescendants()) do
            if p:IsA("BasePart") then
                p.CanCollide = true
            end
        end
    end

    if hum then
        hum.PlatformStand = false
        hum.AutoRotate = true
        pcall(function()
            hum:ChangeState(Enum.HumanoidStateType.Freefall)
        end)
    end
end

_G.PilotV14_HeartConn = RunService.Heartbeat:Connect(function()
    if not Config.Active then return end

    local char = lp.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not root or not hum or hum.Health <= 0 then return end

    if hum.PlatformStand then
        hum.PlatformStand = false
    end

    local hState = hum:GetState()
    if hState == Enum.HumanoidStateType.FallingDown or hState == Enum.HumanoidStateType.Ragdoll then
        hum:ChangeState(Enum.HumanoidStateType.RunningNoPhysics)
    end

    local now = tick()

    -- ==========================================================================
    -- MODO ESPECIAL: SUBIR AL BORDE DE LA CAJA MÁS CERCANA (AUTO-STOP EN 10 SEG)
    -- ==========================================================================
    if State.Phase == "ClimbToRoof_Up" or State.Phase == "ClimbToRoof_Move" or State.Phase == "ClimbToRoof_Land" then
        local elapsedClimb = now - State.ClimbStartTime
        local remainingClimb = math.max(0, Config.ClimbToRoofTimeout - elapsedClimb)

        if updateClimbButtonVisual then
            updateClimbButtonVisual(true, remainingClimb)
        end

        -- Auto-Stop si pasaron más de 10 segundos sin presionar Stop
        if elapsedClimb >= Config.ClimbToRoofTimeout then
            Config.Active = false
            State.StatusText = "⏹️ Subida detenida automáticamente (10s)"
            resetPhysicsCompletely()
            return
        end

        local roofEdgeDest = State.ClimbRoofTarget or findNearestApartmentRoofEdge(root.Position)
        if not roofEdgeDest then
            Config.Active = false
            State.StatusText = "❌ No se encontró el borde de ninguna caja cercana"
            resetPhysicsCompletely()
            return
        end

        local clearAltitudeY = roofEdgeDest.Y + 12.0

        if State.Phase == "ClimbToRoof_Up" then
            State.StatusText = string.format("⬆️ Subiendo al borde cercano (Y: %.0f/%.0f) [%.1fs]", root.Position.Y, clearAltitudeY, remainingClimb)
            local curVelY = root.AssemblyLinearVelocity.Y
            if (now - State.LastJumpPulse) >= 0.32 or curVelY < 18 then
                State.LastJumpPulse = now
                curVelY = Config.JumpImpulseY
                hum:ChangeState(Enum.HumanoidStateType.Jumping)
            end
            root.AssemblyLinearVelocity = Vector3.new(0, curVelY, 0)

            if root.Position.Y >= clearAltitudeY then
                State.Phase = "ClimbToRoof_Move"
            end
            return

        elseif State.Phase == "ClimbToRoof_Move" then
            local toEdgeXZ = Vector3.new(roofEdgeDest.X - root.Position.X, 0, roofEdgeDest.Z - root.Position.Z)
            local distXZ = toEdgeXZ.Magnitude
            State.StatusText = string.format("➡️ Entrando al borde del techo (%.0fm) [%.1fs]", distXZ, remainingClimb)

            local horizVel = (distXZ > 1.0) and (toEdgeXZ.Unit * 30.0) or Vector3.zero
            local curVelY = root.AssemblyLinearVelocity.Y
            if root.Position.Y < clearAltitudeY and ((now - State.LastJumpPulse) >= 0.35 or curVelY < 10) then
                State.LastJumpPulse = now
                curVelY = Config.JumpImpulseY
                hum:ChangeState(Enum.HumanoidStateType.Jumping)
            end

            root.AssemblyLinearVelocity = Vector3.new(horizVel.X, curVelY, horizVel.Z)
            if horizVel.Magnitude > 1.0 then
                root.CFrame = CFrame.lookAt(root.Position, root.Position + horizVel.Unit)
            end

            if distXZ <= 3.0 then
                State.Phase = "ClimbToRoof_Land"
            end
            return

        elseif State.Phase == "ClimbToRoof_Land" then
            State.StatusText = string.format("⬇️ Pisando borde del techo... [%.1fs]", remainingClimb)
            local toEdgeXZ = Vector3.new(roofEdgeDest.X - root.Position.X, 0, roofEdgeDest.Z - root.Position.Z)
            local horizVel = (toEdgeXZ.Magnitude > 1.2) and (toEdgeXZ.Unit * 12.0) or Vector3.zero
            root.AssemblyLinearVelocity = Vector3.new(horizVel.X, math.min(root.AssemblyLinearVelocity.Y, -14), horizVel.Z)

            if isActuallyStandingOnSolid(root, hum) and root.Position.Y >= (roofEdgeDest.Y - 4.5) then
                Config.Active = false
                State.StatusText = "✅ Subiste al techo (Stop automático)"
                resetPhysicsCompletely()
            end
            return
        end
    end

    -- ==========================================================================
    -- PILOTO AÉREO PARABÓLICO NORMAL (DESDE EL TECHO)
    -- ==========================================================================
    if not State.AnchorOrigin then
        State.AnchorOrigin = root.Position
        State.StartOrigin = root.Position
        State.LastRealPos = root.Position
        refreshStaticFilter()
        refreshOverlapFilter()
        refreshBossFlag()
        detectFloorBelow(root)
        State.Phase = "ClimbingInPlace"
        State.AirStartTime = tick()
        State.LastJumpPulse = 0
        buildPatternWaypoints(State.AnchorOrigin)
    end

    local anchor = State.AnchorOrigin
    local fwdDir = DIRECTION_VECTORS[Config.Direction] or Vector3.new(1, 0, 0)
    local advanceDest = anchor + (fwdDir * Config.ForwardStuds)
    local mode = Config.AntiRubberMode

    -- Fase 1: Pisando techo sólido (Modo ReturnAndStep)
    if State.Phase == "SteppingOnRoof" then
        local onSolidGround = isActuallyStandingOnSolid(root, hum)
        if onSolidGround then
            root.AssemblyLinearVelocity = Vector3.new(0, root.AssemblyLinearVelocity.Y, 0)

            if not State.GroundedConfirmedSince then
                State.GroundedConfirmedSince = now
            end
            local heldFor = now - State.GroundedConfirmedSince
            State.StatusText = string.format("✅ Pisando techo sólido (%.2fs / %.2fs)...", heldFor, Config.TouchRoofHoldTime)

            if heldFor >= Config.TouchRoofHoldTime then
                State.LastRealPos = root.Position
                State.GroundedConfirmedSince = nil
                State.Phase = "ReturningToStart"
                State.AirStartTime = now
                State.LastJumpPulse = 0
                buildPatternWaypoints(anchor)
            end
        else
            State.GroundedConfirmedSince = nil
            State.StatusText = "⬇️ Cayendo hasta pisar el techo..."
            local floorCheck = detectFloorBelow(root)
            if not floorCheck then
                local backHoriz = Vector3.new(anchor.X - root.Position.X, 0, anchor.Z - root.Position.Z)
                if backHoriz.Magnitude > 1.0 then
                    local vel = backHoriz.Unit * math.min(Config.ReturnSpeed, 30.0)
                    root.AssemblyLinearVelocity = Vector3.new(vel.X, root.AssemblyLinearVelocity.Y, vel.Z)
                end
            else
                root.AssemblyLinearVelocity = Vector3.new(0, math.min(root.AssemblyLinearVelocity.Y, -14), 0)
            end
        end
        return
    end

    -- Fase 2: Espera tras rubberband
    if State.Phase == "RubberCooldown" then
        local rem = math.max(0, State.RubberWaitUntil - now)
        State.StatusText = string.format("⏳ Rubberband (#%d): Volviendo al punto en %.2fs...", State.RubberbandCount, rem)
        if now >= State.RubberWaitUntil then
            State.LastRealPos = root.Position
            -- Tras cada rubber, primero camina un poco hacia el punto inicial antes de saltar y hacer piruetas
            State.Phase = "ReturningToStart"
            State.AirStartTime = now
            State.LastJumpPulse = 0
            buildPatternWaypoints(anchor)
        end
        return
    end

    -- Detección de jalón de rubberband
    if State.Phase == "ClimbingInPlace" or State.Phase == "Advancing" or State.Phase == "Pattern" then
        if mode == "ReturnAndStep" then
            if (now - State.AirStartTime) >= Config.MaxAirTimeBeforeReturn then
                State.Phase = "ReturningToRoof"
            end
        elseif mode == "WaitRubber" then
            if State.LastRealPos then
                local jumpBackDist = (Vector3.new(root.Position.X, 0, root.Position.Z) - Vector3.new(State.LastRealPos.X, 0, State.LastRealPos.Z)).Magnitude
                local dropY = State.LastRealPos.Y - root.Position.Y
                if jumpBackDist >= Config.RubberbandDetectDist or dropY >= 25 then
                    State.RubberbandCount = State.RubberbandCount + 1
                    root.AssemblyLinearVelocity = Vector3.zero
                    State.Phase = "RubberCooldown"
                    State.RubberWaitUntil = now + Config.PostRubberWaitTime
                    State.LastRealPos = root.Position
                    return
                end
            end
        end
    end

    State.LastRealPos = root.Position

    -- FASE NUEVA: CAMINAR HACIA EL PUNTO INICIAL (ANCHOR) DESPUÉS DEL RUBBER PARA NO QUEDARSE EN EL FILO
    if State.Phase == "ReturningToStart" then
        local toAnchorXZ = Vector3.new(anchor.X - root.Position.X, 0, anchor.Z - root.Position.Z)
        local distToAnchor = toAnchorXZ.Magnitude
        State.StatusText = string.format("🚶 Regresando al punto inicial (%.1fm)...", distToAnchor)

        if distToAnchor <= 2.2 or (now - State.AirStartTime) >= 1.5 then
            -- Ya está centrado en el punto inicial: ahora sí empieza el salto vertical y las piruetas
            root.AssemblyLinearVelocity = Vector3.new(0, root.AssemblyLinearVelocity.Y, 0)
            State.Phase = "ClimbingInPlace"
            State.LastJumpPulse = 0
            return
        end

        local walkVel = toAnchorXZ.Unit * 22.0
        root.AssemblyLinearVelocity = Vector3.new(walkVel.X, root.AssemblyLinearVelocity.Y, walkVel.Z)
        hum:Move(toAnchorXZ.Unit, false)
        if walkVel.Magnitude > 1.0 then
            root.CFrame = CFrame.lookAt(root.Position, root.Position + walkVel.Unit)
        end
        return
    end

    local targetWp = advanceDest
    local moveSpeed = State.IsBurstDodging and Config.DodgeBurstSpeed or Config.FlySpeed
    local bossBoost = State.HasBossActive and Config.BossExtraHeight or 0
    local takeoffTargetY = math.max(anchor.Y + Config.VerticalTakeoffStuds, Config.MinCruiseY) + bossBoost

    -- FASE CLAVE: SALTAR RECTO HACIA ARRIBA EN EL PUNTO INICIAL ANTES DE AVANZAR
    if State.Phase == "ClimbingInPlace" then
        State.StatusText = string.format("🛫 Subiendo vertical en punto inicial (Y:%.0f / %.0f)...", root.Position.Y, takeoffTargetY)

        local toAnchorXZ = Vector3.new(anchor.X - root.Position.X, 0, anchor.Z - root.Position.Z)
        local centerVel = (toAnchorXZ.Magnitude > 0.5) and (toAnchorXZ.Unit * math.min(toAnchorXZ.Magnitude * 4, 14)) or Vector3.zero

        local curVelY = root.AssemblyLinearVelocity.Y
        if (now - State.LastJumpPulse) >= 0.32 or curVelY < 15 then
            State.LastJumpPulse = now
            curVelY = Config.JumpImpulseY
            hum:ChangeState(Enum.HumanoidStateType.Jumping)
        end

        root.AssemblyLinearVelocity = Vector3.new(centerVel.X, curVelY, centerVel.Z)

        if root.Position.Y >= takeoffTargetY then
            State.Phase = "Advancing"
        end
        return
    end

    if State.Phase == "ReturningToRoof" then
        State.StatusText = "🔙 Volviendo al punto inicial para pisar..."
        targetWp = anchor + Vector3.new(0, 1.5, 0)
        moveSpeed = Config.ReturnSpeed

        local horizToRoof = (Vector3.new(root.Position.X, 0, root.Position.Z) - Vector3.new(targetWp.X, 0, targetWp.Z)).Magnitude
        if horizToRoof <= 2.5 then
            root.AssemblyLinearVelocity = Vector3.new(0, -14, 0)
            State.Phase = "SteppingOnRoof"
            State.GroundedConfirmedSince = nil
            return
        end

    elseif State.Phase == "Advancing" then
        State.StatusText = string.format("🦘 Avanzando al %s (%d studs) | Y:%.0f", Config.Direction, Config.ForwardStuds, root.Position.Y)
        targetWp = advanceDest + State.WallSideDodge + State.DodgeOffset

        local horizDist = (Vector3.new(root.Position.X, 0, root.Position.Z) - Vector3.new(advanceDest.X, 0, advanceDest.Z)).Magnitude
        if horizDist <= 3.5 then
            State.Phase = "Pattern"
            State.CurrentWpIndex = 1
        end

    elseif State.Phase == "Pattern" then
        local wps = State.Waypoints
        if #wps == 0 then
            buildPatternWaypoints(anchor)
            wps = State.Waypoints
        end

        targetWp = (wps[State.CurrentWpIndex] or advanceDest) + State.DodgeOffset + State.WallSideDodge

        if State.IsBurstDodging then
            State.StatusText = string.format("🚨 ¡ESQUIVA %s! | %s", State.LastThreatName, Config.Pattern)
        elseif State.HasBossActive then
            State.StatusText = string.format("⚠️ %s (+%dm) | %s | Y:%.0f", State.ActiveBossLabel, Config.BossExtraHeight, Config.Pattern, root.Position.Y)
        elseif State.RoofAvoidJumpNeeded then
            State.StatusText = string.format("🛡️ Evitando filo/techo | %s", Config.Pattern)
        elseif mode == "ReturnAndStep" then
            local left = math.max(0, Config.MaxAirTimeBeforeReturn - (now - State.AirStartTime))
            State.StatusText = string.format("🌪️ %s (%d/%d) | Pisar en %.1fs", Config.Pattern, State.CurrentWpIndex, #wps, left)
        else
            State.StatusText = string.format("🌪️ %s (%d/%d) | Y:%.0f | RB:%d", Config.Pattern, State.CurrentWpIndex, #wps, root.Position.Y, State.RubberbandCount)
        end

        local horizDist = (Vector3.new(root.Position.X, 0, root.Position.Z) - Vector3.new(targetWp.X, 0, targetWp.Z)).Magnitude
        if horizDist <= 3.8 then
            State.CurrentWpIndex = (State.CurrentWpIndex % #wps) + 1
            targetWp = (wps[State.CurrentWpIndex] or advanceDest) + State.DodgeOffset + State.WallSideDodge
        end
    end

    local toTargetHoriz = Vector3.new(targetWp.X - root.Position.X, 0, targetWp.Z - root.Position.Z)
    local horizVel = Vector3.zero
    if toTargetHoriz.Magnitude > 0.15 then
        horizVel = toTargetHoriz.Unit * moveSpeed
    end

    local curVelY = root.AssemblyLinearVelocity.Y
    local minSafeY = math.max(targetWp.Y + bossBoost, Config.MinCruiseY + bossBoost)
    local maxSafeY = Config.MaxCruiseY + bossBoost

    if State.Phase == "ReturningToRoof" then
        if root.Position.Y < (anchor.Y + 1.5) then
            curVelY = Config.JumpImpulseY
            hum:ChangeState(Enum.HumanoidStateType.Jumping)
        end
    else
        local belowFloor = (root.Position.Y < minSafeY)
        local belowCeiling = (root.Position.Y < maxSafeY)
        local needJump = belowFloor
            or (belowCeiling and (now - State.LastJumpPulse) >= Config.JumpPulseInterval)
            or (State.RoofAvoidJumpNeeded and (now - State.LastJumpPulse) >= 0.30)

        if needJump then
            State.LastJumpPulse = now
            curVelY = Config.JumpImpulseY
            hum:ChangeState(Enum.HumanoidStateType.Jumping)
        end
    end

    root.AssemblyLinearVelocity = Vector3.new(horizVel.X, curVelY, horizVel.Z)

    if horizVel.Magnitude > 1.0 then
        root.CFrame = CFrame.lookAt(root.Position, root.Position + horizVel.Unit)
    end
end)

-- ==============================================================================
-- 7. INTERFAZ GRÁFICA NATIVA ROBLOX (3 PESTAÑAS + BOTÓN DISCRETO SUBIR/STOP)
-- ==============================================================================

local GuiParent = gethui and gethui() or (CoreGui:FindFirstChild("RobloxGui") or lp:WaitForChild("PlayerGui"))
for _, oldName in ipairs({"RoofAerialPilotGuiV11", "RoofAerialPilotGuiV13", "RoofAerialPilotGuiV14"}) do
    local existing = GuiParent:FindFirstChild(oldName)
    if existing then existing:Destroy() end
end

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "RoofAerialPilotGuiV14"
ScreenGui.ResetOnSpawn = false
ScreenGui.Parent = GuiParent

local FloatBtn = Instance.new("TextButton")
FloatBtn.Size = UDim2.new(0, 54, 0, 54)
FloatBtn.Position = UDim2.new(0.04, 0, 0.35, 0)
FloatBtn.BackgroundColor3 = Color3.fromRGB(20, 125, 175)
FloatBtn.Text = "✈️\nV14.2"
FloatBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
FloatBtn.TextSize = 10
FloatBtn.Font = Enum.Font.GothamBold
FloatBtn.Active = true
FloatBtn.Draggable = true
FloatBtn.Parent = ScreenGui
Instance.new("UICorner", FloatBtn).CornerRadius = UDim.new(1, 0)

local MainFrame = Instance.new("Frame")
MainFrame.Size = UDim2.new(0, 540, 0, 480)
MainFrame.Position = UDim2.new(0.5, -270, 0.5, -240)
MainFrame.BackgroundColor3 = Color3.fromRGB(16, 19, 26)
MainFrame.Active = true
MainFrame.Draggable = true
MainFrame.Visible = true
MainFrame.Parent = ScreenGui
Instance.new("UICorner", MainFrame).CornerRadius = UDim.new(0, 10)

local TitleBar = Instance.new("TextLabel")
TitleBar.Size = UDim2.new(1, 0, 0, 34)
TitleBar.BackgroundColor3 = Color3.fromRGB(24, 29, 40)
TitleBar.Text = "  ✈️ PILOTO PARABÓLICO V14.2 | SUBIDA BORDE CERCANO + ANCLA FIJA"
TitleBar.TextColor3 = Color3.fromRGB(0, 235, 255)
TitleBar.TextSize = 10
TitleBar.Font = Enum.Font.GothamBold
TitleBar.TextXAlignment = Enum.TextXAlignment.Left
TitleBar.Parent = MainFrame
Instance.new("UICorner", TitleBar).CornerRadius = UDim.new(0, 10)

local TabMainBtn = Instance.new("TextButton")
TabMainBtn.Size = UDim2.new(0.34, -8, 0, 28)
TabMainBtn.Position = UDim2.new(0, 10, 0, 40)
TabMainBtn.BackgroundColor3 = Color3.fromRGB(0, 130, 170)
TabMainBtn.Text = "🎮 CONTROL VUELO"
TabMainBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
TabMainBtn.TextSize = 9
TabMainBtn.Font = Enum.Font.GothamBold
TabMainBtn.Parent = MainFrame
Instance.new("UICorner", TabMainBtn).CornerRadius = UDim.new(0, 6)

local TabRadarBtn = Instance.new("TextButton")
TabRadarBtn.Size = UDim2.new(0.33, -8, 0, 28)
TabRadarBtn.Position = UDim2.new(0.34, 4, 0, 40)
TabRadarBtn.BackgroundColor3 = Color3.fromRGB(30, 35, 48)
TabRadarBtn.Text = "🛡️ RADAR OBJETOS"
TabRadarBtn.TextColor3 = Color3.fromRGB(200, 200, 200)
TabRadarBtn.TextSize = 9
TabRadarBtn.Font = Enum.Font.GothamBold
TabRadarBtn.Parent = MainFrame
Instance.new("UICorner", TabRadarBtn).CornerRadius = UDim.new(0, 6)

local TabConfigBtn = Instance.new("TextButton")
TabConfigBtn.Size = UDim2.new(0.33, -8, 0, 28)
TabConfigBtn.Position = UDim2.new(0.67, 0, 0, 40)
TabConfigBtn.BackgroundColor3 = Color3.fromRGB(30, 35, 48)
TabConfigBtn.Text = "⚙️ CONFIG VUELO"
TabConfigBtn.TextColor3 = Color3.fromRGB(200, 200, 200)
TabConfigBtn.TextSize = 9
TabConfigBtn.Font = Enum.Font.GothamBold
TabConfigBtn.Parent = MainFrame
Instance.new("UICorner", TabConfigBtn).CornerRadius = UDim.new(0, 6)

local MainPage = Instance.new("Frame")
MainPage.Size = UDim2.new(1, 0, 1, -74)
MainPage.Position = UDim2.new(0, 0, 0, 74)
MainPage.BackgroundTransparency = 1
MainPage.Visible = true
MainPage.Parent = MainFrame

local RadarPage = Instance.new("ScrollingFrame")
RadarPage.Size = UDim2.new(1, 0, 1, -74)
RadarPage.Position = UDim2.new(0, 0, 0, 74)
RadarPage.BackgroundTransparency = 1
RadarPage.BorderSizePixel = 0
RadarPage.CanvasSize = UDim2.new(0, 0, 0, 460)
RadarPage.ScrollBarThickness = 5
RadarPage.Visible = false
RadarPage.Parent = MainFrame

local ConfigPage = Instance.new("ScrollingFrame")
ConfigPage.Size = UDim2.new(1, 0, 1, -74)
ConfigPage.Position = UDim2.new(0, 0, 0, 74)
ConfigPage.BackgroundTransparency = 1
ConfigPage.BorderSizePixel = 0
ConfigPage.CanvasSize = UDim2.new(0, 0, 0, 1000)
ConfigPage.ScrollBarThickness = 5
ConfigPage.Visible = false
ConfigPage.Parent = MainFrame

local function switchTab(activeBtn, activePage)
    MainPage.Visible   = (activePage == MainPage)
    RadarPage.Visible  = (activePage == RadarPage)
    ConfigPage.Visible = (activePage == ConfigPage)

    for _, btn in ipairs({TabMainBtn, TabRadarBtn, TabConfigBtn}) do
        if btn == activeBtn then
            btn.BackgroundColor3 = Color3.fromRGB(0, 130, 170)
            btn.TextColor3 = Color3.fromRGB(255, 255, 255)
        else
            btn.BackgroundColor3 = Color3.fromRGB(30, 35, 48)
            btn.TextColor3 = Color3.fromRGB(200, 200, 200)
        end
    end
end

TabMainBtn.MouseButton1Click:Connect(function() switchTab(TabMainBtn, MainPage) end)
TabRadarBtn.MouseButton1Click:Connect(function() switchTab(TabRadarBtn, RadarPage) end)
TabConfigBtn.MouseButton1Click:Connect(function() switchTab(TabConfigBtn, ConfigPage) end)

local function createStepper(parent, yPos, title, getSubText, onMinus, onPlus, rebuildOnEdit)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, -24, 0, 48)
    row.Position = UDim2.new(0, 10, 0, yPos)
    row.BackgroundColor3 = Color3.fromRGB(20, 24, 34)
    row.Parent = parent
    Instance.new("UICorner", row).CornerRadius = UDim.new(0, 8)

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(0.65, -10, 1, 0)
    lbl.Position = UDim2.new(0, 12, 0, 0)
    lbl.BackgroundTransparency = 1
    lbl.Text = title .. "\n" .. getSubText()
    lbl.TextColor3 = Color3.fromRGB(235, 240, 250)
    lbl.TextSize = 9
    lbl.Font = Enum.Font.GothamBold
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Parent = row

    local minusBtn = Instance.new("TextButton")
    minusBtn.Size = UDim2.new(0, 46, 0, 32)
    minusBtn.Position = UDim2.new(1, -106, 0, 8)
    minusBtn.BackgroundColor3 = Color3.fromRGB(165, 45, 55)
    minusBtn.Text = "➖"
    minusBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    minusBtn.TextSize = 12
    minusBtn.Font = Enum.Font.GothamBold
    minusBtn.Parent = row
    Instance.new("UICorner", minusBtn).CornerRadius = UDim.new(0, 6)

    local plusBtn = Instance.new("TextButton")
    plusBtn.Size = UDim2.new(0, 46, 0, 32)
    plusBtn.Position = UDim2.new(1, -54, 0, 8)
    plusBtn.BackgroundColor3 = Color3.fromRGB(30, 145, 80)
    plusBtn.Text = "➕"
    plusBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    plusBtn.TextSize = 12
    plusBtn.Font = Enum.Font.GothamBold
    plusBtn.Parent = row
    Instance.new("UICorner", plusBtn).CornerRadius = UDim.new(0, 6)

    minusBtn.MouseButton1Click:Connect(function()
        onMinus()
        if rebuildOnEdit and State.AnchorOrigin then buildPatternWaypoints(State.AnchorOrigin) end
        lbl.Text = title .. "\n" .. getSubText()
    end)

    plusBtn.MouseButton1Click:Connect(function()
        onPlus()
        if rebuildOnEdit and State.AnchorOrigin then buildPatternWaypoints(State.AnchorOrigin) end
        lbl.Text = title .. "\n" .. getSubText()
    end)
end

-- ==============================================================================
-- 8. PESTAÑA 1: CONTROL DE VUELO
-- ==============================================================================

local StatusCard = Instance.new("Frame")
StatusCard.Size = UDim2.new(1, -20, 0, 68)
StatusCard.Position = UDim2.new(0, 10, 0, 4)
StatusCard.BackgroundColor3 = Color3.fromRGB(20, 24, 34)
StatusCard.Parent = MainPage
Instance.new("UICorner", StatusCard).CornerRadius = UDim.new(0, 6)

local StatusLabel = Instance.new("TextLabel")
StatusLabel.Size = UDim2.new(1, -12, 1, -8)
StatusLabel.Position = UDim2.new(0, 6, 0, 4)
StatusLabel.BackgroundTransparency = 1
StatusLabel.Text = "Estado: En espera (Detenido)"
StatusLabel.TextColor3 = Color3.fromRGB(0, 255, 180)
StatusLabel.TextSize = 10
StatusLabel.Font = Enum.Font.Code
StatusLabel.TextWrapped = true
StatusLabel.TextXAlignment = Enum.TextXAlignment.Left
StatusLabel.TextYAlignment = Enum.TextYAlignment.Top
StatusLabel.Parent = StatusCard

task.spawn(function()
    while _G.PilotV14_Running do
        task.wait(0.35)
        if MainFrame.Visible and MainPage.Visible then
            StatusLabel.Text = string.format(
                "Estado: %s\nSurvived: [%s] | Jefes: %s | Radar: %s\nPoder 5: %s | Arma 2: %s",
                State.StatusText,
                State.DetectedHudTime,
                State.ActiveBossLabel,
                Config.AutoDodgeObjects and "ON" or "OFF",
                State.Power5StatusText,
                Config.AutoWeaponCycle and (Config.Weapon2Mode == "NightOnly" and "SOLO NOCHE" or "SIEMPRE") or "OFF"
            )
        end
    end
end)

local StartBtn = Instance.new("TextButton")
StartBtn.Size = UDim2.new(0.5, -12, 0, 40)
StartBtn.Position = UDim2.new(0, 10, 0, 80)
StartBtn.BackgroundColor3 = Color3.fromRGB(30, 160, 80)
StartBtn.Text = "▶️ INICIAR SALTO AÉREO"
StartBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
StartBtn.TextSize = 11
StartBtn.Font = Enum.Font.GothamBold
StartBtn.Parent = MainPage
Instance.new("UICorner", StartBtn).CornerRadius = UDim.new(0, 8)

local StopBtn = Instance.new("TextButton")
StopBtn.Size = UDim2.new(0.5, -12, 0, 40)
StopBtn.Position = UDim2.new(0.5, 2, 0, 80)
StopBtn.BackgroundColor3 = Color3.fromRGB(195, 45, 55)
StopBtn.Text = "⏹️ DETENER (LIBERAR)"
StopBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
StopBtn.TextSize = 10
StopBtn.Font = Enum.Font.GothamBold
StopBtn.Parent = MainPage
Instance.new("UICorner", StopBtn).CornerRadius = UDim.new(0, 8)

StartBtn.MouseButton1Click:Connect(function()
    local root = lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
    if root then
        State.AnchorOrigin = root.Position
        State.StartOrigin = root.Position
        State.ClimbRoofTarget = nil
        State.LastRealPos = root.Position
        refreshStaticFilter()
        refreshOverlapFilter()
        refreshBossFlag()
        detectFloorBelow(root)
        State.Phase = "ClimbingInPlace"
        State.AirStartTime = tick()
        State.LastJumpPulse = 0
        State.GroundedConfirmedSince = nil
        buildPatternWaypoints(State.AnchorOrigin)
        Config.Active = true
        if updateClimbButtonVisual then
            updateClimbButtonVisual(false, 0)
        end
        if Config.AutoWeaponCycle and Config.Weapon2Mode == "Always" then
            equipSlot2Only()
        end
    end
end)

StopBtn.MouseButton1Click:Connect(function()
    Config.Active = false
    State.StatusText = "Detenido (Control 100% libre)"
    resetPhysicsCompletely()
end)

local DirTitle = Instance.new("TextLabel")
DirTitle.Size = UDim2.new(1, -20, 0, 18)
DirTitle.Position = UDim2.new(0, 10, 0, 128)
DirTitle.BackgroundTransparency = 1
DirTitle.Text = "🧭 DIRECCIÓN DE AVANCE TRAS SUBIR EN VERTICAL:"
DirTitle.TextColor3 = Color3.fromRGB(180, 200, 220)
DirTitle.TextSize = 10
DirTitle.Font = Enum.Font.GothamBold
DirTitle.TextXAlignment = Enum.TextXAlignment.Left
DirTitle.Parent = MainPage

local dirButtons = {}
local dirs = {"NORTE", "SUR", "ESTE", "OESTE"}
for i, dName in ipairs(dirs) do
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(0.25, -7, 0, 32)
    b.Position = UDim2.new((i - 1) * 0.25, 10 - ((i - 1) * 2), 0, 148)
    b.BackgroundColor3 = (Config.Direction == dName) and Color3.fromRGB(0, 145, 215) or Color3.fromRGB(30, 35, 48)
    b.Text = dName
    b.TextColor3 = Color3.fromRGB(255, 255, 255)
    b.TextSize = 10
    b.Font = Enum.Font.GothamBold
    b.Parent = MainPage
    Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
    dirButtons[dName] = b

    b.MouseButton1Click:Connect(function()
        Config.Direction = dName
        if State.AnchorOrigin then
            buildPatternWaypoints(State.AnchorOrigin)
            if Config.Active then State.Phase = "Advancing" end
        end
        for k, btn in pairs(dirButtons) do
            btn.BackgroundColor3 = (k == dName) and Color3.fromRGB(0, 145, 215) or Color3.fromRGB(30, 35, 48)
        end
    end)
end

local PatTitle = Instance.new("TextLabel")
PatTitle.Size = UDim2.new(1, -20, 0, 18)
PatTitle.Position = UDim2.new(0, 10, 0, 188)
PatTitle.BackgroundTransparency = 1
PatTitle.Text = "🌪️ FORMA EN EL AIRE (WAYPOINTS PRECALCULADOS):"
PatTitle.TextColor3 = Color3.fromRGB(180, 200, 220)
PatTitle.TextSize = 10
PatTitle.Font = Enum.Font.GothamBold
PatTitle.TextXAlignment = Enum.TextXAlignment.Left
PatTitle.Parent = MainPage

local patButtons = {}
local patterns = {"Círculo", "Cuadrado", "Zigzag", "Rombo", "I Invertida", "Solo Adelante"}
for i, pName in ipairs(patterns) do
    local col = (i - 1) % 3
    local row = math.floor((i - 1) / 3)
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(0.333, -9, 0, 28)
    b.Position = UDim2.new(col * 0.333, 10 - (col * 2), 0, 208 + (row * 32))
    b.BackgroundColor3 = (Config.Pattern == pName) and Color3.fromRGB(125, 65, 185) or Color3.fromRGB(30, 35, 48)
    b.Text = pName
    b.TextColor3 = Color3.fromRGB(255, 255, 255)
    b.TextSize = 9
    b.Font = Enum.Font.GothamBold
    b.Parent = MainPage
    Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
    patButtons[pName] = b

    b.MouseButton1Click:Connect(function()
        Config.Pattern = pName
        if State.AnchorOrigin then
            buildPatternWaypoints(State.AnchorOrigin)
        end
        for k, btn in pairs(patButtons) do
            btn.BackgroundColor3 = (k == pName) and Color3.fromRGB(125, 65, 185) or Color3.fromRGB(30, 35, 48)
        end
    end)
end

local WeaponToggleBtn = Instance.new("TextButton")
WeaponToggleBtn.Size = UDim2.new(1, -20, 0, 32)
WeaponToggleBtn.Position = UDim2.new(0, 10, 0, 280)
WeaponToggleBtn.BackgroundColor3 = Color3.fromRGB(30, 145, 80)
WeaponToggleBtn.Text = "🔫 AUTO 'ANULACIÓN DEL SISTEMA' (5) + ARMA 2: ON"
WeaponToggleBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
WeaponToggleBtn.TextSize = 9
WeaponToggleBtn.Font = Enum.Font.GothamBold
WeaponToggleBtn.Parent = MainPage
Instance.new("UICorner", WeaponToggleBtn).CornerRadius = UDim.new(0, 6)

WeaponToggleBtn.MouseButton1Click:Connect(function()
    Config.AutoWeaponCycle = not Config.AutoWeaponCycle
    WeaponToggleBtn.BackgroundColor3 = Config.AutoWeaponCycle and Color3.fromRGB(30, 145, 80) or Color3.fromRGB(65, 70, 85)
    WeaponToggleBtn.Text = Config.AutoWeaponCycle and "🔫 AUTO 'ANULACIÓN DEL SISTEMA' (5) + ARMA 2: ON" or "🔫 AUTO PODER 5 + ARMA 2: OFF"
end)

local Power5ModeBtn = Instance.new("TextButton")
Power5ModeBtn.Size = UDim2.new(1, -20, 0, 32)
Power5ModeBtn.Position = UDim2.new(0, 10, 0, 318)
Power5ModeBtn.BackgroundColor3 = Color3.fromRGB(0, 125, 185)
Power5ModeBtn.Text = string.format("⏱️ MODO PODER 5: NOCHE DETENIDA (%ds + RECARGA %ds)", Config.TimeStopDelay, Config.Power5Interval)
Power5ModeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
Power5ModeBtn.TextSize = 9
Power5ModeBtn.Font = Enum.Font.GothamBold
Power5ModeBtn.Parent = MainPage
Instance.new("UICorner", Power5ModeBtn).CornerRadius = UDim.new(0, 6)

Power5ModeBtn.MouseButton1Click:Connect(function()
    if Config.Power5Mode == "EternalNightStop" then
        Config.Power5Mode = "TimerFixed"
        Power5ModeBtn.BackgroundColor3 = Color3.fromRGB(175, 105, 25)
        Power5ModeBtn.Text = string.format("⏱️ MODO PODER 5: TEMPORIZADOR FIJO (CADA %ds)", Config.Power5Interval)
    else
        Config.Power5Mode = "EternalNightStop"
        Power5ModeBtn.BackgroundColor3 = Color3.fromRGB(0, 125, 185)
        Power5ModeBtn.Text = string.format("⏱️ MODO PODER 5: NOCHE DETENIDA (%ds + RECARGA %ds)", Config.TimeStopDelay, Config.Power5Interval)
    end
end)

-- Separador visual discreto para apartar el botón secundario
local DividerLine = Instance.new("Frame")
DividerLine.Size = UDim2.new(1, -24, 0, 1)
DividerLine.Position = UDim2.new(0, 12, 0, 360)
DividerLine.BackgroundColor3 = Color3.fromRGB(40, 46, 60)
DividerLine.BorderSizePixel = 0
DividerLine.Parent = MainPage

-- Botón apartado, más pequeño y discreto: Subir al borde más cercano / Stop (Auto-stop 10s)
local ClimbToRoofBtn = Instance.new("TextButton")
ClimbToRoofBtn.Size = UDim2.new(0, 165, 0, 26)
ClimbToRoofBtn.Position = UDim2.new(1, -175, 0, 369)
ClimbToRoofBtn.BackgroundColor3 = Color3.fromRGB(36, 43, 58)
ClimbToRoofBtn.Text = "⬆️ Subir / Stop"
ClimbToRoofBtn.TextColor3 = Color3.fromRGB(175, 195, 215)
ClimbToRoofBtn.TextSize = 9
ClimbToRoofBtn.Font = Enum.Font.Gotham
ClimbToRoofBtn.Parent = MainPage
Instance.new("UICorner", ClimbToRoofBtn).CornerRadius = UDim.new(0, 5)

local ClimbStroke = Instance.new("UIStroke")
ClimbStroke.Color = Color3.fromRGB(60, 72, 95)
ClimbStroke.Thickness = 1
ClimbStroke.Parent = ClimbToRoofBtn

updateClimbButtonVisual = function(isClimbing, remSecs)
    if isClimbing then
        ClimbToRoofBtn.BackgroundColor3 = Color3.fromRGB(120, 45, 52)
        ClimbToRoofBtn.TextColor3 = Color3.fromRGB(240, 220, 220)
        ClimbToRoofBtn.Text = string.format("⏹️ Stop Subida (%.0fs)", math.ceil(remSecs))
        ClimbStroke.Color = Color3.fromRGB(165, 65, 75)
    else
        ClimbToRoofBtn.BackgroundColor3 = Color3.fromRGB(36, 43, 58)
        ClimbToRoofBtn.TextColor3 = Color3.fromRGB(175, 195, 215)
        ClimbToRoofBtn.Text = "⬆️ Subir / Stop"
        ClimbStroke.Color = Color3.fromRGB(60, 72, 95)
    end
end

ClimbToRoofBtn.MouseButton1Click:Connect(function()
    -- Si ya está subiendo, este mismo botón funciona como STOP manual
    if Config.Active and State.Phase:find("ClimbToRoof", 1, true) then
        Config.Active = false
        State.StatusText = "⏹️ Subida detenida manualmente"
        resetPhysicsCompletely()
        return
    end

    local root = lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
    if not root then return end

    local nearestEdge = findNearestApartmentRoofEdge(root.Position)
    if not nearestEdge then
        State.StatusText = "❌ No hay ninguna caja Tile_120 cercana"
        return
    end

    refreshStaticFilter()
    State.ClimbRoofTarget = nearestEdge
    State.ClimbStartTime = tick()
    State.LastJumpPulse = 0
    State.Phase = "ClimbToRoof_Up"
    Config.Active = true
    updateClimbButtonVisual(true, Config.ClimbToRoofTimeout)
end)

-- ==============================================================================
-- 9. PESTAÑA 2: RADAR FORENSE
-- ==============================================================================

local RadarToggleBtn = Instance.new("TextButton")
RadarToggleBtn.Size = UDim2.new(1, -24, 0, 38)
RadarToggleBtn.Position = UDim2.new(0, 10, 0, 6)
RadarToggleBtn.BackgroundColor3 = Color3.fromRGB(30, 155, 95)
RadarToggleBtn.Text = "🛡️ ESCUDO MISSILE (CYBORG), SPIT Y BOULDER (0% LAG): ON"
RadarToggleBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
RadarToggleBtn.TextSize = 9
RadarToggleBtn.Font = Enum.Font.GothamBold
RadarToggleBtn.Parent = RadarPage
Instance.new("UICorner", RadarToggleBtn).CornerRadius = UDim.new(0, 8)

RadarToggleBtn.MouseButton1Click:Connect(function()
    Config.AutoDodgeObjects = not Config.AutoDodgeObjects
    RadarToggleBtn.BackgroundColor3 = Config.AutoDodgeObjects and Color3.fromRGB(30, 155, 95) or Color3.fromRGB(65, 70, 85)
    RadarToggleBtn.Text = Config.AutoDodgeObjects and "🛡️ ESCUDO MISSILE (CYBORG), SPIT Y BOULDER (0% LAG): ON" or "🛡️ ESCUDO PROYECTILES: OFF"
    if not Config.AutoDodgeObjects then
        State.DodgeOffset = Vector3.zero
        State.IsBurstDodging = false
    end
end)

createStepper(RadarPage, 52, "⬆️ ALTURA EXTRA AL DETECTAR CYBORG / EXPERIMENT",
    function() return string.format("Actual: +%d studs extra en el aire", Config.BossExtraHeight) end,
    function() Config.BossExtraHeight = math.max(0, Config.BossExtraHeight - 2) end,
    function() Config.BossExtraHeight = math.min(25, Config.BossExtraHeight + 2) end,
    false
)

createStepper(RadarPage, 106, "⚡ VELOCIDAD RÁFAGA EVASIVA (ANTI-RUBBERBAND)",
    function() return string.format("Actual: %d studs/s al detectar proyectil", Config.DodgeBurstSpeed) end,
    function() Config.DodgeBurstSpeed = math.max(35, Config.DodgeBurstSpeed - 4) end,
    function() Config.DodgeBurstSpeed = math.min(100, Config.DodgeBurstSpeed + 4) end,
    false
)

createStepper(RadarPage, 160, "📡 RADIO VIGILANCIA ALREDEDOR (STUDS)",
    function() return string.format("Actual: %d studs alrededor de tu personaje", Config.RadarHorizRadius) end,
    function() Config.RadarHorizRadius = math.max(10, Config.RadarHorizRadius - 2) end,
    function() Config.RadarHorizRadius = math.min(60, Config.RadarHorizRadius + 2) end,
    false
)

createStepper(RadarPage, 214, "⬇️ VIGILANCIA CONSTANTE HACIA ABAJO (STUDS)",
    function() return string.format("Actual: %d studs debajo de ti", Config.RadarDownDepth) end,
    function() Config.RadarDownDepth = math.max(15, Config.RadarDownDepth - 5) end,
    function() Config.RadarDownDepth = math.min(120, Config.RadarDownDepth + 5) end,
    false
)

createStepper(RadarPage, 268, "🚨 DISTANCIA DE ESQUIVA INMEDIATA (STUDS)",
    function() return string.format("Actual: Esquiva cuando el misil/ácido esté a <%d studs", Config.DodgeTriggerDist) end,
    function() Config.DodgeTriggerDist = math.max(10, Config.DodgeTriggerDist - 2) end,
    function() Config.DodgeTriggerDist = math.min(50, Config.DodgeTriggerDist + 2) end,
    false
)

createStepper(RadarPage, 322, "↗️ DESPLAZAMIENTO AL ESQUIVAR (LADO / ARRIBA)",
    function() return string.format("Actual: %d studs lateral / +%d studs arriba", Config.DodgeSideStuds, Config.DodgeUpStuds) end,
    function()
        Config.DodgeSideStuds = math.max(8, Config.DodgeSideStuds - 2)
        Config.DodgeUpStuds = math.max(2, Config.DodgeUpStuds - 1)
    end,
    function()
        Config.DodgeSideStuds = math.min(40, Config.DodgeSideStuds + 2)
        Config.DodgeUpStuds = math.min(20, Config.DodgeUpStuds + 1)
    end,
    false
)

createStepper(RadarPage, 376, "⏱️ DURACIÓN DE ESQUIVA (SEGUNDOS)",
    function() return string.format("Actual: Mantiene esquiva por %.1f segundos", Config.DodgeHoldSeconds) end,
    function() Config.DodgeHoldSeconds = math.max(0.6, Config.DodgeHoldSeconds - 0.2) end,
    function() Config.DodgeHoldSeconds = math.min(5.0, Config.DodgeHoldSeconds + 0.2) end,
    false
)

-- ==============================================================================
-- 10. PESTAÑA 3: CONFIGURACIÓN DE VUELO (INCLUYE MODO ARMA 2 NOCHE / SIEMPRE)
-- ==============================================================================

local AntiRubberModes = {
    { Id = "WaitRubber",    Label = "🛡️ MODO: ESPERAR JALÓN Y VOLVER AL PUNTO INICIAL",  Color = Color3.fromRGB(0, 130, 185) },
    { Id = "ReturnAndStep", Label = "🛡️ MODO: RETORNAR Y PISAR TECHO ANTES DEL JALÓN",  Color = Color3.fromRGB(30, 150, 95) }
}
local curRubberIdx = 1

local AntiRubberBtn = Instance.new("TextButton")
AntiRubberBtn.Size = UDim2.new(1, -24, 0, 38)
AntiRubberBtn.Position = UDim2.new(0, 10, 0, 6)
AntiRubberBtn.BackgroundColor3 = AntiRubberModes[1].Color
AntiRubberBtn.Text = AntiRubberModes[1].Label
AntiRubberBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
AntiRubberBtn.TextSize = 10
AntiRubberBtn.Font = Enum.Font.GothamBold
AntiRubberBtn.Parent = ConfigPage
Instance.new("UICorner", AntiRubberBtn).CornerRadius = UDim.new(0, 8)

AntiRubberBtn.MouseButton1Click:Connect(function()
    curRubberIdx = (curRubberIdx % #AntiRubberModes) + 1
    local m = AntiRubberModes[curRubberIdx]
    Config.AntiRubberMode = m.Id
    AntiRubberBtn.Text = m.Label
    AntiRubberBtn.BackgroundColor3 = m.Color
    State.AirStartTime = tick()
    State.Phase = "ReturningToStart"
end)

-- Selector de Modo para Arma 2: Solo de Noche vs Todo el Tiempo (siempre respetando Poder 5)
local Weapon2ModeBtn = Instance.new("TextButton")
Weapon2ModeBtn.Size = UDim2.new(1, -24, 0, 36)
Weapon2ModeBtn.Position = UDim2.new(0, 10, 0, 50)
Weapon2ModeBtn.BackgroundColor3 = Color3.fromRGB(65, 85, 165)
Weapon2ModeBtn.Text = "🔫 ARMA 2: SOLO DE NOCHE (ESPERANDO PODER 5)"
Weapon2ModeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
Weapon2ModeBtn.TextSize = 9
Weapon2ModeBtn.Font = Enum.Font.GothamBold
Weapon2ModeBtn.Parent = ConfigPage
Instance.new("UICorner", Weapon2ModeBtn).CornerRadius = UDim.new(0, 8)

Weapon2ModeBtn.MouseButton1Click:Connect(function()
    if Config.Weapon2Mode == "NightOnly" then
        Config.Weapon2Mode = "Always"
        Weapon2ModeBtn.BackgroundColor3 = Color3.fromRGB(30, 145, 95)
        Weapon2ModeBtn.Text = "🔫 ARMA 2: TODO EL TIEMPO (ESPERANDO PODER 5)"
        if Config.Active and Config.AutoWeaponCycle then
            equipSlot2Only()
        end
    else
        Config.Weapon2Mode = "NightOnly"
        Weapon2ModeBtn.BackgroundColor3 = Color3.fromRGB(65, 85, 165)
        Weapon2ModeBtn.Text = "🔫 ARMA 2: SOLO DE NOCHE (ESPERANDO PODER 5)"
    end
end)

local AptBoxBtn = Instance.new("TextButton")
AptBoxBtn.Size = UDim2.new(1, -24, 0, 34)
AptBoxBtn.Position = UDim2.new(0, 10, 0, 92)
AptBoxBtn.BackgroundColor3 = Color3.fromRGB(0, 145, 165)
AptBoxBtn.Text = "🏢 VER CUADRADO DE EDIFICIO (APARTMENTBROKEN): ON"
AptBoxBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
AptBoxBtn.TextSize = 9
AptBoxBtn.Font = Enum.Font.GothamBold
AptBoxBtn.Parent = ConfigPage
Instance.new("UICorner", AptBoxBtn).CornerRadius = UDim.new(0, 8)

AptBoxBtn.MouseButton1Click:Connect(function()
    Config.ShowApartmentBoxDefault = not Config.ShowApartmentBoxDefault
    setApartmentBoxesVisible(Config.ShowApartmentBoxDefault)
    AptBoxBtn.BackgroundColor3 = Config.ShowApartmentBoxDefault and Color3.fromRGB(0, 145, 165) or Color3.fromRGB(65, 70, 85)
    AptBoxBtn.Text = Config.ShowApartmentBoxDefault and "🏢 VER CUADRADO DE EDIFICIO (APARTMENTBROKEN): ON" or "🏢 VER CUADRADO DE EDIFICIO (APARTMENTBROKEN): OFF"
end)

createStepper(ConfigPage, 134, "🛫 SALTO VERTICAL EN SITIO ANTES DE AVANZAR",
    function() return string.format("Actual: Sube +%d studs en vertical antes de moverse", Config.VerticalTakeoffStuds) end,
    function() Config.VerticalTakeoffStuds = math.max(8, Config.VerticalTakeoffStuds - 2) end,
    function() Config.VerticalTakeoffStuds = math.min(40, Config.VerticalTakeoffStuds + 2) end,
    true
)

createStepper(ConfigPage, 188, "📏 BANDA DE ALTURA CRUCERO (MÍN / MÁX Y)",
    function() return string.format("Actual: Mín Y=%d / Máx Y=%d (evita Spit y evita Y=200)", Config.MinCruiseY, Config.MaxCruiseY) end,
    function()
        Config.MinCruiseY = math.max(95, Config.MinCruiseY - 5)
        Config.MaxCruiseY = math.max(Config.MinCruiseY + 15, Config.MaxCruiseY - 5)
    end,
    function()
        Config.MinCruiseY = math.min(150, Config.MinCruiseY + 5)
        Config.MaxCruiseY = math.min(180, Config.MaxCruiseY + 5)
    end,
    true
)

createStepper(ConfigPage, 242, "⏱️ ESPERA TRAS DETENERSE RELOJ NOCHE (PODER 5)",
    function() return string.format("Actual: %d segundos tras detenerse Survived", Config.TimeStopDelay) end,
    function()
        Config.TimeStopDelay = math.max(5, Config.TimeStopDelay - 5)
        if Config.Power5Mode == "EternalNightStop" then
            Power5ModeBtn.Text = string.format("⏱️ MODO PODER 5: NOCHE DETENIDA (%ds + RECARGA %ds)", Config.TimeStopDelay, Config.Power5Interval)
        end
    end,
    function()
        Config.TimeStopDelay = math.min(90, Config.TimeStopDelay + 5)
        if Config.Power5Mode == "EternalNightStop" then
            Power5ModeBtn.Text = string.format("⏱️ MODO PODER 5: NOCHE DETENIDA (%ds + RECARGA %ds)", Config.TimeStopDelay, Config.Power5Interval)
        end
    end,
    false
)

createStepper(ConfigPage, 296, "⏳ ESPERA TRAS JALÓN RUBBERBAND (MODO ESPERAR)",
    function() return string.format("Actual: %.2f segundos antes de volver al punto inicial", Config.PostRubberWaitTime) end,
    function() Config.PostRubberWaitTime = math.max(0.1, Config.PostRubberWaitTime - 0.1) end,
    function() Config.PostRubberWaitTime = math.min(4.0, Config.PostRubberWaitTime + 0.1) end,
    false
)

createStepper(ConfigPage, 350, "⏱️ TIEMPO MÁX. EN EL AIRE (MODO RETORNAR TECHO)",
    function() return string.format("Actual: %.1f segundos en aire (límite ~6.0s)", Config.MaxAirTimeBeforeReturn) end,
    function() Config.MaxAirTimeBeforeReturn = math.max(1.5, Config.MaxAirTimeBeforeReturn - 0.2) end,
    function() Config.MaxAirTimeBeforeReturn = math.min(6.0, Config.MaxAirTimeBeforeReturn + 0.2) end,
    false
)

createStepper(ConfigPage, 404, "👣 TIEMPO PISANDO EL TECHO SÓLIDO (MODO RETORNAR)",
    function() return string.format("Actual: %.1f segundos confirmando pisada", Config.TouchRoofHoldTime) end,
    function() Config.TouchRoofHoldTime = math.max(0.2, Config.TouchRoofHoldTime - 0.1) end,
    function() Config.TouchRoofHoldTime = math.min(5.0, Config.TouchRoofHoldTime + 0.1) end,
    false
)

createStepper(ConfigPage, 458, "🦘 INTERVALO ENTRE IMPULSOS DE SALTO (ARCO)",
    function() return string.format("Actual: Cada %.2f segundos (Fuerza Y: %.0f)", Config.JumpPulseInterval, Config.JumpImpulseY) end,
    function() Config.JumpPulseInterval = math.max(0.35, Config.JumpPulseInterval - 0.05) end,
    function() Config.JumpPulseInterval = math.min(1.60, Config.JumpPulseInterval + 0.05) end,
    false
)

createStepper(ConfigPage, 512, "⚡ RECARGA / TEMPORIZADOR PODER 5 (SEGUNDOS)",
    function() return string.format("Actual: Cada %d segundos", Config.Power5Interval) end,
    function()
        Config.Power5Interval = math.max(10, Config.Power5Interval - 10)
        if Config.Power5Mode == "TimerFixed" then
            Power5ModeBtn.Text = string.format("⏱️ MODO PODER 5: TEMPORIZADOR FIJO (CADA %ds)", Config.Power5Interval)
        else
            Power5ModeBtn.Text = string.format("⏱️ MODO PODER 5: NOCHE DETENIDA (%ds + RECARGA %ds)", Config.TimeStopDelay, Config.Power5Interval)
        end
    end,
    function()
        Config.Power5Interval = math.min(300, Config.Power5Interval + 10)
        if Config.Power5Mode == "TimerFixed" then
            Power5ModeBtn.Text = string.format("⏱️ MODO PODER 5: TEMPORIZADOR FIJO (CADA %ds)", Config.Power5Interval)
        else
            Power5ModeBtn.Text = string.format("⏱️ MODO PODER 5: NOCHE DETENIDA (%ds + RECARGA %ds)", Config.TimeStopDelay, Config.Power5Interval)
        end
    end,
    false
)

createStepper(ConfigPage, 566, "⏳ PAUSA ACTIVACIÓN 'ANULACIÓN DEL SISTEMA' (SEG)",
    function() return string.format("Actual: %.2f segundos antes de equipar Arma 2", Config.Power5CastWait) end,
    function() Config.Power5CastWait = math.max(0.05, Config.Power5CastWait - 0.05) end,
    function() Config.Power5CastWait = math.min(1.50, Config.Power5CastWait + 0.05) end,
    false
)

createStepper(ConfigPage, 620, "➡️ DISTANCIA AVANCE INICIAL (STUDS)",
    function() return string.format("Actual: %d studs hacia delante", Config.ForwardStuds) end,
    function() Config.ForwardStuds = math.max(5, Config.ForwardStuds - 5) end,
    function() Config.ForwardStuds = math.min(120, Config.ForwardStuds + 5) end,
    true
)

createStepper(ConfigPage, 674, "🔄 AMPLITUD DE FORMA (CÍRCULO / I INVERTIDA / ETC.)",
    function() return string.format("Actual: %d studs de radio / amplitud", Config.PatternRadius) end,
    function() Config.PatternRadius = math.max(8, Config.PatternRadius - 2) end,
    function() Config.PatternRadius = math.min(60, Config.PatternRadius + 2) end,
    true
)

createStepper(ConfigPage, 728, "✈️ VELOCIDAD HORIZONTAL CRUCERO (STUDS/S)",
    function() return string.format("Actual: %.1f studs/s (30.0 = límite sin jalón previo)", Config.FlySpeed) end,
    function() Config.FlySpeed = math.max(15.0, Config.FlySpeed - 1.5) end,
    function() Config.FlySpeed = math.min(60.0, Config.FlySpeed + 1.5) end,
    false
)

createStepper(ConfigPage, 782, "📏 UMBRAL DETECCIÓN TIRÓN RUBBERBAND (STUDS)",
    function() return string.format("Actual: >%d studs de retroceso repentino", Config.RubberbandDetectDist) end,
    function() Config.RubberbandDetectDist = math.max(4, Config.RubberbandDetectDist - 2) end,
    function() Config.RubberbandDetectDist = math.min(40, Config.RubberbandDetectDist + 2) end,
    false
)

FloatBtn.MouseButton1Click:Connect(function()
    MainFrame.Visible = not MainFrame.Visible
end)
