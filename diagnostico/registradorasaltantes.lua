-- ==============================================================================
-- REGISTRADOR EN VIVO: ASALTANTES / FRENO DEL COCHE (PLAY / PAUSA / STOP / COPIAR)
-- Solo lectura: no modifica físicas, atributos ni colisiones.
-- ==============================================================================

local Players = game:GetService("Players")
local CoreGui = game:GetService("CoreGui")
local RunService = game:GetService("RunService")
local lp = Players.LocalPlayer

getgenv().RaidLogger_Gen = (getgenv().RaidLogger_Gen or 0) + 1
local MY_GEN = getgenv().RaidLogger_Gen
local function isAlive()
    return getgenv().RaidLogger_Gen == MY_GEN
end

local State = {
    Running = false,
    Paused = false,
    StartTick = 0,
    Logs = {},
    LastAttrs = {},
    LastSeatState = nil,
    LastAnchored = nil,
    LastSpeed = 0,
    LastSampleTick = 0,
    Conns = {}
}

-- ==============================================================================
-- 1. UTILIDADES
-- ==============================================================================
local function elapsed()
    return string.format("%.2fs", tick() - State.StartTick)
end

local function addLog(msg)
    local line = string.format("[%s] %s", elapsed(), tostring(msg))
    table.insert(State.Logs, line)
    if #State.Logs > 800 then
        table.remove(State.Logs, 1)
    end
end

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

local function findVehicle()
    local _, root, hum = getCharParts()
    if hum and hum.SeatPart and hum.SeatPart:IsA("VehicleSeat") then
        local seat = hum.SeatPart
        return getVehicleRootModel(seat), seat
    end
    if not root then return nil, nil end
    local struct = workspace:FindFirstChild("Structures")
    if struct then
        local best, bestSeat, minDist = nil, nil, 60
        for _, m in ipairs(struct:GetChildren()) do
            if m:IsA("Model") then
                local s = m:FindFirstChild("DriveSeat") or m:FindFirstChildWhichIsA("VehicleSeat", true)
                if s then
                    local d = (s.Position - root.Position).Magnitude
                    if d < minDist then
                        minDist = d
                        best, bestSeat = m, s
                    end
                end
            end
        end
        return best, bestSeat
    end
    return nil, nil
end

local function clearConns()
    for _, c in ipairs(State.Conns) do
        pcall(function() c:Disconnect() end)
    end
    table.clear(State.Conns)
end

local function hookAttributeChanges(obj, tag)
    if not obj then return end
    local attrs = obj:GetAttributes()
    for k, v in pairs(attrs) do
        State.LastAttrs[tag .. "." .. k] = tostring(v)
    end
    local conn = obj.AttributeChanged:Connect(function(attrName)
        if not State.Running or State.Paused then return end
        local newVal = tostring(obj:GetAttribute(attrName))
        local key = tag .. "." .. attrName
        local oldVal = State.LastAttrs[key]
        if oldVal ~= newVal then
            State.LastAttrs[key] = newVal
            addLog(string.format("ATTR %s: %s -> %s", key, tostring(oldVal), newVal))
        end
    end)
    table.insert(State.Conns, conn)
end

local function scanNearbyEnemies(refPos, radius)
    local folder = workspace:FindFirstChild("Characters") or workspace
    local count = 0
    local sample = {}
    for _, ent in ipairs(folder:GetChildren()) do
        if ent:IsA("Model") and ent ~= lp.Character and not Players:GetPlayerFromCharacter(ent) then
            local eRoot = ent:FindFirstChild("HumanoidRootPart") or ent.PrimaryPart
            local hum = ent:FindFirstChildOfClass("Humanoid")
            if eRoot and (not hum or hum.Health > 0) then
                local d = (eRoot.Position - refPos).Magnitude
                if d <= radius then
                    count = count + 1
                    if #sample < 4 then
                        local tool = ent:FindFirstChildOfClass("Tool")
                        local tName = tool and (" [" .. tool.Name .. "]") or ""
                        table.insert(sample, string.format("%s%s(%.0fst)", ent.Name, tName, d))
                    end
                end
            end
        end
    end
    return count, table.concat(sample, ", ")
