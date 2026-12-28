-- ==============================================================================
-- SPIDER GASOLINA V8.1 (GRABADOR DE BOLITAS + 2 GALONES + AUTO-REPAIR + ANTI-ATASCO)
-- ==============================================================================

local Fluent = loadstring(game:HttpGet("https://github.com/dawid-scripts/Fluent/releases/latest/download/main.lua"))()

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local PathfindingService = game:GetService("PathfindingService")
local CoreGui = game:GetService("CoreGui")
local Lighting = game:GetService("Lighting")
local HttpService = game:GetService("HttpService")
local lp = Players.LocalPlayer

-- Control de generación para evitar bucles fantasma al re-ejecutar
getgenv().SpiderV8_Gen = (getgenv().SpiderV8_Gen or 0) + 1
local MY_GEN = getgenv().SpiderV8_Gen
local function isAlive()
    return getgenv().SpiderV8_Gen == MY_GEN
end

-- ==============================================================================
-- 1. CONFIGURACIÓN Y ESTADO GLOBAL
-- ==============================================================================

local BASE_CENTER = Vector3.new(0, 0, 0)
local SE_CORNER = Vector3.new(40, 3, 40)        -- Esquina Sureste de la base (ajustable si es necesario)
local DELIVERY_POINT = Vector3.new(8.0, 2.6, 29.4)

local Config = {
    -- Interruptor Maestro (arranca APAGADO por defecto)
    Master = false,

    -- Fases de la rutina (por defecto: Comer + Auto-Pistas; Bolitas opcional)
    PhaseEat = true,
    PhaseFuel = true,
    PhaseMilitary = false,          -- Actívalo si grabaste bolitas hacia la militar
    PhaseRoads = true,

    -- Auto-Reparación de vehículo al subir
    AutoRepairVehicle = true,
    RepairInterval = 0.55,          -- Cadencia real medida del Repair Hammer

    -- Teletransporte ZHUB (Solo objetos a tu alcance)
    AutoSendItems = true,
    MaxReachDistance = 12,
    ItemsPerPulse = 4,
    PulseInterval = 0.12,
    MoveScrapAndMetal = true,
    MoveFuelCans = true,
    MoveAllResources = true,
    GeneratorSafeRadius = 45,

    -- Conducción por Pistas
    AutoFarmRoads = false,
    VehicleSpeed = 115,
    MaxMapRadius = 1550,

    -- Auto-Comer (primeros 20s en la mañana a 40 studs en SE)
    AutoEatEnabled = true,
    EatHealthThreshold = 60,
    EatHungerThreshold = 50,
    EatScanRadius = 40,
    MorningEatSeconds = 20,
    EatCooldown = 0.9,

    -- Auto-Gasolina (máx 2 galones y solo si hay < 8 zombies)
    AutoRefuelEnabled = true,
    LowFuelPct = 50,
    FuelCanScanRadius = 45,
    MaxFuelCansToUse = 2,
    MaxZombiesAtPump = 8,
    PumpTriggerDist = 40,
    PumpCooldown = 180,

    -- Grabador de Bolitas
    AutoRecord = false,
    StepDist = 30,
    ShowMarkers = true,

    -- Rutina Día/Noche
    SecondsBeforeNight = 30
}

local State = {
    PhaseText = "🔴 Apagado (En espera)",
    RoutineBusy = false,
    Emergency = false,
    ReturningBase = false,
    InMilitary = false,

    LastCar = nil,
    LastSeat = nil,
    IsRefueling = false,
    IsEating = false,
    LastEatTick = 0,
    IsRepairing = false,

    -- Pistas y anti-atasco
    RoadNodes = {},
    Waypoints = {},
    WpIndex = 1,
    CurrentDir = Vector3.new(0, 0, 1),
    History = {},
    LastHistoryTick = 0,
    ReverseUntil = 0,
    ReverseDest = nil,
    RouteChanges = 0,

    -- Scrap Pile en pista
    Piles = {},
    PilesTick = 0,
    PileTarget = nil,
    IgnoredPiles = {},

    -- Caché de gasolineras y etiquetas
    Pumps = {},
    VisitedPumps = {},
    HudLabels = nil,
    RecentlyTeleported = {},

    -- Bolitas de ruta militar
    MilWaypoints = {},
    MilInstances = {},
    LastRecordPos = nil,

    Logs = {}
}

local PickUpRemote = nil
task.spawn(function()
    local remFolder = ReplicatedStorage:WaitForChild("Remotes", 5)
    local intFolder = remFolder and remFolder:WaitForChild("Interaction", 5)
    if intFolder then
        PickUpRemote = intFolder:WaitForChild("PickUpItem", 5)
    end
end)

local function addLog(msg)
    local line = os.date("%H:%M:%S") .. " " .. tostring(msg)
    table.insert(State.Logs, line)
    if #State.Logs > 400 then table.remove(State.Logs, 1) end
    print("[SpiderV8.1] " .. tostring(msg))
end

local function flatDist(a, b)
    local dx = a.X - b.X
    local dz = a.Z - b.Z
    return math.sqrt(dx * dx + dz * dz)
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
    local hunger = char:GetAttribute("Hunger") or lp:GetAttribute("Hunger") or 100
    local maxHunger = char:GetAttribute("MaxHunger") or lp:GetAttribute("MaxHunger") or 100
    local hungerPct = math.floor((hunger / math.max(maxHunger, 1)) * 100)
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
        return getVehicleRootModel(seat), seat
    end
    return nil, nil
end

local function getVehicleHealthRatio(truck)
    if not truck then return 1 end
    if truck:GetAttribute("Dead") == true then return 0 end
    local config = truck:FindFirstChild("Configuration", true) or truck:FindFirstChild("Config", true)
    if config then
        local h = config:GetAttribute("Health") or config:GetAttribute("HP")
        local mh = config:GetAttribute("MaxHealth") or config:GetAttribute("MaxHP") or 2500
        if type(h) == "number" then return h / math.max(mh, 1) end
        local v = config:FindFirstChild("Health") or config:FindFirstChild("HP")
        if v and v:IsA("ValueBase") then return v.Value / math.max(mh, 1) end
    end
    local h = truck:GetAttribute("Health") or truck:GetAttribute("HP")
    if type(h) == "number" then
        return h / math.max(truck:GetAttribute("MaxHealth") or 2500, 1)
    end
    return 1
end

local function applyBrake(duration)
    duration = duration or 0.7
    task.spawn(function()
        local endTime = tick() + duration
        while tick() < endTime and isAlive() do
            local _, root, hum = getCharacterParts()
            if root and hum and hum.SeatPart then
                root.AssemblyLinearVelocity = Vector3.new(0, root.AssemblyLinearVelocity.Y, 0)
                root.AssemblyAngularVelocity = Vector3.zero
            end
            RunService.Heartbeat:Wait()
        end
    end)
end

RunService.RenderStepped:Connect(function()
    if not isAlive() then return end
    pcall(function() UserInputService.MouseIconEnabled = true end)
end)

-- ==============================================================================
-- 2. AUTO-REPARACIÓN DE VEHÍCULO AL SUBIR (REPAIR HAMMER, SIN LAG)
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
    while isAlive() do
        task.wait(Config.RepairInterval)
        if Config.AutoRepairVehicle and not State.Emergency then
            local car, seat = getCurrentVehicle()
            if car and seat then
                State.LastCar, State.LastSeat = car, seat
                State.IsRepairing = true
                local char, _, hum = getCharacterParts()
                local hammer = findRepairHammer()
                if hammer and char and hum and hum.Health > 0 then
                    if hammer.Parent ~= char then
                        pcall(function() hum:EquipTool(hammer) end)
                    end
                    local repairRemote = hammer:FindFirstChild("Repair", true)
                    if repairRemote and repairRemote:IsA("RemoteEvent") then
                        pcall(function() repairRemote:FireServer(car) end)
                    end
                end
                if car:GetAttribute("Dead") == true or getVehicleHealthRatio(car) <= 0 then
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
            else
                State.IsRepairing = false
            end
        else
            State.IsRepairing = false
        end
    end
end)

-- ==============================================================================
-- 3. AUTO-COMER (ZANAHORIAS)
-- ==============================================================================

