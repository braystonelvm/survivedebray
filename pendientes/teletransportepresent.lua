-- ==============================================================================
-- TELETRANSPORTE ZHUB: PRESENT -> GENERATOR (ÁRBOL DE NAVIDAD)
-- Objeto: Workspace.DroppedItems.Present (ItemType == "Present")
-- Destino: Workspace.Structures.Generator (Vector3.new(0.0, 1.6, 0.0))
-- ==============================================================================

local Players = game:GetService("Players")
local CoreGui = game:GetService("CoreGui")
local lp = Players.LocalPlayer

getgenv().PresentTP_Gen = (getgenv().PresentTP_Gen or 0) + 1
local MY_GEN = getgenv().PresentTP_Gen
local function isAlive()
    return getgenv().PresentTP_Gen == MY_GEN
end

local Config = {
    AutoSend = false,           -- Empieza apagado
    MaxReachDistance = 12,      -- Rango de alcance real (según tu ClickDetector MaxDist: 12)
    ItemsPerPulse = 4,          -- Máximo de regalos por pulso
    PulseInterval = 0.15,       -- Segundos entre pulsos
    SafeBaseRadius = 15,        -- Si ya está a <= 15 studs del árbol, no lo vuelve a mover
    FallbackDest = Vector3.new(0.0, 1.6, 0.0) -- Posición exacta de tu reporte
}

local RecentlySent = {}

