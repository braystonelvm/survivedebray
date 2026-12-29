-- DEFENSA NOCTURNA (antes saltar.lua / ZOMBIE HUB MASTER V17.4)
-- Auto-Gasolina Nocturna (<=200st, fuera de base, hasta 90%) + Auto-Repair + Pánico + Respiro + NoCollide Caché

-- ==============================================================================
-- ZOMBIE HUB MASTER V17.4: AUTO-GASOLINA + AUTO-REPAIR + RESPIRO + NOCOLLIDE
-- ==============================================================================

local Fluent = loadstring(game:HttpGet("https://github.com/dawid-scripts/Fluent/releases/latest/download/main.lua"))()

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local CoreGui = game:GetService("CoreGui")
local Lighting = game:GetService("Lighting")
local lp = Players.LocalPlayer
local mouse = lp:GetMouse()

-- Mantener cursor visible
RunService.RenderStepped:Connect(function()
    pcall(function()
        UserInputService.MouseIconEnabled = true
    end)
end)

local BaseCenter = Vector3.new(0, 0, 0)
local BASE_FORBIDDEN_RADIUS = 105

-- Esquinas de la base para refugio de asaltantes
local BASE_CORNERS = {
    Vector3.new(115.0, -1.9, 115.0),   -- C_SE
    Vector3.new(115.0, -1.7, -115.0),  -- C_NE
    Vector3.new(-115.0, -1.7, -115.0), -- C_NW
    Vector3.new(-115.0, -1.9, 115.0)   -- C_SW
}

local SECTOR_ROUTES = {
    SUR   = { Gate = Vector3.new(0, -1.9, 120.0),   Combat = Vector3.new(0, 14.5, 180.0) },
    NORTE = { Gate = Vector3.new(0, -1.7, -120.0),  Combat = Vector3.new(0, 14.5, -180.0) },
    ESTE  = { Gate = Vector3.new(120.0, -1.9, 0.0),  Combat = Vector3.new(180.0, 14.5, 0.0) },
    OESTE = { Gate = Vector3.new(-120.0, -1.9, 0.0), Combat = Vector3.new(-180.0, 14.5, 0.0) }
}

local PERIMETER_NODES = {
    { Name = "T_SUR",   Pos = Vector3.new(0, -1.9, 120.0),    Sector = "SUR" },
    { Name = "C_SE",    Pos = Vector3.new(115.0, -1.9, 115.0), Sector = nil },
    { Name = "T_ESTE",  Pos = Vector3.new(120.0, -1.9, 0.0),   Sector = "ESTE" },
    { Name = "C_NE",    Pos = Vector3.new(115.0, -1.7, -115.0),Sector = nil },
    { Name = "T_NORTE", Pos = Vector3.new(0, -1.7, -120.0),   Sector = "NORTE" },
    { Name = "C_NW",    Pos = Vector3.new(-115.0, -1.7, -115.0),Sector = nil },
    { Name = "T_OESTE", Pos = Vector3.new(-120.0, -1.9, 0.0),  Sector = "OESTE" },
    { Name = "C_SW",    Pos = Vector3.new(-115.0, -1.9, 115.0), Sector = nil }
}

local Config = {
    UserWantsAutoPilot = false,
    ZigZagEnabled = false,
    AttackMode = "Depredador",
    SwitchInterval = 0.5,
    LateralDist = 25,
    MoveSpeed = 150,
    EvadeBloaters = true,
    BloaterDangerDist = 20,
    BloaterRandomZigZag = true,
    BloaterExtraCooldown = 1.0,
    AutoRouteToWave = true,

    DepredadorBaseOvershoot = 5.0,
    DepredadorFarOvershoot = 25.0,

    -- RESPIRO AUTOMÁTICO (CADA N ZIGZAGS)
    BreatherEnabled = true,
    BreatherEveryZigZags = 5,
    BreatherDuration = 2.0,
    BreatherRetreatDist = 25.0,

    -- AUTO-GASOLINA NOCTURNA (SOLO FUERA DE BASE, SIN LAG)
    AutoFuelEnabled = true,
    FuelCheckInterval = 5.0,     -- Revisa el nivel cada 5 segundos
    FuelLowPct = 30,             -- Si baja de 30% empieza a buscar (configurable)
    FuelTargetPct = 90,          -- Llena hasta 90% (configurable)
    FuelScanRadius = 200,        -- Escaneo máximo 200 studs
    FuelApproachDist = 8.0,      -- Se acerca a 8 studs antes de enviarla al FuelHitbox

    -- ZOMBIES SIN COLISIÓN (CACHÉ OPTIMIZADO 0.3s)
    ZombieNoCollideEnabled = true,
    ZombieNoCollideInterval = 0.3,
    ZombieNoCollideRadius = 65,

    RetreatEnabled = true,
    LowHealthThreshold = 0.30,
    FullHealthThreshold = 0.95,
    RetreatDistance = 30.0,
    RetreatSpeed = 110,

    CombatAutoRescue = true,
    ManualDriveAutoRescue = false,
    SprintSpeed = 34,
    BunnyHop = true,
    RescueZombieScanDist = 100,
    MaxCarSearchDist = 350,

    -- AUTO-EAT
    AutoEatEnabled = true,
    EatHealthThreshold = 60,
    EatHungerThreshold = 80,
    EatScanRadius = 24,
    EatCooldown = 0.9,

    -- AUTO-REPARACIÓN SIEMPRE ACTIVA AL SUBIR A CUALQUIER AUTO
    AutoRepairEnabled = true,
    RepairInterval = 0.55,

    -- WATCHDOG DESATASCAMIENTO AUTOMÁTICO
    WatchdogEnabled = true,
    StuckTimeout = 3.5,
    MinMoveDistance = 2.0,
    MaxWheelDisplacement = 12
}

local WatchdogState = {
    LastPos = Vector3.zero,
    LastMoveTick = tick(),
    Status = "Iniciando...",
    TotalUnstucks = 0,
    IgnoredBrokenWheels = 0
}

local RepairState = {
    IsRepairing = false,
    NotifiedMissingHammer = false,
    Status = "Fuera del auto"
}

local FuelState = {
    IsSeekingFuel = false,
    CurrentFuel = 250,
    MaxFuel = 250,
    FuelPct = 100,
    TargetCan = nil,
    TargetPart = nil,
    RoadWp = nil,
    LastSendTick = 0,
    Status = "Tanque OK"
}

local CycleState = {
    IsDay = false,
    IsBanditRaid = false,
    Status = "Normal",
    NotifiedRaid = false
}

local BreatherState = {
    ZigZagCount = 0,
    IsResting = false,
    RestUntil = 0,
    RestAnchor = nil
}

local ProcessedZombies = {}
local SavedZombieCollide = {}

local CurrentTarget = nil
local TargetHighlight = nil
local ZigZagToggleInstance = nil
local CurrentActiveSector = "SUR"

local CachedCombatRoads = {}
local BloaterDangerMemory = {}
local CachedHordeClusterOffset = 0
local LastDrivenVehicle = nil
local IsInContingency = false
local PanicUnstuckRunning = false

local DefenseState = {
    IsRetreating = false,
    CurrentHP = 2500,
    MaxHP = 2500,
    HPRatio = 1.0,
    Source = "Desconocido"
}

local TransitState = {
    Active = false,
    Waypoints = {},
    Index = 1,
    TargetSector = "SUR"
}

local AutoEatState = {
    IsEating = false,
    LastEatTick = 0,
    Status = "Monitoreando..."
}

local PickUpRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Interaction"):WaitForChild("PickUpItem")

-- ==============================================================================
-- 1. DETECCIÓN DE SALUD, POSICIÓN Y JUGADOR
-- ==============================================================================

local function flatDist(a, b)
    local dx = a.X - b.X
    local dz = a.Z - b.Z
    return math.sqrt(dx * dx + dz * dz)
end

local function isInsideBase(pos)
    return flatDist(pos, BaseCenter) <= BASE_FORBIDDEN_RADIUS
end

