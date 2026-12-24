-- ==============================================================================
-- ZIGZAG OBJETIVO V1 (PENDIENTE DE PROBAR EN JUEGO)
-- Extraido SOLO el zigzag de un objetivo del mihub V7 (ZOMBIE HUB MASTER V7).
--
-- Para que: hacerle zigzag con el auto a UN zombie especial de muchisima
-- vida y matarlo rapido a embestidas, sin el resto del hub viejo.
--
-- Controles:
--   [T]  Fija el objeto/zombie bajo el mouse y arranca el zigzag.
--   [9]  Pausa + freno (conserva el objetivo).
--   [0]  Limpia el objetivo + freno.
--   GUI nativa: patron, velocidad, amplitud, STOP, COPIAR DATOS (logger).
--
-- Patrones (los del V7): Stalker, Zigzag Clasico, Rombo, Circulo,
-- Cuadrado, Zigzag Caotico. Sin radar de sectores ni logica de horda.
-- Se detiene solo si el objetivo muere o desaparece.
-- ==============================================================================

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local CoreGui = game:GetService("CoreGui")
local lp = Players.LocalPlayer
local mouse = lp:GetMouse()

local BaseCenter = Vector3.new(0, 0, 0) -- solo para el eje del modo Stalker

local Config = {
    Enabled = false,
    AttackMode = "Stalker",
    SwitchInterval = 0.5, -- segundos entre cambios de lado/paso
    LateralDist = 25,     -- amplitud del patron (studs)
    MoveSpeed = 95,       -- velocidad de embestida
}

local PATTERNS = { "Stalker", "Zigzag Clásico", "Rombo", "Círculo", "Cuadrado", "Zigzag Caótico" }

local CurrentTarget = nil
local TargetHighlight = nil
local targetWasAlive = false
local lastHealthLogged = nil

-- ==============================================================================
-- LOGGER + COPIAR DATOS
-- ==============================================================================
local LogLines = {}
local MAX_LOG = 500

local function logLine(text)
    local line = string.format("[%s] %s", os.date("%H:%M:%S"), tostring(text))
    table.insert(LogLines, line)
    if #LogLines > MAX_LOG then
        table.remove(LogLines, 1)
    end
end

local function attrsText(obj)
    local ok, attrs = pcall(function() return obj:GetAttributes() end)
    if not ok or not attrs then return "sin atributos" end
    local parts = {}
    for k, v in pairs(attrs) do
        table.insert(parts, tostring(k) .. "=" .. tostring(v))
    end
    table.sort(parts)
    if #parts == 0 then return "sin atributos" end
    return table.concat(parts, ", ")
end

-- ==============================================================================
-- SALUD DEL OBJETIVO (Humanoid, atributos o Configuration/Config)
-- ==============================================================================
local function getTargetHealth(target)
    if not target then return nil, nil, "sin objetivo" end
    local ok, hp, maxHp, source = pcall(function()
        if target:IsA("Model") then
            local hum = target:FindFirstChildOfClass("Humanoid")
            if hum then
                return hum.Health, hum.MaxHealth, "Humanoid"
            end
        end
        for _, holder in ipairs({ target, target:FindFirstChild("Configuration"), target:FindFirstChild("Config") }) do
            if holder then
                local h = holder:GetAttribute("Health") or holder:GetAttribute("HP")
                local mh = holder:GetAttribute("MaxHealth") or holder:GetAttribute("MaxHP")
                if type(h) == "number" then
                    return h, (type(mh) == "number" and mh or nil), "atributo " .. holder.Name
                end
                local hv = holder:FindFirstChild("Health") or holder:FindFirstChild("HP")
                if hv and (hv:IsA("NumberValue") or hv:IsA("IntValue")) then
                    local mv = holder:FindFirstChild("MaxHealth") or holder:FindFirstChild("MaxHP")
                    local m = nil
                    if mv and (mv:IsA("NumberValue") or mv:IsA("IntValue")) then m = mv.Value end
                    return hv.Value, m, "valor " .. holder.Name
                end
            end
        end
        return nil, nil, "no legible"
    end)
    if ok then return hp, maxHp, source end
    return nil, nil, "error al leer"