-- ==============================================================================
-- 1. UTILIDADES
-- ==============================================================================
local function getCharRoot()
    local char = lp.Character
    return char and (char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Torso"))
end

local function flatDist(a, b)
    local dx = a.X - b.X
    local dz = a.Z - b.Z
    return math.sqrt(dx * dx + dz * dz)
end

-- Obtiene la posición real del Generator (árbol) o usa la coordenada de tu reporte
local function getGeneratorPos()
    local structs = workspace:FindFirstChild("Structures")
    local gen = structs and structs:FindFirstChild("Generator")
    if gen then
        if gen:IsA("Model") then
            local ok, cf = pcall(function() return gen:GetPivot() end)
            if ok and cf then return cf.Position end
        elseif gen:IsA("BasePart") then
            return gen.Position
        end
    end
    return Config.FallbackDest
end

-- Filtro exacto según tu reporte de inspección
local function isValidPresent(entity)
    if not entity or not entity.Parent then return false end
    local itemType = tostring(entity:GetAttribute("ItemType") or "")
    local isPresent = (itemType == "Present") or (entity.Name == "Present")
    if not isPresent then return false end

    -- Verificar que tenga su ItemDrag activo (ClickDetector / DragDetector)
    local drag = entity:FindFirstChild("ItemDrag", true)
        or entity:FindFirstChildWhichIsA("ClickDetector", true)
        or entity:FindFirstChildWhichIsA("DragDetector", true)
    return drag ~= nil
end

local function getMainPart(entity)
    if entity:IsA("BasePart") then return entity end
    return entity.PrimaryPart or entity:FindFirstChildWhichIsA("BasePart", true)
end

-- ==============================================================================
-- 2. MOTOR DE TELETRANSPORTE ESTILO ZHUB
-- ==============================================================================
local function pulsePresentToTree(entity, mainPart, treePos)
    if not entity or not entity.Parent or not mainPart or not mainPart.Parent then return false end

    -- 1. Desanclar partes (en tu reporte viene Anchored = true)
    if entity:IsA("Model") then
        for _, p in ipairs(entity:GetDescendants()) do
            if p:IsA("BasePart") then
                p.Anchored = false
            end
        end
    elseif entity:IsA("BasePart") then
        entity.Anchored = false
    end

    -- 2. Dispersión ligera sobre el árbol (Y + 2.4 para evitar trabarse en CanCollide=true)
    local spreadX = (math.random() - 0.5) * 3.5
    local spreadZ = (math.random() - 0.5) * 3.5
    local targetCF = CFrame.new(treePos + Vector3.new(spreadX, 2.4, spreadZ))

    -- 3. Movimiento instantáneo
    if entity:IsA("Model") then
        entity:PivotTo(targetCF)
    else
        mainPart.CFrame = targetCF
    end

    -- 4. Anular velocidades físicas
    mainPart.AssemblyLinearVelocity = Vector3.zero
    mainPart.AssemblyAngularVelocity = Vector3.zero
    return true
end

local function sendNearbyPresents()
    local root = getCharRoot()
    local dropped = workspace:FindFirstChild("DroppedItems")
    if not root or not dropped then return 0 end

    local myPos = root.Position
    local treePos = getGeneratorPos()
    local now = tick()
    local candidates = {}

    for _, item in ipairs(dropped:GetChildren()) do
        if not (RecentlySent[item] and now < RecentlySent[item]) then
            if isValidPresent(item) then
                local mainPart = getMainPart(item)
                if mainPart then
                    local iPos = mainPart.Position
                    local dMe = (iPos - myPos).Magnitude
                    local dTree = flatDist(iPos, treePos)

                    if dMe <= Config.MaxReachDistance and dTree > Config.SafeBaseRadius then
                        table.insert(candidates, { Entity = item, Part = mainPart, Dist = dMe })
                    end
                end
            end
        end
    end

    table.sort(candidates, function(a, b) return a.Dist < b.Dist end)

    local sent = 0
    local limit = math.min(#candidates, Config.ItemsPerPulse)
    for i = 1, limit do
        local c = candidates[i]
        RecentlySent[c.Entity] = now + 0.5
        if pulsePresentToTree(c.Entity, c.Part, treePos) then
            sent = sent + 1
        end
    end
    return sent
end

-- ==============================================================================
-- 3. INTERFAZ SIMPLE NATIVA
-- ==============================================================================
local GuiParent = (gethui and gethui()) or CoreGui:FindFirstChild("RobloxGui") or lp:WaitForChild("PlayerGui")
local old = GuiParent:FindFirstChild("PresentTPZhubGui")
if old then old:Destroy() end

local sg = Instance.new("ScreenGui")
sg.Name = "PresentTPZhubGui"
sg.ResetOnSpawn = false
sg.Parent = GuiParent

local Frame = Instance.new("Frame")
Frame.Size = UDim2.fromOffset(265, 160)
Frame.Position = UDim2.new(0.5, -132, 0.35, 0)
Frame.BackgroundColor3 = Color3.fromRGB(20, 24, 32)
Frame.BorderSizePixel = 0
Frame.Active = true
Frame.Draggable = true
Frame.Parent = sg
Instance.new("UICorner", Frame).CornerRadius = UDim.new(0, 10)

local Title = Instance.new("TextLabel")
Title.Size = UDim2.new(1, -16, 0, 26)
Title.Position = UDim2.fromOffset(8, 4)
Title.BackgroundTransparency = 1
Title.Text = "🎁 PRESENT -> ÁRBOL (ZHUB)"
Title.TextColor3 = Color3.fromRGB(255, 195, 65)
Title.Font = Enum.Font.GothamBold
Title.TextSize = 12
Title.TextXAlignment = Enum.TextXAlignment.Left
Title.Parent = Frame

local StatusLbl = Instance.new("TextLabel")
StatusLbl.Size = UDim2.new(1, -16, 0, 22)
StatusLbl.Position = UDim2.fromOffset(8, 28)
StatusLbl.BackgroundTransparency = 1
StatusLbl.Text = "Estado: Apagado (OFF) | Rango: 12 st"
StatusLbl.TextColor3 = Color3.fromRGB(190, 235, 210)
StatusLbl.Font = Enum.Font.Code
StatusLbl.TextSize = 10
StatusLbl.TextXAlignment = Enum.TextXAlignment.Left
StatusLbl.Parent = Frame

local AutoBtn = Instance.new("TextButton")
AutoBtn.Size = UDim2.new(1, -20, 0, 34)
AutoBtn.Position = UDim2.fromOffset(10, 56)
AutoBtn.BackgroundColor3 = Color3.fromRGB(165, 45, 45)
AutoBtn.Text = "AUTO-ENVÍO: OFF"
AutoBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
AutoBtn.Font = Enum.Font.GothamBold
AutoBtn.TextSize = 11
AutoBtn.Parent = Frame
Instance.new("UICorner", AutoBtn).CornerRadius = UDim.new(0, 6)

local ManualBtn = Instance.new("TextButton")
ManualBtn.Size = UDim2.new(1, -20, 0, 34)
ManualBtn.Position = UDim2.fromOffset(10, 96)
ManualBtn.BackgroundColor3 = Color3.fromRGB(35, 130, 195)
ManualBtn.Text = "⚡ ENVIAR CERCANOS AHORA"
ManualBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
ManualBtn.Font = Enum.Font.GothamBold
ManualBtn.TextSize = 11
ManualBtn.Parent = Frame
Instance.new("UICorner", ManualBtn).CornerRadius = UDim.new(0, 6)

local CountLbl = Instance.new("TextLabel")
CountLbl.Size = UDim2.new(1, -16, 0, 20)
CountLbl.Position = UDim2.fromOffset(8, 136)
CountLbl.BackgroundTransparency = 1
CountLbl.Text = "Total enviados: 0"
CountLbl.TextColor3 = Color3.fromRGB(170, 185, 205)
CountLbl.Font = Enum.Font.Code
CountLbl.TextSize = 10
CountLbl.TextXAlignment = Enum.TextXAlignment.Left
CountLbl.Parent = Frame

local totalSent = 0

AutoBtn.MouseButton1Click:Connect(function()
    Config.AutoSend = not Config.AutoSend
    AutoBtn.BackgroundColor3 = Config.AutoSend and Color3.fromRGB(35, 150, 75) or Color3.fromRGB(165, 45, 45)
    AutoBtn.Text = Config.AutoSend and "AUTO-ENVÍO: ON" or "AUTO-ENVÍO: OFF"
    StatusLbl.Text = Config.AutoSend and "Estado: Escaneando (<= 12 st)..." or "Estado: Apagado (OFF)"
end)

ManualBtn.MouseButton1Click:Connect(function()
    local n = sendNearbyPresents()
    totalSent = totalSent + n
    CountLbl.Text = "Total enviados: " .. totalSent
    StatusLbl.Text = n > 0 and ("✅ Enviados: " .. n) or "⚠️ Sin regalos a <= 12 st"
end)

task.spawn(function()
    while isAlive() do
        task.wait(Config.PulseInterval)
        if Config.AutoSend then
            local n = sendNearbyPresents()
            if n > 0 then
                totalSent = totalSent + n
                CountLbl.Text = "Total enviados: " .. totalSent
                StatusLbl.Text = "🎁 Enviando al árbol (+ " .. n .. ")"
            end
        end
    end
end)
