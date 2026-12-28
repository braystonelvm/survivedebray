-- ==============================================================================
-- AUTO-COSECHA Y APILADO ZANAHORIAS V5.4 (PC + CELULAR | ESCUDO PANEL + AUTO-PAUSA)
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
local FARM_CENTER = Vector3.new(-37.1, 3.5, -72.0)  -- Punto 1: Parcelas
local STACK_DEST  = Vector3.new(-80.6, 3.5, -107.4) -- Punto 2: Acumulación

local Config = {
    Active = false,          -- Empieza apagado
    Mode = "LANZAR",         -- "LANZAR" (fuerza hacia Punto 2) | "LLEVAR" (camina con ella)
    FarmRadius = 26,         -- Radio alrededor de Punto 1
    StackSafeRadius = 16,    -- Todo lo que esté a <= 16 st de Punto 2 ya NO se toca
    OnlyOnShelf = false,     -- false = agarra recién nacidas y las que quedaron cerca de Punto 1

    -- Ajustes de agarre y lanzamiento
    PickupRange = 13.0,
    DropRange = 8.5,
    ThrowPixels = 340,
    ThrowHoldSeconds = 0.14,
    ThrowBoostSpeed = 48,
    ThrowUpSpeed = 16,
    DelayBetweenThrows = 0.12,
    IgnoreAfterThrow = 2.2,

    -- Pausa inteligente y pánico
    PanicKey = Enum.KeyCode.X, -- Tecla de apagado total instantáneo en PC
    ManualPauseGrace = 0.85,   -- Segundos tras soltar WASD/joystick antes de reanudar
    WalkSpeedBoost = 22        -- 0 = no tocar WalkSpeed
}

local State = {
    MovedCount = 0,
    StatusText = "En espera (OFF)",
    RecentlyThrown = {},
    PatrolAngle = 0,

    -- Control de pausas automáticas
    ManualHoldUntil = 0,
    OverGui = false,
    IsMouseHeldByScript = false,
    LastMouseX = 0,
    LastMouseY = 0
}

local UIStatusLabel = nil
local UICountLabel = nil
local FloatBtn = nil
local ToggleBtn = nil
local Panel = nil

local function updateUI()
    if UIStatusLabel then
        UIStatusLabel.Text = "Estado: " .. State.StatusText
    end
    if UICountLabel then
        UICountLabel.Text = string.format("Lanzadas: %d | Campo:%dst | Fuerza:%.0f",
            State.MovedCount, Config.FarmRadius * 2, Config.ThrowBoostSpeed)
    end
end

local function isPausedNow()
    return State.OverGui or (tick() < State.ManualHoldUntil)
end

local function safeReleaseScriptMouse()
    if State.IsMouseHeldByScript then
        State.IsMouseHeldByScript = false
        pcall(function()
            VirtualInputManager:SendMouseButtonEvent(State.LastMouseX, State.LastMouseY, 0, false, game, 1)
        end)
    end
end

local function syncButtons()
    if not FloatBtn or not ToggleBtn then return end
    if Config.Active then
        FloatBtn.BackgroundColor3 = Color3.fromRGB(35, 155, 75)
        FloatBtn.Text = "🥕\nON"
        ToggleBtn.BackgroundColor3 = Color3.fromRGB(35, 155, 75)
        ToggleBtn.Text = "⏹️ APAGAR (ON) [X]"
        State.StatusText = "Buscando en Punto 1..."
    else
        safeReleaseScriptMouse()
        FloatBtn.BackgroundColor3 = Color3.fromRGB(165, 45, 45)
        FloatBtn.Text = "🥕\nV5.4"
        ToggleBtn.BackgroundColor3 = Color3.fromRGB(165, 45, 45)
        ToggleBtn.Text = "▶️ ENCENDER (OFF) [X]"
        State.StatusText = "Detenido (OFF)"
    end
    updateUI()
end

-- ==============================================================================
-- 2. DETECCIÓN DE INPUT MANUAL (PC: WASD/TECLA X | CELULAR: TOUCH EN PANTALLA)
-- ==============================================================================
local MOVE_KEYS = {
    [Enum.KeyCode.W] = true, [Enum.KeyCode.A] = true,
    [Enum.KeyCode.S] = true, [Enum.KeyCode.D] = true,
    [Enum.KeyCode.Up] = true, [Enum.KeyCode.Down] = true,
    [Enum.KeyCode.Left] = true, [Enum.KeyCode.Right] = true
}