end

local function targetIsDead(target)
    if not target or not target.Parent then return true, "desaparecio" end
    local ok, dead = pcall(function() return target:GetAttribute("Dead") == true end)
    if ok and dead then return true, "atributo Dead" end
    local hp = getTargetHealth(target)
    if hp ~= nil and hp <= 0 then return true, "salud <= 0" end
    return false, nil
end

-- ==============================================================================
-- OBJETIVO BAJO EL MOUSE (getCompleteObject del V7, tal cual)
-- ==============================================================================
local function getCompleteObject(target)
    if not target then return nil end
    local char = lp.Character
    if char and (target == char or target:IsDescendantOf(char)) then
        return nil
    end

    local humModel = target:FindFirstAncestorOfClass("Model")
    while humModel and not humModel:FindFirstChildOfClass("Humanoid") and humModel.Parent ~= workspace do
        local higherModel = humModel.Parent and humModel.Parent:FindFirstAncestorOfClass("Model")
        if higherModel then humModel = higherModel else break end
    end
    if humModel and humModel:FindFirstChildOfClass("Humanoid") then
        return humModel
    end

    local current = target
    local topModel = nil
    while current and current ~= workspace do
        if current:IsA("Model") then
            topModel = current
            local pName = current.Parent and current.Parent.Name:lower() or ""
            if current.Parent == workspace or pName == "characters" or pName == "structures" or pName == "tiles" or pName == "map" or pName == "roads" then
                return current
            end
        end
        current = current.Parent
    end

    if topModel then return topModel end
    if target.Name:lower():find("mesh") and target.Parent and target.Parent ~= workspace then
        return target.Parent
    end

    return target
end

local function getTargetRoot(target)
    if not target then return nil end
    if target:IsA("BasePart") then return target end
    if target:IsA("Model") then
        return target:FindFirstChild("HumanoidRootPart")
            or target:FindFirstChild("Torso")
            or target.PrimaryPart
            or target:FindFirstChildWhichIsA("BasePart")
    end
    return nil
end

-- Posicion, orientacion y tamano del objetivo (pcall: puede desaparecer)
local function getTargetFrame(target)
    local ok, pos, cf, size = pcall(function()
        if target:IsA("BasePart") then
            return target.Position, target.CFrame, target.Size
        elseif target:IsA("Model") then
            local root = getTargetRoot(target)
            local bbCF, bbSize = target:GetBoundingBox()
            if root then
                -- Orientacion real del zombie (mejor que la caja envolvente)
                return root.Position, root.CFrame, bbSize
            end
            return bbCF.Position, bbCF, bbSize
        end
        return nil, nil, nil
    end)
    if ok then return pos, cf, size end
    return nil, nil, nil
end

