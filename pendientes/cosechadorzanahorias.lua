-- ==============================================================================
-- AUTO-REPULSIÓN DE ZANAHORIAS V3 (FÍSICA PURA + OWNERSHIP CONFIRMADO, SIN CFRAME)
-- ==============================================================================

local Players = game:GetService("Players")
local CoreGui = game:GetService("CoreGui")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local lp = Players.LocalPlayer

getgenv().CarrotRepelV3Gen = (getgenv().CarrotRepelV3Gen or 0) + 1
local MY_GEN = getgenv().CarrotRepelV3Gen
local function isAlive()
    return getgenv().CarrotRepelV3Gen == MY_GEN
end

local Config = {
    Active = false,          -- Empieza apagado
    ScanRadius = 14,         -- Radio alrededor de ti (studs)
    PushSpeed = 32,          -- Fuerza horizontal de repulsión hacia afuera
    UpSpeed = 14,            -- Impulso hacia arriba para que despegue del piso/estante
    DelayPerCarrot = 0.25,   -- Pausa entre zanahorias
    IgnoreCooldown = 2.0     -- Segundos antes de volver a empujar la misma
}

local State = {
    PushedCount = 0,
    RejectedCount = 0,
    RecentlyPushed = {}
}

local function getRoot()
    local char = lp.Character
    return char and (char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Torso"))
end

local function getMainPart(item)
    if item:IsA("BasePart") then return item end
    return item.PrimaryPart or item:FindFirstChild("MainPart") or item:FindFirstChildWhichIsA("BasePart")
end

local function isCarrot(item)
    if not item or not item.Parent then return false end
    local n = item.Name:lower()
    local itemType = tostring(item:GetAttribute("ItemType") or ""):lower()
    if not (n:find("carrot", 1, true) or itemType == "food") then
        return false
    end
    return item:FindFirstChild("RequestNetworkOwnership", true) ~= nil
        or item:FindFirstChild("ItemDrag", true) ~= nil
end

local function findNearestCarrot(myPos)
    local dropped = workspace:FindFirstChild("DroppedItems")
    if not dropped then return nil, nil end

    local now = tick()
    local bestItem, bestPart = nil, nil
    local shortest = Config.ScanRadius

    for _, item in ipairs(dropped:GetChildren()) do
        if not (State.RecentlyPushed[item] and now < State.RecentlyPushed[item]) then
            if isCarrot(item) then
                local part = getMainPart(item)
                if part then
                    local dist = (part.Position - myPos).Magnitude
                    if dist <= shortest then
                        shortest = dist
                        bestItem = item
                        bestPart = part
                    end
                end
            end
        end
    end
    return bestItem, bestPart
end

local function repelCarrotReal(item, part, myPos)
    if not item or not item.Parent or not part or not part.Parent then return false end

    local reqNet = item:FindFirstChild("RequestNetworkOwnership", true)
    if reqNet and reqNet:IsA("RemoteEvent") then
        pcall(function() reqNet:FireServer(true) end)
        task.wait(0.05)
        pcall(function() reqNet:FireServer() end)
    end

    -- Esperar confirmación REAL del servidor (BeingDraggedBy o pérdida de OnShelf)
    local gotOwnership = false
    local waitStart = tick()
    while (tick() - waitStart) < 0.35 and item.Parent do
        if item:GetAttribute("BeingDraggedBy") == lp.UserId or item:GetAttribute("OnShelf") ~= true then
            gotOwnership = true
            break
        end
        task.wait(0.03)
    end

    if not gotOwnership then
        State.RejectedCount = State.RejectedCount + 1
        return false
    end

    -- Dirección de repulsión (alejarla de tu personaje en horizontal)
    local outXZ = Vector3.new(part.Position.X - myPos.X, 0, part.Position.Z - myPos.Z)
    local outDir = (outXZ.Magnitude > 0.2) and outXZ.Unit or Vector3.new(1, 0, 0)

    -- Aplicar SOLO física (sin CFrame / sin PivotTo) para que replique a todos
    local targetVel = (outDir * Config.PushSpeed) + Vector3.new(0, Config.UpSpeed, 0)
    if item:IsA("Model") then
        for _, p in ipairs(item:GetDescendants()) do
            if p:IsA("BasePart") then
                p.Anchored = false
                p.AssemblyLinearVelocity = targetVel
                p.AssemblyAngularVelocity = Vector3.zero
            end
        end
    else
        part.Anchored = false
        part.AssemblyLinearVelocity = targetVel
        part.AssemblyAngularVelocity = Vector3.zero
    end

    -- Empujón extra durante 0.12s con VectorForce/velocidad para que no quede flotando
    local holdEnd = tick() + 0.12
    while tick() < holdEnd and item.Parent and part.Parent do
        part.AssemblyLinearVelocity = targetVel
        RunService.Heartbeat:Wait()
    end

    -- Soltar ownership para que caiga naturalmente en el servidor
    if reqNet and reqNet:IsA("RemoteEvent") then
        pcall(function() reqNet:FireServer(false) end)
    end

    State.PushedCount = State.PushedCount + 1
    return true
end

-- Bucle principal
local UICountLabel = nil
local function updateLabel()
    if UICountLabel then
        UICountLabel.Text = string.format("Repelidas: %d | SinOwn: %d | R:%d F:%d",
            State.PushedCount, State.RejectedCount, Config.ScanRadius, Config.PushSpeed)
    end
end

task.spawn(function()
    while isAlive() do
        if Config.Active then
            local root = getRoot()
            if root then
                local item, part = findNearestCarrot(root.Position)
                if item and part then
                    State.RecentlyPushed[item] = tick() + Config.IgnoreCooldown
                    repelCarrotReal(item, part, root.Position)
                    updateLabel()
                    task.wait(Config.DelayPerCarrot)
                else
                    task.wait(0.16)
                end
            else
                task.wait(0.25)
            end
        else
            task.wait(0.2)
        end
    end
end)

-- ==============================================================================
-- INTERFAZ FLOTANTE SIMPLE
-- ==============================================================================
RunService.RenderStepped:Connect(function()
    if not isAlive() then return end
    pcall(function() UserInputService.MouseIconEnabled = true end)
end)

local GuiParent = gethui and gethui() or (CoreGui:FindFirstChild("RobloxGui") or lp:WaitForChild("PlayerGui"))
for _, oldName in ipairs({"CarrotPusherGui", "CarrotPusherV2Gui", "CarrotRepelV3Gui"}) do
    local old = GuiParent:FindFirstChild(oldName)
    if old then old:Destroy() end
end

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "CarrotRepelV3Gui"
ScreenGui.ResetOnSpawn = false
ScreenGui.Parent = GuiParent

local FloatBtn = Instance.new("TextButton")
FloatBtn.Size = UDim2.new(0, 56, 0, 56)
FloatBtn.Position = UDim2.new(0.04, 0, 0.55, 0)
FloatBtn.BackgroundColor3 = Color3.fromRGB(165, 45, 45)
FloatBtn.Text = "🥕\nOFF"
FloatBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
FloatBtn.TextSize = 11
FloatBtn.Font = Enum.Font.GothamBold
FloatBtn.Active = true
FloatBtn.Draggable = true
FloatBtn.Parent = ScreenGui
Instance.new("UICorner", FloatBtn).CornerRadius = UDim.new(1, 0)

local Panel = Instance.new("Frame")
Panel.Size = UDim2.new(0, 270, 0, 145)
Panel.Position = UDim2.new(0.04, 66, 0.50, 0)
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
Title.Text = "🥕 REPULSIÓN FÍSICA ZANAHORIAS V3"
Title.TextColor3 = Color3.fromRGB(255, 175, 65)
Title.TextSize = 10
Title.Font = Enum.Font.GothamBold
Title.TextXAlignment = Enum.TextXAlignment.Left
Title.Parent = Panel

UICountLabel = Instance.new("TextLabel")
UICountLabel.Size = UDim2.new(1, -16, 0, 20)
UICountLabel.Position = UDim2.new(0, 8, 0, 28)
UICountLabel.BackgroundTransparency = 1
UICountLabel.Text = string.format("Repelidas: 0 | SinOwn: 0 | R:%d F:%d", Config.ScanRadius, Config.PushSpeed)
UICountLabel.TextColor3 = Color3.fromRGB(210, 220, 235)
UICountLabel.TextSize = 9
UICountLabel.Font = Enum.Font.Code
UICountLabel.TextXAlignment = Enum.TextXAlignment.Left
UICountLabel.Parent = Panel

local ToggleBtn = Instance.new("TextButton")
ToggleBtn.Size = UDim2.new(1, -16, 0, 34)
ToggleBtn.Position = UDim2.new(0, 8, 0, 52)
ToggleBtn.BackgroundColor3 = Color3.fromRGB(165, 45, 45)
ToggleBtn.Text = "▶️ ENCENDER REPULSIÓN (OFF)"
ToggleBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
ToggleBtn.TextSize = 10
ToggleBtn.Font = Enum.Font.GothamBold
ToggleBtn.Parent = Panel
Instance.new("UICorner", ToggleBtn).CornerRadius = UDim.new(0, 6)

local function syncButtons()
    if Config.Active then
        FloatBtn.BackgroundColor3 = Color3.fromRGB(35, 155, 75)
        FloatBtn.Text = "🥕\nON"
        ToggleBtn.BackgroundColor3 = Color3.fromRGB(35, 155, 75)
        ToggleBtn.Text = "⏹️ REPELIENDO... (ON)"
    else
        FloatBtn.BackgroundColor3 = Color3.fromRGB(165, 45, 45)
        FloatBtn.Text = "🥕\nOFF"
        ToggleBtn.BackgroundColor3 = Color3.fromRGB(165, 45, 45)
        ToggleBtn.Text = "▶️ ENCENDER REPULSIÓN (OFF)"
    end
end

ToggleBtn.MouseButton1Click:Connect(function() Config.Active = not Config.Active; syncButtons() end)
FloatBtn.MouseButton1Click:Connect(function() Config.Active = not Config.Active; syncButtons() end)

local function mkSmallBtn(text, xScale, xOff, onClick)
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(0.24, -4, 0, 32)
    b.Position = UDim2.new(xScale, xOff, 0, 96)
    b.BackgroundColor3 = Color3.fromRGB(45, 52, 68)
    b.Text = text
    b.TextColor3 = Color3.fromRGB(255, 255, 255)
    b.TextSize = 10
    b.Font = Enum.Font.GothamBold
    b.Parent = Panel
    Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
    b.MouseButton1Click:Connect(onClick)
end

mkSmallBtn("R -", 0.00, 8, function() Config.ScanRadius = math.max(5, Config.ScanRadius - 2); updateLabel() end)
mkSmallBtn("R +", 0.24, 6, function() Config.ScanRadius = math.min(50, Config.ScanRadius + 2); updateLabel() end)
mkSmallBtn("F -", 0.50, 4, function() Config.PushSpeed = math.max(10, Config.PushSpeed - 4); updateLabel() end)
mkSmallBtn("F +", 0.74, 2, function() Config.PushSpeed = math.min(80, Config.PushSpeed + 4); updateLabel() end)
