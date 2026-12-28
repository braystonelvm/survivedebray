-- ==============================================================================
-- LABORATORIO ANTI-HUNDIMIENTO DE AUTO V1 (3 MODOS INDEPENDIENTES)
-- Sin alterar velocidad, suspensión ni llantas del vehículo
-- ==============================================================================

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CoreGui = game:GetService("CoreGui")
local UserInputService = game:GetService("UserInputService")
local lp = Players.LocalPlayer

getgenv().AntiSinkLabGen = (getgenv().AntiSinkLabGen or 0) + 1
local MY_GEN = getgenv().AntiSinkLabGen
local function isAlive()
    return getgenv().AntiSinkLabGen == MY_GEN
end

-- ==============================================================================
-- 1. CONFIGURACIÓN Y ESTADO
-- ==============================================================================
local Config = {
    ModeZombieNoCollide = false, -- Modo 1: CanCollide=false (manteniendo CanTouch=true) en zombies
    ModeSafetyFloor = false,     -- Modo 2: Plataforma invisible debajo de la pista
    ModeAbyssRescue = false,     -- Modo 3: Triple Pivot automático solo si Y < AbyssY

    FloorY = -6,                 -- Altura del piso invisible (studs)
    FloorSize = 1800,            -- Tamaño de la losa invisible (X y Z)
    FloorVisibleDebug = false,   -- true = la ves translúcida para comprobar dónde queda

    AbyssY = -12,                -- Si el auto baja de esta altura, se rescata una sola vez
    ZombieScanRadius = 90        -- Radio alrededor de ti para quitar colisión a zombies
}

local State = {
    SafetyFloorPart = nil,
    TouchedZombies = {},         -- Guarda estado original CanCollide para restaurar al apagar
    RescuesCount = 0,
    LastRescueTick = 0
}

