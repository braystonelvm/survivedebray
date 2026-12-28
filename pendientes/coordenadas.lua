-- ==============================================================================
-- COORDENADAS V1 (SOLO LA PARTE DE COORDS DEL REACTOR main.lua, SIN LO DEMÁS)
-- Posición en vivo + copiar Vector3.new(...) con botón o tecla C.
-- ==============================================================================

local Players = game:GetService("Players")
local CoreGui = game:GetService("CoreGui")
local UserInputService = game:GetService("UserInputService")
local lp = Players.LocalPlayer

getgenv().CoordenadasGen = (getgenv().CoordenadasGen or 0) + 1
local MY_GEN = getgenv().CoordenadasGen
local function isAlive()
    return getgenv().CoordenadasGen == MY_GEN
end

-- Igual que en el reactor: raíz del personaje
local function getRootPart()
    local char = lp.Character
    return char and (char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Torso"))
end

local LiveLabel = nil
local VectorBox = nil
local StatusLabel = nil
local CopyBtn = nil

-- Igual que copyCurrentCoords() del reactor, con su mismo copiador
local function copyCurrentCoords()
    local root = getRootPart()
    if not root then
        if StatusLabel then StatusLabel.Text = "❌ Sin personaje, no se copió" end
        return
    end
    local p = root.Position
    local str = string.format("Vector3.new(%.1f, %.1f, %.1f)", p.X, p.Y, p.Z)
    local copied = false
    if setclipboard then setclipboard(str); copied = true
    elseif toclipboard then toclipboard(str); copied = true end
    print("\n[COORDS]: " .. str .. "\n")
    if VectorBox then VectorBox.Text = str end
    if StatusLabel then
        StatusLabel.Text = copied and ("✅ COPIADO: " .. str)
            or "❌ NO COPIÓ - selecciona el texto de arriba y Ctrl+C"
    end
    if CopyBtn then
        CopyBtn.Text = copied and "✅ ¡COPIADO!" or "❌ NO COPIÓ"
        task.delay(1.4, function()
            if isAlive() and CopyBtn then CopyBtn.Text = "📋 COPIAR DATOS (Tecla 'C')" end
        end)
    end
end

-- ==============================================================================
-- INTERFAZ SIMPLE: BOLITA 📍 + PANEL CON MINIMIZAR
-- ==============================================================================
local GuiParent = gethui and gethui() or (CoreGui:FindFirstChild("RobloxGui") or lp:WaitForChild("PlayerGui"))
local old = GuiParent:FindFirstChild("CoordenadasGui")
if old then old:Destroy() end

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "CoordenadasGui"
ScreenGui.ResetOnSpawn = false
ScreenGui.Parent = GuiParent

local FloatBtn = Instance.new("TextButton")
FloatBtn.Size = UDim2.new(0, 56, 0, 56)
FloatBtn.Position = UDim2.new(0.04, 0, 0.40, 0)
FloatBtn.BackgroundColor3 = Color3.fromRGB(35, 115, 155)
FloatBtn.Text = "📍\nXYZ"
FloatBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
FloatBtn.TextSize = 11
FloatBtn.Font = Enum.Font.GothamBold
FloatBtn.Active = true
FloatBtn.Draggable = true
FloatBtn.Parent = ScreenGui
Instance.new("UICorner", FloatBtn).CornerRadius = UDim.new(1, 0)

local Panel = Instance.new("Frame")
Panel.Size = UDim2.new(0, 300, 0, 185)
Panel.Position = UDim2.new(0.04, 66, 0.36, 0)
Panel.BackgroundColor3 = Color3.fromRGB(18, 22, 30)
Panel.Active = true
Panel.Draggable = true
Panel.Visible = true
Panel.Parent = ScreenGui
Instance.new("UICorner", Panel).CornerRadius = UDim.new(0, 10)

local Title = Instance.new("TextLabel")
Title.Size = UDim2.new(1, -52, 0, 28)
Title.Position = UDim2.new(0, 10, 0, 4)
Title.BackgroundTransparency = 1
Title.Text = "📍 COORDENADAS V1"
Title.TextColor3 = Color3.fromRGB(120, 210, 255)
Title.TextSize = 12
Title.Font = Enum.Font.GothamBold
Title.TextXAlignment = Enum.TextXAlignment.Left
Title.Parent = Panel

local MinBtn = Instance.new("TextButton")
MinBtn.Size = UDim2.new(0, 34, 0, 28)
MinBtn.Position = UDim2.new(1, -42, 0, 4)
MinBtn.BackgroundColor3 = Color3.fromRGB(45, 52, 68)
MinBtn.Text = "—"
MinBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
MinBtn.TextSize = 14
MinBtn.Font = Enum.Font.GothamBold
MinBtn.Parent = Panel
Instance.new("UICorner", MinBtn).CornerRadius = UDim.new(0, 6)

LiveLabel = Instance.new("TextLabel")
LiveLabel.Size = UDim2.new(1, -20, 0, 30)
LiveLabel.Position = UDim2.new(0, 10, 0, 36)
LiveLabel.BackgroundColor3 = Color3.fromRGB(10, 12, 18)
LiveLabel.Text = "X: 0.0 | Y: 0.0 | Z: 0.0"
LiveLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
LiveLabel.TextSize = 15
LiveLabel.Font = Enum.Font.Code
LiveLabel.Parent = Panel
Instance.new("UICorner", LiveLabel).CornerRadius = UDim.new(0, 6)

VectorBox = Instance.new("TextBox")
VectorBox.Size = UDim2.new(1, -20, 0, 30)
VectorBox.Position = UDim2.new(0, 10, 0, 72)
VectorBox.BackgroundColor3 = Color3.fromRGB(10, 12, 18)
VectorBox.Text = "Vector3.new(0.0, 0.0, 0.0)"
VectorBox.TextColor3 = Color3.fromRGB(255, 215, 110)
VectorBox.TextSize = 12
VectorBox.Font = Enum.Font.Code
VectorBox.ClearTextOnFocus = false
VectorBox.TextEditable = false
VectorBox.Parent = Panel
Instance.new("UICorner", VectorBox).CornerRadius = UDim.new(0, 6)

CopyBtn = Instance.new("TextButton")
CopyBtn.Size = UDim2.new(1, -20, 0, 38)
CopyBtn.Position = UDim2.new(0, 10, 0, 108)
CopyBtn.BackgroundColor3 = Color3.fromRGB(0, 125, 200)
CopyBtn.Text = "📋 COPIAR DATOS (Tecla 'C')"
CopyBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
CopyBtn.TextSize = 12
CopyBtn.Font = Enum.Font.GothamBold
CopyBtn.Parent = Panel
Instance.new("UICorner", CopyBtn).CornerRadius = UDim.new(0, 6)

StatusLabel = Instance.new("TextLabel")
StatusLabel.Size = UDim2.new(1, -20, 0, 26)
StatusLabel.Position = UDim2.new(0, 10, 0, 150)
StatusLabel.BackgroundTransparency = 1
StatusLabel.Text = "Posición en vivo, como en la pestaña Coords del reactor"
StatusLabel.TextColor3 = Color3.fromRGB(180, 195, 215)
StatusLabel.TextSize = 10
StatusLabel.Font = Enum.Font.Gotham
StatusLabel.TextWrapped = true
StatusLabel.Parent = Panel

CopyBtn.MouseButton1Click:Connect(copyCurrentCoords)

-- Bolita y minimizar: muestran/ocultan el panel
FloatBtn.MouseButton1Click:Connect(function()
    Panel.Visible = not Panel.Visible
end)
MinBtn.MouseButton1Click:Connect(function()
    Panel.Visible = false
end)

-- Tecla C, como en el reactor (sin copiar si estás escribiendo en el chat)
UserInputService.InputBegan:Connect(function(input, gameProcessed)
    if gameProcessed then return end
    if isAlive() and input.KeyCode == Enum.KeyCode.C then
        copyCurrentCoords()
    end
end)

-- Posición en vivo cada 0.3s, igual que en el reactor
task.spawn(function()
    while isAlive() do
        local root = getRootPart()
        if root then
            local p = root.Position
            LiveLabel.Text = string.format("X: %.1f | Y: %.1f | Z: %.1f", p.X, p.Y, p.Z)
            VectorBox.Text = string.format("Vector3.new(%.1f, %.1f, %.1f)", p.X, p.Y, p.Z)
        else
            LiveLabel.Text = "Sin personaje..."
        end
        task.wait(0.3)
    end
end)