-- ==============================================================================
-- FRENO Y HIGHLIGHT (del V7)
-- ==============================================================================
local function applyBrake(duration)
    duration = duration or 1.0
    task.spawn(function()
        local endTime = tick() + duration
        while tick() < endTime do
            pcall(function()
                local char = lp.Character
                local root = char and (char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Torso"))
                local hum = char and char:FindFirstChildOfClass("Humanoid")
                if hum and hum.SeatPart and hum.SeatPart:IsA("VehicleSeat") then
                    local seat = hum.SeatPart
                    local carModel = seat:FindFirstAncestorOfClass("Model") or seat.Parent
                    local primary = carModel and (carModel.PrimaryPart or seat)
                    if primary then
                        primary.AssemblyLinearVelocity = Vector3.new(0, primary.AssemblyLinearVelocity.Y, 0)
                        primary.AssemblyAngularVelocity = Vector3.zero
                    end
                end
                if root then
                    root.AssemblyLinearVelocity = Vector3.new(0, root.AssemblyLinearVelocity.Y, 0)
                end
            end)
            RunService.Heartbeat:Wait()
        end
    end)
end

local function clearHighlight()
    if TargetHighlight then
        pcall(function() TargetHighlight:Destroy() end)
        TargetHighlight = nil
    end
end

local function applyHighlight(obj)
    clearHighlight()
    if obj then
        pcall(function()
            TargetHighlight = Instance.new("Highlight")
            TargetHighlight.Name = "ZigzagObjetivoHighlight"
            TargetHighlight.FillColor = Color3.fromRGB(255, 30, 60)
            TargetHighlight.OutlineColor = Color3.fromRGB(255, 255, 255)
            TargetHighlight.FillTransparency = 0.4
            TargetHighlight.Adornee = obj
            TargetHighlight.Parent = obj
        end)
    end
end

-- ==============================================================================
-- ESTADO / ACCIONES
-- ==============================================================================
local statusLabel = nil -- se asigna al crear la GUI
local patternButtons = {}
local speedLabel = nil
local ampLabel = nil

local function refreshGui()
    for name, btn in pairs(patternButtons) do
        if name == Config.AttackMode then
            btn.BackgroundColor3 = Color3.fromRGB(40, 130, 80)
        else
            btn.BackgroundColor3 = Color3.fromRGB(55, 62, 75)
        end
    end
    if speedLabel then speedLabel.Text = "Velocidad: " .. tostring(Config.MoveSpeed) end
    if ampLabel then ampLabel.Text = "Amplitud: " .. tostring(Config.LateralDist) .. " studs" end
end

local function setStatus(text)
    if statusLabel then statusLabel.Text = text end
end

local function clearTarget(reason, brake)
    if CurrentTarget then
        logLine(string.format("Objetivo limpiado (%s): %s", reason or "manual", CurrentTarget.Name))
    end
    CurrentTarget = nil
    targetWasAlive = false
    lastHealthLogged = nil
    Config.Enabled = false
    clearHighlight()
    if brake then applyBrake(1.0) end
    setStatus("Sin objetivo. Apunta a un zombie y pulsa [T].")
end

local function fixTargetFromMouse()
    local rawTarget = mouse.Target
    if not rawTarget then
        setStatus("No hay nada bajo el mouse. Apunta al zombie y pulsa [T].")
        return
    end
    local chosen = getCompleteObject(rawTarget)
    if not chosen then
        setStatus("Eso no se puede fijar (es tu personaje o nada valido).")
        return
    end

    CurrentTarget = chosen
    targetWasAlive = false
    lastHealthLogged = nil
    applyHighlight(chosen)
    Config.Enabled = true

    local pos = getTargetFrame(chosen)
    local hp, maxHp, source = getTargetHealth(chosen)
    if hp ~= nil and hp > 0 then targetWasAlive = true end
    logLine(string.format("Objetivo fijado: %s (%s) ruta=%s pos=%s salud=%s/%s (%s) patron=%s",
        chosen.Name, chosen.ClassName,
        (function() local ok, n = pcall(function() return chosen:GetFullName() end) return ok and n or "?" end)(),
        pos and string.format("%.1f, %.1f, %.1f", pos.X, pos.Y, pos.Z) or "?",
        hp ~= nil and string.format("%.0f", hp) or "?",
        maxHp ~= nil and string.format("%.0f", maxHp) or "?",
        source, Config.AttackMode))
    logLine("  Atributos objetivo: " .. attrsText(chosen))
    setStatus(string.format("Objetivo: %s | Patron: %s", chosen.Name, Config.AttackMode))
end

local function pauseZigzag()
    Config.Enabled = false
    applyBrake(1.0)
    logLine("Pausa [9]: frenando, objetivo conservado" .. (CurrentTarget and (" (" .. CurrentTarget.Name .. ")") or ""))
    setStatus("Pausado. Objetivo conservado. [T] reanuda, [0] limpia.")
end

-- ==============================================================================
-- MOTOR CINETICO (patrones del V7, solo contra el objetivo fijado)
-- ==============================================================================
local side = 1
local lastSwitch = tick()
local currentStep = 1
local orbitAngle = 0
local stalkerDir = 1
local lastStalkerSwitch = tick()
local chaoticSideDist = 15
local chaoticForward = 0
local lastDeathCheck = 0

RunService.Heartbeat:Connect(function(dt)
    if not Config.Enabled or not CurrentTarget then return end

    -- Muerte/desaparicion del objetivo (chequeo limitado, sin lag)
    if tick() - lastDeathCheck >= 0.2 then
        lastDeathCheck = tick()
        local dead, why = targetIsDead(CurrentTarget)
        if dead then
            local name = CurrentTarget.Name
            local hp = getTargetHealth(CurrentTarget)
            logLine(string.format("Objetivo terminado (%s): %s salud final=%s. Auto-stop.",
                why, name, hp ~= nil and string.format("%.0f", hp) or "?"))
            clearTarget("murio/desaparecio: " .. why, true)
            setStatus(string.format("✅ %s eliminado. Apunta a otro y pulsa [T].", name))
            return
        end
    end

    local char = lp.Character
    local root = char and (char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Torso"))
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not root or not hum or hum.Health <= 0 then return end

    local targetPos, targetCF, targetSize = getTargetFrame(CurrentTarget)
    if not targetPos or not targetCF then return end
    targetSize = targetSize or Vector3.new(6, 6, 6)

    local destination = targetPos
    local d = Config.LateralDist
    local mode = Config.AttackMode

    if mode == "Stalker" then
        -- Eje radial base -> objetivo (como el V7, sin sesgo de horda)
        local toRoadVec = Vector3.new(targetPos.X - BaseCenter.X, 0, targetPos.Z - BaseCenter.Z)
        local roadLengthDir = toRoadVec.Magnitude > 1 and toRoadVec.Unit or Vector3.new(0, 0, 1)
        local roadWidthDir = Vector3.new(-roadLengthDir.Z, 0, roadLengthDir.X)

        local halfLength = math.max(18, math.max(targetSize.X, targetSize.Z) * 0.45)
        local maxReach = halfLength + 20.0

        local carAlongRoad = (root.Position - targetPos):Dot(roadLengthDir)
        if stalkerDir == 1 and carAlongRoad >= (maxReach - 5.0) then
            stalkerDir = -1
            lastStalkerSwitch = tick()
        elseif stalkerDir == -1 and carAlongRoad <= -(maxReach - 5.0) then
            stalkerDir = 1
            lastStalkerSwitch = tick()
        end
        if tick() - lastStalkerSwitch >= 3.0 then
            stalkerDir = -stalkerDir
            lastStalkerSwitch = tick()
        end

        local longitudinalTarget = targetPos + (roadLengthDir * (stalkerDir * maxReach))
        local weaveWave = math.sin(tick() * 5.5) * d
        destination = longitudinalTarget + (roadWidthDir * weaveWave)

    elseif mode == "Zigzag Clásico" then
        if Config.SwitchInterval <= 0.05 then
            local wave = math.sin(tick() * 3.8)
            destination = targetPos + (targetCF.RightVector * (wave * d))
        else
            if tick() - lastSwitch >= Config.SwitchInterval then
                side = -side
                lastSwitch = tick()
            end
            destination = targetPos + (targetCF.RightVector * (side * d))
        end

    elseif mode == "Rombo" then
        if tick() - lastSwitch >= math.max(0.2, Config.SwitchInterval) then
            currentStep = (currentStep % 4) + 1
            lastSwitch = tick()
        end
        local offsets = {
            targetCF.LookVector * d,
            targetCF.RightVector * d,
            -targetCF.LookVector * d,
            -targetCF.RightVector * d,
        }
        destination = targetPos + offsets[currentStep]

    elseif mode == "Círculo" then
        -- Velocidad angular segun velocidad/amplitud (el V7 sumaba por frame)
        local angular = math.clamp(Config.MoveSpeed / math.max(d, 1), 1.5, 6)
        orbitAngle = orbitAngle + angular * (dt or 0.016)
        destination = targetPos
            + (targetCF.RightVector * (math.cos(orbitAngle) * d))
            + (targetCF.LookVector * (math.sin(orbitAngle) * d))

    elseif mode == "Cuadrado" then
        if tick() - lastSwitch >= math.max(0.25, Config.SwitchInterval) then
            currentStep = (currentStep % 4) + 1
            lastSwitch = tick()
        end
        local corners = {
            (targetCF.LookVector * d) + (targetCF.RightVector * d),
            (-targetCF.LookVector * d) + (targetCF.RightVector * d),
            (-targetCF.LookVector * d) - (targetCF.RightVector * d),
            (targetCF.LookVector * d) - (targetCF.RightVector * d),
        }
        destination = targetPos + corners[currentStep]

    elseif mode == "Zigzag Caótico" then
        if tick() - lastSwitch >= math.max(0.15, Config.SwitchInterval) then
            side = (math.random() > 0.5 and 1 or -1)
            chaoticSideDist = math.random(math.max(2, math.floor(d * 0.4)), math.max(3, math.floor(d)))
            chaoticForward = (math.random() - 0.5) * (d * 0.5)
            lastSwitch = tick()
        end
        destination = targetPos
            + (targetCF.RightVector * (side * chaoticSideDist))
            + (targetCF.LookVector * chaoticForward)
    end

    -- Aplicacion cinetica (igual que el V7: velocidad horizontal al root,
    -- que arrastra el auto si estas sentado; tambien al primario del auto)
    local direction = destination - root.Position
    local horizontalDir = Vector3.new(direction.X, 0, direction.Z)
    if horizontalDir.Magnitude > 1.2 then
        local targetVelocity = horizontalDir.Unit * Config.MoveSpeed
        pcall(function()
            root.AssemblyLinearVelocity = Vector3.new(targetVelocity.X, root.AssemblyLinearVelocity.Y, targetVelocity.Z)
            if hum.SeatPart and hum.SeatPart:IsA("VehicleSeat") then
                local carModel = hum.SeatPart:FindFirstAncestorOfClass("Model")
                local primary = carModel and carModel.PrimaryPart
                if primary and primary ~= root then
                    primary.AssemblyLinearVelocity = Vector3.new(targetVelocity.X, primary.AssemblyLinearVelocity.Y, targetVelocity.Z)
                end
            end
        end)
    end
end)

-- ==============================================================================
-- TECLAS T / 9 / 0 (del V7)
-- ==============================================================================
UserInputService.InputBegan:Connect(function(input, gameProcessed)
    if gameProcessed then return end
    if input.KeyCode == Enum.KeyCode.T then
        fixTargetFromMouse()
    elseif input.KeyCode == Enum.KeyCode.Nine or input.KeyCode.KeypadNine then
        pauseZigzag()
    elseif input.KeyCode == Enum.KeyCode.Zero or input.KeyCode.KeypadZero then
        clearTarget("tecla 0", true)
    end
end)

-- ==============================================================================
-- GUI NATIVA (sin Fluent)
-- ==============================================================================
local guiParent = (gethui and gethui()) or CoreGui:FindFirstChild("RobloxGui") or lp:WaitForChild("PlayerGui")
local oldGui = guiParent:FindFirstChild("ZigzagObjetivoGui")
if oldGui then oldGui:Destroy() end

local gui = Instance.new("ScreenGui")
gui.Name = "ZigzagObjetivoGui"
gui.ResetOnSpawn = false
gui.Parent = guiParent

local frame = Instance.new("Frame")
frame.Size = UDim2.fromOffset(330, 372)
frame.Position = UDim2.new(0.5, -165, 0.5, -186)
frame.BackgroundColor3 = Color3.fromRGB(24, 26, 30)
frame.BorderSizePixel = 0
frame.Active = true
frame.Draggable = true
frame.Parent = gui
local frameCorner = Instance.new("UICorner")
frameCorner.CornerRadius = UDim.new(0, 10)
frameCorner.Parent = frame

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, 0, 0, 32)
title.BackgroundTransparency = 1
title.Text = "🎯 ZIGZAG OBJETIVO V1  [T] fijar · [9] pausa · [0] limpiar"
title.TextColor3 = Color3.fromRGB(255, 255, 255)
title.Font = Enum.Font.GothamBold
title.TextSize = 13
title.Parent = frame

statusLabel = Instance.new("TextLabel")
statusLabel.Size = UDim2.new(1, -20, 0, 44)
statusLabel.Position = UDim2.fromOffset(10, 34)
statusLabel.BackgroundTransparency = 1
statusLabel.Text = "Sin objetivo. Apunta a un zombie especial y pulsa [T]."
statusLabel.TextColor3 = Color3.fromRGB(190, 198, 208)
statusLabel.Font = Enum.Font.Gotham
statusLabel.TextSize = 13
statusLabel.TextWrapped = true
statusLabel.TextYAlignment = Enum.TextYAlignment.Top
statusLabel.Parent = frame

local function makeBtn(text, x, y, w, h, color, parent)
    local b = Instance.new("TextButton")
    b.Size = UDim2.fromOffset(w, h)
    b.Position = UDim2.fromOffset(x, y)
    b.BackgroundColor3 = color
    b.Text = text
    b.TextColor3 = Color3.fromRGB(255, 255, 255)
    b.Font = Enum.Font.GothamBold
    b.TextSize = 12
    b.BorderSizePixel = 0
    b.Parent = parent or frame
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, 7)
    c.Parent = b
    return b
