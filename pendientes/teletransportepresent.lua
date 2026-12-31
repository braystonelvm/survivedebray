-- ==============================================================================
-- TELETRANSPORTE ZHUB V2: PRESENT -> GENERATOR (ÁRBOL DE NAVIDAD)
-- Mejoras: RequestNetworkOwnership + Triple Pulso + Radio Amplio + firetouchinterest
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
    MaxReachDistance = 14,      -- Rango de alcance para pedir ownership real
    ItemsPerPulse = 3,          -- Máximo de regalos en paralelo por ciclo
    PulseInterval = 0.25,       -- Segundos entre escaneos
    ConfirmPulses = 4,          -- Micro-pulsos por regalo para replicar al servidor
    ConfirmDelay = 0.07,        -- Espera entre micro-pulsos
    TreeMinRadius = 10,         -- Evita caer justo dentro del tronco
    TreeMaxRadius = 26,         -- Radio amplio dentro del campo del árbol (~40 st)
    TreeDropHeight = 4.5,       -- Altura sobre el Generator para no chocar con el tronco
    SafeBaseRadius = 38,        -- Si ya está a <= 38 studs del árbol, no lo vuelve a mover
    FallbackDest = Vector3.new(0.0, 1.6, 0.0)
}

local InFlight = {}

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

local function getGeneratorObjAndPos()
    local structs = workspace:FindFirstChild("Structures")
    local gen = structs and structs:FindFirstChild("Generator")
    if gen then
        local part = gen:IsA("BasePart") and gen or (gen.PrimaryPart or gen:FindFirstChildWhichIsA("BasePart", true))
        local pos = Config.FallbackDest
        if gen:IsA("Model") then
            local ok, cf = pcall(function() return gen:GetPivot() end)
            if ok and cf then pos = cf.Position end
        elseif gen:IsA("BasePart") then
            pos = gen.Position
        end
        return gen, part, pos
    end
    return nil, nil, Config.FallbackDest
end

local function isValidPresent(entity)
    if not entity or not entity.Parent then return false end
    local itemType = tostring(entity:GetAttribute("ItemType") or "")
    local isPresent = (itemType == "Present") or (entity.Name == "Present")
    if not isPresent then return false end

    local drag = entity:FindFirstChild("ItemDrag", true)
        or entity:FindFirstChildWhichIsA("ClickDetector", true)
        or entity:FindFirstChildWhichIsA("DragDetector", true)
    return drag ~= nil
end

local function getMainPart(entity)
    if entity:IsA("BasePart") then return entity end
    return entity.PrimaryPart or entity:FindFirstChildWhichIsA("BasePart", true)
end

-- Calcula un punto en anillo alrededor del tronco del árbol (entre 10 y 26 studs)
local function getRandomTreeDropPos(treePos)
    local angle = math.random() * math.pi * 2
    local radius = Config.TreeMinRadius + (math.random() * (Config.TreeMaxRadius - Config.TreeMinRadius))
    return Vector3.new(
        treePos.X + math.cos(angle) * radius,
        treePos.Y + Config.TreeDropHeight,
        treePos.Z + math.sin(angle) * radius
    )
end

-- ==============================================================================
-- 2. MOTOR DE TELETRANSPORTE V2 (OWNERSHIP + PULSOS + TOUCH)
-- ==============================================================================
local function deliverPresentV2(entity, mainPart)
    if not entity or not entity.Parent or not mainPart or not mainPart.Parent then return false end
    if InFlight[entity] then return false end
    InFlight[entity] = true

    local _, genPart, treePos = getGeneratorObjAndPos()

    -- 1. Pedir ownership físico al servidor antes de moverlo
    local reqNet = entity:FindFirstChild("RequestNetworkOwnership", true)
    if reqNet and reqNet:IsA("RemoteEvent") then
        pcall(function() reqNet:FireServer(true) end)
        task.wait(0.05)
    end

    local dropPos = getRandomTreeDropPos(treePos)
    local targetCF = CFrame.new(dropPos)
    local delivered = false

    -- 2. Micro-pulsos repetidos hasta confirmar entrega o llegada al campo del árbol
    for _ = 1, Config.ConfirmPulses do
        if not entity.Parent or not mainPart.Parent then
            delivered = true
            break
        end

        -- Desanclar todas las partes
        if entity:IsA("Model") then
            for _, p in ipairs(entity:GetDescendants()) do
                if p:IsA("BasePart") then p.Anchored = false end
            end
        elseif entity:IsA("BasePart") then
            entity.Anchored = false
        end

        -- Mover instantáneamente al anillo alrededor del tronco
        if entity:IsA("Model") then
            pcall(function() entity:PivotTo(targetCF) end)
        else
            mainPart.CFrame = targetCF
        end

        mainPart.AssemblyLinearVelocity = Vector3.zero
        mainPart.AssemblyAngularVelocity = Vector3.zero

        -- Simular contacto físico con el Generator (árbol)
        if firetouchinterest and genPart then
            pcall(function()
                firetouchinterest(mainPart, genPart, 0)
                firetouchinterest(mainPart, genPart, 1)
            end)
        end

        task.wait(Config.ConfirmDelay)

        if not entity.Parent or not mainPart.Parent or flatDist(mainPart.Position, treePos) <= Config.SafeBaseRadius then
            delivered = true
            break
        end
    end

    -- Liberar ownership si sigue existiendo
    if reqNet and reqNet:IsA("RemoteEvent") and entity.Parent then
        pcall(function() reqNet:FireServer(false) end)
    end

    InFlight[entity] = nil
    return delivered
