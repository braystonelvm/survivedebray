-- ==============================================================================
-- REGISTRADOR FORENSE DE MARTILLO & REPARACIONES (VELOCIDAD / OBJETIVO / ATTRS)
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
    SwingCount = 0,
    RepairEventCount = 0,
    LastSwingTime = 0,
    CurrentToolName = "Ninguno",
    TrackedTools = {},
    HookedTargets = {}
}

local UIStatusLabel = nil
local UICounterLabel = nil

local function fmtVec(v)
    return string.format("(%.1f, %.1f, %.1f)", v.X, v.Y, v.Z)
end

local function getAttributesString(inst)
    local attrs = inst:GetAttributes()
    local out = {}
    for k, v in pairs(attrs) do
        table.insert(out, tostring(k) .. "=" .. tostring(v))
    end
    return (#out > 0) and ("{" .. table.concat(out, ", ") .. "}") or "{}"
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
            "Eventos: %d | Golpes: %d | Reparaciones: %d | Herramienta: %s",
            #Recorder.Logs, Recorder.SwingCount, Recorder.RepairEventCount, Recorder.CurrentToolName
        )
    end
end

-- ==============================================================================
-- 1. INSPECCIÓN DEL MARTILLO / HERRAMIENTA EQUIPADA Y SU VELOCIDAD DE GOLPE
-- ==============================================================================