end

-- Botones de patron (2 columnas x 3 filas)
for i, name in ipairs(PATTERNS) do
    local col = (i - 1) % 2
    local row = math.floor((i - 1) / 2)
    local btn = makeBtn(name, 10 + col * 158, 82 + row * 38, 152, 32, Color3.fromRGB(55, 62, 75))
    patternButtons[name] = btn
    btn.MouseButton1Click:Connect(function()
        Config.AttackMode = name
        lastSwitch = tick()
        currentStep = 1
        logLine("Patron cambiado a: " .. name)
        refreshGui()
    end)
end

-- Velocidad / amplitud con - y +
speedLabel = Instance.new("TextLabel")
speedLabel.Size = UDim2.fromOffset(170, 30)
speedLabel.Position = UDim2.fromOffset(10, 200)
speedLabel.BackgroundTransparency = 1
speedLabel.TextColor3 = Color3.fromRGB(230, 235, 240)
speedLabel.Font = Enum.Font.GothamBold
speedLabel.TextSize = 13
speedLabel.TextXAlignment = Enum.TextXAlignment.Left
speedLabel.Parent = frame

ampLabel = Instance.new("TextLabel")
ampLabel.Size = UDim2.fromOffset(170, 30)
ampLabel.Position = UDim2.fromOffset(10, 236)
ampLabel.BackgroundTransparency = 1
ampLabel.TextColor3 = Color3.fromRGB(230, 235, 240)
ampLabel.Font = Enum.Font.GothamBold
ampLabel.TextSize = 13
ampLabel.TextXAlignment = Enum.TextXAlignment.Left
ampLabel.Parent = frame

