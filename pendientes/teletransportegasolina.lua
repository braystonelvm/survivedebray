-- ==============================================================================
-- TELETRANSPORTE DE GASOLINA AL COCHE (ZHUB ENGINE | DATOS REALES DE TU TRUCK)
-- Receptor: Hitboxes.FuelHitbox | Item: Model "Fuel" (ItemType == "Fuel")
-- ==============================================================================

local Players = game:GetService("Players")
local CoreGui = game:GetService("CoreGui")
local lp = Players.LocalPlayer

getgenv().FuelTPHub_Gen = (getgenv().FuelTPHub_Gen or 0) + 1
local MY_GEN = getgenv().FuelTPHub_Gen
local function isAlive()
    return getgenv().FuelTPHub_Gen == MY_GEN
end

local Config = {
    Amount = 1,          -- Cuántos bidones de gasolina enviar al pulsar
    ScanRadius = 80,     -- Radio de búsqueda alrededor del coche/personaje (studs)
    DelayBetween = 0.22  -- Pausa corta entre bidones para que el servidor los procese
}

-- ==============================================================================
-- 1. UTILIDADES: BUSCAR TRUCK, FUELHITBOX Y BIDONES REALES ("Fuel")
-- ==============================================================================
local function getCharParts()
    local char = lp.Character
    local root = char and (char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Torso"))
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    return char, root, hum
end

local function getVehicleRootModel(seat)
    if not seat then return nil end
    local current = seat
    local topModel = seat:FindFirstAncestorOfClass("Model")
    while current and current ~= workspace do
        if current:IsA("Model") then
            topModel = current
            local pName = current.Parent and current.Parent.Name:lower() or ""
            if current.Parent == workspace or pName == "structures" or pName == "vehicles" or pName == "map" then
                return current
            end
        end
        current = current.Parent
    end
    return topModel
end

local function findMyTruck()
    local _, root, hum = getCharParts()
    -- 1. Si estás sentado en el coche
    if hum and hum.SeatPart and hum.SeatPart:IsA("VehicleSeat") then
        local seat = hum.SeatPart
        return getVehicleRootModel(seat), seat
    end
    -- 2. Si estás a un costado, busca el VehicleSeat más cercano (<= 60 studs)
    if not root then return nil, nil end
    local bestModel, bestSeat, minDist = nil, nil, 60
    local struct = workspace:FindFirstChild("Structures")
    if struct then
        for _, m in ipairs(struct:GetChildren()) do
            if m:IsA("Model") then
                local s = m:FindFirstChild("DriveSeat") or m:FindFirstChildWhichIsA("VehicleSeat", true)
                if s then
                    local d = (s.Position - root.Position).Magnitude
                    if d < minDist then
                        minDist = d
                        bestModel = m
                        bestSeat = s
                    end
                end
            end
        end
    end
    return bestModel, bestSeat
end

-- Obtiene el receptor exacto registrado: Hitboxes.FuelHitbox (offset -2.10, 0.75, 8.28)
local function getFuelReceptor(truck, seat)
    if truck then
        local hitboxes = truck:FindFirstChild("Hitboxes")
        local fuelHitbox = hitboxes and hitboxes:FindFirstChild("FuelHitbox")
        if fuelHitbox and fuelHitbox:IsA("BasePart") then
            return fuelHitbox, fuelHitbox.Position
        end
        local body = truck:FindFirstChild("Body")
        local gasCap = body and body:FindFirstChild("GasCap", true)
        if gasCap and gasCap:IsA("BasePart") then
            return gasCap, gasCap.Position
        end
    end
    local refCF = (seat and seat.CFrame) or CFrame.new()
    return seat, (refCF * CFrame.new(-2.10, 0.75, 8.28)).Position
end

-- Filtro exacto según tu log: ItemType == "Fuel" (evita Gas Mask y cualquier otro ítem)
local function isRealFuelCan(entity)
    if not entity or not entity.Parent then return false end
    local itemType = tostring(entity:GetAttribute("ItemType") or "")
    local n = entity.Name
    if itemType == "Fuel" or (n == "Fuel" and entity:IsA("Model")) then
        local drag = entity:FindFirstChild("ItemDrag", true) or entity:FindFirstChildWhichIsA("DragDetector", true)
        return drag ~= nil
    end
    return false
end

local function findFuelCans(refPos, maxRadius)
    local dropped = workspace:FindFirstChild("DroppedItems")
    if not dropped then return {} end

    local list = {}
    for _, item in ipairs(dropped:GetChildren()) do
        if isRealFuelCan(item) then
            local part = item:IsA("BasePart") and item or (item.PrimaryPart or item:FindFirstChildWhichIsA("BasePart", true))
            if part then
                local d = (part.Position - refPos).Magnitude
                if d <= maxRadius then
                    table.insert(list, { Entity = item, Part = part, Dist = d })
                end
            end
        end
    end
    table.sort(list, function(a, b) return a.Dist < b.Dist end)
    return list
end

-- ==============================================================================
-- 2. TELETRANSPORTE ESTILO ZHUB HACIA EL FUELHITBOX
-- ==============================================================================
local function sendFuelToTruckZHUB(entity, mainPart, receptorPart, targetPos)
    if not entity or not entity.Parent or not mainPart or not mainPart.Parent then return false end

    -- 1. Desanclar partes para que el servidor acepte la actualización
    if entity:IsA("Model") then
        for _, p in ipairs(entity:GetDescendants()) do
            if p:IsA("BasePart") then p.Anchored = false end
        end
    elseif entity:IsA("BasePart") then
        entity.Anchored = false
    end

    -- 2. CFrame directo al centro exacto de Hitboxes.FuelHitbox
    local targetCF = CFrame.new(targetPos)
    if entity:IsA("Model") then
        entity:PivotTo(targetCF)
    else
        mainPart.CFrame = targetCF
    end

    -- 3. Velocidad estrictamente en cero
    mainPart.AssemblyLinearVelocity = Vector3.zero
    mainPart.AssemblyAngularVelocity = Vector3.zero

    -- 4. Disparar toque contra el FuelHitbox (CanTouch = true)
    if firetouchinterest and receptorPart then
        pcall(function()
            firetouchinterest(mainPart, receptorPart, 0)
            firetouchinterest(mainPart, receptorPart, 1)
        end)
    end
    return true
end

local function executeSend(countToSend, statusLabel)
    local truck, seat = findMyTruck()
    if not truck or not seat then
        if statusLabel then statusLabel.Text = "❌ No se detectó tu Truck (acércate o súbete)." end
        return
    end

    local receptor, targetPos = getFuelReceptor(truck, seat)
    local cans = findFuelCans(seat.Position, Config.ScanRadius)
    if #cans == 0 then
        if statusLabel then statusLabel.Text = "⚠️ No hay bidones 'Fuel' cerca (<= " .. Config.ScanRadius .. " st)." end
        return
    end

    local limit = math.min(#cans, math.max(1, countToSend))
    local sent = 0
    for i = 1, limit do
        local c = cans[i]
        if c.Entity and c.Entity.Parent then
            sendFuelToTruckZHUB(c.Entity, c.Part, receptor, targetPos)
            sent = sent + 1
            if statusLabel then
                statusLabel.Text = string.format("⛽ Enviando %d / %d...", sent, limit)
            end
            task.wait(Config.DelayBetween)
        end
    end

    local fuelVal = truck:GetAttribute("Fuel") or 0
    local maxFuel = truck:GetAttribute("MaxFuel") or 250
    if statusLabel then
        statusLabel.Text = string.format("✅ Enviados: %d | Tanque: %.0f / %.0f", sent, fuelVal, maxFuel)
    end
end

-- ==============================================================================
-- 3. INTERFAZ NATIVA SIMPLE (SELECTOR DE CANTIDAD + BOTÓN ENVIAR)
-- ==============================================================================
local GuiParent = (gethui and gethui()) or CoreGui:FindFirstChild("RobloxGui") or lp:WaitForChild("PlayerGui")
local old = GuiParent:FindFirstChild("FuelTPZhubGui")
if old then old:Destroy() end

local sg = Instance.new("ScreenGui")
sg.Name = "FuelTPZhubGui"
sg.ResetOnSpawn = false
sg.Parent = GuiParent

local Frame = Instance.new("Frame")
Frame.Size = UDim2.fromOffset(260, 175)
Frame.Position = UDim2.new(0.5, -130, 0.35, 0)
Frame.BackgroundColor3 = Color3.fromRGB(20, 24, 32)
Frame.BorderSizePixel = 0
Frame.Active = true
Frame.Draggable = true
Frame.Parent = sg
Instance.new("UICorner", Frame).CornerRadius = UDim.new(0, 10)

local Title = Instance.new("TextLabel")
Title.Size = UDim2.new(1, -12, 0, 28)
Title.Position = UDim2.fromOffset(8, 4)
Title.BackgroundTransparency = 1
Title.Text = "⛽ GASOLINA -> TRUCK (ZHUB)"
Title.TextColor3 = Color3.fromRGB(255, 185, 55)
Title.Font = Enum.Font.GothamBold
Title.TextSize = 12
Title.TextXAlignment = Enum.TextXAlignment.Left
Title.Parent = Frame

local StatusLbl = Instance.new("TextLabel")
StatusLbl.Size = UDim2.new(1, -16, 0, 22)
StatusLbl.Position = UDim2.fromOffset(8, 30)
StatusLbl.BackgroundTransparency = 1
StatusLbl.Text = "Listo. Elige cuántos bidones enviar."
StatusLbl.TextColor3 = Color3.fromRGB(190, 235, 210)
StatusLbl.Font = Enum.Font.Code
StatusLbl.TextSize = 10
StatusLbl.TextXAlignment = Enum.TextXAlignment.Left
StatusLbl.Parent = Frame

-- Fila selector de cantidad (- | número editable | +)
local MinusBtn = Instance.new("TextButton")
MinusBtn.Size = UDim2.fromOffset(42, 34)
MinusBtn.Position = UDim2.fromOffset(10, 60)
MinusBtn.BackgroundColor3 = Color3.fromRGB(165, 50, 55)
MinusBtn.Text = "−"
MinusBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
MinusBtn.Font = Enum.Font.GothamBold
MinusBtn.TextSize = 18
MinusBtn.Parent = Frame
Instance.new("UICorner", MinusBtn).CornerRadius = UDim.new(0, 6)

local AmountBox = Instance.new("TextBox")
AmountBox.Size = UDim2.fromOffset(146, 34)
AmountBox.Position = UDim2.fromOffset(57, 60)
AmountBox.BackgroundColor3 = Color3.fromRGB(12, 15, 20)
AmountBox.Text = tostring(Config.Amount)
AmountBox.TextColor3 = Color3.fromRGB(255, 255, 255)
AmountBox.Font = Enum.Font.GothamBold
AmountBox.TextSize = 15
AmountBox.ClearTextOnFocus = false
AmountBox.Parent = Frame
Instance.new("UICorner", AmountBox).CornerRadius = UDim.new(0, 6)

local PlusBtn = Instance.new("TextButton")
PlusBtn.Size = UDim2.fromOffset(42, 34)
PlusBtn.Position = UDim2.fromOffset(208, 60)
PlusBtn.BackgroundColor3 = Color3.fromRGB(35, 145, 80)
PlusBtn.Text = "+"
PlusBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
PlusBtn.Font = Enum.Font.GothamBold
PlusBtn.TextSize = 18
PlusBtn.Parent = Frame
Instance.new("UICorner", PlusBtn).CornerRadius = UDim.new(0, 6)

local function syncAmount(val)
    Config.Amount = math.clamp(math.floor(tonumber(val) or 1), 1, 50)
    AmountBox.Text = tostring(Config.Amount)
end

MinusBtn.MouseButton1Click:Connect(function() syncAmount(Config.Amount - 1) end)
PlusBtn.MouseButton1Click:Connect(function() syncAmount(Config.Amount + 1) end)
AmountBox.FocusLost:Connect(function() syncAmount(AmountBox.Text) end)

-- Botón principal: Teletransportar cantidad elegida
local SendBtn = Instance.new("TextButton")
SendBtn.Size = UDim2.new(1, -20, 0, 36)
SendBtn.Position = UDim2.fromOffset(10, 102)
SendBtn.BackgroundColor3 = Color3.fromRGB(220, 120, 20)
SendBtn.Text = "⛽ ENVIAR GASOLINA AL COCHE"
SendBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
SendBtn.Font = Enum.Font.GothamBold
SendBtn.TextSize = 11
SendBtn.Parent = Frame
Instance.new("UICorner", SendBtn).CornerRadius = UDim.new(0, 7)

SendBtn.MouseButton1Click:Connect(function()
    syncAmount(AmountBox.Text)
    task.spawn(function() executeSend(Config.Amount, StatusLbl) end)
end)

-- Contador en vivo de combustible y bidones disponibles
local InfoLbl = Instance.new("TextLabel")
InfoLbl.Size = UDim2.new(1, -16, 0, 22)
InfoLbl.Position = UDim2.fromOffset(8, 145)
InfoLbl.BackgroundTransparency = 1
InfoLbl.Text = "Tanque: --/-- | Bidones cerca: --"
InfoLbl.TextColor3 = Color3.fromRGB(165, 180, 200)
InfoLbl.Font = Enum.Font.Code
InfoLbl.TextSize = 9
InfoLbl.TextXAlignment = Enum.TextXAlignment.Left
InfoLbl.Parent = Frame

task.spawn(function()
    while isAlive() do
        task.wait(0.8)
        local truck, seat = findMyTruck()
        if truck and seat then
            local f = truck:GetAttribute("Fuel") or 0
            local mf = truck:GetAttribute("MaxFuel") or 250
            local cans = findFuelCans(seat.Position, Config.ScanRadius)
            InfoLbl.Text = string.format("Tanque: %.0f/%.0f | Bidones cerca: %d", f, mf, #cans)
        else
            InfoLbl.Text = "Tanque: Sin coche | Bidones cerca: --"
        end
    end
end)
