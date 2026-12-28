-- ==============================================================================
-- SPIDER GASOLINA V8.2 (CONDUCCIÓN SUAVE ZHUB + DRAG GASOLINA + EDITAR BOLITAS + STOP TOTAL)
-- ==============================================================================

local Fluent = loadstring(game:HttpGet("https://github.com/dawid-scripts/Fluent/releases/latest/download/main.lua"))()

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local VirtualInputManager = game:GetService("VirtualInputManager")
local PathfindingService = game:GetService("PathfindingService")
local CoreGui = game:GetService("CoreGui")
local Lighting = game:GetService("Lighting")
local HttpService = game:GetService("HttpService")
local lp = Players.LocalPlayer
local mouse = lp:GetMouse()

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
local BASE_SAFE_RADIUS = 145                    -- Radio de la base PROHIBIDO para gasolina/envío
local SE_CORNER = Vector3.new(40, 3, 40)        -- Esquina Sureste de la base
local DELIVERY_POINT = Vector3.new(8.0, 2.6, 29.4)

local Config = {
    -- Interruptor Maestro (arranca APAGADO por defecto)
    Master = false,

    -- Fases de la rutina
    PhaseEat = true,
    PhaseFuel = true,
    PhaseMilitary = false,          -- Si está ON, solo sigue bolitas (no desvía a chatarra)
    PhaseRoads = true,

    -- Auto-Reparación (obedece a Master para apagado total)
    AutoRepairVehicle = true,
    RepairInterval = 0.55,

    -- Zombies Sin Colisión (estilo Zombie Hub V17.3, caché 0.3s)
    ZombieNoCollideEnabled = true,
    ZombieNoCollideInterval = 0.3,
    ZombieNoCollideRadius = 65,

    -- Teletransporte ZHUB (Solo chatarra/metal fuera de base; PROHIBIDA gasolina aquí)
    AutoSendItems = true,
    MaxReachDistance = 12,
    ItemsPerPulse = 4,
    PulseInterval = 0.12,
    MoveScrapAndMetal = true,
    MoveAllResources = true,

    -- Conducción por Pistas
    AutoFarmRoads = false,
    VehicleSpeed = 115,
    MaxMapRadius = 1550,

    -- Auto-Comer
    AutoEatEnabled = true,
    EatHealthThreshold = 60,
    EatHungerThreshold = 50,
    EatScanRadius = 40,
    MorningEatSeconds = 20,
    EatCooldown = 0.9,

    -- Auto-Gasolina (solo en gasolineras fuera de base, levanta y lleva atrás-izquierda)
    AutoRefuelEnabled = true,
    LowFuelPct = 50,
    FuelCanScanRadius = 45,
    MaxFuelCansToUse = 2,
    MaxZombiesAtPump = 8,
    PumpTriggerDist = 40,
    PumpCooldown = 180,

    -- Grabador y Editor de Bolitas
    AutoRecord = false,
    EditBalls = false,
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

    -- Hilos cancelables para Apagado Total
    RoutineThread = nil,
    ReturnThread = nil,

    LastCar = nil,
    LastSeat = nil,
    IsRefueling = false,
    IsEating = false,
    LastEatTick = 0,
    IsRepairing = false,

    -- Pistas
    RoadNodes = {},
    Waypoints = {},
    WpIndex = 1,
    CurrentDir = Vector3.new(0, 0, 1),
    History = {},
    LastHistoryTick = 0,
    ReverseUntil = 0,
    ReverseDest = nil,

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
    DraggingBallIndex = nil,
    DragPlaneY = 0,

    Logs = {}
}

local ProcessedZombies = {}
local SavedZombieCollide = {}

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
    print("[SpiderV8.2] " .. tostring(msg))
end

local function flatDist(a, b)
    local dx = a.X - b.X
    local dz = a.Z - b.Z
    return math.sqrt(dx * dx + dz * dz)
end

local function isInsideBase(pos)
    return flatDist(pos, BASE_CENTER) <= BASE_SAFE_RADIUS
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