local speedMinus = makeBtn("−", 190, 200, 58, 30, Color3.fromRGB(60, 70, 90))
local speedPlus = makeBtn("+", 256, 200, 58, 30, Color3.fromRGB(60, 70, 90))
local ampMinus = makeBtn("−", 190, 236, 58, 30, Color3.fromRGB(60, 70, 90))
local ampPlus = makeBtn("+", 256, 236, 58, 30, Color3.fromRGB(60, 70, 90))

speedMinus.MouseButton1Click:Connect(function()
    Config.MoveSpeed = math.clamp(Config.MoveSpeed - 10, 30, 180)
    refreshGui()
end)
speedPlus.MouseButton1Click:Connect(function()
    Config.MoveSpeed = math.clamp(Config.MoveSpeed + 10, 30, 180)
    refreshGui()
end)
ampMinus.MouseButton1Click:Connect(function()
    Config.LateralDist = math.clamp(Config.LateralDist - 5, 8, 60)
    refreshGui()
end)
ampPlus.MouseButton1Click:Connect(function()
    Config.LateralDist = math.clamp(Config.LateralDist + 5, 8, 60)
    refreshGui()
end)

-- Acciones
local fixBtn = makeBtn("🎯 FIJAR [T]", 10, 276, 100, 36, Color3.fromRGB(40, 130, 80))
local pauseBtn = makeBtn("⏸ PAUSA [9]", 116, 276, 100, 36, Color3.fromRGB(150, 110, 30))
local clearBtn = makeBtn("🧹 LIMPIAR [0]", 222, 276, 98, 36, Color3.fromRGB(60, 70, 90))
local stopBtn = makeBtn("🛑 STOP", 10, 320, 152, 38, Color3.fromRGB(180, 40, 40))
local copyBtn = makeBtn("📋 COPIAR DATOS", 168, 320, 152, 38, Color3.fromRGB(40, 100, 160))