local function isGoldenCarrot(item)
    if item:GetAttribute("Golden") == true or item:GetAttribute("Rarity") == "Golden" then return true end
    local mainPart = item:FindFirstChild("MainPart") or item:FindFirstChildWhichIsA("BasePart")
    return mainPart and (mainPart.Material == Enum.Material.Metal or mainPart.Color.R > 0.9)
end

local function findBestGroundFood(onlyGolden, maxScanR)
    local _, root = getCharacterParts()
    if not root then return nil end
    local dropped = workspace:FindFirstChild("DroppedItems")
    if not dropped then return nil end

    local myPos = root.Position
    local bestItem = nil
    local maxR = maxScanR or Config.EatScanRadius
    local bestDistSq = maxR * maxR

    for _, item in ipairs(dropped:GetChildren()) do
        local isFood = (item:GetAttribute("ItemType") == "Food") or item.Name:lower():find("carrot")
        if isFood and item:GetAttribute("CanPickUp") ~= false then
            if not onlyGolden or isGoldenCarrot(item) then
                local part = item:IsA("BasePart") and item or (item.PrimaryPart or item:FindFirstChildWhichIsA("BasePart"))
                if part then
                    local dx, dz = part.Position.X - myPos.X, part.Position.Z - myPos.Z
                    if math.abs(dx) <= maxR and math.abs(dz) <= maxR then
                        local dy = part.Position.Y - myPos.Y
                        local dSq = dx * dx + dy * dy + dz * dz
                        if dSq <= bestDistSq then
                            bestDistSq = dSq
                            bestItem = item
                        end
                    end
                end
            end
        end
    end
    return bestItem
end

local function eatGroundFood(onlyGolden, maxScanR)
    if State.IsEating or not PickUpRemote then return false end
    if (tick() - State.LastEatTick) < Config.EatCooldown then return false end
    local char, _, hum = getCharacterParts()
    if not hum or hum.Health <= 0 then return false end

    local targetFood = findBestGroundFood(onlyGolden, maxScanR)
    if not targetFood then return false end

    State.IsEating = true
    pcall(function() PickUpRemote:FireServer(targetFood) end)

    local foodTool = nil
    local startWait = tick()
    while (tick() - startWait) < 0.6 and isAlive() do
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
        if foodTool.Parent ~= char then hum:EquipTool(foodTool); task.wait(0.05) end
        pcall(function() foodTool:Activate() end)
        local useRemote = foodTool:FindFirstChild("Use") or foodTool:FindFirstChild("Consume")
        if useRemote and useRemote:IsA("RemoteEvent") then pcall(function() useRemote:FireServer() end) end
        task.wait(0.20)
    end

    State.LastEatTick = tick()
    State.IsEating = false
    return true
end

task.spawn(function()
    while isAlive() do
        task.wait(0.4)
        if Config.Master and Config.AutoEatEnabled and not State.Emergency and not State.RoutineBusy then
            local hpPct, hungerPct = getPlayerStats()
            if hpPct <= Config.EatHealthThreshold then
                eatGroundFood(true)
            elseif hungerPct <= Config.EatHungerThreshold then
                eatGroundFood(false)
            end
        end
    end
end)

-- ==============================================================================
-- 4. AUTO-GASOLINA (SOLO 2 GALONES Y < 8 ZOMBIES)
-- ==============================================================================

local function getTruckFuel(truck)
    if not truck then return 100, 100, 100 end
    local config = truck:FindFirstChild("Configuration", true) or truck:FindFirstChild("Config", true)
    if config then
        for _, attr in ipairs({"Fuel", "Gas", "Gasoline", "Petrol"}) do
            local val = config:GetAttribute(attr)
            if type(val) == "number" then
                local maxVal = config:GetAttribute("Max" .. attr) or 100
                return val, maxVal, math.clamp(math.floor((val / math.max(maxVal, 1)) * 100), 0, 100)
            end
        end
    end
    return 100, 100, 100
end

local function getTruckFuelReceptor(truck, seat)
    for _, desc in ipairs(truck:GetDescendants()) do
        if desc:IsA("BasePart") then
            local n = desc.Name:lower()
            if n:find("fuel") or n:find("tank") or n:find("gas") or n:find("cap") then
                return desc, desc.Position
            end
        end
    end
    local refCF = (seat and seat.CFrame) or (truck.PrimaryPart and truck.PrimaryPart.CFrame) or CFrame.new()
    return truck.PrimaryPart or seat, (refCF * CFrame.new(-3.4, 0.8, 5.2)).Position
end