local inputBeganConn = UserInputService.InputBegan:Connect(function(input, gp)
    if not isAlive() then return end

    -- Tecla de pánico en PC (apaga todo al instante)
    if input.KeyCode == Config.PanicKey then
        Config.Active = false
        syncButtons()
        local char = lp.Character
        local root = char and char:FindFirstChild("HumanoidRootPart")
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if hum and root then hum:MoveTo(root.Position) end
        return
    end

    if not Config.Active then return end

    -- Si el jugador mueve con WASD / flechas
    if MOVE_KEYS[input.KeyCode] then
        safeReleaseScriptMouse()
        State.ManualHoldUntil = tick() + Config.ManualPauseGrace
        State.StatusText = "⏸️ Pausa manual (WASD)..."
        updateUI()
    end

    -- En celular: si toca un botón del GUI (panel/flotante) o usa joystick
    if input.UserInputType == Enum.UserInputType.Touch then
        if gp then
            -- Tocó la interfaz (botón OFF, modo, etc.)
            safeReleaseScriptMouse()
            State.ManualHoldUntil = tick() + 0.6
        end
    end
end)

-- Mantener en pausa mientras siga sosteniendo alguna tecla de movimiento
task.spawn(function()
    while isAlive() do
        task.wait(0.12)
        if not Config.Active then continue end

        local movingManually = false
        for kc, _ in pairs(MOVE_KEYS) do
            if UserInputService:IsKeyDown(kc) then
                movingManually = true
                break
            end
        end

        if movingManually then
            safeReleaseScriptMouse()
            State.ManualHoldUntil = tick() + Config.ManualPauseGrace
            State.StatusText = "⏸️ Pausa manual (teclado)..."
            updateUI()
        end
    end
end)

-- ==============================================================================
-- 3. UTILIDADES Y DETECCIÓN DE ZANAHORIAS
-- ==============================================================================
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

