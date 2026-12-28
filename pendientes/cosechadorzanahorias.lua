-- ==============================================================================
-- AUTO-COSECHA Y APILADO REAL DE ZANAHORIAS V5.1 (MODO LLEVAR / MODO LANZAR)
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
local FARM_CENTER = Vector3.new(-37.1, 3.5, -72.0)  -- Centro de tus parcelas (~40 studs ancho)
local STACK_DEST  = Vector3.new(-80.6, 3.5, -107.4) -- Lugar donde se acumulan

local Config = {
    Active = false,          -- Empieza apagado
    Mode = "LLEVAR",         -- "LLEVAR" (camina hasta la pila) | "LANZAR" (arrastre rápido hacia la pila)
    FarmRadius = 24,         -- Radio de búsqueda desde FARM_CENTER (cubre ~48 studs de ancho)
    OnlyOnShelf = true,      -- Solo zanahorias recién crecidas en parcela (OnShelf=true)
    PickupRange = 9.5,       -- Distancia para agarrar la zanahoria
    DropRange = 8.5,         -- Distancia para soltarla en la pila (modo LLEVAR)
    ThrowPixels = 260,       -- Distancia del arrastre rápido en pantalla (modo LANZAR)
    ThrowHoldSeconds = 0.16, -- Duración del arrastre rápido (modo LANZAR)
    DelayAfterDrop = 0.25    -- Pausa breve tras soltar/lanzar
}

local State = {
    MovedCount = 0,
    StatusText = "En espera (OFF)",
    RecentlyFailed = {}
}

local UIStatusLabel = nil
local UICountLabel = nil

local function updateUI()
    if UIStatusLabel then
        UIStatusLabel.Text = "Estado: " .. State.StatusText
    end
    if UICountLabel then
        UICountLabel.Text = string.format("Movidas: %d | Campo: %dst | OnShelf: %s",
            State.MovedCount, Config.FarmRadius * 2, Config.OnlyOnShelf and "SI" or "NO")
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
-- 2. DETECCIÓN DE ZANAHORIAS EN LAS PARCELAS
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

local function findNextCarrotInField(myPos)
    local dropped = workspace:FindFirstChild("DroppedItems")
    if not dropped then return nil, nil end

    local now = tick()
    local bestItem, bestPart = nil, nil
    local shortestToMe = math.huge

    for _, item in ipairs(dropped:GetChildren()) do
        if not (State.RecentlyFailed[item] and now < State.RecentlyFailed[item]) then
            if isFarmCarrot(item) then
                local part = getMainPart(item)
                if part then
                    local pPos = part.Position
                    if flatDist(pPos, FARM_CENTER) <= Config.FarmRadius then
                        local dMe = flatDist(pPos, myPos)
                        if dMe < shortestToMe then
                            shortestToMe = dMe
                            bestItem = item
                            bestPart = part
                        end
                    end
                end
            end
        end
    end

    return bestItem, bestPart
end

-- ==============================================================================
-- 3. MOVIMIENTO CAMINANDO (CON SALTO SI ALGO ESTORBA)
-- ==============================================================================
local function walkTo(dest, stopDist, maxSecs)
    local _, root, hum = getCharParts()
    if not root or not hum then return false end

    local deadline = tick() + (maxSecs or 12)
    local lastPos = root.Position
    local lastProgress = tick()

    while isAlive() and Config.Active and tick() < deadline do
        if not root.Parent or hum.Health <= 0 then return false end
        local d = flatDist(root.Position, dest)
        if d <= stopDist then
            hum:MoveTo(root.Position)
            return true
        end

        hum:MoveTo(dest)

        if flatDist(root.Position, lastPos) >= 0.8 then
            lastPos = root.Position
            lastProgress = tick()
        elseif (tick() - lastProgress) >= 0.9 then
            hum.Jump = true
            lastProgress = tick()
        end

        task.wait(0.12)
    end

    return flatDist(root.Position, dest) <= (stopDist + 1.5)
end