-- APAGADO TOTAL REAL: Cancela hilos, frena auto, para caminata y desactiva todo
local function executeTotalStop(AutoFarmToggleRef, DriveBtnRef)
    Config.Master = false
    Config.AutoFarmRoads = false
    Config.AutoRecord = false
    State.Emergency = true
    State.RoutineBusy = false
    State.ReturningBase = false
    State.IsRefueling = false
    State.InMilitary = false
    State.IsRepairing = false
    State.Waypoints = {}
    State.PileTarget = nil
    State.ReverseUntil = 0

    if State.RoutineThread then
        pcall(task.cancel, State.RoutineThread)
        State.RoutineThread = nil
    end
    if State.ReturnThread then
        pcall(task.cancel, State.ReturnThread)
        State.ReturnThread = nil
    end

    local _, root, hum = getCharacterParts()
    if hum and root and not hum.SeatPart then
        pcall(function() hum:MoveTo(root.Position) end)
    end
    applyBrake(0.8)

    if AutoFarmToggleRef then
        pcall(function() AutoFarmToggleRef:SetValue(false) end)
    end
    if DriveBtnRef then
        DriveBtnRef.BackgroundColor3 = Color3.fromRGB(160, 30, 40)
        DriveBtnRef.Text = "🚜\nOFF"
    end
    State.PhaseText = "🔴 APAGADO TOTAL (Detenido)"
    addLog("APAGADO TOTAL ejecutado: todo cancelado.")
end

RunService.RenderStepped:Connect(function()
    if not isAlive() then return end
    pcall(function() UserInputService.MouseIconEnabled = true end)
end)

-- ==============================================================================
-- 2. ZOMBIES SIN COLISIÓN (CACHÉ 0.3s, CanTouch = true)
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
    while isAlive() do
        task.wait(Config.ZombieNoCollideInterval)
        if not Config.Master or not Config.ZombieNoCollideEnabled then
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
            if not ent.Parent then ProcessedZombies[ent] = nil end
        end
    end
end)

-- ==============================================================================
-- 3. AUTO-REPARACIÓN DE VEHÍCULO (OBEDECE A MASTER)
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
        if Config.Master and Config.AutoRepairVehicle and not State.Emergency then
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
            else
                State.IsRepairing = false
            end
        else
            State.IsRepairing = false
        end
    end
end)

-- ==============================================================================
-- 4. AUTO-COMER (ZANAHORIAS)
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
    if State.IsEating or not PickUpRemote or not Config.Master then return false end
    if (tick() - State.LastEatTick) < Config.EatCooldown then return false end
    local char, _, hum = getCharacterParts()
    if not hum or hum.Health <= 0 then return false end

    local targetFood = findBestGroundFood(onlyGolden, maxScanR)
    if not targetFood then return false end

    State.IsEating = true
    pcall(function() PickUpRemote:FireServer(targetFood) end)

    local foodTool = nil
    local startWait = tick()
    while (tick() - startWait) < 0.6 and isAlive() and Config.Master do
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
-- 5. AUTO-GASOLINA: LEVANTAR Y LLEVAR CON DRAG REAL ATRÁS-IZQUIERDA DEL COCHE
--    (TOTALMENTE PROHIBIDO EN LA BASE)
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

-- Tanque ubicado en la parte de atrás a la izquierda del auto
local function getRearLeftTankWorldPos(truck, seat)
    for _, desc in ipairs(truck:GetDescendants()) do
        if desc:IsA("BasePart") then
            local n = desc.Name:lower()
            if n:find("fuel") or n:find("tank") or n:find("gas") or n:find("cap") then
                return desc.Position
            end
        end
    end
    local refCF = (seat and seat.CFrame) or (truck.PrimaryPart and truck.PrimaryPart.CFrame) or CFrame.new()
    -- Offset atrás a la izquierda (-X = izquierda, +Z = atrás)
    return (refCF * CFrame.new(-3.6, 0.8, 5.2)).Position
end