end

-- ==============================================================================
-- 2. INTERFAZ SIMPLE (PLAY / PAUSA / STOP / COPIAR)
-- ==============================================================================
local guiParent = (gethui and gethui()) or CoreGui:FindFirstChild("RobloxGui") or lp:WaitForChild("PlayerGui")
local old = guiParent:FindFirstChild("RaidLoggerGui")
if old then old:Destroy() end

local gui = Instance.new("ScreenGui")
gui.Name = "RaidLoggerGui"
gui.ResetOnSpawn = false
gui.Parent = guiParent

local frame = Instance.new("Frame")
frame.Size = UDim2.fromOffset(310, 178)
frame.Position = UDim2.new(0.5, -155, 0.35, 0)
frame.BackgroundColor3 = Color3.fromRGB(20, 23, 30)
frame.BorderSizePixel = 0
frame.Active = true
frame.Draggable = true
frame.Parent = gui
Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 10)

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -16, 0, 26)
title.Position = UDim2.fromOffset(8, 4)
title.BackgroundTransparency = 1
title.Text = "📊 REGISTRADOR EN VIVO (ASALTANTES)"
title.TextColor3 = Color3.fromRGB(255, 195, 65)
title.Font = Enum.Font.GothamBold
title.TextSize = 11
title.TextXAlignment = Enum.TextXAlignment.Left
title.Parent = frame

local status = Instance.new("TextLabel")
status.Size = UDim2.new(1, -16, 0, 32)
status.Position = UDim2.fromOffset(8, 28)
status.BackgroundTransparency = 1
status.Text = "Estado: DETENIDO | Líneas: 0"
status.TextColor3 = Color3.fromRGB(205, 220, 235)
status.Font = Enum.Font.Code
status.TextSize = 10
status.TextWrapped = true
status.TextXAlignment = Enum.TextXAlignment.Left
status.Parent = frame

local function mkBtn(text, x, y, w, h, color)
    local b = Instance.new("TextButton")
    b.Size = UDim2.fromOffset(w, h)
    b.Position = UDim2.fromOffset(x, y)
    b.BackgroundColor3 = color
    b.Text = text
    b.TextColor3 = Color3.fromRGB(255, 255, 255)
    b.Font = Enum.Font.GothamBold
    b.TextSize = 11
    b.BorderSizePixel = 0
    b.Parent = frame
    Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
    return b
end

local playBtn  = mkBtn("▶ PLAY", 10, 68, 92, 34, Color3.fromRGB(35, 145, 75))
local pauseBtn = mkBtn("⏸ PAUSA", 109, 68, 92, 34, Color3.fromRGB(210, 145, 25))
local stopBtn  = mkBtn("⏹ STOP", 208, 68, 92, 34, Color3.fromRGB(175, 45, 45))
local copyBtn  = mkBtn("📋 COPIAR DATOS", 10, 110, 290, 34, Color3.fromRGB(50, 95, 175))

local hint = Instance.new("TextLabel")
hint.Size = UDim2.new(1, -16, 0, 22)
hint.Position = UDim2.fromOffset(8, 150)
hint.BackgroundTransparency = 1
hint.Text = "Pulsa PLAY antes de la oleada, STOP al terminar y COPIAR."
hint.TextColor3 = Color3.fromRGB(150, 165, 185)
hint.Font = Enum.Font.Gotham
hint.TextSize = 9
hint.TextXAlignment = Enum.TextXAlignment.Left
hint.Parent = frame

