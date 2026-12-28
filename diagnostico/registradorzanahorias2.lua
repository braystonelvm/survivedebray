-- ==============================================================================
-- REGISTRADOR FORENSE DE ZANAHORIAS / DRAG (PLAY / PAUSA / STOP / COPIAR)
-- ==============================================================================

local Players = game:GetService("Players")
local CoreGui = game:GetService("CoreGui")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local lp = Players.LocalPlayer

getgenv().CarrotLoggerGen = (getgenv().CarrotLoggerGen or 0) + 1
local MY_GEN = getgenv().CarrotLoggerGen
local function isAlive()
    return getgenv().CarrotLoggerGen == MY_GEN
end

local Recorder = {
    Active = false,
    Paused = false,
    StartTime = 0,
    Logs = {},
    HookedItems = {},
    EventCount = 0,
    LastDragSample = 0
}

local UIStatusLabel = nil
local UICounterLabel = nil

local function fmtVec(v)
    return string.format("(%.1f, %.1f, %.1f)", v.X, v.Y, v.Z)
end

local function getAttrsStr(inst)
    local attrs = inst:GetAttributes()
    local out = {}
    for k, v in pairs(attrs) do
        table.insert(out, tostring(k) .. "=" .. tostring(v))
    end
    return (#out > 0) and ("{" .. table.concat(out, ", ") .. "}") or "{}"
end

local function getChildrenSummary(inst)
    local out = {}
    for _, ch in ipairs(inst:GetDescendants()) do
        if ch:IsA("DragDetector") or ch:IsA("ProximityPrompt") or ch:IsA("ClickDetector")
            or ch:IsA("RemoteEvent") or ch:IsA("RemoteFunction") or ch:IsA("ValueBase") then
            table.insert(out, ch.ClassName .. ":" .. ch.Name)
        end
    end
    return (#out > 0) and ("[" .. table.concat(out, ", ") .. "]") or "[]"
end

local function updateCounter()
    if UICounterLabel then
        local estado = Recorder.Active and (Recorder.Paused and "PAUSADO" or "GRABANDO") or "DETENIDO"
        UICounterLabel.Text = string.format(
            "Estado: %s | Eventos: %d | Zanahorias vigiladas: %d",
            estado, #Recorder.Logs, Recorder.EventCount
        )
    end
end

local function addLog(tag, msg)
    if not Recorder.Active or Recorder.Paused then return end
    local elapsed = tick() - Recorder.StartTime
    local line = string.format("[t+%06.2fs] [%s] %s", elapsed, tag, msg)
    table.insert(Recorder.Logs, line)

    if UIStatusLabel then UIStatusLabel.Text = line end
    updateCounter()
end

-- ==============================================================================
-- 1. INTERCEPTAR REMOTES RELACIONADOS SI EL EJECUTOR LO PERMITE
-- ==============================================================================
if not _G.CarrotRemoteHooked and hookmetamethod and getnamecallmethod then
    _G.CarrotRemoteHooked = true
    local oldNamecall
    oldNamecall = hookmetamethod(game, "__namecall", function(self, ...)
        local method = getnamecallmethod()
        if Recorder.Active and not Recorder.Paused and method == "FireServer" and typeof(self) == "Instance" then
            local n = self.Name:lower()
            if n:find("drag") or n:find("pick") or n:find("drop") or n:find("grab") or n:find("carry") or n:find("item") or n:find("carrot") then
                local args = {...}
                local fmtArgs = {}
                for _, a in ipairs(args) do
                    if typeof(a) == "Instance" then
                        table.insert(fmtArgs, a.Name .. " (" .. a:GetFullName() .. ")")
                    else
                        table.insert(fmtArgs, tostring(a))
                    end
                end
                task.spawn(function()
                    addLog("REMOTE_" .. self.Name, "Args=[" .. table.concat(fmtArgs, " | ") .. "]")
                end)
            end
        end
        return oldNamecall(self, ...)
    end)
end

-- ==============================================================================
-- 2. ENGANCHAR ZANAHORIAS / OBJETOS DE COMIDA CERCANOS
-- ==============================================================================
local Conns = {}

local function disconnectAll()
    for _, c in ipairs(Conns) do
        if c then c:Disconnect() end
    end
    table.clear(Conns)
end

local function isTargetFood(item)
    if not item or not item.Parent then return false end
    local n = item.Name:lower()
    local itemType = tostring(item:GetAttribute("ItemType") or ""):lower()
    return n:find("carrot", 1, true) or itemType == "food"
end

local function hookCarrot(item)
    if not item or Recorder.HookedItems[item] then return end
    Recorder.HookedItems[item] = true
    Recorder.EventCount = Recorder.EventCount + 1

    local mainPart = item:IsA("BasePart") and item or (item.PrimaryPart or item:FindFirstChildWhichIsA("BasePart"))
    addLog("HOOK", string.format(
        "Nombre='%s' | Ruta=%s | Attrs=%s | Hijos=%s",
        item.Name, item:GetFullName(), getAttrsStr(item), getChildrenSummary(item)
    ))

    -- Cambios de atributos
    table.insert(Conns, item.AttributeChanged:Connect(function(attr)
        if not Recorder.Active or Recorder.Paused then return end
        addLog("ATTR_CHG", string.format("'%s' -> %s = %s", item.Name, attr, tostring(item:GetAttribute(attr))))
    end))

    -- Detectar DragDetector, ProximityPrompt y ClickDetector
    for _, desc in ipairs(item:GetDescendants()) do
        if desc:IsA("DragDetector") then
            table.insert(Conns, desc.DragStart:Connect(function(player, ray, viewFrame, hitFrame)
                if not Recorder.Active or Recorder.Paused then return end
                local pPos = mainPart and fmtVec(mainPart.Position) or "N/A"
                addLog("DRAG_START", string.format("'%s' (%s) | Pos=%s | Player=%s", item.Name, desc.Name, pPos, tostring(player and player.Name)))
            end))

            table.insert(Conns, desc.DragContinue:Connect(function(player, ray, viewFrame)
                if not Recorder.Active or Recorder.Paused then return end
                local now = tick()
                if (now - Recorder.LastDragSample) < 0.25 then return end
                Recorder.LastDragSample = now
                local pPos = mainPart and fmtVec(mainPart.Position) or "N/A"
                local vel = mainPart and mainPart.AssemblyLinearVelocity.Magnitude or 0
                addLog("DRAG_MOVE", string.format("'%s' | Pos=%s | Vel=%.1f", item.Name, pPos, vel))
            end))

            table.insert(Conns, desc.DragEnd:Connect(function(player)
                if not Recorder.Active or Recorder.Paused then return end
                local pPos = mainPart and fmtVec(mainPart.Position) or "N/A"
                addLog("DRAG_END", string.format("'%s' (%s) | PosFinal=%s", item.Name, desc.Name, pPos))
            end))

        elseif desc:IsA("ProximityPrompt") then
            table.insert(Conns, desc.Triggered:Connect(function(player)
                if not Recorder.Active or Recorder.Paused then return end
                addLog("PROMPT", string.format("'%s' | Prompt='%s' (%s)", item.Name, desc.Name, desc.ActionText))
            end))

        elseif desc:IsA("ClickDetector") then
            table.insert(Conns, desc.MouseClick:Connect(function(player)
                if not Recorder.Active or Recorder.Paused then return end
                addLog("CLICK", string.format("'%s' | Detector='%s'", item.Name, desc.Name))
            end))
        end
    end
end

-- ==============================================================================
-- 3. CONTROLES PLAY / PAUSA / STOP / COPIAR
-- ==============================================================================
local function startRecording()
    if Recorder.Active and Recorder.Paused then
        Recorder.Paused = false
        addLog("RESUME", "Grabación reanudada")
        updateCounter()
        return
    end

    disconnectAll()
    Recorder.Logs = {}
    Recorder.HookedItems = {}
    Recorder.EventCount = 0
    Recorder.StartTime = tick()
    Recorder.Paused = false
    Recorder.Active = true

    local root = lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
    addLog("START", "Grabación iniciada | TuPos=" .. (root and fmtVec(root.Position) or "N/A"))

    -- Enganchar zanahorias ya cercanas y vigilar nuevas en DroppedItems
    local dropped = workspace:FindFirstChild("DroppedItems")
    if dropped then
        for _, item in ipairs(dropped:GetChildren()) do
            if isTargetFood(item) then
                local p = item:IsA("BasePart") and item or (item.PrimaryPart or item:FindFirstChildWhichIsA("BasePart"))
                if p and root and (p.Position - root.Position).Magnitude <= 35 then
                    hookCarrot(item)
                end
            end
        end

        table.insert(Conns, dropped.ChildAdded:Connect(function(item)
            if not Recorder.Active or Recorder.Paused then return end
            if isTargetFood(item) then
                task.wait(0.05)
                hookCarrot(item)
            end
        end))
    end

    -- Escaneo ligero cada 0.5s por si te acercas a más zanahorias
    task.spawn(function()
        while isAlive() and Recorder.Active do
            task.wait(0.5)
            if not Recorder.Paused then
                local r = lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
                local d = workspace:FindFirstChild("DroppedItems")
                if r and d then
                    for _, item in ipairs(d:GetChildren()) do
                        if not Recorder.HookedItems[item] and isTargetFood(item) then
                            local p = item:IsA("BasePart") and item or (item.PrimaryPart or item:FindFirstChildWhichIsA("BasePart"))
                            if p and (p.Position - r.Position).Magnitude <= 25 then
                                hookCarrot(item)
                            end
                        end
                    end
                end
            end
        end
    end)

    updateCounter()
end

local function togglePause()
    if not Recorder.Active then return end
    Recorder.Paused = not Recorder.Paused
    if not Recorder.Paused then
        addLog("RESUME", "Grabación reanudada")
    elseif UIStatusLabel then
        UIStatusLabel.Text = "⏸️ Grabación en pausa..."
    end
    updateCounter()
end

local function stopRecording()
    if Recorder.Active then
        Recorder.Paused = false
        addLog("STOP", string.format("Fin de captura | Dur=%.2fs | Eventos=%d", tick() - Recorder.StartTime, #Recorder.Logs))
        Recorder.Active = false
    end
    disconnectAll()
    updateCounter()
end

local function buildReportText()
    local out = {
        "==================================================================",
        "REPORTE FORENSE DE ZANAHORIAS / DRAG",
        string.format("Eventos: %d | Zanahorias vigiladas: %d", #Recorder.Logs, Recorder.EventCount),
        "=================================================================="
    }
    if #Recorder.Logs == 0 then
        table.insert(out, "(No hay eventos registrados)")
    else
        for _, line in ipairs(Recorder.Logs) do
            table.insert(out, line)
        end
    end
    return table.concat(out, "\n")
end

local function copyTextSafe(txt)
    if setclipboard then setclipboard(txt); return true
    elseif toclipboard then toclipboard(txt); return true
    elseif Clipboard and Clipboard.set then Clipboard.set(txt); return true
    end
    return false
end

-- ==============================================================================
-- 4. INTERFAZ FLOTANTE (PLAY / PAUSA / STOP / COPIAR)
-- ==============================================================================
RunService.RenderStepped:Connect(function()
    if not isAlive() then return end
    pcall(function() UserInputService.MouseIconEnabled = true end)
end)

local GuiParent = gethui and gethui() or (CoreGui:FindFirstChild("RobloxGui") or lp:WaitForChild("PlayerGui"))
local oldGui = GuiParent:FindFirstChild("CarrotLoggerGui")
if oldGui then oldGui:Destroy() end

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "CarrotLoggerGui"
ScreenGui.ResetOnSpawn = false
ScreenGui.Parent = GuiParent

local FloatBtn = Instance.new("TextButton")
FloatBtn.Size = UDim2.new(0, 52, 0, 52)
FloatBtn.Position = UDim2.new(0.04, 0, 0.30, 0)
FloatBtn.BackgroundColor3 = Color3.fromRGB(220, 120, 30)
FloatBtn.Text = "🥕\nLOG"
FloatBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
FloatBtn.TextSize = 10
FloatBtn.Font = Enum.Font.GothamBold
FloatBtn.Active = true
FloatBtn.Draggable = true
FloatBtn.Parent = ScreenGui
Instance.new("UICorner", FloatBtn).CornerRadius = UDim.new(1, 0)

local MainFrame = Instance.new("Frame")
MainFrame.Size = UDim2.new(0, 510, 0, 225)
MainFrame.Position = UDim2.new(0.5, -255, 0.14, 0)
MainFrame.BackgroundColor3 = Color3.fromRGB(16, 19, 27)
MainFrame.Active = true
MainFrame.Draggable = true
MainFrame.Visible = true
MainFrame.Parent = ScreenGui
Instance.new("UICorner", MainFrame).CornerRadius = UDim.new(0, 10)

local TitleBar = Instance.new("TextLabel")
TitleBar.Size = UDim2.new(1, 0, 0, 32)
TitleBar.BackgroundColor3 = Color3.fromRGB(26, 31, 44)
TitleBar.Text = "  🥕 REGISTRADOR DE ZANAHORIAS & DRAG (PLAY / PAUSA / STOP)"
TitleBar.TextColor3 = Color3.fromRGB(255, 185, 70)
TitleBar.TextSize = 10
TitleBar.Font = Enum.Font.GothamBold
TitleBar.TextXAlignment = Enum.TextXAlignment.Left
TitleBar.Parent = MainFrame
Instance.new("UICorner", TitleBar).CornerRadius = UDim.new(0, 10)

UICounterLabel = Instance.new("TextLabel")
UICounterLabel.Size = UDim2.new(1, -20, 0, 20)
UICounterLabel.Position = UDim2.new(0, 10, 0, 38)
UICounterLabel.BackgroundTransparency = 1
UICounterLabel.Text = "Estado: DETENIDO | Eventos: 0 | Zanahorias vigiladas: 0"
UICounterLabel.TextColor3 = Color3.fromRGB(210, 220, 235)
UICounterLabel.TextSize = 9
UICounterLabel.Font = Enum.Font.Code
UICounterLabel.TextXAlignment = Enum.TextXAlignment.Left
UICounterLabel.Parent = MainFrame

local PlayBtn = Instance.new("TextButton")
PlayBtn.Size = UDim2.new(0.24, -6, 0, 36)
PlayBtn.Position = UDim2.new(0, 10, 0, 64)
PlayBtn.BackgroundColor3 = Color3.fromRGB(30, 155, 80)
PlayBtn.Text = "▶️ PLAY"
PlayBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
PlayBtn.TextSize = 10
PlayBtn.Font = Enum.Font.GothamBold
PlayBtn.Parent = MainFrame
Instance.new("UICorner", PlayBtn).CornerRadius = UDim.new(0, 6)

local PauseBtn = Instance.new("TextButton")
PauseBtn.Size = UDim2.new(0.24, -6, 0, 36)
PauseBtn.Position = UDim2.new(0.24, 8, 0, 64)
PauseBtn.BackgroundColor3 = Color3.fromRGB(195, 130, 25)
PauseBtn.Text = "⏸️ PAUSA"
PauseBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
PauseBtn.TextSize = 10
PauseBtn.Font = Enum.Font.GothamBold
PauseBtn.Parent = MainFrame
Instance.new("UICorner", PauseBtn).CornerRadius = UDim.new(0, 6)

local StopBtn = Instance.new("TextButton")
StopBtn.Size = UDim2.new(0.24, -6, 0, 36)
StopBtn.Position = UDim2.new(0.48, 6, 0, 64)
StopBtn.BackgroundColor3 = Color3.fromRGB(185, 45, 55)
StopBtn.Text = "⏹️ STOP"
StopBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
StopBtn.TextSize = 10
StopBtn.Font = Enum.Font.GothamBold
StopBtn.Parent = MainFrame
Instance.new("UICorner", StopBtn).CornerRadius = UDim.new(0, 6)

local CopyBtn = Instance.new("TextButton")
CopyBtn.Size = UDim2.new(0.28, -14, 0, 36)
CopyBtn.Position = UDim2.new(0.72, 4, 0, 64)
CopyBtn.BackgroundColor3 = Color3.fromRGB(0, 125, 200)
CopyBtn.Text = "📋 COPIAR"
CopyBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
CopyBtn.TextSize = 10
CopyBtn.Font = Enum.Font.GothamBold
CopyBtn.Parent = MainFrame
Instance.new("UICorner", CopyBtn).CornerRadius = UDim.new(0, 6)

local LiveBox = Instance.new("Frame")
LiveBox.Size = UDim2.new(1, -20, 0, 104)
LiveBox.Position = UDim2.new(0, 10, 0, 110)
LiveBox.BackgroundColor3 = Color3.fromRGB(10, 12, 18)
LiveBox.Parent = MainFrame
Instance.new("UICorner", LiveBox).CornerRadius = UDim.new(0, 6)

UIStatusLabel = Instance.new("TextLabel")
UIStatusLabel.Size = UDim2.new(1, -12, 1, -8)
UIStatusLabel.Position = UDim2.new(0, 6, 0, 4)
UIStatusLabel.BackgroundTransparency = 1
UIStatusLabel.Text = "Pulsa PLAY, agarra/levanta/suelta una zanahoria y dale a COPIAR..."
UIStatusLabel.TextColor3 = Color3.fromRGB(255, 215, 110)
UIStatusLabel.TextSize = 9
UIStatusLabel.Font = Enum.Font.Code
UIStatusLabel.TextWrapped = true
UIStatusLabel.TextXAlignment = Enum.TextXAlignment.Left
UIStatusLabel.TextYAlignment = Enum.TextYAlignment.Top
UIStatusLabel.Parent = LiveBox

PlayBtn.MouseButton1Click:Connect(function()
    startRecording()
    PlayBtn.Text = "🔴 ON"
    PauseBtn.Text = "⏸️ PAUSA"
end)

PauseBtn.MouseButton1Click:Connect(function()
    togglePause()
    PauseBtn.Text = Recorder.Paused and "▶️ SEG." or "⏸️ PAUSA"
end)

StopBtn.MouseButton1Click:Connect(function()
    stopRecording()
    PlayBtn.Text = "▶️ PLAY"
    PauseBtn.Text = "⏸️ PAUSA"
end)

CopyBtn.MouseButton1Click:Connect(function()
    if Recorder.Active then
        stopRecording()
        PlayBtn.Text = "▶️ PLAY"
        PauseBtn.Text = "⏸️ PAUSA"
    end
    local report = buildReportText()
    if copyTextSafe(report) then
        CopyBtn.Text = "✅ ¡LISTO!"
        UIStatusLabel.Text = string.format("✅ %d líneas copiadas. Pégalas aquí.", #Recorder.Logs)
    else
        print(report)
        CopyBtn.Text = "⚠️ F9"
    end
    task.wait(1.4)
    CopyBtn.Text = "📋 COPIAR"
end)

FloatBtn.MouseButton1Click:Connect(function()
    MainFrame.Visible = not MainFrame.Visible
end)