local function inspectAndHookTool(tool, Conns)
    if not tool or not tool:IsA("Tool") then return end
    Recorder.CurrentToolName = tool.Name

    if Recorder.TrackedTools[tool] then return end
    Recorder.TrackedTools[tool] = true

    local remotes = {}
    local values = {}
    local anims = {}

    for _, desc in ipairs(tool:GetDescendants()) do
        if desc:IsA("RemoteEvent") or desc:IsA("RemoteFunction") or desc:IsA("BindableEvent") then
            table.insert(remotes, desc.ClassName .. ":" .. desc.Name)
        elseif desc:IsA("ValueBase") then
            pcall(function()
                table.insert(values, desc.Name .. "=" .. tostring(desc.Value))
            end)
        elseif desc:IsA("Animation") then
            table.insert(anims, desc.Name .. "(" .. tostring(desc.AnimationId) .. ")")
        end
    end

    addLog("TOOL_EQUIP", string.format(
        "Nombre='%s' | Attrs=%s | Values=[%s] | Remotes=[%s] | Anims=[%s]",
        tool.Name,
        getAttributesString(tool),
        (#values > 0 and table.concat(values, ", ") or "Ninguno"),
        (#remotes > 0 and table.concat(remotes, ", ") or "Ninguno"),
        (#anims > 0 and table.concat(anims, ", ") or "Ninguna")
    ))

    -- Detectar cada golpe / activación del martillo y calcular velocidad (intervalo y golpes/seg)
    table.insert(Conns, tool.Activated:Connect(function()
        if not Recorder.Active then return end
        local now = tick()
        local dt = (Recorder.LastSwingTime > 0) and (now - Recorder.LastSwingTime) or 0
        local rate = (dt > 0.01) and (1 / dt) or 0
        Recorder.LastSwingTime = now
        Recorder.SwingCount = Recorder.SwingCount + 1

        local root = lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
        local posStr = root and fmtVec(root.Position) or "N/A"
        local target = lp:GetMouse().Target
        local targetInfo = target and string.format("%s (Dist=%.1f)", target:GetFullName(), root and (target.Position - root.Position).Magnitude or -1) or "Aire"

        addLog("HAMMER_USE", string.format(
            "#%d '%s' | dt=%.2fs (%.2f/s) | TuPos=%s | ApuntandoA=[%s]",
            Recorder.SwingCount, tool.Name, dt, rate, posStr, targetInfo
        ))
    end))

    -- Vigilar cambios de atributos del martillo (ej. Cooldown, Durability, Energy)
    table.insert(Conns, tool.AttributeChanged:Connect(function(attrName)
        if not Recorder.Active then return end
        addLog("TOOL_ATTR", string.format("'%s' -> %s = %s", tool.Name, attrName, tostring(tool:GetAttribute(attrName))))
    end))
end

-- ==============================================================================
-- 2. RASTREO DE OBJETOS QUE ESTÁS REPARANDO (MOUSE TARGET + CAMBIOS DE VIDA/PROGRESO)
-- ==============================================================================

local function isRepairKeyword(str)
    local low = str:lower()
    return low:find("health", 1, true)
        or low:find("hp", 1, true)
        or low:find("durab", 1, true)
        or low:find("repair", 1, true)
        or low:find("progress", 1, true)
        or low:find("build", 1, true)
        or low:find("broken", 1, true)
        or low:find("state", 1, true)
        or low:find("level", 1, true)
        or low:find("stage", 1, true)
end

local function hookRepairTarget(inst, Conns)
    if not inst or Recorder.HookedTargets[inst] then return end
    if lp.Character and inst:IsDescendantOf(lp.Character) then return end
    Recorder.HookedTargets[inst] = true

    local lastValues = {}

    local function checkNumericDelta(label, newVal)
        if type(newVal) == "number" then
            local prev = lastValues[label]
            lastValues[label] = newVal
            if prev and math.abs(newVal - prev) > 0.001 then
                local delta = newVal - prev
                Recorder.RepairEventCount = Recorder.RepairEventCount + 1
                local root = lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
                local tPos = inst:IsA("BasePart") and inst.Position or (inst:IsA("Model") and inst:GetPivot().Position)
                local dist = (root and tPos) and (tPos - root.Position).Magnitude or -1
                addLog("REPAIR_DELTA", string.format(
                    "Obj='%s' | %s: %.2f -> %.2f (Δ%+.2f) | Dist=%.1f",
                    inst.Name, label, prev, newVal, delta, dist
                ))
            end
        else
            addLog("TARGET_ATTR", string.format("Obj='%s' | %s = %s", inst.Name, label, tostring(newVal)))
        end
    end

    for k, v in pairs(inst:GetAttributes()) do
        if type(v) == "number" then lastValues[k] = v end
    end

    table.insert(Conns, inst.AttributeChanged:Connect(function(attrName)
        if not Recorder.Active then return end
        if isRepairKeyword(attrName) or true then
            checkNumericDelta(attrName, inst:GetAttribute(attrName))
        end
    end))

    for _, child in ipairs(inst:GetChildren()) do
        if child:IsA("ValueBase") and isRepairKeyword(child.Name) then
            local ok, initVal = pcall(function() return child.Value end)
            if ok and type(initVal) == "number" then
                lastValues[child.Name] = initVal
            end
            table.insert(Conns, child.Changed:Connect(function(newVal)
                if not Recorder.Active then return end
                checkNumericDelta(child.Name, newVal)
            end))
        end
    end
end

-- ==============================================================================
-- 3. CONEXIÓN DE EVENTOS Y CONTROL PLAY / STOP / COPIAR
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
    Recorder.SwingCount = 0
    Recorder.RepairEventCount = 0
    Recorder.LastSwingTime = 0
    Recorder.CurrentToolName = "Ninguno"
    Recorder.TrackedTools = {}
    Recorder.HookedTargets = {}
    Recorder.StartTime = tick()
    Recorder.Active = true

    local char = lp.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    addLog("START", string.format(
        "Grabación de martillo/reparaciones iniciada | TuPos=%s",
        root and fmtVec(root.Position) or "N/A"
    ))

    if char then
        local eq = char:FindFirstChildOfClass("Tool")
        if eq then inspectAndHookTool(eq, Conns) end

        table.insert(Conns, char.ChildAdded:Connect(function(ch)
            if ch:IsA("Tool") then
                inspectAndHookTool(ch, Conns)
            end
        end))

        table.insert(Conns, char.ChildRemoved:Connect(function(ch)
            if ch:IsA("Tool") and Recorder.CurrentToolName == ch.Name then
                Recorder.CurrentToolName = "Ninguno"
                addLog("TOOL_UNEQUIP", string.format("Desequipaste '%s'", ch.Name))
            end
        end))
    end

    -- Escuchar lo que apunta el mouse cada 0.25s para enganchar automáticamente lo que reparas
    task.spawn(function()
        while Recorder.Active do
            task.wait(0.25)
            local mTarget = lp:GetMouse().Target
            if mTarget then
                hookRepairTarget(mTarget, Conns)
                if mTarget.Parent and mTarget.Parent:IsA("Model") and mTarget.Parent ~= workspace then
                    hookRepairTarget(mTarget.Parent, Conns)
                end
            end
        end
    end)
end

local function stopRecording()
    if Recorder.Active then
        local dur = tick() - Recorder.StartTime
        addLog("STOP", string.format(
            "Fin de captura | Duración=%.2fs | Golpes=%d | CambiosReparación=%d | Herramienta=%s",
            dur, Recorder.SwingCount, Recorder.RepairEventCount, Recorder.CurrentToolName
        ))
        Recorder.Active = false
    end
    disconnectAll()
end

local function buildReportText()
    local out = {
        "==================================================================",
        "REPORTE FORENSE DE MARTILLO & REPARACIONES",
        string.format("Eventos: %d | Golpes: %d | Reparaciones: %d | Herramienta: %s",
            #Recorder.Logs, Recorder.SwingCount, Recorder.RepairEventCount, Recorder.CurrentToolName),
        "=================================================================="
    }
    if #Recorder.Logs == 0 then
        table.insert(out, "(No hay eventos registrados todavía)")
    else
        for _, line in ipairs(Recorder.Logs) do
            table.insert(out, line)
        end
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

-- ==============================================================================
-- 4. INTERFAZ GRÁFICA FLOTANTE NATIVA (PLAY / STOP / COPIAR DATOS)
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
FloatBtn.Text = "🔨\nSCAN"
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
TitleBar.Text = "  🔨 ANALIZADOR DE MARTILLO & REPARACIONES"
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
UICounterLabel.Text = "Eventos: 0 | Golpes: 0 | Reparaciones: 0 | Herramienta: Ninguno"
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
UIStatusLabel.Text = "Pulsa PLAY, equipa tu martillo y repara algo..."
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
    local ok = copyTextSafe(report)
    if ok then
        CopyBtn.Text = "✅ ¡COPIADO!"
        UIStatusLabel.Text = string.format("✅ %d líneas copiadas al portapapeles. Pégalas aquí.", #Recorder.Logs)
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