local function getCharParts()
    local char = lp.Character
    local root = char and (char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Torso"))
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    return char, root, hum
end

local function getCurrentVehicle()
    local _, _, hum = getCharParts()
    if hum and hum.SeatPart and hum.SeatPart:IsA("VehicleSeat") then
        local seat = hum.SeatPart
        local current = seat
        local topModel = seat:FindFirstAncestorOfClass("Model")
        while current and current ~= workspace do
            if current:IsA("Model") then
                topModel = current
                local pName = current.Parent and current.Parent.Name:lower() or ""
                if current.Parent == workspace or pName == "structures" or pName == "vehicles" or pName == "map" then
                    return current, seat
                end
            end
            current = current.Parent
        end
        return topModel, seat
    end
    return nil, nil
end

-- ==============================================================================
-- 2. MODO 1: ZOMBIES SIN COLISIÓN (CanCollide = false, CanTouch = true)
-- ==============================================================================
local function restoreZombieCollisions()
    for part, origVal in pairs(State.TouchedZombies) do
        if part and part.Parent then
            pcall(function() part.CanCollide = origVal end)
        end
    end
    table.clear(State.TouchedZombies)
end

task.spawn(function()
    while isAlive() do
        task.wait(0.25)
        if not Config.ModeZombieNoCollide then
            if next(State.TouchedZombies) ~= nil then
                restoreZombieCollisions()
            end
            continue
        end

        local char, root = getCharParts()
        if not root then continue end

        local myPos = root.Position
        local folder = workspace:FindFirstChild("Characters") or workspace

        for _, ent in ipairs(folder:GetChildren()) do
            if ent:IsA("Model") and ent ~= char and not Players:GetPlayerFromCharacter(ent) then
                local hum = ent:FindFirstChildOfClass("Humanoid")
                local eRoot = ent:FindFirstChild("HumanoidRootPart") or ent.PrimaryPart
                if hum and eRoot and (eRoot.Position - myPos).Magnitude <= Config.ZombieScanRadius then
                    for _, p in ipairs(ent:GetDescendants()) do
                        if p:IsA("BasePart") then
                            if State.TouchedZombies[p] == nil then
                                State.TouchedZombies[p] = p.CanCollide
                            end
                            p.CanCollide = false
                            p.CanTouch = true
                        end
                    end
                end
            end
        end
    end
end)

-- ==============================================================================
-- 3. MODO 2: PISO INVISIBLE DE RESCATE DEBAJO DE LA PISTA
-- ==============================================================================
local function destroySafetyFloor()
    if State.SafetyFloorPart and State.SafetyFloorPart.Parent then
        State.SafetyFloorPart:Destroy()
    end
    State.SafetyFloorPart = nil
end

local function syncSafetyFloor()
    if not Config.ModeSafetyFloor then
        destroySafetyFloor()
        return
    end

    if not State.SafetyFloorPart or not State.SafetyFloorPart.Parent then
        local p = Instance.new("Part")
        p.Name = "AntiSinkSafetyFloor_Lab"
        p.Anchored = true
        p.CanCollide = true
        p.CanTouch = false
        p.CanQuery = false
        p.CastShadow = false
        p.Material = Enum.Material.ForceField
        p.Color = Color3.fromRGB(0, 210, 255)
        p.Size = Vector3.new(Config.FloorSize, 2, Config.FloorSize)
        p.Position = Vector3.new(0, Config.FloorY, 0)
        p.Transparency = Config.FloorVisibleDebug and 0.72 or 1
        p.Parent = workspace
        State.SafetyFloorPart = p
    else
        State.SafetyFloorPart.Position = Vector3.new(0, Config.FloorY, 0)
        State.SafetyFloorPart.Transparency = Config.FloorVisibleDebug and 0.72 or 1
    end
end

-- ==============================================================================
-- 4. MODO 3: RESCATE AUTOMÁTICO SOLO SI CAE AL ABISMO (Y < AbyssY)
-- ==============================================================================
local function executeOneShotAbyssRescue(car, seat)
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
    local flatLook = Vector3.new(cf.LookVector.X, 0, cf.LookVector.Z)
    flatLook = (flatLook.Magnitude > 0.1) and flatLook.Unit or Vector3.new(0, 0, 1)

    local targetPos = Vector3.new(cf.Position.X, 4.5, cf.Position.Z)
    pcall(function()
        car:PivotTo(CFrame.lookAt(targetPos, targetPos + flatLook))
    end)
    zeroVel()
    State.RescuesCount = State.RescuesCount + 1
end

local UIStatusLabel = nil
task.spawn(function()
    while isAlive() do
        task.wait(0.2)
        local car, seat = getCurrentVehicle()
        if Config.ModeAbyssRescue and car and seat then
            local pos = (car.PrimaryPart and car.PrimaryPart.Position) or seat.Position
            if pos.Y < Config.AbyssY and (tick() - State.LastRescueTick) >= 2.0 then
                State.LastRescueTick = tick()
                executeOneShotAbyssRescue(car, seat)
            end
        end

        if UIStatusLabel then
            local _, root = getCharParts()
            local yStr = root and string.format("%.1f", root.Position.Y) or "N/A"
            UIStatusLabel.Text = string.format("Tu Y: %s | Piso Y: %d | Rescates: %d", yStr, Config.FloorY, State.RescuesCount)
        end
    end
end)

-- ==============================================================================
-- 5. INTERFAZ FLOTANTE DE PRUEBAS
-- ==============================================================================
RunService.RenderStepped:Connect(function()
    if not isAlive() then return end
    pcall(function() UserInputService.MouseIconEnabled = true end)
end)

local GuiParent = gethui and gethui() or (CoreGui:FindFirstChild("RobloxGui") or lp:WaitForChild("PlayerGui"))
local oldGui = GuiParent:FindFirstChild("AntiSinkLabGui")
if oldGui then oldGui:Destroy() end

local sg = Instance.new("ScreenGui")
sg.Name = "AntiSinkLabGui"
sg.ResetOnSpawn = false
sg.Parent = GuiParent

local FloatBtn = Instance.new("TextButton")
FloatBtn.Size = UDim2.new(0, 52, 0, 52)
FloatBtn.Position = UDim2.new(0.04, 0, 0.30, 0)
FloatBtn.BackgroundColor3 = Color3.fromRGB(0, 145, 195)
FloatBtn.Text = "🧪\nAUTO"
FloatBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
FloatBtn.TextSize = 10
FloatBtn.Font = Enum.Font.GothamBold
FloatBtn.Active = true
FloatBtn.Draggable = true
FloatBtn.Parent = sg
Instance.new("UICorner", FloatBtn).CornerRadius = UDim.new(1, 0)

local Panel = Instance.new("Frame")
Panel.Size = UDim2.new(0, 295, 0, 240)
Panel.Position = UDim2.new(0.04, 62, 0.28, 0)
Panel.BackgroundColor3 = Color3.fromRGB(16, 20, 28)
Panel.Active = true
Panel.Draggable = true
Panel.Visible = true
Panel.Parent = sg
Instance.new("UICorner", Panel).CornerRadius = UDim.new(0, 10)

local Title = Instance.new("TextLabel")
Title.Size = UDim2.new(1, -12, 0, 26)
Title.Position = UDim2.new(0, 8, 0, 4)
Title.BackgroundTransparency = 1
Title.Text = "🧪 LAB ANTI-HUNDIMIENTO (3 MODOS)"
Title.TextColor3 = Color3.fromRGB(0, 230, 255)
Title.TextSize = 10
Title.Font = Enum.Font.GothamBold
Title.TextXAlignment = Enum.TextXAlignment.Left
Title.Parent = Panel

UIStatusLabel = Instance.new("TextLabel")
UIStatusLabel.Size = UDim2.new(1, -16, 0, 18)
UIStatusLabel.Position = UDim2.new(0, 8, 0, 28)
UIStatusLabel.BackgroundTransparency = 1
UIStatusLabel.Text = "Tu Y: N/A | Piso Y: -6 | Rescates: 0"
UIStatusLabel.TextColor3 = Color3.fromRGB(210, 225, 240)
UIStatusLabel.TextSize = 9
UIStatusLabel.Font = Enum.Font.Code
UIStatusLabel.TextXAlignment = Enum.TextXAlignment.Left
UIStatusLabel.Parent = Panel

local function mkToggle(y, textOff, textOn, getVal, setVal)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1, -16, 0, 34)
    btn.Position = UDim2.new(0, 8, 0, y)
    btn.BackgroundColor3 = Color3.fromRGB(48, 54, 68)
    btn.Text = textOff
    btn.TextColor3 = Color3.fromRGB(255, 255, 255)
    btn.TextSize = 9
    btn.Font = Enum.Font.GothamBold
    btn.Parent = Panel
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)

    btn.MouseButton1Click:Connect(function()
        local newVal = not getVal()
        setVal(newVal)
        btn.BackgroundColor3 = newVal and Color3.fromRGB(30, 150, 80) or Color3.fromRGB(48, 54, 68)
        btn.Text = newVal and textOn or textOff
    end)
    return btn