-- Teletransporta HASTA 2 galones cercanos al tanque del coche
local function refuelTruckUpToMaxCans(maxCans)
    local truck, seat = getCurrentVehicle()
    if not truck and State.LastCar and State.LastCar.Parent then
        truck = State.LastCar
        seat = State.LastSeat or truck:FindFirstChildWhichIsA("VehicleSeat", true)
    end
    if not truck or not seat then return 0 end

    local _, root = getCharacterParts()
    local myPos = root and root.Position or seat.Position
    local receptorPart, tankWorldPos = getTruckFuelReceptor(truck, seat)

    local cans = {}
    for _, folder in ipairs({workspace:FindFirstChild("DroppedItems"), workspace:FindFirstChild("Structures"), workspace}) do
        if folder then
            for _, item in ipairs(folder:GetChildren()) do
                if (item:IsA("Model") or item:IsA("BasePart")) and item ~= truck and item ~= lp.Character then
                    local n = item.Name:lower()
                    if (n == "fuel" or n == "refined fuel" or n:find("fuel") or n:find("gas")) and not n:find("mask") then
                        local p = item:IsA("BasePart") and item or (item.PrimaryPart or item:FindFirstChildWhichIsA("BasePart"))
                        if p then
                            local d = (p.Position - myPos).Magnitude
                            if d <= Config.FuelCanScanRadius then
                                table.insert(cans, { Item = item, Part = p, Dist = d })
                            end
                        end
                    end
                end
            end
        end
        if #cans > 0 then break end
    end

    table.sort(cans, function(a, b) return a.Dist < b.Dist end)
    local used = 0
    local limit = math.min(#cans, maxCans or Config.MaxFuelCansToUse)
    for i = 1, limit do
        local c = cans[i]
        local targetCF = CFrame.new(tankWorldPos)
        if c.Item:IsA("Model") then
            for _, p in ipairs(c.Item:GetDescendants()) do
                if p:IsA("BasePart") then p.Anchored = false end
            end
            c.Item:PivotTo(targetCF)
        else
            c.Part.Anchored = false
            c.Part.CFrame = targetCF
        end
        if firetouchinterest and receptorPart then
            pcall(function()
                firetouchinterest(c.Part, receptorPart, 0)
                firetouchinterest(c.Part, receptorPart, 1)
            end)
        end
        used = used + 1
        task.wait(0.25)
    end
    addLog("Galones teletransportados al tanque: " .. used)
    return used
end

local function registerGasStations(onlyNew)
    local tiles = workspace:FindFirstChild("Map") and workspace.Map:FindFirstChild("Tiles")
    if not tiles then return 0 end
    local added = 0
    for _, tile in ipairs(tiles:GetChildren()) do
        if tile.Name == "Gas Station" or tile:GetAttribute("TileType") == "Gas Station" then
            for _, d in ipairs(tile:GetDescendants()) do
                if d:IsA("ProximityPrompt") and d.ObjectText == "Gas Pump" then
                    local part = d.Parent:IsA("BasePart") and d.Parent or d.Parent:FindFirstChildWhichIsA("BasePart", true)
                    if part then
                        local exists = false
                        for _, e in ipairs(State.Pumps) do
                            if (e.pos - part.Position).Magnitude < 1 then exists = true; break end
                        end
                        if not exists then
                            table.insert(State.Pumps, { prompt = d, pos = part.Position })
                            added = added + 1
                        end
                    end
                end
            end
        end
    end
    if not onlyNew or added > 0 then
        addLog("Gasolineras en caché: " .. #State.Pumps)
    end
    return added
end
registerGasStations(false)

-- ==============================================================================
-- 5. TELETRANSPORTE ZHUB (ALCANCE 8-12 STUDS -> BASE)
-- ==============================================================================

local function isMovableResource(entity)
    if not entity or not entity.Parent then return false end
    local n = entity.Name:lower()
    local itemType = tostring(entity:GetAttribute("ItemType") or ""):lower()
    if itemType == "food" or n:find("carrot") then return false end

    local dragDetector = entity:FindFirstChild("ItemDrag", true) or entity:FindFirstChildWhichIsA("DragDetector", true)
    if not dragDetector then return false end

    local isFuel = (n == "fuel" or n == "refined fuel" or n:find("fuel") or n:find("gas")) and not n:find("mask")
    local isMetalOrScrap = n:find("scrap") or n:find("refined metal") or n:find("metal") or n:find("chatarra") or n:find("barrel") or n:find("sheet")
    local isResource = (itemType == "resource")

    if Config.MoveFuelCans and isFuel then return true end
    if Config.MoveScrapAndMetal and isMetalOrScrap then return true end
    if Config.MoveAllResources and isResource then return true end
    return false
end

local function pulseItemToBase(entity, mainPart)
    if not entity or not entity.Parent or not mainPart or not mainPart.Parent then return end
    if entity:IsA("Model") then
        for _, p in ipairs(entity:GetDescendants()) do
            if p:IsA("BasePart") then p.Anchored = false end
        end
    elseif entity:IsA("BasePart") then
        entity.Anchored = false
    end

    local spreadX = (math.random() - 0.5) * 4.0
    local spreadZ = (math.random() - 0.5) * 4.0
    local targetCF = CFrame.new(DELIVERY_POINT + Vector3.new(spreadX, 0, spreadZ))

    if entity:IsA("Model") then entity:PivotTo(targetCF) else mainPart.CFrame = targetCF end
    mainPart.AssemblyLinearVelocity = Vector3.zero
    mainPart.AssemblyAngularVelocity = Vector3.zero
end

task.spawn(function()
    while isAlive() do
        task.wait(Config.PulseInterval)
        if Config.Master and Config.AutoSendItems and not State.Emergency then
            local _, root = getCharacterParts()
            local dropped = workspace:FindFirstChild("DroppedItems")
            if dropped and root then
                local myPos = root.Position
                local candidates = {}
                local now = tick()
                for _, item in ipairs(dropped:GetChildren()) do
                    if not (State.RecentlyTeleported[item] and now < State.RecentlyTeleported[item]) then
                        if isMovableResource(item) then
                            local mainPart = item:IsA("BasePart") and item or (item.PrimaryPart or item:FindFirstChildWhichIsA("BasePart"))
                            if mainPart then
                                local iPos = mainPart.Position
                                local distToMe = (iPos - myPos).Magnitude
                                if distToMe <= Config.MaxReachDistance and flatDist(iPos, DELIVERY_POINT) > Config.GeneratorSafeRadius then
                                    table.insert(candidates, { Entity = item, Part = mainPart, Dist = distToMe })
                                end
                            end
                        end
                    end
                end
                table.sort(candidates, function(a, b) return a.Dist < b.Dist end)
                local count = math.min(#candidates, Config.ItemsPerPulse)
                for i = 1, count do
                    local c = candidates[i]
                    State.RecentlyTeleported[c.Entity] = now + 0.15
                    task.spawn(function() pulseItemToBase(c.Entity, c.Part) end)
                end
            end
        end
    end
end)

-- ==============================================================================
-- 6. MAPEO DE PISTAS Y CONDUCCIÓN CON ANTI-ATASCO LATERAL + PIVOT
-- ==============================================================================

local function isRoadObject(obj)
    if not (obj:IsA("BasePart") or obj:IsA("Model")) then return false end
    local n = obj.Name:lower()
    return (n:find("straight") or n:find("road") or n:find("pista") or n:find("corner") or n:find("tsection"))
        and not (n:find("sign") or n:find("light") or n:find("lamp") or n:find("railing"))
end

local function registerRoadPiece(obj)
    local pos = obj:IsA("Model") and select(1, obj:GetBoundingBox()).Position or obj.Position
    local size = obj:IsA("Model") and select(2, obj:GetBoundingBox()) or obj.Size
    local distFromCenter = flatDist(pos, BASE_CENTER)
    if distFromCenter > Config.MaxMapRadius or distFromCenter < 92 then return end

    for _, node in ipairs(State.RoadNodes) do
        if flatDist(node.Pos, pos) < 20 then return end
    end

    table.insert(State.RoadNodes, {
        Pos = Vector3.new(pos.X, 0.6, pos.Z),
        Size = size,
        DistBase = distFromCenter,
        LastVisited = 0
    })
end

task.spawn(function()
    local mapFolder = workspace:FindFirstChild("Map") or workspace:FindFirstChild("Tiles") or workspace
    for _, desc in ipairs(mapFolder:GetDescendants()) do
        if isRoadObject(desc) then registerRoadPiece(desc) end
    end
    addLog("Nodos de pista cacheados: " .. #State.RoadNodes)
end)

local function getRoadInfoAtPosition(pos, respectMaxRadius)
    local bestNode, minEdgeDist, closestPoint = nil, math.huge, pos
    for _, node in ipairs(State.RoadNodes) do
        if not respectMaxRadius or node.DistBase <= Config.MaxMapRadius then
            local halfX = math.max(node.Size.X * 0.48, 13)
            local halfZ = math.max(node.Size.Z * 0.48, 13)
            local dx, dz = math.abs(pos.X - node.Pos.X), math.abs(pos.Z - node.Pos.Z)
            if (dx - halfX) < minEdgeDist and (dz - halfZ) < minEdgeDist then
                local overX, overZ = math.max(0, dx - halfX), math.max(0, dz - halfZ)
                local edgeDist = math.sqrt(overX * overX + overZ * overZ)
                if edgeDist < minEdgeDist then
                    minEdgeDist = edgeDist
                    bestNode = node
                    closestPoint = Vector3.new(
                        node.Pos.X + math.clamp(pos.X - node.Pos.X, -halfX + 4, halfX - 4),
                        node.Pos.Y,
                        node.Pos.Z + math.clamp(pos.Z - node.Pos.Z, -halfZ + 4, halfZ - 4)
                    )
                end
            end
        end
    end
    return bestNode, minEdgeDist, closestPoint
end

local function isStraightLineOnRoad(p1, p2)
    local dist = flatDist(p1, p2)
    if dist <= 6 then return true end
    local steps = math.clamp(math.ceil(dist / 12), 2, 10)
    for i = 1, steps do
        local _, edgeDist = getRoadInfoAtPosition(p1:Lerp(p2, i / steps), false)
        if edgeDist > 3.5 then return false end
    end
    return true
end

local function buildForwardRoadChain(startPos, currentDir, returnToBase)
    local chain, used, now = {}, {}, tick()
    local curPos = startPos
    local curDir = (currentDir and currentDir.Magnitude > 0.05) and currentDir.Unit or Vector3.new(0, 0, 1)

    for _ = 1, 5 do
        local bestNode, bestScore = nil, math.huge
        local curDistBase = flatDist(curPos, BASE_CENTER)
        for _, node in ipairs(State.RoadNodes) do
            if not used[node] and node.DistBase <= Config.MaxMapRadius then
                local diff = Vector3.new(node.Pos.X - curPos.X, 0, node.Pos.Z - curPos.Z)
                local dist = diff.Magnitude
                if dist >= 20 and dist <= 135 and isStraightLineOnRoad(curPos, node.Pos) then
                    local score
                    if returnToBase then
                        score = node.DistBase + (dist * 0.3)
                        if node.DistBase > curDistBase then score = score + 250 end
                    else
                        local dot = diff.Unit:Dot(curDir)
                        local unvisitedBonus = math.min((now - node.LastVisited) * 1.5, 95)
                        local backwardPenalty = (dot < -0.25) and 350 or ((dot < 0.15) and 90 or 0)
                        score = dist + backwardPenalty - (dot * 45) - unvisitedBonus
                    end
                    if score < bestScore then bestScore = score; bestNode = node end
                end
            end
        end
        if bestNode then
            used[bestNode] = true
            table.insert(chain, bestNode)
            local sv = Vector3.new(bestNode.Pos.X - curPos.X, 0, bestNode.Pos.Z - curPos.Z)
            if sv.Magnitude > 0.1 then curDir = sv.Unit end
            curPos = bestNode.Pos
        else
            break
        end
    end
    return chain
end

local function triplePivotUnstuck(car, seat)
    if not car or not seat then return end
    local function zeroVel()
        for _, p in ipairs(car:GetDescendants()) do
            if p:IsA("BasePart") then
                p.AssemblyLinearVelocity = Vector3.zero
                p.AssemblyAngularVelocity = Vector3.zero
            end
        end
    end
    local cf = car:GetPivot()
    local look = Vector3.new(cf.LookVector.X, 0, cf.LookVector.Z)
    look = (look.Magnitude > 0.1) and look.Unit or Vector3.new(0, 0, 1)

    local p1 = cf.Position + Vector3.new(0, 4, 0) - look * 4
    car:PivotTo(CFrame.lookAt(p1, p1 + look)); zeroVel(); task.wait(0.1)
    local p2 = car:GetPivot().Position + Vector3.new(0, 4.5, 0)
    car:PivotTo(CFrame.lookAt(p2, p2 + look)); zeroVel(); task.wait(0.1)
    local p3 = car:GetPivot().Position + Vector3.new(0, 5, 0)
    car:PivotTo(CFrame.lookAt(p3, p3 + look)); zeroVel()
end

RunService.Heartbeat:Connect(function()
    if not isAlive() or not Config.Master or not Config.AutoFarmRoads or State.Emergency then return end
    local _, root, hum = getCharacterParts()
    if not root or not hum or hum.Health <= 0 then return end
    if not hum.SeatPart or not hum.SeatPart:IsA("VehicleSeat") then return end

    local myPos = root.Position
    local now = tick()

    -- Anti-atasco pista (si en 20s no sale de una caja 36x36, retrocede y gira 90°)
    if (now - State.LastHistoryTick) >= 1.0 then
        State.LastHistoryTick = now
        table.insert(State.History, { Pos = myPos, T = now })
        while #State.History > 0 and (now - State.History[1].T) > 21 do
            table.remove(State.History, 1)
        end
    end

    if #State.History >= 19 and (now - State.History[1].T) >= 19 and now >= State.ReverseUntil then
        local minX, maxX, minZ, maxZ = math.huge, -math.huge, math.huge, -math.huge
        for _, h in ipairs(State.History) do
            minX = math.min(minX, h.Pos.X) maxX = math.max(maxX, h.Pos.X)
            minZ = math.min(minZ, h.Pos.Z) maxZ = math.max(maxZ, h.Pos.Z)
        end
        if (maxX - minX <= 36) and (maxZ - minZ <= 36) then
            State.RouteChanges = State.RouteChanges + 1
            local destRetro = State.History[1].Pos
            for _, h in ipairs(State.History) do
                if flatDist(h.Pos, myPos) >= 35 then destRetro = h.Pos; break end
            end
            State.ReverseDest = destRetro
            State.ReverseUntil = now + 3.5
            table.clear(State.History)
            addLog("🛠️ Anti-atasco pista #" .. State.RouteChanges .. ": retrocediendo y cambiando ruta")
        end
    end

    if now < State.ReverseUntil and State.ReverseDest then
        local diffR = Vector3.new(State.ReverseDest.X - myPos.X, 0, State.ReverseDest.Z - myPos.Z)
        if diffR.Magnitude <= 6 then
            State.ReverseUntil = 0
            local d = State.CurrentDir
            State.CurrentDir = Vector3.new(-d.Z, 0, d.X)
            State.Waypoints = buildForwardRoadChain(myPos, State.CurrentDir, State.IsRefueling)
            State.WpIndex = 1
        else
            local mDirR = diffR.Unit
            State.CurrentDir = mDirR
            root.AssemblyLinearVelocity = Vector3.new(mDirR.X * Config.VehicleSpeed, root.AssemblyLinearVelocity.Y, mDirR.Z * Config.VehicleSpeed)
            return
        end
    end

    local currentRoad, edgeDist, closestRoadPos = getRoadInfoAtPosition(myPos, true)
    if not currentRoad or edgeDist > 2.2 then
        State.Waypoints = {}
        if currentRoad then
            local toAsphalt = Vector3.new(closestRoadPos.X - myPos.X, 0, closestRoadPos.Z - myPos.Z)
            if toAsphalt.Magnitude > 1.0 then
                local mDir = toAsphalt.Unit
                State.CurrentDir = mDir
                root.AssemblyLinearVelocity = Vector3.new(mDir.X * Config.VehicleSpeed, root.AssemblyLinearVelocity.Y, mDir.Z * Config.VehicleSpeed)
            end
        end
        return
    end

    currentRoad.LastVisited = now

    -- Desvío leve a Scrap Pile SOLO en pista y fuera de fase militar
    if Config.PhaseRoads and not State.InMilitary then
        if (now - State.PilesTick) >= 3.0 then
            State.PilesTick = now
            table.clear(State.Piles)
            local structures = workspace:FindFirstChild("Structures")
            if structures then
                for _, obj in ipairs(structures:GetChildren()) do
                    if obj.Name == "Scrap Pile" and obj:GetAttribute("Dead") ~= true then
                        local pp = obj:IsA("Model") and obj:GetPivot().Position or (obj:IsA("BasePart") and obj.Position or nil)
                        if pp and flatDist(pp, myPos) <= 160 then
                            table.insert(State.Piles, { Inst = obj, Pos = pp })
                        end
                    end
                end
            end
        end

        local targetPile = State.PileTarget
        if targetPile and (not targetPile.Inst.Parent or targetPile.Inst:GetAttribute("Dead") == true) then
            targetPile = nil; State.PileTarget = nil
        end

        if not targetPile then
            local bestDist = 70
            for _, pile in ipairs(State.Piles) do
                local ig = State.IgnoredPiles[pile.Inst]
                if not ig or now > ig then
                    local diffP = Vector3.new(pile.Pos.X - myPos.X, 0, pile.Pos.Z - myPos.Z)
                    local dP = diffP.Magnitude
                    if dP > 7 and dP < bestDist and diffP.Unit:Dot(State.CurrentDir) > 0.25 then
                        local _, pileEdge = getRoadInfoAtPosition(pile.Pos, true)
                        if pileEdge <= 2.2 then bestDist = dP; targetPile = pile end
                    end
                end
            end
            State.PileTarget = targetPile
        end

        if targetPile then
            local diffP = Vector3.new(targetPile.Pos.X - myPos.X, 0, targetPile.Pos.Z - myPos.Z)
            if diffP.Magnitude <= 7 then
                State.IgnoredPiles[targetPile.Inst] = now + 25
                State.PileTarget = nil
                State.Waypoints = {}
            else
                local destP = targetPile.Pos + diffP.Unit * 10
                local mDirP = Vector3.new(destP.X - myPos.X, 0, destP.Z - myPos.Z).Unit
                State.CurrentDir = mDirP
                root.AssemblyLinearVelocity = Vector3.new(mDirP.X * Config.VehicleSpeed, root.AssemblyLinearVelocity.Y, mDirP.Z * Config.VehicleSpeed)
                return
            end
        end
    end

    local wpNode = State.Waypoints[State.WpIndex]
    if not wpNode or not isStraightLineOnRoad(myPos, wpNode.Pos) then
        State.Waypoints = buildForwardRoadChain(myPos, State.CurrentDir, State.IsRefueling)
        State.WpIndex = 1
        wpNode = State.Waypoints[1]
    end

    if wpNode then
        local horiz = Vector3.new(wpNode.Pos.X - myPos.X, 0, wpNode.Pos.Z - myPos.Z)
        if horiz.Magnitude <= 18.0 then
            wpNode.LastVisited = now
            State.WpIndex = State.WpIndex + 1
            if State.WpIndex > #State.Waypoints then
                State.Waypoints = buildForwardRoadChain(myPos, State.CurrentDir, State.IsRefueling)
                State.WpIndex = 1
            end
        else
            local mDir = horiz.Unit
            State.CurrentDir = mDir
            root.AssemblyLinearVelocity = Vector3.new(mDir.X * Config.VehicleSpeed, root.AssemblyLinearVelocity.Y, mDir.Z * Config.VehicleSpeed)
        end
    end
end)

-- ==============================================================================
-- 7. NAVEGACIÓN A PIE, CONDUCCIÓN A PUNTO (EVASIÓN OBSTÁCULOS) Y RUTINA
-- ==============================================================================

local function countZombies(pos, radius)
    local n = 0
    local folder = workspace:FindFirstChild("Characters") or workspace
    for _, ent in ipairs(folder:GetChildren()) do
        if ent:IsA("Model") and ent ~= lp.Character and not Players:GetPlayerFromCharacter(ent) then
            local e = ent:FindFirstChild("HumanoidRootPart") or ent.PrimaryPart
            local h = ent:FindFirstChildOfClass("Humanoid")
            if e and (not h or h.Health > 0) and flatDist(e.Position, pos) <= radius then n = n + 1 end
        end
    end
    return n
end

local function isNight()
    local n = workspace:GetAttribute("Night")
    if n == nil then n = (Lighting.ClockTime >= 18.0 or Lighting.ClockTime <= 6.0) end
    return n == true
end

local function secondsToNight()
    if not State.HudLabels then
        State.HudLabels = {}
        local pg = lp:FindFirstChild("PlayerGui")
        if pg then
            for _, l in ipairs(pg:GetDescendants()) do
                if l:IsA("TextLabel") then table.insert(State.HudLabels, l) end
            end
        end
    end
    local best = nil
    for _, lbl in ipairs(State.HudLabels) do
        if lbl.Parent and lbl.Visible then
            local txt = lbl.Text:lower()
            local m, s = txt:match("(%d+):(%d+)")
            if m and s and not txt:find("revivir") and not txt:find("espera") and not txt:find("survived") then
                local secs = tonumber(m) * 60 + tonumber(s)
                if secs > 0 and (not best or secs < best) then best = secs end
            end
        end
    end
    return best
end

local function walkToPoint(dest, maxSecs)
    local _, root, hum = getCharacterParts()
    if not root or not hum then return false end
    local deadline = tick() + (maxSecs or 60)
    local unstuckLevel = 0

    while flatDist(root.Position, dest) > 5 and tick() < deadline and not State.Emergency and isAlive() do
        local path = PathfindingService:CreatePath({AgentRadius = 2, AgentHeight = 5, AgentCanJump = true, WaypointSpacing = 4})
        local ok = pcall(function() path:ComputeAsync(root.Position, dest) end)
        local waypoints = (ok and path.Status == Enum.PathStatus.Success) and path:GetWaypoints() or {{Position = dest}}
        local stuck = false

        for _, wp in ipairs(waypoints) do
            if tick() >= deadline or State.Emergency then break end
            if wp.Position.Y - root.Position.Y > 3.5 then
                local meta = wp.Position + Vector3.new(0, 3, 0)
                local fromPos = root.Position
                for step = 1, 20 do root.CFrame = CFrame.new(fromPos:Lerp(meta, step / 20)); task.wait(0.05) end
            end
            hum:MoveTo(wp.Position)
            local bestDist, lastProgress, wpStart = 999, tick(), tick()
            while flatDist(root.Position, wp.Position) > 3 and (tick() - wpStart) < 8 and tick() < deadline and not State.Emergency do
                local d = flatDist(root.Position, wp.Position)
                if d < bestDist - 1 then bestDist = d; lastProgress = tick() end
                if (tick() - lastProgress) > 1.2 then
                    unstuckLevel = unstuckLevel + 1
                    local dir = Vector3.new(dest.X - root.Position.X, 0, dest.Z - root.Position.Z)
                    dir = (dir.Magnitude > 0.1) and dir.Unit or Vector3.new(0, 0, 1)
                    local side = Vector3.new(-dir.Z, 0, dir.X)
                    if unstuckLevel == 1 then
                        hum.Jump = true; task.wait(0.35); hum.Jump = true
                        hum:MoveTo(root.Position + side * 10); task.wait(0.8)
                        hum.Jump = true; hum:MoveTo(root.Position - side * 10); task.wait(0.8)
                    elseif unstuckLevel == 2 then
                        for _ = 1, 6 do hum.Jump = true; hum:MoveTo(root.Position + dir * 8); task.wait(0.45) end
                    else
                        root.AssemblyLinearVelocity = dir * 25 + Vector3.new(0, 45, 0); task.wait(0.9)
                        unstuckLevel = 0
                    end
                    stuck = true; break
                end
                local avoid = Vector3.zero
                local folder = workspace:FindFirstChild("Characters") or workspace
                for _, ent in ipairs(folder:GetChildren()) do
                    if ent:IsA("Model") and ent ~= lp.Character and not Players:GetPlayerFromCharacter(ent) then
                        local e = ent:FindFirstChild("HumanoidRootPart") or ent.PrimaryPart
                        if e then
                            local off = root.Position - e.Position
                            local dZ = off.Magnitude
                            if dZ <= 14 and dZ > 0.5 then avoid = avoid + (Vector3.new(off.X, 0, off.Z).Unit * (15 - dZ) * 1.8) end
                        end
                    end
                end
                if avoid.Magnitude > 0 then
                    local h = Vector3.new(wp.Position.X - root.Position.X, 0, wp.Position.Z - root.Position.Z)
                    hum:MoveTo(root.Position + (h.Unit + avoid).Unit * 10)
                end
                task.wait(0.15)
            end
            if stuck then break end
        end
    end
    return flatDist(root.Position, dest) <= 8
end

local function findMyCar()
    local truck, seat = getCurrentVehicle()
    if truck and seat then State.LastCar, State.LastSeat = truck, seat; return truck, seat end
    if State.LastCar and State.LastCar.Parent then
        local s = State.LastCar:FindFirstChild("DriveSeat") or State.LastCar:FindFirstChildWhichIsA("VehicleSeat", true)
        if s then State.LastSeat = s; return State.LastCar, s end
    end
    local _, root = getCharacterParts()
    if not root then return nil, nil end
    local container = workspace:FindFirstChild("Structures") or workspace
    local best, bestSeat, minDist = nil, nil, 200
    for _, model in ipairs(container:GetChildren()) do
        if model:IsA("Model") then
            local s = model:FindFirstChild("DriveSeat") or model:FindFirstChildWhichIsA("VehicleSeat")
            if s and flatDist(s.Position, root.Position) < minDist then
                minDist = flatDist(s.Position, root.Position); best, bestSeat = model, s
            end
        end
    end
    if best then State.LastCar, State.LastSeat = best, bestSeat end
    return best, bestSeat
end

local function rescueAndBoardCar()
    local _, root, hum = getCharacterParts()
    if not root or not hum or hum.Health <= 0 then return false end
    local car, seat = findMyCar()
    if not car or not seat then return false end
    if hum.SeatPart and hum.SeatPart:IsA("VehicleSeat") and getVehicleHealthRatio(car) > 0 then return true end
    if hum.SeatPart then hum.Jump = true; task.wait(0.8) end

    local deadline = tick() + 30
    while tick() < deadline and not State.Emergency and isAlive() do
        if hum.SeatPart and hum.SeatPart:IsA("VehicleSeat") and getVehicleHealthRatio(car) > 0 then break end
        local hood = (seat.CFrame * CFrame.new(0, 0, -6.5)).Position
        if flatDist(root.Position, hood) <= 6.5 then
            if car:GetAttribute("Dead") == true or getVehicleHealthRatio(car) <= 0 then
                for _, p in ipairs(car:GetDescendants()) do
                    if p:IsA("ProximityPrompt") and fireproximityprompt then
                        pcall(function()
                            local h = p.HoldDuration; p.HoldDuration = 0
                            fireproximityprompt(p, 0); p.HoldDuration = h
                        end)
                    end
                end
                task.wait(0.5)
            end
            local sitP = seat:FindFirstChild("SitPrompt") or seat:FindFirstChildOfClass("ProximityPrompt")
            if sitP and fireproximityprompt then pcall(function() fireproximityprompt(sitP, 0) end) end
            hum:ChangeState(Enum.HumanoidStateType.Seated)
            pcall(function() seat:Sit(hum) end)
            task.wait(0.5)
        else
            walkToPoint(hood, 6)
        end
    end
    return (hum.SeatPart and hum.SeatPart:IsA("VehicleSeat")) == true
end

-- Conducción a punto con evasión lateral de otros autos/obstáculos + Triple Pivot
local function driveToPoint(dest, maxSecs, tolerance)
    local _, root, hum = getCharacterParts()
    if not root or not hum or not hum.SeatPart then
        if not rescueAndBoardCar() then return false end
        _, root, hum = getCharacterParts()
        if not root or not hum.SeatPart then return false end
    end
    local car, seat = findMyCar()
    local deadline = tick() + (maxSecs or 120)
    local lastPos, lastAdvance, unstucks = root.Position, tick(), 0

    while flatDist(root.Position, dest) > (tolerance or 18) and tick() < deadline and not State.Emergency and isAlive() do
        if getVehicleHealthRatio(car) <= 0 then
            if not rescueAndBoardCar() then return false end
            _, root, hum = getCharacterParts()
            if not root then return false end
            lastPos, lastAdvance = root.Position, tick()
        end

        local diff = Vector3.new(dest.X - root.Position.X, 0, dest.Z - root.Position.Z)
        local dir = diff.Unit
        State.CurrentDir = dir
        root.AssemblyLinearVelocity = Vector3.new(dir.X * Config.VehicleSpeed, root.AssemblyLinearVelocity.Y, dir.Z * Config.VehicleSpeed)

        if flatDist(root.Position, lastPos) >= 2.2 then
            lastPos, lastAdvance = root.Position, tick()
        elseif (tick() - lastAdvance) >= 2.8 then
            unstucks = unstucks + 1
            if unstucks == 1 then
                -- Maniobra lateral rápida para rodear coche botado u obstáculo
                local right = Vector3.new(-dir.Z, 0, dir.X)
                root.AssemblyLinearVelocity = (-dir * 40) + (right * 35)
                task.wait(0.45)
                root.AssemblyLinearVelocity = (right * 45) + (dir * 25)
                task.wait(0.45)
            elseif unstucks == 2 then
                local left = Vector3.new(dir.Z, 0, -dir.X)
                root.AssemblyLinearVelocity = (-dir * 40) + (left * 35)
                task.wait(0.45)
                triplePivotUnstuck(car, seat)
            else
                return false
            end
            lastPos, lastAdvance = root.Position, tick()
        end
        task.wait(0.1)
    end
    applyBrake(0.4)
    return flatDist(root.Position, dest) <= (tolerance or 18) + 10
end

local function refuelAtPump(pumpEntry)
    local _, root, hum = getCharacterParts()
    if not root or not hum then return false end
    if countZombies(pumpEntry.pos, 40) >= Config.MaxZombiesAtPump then
        addLog("Demasiados zombies (>=8) en gasolinera, NO bajo.")
        return false
    end

    local wasAutoRoads = Config.AutoFarmRoads
    Config.AutoFarmRoads = false
    State.IsRefueling = true

    local _, seat = findMyCar()
    if hum.SeatPart then hum.Jump = true; task.wait(0.8) end

    local ok = walkToPoint(pumpEntry.pos + Vector3.new(0, 0, 5), 45)
    if ok and pumpEntry.prompt.Enabled and fireproximityprompt then
        -- Sacar solo 2 galones del surtidor
        local hold = pumpEntry.prompt.HoldDuration
        pumpEntry.prompt.HoldDuration = 0
        for _ = 1, Config.MaxFuelCansToUse do
            pcall(function() fireproximityprompt(pumpEntry.prompt, 0) end)
            task.wait(0.45)
        end
        pumpEntry.prompt.HoldDuration = hold
    end
    task.wait(0.8)
    refuelTruckUpToMaxCans(Config.MaxFuelCansToUse)

    if seat then
        walkToPoint(seat.Position, 45)
        pcall(function() seat:Sit(hum) end)
        task.wait(0.7)
    end

    State.IsRefueling = false
    Config.AutoFarmRoads = wasAutoRoads
    return ok
end

-- ==============================================================================
-- 8. GRABADOR DE BOLITAS (AUTO-GRABAR + IMPORT/EXPORT JSON)
-- ==============================================================================

local MilFolder = workspace:FindFirstChild("SpiderRutinaBolitas")
if not MilFolder then
    MilFolder = Instance.new("Folder")
    MilFolder.Name = "SpiderRutinaBolitas"
    MilFolder.Parent = workspace
end

local function createBall(pos, index)
    local p = Instance.new("Part")
    p.Name = "Bolita_" .. index
    p.Shape = Enum.PartType.Ball
    p.Size = Vector3.new(1.8, 1.8, 1.8)
    p.Material = Enum.Material.Neon
    p.Color = (index == 1) and Color3.fromRGB(0, 255, 120) or Color3.fromRGB(255, 220, 0)
    p.Anchored = true
    p.CanCollide = false
    p.CanTouch = false
    p.CanQuery = false
    p.CastShadow = false
    p.Position = pos - Vector3.new(0, 1.4, 0)
    p.Transparency = Config.ShowMarkers and 0 or 1
    p.Parent = MilFolder
    State.MilInstances[index] = p
end

local function redrawBalls()
    MilFolder:ClearAllChildren()
    table.clear(State.MilInstances)
    for i, pos in ipairs(State.MilWaypoints) do
        createBall(pos, i)
    end
end

-- Bucle ligero de auto-grabado de bolitas al moverse
task.spawn(function()
    while isAlive() do
        task.wait(0.3)
        if Config.AutoRecord then
            local _, root = getCharacterParts()
            if root then
                local pos = root.Position
                if not State.LastRecordPos or (pos - State.LastRecordPos).Magnitude >= Config.StepDist then
                    State.LastRecordPos = pos
                    table.insert(State.MilWaypoints, pos)
                    createBall(pos, #State.MilWaypoints)
                end
            end
        end
    end
end)

-- ==============================================================================
-- 9. RUTINA MAÑANA Y RETORNO A LA ESQUINA SURESTE
-- ==============================================================================

local function runMorningRoutine()
    if State.RoutineBusy or State.Emergency or not Config.Master then return end
    State.RoutineBusy = true
    local ok, err = pcall(function()
        local _, root, hum = getCharacterParts()
        if not root or not hum then return end
        findMyCar()

        -- Fase 1: Comer zanahorias durante 20s en la esquina Sureste (40 studs)
        if Config.PhaseEat then
            State.PhaseText = "🌅 Fase 1: Comiendo zanahorias (SE)"
            if hum.SeatPart then hum.Jump = true; task.wait(0.8) end
            local startEat = tick()
            while (tick() - startEat) < Config.MorningEatSeconds and not State.Emergency and Config.Master do
                local _, h = getPlayerStats()
                if h >= 95 then break end
                local food = findBestGroundFood(false, 40)
                if food then
                    local fPart = food:IsA("BasePart") and food or (food.PrimaryPart or food:FindFirstChildWhichIsA("BasePart"))
                    if fPart and flatDist(root.Position, fPart.Position) > 6 then
                        walkToPoint(fPart.Position, 5)
                    end
                    eatGroundFood(false, 40)
                else
                    walkToPoint(SE_CORNER, 6)
                end
                task.wait(0.6)
            end
        end

        -- Volver al coche y reparar al subir
        State.PhaseText = "🚗 Volviendo al coche"
        rescueAndBoardCar()

        -- Fase 2: Gasolinera cercana si hay tanque bajo (solo 2 galones, <8 zombies)
        local car = findMyCar()
        local _, _, pct = getTruckFuel(car)
        if Config.PhaseFuel and pct <= Config.LowFuelPct and #State.Pumps > 0 and Config.Master then
            State.PhaseText = "⛽ Fase 2: Buscando gasolinera"
            local _, r2 = getCharacterParts()
            local bestPump, minDist = nil, math.huge
            for _, e in ipairs(State.Pumps) do
                if e.prompt.Enabled and r2 and flatDist(e.pos, r2.Position) < minDist then
                    minDist = flatDist(e.pos, r2.Position)
                    bestPump = e
                end
            end
            if bestPump then
                driveToPoint(bestPump.pos, 180, 35)
                refuelAtPump(bestPump)
            end
        end

        -- Fase 3: Ruta de bolitas grabadas (opcional). Al terminar la última bolita, sigue directo a pistas
        if Config.PhaseMilitary and #State.MilWaypoints > 0 and Config.Master then
            State.InMilitary = true
            State.PhaseText = "🎯 Fase 3: Recorriendo bolitas"
            for _, pos in ipairs(State.MilWaypoints) do
                if State.Emergency or State.ReturningBase or not Config.Master then break end
                driveToPoint(pos, 180, 18)
            end
        end
        State.InMilitary = false

        -- Fase 4: Auto-ruta de pistas desde donde quedó (o desde la última bolita)
        if Config.PhaseRoads and not State.Emergency and not State.ReturningBase and Config.Master then
            State.PhaseText = "🚜 Fase 4: Auto-Pistas"
            Config.AutoFarmRoads = true
        end
    end)
    if not ok then addLog("ERROR rutina mañana: " .. tostring(err)) end
    State.InMilitary = false
    State.RoutineBusy = false
end

local function returnToBase()
    if State.ReturningBase then return end
    State.ReturningBase = true
    State.PhaseText = "🏠 Volviendo a base (SE)"
    Config.AutoFarmRoads = false
    task.spawn(function()
        pcall(function()
            for _ = 1, 12 do
                if State.Emergency or not Config.Master then break end
                local _, root = getCharacterParts()
                if not root or flatDist(root.Position, SE_CORNER) <= 45 then break end
                local dir = Vector3.new(SE_CORNER.X - root.Position.X, 0, SE_CORNER.Z - root.Position.Z).Unit
                local chain = buildForwardRoadChain(root.Position, dir, true)
                if #chain == 0 then
                    driveToPoint(SE_CORNER, 180, 22)
                    break
                end
                for _, node in ipairs(chain) do
                    if State.Emergency or not Config.Master then break end
                    driveToPoint(node.Pos, 90, 18)
                end
            end
            driveToPoint(SE_CORNER, 60, 15)
            applyBrake(0.8)
            State.PhaseText = "🏠 En base (SE)"
        end)
        State.ReturningBase = false
    end)
end

-- ==============================================================================
-- 10. INTERFAZ FLUENT ORDENADA (ARRANCA DESACTIVADO)
-- ==============================================================================

local Window = Fluent:CreateWindow({
    Title = "SPIDER GASOLINA V8.1 | BOLITAS + AUTO-REPAIR",
    SubTitle = "Control Total en Pestaña Principal",
    TabWidth = 155,
    Size = UDim2.fromOffset(610, 520),
    Acrylic = false,
    Theme = "Darker",
    MinimizeKey = Enum.KeyCode.RightControl
})

local Tabs = {
    Principal = Window:AddTab({ Title = "Principal", Icon = "home" }),
    Recorder  = Window:AddTab({ Title = "Grabador / JSON", Icon = "map-pin" }),
    Transport = Window:AddTab({ Title = "Teletransporte", Icon = "zap" }),
    RoadFarm  = Window:AddTab({ Title = "Auto-Pistas", Icon = "truck" }),
    Fuel      = Window:AddTab({ Title = "Auto-Gasolina", Icon = "fuel" })
}

local StatusParagraph = Tabs.Principal:AddParagraph({
    Title = "📍 ESTADO EN VIVO",
    Content = "🔴 Apagado (En espera)"
})

local DriveBtn = nil
local AutoFarmToggle = nil

local MasterToggle = Tabs.Principal:AddToggle("MasterToggleV81", {
    Title = "🔥 SPIDER ENCENDIDO / APAGADO TOTAL",
    Description = "Empieza apagado. Actívalo para iniciar rutina, pistas y envío.",
    Default = false,
    Callback = function(v)
        Config.Master = v
        if not v then
            Config.AutoFarmRoads = false
            pcall(function() AutoFarmToggle:SetValue(false) end)
            if DriveBtn then
                DriveBtn.BackgroundColor3 = Color3.fromRGB(160, 30, 40)
                DriveBtn.Text = "🚜\nOFF"
            end
            applyBrake(0.8)
            State.PhaseText = "🔴 Apagado (En espera)"
        else
            State.Emergency = false
            State.PhaseText = "🟢 Encendido (Esperando fase)"
        end
    end
})

Tabs.Principal:AddToggle("AutoRepairCarToggle", {
    Title = "🔧 Auto-Reparar Cualquier Auto al Subir",
    Description = "Equipa Repair Hammer y repara cada 0.55s mientras estés arriba",
    Default = true,
    Callback = function(v) Config.AutoRepairVehicle = v end
})

Tabs.Principal:AddSection("Fases de la Rutina")
Tabs.Principal:AddToggle("FaseComerV81", { Title = "🌅 Fase 1: Comer zanahorias (20s en SE)", Default = true, Callback = function(v) Config.PhaseEat = v end })
Tabs.Principal:AddToggle("FaseGasV81",   { Title = "⛽ Fase 2: Gasolina (máx 2, <8 zombies)", Default = true, Callback = function(v) Config.PhaseFuel = v end })
Tabs.Principal:AddToggle("FaseMilV81",   { Title = "🎯 Fase 3: Usar Bolitas Grabadas (Opcional)", Default = false, Callback = function(v) Config.PhaseMilitary = v end })
Tabs.Principal:AddToggle("FasePistaV81", { Title = "🚜 Fase 4: Auto-Pistas + Scrap Pile", Default = true, Callback = function(v) Config.PhaseRoads = v end })

Tabs.Principal:AddButton({ Title = "▶️ EJECUTAR RUTINA MAÑANA AHORA", Callback = function() task.spawn(runMorningRoutine) end })
Tabs.Principal:AddButton({ Title = "🏠 VOLVER A ESQUINA SURESTE AHORA", Callback = function() returnToBase() end })

-- Pestaña Grabador / JSON
Tabs.Recorder:AddSection("Grabador Automático de Bolitas")
Tabs.Recorder:AddToggle("AutoRecordToggle", {
    Title = "🔴 Auto-Grabar Bolitas al Moverse",
    Default = false,
    Callback = function(v) Config.AutoRecord = v; State.LastRecordPos = nil end
})
Tabs.Recorder:AddSlider("StepDistSlider", {
    Title = "Distancia entre Bolitas (Studs)",
    Default = 30, Min = 15, Max = 70, Rounding = 0,
    Callback = function(v) Config.StepDist = v end
})
Tabs.Recorder:AddButton({
    Title = "+ Agregar Bolita Aquí (Manual)",
    Callback = function()
        local _, root = getCharacterParts()
        if root then
            table.insert(State.MilWaypoints, root.Position)
            createBall(root.Position, #State.MilWaypoints)
            Fluent:Notify({ Title = "Bolita Guardada", Content = "Total: " .. #State.MilWaypoints, Duration = 1.5 })
        end
    end
})
Tabs.Recorder:AddButton({
    Title = "🗑️ Borrar Todas las Bolitas",
    Callback = function()
        table.clear(State.MilWaypoints); redrawBalls(); State.LastRecordPos = nil
        Fluent:Notify({ Title = "Borrado", Content = "Ruta de bolitas vacía.", Duration = 2 })
    end
})
Tabs.Recorder:AddToggle("ShowMarkersToggle", {
    Title = "Mostrar Bolitas Amarillas",
    Default = true,
    Callback = function(v)
        Config.ShowMarkers = v
        for _, m in ipairs(State.MilInstances) do if m and m.Parent then m.Transparency = v and 0 or 1 end end
    end
})

Tabs.Recorder:AddSection("Importar / Exportar Ruta (JSON)")
Tabs.Recorder:AddButton({
    Title = "📋 EXPORTAR BOLITAS (Copiar JSON)",
    Callback = function()
        if #State.MilWaypoints == 0 then
            Fluent:Notify({ Title = "Sin Puntos", Content = "No hay bolitas para exportar.", Duration = 2 }); return
        end
        local clean = {}
        for _, v in ipairs(State.MilWaypoints) do
            table.insert(clean, { math.floor(v.X * 10) / 10, math.floor(v.Y * 10) / 10, math.floor(v.Z * 10) / 10 })
        end
        local json = HttpService:JSONEncode(clean)
        if setclipboard then setclipboard(json) elseif toclipboard then toclipboard(json) end
        Fluent:Notify({ Title = "¡Copiado!", Content = #State.MilWaypoints .. " bolitas copiadas.", Duration = 3 })
    end
})
local ImportInput = Tabs.Recorder:AddInput("ImportBoxV81", {
    Title = "Pegar JSON de Ruta Aquí",
    Default = "", Placeholder = "Pega aquí las coordenadas...",
    Numeric = false, Finished = false, Callback = function() end
})
Tabs.Recorder:AddButton({
    Title = "📥 CARGAR RUTA IMPORTADA",
    Callback = function()
        local txt = ImportInput.Value
        if not txt or #txt < 5 then return end
        local ok, decoded = pcall(function() return HttpService:JSONDecode(txt) end)
        if ok and type(decoded) == "table" then
            table.clear(State.MilWaypoints)
            for _, pt in ipairs(decoded) do
                table.insert(State.MilWaypoints, Vector3.new(pt[1], pt[2], pt[3]))
            end
            redrawBalls()
            Fluent:Notify({ Title = "Ruta Cargada", Content = #State.MilWaypoints .. " bolitas cargadas.", Duration = 3 })
        else
            Fluent:Notify({ Title = "Error", Content = "JSON inválido.", Duration = 3 })
        end
    end
})

-- Pestaña Teletransporte
Tabs.Transport:AddSection("Teletransporte ZHUB (Solo a tu Alcance)")
Tabs.Transport:AddToggle("AutoSendToggle", { Title = "⚡ Activar Teletransporte a Base", Default = true, Callback = function(v) Config.AutoSendItems = v end })
Tabs.Transport:AddSlider("ReachRadiusSlider", { Title = "Distancia de Alcance (Studs)", Default = 12, Min = 6, Max = 20, Rounding = 0, Callback = function(v) Config.MaxReachDistance = v end })
Tabs.Transport:AddSlider("ItemsPerPulseSlider", { Title = "Objetos por Pulso", Default = 4, Min = 1, Max = 10, Rounding = 0, Callback = function(v) Config.ItemsPerPulse = v end })
Tabs.Transport:AddToggle("MoveScrapToggle", { Title = "🔩 Mover Chatarra / Scrap / Metal", Default = true, Callback = function(v) Config.MoveScrapAndMetal = v end })
Tabs.Transport:AddToggle("MoveFuelToggle",  { Title = "⛽ Mover Galones de Gasolina", Default = true, Callback = function(v) Config.MoveFuelCans = v end })

-- Pestaña Auto-Pistas
Tabs.RoadFarm:AddSection("Conducción Automática")
AutoFarmToggle = Tabs.RoadFarm:AddToggle("AutoFarmToggle", {
    Title = "🚜 Activar Auto-Atropello en Pistas",
    Default = false,
    Callback = function(v) Config.AutoFarmRoads = v; if not v then applyBrake(0.7) end end
})
Tabs.RoadFarm:AddSlider("CarSpeedSlider", { Title = "Velocidad del Auto", Default = 115, Min = 60, Max = 180, Rounding = 0, Callback = function(v) Config.VehicleSpeed = v end })

-- Pestaña Auto-Gasolina
Tabs.Fuel:AddSection("Auto-Gasolina")
Tabs.Fuel:AddToggle("AutoRefuelToggle", { Title = "⛽ Recarga Automática (máx 2 galones)", Default = true, Callback = function(v) Config.AutoRefuelEnabled = v end })
Tabs.Fuel:AddButton({
    Title = "⛽ Echar hasta 2 Galones Cercanos Ahora",
    Callback = function()
        local n = refuelTruckUpToMaxCans(Config.MaxFuelCansToUse)
        Fluent:Notify({ Title = "Gasolina", Content = n .. " galones aplicados al tanque.", Duration = 2 })
    end
})

-- Botones flotantes
local GuiParent = gethui and gethui() or (CoreGui:FindFirstChild("RobloxGui") or lp:WaitForChild("PlayerGui"))
local oldFloat = GuiParent:FindFirstChild("SpiderV8FloatGui")
if oldFloat then oldFloat:Destroy() end

local FloatGui = Instance.new("ScreenGui")
FloatGui.Name = "SpiderV8FloatGui"
FloatGui.ResetOnSpawn = false
FloatGui.Parent = GuiParent

local MenuBtn = Instance.new("ImageButton")
MenuBtn.Size = UDim2.new(0, 48, 0, 48)
MenuBtn.Position = UDim2.new(0.04, 0, 0.72, 0)
MenuBtn.BackgroundColor3 = Color3.fromRGB(30, 35, 48)
MenuBtn.Image = "rbxassetid://10723415903"
MenuBtn.Active = true; MenuBtn.Draggable = true; MenuBtn.Parent = FloatGui
Instance.new("UICorner", MenuBtn).CornerRadius = UDim.new(1, 0)

local isMenuVisible = true
MenuBtn.MouseButton1Click:Connect(function()
    isMenuVisible = not isMenuVisible
    Window.Root.Visible = isMenuVisible
end)

DriveBtn = Instance.new("TextButton")
DriveBtn.Size = UDim2.new(0, 48, 0, 48)
DriveBtn.Position = UDim2.new(0.04, 0, 0.45, 0)
DriveBtn.BackgroundColor3 = Color3.fromRGB(160, 30, 40)
DriveBtn.Text = "🚜\nOFF"
DriveBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
DriveBtn.TextSize = 11; DriveBtn.Font = Enum.Font.GothamBold
DriveBtn.Active = true; DriveBtn.Draggable = true; DriveBtn.Parent = FloatGui
Instance.new("UICorner", DriveBtn).CornerRadius = UDim.new(1, 0)

DriveBtn.MouseButton1Click:Connect(function()
    if not Config.Master then
        Config.Master = true
        pcall(function() MasterToggle:SetValue(true) end)
    end
    Config.AutoFarmRoads = not Config.AutoFarmRoads
    pcall(function() AutoFarmToggle:SetValue(Config.AutoFarmRoads) end)
    DriveBtn.BackgroundColor3 = Config.AutoFarmRoads and Color3.fromRGB(30, 150, 65) or Color3.fromRGB(160, 30, 40)
    DriveBtn.Text = Config.AutoFarmRoads and "🚜\nON" or "🚜\nOFF"
    if not Config.AutoFarmRoads then applyBrake(0.7) end
end)

-- Vigilante de estado vivo + día/noche + gasolineras al pasar
task.spawn(function()
    local wasNight = isNight()
    local cycles = 0
    while isAlive() do
        task.wait(0.6)
        cycles = cycles + 1
        if cycles % 180 == 0 then registerGasStations(true); State.HudLabels = nil end

        local _, root, hum = getCharacterParts()
        local repStr = State.IsRepairing and " | 🔧 Reparando" or ""
        local vel = (root and Vector3.new(root.AssemblyLinearVelocity.X, 0, root.AssemblyLinearVelocity.Z).Magnitude) or 0
        local liveText = State.PhaseText .. repStr
        if Config.Master and Config.AutoFarmRoads then
            liveText = string.format("🚜 En pistas (%.0f st/s)%s | Bolitas: %d", vel, repStr, #State.MilWaypoints)
        end
        pcall(function() StatusParagraph:SetDesc(liveText) end)

        if Config.Master and not State.Emergency then
            local nightNow = isNight()
            if wasNight and not nightNow then task.spawn(runMorningRoutine) end
            wasNight = nightNow

            if Config.PhaseFuel and Config.AutoRefuelEnabled and root and hum and hum.SeatPart and not State.IsRefueling and not State.ReturningBase and not State.RoutineBusy then
                for _, entry in ipairs(State.Pumps) do
                    if entry.prompt.Enabled then
                        local key = string.format("%.0f_%.0f", entry.pos.X, entry.pos.Z)
                        if (entry.pos - root.Position).Magnitude <= Config.PumpTriggerDist and not (State.VisitedPumps[key] and (tick() - State.VisitedPumps[key]) < Config.PumpCooldown) then
                            State.VisitedPumps[key] = tick()
                            task.spawn(function() refuelAtPump(entry) end)
                            break
                        end
                    end
                end
            end

            if not nightNow and not State.ReturningBase and root then
                local secs = secondsToNight()
                local distBase = flatDist(root.Position, SE_CORNER)
                local estReturn = distBase / math.max(Config.VehicleSpeed * 0.65, 1) + 10
                if secs and distBase > 80 and secs <= math.max(Config.SecondsBeforeNight, estReturn) then
                    returnToBase()
                end
            end
        end
    end
end)

Window:SelectTab(1)
addLog("Spider V8.1 cargado en modo APAGADO (esquina SE: 40, 3, 40)")