local function dragFuelCanToRearLeft(canItem, canPart, tankPos)
    local cam = workspace.CurrentCamera
    if not cam or not canItem or not canItem.Parent or not canPart or not canPart.Parent then return false end

    -- Asegurar que tanto el bidón como el tanque estén visibles en pantalla
    local spCan, okCan = cam:WorldToViewportPoint(canPart.Position)
    if not okCan or spCan.Z <= 0 then
        cam.CFrame = CFrame.lookAt(cam.CFrame.Position, canPart.Position)
        task.wait(0.05)
        spCan, okCan = cam:WorldToViewportPoint(canPart.Position)
    end
    if not okCan or spCan.Z <= 0 then return false end

    local vp = cam.ViewportSize
    local x1 = math.clamp(math.floor(spCan.X), 15, vp.X - 15)
    local y1 = math.clamp(math.floor(spCan.Y), 15, vp.Y - 15)

    -- Pedir ownership real del servidor (igual que en las zanahorias)
    local reqNet = canItem:FindFirstChild("RequestNetworkOwnership", true)
    if reqNet and reqNet:IsA("RemoteEvent") then
        pcall(function() reqNet:FireServer(true) end)
    end

    -- Proyectar destino (parte trasera izquierda del coche)
    local spTank, okTank = cam:WorldToViewportPoint(tankPos)
    if not okTank or spTank.Z <= 0 then
        cam.CFrame = CFrame.lookAt(cam.CFrame.Position, tankPos)
        task.wait(0.04)
        spTank = cam:WorldToViewportPoint(tankPos)
    end
    local x2 = math.clamp(math.floor(spTank.X), 20, vp.X - 20)
    local y2 = math.clamp(math.floor(spTank.Y), 20, vp.Y - 20)

    -- Arrastre real con mouse hacia atrás-izquierda del coche (rozar el tanque)
    pcall(function()
        VirtualInputManager:SendMouseMoveEvent(x1, y1, game)
        task.wait(0.03)
        VirtualInputManager:SendMouseButtonEvent(x1, y1, 0, true, game, 1)
        task.wait(0.06)

        local steps = 6
        for i = 1, steps do
            local alpha = i / steps
            local mx = math.floor(x1 + (x2 - x1) * alpha)
            local my = math.floor(y1 + (y2 - y1) * alpha)
            VirtualInputManager:SendMouseMoveEvent(mx, my, game)
            task.wait(0.045)
        end

        task.wait(0.12)
        VirtualInputManager:SendMouseButtonEvent(x2, y2, 0, false, game, 1)
    end)

    if reqNet and reqNet:IsA("RemoteEvent") then
        pcall(function() reqNet:FireServer(false) end)
    end
    return true
end

