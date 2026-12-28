-- ==============================================================================
-- SCRAP HIGHWAY CRUSHER V5.1: ZHUB ENGINE (ALCANCE CERCANO 8-12 STUDS -> BASE)
-- V7 FASES: primera pestana on/off+fases+estado vivo, Scrap Pile solo en pista,
-- parche anti-lag de nodos, anti-atasco pista 20s/20 studs. Sin quitar funciones.
-- ==============================================================================

local Fluent = loadstring(game:HttpGet("https://github.com/dawid-scripts/Fluent/releases/latest/download/main.lua"))()

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local CoreGui = game:GetService("CoreGui")
local Lighting = game:GetService("Lighting")
local HttpService = game:GetService("HttpService")
local lp = Players.LocalPlayer
getgenv().SpiderRutinaGen=(getgenv().SpiderRutinaGen or 0)+1
local MiGen=getgenv().SpiderRutinaGen
local function vivo() return getgenv().SpiderRutinaGen==MiGen end

local BaseCenter = Vector3.new(0, 0, 0)
-- Coordenada exacta de entrega registrada en la auditoría de ZHUB
local ZHUB_DELIVERY_POINT = Vector3.new(8.0, 2.6, 29.4)

local Config = {
    -- Rango de alcance directo del personaje (8-12 studs)
    MaxReachDistance = 12,       -- Por defecto 12 studs (solo lo que esté a tu alcance inmediato)
    ItemsPerPulse = 4,          -- Cantidad de objetos teletransportados por pulso

    -- Auto-Conducción por Pistas
    AutoFarmRoads = false,
    VehicleSpeed = 115,
    RoadMaxHalfWidth = 12,
    ScrapSearchRadius = 450,
    MaxMapRadius = 1550, -- faltaba: comparar contra nil rompia Auto-Pistas
    CrushOvershoot = 16,

    -- Teletransporte ZHUB Puro (CFrame instantáneo directo a base)
    AutoSendItems = true,
    PulseInterval = 0.12,

    -- Filtros de Objetos
    MoveScrapAndMetal = true,
    MoveFuelCans = true,
    MoveAllResources = true,

    -- Protección de Base
    GeneratorSafeRadius = 45,   -- Se sueltan al llegar para que la base los reciba

    -- Auto-Eat Integrado
    AutoEatEnabled = true,
    EatHealthThreshold = 60,
    EatHungerThreshold = 50,
    EatScanRadius = 24,
    EatCooldown = 0.9,

    -- Auto-Gasolina
    AutoRefuelEnabled = true,
    LowFuelThreshold = 25,
    FullFuelThreshold = 90,
    FuelCanScanRadius = 45
}

local RoadNodes = {}
local RoadScrapList = {}
local IgnoredScrapUntil = {}
local RecentlyTeleported = {}

local CachedGeneratorPos = nil
local CurrentScrapTarget = nil
local IsRecoveringToRoad = false

local RoadTransit = {
    Waypoints = {},
    Index = 1,
    CurrentDirection = Vector3.new(0, 0, 1)
}

-- V7: estado de la primera pestana (master + fases). Solo agrega, no quita nada.
local V7 = {
    Master = true,
    Fases = { Comer = true, Gasolina = true, Militar = true, Pistas = true },
    EnMilitar = false,          -- en militar NO se desvia a Scrap Pile (prohibido)
    EstadoTexto = "esperando...",
    OnMaster = nil,             -- lo registra la rutina cuando ya existe
    Log = nil,                  -- logR, registrado mas abajo
    -- anti-atasco pista: ancla + historial de puntos previos
    AnclaPos = nil, AnclaTick = 0, Historial = {}, UltimoHistorial = 0,
    RetroHasta = 0, RetroDestino = nil, CambiosRuta = 0,
    -- Scrap Pile en pista (cache barato, se refresca cada 3s)
    Piles = {}, PilesTick = 0, PileObjetivo = nil, PilesIgnorados = {},
}
local function v7log(m) if V7.Log then V7.Log(m) else print("[SpiderV7] " .. tostring(m)) end end

local AutoEatState = {
    IsEating = false,
    LastEatTick = 0,
    Status = "Monitoreando..."
}

local FuelState = {
    IsRefueling = false,
    CurrentFuel = 100,
    MaxFuel = 100,
    FuelPct = 100,
    Status = "Tanque OK"
}

local PickUpRemote = nil
task.spawn(function()
    local remFolder = ReplicatedStorage:WaitForChild("Remotes", 5)
    local intFolder = remFolder and remFolder:WaitForChild("Interaction", 5)
    if intFolder then
        PickUpRemote = intFolder:WaitForChild("PickUpItem", 5)
    end
end)

RunService.RenderStepped:Connect(function()
    pcall(function()
        UserInputService.MouseIconEnabled = true
    end)
end)

-- ==============================================================================
-- 1. OBTENCIÓN DE PERSONAJE Y VEHÍCULO
-- ==============================================================================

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
    local hungerPct = math.floor((hunger / maxHunger) * 100)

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
        return model, seat
    end
    return nil, nil
end

local function applyBrake(duration)
    duration = duration or 0.8
    task.spawn(function()
        local endTime = tick() + duration
        while tick() < endTime do
            local _, root, hum = getCharacterParts()
            if root and hum and hum.SeatPart then
                root.AssemblyLinearVelocity = Vector3.new(0, root.AssemblyLinearVelocity.Y, 0)
                root.AssemblyAngularVelocity = Vector3.zero
            end
            RunService.Heartbeat:Wait()
        end
    end)
end

-- ==============================================================================
-- 2. AUTO-COMER
-- ==============================================================================

local function isGoldenCarrot(item)
    if item:GetAttribute("Golden") == true or item:GetAttribute("Rarity") == "Golden" then
        return true
    end
    local mainPart = item:FindFirstChild("MainPart") or item:FindFirstChildWhichIsA("BasePart")
    if mainPart and (mainPart.Material == Enum.Material.Metal or mainPart.Color.R > 0.9) then
        return true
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
    if AutoEatState.IsEating or not PickUpRemote then return end
    if (tick() - AutoEatState.LastEatTick) < Config.EatCooldown then return end

    local char, _, hum = getCharacterParts()
    if not hum or hum.Health <= 0 then return end

    local targetFood = findBestGroundFood(onlyGolden)
    if not targetFood then return end

    AutoEatState.IsEating = true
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
        if foodTool.Parent ~= char then hum:EquipTool(foodTool); task.wait(0.05) end
        pcall(function() foodTool:Activate() end)
        local useRemote = foodTool:FindFirstChild("Use") or foodTool:FindFirstChild("Consume")
        if useRemote and useRemote:IsA("RemoteEvent") then pcall(function() useRemote:FireServer() end) end
        task.wait(0.20)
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
        end
    end
end)

-- ==============================================================================
-- 3. AUTO-GASOLINA
-- ==============================================================================

local function getTruckFuel(truck)
    if not truck then return 100, 100, 100 end
    local foundFuel, foundMax = nil, nil
    local config = truck:FindFirstChild("Configuration", true) or truck:FindFirstChild("Config", true)
    if config then
        for _, attr in ipairs({"Fuel", "Gas", "Gasoline", "Petrol"}) do
            local val = config:GetAttribute(attr)
            if val and type(val) == "number" then
                foundFuel = val
                foundMax = config:GetAttribute("Max" .. attr) or 100
                break
            end
        end
    end
    foundFuel = foundFuel or 100
    foundMax = foundMax or 100
    return foundFuel, foundMax, math.clamp(math.floor((foundFuel / foundMax) * 100), 0, 100)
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

local function refuelTruckFromNearbyCan()
    local truck, seat = getCurrentVehicle()
    if not truck or not seat then return false end

    local _, root = getCharacterParts()
    local myPos = root and root.Position or seat.Position
    local receptorPart, tankWorldPos = getTruckFuelReceptor(truck, seat)

    local bestCan, bestPart = nil, nil
    local shortest = Config.FuelCanScanRadius

    for _, folder in ipairs({workspace:FindFirstChild("DroppedItems"), workspace:FindFirstChild("Structures"), workspace}) do
        if folder then
            for _, item in ipairs(folder:GetChildren()) do
                if (item:IsA("Model") or item:IsA("BasePart")) and item ~= truck and item ~= lp.Character then
                    local n = item.Name:lower()
                    if n == "fuel" or n == "refined fuel" or n:find("fuel") or n:find("gas") then
                        local p = item:IsA("BasePart") and item or (item.PrimaryPart or item:FindFirstChildWhichIsA("BasePart"))
                        if p then
                            local d = (p.Position - myPos).Magnitude
                            if d < shortest then
                                shortest = d
                                bestCan = item
                                bestPart = p
                            end
                        end
                    end
                end
            end
        end
        if bestCan then break end
    end

    if bestCan and bestPart then
        local targetCF = CFrame.new(tankWorldPos)
        if bestCan:IsA("Model") then
            for _, p in ipairs(bestCan:GetDescendants()) do if p:IsA("BasePart") then p.Anchored = false end end
            bestCan:PivotTo(targetCF)
        else
            bestPart.Anchored = false
            bestPart.CFrame = targetCF
        end
        if firetouchinterest and receptorPart then
            pcall(function()
                firetouchinterest(bestPart, receptorPart, 0)
                firetouchinterest(bestPart, receptorPart, 1)
            end)
        end
        return true
    end
    return false
end

-- ==============================================================================
-- 4. DISCRIMINADOR DE RECURSOS (ESTRICTO CON DRAGDETECTOR VIVO)
-- ==============================================================================

local function isMovableResource(entity)
    if not entity or not entity.Parent then return false end
    local n = entity.Name:lower()
    local itemType = tostring(entity:GetAttribute("ItemType") or ""):lower()

    if itemType == "food" or n:find("carrot") then return false end

    -- Para que no se vuelva fantasma, DEBE tener su ItemDrag activo
    local dragDetector = entity:FindFirstChild("ItemDrag", true) or entity:FindFirstChildWhichIsA("DragDetector", true)
    if not dragDetector then
        return false
    end

    local isFuel = (n == "fuel" or n == "refined fuel" or n:find("fuel") or n:find("gas")) and not n:find("mask")
    local isMetalOrScrap = n:find("scrap") or n:find("refined metal") or n:find("metal") or n:find("chatarra") or n:find("barrel") or n:find("sheet")
    local isResource = (itemType == "resource")

    if Config.MoveFuelCans and isFuel then return true end
    if Config.MoveScrapAndMetal and isMetalOrScrap then return true end
    if Config.MoveAllResources and isResource then return true end

    return false
