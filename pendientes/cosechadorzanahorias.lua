-- ==============================================================================
-- AUTO-COSECHA Y APILADO REAL DE ZANAHORIAS V5.2 (RÁFAGA EN MOVIMIENTO)
-- ==============================================================================

local Players = game:GetService("Players")
local CoreGui = game:GetService("CoreGui")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local VirtualInputManager = game:GetService("VirtualInputManager")
local lp = Players.LocalPlayer

getgenv().CarrotStackV5Gen = (getgenv().CarrotStackV5Gen or 0) + 1
local MY_GEN = getgenv().CarrotStackV5Gen
local function isAlive()
    return getgenv().CarrotStackV5Gen == MY_GEN
end

-- ==============================================================================
-- 1. COORDENADAS Y CONFIGURACIÓN
-- ==============================================================================
local FARM_CENTER = Vector3.new(-37.1, 3.5, -72.0)  -- Centro de tus parcelas
local STACK_DEST  = Vector3.new(-80.6, 3.5, -107.4) -- Lugar donde se acumulan

local Config = {
    Active = false,          -- Empieza apagado
    Mode = "LANZAR",         -- "LANZAR" (ráfaga en movimiento) | "LLEVAR" (camina con una a la pila)
    FarmRadius = 26,         -- Radio de búsqueda desde FARM_CENTER
    OnlyOnShelf = false,     -- false = empuja TODAS (las recién crecidas y las desparramadas)
    PickupRange = 13.5,      -- Alcance para agarrar/lanzar sin tener que frenar encima
    DropRange = 8.5,         -- Distancia para soltarla en la pila (modo LLEVAR)
    ThrowPixels = 280,       -- Distancia del arrastre en pantalla (modo LANZAR)
    ThrowHoldSeconds = 0.05, -- Gesto rápido de lanzamiento (~0.05s)
    DelayBetweenThrows = 0.06, -- Pausa mínima entre lanzamientos en ráfaga
    IgnoreAfterThrow = 0.9,  -- Tiempo antes de volver a empujar la misma zanahoria en la siguiente pasada
    WalkSpeedBoost = 22      -- Opcional: velocidad extra leve mientras barre el campo (0 = no tocar)
}

local State = {
    MovedCount = 0,
    StatusText = "En espera (OFF)",
    RecentlyThrown = {},
    CurrentWalkTarget = nil,
    PatrolAngle = 0
}

local UIStatusLabel = nil
local UICountLabel = nil

local function updateUI()
    if UIStatusLabel then
        UIStatusLabel.Text = "Estado: " .. State.StatusText
    end
    if UICountLabel then
        UICountLabel.Text = string.format("Movidas: %d | Campo: %dst | OnShelf: %s",
            State.MovedCount, Config.FarmRadius * 2, Config.OnlyOnShelf and "SI" or "NO (TODAS)")
    end
end

local function flatDist(a, b)
    local dx = a.X - b.X
    local dz = a.Z - b.Z
    return math.sqrt(dx * dx + dz * dz)
end

