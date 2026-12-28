-- ==============================================================================
-- AUTO-DRAG SIMPLE: EMPUJAR / BOTAR ZANAHORIAS (UNA POR UNA)
-- ==============================================================================

local Players = game:GetService("Players")
local CoreGui = game:GetService("CoreGui")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local lp = Players.LocalPlayer

getgenv().CarrotPusherGen = (getgenv().CarrotPusherGen or 0) + 1
local MY_GEN = getgenv().CarrotPusherGen
local function isAlive()
    return getgenv().CarrotPusherGen == MY_GEN
end

local Config = {
    Active = false,          -- Empieza apagado
    ScanRadius = 15,         -- Radio alrededor de tu personaje (studs)
    LiftHeight = 3.2,        -- Altura a la que la levanta antes de soltarla/empujarla
    PushForce = 28,          -- Fuerza hacia afuera para botarla lejos de ti
    DelayPerCarrot = 0.22,   -- Pausa entre una zanahoria y la siguiente
    IgnoreCooldown = 2.0     -- Segundos antes de volver a tocar la misma zanahoria
}

local State = {
    PushedCount = 0,
    RecentlyPushed = {}
}

local function getRoot()
    local char = lp.Character
    return char and (char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Torso"))
end

local function isCarrot(item)
    if not item or not item.Parent then return false end
    local n = item.Name:lower()
    local itemType = tostring(item:GetAttribute("ItemType") or ""):lower()
    if not (n:find("carrot", 1, true) or itemType == "food") then
        return false
    end
    -- Verificar que tenga DragDetector / ItemDrag activo
    local drag = item:FindFirstChild("ItemDrag", true) or item:FindFirstChildWhichIsA("DragDetector", true)
    return drag ~= nil
end

local function getMainPart(item)
    if item:IsA("BasePart") then return item end
    return item.PrimaryPart or item:FindFirstChild("MainPart") or item:FindFirstChildWhichIsA("BasePart")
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

local function liftAndPushOneCarrot(item, part, myPos)
    if not item or not item.Parent or not part or not part.Parent then return end

    -- Dirección hacia afuera desde tu personaje
    local outXZ = Vector3.new(part.Position.X - myPos.X, 0, part.Position.Z - myPos.Z)
    local outDir = (outXZ.Magnitude > 0.2) and outXZ.Unit or Vector3.new(1, 0, 0)

    -- 1. Desanclar todas sus partes
    if item:IsA("Model") then
        for _, p in ipairs(item:GetDescendants()) do
            if p:IsA("BasePart") then p.Anchored = false end
        end
    else
        part.Anchored = false
    end

    -- 2. Levantarla ligeramente
    local liftPos = part.Position + Vector3.new(0, Config.LiftHeight, 0) + (outDir * 1.5)
    if item:IsA("Model") then
        item:PivotTo(CFrame.new(liftPos))
    else
        part.CFrame = CFrame.new(liftPos)
    end

    part.AssemblyAngularVelocity = Vector3.zero
    task.wait(0.05)

    -- 3. Soltarla aplicándole un empuje simple hacia afuera
    if item.Parent and part.Parent then
        part.AssemblyLinearVelocity = (outDir * Config.PushForce) + Vector3.new(0, 8, 0)
        State.PushedCount = State.PushedCount + 1
    end
end

-- Bucle principal (una por una)
local UICountLabel = nil
task.spawn(function()
    while isAlive() do
        if Config.Active then
            local root = getRoot()
            if root then
                local item, part = findNearestCarrot(root.Position)
                if item and part then
                    State.RecentlyPushed[item] = tick() + Config.IgnoreCooldown
                    liftAndPushOneCarrot(item, part, root.Position)
                    if UICountLabel then
                        UICountLabel.Text = string.format("Empujadas: %d | Radio: %d st | Fuerza: %d",
                            State.PushedCount, Config.ScanRadius, Config.PushForce)
                    end
                    task.wait(Config.DelayPerCarrot)
                else
                    task.wait(0.15)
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
-- INTERFAZ FLOTANTE SIMPLE (ON/OFF + RADIO + FUERZA)
-- ==============================================================================
RunService.RenderStepped:Connect(function()
    if not isAlive() then return end
    pcall(function() UserInputService.MouseIconEnabled = true end)
end)

local GuiParent = gethui and gethui() or (CoreGui:FindFirstChild("RobloxGui") or lp:WaitForChild("PlayerGui"))
local old = GuiParent:FindFirstChild("CarrotPusherGui")
if old then old:Destroy() end

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "CarrotPusherGui"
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
Panel.Size = UDim2.new(0, 260, 0, 145)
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
Title.Text = "🥕 AUTO-DRAG ZANAHORIAS"
Title.TextColor3 = Color3.fromRGB(255, 175, 65)
Title.TextSize = 11
Title.Font = Enum.Font.GothamBold
Title.TextXAlignment = Enum.TextXAlignment.Left
Title.Parent = Panel

UICountLabel = Instance.new("TextLabel")
UICountLabel.Size = UDim2.new(1, -16, 0, 20)
UICountLabel.Position = UDim2.new(0, 8, 0, 30)
UICountLabel.BackgroundTransparency = 1
UICountLabel.Text = string.format("Empujadas: 0 | Radio: %d st | Fuerza: %d", Config.ScanRadius, Config.PushForce)
UICountLabel.TextColor3 = Color3.fromRGB(210, 220, 235)
UICountLabel.TextSize = 9
UICountLabel.Font = Enum.Font.Code
UICountLabel.TextXAlignment = Enum.TextXAlignment.Left
UICountLabel.Parent = Panel

local ToggleBtn = Instance.new("TextButton")
ToggleBtn.Size = UDim2.new(1, -16, 0, 34)
ToggleBtn.Position = UDim2.new(0, 8, 0, 56)
ToggleBtn.BackgroundColor3 = Color3.fromRGB(165, 45, 45)
ToggleBtn.Text = "▶️ ENCENDER EMPUJE (OFF)"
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
        ToggleBtn.Text = "⏹️ EMPUJANDO... (ON)"
    else
        FloatBtn.BackgroundColor3 = Color3.fromRGB(165, 45, 45)
        FloatBtn.Text = "🥕\nOFF"
        ToggleBtn.BackgroundColor3 = Color3.fromRGB(165, 45, 45)
        ToggleBtn.Text = "▶️ ENCENDER EMPUJE (OFF)"
    end
end

ToggleBtn.MouseButton1Click:Connect(function()
    Config.Active = not Config.Active
    syncButtons()
end)

FloatBtn.MouseButton1Click:Connect(function()
    Config.Active = not Config.Active
    syncButtons()
end)

-- Botones rápidos para Radio
local RadMinus = Instance.new("TextButton")
RadMinus.Size = UDim2.new(0.24, -4, 0, 30)
RadMinus.Position = UDim2.new(0, 8, 0, 100)
RadMinus.BackgroundColor3 = Color3.fromRGB(45, 52, 68)
RadMinus.Text = "R -"
RadMinus.TextColor3 = Color3.fromRGB(255, 255, 255)
RadMinus.TextSize = 10
RadMinus.Font = Enum.Font.GothamBold
RadMinus.Parent = Panel
Instance.new("UICorner", RadMinus).CornerRadius = UDim.new(0, 6)

local RadPlus = Instance.new("TextButton")
RadPlus.Size = UDim2.new(0.24, -4, 0, 30)
RadPlus.Position = UDim2.new(0.24, 6, 0, 100)
RadPlus.BackgroundColor3 = Color3.fromRGB(45, 52, 68)
RadPlus.Text = "R +"
RadPlus.TextColor3 = Color3.fromRGB(255, 255, 255)
RadPlus.TextSize = 10
RadPlus.Font = Enum.Font.GothamBold
RadPlus.Parent = Panel
Instance.new("UICorner", RadPlus).CornerRadius = UDim.new(0, 6)

local FMinus = Instance.new("TextButton")
FMinus.Size = UDim2.new(0.24, -4, 0, 30)
FMinus.Position = UDim2.new(0.50, 4, 0, 100)
FMinus.BackgroundColor3 = Color3.fromRGB(45, 52, 68)
FMinus.Text = "F -"
FMinus.TextColor3 = Color3.fromRGB(255, 255, 255)
FMinus.TextSize = 10
FMinus.Font = Enum.Font.GothamBold
FMinus.Parent = Panel
Instance.new("UICorner", FMinus).CornerRadius = UDim.new(0, 6)

local FPlus = Instance.new("TextButton")
FPlus.Size = UDim2.new(0.24, -4, 0, 30)
FPlus.Position = UDim2.new(0.74, 2, 0, 100)
FPlus.BackgroundColor3 = Color3.fromRGB(45, 52, 68)
FPlus.Text = "F +"
FPlus.TextColor3 = Color3.fromRGB(255, 255, 255)
FPlus.TextSize = 10
FPlus.Font = Enum.Font.GothamBold
FPlus.Parent = Panel
Instance.new("UICorner", FPlus).CornerRadius = UDim.new(0, 6)

local function updateLabel()
    UICountLabel.Text = string.format("Empujadas: %d | Radio: %d st | Fuerza: %d",
        State.PushedCount, Config.ScanRadius, Config.PushForce)
end

RadMinus.MouseButton1Click:Connect(function() Config.ScanRadius = math.max(5, Config.ScanRadius - 2); updateLabel() end)
RadPlus.MouseButton1Click:Connect(function() Config.ScanRadius = math.min(50, Config.ScanRadius + 2); updateLabel() end)
FMinus.MouseButton1Click:Connect(function() Config.PushForce = math.max(8, Config.PushForce - 4); updateLabel() end)
FPlus.MouseButton1Click:Connect(function() Config.PushForce = math.min(80, Config.PushForce + 4); updateLabel() end)