fixBtn.MouseButton1Click:Connect(fixTargetFromMouse)
pauseBtn.MouseButton1Click:Connect(pauseZigzag)
clearBtn.MouseButton1Click:Connect(function() clearTarget("boton limpiar", true) end)
stopBtn.MouseButton1Click:Connect(function()
    logLine("STOP de emergencia pulsado.")
    clearTarget("STOP emergencia", true)
end)
copyBtn.MouseButton1Click:Connect(function()
    local data = table.concat(LogLines, "\n")
    if data == "" then data = "(sin datos todavia: fija un objetivo con [T])" end
    if setclipboard then
        setclipboard(data)
    elseif toclipboard then
        toclipboard(data)
    end
    setStatus(string.format("✅ Datos copiados (%d lineas). Pegamelos en el chat.", #LogLines))
end)

refreshGui()
logLine("Zigzag Objetivo V1 cargado. Patron=" .. Config.AttackMode
    .. " velocidad=" .. tostring(Config.MoveSpeed)
    .. " amplitud=" .. tostring(Config.LateralDist))

-- ==============================================================================
-- ESTADO EN VIVO + MUESTREO DE SALUD AL LOGGER
-- ==============================================================================
task.spawn(function()
    local lastSample = 0
    while gui.Parent do
        task.wait(0.25)
        pcall(function()
            if CurrentTarget and CurrentTarget.Parent then
                local char = lp.Character
                local root = char and (char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Torso"))
                local pos = getTargetFrame(CurrentTarget)
                local dist = (root and pos) and math.floor((pos - root.Position).Magnitude) or -1
                local hp, maxHp = getTargetHealth(CurrentTarget)
                if hp ~= nil and hp > 0 then targetWasAlive = true end
                local hpText = hp ~= nil
                    and string.format("%.0f%s", hp, maxHp ~= nil and ("/" .. string.format("%.0f", maxHp)) or "")
                    or "?"
                setStatus(string.format("%s %s | dist %d studs | salud %s | %s",
                    Config.Enabled and "🎯" or "⏸", CurrentTarget.Name, dist, hpText, Config.AttackMode))

                -- Muestra de salud cada 2s (o si cambio mucho) para el logger
                if tick() - lastSample >= 2 then
                    lastSample = tick()
                    if hp ~= nil and hp ~= lastHealthLogged then
                        lastHealthLogged = hp
                        logLine(string.format("  %s salud=%s dist=%d patron=%s activo=%s",
                            CurrentTarget.Name, hpText, dist, Config.AttackMode, tostring(Config.Enabled)))
                    end
                end
            end
        end)
    end
end)
