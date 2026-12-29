-- ==============================================================================
-- SOLO GASOLINERAS HUB V2 (<= 620 STUDS + FILTRO ANTI-REVIVIR ROBUX)
-- ==============================================================================

local Fluent = loadstring(game:HttpGet("https://github.com/dawid-scripts/Fluent/releases/latest/download/main.lua"))()

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local CoreGui = game:GetService("CoreGui")
local lp = Players.LocalPlayer

-- Control de generación para evitar bucles fantasma al re-ejecutar
getgenv().GasOnlyHub_Gen = (getgenv().GasOnlyHub_Gen or 0) + 1
local MY_GEN = getgenv().GasOnlyHub_Gen
local function isAlive()
    return getgenv().GasOnlyHub_Gen == MY_GEN
end

local CENTER = Vector3.new(0, 0, 0)

local State = {
    Running = false,
    Paused = false,
    NoclipEnabled = false,
    CurrentStatus = "Inactivo. Pulsa PLAY para escanear e iniciar.",
    MaxRadiusFromCenter = 620,  -- Subido a 620 studs por defecto
    GasFlySpeed = 128,          -- Misma velocidad del script nuclear
    GasStationStop = 4.0,       -- 4s por parada
    RetreatDist = 20,           -- Retroceso de 20 studs entre parada 1 y 2
    GasStations = {},           -- Caché de posiciones detectadas
    LoopThread = nil
}

-- ==============================================================================
-- 1. UTILIDADES Y FÍSICAS DE VUELO (MÉTODO NUCLEAR)
-- ==============================================================================

