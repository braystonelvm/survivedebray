-- ==============================================================================
-- REGISTRADOR DE MAPA: PUERTA NUCLEAR + GASOLINERAS + COFRES (SOLO LECTURA)
-- Escanea una vez, guarda en cache y copia los datos para pasarselos a Vale.
-- No mueve al personaje, no activa prompts, no toca nada.
-- ==============================================================================

local Players = game:GetService("Players")
local CoreGui = game:GetService("CoreGui")
local lp = Players.LocalPlayer

local LogLines = {}
local function log(s)
    table.insert(LogLines, tostring(s))
end

local function fmtPos(p)
    if not p then return "sin posicion" end
    return string.format("Vector3.new(%.1f, %.1f, %.1f)", p.X, p.Y, p.Z)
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

local function scan()
    LogLines = {}
    log("=== REGISTRADOR DE MAPA ===")
    log("Jugador: " .. lp.Name)
    local root = lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
    log("Mi posicion: " .. fmtPos(root and root.Position))
    log("")

    -- 1. Reactor y puerta
    local doorPos = nil
    local map = workspace:FindFirstChild("Map")
    local tiles = map and map:FindFirstChild("Tiles")
    log("--- TILES DEL MAPA ---")
    if tiles then
        for _, t in ipairs(tiles:GetChildren()) do
            log(string.format("[Tile] %s (%s) %s", t.Name, t.ClassName, fmtPos(partPos(t))))
        end
    else
        log("No se encontro workspace.Map.Tiles")
    end
    log("")

    local reactor = tiles and tiles:FindFirstChild("Nuclear Reactor")
    if not reactor then
        for _, obj in ipairs(workspace:GetDescendants()) do
            if obj:IsA("Model") and obj.Name == "Nuclear Reactor" then
                reactor = obj
                break
            end
        end
    end
    log("--- REACTOR ---")
    if reactor then
        log("Modelo: " .. reactor:GetFullName() .. " " .. fmtPos(partPos(reactor)) .. attrsText(reactor))
        local entrance = reactor:FindFirstChild("Entrance")
        if entrance then
            doorPos = partPos(entrance)
            log("Entrance: " .. entrance:GetFullName() .. " (" .. entrance.ClassName .. ") " .. fmtPos(doorPos) .. attrsText(entrance))
        else
            log("Sin pieza Entrance directa. Hijos del reactor:")
            for _, c in ipairs(reactor:GetChildren()) do
                log(string.format("  [Hijo] %s (%s) %s", c.Name, c.ClassName, fmtPos(partPos(c))))
            end
        end
    else
        log("No se encontro modelo Nuclear Reactor")
    end
    log("")

    -- 2. Todos los ProximityPrompts (para ver como se llaman de verdad)
    local prompts = {}
    for _, obj in ipairs(workspace:GetDescendants()) do
        if obj:IsA("ProximityPrompt") then
            table.insert(prompts, obj)
        end
    end
    log(string.format("--- PROXIMITY PROMPTS (%d) ---", #prompts))
    local gasCount = 0
    for _, prompt in ipairs(prompts) do
        local pos = partPos(prompt.Parent)
        local text = ((prompt.ObjectText or "") .. " " .. (prompt.ActionText or "")):lower()
        local isGas = text:find("gas") or text:find("fuel") or text:find("surtidor") or text:find("gasolina")
        if isGas then gasCount = gasCount + 1 end
        local distDoor = (pos and doorPos) and string.format(" | distPuerta=%d", math.floor((pos - doorPos).Magnitude)) or ""
        local distBase = pos and string.format(" | distBase=%d", math.floor(Vector3.new(pos.X, 0, pos.Z).Magnitude)) or ""
        log(string.format("[%s] Object='%s' Action='%s' Enabled=%s | padre=%s (%s) %s%s%s",
            isGas and "GAS?" or "prompt",
            prompt.ObjectText, prompt.ActionText, tostring(prompt.Enabled),
            prompt.Parent and prompt.Parent:GetFullName() or "?",
            prompt.Parent and prompt.Parent.ClassName or "?",
            fmtPos(pos), distDoor, distBase))
    end
    log(string.format("Prompts tipo gasolina: %d", gasCount))
    log("")

    -- 3. Modelos/objetos con nombres sospechosos
    log("--- OBJETOS CON NOMBRE GAS/FUEL/CHEST/CRATE/REACTOR ---")
    local found = 0
    for _, obj in ipairs(workspace:GetDescendants()) do
        if obj:IsA("Model") or obj:IsA("BasePart") then
            local n = obj.Name:lower()
            if n:find("gas") or n:find("fuel") or n:find("chest") or n:find("crate") or n:find("reactor") then
                -- Solo el nivel mas alto que coincida, para no inundar
                local parent = obj.Parent
                local parentMatches = false
                if parent then
                    local pn = parent.Name:lower()
                    parentMatches = pn:find("gas") or pn:find("fuel") or pn:find("chest") or pn:find("crate") or pn:find("reactor")
                end
                if not parentMatches then
                    found = found + 1
                    if found <= 200 then
                        local pos = partPos(obj)
                        local distDoor = (pos and doorPos) and string.format(" | distPuerta=%d", math.floor((pos - doorPos).Magnitude)) or ""
                        log(string.format("[Obj] %s (%s) %s%s%s", obj:GetFullName(), obj.ClassName, fmtPos(pos), distDoor, attrsText(obj)))
                    end
                end
            end
        end
    end
    log(string.format("Objetos sospechosos: %d (mostrando max 200)", found))
    log("")
    log("=== FIN ===")
    return table.concat(LogLines, "\n")
end

-- GUI simple nativa (sin Fluent)
local guiParent = (gethui and gethui()) or CoreGui:FindFirstChild("RobloxGui") or lp:WaitForChild("PlayerGui")
local old = guiParent:FindFirstChild("RegistradorMapaGui")
if old then old:Destroy() end

local gui = Instance.new("ScreenGui")
gui.Name = "RegistradorMapaGui"
gui.ResetOnSpawn = false
gui.Parent = guiParent

local frame = Instance.new("Frame")
frame.Size = UDim2.fromOffset(340, 190)
frame.Position = UDim2.new(0.5, -170, 0.5, -95)
frame.BackgroundColor3 = Color3.fromRGB(24, 26, 30)
frame.BorderSizePixel = 0
frame.Active = true
frame.Draggable = true
frame.Parent = gui
local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 10)
corner.Parent = frame

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, 0, 0, 34)
title.BackgroundTransparency = 1
title.Text = "📋 REGISTRADOR DE MAPA"
title.TextColor3 = Color3.fromRGB(255, 255, 255)
title.Font = Enum.Font.GothamBold
title.TextSize = 15
title.Parent = frame