local function getCharacterParts()
    local char = lp.Character
    local root = char and (char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Torso"))
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    return char, root, hum
end

local function getPlayerStats()
    local char, _, hum = getCharacterParts()
    if not hum then return 100, 100 end

    local hpPct = math.floor((hum.Health / math.max(hum.MaxHealth, 1)) * 100)
    local hunger = char:GetAttribute("Hunger") or lp:GetAttribute("Hunger")
    local maxHunger = char:GetAttribute("MaxHunger") or lp:GetAttribute("MaxHunger") or 100

    local hungerPct = 100
    if type(hunger) == "number" then
        hungerPct = math.floor((hunger / maxHunger) * 100)
    else
        local hVal = char:FindFirstChild("Hunger") or lp:FindFirstChild("Hunger")
        if hVal and (hVal:IsA("NumberValue") or hVal:IsA("IntValue")) then
            hungerPct = math.floor((hVal.Value / 100) * 100)
        end
    end

    return hpPct, hungerPct
end

local function getVehicleRootModel(seat)
    if not seat then return nil end
    local current = seat
    local topModel = seat:FindFirstAncestorOfClass("Model")
    while current and current ~= workspace do
        if current:IsA("Model") then
            topModel = current
            local pName = current.Parent and current.Parent.Name:lower() or ""
            if current.Parent == workspace or pName == "structures" or pName == "vehicles" or pName == "map" then
                return current
            end
        end
        current = current.Parent
    end
    return topModel
end

local function getCurrentVehicle()
    local _, _, hum = getCharacterParts()
    if hum and hum.SeatPart and hum.SeatPart:IsA("VehicleSeat") then
        local seat = hum.SeatPart
        local model = getVehicleRootModel(seat)
        if model then LastDrivenVehicle = model end
        return model, seat
    end
    return nil, nil
end

local function getTruckHealth(truck)
    if not truck then return 2500, 2500, 1.0, "Sin auto" end
    local foundHP, foundMax = nil, nil
    local src = "Desconocido"

    local config = truck:FindFirstChild("Configuration", true) or truck:FindFirstChild("Config", true)
    if config then
        local h = config:GetAttribute("Health") or config:GetAttribute("HP")
        local mh = config:GetAttribute("MaxHealth") or config:GetAttribute("MaxHP")
        if h and type(h) == "number" then foundHP = h; src = "Config.Attr" end
        if mh and type(mh) == "number" then foundMax = mh end

        if not foundHP then
            local vH = config:FindFirstChild("Health") or config:FindFirstChild("HP")
            if vH and vH:IsA("ValueBase") then foundHP = vH.Value; src = "Config.Value" end
            local vM = config:FindFirstChild("MaxHealth") or config:FindFirstChild("MaxHP")
            if vM and vM:IsA("ValueBase") then foundMax = vM.Value end
        end
    end

    if not foundHP then
        for _, obj in ipairs({truck, truck.PrimaryPart}) do
            if obj then
                for _, attr in ipairs({"Health", "HP", "Durability", "Vida"}) do
                    local val = obj:GetAttribute(attr)
                    if val and type(val) == "number" then
                        foundHP = val
                        foundMax = obj:GetAttribute("Max" .. attr) or 2500
                        src = "Model.Attr"
                        break
                    end
                end
            end
            if foundHP then break end
        end
    end

    if not foundHP then
        for _, desc in ipairs(truck:GetDescendants()) do
            if desc:IsA("NumberValue") or desc:IsA("IntValue") then
                local n = desc.Name:lower()
                if n == "health" or n == "hp" or n == "durability" then
                    foundHP = desc.Value
                    src = "Descendant.Value"
                    break
                end
            end
        end
    end

    if not foundHP then
        local mock = truck:FindFirstChild("MockHumanoid", true) or truck:FindFirstChildOfClass("Humanoid")
        if mock then
            foundHP = mock:GetAttribute("Health") or (mock:IsA("Humanoid") and mock.Health)
            foundMax = mock:GetAttribute("MaxHealth") or (mock:IsA("Humanoid") and mock.MaxHealth)
            src = "MockHumanoid"
        end
    end

    foundMax = foundMax or 2500
    foundHP = foundHP or foundMax
    local ratio = (foundMax > 0) and (foundHP / foundMax) or 1.0
    return foundHP, foundMax, ratio, src
end

-- ==============================================================================
-- 1.4 AUTO-GASOLINA NOCTURNA (CADA 5s, <=200st, FUERA DE BASE, HASTA 90%)
-- ==============================================================================

local function getTruckFuelInfo(truck)
    if not truck then return 250, 250, 100 end
    local f = truck:GetAttribute("Fuel")
    local mf = truck:GetAttribute("MaxFuel") or 250
    if type(f) == "number" and mf > 0 then
        return f, mf, math.clamp(math.floor((f / mf) * 100), 0, 100)
    end
    local config = truck:FindFirstChild("Configuration", true) or truck:FindFirstChild("Config", true)
    if config then
        f = config:GetAttribute("Fuel") or config:GetAttribute("Gas")
        mf = config:GetAttribute("MaxFuel") or config:GetAttribute("MaxGas") or 250
        if type(f) == "number" and mf > 0 then
            return f, mf, math.clamp(math.floor((f / mf) * 100), 0, 100)
        end
    end
    return 250, 250, 100
end

local function getFuelReceptor(truck, seat)
    if truck then
        local hitboxes = truck:FindFirstChild("Hitboxes")
        local fuelHitbox = hitboxes and hitboxes:FindFirstChild("FuelHitbox")
        if fuelHitbox and fuelHitbox:IsA("BasePart") then
            return fuelHitbox, fuelHitbox.Position
        end
        local body = truck:FindFirstChild("Body")
        local gasCap = body and body:FindFirstChild("GasCap", true)
        if gasCap and gasCap:IsA("BasePart") then
            return gasCap, gasCap.Position
        end
    end
    local refCF = (seat and seat.CFrame) or CFrame.new()
    return seat, (refCF * CFrame.new(-2.10, 0.75, 8.28)).Position
end

local function isRealFuelCan(entity)
    if not entity or not entity.Parent then return false end
    if tostring(entity:GetAttribute("ItemType") or "") == "Fuel" or (entity.Name == "Fuel" and entity:IsA("Model")) then
        return (entity:FindFirstChild("ItemDrag", true) or entity:FindFirstChildWhichIsA("DragDetector", true)) ~= nil
    end
    return false
end

local function findNearestFuelOutsideBase(myPos, maxRadius)
    local dropped = workspace:FindFirstChild("DroppedItems")
    if not dropped then return nil, nil end

    local bestEntity, bestPart, shortest = nil, nil, maxRadius
    for _, item in ipairs(dropped:GetChildren()) do
        if isRealFuelCan(item) then
            local part = item:IsA("BasePart") and item or (item.PrimaryPart or item:FindFirstChildWhichIsA("BasePart", true))
            if part and not isInsideBase(part.Position) then
                local d = flatDist(part.Position, myPos)
                if d <= shortest then
                    shortest = d
                    bestEntity = item
                    bestPart = part
                end
            end
        end
    end
    return bestEntity, bestPart
end

local function sendFuelToTruckZHUB(entity, mainPart, receptorPart, targetPos)
    if not entity or not entity.Parent or not mainPart or not mainPart.Parent then return end
    if entity:IsA("Model") then
        for _, p in ipairs(entity:GetDescendants()) do
            if p:IsA("BasePart") then p.Anchored = false end
        end
    elseif entity:IsA("BasePart") then
        entity.Anchored = false
    end

    local targetCF = CFrame.new(targetPos)
    if entity:IsA("Model") then entity:PivotTo(targetCF) else mainPart.CFrame = targetCF end
    mainPart.AssemblyLinearVelocity = Vector3.zero
    mainPart.AssemblyAngularVelocity = Vector3.zero

    if firetouchinterest and receptorPart then
        pcall(function()
            firetouchinterest(mainPart, receptorPart, 0)
            firetouchinterest(mainPart, receptorPart, 1)
        end)
    end
end

-- Monitor ligero cada 5 segundos (solo de noche, fuera de base)
task.spawn(function()
    while true do
        task.wait(Config.FuelCheckInterval)
        local truck, seat = getCurrentVehicle()
        if not truck or not seat then
            FuelState.IsSeekingFuel = false
            FuelState.TargetCan = nil
            FuelState.TargetPart = nil
            FuelState.RoadWp = nil
            FuelState.Status = "Fuera del auto"
            continue
        end

        local f, mf, pct = getTruckFuelInfo(truck)
        FuelState.CurrentFuel, FuelState.MaxFuel, FuelState.FuelPct = f, mf, pct

        -- Solo funciona de noche y con AutoFuel activado
        if not Config.AutoFuelEnabled or CycleState.IsDay or CycleState.IsBanditRaid then
            FuelState.IsSeekingFuel = false
            FuelState.TargetCan = nil
            FuelState.TargetPart = nil
            FuelState.RoadWp = nil
            FuelState.Status = string.format("%d%% (%s)", pct, CycleState.IsDay and "Solo noche" or "OFF")
            continue
        end

        if FuelState.IsSeekingFuel then
            if pct >= Config.FuelTargetPct then
                FuelState.IsSeekingFuel = false
                FuelState.TargetCan = nil
                FuelState.TargetPart = nil
                FuelState.RoadWp = nil
                FuelState.Status = string.format("Lleno (%d%%). Atacando.", pct)
            else
                -- Verificar si sigue existiendo bidón fuera de base
                local _, root = getCharacterParts()
                if root and (not FuelState.TargetCan or not FuelState.TargetCan.Parent or not FuelState.TargetPart or not FuelState.TargetPart.Parent or isInsideBase(FuelState.TargetPart.Position)) then
                    local nextCan, nextPart = findNearestFuelOutsideBase(root.Position, Config.FuelScanRadius)
                    if nextCan and nextPart then
                        FuelState.TargetCan = nextCan
                        FuelState.TargetPart = nextPart
                        FuelState.Status = string.format("Buscando gasolina (%d%% -> %d%%)", pct, Config.FuelTargetPct)
                    else
                        FuelState.IsSeekingFuel = false
                        FuelState.TargetCan = nil
                        FuelState.TargetPart = nil
                        FuelState.RoadWp = nil
                        FuelState.Status = string.format("Sin gasolina cerca (%d%%)", pct)
                    end
                end
            end
        else
            if pct < Config.FuelLowPct then
                local _, root = getCharacterParts()
                if root then
                    local can, part = findNearestFuelOutsideBase(root.Position, Config.FuelScanRadius)
                    if can and part then
                        FuelState.IsSeekingFuel = true
                        FuelState.TargetCan = can
                        FuelState.TargetPart = part
                        FuelState.RoadWp = nil
                        -- Si la gasolina está lejos, usar el nodo perimetral más cercano como paso por pista
                        local distCan = flatDist(root.Position, part.Position)
                        if distCan > 55 then
                            local bestNode, bestScore = nil, math.huge
                            for _, node in ipairs(PERIMETER_NODES) do
                                local dMe = flatDist(root.Position, node.Pos)
                                local dCan = flatDist(node.Pos, part.Position)
                                if dMe < distCan and dCan < distCan and (dMe + dCan) < bestScore then
                                    bestScore = dMe + dCan
                                    bestNode = node.Pos
                                end
                            end
                            FuelState.RoadWp = bestNode
                        end
                        FuelState.Status = string.format("Yendo a gasolina (%d%% -> %d%%)", pct, Config.FuelTargetPct)
                    else
                        FuelState.Status = string.format("Bajo (%d%%), sin bidones fuera de base", pct)
                    end
                end
            else
                FuelState.Status = string.format("OK (%d%% / %.0f/%.0f)", pct, f, mf)
            end
        end
    end
end)

-- ==============================================================================
-- 1.5 AUTO-REPARACIÓN SIEMPRE ACTIVA AL SUBIR A CUALQUIER AUTO
-- ==============================================================================

local function findRepairHammer()
    local char = lp.Character
    local bp = lp:FindFirstChild("Backpack")
    for _, cont in ipairs({char, bp}) do
        if cont then
            for _, item in ipairs(cont:GetChildren()) do
                if item:IsA("Tool") and (item.Name == "Repair Hammer" or item:GetAttribute("ToolType") == "RepairHammer") then
                    return item
                end
            end
        end
    end
    return nil
end

task.spawn(function()
    while true do
        task.wait(Config.RepairInterval)
        if not Config.AutoRepairEnabled then
            RepairState.IsRepairing = false
            RepairState.Status = "🔴 OFF"
            continue
        end

        local car, seat = getCurrentVehicle()
        if car and seat then
            local char, _, hum = getCharacterParts()
            local hammer = findRepairHammer()

            if not hammer then
                RepairState.IsRepairing = false
                RepairState.Status = "⚠️ Sin martillo (Repair Hammer)"
                if not RepairState.NotifiedMissingHammer then
                    RepairState.NotifiedMissingHammer = true
                    Fluent:Notify({
                        Title = "⚠️ FALTA MARTILLO",
                        Content = "No tienes Repair Hammer. Compra uno para activar la auto-reparación del auto.",
                        Duration = 4
                    })
                end
            else
                RepairState.NotifiedMissingHammer = false
                RepairState.IsRepairing = true
                RepairState.Status = "🔧 Reparando auto..."

                if char and hum and hum.Health > 0 then
                    if hammer.Parent ~= char then
                        pcall(function() hum:EquipTool(hammer) end)
                    end
                    local repairRemote = hammer:FindFirstChild("Repair", true)
                    if repairRemote and repairRemote:IsA("RemoteEvent") then
                        pcall(function() repairRemote:FireServer(car) end)
                    end
                end

                if car:GetAttribute("Dead") == true then
                    for _, p in ipairs(car:GetDescendants()) do
                        if p:IsA("ProximityPrompt") and fireproximityprompt then
                            pcall(function()
                                local oldHold = p.HoldDuration
                                p.HoldDuration = 0
                                fireproximityprompt(p, 0)
                                p.HoldDuration = oldHold
                            end)
                        end
                    end
                end
            end
        else
            RepairState.IsRepairing = false
            RepairState.NotifiedMissingHammer = false
            RepairState.Status = "Fuera del auto"
        end
    end
end)

-- ==============================================================================
-- 1.6 ZOMBIES SIN COLISIÓN (CACHÉ OPTIMIZADO, 0.3s, CanTouch = true)
-- ==============================================================================

local function restoreZombieCollisions()
    for part, origVal in pairs(SavedZombieCollide) do
        if part and part.Parent then
            pcall(function() part.CanCollide = origVal end)
        end
    end
    table.clear(SavedZombieCollide)
    table.clear(ProcessedZombies)
end

task.spawn(function()
    while true do
        task.wait(Config.ZombieNoCollideInterval)
        if not Config.ZombieNoCollideEnabled then
            if next(SavedZombieCollide) ~= nil or next(ProcessedZombies) ~= nil then
                restoreZombieCollisions()
            end
            continue
        end

        local char, root = getCharacterParts()
        if not root then continue end

        local myPos = root.Position
        local maxR = Config.ZombieNoCollideRadius
        local folder = workspace:FindFirstChild("Characters") or workspace

        for _, ent in ipairs(folder:GetChildren()) do
            if not ProcessedZombies[ent] and ent:IsA("Model") and ent ~= char and not Players:GetPlayerFromCharacter(ent) then
                local eRoot = ent:FindFirstChild("HumanoidRootPart") or ent.PrimaryPart
                if eRoot and (eRoot.Position - myPos).Magnitude <= maxR then
                    local hum = ent:FindFirstChildOfClass("Humanoid")
                    if hum then
                        ProcessedZombies[ent] = true
                        for _, p in ipairs(ent:GetDescendants()) do
                            if p:IsA("BasePart") then
                                if SavedZombieCollide[p] == nil then
                                    SavedZombieCollide[p] = p.CanCollide
                                end
                                p.CanCollide = false
                                p.CanTouch = true
                            end
                        end
                    end
                end
            end
        end

        for ent in pairs(ProcessedZombies) do
            if not ent.Parent then
                ProcessedZombies[ent] = nil
            end
        end
    end
end)

-- ==============================================================================
-- 2. DESATASCAMIENTO AUTOMÁTICO (LLANTAS + TRIPLE PIVOT)
-- ==============================================================================

local function areWheelsIntact(car, seat)
    if not car or not seat then return false, "Sin vehículo" end
    local seatPos = seat.Position

    for _, part in ipairs(car:GetDescendants()) do
        if part:IsA("BasePart") then
            local n = part.Name:lower()
            if n:find("wheel") or n:find("tire") or n:find("rueda") or n:find("llanta") then
                local distToSeat = (part.Position - seatPos).Magnitude
                if distToSeat > Config.MaxWheelDisplacement then
                    return false, string.format("Llanta '%s' desplazada (a %d studs)", part.Name, math.floor(distToSeat))
                end
            end
        end
    end
    return true, "Llantas intactas"
end

local function executeTriplePivot(car, seat)
    if not car or not seat then return end

    WatchdogState.TotalUnstucks = WatchdogState.TotalUnstucks + 1

    local function zeroVelocity()
        for _, p in ipairs(car:GetDescendants()) do
            if p:IsA("BasePart") then
                p.AssemblyLinearVelocity = Vector3.zero
                p.AssemblyAngularVelocity = Vector3.zero
            end
        end
    end

    local cf1 = car:GetPivot()
    local look1 = cf1.LookVector
    local flatLook = Vector3.new(look1.X, 0, look1.Z)
    if flatLook.Magnitude < 0.1 then flatLook = Vector3.new(0, 0, 1) else flatLook = flatLook.Unit end

    local targetPos1 = cf1.Position + Vector3.new(0, 4.0, 0) - (flatLook * 4.0)
    car:PivotTo(CFrame.lookAt(targetPos1, targetPos1 + flatLook))
    zeroVelocity()
    task.wait(0.1)

    local cf2 = car:GetPivot()
    local targetPos2 = cf2.Position + Vector3.new(0, 4.5, 0)
    car:PivotTo(CFrame.lookAt(targetPos2, targetPos2 + flatLook))
    zeroVelocity()
    task.wait(0.1)

    local cf3 = car:GetPivot()
    local targetPos3 = cf3.Position + Vector3.new(0, 5.0, 0)
    car:PivotTo(CFrame.lookAt(targetPos3, targetPos3 + flatLook))
    zeroVelocity()

    WatchdogState.LastPos = targetPos3
    WatchdogState.LastMoveTick = tick()
end

task.spawn(function()
    while true do
        task.wait(0.25)
        if Config.WatchdogEnabled then
            local car, seat = getCurrentVehicle()
            if car and seat then
                local currentPos = (car.PrimaryPart and car.PrimaryPart.Position) or seat.Position

                if Config.ZigZagEnabled and not IsInContingency and not CycleState.IsDay and not CycleState.IsBanditRaid and not BreatherState.IsResting then
                    local movedDist = (Vector3.new(currentPos.X, 0, currentPos.Z) - Vector3.new(WatchdogState.LastPos.X, 0, WatchdogState.LastPos.Z)).Magnitude

                    if movedDist >= Config.MinMoveDistance then
                        WatchdogState.LastPos = currentPos
                        WatchdogState.LastMoveTick = tick()
                        WatchdogState.Status = "En avance continuo"
                    else
                        local stuckTime = tick() - WatchdogState.LastMoveTick
                        if stuckTime >= Config.StuckTimeout then
                            local intact, reason = areWheelsIntact(car, seat)
                            if intact then
                                WatchdogState.Status = "🚨 Atasco detectado -> Ejecutando Triple PivotTo..."
                                executeTriplePivot(car, seat)
                            else
                                WatchdogState.IgnoredBrokenWheels = WatchdogState.IgnoredBrokenWheels + 1
                                WatchdogState.Status = "⚠️ Ignorado: " .. reason
                                WatchdogState.LastMoveTick = tick() + 2.0
                            end
                        else
                            WatchdogState.Status = string.format("Inmóvil %.1fs / %.1fs", stuckTime, Config.StuckTimeout)
                        end
                    end
                else
                    WatchdogState.LastPos = currentPos
                    WatchdogState.LastMoveTick = tick()
                    WatchdogState.Status = BreatherState.IsResting and "En respiro (pausado)" or "Inactivo / Pausado"
                end
            else
                WatchdogState.LastMoveTick = tick()
                WatchdogState.Status = "Fuera del vehículo"
            end
        end
    end
end)

-- ==============================================================================
-- 3. DETECTOR DÍA / NOCHE / ASALTANTES Y RESGUARDO EN ESQUINA
-- ==============================================================================

local function getClosestBaseCorner(pos)
    local bestCorner = BASE_CORNERS[1]
    local minDist = math.huge
    for _, corner in ipairs(BASE_CORNERS) do
        local d = (Vector3.new(pos.X, 0, pos.Z) - Vector3.new(corner.X, 0, corner.Z)).Magnitude
        if d < minDist then
            minDist = d
            bestCorner = corner
        end
    end
    return bestCorner
end

local function checkDayAndRaidState()
    local isNight = workspace:GetAttribute("Night")
    if isNight == nil then
        isNight = (Lighting.ClockTime >= 18.0 or Lighting.ClockTime <= 6.0)
    end
    local isDay = not isNight

    local isRaid = workspace:GetAttribute("BanditRaid") == true
        or workspace:GetAttribute("Raid") == true
        or tostring(workspace:GetAttribute("Event") or ""):lower():find("bandit") ~= nil

    CycleState.IsDay = isDay
    CycleState.IsBanditRaid = isRaid

    if isRaid then
        CycleState.Status = "Asaltantes"
        if not CycleState.NotifiedRaid then
            CycleState.NotifiedRaid = true
            Fluent:Notify({
                Title = "⚠️ NOCHE DE ASALTANTES",
                Content = "Noche de asaltantes, no se puede atacar. Resguardando en la esquina...",
                Duration = 4
            })
        end
    else
        CycleState.NotifiedRaid = false
        if isDay then
            CycleState.Status = "Día"
        else
            CycleState.Status = "Noche"
        end
    end
end

workspace:GetAttributeChangedSignal("Night"):Connect(checkDayAndRaidState)
workspace:GetAttributeChangedSignal("BanditRaid"):Connect(checkDayAndRaidState)
workspace:GetAttributeChangedSignal("CurrentDay"):Connect(checkDayAndRaidState)

task.spawn(function()
    while true do
        task.wait(1.0)
        checkDayAndRaidState()
    end
end)

-- ==============================================================================
-- 4. CONSUMO DE ZANAHORIAS EN SUELO
-- ==============================================================================

local function isGoldenCarrot(item)
    if item:GetAttribute("Golden") == true or item:GetAttribute("Rarity") == "Golden" then
        return true
    end
    local mainPart = item:FindFirstChild("MainPart") or item:FindFirstChildWhichIsA("BasePart")
    if mainPart then
        if mainPart.Material == Enum.Material.Metal or mainPart.Color.R > 0.9 then
            return true
        end
    end
    return false
end

local function findBestGroundFood(onlyGolden)
    local _, root = getCharacterParts()
    if not root then return nil end

    local dropped = workspace:FindFirstChild("DroppedItems")
    if not dropped then return nil end

    local myPos = root.Position
    local bestItem = nil
    local maxRadius = Config.EatScanRadius
    local shortestDistSq = maxRadius * maxRadius

    for _, item in ipairs(dropped:GetChildren()) do
        local isFood = (item:GetAttribute("ItemType") == "Food") or item.Name:lower():find("carrot")
        if isFood and item:GetAttribute("CanPickUp") ~= false then
            local isGold = isGoldenCarrot(item)
            if not onlyGolden or isGold then
                local part = item:IsA("BasePart") and item or (item.PrimaryPart or item:FindFirstChildWhichIsA("BasePart"))
                if part then
                    local pPos = part.Position
                    local dx = pPos.X - myPos.X
                    local dz = pPos.Z - myPos.Z
                    if math.abs(dx) <= maxRadius and math.abs(dz) <= maxRadius then
                        local dy = pPos.Y - myPos.Y
                        local distSq = (dx * dx) + (dy * dy) + (dz * dz)
                        if distSq <= shortestDistSq then
                            shortestDistSq = distSq
                            bestItem = item
                        end
                    end
                end
            end
        end
    end
    return bestItem
end

local function eatGroundFood(onlyGolden)
    if AutoEatState.IsEating then return end
    if (tick() - AutoEatState.LastEatTick) < Config.EatCooldown then return end

    local char, _, hum = getCharacterParts()
    if not hum or hum.Health <= 0 then return end

    local targetFood = findBestGroundFood(onlyGolden)
    if not targetFood then
        AutoEatState.Status = onlyGolden and "⚠️ Buscando Dorada..." or "⚠️ Sin comida en suelo"
        return
    end

    AutoEatState.IsEating = true
    local isGold = isGoldenCarrot(targetFood)
    AutoEatState.Status = isGold and "✨ Comiendo DORADA..." or "🥕 Comiendo Normal..."

    local previousTool = nil
    for _, item in ipairs(char:GetChildren()) do
        if item:IsA("Tool") then
            previousTool = item
            break
        end
    end

    pcall(function() PickUpRemote:FireServer(targetFood) end)

    local foodTool = nil
    local startWait = tick()
    while (tick() - startWait) < 0.6 do
        for _, cont in ipairs({char, lp:FindFirstChild("Backpack")}) do
            if cont then
                for _, item in ipairs(cont:GetChildren()) do
                    if item:IsA("Tool") and (item:GetAttribute("ItemType") == "Food" or item.Name:lower():find("carrot")) then
                        foodTool = item
                        break
                    end
                end
            end
        end
        if foodTool then break end
        task.wait(0.04)
    end

    if foodTool then
        if foodTool.Parent ~= char then
            hum:EquipTool(foodTool)
            task.wait(0.05)
        end
        pcall(function() foodTool:Activate() end)
        local useRemote = foodTool:FindFirstChild("Use") or foodTool:FindFirstChild("Consume")
        if useRemote and useRemote:IsA("RemoteEvent") then
            pcall(function() useRemote:FireServer() end)
        end
        task.wait(0.20)
    end

    if previousTool and previousTool.Parent then
        hum:EquipTool(previousTool)
    end

    AutoEatState.LastEatTick = tick()
    AutoEatState.IsEating = false
end

task.spawn(function()
    while true do
        task.wait(0.35)
        if Config.AutoEatEnabled then
            local hpPct, hungerPct = getPlayerStats()
            if hpPct <= Config.EatHealthThreshold then
                eatGroundFood(true)
            elseif hungerPct <= Config.EatHungerThreshold then
                eatGroundFood(false)
            else
                AutoEatState.Status = string.format("🟢 OK (Vida: %d%% | Comida: %d%%)", hpPct, hungerPct)
            end
        else
            AutoEatState.Status = "🔴 OFF"
        end
    end
end)

-- ==============================================================================
-- 5. RUTAS Y SECTORES
-- ==============================================================================

local function clearHighlight()
    if TargetHighlight then TargetHighlight:Destroy(); TargetHighlight = nil end
end

local function applyHighlight(obj)
    clearHighlight()
    if obj then
        TargetHighlight = Instance.new("Highlight")
        TargetHighlight.Name = "CustomTargetHighlight"
        TargetHighlight.FillColor = Color3.fromRGB(255, 30, 60)
        TargetHighlight.OutlineColor = Color3.fromRGB(255, 255, 255)
        TargetHighlight.FillTransparency = 0.4
        TargetHighlight.Adornee = obj
        TargetHighlight.Parent = obj
    end
end

task.spawn(function()
    task.wait(1.0)
    local mapFolder = workspace:FindFirstChild("Map") or workspace:FindFirstChild("Tiles") or workspace
    for secName, routeData in pairs(SECTOR_ROUTES) do
        local cPos = routeData.Combat
        local best, shortest = nil, 90
        for _, obj in ipairs(mapFolder:GetDescendants()) do
            if obj:IsA("BasePart") or obj:IsA("Model") then
                local n = obj.Name:lower()
                if (n:find("straight") or n:find("road") or n:find("pista")) and not n:find("corner") and not n:find("tsection") and not n:find("section") then
                    local p = obj:IsA("Model") and select(1, obj:GetBoundingBox()).Position or obj.Position
                    local dist = (p - cPos).Magnitude
                    if dist < shortest and (p - BaseCenter).Magnitude >= 135 then
                        shortest = dist
                        best = obj
                    end
                end
            end
        end
        CachedCombatRoads[secName] = best
    end
end)

local function getCombatStraightRoad(secName)
    if CachedCombatRoads[secName] and CachedCombatRoads[secName].Parent then
        return CachedCombatRoads[secName]
    end
    return nil
end

local function lineCrossesBaseCenter(p1, p2)
    local d = p2 - p1
    local dLen = d.Magnitude
    if dLen == 0 then return false end
    local dUnit = d.Unit
    local toCenter = BaseCenter - p1
    local t = math.clamp(toCenter:Dot(dUnit), 0, dLen)
    local closestPoint = p1 + (dUnit * t)
    return (Vector3.new(closestPoint.X, 0, closestPoint.Z) - Vector3.new(BaseCenter.X, 0, BaseCenter.Z)).Magnitude < BASE_FORBIDDEN_RADIUS
end

local function calculateDynamicRoadPath(currentPos, targetSector)
    local targetGateIdx = 1
    for idx, node in ipairs(PERIMETER_NODES) do
        if node.Sector == targetSector then
            targetGateIdx = idx
            break
        end
    end

    local closestIdx = 1
    local minDist = math.huge
    for idx, node in ipairs(PERIMETER_NODES) do
        local d = (Vector3.new(currentPos.X, 0, currentPos.Z) - Vector3.new(node.Pos.X, 0, node.Pos.Z)).Magnitude
        if lineCrossesBaseCenter(currentPos, node.Pos) then d = d + 500 end
        if d < minDist then
            minDist = d
            closestIdx = idx
        end
    end

    local waypoints = {}
    table.insert(waypoints, PERIMETER_NODES[closestIdx].Pos)

    if closestIdx ~= targetGateIdx then
        local total = #PERIMETER_NODES
        local fSteps = (targetGateIdx - closestIdx) % total
        local bSteps = (closestIdx - targetGateIdx) % total
        local dir = (fSteps <= bSteps) and 1 or -1
        local cur = closestIdx

        while cur ~= targetGateIdx do
            cur = cur + dir
            if cur > total then cur = 1 end
            if cur < 1 then cur = total end
            table.insert(waypoints, PERIMETER_NODES[cur].Pos)
        end
    end

    table.insert(waypoints, SECTOR_ROUTES[targetSector].Combat)
    return waypoints
end

local function startDynamicSectorTransition(newSector)
    local _, root = getCharacterParts()
    local carPos = root and root.Position or BaseCenter
    local wps = calculateDynamicRoadPath(carPos, newSector)
    TransitState.Active = true
    TransitState.Waypoints = wps
    TransitState.Index = 1
    TransitState.TargetSector = newSector
    BreatherState.IsResting = false
    BreatherState.ZigZagCount = 0
    CurrentTarget = nil
    clearHighlight()

    Fluent:Notify({
        Title = "🚗 RUTA PERIMETRAL: " .. newSector,
        Content = string.format("Bordeando la base hacia la entrada del %s...", newSector),
        Duration = 3
    })
end

local function parseSectorFromAttribute(val)
    local vec = nil
    if typeof(val) == "Vector3" then
        vec = val
    elseif type(val) == "string" then
        local x, y, z = val:match("([^,]+)%s*,%s*([^,]+)%s*,%s*([^,]+)")
        if x and y and z then vec = Vector3.new(tonumber(x), tonumber(y), tonumber(z)) end
    end
    if not vec then return "DESCONOCIDO" end
    if math.abs(vec.Z) > math.abs(vec.X) then
        return (vec.Z > 0) and "SUR" or "NORTE"
    else
        return (vec.X > 0) and "ESTE" or "OESTE"
    end
end

workspace:GetAttributeChangedSignal("IncomingPosition"):Connect(function()
    local rawVal = workspace:GetAttribute("IncomingPosition")
    if rawVal then
        local sec = parseSectorFromAttribute(rawVal)
        if sec ~= "DESCONOCIDO" and sec ~= CurrentActiveSector then
            CurrentActiveSector = sec
            if Config.AutoRouteToWave and Config.ZigZagEnabled then
                startDynamicSectorTransition(sec)
            end
        end
    end
end)

local function isValidZombie(entity)
    if not entity or not entity:IsA("Model") or entity == lp.Character or Players:GetPlayerFromCharacter(entity) then
        return false
    end
    local name = entity.Name:lower()
    if name:find("dropped") or name:find("bag") or name:find("loot") or name:find("item")
       or name:find("crate") or name:find("debris") or name:find("corpse") or name:find("ragdoll")
       or name:find("car") or name:find("fence") or name:find("door") then
        return false
    end
    local hum = entity:FindFirstChildOfClass("Humanoid")
    if not hum or hum.Health <= 0 then return false end
    local root = entity:FindFirstChild("HumanoidRootPart") or entity:FindFirstChild("Torso") or entity.PrimaryPart
    return root ~= nil, root
end

-- ==============================================================================
-- 6. DENSIDAD LATERAL DEPREDADOR
-- ==============================================================================

task.spawn(function()
    while true do
        task.wait(0.15)
        if Config.ZigZagEnabled and Config.AttackMode == "Depredador" and CurrentTarget and not IsInContingency and not TransitState.Active and not BreatherState.IsResting and not FuelState.IsSeekingFuel then
            local tPos = CurrentTarget:IsA("BasePart") and CurrentTarget.Position or select(1, CurrentTarget:GetBoundingBox()).Position
            if tPos then
                local radialVec = Vector3.new(tPos.X - BaseCenter.X, 0, tPos.Z - BaseCenter.Z)
                local roadLengthDir = radialVec.Magnitude > 0 and radialVec.Unit or Vector3.new(0, 0, 1)
                local roadWidthDir = Vector3.new(-roadLengthDir.Z, 0, roadLengthDir.X)

                local charFolder = workspace:FindFirstChild("Characters") or workspace
                local lateralSum, count = 0, 0

                for _, entity in ipairs(charFolder:GetChildren()) do
                    local valid, eRoot = isValidZombie(entity)
                    if valid then
                        local offset = eRoot.Position - tPos
                        local distAlong = math.abs(offset:Dot(roadLengthDir))
                        local distLateral = offset:Dot(roadWidthDir)

                        if distAlong <= 55 and math.abs(distLateral) <= Config.LateralDist + 10 then
                            lateralSum = lateralSum + distLateral
                            count = count + 1
                        end
                    end
                end
                CachedHordeClusterOffset = count > 0 and math.clamp(lateralSum / count, -Config.LateralDist * 0.8, Config.LateralDist * 0.8) or 0
            end
        else
            CachedHordeClusterOffset = 0
        end
    end
end)

-- ==============================================================================
-- 7. RESCATE CON SALTO CONTROLADO
-- ==============================================================================

local function applyBrake(duration)
    duration = duration or 1.0
    task.spawn(function()
        local endTime = tick() + duration
        while tick() < endTime do
            local carModel, seat = getCurrentVehicle()
            local primary = carModel and (carModel.PrimaryPart or seat)
            if primary then
                primary.AssemblyLinearVelocity = Vector3.new(0, primary.AssemblyLinearVelocity.Y, 0)
                primary.AssemblyAngularVelocity = Vector3.zero
            end
            RunService.Heartbeat:Wait()
        end
    end)
end

local function locateTargetCar()
    local _, root = getCharacterParts()
    if not root then return nil, nil end

    if LastDrivenVehicle and LastDrivenVehicle.Parent then
        local seat = LastDrivenVehicle:FindFirstChild("DriveSeat") or LastDrivenVehicle:FindFirstChildWhichIsA("VehicleSeat")
        if seat then return LastDrivenVehicle, seat end
    end

    local myPos = root.Position
    local bestSeat, bestModel = nil, nil
    local shortestDist = Config.MaxCarSearchDist
    local container = workspace:FindFirstChild("Structures") or workspace

    for _, model in ipairs(container:GetChildren()) do
        if model:IsA("Model") then
            local seat = model:FindFirstChild("DriveSeat") or model:FindFirstChildWhichIsA("VehicleSeat")
            if seat then
                local dist = (seat.Position - myPos).Magnitude
                if dist < shortestDist then
                    shortestDist = dist
                    bestSeat = seat
                    bestModel = model
                end
            end
        end
    end
    return bestModel, bestSeat
end

local function executeGroundRescue(onBoardCallback)
    if IsInContingency then return end
    local char, root, hum = getCharacterParts()
    if not root or not hum or hum.Health <= 0 then return end

    if hum.SeatPart and hum.SeatPart:IsA("VehicleSeat") then
        if onBoardCallback then onBoardCallback() end
        return
    end

    local carModel, seat = locateTargetCar()
    if not carModel or not seat then return end

    IsInContingency = true
    LastDrivenVehicle = carModel

    local runTimeout = tick() + 9.0
    local jumpsInWindow = 0
    local lastJumpTick = 0

    while IsInContingency and tick() < runTimeout do
        RunService.Heartbeat:Wait()
        if not hum or hum.Health <= 0 then break end
        if hum.SeatPart and hum.SeatPart:IsA("VehicleSeat") then break end

        local hoodPos = (seat.CFrame * CFrame.new(0, 0, -6.5)).Position
        local diff = hoodPos - root.Position
        local horiz = Vector3.new(diff.X, 0, diff.Z)
        local dist = horiz.Magnitude

        if dist <= 6.5 then
            if carModel:GetAttribute("Dead") == true then
                local p = carModel:FindFirstChildWhichIsA("ProximityPrompt", true)
                if p and fireproximityprompt then
                    pcall(function() fireproximityprompt(p) end)
                    pcall(function() fireproximityprompt(p, 0) end)
                end
                task.wait(0.2)
            end

            local sitP = seat:FindFirstChild("SitPrompt") or seat:FindFirstChildOfClass("ProximityPrompt")
            if sitP and fireproximityprompt then
                pcall(function() fireproximityprompt(sitP) end)
                pcall(function() fireproximityprompt(sitP, 0) end)
            end
            hum:ChangeState(Enum.HumanoidStateType.Seated)
            pcall(function() seat:Sit(hum) end)
            task.wait(0.2)
            break
        end

        local avoidVector = Vector3.zero
        local charFolder = workspace:FindFirstChild("Characters") or workspace

        for _, ent in ipairs(charFolder:GetChildren()) do
            if ent:IsA("Model") and ent ~= char and not Players:GetPlayerFromCharacter(ent) then
                local eRoot = ent:FindFirstChild("HumanoidRootPart") or ent.PrimaryPart
                if eRoot then
                    local offset = root.Position - eRoot.Position
                    local eDist = offset.Magnitude
                    if eDist <= Config.RescueZombieScanDist and eDist <= 14.0 and eDist > 0.5 then
                        avoidVector = avoidVector + (Vector3.new(offset.X, 0, offset.Z).Unit * (15.0 - eDist) * 1.8)
                    end
                end
            end
        end

        local runDir = (horiz.Unit + avoidVector).Unit
        root.AssemblyLinearVelocity = Vector3.new(runDir.X * Config.SprintSpeed, root.AssemblyLinearVelocity.Y, runDir.Z * Config.SprintSpeed)
        hum:MoveTo(root.Position + runDir * 10)

        if Config.BunnyHop then
            local now = tick()
            if jumpsInWindow >= 3 then
                if (now - lastJumpTick) >= 1.0 then
                    jumpsInWindow = 0
                end
            elseif (now - lastJumpTick) >= 0.40 then
                hum.Jump = true
                lastJumpTick = now
                jumpsInWindow = jumpsInWindow + 1
            end
        end
    end

    IsInContingency = false
    if onBoardCallback then onBoardCallback() end
end

-- ==============================================================================
-- 8. RETIRADA TÁCTICA Y MEMORIA DE BLOATERS
-- ==============================================================================

task.spawn(function()
    while true do
        task.wait(0.25)
        local truck = getCurrentVehicle()

        if truck then
            local hp, maxHp, ratio, src = getTruckHealth(truck)
            DefenseState.CurrentHP = hp
            DefenseState.MaxHP = maxHp
            DefenseState.HPRatio = ratio
            DefenseState.Source = src

            if Config.RetreatEnabled then
                if not DefenseState.IsRetreating and ratio <= Config.LowHealthThreshold then
                    DefenseState.IsRetreating = true
                    Fluent:Notify({
                        Title = "🛡️ RETIRADA TÁCTICA",
                        Content = string.format("Vida al %.0f%%. Retrocediendo 30 studs.", ratio * 100),
                        Duration = 2.5
                    })
                elseif DefenseState.IsRetreating and ratio >= Config.FullHealthThreshold then
                    DefenseState.IsRetreating = false
                    Fluent:Notify({
                        Title = "⚔️ SALUD RECUPERADA",
                        Content = "Vida al 95%. Reanudando combate.",
                        Duration = 2.5
                    })
                end
            else
                DefenseState.IsRetreating = false
            end
        else
            DefenseState.IsRetreating = false
            local shouldRescue = false
            local _, _, hum = getCharacterParts()

            if hum and hum.Health > 0 and (not hum.SeatPart or not hum.SeatPart:IsA("VehicleSeat")) then
                if Config.ZigZagEnabled and Config.CombatAutoRescue then
                    shouldRescue = true
                elseif (not Config.ZigZagEnabled) and Config.ManualDriveAutoRescue then
                    shouldRescue = true
                end
            end

            if shouldRescue and not IsInContingency then
                task.spawn(function()
                    executeGroundRescue(function()
                        if not Config.ZigZagEnabled then
                            Fluent:Notify({
                                Title = "🚗 RESCATE MANUAL LISTO",
                                Content = "A bordo del vehículo. Conducción manual activa.",
                                Duration = 2.5
                            })
                        end
                    end)
                end)
            end
        end
    end
end)

-- Radar Bloater con persistencia de 1 segundo extra
task.spawn(function()
    while true do
        task.wait(0.2)
        if Config.EvadeBloaters and not IsInContingency then
            local _, root = getCharacterParts()
            local myPos = root and root.Position or BaseCenter
            local now = tick()
            local folder = workspace:FindFirstChild("Characters")

            if folder then
                for _, ent in ipairs(folder:GetChildren()) do
                    if ent:IsA("Model") and ent ~= lp.Character then
                        local n = ent.Name:lower()
                        if n:find("bloat") or n:find("boom") then
                            local r = ent:FindFirstChild("HumanoidRootPart") or ent.PrimaryPart
                            if r and (r.Position - myPos).Magnitude <= 80 then
                                local h = ent:FindFirstChildOfClass("Humanoid")
                                if (h and h.Health <= 50) or ent:GetAttribute("Dead") == true then
                                    local key = string.format("%.0f_%.0f", r.Position.X, r.Position.Z)
                                    BloaterDangerMemory[key] = {
                                        Position = r.Position,
                                        ExpiresAt = now + Config.BloaterExtraCooldown + 0.5
                                    }
                                end
                            end
                        end
                    end
                end
            end

            for k, data in pairs(BloaterDangerMemory) do
                if now > data.ExpiresAt then
                    BloaterDangerMemory[k] = nil
                end
            end
        else
            table.clear(BloaterDangerMemory)
        end
    end
end)

-- ==============================================================================
-- 9. INTERFAZ FLUENT
-- ==============================================================================

local Window = Fluent:CreateWindow({
    Title = "ZOMBIE HUB | MASTER V17.4",
    SubTitle = "Auto-Gasolina + Auto-Repair + Respiro + NoCollide",
    TabWidth = 160,
    Size = UDim2.fromOffset(600, 520),
    Acrylic = false,
    Theme = "Darker",
    MinimizeKey = Enum.KeyCode.RightControl
})

local Tabs = {
    Combat  = Window:AddTab({ Title = "Combate", Icon = "crosshair" }),
    Defense = Window:AddTab({ Title = "Defensa & Esquive", Icon = "shield" }),
    AutoEat = Window:AddTab({ Title = "Auto-Comer", Icon = "utensils" }),
    Rescue  = Window:AddTab({ Title = "Auto-Rescate", Icon = "user-check" }),
    Horde   = Window:AddTab({ Title = "Radar", Icon = "radar" })
}

-- PESTAÑA COMBATE
Tabs.Combat:AddSection("Controles de Embestida")

ZigZagToggleInstance = Tabs.Combat:AddToggle("ZigZagToggle", {
    Title = "Activar Movimiento Automático",
    Default = false,
    Callback = function(v)
        Config.UserWantsAutoPilot = v
        Config.ZigZagEnabled = v
        if not v then
            BreatherState.IsResting = false
            BreatherState.ZigZagCount = 0
            FuelState.IsSeekingFuel = false
        end
    end
})

Tabs.Combat:AddDropdown("ModeDropdown", {
    Title = "Modo de Ataque / Patrón",
    Values = { "Depredador", "Torbellino", "Zigzag Clásico", "Rombo", "Círculo", "Cuadrado", "Zigzag Caótico" },
    Default = "Depredador",
    Callback = function(v) Config.AttackMode = v end
})

Tabs.Combat:AddSlider("SpeedSlider", {
    Title = "Velocidad de Embestida",
    Default = 150,
    Min = 20,
    Max = 220,
    Rounding = 0,
    Callback = function(v) Config.MoveSpeed = v end
})

Tabs.Combat:AddSlider("DistSlider", {
    Title = "Amplitud Lateral (Studs)",
    Default = 25,
    Min = 2,
    Max = 70,
    Rounding = 0,
    Callback = function(v) Config.LateralDist = v end
})

Tabs.Combat:AddSlider("DepredadorFarSlider", {
    Title = "Depredador: Rebase Hacia Horda (Studs)",
    Default = 25,
    Min = 0,
    Max = 60,
    Rounding = 0,
    Callback = function(v) Config.DepredadorFarOvershoot = v end
})

Tabs.Combat:AddSlider("DepredadorBaseSlider", {
    Title = "Depredador: Rebase Hacia Base (Studs)",
    Default = 5,
    Min = 0,
    Max = 40,
    Rounding = 0,
    Callback = function(v) Config.DepredadorBaseOvershoot = v end
})

Tabs.Combat:AddToggle("AutoRouteToggle", {
    Title = "🚗 Auto-Ruta Dinámica por Pistas",
    Default = true,
    Callback = function(v) Config.AutoRouteToWave = v end
})

Tabs.Combat:AddSection("Respiro Automático")

Tabs.Combat:AddToggle("BreatherToggle", {
    Title = "😮‍💨 Respiro (Retrocede y espera cada N zigzags)",
    Description = "Retrocede hacia base, espera 2s y vuelve a atacar",
    Default = true,
    Callback = function(v)
        Config.BreatherEnabled = v
        if not v then
            BreatherState.IsResting = false
            BreatherState.ZigZagCount = 0
        end
    end
})

Tabs.Combat:AddSlider("BreatherEverySlider", {
    Title = "Respiro: Cada cuántos zigzags",
    Default = 5,
    Min = 2,
    Max = 15,
    Rounding = 0,
    Callback = function(v) Config.BreatherEveryZigZags = v end
})

Tabs.Combat:AddSlider("BreatherDurSlider", {
    Title = "Respiro: Segundos de espera",
    Default = 2,
    Min = 1,
    Max = 6,
    Rounding = 1,
    Callback = function(v) Config.BreatherDuration = v end
})

Tabs.Combat:AddSlider("BreatherDistSlider", {
    Title = "Respiro: Retroceso hacia base (Studs)",
    Default = 25,
    Min = 10,
    Max = 55,
    Rounding = 0,
    Callback = function(v) Config.BreatherRetreatDist = v end
})

-- PESTAÑA DEFENSA
Tabs.Defense:AddSection("Auto-Gasolina Nocturna (Fuera de Base, Sin Lag)")

Tabs.Defense:AddToggle("AutoFuelToggle", {
    Title = "⛽ Auto-Gasolina Nocturna (<=200st -> FuelHitbox)",
    Description = "Revisa cada 5s de noche. Ignora todo dentro de la base.",
    Default = true,
    Callback = function(v)
        Config.AutoFuelEnabled = v
        if not v then
            FuelState.IsSeekingFuel = false
            FuelState.TargetCan = nil
            FuelState.TargetPart = nil
            FuelState.RoadWp = nil
        end
    end
})

Tabs.Defense:AddSlider("FuelLowSlider", {
    Title = "Buscar Gasolina si Baja de (%)",
    Default = 30,
    Min = 10,
    Max = 75,
    Rounding = 0,
    Callback = function(v) Config.FuelLowPct = v end
})

Tabs.Defense:AddSlider("FuelTargetSlider", {
    Title = "Llenar Gasolina Hasta (%)",
    Default = 90,
    Min = 50,
    Max = 100,
    Rounding = 0,
    Callback = function(v) Config.FuelTargetPct = v end
})

Tabs.Defense:AddSection("Zombies Sin Colisión (Caché Optimizado 0.3s)")

Tabs.Defense:AddToggle("ZombieNoCollideToggle", {
    Title = "👻 Zombies Sin Colisión (CanTouch = true)",
    Description = "Caché por zombie cada 0.3s para evitar lag y hundimientos",
    Default = true,
    Callback = function(v)
        Config.ZombieNoCollideEnabled = v
        if not v then restoreZombieCollisions() end
    end
})

Tabs.Defense:AddSection("Auto-Reparación con Martillo (Siempre Activa)")

Tabs.Defense:AddToggle("AutoRepairToggle", {
    Title = "🔧 Auto-Reparar Cualquier Auto al Subir",
    Description = "Funciona aunque el ataque/auto-piloto esté apagado",
    Default = true,
    Callback = function(v)
        Config.AutoRepairEnabled = v
        RepairState.NotifiedMissingHammer = false
    end
})

Tabs.Defense:AddSection("Evasión de Bloaters (Anti-Explosión)")

Tabs.Defense:AddToggle("EvadeBloatersToggle", {
    Title = "💣 Esquivar Explosión de Bloaters",
    Default = true,
    Callback = function(v) Config.EvadeBloaters = v end
})

Tabs.Defense:AddToggle("BloaterZigZagToggle", {
    Title = "🌪️ Evasión Bloater con ZigZag Random",
    Description = "Hace zigzag dinámico y errático al esquivar para no trabarse ni salir volando",
    Default = true,
    Callback = function(v) Config.BloaterRandomZigZag = v end
})

Tabs.Defense:AddSlider("BloaterDistSlider", {
    Title = "Distancia Evasión Bloater (Studs)",
    Default = 20,
    Min = 10,
    Max = 50,
    Rounding = 0,
    Callback = function(v) Config.BloaterDangerDist = v end
})

Tabs.Defense:AddSection("Desatascamiento Automático Watchdog")

Tabs.Defense:AddToggle("WatchdogToggle", {
    Title = "🛠️ Desatascamiento Automático (Watchdog)",
    Default = true,
    Callback = function(v) Config.WatchdogEnabled = v end
})

local WatchdogStatusParagraph = Tabs.Defense:AddParagraph({
    Title = "Estado del Desatascador",
    Content = "Iniciando..."
})

Tabs.Defense:AddButton({
    Title = "⚡ Forzar Triple Pivot Manual",
    Callback = function()
        local car, seat = getCurrentVehicle()
        if car and seat then executeTriplePivot(car, seat) end
    end
})

Tabs.Defense:AddSection("Retirada Táctica por Daño")

Tabs.Defense:AddToggle("RetreatToggle", {
    Title = "🛡️ Activar Retirada y Esquive por Baja Vida",
    Default = true,
    Callback = function(v) Config.RetreatEnabled = v end
})

local DefenseStatusParagraph = Tabs.Defense:AddParagraph({
    Title = "Estado del Vehículo",
    Content = "Monitoreando salud..."
})

Tabs.Defense:AddSlider("LowHPSlider", {
    Title = "Umbral de Retirada (% Vida)",
    Default = 30,
    Min = 10,
    Max = 50,
    Rounding = 0,
    Callback = function(v) Config.LowHealthThreshold = v / 100 end
})

Tabs.Defense:AddSlider("FullHPSlider", {
    Title = "Umbral de Reanudación (% Vida)",
    Default = 95,
    Min = 50,
    Max = 100,
    Rounding = 0,
    Callback = function(v) Config.FullHealthThreshold = v / 100 end
})

Tabs.Defense:AddSlider("RetreatDistSlider", {
    Title = "Distancia de Retroceso hacia Base (Studs)",
    Default = 30,
    Min = 15,
    Max = 65,
    Rounding = 0,
    Callback = function(v) Config.RetreatDistance = v end
})

-- PESTAÑA AUTO-EAT
Tabs.AutoEat:AddSection("Consumo Inteligente de Zanahorias")

Tabs.AutoEat:AddToggle("AutoEatToggle", {
    Title = "🥕 Activar Auto-Comer en Suelo",
    Default = true,
    Callback = function(v) Config.AutoEatEnabled = v end
})

local EatStatusParagraph = Tabs.AutoEat:AddParagraph({
    Title = "Estado del Auto-Eat",
    Content = "Monitoreando comida y salud..."
})

Tabs.AutoEat:AddSlider("EatHpSlider", {
    Title = "Vida Baja (%): Comer SOLO DORADAS ✨",
    Default = 60,
    Min = 10,
    Max = 95,
    Rounding = 0,
    Callback = function(v) Config.EatHealthThreshold = v end
})

Tabs.AutoEat:AddSlider("EatHungerSlider", {
    Title = "Hambre Baja (%): Comer CUALQUIERA 🥕",
    Default = 80,
    Min = 10,
    Max = 90,
    Rounding = 0,
    Callback = function(v) Config.EatHungerThreshold = v end
})

Tabs.AutoEat:AddSlider("EatRadiusSlider", {
    Title = "Radio de Absorción al Conducir (Studs)",
    Default = 24,
    Min = 10,
    Max = 45,
    Rounding = 0,
    Callback = function(v) Config.EatScanRadius = v end
})

Tabs.AutoEat:AddButton({
    Title = "✨ Forzar Comer Zanahoria Dorada",
    Callback = function() eatGroundFood(true) end
})

Tabs.AutoEat:AddButton({
    Title = "🥕 Forzar Comer Cualquier Zanahoria",
    Callback = function() eatGroundFood(false) end
})

-- PESTAÑA RESCATES
Tabs.Rescue:AddSection("Sistemas de Auto-Rescate Terrestre")

Tabs.Rescue:AddToggle("ManualRescueToggle", {
    Title = "🚗 Auto-Rescate en Conducción MANUAL",
    Description = "Te rescata si manejas tú mismo y te expulsan",
    Default = false,
    Callback = function(v) Config.ManualDriveAutoRescue = v end
})

Tabs.Rescue:AddToggle("CombatRescueToggle", {
    Title = "🤖 Auto-Rescate en Modo Combate",
    Default = true,
    Callback = function(v) Config.CombatAutoRescue = v end
})

Tabs.Rescue:AddSlider("SprintSpeedSlider", {
    Title = "Velocidad de Carrera al Auto",
    Default = 34,
    Min = 20,
    Max = 55,
    Rounding = 0,
    Callback = function(v) Config.SprintSpeed = v end
})

Tabs.Rescue:AddButton({
    Title = "🏃 Forzar Rescate Inmediato (Tecla 'V')",
    Callback = function() executeGroundRescue() end
})

-- PESTAÑA RADAR
local HordeStatusParagraph = Tabs.Horde:AddParagraph({
    Title = "Frente Dominante & Ciclo",
    Content = "Escaneando..."
})

-- ==============================================================================
-- 10. WIDGETS FLOTANTES (MENÚ + AUTO-PILOTO + BOTÓN NARANJA DE DESATASCO)
-- ==============================================================================

local oldFloat = (gethui and gethui() or lp:WaitForChild("PlayerGui")):FindFirstChild("ZombieHubMasterFloat")
if oldFloat then oldFloat:Destroy() end

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "ZombieHubMasterFloat"
ScreenGui.ResetOnSpawn = false
if gethui then ScreenGui.Parent = gethui() else ScreenGui.Parent = lp:WaitForChild("PlayerGui") end

local FloatBtn = Instance.new("ImageButton")
FloatBtn.Size = UDim2.new(0, 48, 0, 48)
FloatBtn.Position = UDim2.new(0.04, 0, 0.72, 0)
FloatBtn.BackgroundColor3 = Color3.fromRGB(180, 25, 35)
FloatBtn.Image = "rbxassetid://10723415903"
FloatBtn.Active = true
FloatBtn.Draggable = true
FloatBtn.Parent = ScreenGui
Instance.new("UICorner", FloatBtn).CornerRadius = UDim.new(1, 0)

local isWindowOpen = true
FloatBtn.MouseButton1Click:Connect(function()
    isWindowOpen = not isWindowOpen
    Window.Root.Visible = isWindowOpen
end)

local AutoPilotBtn = Instance.new("TextButton")
AutoPilotBtn.Size = UDim2.new(0, 48, 0, 48)
AutoPilotBtn.Position = UDim2.new(0.04, 0, 0.64, 0)
AutoPilotBtn.BackgroundColor3 = Color3.fromRGB(160, 25, 35)
AutoPilotBtn.Text = "⚡\nOFF"
AutoPilotBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
AutoPilotBtn.TextSize = 10
AutoPilotBtn.Font = Enum.Font.GothamBold
AutoPilotBtn.Active = true
AutoPilotBtn.Draggable = true
AutoPilotBtn.Parent = ScreenGui
Instance.new("UICorner", AutoPilotBtn).CornerRadius = UDim.new(1, 0)

local PanicUnstuckBtn = Instance.new("TextButton")
PanicUnstuckBtn.Size = UDim2.new(0, 48, 0, 48)
PanicUnstuckBtn.Position = UDim2.new(0.04, 0, 0.56, 0)
PanicUnstuckBtn.BackgroundColor3 = Color3.fromRGB(235, 115, 20)
PanicUnstuckBtn.Text = "🆘\nFIX"
PanicUnstuckBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
PanicUnstuckBtn.TextSize = 10
PanicUnstuckBtn.Font = Enum.Font.GothamBold
PanicUnstuckBtn.Active = true
PanicUnstuckBtn.Draggable = true
PanicUnstuckBtn.Parent = ScreenGui
Instance.new("UICorner", PanicUnstuckBtn).CornerRadius = UDim.new(1, 0)

PanicUnstuckBtn.MouseButton1Click:Connect(function()
    if PanicUnstuckRunning then return end
    local car, seat = getCurrentVehicle()
    if not car or not seat then
        Fluent:Notify({
            Title = "🆘 DESATASCO",
            Content = "No estás dentro de ningún vehículo.",
            Duration = 2
        })
        return
    end

    PanicUnstuckRunning = true
    PanicUnstuckBtn.BackgroundColor3 = Color3.fromRGB(255, 165, 35)

    task.spawn(function()
        local endT = tick() + 3.0
        while tick() < endT do
            local rem = math.max(1, math.ceil(endT - tick()))
            PanicUnstuckBtn.Text = string.format("⏳\n%ds", rem)
            local c, s = getCurrentVehicle()
            if c and s then
                executeTriplePivot(c, s)
            end
            task.wait(0.8)
        end

        PanicUnstuckBtn.BackgroundColor3 = Color3.fromRGB(235, 115, 20)
        PanicUnstuckBtn.Text = "🆘\nFIX"
        PanicUnstuckRunning = false
    end)
end)

local function updateButtonDisplay()
    if not Config.UserWantsAutoPilot then
        AutoPilotBtn.BackgroundColor3 = Color3.fromRGB(160, 25, 35)
        AutoPilotBtn.Text = "⚡\nOFF"
        return
    end

    if CycleState.IsBanditRaid then
        AutoPilotBtn.BackgroundColor3 = Color3.fromRGB(235, 190, 25)
        AutoPilotBtn.Text = "PAUSED\nRAID"
    elseif CycleState.IsDay then
        AutoPilotBtn.BackgroundColor3 = Color3.fromRGB(235, 190, 25)
        AutoPilotBtn.Text = "PAUSED\nDÍA"
    elseif FuelState.IsSeekingFuel then
        AutoPilotBtn.BackgroundColor3 = Color3.fromRGB(220, 120, 20)
        AutoPilotBtn.Text = "⛽\nFUEL"
    elseif BreatherState.IsResting then
        AutoPilotBtn.BackgroundColor3 = Color3.fromRGB(50, 160, 220)
        AutoPilotBtn.Text = "😮‍💨\nREST"
    else
        AutoPilotBtn.BackgroundColor3 = Color3.fromRGB(30, 160, 70)
        AutoPilotBtn.Text = "⚡\nON"
    end
end

local function toggleAutoPilot()
    if Config.UserWantsAutoPilot then
        Config.UserWantsAutoPilot = false
        Config.ZigZagEnabled = false
        BreatherState.IsResting = false
        BreatherState.ZigZagCount = 0
        FuelState.IsSeekingFuel = false
        pcall(function() ZigZagToggleInstance:SetValue(false) end)
        TransitState.Active = false
        applyBrake(1.0)

        updateButtonDisplay()
        Fluent:Notify({
            Title = "⏹ AUTO-PILOTO OFF",
            Content = "Auto-movimiento apagado y frenado.",
            Duration = 2
        })
    else
        Config.UserWantsAutoPilot = true
        executeGroundRescue(function()
            Config.ZigZagEnabled = true
            BreatherState.IsResting = false
            BreatherState.ZigZagCount = 0
            pcall(function() ZigZagToggleInstance:SetValue(true) end)
            startDynamicSectorTransition(CurrentActiveSector)
        end)
        updateButtonDisplay()
    end
end

AutoPilotBtn.MouseButton1Click:Connect(toggleAutoPilot)
Tabs.Combat:AddButton({ Title = "⚡ TOGGLE AUTO-PILOTO (ON / OFF)", Callback = toggleAutoPilot })

local function getCompleteObject(target)
    if not target then return nil end
    local current = target
    while current and current.Parent and current.Parent ~= workspace do
        if current:IsA("Model") and not current:FindFirstChildOfClass("Humanoid") then
            return current
        end
        current = current.Parent
    end
    return target
end

UserInputService.InputBegan:Connect(function(input, gpe)
    if gpe then return end

    if input.KeyCode == Enum.KeyCode.T then
        local raw = mouse.Target
        if raw then
            local chosen = getCompleteObject(raw)
            if chosen then
                CurrentTarget = chosen
                applyHighlight(chosen)
                Config.UserWantsAutoPilot = true
                Config.ZigZagEnabled = true
                pcall(function() ZigZagToggleInstance:SetValue(true) end)
                updateButtonDisplay()
            end
        end
    end

    if input.KeyCode == Enum.KeyCode.Nine or input.KeyCode == Enum.KeyCode.KeypadNine then
        Config.UserWantsAutoPilot = false
        Config.ZigZagEnabled = false
        BreatherState.IsResting = false
        BreatherState.ZigZagCount = 0
        FuelState.IsSeekingFuel = false
        pcall(function() ZigZagToggleInstance:SetValue(false) end)
        updateButtonDisplay()
        applyBrake(1.0)
    end

    if input.KeyCode == Enum.KeyCode.Zero or input.KeyCode == Enum.KeyCode.KeypadZero then
        CurrentTarget = nil
        clearHighlight()
        Config.UserWantsAutoPilot = false
        Config.ZigZagEnabled = false
        BreatherState.IsResting = false
        BreatherState.ZigZagCount = 0
        FuelState.IsSeekingFuel = false
        pcall(function() ZigZagToggleInstance:SetValue(false) end)
        updateButtonDisplay()
        applyBrake(1.0)
    end

    if input.KeyCode == Enum.KeyCode.V then
        executeGroundRescue()
    end
end)

-- Monitor Continuo y Gestor de Estados
task.spawn(function()
    while true do
        task.wait(0.4)
        updateButtonDisplay()

        if Config.UserWantsAutoPilot then
            if CycleState.IsDay or CycleState.IsBanditRaid then
                Config.ZigZagEnabled = false
            else
                Config.ZigZagEnabled = true
            end
        end

        local car, seat = getCurrentVehicle()
        local wheelInfo = "N/A"
        if car and seat then
            local intact, reason = areWheelsIntact(car, seat)
            wheelInfo = intact and "✅ Intactas" or ("❌ " .. reason)
        end

        WatchdogStatusParagraph:SetDesc(string.format(
            "Estado: %s\nLlantas: %s\nDesatascos: %d | Ignorados: %d",
            WatchdogState.Status,
            wheelInfo,
            WatchdogState.TotalUnstucks,
            WatchdogState.IgnoredBrokenWheels
        ))

        local breatherInfo = Config.BreatherEnabled
            and (BreatherState.IsResting
                and string.format("😮‍💨 Respiro (%.1fs)", math.max(0, BreatherState.RestUntil - tick()))
                or string.format("Zigzags: %d/%d", BreatherState.ZigZagCount, Config.BreatherEveryZigZags))
            or "OFF"

        DefenseStatusParagraph:SetDesc(string.format(
            "Vida: %.0f/%.0f (%.0f%%) | Gas: %s\nAuto-Reparación: %s | %s\nModo: %s",
            DefenseState.CurrentHP, DefenseState.MaxHP, DefenseState.HPRatio * 100,
            FuelState.Status,
            RepairState.Status,
            breatherInfo,
            FuelState.IsSeekingFuel and "⛽ Yendo a gasolina" or (DefenseState.IsRetreating and "🛡️ Retirada (-30)" or (TransitState.Active and "🚗 Enrutando" or "⚔️ " .. Config.AttackMode))
        ))

        HordeStatusParagraph:SetDesc(string.format(
            "Frente Activo: %s | Ciclo: %s\nIncomingPosition Raw: %s\nZombies Restantes: %d",
            CurrentActiveSector,
            CycleState.IsBanditRaid and "🤠 ASALTANTES" or (CycleState.IsDay and "☀️ DÍA (PAUSADO)" or "🌙 NOCHE (COMBATE)"),
            tostring(workspace:GetAttribute("IncomingPosition") or "N/A"),
            workspace:GetAttribute("RemainingMobs") or 0
        ))

        local pHP, pHunger = getPlayerStats()
        EatStatusParagraph:SetDesc(string.format(
            "Tu Vida: %d%% | Hambre: %d%%\nEstado Auto-Eat: %s\nModo Activo: %s",
            pHP, pHunger,
            Config.AutoEatEnabled and "🟢 ON" or "🔴 OFF",
            AutoEatState.Status
        ))
    end
end)

-- ==============================================================================
-- 11. MOTOR CINÉTICO: GASOLINA RÁPIDA, COMBATE, RESPIRO Y RESGUARDO
-- ==============================================================================

local depredadorDir = 1
local lastDepredadorSwitch = tick()

local function registerZigZagAndCheckBreather(targetPos, roadLen, targetSize)
    if not Config.BreatherEnabled or DefenseState.IsRetreating then return end
    BreatherState.ZigZagCount = BreatherState.ZigZagCount + 1
    if BreatherState.ZigZagCount >= Config.BreatherEveryZigZags then
        BreatherState.ZigZagCount = 0
        BreatherState.IsResting = true
        BreatherState.RestUntil = tick() + Config.BreatherDuration
        local hLen = math.max(25, math.max(targetSize.X, targetSize.Z) * 0.45)
        BreatherState.RestAnchor = targetPos - (roadLen * (hLen + Config.BreatherRetreatDist))
    end
end

RunService.Heartbeat:Connect(function()
    local _, root, hum = getCharacterParts()
    if not root or not hum or hum.Health <= 0 then return end
    if not hum.SeatPart or not hum.SeatPart:IsA("VehicleSeat") then return end

    -- CASO 1: Noche de asaltantes -> Resguardo en esquina más cercana
    if Config.UserWantsAutoPilot and CycleState.IsBanditRaid and not IsInContingency then
        local targetCorner = getClosestBaseCorner(root.Position)
        local diff = targetCorner - root.Position
        local horiz = Vector3.new(diff.X, 0, diff.Z)

        if horiz.Magnitude > 6.0 then
            local dir = horiz.Unit * math.min(Config.MoveSpeed, 90)
            root.AssemblyLinearVelocity = Vector3.new(dir.X, root.AssemblyLinearVelocity.Y, dir.Z)
        else
            root.AssemblyLinearVelocity = Vector3.new(0, root.AssemblyLinearVelocity.Y, 0)
        end
        return
    end

    -- CASO 2: Es de día y está en pausa (SIN FRENO PARA PERMITIR CONDUCCIÓN MANUAL)
    if Config.UserWantsAutoPilot and CycleState.IsDay and not IsInContingency then
        return
    end

    -- CASO 3: Combate nocturno normal
    if not Config.ZigZagEnabled or IsInContingency then return end

    -- PRIORIDAD RÁPIDA: AUTO-GASOLINA NOCTURNA (RUTA POR PISTA -> 8 STUDS -> FUELHITBOX)
    if Config.AutoFuelEnabled and FuelState.IsSeekingFuel then
        local car, seat = getCurrentVehicle()
        local can, part = FuelState.TargetCan, FuelState.TargetPart
        if car and seat and can and can.Parent and part and part.Parent and not isInsideBase(part.Position) then
            local targetPos = FuelState.RoadWp or part.Position
            local diff = targetPos - root.Position
            local horiz = Vector3.new(diff.X, 0, diff.Z)

            if FuelState.RoadWp and horiz.Magnitude <= 18.0 then
                FuelState.RoadWp = nil
            elseif (not FuelState.RoadWp) and flatDist(root.Position, part.Position) <= Config.FuelApproachDist then
                -- Enviar bidón al FuelHitbox y verificar el nuevo porcentaje
                if (tick() - FuelState.LastSendTick) >= 0.25 then
                    FuelState.LastSendTick = tick()
                    local receptor, rPos = getFuelReceptor(car, seat)
                    sendFuelToTruckZHUB(can, part, receptor, rPos)
                    local f, mf, pct = getTruckFuelInfo(car)
                    FuelState.CurrentFuel, FuelState.MaxFuel, FuelState.FuelPct = f, mf, pct
                    if pct >= Config.FuelTargetPct then
                        FuelState.IsSeekingFuel = false
                        FuelState.TargetCan = nil
                        FuelState.TargetPart = nil
                        FuelState.RoadWp = nil
                        FuelState.Status = string.format("Lleno (%d%%). Atacando.", pct)
                    else
                        local nextCan, nextPart = findNearestFuelOutsideBase(root.Position, Config.FuelScanRadius)
                        FuelState.TargetCan = nextCan
                        FuelState.TargetPart = nextPart
                        if not nextCan then
                            FuelState.IsSeekingFuel = false
                            FuelState.Status = string.format("Sin más gasolina (%d%%)", pct)
                        end
                    end
                end
            elseif horiz.Magnitude > 1.0 then
                local vel = horiz.Unit * Config.MoveSpeed
                root.AssemblyLinearVelocity = Vector3.new(vel.X, root.AssemblyLinearVelocity.Y, vel.Z)
            end
            return
        else
            FuelState.IsSeekingFuel = false
            FuelState.TargetCan = nil
            FuelState.TargetPart = nil
            FuelState.RoadWp = nil
        end
    end

    if TransitState.Active then
        local wp = TransitState.Waypoints[TransitState.Index]
        if wp then
            local diff = wp - root.Position
            local horiz = Vector3.new(diff.X, 0, diff.Z)

            if horiz.Magnitude <= 22.0 then
                TransitState.Index = TransitState.Index + 1
                if TransitState.Index > #TransitState.Waypoints then
                    TransitState.Active = false
                    CurrentActiveSector = TransitState.TargetSector

                    local road = getCombatStraightRoad(CurrentActiveSector)
                    if road then
                        CurrentTarget = road
                        applyHighlight(road)
                    end
                end
            else
                local mDir = horiz.Unit
                root.AssemblyLinearVelocity = Vector3.new(mDir.X * Config.MoveSpeed, root.AssemblyLinearVelocity.Y, mDir.Z * Config.MoveSpeed)
            end
        else
            TransitState.Active = false
        end
        return
    end

    -- MODO RESPIRO: retrocede un poco hacia base y espera 2s antes de volver
    if BreatherState.IsResting then
        if tick() >= BreatherState.RestUntil then
            BreatherState.IsResting = false
            BreatherState.RestAnchor = nil
        else
            local anchor = BreatherState.RestAnchor
            if anchor then
                local diff = anchor - root.Position
                local horiz = Vector3.new(diff.X, 0, diff.Z)
                if horiz.Magnitude > 6.0 then
                    local vel = horiz.Unit * math.min(Config.RetreatSpeed, Config.MoveSpeed)
                    root.AssemblyLinearVelocity = Vector3.new(vel.X, root.AssemblyLinearVelocity.Y, vel.Z)
                else
                    root.AssemblyLinearVelocity = Vector3.new(0, root.AssemblyLinearVelocity.Y, 0)
                end
            else
                root.AssemblyLinearVelocity = Vector3.new(0, root.AssemblyLinearVelocity.Y, 0)
            end
            return
        end
    end

    local targetPos = nil
    local targetSize = Vector3.new(60, 10, 60)

    if CurrentTarget then
        targetPos = CurrentTarget:IsA("BasePart") and CurrentTarget.Position or select(1, CurrentTarget:GetBoundingBox()).Position
        targetSize = CurrentTarget:IsA("BasePart") and CurrentTarget.Size or select(2, CurrentTarget:GetBoundingBox())
    elseif SECTOR_ROUTES[CurrentActiveSector] then
        targetPos = SECTOR_ROUTES[CurrentActiveSector].Combat
    end

    if targetPos then
        local destination = targetPos
        local d = Config.LateralDist
        local speed = Config.MoveSpeed

        local toRoad = Vector3.new(targetPos.X - BaseCenter.X, 0, targetPos.Z - BaseCenter.Z)
        local roadLen = toRoad.Magnitude > 0 and toRoad.Unit or Vector3.new(0, 0, 1)
        local roadWid = Vector3.new(-roadLen.Z, 0, roadLen.X)

        if DefenseState.IsRetreating then
            speed = Config.RetreatSpeed
            local hLen = math.max(25, math.max(targetSize.X, targetSize.Z) * 0.45)
            local anchor = targetPos - (roadLen * (hLen + Config.RetreatDistance))
            destination = anchor + (roadWid * (math.sin(tick() * 4.0) * d))

        elseif Config.AttackMode == "Depredador" then
            local hLen = math.max(25, math.max(targetSize.X, targetSize.Z) * 0.45)
            local reachAway = hLen + Config.DepredadorFarOvershoot
            local reachBase = hLen + Config.DepredadorBaseOvershoot

            local carAlong = (root.Position - targetPos):Dot(roadLen)

            if depredadorDir == 1 and carAlong >= (reachAway - 3.5) then
                depredadorDir = -1
                lastDepredadorSwitch = tick()
                registerZigZagAndCheckBreather(targetPos, roadLen, targetSize)
            elseif depredadorDir == -1 and carAlong <= -(reachBase - 3.5) then
                depredadorDir = 1
                lastDepredadorSwitch = tick()
                registerZigZagAndCheckBreather(targetPos, roadLen, targetSize)
            end

            if tick() - lastDepredadorSwitch >= 3.2 then
                depredadorDir = -depredadorDir
                lastDepredadorSwitch = tick()
                registerZigZagAndCheckBreather(targetPos, roadLen, targetSize)
            end

            local tDist = (depredadorDir == 1) and reachAway or -reachBase
            local weaveWave = math.sin(tick() * 5.5) * d
            local totalLateral = math.clamp(weaveWave + CachedHordeClusterOffset, -d, d)

            destination = targetPos + (roadLen * tDist) + (roadWid * totalLateral)

        elseif Config.AttackMode == "Torbellino" then
            local hLen = math.max(25, math.max(targetSize.X, targetSize.Z) * 0.45)
            local reachAway = hLen + Config.DepredadorFarOvershoot
            local reachBase = hLen + Config.DepredadorBaseOvershoot

            local carAlong = (root.Position - targetPos):Dot(roadLen)
            if depredadorDir == 1 and carAlong >= (reachAway - 3.5) then
                depredadorDir = -1
                registerZigZagAndCheckBreather(targetPos, roadLen, targetSize)
            elseif depredadorDir == -1 and carAlong <= -(reachBase - 3.5) then
                depredadorDir = 1
                registerZigZagAndCheckBreather(targetPos, roadLen, targetSize)
            end

            local tDist = (depredadorDir == 1) and reachAway or -reachBase
            destination = targetPos + (roadLen * tDist) + (roadWid * (math.sin(tick() * 7.5) * d))
        end

        if Config.EvadeBloaters and next(BloaterDangerMemory) ~= nil then
            for _, danger in pairs(BloaterDangerMemory) do
                local bPos = danger.Position
                local offset = root.Position - bPos
                local distToDanger = offset.Magnitude
                if distToDanger <= Config.BloaterDangerDist then
                    local aDir = (distToDanger > 0.1) and offset.Unit or Vector3.new(0, 0, 1)

                    if Config.BloaterRandomZigZag then
                        local perp = Vector3.new(-aDir.Z, 0, aDir.X)
                        local randomWeave = math.sin(tick() * 9.0) + (math.cos(tick() * 14.5) * 0.6)
                        local lateralOffset = perp * (randomWeave * (Config.LateralDist * 0.8))
                        destination = destination + Vector3.new(aDir.X, 0, aDir.Z) * 15.0 + lateralOffset
                    else
                        destination = destination + Vector3.new(aDir.X, 0, aDir.Z) * 20.0
                    end
                end
            end
        end

        local dir = (destination - root.Position)
        local hDir = Vector3.new(dir.X, 0, dir.Z)

        if hDir.Magnitude > 1.2 then
            local vel = hDir.Unit * speed
            root.AssemblyLinearVelocity = Vector3.new(vel.X, root.AssemblyLinearVelocity.Y, vel.Z)
        end
    end
end)

Fluent:Notify({
    Title = "ZOMBIE HUB MASTER V17.4",
    Content = "Auto-Gasolina Nocturna (<=200st, fuera de base, hasta 90%) integrada.",
    Duration = 4
})

Window:SelectTab(1)
