-- ==============================================================================
-- AUTO-DRAG ZANAHORIAS V4 (CLIC + ARRASTRE REAL VÍA VIRTUALINPUTMANAGER)
-- ==============================================================================

local Players = game:GetService("Players")
local CoreGui = game:GetService("CoreGui")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local VirtualInputManager = game:GetService("VirtualInputManager")
local lp = Players.LocalPlayer

getgenv().CarrotDragV4Gen = (getgenv().CarrotDragV4Gen or 0) + 1
local MY_GEN = getgenv().CarrotDragV4Gen
local function isAlive()
    return getgenv().CarrotDragV4Gen == MY_GEN
end

local Config = {
    Active = false,          -- Empieza apagado
    ScanRadius = 14,         -- Radio alrededor de ti (studs)
    DragPixels = 160,        -- Cuántos píxeles arrastra el mouse hacia un lado/arriba
    HoldSeconds = 0.18,      -- Tiempo que mantiene agarrada la zanahoria
    DelayPerCarrot = 0.25,   -- Pausa entre zanahorias
    IgnoreCooldown = 2.0     -- Tiempo antes de volver a tocar la misma
}

local State = {
    GrabbedCount = 0,
    RecentlyGrabbed = {}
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
    if not (n:find("carrot", 1, true) or itemType == "food") then return false end
    return item:FindFirstChild("ItemDrag", true) ~= nil
end

local function findNearestVisibleCarrot(myPos)
    local dropped = workspace:FindFirstChild("DroppedItems")
    local cam = workspace.CurrentCamera
    if not dropped or not cam then return nil, nil, nil end

    local now = tick()
    local bestItem, bestPart, bestScreenPos = nil, nil, nil
    local shortest = Config.ScanRadius

    for _, item in ipairs(dropped:GetChildren()) do
        if not (State.RecentlyGrabbed[item] and now < State.RecentlyGrabbed[item]) then
            if isCarrot(item) then
                local part = getMainPart(item)
                if part then
                    local dist = (part.Position - myPos).Magnitude
                    if dist <= shortest then
                        local sp, onScreen = cam:WorldToViewportPoint(part.Position)
                        if onScreen and sp.Z > 0 then
                            shortest = dist
                            bestItem = item
                            bestPart = part
                            bestScreenPos = Vector2.new(sp.X, sp.Y)
                        end
                    end
                end
            end
        end
    end

    return bestItem, bestPart, bestScreenPos
end

local function realMouseDragCarrot(item, part, screenPos)
    if not item or not item.Parent or not part or not part.Parent then return false end

    local x1, y1 = math.floor(screenPos.X), math.floor(screenPos.Y)
    local cam = workspace.CurrentCamera
    local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
    -- Arrastra ligeramente hacia arriba y a un lado dentro de la pantalla
    local side = (math.random(0, 1) == 0) and -1 or 1
    local x2 = math.clamp(x1 + (side * Config.DragPixels), 20, vp.X - 20)
    local y2 = math.clamp(y1 - math.floor(Config.DragPixels * 0.6), 20, vp.Y - 20)

    -- Pedir ownership de apoyo al mismo tiempo
    local reqNet = item:FindFirstChild("RequestNetworkOwnership", true)
    if reqNet and reqNet:IsA("RemoteEvent") then
        pcall(function() reqNet:FireServer(true) end)
    end

    -- Mover mouse -> Presionar -> Arrastrar real -> Soltar
    pcall(function()
        VirtualInputManager:SendMouseMoveEvent(x1, y1, game)
        task.wait(0.03)
        VirtualInputManager:SendMouseButtonEvent(x1, y1, 0, true, game, 1)
        task.wait(0.05)

        local steps = 4
        for i = 1, steps do
            local alpha = i / steps
            local mx = math.floor(x1 + (x2 - x1) * alpha)
            local my = math.floor(y1 + (y2 - y1) * alpha)
            VirtualInputManager:SendMouseMoveEvent(mx, my, game)
            task.wait(Config.HoldSeconds / steps)
        end

        VirtualInputManager:SendMouseButtonEvent(x2, y2, 0, false, game, 1)
    end)

    State.GrabbedCount = State.GrabbedCount + 1
    return true
end

-- Bucle principal
local UICountLabel = nil
local function updateLabel()
    if UICountLabel then
        UICountLabel.Text = string.format("Arrastradas: %d | R:%d st | Drag:%dpx",
            State.GrabbedCount, Config.ScanRadius, Config.DragPixels)
    end
end

task.spawn(function()
    while isAlive() do
        if Config.Active then
            local root = getRoot()
            if root then
                local item, part, screenPos = findNearestVisibleCarrot(root.Position)
                if item and part and screenPos then
                    State.RecentlyGrabbed[item] = tick() + Config.IgnoreCooldown
                    realMouseDragCarrot(item, part, screenPos)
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
-- INTERFAZ FLOTANTE
-- ==============================================================================
RunService.RenderStepped:Connect(function()
    if not isAlive() then return end
    pcall(function() UserInputService.MouseIconEnabled = true end)
end)

local GuiParent = gethui and gethui() or (CoreGui:FindFirstChild("RobloxGui") or lp:WaitForChild("PlayerGui"))
for _, oldName in ipairs({"CarrotPusherGui", "CarrotPusherV2Gui", "CarrotRepelV3Gui", "CarrotDragV4Gui"}) do
    local old = GuiParent:FindFirstChild(oldName)
    if old then old:Destroy() end
end

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "CarrotDragV4Gui"
ScreenGui.ResetOnSpawn = false
ScreenGui.Parent = GuiParent

local FloatBtn = Instance.new("TextButton")
FloatBtn.Size = UDim2.new(0, 56, 0, 56)
FloatBtn.Position = UDim2.new(0.04, 0, 0.55, 0)
FloatBtn.BackgroundColor3 = Color3.fromRGB(165, 45, 45)
FloatBtn.Text = "🥕\nV4"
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
Title.Text = "🥕 AUTO-DRAG REAL ZANAHORIAS V4"
Title.TextColor3 = Color3.fromRGB(255, 175, 65)
Title.TextSize = 10
Title.Font = Enum.Font.GothamBold
Title.TextXAlignment = Enum.TextXAlignment.Left
Title.Parent = Panel

UICountLabel = Instance.new("TextLabel")
UICountLabel.Size = UDim2.new(1, -16, 0, 20)
UICountLabel.Position = UDim2.new(0, 8, 0, 28)
UICountLabel.BackgroundTransparency = 1
UICountLabel.Text = string.format("Arrastradas: 0 | R:%d st | Drag:%dpx", Config.ScanRadius, Config.DragPixels)
UICountLabel.TextColor3 = Color3.fromRGB(210, 220, 235)
UICountLabel.TextSize = 9
UICountLabel.Font = Enum.Font.Code
UICountLabel.TextXAlignment = Enum.TextXAlignment.Left
UICountLabel.Parent = Panel

local ToggleBtn = Instance.new("TextButton")
ToggleBtn.Size = UDim2.new(1, -16, 0, 34)
ToggleBtn.Position = UDim2.new(0, 8, 0, 52)
ToggleBtn.BackgroundColor3 = Color3.fromRGB(165, 45, 45)
ToggleBtn.Text = "▶️ ENCENDER ARRASTRE REAL (OFF)"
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
        ToggleBtn.Text = "⏹️ ARRASTRANDO... (ON)"
    else
        FloatBtn.BackgroundColor3 = Color3.fromRGB(165, 45, 45)
        FloatBtn.Text = "🥕\nV4"
        ToggleBtn.BackgroundColor3 = Color3.fromRGB(165, 45, 45)
        ToggleBtn.Text = "▶️ ENCENDER ARRASTRE REAL (OFF)"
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
mkSmallBtn("R +", 0.24, 6, function() Config.ScanRadius = math.min(35, Config.ScanRadius + 2); updateLabel() end)
mkSmallBtn("D -", 0.50, 4, function() Config.DragPixels = math.max(60, Config.DragPixels - 20); updateLabel() end)
mkSmallBtn("D +", 0.74, 2, function() Config.DragPixels = math.min(320, Config.DragPixels + 20); updateLabel() end)
