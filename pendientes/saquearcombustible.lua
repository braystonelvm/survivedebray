-- ==============================================================================
-- GASOLINERAS + ZANAHORIAS V5.5 (VUELO/NOCLIP PERMANENTE + VOLVER A BASE)
-- ==============================================================================

local Fluent = loadstring(game:HttpGet("https://github.com/dawid-scripts/Fluent/releases/latest/download/main.lua"))()

local Players = game:GetService("Players")
local CoreGui = game:GetService("CoreGui")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local VirtualInputManager = game:GetService("VirtualInputManager")
local ProximityPromptService = game:GetService("ProximityPromptService")
local lp = Players.LocalPlayer

getgenv().GasCarrotLoop_Gen = (getgenv().GasCarrotLoop_Gen or 0) + 1
local MY_GEN = getgenv().GasCarrotLoop_Gen
local function isAlive()
    return getgenv().GasCarrotLoop_Gen == MY_GEN
end

-- ==============================================================================
-- 1. COORDENADAS Y CONFIGURACIÓN
-- ==============================================================================
local CENTER      = Vector3.new(0, 3.5, 0)           -- Centro de la base
local FARM_CENTER = Vector3.new(-37.1, 3.5, -72.0)   -- Punto 1: Parcelas
local STACK_DEST  = Vector3.new(-80.6, 3.5, -107.4)  -- Punto 2: Acumulación

local Config = {
    -- Control maestro (arranca APAGADO)
    Running = false,
    Paused = false,

    -- Fase 1: Gasolineras (<= 620 studs + anti-revivir Robux)
    MaxRadiusFromCenter = 620,
    GasFlySpeed = 128,
    GasStationStop = 4.0,
    RetreatDist = 20,

    -- Fase 2: Zanahorias V5.5 (durante 3 minutos, VOLANDO)
    CarrotDurationSecs = 180,   -- 3 minutos = 180 segundos
    CarrotFlySpeed = 48,        -- Velocidad de vuelo entre zanahorias
    Mode = "LANZAR",            -- "LANZAR" | "LLEVAR"
    FarmRadius = 26,
    StackSafeRadius = 16,
    OnlyOnShelf = false,
    PickupRange = 13.0,
    DropRange = 8.5,
    ThrowPixels = 340,
    ThrowHoldSeconds = 0.14,
    ThrowBoostSpeed = 48,
    ThrowUpSpeed = 16,
    DelayBetweenThrows = 0.12,
    IgnoreAfterThrow = 2.2,

    -- Pausa manual / Pánico PC
    PanicKey = Enum.KeyCode.X,
    ManualPauseGrace = 0.85
}

local State = {
    Phase = "IDLE",             -- "IDLE" | "GAS" | "CARROT" | "RETURN"
    NoclipEnabled = false,
    CurrentStatus = "Inactivo (OFF). Pulsa PLAY para iniciar el bucle.",
    GasStations = {},
    LoopThread = nil,

    -- Zanahorias
    MovedCount = 0,
    RecentlyThrown = {},
    PatrolAngle = 0,
    ManualHoldUntil = 0,
    OverGui = false,
    IsMouseHeldByScript = false,
    LastMouseX = 0,
    LastMouseY = 0
}

-- ==============================================================================
-- 2. UTILIDADES, VUELO Y NOCLIP PERMANENTE
-- ==============================================================================
local function flatDist(a, b)
    local dx = a.X - b.X
    local dz = a.Z - b.Z
    return math.sqrt(dx * dx + dz * dz)
end