local function isAlreadyAtStack(pos)
    return flatDist(pos, STACK_DEST) <= Config.StackSafeRadius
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
                    if not isAlreadyAtStack(pPos) and flatDist(pPos, FARM_CENTER) <= (Config.FarmRadius + 10) then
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
-- 4. AGARRE Y LANZAMIENTO CON ESCUDO DE PAUSA
-- ==============================================================================
local function strongThrowTowardPoint2(item, part, screenPos)
    if isPausedNow() or not Config.Active then return false end
    local cam = workspace.CurrentCamera
    if not cam or not item or not item.Parent or not part or not part.Parent then return false end

    local vp = cam.ViewportSize
    local x1 = math.clamp(math.floor(screenPos.X), 15, vp.X - 15)
    local y1 = math.clamp(math.floor(screenPos.Y), 15, vp.Y - 15)

    local toDestXZ = Vector3.new(STACK_DEST.X - part.Position.X, 0, STACK_DEST.Z - part.Position.Z)
    local dirToDest = (toDestXZ.Magnitude > 0.2) and toDestXZ.Unit or Vector3.new(-1, 0, -1).Unit

    local spDest, destOnScreen = cam:WorldToViewportPoint(STACK_DEST)
    local x2, y2
    if destOnScreen and spDest.Z > 0 then
        x2 = math.clamp(math.floor(spDest.X), 20, vp.X - 20)
        y2 = math.clamp(math.floor(spDest.Y), 20, vp.Y - 20)
    else
        local aheadPoint = part.Position + (dirToDest * 28) + Vector3.new(0, 6, 0)
        local spAhead, aheadOk = cam:WorldToViewportPoint(aheadPoint)
        if aheadOk and spAhead.Z > 0 then
            x2 = math.clamp(math.floor(spAhead.X), 20, vp.X - 20)
            y2 = math.clamp(math.floor(spAhead.Y), 20, vp.Y - 20)
        else
            x2 = math.clamp(x1, 20, vp.X - 20)
            y2 = math.clamp(y1 - Config.ThrowPixels, 20, vp.Y - 20)
        end
    end

    local dx, dy = x2 - x1, y2 - y1
    local len = math.sqrt(dx * dx + dy * dy)
    if len > Config.ThrowPixels then
        x2 = math.clamp(math.floor(x1 + (dx / len) * Config.ThrowPixels), 20, vp.X - 20)
        y2 = math.clamp(math.floor(y1 + (dy / len) * Config.ThrowPixels), 20, vp.Y - 20)
    elseif len < 50 then
        y2 = math.clamp(y1 - 180, 20, vp.Y - 20)
    end

    local reqNet = item:FindFirstChild("RequestNetworkOwnership", true)
    if reqNet and reqNet:IsA("RemoteEvent") then
        pcall(function() reqNet:FireServer(true) end)
    end

    State.LastMouseX, State.LastMouseY = x1, y1
    State.IsMouseHeldByScript = true

    pcall(function()
        VirtualInputManager:SendMouseMoveEvent(x1, y1, game)
        task.wait(0.025)
        if isPausedNow() or not Config.Active then return end
        VirtualInputManager:SendMouseButtonEvent(x1, y1, 0, true, game, 1)
        task.wait(0.04)

        local steps = 4
        for i = 1, steps do
            if isPausedNow() or not Config.Active then break end
            local alpha = i / steps
            local mx = math.floor(x1 + (x2 - x1) * alpha)
            local my = math.floor(y1 + (y2 - y1) * alpha)
            State.LastMouseX, State.LastMouseY = mx, my
            VirtualInputManager:SendMouseMoveEvent(mx, my, game)
            task.wait((Config.ThrowHoldSeconds - 0.04) / steps)
        end
    end)

    if not isPausedNow() and Config.Active and item.Parent and part.Parent then
        local hasControl = (item:GetAttribute("BeingDraggedBy") == lp.UserId) or (item:GetAttribute("OnShelf") ~= true)
        if hasControl then
            part.AssemblyLinearVelocity = (dirToDest * Config.ThrowBoostSpeed) + Vector3.new(0, Config.ThrowUpSpeed, 0)
        end
    end

    safeReleaseScriptMouse()
    if not isPausedNow() and Config.Active then
        State.MovedCount = State.MovedCount + 1
    end
    return true
end

local function pressMouseOnPart(item, part)
    if isPausedNow() or not Config.Active then return false, 0, 0 end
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

    State.LastMouseX, State.LastMouseY = x, y
    State.IsMouseHeldByScript = true
    pcall(function()
        VirtualInputManager:SendMouseMoveEvent(x, y, game)
        task.wait(0.03)
        if isPausedNow() or not Config.Active then
            safeReleaseScriptMouse()
            return
        end
        VirtualInputManager:SendMouseButtonEvent(x, y, 0, true, game, 1)
    end)
    return State.IsMouseHeldByScript, x, y
end

local function releaseMouse(item)
    safeReleaseScriptMouse()
    local reqNet = item and item:FindFirstChild("RequestNetworkOwnership", true)
    if reqNet and reqNet:IsA("RemoteEvent") then
        pcall(function() reqNet:FireServer(false) end)
    end
end

-- ==============================================================================
-- 5. BUCLE DE MOVIMIENTO CONTINUO (RESPETA PAUSAS)
-- ==============================================================================
task.spawn(function()
    while isAlive() do
        task.wait(0.18)
        if not Config.Active or Config.Mode ~= "LANZAR" or isPausedNow() then
            continue
        end

        local _, root, hum = getCharParts()
        if not root or not hum or hum.Health <= 0 then continue end

        if Config.WalkSpeedBoost > 0 and hum.WalkSpeed < Config.WalkSpeedBoost then
            hum.WalkSpeed = Config.WalkSpeedBoost
        end

        local item, part = findNearestCarrot(root.Position, Config.FarmRadius + 15, false)
        if item and part then
            if flatDist(root.Position, part.Position) > 5.0 then
                hum:MoveTo(part.Position)
            end
        else
            State.PatrolAngle = (State.PatrolAngle + 0.40) % (math.pi * 2)
            local r = Config.FarmRadius * 0.55
            local patrolPos = FARM_CENTER + Vector3.new(math.cos(State.PatrolAngle) * r, 0, math.sin(State.PatrolAngle) * r)
            hum:MoveTo(patrolPos)
        end
    end
end)