end

local function sendNearbyPresents()
    local root = getCharRoot()
    local dropped = workspace:FindFirstChild("DroppedItems")
    if not root or not dropped then return 0 end

    local myPos = root.Position
    local _, _, treePos = getGeneratorObjAndPos()
    local candidates = {}

    for _, item in ipairs(dropped:GetChildren()) do
        if not InFlight[item] and isValidPresent(item) then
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

    table.sort(candidates, function(a, b) return a.Dist < b.Dist end)

    local sent = 0
    local limit = math.min(#candidates, Config.ItemsPerPulse)
    for i = 1, limit do
        local c = candidates[i]
        task.spawn(function()
            deliverPresentV2(c.Entity, c.Part)
        end)
        sent = sent + 1
    end
    return sent
end

-- ==============================================================================
-- 3. INTERFAZ NATIVA
-- ==============================================================================
local GuiParent = (gethui and gethui()) or CoreGui:FindFirstChild("RobloxGui") or lp:WaitForChild("PlayerGui")
local old = GuiParent:FindFirstChild("PresentTPZhubGui")
if old then old:Destroy() end

local sg = Instance.new("ScreenGui")
sg.Name = "PresentTPZhubGui"
sg.ResetOnSpawn = false
sg.Parent = GuiParent

local Frame = Instance.new("Frame")
Frame.Size = UDim2.fromOffset(275, 165)
Frame.Position = UDim2.new(0.5, -137, 0.35, 0)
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
Title.Text = "🎁 PRESENT -> ÁRBOL V2 (ZHUB)"
Title.TextColor3 = Color3.fromRGB(255, 195, 65)
Title.Font = Enum.Font.GothamBold
Title.TextSize = 12
Title.TextXAlignment = Enum.TextXAlignment.Left
Title.Parent = Frame

local StatusLbl = Instance.new("TextLabel")
StatusLbl.Size = UDim2.new(1, -16, 0, 22)
StatusLbl.Position = UDim2.fromOffset(8, 28)
StatusLbl.BackgroundTransparency = 1
StatusLbl.Text = "Estado: Apagado (OFF) | Anillo: 10-26 st"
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
CountLbl.Position = UDim2.fromOffset(8, 138)
CountLbl.BackgroundTransparency = 1
CountLbl.Text = "Intentos enviados: 0"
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
    StatusLbl.Text = Config.AutoSend and "Estado: Escaneando (<= 14 st)..." or "Estado: Apagado (OFF)"
end)

ManualBtn.MouseButton1Click:Connect(function()
    local n = sendNearbyPresents()
    totalSent = totalSent + n
    CountLbl.Text = "Intentos enviados: " .. totalSent
    StatusLbl.Text = n > 0 and ("✅ Pulsando " .. n .. " regalo(s)...") or "⚠️ Sin regalos a <= 14 st"
end)

task.spawn(function()
    while isAlive() do
        task.wait(Config.PulseInterval)
        if Config.AutoSend then
            local n = sendNearbyPresents()
            if n > 0 then
                totalSent = totalSent + n
                CountLbl.Text = "Intentos enviados: " .. totalSent
                StatusLbl.Text = "🎁 Entregando (+ " .. n .. ")..."
            end
        end
    end
end)