-- ==============================================================================
-- 4. CONTROL DE MOUSE REAL (AGARRAR / LANZAR / SOLTAR)
-- ==============================================================================
local function pressMouseOnPart(item, part)
    local cam = workspace.CurrentCamera
    if not cam or not part or not part.Parent then return false, 0, 0 end

    local sp, onScreen = cam:WorldToViewportPoint(part.Position)
    if not onScreen or sp.Z <= 0 then
        local _, root = getCharParts()
        if root then
            cam.CFrame = CFrame.lookAt(cam.CFrame.Position, part.Position)
            task.wait(0.05)
            sp, onScreen = cam:WorldToViewportPoint(part.Position)
        end
    end

    if not onScreen or sp.Z <= 0 then
        return false, 0, 0
    end

    local x, y = math.floor(sp.X), math.floor(sp.Y)

    local reqNet = item:FindFirstChild("RequestNetworkOwnership", true)
    if reqNet and reqNet:IsA("RemoteEvent") then
        pcall(function() reqNet:FireServer(true) end)
    end

    pcall(function()
        VirtualInputManager:SendMouseMoveEvent(x, y, game)
        task.wait(0.04)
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

-- Modo LANZAR: arrastra rápido desde la posición de la zanahoria hacia la proyección de STACK_DEST
local function throwDragTowardStack(x1, y1, item)
    local cam = workspace.CurrentCamera
    if not cam then
        releaseMouse(x1, y1, item)
        return
    end

    local vp = cam.ViewportSize
    local spDest, destOnScreen = cam:WorldToViewportPoint(STACK_DEST)
    local x2, y2

    if destOnScreen and spDest.Z > 0 then
        x2 = math.clamp(math.floor(spDest.X), 20, vp.X - 20)
        y2 = math.clamp(math.floor(spDest.Y), 20, vp.Y - 20)
    else
        -- Si la pila está fuera de cámara, arrastra hacia arriba/adelante en dirección a la pila
        cam.CFrame = CFrame.lookAt(cam.CFrame.Position, STACK_DEST)
        task.wait(0.04)
        spDest = cam:WorldToViewportPoint(STACK_DEST)
        x2 = math.clamp(math.floor(spDest.X), 20, vp.X - 20)
        y2 = math.clamp(math.floor(spDest.Y), 20, vp.Y - 20)
    end

    -- Limitar al máximo de ThrowPixels para un gesto limpio
    local dx, dy = x2 - x1, y2 - y1
    local len = math.sqrt(dx * dx + dy * dy)
    if len > Config.ThrowPixels then
        x2 = math.clamp(math.floor(x1 + (dx / len) * Config.ThrowPixels), 20, vp.X - 20)
        y2 = math.clamp(math.floor(y1 + (dy / len) * Config.ThrowPixels), 20, vp.Y - 20)
    elseif len < 40 then
        y2 = math.clamp(y1 - 120, 20, vp.Y - 20)
    end

    local steps = 4
    pcall(function()
        for i = 1, steps do
            local alpha = i / steps
            local mx = math.floor(x1 + (x2 - x1) * alpha)
            local my = math.floor(y1 + (y2 - y1) * alpha)
            VirtualInputManager:SendMouseMoveEvent(mx, my, game)
            task.wait(Config.ThrowHoldSeconds / steps)
        end
    end)

    releaseMouse(x2, y2, item)
end

-- ==============================================================================
-- 5. BUCLE PRINCIPAL (SOPORTA MODO LLEVAR Y MODO LANZAR)
-- ==============================================================================
task.spawn(function()
    while isAlive() do
        if not Config.Active then
            task.wait(0.25)
            continue
        end

        local _, root, hum = getCharParts()
        if not root or not hum or hum.Health <= 0 then
            task.wait(0.3)
            continue
        end

        local item, part = findNextCarrotInField(root.Position)
        if not item or not part then
            State.StatusText = "Esperando nuevas zanahorias en parcelas..."
            updateUI()
            if flatDist(root.Position, FARM_CENTER) > 12 then
                walkTo(FARM_CENTER, 8, 10)
            end
            task.wait(0.4)
            continue
        end

        -- 1. Caminar hasta la zanahoria
        State.StatusText = "🚶 Yendo a zanahoria en parcela..."
        updateUI()
        local reached = walkTo(part.Position, Config.PickupRange, 10)
        if not reached or not Config.Active or not item.Parent or not part.Parent then
            State.RecentlyFailed[item] = tick() + 3.0
            continue
        end

        -- 2. Agarrar con clic real
        State.StatusText = "✊ Agarrando zanahoria..."
        updateUI()
        local grabbed, mx, my = pressMouseOnPart(item, part)
        if not grabbed then
            State.RecentlyFailed[item] = tick() + 2.5
            task.wait(0.15)
            continue
        end

        task.wait(0.10)

        -- 3. Ejecutar según el modo seleccionado
        if Config.Mode == "LANZAR" then
            State.StatusText = "💨 Lanzando hacia la pila..."
            updateUI()
            throwDragTowardStack(mx, my, item)
        else
            State.StatusText = "📦 Llevando caminando a la pila..."
            updateUI()
            walkTo(STACK_DEST, Config.DropRange, 14)
            releaseMouse(mx, my, item)
        end

        State.MovedCount = State.MovedCount + 1
        State.RecentlyFailed[item] = tick() + 4.0
        State.StatusText = "✅ Listo (#" .. State.MovedCount .. " | " .. Config.Mode .. ")"
        updateUI()

        task.wait(Config.DelayAfterDrop)
    end
end)

-- ==============================================================================
-- 6. INTERFAZ FLOTANTE CON SELECTOR DE MODO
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
FloatBtn.Text = "🥕\nV5.1"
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
Title.Text = "🥕 APILADOR DE ZANAHORIAS V5.1"
Title.TextColor3 = Color3.fromRGB(255, 175, 65)
Title.TextSize = 11
Title.Font = Enum.Font.GothamBold
Title.TextXAlignment = Enum.TextXAlignment.Left
Title.Parent = Panel

UICountLabel = Instance.new("TextLabel")
UICountLabel.Size = UDim2.new(1, -16, 0, 18)
UICountLabel.Position = UDim2.new(0, 8, 0, 28)
UICountLabel.BackgroundTransparency = 1
UICountLabel.Text = "Movidas: 0 | Campo: 48st | OnShelf: SI"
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

-- Selector de modo: LLEVAR (caminando) vs LANZAR (arrastre rápido)
local ModeBtn = Instance.new("TextButton")
ModeBtn.Size = UDim2.new(1, -16, 0, 30)
ModeBtn.Position = UDim2.new(0, 8, 0, 110)
ModeBtn.BackgroundColor3 = Color3.fromRGB(120, 75, 180)
ModeBtn.Text = "🔀 MODO: LLEVAR (CAMINAR A LA PILA)"
ModeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
ModeBtn.TextSize = 9
ModeBtn.Font = Enum.Font.GothamBold
ModeBtn.Parent = Panel
Instance.new("UICorner", ModeBtn).CornerRadius = UDim.new(0, 6)

ModeBtn.MouseButton1Click:Connect(function()
    if Config.Mode == "LLEVAR" then
        Config.Mode = "LANZAR"
        ModeBtn.BackgroundColor3 = Color3.fromRGB(205, 115, 30)
        ModeBtn.Text = "🔀 MODO: LANZAR (ARRASTRE RÁPIDO)"
    else
        Config.Mode = "LLEVAR"
        ModeBtn.BackgroundColor3 = Color3.fromRGB(120, 75, 180)
        ModeBtn.Text = "🔀 MODO: LLEVAR (CAMINAR A LA PILA)"
    end
    updateUI()
end)

local ShelfBtn = Instance.new("TextButton")
ShelfBtn.Size = UDim2.new(1, -16, 0, 28)
ShelfBtn.Position = UDim2.new(0, 8, 0, 146)
ShelfBtn.BackgroundColor3 = Color3.fromRGB(35, 115, 155)
ShelfBtn.Text = "📦 SOLO OnShelf=true (Parcela): ON"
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
        ToggleBtn.Text = "⏹️ APILANDO... (ON)"
        State.StatusText = "Buscando zanahorias..."
    else
        FloatBtn.BackgroundColor3 = Color3.fromRGB(165, 45, 45)
        FloatBtn.Text = "🥕\nV5.1"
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