-- ==============================================================================
-- 6. BUCLE DE ACCIÓN PRINCIPAL
-- ==============================================================================
task.spawn(function()
    while isAlive() do
        if not Config.Active then
            task.wait(0.2)
            continue
        end

        if isPausedNow() then
            safeReleaseScriptMouse()
            if State.OverGui then
                State.StatusText = "🛡️ Pausa (tocando menú)..."
                updateUI()
            end
            task.wait(0.15)
            continue
        end

        local _, root, hum = getCharParts()
        if not root or not hum or hum.Health <= 0 then
            task.wait(0.25)
            continue
        end

        if Config.Mode == "LANZAR" then
            local item, part, sp = findNearestCarrot(root.Position, Config.PickupRange, true)
            if item and part and sp then
                State.RecentlyThrown[item] = tick() + Config.IgnoreAfterThrow
                State.StatusText = "💨 Lanzando con fuerza (#" .. (State.MovedCount + 1) .. ")"
                strongThrowTowardPoint2(item, part, sp)
                updateUI()
                task.wait(Config.DelayBetweenThrows)
            else
                State.StatusText = "🚶 Barriendo Punto 1..."
                updateUI()
                task.wait(0.08)
            end
        else
            local item, part = findNearestCarrot(root.Position, Config.FarmRadius + 12, false)
            if not item or not part then
                State.StatusText = "Esperando zanahorias en Punto 1..."
                updateUI()
                hum:MoveTo(FARM_CENTER)
                task.wait(0.4)
                continue
            end

            State.StatusText = "🚶 Yendo a zanahoria..."
            updateUI()
            local deadline = tick() + 8
            while isAlive() and Config.Active and not isPausedNow() and Config.Mode == "LLEVAR" and tick() < deadline and item.Parent do
                if flatDist(root.Position, part.Position) <= 9.5 then break end
                hum:MoveTo(part.Position)
                task.wait(0.1)
            end
            if isPausedNow() or not Config.Active then continue end

            local grabbed = pressMouseOnPart(item, part)
            if not grabbed then
                State.RecentlyThrown[item] = tick() + 2.0
                continue
            end

            State.StatusText = "📦 Llevando a Punto 2..."
            updateUI()
            local dropDeadline = tick() + 12
            while isAlive() and Config.Active and not isPausedNow() and Config.Mode == "LLEVAR" and tick() < dropDeadline do
                if flatDist(root.Position, STACK_DEST) <= Config.DropRange then break end
                hum:MoveTo(STACK_DEST)
                task.wait(0.1)
            end

            releaseMouse(item)
            if not isPausedNow() and Config.Active then
                State.MovedCount = State.MovedCount + 1
                State.RecentlyThrown[item] = tick() + 3.0
                updateUI()
            end
            task.wait(0.15)
        end
    end
end)

-- ==============================================================================
-- 7. INTERFAZ FLOTANTE CON ESCUDO DE ZONA (PC + CELULAR)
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

FloatBtn = Instance.new("TextButton")
FloatBtn.Size = UDim2.new(0, 56, 0, 56)
FloatBtn.Position = UDim2.new(0.04, 0, 0.55, 0)
FloatBtn.BackgroundColor3 = Color3.fromRGB(165, 45, 45)
FloatBtn.Text = "🥕\nV5.4"
FloatBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
FloatBtn.TextSize = 10
FloatBtn.Font = Enum.Font.GothamBold
FloatBtn.Active = true
FloatBtn.Draggable = true
FloatBtn.Parent = ScreenGui
Instance.new("UICorner", FloatBtn).CornerRadius = UDim.new(1, 0)

Panel = Instance.new("Frame")
Panel.Size = UDim2.new(0, 290, 0, 236)
Panel.Position = UDim2.new(0.04, 66, 0.43, 0)
Panel.BackgroundColor3 = Color3.fromRGB(18, 22, 30)
Panel.Active = true
Panel.Draggable = true
Panel.Visible = true
Panel.Parent = ScreenGui
Instance.new("UICorner", Panel).CornerRadius = UDim.new(0, 10)