local status = Instance.new("TextLabel")
status.Size = UDim2.new(1, -20, 0, 52)
status.Position = UDim2.fromOffset(10, 38)
status.BackgroundTransparency = 1
status.Text = "Escaneando..."
status.TextColor3 = Color3.fromRGB(190, 198, 208)
status.Font = Enum.Font.Gotham
status.TextSize = 13
status.TextWrapped = true
status.TextYAlignment = Enum.TextYAlignment.Top
status.Parent = frame

local function makeBtn(text, y, color)
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(1, -20, 0, 36)
    b.Position = UDim2.fromOffset(10, y)
    b.BackgroundColor3 = color
    b.Text = text
    b.TextColor3 = Color3.fromRGB(255, 255, 255)
    b.Font = Enum.Font.GothamBold
    b.TextSize = 14
    b.BorderSizePixel = 0
    b.Parent = frame
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, 7)
    c.Parent = b
    return b
end

local copyBtn = makeBtn("📋 COPIAR DATOS", 96, Color3.fromRGB(40, 130, 80))
local rescanBtn = makeBtn("🔄 RE-ESCANEAR", 140, Color3.fromRGB(60, 70, 90))

local lastData = ""
local function doScan()
    status.Text = "Escaneando mapa..."
    task.spawn(function()
        local ok, data = pcall(scan)
        if ok then
            lastData = data
            status.Text = string.format("Listo: %d lineas. Pulsa COPIAR DATOS y pegaselo a Vale.", #LogLines)
        else
            status.Text = "Error al escanear: " .. tostring(data)
        end
    end)
end

copyBtn.MouseButton1Click:Connect(function()
    if lastData == "" then
        status.Text = "Todavia no hay datos. Espera el escaneo."
        return
    end
    if setclipboard then
        setclipboard(lastData)
    elseif toclipboard then
        toclipboard(lastData)
    end
    status.Text = "✅ Datos copiados. Pegamelos en el chat."
end)

rescanBtn.MouseButton1Click:Connect(doScan)

doScan()