end

-- MODO 1
mkToggle(52,
    "1️⃣ Zombies Sin Colisión: OFF",
    "1️⃣ Zombies Sin Colisión: ON (CanTouch=true)",
    function() return Config.ModeZombieNoCollide end,
    function(v) Config.ModeZombieNoCollide = v; if not v then restoreZombieCollisions() end end
)

-- MODO 2
mkToggle(92,
    "2️⃣ Piso Invisible Bajo Pista: OFF",
    "2️⃣ Piso Invisible Bajo Pista: ON",
    function() return Config.ModeSafetyFloor end,
    function(v) Config.ModeSafetyFloor = v; syncSafetyFloor() end
)

-- MODO 3
mkToggle(132,
    "3️⃣ Rescate Solo en Abismo (Y<-12): OFF",
    "3️⃣ Rescate Solo en Abismo (Y<-12): ON",
    function() return Config.ModeAbyssRescue end,
    function(v) Config.ModeAbyssRescue = v end
)

-- Controles del Piso Invisible (Ver/Ocultar + Subir/Bajar Y)
local function mkMiniBtn(text, xScale, xOff, wScale, wOff, y, onClick)
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(wScale, wOff, 0, 28)
    b.Position = UDim2.new(xScale, xOff, 0, y)
    b.BackgroundColor3 = Color3.fromRGB(38, 46, 62)
    b.Text = text
    b.TextColor3 = Color3.fromRGB(255, 255, 255)
    b.TextSize = 9
    b.Font = Enum.Font.GothamBold
    b.Parent = Panel
    Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
    b.MouseButton1Click:Connect(onClick)
    return b
end

mkMiniBtn("Piso Y -1", 0.00, 8,  0.32, -6, 174, function()
    Config.FloorY = Config.FloorY - 1
    syncSafetyFloor()
end)
mkMiniBtn("Piso Y +1", 0.34, 4,  0.32, -6, 174, function()
    Config.FloorY = Config.FloorY + 1
    syncSafetyFloor()
end)

local VisBtn
VisBtn = mkMiniBtn("Ver Piso: OFF", 0.68, 0, 0.32, -8, 174, function()
    Config.FloorVisibleDebug = not Config.FloorVisibleDebug
    VisBtn.BackgroundColor3 = Config.FloorVisibleDebug and Color3.fromRGB(0, 125, 175) or Color3.fromRGB(38, 46, 62)
    VisBtn.Text = Config.FloorVisibleDebug and "Ver Piso: ON" or "Ver Piso: OFF"
    syncSafetyFloor()
end)

-- Botón para limpiar y cerrar todo rápido
local CleanBtn = Instance.new("TextButton")
CleanBtn.Size = UDim2.new(1, -16, 0, 24)
CleanBtn.Position = UDim2.new(0, 8, 0, 208)
CleanBtn.BackgroundColor3 = Color3.fromRGB(145, 45, 50)
CleanBtn.Text = "🧹 Restaurar Todo (Zombies + Borrar Piso)"
CleanBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
CleanBtn.TextSize = 9
CleanBtn.Font = Enum.Font.GothamBold
CleanBtn.Parent = Panel
Instance.new("UICorner", CleanBtn).CornerRadius = UDim.new(0, 6)

CleanBtn.MouseButton1Click:Connect(function()
    Config.ModeZombieNoCollide = false
    Config.ModeSafetyFloor = false
    Config.ModeAbyssRescue = false
    restoreZombieCollisions()
    destroySafetyFloor()
end)

FloatBtn.MouseButton1Click:Connect(function()
    Panel.Visible = not Panel.Visible
end)