-- Escudo de zona: si el mouse o dedo entra al Panel o al FloatBtn, pausa automática
local function attachGuiShield(guiObj)
    guiObj.MouseEnter:Connect(function()
        State.OverGui = true
        safeReleaseScriptMouse()
    end)
    guiObj.MouseLeave:Connect(function()
        State.OverGui = false
    end)
end
attachGuiShield(Panel)
attachGuiShield(FloatBtn)

local Title = Instance.new("TextLabel")
Title.Size = UDim2.new(1, -12, 0, 26)
Title.Position = UDim2.new(0, 8, 0, 4)
Title.BackgroundTransparency = 1
Title.Text = "🥕 APILADOR V5.4 (PC + CELULAR | [X]=STOP)"
Title.TextColor3 = Color3.fromRGB(255, 175, 65)
Title.TextSize = 10
Title.Font = Enum.Font.GothamBold
Title.TextXAlignment = Enum.TextXAlignment.Left
Title.Parent = Panel

UICountLabel = Instance.new("TextLabel")
UICountLabel.Size = UDim2.new(1, -16, 0, 18)
UICountLabel.Position = UDim2.new(0, 8, 0, 28)
UICountLabel.BackgroundTransparency = 1
UICountLabel.Text = "Lanzadas: 0 | Campo:52st | Fuerza:48"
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

ToggleBtn = Instance.new("TextButton")
ToggleBtn.Size = UDim2.new(1, -16, 0, 34)
ToggleBtn.Position = UDim2.new(0, 8, 0, 70)
ToggleBtn.BackgroundColor3 = Color3.fromRGB(165, 45, 45)
ToggleBtn.Text = "▶️ ENCENDER (OFF) [X]"
ToggleBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
ToggleBtn.TextSize = 10
ToggleBtn.Font = Enum.Font.GothamBold
ToggleBtn.Parent = Panel
Instance.new("UICorner", ToggleBtn).CornerRadius = UDim.new(0, 6)

local ModeBtn = Instance.new("TextButton")
ModeBtn.Size = UDim2.new(1, -16, 0, 30)
ModeBtn.Position = UDim2.new(0, 8, 0, 110)
ModeBtn.BackgroundColor3 = Color3.fromRGB(205, 115, 30)
ModeBtn.Text = "🔀 MODO: LANZAR (FUERZA A PUNTO 2)"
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
        ModeBtn.Text = "🔀 MODO: LANZAR (FUERZA A PUNTO 2)"
    end
    updateUI()
end)

local ShelfBtn = Instance.new("TextButton")
ShelfBtn.Size = UDim2.new(1, -16, 0, 26)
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

ToggleBtn.MouseButton1Click:Connect(function() Config.Active = not Config.Active; syncButtons() end)
FloatBtn.MouseButton1Click:Connect(function() Config.Active = not Config.Active; syncButtons() end)

local function mkSmallBtn(text, y, xScale, xOff, onClick)
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(0.49, -10, 0, 24)
    b.Position = UDim2.new(xScale, xOff, 0, y)
    b.BackgroundColor3 = Color3.fromRGB(45, 52, 68)
    b.Text = text
    b.TextColor3 = Color3.fromRGB(255, 255, 255)
    b.TextSize = 9
    b.Font = Enum.Font.GothamBold
    b.Parent = Panel
    Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
    b.MouseButton1Click:Connect(onClick)
end

mkSmallBtn("Campo -4st", 178, 0, 8, function() Config.FarmRadius = math.max(10, Config.FarmRadius - 2); updateUI() end)
mkSmallBtn("Campo +4st", 178, 0.51, 2, function() Config.FarmRadius = math.min(50, Config.FarmRadius + 2); updateUI() end)
mkSmallBtn("Fuerza -8",  206, 0, 8, function() Config.ThrowBoostSpeed = math.max(16, Config.ThrowBoostSpeed - 8); updateUI() end)
mkSmallBtn("Fuerza +8",  206, 0.51, 2, function() Config.ThrowBoostSpeed = math.min(96, Config.ThrowBoostSpeed + 8); updateUI() end)
