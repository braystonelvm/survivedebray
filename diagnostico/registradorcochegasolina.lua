-- ==============================================================================
-- REGISTRADOR DE COCHE Y GASOLINA (SOLO LECTURA | COPIAR DATOS AL PORTAPAPELES)
-- ==============================================================================

local Players = game:GetService("Players")
local CoreGui = game:GetService("CoreGui")
local lp = Players.LocalPlayer

local SCAN_RADIUS_FUEL = 45 -- Radio en studs para buscar la gasolina que pongas a un costado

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
    -- 1. Si estás sentado en el coche
    if hum and hum.SeatPart and hum.SeatPart:IsA("VehicleSeat") then
        local seat = hum.SeatPart
        return getVehicleRootModel(seat), seat
    end
    -- 2. Si estás parado a un costado, busca el VehicleSeat más cercano (<= 40 studs)
    if not root then return nil, nil end
    local bestModel, bestSeat, minDist = nil, nil, 40
    for _, desc in ipairs(workspace:GetDescendants()) do
        if desc:IsA("VehicleSeat") then
            local d = (desc.Position - root.Position).Magnitude
            if d < minDist then
                minDist = d
                bestSeat = desc
                bestModel = getVehicleRootModel(desc)
            end
        end
    end
    return bestModel, bestSeat
end

local function attrsText(obj)
    local ok, attrs = pcall(function() return obj:GetAttributes() end)
    if not ok or not attrs then return "" end
    local parts = {}
    for k, v in pairs(attrs) do
        table.insert(parts, tostring(k) .. "=" .. tostring(v))
    end
    table.sort(parts)
    if #parts == 0 then return "" end
    return " | attrs: " .. table.concat(parts, ", ")
end

local function fmtVec(v)
    return string.format("(%.2f, %.2f, %.2f)", v.X, v.Y, v.Z)
end

local function partPos(obj)
    if not obj then return nil end
    if obj:IsA("BasePart") then return obj.Position end
    if obj:IsA("Attachment") then return obj.WorldPosition end
    if obj:IsA("Model") then
        local ok, cf = pcall(function() return obj:GetPivot() end)
        if ok and cf then return cf.Position end
        local pp = obj.PrimaryPart or obj:FindFirstChildWhichIsA("BasePart", true)
        if pp then return pp.Position end
    end
    return nil
end

local function runScan()
    local lines = {}
    local function log(s) table.insert(lines, tostring(s)) end

    log("=== REGISTRADOR DE COCHE Y GASOLINA ===")
    log("Jugador: " .. lp.Name)

    local _, root = getCharParts()
    local myPos = root and root.Position or Vector3.zero
    log("Mi posicion: " .. fmtVec(myPos))
    log("")

    -- 1. PARTES DEL COCHE
    local car, seat = findVehicle()
    local refPos = (seat and seat.Position) or myPos
    if car and seat then
        log("--- VEHICULO DETECTADO ---")
        log("Nombre: " .. car.Name .. " | Ruta: " .. car:GetFullName() .. attrsText(car))
        log("DriveSeat: " .. seat:GetFullName() .. " | Pos: " .. fmtVec(seat.Position) .. attrsText(seat))
        log("PrimaryPart: " .. (car.PrimaryPart and car.PrimaryPart.Name or "nil"))
        log("")
        log("--- PARTES Y RECEPTORES DEL COCHE (offset relativo al DriveSeat) ---")
        local count = 0
        for _, d in ipairs(car:GetDescendants()) do
            if d:IsA("BasePart") or d:IsA("ProximityPrompt") or d:IsA("Attachment") or d:IsA("DragDetector") or d:IsA("RemoteEvent") then
                count = count + 1
                local nl = d.Name:lower()
                local isKey = nl:find("fuel") or nl:find("gas") or nl:find("tank") or nl:find("cap")
                    or nl:find("wheel") or nl:find("tire") or nl:find("seat") or nl:find("trunk")
                    or nl:find("engine") or nl:find("touch") or nl:find("prompt")
                    or d:IsA("ProximityPrompt") or d:IsA("RemoteEvent") or d:IsA("DragDetector")

                local extra = ""
                if d:IsA("BasePart") then
                    local rel = seat.CFrame:PointToObjectSpace(d.Position)
                    extra = string.format(" | offsetSeat=%s | size=%s | CanCollide=%s CanTouch=%s",
                        fmtVec(rel), fmtVec(d.Size), tostring(d.CanCollide), tostring(d.CanTouch))
                elseif d:IsA("ProximityPrompt") then
                    extra = string.format(" | Object='%s' Action='%s' Enabled=%s Hold=%.2f Dist=%.1f",
                        tostring(d.ObjectText), tostring(d.ActionText), tostring(d.Enabled), d.HoldDuration, d.MaxActivationDistance)
                elseif d:IsA("Attachment") then
                    local rel = seat.CFrame:PointToObjectSpace(d.WorldPosition)
                    extra = " | offsetSeat=" .. fmtVec(rel)
                end

                if isKey or count <= 80 then
                    log(string.format("[%s] %s (%s)%s%s",
                        isKey and "CLAVE" or "parte",
                        d:GetFullName():gsub("^" .. car:GetFullName() .. "%.", ""),
                        d.ClassName, extra, attrsText(d)))
                end
            end
        end
        log(string.format("Total elementos relevantes escaneados en el coche: %d", count))
    else
        log("NO se detecto ningun coche (subete al coche o parate a menos de 40 studs).")
    end

    log("")
    log(string.format("--- OBJETOS CERCANOS / GASOLINA (<= %d studs) ---", SCAN_RADIUS_FUEL))

    local foundFuel = 0
    local checked = {}
    local function scanContainer(container, label)
        if not container then return end
        for _, item in ipairs(container:GetChildren()) do
            if not checked[item] and item ~= car and item ~= lp.Character and (item:IsA("Model") or item:IsA("BasePart") or item:IsA("Tool")) then
                local pos = partPos(item)
                if pos then
                    local dist = (pos - refPos).Magnitude
                    if dist <= SCAN_RADIUS_FUEL then
                        local n = item.Name:lower()
                        local isGas = n:find("fuel") or n:find("gas") or n:find("petrol") or n:find("jerry") or n:find("can") or n:find("oil") or n:find("combustible") or n:find("bidon")
                        if isGas or container.Name == "DroppedItems" or item:IsA("Tool") then
                            checked[item] = true
                            foundFuel = foundFuel + 1
                            local drag = item:FindFirstChild("ItemDrag", true) or item:FindFirstChildWhichIsA("DragDetector", true)
                            local reqNet = item:FindFirstChild("RequestNetworkOwnership", true)
                            local prompt = item:FindFirstChildWhichIsA("ProximityPrompt", true)
                            local relStr = (seat and (" | offsetSeat=" .. fmtVec(seat.CFrame:PointToObjectSpace(pos)))) or ""
                            log(string.format("[%s] %s (%s) en %s | dist=%.1f%s | Drag=%s | ReqNet=%s | Prompt=%s%s",
                                isGas and "GAS!" or "item",
                                item.Name, item.ClassName, label, dist, relStr,
                                drag and drag.Name or "no",
                                reqNet and reqNet.Name or "no",
                                prompt and (prompt.ObjectText .. "/" .. prompt.ActionText) or "no",
                                attrsText(item)))
                        end
                    end
                end
            end
        end
    end

    scanContainer(workspace:FindFirstChild("DroppedItems"), "DroppedItems")
    scanContainer(workspace:FindFirstChild("Structures"), "Structures")
    scanContainer(lp:FindFirstChild("Backpack"), "Backpack")
    scanContainer(lp.Character, "Character")
    scanContainer(workspace, "Workspace")

    if foundFuel == 0 then
        log("No se detectaron objetos/gasolina a <= " .. SCAN_RADIUS_FUEL .. " studs.")
    else
        log("Total objetos/gasolina cercanos: " .. foundFuel)
    end

    log("")
    log("=== FIN ===")
    return table.concat(lines, "\n"), #lines