local function getRootPart()
    local char = lp.Character
    return char and (char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Torso"))
end

local function flatDist(a, b)
    local dx = a.X - b.X
    local dz = a.Z - b.Z
    return math.sqrt(dx * dx + dz * dz)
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

local function removePhysicsHelpers()
    local root = getRootPart()
    if root then
        local bp = root:FindFirstChild("GasOnlyBP")
        if bp then bp:Destroy() end
        local bg = root:FindFirstChild("GasOnlyBG")
        if bg then bg:Destroy() end
        root.AssemblyLinearVelocity = Vector3.zero
        root.AssemblyAngularVelocity = Vector3.zero
    end
end

local function restoreCollisions()
    local char = lp.Character
    if char then
        for _, p in ipairs(char:GetDescendants()) do
            if p:IsA("BasePart") then p.CanCollide = true end
        end
    end
end

-- Noclip activo solo tras 3 segundos de Fly
RunService.Stepped:Connect(function()
    if not isAlive() then return end
    if State.Running and not State.Paused and State.NoclipEnabled then
        local char = lp.Character
        if char then
            for _, p in ipairs(char:GetDescendants()) do
                if p:IsA("BasePart") then p.CanCollide = false end
            end
        end
    end
end)

local function getOrCreatePhysics(root, initialY)
    local bodyPos = root:FindFirstChild("GasOnlyBP")
    if not bodyPos then
        bodyPos = Instance.new("BodyPosition")
        bodyPos.Name = "GasOnlyBP"
        bodyPos.MaxForce = Vector3.new(1e6, math.huge, 1e6)
        bodyPos.P = 25000
        bodyPos.D = 800
        bodyPos.Position = Vector3.new(root.Position.X, initialY, root.Position.Z)
        bodyPos.Parent = root
    end

    local bodyGyro = root:FindFirstChild("GasOnlyBG")
    if not bodyGyro then
        bodyGyro = Instance.new("BodyGyro")
        bodyGyro.Name = "GasOnlyBG"
        bodyGyro.MaxTorque = Vector3.new(1e6, 1e6, 1e6)
        bodyGyro.CFrame = root.CFrame
        bodyGyro.Parent = root
    end

    return bodyPos, bodyGyro
end

local function secureFlightStart()
    local root = getRootPart()
    if not root then return false end

    local safeY = math.max(root.Position.Y, 3.0) + 3.0
    root.AssemblyLinearVelocity = Vector3.zero
    local bodyPos = getOrCreatePhysics(root, safeY)
    bodyPos.Position = Vector3.new(root.Position.X, safeY, root.Position.Z)
    task.wait(0.15)
    return true
end

local function flyMoveTo(targetPos, speed, stopDistance)
    stopDistance = stopDistance or 3.5
    local root = getRootPart()
    if not root then return false end

    local targetY = targetPos.Y + 3.0
    local finalDest = Vector3.new(targetPos.X, targetY, targetPos.Z)
    local timeout = tick() + 25
    local bodyPos = getOrCreatePhysics(root, targetY)
    local lastPos = root.Position
    local stuckCounter = 0

    while isAlive() and State.Running and tick() < timeout do
        RunService.Heartbeat:Wait()

        while isAlive() and State.Running and State.Paused do
            bodyPos.Position = Vector3.new(root.Position.X, targetY, root.Position.Z)
            task.wait(0.2)
        end

        if not isAlive() or not State.Running then break end

        local dist = (finalDest - root.Position).Magnitude
        if dist <= stopDistance then
            bodyPos.Position = finalDest
            return true
        end

        if (root.Position - lastPos).Magnitude < 0.2 then
            stuckCounter = stuckCounter + 1
            if stuckCounter >= 25 then
                bodyPos.Position = Vector3.new(root.Position.X, targetY + 3, root.Position.Z)
                stuckCounter = 0
            end
        else
            stuckCounter = 0
            lastPos = root.Position
        end

        local stepDir = (finalDest - root.Position).Unit
        local nextStep = root.Position + (stepDir * (speed * 0.1))
        bodyPos.Position = Vector3.new(nextStep.X, targetY, nextStep.Z)
    end

    if bodyPos and State.Running then
        bodyPos.Position = finalDest
    end
    return false
end

-- ==============================================================================
-- 2. FILTRO ESTRICTO DE SURTIDORES (NUNCA DISPARA REVIVIR / COMPRAR ROBUX)
-- ==============================================================================

local function isGasPrompt(prompt)
    if not prompt or not prompt:IsA("ProximityPrompt") then return false end
    local text = ((prompt.ObjectText or "") .. " " .. (prompt.ActionText or "")):lower()

    -- Bloquear explícitamente cualquier prompt de revivir, vendaje o compra con Robux
    if text:find("reviv", 1, true)
        or text:find("robux", 1, true)
        or text:find("vendaje", 1, true)
        or text:find("bandage", 1, true)
        or text:find("comprar", 1, true)
        or text:find("buy", 1, true)
        or text:find("curar", 1, true)
        or text:find("heal", 1, true) then
        return false
    end

    return text:find("gas", 1, true)
        or text:find("fuel", 1, true)
        or text:find("surtidor", 1, true)
        or text:find("gasolina", 1, true)
end

local function scanGasStations()
    local found = {}
    local function tryAdd(prompt)
        if not isGasPrompt(prompt) then return end
        local pos = partPos(prompt.Parent)
        if not pos then return end
        if flatDist(pos, CENTER) > State.MaxRadiusFromCenter then return end

        for _, existing in ipairs(found) do
            if (existing.pos - pos).Magnitude < 10 then
                return
            end
        end
        table.insert(found, { pos = pos, prompt = prompt })
    end

    local map = workspace:FindFirstChild("Map")
    local tiles = map and map:FindFirstChild("Tiles")
    if tiles then
        for _, tile in ipairs(tiles:GetChildren()) do
            local n = tile.Name:lower()
            local tType = tostring(tile:GetAttribute("TileType") or ""):lower()
            if n:find("gas station", 1, true) or tType:find("gas station", 1, true) then
                for _, d in ipairs(tile:GetDescendants()) do
                    if d:IsA("ProximityPrompt") then
                        tryAdd(d)
                    end
                end
            end
        end
    end

    if #found == 0 then
        for _, d in ipairs(workspace:GetDescendants()) do
            if d:IsA("ProximityPrompt") then
                tryAdd(d)
            end
        end
    end

    table.sort(found, function(a, b)
        return flatDist(a.pos, CENTER) < flatDist(b.pos, CENTER)
    end)

    State.GasStations = found
    return #found
end

-- ==============================================================================
-- 3. INTERACCIÓN CON SURTIDORES (CON FILTRO ESTRICTO)
-- ==============================================================================

local function interactWithGasPump(stationPos, cachedPrompt)
    if cachedPrompt and cachedPrompt.Parent and isGasPrompt(cachedPrompt) then
        cachedPrompt.HoldDuration = 0
        cachedPrompt.RequiresLineOfSight = false
        cachedPrompt.MaxActivationDistance = 50
        if fireproximityprompt then
            pcall(function() fireproximityprompt(cachedPrompt) end)
            pcall(function() fireproximityprompt(cachedPrompt, 0) end)
        end
        return
    end

    for _, prompt in ipairs(workspace:GetDescendants()) do
        if prompt:IsA("ProximityPrompt") and isGasPrompt(prompt) then
            local pos = partPos(prompt.Parent)
            if pos and (pos - stationPos).Magnitude <= 28 then
                prompt.HoldDuration = 0
                prompt.RequiresLineOfSight = false
                prompt.MaxActivationDistance = 50
                if fireproximityprompt then
                    pcall(function() fireproximityprompt(prompt) end)
                    pcall(function() fireproximityprompt(prompt, 0) end)
                end
            end
        end
    end
end

ProximityPromptService.PromptShown:Connect(function(prompt)
    if not isAlive() or not State.Running then return end
    if isGasPrompt(prompt) then
        prompt.HoldDuration = 0
        prompt.RequiresLineOfSight = false
        if fireproximityprompt then
            pcall(function() fireproximityprompt(prompt) end)
            pcall(function() fireproximityprompt(prompt, 0) end)
        end
    end
end)

-- ==============================================================================
-- 4. INTERFAZ FLUENT Y CONTROLES
-- ==============================================================================

local Window = Fluent:CreateWindow({
    Title = "SOLO GASOLINERAS HUB | <= 620 STUDS",
    SubTitle = "Auto-Escaneo + Filtro Anti-Revivir",
    TabWidth = 155,
    Size = UDim2.fromOffset(500, 380),
    Acrylic = false,
    Theme = "Darker",
    MinimizeKey = Enum.KeyCode.RightControl
})

local Tabs = {
    Main = Window:AddTab({ Title = "Controles", Icon = "fuel" }),
    Settings = Window:AddTab({ Title = "Ajustes", Icon = "settings" })
}

local StatusParagraph = Tabs.Main:AddParagraph({
    Title = "Estado del Recorrido",
    Content = State.CurrentStatus
})

local function updateStatus(text)
    State.CurrentStatus = text
    pcall(function() StatusParagraph:SetDesc(text) end)
end

local function stopAll()
    State.Running = false
    State.Paused = false
    State.NoclipEnabled = false
    if State.LoopThread then
        pcall(task.cancel, State.LoopThread)
        State.LoopThread = nil
    end
    removePhysicsHelpers()
    restoreCollisions()
    updateStatus("⏹ Detenido. Físicas y colisiones restauradas.")
end

local function startGasLoop()
    stopAll()
    local count = scanGasStations()
    if count == 0 then
        updateStatus("⚠️ No se encontraron gasolineras a <= " .. State.MaxRadiusFromCenter .. " studs del centro.")
        Fluent:Notify({
            Title = "Sin Gasolineras",
            Content = "No hay surtidores dentro de " .. State.MaxRadiusFromCenter .. " studs.",
            Duration = 3
        })
        return
    end

    State.Running = true
    State.Paused = false
    State.NoclipEnabled = false

    Fluent:Notify({
        Title = "⛽ Gasolineras Detectadas",
        Content = string.format("%d gasolineras registradas (<= %d studs).", count, State.MaxRadiusFromCenter),
        Duration = 3
    })

    secureFlightStart()

    State.LoopThread = task.spawn(function()
        for s = 3, 1, -1 do
            if not isAlive() or not State.Running then return end
            updateStatus(string.format("Fly activo. Noclip en %ds... (%d gasolineras)", s, #State.GasStations))
            task.wait(1)
        end

        if not isAlive() or not State.Running then return end
        State.NoclipEnabled = true

        while isAlive() and State.Running do
            for idx, entry in ipairs(State.GasStations) do
                if not isAlive() or not State.Running then break end
                while isAlive() and State.Running and State.Paused do
                    task.wait(0.25)
                end
                if not isAlive() or not State.Running then break end

                local gasPos = entry.pos
                local rootBefore = getRootPart()
                local approachPos = rootBefore and rootBefore.Position or CENTER

                -- Parada 1: Vuelo y activación (4s)
                updateStatus(string.format("[Gas %d/%d] Volando (%d st/s)...", idx, #State.GasStations, State.GasFlySpeed))
                flyMoveTo(gasPos, State.GasFlySpeed, 3.5)
                task.wait(0.15)

                updateStatus(string.format("[Gas %d/%d] Surtidor 1/2 (%.0fs)...", idx, #State.GasStations, State.GasStationStop))
                local stop1 = tick()
                while isAlive() and State.Running and not State.Paused and (tick() - stop1 < State.GasStationStop) do
                    interactWithGasPump(gasPos, entry.prompt)
                    task.wait(0.6)
                end
                if not isAlive() or not State.Running then break end

                -- Retroceso de 20 studs
                updateStatus(string.format("[Gas %d/%d] Retrocediendo %d studs...", idx, #State.GasStations, State.RetreatDist))
                local dirAway = (approachPos - gasPos)
                if dirAway.Magnitude < 0.1 then
                    dirAway = Vector3.new(0, 0, 1)
                else
                    dirAway = dirAway.Unit
                end
                local retreatPos = Vector3.new(
                    gasPos.X + dirAway.X * State.RetreatDist,
                    gasPos.Y,
                    gasPos.Z + dirAway.Z * State.RetreatDist
                )
                flyMoveTo(retreatPos, State.GasFlySpeed, 3.0)
                task.wait(0.3)
                if not isAlive() or not State.Running then break end

                -- Parada 2: Reingreso y activación (4s)
                updateStatus(string.format("[Gas %d/%d] Reingreso 2/2 (%.0fs)...", idx, #State.GasStations, State.GasStationStop))
                flyMoveTo(gasPos, State.GasFlySpeed, 3.5)
                task.wait(0.15)

                local stop2 = tick()
                while isAlive() and State.Running and not State.Paused and (tick() - stop2 < State.GasStationStop) do
                    interactWithGasPump(gasPos, entry.prompt)
                    task.wait(0.6)
                end
            end

            task.wait(0.3)
        end
    end)
end

Tabs.Main:AddButton({
    Title = "▶ PLAY / INICIAR SOLO GASOLINERAS",
    Callback = startGasLoop
})

Tabs.Main:AddButton({
    Title = "⏸ PAUSA / REANUDAR",
    Callback = function()
        if State.Running then
            State.Paused = not State.Paused
            updateStatus(State.Paused and "⏸ Pausado manualmente" or "▶ Reanudado")
        end
    end
})

Tabs.Main:AddButton({
    Title = "⏹ STOP (DETENER TODO)",
    Callback = stopAll
})

Tabs.Main:AddButton({
    Title = "🔄 Re-escanear Gasolineras",
    Callback = function()
        local n = scanGasStations()
        updateStatus(string.format("Escaneo listo: %d gasolineras (<= %d studs).", n, State.MaxRadiusFromCenter))
        Fluent:Notify({
            Title = "Escaneo Completado",
            Content = string.format("%d gasolineras registradas.", n),
            Duration = 3
        })
    end
})

Tabs.Settings:AddSlider("RadiusSlider", {
    Title = "Radio máximo desde el centro (Studs)",
    Default = 620,
    Min = 150,
    Max = 1500,
    Rounding = 0,
    Callback = function(v) State.MaxRadiusFromCenter = v end
})

Tabs.Settings:AddSlider("SpeedSlider", {
    Title = "Velocidad de vuelo",
    Default = 128,
    Min = 50,
    Max = 200,
    Rounding = 0,
    Callback = function(v) State.GasFlySpeed = v end
})

Tabs.Settings:AddSlider("StopSlider", {
    Title = "Parada por surtidor (Segundos)",
    Default = 4,
    Min = 1,
    Max = 10,
    Rounding = 0,
    Callback = function(v) State.GasStationStop = v end
})

Tabs.Settings:AddSlider("RetreatSlider", {
    Title = "Retroceso entre paradas (Studs)",
    Default = 20,
    Min = 10,
    Max = 45,
    Rounding = 0,
    Callback = function(v) State.RetreatDist = v end
})

-- Botón flotante para ocultar/mostrar menú
local GuiParent = gethui and gethui() or (CoreGui:FindFirstChild("RobloxGui") or lp:WaitForChild("PlayerGui"))
local oldFloat = GuiParent:FindFirstChild("GasOnlyFloatGui")
if oldFloat then oldFloat:Destroy() end

local sg = Instance.new("ScreenGui")
sg.Name = "GasOnlyFloatGui"
sg.ResetOnSpawn = false
sg.Parent = GuiParent

local FloatBtn = Instance.new("TextButton")
FloatBtn.Size = UDim2.new(0, 48, 0, 48)
FloatBtn.Position = UDim2.new(0.04, 0, 0.40, 0)
FloatBtn.BackgroundColor3 = Color3.fromRGB(220, 120, 20)
FloatBtn.Text = "⛽\nGAS"
FloatBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
FloatBtn.TextSize = 10
FloatBtn.Font = Enum.Font.GothamBold
FloatBtn.Active = true
FloatBtn.Draggable = true
FloatBtn.Parent = sg
Instance.new("UICorner", FloatBtn).CornerRadius = UDim.new(1, 0)

local isOpen = true
FloatBtn.MouseButton1Click:Connect(function()
    isOpen = not isOpen
    Window.Root.Visible = isOpen
end)

-- Escaneo inicial silencioso al cargar
local initialCount = scanGasStations()
updateStatus(string.format("Listo (OFF). %d gasolineras detectadas (<= %d studs).", initialCount, State.MaxRadiusFromCenter))
Window:SelectTab(1)
