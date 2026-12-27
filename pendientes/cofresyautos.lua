-- ==============================================================================
-- COFRES COMPLETO: CHEST & LOOT ROAMER V5.2 ORIGINAL + SOLO TRUCKS V2 + ZHUB (sin quitar funciones)
-- ==============================================================================

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local CoreGui = game:GetService("CoreGui")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local lp = Players.LocalPlayer

local BaseCenter = Vector3.new(0, 0, 0)
local BASE_SAFE_RADIUS = 145 -- Radio de la base donde NO tocará nada

-- Eliminar desenfoques previos
pcall(function()
    for _, obj in ipairs(Lighting:GetChildren()) do
        if obj:IsA("BlurEffect") then obj:Destroy() end
    end
end)

local State = {
    Running = false,
    Paused = false,
    NoclipEnabled = false,
    CurrentStatus = "Inactivo",
    FlySpeed = 170,
    ChestWaitTime = 1.0,
    MapBoundaryRadius = 1250,
    NearbyRadarRadius = 350,
    ItemRadarRadius = 180,
    CollectDroppedItems = true,
    LoopAll = true,
    TotalChestsLooted = 0,
    TotalItemsCollected = 0,
    PatrolStep = 1,
    ReturningToBase = false,

    -- FILTRO DE BASURA (ACTIVADO POR DEFECTO)
    FilterBlacklist = true,

    -- MODO FUEL
    FuelOnlyMode = false,
    FuelScanRadius = 500,
    TrucksEnabled = true,
    TrucksOnlyMode = false,
    TruckPatrolStep = 1,
    TotalTrucksRepaired = 0,
    TotalTruckAttempts = 0
}

-- LISTA NEGRA DE LOS 25 ELEMENTOS A OMITIR EN EXPEDICIÓN
local BLACKLIST_ITEMS = {
    ["ac"] = true,
    ["bat"] = true,
    ["battery"] = true,
    ["battery pack"] = true,
    ["beans"] = true,
    ["bloxiade"] = true,
    ["bloxy cola"] = true,
    ["bucket"] = true,
    ["carrot"] = true,
    ["chainsaw"] = true,
    ["chips"] = true,
    ["food"] = true,
    ["fuel"] = true,
    ["gas mask"] = true,
    ["mre"] = true,
    ["refined fuel"] = true,
    ["refined metal"] = true,
    ["satellite dish"] = true,
    ["scrap"] = true,
    ["screws"] = true,
    ["spatula"] = true,
    ["spear"] = true,
    ["tv"] = true,
    ["watch"] = true,
    ["wrench"] = true
}

-- Palabras cortas con coincidencia estricta de límites de palabra
local SHORT_EXACT_WORDS = {
    ["ac"] = true,
    ["bat"] = true,
    ["tv"] = true,
    ["mre"] = true
}

local function isBlacklisted(nameLower, typeLower)
    if not State.FilterBlacklist then return false end

    if BLACKLIST_ITEMS[nameLower] or (typeLower and BLACKLIST_ITEMS[typeLower]) then
        return true
    end

    for targetName, _ in pairs(BLACKLIST_ITEMS) do
        if SHORT_EXACT_WORDS[targetName] then
            if nameLower == targetName 
               or nameLower:find("^" .. targetName .. "[%s%-_]") 
               or nameLower:find("[%s%-_]" .. targetName .. "$") 
               or nameLower:find("[%s%-_]" .. targetName .. "[%s%-_]") then
                return true
            end
        else
            if nameLower:find(targetName, 1, true) then
                return true
            end
        end
    end

    return false
end

local KnownChests = {}
local VisitedChests = {}
local PassedItemsCooldown = {}

local PickUpRemote = nil
task.spawn(function()
    local rem = ReplicatedStorage:WaitForChild("Remotes", 5)
    local inter = rem and rem:WaitForChild("Interaction", 5)
    if inter then
        PickUpRemote = inter:WaitForChild("PickUpItem", 5)
    end
end)

RunService.RenderStepped:Connect(function()
    pcall(function()
        UserInputService.MouseIconEnabled = true
    end)
end)

-- ==============================================================================
-- 1. FÍSICAS DE VUELO, NOCLIP Y LIMPIEZA TOTAL
-- ==============================================================================

