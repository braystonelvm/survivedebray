local Players = game:GetService("Players")
local lp = Players.LocalPlayer

-- Devuelve el Truck exacto en el que estás sentado (o el más cercano si estás a pie)
local function getMyTruck()
    local char = lp.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")

    -- 1. Si estás sentado, sube desde el asiento hasta el modelo Truck real
    if hum and hum.SeatPart and hum.SeatPart:IsA("VehicleSeat") then
        local current = hum.SeatPart
        while current and current ~= workspace do
            if current:IsA("Model") and current.Parent and current.Parent.Name == "Structures" then
                return current
            end
            current = current.Parent
        end
    end

    -- 2. Si estás a pie, elige el Truck más cercano de los 2 que hay
    local structs = workspace:FindFirstChild("Structures")
    if not structs or not root then return nil end

    local bestTruck, minDist = nil, math.huge
    for _, m in ipairs(structs:GetChildren()) do
        if m:IsA("Model") and m.Name == "Truck" then
            local seat = m:FindFirstChild("DriveSeat") or m:FindFirstChildWhichIsA("VehicleSeat", true)
            if seat then
                local d = (seat.Position - root.Position).Magnitude
                if d < minDist then
                    minDist = d
                    bestTruck = m
                end
            end
        end
    end
    return bestTruck
end

-- Lee la vida real desde MockHumanoid
local function getTruckHP(truck)
    if not truck then return 0, 2500, 0 end
    local mock = truck:FindFirstChild("MockHumanoid", true)
    if mock then
        local hp = mock:GetAttribute("Health") or 2500
        local maxHp = mock:GetAttribute("MaxHealth") or 2500
        local pct = math.floor((hp / math.max(maxHp, 1)) * 100)
        return hp, maxHp, pct
    end
    return 0, 2500, 0
end

-- Prueba rápida: lista los 2 camiones con su posición y vida real
local structs = workspace:FindFirstChild("Structures")
if structs then
    local idx = 0
    for _, m in ipairs(structs:GetChildren()) do
        if m:IsA("Model") and m.Name == "Truck" then
            idx = idx + 1
            local hp, maxHp, pct = getTruckHP(m)
            local seat = m:FindFirstChild("DriveSeat")
            local pos = seat and seat.Position or Vector3.zero
            print(string.format("[Truck #%d] HP: %d / %d (%d%%) | Pos: (%.1f, %.1f, %.1f)",
                idx, hp, maxHp, pct, pos.X, pos.Y, pos.Z))
        end
    end
end