local function updateUI(prefix)
    status.Text = string.format("%s | Líneas: %d", prefix, #State.Logs)
end

-- ==============================================================================
-- 3. ACCIONES DE LOS BOTONES
-- ==============================================================================
playBtn.MouseButton1Click:Connect(function()
    clearConns()
    table.clear(State.Logs)
    table.clear(State.LastAttrs)

    State.Running = true
    State.Paused = false
    State.StartTick = tick()
    State.LastSampleTick = 0
    State.LastSpeed = 0

    local char, _, hum = getCharParts()
    local car, seat = findVehicle()

    addLog("=== INICIO REGISTRO ASALTANTES ===")
    addLog("Jugador: " .. lp.Name)
    addLog("Coche detectado: " .. (car and car:GetFullName() or "ninguno"))
    if car then
        hookAttributeChanges(car, "Truck")
        local cfg = car:FindFirstChild("Configuration", true) or car:FindFirstChild("Config", true)
        if cfg then hookAttributeChanges(cfg, "TruckConfig") end
    end
    if seat then
        hookAttributeChanges(seat, "DriveSeat")
        State.LastAnchored = seat.Anchored
        addLog("DriveSeat.Anchored inicial: " .. tostring(seat.Anchored))
    end
    if char then hookAttributeChanges(char, "Char") end
    if hum then
        State.LastSeatState = (hum.SeatPart ~= nil)
        addLog("Sentado inicial: " .. tostring(State.LastSeatState))
    end
    hookAttributeChanges(workspace, "Workspace")

    updateUI("🟢 GRABANDO")
end)

pauseBtn.MouseButton1Click:Connect(function()
    if not State.Running then return end
    State.Paused = not State.Paused
    if State.Paused then
        addLog("--- PAUSADO ---")
        updateUI("⏸ PAUSADO")
        pauseBtn.Text = "▶ SEG."
    else
        addLog("--- REANUDADO ---")
        updateUI("🟢 GRABANDO")
        pauseBtn.Text = "⏸ PAUSA"
    end
end)

stopBtn.MouseButton1Click:Connect(function()
    if not State.Running then return end
    State.Running = false
    State.Paused = false
    pauseBtn.Text = "⏸ PAUSA"
    addLog("=== FIN REGISTRO ===")
    clearConns()
    updateUI("⏹ DETENIDO")
end)

copyBtn.MouseButton1Click:Connect(function()
    if #State.Logs == 0 then
        status.Text = "⚠️ No hay datos todavía. Pulsa PLAY primero."
        return
    end
    local text = table.concat(State.Logs, "\n")
    if setclipboard then
        setclipboard(text)
    elseif toclipboard then
        toclipboard(text)
    end
    updateUI("✅ COPIADO")
end)

-- ==============================================================================
-- 4. MUESTREO EN VIVO (SOLO CUANDO ESTÁ EN PLAY Y NO PAUSADO)
-- ==============================================================================
RunService.Heartbeat:Connect(function()
    if not isAlive() or not State.Running or State.Paused then return end

    local now = tick()
    if (now - State.LastSampleTick) < 0.25 then return end
    State.LastSampleTick = now

    local _, root, hum = getCharParts()
    local car, seat = findVehicle()
    if not root or not hum then return end

    local seated = (hum.SeatPart ~= nil)
    if State.LastSeatState ~= seated then
        State.LastSeatState = seated
        addLog("EVENTO Sentado cambio -> " .. tostring(seated))
    end

    if seat and State.LastAnchored ~= seat.Anchored then
        State.LastAnchored = seat.Anchored
        addLog("EVENTO DriveSeat.Anchored cambio -> " .. tostring(seat.Anchored))
    end

    local speed = Vector3.new(root.AssemblyLinearVelocity.X, 0, root.AssemblyLinearVelocity.Z).Magnitude
    local drop = State.LastSpeed - speed

    -- Registrar si hay un frenazo brusco (> 35 st/s en 0.25s)
    if State.LastSpeed >= 45 and drop >= 35 then
        local cCount, cList = scanNearbyEnemies(root.Position, 45)
        local stunned = car and tostring(car:GetAttribute("Stunned")) or "nil"
        addLog(string.format("FRENAZO: %.1f -> %.1f st/s | Stunned=%s | Enemigos<=45st=%d [%s]",
            State.LastSpeed, speed, stunned, cCount, cList))
    end

    State.LastSpeed = speed
    updateUI("🟢 GRABANDO")
end)