local function getRootPart()
    local char = lp.Character
    return char and (char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Torso"))
end

local function restoreCollisions()
    local char = lp.Character
    if char then
        for _, p in ipairs(char:GetDescendants()) do
            if p:IsA("BasePart") then p.CanCollide = true end
        end
    end
end

local function removeAllModifications()
    local root = getRootPart()
    local char = lp.Character

    if root then
        for _, obj in ipairs(root:GetChildren()) do
            if obj.Name:find("BP") or obj.Name:find("BG") or obj:IsA("BodyPosition") or obj:IsA("BodyGyro") or obj:IsA("BodyVelocity") then
                obj:Destroy()
            end
        end
        root.AssemblyLinearVelocity = Vector3.zero
        root.AssemblyAngularVelocity = Vector3.zero
    end

    if char then
        local hum = char:FindFirstChildOfClass("Humanoid")
        if hum then
            hum.PlatformStand = false
            hum:ChangeState(Enum.HumanoidStateType.Freefall)
        end
    end

    restoreCollisions()
end

RunService.Stepped:Connect(function()
    if State.Running and not State.Paused and State.NoclipEnabled then
        local char = lp.Character
        if char then
            for _, p in ipairs(char:GetDescendants()) do
                if p:IsA("BasePart") then p.CanCollide = false end
            end
        end
    end
end)

local function getOrCreatePhysics(root, initialPos)
    local bodyPos = root:FindFirstChild("ChestRoamBP")
    if not bodyPos then
        bodyPos = Instance.new("BodyPosition")
        bodyPos.Name = "ChestRoamBP"
        bodyPos.MaxForce = Vector3.new(1e6, math.huge, 1e6)
        bodyPos.P = 28000
        bodyPos.D = 900
        bodyPos.Position = initialPos or root.Position
        bodyPos.Parent = root
    end

    local bodyGyro = root:FindFirstChild("ChestRoamBG")
    if not bodyGyro then
        bodyGyro = Instance.new("BodyGyro")
        bodyGyro.Name = "ChestRoamBG"
        bodyGyro.MaxTorque = Vector3.new(1e6, 1e6, 1e6)
        bodyGyro.CFrame = root.CFrame
        bodyGyro.Parent = root
    end

    return bodyPos, bodyGyro
end

local function secureFlightStart()
    local root = getRootPart()
    if not root then return false end

    root.AssemblyLinearVelocity = Vector3.zero
    local bodyPos = getOrCreatePhysics(root, root.Position + Vector3.new(0, 3, 0))
    bodyPos.Position = root.Position + Vector3.new(0, 3, 0)
    task.wait(0.15)
    return true
end

local function flyMoveTo3D(targetPos, speed, stopDistance, timeoutSeconds, noSnapOnTimeout)
    stopDistance = stopDistance or 3.2
    local root = getRootPart()
    if not root then return false end

    local finalDest = targetPos + Vector3.new(0, 2.2, 0)
    local bodyPos = getOrCreatePhysics(root, root.Position)
    local timeout = tick() + (timeoutSeconds or 25)
    local lastPos = root.Position
    local stuckCounter = 0

    while State.Running and tick() < timeout do
        RunService.Heartbeat:Wait()

        while State.Running and State.Paused do
            bodyPos.Position = root.Position
            task.wait(0.2)
        end

        if not State.Running then break end

        local diff = finalDest - root.Position
        local dist = diff.Magnitude

        if dist <= stopDistance then
            bodyPos.Position = finalDest
            return true
        end

        if (root.Position - lastPos).Magnitude < 0.25 then
            stuckCounter = stuckCounter + 1
            if stuckCounter >= 25 then
                bodyPos.Position = root.Position + Vector3.new(0, 4, 0)
                stuckCounter = 0
            end
        else
            stuckCounter = 0
            lastPos = root.Position
        end

        local stepDir = diff.Unit
        local nextStep = root.Position + (stepDir * (speed * 0.1))
        bodyPos.Position = nextStep
    end

    if bodyPos and not noSnapOnTimeout then bodyPos.Position = finalDest end
    return false
end

-- ==============================================================================
-- 2. DETECCIÓN DE COFRES (OMITE ABIERTOS Y OMITE LA BASE)
-- ==============================================================================

local function isInsideBase(pos)
    local horiz = Vector3.new(pos.X - BaseCenter.X, 0, pos.Z - BaseCenter.Z)
    return horiz.Magnitude <= BASE_SAFE_RADIUS
end

local function isChestModel(obj)
    if not (obj:IsA("Model") or obj:IsA("BasePart")) then return false end
    if obj == lp.Character or obj:IsDescendantOf(lp.Character) then return false end

    local part = obj:IsA("BasePart") and obj or (obj.PrimaryPart or obj:FindFirstChildWhichIsA("BasePart"))
    if part and isInsideBase(part.Position) then
        return false
    end

    if obj:GetAttribute("Open") == true 
       or obj:GetAttribute("Opened") == true 
       or obj:GetAttribute("Looted") == true 
       or obj:GetAttribute("Empty") == true then
        return false
    end

    local prompt = obj:FindFirstChildOfClass("ProximityPrompt") or obj:FindFirstChildWhichIsA("ProximityPrompt", true)
    if prompt then
        if not prompt.Enabled then return false end
        local text = (prompt.ObjectText .. " " .. prompt.ActionText):lower()
        if text:find("open") or text:find("abrir") or text:find("crate") or text:find("chest") then
            return true
        end
    end

    if obj:GetAttribute("Crate") == true then return true end
    if obj.Parent and obj.Parent.Name == "Crates" then return true end

    return false
end

local function registerChest(item)
    if not item or not item.Parent then return end
    if isChestModel(item) and not KnownChests[item] then
        local part = item:IsA("BasePart") and item or (item.PrimaryPart or item:FindFirstChildWhichIsA("BasePart"))
        if part and not isInsideBase(part.Position) then
            KnownChests[item] = {
                Instance = item,
                Part = part,
                Name = item.Name
            }
        end
    end
end

task.spawn(function()
    local mapFolder = workspace:FindFirstChild("Map")
    local cratesFolder = mapFolder and mapFolder:FindFirstChild("Crates")

    if cratesFolder then
        cratesFolder.ChildAdded:Connect(registerChest)
        for _, c in ipairs(cratesFolder:GetChildren()) do registerChest(c) end
    end

    workspace.DescendantAdded:Connect(function(desc)
        if desc.Parent and desc.Parent.Name == "Crates" then
            registerChest(desc)
        elseif isChestModel(desc) then
            registerChest(desc)
        end
    end)
end)

local function scanLoadedChestsAroundPlayer()
    local root = getRootPart()
    if not root then return end

    local mapFolder = workspace:FindFirstChild("Map")
    local cratesFolder = mapFolder and mapFolder:FindFirstChild("Crates")

    if cratesFolder then
        for _, c in ipairs(cratesFolder:GetChildren()) do registerChest(c) end
    end

    for _, container in ipairs({workspace:FindFirstChild("Structures"), mapFolder}) do
        if container then
            for _, desc in ipairs(container:GetChildren()) do
                if isChestModel(desc) then registerChest(desc) end
            end
        end
    end
end

-- ==============================================================================
-- 3. DETECCIÓN DE ÍTEMS Y GALONES (CON FILTRO DE BASURA)
-- ==============================================================================

local function isCollectableDroppedItem(item)
    if not item or not item.Parent then return false end
    if item == lp.Character or item:IsDescendantOf(lp.Character) then return false end

    local part = item:IsA("BasePart") and item or (item.PrimaryPart or item:FindFirstChildWhichIsA("BasePart"))
    if not part or isInsideBase(part.Position) then
        return false
    end

    local n = item.Name:lower()
    local itemType = tostring(item:GetAttribute("ItemType") or ""):lower()
    local toolType = tostring(item:GetAttribute("ToolType") or ""):lower()

    -- Comprobar si está en la lista negra
    if isBlacklisted(n, itemType) then
        return false
    end

    if itemType == "food" or n:find("carrot") then
        return false
    end

    if item:GetAttribute("CanPickUp") ~= nil 
       or item:GetAttribute("ToolLoaded") == true 
       or item:GetAttribute("Tier") ~= nil 
       or item:IsA("Tool") 
       or itemType == "ammo" 
       or toolType ~= "" 
       or n:find("ammo") 
       or n:find("medkit") 
       or n:find("bandage") 
       or n:find("turret") 
       or n:find("wire") 
       or n:find("gun") 
       or n:find("shotgun") 
       or n:find("rifle") 
       or n:find("grenade") 
       or n:find("molotov") then
        return true
    end

    return false
end

local function getNearestLootItem(currentPos, maxDist)
    local dropped = workspace:FindFirstChild("DroppedItems")
    if not dropped then return nil end

    local best = nil
    local shortest = maxDist
    local now = tick()

    for _, item in ipairs(dropped:GetChildren()) do
        if not (PassedItemsCooldown[item] and now < PassedItemsCooldown[item]) then
            if isCollectableDroppedItem(item) then
                local part = item:IsA("BasePart") and item or (item.PrimaryPart or item:FindFirstChildWhichIsA("BasePart"))
                if part and not isInsideBase(part.Position) then
                    local d = (part.Position - currentPos).Magnitude
                    if d < shortest then
                        shortest = d
                        best = {
                            Instance = item,
                            Part = part,
                            Pos = part.Position,
                            Name = item.Name,
                            Dist = d
                        }
                    end
                end
            end
        end
    end

    return best
end

-- Selector exclusivo de combustible en base (se mantiene intacto sin filtro)
local function getNearestBaseFuelCan(currentPos)
    local dropped = workspace:FindFirstChild("DroppedItems")
    if not dropped then return nil end

    local best = nil
    local shortest = math.huge
    local now = tick()

    for _, item in ipairs(dropped:GetChildren()) do
        if not (PassedItemsCooldown[item] and now < PassedItemsCooldown[item]) then
            local n = item.Name:lower()
            local isFuel = (n == "fuel" or n == "refined fuel" or n:find("fuel") or n:find("gas") or n:find("jerry")) and not n:find("mask")
            if isFuel then
                local part = item:IsA("BasePart") and item or (item.PrimaryPart or item:FindFirstChildWhichIsA("BasePart"))
                if part then
                    local distFromBase = (Vector3.new(part.Position.X, 0, part.Position.Z) - Vector3.new(BaseCenter.X, 0, BaseCenter.Z)).Magnitude

                    if distFromBase > BASE_SAFE_RADIUS and distFromBase <= State.FuelScanRadius then
                        local d = (part.Position - currentPos).Magnitude
                        if d < shortest then
                            shortest = d
                            best = {
                                Instance = item,
                                Part = part,
                                Pos = part.Position,
                                Name = item.Name,
                                Dist = d
                            }
                        end
                    end
                end
            end
        end
    end

    return best
end

-- ==============================================================================
-- 4. WAYPOINTS DE PATRULLA
-- ==============================================================================

local function getEffectiveMapRadius()
    local rawRadius = workspace:GetAttribute("MapRadius") or workspace:GetAttribute("WorldRadius")
    if rawRadius and type(rawRadius) == "number" then
        if rawRadius < 100 then
            return math.clamp(rawRadius * 32, 700, 2200)
        else
            return math.clamp(rawRadius, 700, 2500)
        end
    end
    return State.MapBoundaryRadius
end

local function buildExplorationWaypoints()
    local maxRadius = getEffectiveMapRadius()
    local gen = workspace:FindFirstChild("Generator") or workspace:FindFirstChild("Center")
    local center = (gen and gen:IsA("BasePart") and gen.Position) or BaseCenter
    local waypoints = {}
    local rOuter = maxRadius
    local rMid = math.max(BASE_SAFE_RADIUS + 80, maxRadius * 0.55)

    for angle = 0, 315, 45 do
        local rad = math.rad(angle)
        table.insert(waypoints, Vector3.new(center.X + math.cos(rad) * rOuter, 18, center.Z + math.sin(rad) * rOuter))
    end

    for angle = 22.5, 337.5, 45 do
        local rad = math.rad(angle)
        table.insert(waypoints, Vector3.new(center.X + math.cos(rad) * rMid, 18, center.Z + math.sin(rad) * rMid))
    end

    return waypoints
end

-- ==============================================================================
-- 5. ACCIONES DE APAGADO Y RETORNO
-- ==============================================================================

local function executeImmediateStopAndClean()
    State.Running = false
    State.Paused = false
    State.NoclipEnabled = false
    State.ReturningToBase = false

    removeAllModifications()
    State.CurrentStatus = "Detenido. Modificaciones eliminadas (Personaje normal)."
end

local function executeReturnToBaseAndShutdown()
    if not State.Running then
        State.Running = true
        secureFlightStart()
        State.NoclipEnabled = true
    end

    State.ReturningToBase = true
    State.CurrentStatus = "🚀 Volviendo a la Base..."

    flyMoveTo3D(BaseCenter + Vector3.new(0, 3.5, 0), State.FlySpeed, 4.0)

    executeImmediateStopAndClean()
    State.CurrentStatus = "🟢 En Base: Todas las modificaciones apagadas."
end

-- ==============================================================================
-- 6. INTERFAZ NATIVA (0% LAG - SIN DEPENDENCIAS EXTERNAS)
-- ==============================================================================

local GuiParent = gethui and gethui() or (CoreGui:FindFirstChild("RobloxGui") or lp:WaitForChild("PlayerGui"))
local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "ChestRoamerCleanGuiV52"
ScreenGui.ResetOnSpawn = false
ScreenGui.Parent = GuiParent

local MainFrame = Instance.new("Frame")
MainFrame.Size = UDim2.new(0, 440, 0, 482)
MainFrame.Position = UDim2.new(0.5, -220, 0.5, -197)
MainFrame.BackgroundColor3 = Color3.fromRGB(15, 17, 23)
MainFrame.Active = true
MainFrame.Draggable = true
MainFrame.Parent = ScreenGui

local MainCorner = Instance.new("UICorner")
MainCorner.CornerRadius = UDim.new(0, 10)
MainCorner.Parent = MainFrame

local TitleBar = Instance.new("TextLabel")
TitleBar.Size = UDim2.new(1, 0, 0, 36)
TitleBar.BackgroundColor3 = Color3.fromRGB(24, 28, 38)
TitleBar.Text = "  📦 COFRES COMPLETO V5.2 SOLO TRUCKS V2 + ZHUB + PANEL"
TitleBar.TextColor3 = Color3.fromRGB(255, 170, 0)
TitleBar.TextSize = 11
TitleBar.Font = Enum.Font.GothamBold
TitleBar.TextXAlignment = Enum.TextXAlignment.Left
TitleBar.Parent = MainFrame

local TitleCorner = Instance.new("UICorner")
TitleCorner.CornerRadius = UDim.new(0, 10)
TitleCorner.Parent = TitleBar

local StatusBox = Instance.new("TextLabel")
StatusBox.Size = UDim2.new(1, -20, 0, 80)
StatusBox.Position = UDim2.new(0, 10, 0, 44)
StatusBox.BackgroundColor3 = Color3.fromRGB(10, 12, 16)
StatusBox.TextColor3 = Color3.fromRGB(0, 255, 170)
StatusBox.TextSize = 10
StatusBox.Font = Enum.Font.Code
StatusBox.TextXAlignment = Enum.TextXAlignment.Left
StatusBox.TextYAlignment = Enum.TextYAlignment.Top
StatusBox.Text = "Iniciando sistema..."
StatusBox.Parent = MainFrame

local StatusCorner = Instance.new("UICorner")
StatusCorner.CornerRadius = UDim.new(0, 6)
StatusCorner.Parent = StatusBox

local function createBtn(text, color, pos, size, callback)
    local btn = Instance.new("TextButton")
    btn.Size = size
    btn.Position = pos
    btn.BackgroundColor3 = color
    btn.Text = text
    btn.TextColor3 = Color3.fromRGB(255, 255, 255)
    btn.TextSize = 10
    btn.Font = Enum.Font.GothamBold
    btn.Parent = MainFrame

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 6)
    corner.Parent = btn

    btn.MouseButton1Click:Connect(callback)
    return btn
