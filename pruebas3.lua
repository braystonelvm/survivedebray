-- ==============================================================================
-- REGISTRADOR FORENSE DE MOVIMIENTO + RADIO DE INFECCIÓN DE VIRUS (0% LAG)
-- ==============================================================================

local Players = game:GetService("Players")
local CoreGui = game:GetService("CoreGui")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local lp = Players.LocalPlayer

RunService.RenderStepped:Connect(function()
    pcall(function()
        UserInputService.MouseIconEnabled = true
    end)
end)

local Recorder = {
    Active = false,
    StartTime = 0,
    Logs = {},
    BossCount = 0,
    ProjCount = 0,
    VirusLostCount = 0,
    InspectedModels = {},
    TrackedProjectiles = {},
    TrackedZombies = {}
}

local UIStatusLabel = nil
local UICounterLabel = nil

local function fmtVec(v)
    return string.format("(%.1f, %.1f, %.1f)", v.X, v.Y, v.Z)
end

local function addLog(tag, msg)
    if not Recorder.Active then return end
    local elapsed = tick() - Recorder.StartTime
    local line = string.format("[t+%06.2fs] [%s] %s", elapsed, tag, msg)
    table.insert(Recorder.Logs, line)

    if UIStatusLabel then
        UIStatusLabel.Text = line
    end
    if UICounterLabel then
        UICounterLabel.Text = string.format(
            "Eventos: %d | VirusPerdidos: %d | Proy: %d",
            #Recorder.Logs, Recorder.VirusLostCount, Recorder.ProjCount
        )
    end
end