local function findNearbyFuelCansOutsideBase(myPos, maxCount)
    local found = {}
    local dropped = workspace:FindFirstChild("DroppedItems")
    if not dropped then return found end

    for _, item in ipairs(dropped:GetChildren()) do
        if (item:IsA("Model") or item:IsA("BasePart")) and item ~= lp.Character then
            local n = item.Name:lower()
            if (n == "fuel" or n == "refined fuel" or n:find("fuel") or n:find("gas")) and not n:find("mask") then
                local p = item:IsA("BasePart") and item or (item.PrimaryPart or item:FindFirstChildWhichIsA("BasePart"))
                if p and not isInsideBase(p.Position) then
                    local d = (p.Position - myPos).Magnitude
                    if d <= Config.FuelCanScanRadius then
                        table.insert(found, { Item = item, Part = p, Dist = d })
                    end
                end
            end
        end
    end
    table.sort(found, function(a, b) return a.Dist < b.Dist end)
    while #found > (maxCount or 2) do table.remove(found) end
    return found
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
                    if part and not isInsideBase(part.Position) then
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
        addLog("Gasolineras en caché (fuera de base): " .. #State.Pumps)
    end
    return added
end
registerGasStations(false)

-- ==============================================================================
-- 6. TELETRANSPORTE ZHUB (SOLO CHATARRA/METAL FUERA DE BASE; SIN GASOLINA)
-- ==============================================================================

local function isMovableNonFuelResource(entity)
    if not entity or not entity.Parent then return false end
    local n = entity.Name:lower()
    local itemType = tostring(entity:GetAttribute("ItemType") or ""):lower()

    -- Prohibido comida y GASOLINA en teletransporte general
    if itemType == "food" or n:find("carrot") then return false end
    if n == "fuel" or n == "refined fuel" or n:find("fuel") or n:find("gas") then return false end

    local dragDetector = entity:FindFirstChild("ItemDrag", true) or entity:FindFirstChildWhichIsA("DragDetector", true)
    if not dragDetector then return false end

    local isMetalOrScrap = n:find("scrap") or n:find("refined metal") or n:find("metal") or n:find("chatarra") or n:find("barrel") or n:find("sheet")
    local isResource = (itemType == "resource")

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
        if Config.Master and Config.AutoSendItems and not State.Emergency and not State.IsRefueling then
            local _, root = getCharacterParts()
            local dropped = workspace:FindFirstChild("DroppedItems")
            if dropped and root and not isInsideBase(root.Position) then
                local myPos = root.Position
                local candidates = {}
                local now = tick()
                for _, item in ipairs(dropped:GetChildren()) do
                    if not (State.RecentlyTeleported[item] and now < State.RecentlyTeleported[item]) then
                        if isMovableNonFuelResource(item) then
                            local mainPart = item:IsA("BasePart") and item or (item.PrimaryPart or item:FindFirstChildWhichIsA("BasePart"))
                            if mainPart and not isInsideBase(mainPart.Position) then
                                local distToMe = (mainPart.Position - myPos).Magnitude
                                if distToMe <= Config.MaxReachDistance then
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
-- 7. MAPEO DE PISTAS Y CONDUCCIÓN SUAVE (ESTILO ZOMBIE HUB V17.3)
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
        if edgeDist > 5.0 then return false end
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

-- Motor de conducción suave en Heartbeat (sin tirones bruscos de borde ni vuelos)
RunService.Heartbeat:Connect(function()
    if not isAlive() or not Config.Master or not Config.AutoFarmRoads or State.Emergency or State.InMilitary then return end
    local _, root, hum = getCharacterParts()
    if not root or not hum or hum.Health <= 0 then return end
    if not hum.SeatPart or not hum.SeatPart:IsA("VehicleSeat") then return end

    local myPos = root.Position
    local now = tick()

    -- Desvío leve a Scrap Pile SOLO si está cerca de la pista principal
    if (now - State.PilesTick) >= 2.5 then
        State.PilesTick = now
        table.clear(State.Piles)
        local structures = workspace:FindFirstChild("Structures")
        if structures then
            for _, obj in ipairs(structures:GetChildren()) do
                if obj.Name == "Scrap Pile" and obj:GetAttribute("Dead") ~= true then
                    local pp = obj:IsA("Model") and obj:GetPivot().Position or (obj:IsA("BasePart") and obj.Position or nil)
                    if pp and flatDist(pp, myPos) <= 130 and not isInsideBase(pp) then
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
        local bestDist = 65
        for _, pile in ipairs(State.Piles) do
            local ig = State.IgnoredPiles[pile.Inst]
            if not ig or now > ig then
                local diffP = Vector3.new(pile.Pos.X - myPos.X, 0, pile.Pos.Z - myPos.Z)
                local dP = diffP.Magnitude
                if dP > 7 and dP < bestDist and diffP.Unit:Dot(State.CurrentDir) > 0.25 then
                    local _, pileEdge = getRoadInfoAtPosition(pile.Pos, true)
                    if pileEdge <= 4.5 then bestDist = dP; targetPile = pile end
                end
            end
        end
        State.PileTarget = targetPile
    end

    if targetPile then
        local diffP = Vector3.new(targetPile.Pos.X - myPos.X, 0, targetPile.Pos.Z - myPos.Z)
        if diffP.Magnitude <= 7 then
            State.IgnoredPiles[targetPile.Inst] = now + 20
            State.PileTarget = nil
        else
            local destP = targetPile.Pos + diffP.Unit * 8
            local mDirP = Vector3.new(destP.X - myPos.X, 0, destP.Z - myPos.Z).Unit
            State.CurrentDir = mDirP
            root.AssemblyLinearVelocity = Vector3.new(mDirP.X * Config.VehicleSpeed, root.AssemblyLinearVelocity.Y, mDirP.Z * Config.VehicleSpeed)
            return
        end
    end

    -- Seguimiento suave de la cadena de pistas
    local wpNode = State.Waypoints[State.WpIndex]
    if not wpNode then
        State.Waypoints = buildForwardRoadChain(myPos, State.CurrentDir, State.IsRefueling)
        State.WpIndex = 1
        wpNode = State.Waypoints[1]
    end

    if wpNode then
        local horiz = Vector3.new(wpNode.Pos.X - myPos.X, 0, wpNode.Pos.Z - myPos.Z)
        if horiz.Magnitude <= 20.0 then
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
-- 8. NAVEGACIÓN A PIE, CONDUCCIÓN SUAVE A PUNTO Y GASOLINERA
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

    while Config.Master and not State.Emergency and isAlive() and flatDist(root.Position, dest) > 5 and tick() < deadline do
        local path = PathfindingService:CreatePath({AgentRadius = 2, AgentHeight = 5, AgentCanJump = true, WaypointSpacing = 4})
        local ok = pcall(function() path:ComputeAsync(root.Position, dest) end)
        local waypoints = (ok and path.Status == Enum.PathStatus.Success) and path:GetWaypoints() or {{Position = dest}}

        for _, wp in ipairs(waypoints) do
            if not Config.Master or State.Emergency or tick() >= deadline then break end
            hum:MoveTo(wp.Position)
            local wpStart = tick()
            while Config.Master and not State.Emergency and flatDist(root.Position, wp.Position) > 3 and (tick() - wpStart) < 6 and tick() < deadline do
                if wp.Action == Enum.PathWaypointAction.Jump then hum.Jump = true end
                task.wait(0.12)
            end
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
    if not Config.Master or State.Emergency then return false end
    local _, root, hum = getCharacterParts()
    if not root or not hum or hum.Health <= 0 then return false end
    local car, seat = findMyCar()
    if not car or not seat then return false end
    if hum.SeatPart and hum.SeatPart:IsA("VehicleSeat") and getVehicleHealthRatio(car) > 0 then return true end
    if hum.SeatPart then hum.Jump = true; task.wait(0.6) end

    local deadline = tick() + 25
    while Config.Master and not State.Emergency and isAlive() and tick() < deadline do
        if hum.SeatPart and hum.SeatPart:IsA("VehicleSeat") then break end
        local hood = (seat.CFrame * CFrame.new(0, 0, -6.5)).Position
        if flatDist(root.Position, hood) <= 6.5 then
            local sitP = seat:FindFirstChild("SitPrompt") or seat:FindFirstChildOfClass("ProximityPrompt")
            if sitP and fireproximityprompt then pcall(function() fireproximityprompt(sitP, 0) end) end
            hum:ChangeState(Enum.HumanoidStateType.Seated)
            pcall(function() seat:Sit(hum) end)
            task.wait(0.45)
        else
            walkToPoint(hood, 5)
        end
    end
    return (hum.SeatPart and hum.SeatPart:IsA("VehicleSeat")) == true
end

-- Conducción suave hacia punto sin impulsos bruscos ni vuelos
local function driveToPoint(dest, maxSecs, tolerance)
    if not Config.Master or State.Emergency then return false end
    local _, root, hum = getCharacterParts()
    if not root or not hum or not hum.SeatPart then
        if not rescueAndBoardCar() then return false end
        _, root, hum = getCharacterParts()
        if not root or not hum.SeatPart then return false end
    end
    local deadline = tick() + (maxSecs or 120)

    while Config.Master and not State.Emergency and isAlive() and flatDist(root.Position, dest) > (tolerance or 18) and tick() < deadline do
        local diff = Vector3.new(dest.X - root.Position.X, 0, dest.Z - root.Position.Z)
        local dir = diff.Unit
        State.CurrentDir = dir
        root.AssemblyLinearVelocity = Vector3.new(dir.X * Config.VehicleSpeed, root.AssemblyLinearVelocity.Y, dir.Z * Config.VehicleSpeed)
        task.wait(0.08)
    end
    applyBrake(0.35)
    return flatDist(root.Position, dest) <= (tolerance or 18) + 10
end

local function refuelAtPump(pumpEntry)
    if not Config.Master or State.Emergency or isInsideBase(pumpEntry.pos) then return false end
    local _, root, hum = getCharacterParts()
    if not root or not hum then return false end
    if countZombies(pumpEntry.pos, 40) >= Config.MaxZombiesAtPump then
        addLog("Demasiados zombies (>=8) en gasolinera, NO bajo.")
        return false
    end

    local wasAutoRoads = Config.AutoFarmRoads
    Config.AutoFarmRoads = false
    State.IsRefueling = true
    applyBrake(0.5)

    local car, seat = findMyCar()
    if hum.SeatPart then hum.Jump = true; task.wait(0.7) end

    local ok = walkToPoint(pumpEntry.pos + Vector3.new(0, 0, 5), 40)
    if ok and Config.Master and not State.Emergency and pumpEntry.prompt.Enabled and fireproximityprompt then
        local hold = pumpEntry.prompt.HoldDuration
        pumpEntry.prompt.HoldDuration = 0
        for _ = 1, Config.MaxFuelCansToUse do
            pcall(function() fireproximityprompt(pumpEntry.prompt, 0) end)
            task.wait(0.45)
        end
        pumpEntry.prompt.HoldDuration = hold
    end
    task.wait(0.6)

    -- Levantar hasta 2 bidones y llevarlos con DRAG REAL a la parte de atrás-izquierda del coche
    if Config.Master and not State.Emergency and car and seat then
        local tankPos = getRearLeftTankWorldPos(car, seat)
        local cans = findNearbyFuelCansOutsideBase(root.Position, Config.MaxFuelCansToUse)
        for _, c in ipairs(cans) do
            if not Config.Master or State.Emergency then break end
            dragFuelCanToRearLeft(c.Item, c.Part, tankPos)
            task.wait(0.25)
        end
    end

    if Config.Master and not State.Emergency and seat then
        walkToPoint(seat.Position, 35)
        pcall(function() seat:Sit(hum) end)
        task.wait(0.6)
    end

    State.IsRefueling = false
    if Config.Master and not State.Emergency then
        Config.AutoFarmRoads = wasAutoRoads
    end
    return ok
end

-- ==============================================================================
-- 9. GRABADOR Y EDITOR DE BOLITAS CON EL MOUSE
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
    p.Size = Vector3.new(2.0, 2.0, 2.0)
    p.Material = Enum.Material.Neon
    p.Color = (index == 1) and Color3.fromRGB(0, 255, 120) or Color3.fromRGB(255, 220, 0)
    p.Anchored = true
    p.CanCollide = false
    p.CanTouch = false
    p.CanQuery = Config.EditBalls
    p.CastShadow = false
    p.Position = pos - Vector3.new(0, 1.2, 0)
    p.Transparency = Config.ShowMarkers and 0 or 1
    p:SetAttribute("BallIndex", index)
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

local function setBallsEditable(editable)
    Config.EditBalls = editable
    State.DraggingBallIndex = nil
    for _, m in ipairs(State.MilInstances) do
        if m and m.Parent then
            m.CanQuery = editable
        end
    end
end

-- Arrastrar bolitas en el plano horizontal con el mouse cuando EditBalls está ON
mouse.Button1Down:Connect(function()
    if not Config.EditBalls then return end
    local target = mouse.Target
    if target and target.Parent == MilFolder then
        local idx = target:GetAttribute("BallIndex")
        if idx and State.MilWaypoints[idx] then
            State.DraggingBallIndex = idx
            State.DragPlaneY = target.Position.Y
        end
    end
end)

UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 then
        State.DraggingBallIndex = nil
    end
end)

RunService.RenderStepped:Connect(function()
    if not isAlive() or not Config.EditBalls or not State.DraggingBallIndex then return end
    local idx = State.DraggingBallIndex
    local ball = State.MilInstances[idx]
    if not ball or not ball.Parent then return end

    local cam = workspace.CurrentCamera
    if not cam then return end
    local ray = cam:ScreenPointToRay(mouse.X, mouse.Y)
    if math.abs(ray.Direction.Y) > 0.001 then
        local t = (State.DragPlaneY - ray.Origin.Y) / ray.Direction.Y
        if t > 0 then
            local hitPos = ray.Origin + (ray.Direction * t)
            ball.Position = Vector3.new(hitPos.X, State.DragPlaneY, hitPos.Z)
            State.MilWaypoints[idx] = Vector3.new(hitPos.X, State.DragPlaneY + 1.2, hitPos.Z)
        end
    end
end)

-- Bucle de auto-grabado al moverse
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
-- 10. RUTINA MAÑANA Y RETORNO A LA ESQUINA SURESTE
-- ==============================================================================

local function runMorningRoutine()
    if State.RoutineBusy or State.Emergency or not Config.Master then return end
    State.RoutineBusy = true
    State.RoutineThread = task.spawn(function()
        local ok, err = pcall(function()
            local _, root, hum = getCharacterParts()
            if not root or not hum then return end
            findMyCar()

            -- Fase 1: Comer zanahorias durante 20s en la esquina Sureste
            if Config.PhaseEat and Config.Master and not State.Emergency then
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

            if not Config.Master or State.Emergency then return end
            State.PhaseText = "🚗 Volviendo al coche"
            rescueAndBoardCar()

            -- Fase 2: Gasolinera cercana si hay tanque bajo (solo fuera de base)
            local car = findMyCar()
            local _, _, pct = getTruckFuel(car)
            if Config.PhaseFuel and pct <= Config.LowFuelPct and #State.Pumps > 0 and Config.Master and not State.Emergency then
                State.PhaseText = "⛽ Fase 2: Buscando gasolinera"
                local _, r2 = getCharacterParts()
                local bestPump, minDist = nil, math.huge
                for _, e in ipairs(State.Pumps) do
                    if e.prompt.Enabled and not isInsideBase(e.pos) and r2 and flatDist(e.pos, r2.Position) < minDist then
                        minDist = flatDist(e.pos, r2.Position)
                        bestPump = e
                    end
                end
                if bestPump then
                    driveToPoint(bestPump.pos, 180, 35)
                    refuelAtPump(bestPump)
                end
            end

            -- Fase 3: Si Bolitas está ON, SOLO recorre bolitas (nada de chatarra/desvíos)
            if Config.PhaseMilitary and #State.MilWaypoints > 0 and Config.Master and not State.Emergency then
                State.InMilitary = true
                State.PhaseText = "🎯 Fase 3: SOLO Bolitas grabadas"
                for _, pos in ipairs(State.MilWaypoints) do
                    if State.Emergency or State.ReturningBase or not Config.Master then break end
                    driveToPoint(pos, 180, 18)
                end
                State.InMilitary = false
            end

            -- Fase 4: Auto-Pistas con desvío leve a Scrap Pile
            if Config.PhaseRoads and not State.Emergency and not State.ReturningBase and Config.Master then
                State.PhaseText = "🚜 Fase 4: Auto-Pistas + Scrap Pile"
                Config.AutoFarmRoads = true
            end
        end)
        if not ok then addLog("ERROR rutina mañana: " .. tostring(err)) end
        State.InMilitary = false
        State.RoutineBusy = false
        State.RoutineThread = nil
    end)
end

local function returnToBase()
    if State.ReturningBase or not Config.Master then return end
    State.ReturningBase = true
    State.PhaseText = "🏠 Volviendo a base (SE)"
    Config.AutoFarmRoads = false
    State.ReturnThread = task.spawn(function()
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
            if Config.Master and not State.Emergency then
                driveToPoint(SE_CORNER, 60, 15)
                applyBrake(0.8)
                State.PhaseText = "🏠 En base (SE)"
            end
        end)
        State.ReturningBase = false
        State.ReturnThread = nil
    end)