end

-- Botón 1: Iniciar
createBtn("▶ INICIAR EXPEDICIÓN", Color3.fromRGB(30, 150, 70), UDim2.new(0, 10, 0, 134), UDim2.new(0.48, -5, 0, 38), function()
    if State.Running then return end
    State.Running = true
    State.Paused = false
    State.NoclipEnabled = false
    State.ReturningToBase = false
    State.PatrolStep = 1
    table.clear(VisitedChests)

    State.CurrentStatus = "Iniciando Fly seguro..."
    secureFlightStart()

    task.spawn(function()
        for s = 3, 1, -1 do
            if not State.Running then break end
            State.CurrentStatus = string.format("Fly activo. Noclip en %ds...", s)
            task.wait(1)
        end
        if State.Running then
            State.NoclipEnabled = true
            State.CurrentStatus = State.FuelOnlyMode and "Modo Fuel Base activo..." or "Explorando mapa (Filtros activos)..."
        end
    end)
end)

-- Botón 2: Volver a Base y Apagar
createBtn("🏠 BASE Y APAGAR", Color3.fromRGB(40, 130, 80), UDim2.new(0.52, 0, 0, 134), UDim2.new(0.48, -10, 0, 38), executeReturnToBaseAndShutdown)

-- Botón 3: Toggle Fuel Fuera de Base
local FuelBtn
FuelBtn = createBtn("⛽ SOLO FUEL (EXTERIOR): OFF", Color3.fromRGB(45, 50, 65), UDim2.new(0, 10, 0, 180), UDim2.new(1, -20, 0, 34), function()
    State.FuelOnlyMode = not State.FuelOnlyMode
    if State.FuelOnlyMode then
        FuelBtn.BackgroundColor3 = Color3.fromRGB(220, 120, 20)
        FuelBtn.Text = string.format("⛽ SOLO FUEL: ON (%d-%d STUDS)", BASE_SAFE_RADIUS, State.FuelScanRadius)
    else
        FuelBtn.BackgroundColor3 = Color3.fromRGB(45, 50, 65)
        FuelBtn.Text = "⛽ SOLO FUEL (EXTERIOR): OFF"
    end
end)

-- Botón 4: STOP Y LIMPIAR TODO
createBtn("⏹ STOP Y LIMPIAR TODO", Color3.fromRGB(180, 40, 50), UDim2.new(0, 10, 0, 222), UDim2.new(0.48, -5, 0, 32), executeImmediateStopAndClean)

-- Botón 5: Pausa
createBtn("⏸ PAUSA / REANUDAR", Color3.fromRGB(60, 65, 80), UDim2.new(0.52, 0, 0, 222), UDim2.new(0.48, -10, 0, 32), function()
    if State.Running then
        State.Paused = not State.Paused
        State.CurrentStatus = State.Paused and "Pausado manualmente" or "Reanudado"
    end
end)

-- Botón 6: Configurar Radio de Fuel (+/- 100)
createBtn("➖ RADIO FUEL (-100)", Color3.fromRGB(35, 40, 50), UDim2.new(0, 10, 0, 260), UDim2.new(0.48, -5, 0, 28), function()
    State.FuelScanRadius = math.max(BASE_SAFE_RADIUS + 50, State.FuelScanRadius - 100)
    if State.FuelOnlyMode then
        FuelBtn.Text = string.format("⛽ SOLO FUEL: ON (%d-%d STUDS)", BASE_SAFE_RADIUS, State.FuelScanRadius)
    end
end)

createBtn("➕ RADIO FUEL (+100)", Color3.fromRGB(35, 40, 50), UDim2.new(0.52, 0, 0, 260), UDim2.new(0.48, -10, 0, 28), function()
    State.FuelScanRadius = math.min(1500, State.FuelScanRadius + 100)
    if State.FuelOnlyMode then
        FuelBtn.Text = string.format("⛽ SOLO FUEL: ON (%d-%d STUDS)", BASE_SAFE_RADIUS, State.FuelScanRadius)
    end
end)

-- Botón 7: TOGGLE FILTRO DE BASURA (25 ÍTEMS)
local FilterBtn
FilterBtn = createBtn("🚫 OMITIR BASURA (25 ÍTEMS): ON", Color3.fromRGB(180, 45, 55), UDim2.new(0, 10, 0, 296), UDim2.new(1, -20, 0, 34), function()
    State.FilterBlacklist = not State.FilterBlacklist
    if State.FilterBlacklist then
        FilterBtn.BackgroundColor3 = Color3.fromRGB(180, 45, 55)
        FilterBtn.Text = "🚫 OMITIR BASURA (25 ÍTEMS): ON"
    else
        FilterBtn.BackgroundColor3 = Color3.fromRGB(45, 50, 65)
        FilterBtn.Text = "⚪ OMITIR BASURA: OFF (RECOGE TODO)"
    end
end)


