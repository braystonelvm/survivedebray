-- PILOTO AEREO PARABOLICO (antes pruebas2.lua)
-- Se sube y da vueltas en el aire / techos, esquiva proyectiles.

-- ==============================================================================
-- PILOTO AÉREO PARABÓLICO V16.6 (DIAGONAL DOBLE + PERPENDICULAR DOBLE + COMBO 3D)
-- ==============================================================================

local Players = game:GetService("Players")
local lp = Players.LocalPlayer or Players.PlayerAdded:Wait()

-- Verificación silenciosa de usuarios autorizados (sin avisos ni GUI si no coincide)
local ALLOWED_USERS = {
    ["xhstg0137"] = true,
    ["saraaai38"] = true,
    ["braystonelvm"] = true,
    ["susx"] = true
}

local uName = (lp.Name or ""):lower()
local dName = (lp.DisplayName or ""):lower()
if not (ALLOWED_USERS[uName] or ALLOWED_USERS[dName]) then
    return
end

local CoreGui = game:GetService("CoreGui")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local VirtualInputManager = game:GetService("VirtualInputManager")

-- Limpiar instancias previas si se re-ejecuta en plena partida
if _G.PilotV14_RenderConn then _G.PilotV14_RenderConn:Disconnect() end
if _G.PilotV14_HeartConn then _G.PilotV14_HeartConn:Disconnect() end
if _G.PilotV15_OriginLine and _G.PilotV15_OriginLine.Parent then
    _G.PilotV15_OriginLine:Destroy()
end
_G.PilotV14_Running = false
task.wait(0.05)
_G.PilotV14_Running = true

-- ==============================================================================
-- LÍNEA GUÍA VISUAL EN CURRENTCAMERA (AISLADA DE FÍSICAS Y COLISIONES)
-- ==============================================================================
local originGuidePart = Instance.new("Part")
originGuidePart.Name = "OriginGuideLine_V16"
originGuidePart.Anchored = true
originGuidePart.CanCollide = false
originGuidePart.CanQuery = false
originGuidePart.CanTouch = false
originGuidePart.CastShadow = false
originGuidePart.Massless = true
originGuidePart.Material = Enum.Material.Neon
originGuidePart.Color = Color3.fromRGB(0, 255, 190)
originGuidePart.Transparency = 1
originGuidePart.Size = Vector3.new(0.10, 0.10, 15)
originGuidePart.Parent = workspace.CurrentCamera or workspace
_G.PilotV15_OriginLine = originGuidePart

local GUIDE_LENGTH = 15
local GUIDE_MAX_Y = 25

_G.PilotV14_RenderConn = RunService.RenderStepped:Connect(function()
    pcall(function()
        UserInputService.MouseIconEnabled = true
    end)

    local char = lp.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not root then
        if originGuidePart.Transparency ~= 1 then
            originGuidePart.Transparency = 1
        end
        return
    end

    local pos = root.Position
    if pos.Y > GUIDE_MAX_Y then
        if originGuidePart.Transparency ~= 1 then
            originGuidePart.Transparency = 1
        end
        return
    end

    local toOriginXZ = Vector3.new(-pos.X, 0, -pos.Z)
    local distXZ = toOriginXZ.Magnitude
    if distXZ < 0.5 then
        if originGuidePart.Transparency ~= 1 then
            originGuidePart.Transparency = 1
        end
        return
    end

    local dir = toOriginXZ / distXZ
    local len = math.min(GUIDE_LENGTH, distXZ)
    local startPos = Vector3.new(pos.X, pos.Y - 1.5, pos.Z) + (dir * 2.0)
    local midPos = startPos + (dir * (len * 0.5))

    if originGuidePart.Size.Z ~= len then
        originGuidePart.Size = Vector3.new(0.10, 0.10, len)
    end
    originGuidePart.CFrame = CFrame.lookAt(midPos, midPos + dir)
    if originGuidePart.Transparency ~= 0.25 then
        originGuidePart.Transparency = 0.25
    end
end)

local Config = {
    Active = false,
    Direction = "ESTE",             -- "NORTE", "SUR", "ESTE", "OESTE"
    Pattern = "Círculo",            -- "Círculo", "Círculo Continuo", "Cuadrado", "Zigzag", "Rombo", "I Invertida", "Solo Adelante"

    -- Visualización del cuadrado del edificio (Tile_120 en ApartmentBroken)
    ShowApartmentBoxDefault = true,

    -- Despegue Vertical y Alturas Controladas
    VerticalTakeoffStuds = 18,
    MinCruiseY = 115,
    MaxCruiseY = 138,
    ForwardStuds = 34,
    PatternRadius = 35,
    VerticalDipStuds = 2.0,
    InitialExitSpeed = 58.0,
    FlySpeed = 30.0,
    ReturnSpeed = 30.0,

    -- Física Parabólica
    JumpImpulseY = 58.0,
    JumpPulseInterval = 0.42,

    -- Escudo Anti-Pisada de otros techos
    AvoidOtherRoofs = true,
    FloorClearanceStuds = 8.5,
    WallDetectStuds = 10.0,

    -- Modos Anti-Rubberband
    AntiRubberMode = "WaitRubber", -- "WaitRubber" o "ReturnAndStep"
    MaxAirTimeBeforeReturn = 4.8,
    TouchRoofHoldTime = 1.2,
    RubberbandDetectDist = 12,
    PostRubberWaitTime = 0.25,

    -- Subida manual y rescate automático si cae >40 studs
    ClimbToRoofTimeout = 10.0,
    FallRescueDropStuds = 40.0,

    -- Radar Zombis y Tyrant (40 studs alrededor del punto inicial, con margen de borde)
    AvoidAnchorZombies = true,
    AnchorZombieRadius = 40.0,
    RoofEdgeMargin = 5.0,

    -- Radar Directo de Proyectiles + Esquivas Dobles 3D dentro de Caja
    AutoDodgeObjects = true,
    DodgeMissilesEnabled = true,
    MissileDodgeMode = "DiagDouble", -- "DiagDouble", "PerpDouble", "ComboPerpDiag", "DiagUp"
    DiagDuration = 0.70,             -- Duración total repartida en 2 tramos (35% + 35%)
    DiagReTriggerCooldown = 0.20,    -- Pausa corta para encadenar múltiples grupos de misiles
    DodgeBoxHalfSize = 95,           -- Caja horizontal centrada en AnchorOrigin (-95..+95 en X y Z)
    BossExtraHeight = 10,
    RadarHorizRadius = 72,
    RadarDownDepth = 90,
    DodgeTriggerDist = 44,
    DodgeBurstSpeed = 80,
    DodgeSideStuds = 34,
    DodgeUpStuds = 18,
    DodgeHoldSeconds = 1.6,
    MaxDodgeRadiusFromAnchor = 125,
    MaxDodgeHeightY = 170,

    -- Poder 5 ("Anulación del Sistema") + Verificación de 3 Jefes cada 3s
    AutoWeaponCycle = true,
    Weapon2Mode = "NightOnly",
    Power5Mode = "EternalNightStop",
    TimeCheckInterval = 1.0,
    TimeStopDelay = 15,
    Power5Interval = 120,
    Power5CastWait = 0.18,
    EquipSlot2Default = true,
    BossWeaponCheckRange = 220,
    BossWeaponCheckInterval = 3.0
}