end

-- ==============================================================================
-- 5. MOTOR DE TELETRANSPORTE NATIVO ZHUB (SOLO COSAS A TU ALCANCE 8-12 STUDS)
-- ==============================================================================

local function pulseItemDirectlyToZHUBBase(targetEntity, mainPart)
    if not targetEntity or not targetEntity.Parent or not mainPart or not mainPart.Parent then return end

    -- 1. Desanclar partes para permitir actualización física
    if targetEntity:IsA("Model") then
        for _, p in ipairs(targetEntity:GetDescendants()) do
            if p:IsA("BasePart") then p.Anchored = false end
        end
    elseif targetEntity:IsA("BasePart") then
        targetEntity.Anchored = false
    end

    -- 2. Dispersión ligera en el punto de entrega de ZHUB
    local spreadX = (math.random() - 0.5) * 4.0
    local spreadZ = (math.random() - 0.5) * 4.0
    local targetDest = ZHUB_DELIVERY_POINT + Vector3.new(spreadX, 0, spreadZ)

    -- 3. CFrame directo al punto de la base (sin tocar tus pies ni usar animaciones)
    local targetCF = CFrame.new(targetDest)

    if targetEntity:IsA("Model") then
        targetEntity:PivotTo(targetCF)
    else
        mainPart.CFrame = targetCF
    end

    -- 4. Velocidad estrictamente CERO para mantener la integridad en el servidor
    mainPart.AssemblyLinearVelocity = Vector3.zero
    mainPart.AssemblyAngularVelocity = Vector3.zero
end

