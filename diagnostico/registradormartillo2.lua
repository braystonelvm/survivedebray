-- ==============================================================================
-- REGISTRADOR FORENSE V2: REPAIR HAMMER (REPARACIÓN REAL + REMOTES + OBJETIVO)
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
    AnimCount = 0,
    RemoteCount = 0,
    DeltaCount = 0,
    HookedModels = {}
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

    if UIStatusLabel then UIStatusLabel.Text = line end
    if UICounterLabel then
        UICounterLabel.Text = string.format(
            "Eventos: %d | RepairAnim: %d | Remotes: %d | Cambios: %d",
            #Recorder.Logs, Recorder.AnimCount, Recorder.RemoteCount, Recorder.DeltaCount
        )
    end
end

-- ==============================================================================
-- 1. INTERCEPTAR REMOTE "Repair" SI EL EJECUTOR LO PERMITE (0% LAG)
-- ==============================================================================
if not _G.RepairHookInstalled and hookmetamethod and getnamecallmethod then
    _G.RepairHookInstalled = true
    local oldNamecall
    oldNamecall = hookmetamethod(game, "__namecall", function(self, ...)
        local method = getnamecallmethod()
        if Recorder.Active and method == "FireServer" and typeof(self) == "Instance" then
            if self.Name == "Repair" or self.Name == "Deconstruct" then
                local args = {...}
                local formattedArgs = {}
                for i, a in ipairs(args) do
                    if typeof(a) == "Instance" then
                        table.insert(formattedArgs, string.format("%s (%s)", a.Name, a:GetFullName()))
                    else
                        table.insert(formattedArgs, tostring(a))
                    end
                end
                Recorder.RemoteCount = Recorder.RemoteCount + 1
                task.spawn(function()
                    addLog("REMOTE_" .. self.Name:upper(), string.format(
                        "Args=[%s]",
                        (#formattedArgs > 0 and table.concat(formattedArgs, " | ") or "Vacío")
                    ))
                end)
            end
        end
        return oldNamecall(self, ...)
    end)
end

-- ==============================================================================
-- 2. VIGILAR ESTRUCTURAS CERCANAS (RADIO 20 STUDS)
-- ==============================================================================
local function hookNearbyStructure(inst, Conns)
    if not inst or Recorder.HookedModels[inst] then return end
    if lp.Character and inst:IsDescendantOf(lp.Character) then return end
    Recorder.HookedModels[inst] = true

    local lastVals = {}
    for k, v in pairs(inst:GetAttributes()) do
        if type(v) == "number" then lastVals[k] = v end
    end

    table.insert(Conns, inst.AttributeChanged:Connect(function(attrName)
        if not Recorder.Active then return end
        local newVal = inst:GetAttribute(attrName)
        if type(newVal) == "number" then
            local prev = lastVals[attrName]
            lastVals[attrName] = newVal
            if prev and math.abs(newVal - prev) > 0.001 then
                Recorder.DeltaCount = Recorder.DeltaCount + 1
                local root = lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
                local tPos = inst:IsA("BasePart") and inst.Position or (inst:IsA("Model") and inst:GetPivot().Position)
                local dist = (root and tPos) and (tPos - root.Position).Magnitude or -1
                addLog("REPAIR_DELTA", string.format(
                    "Obj='%s' (%s) | %s: %.2f -> %.2f (Δ%+.2f) | Dist=%.1f",
                    inst.Name, inst:GetFullName(), attrName, prev, newVal, (newVal - prev), dist
                ))
            end
        else
            addLog("OBJ_ATTR", string.format("Obj='%s' | %s = %s", inst.Name, attrName, tostring(newVal)))
        end
    end))
end

-- ==============================================================================
-- 3. CONTROL PLAY / STOP / COPIAR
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
    Recorder.AnimCount = 0
    Recorder.RemoteCount = 0
    Recorder.DeltaCount = 0
    Recorder.HookedModels = {}
    Recorder.StartTime = tick()
    Recorder.Active = true

    local char = lp.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    addLog("START", string.format("V2 iniciada | TuPos=%s", root and fmtVec(root.Position) or "N/A"))

    -- Detectar exactamente cuándo se reproduce RepairAnim / DeconstructAnim
    local animator = hum and hum:FindFirstChildOfClass("Animator")
    if animator then
        local lastAnimTime = 0
        table.insert(Conns, animator.AnimationPlayed:Connect(function(track)
            if not Recorder.Active or not track or not track.Animation then return end
            local id = tostring(track.Animation.AnimationId)
            if id:find("137105812404850", 1, true) or id:find("83235392843076", 1, true) then
                local now = tick()
                local dt = (lastAnimTime > 0) and (now - lastAnimTime) or 0
                lastAnimTime = now
                Recorder.AnimCount = Recorder.AnimCount + 1
                local kind = id:find("137105812404850", 1, true) and "REPAIR_ANIM" or "DECONSTRUCT_ANIM"
                local r = lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
                addLog(kind, string.format(
                    "#%d | dt=%.2fs | Speed=%.2f | TuPos=%s",
                    Recorder.AnimCount, dt, track.Speed, r and fmtVec(r.Position) or "N/A"
                ))
            end
        end))
    end

    -- Escaneo ligero cada 0.5s de las piezas a <= 20 studs de ti
    task.spawn(function()
        local overlap = OverlapParams.new()
        overlap.FilterType = Enum.RaycastFilterType.Exclude
        while Recorder.Active do
            task.wait(0.5)
            local r = lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
            if r then
                overlap.FilterDescendantsInstances = {lp.Character}
                local parts = workspace:GetPartBoundsInRadius(r.Position, 20, overlap)
                for _, p in ipairs(parts) do
                    hookNearbyStructure(p, Conns)
                    if p.Parent and p.Parent:IsA("Model") and p.Parent ~= workspace then
                        hookNearbyStructure(p.Parent, Conns)
                    end
                end
            end
        end
    end)
end

local function stopRecording()
    if Recorder.Active then
        addLog("STOP", string.format(
            "Fin | Dur=%.2fs | RepairAnim=%d | Remotes=%d | Cambios=%d",
            tick() - Recorder.StartTime, Recorder.AnimCount, Recorder.RemoteCount, Recorder.DeltaCount
        ))
        Recorder.Active = false
    end
    disconnectAll()
end

local function buildReportText()
    local out = {
        "==================================================================",
        "REPORTE FORENSE V2: REPAIR HAMMER",
        string.format("Eventos: %d | RepairAnim: %d | Remotes: %d | Cambios: %d",
            #Recorder.Logs, Recorder.AnimCount, Recorder.RemoteCount, Recorder.DeltaCount),
        "=================================================================="
    }
    for _, line in ipairs(Recorder.Logs) do
        table.insert(out, line)
    end
    return table.concat(out, "\n")
end

local function copyTextSafe(txt)
    if setclipboard then setclipboard(txt) return true
    elseif toclipboard then toclipboard(txt) return true
    elseif Clipboard and Clipboard.set then Clipboard.set(txt) return true
    end
    return false
end

-- ==============================================================================
-- 4. INTERFAZ FLOTANTE
-- ==============================================================================
local GuiParent = gethui and gethui() or (CoreGui:FindFirstChild("RobloxGui") or lp:WaitForChild("PlayerGui"))
local existing = GuiParent:FindFirstChild("HammerRepairScannerGui")
if existing then existing:Destroy() end

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "HammerRepairScannerGui"
ScreenGui.ResetOnSpawn = false
ScreenGui.Parent = GuiParent

local FloatBtn = Instance.new("TextButton")
FloatBtn.Size = UDim2.new(0, 54, 0, 54)
FloatBtn.Position = UDim2.new(0.04, 0, 0.22, 0)
FloatBtn.BackgroundColor3 = Color3.fromRGB(200, 125, 30)
FloatBtn.Text = "🔨\nV2"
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
TitleBar.Text = "  🔨 ANALIZADOR V2: REPAIR HAMMER (REPARACIÓN REAL + REMOTES)"
TitleBar.TextColor3 = Color3.fromRGB(255, 195, 70)
TitleBar.TextSize = 10
TitleBar.Font = Enum.Font.GothamBold
TitleBar.TextXAlignment = Enum.TextXAlignment.Left
TitleBar.Parent = MainFrame
Instance.new("UICorner", TitleBar).CornerRadius = UDim.new(0, 10)

UICounterLabel = Instance.new("TextLabel")
UICounterLabel.Size = UDim2.new(1, -20, 0, 22)
UICounterLabel.Position = UDim2.new(0, 10, 0, 38)
UICounterLabel.BackgroundTransparency = 1
UICounterLabel.Text = "Eventos: 0 | RepairAnim: 0 | Remotes: 0 | Cambios: 0"
UICounterLabel.TextColor3 = Color3.fromRGB(210, 220, 235)
UICounterLabel.TextSize = 9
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
UIStatusLabel.Text = "Pulsa PLAY, equipa Repair Hammer y repara una estructura..."
UIStatusLabel.TextColor3 = Color3.fromRGB(255, 215, 110)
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
    if copyTextSafe(report) then
        CopyBtn.Text = "✅ ¡COPIADO!"
        UIStatusLabel.Text = string.format("✅ %d líneas copiadas. Pégalas aquí.", #Recorder.Logs)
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