end

-- ==============================================================================
-- 11. INTERFAZ FLUENT ORDENADA (ARRANCA DESACTIVADO)
-- ==============================================================================

local Window = Fluent:CreateWindow({
    Title = "SPIDER GASOLINA V8.2 | SUAVE + EDITAR BOLITAS",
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

local MasterToggle = Tabs.Principal:AddToggle("MasterToggleV82", {
    Title = "🔥 SPIDER ENCENDIDO / APAGADO TOTAL",
    Description = "OFF cancela TODO: teletransporte, reparación, rutas y retorno.",
    Default = false,
    Callback = function(v)
        if not v then
            executeTotalStop(AutoFarmToggle, DriveBtn)
        else
            Config.Master = true
            State.Emergency = false
            State.PhaseText = "🟢 Encendido (Esperando fase)"
        end
    end
})

Tabs.Principal:AddToggle("AutoRepairCarToggle", {
    Title = "🔧 Auto-Reparar Auto al Subir (solo si Master ON)",
    Default = true,
    Callback = function(v) Config.AutoRepairVehicle = v end
})

Tabs.Principal:AddToggle("ZombieNoCollideToggle", {
    Title = "👻 Zombies Sin Colisión (Caché 0.3s, CanTouch=true)",
    Default = true,
    Callback = function(v)
        Config.ZombieNoCollideEnabled = v
        if not v then restoreZombieCollisions() end
    end
})

Tabs.Principal:AddSection("Fases de la Rutina")
Tabs.Principal:AddToggle("FaseComerV82", { Title = "🌅 Fase 1: Comer zanahorias (20s en SE)", Default = true, Callback = function(v) Config.PhaseEat = v end })
Tabs.Principal:AddToggle("FaseGasV82",   { Title = "⛽ Fase 2: Gasolina (Drag atrás-izq, fuera de base)", Default = true, Callback = function(v) Config.PhaseFuel = v end })
Tabs.Principal:AddToggle("FaseMilV82",   { Title = "🎯 Fase 3: SOLO Bolitas Grabadas (Sin desvíos)", Default = false, Callback = function(v) Config.PhaseMilitary = v end })
Tabs.Principal:AddToggle("FasePistaV82", { Title = "🚜 Fase 4: Auto-Pistas + Scrap Pile", Default = true, Callback = function(v) Config.PhaseRoads = v end })

Tabs.Principal:AddButton({ Title = "▶️ EJECUTAR RUTINA MAÑANA AHORA", Callback = function() runMorningRoutine() end })
Tabs.Principal:AddButton({ Title = "🏠 VOLVER A ESQUINA SURESTE AHORA", Callback = function() returnToBase() end })

-- Pestaña Grabador / JSON / Editar Bolitas
Tabs.Recorder:AddSection("Grabador y Editor de Bolitas")
Tabs.Recorder:AddToggle("AutoRecordToggle", {
    Title = "🔴 Auto-Grabar Bolitas al Moverse",
    Default = false,
    Callback = function(v) Config.AutoRecord = v; State.LastRecordPos = nil end
})
Tabs.Recorder:AddToggle("EditBallsToggle", {
    Title = "✏️ Editar Bolitas (Arrastrar con Mouse)",
    Description = "Actívalo, mantén clic en una bolita y muévela en el mapa",
    Default = false,
    Callback = function(v) setBallsEditable(v) end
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
local ImportInput = Tabs.Recorder:AddInput("ImportBoxV82", {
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
Tabs.Transport:AddSection("Teletransporte ZHUB (PROHIBIDA Gasolina y Base)")
Tabs.Transport:AddToggle("AutoSendToggle", { Title = "⚡ Activar Teletransporte a Base (Solo Chatarra)", Default = true, Callback = function(v) Config.AutoSendItems = v end })
Tabs.Transport:AddSlider("ReachRadiusSlider", { Title = "Distancia de Alcance (Studs)", Default = 12, Min = 6, Max = 20, Rounding = 0, Callback = function(v) Config.MaxReachDistance = v end })
Tabs.Transport:AddSlider("ItemsPerPulseSlider", { Title = "Objetos por Pulso", Default = 4, Min = 1, Max = 10, Rounding = 0, Callback = function(v) Config.ItemsPerPulse = v end })
Tabs.Transport:AddToggle("MoveScrapToggle", { Title = "🔩 Mover Chatarra / Scrap / Metal", Default = true, Callback = function(v) Config.MoveScrapAndMetal = v end })

-- Pestaña Auto-Pistas
Tabs.RoadFarm:AddSection("Conducción Automática Suave")
AutoFarmToggle = Tabs.RoadFarm:AddToggle("AutoFarmToggle", {
    Title = "🚜 Activar Auto-Pistas + Scrap Pile",
    Default = false,
    Callback = function(v) Config.AutoFarmRoads = v; if not v then applyBrake(0.7) end end
})
Tabs.RoadFarm:AddSlider("CarSpeedSlider", { Title = "Velocidad del Auto", Default = 115, Min = 60, Max = 180, Rounding = 0, Callback = function(v) Config.VehicleSpeed = v end })

-- Pestaña Auto-Gasolina
Tabs.Fuel:AddSection("Auto-Gasolina (Drag Atrás-Izquierda, Fuera de Base)")
Tabs.Fuel:AddToggle("AutoRefuelToggle", { Title = "⛽ Recarga Automática en Gasolineras", Default = true, Callback = function(v) Config.AutoRefuelEnabled = v end })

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
        State.Emergency = false
        pcall(function() MasterToggle:SetValue(true) end)
    end
    Config.AutoFarmRoads = not Config.AutoFarmRoads
    pcall(function() AutoFarmToggle:SetValue(Config.AutoFarmRoads) end)
    DriveBtn.BackgroundColor3 = Config.AutoFarmRoads and Color3.fromRGB(30, 150, 65) or Color3.fromRGB(160, 30, 40)
    DriveBtn.Text = Config.AutoFarmRoads and "🚜\nON" or "🚜\nOFF"
    if not Config.AutoFarmRoads then applyBrake(0.7) end
end)

-- Vigilante de estado vivo + día/noche + gasolineras al pasar (fuera de base)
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

            if Config.PhaseFuel and Config.AutoRefuelEnabled and Config.AutoFarmRoads and root and hum and hum.SeatPart and not isInsideBase(root.Position) and not State.IsRefueling and not State.ReturningBase and not State.RoutineBusy and not State.InMilitary then
                for _, entry in ipairs(State.Pumps) do
                    if entry.prompt.Enabled and not isInsideBase(entry.pos) then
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
addLog("Spider V8.2 cargado en modo APAGADO (base bloqueada para gasolina: 145 studs)")