-- Bucle de envío continuo (Filtrado estricto a tu alcance de 8-12 studs)
task.spawn(function()
    while true do
        task.wait(Config.PulseInterval)
        if Config.AutoSendItems then
            local _, root = getCharacterParts()
            local droppedFolder = workspace:FindFirstChild("DroppedItems")
            if droppedFolder and root then
                local myPos = root.Position
                local candidates = {}

                for _, item in ipairs(droppedFolder:GetChildren()) do
                    if not (RecentlyTeleported[item] and tick() < RecentlyTeleported[item]) then
                        if isMovableResource(item) then
                            local mainPart = item:IsA("BasePart") and item or (item.PrimaryPart or item:FindFirstChildWhichIsA("BasePart"))
                            if mainPart then
                                local iPos = mainPart.Position
                                local distToMe = (iPos - myPos).Magnitude
                                local distToDelivery = (Vector3.new(iPos.X, 0, iPos.Z) - Vector3.new(ZHUB_DELIVERY_POINT.X, 0, ZHUB_DELIVERY_POINT.Z)).Magnitude

                                -- FILTRO EXACTO: Solo objetos a tu alcance inmediato (<= MaxReachDistance studs)
                                -- y que no estén ya entregados en la base
                                if distToDelivery > Config.GeneratorSafeRadius and distToMe <= Config.MaxReachDistance then
                                    table.insert(candidates, {
                                        Entity = item,
                                        Part = mainPart,
                                        Dist = distToMe
                                    })
                                end
                            end
                        end
                    end
                end

                -- Priorizar los más cercanos a ti primero
                table.sort(candidates, function(a, b) return a.Dist < b.Dist end)

                local countToProcess = math.min(#candidates, Config.ItemsPerPulse)
                for i = 1, countToProcess do
                    local c = candidates[i]
                    RecentlyTeleported[c.Entity] = tick() + 0.15
                    task.spawn(function()
                        pulseItemDirectlyToZHUBBase(c.Entity, c.Part)
                    end)
                end
            end
        end
    end
end)

-- ==============================================================================
-- 6. MAPEO DE PISTAS Y CONDUCCIÓN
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
    local distFromCenter = (Vector3.new(pos.X, 0, pos.Z) - Vector3.new(BaseCenter.X, 0, BaseCenter.Z)).Magnitude
    if distFromCenter > 1550 or distFromCenter < 92 then return end

    for _, node in ipairs(RoadNodes) do
        if (Vector3.new(node.Pos.X, 0, node.Pos.Z) - Vector3.new(pos.X, 0, pos.Z)).Magnitude < 20 then return end
    end

    table.insert(RoadNodes, {
        Pos = Vector3.new(pos.X, 0.6, pos.Z),
        Size = size,
        Instance = obj,
        LastVisited = 0
    })
end

task.spawn(function()
    local mapFolder = workspace:FindFirstChild("Map") or workspace:FindFirstChild("Tiles") or workspace
    for _, desc in ipairs(mapFolder:GetDescendants()) do
        if isRoadObject(desc) then registerRoadPiece(desc) end
    end
end)

local function getRoadInfoAtPosition(pos, respectMaxRadius)
    local bestNode = nil
    local minEdgeDist = math.huge
    local closestSurfacePoint = pos

    for _, node in ipairs(RoadNodes) do
        -- Anti-lag: distancia a base cacheada en el nodo, sin crear Vector3 por nodo
        local distBase = node.DistBase
        if not distBase then
            local bx, bz = node.Pos.X - BaseCenter.X, node.Pos.Z - BaseCenter.Z
            distBase = math.sqrt(bx * bx + bz * bz)
            node.DistBase = distBase
        end
        if not respectMaxRadius or distBase <= Config.MaxMapRadius then
            local dx = math.abs(pos.X - node.Pos.X)
            local dz = math.abs(pos.Z - node.Pos.Z)
            -- Anti-lag: si ya esta mas lejos que el mejor, no calcular raiz
            if dx - math.max((node.Size.X * 0.48), 13) >= minEdgeDist or dz - math.max((node.Size.Z * 0.48), 13) >= minEdgeDist then
                -- no puede mejorar el minimo actual
            else
            local halfX = math.max((node.Size.X * 0.48), 13)
            local halfZ = math.max((node.Size.Z * 0.48), 13)
            local overX = math.max(0, dx - halfX)
            local overZ = math.max(0, dz - halfZ)
            local edgeDist = math.sqrt(overX * overX + overZ * overZ)

            if edgeDist < minEdgeDist then
                minEdgeDist = edgeDist
                bestNode = node
                local clampedX = math.clamp(pos.X - node.Pos.X, -halfX + 4, halfX - 4)
                local clampedZ = math.clamp(pos.Z - node.Pos.Z, -halfZ + 4, halfZ - 4)
                closestSurfacePoint = Vector3.new(node.Pos.X + clampedX, node.Pos.Y, node.Pos.Z + clampedZ)
                end
            end
        end
    end
    return bestNode, minEdgeDist, closestSurfacePoint
end

local function isStraightLineOnRoad(p1, p2)
    local dist = (Vector3.new(p2.X - p1.X, 0, p2.Z - p1.Z)).Magnitude
    if dist <= 6 then return true end
    local steps = math.clamp(math.ceil(dist / 12), 2, 10)
    for i = 1, steps do
        local _, edgeDist = getRoadInfoAtPosition(p1:Lerp(p2, i / steps), false)
        if edgeDist > 3.5 then return false end
    end
    return true
end

local function buildForwardRoadChain(startPos, currentDir, returnToBase)
    local chain = {}
    local curPos = startPos
    local curDir = currentDir
    local used = {}

    for step = 1, 5 do
        local bestNode = nil
        local bestScore = math.huge
        local now = tick()
        local curDistToBase = (Vector3.new(curPos.X, 0, curPos.Z) - Vector3.new(BaseCenter.X, 0, BaseCenter.Z)).Magnitude

        for _, node in ipairs(RoadNodes) do
            local distBase = (Vector3.new(node.Pos.X, 0, node.Pos.Z) - Vector3.new(BaseCenter.X, 0, BaseCenter.Z)).Magnitude
            if not used[node] and distBase <= Config.MaxMapRadius then
                local diff = Vector3.new(node.Pos.X - curPos.X, 0, node.Pos.Z - curPos.Z)
                local dist = diff.Magnitude

                if dist >= 20 and dist <= 135 and isStraightLineOnRoad(curPos, node.Pos) then
                    local score
                    if returnToBase then
                        score = distBase + (dist * 0.3)
                        if distBase > curDistToBase then score = score + 250 end
                    else
                        local dirToNode = diff.Unit
                        local dot = dirToNode:Dot(curDir)
                        local unvisitedBonus = math.min((now - node.LastVisited) * 1.5, 95)
                        local backwardPenalty = (dot < -0.25) and 350 or ((dot < 0.15) and 90 or 0)
                        score = dist + backwardPenalty - (dot * 45) - unvisitedBonus
                    end

                    if score < bestScore then
                        bestScore = score
                        bestNode = node
                    end
                end
            end
        end

        if bestNode then
            used[bestNode] = true
            table.insert(chain, bestNode)
            local stepVec = Vector3.new(bestNode.Pos.X - curPos.X, 0, bestNode.Pos.Z - curPos.Z)
            if stepVec.Magnitude > 0.1 then curDir = stepVec.Unit end
            curPos = bestNode.Pos
        else
            break
        end
    end

    return chain
end

RunService.Heartbeat:Connect(function()
    if not Config.AutoFarmRoads or not V7.Master then return end

    local _, root, hum = getCharacterParts()
    if not root or not hum or hum.Health <= 0 then return end
    if not hum.SeatPart or not hum.SeatPart:IsA("VehicleSeat") then return end

    local myPos = root.Position

    -- V7 ANTI-ATASCO PISTA: si en 20s no avanzo neto mas de 20 studs
    -- (incluye ir y venir en el mismo sitio de 20-30 studs), retrocedo por
    -- los puntos previos y cambio de ruta. Nunca quedarse en un sitio.
    -- Historial de 20s: si todo ese tiempo cabe en una caja de ~36x36 studs,
    -- no hubo avance neto (atascado o yendo y viniendo en el mismo sitio).
    if tick() - V7.UltimoHistorial >= 1 then
        V7.UltimoHistorial = tick()
        table.insert(V7.Historial, { Pos = myPos, T = tick() })
        while #V7.Historial > 0 and tick() - V7.Historial[1].T > 21 do table.remove(V7.Historial, 1) end
    end
    local atascadoPista = false
    if #V7.Historial >= 19 and tick() - V7.Historial[1].T >= 19 and tick() >= V7.RetroHasta then
        local minX, maxX, minZ, maxZ = math.huge, -math.huge, math.huge, -math.huge
        for _, h in ipairs(V7.Historial) do
            minX = math.min(minX, h.Pos.X) maxX = math.max(maxX, h.Pos.X)
            minZ = math.min(minZ, h.Pos.Z) maxZ = math.max(maxZ, h.Pos.Z)
        end
        atascadoPista = (maxX - minX <= 36) and (maxZ - minZ <= 36)
    end
    if atascadoPista then
        V7.CambiosRuta = V7.CambiosRuta + 1
        -- punto previo mas lejano del historial (retroceder por donde vine)
        local destinoRetro = (V7.Historial[1] and V7.Historial[1].Pos) or (myPos - RoadTransit.CurrentDirection * 50)
        for _, h in ipairs(V7.Historial) do
            if (Vector3.new(h.Pos.X - myPos.X, 0, h.Pos.Z - myPos.Z)).Magnitude >= 35 then destinoRetro = h.Pos break end
        end
        V7.RetroDestino = destinoRetro
        V7.RetroHasta = tick() + 4
        V7.EstadoTexto = "atascado en pista: retrocediendo y cambiando ruta"
        v7log("🛠️ Anti-atasco pista: 20s sin avanzar neto 20 studs. Retrocedo a " .. tostring(destinoRetro) .. " y cambio ruta (#" .. V7.CambiosRuta .. ")")
        V7.AnclaPos, V7.AnclaTick = myPos, tick()
        table.clear(V7.Historial)
    end
    if tick() < V7.RetroHasta and V7.RetroDestino then
        local diffR = Vector3.new(V7.RetroDestino.X - myPos.X, 0, V7.RetroDestino.Z - myPos.Z)
        if diffR.Magnitude <= 6 then
            V7.RetroHasta = 0
        else
            local mDirR = diffR.Unit
            RoadTransit.CurrentDirection = mDirR
            root.AssemblyLinearVelocity = Vector3.new(mDirR.X * Config.VehicleSpeed, root.AssemblyLinearVelocity.Y, mDirR.Z * Config.VehicleSpeed)
            return
        end
        -- al terminar de retroceder: ruta nueva hacia otro lado (giro 90 grados)
        local d = RoadTransit.CurrentDirection
        RoadTransit.CurrentDirection = Vector3.new(-d.Z, 0, d.X)
        RoadTransit.Waypoints = buildForwardRoadChain(myPos, RoadTransit.CurrentDirection, FuelState.IsRefueling)
        RoadTransit.Index = 1
        V7.AnclaPos, V7.AnclaTick = myPos, tick()
        v7log("🛠️ Retroceso listo: ruta nueva, nodos=" .. #RoadTransit.Waypoints)
    end

    local currentRoad, edgeDist, closestRoadSurfacePos = getRoadInfoAtPosition(myPos, true)

    if not currentRoad or edgeDist > 2.2 then
        IsRecoveringToRoad = true
        RoadTransit.Waypoints = {}
        if currentRoad then
            local toAsphalt = Vector3.new(closestRoadSurfacePos.X - myPos.X, 0, closestRoadSurfacePos.Z - myPos.Z)
            if toAsphalt.Magnitude > 1.0 then
                local mDir = toAsphalt.Unit
                RoadTransit.CurrentDirection = mDir
                root.AssemblyLinearVelocity = Vector3.new(mDir.X * Config.VehicleSpeed, root.AssemblyLinearVelocity.Y, mDir.Z * Config.VehicleSpeed)
            end
        end
        return
    end

    IsRecoveringToRoad = false
    currentRoad.LastVisited = tick()

    -- V7 SCRAP PILE SOLO EN PISTA: si hay un Scrap Pile DENTRO de la pista,
    -- me desvio un poco, paso por encima sin parar y sigo. Fuera de la pista
    -- no se toca, y en fase militar esta prohibido (ahi mandan las bolitas).
    if V7.Fases.Pistas and not V7.EnMilitar then
        if tick() - V7.PilesTick >= 3 then
            V7.PilesTick = tick()
            table.clear(V7.Piles)
            local structures = workspace:FindFirstChild("Structures")
            if structures then
                for _, obj in ipairs(structures:GetChildren()) do
                    if obj.Name == "Scrap Pile" and obj:GetAttribute("Dead") ~= true then
                        local pp = obj:IsA("Model") and obj:GetPivot().Position or (obj:IsA("BasePart") and obj.Position or nil)
                        if pp and (Vector3.new(pp.X - myPos.X, 0, pp.Z - myPos.Z)).Magnitude <= 160 then
                            table.insert(V7.Piles, { Inst = obj, Pos = pp })
                        end
                    end
                end
            end
        end
        local objetivo = V7.PileObjetivo
        if objetivo and (not objetivo.Inst.Parent or objetivo.Inst:GetAttribute("Dead") == true) then
            objetivo = nil V7.PileObjetivo = nil
        end
        if not objetivo then
            local mejorDist = 70
            for _, pile in ipairs(V7.Piles) do
                local ignorado = V7.PilesIgnorados[pile.Inst]
                if not ignorado or tick() > ignorado then
                    local diffP = Vector3.new(pile.Pos.X - myPos.X, 0, pile.Pos.Z - myPos.Z)
                    local distP = diffP.Magnitude
                    if distP > 7 and distP < mejorDist and diffP.Unit:Dot(RoadTransit.CurrentDirection) > 0.25 then
                        local _, pileEdge = getRoadInfoAtPosition(pile.Pos, true)
                        if pileEdge <= 2.2 then -- dentro de la pista; fuera no
                            mejorDist = distP
                            objetivo = pile
                        end
                    end
                end
            end
            V7.PileObjetivo = objetivo
            if objetivo then v7log("⛏️ Scrap Pile en pista a " .. math.floor(mejorDist) .. " studs: desvio leve sin parar") end
        end
        if objetivo then
            local diffP = Vector3.new(objetivo.Pos.X - myPos.X, 0, objetivo.Pos.Z - myPos.Z)
            if diffP.Magnitude <= 7 then
                V7.PilesIgnorados[objetivo.Inst] = tick() + 25
                V7.PileObjetivo = nil
                RoadTransit.Waypoints = {} -- retomar la cadena de pista
            else
                -- pasar por encima y seguir: apunto un poco mas alla del monton
                local destinoP = objetivo.Pos + diffP.Unit * 10
                local diffD = Vector3.new(destinoP.X - myPos.X, 0, destinoP.Z - myPos.Z)
                local mDirP = diffD.Unit
                RoadTransit.CurrentDirection = mDirP
                V7.EstadoTexto = "desviandome a Scrap Pile en pista (sin parar)"
                root.AssemblyLinearVelocity = Vector3.new(mDirP.X * Config.VehicleSpeed, root.AssemblyLinearVelocity.Y, mDirP.Z * Config.VehicleSpeed)
                return
            end
        end
    end

    local wpNode = RoadTransit.Waypoints[RoadTransit.Index]
    if not wpNode or not isStraightLineOnRoad(myPos, wpNode.Pos) then
        RoadTransit.Waypoints = buildForwardRoadChain(myPos, RoadTransit.CurrentDirection, FuelState.IsRefueling)
        RoadTransit.Index = 1
        wpNode = RoadTransit.Waypoints[1]
    end

    if wpNode then
        local diff = wpNode.Pos - myPos
        local horiz = Vector3.new(diff.X, 0, diff.Z)
        if horiz.Magnitude <= 18.0 then
            wpNode.LastVisited = tick()
            RoadTransit.Index = RoadTransit.Index + 1
            if RoadTransit.Index > #RoadTransit.Waypoints then
                RoadTransit.Waypoints = buildForwardRoadChain(myPos, RoadTransit.CurrentDirection, FuelState.IsRefueling)
                RoadTransit.Index = 1
            end
        else
            local mDir = horiz.Unit
            RoadTransit.CurrentDirection = mDir
            root.AssemblyLinearVelocity = Vector3.new(mDir.X * Config.VehicleSpeed, root.AssemblyLinearVelocity.Y, mDir.Z * Config.VehicleSpeed)
        end
    end
end)

-- ==============================================================================
-- 7. INTERFAZ FLUENT
-- ==============================================================================

local Window = Fluent:CreateWindow({
    Title = "SCRAP CRUSHER V7 FASES | ZHUB ENGINE",
    SubTitle = "Teletransporte CFrame Directo (Alcance 8-12m)",
    TabWidth = 155,
    Size = UDim2.fromOffset(610, 520),
    Acrylic = false,
    Theme = "Darker",
    MinimizeKey = Enum.KeyCode.RightControl
})

local Tabs = {
    Principal = Window:AddTab({ Title = "Principal", Icon = "home" }),
    Transport = Window:AddTab({ Title = "Teletransporte", Icon = "zap" }),
    RoadFarm  = Window:AddTab({ Title = "Auto-Pistas", Icon = "truck" }),
    AutoEat   = Window:AddTab({ Title = "Auto-Comer", Icon = "utensils" }),
    Fuel      = Window:AddTab({ Title = "Auto-Gasolina", Icon = "fuel" })
}

-- PRIMERA PESTANA V7: estado vivo arriba + master on/off + fases
local EstadoVivo = Tabs.Principal:AddParagraph({
    Title = "📍 ESTADO EN VIVO",
    Content = "esperando..."
})
Tabs.Principal:AddToggle("MasterToggleV7", {
    Title = "🔥 SPIDER ENCENDIDO / APAGADO",
    Description = "Apagado detiene rutina y pistas. Encendido reactiva la rutina.",
    Default = true,
    Callback = function(v)
        V7.Master = v
        if V7.OnMaster then V7.OnMaster(v) end
    end
})
Tabs.Principal:AddSection("Fases de la rutina")
Tabs.Principal:AddToggle("FaseComerV7", {
    Title = "🌅 Fase comer (amanecer, zanahorias)",
    Default = true,
    Callback = function(v) V7.Fases.Comer = v v7log("Fase comer: " .. tostring(v)) end
})
Tabs.Principal:AddToggle("FaseGasolinaV7", {
    Title = "⛽ Fase gasolina (llenar si bajo / al pasar)",
    Default = true,
    Callback = function(v) V7.Fases.Gasolina = v v7log("Fase gasolina: " .. tostring(v)) end
})
Tabs.Principal:AddToggle("FaseMilitarV7", {
    Title = "🎯 Fase militar (ruta de bolitas)",
    Default = true,
    Callback = function(v) V7.Fases.Militar = v v7log("Fase militar: " .. tostring(v)) end
})
Tabs.Principal:AddToggle("FasePistasV7", {
    Title = "🚜 Fase campo/pistas (destrozo + Scrap Pile en pista)",
    Default = true,
    Callback = function(v) V7.Fases.Pistas = v v7log("Fase pistas: " .. tostring(v)) end
})

-- PESTAÑA TRANSPORTE
Tabs.Transport:AddSection("Teletransporte ZHUB (Solo a tu Alcance)")

Tabs.Transport:AddToggle("AutoSendToggle", {
    Title = "⚡ Activar Teletransporte ZHUB a Base",
    Description = "Teletransporta chatarra y galones a tu alcance directo a la base",
    Default = true,
    Callback = function(v) Config.AutoSendItems = v end
})

Tabs.Transport:AddSlider("ReachRadiusSlider", {
    Title = "Distancia de Alcance (Studs)",
    Description = "Solo teletransporta objetos dentro de este rango a tu alrededor (8-12 studs)",
    Default = 12,
    Min = 6,
    Max = 20,
    Rounding = 0,
    Callback = function(v) Config.MaxReachDistance = v end
})

Tabs.Transport:AddSlider("ItemsPerPulseSlider", {
    Title = "Objetos por Pulso",
    Default = 4,
    Min = 1,
    Max = 10,
    Rounding = 0,
    Callback = function(v) Config.ItemsPerPulse = v end
})

Tabs.Transport:AddSlider("SafeRadiusSlider", {
    Title = "Radio Seguro en Base (Studs)",
    Description = "Distancia en la base donde se dejan libres para que se procesen",
    Default = 45,
    Min = 20,
    Max = 100,
    Rounding = 0,
    Callback = function(v) Config.GeneratorSafeRadius = v end
})

Tabs.Transport:AddSection("Filtro de Recursos")

Tabs.Transport:AddToggle("MoveScrapToggle", {
    Title = "🔩 Mover Chatarra / Scrap / Metal",
    Default = true,
    Callback = function(v) Config.MoveScrapAndMetal = v end
})

Tabs.Transport:AddToggle("MoveFuelToggle", {
    Title = "⛽ Mover Galones de Gasolina",
    Default = true,
    Callback = function(v) Config.MoveFuelCans = v end
})

-- PESTAÑA AUTO-PISTAS
Tabs.RoadFarm:AddSection("Conducción Automática")

local AutoFarmToggle = Tabs.RoadFarm:AddToggle("AutoFarmToggle", {
    Title = "🚜 Activar Auto-Atropello en Pistas",
    Default = false,
    Callback = function(v)
        Config.AutoFarmRoads = v
        if not v then applyBrake(0.8) end
    end
})

Tabs.RoadFarm:AddSlider("CarSpeedSlider", {
    Title = "Velocidad del Auto",
    Default = 115,
    Min = 60,
    Max = 180,
    Rounding = 0,
    Callback = function(v) Config.VehicleSpeed = v end
})

-- PESTAÑA AUTO-EAT
Tabs.AutoEat:AddSection("Auto-Comer")

Tabs.AutoEat:AddToggle("AutoEatToggle", {
    Title = "🥕 Activar Auto-Comer en Suelo",
    Default = true,
    Callback = function(v) Config.AutoEatEnabled = v end
})

-- PESTAÑA AUTO-GASOLINA
Tabs.Fuel:AddSection("Auto-Gasolina")

Tabs.Fuel:AddToggle("AutoRefuelToggle", {
    Title = "⛽ Recarga Automática en Tanque",
    Default = true,
    Callback = function(v) Config.AutoRefuelEnabled = v end
})

Tabs.Fuel:AddButton({
    Title = "⛽ Acoplar Galón Cercano Ahora",
    Callback = function()
        local ok = refuelTruckFromNearbyCan()
        Fluent:Notify({ Title = "Gasolina", Content = ok and "Galón acoplado al tanque." or "Sin galones cerca.", Duration = 2 })
    end
})

-- ==============================================================================
-- 8. BOTONES FLOTANTES
-- ==============================================================================

local GuiParent = gethui and gethui() or (CoreGui:FindFirstChild("RobloxGui") or lp:WaitForChild("PlayerGui"))
local FloatGui = Instance.new("ScreenGui")
FloatGui.Name = "ScrapZhubMasterFloatGuiV51"
FloatGui.ResetOnSpawn = false
FloatGui.Parent = GuiParent

local MenuBtn = Instance.new("ImageButton")
MenuBtn.Size = UDim2.new(0, 48, 0, 48)
MenuBtn.Position = UDim2.new(0.04, 0, 0.72, 0)
MenuBtn.BackgroundColor3 = Color3.fromRGB(30, 35, 48)
MenuBtn.Image = "rbxassetid://10723415903"
MenuBtn.Active = true
MenuBtn.Draggable = true
MenuBtn.Parent = FloatGui

local MenuCorner = Instance.new("UICorner")
MenuCorner.CornerRadius = UDim.new(1, 0)
MenuCorner.Parent = MenuBtn

local isMenuVisible = true
MenuBtn.MouseButton1Click:Connect(function()
    isMenuVisible = not isMenuVisible
    Window.Root.Visible = isMenuVisible
end)

local DriveBtn = Instance.new("TextButton")
DriveBtn.Size = UDim2.new(0, 48, 0, 48)
DriveBtn.Position = UDim2.new(0.04, 0, 0.45, 0)
DriveBtn.BackgroundColor3 = Color3.fromRGB(160, 30, 40)
DriveBtn.Text = "🚜\nOFF"
DriveBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
DriveBtn.TextSize = 11
DriveBtn.Font = Enum.Font.GothamBold
DriveBtn.Active = true
DriveBtn.Draggable = true
DriveBtn.Parent = FloatGui

local DriveCorner = Instance.new("UICorner")
DriveCorner.CornerRadius = UDim.new(1, 0)
DriveCorner.Parent = DriveBtn

DriveBtn.MouseButton1Click:Connect(function()
    Config.AutoFarmRoads = not Config.AutoFarmRoads
    pcall(function() AutoFarmToggle:SetValue(Config.AutoFarmRoads) end)
    if Config.AutoFarmRoads then
        DriveBtn.BackgroundColor3 = Color3.fromRGB(30, 150, 65)
        DriveBtn.Text = "🚜\nON"
    else
        DriveBtn.BackgroundColor3 = Color3.fromRGB(160, 30, 40)
        DriveBtn.Text = "🚜\nOFF"
        applyBrake(0.8)
    end
end)

Window:SelectTab(1)

-- =============================================================================
-- RUTINA V6 (agregado sin quitar funciones): amanecer comer -> gasolina si bajo
-- -> bolitas militar -> pistas; noche volver base; desatasco Triple Pivot y
-- rescate/reparacion copiados de defensanocturna.lua (codigo principal).
-- Todo con cache: gasolineras/pistas/etiquetas HUD se escanean una vez.
-- =============================================================================
lineasGas = lineasGas or {}
local lineasRutina = {}
local function logR(m)
    local linea = os.date("%H:%M:%S") .. " " .. tostring(m)
    table.insert(lineasRutina, linea)
    if #lineasRutina > 400 then table.remove(lineasRutina, 1) end
    print("[SpiderRutina] " .. tostring(m))
end
local Rutina = {
    Activa = false, Ocupada = false, Emergencia = false, VolviendoBase = false,
    UltimoCoche = nil, UltimoAsiento = nil, Fase = "esperando amanecer",
    TanqueBajoPct = 50, SegundosAntesNoche = 30,
}
local CachePumps = {}
local function registrarGasolineras(soloNuevas)
    local tiles = workspace.Map and workspace.Map:FindFirstChild("Tiles")
    if not tiles then logR("Sin workspace.Map.Tiles, no registro gasolineras") return 0 end
    local nuevas = 0
    for _, tile in ipairs(tiles:GetChildren()) do
        if tile.Name == "Gas Station" or tile:GetAttribute("TileType") == "Gas Station" then
            for _, d in ipairs(tile:GetDescendants()) do
                if d:IsA("ProximityPrompt") and d.ObjectText == "Gas Pump" then
                    local parte = d.Parent:IsA("BasePart") and d.Parent or d.Parent:FindFirstChildWhichIsA("BasePart", true)
                    if parte then
                        local ya = false
                        for _, e in ipairs(CachePumps) do if (e.pos - parte.Position).Magnitude < 1 then ya = true break end end
                        if not ya then
                            table.insert(CachePumps, {prompt = d, pos = parte.Position})
                            nuevas = nuevas + 1
                            logR("Gasolinera registrada en " .. tostring(parte.Position))
                        end
                    end
                end
            end
        end
    end
    if not soloNuevas or nuevas > 0 then logR("Gasolineras en cache: " .. #CachePumps) end
    return nuevas
end
registrarGasolineras(false)

local function flat(a, b) return (Vector3.new(a.X,0,a.Z) - Vector3.new(b.X,0,b.Z)).Magnitude end
local function contarZombies(pos, radio)
    local n = 0
    local folder = workspace:FindFirstChild("Characters") or workspace
    for _, ent in ipairs(folder:GetChildren()) do
        if ent:IsA("Model") and ent ~= lp.Character and not Players:GetPlayerFromCharacter(ent) then
            local e = ent:FindFirstChild("HumanoidRootPart") or ent.PrimaryPart
            local h = ent:FindFirstChildOfClass("Humanoid")
            if e and (not h or h.Health > 0) and flat(e.Position, pos) <= radio then n = n + 1 end
        end
    end
    return n
end

-- Tiempo dia/noche copiado de defensanocturna: atributo Night, si no ClockTime.
local EtiquetasHUD = nil
local function esDeNoche()
    local n = workspace:GetAttribute("Night")
    if n == nil then n = (Lighting.ClockTime >= 18.0 or Lighting.ClockTime <= 6.0) end
    return n == true
end
local function segundosParaNoche()
    -- Etiquetas del HUD cacheadas (escanear PlayerGui seguido daria lag)
    if not EtiquetasHUD then
        EtiquetasHUD = {}
        local pg = lp:FindFirstChild("PlayerGui")
        if pg then for _, l in ipairs(pg:GetDescendants()) do if l:IsA("TextLabel") then table.insert(EtiquetasHUD, l) end end end
    end
    local mejor = nil
    for _, lbl in ipairs(EtiquetasHUD) do
        if lbl.Parent and lbl.Visible then
            local txt = lbl.Text:lower()
            local m, s = txt:match("(%d+):(%d+)")
            if m and s and not txt:find("revivir") and not txt:find("espera") and not txt:find("survived") then
                local secs = tonumber(m) * 60 + tonumber(s)
                if secs > 0 and (not mejor or secs < mejor) then mejor = secs end
            end
        end
    end
    return mejor
end

-- Salud del coche (copiado de defensanocturna getTruckHealth, resumido)
local function saludCoche(truck)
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
    if type(h) == "number" then return h / math.max(truck:GetAttribute("MaxHealth") or 2500, 1) end
    return 1
end

-- Desatasco coche: Triple Pivot copiado de defensanocturna executeTriplePivot
local function triplePivot(car, seat)
    if not car or not seat then return end
    logR("Desatasco Triple Pivot")
    local function cero()
        for _, p in ipairs(car:GetDescendants()) do
            if p:IsA("BasePart") then p.AssemblyLinearVelocity = Vector3.zero p.AssemblyAngularVelocity = Vector3.zero end
        end
    end
    local cf = car:GetPivot()
    local look = Vector3.new(cf.LookVector.X, 0, cf.LookVector.Z)
    if look.Magnitude < 0.1 then look = Vector3.new(0,0,1) else look = look.Unit end
    local p1 = cf.Position + Vector3.new(0,4,0) - look * 4
    car:PivotTo(CFrame.lookAt(p1, p1 + look)); cero(); task.wait(0.1)
    local p2 = car:GetPivot().Position + Vector3.new(0,4.5,0)
    car:PivotTo(CFrame.lookAt(p2, p2 + look)); cero(); task.wait(0.1)
    local p3 = car:GetPivot().Position + Vector3.new(0,5,0)
    car:PivotTo(CFrame.lookAt(p3, p3 + look)); cero()
end
local function llantasIntactas(car, seat)
    for _, part in ipairs(car:GetDescendants()) do
        if part:IsA("BasePart") then
            local n = part.Name:lower()
            if (n:find("wheel") or n:find("tire") or n:find("rueda") or n:find("llanta")) and (part.Position - seat.Position).Magnitude > 30 then
                return false
            end
        end
    end
    return true
end

-- Caminar a pie con escapes y evasión de zombies (repulsión de defensanocturna),
-- sin tocar WalkSpeed/salto. Con fecha limite para no quedarse pegado.
local function caminarA(destino, limiteSeg)
    local _, root, hum = getCharacterParts()
    if not root or not hum then return false end
    local fin = tick() + (limiteSeg or 60)
    local Pathfinding = game:GetService("PathfindingService")
    local nivel = 0
    while flat(root.Position, destino) > 5 and tick() < fin and not Rutina.Emergencia and vivo() do
        local path = Pathfinding:CreatePath({AgentRadius=2, AgentHeight=5, AgentCanJump=true, WaypointSpacing=4})
        local ok = pcall(function() path:ComputeAsync(root.Position, destino) end)
        local puntos = (ok and path.Status == Enum.PathStatus.Success) and path:GetWaypoints() or {{Position = destino}}
        local trabado = false
        for _, wp in ipairs(puntos) do
            if tick() >= fin or Rutina.Emergencia then break end
            if wp.Position.Y - root.Position.Y > 3.5 then
                local meta = wp.Position + Vector3.new(0,3,0)
                local desde = root.Position
                for paso = 1, 20 do root.CFrame = CFrame.new(desde:Lerp(meta, paso/20)) task.wait(0.05) end
            end
            hum:MoveTo(wp.Position)
            local ultima, avance, t = 999, tick(), tick()
            while flat(root.Position, wp.Position) > 3 and tick() - t < 8 and tick() < fin and not Rutina.Emergencia do
                local dist = flat(root.Position, wp.Position)
                if dist < ultima - 1 then ultima = dist avance = tick() end
                if tick() - avance > 1.2 then
                    nivel = nivel + 1
                    local dir = destino - root.Position; dir = Vector3.new(dir.X,0,dir.Z)
                    dir = dir.Magnitude > 0.1 and dir.Unit or Vector3.new(0,0,1)
                    local lado = Vector3.new(-dir.Z, 0, dir.X)
                    logR("Trabado a pie, escape " .. nivel)
                    if nivel == 1 then
                        hum.Jump = true task.wait(0.35) hum.Jump = true
                        hum:MoveTo(root.Position + lado * 10) task.wait(0.8)
                        hum.Jump = true hum:MoveTo(root.Position - lado * 10) task.wait(0.8)
                    elseif nivel == 2 then
                        for _ = 1, 6 do hum.Jump = true hum:MoveTo(root.Position + dir * 8) task.wait(0.45) end
                    elseif nivel == 3 then
                        root.AssemblyLinearVelocity = dir * 25 + Vector3.new(0,45,0) task.wait(1)
                    else
                        for _ = 1, 25 do root.CFrame = CFrame.new(root.Position + Vector3.new(0,0.9,0) + dir * 0.5) task.wait(0.05) end
                        for _ = 1, 25 do root.CFrame = CFrame.new(root.Position + dir * 1.4) task.wait(0.05) end
                        nivel = 0
                    end
                    trabado = true break
                end
                local avoid = Vector3.zero
                local folder = workspace:FindFirstChild("Characters") or workspace
                for _, ent in ipairs(folder:GetChildren()) do
                    if ent:IsA("Model") and ent ~= lp.Character and not Players:GetPlayerFromCharacter(ent) then
                        local e = ent:FindFirstChild("HumanoidRootPart") or ent.PrimaryPart
                        if e then
                            local off = root.Position - e.Position
                            local d = off.Magnitude
                            if d <= 14 and d > 0.5 then avoid = avoid + (Vector3.new(off.X,0,off.Z).Unit * (15 - d) * 1.8) end
                        end
                    end
                end
                if avoid.Magnitude > 0 then
                    local h = wp.Position - root.Position
                    local run = (Vector3.new(h.X,0,h.Z).Unit + avoid).Unit
                    hum:MoveTo(root.Position + run * 10)
                end
                task.wait(0.15)
            end
            if trabado then break end
        end
    end
    local llego = flat(root.Position, destino) <= 8
    logR("Caminar a " .. tostring(destino) .. ": " .. (llego and "llegue" or "NO llegue"))
    return llego
end

local function reconocerCoche()
    local truck, seat = getCurrentVehicle()
    if truck and seat then Rutina.UltimoCoche, Rutina.UltimoAsiento = truck, seat return truck, seat end
    if Rutina.UltimoCoche and Rutina.UltimoCoche.Parent then
        local s = Rutina.UltimoCoche:FindFirstChild("DriveSeat") or Rutina.UltimoCoche:FindFirstChildWhichIsA("VehicleSeat", true)
        if s then Rutina.UltimoAsiento = s return Rutina.UltimoCoche, s end
    end
    local _, root = getCharacterParts()
    if not root then return nil, nil end
    local container = workspace:FindFirstChild("Structures") or workspace
    local mejor, mejorSeat, menor = nil, nil, 200
    for _, model in ipairs(container:GetChildren()) do
        if model:IsA("Model") then
            local s = model:FindFirstChild("DriveSeat") or model:FindFirstChildWhichIsA("VehicleSeat")
            if s and flat(s.Position, root.Position) < menor then
                menor = flat(s.Position, root.Position) mejor, mejorSeat = model, s
            end
        end
    end
    if mejor then Rutina.UltimoCoche, Rutina.UltimoAsiento = mejor, mejorSeat end
    return mejor, mejorSeat
end

-- Rescate/reparación copiado de defensanocturna executeGroundRescue:
-- sale/esquiva zombies, si Dead dispara prompt de reparación, se sienta.
local function rescatarYReparar()
    local char, root, hum = getCharacterParts()
    if not root or not hum or hum.Health <= 0 then return false end
    local car, seat = reconocerCoche()
    if not car or not seat then logR("Rescate: no encuentro mi coche") return false end
    if hum.SeatPart and hum.SeatPart:IsA("VehicleSeat") and saludCoche(car) > 0 then return true end
    if hum.SeatPart then hum.Jump = true task.wait(1) end
    logR("Rescate: voy a mi coche, salud " .. math.floor(saludCoche(car) * 100) .. "%")
    local fin = tick() + 30
    local ultimoSalto, saltos, ventana = 0, 0, tick()
    while tick() < fin and not Rutina.Emergencia and vivo() do
        if hum.SeatPart and hum.SeatPart:IsA("VehicleSeat") and saludCoche(car) > 0 then break end
        local hood = (seat.CFrame * CFrame.new(0, 0, -6.5)).Position
        if flat(root.Position, hood) <= 6.5 then
            if car:GetAttribute("Dead") == true or saludCoche(car) <= 0 then
                for _, p in ipairs(car:GetDescendants()) do
                    if p:IsA("ProximityPrompt") and fireproximityprompt then
                        local hold = p.HoldDuration p.HoldDuration = 0
                        pcall(function() fireproximityprompt(p, 0) end)
                        p.HoldDuration = hold
                    end
                end
                logR("Rescate: prompt de reparacion disparado")
                task.wait(0.5)
            end
            local sitP = seat:FindFirstChild("SitPrompt") or seat:FindFirstChildOfClass("ProximityPrompt")
            if sitP and fireproximityprompt then pcall(function() fireproximityprompt(sitP, 0) end) end
            hum:ChangeState(Enum.HumanoidStateType.Seated)
            pcall(function() seat:Sit(hum) end)
            task.wait(0.5)
            if hum.SeatPart then break end
        else
            local diff = hood - root.Position
            local horiz = Vector3.new(diff.X, 0, diff.Z)
            local avoid = Vector3.zero
            local folder = workspace:FindFirstChild("Characters") or workspace
            for _, ent in ipairs(folder:GetChildren()) do
                if ent:IsA("Model") and ent ~= char and not Players:GetPlayerFromCharacter(ent) then
                    local e = ent:FindFirstChild("HumanoidRootPart") or ent.PrimaryPart
                    if e then
                        local off = root.Position - e.Position
                        local d = off.Magnitude
                        if d <= 14 and d > 0.5 then avoid = avoid + (Vector3.new(off.X,0,off.Z).Unit * (15 - d) * 1.8) end
                    end
                end
            end
            local run = (horiz.Unit + avoid).Unit
            hum:MoveTo(root.Position + run * 10) -- sin tocar velocidad del personaje
            local now = tick()
            if saltos >= 3 then
                if now - ultimoSalto >= 1.0 then saltos = 0 ventana = now end
            elseif now - ultimoSalto >= 0.40 then
                hum.Jump = true ultimoSalto = now saltos = saltos + 1
            end
            task.wait(0.15)
        end
    end
    local ok = hum.SeatPart and hum.SeatPart:IsA("VehicleSeat")
    logR("Rescate: " .. (ok and "sentado de nuevo" or "NO logre sentarme"))
    return ok == true
end

-- Manejar el coche a un punto (misma velocidad de Auto-Pistas, sin bajarla)
local function manejarA(destino, limiteSeg, tolerancia)
    local _, root, hum = getCharacterParts()
    if not root or not hum or not hum.SeatPart then
        if not rescatarYReparar() then return false end
        _, root, hum = getCharacterParts()
        if not root or not hum.SeatPart then return false end
    end
    local car, seat = reconocerCoche()
    local fin = tick() + (limiteSeg or 120)
    local ultimaPos, ultimoAvance, desatascos = root.Position, tick(), 0
    while flat(root.Position, destino) > (tolerancia or 18) and tick() < fin and not Rutina.Emergencia and vivo() do
        if saludCoche(car) <= 0 then
            logR("Coche destruido manejando: rescato/reparo")
            if not rescatarYReparar() then return false end
            _, root, hum = getCharacterParts()
            if not root then return false end
            ultimaPos, ultimoAvance = root.Position, tick()
        end
        local diff = destino - root.Position
        local dir = Vector3.new(diff.X, 0, diff.Z).Unit
        root.AssemblyLinearVelocity = Vector3.new(dir.X * Config.VehicleSpeed, root.AssemblyLinearVelocity.Y, dir.Z * Config.VehicleSpeed)
        if flat(root.Position, ultimaPos) >= 2 then
            ultimaPos, ultimoAvance = root.Position, tick()
        elseif tick() - ultimoAvance >= 3.5 then
            desatascos = desatascos + 1
            if desatascos > 2 then logR("Punto imposible tras desatascar, lo salto: " .. tostring(destino)) return false end
            if llantasIntactas(car, seat) then triplePivot(car, seat) else logR("Llanta desplazada: no desatasco") return false end
            ultimaPos, ultimoAvance = root.Position, tick()
        end
        task.wait(0.1)
    end
    applyBrake(0.5)
    local llego = flat(root.Position, destino) <= (tolerancia or 18) + 10
    logR("Manejar a " .. tostring(destino) .. ": " .. (llego and "llegue" or "NO llegue"))
    return llego
end

local function llenarEnGasolinera(entrada)
    local _, root, hum = getCharacterParts()
    if not root or not hum then return false end
    local zombies = contarZombies(entrada.pos, 40)
    logR("Gasolinera " .. tostring(entrada.pos) .. ": zombies cerca=" .. zombies)
    if zombies > 8 then logR("Mas de 8 zombies, NO bajo por gasolina") return false end
    local autoAntes = Config.AutoFarmRoads
    Config.AutoFarmRoads = false
    FuelState.IsRefueling = true
    local car, seat = reconocerCoche()
    if hum.SeatPart then hum.Jump = true task.wait(1) end
    local llego = caminarA(entrada.pos + Vector3.new(0,0,5), 60)
    if llego and entrada.prompt.Enabled and fireproximityprompt then
        local hold = entrada.prompt.HoldDuration
        entrada.prompt.HoldDuration = 0
        fireproximityprompt(entrada.prompt, 0)
        task.wait(0.5)
        entrada.prompt.HoldDuration = hold
        logR("Gasolina sacada (prompt instantaneo)")
    end
    task.wait(2)
    logR("Echada al auto: " .. tostring(refuelTruckFromNearbyCan()))
    if seat then
        caminarA(seat.Position, 60)
        pcall(function() seat:Sit(hum) end)
        task.wait(1)
    end
    FuelState.IsRefueling = false
    Config.AutoFarmRoads = autoAntes
    return llego
end

-- Bolitas editables (de caminataeditable): base -> militar vuelta -> salida
local Bolitas, BolitaInst = {}, {}
local CarpetaBolitas = workspace:FindFirstChild("SpiderRutinaBolitas")
if not CarpetaBolitas then
    CarpetaBolitas = Instance.new("Folder") CarpetaBolitas.Name = "SpiderRutinaBolitas" CarpetaBolitas.Parent = workspace
end
local MostrarBolitas, EditandoBolitas, Arrastrando, AlturaArrastre = true, false, nil, 0
local function crearBolita(pos, i)
    local m = Instance.new("Part")
    m.Name = "Bolita_" .. i m.Shape = Enum.PartType.Ball m.Size = Vector3.new(1.8,1.8,1.8)
    m.Material = Enum.Material.Neon m.Color = i == 1 and Color3.fromRGB(0,255,120) or Color3.fromRGB(255,220,0)
    m.Anchored = true m.CanCollide = false m.CanTouch = false m.CanQuery = true m.CastShadow = false
    m.Position = pos - Vector3.new(0,1.4,0) m.Transparency = MostrarBolitas and 0 or 1
    m.Parent = CarpetaBolitas
    BolitaInst[i] = m
end
local function redibujarBolitas()
    CarpetaBolitas:ClearAllChildren() table.clear(BolitaInst)
    for i, pos in ipairs(Bolitas) do crearBolita(pos, i) end
end

local function rutinaManana()
    if Rutina.Ocupada or Rutina.Emergencia then return end
    Rutina.Ocupada = true
    local ok, err = pcall(function()
        local _, root, hum = getCharacterParts()
        if not root or not hum then return end
        Rutina.Fase = V7.Fases.Comer and "amanecer: comer" or "amanecer: comer (fase apagada, salto)"
        logR("=== RUTINA MANANA: comer zanahorias sureste ===")
        reconocerCoche()
        if V7.Fases.Comer then
        if hum.SeatPart then hum.Jump = true task.wait(1) end
        local inicio = tick()
        local _, hambre = getPlayerStats()
        logR("Hambre al empezar: " .. hambre .. "%")
        -- Zanahorias del sureste de la base (x>0,z>0), escaneo una vez a 40 de la esquina
        local esquinaSE = Vector3.new(40, 3, 40)
        local candidatas = {}
        local dropped = workspace:FindFirstChild("DroppedItems")
        if dropped then
            for _, item in ipairs(dropped:GetChildren()) do
                if item.Name:lower():find("carrot") then
                    local part = item:IsA("BasePart") and item or (item.PrimaryPart or item:FindFirstChildWhichIsA("BasePart"))
                    if part and flat(part.Position, esquinaSE) <= 60 then table.insert(candidatas, part.Position) end
                end
            end
        end
        table.sort(candidatas, function(a,b) return flat(a, root.Position) < flat(b, root.Position) end)
        logR("Zanahorias sureste encontradas: " .. #candidatas)
        if #candidatas > 0 then caminarA(candidatas[1], 15) else caminarA(esquinaSE, 15) end
        local radioAntes = Config.EatScanRadius
        Config.EatScanRadius = 40
        while tick() - inicio < 20 and not Rutina.Emergencia do
            local _, h = getPlayerStats()
            if h >= 90 then break end
            eatGroundFood(false)
            task.wait(0.95)
        end
        Config.EatScanRadius = radioAntes
        local _, hambre2 = getPlayerStats()
        logR("Comer terminado en " .. math.floor(tick()-inicio) .. "s, hambre " .. hambre2 .. "%")
        else
            logR("Fase comer apagada: salto directo a mi coche")
        end
        Rutina.Fase = "volver a mi coche"
        rescatarYReparar()
        -- Tanque bajo: gasolinera mas cercana antes de la militar
        local car = reconocerCoche()
        local _, _, pct = getTruckFuel(car)
        logR("Tanque: " .. pct .. "%")
        if V7.Fases.Gasolina and pct <= Rutina.TanqueBajoPct and #CachePumps > 0 then
            Rutina.Fase = "llenar gasolina antes de militar"
            local _, r2 = getCharacterParts()
            local mejor, menor = nil, math.huge
            for _, e in ipairs(CachePumps) do
                if e.prompt.Enabled and flat(e.pos, r2.Position) < menor then menor = flat(e.pos, r2.Position) mejor = e end
            end
            if mejor then
                logR("Tanque bajo: voy a gasolinera cercana " .. tostring(mejor.pos))
                manejarA(mejor.pos, 180, 35)
                llenarEnGasolinera(mejor)
            end
        end
        -- Ruta de bolitas y luego pistas
        if V7.Fases.Militar and #Bolitas > 0 then
            V7.EnMilitar = true
            Rutina.Fase = "ruta bolitas militar"
            logR("Ruta bolitas: " .. #Bolitas .. " puntos")
            for i, pos in ipairs(Bolitas) do
                if Rutina.Emergencia or Rutina.VolviendoBase then break end
                logR("Bolita " .. i .. "/" .. #Bolitas)
                manejarA(pos, 180, 18)
            end
        else
            logR(V7.Fases.Militar and "Sin bolitas: directo a pistas (agrega puntos en pestana Rutina)" or "Fase militar apagada: directo a pistas")
        end
        V7.EnMilitar = false
        if V7.Fases.Pistas and not Rutina.Emergencia and not Rutina.VolviendoBase then
            Rutina.Fase = "destrozo por pistas"
            Config.AutoFarmRoads = true
            logR("=== Destrozo por pistas activado ===")
        end
    end)
    if not ok then logR("ERROR rutina manana: " .. tostring(err)) end
    V7.EnMilitar = false
    Rutina.Ocupada = false
end

local function volverABase()
    if Rutina.VolviendoBase then return end
    Rutina.VolviendoBase = true
    Rutina.Fase = "volviendo a base por pista"
    Config.AutoFarmRoads = false
    logR("=== Volviendo a base por la pista (ruta optima de nodos en cache) ===")
    task.spawn(function()
        local ok, err = pcall(function()
            for _ = 1, 12 do
                if Rutina.Emergencia then break end
                local _, root = getCharacterParts()
                if not root or flat(root.Position, BaseCenter) <= 60 then break end
                local dir = BaseCenter - root.Position
                dir = Vector3.new(dir.X,0,dir.Z).Unit
                local cadena = buildForwardRoadChain(root.Position, dir, true)
                if #cadena == 0 then
                    logR("Sin cadena de pista: manejo directo a base")
                    manejarA(Vector3.new(0,3,0), 180, 40)
                    break
                end
                for _, nodo in ipairs(cadena) do
                    if Rutina.Emergencia then break end
                    manejarA(nodo.Pos, 90, 18)
                end
            end
            local _, root = getCharacterParts()
            if root and flat(root.Position, BaseCenter) > 60 and not Rutina.Emergencia then
                manejarA(Vector3.new(0,3,0), 180, 40)
            end
            applyBrake(1)
            logR("En base. Fase: " .. Rutina.Fase)
        end)
        if not ok then logR("ERROR volver base: " .. tostring(err)) end
        Rutina.VolviendoBase = false
    end)
end

-- Pestaña Rutina + logger + emergencia
local TabRutina = Window:AddTab({ Title = "Rutina", Icon = "sunrise" })
TabRutina:AddToggle("RutinaToggle", {
    Title = "🌅 Rutina automatica (amanecer/noche)",
    Default = true,
    Callback = function(v) Rutina.Activa = v logR("Rutina automatica: " .. tostring(v)) end
})
Rutina.Activa = true
TabRutina:AddButton({ Title = "▶️ RUTINA MANANA AHORA", Callback = function() task.spawn(rutinaManana) end })
TabRutina:AddButton({ Title = "🏠 VOLVER A BASE AHORA", Callback = function() volverABase() end })
TabRutina:AddSection("Bolitas militar (base -> vuelta -> salida)")
TabRutina:AddButton({
    Title = "+ Agregar bolita aqui",
    Callback = function()
        local _, root = getCharacterParts()
        if root then table.insert(Bolitas, root.Position) crearBolita(root.Position, #Bolitas) logR("Bolita " .. #Bolitas .. " en " .. tostring(root.Position)) end
    end
})
TabRutina:AddToggle("EditarBolitasToggle", {
    Title = "✏️ Editar bolitas (arrastrar, rueda sube/baja)",
    Default = false,
    Callback = function(v) EditandoBolitas = v Arrastrando = nil end
})
TabRutina:AddToggle("MostrarBolitasToggle", {
    Title = "Mostrar bolitas",
    Default = true,
    Callback = function(v)
        MostrarBolitas = v
        for _, m in ipairs(BolitaInst) do if m and m.Parent then m.Transparency = v and 0 or 1 end end
    end
})
TabRutina:AddButton({
    Title = "Borrar bolitas",
    Callback = function() table.clear(Bolitas) redibujarBolitas() logR("Bolitas borradas") end
})
TabRutina:AddButton({
    Title = "📋 Exportar bolitas (copiar)",
    Callback = function()
        local datos = {}
        for _, p in ipairs(Bolitas) do table.insert(datos, {p.X, p.Y, p.Z}) end
        local txt = HttpService:JSONEncode(datos)
        if setclipboard then setclipboard(txt) elseif toclipboard then toclipboard(txt) end
        logR("Bolitas exportadas: " .. #Bolitas)
    end
})
local Mouse = lp:GetMouse()
UserInputService.InputBegan:Connect(function(input, gp)
    if gp or not EditandoBolitas or not vivo() then return end
    if input.UserInputType == Enum.UserInputType.MouseButton1 then
        for i, m in ipairs(BolitaInst) do
            if Mouse.Target == m then Arrastrando = i AlturaArrastre = Bolitas[i].Y break end
        end
    end
end)
UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 and Arrastrando then
        logR("Bolita " .. Arrastrando .. " movida a " .. tostring(Bolitas[Arrastrando]))
        Arrastrando = nil
    end
end)
UserInputService.InputChanged:Connect(function(input)
    if not Arrastrando or not vivo() then return end
    if input.UserInputType == Enum.UserInputType.MouseMovement and Mouse.Hit then
        local p = Mouse.Hit.Position
        Bolitas[Arrastrando] = Vector3.new(p.X, AlturaArrastre, p.Z)
        if BolitaInst[Arrastrando] then BolitaInst[Arrastrando].Position = Bolitas[Arrastrando] - Vector3.new(0,1.4,0) end
    elseif input.UserInputType == Enum.UserInputType.MouseWheel then
        AlturaArrastre = AlturaArrastre + (input.Position.Z > 0 and 1 or -1)
        local w = Bolitas[Arrastrando]
        Bolitas[Arrastrando] = Vector3.new(w.X, AlturaArrastre, w.Z)
        if BolitaInst[Arrastrando] then BolitaInst[Arrastrando].Position = Bolitas[Arrastrando] - Vector3.new(0,1.4,0) end
    end
end)

-- Bolita HUD + minimizar + emergencia + logger copiar datos
local GuiRutina = Instance.new("ScreenGui")
GuiRutina.Name = "SpiderRutinaGuiV7" GuiRutina.ResetOnSpawn = false GuiRutina.Parent = GuiParent
local PanelLog = Instance.new("Frame")
PanelLog.Size = UDim2.new(0, 420, 0, 260) PanelLog.Position = UDim2.new(0.62, 0, 0.08, 0)
PanelLog.BackgroundColor3 = Color3.fromRGB(18,20,28) PanelLog.Active = true PanelLog.Draggable = true
PanelLog.Visible = false PanelLog.Parent = GuiRutina
local TituloLog = Instance.new("TextLabel")
TituloLog.Size = UDim2.new(1,-70,0,28) TituloLog.BackgroundTransparency = 1
TituloLog.Text = "🕷️ SPIDER RUTINA V7 - REGISTRO" TituloLog.TextColor3 = Color3.new(1,1,1)
TituloLog.Font = Enum.Font.GothamBold TituloLog.TextSize = 13 TituloLog.Parent = PanelLog
local CajaLog = Instance.new("TextBox")
CajaLog.Size = UDim2.new(1,-12,1,-76) CajaLog.Position = UDim2.new(0,6,0,32)
CajaLog.MultiLine = true CajaLog.TextWrapped = false CajaLog.ClearTextOnFocus = false
CajaLog.TextXAlignment = Enum.TextXAlignment.Left CajaLog.TextYAlignment = Enum.TextYAlignment.Top
CajaLog.BackgroundColor3 = Color3.fromRGB(10,10,14) CajaLog.TextColor3 = Color3.fromRGB(180,255,190)
CajaLog.Font = Enum.Font.Code CajaLog.TextSize = 11 CajaLog.Text = "" CajaLog.Parent = PanelLog
local function botonPanel(texto, x, color)
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(0,130,0,34) b.Position = UDim2.new(0,x,1,-40)
    b.BackgroundColor3 = color b.Text = texto b.TextColor3 = Color3.new(1,1,1)
    b.Font = Enum.Font.GothamBold b.TextSize = 12 b.Parent = PanelLog
    local c = Instance.new("UICorner") c.CornerRadius = UDim.new(0,8) c.Parent = b
    return b
end
local BtnCopiar = botonPanel("📋 COPIAR DATOS", 6, Color3.fromRGB(30,110,180))
local BtnEmergencia = botonPanel("🛑 EMERGENCIA", 144, Color3.fromRGB(180,25,35))
local BtnMinimizar = botonPanel("— MINIMIZAR", 282, Color3.fromRGB(70,70,85))
local function textoLogCompleto()
    local partes = {"=== RUTINA ==="}
    for _, l in ipairs(lineasRutina) do table.insert(partes, l) end
    table.insert(partes, "=== GASOLINA ===")
    for _, l in ipairs(lineasGas) do table.insert(partes, l) end
    return table.concat(partes, "\n")
end
BtnCopiar.MouseButton1Click:Connect(function()
    local txt = textoLogCompleto()
    CajaLog.Text = txt
    local ok = false
    for _, f in ipairs({setclipboard, toclipboard, writeclipboard}) do
        if f and pcall(f, txt) then ok = true break end
    end
    BtnCopiar.Text = ok and "✅ COPIADO" or "❌ COPIA MANUAL"
    task.wait(2) BtnCopiar.Text = "📋 COPIAR DATOS"
end)
BtnEmergencia.MouseButton1Click:Connect(function()
    Rutina.Emergencia = true
    Config.AutoFarmRoads = false
    applyBrake(1.5)
    local _, root, hum = getCharacterParts()
    if hum and root then hum:MoveTo(root.Position) end
    logR("🛑 EMERGENCIA: todo detenido")
    Fluent:Notify({Title = "🛑 EMERGENCIA", Content = "Rutina y pistas detenidas", Duration = 3})
end)
TabRutina:AddButton({
    Title = "🛑 EMERGENCIA / reactivar rutina",
    Callback = function()
        if Rutina.Emergencia then Rutina.Emergencia = false logR("Rutina reactivada") else BtnEmergencia.MouseButton1Click:Fire() end
    end
})
local BolitaHUD = Instance.new("TextButton")
BolitaHUD.Size = UDim2.new(0,52,0,52) BolitaHUD.Position = UDim2.new(0.04,0,0.58,0)
BolitaHUD.BackgroundColor3 = Color3.fromRGB(25,120,70) BolitaHUD.Text = "🕷️"
BolitaHUD.TextSize = 24 BolitaHUD.Active = true BolitaHUD.Draggable = true BolitaHUD.Parent = GuiRutina
local CornerHUD = Instance.new("UICorner") CornerHUD.CornerRadius = UDim.new(1,0) CornerHUD.Parent = BolitaHUD
BolitaHUD.MouseButton1Click:Connect(function()
    PanelLog.Visible = not PanelLog.Visible
    if PanelLog.Visible then CajaLog.Text = textoLogCompleto() end
end)
BtnMinimizar.MouseButton1Click:Connect(function() PanelLog.Visible = false end)

-- V7: master on/off + estado vivo arriba de la primera pestana (como el nuclear)
V7.Log = logR
V7.OnMaster = function(v)
    if v then
        Rutina.Activa = true
        logR("🔥 SPIDER ENCENDIDO: rutina reactivada")
    else
        Rutina.Activa = false
        Config.AutoFarmRoads = false
        pcall(function() AutoFarmToggle:SetValue(false) end)
        DriveBtn.BackgroundColor3 = Color3.fromRGB(160, 30, 40)
        DriveBtn.Text = "🚜\nOFF"
        applyBrake(0.8)
        logR("🔥 SPIDER APAGADO: rutina y pistas detenidas")
    end
end
task.spawn(function()
    while vivo() do
        task.wait(0.5)
        local _, root, hum = getCharacterParts()
        local texto
        if not V7.Master then
            texto = "🔴 APAGADO (master off)"
        elseif Rutina.Emergencia then
            texto = "🛑 EMERGENCIA: todo detenido"
        elseif FuelState.IsRefueling then
            texto = "⛽ echando gasolina al coche"
        elseif Rutina.VolviendoBase then
            texto = "🏠 volviendo a base por la pista"
        elseif tick() < V7.RetroHasta then
            texto = "🛠️ atascado: retrocediendo por puntos previos"
        elseif V7.PileObjetivo and Config.AutoFarmRoads then
            texto = "⛏️ desviandome a Scrap Pile en pista, sin parar"
        elseif Config.AutoFarmRoads then
            local vel = root and Vector3.new(root.AssemblyLinearVelocity.X, 0, root.AssemblyLinearVelocity.Z).Magnitude or 0
            texto = vel > 5 and ("🚜 avanzando por pistas (" .. math.floor(vel) .. " studs/s)") or "🚜 en pistas, arrancando..."
        elseif Rutina.Ocupada then
            texto = "🌅 " .. Rutina.Fase
        elseif hum and hum.SeatPart then
            texto = "🚗 sentado en el coche, fase: " .. Rutina.Fase
        else
            texto = "🧍 a pie, fase: " .. Rutina.Fase
        end
        V7.EstadoTexto = texto
        local fasesOn = {}
        if V7.Fases.Comer then table.insert(fasesOn, "comer") end
        if V7.Fases.Gasolina then table.insert(fasesOn, "gasolina") end
        if V7.Fases.Militar then table.insert(fasesOn, "militar") end
        if V7.Fases.Pistas then table.insert(fasesOn, "pistas") end
        pcall(function()
            EstadoVivo:SetDesc(texto .. "\nFases activas: " .. table.concat(fasesOn, " · "))
        end)
    end
end)

-- Vigilante amanecer/noche/coche destruido (1 chequeo por segundo, sin escaneos)
task.spawn(function()
    local eraNoche = esDeNoche()
    local ciclos = 0
    logR("Rutina V7 FASES lista. Fase: " .. Rutina.Fase .. " | gasolineras cache=" .. #CachePumps .. " | nodos pista=" .. #RoadNodes)
    while vivo() do
        task.wait(1)
        ciclos = ciclos + 1
        if ciclos % 120 == 0 then registrarGasolineras(true) EtiquetasHUD = nil end
        if Rutina.Activa and not Rutina.Emergencia then
            local noche = esDeNoche()
            if eraNoche and not noche then
                logR("🌅 Amanecio")
                task.spawn(rutinaManana)
            end
            eraNoche = noche
            local car, seat = getCurrentVehicle()
            if car then Rutina.UltimoCoche, Rutina.UltimoAsiento = car, seat end
            if car and saludCoche(car) <= 0 and not Rutina.Ocupada then
                logR("Coche destruido detectado: rescato/reparo")
                Rutina.Ocupada = true
                task.spawn(function() rescatarYReparar() Rutina.Ocupada = false end)
            end
            if not noche and not Rutina.VolviendoBase then
                local secs = segundosParaNoche()
                local _, root = getCharacterParts()
                if secs and root then
                    local distBase = flat(root.Position, BaseCenter)
                    local tiempoVuelta = distBase / math.max(Config.VehicleSpeed * 0.65, 1) + 10
                    local limite = math.max(Rutina.SegundosAntesNoche, tiempoVuelta)
                    if secs <= limite and distBase > 80 then
                        logR("Quedan " .. secs .. "s para la noche, vuelta estimada " .. math.floor(tiempoVuelta) .. "s: regreso")
                        volverABase()
                    end
                end
            end
        end
    end
end)

-- REMASTER GASOLINA: al pasar a 40 studs de una gasolinera, baja, saca gasolina, echa al auto y sigue manejando
lineasGas=lineasGas or {}
local function logGas(m) table.insert(lineasGas,os.date("%H:%M:%S").." "..m); print("[SpiderGasolina] "..m) end
local visitadasGas={}
local function caminarGas(destino)
  local _,root,hum=getCharacterParts(); if not root then return false end
  local Pathfinding=game:GetService("PathfindingService"); local nivel=0
  while (root.Position-destino).Magnitude>6 do
    local path=Pathfinding:CreatePath({AgentRadius=2,AgentHeight=5,AgentCanJump=true,WaypointSpacing=4})
    local ok=pcall(function() path:ComputeAsync(root.Position,destino) end)
    local puntos=(ok and path.Status==Enum.PathStatus.Success) and path:GetWaypoints() or {{Position=destino}}
    local trabado=false
    for _,wp in ipairs(puntos) do
      if wp.Position.Y-root.Position.Y>3.5 then local meta=wp.Position+Vector3.new(0,3,0); for paso=1,20 do root.CFrame=CFrame.new(root.Position:Lerp(meta,paso/20)); task.wait(0.05) end end
      hum:MoveTo(wp.Position); local ultima=999; local avance=tick(); local t=tick()
      while (Vector3.new(root.Position.X,0,root.Position.Z)-Vector3.new(wp.Position.X,0,wp.Position.Z)).Magnitude>3 and tick()-t<8 do
        local dist=(Vector3.new(root.Position.X,0,root.Position.Z)-Vector3.new(wp.Position.X,0,wp.Position.Z)).Magnitude
        if dist<ultima-1 then ultima=dist; avance=tick() end
        if tick()-avance>1.2 then
          nivel=nivel+1; local dir=destino-root.Position; dir=Vector3.new(dir.X,0,dir.Z).Unit; local lado=Vector3.new(-dir.Z,0,dir.X)
          logGas("Trabado yendo por gasolina, escape "..nivel)
          if nivel==1 then hum.Jump=true; task.wait(0.35); hum.Jump=true; hum:MoveTo(root.Position+lado*10); task.wait(0.8); hum.Jump=true; hum:MoveTo(root.Position-lado*10); task.wait(0.8)
          elseif nivel==2 then for i=1,6 do hum.Jump=true; hum:MoveTo(root.Position+dir*8); task.wait(0.45) end
          elseif nivel==3 then root.AssemblyLinearVelocity=dir*25+Vector3.new(0,45,0); task.wait(1)
          else for paso=1,25 do root.CFrame=CFrame.new(root.Position+Vector3.new(0,0.9,0)+dir*0.5); task.wait(0.05) end; for paso=1,25 do root.CFrame=CFrame.new(root.Position+dir*1.4); task.wait(0.05) end; nivel=0 end
          trabado=true; break
        end
        local avoid=Vector3.zero; local folder=workspace:FindFirstChild("Characters") or workspace
        for _,ent in ipairs(folder:GetChildren()) do
          if ent:IsA("Model") and ent~=lp.Character and not Players:GetPlayerFromCharacter(ent) then
            local e=ent:FindFirstChild("HumanoidRootPart") or ent.PrimaryPart
            if e then local off=root.Position-e.Position; local d=off.Magnitude; if d<=14 and d>0.5 then avoid=avoid+(Vector3.new(off.X,0,off.Z).Unit*(15-d)*1.8) end end
          end
        end
        if avoid.Magnitude>0 then local h=wp.Position-root.Position; local run=(Vector3.new(h.X,0,h.Z).Unit+avoid).Unit; hum:MoveTo(root.Position+run*10) end
        task.wait(0.15)
      end
      if trabado then break end
    end
  end
  return true
end
task.spawn(function()
  local cachePumps=CachePumps
  logGas("Spider gasolina listo: "..#cachePumps.." gasolineras en cache, vigilando a 40 studs")
  local ciclos=0
  while true do
    task.wait(1); ciclos=ciclos+1
    local _,root,hum=getCharacterParts()
    if V7.Master and V7.Fases.Gasolina and root and hum and hum.SeatPart and hum.SeatPart:IsA("VehicleSeat") and not FuelState.IsRefueling and not Rutina.Emergencia and not Rutina.VolviendoBase and not Rutina.Ocupada and vivo() then
      do
        for _,entrada in ipairs(cachePumps) do
          do
            do
              local d=entrada.prompt
              if d.Enabled then
                local pos=entrada.pos
                local clave=pos and string.format("%.0f_%.0f",pos.X,pos.Z)
                if pos and (pos-root.Position).Magnitude<=40 and not (visitadasGas[clave] and tick()-visitadasGas[clave]<180) then
                  visitadasGas[clave]=tick(); llenarEnGasolinera(entrada)
                end
              end
            end
          end
        end
      end
    end
  end
end)