local function getCharParts()
    local char = lp.Character
    local root = char and (char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Torso"))
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    return char, root, hum
end

local function getMainPart(item)
    if item:IsA("BasePart") then return item end
    return item.PrimaryPart or item:FindFirstChild("MainPart") or item:FindFirstChildWhichIsA("BasePart")
end

-- ==============================================================================
-- 2. DETECCIÓN DE ZANAHORIAS (TODAS O SOLO OnShelf)
-- ==============================================================================
local function isFarmCarrot(item)
    if not item or not item.Parent then return false end
    local n = item.Name:lower()
    local itemType = tostring(item:GetAttribute("ItemType") or ""):lower()
    if not (n:find("carrot", 1, true) or itemType == "food") then
        return false
    end
    if Config.OnlyOnShelf and item:GetAttribute("OnShelf") ~= true then
        return false
    end
    return item:FindFirstChild("ItemDrag", true) ~= nil
end

-- Ignorar las que ya llegaron cerca de la pila de destino
local function isAlreadyAtStack(pos)
    return flatDist(pos, STACK_DEST) <= 12.0
end

local function findNearestCarrot(myPos, maxDistFromMe, requireOnScreen)
    local dropped = workspace:FindFirstChild("DroppedItems")
    local cam = workspace.CurrentCamera
    if not dropped then return nil, nil, nil end

    local now = tick()
    local bestItem, bestPart, bestScreen = nil, nil, nil
    local shortest = maxDistFromMe or math.huge

    for _, item in ipairs(dropped:GetChildren()) do
        if not (State.RecentlyThrown[item] and now < State.RecentlyThrown[item]) then
            if isFarmCarrot(item) then
                local part = getMainPart(item)
                if part then
                    local pPos = part.Position
                    if not isAlreadyAtStack(pPos) and flatDist(pPos, FARM_CENTER) <= (Config.FarmRadius + 18) then
                        local dMe = flatDist(pPos, myPos)
                        if dMe <= shortest then
                            if requireOnScreen and cam then
                                local sp, onScreen = cam:WorldToViewportPoint(pPos)
                                if onScreen and sp.Z > 0 then
                                    shortest = dMe
                                    bestItem = item
                                    bestPart = part
                                    bestScreen = Vector2.new(sp.X, sp.Y)
                                end
                            else
                                shortest = dMe
                                bestItem = item
                                bestPart = part
                            end
                        end
                    end
                end
            end
        end
    end

    return bestItem, bestPart, bestScreen
end

-- ==============================================================================
-- 3. CONTROL DE MOUSE REAL (RÁFAGA 2 PASOS PARA LANZAR)
-- ==============================================================================
local function fastThrowCarrot(item, part, screenPos)
    local cam = workspace.CurrentCamera
    if not cam or not item or not item.Parent or not part or not part.Parent then return false end

    local vp = cam.ViewportSize
    local x1 = math.clamp(math.floor(screenPos.X), 15, vp.X - 15)
    local y1 = math.clamp(math.floor(screenPos.Y), 15, vp.Y - 15)

    local spDest, destOnScreen = cam:WorldToViewportPoint(STACK_DEST)
    local x2, y2
    if destOnScreen and spDest.Z > 0 then
        x2 = math.clamp(math.floor(spDest.X), 20, vp.X - 20)
        y2 = math.clamp(math.floor(spDest.Y), 20, vp.Y - 20)
    else
        -- Si la pila no se ve en pantalla, empuja hacia arriba/adelante en dirección a la pila
        x2 = math.clamp(x1, 20, vp.X - 20)
        y2 = math.clamp(y1 - Config.ThrowPixels, 20, vp.Y - 20)
    end

    local dx, dy = x2 - x1, y2 - y1
    local len = math.sqrt(dx * dx + dy * dy)
    if len > Config.ThrowPixels then
        x2 = math.clamp(math.floor(x1 + (dx / len) * Config.ThrowPixels), 20, vp.X - 20)
        y2 = math.clamp(math.floor(y1 + (dy / len) * Config.ThrowPixels), 20, vp.Y - 20)
    elseif len < 40 then
        y2 = math.clamp(y1 - 140, 20, vp.Y - 20)
    end

    -- Pedir ownership en paralelo para ayudar al servidor
    local reqNet = item:FindFirstChild("RequestNetworkOwnership", true)
    if reqNet and reqNet:IsA("RemoteEvent") then
        pcall(function() reqNet:FireServer(true) end)
    end

    pcall(function()
        VirtualInputManager:SendMouseMoveEvent(x1, y1, game)
        VirtualInputManager:SendMouseButtonEvent(x1, y1, 0, true, game, 1)
        task.wait(Config.ThrowHoldSeconds * 0.5)
        VirtualInputManager:SendMouseMoveEvent(math.floor((x1 + x2) * 0.5), math.floor((y1 + y2) * 0.5), game)
        task.wait(Config.ThrowHoldSeconds * 0.5)
        VirtualInputManager:SendMouseMoveEvent(x2, y2, game)
        VirtualInputManager:SendMouseButtonEvent(x2, y2, 0, false, game, 1)
    end)

    State.MovedCount = State.MovedCount + 1
    return true
end

local function pressMouseOnPart(item, part)
    local cam = workspace.CurrentCamera
    if not cam or not part or not part.Parent then return false, 0, 0 end

    local sp, onScreen = cam:WorldToViewportPoint(part.Position)
    if not onScreen or sp.Z <= 0 then
        cam.CFrame = CFrame.lookAt(cam.CFrame.Position, part.Position)
        task.wait(0.04)
        sp, onScreen = cam:WorldToViewportPoint(part.Position)
    end
    if not onScreen or sp.Z <= 0 then return false, 0, 0 end

    local x, y = math.floor(sp.X), math.floor(sp.Y)
    local reqNet = item:FindFirstChild("RequestNetworkOwnership", true)
    if reqNet and reqNet:IsA("RemoteEvent") then
        pcall(function() reqNet:FireServer(true) end)
    end
    pcall(function()
        VirtualInputManager:SendMouseMoveEvent(x, y, game)
        task.wait(0.03)
        VirtualInputManager:SendMouseButtonEvent(x, y, 0, true, game, 1)
    end)
    return true, x, y
end

local function releaseMouse(x, y, item)
    pcall(function()
        VirtualInputManager:SendMouseButtonEvent(x, y, 0, false, game, 1)
    end)
    local reqNet = item and item:FindFirstChild("RequestNetworkOwnership", true)
    if reqNet and reqNet:IsA("RemoteEvent") then
        pcall(function() reqNet:FireServer(false) end)
    end
end

-- ==============================================================================
-- 4. BUCLE DE MOVIMIENTO CONTINUO (BARRIDO CONSTANTE POR EL CAMPO)
-- ==============================================================================
task.spawn(function()
    while isAlive() do
        task.wait(0.15)
        if not Config.Active or Config.Mode ~= "LANZAR" then
            continue
        end

        local _, root, hum = getCharParts()
        if not root or not hum or hum.Health <= 0 then continue end

        if Config.WalkSpeedBoost > 0 and hum.WalkSpeed < Config.WalkSpeedBoost then
            hum.WalkSpeed = Config.WalkSpeedBoost
        end

        -- Buscar la zanahoria más cercana para ir caminando hacia ella sin detenerse
        local item, part = findNearestCarrot(root.Position, Config.FarmRadius + 20, false)
        if item and part then
            local targetPos = part.Position
            hum:MoveTo(targetPos)
        else
            -- Si no ve ninguna nueva en ese instante, sigue patrullando en círculo por las parcelas
            State.PatrolAngle = (State.PatrolAngle + 0.35) % (math.pi * 2)
            local r = Config.FarmRadius * 0.55
            local patrolPos = FARM_CENTER + Vector3.new(math.cos(State.PatrolAngle) * r, 0, math.sin(State.PatrolAngle) * r)
            hum:MoveTo(patrolPos)
        end
    end
end)

-- ==============================================================================
-- 5. BUCLE DE ACCIÓN (RÁFAGA EN LANZAR / CAMINATA EN LLEVAR)
-- ==============================================================================
task.spawn(function()
    while isAlive() do
        if not Config.Active then
            task.wait(0.2)
            continue
        end

        local _, root, hum = getCharParts()
        if not root or not hum or hum.Health <= 0 then
            task.wait(0.25)
            continue
        end

        if Config.Mode == "LANZAR" then
            -- Ráfaga rápida sin frenar al personaje
            local item, part, sp = findNearestCarrot(root.Position, Config.PickupRange, true)
            if item and part and sp then
                State.RecentlyThrown[item] = tick() + Config.IgnoreAfterThrow
                State.StatusText = "⚡ Ráfaga lanzando (#" .. (State.MovedCount + 1) .. ")"
                fastThrowCarrot(item, part, sp)
                updateUI()
                task.wait(Config.DelayBetweenThrows)
            else
                State.StatusText = "🚶 Caminando y barriendo campo..."
                updateUI()
                task.wait(0.08)
            end
        else
            -- Modo LLEVAR: camina a la zanahoria -> agarra -> camina a la pila -> suelta
            local item, part = findNearestCarrot(root.Position, Config.FarmRadius + 15, false)
            if not item or not part then
                State.StatusText = "Esperando zanahorias..."
                updateUI()
                hum:MoveTo(FARM_CENTER)
                task.wait(0.4)
                continue
            end

            State.StatusText = "🚶 Yendo a zanahoria..."
            updateUI()
            local deadline = tick() + 8
            while isAlive() and Config.Active and Config.Mode == "LLEVAR" and tick() < deadline and item.Parent do
                if flatDist(root.Position, part.Position) <= 9.5 then break end
                hum:MoveTo(part.Position)
                task.wait(0.1)
            end

            local grabbed, mx, my = pressMouseOnPart(item, part)
            if not grabbed then
                State.RecentlyThrown[item] = tick() + 1.8
                continue
            end

            State.StatusText = "📦 Llevando a la pila..."
            updateUI()
            local dropDeadline = tick() + 12
            while isAlive() and Config.Active and Config.Mode == "LLEVAR" and tick() < dropDeadline do
                if flatDist(root.Position, STACK_DEST) <= Config.DropRange then break end
                hum:MoveTo(STACK_DEST)
                task.wait(0.1)
            end

            releaseMouse(mx, my, item)
            State.MovedCount = State.MovedCount + 1
            State.RecentlyThrown[item] = tick() + 3.0
            updateUI()
            task.wait(0.15)
        end
    end
end)

-- ==============================================================================
-- 6. INTERFAZ FLOTANTE
-- ==============================================================================
RunService.RenderStepped:Connect(function()
    if not isAlive() then return end
    pcall(function() UserInputService.MouseIconEnabled = true end)
end)

local GuiParent = gethui and gethui() or (CoreGui:FindFirstChild("RobloxGui") or lp:WaitForChild("PlayerGui"))
for _, oldName in ipairs({"CarrotPusherGui", "CarrotPusherV2Gui", "CarrotRepelV3Gui", "CarrotDragV4Gui", "CarrotStackV5Gui"}) do
    local old = GuiParent:FindFirstChild(oldName)
    if old then old:Destroy() end
end

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "CarrotStackV5Gui"
ScreenGui.ResetOnSpawn = false
ScreenGui.Parent = GuiParent

local FloatBtn = Instance.new("TextButton")
FloatBtn.Size = UDim2.new(0, 56, 0, 56)
FloatBtn.Position = UDim2.new(0.04, 0, 0.55, 0)
FloatBtn.BackgroundColor3 = Color3.fromRGB(165, 45, 45)
FloatBtn.Text = "🥕\nV5.2"
FloatBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
FloatBtn.TextSize = 10
FloatBtn.Font = Enum.Font.GothamBold
FloatBtn.Active = true
FloatBtn.Draggable = true
FloatBtn.Parent = ScreenGui
Instance.new("UICorner", FloatBtn).CornerRadius = UDim.new(1, 0)

local Panel = Instance.new("Frame")
Panel.Size = UDim2.new(0, 290, 0, 210)
Panel.Position = UDim2.new(0.04, 66, 0.45, 0)
Panel.BackgroundColor3 = Color3.fromRGB(18, 22, 30)
Panel.Active = true
Panel.Draggable = true
Panel.Visible = true
Panel.Parent = ScreenGui
Instance.new("UICorner", Panel).CornerRadius = UDim.new(0, 10)

local Title = Instance.new("TextLabel")
Title.Size = UDim2.new(1, -12, 0, 26)
Title.Position = UDim2.new(0, 8, 0, 4)
Title.BackgroundTransparency = 1
Title.Text = "🥕 APILADOR ZANAHORIAS V5.2 (RÁFAGA)"
Title.TextColor3 = Color3.fromRGB(255, 175, 65)
Title.TextSize = 10
Title.Font = Enum.Font.GothamBold
Title.TextXAlignment = Enum.TextXAlignment.Left
Title.Parent = Panel

UICountLabel = Instance.new("TextLabel")
UICountLabel.Size = UDim2.new(1, -16, 0, 18)
UICountLabel.Position = UDim2.new(0, 8, 0, 28)
UICountLabel.BackgroundTransparency = 1
UICountLabel.Text = "Movidas: 0 | Campo: 52st | OnShelf: NO (TODAS)"
UICountLabel.TextColor3 = Color3.fromRGB(210, 220, 235)
UICountLabel.TextSize = 9
UICountLabel.Font = Enum.Font.Code
UICountLabel.TextXAlignment = Enum.TextXAlignment.Left
UICountLabel.Parent = Panel

UIStatusLabel = Instance.new("TextLabel")
UIStatusLabel.Size = UDim2.new(1, -16, 0, 18)
UIStatusLabel.Position = UDim2.new(0, 8, 0, 46)
UIStatusLabel.BackgroundTransparency = 1
UIStatusLabel.Text = "Estado: En espera (OFF)"
UIStatusLabel.TextColor3 = Color3.fromRGB(0, 255, 180)
UIStatusLabel.TextSize = 9
UIStatusLabel.Font = Enum.Font.Code
UIStatusLabel.TextXAlignment = Enum.TextXAlignment.Left
UIStatusLabel.Parent = Panel

local ToggleBtn = Instance.new("TextButton")
ToggleBtn.Size = UDim2.new(1, -16, 0, 34)
ToggleBtn.Position = UDim2.new(0, 8, 0, 70)
ToggleBtn.BackgroundColor3 = Color3.fromRGB(165, 45, 45)
ToggleBtn.Text = "▶️ ENCENDER APILADOR (OFF)"
ToggleBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
ToggleBtn.TextSize = 10
ToggleBtn.Font = Enum.Font.GothamBold
ToggleBtn.Parent = Panel
Instance.new("UICorner", ToggleBtn).CornerRadius = UDim.new(0, 6)

local ModeBtn = Instance.new("TextButton")
ModeBtn.Size = UDim2.new(1, -16, 0, 30)
ModeBtn.Position = UDim2.new(0, 8, 0, 110)
ModeBtn.BackgroundColor3 = Color3.fromRGB(205, 115, 30)
ModeBtn.Text = "🔀 MODO: LANZAR (RÁFAGA EN MOVIMIENTO)"
ModeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
ModeBtn.TextSize = 9
ModeBtn.Font = Enum.Font.GothamBold
ModeBtn.Parent = Panel
Instance.new("UICorner", ModeBtn).CornerRadius = UDim.new(0, 6)

ModeBtn.MouseButton1Click:Connect(function()
    if Config.Mode == "LANZAR" then
        Config.Mode = "LLEVAR"
        ModeBtn.BackgroundColor3 = Color3.fromRGB(120, 75, 180)
        ModeBtn.Text = "🔀 MODO: LLEVAR (CAMINAR A LA PILA)"
    else
        Config.Mode = "LANZAR"
        ModeBtn.BackgroundColor3 = Color3.fromRGB(205, 115, 30)
        ModeBtn.Text = "🔀 MODO: LANZAR (RÁFAGA EN MOVIMIENTO)"
    end
    updateUI()
end)

local ShelfBtn = Instance.new("TextButton")
ShelfBtn.Size = UDim2.new(1, -16, 0, 28)
ShelfBtn.Position = UDim2.new(0, 8, 0, 146)
ShelfBtn.BackgroundColor3 = Color3.fromRGB(65, 72, 88)
ShelfBtn.Text = "📦 SOLO OnShelf=true: OFF (TODAS)"
ShelfBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
ShelfBtn.TextSize = 9
ShelfBtn.Font = Enum.Font.GothamBold
ShelfBtn.Parent = Panel
Instance.new("UICorner", ShelfBtn).CornerRadius = UDim.new(0, 6)

ShelfBtn.MouseButton1Click:Connect(function()
    Config.OnlyOnShelf = not Config.OnlyOnShelf
    ShelfBtn.BackgroundColor3 = Config.OnlyOnShelf and Color3.fromRGB(35, 115, 155) or Color3.fromRGB(65, 72, 88)
    ShelfBtn.Text = Config.OnlyOnShelf and "📦 SOLO OnShelf=true (Parcela): ON" or "📦 SOLO OnShelf=true: OFF (TODAS)"
    updateUI()
end)

local function syncButtons()
    if Config.Active then
        FloatBtn.BackgroundColor3 = Color3.fromRGB(35, 155, 75)
        FloatBtn.Text = "🥕\nON"
        ToggleBtn.BackgroundColor3 = Color3.fromRGB(35, 155, 75)
        ToggleBtn.Text = "⏹️ BARRIENDO... (ON)"
        State.StatusText = "Iniciando barrido..."
    else
        FloatBtn.BackgroundColor3 = Color3.fromRGB(165, 45, 45)
        FloatBtn.Text = "🥕\nV5.2"
        ToggleBtn.BackgroundColor3 = Color3.fromRGB(165, 45, 45)
        ToggleBtn.Text = "▶️ ENCENDER APILADOR (OFF)"
        State.StatusText = "Detenido (OFF)"
    end
    updateUI()
end

ToggleBtn.MouseButton1Click:Connect(function() Config.Active = not Config.Active; syncButtons() end)
FloatBtn.MouseButton1Click:Connect(function() Config.Active = not Config.Active; syncButtons() end)

local RMinus = Instance.new("TextButton")
RMinus.Size = UDim2.new(0.49, -10, 0, 26)
RMinus.Position = UDim2.new(0, 8, 0, 179)
RMinus.BackgroundColor3 = Color3.fromRGB(45, 52, 68)
RMinus.Text = "Campo -4st"
RMinus.TextColor3 = Color3.fromRGB(255, 255, 255)
RMinus.TextSize = 9
RMinus.Font = Enum.Font.GothamBold
RMinus.Parent = Panel
Instance.new("UICorner", RMinus).CornerRadius = UDim.new(0, 6)

local RPlus = Instance.new("TextButton")
RPlus.Size = UDim2.new(0.49, -10, 0, 26)
RPlus.Position = UDim2.new(0.51, 2, 0, 179)
RPlus.BackgroundColor3 = Color3.fromRGB(45, 52, 68)
RPlus.Text = "Campo +4st"
RPlus.TextColor3 = Color3.fromRGB(255, 255, 255)
RPlus.TextSize = 9
RPlus.Font = Enum.Font.GothamBold
RPlus.Parent = Panel
Instance.new("UICorner", RPlus).CornerRadius = UDim.new(0, 6)

RMinus.MouseButton1Click:Connect(function() Config.FarmRadius = math.max(10, Config.FarmRadius - 2); updateUI() end)
RPlus.MouseButton1Click:Connect(function() Config.FarmRadius = math.min(50, Config.FarmRadius + 2); updateUI() end)