end

-- ==============================================================================
-- INTERFAZ SIMPLE NATIVA
-- ==============================================================================
local guiParent = (gethui and gethui()) or CoreGui:FindFirstChild("RobloxGui") or lp:WaitForChild("PlayerGui")
local old = guiParent:FindFirstChild("RegCocheGasGui")
if old then old:Destroy() end

local gui = Instance.new("ScreenGui")
gui.Name = "RegCocheGasGui"
gui.ResetOnSpawn = false
gui.Parent = guiParent

local frame = Instance.new("Frame")
frame.Size = UDim2.fromOffset(320, 175)
frame.Position = UDim2.new(0.5, -160, 0.4, 0)
frame.BackgroundColor3 = Color3.fromRGB(22, 25, 32)
frame.BorderSizePixel = 0
frame.Active = true
frame.Draggable = true
frame.Parent = gui
Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 10)

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, 0, 0, 32)
title.BackgroundTransparency = 1
title.Text = "🚗⛽ REGISTRADOR COCHE + GAS"
title.TextColor3 = Color3.fromRGB(255, 195, 65)
title.Font = Enum.Font.GothamBold
title.TextSize = 13
title.Parent = frame

local status = Instance.new("TextLabel")
status.Size = UDim2.new(1, -20, 0, 44)
status.Position = UDim2.fromOffset(10, 34)
status.BackgroundTransparency = 1
status.Text = "Listo. Pon la gasolina al lado del coche y pulsa RE-ESCANEAR."
status.TextColor3 = Color3.fromRGB(205, 215, 225)
status.Font = Enum.Font.Gotham
status.TextSize = 11
status.TextWrapped = true
status.TextYAlignment = Enum.TextYAlignment.Top
status.Parent = frame

local function mkBtn(text, y, color)
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(1, -20, 0, 34)
    b.Position = UDim2.fromOffset(10, y)
    b.BackgroundColor3 = color
    b.Text = text
    b.TextColor3 = Color3.fromRGB(255, 255, 255)
    b.Font = Enum.Font.GothamBold
    b.TextSize = 12
    b.BorderSizePixel = 0
    b.Parent = frame
    Instance.new("UICorner", b).CornerRadius = UDim.new(0, 7)
    return b
end

local copyBtn = mkBtn("📋 COPIAR DATOS", 86, Color3.fromRGB(35, 140, 80))
local rescanBtn = mkBtn("🔄 RE-ESCANEAR", 128, Color3.fromRGB(55, 65, 85))

local lastData = ""
local function doScan()
    status.Text = "Escaneando coche y gasolina..."
    task.spawn(function()
        local ok, data, lineCount = pcall(runScan)
        if ok then
            lastData = data
            status.Text = string.format("Listo: %d líneas registradas. Pulsa COPIAR DATOS.", lineCount)
        else
            status.Text = "Error: " .. tostring(data)
        end
    end)
end

copyBtn.MouseButton1Click:Connect(function()
    if lastData == "" then
        status.Text = "Espera a que termine el escaneo."
        return
    end
    if setclipboard then
        setclipboard(lastData)
    elseif toclipboard then
        toclipboard(lastData)
    end
    status.Text = "✅ Datos copiados. Pégalos en el chat."
end)

rescanBtn.MouseButton1Click:Connect(doScan)
doScan()