local function getAttributesString(inst)
    local attrs = inst:GetAttributes()
    local out = {}
    for k, v in pairs(attrs) do
        table.insert(out, tostring(k) .. "=" .. tostring(v))
    end
    return (#out > 0) and ("{" .. table.concat(out, ", ") .. "}") or "{}"
end

-- ==============================================================================
-- 1. DETECTOR DE ESTADO DE INFECCIÓN EN ZOMBIS (ATRIBUTOS + INSTANCIAS INTERNAS)
-- ==============================================================================

local function checkZombieInfected(model)
    if not model or not model.Parent then return false, "Ninguno" end

    -- 1. Revisar atributos del modelo (ej. HackerVirus, HackerVirusActive, Infected, etc.)
    for attrName, attrVal in pairs(model:GetAttributes()) do
        local low = attrName:lower()
        if low:find("virus", 1, true) or low:find("infect", 1, true) or low:find("hacker", 1, true) then
            if attrVal == true or (type(attrVal) == "number" and attrVal > 0) or (type(attrVal) == "string" and attrVal ~= "" and attrVal ~= "false") then
                return true, attrName .. "=" .. tostring(attrVal)
            end
        end
    end

    -- 2. Revisar valores/tags hijos directos (BoolValue, StringValue, Highlight, etc.)
    for _, child in ipairs(model:GetChildren()) do
        local low = child.Name:lower()
        if low:find("virus", 1, true) or low:find("infect", 1, true) or low:find("hacker", 1, true) then
            if child:IsA("BoolValue") then
                if child.Value then return true, child.Name .. "=true" end
            elseif child:IsA("ValueBase") then
                return true, child.Name .. "=" .. tostring(child.Value)
            else
                return true, child.ClassName .. ":" .. child.Name
            end
        end
    end

    return false, "Ninguno"
end

local function hookZombieModel(model)
    if not model or not model:IsA("Model") then return end
    if Recorder.TrackedZombies[model] then return end
    if model == lp.Character or Players:GetPlayerFromCharacter(model) then return end

    local hum = model:FindFirstChildOfClass("Humanoid")
    if not hum then return end

    local infNow, reasonNow = checkZombieInfected(model)
    Recorder.TrackedZombies[model] = {
        infected = infNow,
        reason = reasonNow
    }

    local function evaluateTransition(triggerSource)
        if not Recorder.Active or not model.Parent then return end
        local data = Recorder.TrackedZombies[model]
        if not data then return end

        local h = model:FindFirstChildOfClass("Humanoid")
        if not h or h.Health <= 0 or model:GetAttribute("Dead") == true then
            data.infected = false
            return
        end

        local nowInf, newReason = checkZombieInfected(model)
        if nowInf ~= data.infected then
            local myRoot = lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
            local zRoot = model:FindFirstChild("HumanoidRootPart")
            local myPos = myRoot and myRoot.Position
            local zPos = zRoot and zRoot.Position

            local dist3D, distXZ, diffY = -1, -1, -1
            if myPos and zPos then
                dist3D = (myPos - zPos).Magnitude
                distXZ = Vector3.new(myPos.X - zPos.X, 0, myPos.Z - zPos.Z).Magnitude
                diffY = myPos.Y - zPos.Y
            end

            if nowInf then
                addLog("VIRUS_ON", string.format(
                    "Zombi='%s' INFECTADO (%s) | Dist3D=%.1f (XZ=%.1f, dY=%.1f) | TuPos=%s",
                    model.Name, newReason, dist3D, distXZ, diffY, myPos and fmtVec(myPos) or "N/A"
                ))
            else
                Recorder.VirusLostCount = Recorder.VirusLostCount + 1
                addLog("VIRUS_LOST", string.format(
                    "Zombi='%s' PERDIÓ INFECCIÓN (antes: %s | trigger: %s) | Dist3D=%.1f (XZ=%.1f, dY=%.1f) | TuPos=%s | ZPos=%s",
                    model.Name, data.reason, triggerSource, dist3D, distXZ, diffY,
                    myPos and fmtVec(myPos) or "N/A",
                    zPos and fmtVec(zPos) or "N/A"
                ))
            end

            data.infected = nowInf
            data.reason = newReason
        end
    end

    model.AttributeChanged:Connect(function(attrName)
        evaluateTransition("Attr:" .. attrName)
    end)

    model.ChildAdded:Connect(function(ch)
        task.defer(function()
            evaluateTransition("ChildAdd:" .. ch.Name)
        end)
    end)

    model.ChildRemoved:Connect(function(ch)
        evaluateTransition("ChildRem:" .. ch.Name)
    end)
end

-- ==============================================================================
-- 2. RASTREO DE TU MOVIMIENTO + CONTEO DE INFECTADOS EN TIEMPO REAL (CADA 0.35S)
-- ==============================================================================

task.spawn(function()
    local lastPos = nil
    local lastTime = tick()

    while true do
        task.wait(0.35)
        if not Recorder.Active then
            lastPos = nil
            continue
        end

        local myRoot = lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
        if not myRoot then continue end

        local now = tick()
        local myPos = myRoot.Position
        local estSpeed = 0
        if lastPos and (now - lastTime) > 0.05 then
            estSpeed = (myPos - lastPos).Magnitude / (now - lastTime)
        end
        lastPos = myPos
        lastTime = now

        local infectedCount = 0
        local maxInfDist = 0
        local minInfDist = math.huge

        for model, data in pairs(Recorder.TrackedZombies) do
            if not model or not model.Parent then
                Recorder.TrackedZombies[model] = nil
            else
                local h = model:FindFirstChildOfClass("Humanoid")
                local zRoot = model:FindFirstChild("HumanoidRootPart")
                if h and h.Health > 0 and model:GetAttribute("Dead") ~= true and zRoot then
                    local isInf, reason = checkZombieInfected(model)
                    data.infected = isInf
                    data.reason = reason
                    if isInf then
                        infectedCount = infectedCount + 1
                        local d = (myPos - zRoot.Position).Magnitude
                        if d > maxInfDist then maxInfDist = d end
                        if d < minInfDist then minInfDist = d end
                    end
                end
            end
        end

        if minInfDist == math.huge then minInfDist = 0 end

        addLog("MOVE_SAMPLE", string.format(
            "TuPos=%s | Vel=%.1f st/s | InfectadosVivos=%d | DistInf(Min=%.1f, Max=%.1f)",
            fmtVec(myPos), estSpeed, infectedCount, minInfDist, maxInfDist
        ))
    end
end)

-- ==============================================================================
-- 3. RASTREADOR DE MISILES / PROYECTILES
-- ==============================================================================

local function registerFlyingObject(obj)
    if not Recorder.Active or not obj or not obj.Parent then return end
    local mapFolder = workspace:FindFirstChild("Map")
    if mapFolder and obj:IsDescendantOf(mapFolder) then return end
    local charsFolder = workspace:FindFirstChild("Characters")
    if charsFolder and obj:IsDescendantOf(charsFolder) then return end
    if lp.Character and obj:IsDescendantOf(lp.Character) then return end

    local part = obj:IsA("BasePart") and obj or (obj:IsA("Model") and (obj.PrimaryPart or obj:FindFirstChildWhichIsA("BasePart")))
    if not part or Recorder.TrackedProjectiles[part] then return end

    task.defer(function()
        if not Recorder.Active or not part or not part.Parent or Recorder.TrackedProjectiles[part] then return end
        local lowName = obj.Name:lower()
        local isHazard = lowName:find("missile") or lowName:find("spit") or lowName:find("acid") or lowName:find("boulder")
        if isHazard then
            Recorder.ProjCount = Recorder.ProjCount + 1
            local id = Recorder.ProjCount
            Recorder.TrackedProjectiles[part] = true
            local myRoot = lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
            local dMe = myRoot and (part.Position - myRoot.Position).Magnitude or -1
            addLog("PROJ_SPAWN", string.format(
                "#%d '%s' | Pos=%s | DistATi=%.1f | TuPos=%s",
                id, obj.Name, fmtVec(part.Position), dMe, myRoot and fmtVec(myRoot.Position) or "N/A"
            ))
        end
    end)
end

-- ==============================================================================
-- 4. CONTROL PLAY / STOP / COPIAR E INTERFAZ FLOTANTE
-- ==============================================================================

local Conns = {}

local function disconnectAll()
    for _, c in ipairs(Conns) do
        if c then c:Disconnect() end
    end
    table.clear(Conns)
end

local function startRecording()
    disconnectAll()
    Recorder.Logs = {}
    Recorder.BossCount = 0
    Recorder.ProjCount = 0
    Recorder.VirusLostCount = 0
    Recorder.InspectedModels = {}
    Recorder.TrackedProjectiles = {}
    Recorder.TrackedZombies = {}
    Recorder.StartTime = tick()
    Recorder.Active = true

    local char = lp.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    addLog("START", string.format(
        "Grabación de movimiento + virus iniciada | TuPos=%s | TuAttrs=%s",
        root and fmtVec(root.Position) or "N/A",
        char and getAttributesString(char) or "{}"
    ))

    local charsFolder = workspace:FindFirstChild("Characters") or workspace
    for _, ch in ipairs(charsFolder:GetChildren()) do
        hookZombieModel(ch)
    end

    table.insert(Conns, charsFolder.ChildAdded:Connect(function(ch)
        task.wait(0.1)
        hookZombieModel(ch)
    end))

    table.insert(Conns, workspace.DescendantAdded:Connect(registerFlyingObject))
end

local function stopRecording()
    if Recorder.Active then
        addLog("STOP", string.format(
            "Fin de captura | Duración=%.2fs | VecesVirusPerdido=%d | Proyectiles=%d",
            tick() - Recorder.StartTime, Recorder.VirusLostCount, Recorder.ProjCount
        ))
        Recorder.Active = false
    end
    disconnectAll()
end

local function buildReportText()
    local out = {
        "==================================================================",
        "REPORTE FORENSE DE MOVIMIENTO & RADIO DE INFECCIÓN DE VIRUS",
        string.format("Eventos: %d | VirusPerdidos: %d | Proyectiles: %d", #Recorder.Logs, Recorder.VirusLostCount, Recorder.ProjCount),
        "=================================================================="
    }
    for _, line in ipairs(Recorder.Logs) do
        table.insert(out, line)
    end
    return table.concat(out, "\n")
end

local function copyTextSafe(txt)
    if setclipboard then
        setclipboard(txt)
        return true
    elseif toclipboard then
        toclipboard(txt)
        return true
    elseif Clipboard and Clipboard.set then
        Clipboard.set(txt)
        return true
    end
    return false
end

local GuiParent = gethui and gethui() or (CoreGui:FindFirstChild("RobloxGui") or lp:WaitForChild("PlayerGui"))
local existing = GuiParent:FindFirstChild("BossProjectileScannerGui")
if existing then existing:Destroy() end

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "BossProjectileScannerGui"
ScreenGui.ResetOnSpawn = false
ScreenGui.Parent = GuiParent

local FloatBtn = Instance.new("TextButton")
FloatBtn.Size = UDim2.new(0, 54, 0, 54)
FloatBtn.Position = UDim2.new(0.04, 0, 0.22, 0)
FloatBtn.BackgroundColor3 = Color3.fromRGB(145, 55, 185)
FloatBtn.Text = "🦠\nSCAN"
FloatBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
FloatBtn.TextSize = 10
FloatBtn.Font = Enum.Font.GothamBold
FloatBtn.Active = true
FloatBtn.Draggable = true
FloatBtn.Parent = ScreenGui
Instance.new("UICorner", FloatBtn).CornerRadius = UDim.new(1, 0)

local MainFrame = Instance.new("Frame")
MainFrame.Size = UDim2.new(0, 490, 0, 225)
MainFrame.Position = UDim2.new(0.5, -245, 0.12, 0)
MainFrame.BackgroundColor3 = Color3.fromRGB(15, 18, 25)
MainFrame.Active = true
MainFrame.Draggable = true
MainFrame.Visible = true
MainFrame.Parent = ScreenGui
Instance.new("UICorner", MainFrame).CornerRadius = UDim.new(0, 10)

local TitleBar = Instance.new("TextLabel")
TitleBar.Size = UDim2.new(1, 0, 0, 32)
TitleBar.BackgroundColor3 = Color3.fromRGB(26, 31, 44)
TitleBar.Text = "  🦠 ANALIZADOR DE MOVIMIENTO + RADIO DE VIRUS EN ZOMBIS"
TitleBar.TextColor3 = Color3.fromRGB(190, 120, 255)
TitleBar.TextSize = 10
TitleBar.Font = Enum.Font.GothamBold
TitleBar.TextXAlignment = Enum.TextXAlignment.Left
TitleBar.Parent = MainFrame
Instance.new("UICorner", TitleBar).CornerRadius = UDim.new(0, 10)

UICounterLabel = Instance.new("TextLabel")
UICounterLabel.Size = UDim2.new(1, -20, 0, 22)
UICounterLabel.Position = UDim2.new(0, 10, 0, 38)
UICounterLabel.BackgroundTransparency = 1
UICounterLabel.Text = "Eventos: 0 | VirusPerdidos: 0 | Proy: 0"
UICounterLabel.TextColor3 = Color3.fromRGB(210, 220, 235)
UICounterLabel.TextSize = 10
UICounterLabel.Font = Enum.Font.Code
UICounterLabel.TextXAlignment = Enum.TextXAlignment.Left
UICounterLabel.Parent = MainFrame

local PlayBtn = Instance.new("TextButton")
PlayBtn.Size = UDim2.new(0.32, -8, 0, 38)
PlayBtn.Position = UDim2.new(0, 10, 0, 66)
PlayBtn.BackgroundColor3 = Color3.fromRGB(30, 155, 80)
PlayBtn.Text = "▶️ PLAY"
PlayBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
PlayBtn.TextSize = 11
PlayBtn.Font = Enum.Font.GothamBold
PlayBtn.Parent = MainFrame
Instance.new("UICorner", PlayBtn).CornerRadius = UDim.new(0, 6)

local StopBtn = Instance.new("TextButton")
StopBtn.Size = UDim2.new(0.32, -8, 0, 38)
StopBtn.Position = UDim2.new(0.32, 6, 0, 66)
StopBtn.BackgroundColor3 = Color3.fromRGB(185, 45, 55)
StopBtn.Text = "⏹️ STOP"
StopBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
StopBtn.TextSize = 11
StopBtn.Font = Enum.Font.GothamBold
StopBtn.Parent = MainFrame
Instance.new("UICorner", StopBtn).CornerRadius = UDim.new(0, 6)

local CopyBtn = Instance.new("TextButton")
CopyBtn.Size = UDim2.new(0.36, -12, 0, 38)
CopyBtn.Position = UDim2.new(0.64, 4, 0, 66)
CopyBtn.BackgroundColor3 = Color3.fromRGB(0, 125, 200)
CopyBtn.Text = "📋 COPIAR DATOS"
CopyBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
CopyBtn.TextSize = 10
CopyBtn.Font = Enum.Font.GothamBold
CopyBtn.Parent = MainFrame
Instance.new("UICorner", CopyBtn).CornerRadius = UDim.new(0, 6)

local LiveBox = Instance.new("Frame")
LiveBox.Size = UDim2.new(1, -20, 0, 102)
LiveBox.Position = UDim2.new(0, 10, 0, 112)
LiveBox.BackgroundColor3 = Color3.fromRGB(10, 12, 18)
LiveBox.Parent = MainFrame
Instance.new("UICorner", LiveBox).CornerRadius = UDim.new(0, 6)

UIStatusLabel = Instance.new("TextLabel")
UIStatusLabel.Size = UDim2.new(1, -12, 1, -8)
UIStatusLabel.Position = UDim2.new(0, 6, 0, 4)
UIStatusLabel.BackgroundTransparency = 1
UIStatusLabel.Text = "Pulsa PLAY, activa tu salto/esquiva y observa en qué coordenada o distancia se pierde el virus..."
UIStatusLabel.TextColor3 = Color3.fromRGB(0, 255, 175)
UIStatusLabel.TextSize = 9
UIStatusLabel.Font = Enum.Font.Code
UIStatusLabel.TextWrapped = true
UIStatusLabel.TextXAlignment = Enum.TextXAlignment.Left
UIStatusLabel.TextYAlignment = Enum.TextYAlignment.Top
UIStatusLabel.Parent = LiveBox

PlayBtn.MouseButton1Click:Connect(function()
    startRecording()
    PlayBtn.Text = "🔴 GRABANDO..."
end)

StopBtn.MouseButton1Click:Connect(function()
    stopRecording()
    PlayBtn.Text = "▶️ PLAY"
end)

CopyBtn.MouseButton1Click:Connect(function()
    if Recorder.Active then
        stopRecording()
        PlayBtn.Text = "▶️ PLAY"
    end
    local report = buildReportText()
    local ok = copyTextSafe(report)
    if ok then
        CopyBtn.Text = "✅ ¡COPIADO!"
        UIStatusLabel.Text = string.format("✅ %d líneas copiadas. Pégalas aquí para ver la distancia exacta.", #Recorder.Logs)
    else
        print(report)
        CopyBtn.Text = "⚠️ VER F9"
    end
    task.wait(1.5)
    CopyBtn.Text = "📋 COPIAR DATOS"
end)

FloatBtn.MouseButton1Click:Connect(function()
    MainFrame.Visible = not MainFrame.Visible
end)