local function getCharParts()
    local char = lp.Character
    local root = char and (char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Torso"))
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    return char, root, hum
end

local function getRootPart()
    local _, root = getCharParts()
    return root
end

local function getMainPart(item)
    if item:IsA("BasePart") then return item end
    return item.PrimaryPart or item:FindFirstChild("MainPart") or item:FindFirstChildWhichIsA("BasePart")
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

local function safeReleaseScriptMouse()
    if State.IsMouseHeldByScript then
        State.IsMouseHeldByScript = false
        pcall(function()
            VirtualInputManager:SendMouseButtonEvent(State.LastMouseX, State.LastMouseY, 0, false, game, 1)
        end)
    end
end

local function isCarrotPausedNow()
    return State.Paused or State.OverGui or (tick() < State.ManualHoldUntil)
end

local function removePhysicsHelpers()
    local root = getRootPart()
    if root then
        local bp = root:FindFirstChild("GasCarrotBP")
        if bp then bp:Destroy() end
        local bg = root:FindFirstChild("GasCarrotBG")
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

-- Noclip activo SIEMPRE mientras el script esté corriendo (no se apaga en zanahorias)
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

RunService.RenderStepped:Connect(function()
    if not isAlive() then return end
    pcall(function() UserInputService.MouseIconEnabled = true end)
end)

local function getOrCreatePhysics(root, initialY)
    local bodyPos = root:FindFirstChild("GasCarrotBP")
    if not bodyPos then
        bodyPos = Instance.new("BodyPosition")
        bodyPos.Name = "GasCarrotBP"
        bodyPos.MaxForce = Vector3.new(1e6, math.huge, 1e6)
        bodyPos.P = 25000
        bodyPos.D = 800
        bodyPos.Position = Vector3.new(root.Position.X, initialY, root.Position.Z)
        bodyPos.Parent = root
    end

    local bodyGyro = root:FindFirstChild("GasCarrotBG")
    if not bodyGyro then
        bodyGyro = Instance.new("BodyGyro")
        bodyGyro.Name = "GasCarrotBG"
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

    if bodyPos and State.Running then bodyPos.Position = finalDest end
    return false
end

-- Paso de vuelo continuo para moverse por las zanahorias sin bajar a caminar
local function flyStepToward(targetPos, speed)
    local root = getRootPart()
    if not root then return end
    local targetY = math.max(targetPos.Y, 1.5) + 3.0
    local bodyPos = getOrCreatePhysics(root, targetY)
    local dest = Vector3.new(targetPos.X, targetY, targetPos.Z)
    local diff = dest - root.Position
    if diff.Magnitude <= 1.2 then
        bodyPos.Position = dest
    else
        local step = root.Position + (diff.Unit * (speed * 0.1))
        bodyPos.Position = Vector3.new(step.X, targetY, step.Z)
    end
end

-- ==============================================================================
-- 3. FASE 1: GASOLINERAS (FILTRO ESTRICTO ANTI-REVIVIR ROBUX)
-- ==============================================================================
local function isGasPrompt(prompt)
    if not prompt or not prompt:IsA("ProximityPrompt") then return false end
    local text = ((prompt.ObjectText or "") .. " " .. (prompt.ActionText or "")):lower()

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
        if not pos or flatDist(pos, CENTER) > Config.MaxRadiusFromCenter then return end
        for _, existing in ipairs(found) do
            if (existing.pos - pos).Magnitude < 10 then return end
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
                    if d:IsA("ProximityPrompt") then tryAdd(d) end
                end
            end
        end
    end

    if #found == 0 then
        for _, d in ipairs(workspace:GetDescendants()) do
            if d:IsA("ProximityPrompt") then tryAdd(d) end
        end
    end

    table.sort(found, function(a, b)
        return flatDist(a.pos, CENTER) < flatDist(b.pos, CENTER)
    end)

    State.GasStations = found
    return #found
end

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
    if not isAlive() or not State.Running or State.Phase ~= "GAS" then return end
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
-- 4. FASE 2: ZANAHORIAS V5.5 (DRAG REAL + VUELO CONTINUO)
-- ==============================================================================
local function isFarmCarrot(item)
    if not item or not item.Parent then return false end
    local n = item.Name:lower()
    local itemType = tostring(item:GetAttribute("ItemType") or ""):lower()
    if not (n:find("carrot", 1, true) or itemType == "food") then return false end
    if Config.OnlyOnShelf and item:GetAttribute("OnShelf") ~= true then return false end
    return item:FindFirstChild("ItemDrag", true) ~= nil
end

local function findNearestCarrot(myPos, maxDistFromMe, requireOnScreen)
    local dropped = workspace:FindFirstChild("DroppedItems")
    local cam = workspace.CurrentCamera
    if not dropped then return nil, nil, nil end

    local now = tick()
    local bestItem, bestPart, bestScreen = nil, nil, nil
    local shortest = maxDistFromMe or math.huge

    for _, item in ipairs(dropped:GetChildren()) do
        if not (State.RecentlyThrown[item] and now < State.RecentlyThrown[item]) then
            if isFarmCarrot(item) then
                local part = getMainPart(item)
                if part then
                    local pPos = part.Position
                    if flatDist(pPos, STACK_DEST) > Config.StackSafeRadius and flatDist(pPos, FARM_CENTER) <= (Config.FarmRadius + 10) then
                        local dMe = flatDist(pPos, myPos)
                        if dMe <= shortest then
                            if requireOnScreen and cam then
                                local sp, onScreen = cam:WorldToViewportPoint(pPos)
                                if onScreen and sp.Z > 0 then
                                    shortest = dMe
                                    bestItem = item
                                    bestPart = part
                                    bestScreen = Vector2.new(sp.X, sp.Y)
                                end
                            else
                                shortest = dMe
                                bestItem = item
                                bestPart = part
                            end
                        end
                    end
                end
            end
        end
    end
    return bestItem, bestPart, bestScreen
end

local function strongThrowTowardPoint2(item, part, screenPos)
    if isCarrotPausedNow() or not State.Running then return false end
    local cam = workspace.CurrentCamera
    if not cam or not item or not item.Parent or not part or not part.Parent then return false end

    local vp = cam.ViewportSize
    local x1 = math.clamp(math.floor(screenPos.X), 15, vp.X - 15)
    local y1 = math.clamp(math.floor(screenPos.Y), 15, vp.Y - 15)

    local toDestXZ = Vector3.new(STACK_DEST.X - part.Position.X, 0, STACK_DEST.Z - part.Position.Z)
    local dirToDest = (toDestXZ.Magnitude > 0.2) and toDestXZ.Unit or Vector3.new(-1, 0, -1).Unit

    local spDest, destOnScreen = cam:WorldToViewportPoint(STACK_DEST)
    local x2, y2
    if destOnScreen and spDest.Z > 0 then
        x2 = math.clamp(math.floor(spDest.X), 20, vp.X - 20)
        y2 = math.clamp(math.floor(spDest.Y), 20, vp.Y - 20)
    else
        local aheadPoint = part.Position + (dirToDest * 28) + Vector3.new(0, 6, 0)
        local spAhead, aheadOk = cam:WorldToViewportPoint(aheadPoint)
        if aheadOk and spAhead.Z > 0 then
            x2 = math.clamp(math.floor(spAhead.X), 20, vp.X - 20)
            y2 = math.clamp(math.floor(spAhead.Y), 20, vp.Y - 20)
        else
            x2 = math.clamp(x1, 20, vp.X - 20)
            y2 = math.clamp(y1 - Config.ThrowPixels, 20, vp.Y - 20)
        end
    end

    local dx, dy = x2 - x1, y2 - y1
    local len = math.sqrt(dx * dx + dy * dy)
    if len > Config.ThrowPixels then
        x2 = math.clamp(math.floor(x1 + (dx / len) * Config.ThrowPixels), 20, vp.X - 20)
        y2 = math.clamp(math.floor(y1 + (dy / len) * Config.ThrowPixels), 20, vp.Y - 20)
    elseif len < 50 then
        y2 = math.clamp(y1 - 180, 20, vp.Y - 20)
    end

    local reqNet = item:FindFirstChild("RequestNetworkOwnership", true)
    if reqNet and reqNet:IsA("RemoteEvent") then
        pcall(function() reqNet:FireServer(true) end)
    end

    State.LastMouseX, State.LastMouseY = x1, y1
    State.IsMouseHeldByScript = true

    pcall(function()
        VirtualInputManager:SendMouseMoveEvent(x1, y1, game)
        task.wait(0.025)
        if isCarrotPausedNow() or not State.Running then return end
        VirtualInputManager:SendMouseButtonEvent(x1, y1, 0, true, game, 1)
        task.wait(0.04)

        local steps = 4
        for i = 1, steps do
            if isCarrotPausedNow() or not State.Running then break end
            local alpha = i / steps
            local mx = math.floor(x1 + (x2 - x1) * alpha)
            local my = math.floor(y1 + (y2 - y1) * alpha)
            State.LastMouseX, State.LastMouseY = mx, my
            VirtualInputManager:SendMouseMoveEvent(mx, my, game)
            task.wait((Config.ThrowHoldSeconds - 0.04) / steps)
        end
    end)

    if not isCarrotPausedNow() and State.Running and item.Parent and part.Parent then
        local hasControl = (item:GetAttribute("BeingDraggedBy") == lp.UserId) or (item:GetAttribute("OnShelf") ~= true)
        if hasControl then
            part.AssemblyLinearVelocity = (dirToDest * Config.ThrowBoostSpeed) + Vector3.new(0, Config.ThrowUpSpeed, 0)
        end
    end

    safeReleaseScriptMouse()
    if not isCarrotPausedNow() and State.Running then
        State.MovedCount = State.MovedCount + 1
    end
    return true
end

local function pressMouseOnPart(item, part)
    if isCarrotPausedNow() or not State.Running then return false end
    local cam = workspace.CurrentCamera
    if not cam or not part or not part.Parent then return false end

    local sp, onScreen = cam:WorldToViewportPoint(part.Position)
    if not onScreen or sp.Z <= 0 then
        cam.CFrame = CFrame.lookAt(cam.CFrame.Position, part.Position)
        task.wait(0.04)
        sp, onScreen = cam:WorldToViewportPoint(part.Position)
    end
    if not onScreen or sp.Z <= 0 then return false end

    local x, y = math.floor(sp.X), math.floor(sp.Y)
    local reqNet = item:FindFirstChild("RequestNetworkOwnership", true)
    if reqNet and reqNet:IsA("RemoteEvent") then
        pcall(function() reqNet:FireServer(true) end)
    end

    State.LastMouseX, State.LastMouseY = x, y
    State.IsMouseHeldByScript = true
    pcall(function()
        VirtualInputManager:SendMouseMoveEvent(x, y, game)
        task.wait(0.03)
        if isCarrotPausedNow() or not State.Running then
            safeReleaseScriptMouse()
            return
        end
        VirtualInputManager:SendMouseButtonEvent(x, y, 0, true, game, 1)
    end)
    return State.IsMouseHeldByScript
end

local function releaseMouse(item)
    safeReleaseScriptMouse()
    local reqNet = item and item:FindFirstChild("RequestNetworkOwnership", true)
    if reqNet and reqNet:IsA("RemoteEvent") then
        pcall(function() reqNet:FireServer(false) end)
    end
end

-- ==============================================================================
-- 5. INTERFAZ FLUENT Y CONTROLES
-- ==============================================================================
local Window = Fluent:CreateWindow({
    Title = "GASOLINERAS + ZANAHORIAS V5.5",
    SubTitle = "Vuelo Permanente + Volver a Base [X]=STOP",
    TabWidth = 155,
    Size = UDim2.fromOffset(520, 460),
    Acrylic = false,
    Theme = "Darker",
    MinimizeKey = Enum.KeyCode.RightControl
})

local Tabs = {
    Main = Window:AddTab({ Title = "Bucle", Icon = "play" }),
    Settings = Window:AddTab({ Title = "Ajustes", Icon = "settings" })
}

local StatusParagraph = Tabs.Main:AddParagraph({
    Title = "Estado en Vivo",
    Content = State.CurrentStatus
})

local function updateStatus(text)
    State.CurrentStatus = text
    pcall(function() StatusParagraph:SetDesc(text) end)
end

local function stopAll()
    State.Running = false
    State.Paused = false
    State.Phase = "IDLE"
    State.NoclipEnabled = false
    safeReleaseScriptMouse()
    if State.LoopThread then
        pcall(task.cancel, State.LoopThread)
        State.LoopThread = nil
    end
    removePhysicsHelpers()
    restoreCollisions()
    updateStatus("⏹ Detenido totalmente. Físicas restauradas.")
end

-- NUEVO: Volver volando a la base y apagar todo al llegar
local function returnToBaseAndStop()
    safeReleaseScriptMouse()
    if State.LoopThread then
        pcall(task.cancel, State.LoopThread)
        State.LoopThread = nil
    end

    State.Running = true
    State.Paused = false
    State.Phase = "RETURN"
    State.NoclipEnabled = true
    secureFlightStart()

    State.LoopThread = task.spawn(function()
        updateStatus("🏠 Volviendo volando a la base...")
        flyMoveTo(CENTER, Config.GasFlySpeed, 4.0)
        stopAll()
        updateStatus("🟢 En base. Bot apagado.")
    end)
end

-- Detección de teclado (X = STOP)
local MOVE_KEYS = {
    [Enum.KeyCode.W] = true, [Enum.KeyCode.A] = true,
    [Enum.KeyCode.S] = true, [Enum.KeyCode.D] = true,
    [Enum.KeyCode.Up] = true, [Enum.KeyCode.Down] = true,
    [Enum.KeyCode.Left] = true, [Enum.KeyCode.Right] = true
}

UserInputService.InputBegan:Connect(function(input, gp)
    if not isAlive() then return end
    if input.KeyCode == Config.PanicKey then
        stopAll()
        return
    end
    if not State.Running or State.Phase ~= "CARROT" then return end
    if MOVE_KEYS[input.KeyCode] then
        safeReleaseScriptMouse()
        State.ManualHoldUntil = tick() + Config.ManualPauseGrace
    elseif input.UserInputType == Enum.UserInputType.Touch and gp then
        safeReleaseScriptMouse()
        State.ManualHoldUntil = tick() + 0.6
    end
end)

-- ==============================================================================
-- 6. BUCLE PRINCIPAL: VUELO PERMANENTE (GAS -> 3 MIN ZANAHORIAS -> REPETIR)
-- ==============================================================================
local function startMainLoop()
    stopAll()
    State.Running = true
    State.Paused = false

    State.LoopThread = task.spawn(function()
        -- Activar Fly y Noclip UNA SOLA VEZ y no apagarlos nunca durante el bucle
        State.NoclipEnabled = false
        secureFlightStart()
        for s = 3, 1, -1 do
            if not isAlive() or not State.Running then return end
            updateStatus(string.format("🛫 Fly activo. Noclip permanente en %ds...", s))
            task.wait(1)
        end
        State.NoclipEnabled = true

        while isAlive() and State.Running do
            -- ==================== FASE 1: GASOLINERAS ====================
            State.Phase = "GAS"
            safeReleaseScriptMouse()

            local count = scanGasStations()
            if count > 0 then
                for idx, entry in ipairs(State.GasStations) do
                    if not isAlive() or not State.Running then break end
                    while isAlive() and State.Running and State.Paused do task.wait(0.25) end
                    if not isAlive() or not State.Running then break end

                    local gasPos = entry.pos
                    local rootBefore = getRootPart()
                    local approachPos = rootBefore and rootBefore.Position or CENTER

                    -- Parada 1
                    updateStatus(string.format("[Gas %d/%d] Volando (%d st/s)...", idx, count, Config.GasFlySpeed))
                    flyMoveTo(gasPos, Config.GasFlySpeed, 3.5)
                    task.wait(0.15)

                    updateStatus(string.format("[Gas %d/%d] Surtidor 1/2 (%.0fs)...", idx, count, Config.GasStationStop))
                    local stop1 = tick()
                    while isAlive() and State.Running and not State.Paused and (tick() - stop1 < Config.GasStationStop) do
                        interactWithGasPump(gasPos, entry.prompt)
                        task.wait(0.6)
                    end
                    if not isAlive() or not State.Running then break end

                    -- Retroceso de 20 studs
                    updateStatus(string.format("[Gas %d/%d] Retrocediendo %d studs...", idx, count, Config.RetreatDist))
                    local dirAway = (approachPos - gasPos)
                    dirAway = (dirAway.Magnitude < 0.1) and Vector3.new(0, 0, 1) or dirAway.Unit
                    local retreatPos = Vector3.new(gasPos.X + dirAway.X * Config.RetreatDist, gasPos.Y, gasPos.Z + dirAway.Z * Config.RetreatDist)
                    flyMoveTo(retreatPos, Config.GasFlySpeed, 3.0)
                    task.wait(0.3)
                    if not isAlive() or not State.Running then break end

                    -- Parada 2
                    updateStatus(string.format("[Gas %d/%d] Reingreso 2/2 (%.0fs)...", idx, count, Config.GasStationStop))
                    flyMoveTo(gasPos, Config.GasFlySpeed, 3.5)
                    task.wait(0.15)

                    local stop2 = tick()
                    while isAlive() and State.Running and not State.Paused and (tick() - stop2 < Config.GasStationStop) do
                        interactWithGasPump(gasPos, entry.prompt)
                        task.wait(0.6)
                    end
                end
            else
                updateStatus("⚠️ Sin gasolineras en radio " .. Config.MaxRadiusFromCenter .. " st. Yendo a zanahorias...")
                task.wait(1)
            end

            if not isAlive() or not State.Running then break end

            -- ==================== TRANSICIÓN: VOLAR AL PUNTO 1 (SIN APAGAR FLY/NOCLIP) ====================
            updateStatus("🚀 Volando a las parcelas (Punto 1)...")
            flyMoveTo(FARM_CENTER, Config.GasFlySpeed, 5.0)
            task.wait(0.25)

            -- ==================== FASE 2: 3 MINUTOS ZANAHORIAS (VOLANDO) ====================
            State.Phase = "CARROT"
            local carrotEnd = tick() + Config.CarrotDurationSecs

            while isAlive() and State.Running and tick() < carrotEnd do
                local rem = math.max(0, math.floor(carrotEnd - tick()))
                local m, s = math.floor(rem / 60), rem % 60

                if isCarrotPausedNow() then
                    safeReleaseScriptMouse()
                    updateStatus(string.format("⏸️ Pausa en zanahorias (%02d:%02d rest)", m, s))
                    task.wait(0.15)
                    continue
                end

                local root = getRootPart()
                if not root then
                    task.wait(0.25)
                    continue
                end

                if Config.Mode == "LANZAR" then
                    local moveItem, movePart = findNearestCarrot(root.Position, Config.FarmRadius + 15, false)
                    if moveItem and movePart then
                        if flatDist(root.Position, movePart.Position) > 5.0 then
                            flyStepToward(movePart.Position, Config.CarrotFlySpeed)
                        end
                    else
                        State.PatrolAngle = (State.PatrolAngle + 0.35) % (math.pi * 2)
                        local r = Config.FarmRadius * 0.55
                        flyStepToward(FARM_CENTER + Vector3.new(math.cos(State.PatrolAngle) * r, 0, math.sin(State.PatrolAngle) * r), Config.CarrotFlySpeed)
                    end

                    local item, part, sp = findNearestCarrot(root.Position, Config.PickupRange, true)
                    if item and part and sp then
                        State.RecentlyThrown[item] = tick() + Config.IgnoreAfterThrow
                        updateStatus(string.format("🥕 Volando y lanzando (#%d) | Restante: %02d:%02d", State.MovedCount + 1, m, s))
                        strongThrowTowardPoint2(item, part, sp)
                        task.wait(Config.DelayBetweenThrows)
                    else
                        updateStatus(string.format("🛫 Barriendo Punto 1 | Restante: %02d:%02d", m, s))
                        task.wait(0.08)
                    end
                else
                    local item, part = findNearestCarrot(root.Position, Config.FarmRadius + 12, false)
                    if not item or not part then
                        updateStatus(string.format("🥕 Esperando zanahorias | Restante: %02d:%02d", m, s))
                        flyStepToward(FARM_CENTER, Config.CarrotFlySpeed)
                        task.wait(0.2)
                        continue
                    end

                    local dline = tick() + 8
                    while isAlive() and State.Running and not isCarrotPausedNow() and tick() < carrotEnd and tick() < dline and item.Parent do
                        if flatDist(root.Position, part.Position) <= 9.5 then break end
                        flyStepToward(part.Position, Config.CarrotFlySpeed)
                        RunService.Heartbeat:Wait()
                    end
                    if isCarrotPausedNow() or not State.Running then continue end

                    if pressMouseOnPart(item, part) then
                        local dDrop = tick() + 12
                        while isAlive() and State.Running and not isCarrotPausedNow() and tick() < carrotEnd and tick() < dDrop do
                            if flatDist(root.Position, STACK_DEST) <= Config.DropRange then break end
                            flyStepToward(STACK_DEST, Config.CarrotFlySpeed)
                            RunService.Heartbeat:Wait()
                        end
                        releaseMouse(item)
                        if not isCarrotPausedNow() and State.Running then
                            State.MovedCount = State.MovedCount + 1
                            State.RecentlyThrown[item] = tick() + 3.0
                        end
                    else
                        State.RecentlyThrown[item] = tick() + 2.0
                    end
                    task.wait(0.15)
                end
            end

            safeReleaseScriptMouse()
            updateStatus("🔁 3 minutos de zanahorias listos. Volviendo a gasolineras...")
            task.wait(0.4)
        end
    end)
end

-- Controles de la pestaña Bucle
Tabs.Main:AddButton({ Title = "▶ PLAY / INICIAR BUCLE COMPLETO", Callback = startMainLoop })
Tabs.Main:AddButton({ Title = "🏠 VOLVER A LA BASE Y APAGAR", Callback = returnToBaseAndStop })
Tabs.Main:AddButton({
    Title = "⏸ PAUSA / REANUDAR",
    Callback = function()
        if State.Running then
            State.Paused = not State.Paused
            if State.Paused then safeReleaseScriptMouse() end
            updateStatus(State.Paused and "⏸ Pausado manualmente" or "▶ Reanudado")
        end
    end
})
Tabs.Main:AddButton({ Title = "⏹ STOP TOTAL [Tecla X]", Callback = stopAll })

Tabs.Main:AddDropdown("ModeDrop", {
    Title = "Modo Zanahorias",
    Values = { "LANZAR", "LLEVAR" },
    Default = "LANZAR",
    Callback = function(v) Config.Mode = v end
})

Tabs.Main:AddToggle("OnlyShelfToggle", {
    Title = "Solo zanahorias OnShelf=true (recién crecidas)",
    Default = false,
    Callback = function(v) Config.OnlyOnShelf = v end
})

-- Ajustes
Tabs.Settings:AddSlider("GasRadiusSlider", {
    Title = "Radio gasolineras desde centro (Studs)",
    Default = 620, Min = 150, Max = 1500, Rounding = 0,
    Callback = function(v) Config.MaxRadiusFromCenter = v end
})
Tabs.Settings:AddSlider("GasSpeedSlider", {
    Title = "Velocidad de vuelo (Gasolineras)",
    Default = 128, Min = 50, Max = 200, Rounding = 0,
    Callback = function(v) Config.GasFlySpeed = v end
})
Tabs.Settings:AddSlider("CarrotFlySpeedSlider", {
    Title = "Velocidad de vuelo (Zanahorias)",
    Default = 48, Min = 20, Max = 120, Rounding = 0,
    Callback = function(v) Config.CarrotFlySpeed = v end
})
Tabs.Settings:AddSlider("CarrotMinSlider", {
    Title = "Minutos en zanahorias por ciclo",
    Default = 3, Min = 1, Max = 15, Rounding = 0,
    Callback = function(v) Config.CarrotDurationSecs = v * 60 end
})
Tabs.Settings:AddSlider("ThrowForceSlider", {
    Title = "Fuerza lanzamiento zanahorias",
    Default = 48, Min = 16, Max = 96, Rounding = 0,
    Callback = function(v) Config.ThrowBoostSpeed = v end
})

-- Botón flotante con escudo de zona (PC y celular)
local GuiParent = gethui and gethui() or (CoreGui:FindFirstChild("RobloxGui") or lp:WaitForChild("PlayerGui"))
local oldFloat = GuiParent:FindFirstChild("GasCarrotFloatGui")
if oldFloat then oldFloat:Destroy() end

local sg = Instance.new("ScreenGui")
sg.Name = "GasCarrotFloatGui"
sg.ResetOnSpawn = false
sg.Parent = GuiParent

local FloatBtn = Instance.new("TextButton")
FloatBtn.Size = UDim2.new(0, 52, 0, 52)
FloatBtn.Position = UDim2.new(0.04, 0, 0.40, 0)
FloatBtn.BackgroundColor3 = Color3.fromRGB(220, 120, 20)
FloatBtn.Text = "⛽🥕\nHUB"
FloatBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
FloatBtn.TextSize = 9
FloatBtn.Font = Enum.Font.GothamBold
FloatBtn.Active = true
FloatBtn.Draggable = true
FloatBtn.Parent = sg
Instance.new("UICorner", FloatBtn).CornerRadius = UDim.new(1, 0)

local function attachShield(guiObj)
    guiObj.MouseEnter:Connect(function()
        State.OverGui = true
        safeReleaseScriptMouse()
    end)
    guiObj.MouseLeave:Connect(function()
        State.OverGui = false
    end)
end
attachShield(FloatBtn)
if Window.Root then attachShield(Window.Root) end

local isOpen = true
FloatBtn.MouseButton1Click:Connect(function()
    isOpen = not isOpen
    Window.Root.Visible = isOpen
end)

local initCount = scanGasStations()
updateStatus(string.format("Listo (OFF). %d gasolineras (<= %d st) + 3 min zanahorias.", initCount, Config.MaxRadiusFromCenter))
Window:SelectTab(1)