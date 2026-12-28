-- ==============================================================================
-- AUTO-DRAG ZANAHORIAS V2 (CON RequestNetworkOwnership REAL DEL SERVIDOR)
-- ==============================================================================

local Players = game:GetService("Players")
local CoreGui = game:GetService("CoreGui")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local lp = Players.LocalPlayer

getgenv().CarrotPusherV2Gen = (getgenv().CarrotPusherV2Gen or 0) + 1
local MY_GEN = getgenv().CarrotPusherV2Gen
local function isAlive()
    return getgenv().CarrotPusherV2Gen == MY_GEN
end

local Config = {
    Active = false,          -- Empieza apagado
    OnlyOnShelf = true,      -- Priorizar/mover solo las que siguen en OnShelf=true (opcional)
    ScanRadius = 15,         -- Radio alrededor de tu personaje (studs)
    LiftHeight = 2.6,        -- Altura a la que la levanta
    PushForce = 24,          -- Fuerza de empuje hacia afuera al soltarla
    DelayPerCarrot = 0.28,   -- Pausa entre zanahorias
    IgnoreCooldown = 2.5     -- Tiempo antes de volver a tocar la misma zanahoria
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
    if Config.OnlyOnShelf and item:GetAttribute("OnShelf") ~= true then
        return false
    end
    -- Debe tener ItemDrag o RequestNetworkOwnership
    local reqNet = item:FindFirstChild("RequestNetworkOwnership", true)
    local drag = item:FindFirstChild("ItemDrag", true) or item:FindFirstChildWhichIsA("DragDetector", true)
    return (reqNet ~= nil) or (drag ~= nil)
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

local function liftAndPushWithOwnership(item, part, myPos)
    if not item or not item.Parent or not part or not part.Parent then return false end

    -- 1. Pedirle al servidor el control físico REAL de esta zanahoria
    local reqNet = item:FindFirstChild("RequestNetworkOwnership", true)
    if reqNet and reqNet:IsA("RemoteEvent") then
        pcall(function()
            reqNet:FireServer(true)
        end)
        task.wait(0.06)
        pcall(function()
            reqNet:FireServer()
        end)
    end

    -- Esperar brevemente a que el servidor nos asigne la zanahoria (quitando OnShelf)
    local waitStart = tick()
    while (tick() - waitStart) < 0.25 and item.Parent do
        if item:GetAttribute("BeingDraggedBy") == lp.UserId or item:GetAttribute("OnShelf") ~= true then
            break
        end
        task.wait(0.03)
    end

    if not item.Parent or not part.Parent then return false end

    -- 2. Desanclar partes
    if item:IsA("Model") then
        for _, p in ipairs(item:GetDescendants()) do
            if p:IsA("BasePart") then p.Anchored = false end
        end
    else
        part.Anchored = false
    end

    -- 3. Levantarla ligeramente y empujarla hacia afuera de tu personaje
    local outXZ = Vector3.new(part.Position.X - myPos.X, 0, part.Position.Z - myPos.Z)
    local outDir = (outXZ.Magnitude > 0.2) and outXZ.Unit or Vector3.new(1, 0, 0)

    local liftPos = part.Position + Vector3.new(0, Config.LiftHeight, 0) + (outDir * 1.4)
    if item:IsA("Model") then
        item:PivotTo(CFrame.new(liftPos))
    else
        part.CFrame = CFrame.new(liftPos)
    end

    part.AssemblyAngularVelocity = Vector3.zero
    task.wait(0.05)

    -- 4. Soltarla con impulso real hacia afuera
    if item.Parent and part.Parent then
        part.AssemblyLinearVelocity = (outDir * Config.PushForce) + Vector3.new(0, 7, 0)
        State.PushedCount = State.PushedCount + 1
    end

    -- 5. Avisar fin de arrastre si el remote acepta false (opcional y seguro)
    if reqNet and reqNet:IsA("RemoteEvent") then
        task.delay(0.18, function()
            if reqNet and reqNet.Parent then
                pcall(function() reqNet:FireServer(false) end)
            end
        end)
    end
    return true
end

-- Bucle principal (una por una)
local UICountLabel = nil
local function updateLabel()
    if UICountLabel then
        UICountLabel.Text = string.format("Empujadas: %d | Radio: %d st | Fuerza: %d",
            State.PushedCount, Config.ScanRadius, Config.PushForce)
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
                    liftAndPushWithOwnership(item, part, root.Position)
                    updateLabel()
                    task.wait(Config.DelayPerCarrot)
                else
                    task.wait(0.18)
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
-- INTERFAZ FLOTANTE SIMPLE (ON/OFF + SOLO ONSHELF + RADIO + FUERZA)
-- ==============================================================================
RunService.RenderStepped:Connect(function()
    if not isAlive() then return end
    pcall(function() UserInputService.MouseIconEnabled = true end)
end)

local GuiParent = gethui and gethui() or (CoreGui:FindFirstChild("RobloxGui") or lp:WaitForChild("PlayerGui"))
for _, oldName in ipairs({"CarrotPusherGui", "CarrotPusherV2Gui"}) do
    local old = GuiParent:FindFirstChild(oldName)
    if old then old:Destroy() end
end

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "CarrotPusherV2Gui"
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
Panel.Size = UDim2.new(0, 270, 0, 178)
Panel.Position = UDim2.new(0.04, 66, 0.48, 0)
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
Title.Text = "🥕 AUTO-DRAG ZANAHORIAS V2"
Title.TextColor3 = Color3.fromRGB(255, 175, 65)
Title.TextSize = 11
Title.Font = Enum.Font.GothamBold
Title.TextXAlignment = Enum.TextXAlignment.Left
Title.Parent = Panel

UICountLabel = Instance.new("TextLabel")
UICountLabel.Size = UDim2.new(1, -16, 0, 20)
UICountLabel.Position = UDim2.new(0, 8, 0, 28)
UICountLabel.BackgroundTransparency = 1
UICountLabel.Text = string.format("Empujadas: 0 | Radio: %d st | Fuerza: %d", Config.ScanRadius, Config.PushForce)
UICountLabel.TextColor3 = Color3.fromRGB(210, 220, 235)
UICountLabel.TextSize = 9
UICountLabel.Font = Enum.Font.Code
UICountLabel.TextXAlignment = Enum.TextXAlignment.Left
UICountLabel.Parent = Panel

local ToggleBtn = Instance.new("TextButton")
ToggleBtn.Size = UDim2.new(1, -16, 0, 34)
ToggleBtn.Position = UDim2.new(0, 8, 0, 52)
ToggleBtn.BackgroundColor3 = Color3.fromRGB(165, 45, 45)
ToggleBtn.Text = "▶️ ENCENDER EMPUJE (OFF)"
ToggleBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
ToggleBtn.TextSize = 10
ToggleBtn.Font = Enum.Font.GothamBold
ToggleBtn.Parent = Panel
Instance.new("UICorner", ToggleBtn).CornerRadius = UDim.new(0, 6)

local ShelfBtn = Instance.new("TextButton")
ShelfBtn.Size = UDim2.new(1, -16, 0, 28)
ShelfBtn.Position = UDim2.new(0, 8, 0, 92)
ShelfBtn.BackgroundColor3 = Color3.fromRGB(35, 115, 155)
ShelfBtn.Text = "📦 SOLO OnShelf=true: ON"
ShelfBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
ShelfBtn.TextSize = 9
ShelfBtn.Font = Enum.Font.GothamBold
ShelfBtn.Parent = Panel
Instance.new("UICorner", ShelfBtn).CornerRadius = UDim.new(0, 6)

ShelfBtn.MouseButton1Click:Connect(function()
    Config.OnlyOnShelf = not Config.OnlyOnShelf
    ShelfBtn.BackgroundColor3 = Config.OnlyOnShelf and Color3.fromRGB(35, 115, 155) or Color3.fromRGB(65, 72, 88)
    ShelfBtn.Text = Config.OnlyOnShelf and "📦 SOLO OnShelf=true: ON" or "📦 SOLO OnShelf=true: OFF (TODAS)"
end)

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

ToggleBtn.MouseButton1Click:Connect(function() Config.Active = not Config.Active; syncButtons() end)
FloatBtn.MouseButton1Click:Connect(function() Config.Active = not Config.Active; syncButtons() end)

local function mkSmallBtn(text, xScale, xOff, onClick)
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(0.24, -4, 0, 32)
    b.Position = UDim2.new(xScale, xOff, 0, 130)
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
mkSmallBtn("F -", 0.50, 4, function() Config.PushForce = math.max(8, Config.PushForce - 4); updateLabel() end)
mkSmallBtn("F +", 0.74, 2, function() Config.PushForce = math.min(80, Config.PushForce + 4); updateLabel() end)