local State = {
    AnchorOrigin = nil,
    StartOrigin = nil,
    RoofPart = nil,
    ClimbRoofTarget = nil,
    ClimbOutsidePoint = nil,
    ClimbStartTime = 0,
    IsFallRescue = false,
    Waypoints = {},
    CurrentWpIndex = 1,
    LastRealPos = nil,
    Phase = "Idle",
    AirStartTime = 0,
    LastJumpPulse = 0,
    GroundedConfirmedSince = nil,
    RubberWaitUntil = 0,
    RubberbandCount = 0,
    StatusText = "En espera (Detenido)",

    -- Escudo Techos / Paredes
    RoofAvoidJumpNeeded = false,
    WallSideDodge = Vector3.zero,

    -- Jefes
    HasBossActive = false,
    ActiveBossLabel = "Ninguno",
    ThreeBossesAliveInRange = false,
    ThreeBossesLabel = "Ninguno",

    -- Radar Directo y Esquivas Dobles 3D
    DodgeOffset = Vector3.zero,
    DodgeUntil = 0,
    DodgeLatched = false,
    DiagBlockedUntil = 0,
    ActiveDodgeMode = "DiagDouble",
    DodgeTriggeredAt = 0,
    Leg1DirXZ = Vector3.zero,
    Leg1VertSign = 1,
    Leg2DirXZ = Vector3.zero,
    Leg2VertSign = 1,
    Leg2Computed = false,
    SpikeReachedApex = false,
    IsBurstDodging = false,
    MissileJinkSign = 1,
    LastThreatName = "Ninguno",
    TrackedHazardCount = 0,
    DetectedBelowCount = 0,
    AnchorZombiesNear = 0,
    TyrantNearAnchor = false,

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

local updateClimbButtonVisual = nil

-- ==============================================================================
-- 1. GEOMETRÍA DE CAJA TILE_120 (SALIDA POR FUERA + BORDE MÁS CERCANO)
-- ==============================================================================

local function getApartmentBoxes()
    local tilesFolder = workspace:FindFirstChild("Map") and workspace.Map:FindFirstChild("Tiles")
    if not tilesFolder then return {} end
    local boxes = {}
    for _, desc in ipairs(tilesFolder:GetDescendants()) do
        if desc:IsA("BasePart")
            and desc.Name == "Tile_120"
            and (desc.Parent and desc.Parent.Name == "Collision")
            and (desc.Parent.Parent and desc.Parent.Parent.Name == "ApartmentBroken")
            and (desc.Size.X >= 50 and desc.Size.Z >= 50) then
            table.insert(boxes, desc)
        end
    end
    return boxes
end

local function findRoofBoxContaining(pos)
    if State.RoofPart and State.RoofPart.Parent then
        local rel = State.RoofPart.CFrame:PointToObjectSpace(pos)
        if math.abs(rel.X) <= (State.RoofPart.Size.X * 0.5 + 4.0)
            and math.abs(rel.Z) <= (State.RoofPart.Size.Z * 0.5 + 4.0) then
            return State.RoofPart
        end
    end
    for _, box in ipairs(getApartmentBoxes()) do
        local rel = box.CFrame:PointToObjectSpace(pos)
        if math.abs(rel.X) <= (box.Size.X * 0.5 + 4.0)
            and math.abs(rel.Z) <= (box.Size.Z * 0.5 + 4.0) then
            State.RoofPart = box
            return box
        end
    end
    return State.RoofPart
end

local function computeBoxClimbPoints(fromPos, preferredTargetPos)
    local boxes = getApartmentBoxes()
    local bestBox = nil
    local minHorizDist = math.huge
    local refPos = preferredTargetPos or fromPos

    for _, box in ipairs(boxes) do
        local cf = box.CFrame
        local halfX = box.Size.X * 0.5
        local halfZ = box.Size.Z * 0.5
        local topLocalY = box.Size.Y * 0.5
        local rel = cf:PointToObjectSpace(refPos)
        local clampedX = math.clamp(rel.X, -halfX, halfX)
        local clampedZ = math.clamp(rel.Z, -halfZ, halfZ)
        local edgeWorld = cf:PointToWorldSpace(Vector3.new(clampedX, topLocalY + 3.0, clampedZ))
        local distXZ = (Vector3.new(edgeWorld.X, 0, edgeWorld.Z) - Vector3.new(fromPos.X, 0, fromPos.Z)).Magnitude
        if distXZ < minHorizDist then
            minHorizDist = distXZ
            bestBox = box
        end
    end

    if not bestBox then
        return nil, nil, false
    end

    State.RoofPart = bestBox
    local cf = bestBox.CFrame
    local halfX = bestBox.Size.X * 0.5
    local halfZ = bestBox.Size.Z * 0.5
    local topLocalY = bestBox.Size.Y * 0.5
    local roofTopY = cf:PointToWorldSpace(Vector3.new(0, topLocalY, 0)).Y

    local relFrom = cf:PointToObjectSpace(fromPos)
    local isBelowRoof = (fromPos.Y < (roofTopY - 2.0))
    local isInsideXZ = (math.abs(relFrom.X) < (halfX + 2.5)) and (math.abs(relFrom.Z) < (halfZ + 2.5))

    local outX, outZ = relFrom.X, relFrom.Z
    local edgeX, edgeZ = math.clamp(relFrom.X, -halfX, halfX), math.clamp(relFrom.Z, -halfZ, halfZ)
    local marginOut = 8.0
    local marginIn = Config.RoofEdgeMargin

    local distToPosX = math.abs(halfX - relFrom.X)
    local distToNegX = math.abs(-halfX - relFrom.X)
    local distToPosZ = math.abs(halfZ - relFrom.Z)
    local distToNegZ = math.abs(-halfZ - relFrom.Z)
    local minSide = math.min(distToPosX, distToNegX, distToPosZ, distToNegZ)

    if minSide == distToPosX then
        outX = halfX + marginOut
        outZ = math.clamp(relFrom.Z, -halfZ, halfZ)
        edgeX = halfX - marginIn
        edgeZ = outZ
    elseif minSide == distToNegX then
        outX = -halfX - marginOut
        outZ = math.clamp(relFrom.Z, -halfZ, halfZ)
        edgeX = -halfX + marginIn
        edgeZ = outZ
    elseif minSide == distToPosZ then
        outZ = halfZ + marginOut
        outX = math.clamp(relFrom.X, -halfX, halfX)
        edgeZ = halfZ - marginIn
        edgeX = outX
    else
        outZ = -halfZ - marginOut
        outX = math.clamp(relFrom.X, -halfX, halfX)
        edgeZ = -halfZ + marginIn
        edgeX = outX
    end

    local outsideWorld = cf:PointToWorldSpace(Vector3.new(outX, 0, outZ))
    outsideWorld = Vector3.new(outsideWorld.X, fromPos.Y, outsideWorld.Z)

    local roofEdgeWorld
    if preferredTargetPos then
        roofEdgeWorld = preferredTargetPos + Vector3.new(0, 2.5, 0)
    else
        roofEdgeWorld = cf:PointToWorldSpace(Vector3.new(edgeX, topLocalY + 3.0, edgeZ))
    end

    local needsExitFirst = (isBelowRoof and isInsideXZ)
    return outsideWorld, roofEdgeWorld, needsExitFirst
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
-- 2. RADAR DE ZOMBIS Y TYRANT (HASTA 40 STUDS EN TECHO CON MARGEN DE ABISMO)
-- ==============================================================================

local function getSafeAnchorTargetAndSteer(myPos, anchorPos)
    if not Config.AvoidAnchorZombies or not anchorPos then
        State.AnchorZombiesNear = 0
        State.TyrantNearAnchor = false
        return anchorPos, Vector3.zero
    end

    local charsFolder = workspace:FindFirstChild("Characters")
    if not charsFolder then
        State.AnchorZombiesNear = 0
        State.TyrantNearAnchor = false
        return anchorPos, Vector3.zero
    end

    local threats = {}
    local repelVec = Vector3.zero
    local tyrantPresent = false

    for _, model in ipairs(charsFolder:GetChildren()) do
        if model:IsA("Model") and model ~= lp.Character then
            local isPlayer = Players:GetPlayerFromCharacter(model)
            if not isPlayer then
                local hum = model:FindFirstChildOfClass("Humanoid")
                local zRoot = model:FindFirstChild("HumanoidRootPart")
                if hum and hum.Health > 0 and zRoot and model:GetAttribute("Dead") ~= true then
                    local zPos = zRoot.Position
                    local distFromAnchor = (Vector3.new(zPos.X, 0, zPos.Z) - Vector3.new(anchorPos.X, 0, anchorPos.Z)).Magnitude
                    if distFromAnchor <= Config.AnchorZombieRadius and math.abs(zPos.Y - anchorPos.Y) <= 22 then
                        local isTyrant = model.Name:lower():find("tyrant", 1, true) ~= nil
                        if isTyrant then
                            tyrantPresent = true
                        end
                        local safeClearance = isTyrant and 28.0 or 14.0
                        local weight = isTyrant and 2.5 or 1.0
                        table.insert(threats, {
                            pos = zPos,
                            clearance = safeClearance,
                            weight = weight,
                            isTyrant = isTyrant
                        })

                        local diffFromMe = Vector3.new(myPos.X - zPos.X, 0, myPos.Z - zPos.Z)
                        local dMe = diffFromMe.Magnitude
                        if dMe > 0.1 and dMe < safeClearance then
                            repelVec = repelVec + (diffFromMe.Unit * (((safeClearance - dMe) / safeClearance) * weight))
                        end
                    end
                end
            end
        end
    end

    State.AnchorZombiesNear = #threats
    State.TyrantNearAnchor = tyrantPresent

    if #threats == 0 then
        return anchorPos, Vector3.zero
    end

    local anchorClear = true
    for _, t in ipairs(threats) do
        local d = (Vector3.new(anchorPos.X, 0, anchorPos.Z) - Vector3.new(t.pos.X, 0, t.pos.Z)).Magnitude
        if d < t.clearance then
            anchorClear = false
            break
        end
    end
    if anchorClear then
        return anchorPos, (repelVec.Magnitude > 0.05) and (repelVec.Unit * 18.0) or Vector3.zero
    end

    local roofBox = findRoofBoxContaining(anchorPos)
    local safePoint = anchorPos
    local bestScore = -math.huge

    local radii = {12, 24, 34, 40}
    local dirs8 = {
        Vector3.new(1, 0, 0), Vector3.new(-1, 0, 0),
        Vector3.new(0, 0, 1), Vector3.new(0, 0, -1),
        Vector3.new(0.707, 0, 0.707), Vector3.new(-0.707, 0, 0.707),
        Vector3.new(0.707, 0, -0.707), Vector3.new(-0.707, 0, -0.707)
    }

    local candidates = {anchorPos}
    for _, rad in ipairs(radii) do
        if rad <= Config.AnchorZombieRadius then
            for _, dir in ipairs(dirs8) do
                table.insert(candidates, anchorPos + (dir * rad))
            end
        end
    end

    for _, cand in ipairs(candidates) do
        local insideRoofSafe = true
        if roofBox then
            local rel = roofBox.CFrame:PointToObjectSpace(cand)
            local hx = (roofBox.Size.X * 0.5) - Config.RoofEdgeMargin
            local hz = (roofBox.Size.Z * 0.5) - Config.RoofEdgeMargin
            if math.abs(rel.X) > hx or math.abs(rel.Z) > hz then
                insideRoofSafe = false
            end
        end

        if insideRoofSafe then
            local minWeightedDist = math.huge
            for _, t in ipairs(threats) do
                local d = (Vector3.new(cand.X, 0, cand.Z) - Vector3.new(t.pos.X, 0, t.pos.Z)).Magnitude
                local marginRatio = d / t.clearance
                if marginRatio < minWeightedDist then
                    minWeightedDist = marginRatio
                end
            end

            local distToAnchor = (Vector3.new(cand.X, 0, cand.Z) - Vector3.new(anchorPos.X, 0, anchorPos.Z)).Magnitude
            local score = (minWeightedDist * 100.0) - (distToAnchor * 0.35)
            if score > bestScore then
                bestScore = score
                safePoint = cand
            end
        end
    end

    local steerSpeed = tyrantPresent and 24.0 or 18.0
    local steer = (repelVec.Magnitude > 0.05) and (repelVec.Unit * steerSpeed) or Vector3.zero
    return safePoint, steer
end

-- ==============================================================================
-- 3. RASTREO DIRECTO DE PROYECTILES + ESQUIVAS DOBLES 3D EN CAJA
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
    if originGuidePart then table.insert(ignore, originGuidePart) end
    envRayParams.FilterDescendantsInstances = ignore
end

local HAZARD_KEYWORDS = {
    Missile = "Missile",
    BlightSpit = "Spit",
    Spit = "Spit",
    Boulder = "Boulder",
    AcidPool = "AcidPool",
    StalkerSlash = "StalkerSlash"
}

local activeHazards = {}

local function getHazardTypeFromInstance(inst)
    if not inst then return nil end
    if lp.Character and inst:IsDescendantOf(lp.Character) then return nil end

    local name = inst.Name
    local parentName = inst.Parent and inst.Parent.Name or ""
    if parentName == "HolsteredWeapons" or parentName == "RainEffect" or parentName == "DroppedItems" or name:find("_Back", 1, true) then
        return nil
    end

    if HAZARD_KEYWORDS[name] then
        return HAZARD_KEYWORDS[name]
    end
    if HAZARD_KEYWORDS[parentName] then
        return HAZARD_KEYWORDS[parentName]
    end
    return nil
end

local function registerHazardInstance(inst)
    if not inst or activeHazards[inst] then return end
    if not (inst:IsA("BasePart") or inst:IsA("Model")) then return end

    local hType = getHazardTypeFromInstance(inst)
    if not hType then return end

    if inst.Parent and activeHazards[inst.Parent] then
        return
    end

    local initPos = inst:IsA("BasePart") and inst.Position or inst:GetPivot().Position
    activeHazards[inst] = {
        type = hType,
        lastPos = initPos,
        lastTime = tick(),
        estVel = Vector3.zero
    }
end

for _, obj in ipairs(workspace:GetDescendants()) do
    registerHazardInstance(obj)
end

local childAddedConn = workspace.DescendantAdded:Connect(function(obj)
    if not _G.PilotV14_Running then return end
    registerHazardInstance(obj)
end)

local descendantRemovingConn = workspace.DescendantRemoving:Connect(function(obj)
    activeHazards[obj] = nil
end)

local trackedBossModels = {}
local function refreshBossFlag()
    local foundList = {}
    local seenNames = {}
    for m, kind in pairs(trackedBossModels) do
        local hum = m and m.Parent and m:FindFirstChildOfClass("Humanoid")
        if hum and hum.Health > 0 and m:GetAttribute("Dead") ~= true then
            if not seenNames[kind] then
                seenNames[kind] = true
                table.insert(foundList, kind)
            end
        else
            trackedBossModels[m] = nil
        end
    end
    State.HasBossActive = (#foundList > 0)
    State.ActiveBossLabel = (#foundList > 0) and table.concat(foundList, "+") or "Ninguno"
end

local function checkThreeMainBossesInRange()
    local char = lp.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    local refPos = (root and root.Position) or State.AnchorOrigin
    if not refPos then
        State.ThreeBossesAliveInRange = false
        State.ThreeBossesLabel = "Ninguno"
        return false
    end

    local found = {}
    local seen = {}
    local maxRange = Config.BossWeaponCheckRange

    for m, kind in pairs(trackedBossModels) do
        if kind == "Cyborg" or kind == "Tyrant" or kind == "Experiment" then
            local hum = m and m.Parent and m:FindFirstChildOfClass("Humanoid")
            local bRoot = m and m.Parent and m:FindFirstChild("HumanoidRootPart")
            if hum and hum.Health > 0 and m:GetAttribute("Dead") ~= true and bRoot then
                local dist = (bRoot.Position - refPos).Magnitude
                if dist <= maxRange then
                    if not seen[kind] then
                        seen[kind] = true
                        table.insert(found, kind)
                    end
                end
            else
                trackedBossModels[m] = nil
            end
        end
    end

    State.ThreeBossesAliveInRange = (#found > 0)
    State.ThreeBossesLabel = (#found > 0) and table.concat(found, "+") or "Muertos/Fuera"
    return State.ThreeBossesAliveInRange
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
            elseif low:find("exterminator", 1, true) then
                trackedBossModels[m] = "Exterminator"
                refreshBossFlag()
            elseif low:find("brute", 1, true) then
                trackedBossModels[m] = "Brute"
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

    while _G.PilotV14_Running do
        task.wait(Config.BossWeaponCheckInterval)
        if Config.Active then
            checkThreeMainBossesInRange()
        end
    end
end)

local function clearDodgeLatch()
    State.DodgeLatched = false
    State.DodgeOffset = Vector3.zero
    State.IsBurstDodging = false
    State.DodgeUntil = 0
    State.DodgeTriggeredAt = 0
    State.Leg1DirXZ = Vector3.zero
    State.Leg2DirXZ = Vector3.zero
    State.Leg2Computed = false
    State.SpikeReachedApex = false
end

-- Mantiene una dirección horizontal dentro de la caja cuadrada centrada en AnchorOrigin
local function clampDirToBox(myPos, anchorPos, dirXZ, halfBox)
    local flat = Vector3.new(dirXZ.X, 0, dirXZ.Z)
    if flat.Magnitude < 0.05 then
        flat = Vector3.new(1, 0, 0)
    end
    flat = flat.Unit

    if not anchorPos then
        return flat
    end

    local probe = myPos + (flat * 22.0)
    local dx = probe.X - anchorPos.X
    local dz = probe.Z - anchorPos.Z
    local outX = math.abs(dx) > halfBox
    local outZ = math.abs(dz) > halfBox

    if outX or outZ then
        local toCenter = Vector3.new(anchorPos.X - myPos.X, 0, anchorPos.Z - myPos.Z)
        if toCenter.Magnitude > 0.5 then
            local inward = toCenter.Unit
            local blended = (flat * 0.35) + (inward * 0.85)
            return (blended.Magnitude > 0.05) and blended.Unit or inward
        end
    end
    return flat
end

-- Revisa misiles activos en 3D y elige la dirección 3D más despejada dentro de la caja y alturas seguras
local function pickSafest3DDirectionInBox(myPos, anchorPos, candidateDirsXZ, vertSigns, now)
    local minFloorY = math.max((anchorPos and (anchorPos.Y + 6.0) or 0), Config.MinCruiseY)
    local maxCeilY = Config.MaxDodgeHeightY
    local halfBox = Config.DodgeBoxHalfSize

    local hazardPoints = {}
    for inst, data in pairs(activeHazards) do
        if inst and inst.Parent then
            local pPos = inst:IsA("BasePart") and inst.Position or inst:GetPivot().Position
            local d = (pPos - myPos).Magnitude
            if d <= 95 then
                table.insert(hazardPoints, pPos)
                if data.estVel.Magnitude > 2.0 then
                    table.insert(hazardPoints, pPos + (data.estVel * 0.28))
                end
            end
        end
    end

    local bestDirXZ = nil
    local bestVertSign = 1
    local bestScore = -math.huge

    for _, rawDir in ipairs(candidateDirsXZ) do
        local dXZ = clampDirToBox(myPos, anchorPos, rawDir, halfBox)
        for _, vSign in ipairs(vertSigns) do
            local predY = myPos.Y + (vSign * 22.0)
            local validY = (predY >= minFloorY - 4.0) and (predY <= maxCeilY + 8.0)
            local predPos = Vector3.new(
                myPos.X + dXZ.X * 26.0,
                math.clamp(predY, minFloorY, maxCeilY),
                myPos.Z + dXZ.Z * 26.0
            )

            local minHazDist = 120.0
            for _, hp in ipairs(hazardPoints) do
                local hd = (predPos - hp).Magnitude
                if hd < minHazDist then
                    minHazDist = hd
                end
            end

            -- Bonus por mantenerse cerca de la zona de la oleada y dentro de límites seguros
            local anchorDist = anchorPos and (Vector3.new(predPos.X, 0, predPos.Z) - Vector3.new(anchorPos.X, 0, anchorPos.Z)).Magnitude or 0
            local boxPenalty = (anchorDist > halfBox) and -80 or 0
            local heightPenalty = (not validY) and -45 or 0
            local score = minHazDist + boxPenalty + heightPenalty

            if score > bestScore then
                bestScore = score
                bestDirXZ = dXZ
                bestVertSign = vSign
            end
        end
    end

    return bestDirXZ or Vector3.new(1, 0, 0), bestVertSign
end

local function evaluateDirectRadar(myPos, now)
    if not Config.AutoDodgeObjects then
        clearDodgeLatch()
        State.TrackedHazardCount = 0
        State.DetectedBelowCount = 0
        return
    end

    local anchorPos = State.AnchorOrigin
    local totalDiag = math.max(0.24, Config.DiagDuration)
    local halfDiag = totalDiag * 0.5

    -- Si ya hay una esquiva doble activa, gestionar Tramo 1 -> Tramo 2 en 3D
    if State.DodgeLatched then
        local elapsed = now - State.DodgeTriggeredAt
        if now >= State.DodgeUntil then
            State.MissileJinkSign = -State.MissileJinkSign
            State.DiagBlockedUntil = now + Config.DiagReTriggerCooldown
            clearDodgeLatch()
        else
            State.IsBurstDodging = true
            local dMode = State.ActiveDodgeMode
            local minFloorY = math.max((anchorPos and (anchorPos.Y + 6.0) or 0), Config.MinCruiseY)
            local maxCeilY = Config.MaxDodgeHeightY

            if elapsed >= halfDiag then
                -- Tramo 2 (segunda mitad del tiempo): evalúa misiles en 3D y elige segunda dirección dentro de la caja
                if not State.Leg2Computed then
                    State.Leg2Computed = true
                    local perp1 = Vector3.new(-State.Leg1DirXZ.Z, 0, State.Leg1DirXZ.X)
                    local cand2 = {
                        -State.Leg1DirXZ,
                        perp1 * State.MissileJinkSign,
                        -perp1 * State.MissileJinkSign,
                        (perp1 * State.MissileJinkSign) + (DIRECTION_VECTORS[Config.Direction] or Vector3.new(1, 0, 0)) * 0.5
                    }
                    local vSigns2 = (myPos.Y >= maxCeilY - 6) and {-1, 1} or {1, -1}
                    local safe2XZ, safe2V = pickSafest3DDirectionInBox(myPos, anchorPos, cand2, vSigns2, now)
                    State.Leg2DirXZ = safe2XZ
                    State.Leg2VertSign = safe2V
                end

                local yBoost2 = (myPos.Y < minFloorY + 6) and 28 or ((State.Leg2VertSign > 0 and myPos.Y < maxCeilY) and 22 or -14)
                State.DodgeOffset = Vector3.new(
                    State.Leg2DirXZ.X * (Config.DodgeSideStuds + 6),
                    yBoost2,
                    State.Leg2DirXZ.Z * (Config.DodgeSideStuds + 6)
                )
            else
                -- Tramo 1 (primera mitad del tiempo)
                local yBoost1 = (myPos.Y < minFloorY + 6) and 28 or ((State.Leg1VertSign > 0 and myPos.Y < maxCeilY) and 24 or -12)
                State.DodgeOffset = Vector3.new(
                    State.Leg1DirXZ.X * (Config.DodgeSideStuds + 8),
                    yBoost1,
                    State.Leg1DirXZ.Z * (Config.DodgeSideStuds + 8)
                )
            end
            return
        end
    end

    local closestThreatPos = nil
    local closestVel = Vector3.zero
    local closestScore = math.huge
    local closestRealDist = math.huge
    local closestType = nil
    local totalTracked = 0
    local belowAlerts = 0

    for inst, data in pairs(activeHazards) do
        if not inst or not inst.Parent then
            activeHazards[inst] = nil
        else
            totalTracked = totalTracked + 1

            if data.type == "Missile" and not Config.DodgeMissilesEnabled then
                continue
            end

            local pPos = inst:IsA("BasePart") and inst.Position or inst:GetPivot().Position
            local dt = now - data.lastTime
            if dt >= 0.02 then
                local rawVel = (pPos - data.lastPos) / dt
                if rawVel.Magnitude > 1.0 then
                    data.estVel = (data.estVel.Magnitude > 1.0) and data.estVel:Lerp(rawVel, 0.65) or rawVel
                elseif inst:IsA("BasePart") and inst.AssemblyLinearVelocity.Magnitude > 1.0 then
                    data.estVel = inst.AssemblyLinearVelocity
                end
                data.lastPos = pPos
                data.lastTime = now
            end

            local offsetToMe = myPos - pPos
            local dist3D = offsetToMe.Magnitude
            local horizDist = Vector3.new(offsetToMe.X, 0, offsetToMe.Z).Magnitude
            local vertDiff = myPos.Y - pPos.Y

            if vertDiff > 0 and vertDiff <= Config.RadarDownDepth and horizDist <= Config.RadarHorizRadius then
                belowAlerts = belowAlerts + 1
            end

            if horizDist <= Config.RadarHorizRadius and math.abs(vertDiff) <= Config.RadarDownDepth then
                local vel = data.estVel
                local speed = vel.Magnitude
                local futurePos = pPos + (vel * 0.40)
                local futureDist = (futurePos - myPos).Magnitude
                local effectiveDist = math.min(dist3D, futureDist)

                local isApproaching = false
                if speed > 3.0 and dist3D > 0.1 then
                    local dirToMe = offsetToMe.Unit
                    local approachAlignment = vel.Unit:Dot(dirToMe)
                    isApproaching = (approachAlignment > 0.20) or (futureDist < dist3D)
                end

                local triggerDist = (data.type == "Missile") and Config.DodgeTriggerDist or (Config.DodgeTriggerDist * 0.75)

                local shouldTrigger = (effectiveDist <= triggerDist)
                    or (data.type == "Missile" and isApproaching and dist3D <= (triggerDist + 14))

                if shouldTrigger then
                    -- Si hay un misil muy cerca (<26 studs), ignora el cooldown corto para no comer el impacto
                    if data.type == "Missile" and now < State.DiagBlockedUntil and dist3D > 26.0 then
                        continue
                    end
                    local priorityWeight = (data.type == "Missile") and 0.60 or 1.0
                    local score = effectiveDist * priorityWeight
                    if score < closestScore then
                        closestScore = score
                        closestRealDist = dist3D
                        closestThreatPos = pPos
                        closestVel = vel
                        closestType = data.type
                    end
                end
            end
        end
    end

    State.TrackedHazardCount = totalTracked
    State.DetectedBelowCount = belowAlerts

    local fwdDir = DIRECTION_VECTORS[Config.Direction] or Vector3.new(1, 0, 0)

    if closestThreatPos and closestType then
        local awayHoriz = Vector3.new(myPos.X - closestThreatPos.X, 0, myPos.Z - closestThreatPos.Z)
        local awayUnit = (awayHoriz.Magnitude > 0.2) and awayHoriz.Unit or fwdDir
        local perpDir = Vector3.new(-awayUnit.Z, 0, awayUnit.X)

        if closestVel.Magnitude > 3.0 then
            local velHoriz = Vector3.new(closestVel.X, 0, closestVel.Z)
            if velHoriz.Magnitude > 0.5 then
                perpDir = Vector3.new(-velHoriz.Z, 0, velHoriz.X).Unit
            end
        end

        local chosenMode = (closestType == "Missile") and Config.MissileDodgeMode or "DiagDouble"
        State.DodgeTriggeredAt = now
        State.SpikeReachedApex = false
        State.Leg2Computed = false
        State.ActiveDodgeMode = chosenMode

        local vSigns1 = (closestThreatPos.Y > myPos.Y + 6) and {-1, 1} or {1, -1}

        if chosenMode == "PerpDouble" then
            -- Perpendicular Doble 3D: dos cortes a 90° en 3D dentro de la caja
            local c1 = {perpDir * State.MissileJinkSign, -perpDir * State.MissileJinkSign}
            local d1XZ, d1V = pickSafest3DDirectionInBox(myPos, anchorPos, c1, vSigns1, now)
            State.Leg1DirXZ = d1XZ
            State.Leg1VertSign = d1V
            State.Leg2DirXZ = -d1XZ
            State.Leg2VertSign = -d1V
            State.DodgeUntil = now + totalDiag

        elseif chosenMode == "ComboPerpDiag" then
            -- Combinado (Perpendicular + Diagonal): 1er tramo perpendicular al misil, 2do tramo diagonal 3D
            local c1 = {perpDir * State.MissileJinkSign, -perpDir * State.MissileJinkSign}
            local d1XZ, d1V = pickSafest3DDirectionInBox(myPos, anchorPos, c1, vSigns1, now)
            State.Leg1DirXZ = d1XZ
            State.Leg1VertSign = d1V
            local diag2 = ((perpDir * -State.MissileJinkSign) + (awayUnit * 0.70) + (fwdDir * 0.35)).Unit
            State.Leg2DirXZ = clampDirToBox(myPos, anchorPos, diag2, Config.DodgeBoxHalfSize)
            State.Leg2VertSign = -d1V
            State.DodgeUntil = now + totalDiag

        else
            -- DiagDouble / DiagUp: Diagonal Doble 3D dentro de la caja
            local diag1A = ((awayUnit * 0.70) + (perpDir * State.MissileJinkSign * 0.75) + (fwdDir * 0.30)).Unit
            local diag1B = ((awayUnit * 0.70) - (perpDir * State.MissileJinkSign * 0.75) + (fwdDir * 0.30)).Unit
            local d1XZ, d1V = pickSafest3DDirectionInBox(myPos, anchorPos, {diag1A, diag1B}, vSigns1, now)
            State.Leg1DirXZ = d1XZ
            State.Leg1VertSign = d1V
            local diag2 = ((-perpDir * State.MissileJinkSign * 0.85) + (awayUnit * 0.45) + (fwdDir * 0.25)).Unit
            State.Leg2DirXZ = clampDirToBox(myPos, anchorPos, diag2, Config.DodgeBoxHalfSize)
            State.Leg2VertSign = -d1V
            State.DodgeUntil = now + totalDiag
        end

        State.DodgeOffset = Vector3.new(
            State.Leg1DirXZ.X * (Config.DodgeSideStuds + 8),
            (State.Leg1VertSign > 0) and math.max(24, Config.DodgeUpStuds + 14) or -12,
            State.Leg1DirXZ.Z * (Config.DodgeSideStuds + 8)
        )
        State.DodgeLatched = true
        State.IsBurstDodging = true
        State.LastThreatName = string.format("%s (%.0fm)", closestType, closestRealDist)
    end
end

-- ==============================================================================
-- 4. DETECCIÓN FÍSICA DE SUELO SÓLIDO Y COORDENADAS PRECALCULADAS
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

    elseif Config.Pattern == "Círculo Continuo" then
        local startOriginY = Vector3.new(anchorPos.X, baseY, anchorPos.Z)
        local spiralLoops = 2
        local segsPerLoop = 10
        local totalSpiral = spiralLoops * segsPerLoop
        for i = 0, totalSpiral - 1 do
            local alpha = i / totalSpiral
            local theta = (i / segsPerLoop) * (math.pi * 2)
            local loopCenter = startOriginY:Lerp(center, alpha)
            local yOff = -math.abs(math.sin(theta)) * dip
            local p = loopCenter + (fwd * (math.cos(theta) * r)) + (right * (math.sin(theta) * r)) + Vector3.new(0, yOff, 0)
            table.insert(pts, p)
        end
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
-- 5. CICLO ESTRICTO: ARMA 2 + PODER 5 (CON VERIFICACIÓN DE 3 JEFES CADA 3S)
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
                                if State.ThreeBossesAliveInRange then
                                    equipSlot2Only()
                                    didUnequipOnRunStart = false
                                    State.Power5StatusText = string.format("Reloj corriendo, pero sigue %s: Arma 2 ON", State.ThreeBossesLabel)
                                else
                                    unequipSlot2OnceIfEquipped()
                                    didUnequipOnRunStart = true
                                    State.Power5StatusText = "Reloj corriendo + Jefes muertos: Arma 2 OFF"
                                end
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
                                    if State.ThreeBossesAliveInRange then
                                        equipSlot2Only()
                                        didUnequipOnRunStart = false
                                        State.Power5StatusText = string.format("Reloj corriendo, sigue %s: Arma 2 ON", State.ThreeBossesLabel)
                                    else
                                        unequipSlot2OnceIfEquipped()
                                        didUnequipOnRunStart = true
                                        State.Power5StatusText = "Reloj corriendo + Jefes muertos: Arma 2 OFF"
                                    end
                                else
                                    equipSlot2Only()
                                    State.Power5StatusText = "Reloj corriendo: Arma 2 activa"
                                end
                            end
                            break
                        end
                    end
                else
                    if Config.Weapon2Mode == "NightOnly" then
                        if State.ThreeBossesAliveInRange then
                            equipSlot2Only()
                            didUnequipOnRunStart = false
                            State.Power5StatusText = string.format("Reloj corriendo (%s) - Manteniendo Arma 2 (%s)", labelStr, State.ThreeBossesLabel)
                        else
                            if not didUnequipOnRunStart then
                                unequipSlot2OnceIfEquipped()
                                didUnequipOnRunStart = true
                            end
                            State.Power5StatusText = string.format("Tiempo corriendo (%s) + Jefes muertos -> Arma 2 OFF", labelStr)
                        end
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
-- 6. FÍSICA PARABÓLICA V16.6 (EJECUCIÓN DE ESQUIVAS DOBLES 3D EN CAJA)
-- ==============================================================================

local function resetPhysicsCompletely()
    State.Phase = "Idle"
    State.AnchorOrigin = nil
    State.StartOrigin = nil
    State.ClimbRoofTarget = nil
    State.ClimbOutsidePoint = nil
    State.ClimbStartTime = 0
    State.IsFallRescue = false
    State.LastRealPos = nil
    State.GroundedConfirmedSince = nil
    State.RoofAvoidJumpNeeded = false
    State.WallSideDodge = Vector3.zero
    State.DiagBlockedUntil = 0
    clearDodgeLatch()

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

    if hum then
        hum.PlatformStand = false
        hum.AutoRotate = true
        pcall(function()
            hum:ChangeState(Enum.HumanoidStateType.Freefall)
        end)
    end
end

local function triggerClimbSequence(root, preferredTarget, isFallRescue)
    local outPt, edgePt, needsExit = computeBoxClimbPoints(root.Position, preferredTarget)
    if not edgePt then
        return false
    end
    refreshStaticFilter()
    State.ClimbOutsidePoint = outPt
    State.ClimbRoofTarget = edgePt
    State.ClimbStartTime = tick()
    State.LastJumpPulse = 0
    State.IsFallRescue = isFallRescue
    State.Phase = needsExit and "ClimbToRoof_Exit" or "ClimbToRoof_Up"
    if not isFallRescue and updateClimbButtonVisual then
        updateClimbButtonVisual(true, Config.ClimbToRoofTimeout)
    end
    return true
end

local lastFilterRefresh = 0

_G.PilotV14_HeartConn = RunService.Heartbeat:Connect(function()
    if not _G.PilotV14_Running then
        if childAddedConn then childAddedConn:Disconnect() end
        if descendantRemovingConn then descendantRemovingConn:Disconnect() end
        return
    end

    if not Config.Active then return end

    local char = lp.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not root or not hum or hum.Health <= 0 then return end

    if hum.PlatformStand then
        hum.PlatformStand = false
    end

    root.AssemblyAngularVelocity = Vector3.zero

    local hState = hum:GetState()
    if hState == Enum.HumanoidStateType.FallingDown or hState == Enum.HumanoidStateType.Ragdoll then
        hum:ChangeState(Enum.HumanoidStateType.RunningNoPhysics)
    end

    local now = tick()
    if (now - lastFilterRefresh) >= 2.0 then
        lastFilterRefresh = now
        refreshStaticFilter()
        refreshBossFlag()
    end

    -- ==========================================================================
    -- SUBIDA AL TECHO (SALIR POR FUERA -> SUBIR VERTICAL -> POSARSE ENCIMA)
    -- ==========================================================================
    if State.Phase:find("ClimbToRoof", 1, true) then
        local elapsedClimb = now - State.ClimbStartTime
        local remainingClimb = math.max(0, Config.ClimbToRoofTimeout - elapsedClimb)

        if not State.IsFallRescue and updateClimbButtonVisual then
            updateClimbButtonVisual(true, remainingClimb)
        end

        if elapsedClimb >= Config.ClimbToRoofTimeout then
            if State.IsFallRescue and State.AnchorOrigin then
                State.IsFallRescue = false
                State.Phase = "ReturningToStart"
                State.AirStartTime = now
            else
                Config.Active = false
                State.StatusText = "⏹️ Subida detenida automáticamente (10s)"
                resetPhysicsCompletely()
            end
            return
        end

        local roofEdgeDest = State.ClimbRoofTarget
        if not roofEdgeDest then
            Config.Active = false
            State.StatusText = "❌ No se encontró el borde de ninguna caja cercana"
            resetPhysicsCompletely()
            return
        end

        local clearAltitudeY = roofEdgeDest.Y + 12.0
        local prefix = State.IsFallRescue and "🆘 RESCATE" or "⬆️ SUBIDA"

        if State.Phase == "ClimbToRoof_Exit" then
            local outPt = State.ClimbOutsidePoint or roofEdgeDest
            local toOutXZ = Vector3.new(outPt.X - root.Position.X, 0, outPt.Z - root.Position.Z)
            local distOut = toOutXZ.Magnitude
            State.StatusText = string.format("%s: Saliendo por fuera de la caja (%.1fm) [%.1fs]", prefix, distOut, remainingClimb)

            if distOut <= 2.2 then
                State.Phase = "ClimbToRoof_Up"
                State.LastJumpPulse = 0
                return
            end

            local exitVel = toOutXZ.Unit * 28.0
            root.AssemblyLinearVelocity = Vector3.new(exitVel.X, math.clamp(root.AssemblyLinearVelocity.Y, -30, 20), exitVel.Z)
            hum:Move(toOutXZ.Unit, false)
            root.CFrame = CFrame.lookAt(root.Position, root.Position + exitVel.Unit)
            return

        elseif State.Phase == "ClimbToRoof_Up" then
            State.StatusText = string.format("%s: Subiendo por fuera (Y: %.0f/%.0f) [%.1fs]", prefix, root.Position.Y, clearAltitudeY, remainingClimb)
            local curVelY = math.clamp(root.AssemblyLinearVelocity.Y, -30, Config.JumpImpulseY + 5)
            if (now - State.LastJumpPulse) >= 0.42 or curVelY < 10 then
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
            State.StatusText = string.format("%s: Entrando al techo (%.0fm) [%.1fs]", prefix, distXZ, remainingClimb)

            local horizVel = (distXZ > 1.0) and (toEdgeXZ.Unit * 34.0) or Vector3.zero
            local curVelY = math.clamp(root.AssemblyLinearVelocity.Y, -30, Config.JumpImpulseY + 5)
            if root.Position.Y < clearAltitudeY and ((now - State.LastJumpPulse) >= 0.42 or curVelY < 10) then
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
            State.StatusText = string.format("%s: Posándose encima del techo... [%.1fs]", prefix, remainingClimb)
            local toEdgeXZ = Vector3.new(roofEdgeDest.X - root.Position.X, 0, roofEdgeDest.Z - root.Position.Z)
            local horizVel = (toEdgeXZ.Magnitude > 1.2) and (toEdgeXZ.Unit * 14.0) or Vector3.zero
            root.AssemblyLinearVelocity = Vector3.new(horizVel.X, math.min(root.AssemblyLinearVelocity.Y, -14), horizVel.Z)

            if isActuallyStandingOnSolid(root, hum) and root.Position.Y >= (roofEdgeDest.Y - 4.5) then
                if State.IsFallRescue and State.AnchorOrigin then
                    State.IsFallRescue = false
                    State.LastRealPos = root.Position
                    State.Phase = "ReturningToStart"
                    State.AirStartTime = now
                    State.LastJumpPulse = 0
                    buildPatternWaypoints(State.AnchorOrigin)
                else
                    Config.Active = false
                    State.StatusText = "✅ Subiste encima del techo (Stop automático)"
                    resetPhysicsCompletely()
                end
            end
            return
        end
    end

    -- ==========================================================================
    -- PILOTO AÉREO PARABÓLICO NORMAL
    -- ==========================================================================
    if not State.AnchorOrigin then
        State.AnchorOrigin = root.Position
        State.StartOrigin = root.Position
        State.LastRealPos = root.Position
        refreshStaticFilter()
        refreshBossFlag()
        detectFloorBelow(root)
        State.Phase = "ClimbingInPlace"
        State.AirStartTime = tick()
        State.LastJumpPulse = 0
        clearDodgeLatch()
        buildPatternWaypoints(State.AnchorOrigin)
    end

    local anchor = State.AnchorOrigin
    local myPos = root.Position

    -- CONTINGENCIA AUTOMÁTICA: Si cae >40 studs por debajo del punto inicial, rescatar y volver arriba
    if (anchor.Y - myPos.Y) > Config.FallRescueDropStuds then
        clearDodgeLatch()
        if triggerClimbSequence(root, anchor, true) then
            return
        end
    end

    -- Evaluar Radar Directo de proyectiles en tiempo real
    evaluateDirectRadar(myPos, now)

    -- Escudo anti-pisada de techos vecinos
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

    local fwdDir = DIRECTION_VECTORS[Config.Direction] or Vector3.new(1, 0, 0)
    local advanceDest = anchor + (fwdDir * Config.ForwardStuds)
    local mode = Config.AntiRubberMode

    if State.Phase == "SteppingOnRoof" then
        clearDodgeLatch()
        local onSolidGround = isActuallyStandingOnSolid(root, hum)
        if onSolidGround then
            root.AssemblyLinearVelocity = Vector3.new(0, math.clamp(root.AssemblyLinearVelocity.Y, -25, 0), 0)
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
                    root.AssemblyLinearVelocity = Vector3.new(vel.X, math.clamp(root.AssemblyLinearVelocity.Y, -35, 10), vel.Z)
                end
            else
                root.AssemblyLinearVelocity = Vector3.new(0, math.min(root.AssemblyLinearVelocity.Y, -14), 0)
            end
        end
        return
    end

    if State.Phase == "RubberCooldown" then
        clearDodgeLatch()
        local rem = math.max(0, State.RubberWaitUntil - now)
        State.StatusText = string.format("⏳ Rubberband (#%d): Despegando en %.2fs...", State.RubberbandCount, rem)
        local safeVelY = (root.Position.Y < (anchor.Y + 0.5)) and Config.JumpImpulseY or math.clamp(root.AssemblyLinearVelocity.Y, -20, 15)
        root.AssemblyLinearVelocity = Vector3.new(0, safeVelY, 0)
        if now >= State.RubberWaitUntil then
            State.LastRealPos = root.Position
            State.Phase = "ReturningToStart"
            State.AirStartTime = now
            State.LastJumpPulse = 0
            buildPatternWaypoints(anchor)
        end
        return
    end

    if State.Phase == "ClimbingInPlace" or State.Phase == "Advancing" or State.Phase == "Pattern" then
        if mode == "ReturnAndStep" then
            if (now - State.AirStartTime) >= Config.MaxAirTimeBeforeReturn then
                clearDodgeLatch()
                State.Phase = "ReturningToRoof"
            end
        elseif mode == "WaitRubber" then
            if State.LastRealPos then
                local jumpBackDist = (Vector3.new(root.Position.X, 0, root.Position.Z) - Vector3.new(State.LastRealPos.X, 0, State.LastRealPos.Z)).Magnitude
                local dropY = State.LastRealPos.Y - root.Position.Y
                if jumpBackDist >= Config.RubberbandDetectDist or dropY >= 25 then
                    State.RubberbandCount = State.RubberbandCount + 1
                    root.AssemblyLinearVelocity = Vector3.zero
                    clearDodgeLatch()
                    State.MissileJinkSign = -State.MissileJinkSign
                    State.Phase = "RubberCooldown"
                    State.RubberWaitUntil = now + Config.PostRubberWaitTime
                    State.LastRealPos = root.Position
                    return
                end
            end
        end
    end

    State.LastRealPos = root.Position

    if State.Phase == "ReturningToStart" then
        clearDodgeLatch()
        local safeAnchor, zombieSteer = getSafeAnchorTargetAndSteer(myPos, anchor)
        local toAnchorXZ = Vector3.new(safeAnchor.X - root.Position.X, 0, safeAnchor.Z - root.Position.Z)
        local distToAnchor = toAnchorXZ.Magnitude
        local dangerTag = State.TyrantNearAnchor and "⚠️TYRANT!" or string.format("Zombis:%d", State.AnchorZombiesNear)
        State.StatusText = string.format("🚶 Ajustando posición (%.1fm) | %s", distToAnchor, dangerTag)

        if (distToAnchor <= 10.0 and zombieSteer.Magnitude < 1.0) or distToAnchor <= 2.4 or (now - State.AirStartTime) >= 1.2 then
            State.Phase = "ClimbingInPlace"
            State.LastJumpPulse = 0
            return
        end

        local retVelY = (root.Position.Y < (anchor.Y + 0.5)) and Config.JumpImpulseY or math.clamp(root.AssemblyLinearVelocity.Y, -25, 25)
        local walkSpeed = State.TyrantNearAnchor and 32.0 or 28.0
        local walkDir = (toAnchorXZ.Unit * walkSpeed) + zombieSteer
        local walkVel = (walkDir.Magnitude > 0.1) and (walkDir.Unit * walkSpeed) or Vector3.zero
        root.AssemblyLinearVelocity = Vector3.new(walkVel.X, retVelY, walkVel.Z)
        hum:Move(walkVel.Unit, false)
        if walkVel.Magnitude > 1.0 then
            root.CFrame = CFrame.lookAt(root.Position, root.Position + walkVel.Unit)
        end
        return
    end

    -- ==========================================================================
    -- EJECUCIÓN DE ESQUIVAS DOBLES 3D (DIAGONAL DOBLE / PERPENDICULAR DOBLE / COMBO)
    -- ==========================================================================
    if State.DodgeLatched and (State.Phase == "ClimbingInPlace" or State.Phase == "Advancing" or State.Phase == "Pattern") then
        local totalDiag = math.max(0.24, Config.DiagDuration)
        local halfDiag = totalDiag * 0.5
        local elapsed = now - State.DodgeTriggeredAt
        local isLeg2 = (elapsed >= halfDiag)
        local activeDirXZ = isLeg2 and State.Leg2DirXZ or State.Leg1DirXZ
        local activeVertSign = isLeg2 and State.Leg2VertSign or State.Leg1VertSign

        local safeDirXZ = clampDirToBox(myPos, anchor, activeDirXZ, Config.DodgeBoxHalfSize)
        local burstSpd = math.max(Config.DodgeBurstSpeed, 75)
        local hVel = safeDirXZ * burstSpd

        local minFloorY = math.max(anchor.Y + 6.0, Config.MinCruiseY)
        local maxCeilY = Config.MaxDodgeHeightY

        State.LastJumpPulse = now
        hum:ChangeState(Enum.HumanoidStateType.Jumping)

        local velY
        if root.Position.Y < minFloorY then
            velY = math.max(Config.JumpImpulseY + 14, 66)
        elseif activeVertSign > 0 and root.Position.Y < maxCeilY then
            velY = math.max(Config.JumpImpulseY + 10, 62)
        elseif activeVertSign < 0 and root.Position.Y > (minFloorY + 12) then
            velY = math.max(18, Config.JumpImpulseY * 0.45)
        else
            velY = (root.AssemblyLinearVelocity.Y < 10) and 42 or math.min(root.AssemblyLinearVelocity.Y, 24)
        end

        local legNum = isLeg2 and 2 or 1
        local remLeg = isLeg2 and math.max(0, State.DodgeUntil - now) or math.max(0, halfDiag - elapsed)
        State.StatusText = string.format(
            "🔀 %s [T%d %.2fs] %s (Y:%.0f)",
            State.ActiveDodgeMode, legNum, remLeg, State.LastThreatName, root.Position.Y
        )

        root.AssemblyLinearVelocity = Vector3.new(hVel.X, velY, hVel.Z)
        if hVel.Magnitude > 1.0 then
            root.CFrame = CFrame.lookAt(root.Position, root.Position + hVel.Unit)
        end
        return
    end

    -- ==========================================================================
    -- VELOCIDAD DINÁMICA: SALIDA RÁPIDA DESDE INICIO -> NORMAL EN ÓRBITA CÍRCULO
    -- ==========================================================================
    local isExitingStart = (State.Phase == "ClimbingInPlace" or State.Phase == "Advancing")
        or (Config.Pattern == "Círculo Continuo" and #State.Waypoints > 12 and State.CurrentWpIndex <= (#State.Waypoints - 12))

    local baseMoveSpeed = isExitingStart and Config.InitialExitSpeed or Config.FlySpeed
    local moveSpeed = (State.IsBurstDodging or State.DodgeLatched) and Config.DodgeBurstSpeed or baseMoveSpeed

    local targetWp = advanceDest
    local bossBoost = State.HasBossActive and Config.BossExtraHeight or 0
    local takeoffTargetY = math.max(anchor.Y + Config.VerticalTakeoffStuds, Config.MinCruiseY) + bossBoost

    if State.Phase == "ClimbingInPlace" then
        local dodgeHoriz = Vector3.new(State.DodgeOffset.X, 0, State.DodgeOffset.Z)
        local exitDir = (dodgeHoriz.Magnitude > 0.5) and dodgeHoriz.Unit or fwdDir
        local finalHoriz = exitDir * moveSpeed

        if State.IsBurstDodging or State.DodgeLatched then
            State.StatusText = string.format("🚨 ¡ESQUIVA DOBLE 3D %s!", State.LastThreatName)
        else
            State.StatusText = string.format("🚀 Salida rápida (Y:%.0f / %.0f | Vel:%.0f)", root.Position.Y, takeoffTargetY, moveSpeed)
        end

        local curVelY = math.clamp(root.AssemblyLinearVelocity.Y, -30, Config.JumpImpulseY + 12)
        if State.LastJumpPulse == 0 or ((now - State.LastJumpPulse) >= 0.42 and curVelY < 10) or State.IsBurstDodging or State.DodgeLatched then
            State.LastJumpPulse = now
            curVelY = (State.IsBurstDodging or State.DodgeLatched) and (Config.JumpImpulseY + 10) or (Config.JumpImpulseY + 6)
            hum:ChangeState(Enum.HumanoidStateType.Jumping)
        end

        root.AssemblyLinearVelocity = Vector3.new(finalHoriz.X, curVelY, finalHoriz.Z)
        if finalHoriz.Magnitude > 1.0 then
            root.CFrame = CFrame.lookAt(root.Position, root.Position + finalHoriz.Unit)
        end

        if root.Position.Y >= takeoffTargetY then
            if Config.Pattern == "Círculo Continuo" then
                State.Phase = "Pattern"
                State.CurrentWpIndex = 1
            else
                State.Phase = "Advancing"
            end
        end
        return
    end

    if State.Phase == "ReturningToRoof" then
        local safeAnchor = getSafeAnchorTargetAndSteer(myPos, anchor)
        local dangerTag = State.TyrantNearAnchor and "⚠️TYRANT!" or string.format("Zombis:%d", State.AnchorZombiesNear)
        State.StatusText = string.format("🔙 Volviendo al techo | %s", dangerTag)
        targetWp = safeAnchor + Vector3.new(0, 1.5, 0)
        moveSpeed = Config.ReturnSpeed

        local horizToRoof = (Vector3.new(root.Position.X, 0, root.Position.Z) - Vector3.new(targetWp.X, 0, targetWp.Z)).Magnitude
        if horizToRoof <= 2.5 then
            root.AssemblyLinearVelocity = Vector3.new(0, -14, 0)
            State.Phase = "SteppingOnRoof"
            State.GroundedConfirmedSince = nil
            return
        end

    elseif State.Phase == "Advancing" then
        if Config.Pattern == "Círculo Continuo" then
            State.Phase = "Pattern"
            State.CurrentWpIndex = 1
            return
        end

        if State.IsBurstDodging or State.DodgeLatched then
            State.StatusText = string.format("🚨 ¡ESQUIVA DOBLE 3D %s!", State.LastThreatName)
        else
            State.StatusText = string.format("⚡ Salida rápida %s (%.0f st/s) | Y:%.0f", Config.Direction, moveSpeed, root.Position.Y)
        end
        targetWp = advanceDest + State.WallSideDodge + State.DodgeOffset

        local horizDist = (Vector3.new(root.Position.X, 0, root.Position.Z) - Vector3.new(advanceDest.X, 0, advanceDest.Z)).Magnitude
        if horizDist <= 4.0 then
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

        if State.IsBurstDodging or State.DodgeLatched then
            State.StatusText = string.format("🚨 ¡ESQUIVA DOBLE 3D %s!", State.LastThreatName)
        elseif State.HasBossActive then
            State.StatusText = string.format("⚠️ %s (+%dm) | %s | Vel:%.0f", State.ActiveBossLabel, Config.BossExtraHeight, Config.Pattern, moveSpeed)
        elseif State.RoofAvoidJumpNeeded then
            State.StatusText = string.format("🛡️ Evitando filo/techo | %s", Config.Pattern)
        elseif mode == "ReturnAndStep" then
            local left = math.max(0, Config.MaxAirTimeBeforeReturn - (now - State.AirStartTime))
            State.StatusText = string.format("🌪️ %s (%d/%d) | Pisar en %.1fs", Config.Pattern, State.CurrentWpIndex, #wps, left)
        else
            State.StatusText = string.format("🌪️ %s (%d/%d) | Vel:%.0f | RB:%d", Config.Pattern, State.CurrentWpIndex, #wps, moveSpeed, State.RubberbandCount)
        end

        local horizDist = (Vector3.new(root.Position.X, 0, root.Position.Z) - Vector3.new(targetWp.X, 0, targetWp.Z)).Magnitude
        if horizDist <= 3.8 then
            if Config.Pattern == "Círculo Continuo" and #wps > 12 then
                local orbitStart = #wps - 11
                if State.CurrentWpIndex < #wps then
                    State.CurrentWpIndex = State.CurrentWpIndex + 1
                else
                    State.CurrentWpIndex = orbitStart
                end
            else
                State.CurrentWpIndex = (State.CurrentWpIndex % #wps) + 1
            end
            targetWp = (wps[State.CurrentWpIndex] or advanceDest) + State.DodgeOffset + State.WallSideDodge
        end
    end

    local toTargetHoriz = Vector3.new(targetWp.X - root.Position.X, 0, targetWp.Z - root.Position.Z)
    local horizVel = Vector3.zero
    if toTargetHoriz.Magnitude > 0.15 then
        horizVel = toTargetHoriz.Unit * moveSpeed
    end

    local curVelY = math.clamp(root.AssemblyLinearVelocity.Y, -35, Config.JumpImpulseY + 12)
    local minSafeY = math.max(targetWp.Y + bossBoost, Config.MinCruiseY + bossBoost, anchor.Y + 6.0)
    local maxSafeY = Config.MaxCruiseY + bossBoost

    if State.Phase == "ReturningToRoof" then
        if root.Position.Y < (anchor.Y + 1.5) then
            curVelY = Config.JumpImpulseY
            hum:ChangeState(Enum.HumanoidStateType.Jumping)
        end
    else
        local belowFloor = (root.Position.Y < minSafeY)
        local belowCeiling = (root.Position.Y < maxSafeY)
        local isDodgingNow = (State.IsBurstDodging or State.DodgeLatched)
        local needJump = belowFloor
            or (belowCeiling and (now - State.LastJumpPulse) >= Config.JumpPulseInterval)
            or (State.RoofAvoidJumpNeeded and (now - State.LastJumpPulse) >= 0.30)
            or (isDodgingNow and (now - State.LastJumpPulse) >= 0.28 and curVelY < 24)

        if needJump then
            State.LastJumpPulse = now
            curVelY = isDodgingNow and (Config.JumpImpulseY + 6) or Config.JumpImpulseY
            hum:ChangeState(Enum.HumanoidStateType.Jumping)
        end
    end

    root.AssemblyLinearVelocity = Vector3.new(horizVel.X, curVelY, horizVel.Z)

    if horizVel.Magnitude > 1.0 then
        root.CFrame = CFrame.lookAt(root.Position, root.Position + horizVel.Unit)
    end
end)

-- ==============================================================================
-- 7. INTERFAZ GRÁFICA NATIVA ROBLOX
-- ==============================================================================

local GuiParent = gethui and gethui() or (CoreGui:FindFirstChild("RobloxGui") or lp:WaitForChild("PlayerGui"))
for _, oldName in ipairs({"RoofAerialPilotGuiV11", "RoofAerialPilotGuiV13", "RoofAerialPilotGuiV14", "RoofAerialPilotGuiV15", "RoofAerialPilotGuiV16"}) do
    local existing = GuiParent:FindFirstChild(oldName)
    if existing then existing:Destroy() end
end

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "RoofAerialPilotGuiV16"
ScreenGui.ResetOnSpawn = false
ScreenGui.Parent = GuiParent

local FloatBtn = Instance.new("TextButton")
FloatBtn.Size = UDim2.new(0, 54, 0, 54)
FloatBtn.Position = UDim2.new(0.04, 0, 0.35, 0)
FloatBtn.BackgroundColor3 = Color3.fromRGB(20, 125, 175)
FloatBtn.Text = "✈️\nV16.6"
FloatBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
FloatBtn.TextSize = 10
FloatBtn.Font = Enum.Font.GothamBold
FloatBtn.Active = true
FloatBtn.Draggable = true
FloatBtn.Parent = ScreenGui
Instance.new("UICorner", FloatBtn).CornerRadius = UDim.new(1, 0)

local MainFrame = Instance.new("Frame")
MainFrame.Size = UDim2.new(0, 540, 0, 495)
MainFrame.Position = UDim2.new(0.5, -270, 0.5, -247)
MainFrame.BackgroundColor3 = Color3.fromRGB(16, 19, 26)
MainFrame.Active = true
MainFrame.Draggable = true
MainFrame.Visible = true
MainFrame.Parent = ScreenGui
Instance.new("UICorner", MainFrame).CornerRadius = UDim.new(0, 10)

local TitleBar = Instance.new("TextLabel")
TitleBar.Size = UDim2.new(1, 0, 0, 34)
TitleBar.BackgroundColor3 = Color3.fromRGB(24, 29, 40)
TitleBar.Text = "  ✈️ PILOTO PARABÓLICO V16.6 | DIAGONAL DOBLE + PERPENDICULAR DOBLE"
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
RadarPage.CanvasSize = UDim2.new(0, 0, 0, 640)
RadarPage.ScrollBarThickness = 5
RadarPage.Visible = false
RadarPage.Parent = MainFrame

local ConfigPage = Instance.new("ScrollingFrame")
ConfigPage.Size = UDim2.new(1, 0, 1, -74)
ConfigPage.Position = UDim2.new(0, 0, 0, 74)
ConfigPage.BackgroundTransparency = 1
ConfigPage.BorderSizePixel = 0
ConfigPage.CanvasSize = UDim2.new(0, 0, 0, 1760)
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
        task.wait(0.25)
        if MainFrame.Visible and MainPage.Visible then
            StatusLabel.Text = string.format(
                "Estado: %s\nSurvived: [%s] | 3 Jefes(%dm): %s | Misiles: %s\nPoder 5: %s | Arma 2: %s",
                State.StatusText,
                State.DetectedHudTime,
                Config.BossWeaponCheckRange,
                State.ThreeBossesLabel,
                Config.DodgeMissilesEnabled and Config.MissileDodgeMode or "OFF",
                State.Power5StatusText,
                Config.AutoWeaponCycle and (Config.Weapon2Mode == "NightOnly" and "NOCHE+JEFES" or "SIEMPRE") or "OFF"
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
        State.ClimbOutsidePoint = nil
        State.IsFallRescue = false
        State.LastRealPos = root.Position
        refreshStaticFilter()
        refreshBossFlag()
        checkThreeMainBossesInRange()
        detectFloorBelow(root)
        State.Phase = "ClimbingInPlace"
        State.AirStartTime = tick()
        State.LastJumpPulse = 0
        State.GroundedConfirmedSince = nil
        State.DiagBlockedUntil = 0
        clearDodgeLatch()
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
            if Config.Active then
                State.Phase = (Config.Pattern == "Círculo Continuo") and "Pattern" or "Advancing"
            end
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
local patterns = {"Círculo", "Círculo Continuo", "Cuadrado", "Zigzag", "Rombo", "I Invertida", "Solo Adelante"}
for i, pName in ipairs(patterns) do
    local col = (i - 1) % 3
    local row = math.floor((i - 1) / 3)
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(0.333, -9, 0, 26)
    b.Position = UDim2.new(col * 0.333, 10 - (col * 2), 0, 208 + (row * 30))
    b.BackgroundColor3 = (Config.Pattern == pName) and Color3.fromRGB(125, 65, 185) or Color3.fromRGB(30, 35, 48)
    b.Text = pName
    b.TextColor3 = Color3.fromRGB(255, 255, 255)
    b.TextSize = 8
    b.Font = Enum.Font.GothamBold
    b.Parent = MainPage
    Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
    patButtons[pName] = b

    b.MouseButton1Click:Connect(function()
        Config.Pattern = pName
        if State.AnchorOrigin then
            buildPatternWaypoints(State.AnchorOrigin)
            if Config.Active and pName == "Círculo Continuo" and State.Phase == "Advancing" then
                State.Phase = "Pattern"
            end
        end
        for k, btn in pairs(patButtons) do
            btn.BackgroundColor3 = (k == pName) and Color3.fromRGB(125, 65, 185) or Color3.fromRGB(30, 35, 48)
        end
    end)
end

local WeaponToggleBtn = Instance.new("TextButton")
WeaponToggleBtn.Size = UDim2.new(1, -20, 0, 30)
WeaponToggleBtn.Position = UDim2.new(0, 10, 0, 304)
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
Power5ModeBtn.Size = UDim2.new(1, -20, 0, 30)
Power5ModeBtn.Position = UDim2.new(0, 10, 0, 340)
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

local DividerLine = Instance.new("Frame")
DividerLine.Size = UDim2.new(1, -24, 0, 1)
DividerLine.Position = UDim2.new(0, 12, 0, 378)
DividerLine.BackgroundColor3 = Color3.fromRGB(40, 46, 60)
DividerLine.BorderSizePixel = 0
DividerLine.Parent = MainPage

local ClimbToRoofBtn = Instance.new("TextButton")
ClimbToRoofBtn.Size = UDim2.new(0, 165, 0, 26)
ClimbToRoofBtn.Position = UDim2.new(1, -175, 0, 386)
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
    if Config.Active and State.Phase:find("ClimbToRoof", 1, true) then
        Config.Active = false
        State.StatusText = "⏹️ Subida detenida manualmente"
        resetPhysicsCompletely()
        return
    end

    local root = lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
    if not root then return end

    if not triggerClimbSequence(root, nil, false) then
        State.StatusText = "❌ No hay ninguna caja Tile_120 cercana"
        return
    end
    Config.Active = true
end)

-- ==============================================================================
-- 9. PESTAÑA 2: RADAR FORENSE Y MODOS DE ESQUIVA DE MISIL
-- ==============================================================================

local RadarToggleBtn = Instance.new("TextButton")
RadarToggleBtn.Size = UDim2.new(1, -24, 0, 36)
RadarToggleBtn.Position = UDim2.new(0, 10, 0, 6)
RadarToggleBtn.BackgroundColor3 = Color3.fromRGB(30, 155, 95)
RadarToggleBtn.Text = "🛡️ RADAR GENERAL DE OBJETOS: ON"
RadarToggleBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
RadarToggleBtn.TextSize = 9
RadarToggleBtn.Font = Enum.Font.GothamBold
RadarToggleBtn.Parent = RadarPage
Instance.new("UICorner", RadarToggleBtn).CornerRadius = UDim.new(0, 8)

RadarToggleBtn.MouseButton1Click:Connect(function()
    Config.AutoDodgeObjects = not Config.AutoDodgeObjects
    RadarToggleBtn.BackgroundColor3 = Config.AutoDodgeObjects and Color3.fromRGB(30, 155, 95) or Color3.fromRGB(65, 70, 85)
    RadarToggleBtn.Text = Config.AutoDodgeObjects and "🛡️ RADAR GENERAL DE OBJETOS: ON" or "🛡️ RADAR GENERAL DE OBJETOS: OFF"
    if not Config.AutoDodgeObjects then
        clearDodgeLatch()
    end
end)

local MissileModesList = {
    { Id = "DiagDouble",    Label = "🚀 MODO ESQUIVA MISIL: 1. DIAGONAL DOBLE 3D (EN CAJA)",      Color = Color3.fromRGB(0, 135, 195) },
    { Id = "PerpDouble",    Label = "🚀 MODO ESQUIVA MISIL: 2. PERPENDICULAR DOBLE 3D (EN CAJA)",  Color = Color3.fromRGB(115, 65, 185) },
    { Id = "ComboPerpDiag", Label = "🚀 MODO ESQUIVA MISIL: 3. COMBO (PERPENDICULAR + DIAGONAL)",   Color = Color3.fromRGB(25, 150, 110) },
    { Id = "DiagUp",        Label = "🚀 MODO ESQUIVA MISIL: 4. DIAGONAL CORTA CLÁSICA 180°",       Color = Color3.fromRGB(205, 95, 25) }
}
local curMissileModeIdx = 1

local MissileDodgeModeBtn = Instance.new("TextButton")
MissileDodgeModeBtn.Size = UDim2.new(1, -24, 0, 38)
MissileDodgeModeBtn.Position = UDim2.new(0, 10, 0, 48)
MissileDodgeModeBtn.BackgroundColor3 = MissileModesList[curMissileModeIdx].Color
MissileDodgeModeBtn.Text = MissileModesList[curMissileModeIdx].Label
MissileDodgeModeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
MissileDodgeModeBtn.TextSize = 9
MissileDodgeModeBtn.Font = Enum.Font.GothamBold
MissileDodgeModeBtn.Parent = RadarPage
Instance.new("UICorner", MissileDodgeModeBtn).CornerRadius = UDim.new(0, 8)

MissileDodgeModeBtn.MouseButton1Click:Connect(function()
    curMissileModeIdx = (curMissileModeIdx % #MissileModesList) + 1
    local m = MissileModesList[curMissileModeIdx]
    Config.MissileDodgeMode = m.Id
    MissileDodgeModeBtn.Text = m.Label
    MissileDodgeModeBtn.BackgroundColor3 = m.Color
    clearDodgeLatch()
end)

createStepper(RadarPage, 94, "⏳ DURACIÓN TOTAL DE ESQUIVA DOBLE (SEG)",
    function() return string.format("Actual: %.2fs (%.2fs tramo 1 + %.2fs tramo 2)", Config.DiagDuration, Config.DiagDuration * 0.5, Config.DiagDuration * 0.5) end,
    function() Config.DiagDuration = math.max(0.30, Config.DiagDuration - 0.05) end,
    function() Config.DiagDuration = math.min(2.00, Config.DiagDuration + 0.05) end,
    false
)

createStepper(RadarPage, 148, "📦 TAMAÑO CAJA DE ESQUIVA (MEDIO LADO)",
    function() return string.format("Actual: ±%d studs desde punto inicial (X y Z)", Config.DodgeBoxHalfSize) end,
    function() Config.DodgeBoxHalfSize = math.max(40, Config.DodgeBoxHalfSize - 5) end,
    function() Config.DodgeBoxHalfSize = math.min(180, Config.DodgeBoxHalfSize + 5) end,
    false
)

createStepper(RadarPage, 202, "🏔️ TECHO MÁX. ALTURA EN ESQUIVA (Y)",
    function() return string.format("Actual: Máx Y=%d en esquiva 3D", Config.MaxDodgeHeightY) end,
    function() Config.MaxDodgeHeightY = math.max(110, Config.MaxDodgeHeightY - 5) end,
    function() Config.MaxDodgeHeightY = math.min(240, Config.MaxDodgeHeightY + 5) end,
    false
)

createStepper(RadarPage, 256, "⚡ VELOCIDAD RÁFAGA EVASIVA (STUDS/S)",
    function() return string.format("Actual: %d studs/s al detectar proyectil", Config.DodgeBurstSpeed) end,
    function() Config.DodgeBurstSpeed = math.max(35, Config.DodgeBurstSpeed - 4) end,
    function() Config.DodgeBurstSpeed = math.min(120, Config.DodgeBurstSpeed + 4) end,
    false
)

createStepper(RadarPage, 310, "📡 RADIO VIGILANCIA ALREDEDOR (STUDS)",
    function() return string.format("Actual: %d studs alrededor de tu personaje", Config.RadarHorizRadius) end,
    function() Config.RadarHorizRadius = math.max(20, Config.RadarHorizRadius - 4) end,
    function() Config.RadarHorizRadius = math.min(140, Config.RadarHorizRadius + 4) end,
    false
)

createStepper(RadarPage, 364, "⬇️ VIGILANCIA CONSTANTE HACIA ABAJO (STUDS)",
    function() return string.format("Actual: %d studs debajo de ti", Config.RadarDownDepth) end,
    function() Config.RadarDownDepth = math.max(25, Config.RadarDownDepth - 5) end,
    function() Config.RadarDownDepth = math.min(160, Config.RadarDownDepth + 5) end,
    false
)

createStepper(RadarPage, 418, "🚨 DISTANCIA DE ESQUIVA INMEDIATA (MISIL / SPIT)",
    function() return string.format("Actual: Misil <%d studs | Spit <%d studs", Config.DodgeTriggerDist, math.floor(Config.DodgeTriggerDist * 0.75)) end,
    function() Config.DodgeTriggerDist = math.max(15, Config.DodgeTriggerDist - 2) end,
    function() Config.DodgeTriggerDist = math.min(90, Config.DodgeTriggerDist + 2) end,
    false
)

createStepper(RadarPage, 472, "↗️ DESPLAZAMIENTO AL ESQUIVAR (LADO / ARRIBA)",
    function() return string.format("Actual: %d studs lateral / +%d studs arriba", Config.DodgeSideStuds, Config.DodgeUpStuds) end,
    function()
        Config.DodgeSideStuds = math.max(10, Config.DodgeSideStuds - 2)
        Config.DodgeUpStuds = math.max(4, Config.DodgeUpStuds - 2)
    end,
    function()
        Config.DodgeSideStuds = math.min(60, Config.DodgeSideStuds + 2)
        Config.DodgeUpStuds = math.min(30, Config.DodgeUpStuds + 2)
    end,
    false
)

createStepper(RadarPage, 526, "⬆️ ALTURA EXTRA AL DETECTAR JEFES",
    function() return string.format("Actual: +%d studs extra en el aire", Config.BossExtraHeight) end,
    function() Config.BossExtraHeight = math.max(0, Config.BossExtraHeight - 2) end,
    function() Config.BossExtraHeight = math.min(25, Config.BossExtraHeight + 2) end,
    false
)

-- ==============================================================================
-- 10. PESTAÑA 3: CONFIGURACIÓN DE VUELO + CONFIGURACIONES DE ESQUIVACIONES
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

local ZombieAvoidBtn = Instance.new("TextButton")
ZombieAvoidBtn.Size = UDim2.new(1, -24, 0, 36)
ZombieAvoidBtn.Position = UDim2.new(0, 10, 0, 50)
ZombieAvoidBtn.BackgroundColor3 = Color3.fromRGB(30, 150, 95)
ZombieAvoidBtn.Text = "🧟 EVITAR ZOMBIS / TYRANT EN TECHO (40 STUDS): ON"
ZombieAvoidBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
ZombieAvoidBtn.TextSize = 9
ZombieAvoidBtn.Font = Enum.Font.GothamBold
ZombieAvoidBtn.Parent = ConfigPage
Instance.new("UICorner", ZombieAvoidBtn).CornerRadius = UDim.new(0, 8)

ZombieAvoidBtn.MouseButton1Click:Connect(function()
    Config.AvoidAnchorZombies = not Config.AvoidAnchorZombies
    ZombieAvoidBtn.BackgroundColor3 = Config.AvoidAnchorZombies and Color3.fromRGB(30, 150, 95) or Color3.fromRGB(65, 70, 85)
    ZombieAvoidBtn.Text = Config.AvoidAnchorZombies and "🧟 EVITAR ZOMBIS / TYRANT EN TECHO (40 STUDS): ON" or "🧟 EVITAR ZOMBIS / TYRANT EN TECHO: OFF"
end)

local Weapon2ModeBtn = Instance.new("TextButton")
Weapon2ModeBtn.Size = UDim2.new(1, -24, 0, 36)
Weapon2ModeBtn.Position = UDim2.new(0, 10, 0, 92)
Weapon2ModeBtn.BackgroundColor3 = Color3.fromRGB(65, 85, 165)
Weapon2ModeBtn.Text = "🔫 ARMA 2: SOLO DE NOCHE + SI VIVEN 3 JEFES"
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
        Weapon2ModeBtn.Text = "🔫 ARMA 2: SOLO DE NOCHE + SI VIVEN 3 JEFES"
    end
end)

local AptBoxBtn = Instance.new("TextButton")
AptBoxBtn.Size = UDim2.new(1, -24, 0, 34)
AptBoxBtn.Position = UDim2.new(0, 10, 0, 134)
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

createStepper(ConfigPage, 176, "👹 RANGO DETECCIÓN 3 JEFES (ARMA 2)",
    function() return string.format("Actual: %d studs (Cyborg / Tyrant / Experiment)", Config.BossWeaponCheckRange) end,
    function() Config.BossWeaponCheckRange = math.max(100, Config.BossWeaponCheckRange - 15) end,
    function() Config.BossWeaponCheckRange = math.min(300, Config.BossWeaponCheckRange + 15) end,
    false
)

createStepper(ConfigPage, 230, "🛫 SALTO VERTICAL EN SITIO ANTES DE AVANZAR",
    function() return string.format("Actual: Sube +%d studs en vertical antes de moverse", Config.VerticalTakeoffStuds) end,
    function() Config.VerticalTakeoffStuds = math.max(8, Config.VerticalTakeoffStuds - 2) end,
    function() Config.VerticalTakeoffStuds = math.min(40, Config.VerticalTakeoffStuds + 2) end,
    true
)

createStepper(ConfigPage, 284, "📏 BANDA DE ALTURA CRUCERO (MÍN / MÁX Y)",
    function() return string.format("Actual: Mín Y=%d / Máx Y=%d", Config.MinCruiseY, Config.MaxCruiseY) end,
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

createStepper(ConfigPage, 338, "⏱️ ESPERA TRAS DETENERSE RELOJ NOCHE (PODER 5)",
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

createStepper(ConfigPage, 392, "⏳ ESPERA TRAS JALÓN RUBBERBAND (MODO ESPERAR)",
    function() return string.format("Actual: %.2f segundos antes de volver al punto inicial", Config.PostRubberWaitTime) end,
    function() Config.PostRubberWaitTime = math.max(0.1, Config.PostRubberWaitTime - 0.1) end,
    function() Config.PostRubberWaitTime = math.min(4.0, Config.PostRubberWaitTime + 0.1) end,
    false
)

createStepper(ConfigPage, 446, "⏱️ TIEMPO MÁX. EN EL AIRE (MODO RETORNAR TECHO)",
    function() return string.format("Actual: %.1f segundos en aire (límite ~6.0s)", Config.MaxAirTimeBeforeReturn) end,
    function() Config.MaxAirTimeBeforeReturn = math.max(1.5, Config.MaxAirTimeBeforeReturn - 0.2) end,
    function() Config.MaxAirTimeBeforeReturn = math.min(6.0, Config.MaxAirTimeBeforeReturn + 0.2) end,
    false
)

createStepper(ConfigPage, 500, "👣 TIEMPO PISANDO EL TECHO SÓLIDO (MODO RETORNAR)",
    function() return string.format("Actual: %.1f segundos confirmando pisada", Config.TouchRoofHoldTime) end,
    function() Config.TouchRoofHoldTime = math.max(0.2, Config.TouchRoofHoldTime - 0.1) end,
    function() Config.TouchRoofHoldTime = math.min(5.0, Config.TouchRoofHoldTime + 0.1) end,
    false
)

createStepper(ConfigPage, 554, "🦘 INTERVALO ENTRE IMPULSOS DE SALTO (ARCO)",
    function() return string.format("Actual: Cada %.2f segundos (Fuerza Y: %.0f)", Config.JumpPulseInterval, Config.JumpImpulseY) end,
    function() Config.JumpPulseInterval = math.max(0.35, Config.JumpPulseInterval - 0.05) end,
    function() Config.JumpPulseInterval = math.min(1.60, Config.JumpPulseInterval + 0.05) end,
    false
)

createStepper(ConfigPage, 608, "⚡ RECARGA / TEMPORIZADOR PODER 5 (SEGUNDOS)",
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

createStepper(ConfigPage, 662, "⏳ PAUSA ACTIVACIÓN 'ANULACIÓN DEL SISTEMA' (SEG)",
    function() return string.format("Actual: %.2f segundos antes de equipar Arma 2", Config.Power5CastWait) end,
    function() Config.Power5CastWait = math.max(0.05, Config.Power5CastWait - 0.05) end,
    function() Config.Power5CastWait = math.min(1.50, Config.Power5CastWait + 0.05) end,
    false
)

createStepper(ConfigPage, 716, "➡️ DISTANCIA AVANCE INICIAL (STUDS)",
    function() return string.format("Actual: %d studs hacia delante", Config.ForwardStuds) end,
    function() Config.ForwardStuds = math.max(5, Config.ForwardStuds - 5) end,
    function() Config.ForwardStuds = math.min(120, Config.ForwardStuds + 5) end,
    true
)

createStepper(ConfigPage, 770, "🔄 AMPLITUD DE FORMA (CÍRCULO / I INVERTIDA / ETC.)",
    function() return string.format("Actual: %d studs de radio / amplitud", Config.PatternRadius) end,
    function() Config.PatternRadius = math.max(8, Config.PatternRadius - 2) end,
    function() Config.PatternRadius = math.min(60, Config.PatternRadius + 2) end,
    true
)

createStepper(ConfigPage, 824, "🚀 VELOCIDAD SALIDA INICIAL (STUDS/S)",
    function() return string.format("Actual: %.1f studs/s antes de dar círculos", Config.InitialExitSpeed) end,
    function() Config.InitialExitSpeed = math.max(30.0, Config.InitialExitSpeed - 2.0) end,
    function() Config.InitialExitSpeed = math.min(95.0, Config.InitialExitSpeed + 2.0) end,
    false
)

createStepper(ConfigPage, 878, "✈️ VELOCIDAD CRUCERO EN CÍRCULO (STUDS/S)",
    function() return string.format("Actual: %.1f studs/s en órbita", Config.FlySpeed) end,
    function() Config.FlySpeed = math.max(15.0, Config.FlySpeed - 1.5) end,
    function() Config.FlySpeed = math.min(60.0, Config.FlySpeed + 1.5) end,
    false
)

createStepper(ConfigPage, 932, "📏 UMBRAL DETECCIÓN TIRÓN RUBBERBAND (STUDS)",
    function() return string.format("Actual: >%d studs de retroceso repentino", Config.RubberbandDetectDist) end,
    function() Config.RubberbandDetectDist = math.max(4, Config.RubberbandDetectDist - 2) end,
    function() Config.RubberbandDetectDist = math.min(40, Config.RubberbandDetectDist + 2) end,
    false
)

-- ==============================================================================
-- SECCIÓN INFERIOR EN CONFIG VUELO: CONFIGURACIONES DE ESQUIVACIONES
-- ==============================================================================

local DodgeSectionHeader = Instance.new("TextLabel")
DodgeSectionHeader.Size = UDim2.new(1, -24, 0, 28)
DodgeSectionHeader.Position = UDim2.new(0, 10, 0, 992)
DodgeSectionHeader.BackgroundColor3 = Color3.fromRGB(28, 36, 52)
DodgeSectionHeader.Text = "  🛡️ CONFIGURACIONES DE ESQUIVACIONES"
DodgeSectionHeader.TextColor3 = Color3.fromRGB(0, 235, 255)
DodgeSectionHeader.TextSize = 10
DodgeSectionHeader.Font = Enum.Font.GothamBold
DodgeSectionHeader.TextXAlignment = Enum.TextXAlignment.Left
DodgeSectionHeader.Parent = ConfigPage
Instance.new("UICorner", DodgeSectionHeader).CornerRadius = UDim.new(0, 6)

local MissileDodgeToggleBtn = Instance.new("TextButton")
MissileDodgeToggleBtn.Size = UDim2.new(1, -24, 0, 36)
MissileDodgeToggleBtn.Position = UDim2.new(0, 10, 0, 1026)
MissileDodgeToggleBtn.BackgroundColor3 = Color3.fromRGB(30, 150, 95)
MissileDodgeToggleBtn.Text = "🚀 ESQUIVA DE MISILES (CYBORG): ON"
MissileDodgeToggleBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
MissileDodgeToggleBtn.TextSize = 9
MissileDodgeToggleBtn.Font = Enum.Font.GothamBold
MissileDodgeToggleBtn.Parent = ConfigPage
Instance.new("UICorner", MissileDodgeToggleBtn).CornerRadius = UDim.new(0, 8)

MissileDodgeToggleBtn.MouseButton1Click:Connect(function()
    Config.DodgeMissilesEnabled = not Config.DodgeMissilesEnabled
    MissileDodgeToggleBtn.BackgroundColor3 = Config.DodgeMissilesEnabled and Color3.fromRGB(30, 150, 95) or Color3.fromRGB(65, 70, 85)
    MissileDodgeToggleBtn.Text = Config.DodgeMissilesEnabled and "🚀 ESQUIVA DE MISILES (CYBORG): ON" or "🚀 ESQUIVA DE MISILES (CYBORG): OFF"
    if not Config.DodgeMissilesEnabled then
        clearDodgeLatch()
    end
end)

createStepper(ConfigPage, 1068, "⏳ DURACIÓN TOTAL DE ESQUIVA DOBLE (SEG)",
    function() return string.format("Actual: %.2fs (%.2fs tramo 1 + %.2fs tramo 2)", Config.DiagDuration, Config.DiagDuration * 0.5, Config.DiagDuration * 0.5) end,
    function() Config.DiagDuration = math.max(0.30, Config.DiagDuration - 0.05) end,
    function() Config.DiagDuration = math.min(2.00, Config.DiagDuration + 0.05) end,
    false
)

createStepper(ConfigPage, 1122, "📦 TAMAÑO CAJA DE ESQUIVA (MEDIO LADO)",
    function() return string.format("Actual: ±%d studs desde punto inicial (X y Z)", Config.DodgeBoxHalfSize) end,
    function() Config.DodgeBoxHalfSize = math.max(40, Config.DodgeBoxHalfSize - 5) end,
    function() Config.DodgeBoxHalfSize = math.min(180, Config.DodgeBoxHalfSize + 5) end,
    false
)

createStepper(ConfigPage, 1176, "🏔️ TECHO MÁX. ALTURA EN ESQUIVA (Y)",
    function() return string.format("Actual: Máx Y=%d en esquiva 3D", Config.MaxDodgeHeightY) end,
    function() Config.MaxDodgeHeightY = math.max(110, Config.MaxDodgeHeightY - 5) end,
    function() Config.MaxDodgeHeightY = math.min(240, Config.MaxDodgeHeightY + 5) end,
    false
)

createStepper(ConfigPage, 1230, "🚨 DISTANCIA DE ESQUIVA (MISIL / SPIT)",
    function() return string.format("Actual: Misil <%d studs | Spit <%d studs", Config.DodgeTriggerDist, math.floor(Config.DodgeTriggerDist * 0.75)) end,
    function() Config.DodgeTriggerDist = math.max(15, Config.DodgeTriggerDist - 2) end,
    function() Config.DodgeTriggerDist = math.min(90, Config.DodgeTriggerDist + 2) end,
    false
)

createStepper(ConfigPage, 1284, "⚡ VELOCIDAD RÁFAGA EVASIVA (STUDS/S)",
    function() return string.format("Actual: %d studs/s al detectar proyectil", Config.DodgeBurstSpeed) end,
    function() Config.DodgeBurstSpeed = math.max(35, Config.DodgeBurstSpeed - 4) end,
    function() Config.DodgeBurstSpeed = math.min(120, Config.DodgeBurstSpeed + 4) end,
    false
)

createStepper(ConfigPage, 1338, "📡 RADIO VIGILANCIA ALREDEDOR (STUDS)",
    function() return string.format("Actual: %d studs alrededor de tu personaje", Config.RadarHorizRadius) end,
    function() Config.RadarHorizRadius = math.max(20, Config.RadarHorizRadius - 4) end,
    function() Config.RadarHorizRadius = math.min(140, Config.RadarHorizRadius + 4) end,
    false
)

createStepper(ConfigPage, 1392, "↗️ DESPLAZAMIENTO AL ESQUIVAR (LADO / ARRIBA)",
    function() return string.format("Actual: %d studs lateral / +%d studs arriba", Config.DodgeSideStuds, Config.DodgeUpStuds) end,
    function()
        Config.DodgeSideStuds = math.max(10, Config.DodgeSideStuds - 2)
        Config.DodgeUpStuds = math.max(4, Config.DodgeUpStuds - 2)
    end,
    function()
        Config.DodgeSideStuds = math.min(60, Config.DodgeSideStuds + 2)
        Config.DodgeUpStuds = math.min(30, Config.DodgeUpStuds + 2)
    end,
    false
)

createStepper(ConfigPage, 1446, "⬆️ ALTURA EXTRA AL DETECTAR JEFES",
    function() return string.format("Actual: +%d studs extra en el aire", Config.BossExtraHeight) end,
    function() Config.BossExtraHeight = math.max(0, Config.BossExtraHeight - 2) end,
    function() Config.BossExtraHeight = math.min(25, Config.BossExtraHeight + 2) end,
    false
)

FloatBtn.MouseButton1Click:Connect(function()
    MainFrame.Visible = not MainFrame.Visible
end)