-- Botones agregados: trucks + copiar datos
createBtn("🔄 RE-ESCANEAR TRUCKS", Color3.fromRGB(35, 40, 50), UDim2.new(0, 10, 0, 338), UDim2.new(0.48, -5, 0, 32), function()
    scanTrucks(true)
    State.CurrentStatus = "Trucks re-escaneados: " .. #TruckRegistry .. " registrados"
    log("Re-escaneo manual de trucks: %d registrados", #TruckRegistry)
end)
createBtn("📋 COPIAR DATOS", Color3.fromRGB(40, 130, 80), UDim2.new(0.52, 0, 0, 338), UDim2.new(0.48, -10, 0, 32), function()
    if setclipboard then setclipboard(table.concat(LogLines, "\n")) end
    State.CurrentStatus = "Datos copiados (" .. #LogLines .. " lineas)"
end)
createBtn("🧹 LIMPIAR REGISTRO TRUCKS", Color3.fromRGB(35, 40, 50), UDim2.new(0, 10, 0, 378), UDim2.new(1, -20, 0, 28), function()
    table.clear(TruckRegistry)
    scanTrucks(true)
    log("Registro de trucks limpiado y re-escaneado: %d", #TruckRegistry)
end)

-- Botón: MODO SOLO TRUCKS (recorre todo el mapa escaneando solo trucks)
local TrucksOnlyBtn
TrucksOnlyBtn = createBtn("🚚 SOLO TRUCKS: OFF", Color3.fromRGB(45, 50, 65), UDim2.new(0, 10, 0, 414), UDim2.new(1, -20, 0, 34), function()
    State.TrucksOnlyMode = not State.TrucksOnlyMode
    if State.TrucksOnlyMode then
        TrucksOnlyBtn.BackgroundColor3 = Color3.fromRGB(220, 120, 20)
        TrucksOnlyBtn.Text = "🚚 SOLO TRUCKS: ON (recorriendo mapa)"
        State.TruckPatrolStep = 1
        State.CurrentStatus = "🚚 SOLO TRUCKS: recorriendo todo el mapa escaneando trucks..."
        if not State.Running then
            State.Running = true
            State.Paused = false
            State.NoclipEnabled = false
            State.ReturningToBase = false
            secureFlightStart()
            task.spawn(function()
                for sec = 3, 1, -1 do
                    if not State.Running then break end
                    State.CurrentStatus = string.format("Fly activo. Noclip en %ds...", sec)
                    task.wait(1)
                end
                if State.Running then
                    State.NoclipEnabled = true
                    State.CurrentStatus = "🚚 SOLO TRUCKS: recorriendo todo el mapa escaneando trucks..."
                end
            end)
        end
    else
        TrucksOnlyBtn.BackgroundColor3 = Color3.fromRGB(45, 50, 65)
        TrucksOnlyBtn.Text = "🚚 SOLO TRUCKS: OFF"
        State.CurrentStatus = "Modo normal: cofres, fuel y trucks."
    end
end)

-- Botón Flotante para Delta
local FloatBtn = Instance.new("TextButton")
FloatBtn.Size = UDim2.new(0, 48, 0, 48)
FloatBtn.Position = UDim2.new(0.04, 0, 0.40, 0)
FloatBtn.BackgroundColor3 = Color3.fromRGB(220, 120, 20)
FloatBtn.Text = "📦\nROAM"
FloatBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
FloatBtn.TextSize = 10
FloatBtn.Font = Enum.Font.GothamBold
FloatBtn.Active = true
FloatBtn.Draggable = true
FloatBtn.Parent = ScreenGui

local FloatCorner = Instance.new("UICorner")
FloatCorner.CornerRadius = UDim.new(1, 0)
FloatCorner.Parent = FloatBtn

FloatBtn.MouseButton1Click:Connect(function()
    MainFrame.Visible = not MainFrame.Visible
end)

-- Botón Flotante Rápido: Volver a Base y Apagar
local QuickBaseBtn = Instance.new("TextButton")
QuickBaseBtn.Size = UDim2.new(0, 48, 0, 48)
QuickBaseBtn.Position = UDim2.new(0.04, 0, 0.49, 0)
QuickBaseBtn.BackgroundColor3 = Color3.fromRGB(30, 140, 70)
QuickBaseBtn.Text = "🏠\nBASE"
QuickBaseBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
QuickBaseBtn.TextSize = 10
QuickBaseBtn.Font = Enum.Font.GothamBold
QuickBaseBtn.Active = true
QuickBaseBtn.Draggable = true
QuickBaseBtn.Parent = ScreenGui

local QuickBaseCorner = Instance.new("UICorner")
QuickBaseCorner.CornerRadius = UDim.new(1, 0)
QuickBaseCorner.Parent = QuickBaseBtn

QuickBaseBtn.MouseButton1Click:Connect(executeReturnToBaseAndShutdown)


-- ==============================================================================
-- AGREGADO: TRUCKS DESTRUIDOS + REGISTRADOR (de cofresyautos.lua)
-- Solo trucks destruidos; si no alcanza chatarra no bucle, cooldown 10 min.
-- ==============================================================================
local Config = {
    TruckScanRadius = 800,
    TruckRetryCooldown = 600,
    TruckAttemptSeconds = 4,
    DestroyedRatio = 0.05,
    RepairedRatio = 0.20,
    FlySpeed = 170,
}
-- ==============================================================================
-- REGISTRADOR (con boton COPIAR DATOS en la GUI)
-- ==============================================================================
local LogLines = {}
local MAX_LOG_LINES = 400

local function log(fmt, ...)
    local ok, msg = pcall(string.format, fmt, ...)
    if not ok then msg = tostring(fmt) end
    local line = string.format("[%s] %s", os.date("%H:%M:%S"), msg)
    table.insert(LogLines, line)
    if #LogLines > MAX_LOG_LINES then
        table.remove(LogLines, 1)
    end
    print("[CofresYAutos] " .. line)
end

local function logHeader()
    log("=== COFRES Y AUTOS V1 ===")
    log("Jugador: %s | cooldown truck=%ds | radio truck=%d | radio cofre=%d",
        lp.Name, Config.TruckRetryCooldown, Config.TruckScanRadius, Config.NearbyRadarRadius)
end

local function attrsText(obj)
    local parts = {}
    local ok, attrs = pcall(function() return obj:GetAttributes() end)
    if ok and attrs then
        for k, v in pairs(attrs) do
            table.insert(parts, tostring(k) .. "=" .. tostring(v))
        end
        table.sort(parts)
    end
    if #parts == 0 then return "(sin atributos)" end
    return table.concat(parts, ", ")
end

-- Chatarra detectable: leaderstats, atributos del jugador e inventario.
-- NO sabemos el costo exacto de desbloqueo: esto solo registra lo que haya.
local function scrapSnapshot()
    local found = {}
    pcall(function()
        local ls = lp:FindFirstChild("leaderstats")
        if ls then
            for _, v in ipairs(ls:GetDescendants()) do
                if v:IsA("ValueBase") then
                    table.insert(found, string.format("leaderstats.%s=%s", v.Name, tostring(v.Value)))
                end
            end
        end
    end)
    pcall(function()
        for k, v in pairs(lp:GetAttributes()) do
            local kl = tostring(k):lower()
            if kl:find("scrap") or kl:find("chatarra") or kl:find("metal") or kl:find("resource") then
                table.insert(found, string.format("attr.%s=%s", tostring(k), tostring(v)))
            end
        end
    end)
    pcall(function()
        local counts = {}
        local function scanTools(container)
            if not container then return end
            for _, t in ipairs(container:GetChildren()) do
                if t:IsA("Tool") then
                    local n = t.Name:lower()
                    if n:find("scrap") or n:find("chatarra") or n:find("metal") then
                        counts[t.Name] = (counts[t.Name] or 0) + 1
                    end
                end
            end
        end
        scanTools(lp:FindFirstChild("Backpack"))
        scanTools(lp.Character)
        for name, c in pairs(counts) do
            table.insert(found, string.format("inventario '%s' x%d", name, c))
        end
    end)
    if #found == 0 then return "(sin valores de chatarra detectables)" end
    return table.concat(found, " | ")
end

-- ==============================================================================
-- FISICAS DE VUELO Y NOCLIP (de cofres.lua)

local function firePromptOnce(prompt)
    if not prompt or not prompt:IsA("ProximityPrompt") or not prompt.Enabled then
        return false
    end
    local oldHold = prompt.HoldDuration
    local oldLos = prompt.RequiresLineOfSight
    local oldDist = prompt.MaxActivationDistance
    local fired = false
    pcall(function()
        prompt.HoldDuration = 0
        prompt.RequiresLineOfSight = false
        prompt.MaxActivationDistance = math.max(oldDist, 30)
        if fireproximityprompt then
            fireproximityprompt(prompt)
            fired = true
        end
    end)
    pcall(function()
        prompt.HoldDuration = oldHold
        prompt.RequiresLineOfSight = oldLos
        prompt.MaxActivationDistance = oldDist
    end)
    return fired
end

-- TRUCKS: salud (saltar.lua getTruckHealth) y registro persistente
-- (detectorauto.lua: Model "truck", ancla DriveSeat, dedupe por posicion)
-- ==============================================================================
local function getTruckHealth(truck)
    if not truck then return 2500, 2500, 1.0, "Sin auto" end
    local foundHP, foundMax = nil, nil
    local src = "Desconocido"

    local config = truck:FindFirstChild("Configuration", true) or truck:FindFirstChild("Config", true)
    if config then
        local h = config:GetAttribute("Health") or config:GetAttribute("HP")
        local mh = config:GetAttribute("MaxHealth") or config:GetAttribute("MaxHP")
        if type(h) == "number" then foundHP = h; src = "Config.Attr" end
        if type(mh) == "number" then foundMax = mh end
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
                    if type(val) == "number" then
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
            if foundHP then src = "MockHumanoid" end
        end
    end

    foundMax = foundMax or 2500
    foundHP = foundHP or foundMax
    local ratio = (foundMax > 0) and (foundHP / foundMax) or 1.0
    return foundHP, foundMax, ratio, src
end

-- Destruido SOLO con evidencia: atributo Dead o vida casi cero conocida.
-- Si la salud es desconocida y no hay Dead, se trata como sano (no tocar).
local function isTruckDestroyed(truck)
    if not truck then return false, "sin truck" end
    if truck:GetAttribute("Dead") == true then
        return true, "Dead=true"
    end
    local hp, maxHp, ratio, src = getTruckHealth(truck)
    if src ~= "Desconocido" and (hp <= 0 or ratio <= Config.DestroyedRatio) then
        return true, string.format("vida %s/%s (%s)", tostring(hp), tostring(maxHp), src)
    end
    return false, string.format("vida %s/%s (%s)", tostring(hp), tostring(maxHp), src)
end

-- Registro persistente: sobrevive al streaming (clave por posicion cercana).
-- state: "unknown" | "fine" (sano/suyo, ignorar) | "done" (reparado)
--        | "cooldown" (fallo, reintentar despues de cooldownUntil)
local TruckRegistry = {}

local function truckAnchor(model)
    return model:FindFirstChild("DriveSeat") or model.PrimaryPart
        or model:FindFirstChildWhichIsA("BasePart")
end

local function registerTruck(model)
    if not model or not model:IsA("Model") then return nil end
    if model.Name:lower() ~= "truck" then return nil end
    local anchor = truckAnchor(model)
    if not anchor then return nil end
    if isInsideBase(anchor.Position) then return nil end -- los de la base son suyos

    for _, entry in ipairs(TruckRegistry) do
        if entry.Model == model or (entry.LastPos - anchor.Position).Magnitude < 15 then
            entry.Model = model
            entry.Anchor = anchor
            entry.LastPos = anchor.Position
            return entry
        end
    end

    local entry = {
        Id = #TruckRegistry + 1,
        Model = model,
        Anchor = anchor,
        LastPos = anchor.Position,
        State = "unknown",
        Attempts = 0,
        CooldownUntil = 0,
        LoggedUnknown = false,
    }
    table.insert(TruckRegistry, entry)
    local destroyed, why = isTruckDestroyed(model)
    log("Truck #%d detectado en %s | destruido=%s (%s) | attrs: %s",
        entry.Id, tostring(anchor.Position), tostring(destroyed), why, attrsText(model))
    return entry
end

local function scanTrucks(fullScan)
    local structFolder = workspace:FindFirstChild("Structures")
    if structFolder then
        for _, child in ipairs(structFolder:GetChildren()) do
            pcall(registerTruck, child)
        end
    end
    if fullScan then
        -- Escaneo amplio una sola vez al cargar / manual: modelos truck cargados.
        pcall(function()
            for _, desc in ipairs(workspace:GetDescendants()) do
                if desc:IsA("Model") and desc.Name:lower() == "truck" then
                    registerTruck(desc)
                end
            end
        end)
    end
end

task.spawn(function()
    scanTrucks(true)
    workspace.DescendantAdded:Connect(function(desc)
        if desc:IsA("Model") and desc.Name:lower() == "truck" then
            task.wait(0.2)
            pcall(registerTruck, desc)
        elseif desc:IsA("VehicleSeat") and desc.Name == "DriveSeat" then
            task.wait(0.2)
            local parentModel = desc:FindFirstAncestorOfClass("Model")
            if parentModel then pcall(registerTruck, parentModel) end
        end
    end)
end)

-- Truck destruido mas cercano que toque intentar ahora (sin cooldown).
local function getNearestDestroyedTruck(currentPos, maxDist)
    local best, shortest = nil, maxDist
    local now = tick()
    for _, entry in ipairs(TruckRegistry) do
        if entry.State ~= "fine" and entry.State ~= "done" then
            if entry.State ~= "cooldown" or now >= entry.CooldownUntil then
                local model, anchor = entry.Model, entry.Anchor
                if model and model.Parent and anchor and anchor.Parent then
                    entry.LastPos = anchor.Position
                    if not isInsideBase(anchor.Position) then
                        local destroyed, why = isTruckDestroyed(model)
                        if destroyed then
                            local d = (anchor.Position - currentPos).Magnitude
                            if d <= shortest then
                                shortest = d
                                best = { Entry = entry, Model = model, Anchor = anchor, Pos = anchor.Position, Dist = d, Why = why }
                            end
                        elseif entry.State == "unknown" then
                            -- Sano o ya suyo: ignorar para siempre, sin marca.
                            entry.State = "fine"
                            log("Truck #%d sano/suyo (%s): se ignora, sin marca.", entry.Id, why)
                        end
                    end
                end
            end
        end
    end
    return best
end

-- ==============================================================================
-- REPARAR / DESBLOQUEAR TRUCK DESTRUIDO (un intento por visita, sin bucle)
-- ==============================================================================
local function logTruckSnapshot(entry, model, anchor, label)
    local hp, maxHp, ratio, src = getTruckHealth(model)
    log("--- Truck #%d %s ---", entry.Id, label)
    log("Nombre: %s | ruta: %s | posicion: %s", model.Name, model:GetFullName(), tostring(anchor.Position))
    log("Vida: %s/%s (%.0f%%, fuente %s) | Dead=%s | intentos previos=%d",
        tostring(hp), tostring(maxHp), ratio * 100, src,
        tostring(model:GetAttribute("Dead")), entry.Attempts)
    log("Atributos modelo: %s", attrsText(model))
    local config = model:FindFirstChild("Configuration", true) or model:FindFirstChild("Config", true)
    if config then
        log("Atributos %s: %s", config.Name, attrsText(config))
    end
    local seat = model:FindFirstChild("DriveSeat")
    if seat then
        log("DriveSeat: Occupant=%s | attrs: %s",
            tostring(seat.Occupant and seat.Occupant.Parent and seat.Occupant.Parent.Name or nil),
            attrsText(seat))
    end
    local promptCount = 0
    for _, desc in ipairs(model:GetDescendants()) do
        if desc:IsA("ProximityPrompt") then
            promptCount = promptCount + 1
            log("Prompt: Object='%s' Action='%s' Enabled=%s Hold=%.1f Dist=%s | padre=%s (%s)",
                tostring(desc.ObjectText), tostring(desc.ActionText), tostring(desc.Enabled),
                desc.HoldDuration, tostring(desc.MaxActivationDistance),
                desc.Parent and desc.Parent:GetFullName() or "?",
                desc.Parent and desc.Parent.ClassName or "?")
        end
    end
    if promptCount == 0 then log("Prompts: ninguno en el truck") end
    log("Chatarra detectable: %s", scrapSnapshot())
end

-- Prompts del truck que parezcan reparar/desbloquear/usar.
-- Se excluyen los de sentarse/manejar (DriveSeat) para no subirse al truck.
local function getTruckActionPrompts(model)
    local result = {}
    for _, desc in ipairs(model:GetDescendants()) do
        if desc:IsA("ProximityPrompt") and desc.Enabled then
            local text = ((desc.ObjectText or "") .. " " .. (desc.ActionText or "")):lower()
            local parentName = desc.Parent and desc.Parent.Name:lower() or ""
            local isSeat = parentName:find("seat") or text:find("sit") or text:find("drive")
                or text:find("sentar") or text:find("manejar") or text:find("enter")
            local isAction = text:find("repair") or text:find("repar")
                or text:find("unlock") or text:find("desbloq")
                or text:find("fix") or text:find("use") or text:find("usar")
                or text:find("build") or text:find("construir")
            if isAction and not isSeat then
                table.insert(result, desc)
            end
        end
    end
    return result
end

-- Martillo de reparacion (chatarrero.lua repairCarWithHammer, acotado en tiempo)
local function repairWithHammer(model, hardDeadline)
    local char = lp.Character
    local hum = getHumanoid()
    local bp = lp:FindFirstChild("Backpack")
    if not char or not hum or not bp then
        log("Martillo: sin personaje/humanoid/mochila")
        return false
    end
    local hammer = char:FindFirstChild("Repair Hammer") or bp:FindFirstChild("Repair Hammer")
    if not hammer then
        log("Martillo: sin 'Repair Hammer' en inventario")
        return false
    end

    local previousTool = char:FindFirstChildOfClass("Tool")
    local deadline = math.min(tick() + Config.TruckAttemptSeconds, hardDeadline or math.huge)
    local swings = 0
    while State.Running and tick() < deadline do
        local destroyed = isTruckDestroyed(model)
        if not destroyed then break end
        local repairEvent = hammer:FindFirstChild("Repair")
        if repairEvent and repairEvent:IsA("RemoteEvent") then
            pcall(function() repairEvent:FireServer() end)
        end
        if hammer.Parent == bp then
            pcall(function() hum:EquipTool(hammer) end)
            task.wait(0.04)
        end
        pcall(function() hammer:Activate() end)
        swings = swings + 1
        task.wait(0.15)
    end
    log("Martillo: %d golpes en el intento", swings)

    if previousTool and previousTool ~= hammer and previousTool.Parent == bp then
        pcall(function() hum:EquipTool(previousTool) end)
    end
    return true
end

local function truckNowRepaired(model)
    if model:GetAttribute("Dead") == true then return false end
    local _, _, ratio, src = getTruckHealth(model)
    if src == "Desconocido" then
        -- Sin lectura de vida: si ya no hay prompt de accion habilitado,
        -- probablemente quedo desbloqueado.
        return #getTruckActionPrompts(model) == 0
    end
    return ratio > Config.RepairedRatio
end

-- UNA visita = UN intento. Si falla: cooldown largo y a seguir con cofres.
local function attemptTruckRepairInner(target, hardDeadline)
    local entry, model, anchor = target.Entry, target.Model, target.Anchor
    entry.Attempts = entry.Attempts + 1
    State.TotalTruckAttempts = State.TotalTruckAttempts + 1
    State.CurrentStatus = string.format("🚚 Truck destruido #%d a %d studs: yendo a reparar...",
        entry.Id, math.floor(target.Dist))
    log("Desvio a truck #%d destruido (%s), intento %d", entry.Id, target.Why, entry.Attempts)

    -- Acercarse al costado del truck, no encima del asiento.
    local root = getRootPart()
    local approachPos = anchor.Position
    if root then
        local away = Vector3.new(root.Position.X - anchor.Position.X, 0, root.Position.Z - anchor.Position.Z)
        if away.Magnitude > 0.1 then
            approachPos = anchor.Position + away.Unit * 6
        end
    end
    local arrived = flyMoveTo3D(approachPos, Config.FlySpeed, 3.0,
        math.max(1, hardDeadline - tick()), true)
    log("Truck #%d llegada al costado: arrived=%s | quedan %.1fs del intento",
        entry.Id, tostring(arrived), math.max(0, hardDeadline - tick()))
    if not State.Running then return end
    if tick() >= hardDeadline then
        log("Truck #%d TIMEOUT duro de 20s yendo al truck: cooldown 10 min, sigo patrullando.", entry.Id)
        return
    end
    task.wait(0.3)

    if not model.Parent then
        log("Truck #%d desaparecio antes del intento; cooldown corto.", entry.Id)
        entry.State = "cooldown"
        entry.CooldownUntil = tick() + 60
        return
    end

    -- Re-verificar al llegar: si ya esta bien, no tocar nada.
    local stillDestroyed, whyNow = isTruckDestroyed(model)
    if not stillDestroyed then
        entry.State = "fine"
        log("Truck #%d ya esta bien al llegar (%s): se ignora, sin marca.", entry.Id, whyNow)
        return
    end

    logTruckSnapshot(entry, model, anchor, "ANTES del intento")
    State.CurrentStatus = string.format("🔧 Reparando truck #%d (intento %d)...", entry.Id, entry.Attempts)

    -- 1) Prompts de reparar/desbloquear/usar: una vez cada uno, maximo 3.
    local prompts = getTruckActionPrompts(model)
    log("Prompts de accion habilitados: %d", #prompts)
    for i, prompt in ipairs(prompts) do
        if i > 3 or not State.Running or tick() >= hardDeadline then
            log("Truck #%d prompts detenidos (limite/tiempo): sigo con el cierre del intento.", entry.Id)
            break
        end
        local fired = firePromptOnce(prompt)
        log("Prompt disparado: Object='%s' Action='%s' fired=%s",
            tostring(prompt.ObjectText), tostring(prompt.ActionText), tostring(fired))
        task.wait(0.6)
        if truckNowRepaired(model) then break end
    end

    -- 2) Repair Hammer unos segundos, solo si sigue destruido.
    if State.Running and tick() < hardDeadline and not truckNowRepaired(model) then
        repairWithHammer(model, hardDeadline)
    else
        log("Truck #%d sin martillo: reparado=%s | quedan %.1fs", entry.Id,
            tostring(truckNowRepaired(model)), math.max(0, hardDeadline - tick()))
    end
    task.wait(0.5)

    logTruckSnapshot(entry, model, anchor, "DESPUES del intento")

    if truckNowRepaired(model) then
        entry.State = "done"
        State.TotalTrucksRepaired = State.TotalTrucksRepaired + 1
        State.CurrentStatus = string.format("✅ Truck #%d reparado/desbloqueado. Sigo con cofres.", entry.Id)
        log("RESULTADO truck #%d: REPARADO en intento %d. No se vuelve a visitar.", entry.Id, entry.Attempts)
    else
        entry.State = "cooldown"
        entry.CooldownUntil = tick() + Config.TruckRetryCooldown
        State.CurrentStatus = string.format("⏳ Truck #%d no se pudo (¿chatarra?). Reintento en %d min; sigo con cofres.",
            entry.Id, math.floor(Config.TruckRetryCooldown / 60))
        log("RESULTADO truck #%d: FALLO en intento %d. Cooldown %ds (sin bucle). Chatarra: %s",
            entry.Id, entry.Attempts, Config.TruckRetryCooldown, scrapSnapshot())
    end
end

-- Envoltura anti-atasco: UN intento por visita, timeout duro 20s.
-- Se marca cooldown ANTES de intentar: si algo falla, errora o no progresa,
-- nunca se reintenta en bucle ni queda pegado al truck; sigue con cofres.
local function attemptTruckRepair(target)
    local entry = target.Entry
    local hardDeadline = tick() + 20
    entry.State = "cooldown"
    entry.CooldownUntil = tick() + Config.TruckRetryCooldown
    log("Truck #%d: intento unico con timeout duro 20s; cooldown pre-marcado 10 min.", entry.Id)
    local ok, err = pcall(attemptTruckRepairInner, target, hardDeadline)
    if not ok then
        log("Truck #%d ERROR en el intento: %s | cooldown 10 min, sigo patrullando.", entry.Id, tostring(err))
    end
    if entry.State ~= "done" and entry.State ~= "fine" then
        entry.State = "cooldown"
        entry.CooldownUntil = math.max(entry.CooldownUntil or 0, tick() + Config.TruckRetryCooldown)
        State.CurrentStatus = string.format("⏳ Truck #%d en cooldown 10 min. Sigo patrullando cofres.", entry.Id)
    end
    -- Despegarse del truck: subir y alejarse antes de seguir patrullando.
    local root = getRootPart()
    if State.Running and root then
        local escapePos = root.Position + Vector3.new(0, 14, 0)
        log("Truck #%d: despegandome hacia arriba para seguir patrullando.", entry.Id)
        flyMoveTo3D(escapePos, Config.FlySpeed, 3.0, 3, true)
    end
    log("Truck #%d: intento cerrado (estado=%s). Continúa la patrulla de cofres.", entry.Id, entry.State)
end


-- ==============================================================================
-- 7. BUCLE PRINCIPAL DE NAVEGACIÓN
-- ==============================================================================

local function getNearestUnvisitedChestNearby(currentPos, maxDist)
    local best = nil
    local shortest = maxDist

    for inst, data in pairs(KnownChests) do
        if inst and inst.Parent and not VisitedChests[inst] then
            if isChestModel(inst) then
                local part = data.Part
                if part and part.Parent and not isInsideBase(part.Position) then
                    local d = (part.Position - currentPos).Magnitude
                    if d <= shortest then
                        shortest = d
                        best = {
                            Instance = inst,
                            Part = part,
                            Pos = part.Position,
                            Name = data.Name,
                            Dist = d
                        }
                    end
                else
                    KnownChests[inst] = nil
                end
            else
                VisitedChests[inst] = true
            end
        end
    end

    return best
end

task.spawn(function()
    while true do
        task.wait(0.3)

        if State.Running and not State.Paused and not State.ReturningToBase then
            if not State.NoclipEnabled then
                task.wait(0.3)
                continue
            end

            local root = getRootPart()
            local myPos = root and root.Position or BaseCenter

            -- MODO SOLO TRUCKS: recorre todo el mapa escaneando solo trucks
            if State.TrucksOnlyMode then
                scanTrucks(false)
                local truckTarget = getNearestDestroyedTruck(myPos, 100000)
                if truckTarget then
                    State.CurrentStatus = string.format("🚚 SOLO TRUCKS: truck destruido a %d studs, yendo a reparar...", math.floor(truckTarget.Dist))
                    attemptTruckRepair(truckTarget)
                else
                    local waypoints = buildExplorationWaypoints()
                    if #waypoints > 0 then
                        if State.TruckPatrolStep > #waypoints then State.TruckPatrolStep = 1 end
                        local targetWp = waypoints[State.TruckPatrolStep]
                        local flatDiff = Vector3.new(targetWp.X - myPos.X, 0, targetWp.Z - myPos.Z)
                        local distToWp = flatDiff.Magnitude
                        State.CurrentStatus = string.format("🚚 SOLO TRUCKS: escaneando mapa, punto #%d/%d (%d studs)...", State.TruckPatrolStep, #waypoints, math.floor(distToWp))
                        if distToWp <= 28.0 then
                            State.TruckPatrolStep = State.TruckPatrolStep + 1
                        else
                            -- Vuela en tramos cortos para re-escanear trucks en el camino
                            local stepLen = math.min(300, distToWp)
                            local stepTarget = myPos + flatDiff.Unit * stepLen
                            stepTarget = Vector3.new(stepTarget.X, targetWp.Y, stepTarget.Z)
                            flyMoveTo3D(stepTarget, State.FlySpeed, 10.0, 12)
                        end
                    else
                        task.wait(1.0)
                    end
                end

            -- MODO FUEL
            elseif State.FuelOnlyMode then
                local fuelTarget = getNearestBaseFuelCan(myPos)
                if fuelTarget then
                    State.CurrentStatus = string.format("⛽ Yendo a galón (%d studs)...", math.floor(fuelTarget.Dist))
                    flyMoveTo3D(fuelTarget.Pos, State.FlySpeed, 2.8)

                    if PickUpRemote and fuelTarget.Instance and fuelTarget.Instance.Parent then
                        pcall(function() PickUpRemote:FireServer(fuelTarget.Instance) end)
                    end

                    PassedItemsCooldown[fuelTarget.Instance] = tick() + 10
                    State.TotalItemsCollected = State.TotalItemsCollected + 1
                else
                    State.CurrentStatus = string.format("⛽ Sin galones en radio exterior (%d studs).", State.FuelScanRadius)
                    task.wait(1.0)
                end

            -- MODO EXPEDICIÓN
            else
                scanLoadedChestsAroundPlayer()
                scanTrucks(false)

                local truckTarget = State.TrucksEnabled and getNearestDestroyedTruck(myPos, Config.TruckScanRadius) or nil
                if truckTarget then
                    attemptTruckRepair(truckTarget)
                end

                if truckTarget then
                    local rootNow = getRootPart()
                    myPos = rootNow and rootNow.Position or myPos
                    log("Tras el truck sigo patrullando cofres en el mismo ciclo.")
                end
                local nearbyChest = getNearestUnvisitedChestNearby(myPos, State.NearbyRadarRadius)

                if nearbyChest then
                    State.CurrentStatus = string.format("📦 Cofre CERRADO a %d studs: '%s'", math.floor(nearbyChest.Dist), nearbyChest.Name)
                    flyMoveTo3D(nearbyChest.Pos, State.FlySpeed, 3.5)

                    if State.Running and not State.Paused and not State.ReturningToBase then
                        State.CurrentStatus = string.format("Rebuscando '%s' (1s)...", nearbyChest.Name)
                        task.wait(State.ChestWaitTime)
                        VisitedChests[nearbyChest.Instance] = true
                        State.TotalChestsLooted = State.TotalChestsLooted + 1
                    end

                elseif State.CollectDroppedItems and getNearestLootItem(myPos, State.ItemRadarRadius) then
                    local loot = getNearestLootItem(myPos, State.ItemRadarRadius)
                    if loot then
                        State.CurrentStatus = string.format("⚡ Pasando por: '%s' (0s)...", loot.Name)
                        flyMoveTo3D(loot.Pos, State.FlySpeed, 2.8)

                        if PickUpRemote and loot.Instance and loot.Instance.Parent then
                            pcall(function() PickUpRemote:FireServer(loot.Instance) end)
                        end

                        PassedItemsCooldown[loot.Instance] = tick() + 15
                        State.TotalItemsCollected = State.TotalItemsCollected + 1
                    end

                else
                    local waypoints = buildExplorationWaypoints()
                    if #waypoints > 0 then
                        if State.PatrolStep > #waypoints then
                            if State.LoopAll then
                                State.PatrolStep = 1
                            else
                                executeReturnToBaseAndShutdown()
                                continue
                            end
                        end

                        local targetWp = waypoints[State.PatrolStep]
                        local distToWp = (Vector3.new(targetWp.X, 0, targetWp.Z) - Vector3.new(myPos.X, 0, myPos.Z)).Magnitude

                        State.CurrentStatus = string.format("🚀 Explorando hacia Punto #%d/%d (%d studs)...", State.PatrolStep, #waypoints, math.floor(distToWp))
                        local reached = flyMoveTo3D(targetWp, State.FlySpeed, 25.0)
                        if reached or distToWp <= 28.0 then
                            State.PatrolStep = State.PatrolStep + 1
                        end
                    end
                end
            end
        elseif not State.Running then
            removeAllModifications()
        end
    end
end)

-- Monitor visual de estado
task.spawn(function()
    while true do
        task.wait(0.3)
        StatusBox.Text = string.format(
            "ESTADO: %s\n" ..
            "Filtro de Basura (25 ítems): %s\n" ..
            "Modo Fuel Exterior: %s (%d-%d studs) | Solo Trucks: %s\n" ..
            "Cofres Cerrados Saqueados: %d | Ítems: %d",
            State.CurrentStatus,
            State.FilterBlacklist and "ACTIVADO" or "DESACTIVADO",
            State.FuelOnlyMode and "ACTIVADO" or "DESACTIVADO",
            BASE_SAFE_RADIUS,
            State.FuelScanRadius,
            State.TrucksOnlyMode and "ACTIVADO" or "DESACTIVADO",
            State.TotalChestsLooted,
            State.TotalItemsCollected
        )
    end
end)

-- ==============================================================================
-- AGREGADO: TELETRANSPORTADOR ZHUB EXACTO DE SPIDER (siempre activo)
-- Radio 12, pulso 0.12, entrega en base (8, 2.6, 29.4), filtros isMovableResource.
-- ==============================================================================
local ZHUB_DELIVERY_POINT = Vector3.new(8.0, 2.6, 29.4)
local zhubRecientes = {}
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
    if isFuel then return true end
    if isMetalOrScrap then return true end
    if isResource then return true end
    return false
end
local function pulseItemDirectlyToZHUBBase(targetEntity, mainPart)
    if not targetEntity or not targetEntity.Parent or not mainPart or not mainPart.Parent then return end
    if targetEntity:IsA("Model") then
        for _, p in ipairs(targetEntity:GetDescendants()) do
            if p:IsA("BasePart") then p.Anchored = false end
        end
    elseif targetEntity:IsA("BasePart") then
        targetEntity.Anchored = false
    end
    local spreadX = (math.random() - 0.5) * 4.0
    local spreadZ = (math.random() - 0.5) * 4.0
    local targetDest = ZHUB_DELIVERY_POINT + Vector3.new(spreadX, 0, spreadZ)
    local targetCF = CFrame.new(targetDest)
    if targetEntity:IsA("Model") then
        targetEntity:PivotTo(targetCF)
    else
        mainPart.CFrame = targetCF
    end
    mainPart.AssemblyLinearVelocity = Vector3.zero
    mainPart.AssemblyAngularVelocity = Vector3.zero
end
task.spawn(function()
    while true do
        task.wait(0.12)
        local root = getRootPart()
        local droppedFolder = workspace:FindFirstChild("DroppedItems")
        if droppedFolder and root then
            local myPos = root.Position
            local candidates = {}
            for _, item in ipairs(droppedFolder:GetChildren()) do
                if not (zhubRecientes[item] and tick() < zhubRecientes[item]) then
                    if isMovableResource(item) then
                        local mainPart = item:IsA("BasePart") and item or (item.PrimaryPart or item:FindFirstChildWhichIsA("BasePart"))
                        if mainPart then
                            local iPos = mainPart.Position
                            local distToMe = (iPos - myPos).Magnitude
                            local distToDelivery = (Vector3.new(iPos.X, 0, iPos.Z) - Vector3.new(ZHUB_DELIVERY_POINT.X, 0, ZHUB_DELIVERY_POINT.Z)).Magnitude
                            if distToDelivery > 45 and distToMe <= 12 then
                                table.insert(candidates, { Entity = item, Part = mainPart, Dist = distToMe })
                            end
                        end
                    end
                end
            end
            table.sort(candidates, function(a, b) return a.Dist < b.Dist end)
            local countToProcess = math.min(#candidates, 4)
            for i = 1, countToProcess do
                local c = candidates[i]
                zhubRecientes[c.Entity] = tick() + 0.15
                task.spawn(function() pulseItemDirectlyToZHUBBase(c.Entity, c.Part) end)
            end
        end
    end
end)

-- ==============================================================================
-- AGREGADO: PESTAÑA TRUCKS/LOGS dentro del mismo menú (contador + lista + logs)
-- Solo lectura del registro existente; no quita ni cambia ninguna funcion.
-- ==============================================================================
local TruckPanel = Instance.new("Frame")
TruckPanel.Name = "TruckTab"
TruckPanel.Size = UDim2.new(1, 0, 1, -36)
TruckPanel.Position = UDim2.new(0, 0, 0, 36)
TruckPanel.BackgroundColor3 = Color3.fromRGB(15, 17, 23)
TruckPanel.BorderSizePixel = 0
TruckPanel.ZIndex = 10
TruckPanel.Visible = false
TruckPanel.Parent = MainFrame
local TruckPanelCorner = Instance.new("UICorner")
TruckPanelCorner.CornerRadius = UDim.new(0, 10)
TruckPanelCorner.Parent = TruckPanel

local TruckPanelTitle = Instance.new("TextLabel")
TruckPanelTitle.Size = UDim2.new(1, 0, 0, 30)
TruckPanelTitle.BackgroundColor3 = Color3.fromRGB(24, 28, 38)
TruckPanelTitle.Text = "🚚 TRUCKS: 0 total | 0 destruidos"
TruckPanelTitle.TextColor3 = Color3.fromRGB(255, 170, 0)
TruckPanelTitle.TextSize = 12
TruckPanelTitle.Font = Enum.Font.GothamBold
TruckPanelTitle.ZIndex = 11
TruckPanelTitle.Parent = TruckPanel

local TruckPanelList = Instance.new("ScrollingFrame")
TruckPanelList.Size = UDim2.new(1, -12, 0, 240)
TruckPanelList.Position = UDim2.new(0, 6, 0, 36)
TruckPanelList.BackgroundColor3 = Color3.fromRGB(10, 12, 16)
TruckPanelList.BorderSizePixel = 0
TruckPanelList.ScrollBarThickness = 6
TruckPanelList.CanvasSize = UDim2.new(0, 0, 0, 0)
TruckPanelList.ZIndex = 11
TruckPanelList.Parent = TruckPanel

local TruckPanelText = Instance.new("TextLabel")
TruckPanelText.Size = UDim2.new(1, -8, 0, 0)
TruckPanelText.Position = UDim2.new(0, 4, 0, 2)
TruckPanelText.BackgroundTransparency = 1
TruckPanelText.TextColor3 = Color3.fromRGB(230, 240, 255)
TruckPanelText.TextSize = 11
TruckPanelText.Font = Enum.Font.Code
TruckPanelText.TextXAlignment = Enum.TextXAlignment.Left
TruckPanelText.TextYAlignment = Enum.TextYAlignment.Top
TruckPanelText.Text = "Escaneando trucks..."
TruckPanelText.ZIndex = 12
TruckPanelText.Parent = TruckPanelList

-- Logs dentro de la misma pestaña
local TruckLogTitle = Instance.new("TextLabel")
TruckLogTitle.Size = UDim2.new(1, -12, 0, 22)
TruckLogTitle.Position = UDim2.new(0, 6, 0, 282)
TruckLogTitle.BackgroundTransparency = 1
TruckLogTitle.Text = "📋 LOGS"
TruckLogTitle.TextColor3 = Color3.fromRGB(255, 170, 0)
TruckLogTitle.TextSize = 11
TruckLogTitle.Font = Enum.Font.GothamBold
TruckLogTitle.TextXAlignment = Enum.TextXAlignment.Left
TruckLogTitle.ZIndex = 11
TruckLogTitle.Parent = TruckPanel

local TruckLogList = Instance.new("ScrollingFrame")
TruckLogList.Size = UDim2.new(1, -12, 0, 108)
TruckLogList.Position = UDim2.new(0, 6, 0, 304)
TruckLogList.BackgroundColor3 = Color3.fromRGB(10, 12, 16)
TruckLogList.BorderSizePixel = 0
TruckLogList.ScrollBarThickness = 6
TruckLogList.CanvasSize = UDim2.new(0, 0, 0, 0)
TruckLogList.ZIndex = 11
TruckLogList.Parent = TruckPanel

local TruckLogText = Instance.new("TextLabel")
TruckLogText.Size = UDim2.new(1, -8, 0, 0)
TruckLogText.Position = UDim2.new(0, 4, 0, 2)
TruckLogText.BackgroundTransparency = 1
TruckLogText.TextColor3 = Color3.fromRGB(180, 255, 210)
TruckLogText.TextSize = 10
TruckLogText.Font = Enum.Font.Code
TruckLogText.TextXAlignment = Enum.TextXAlignment.Left
TruckLogText.TextYAlignment = Enum.TextYAlignment.Top
TruckLogText.Text = "Sin logs todavia."
TruckLogText.ZIndex = 12
TruckLogText.Parent = TruckLogList

local TruckCopyBtn = Instance.new("TextButton")
TruckCopyBtn.Size = UDim2.new(1, -12, 0, 28)
TruckCopyBtn.Position = UDim2.new(0, 6, 1, -34)
TruckCopyBtn.BackgroundColor3 = Color3.fromRGB(40, 130, 80)
TruckCopyBtn.Text = "📋 COPIAR DATOS"
TruckCopyBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
TruckCopyBtn.TextSize = 11
TruckCopyBtn.Font = Enum.Font.GothamBold
TruckCopyBtn.ZIndex = 11
TruckCopyBtn.Parent = TruckPanel
TruckCopyBtn.MouseButton1Click:Connect(function()
    if setclipboard then setclipboard(table.concat(LogLines, "\n")) end
    State.CurrentStatus = "Datos copiados (" .. #LogLines .. " lineas)"
end)

-- Pestañas del menú: MENÚ | TRUCKS
local function createTabBtn(text, xOffset)
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(0, 92, 0, 28)
    b.Position = UDim2.new(1, xOffset, 0, 4)
    b.BackgroundColor3 = Color3.fromRGB(45, 50, 65)
    b.Text = text
    b.TextColor3 = Color3.fromRGB(255, 255, 255)
    b.TextSize = 10
    b.Font = Enum.Font.GothamBold
    b.ZIndex = 20
    b.Parent = MainFrame
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, 6)
    c.Parent = b
    return b
end
local MenuTabBtn = createTabBtn("🏠 MENÚ", -192)
local TrucksTabBtn = createTabBtn("🚚 TRUCKS", -96)
local function showTab(trucks)
    TruckPanel.Visible = trucks
    MenuTabBtn.BackgroundColor3 = trucks and Color3.fromRGB(45, 50, 65) or Color3.fromRGB(220, 120, 20)
    TrucksTabBtn.BackgroundColor3 = trucks and Color3.fromRGB(220, 120, 20) or Color3.fromRGB(45, 50, 65)
end
MenuTabBtn.MouseButton1Click:Connect(function() showTab(false) end)
TrucksTabBtn.MouseButton1Click:Connect(function() showTab(true) end)
showTab(false)

task.spawn(function()
    while TruckPanel.Parent do
        local ok, err = pcall(function()
            local root = getRootPart()
            local myPos = root and root.Position or Vector3.zero
            local rows, destroyedCount = {}, 0
            for _, entry in ipairs(TruckRegistry) do
                local pos = entry.LastPos
                if entry.Anchor and entry.Anchor.Parent then
                    pos = entry.Anchor.Position
                    entry.LastPos = pos
                end
                local estado
                if entry.State == "done" then
                    estado = "✅ desbloqueado"
                elseif entry.Model and entry.Model.Parent and isTruckDestroyed(entry.Model) then
                    estado = "💥 destruido"
                    destroyedCount = destroyedCount + 1
                    if entry.State == "cooldown" then
                        local mins = math.max(0, math.ceil((entry.CooldownUntil - tick()) / 60))
                        estado = estado .. " (reintento en " .. mins .. " min)"
                    end
                else
                    estado = "🟢 sano"
                end
                local dist = (pos - myPos).Magnitude
                table.insert(rows, {Dist = dist, Text = string.format("#%d %s\n   📍 X=%d Z=%d | 📏 %d studs",
                    entry.Id, estado, math.floor(pos.X + 0.5), math.floor(pos.Z + 0.5), math.floor(dist + 0.5))})
            end
            table.sort(rows, function(a, b) return a.Dist < b.Dist end)
            TruckPanelTitle.Text = string.format("🚚 TRUCKS: %d total | %d destruidos", #TruckRegistry, destroyedCount)
            if #rows == 0 then
                TruckPanelText.Text = "Sin trucks detectados todavia.\nUsa RE-ESCANEAR TRUCKS."
            else
                local lines = {}
                for _, row in ipairs(rows) do table.insert(lines, row.Text) end
                TruckPanelText.Text = table.concat(lines, "\n")
            end
            local logStart = math.max(1, #LogLines - 59)
            local logSlice = {}
            for i = logStart, #LogLines do table.insert(logSlice, LogLines[i]) end
            TruckLogText.Text = #logSlice > 0 and table.concat(logSlice, "\n") or "Sin logs todavia."
            local lh = math.max(30, #logSlice * 13 + 8)
            TruckLogText.Size = UDim2.new(1, -8, 0, lh)
            TruckLogList.CanvasSize = UDim2.new(0, 0, 0, lh)
            local h = math.max(30, #rows * 30 + 8)
            TruckPanelText.Size = UDim2.new(1, -8, 0, h)
            TruckPanelList.CanvasSize = UDim2.new(0, 0, 0, h)
        end)
        if not ok then TruckPanelText.Text = "Panel trucks: " .. tostring(err) end
        task.wait(2)
    end
end)
log("Pestaña TRUCKS activa en el menú: contador, lista, logs y COPIAR DATOS.")

log("Cofres completo listo: original V5.2 + trucks destruidos + ZHUB siempre activo.")
