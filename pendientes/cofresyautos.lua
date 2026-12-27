-- ==============================================================================
-- COFRES Y AUTOS V1 (PENDIENTE DE PROBAR EN JUEGO)
-- Base: cofres.lua (CHEST & LOOT ROAMER V5.2) + detectorauto.lua (deteccion
-- Truck) + chatarrero.lua repairCarWithHammer + saltar.lua getTruckHealth.
--
-- Que hace:
--   * Vuela patrullando y saquea cofres cerrados (omite abiertos y la base).
--   * Si detecta un Truck DESTRUIDO cerca, se desvia, se acerca y trata de
--     repararlo/desbloquearlo UNA sola vez por visita:
--       1) prompt(s) habilitado(s) del truck de reparar/desbloquear/usar
--       2) Repair Hammer (swap + RemoteEvent "Repair" + Activate)
--   * Truck sano o ya suyo: NO se marca, NO se le pone sombra/highlight y
--     no se vuelve a visitar para desbloquear.
--   * Si falla (ej. no alcanza la chatarra): NO entra en bucle. Ese truck
--     queda en cooldown largo (10 min por defecto) y sigue con los cofres;
--     vuelve mas rato, cuando quizas ya tenga mas chatarra.
--   * Registrador con boton COPIAR DATOS (regla de lincoln): datos del
--     truck, prompts, salud, atributos, chatarra detectable y resultado.
-- GUI nativa, sin Fluent. Todo con pcall y timeouts: sin bucles infinitos.
-- ==============================================================================

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local CoreGui = game:GetService("CoreGui")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local lp = Players.LocalPlayer

local BaseCenter = Vector3.new(0, 0, 0)
local BASE_SAFE_RADIUS = 145 -- Radio de la base donde NO tocara nada

local Config = {
    FlySpeed = 170,
    ChestWaitTime = 1.0,
    MapBoundaryRadius = 1250,
    NearbyRadarRadius = 350,     -- radio para desviarse a un cofre
    TruckScanRadius = 800,       -- radio para desviarse a un truck destruido
    TruckRetryCooldown = 600,    -- 10 min sin reintentar el mismo truck
    TruckAttemptSeconds = 4,     -- maximo martillando por visita
    DestroyedRatio = 0.05,       -- vida <= 5% = destruido
    RepairedRatio = 0.20,        -- vida > 20% y sin Dead = reparado
}

local State = {
    Running = false,
    Paused = false,
    NoclipEnabled = false,
    ReturningToBase = false,
    ChestsEnabled = true,
    TrucksEnabled = true,
    CurrentStatus = "Inactivo",
    PatrolStep = 1,
    TotalChestsLooted = 0,
    TotalTrucksRepaired = 0,
    TotalTruckAttempts = 0,
}

-- Eliminar desenfoques previos (como cofres.lua)
pcall(function()
    for _, obj in ipairs(Lighting:GetChildren()) do
        if obj:IsA("BlurEffect") then obj:Destroy() end
    end
end)

-- ==============================================================================
-- REGISTRADOR (con boton COPIAR DATOS en la GUI)
-- ==============================================================================
local LogLines = {}
local MAX_LOG_LINES = 400

local function log(fmt, ...)
    local ok, msg = pcall(string.format, fmt, ...)
    if not ok then msg = tostring(fmt) end
    local line = string.format("[%s] %s", os.date("%H:%M:%S"), msg)
    table.insert(LogLines, line)
    if #LogLines > MAX_LOG_LINES then
        table.remove(LogLines, 1)
    end
    print("[CofresYAutos] " .. line)
end

local function logHeader()
    log("=== COFRES Y AUTOS V1 ===")
    log("Jugador: %s | cooldown truck=%ds | radio truck=%d | radio cofre=%d",
        lp.Name, Config.TruckRetryCooldown, Config.TruckScanRadius, Config.NearbyRadarRadius)
end

local function attrsText(obj)
    local parts = {}
    local ok, attrs = pcall(function() return obj:GetAttributes() end)
    if ok and attrs then
        for k, v in pairs(attrs) do
            table.insert(parts, tostring(k) .. "=" .. tostring(v))
        end
        table.sort(parts)
    end
    if #parts == 0 then return "(sin atributos)" end
    return table.concat(parts, ", ")
end

-- Chatarra detectable: leaderstats, atributos del jugador e inventario.
-- NO sabemos el costo exacto de desbloqueo: esto solo registra lo que haya.
local function scrapSnapshot()
    local found = {}
    pcall(function()
        local ls = lp:FindFirstChild("leaderstats")
        if ls then
            for _, v in ipairs(ls:GetDescendants()) do
                if v:IsA("ValueBase") then
                    table.insert(found, string.format("leaderstats.%s=%s", v.Name, tostring(v.Value)))
                end
            end
        end
    end)
    pcall(function()
        for k, v in pairs(lp:GetAttributes()) do
            local kl = tostring(k):lower()
            if kl:find("scrap") or kl:find("chatarra") or kl:find("metal") or kl:find("resource") then
                table.insert(found, string.format("attr.%s=%s", tostring(k), tostring(v)))
            end
        end
    end)
    pcall(function()
        local counts = {}
        local function scanTools(container)
            if not container then return end
            for _, t in ipairs(container:GetChildren()) do
                if t:IsA("Tool") then
                    local n = t.Name:lower()
                    if n:find("scrap") or n:find("chatarra") or n:find("metal") then
                        counts[t.Name] = (counts[t.Name] or 0) + 1
                    end
                end
            end
        end
        scanTools(lp:FindFirstChild("Backpack"))
        scanTools(lp.Character)
        for name, c in pairs(counts) do
            table.insert(found, string.format("inventario '%s' x%d", name, c))
        end
    end)
    if #found == 0 then return "(sin valores de chatarra detectables)" end
    return table.concat(found, " | ")
end

-- ==============================================================================
-- FISICAS DE VUELO Y NOCLIP (de cofres.lua)
-- ==============================================================================
local function getRootPart()
    local char = lp.Character
    return char and (char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Torso"))
end

local function getHumanoid()
    local char = lp.Character
    return char and char:FindFirstChildOfClass("Humanoid")
end

local colisionesOriginales={}
local function guardarColisiones()
    local char=lp.Character
    if char then for _,p in ipairs(char:GetDescendants()) do if p:IsA("BasePart") and colisionesOriginales[p]==nil then colisionesOriginales[p]=p.CanCollide end end end
end
local function restoreCollisions()
    for p,valor in pairs(colisionesOriginales) do if p.Parent then p.CanCollide=valor end end
end

local function removeAllModifications()
    local root = getRootPart()
    local char = lp.Character
    if root then
        for _, obj in ipairs(root:GetChildren()) do
            if obj.Name == "CofresAutosBP" or obj.Name == "CofresAutosBG"
                or obj:IsA("BodyPosition") or obj:IsA("BodyGyro") or obj:IsA("BodyVelocity") then
                pcall(function() obj:Destroy() end)
            end
        end
        root.AssemblyLinearVelocity = Vector3.zero
        root.AssemblyAngularVelocity = Vector3.zero
    end
    if char then
        local hum = char:FindFirstChildOfClass("Humanoid")
        if hum then
            hum.PlatformStand = false
            pcall(function() hum:ChangeState(Enum.HumanoidStateType.Freefall) end)
        end
    end
    restoreCollisions()
end

RunService.Stepped:Connect(function()
    if State.Running and not State.Paused and State.NoclipEnabled then guardarColisiones()
        local char = lp.Character
        if char then
            for _, p in ipairs(char:GetDescendants()) do
                if p:IsA("BasePart") then p.CanCollide = false end
            end
        end
    end
end)

RunService.RenderStepped:Connect(function()
    pcall(function() UserInputService.MouseIconEnabled = true end)
end)

local function getOrCreatePhysics(root, initialPos)
    local bodyPos = root:FindFirstChild("CofresAutosBP")
    if not bodyPos then
        bodyPos = Instance.new("BodyPosition")
        bodyPos.Name = "CofresAutosBP"
        bodyPos.MaxForce = Vector3.new(1e6, math.huge, 1e6)
        bodyPos.P = 28000
        bodyPos.D = 900
        bodyPos.Position = initialPos or root.Position
        bodyPos.Parent = root
    end
    local bodyGyro = root:FindFirstChild("CofresAutosBG")
    if not bodyGyro then
        bodyGyro = Instance.new("BodyGyro")
        bodyGyro.Name = "CofresAutosBG"
        bodyGyro.MaxTorque = Vector3.new(1e6, 1e6, 1e6)
        bodyGyro.CFrame = root.CFrame
        bodyGyro.Parent = root
    end
    return bodyPos, bodyGyro
end

local function secureFlightStart()
    local root = getRootPart()
    if not root then return false end
    root.AssemblyLinearVelocity = Vector3.zero
    local bodyPos = getOrCreatePhysics(root, root.Position + Vector3.new(0, 3, 0))
    bodyPos.Position = root.Position + Vector3.new(0, 3, 0)
    task.wait(0.15)
    return true
end

local function flyMoveTo3D(targetPos, speed, stopDistance)
    stopDistance = stopDistance or 3.2
    local root = getRootPart()
    if not root then return false end

    local finalDest = targetPos + Vector3.new(0, 2.2, 0)
    local bodyPos = getOrCreatePhysics(root, root.Position)
    local timeout = tick() + 25
    local lastPos = root.Position
    local stuckCounter = 0

    while State.Running and tick() < timeout do
        RunService.Heartbeat:Wait()
        while State.Running and State.Paused do
            bodyPos.Position = root.Position
            task.wait(0.2)
        end
        if not State.Running then break end

        local diff = finalDest - root.Position
        local dist = diff.Magnitude
        if dist <= stopDistance then
            bodyPos.Position = finalDest
            return true
        end

        if (root.Position - lastPos).Magnitude < 0.25 then
            stuckCounter = stuckCounter + 1
            if stuckCounter >= 25 then
                bodyPos.Position = root.Position + Vector3.new(0, 4, 0)
                stuckCounter = 0
            end
        else
            stuckCounter = 0
            lastPos = root.Position
        end

        local nextStep = root.Position + (diff.Unit * (speed * 0.1))
        bodyPos.Position = nextStep
    end

    if bodyPos and bodyPos.Parent then bodyPos.Position = finalDest end
    return false
end

local function isInsideBase(pos)
    local horiz = Vector3.new(pos.X - BaseCenter.X, 0, pos.Z - BaseCenter.Z)
    return horiz.Magnitude <= BASE_SAFE_RADIUS
end

-- ==============================================================================
-- COFRES (de cofres.lua: omite abiertos y omite la base)
-- ==============================================================================
local KnownChests = {}
local VisitedChests = {}

local function chestPart(obj)
    if obj:IsA("BasePart") then return obj end
    return obj.PrimaryPart or obj:FindFirstChildWhichIsA("BasePart")
end

local function isChestModel(obj)
    if not (obj:IsA("Model") or obj:IsA("BasePart")) then return false end
    if lp.Character and (obj == lp.Character or obj:IsDescendantOf(lp.Character)) then return false end

    local part = chestPart(obj)
    if part and isInsideBase(part.Position) then return false end

    if obj:GetAttribute("Open") == true
        or obj:GetAttribute("Opened") == true
        or obj:GetAttribute("Looted") == true
        or obj:GetAttribute("Empty") == true then
        return false
    end

    local prompt = obj:FindFirstChildOfClass("ProximityPrompt")
        or obj:FindFirstChildWhichIsA("ProximityPrompt", true)
    if prompt then
        if not prompt.Enabled then return false end
        local text = ((prompt.ObjectText or "") .. " " .. (prompt.ActionText or "")):lower()
        if text:find("open") or text:find("abrir") or text:find("crate") or text:find("chest") then
            return true
        end
    end

    if obj:GetAttribute("Crate") == true then return true end
    if obj.Parent and obj.Parent.Name == "Crates" then return true end
    return false
end

local function registerChest(item)
    if not item or not item.Parent then return end
    local ok, isChest = pcall(isChestModel, item)
    if ok and isChest and not KnownChests[item] then
        local part = chestPart(item)
        if part and not isInsideBase(part.Position) then
            KnownChests[item] = { Instance = item, Part = part, Name = item.Name }
        end
    end
end

local function scanLoadedChests()
    local mapFolder = workspace:FindFirstChild("Map")
    local cratesFolder = mapFolder and mapFolder:FindFirstChild("Crates")
    if cratesFolder then
        for _, c in ipairs(cratesFolder:GetChildren()) do registerChest(c) end
    end
    for _, container in ipairs({workspace:FindFirstChild("Structures"), mapFolder}) do
        if container then
            for _, desc in ipairs(container:GetChildren()) do
                registerChest(desc)
            end
        end
    end
end

task.spawn(function()
    local mapFolder = workspace:FindFirstChild("Map")
    local cratesFolder = mapFolder and mapFolder:FindFirstChild("Crates")
    if cratesFolder then
        cratesFolder.ChildAdded:Connect(registerChest)
        for _, c in ipairs(cratesFolder:GetChildren()) do registerChest(c) end
    end
    workspace.DescendantAdded:Connect(function(desc)
        if desc.Parent and desc.Parent.Name == "Crates" then
            registerChest(desc)
        elseif desc:IsA("Model") then
            registerChest(desc)
        end
    end)
end)

local function getNearestUnvisitedChest(currentPos, maxDist)
    local best, shortest = nil, maxDist
    for inst, data in pairs(KnownChests) do
        if inst and inst.Parent and not VisitedChests[inst] then
            local ok, isChest = pcall(isChestModel, inst)
            if ok and isChest then
                local part = data.Part
                if part and part.Parent and not isInsideBase(part.Position) then
                    local d = (part.Position - currentPos).Magnitude
                    if d <= shortest then
                        shortest = d
                        best = { Instance = inst, Part = part, Pos = part.Position, Name = data.Name, Dist = d }
                    end
                else
                    KnownChests[inst] = nil
                end
            else
                VisitedChests[inst] = true -- ya abierto: no volver
            end
        end
    end
    return best
end

-- Disparar un prompt una vez, con cuidado (restaura sus valores).
local function firePromptOnce(prompt)
    if not prompt or not prompt:IsA("ProximityPrompt") or not prompt.Enabled then
        return false
    end
    local oldHold = prompt.HoldDuration
    local oldLos = prompt.RequiresLineOfSight
    local oldDist = prompt.MaxActivationDistance
    local fired = false
    pcall(function()
        prompt.HoldDuration = 0
        prompt.RequiresLineOfSight = false
        prompt.MaxActivationDistance = math.max(oldDist, 30)
        if fireproximityprompt then
            fireproximityprompt(prompt)
            fired = true
        end
    end)
    pcall(function()
        prompt.HoldDuration = oldHold
        prompt.RequiresLineOfSight = oldLos
        prompt.MaxActivationDistance = oldDist
    end)
    return fired
end

local function lootChest(chest)
    State.CurrentStatus = string.format("📦 Cofre cerrado a %d studs: '%s'", math.floor(chest.Dist), chest.Name)
    flyMoveTo3D(chest.Pos, Config.FlySpeed, 3.5)
    if not State.Running or State.Paused or State.ReturningToBase then return end

    State.CurrentStatus = string.format("Rebuscando '%s'...", chest.Name)
    local prompt = chest.Instance:FindFirstChildOfClass("ProximityPrompt")
        or chest.Instance:FindFirstChildWhichIsA("ProximityPrompt", true)
    if prompt and prompt.Enabled then
        firePromptOnce(prompt)
    end
    task.wait(Config.ChestWaitTime)
    VisitedChests[chest.Instance] = true
    State.TotalChestsLooted = State.TotalChestsLooted + 1
    log("Cofre saqueado: '%s' en %s (total %d)", chest.Name, tostring(chest.Pos), State.TotalChestsLooted)
end

-- Waypoints de patrulla (de cofres.lua)
local function getEffectiveMapRadius()
    local rawRadius = workspace:GetAttribute("MapRadius") or workspace:GetAttribute("WorldRadius")
    if rawRadius and type(rawRadius) == "number" then
        if rawRadius < 100 then
            return math.clamp(rawRadius * 32, 700, 2200)
        else
            return math.clamp(rawRadius, 700, 2500)
        end
    end
    return Config.MapBoundaryRadius
end

local function buildExplorationWaypoints()
    local maxRadius = getEffectiveMapRadius()
    local gen = workspace:FindFirstChild("Generator") or workspace:FindFirstChild("Center")
    local center = (gen and gen:IsA("BasePart") and gen.Position) or BaseCenter
    local waypoints = {}
    local rMid = math.max(BASE_SAFE_RADIUS + 80, maxRadius * 0.55)
    for angle = 0, 315, 45 do
        local rad = math.rad(angle)
        table.insert(waypoints, Vector3.new(center.X + math.cos(rad) * maxRadius, 18, center.Z + math.sin(rad) * maxRadius))
    end
    for angle = 22.5, 337.5, 45 do
        local rad = math.rad(angle)
        table.insert(waypoints, Vector3.new(center.X + math.cos(rad) * rMid, 18, center.Z + math.sin(rad) * rMid))
    end
    return waypoints
end

-- ==============================================================================
-- TRUCKS: salud (saltar.lua getTruckHealth) y registro persistente
-- (detectorauto.lua: Model "truck", ancla DriveSeat, dedupe por posicion)
-- ==============================================================================
local function getTruckHealth(truck)
    if not truck then return 2500, 2500, 1.0, "Sin auto" end
    local foundHP, foundMax = nil, nil
    local src = "Desconocido"

    local config = truck:FindFirstChild("Configuration", true) or truck:FindFirstChild("Config", true)
    if config then
        local h = config:GetAttribute("Health") or config:GetAttribute("HP")
        local mh = config:GetAttribute("MaxHealth") or config:GetAttribute("MaxHP")
        if type(h) == "number" then foundHP = h; src = "Config.Attr" end
        if type(mh) == "number" then foundMax = mh end
        if not foundHP then
            local vH = config:FindFirstChild("Health") or config:FindFirstChild("HP")
            if vH and vH:IsA("ValueBase") then foundHP = vH.Value; src = "Config.Value" end
            local vM = config:FindFirstChild("MaxHealth") or config:FindFirstChild("MaxHP")
            if vM and vM:IsA("ValueBase") then foundMax = vM.Value end
        end
    end

    if not foundHP then
        for _, obj in ipairs({truck, truck.PrimaryPart}) do
            if obj then
                for _, attr in ipairs({"Health", "HP", "Durability", "Vida"}) do
                    local val = obj:GetAttribute(attr)
                    if type(val) == "number" then
                        foundHP = val
                        foundMax = obj:GetAttribute("Max" .. attr) or 2500
                        src = "Model.Attr"
                        break
                    end
                end
            end
            if foundHP then break end
        end
    end

    if not foundHP then
        for _, desc in ipairs(truck:GetDescendants()) do
            if desc:IsA("NumberValue") or desc:IsA("IntValue") then
                local n = desc.Name:lower()
                if n == "health" or n == "hp" or n == "durability" then
                    foundHP = desc.Value
                    src = "Descendant.Value"
                    break
                end
            end
        end
    end

    if not foundHP then
        local mock = truck:FindFirstChild("MockHumanoid", true) or truck:FindFirstChildOfClass("Humanoid")
        if mock then
            foundHP = mock:GetAttribute("Health") or (mock:IsA("Humanoid") and mock.Health)
            foundMax = mock:GetAttribute("MaxHealth") or (mock:IsA("Humanoid") and mock.MaxHealth)
            if foundHP then src = "MockHumanoid" end
        end
    end

    foundMax = foundMax or 2500
    foundHP = foundHP or foundMax
    local ratio = (foundMax > 0) and (foundHP / foundMax) or 1.0
    return foundHP, foundMax, ratio, src
end

-- Destruido SOLO con evidencia: atributo Dead o vida casi cero conocida.
-- Si la salud es desconocida y no hay Dead, se trata como sano (no tocar).
local function isTruckDestroyed(truck)
    if not truck then return false, "sin truck" end
    if truck:GetAttribute("Dead") == true then
        return true, "Dead=true"
    end
    local hp, maxHp, ratio, src = getTruckHealth(truck)
    if src ~= "Desconocido" and (hp <= 0 or ratio <= Config.DestroyedRatio) then
        return true, string.format("vida %s/%s (%s)", tostring(hp), tostring(maxHp), src)
    end
    return false, string.format("vida %s/%s (%s)", tostring(hp), tostring(maxHp), src)
end

-- Registro persistente: sobrevive al streaming (clave por posicion cercana).
-- state: "unknown" | "fine" (sano/suyo, ignorar) | "done" (reparado)
--        | "cooldown" (fallo, reintentar despues de cooldownUntil)
local TruckRegistry = {}

local function truckAnchor(model)
    return model:FindFirstChild("DriveSeat") or model.PrimaryPart
        or model:FindFirstChildWhichIsA("BasePart")
end

local function registerTruck(model)
    if not model or not model:IsA("Model") then return nil end
    if model.Name:lower() ~= "truck" then return nil end
    local anchor = truckAnchor(model)
    if not anchor then return nil end
    if isInsideBase(anchor.Position) then return nil end -- los de la base son suyos

    for _, entry in ipairs(TruckRegistry) do
        if entry.Model == model or (entry.LastPos - anchor.Position).Magnitude < 15 then
            entry.Model = model
            entry.Anchor = anchor
            entry.LastPos = anchor.Position
            return entry
        end
    end

    local entry = {
        Id = #TruckRegistry + 1,
        Model = model,
        Anchor = anchor,
        LastPos = anchor.Position,
        State = "unknown",
        Attempts = 0,
        CooldownUntil = 0,
        LoggedUnknown = false,
    }
    table.insert(TruckRegistry, entry)
    local destroyed, why = isTruckDestroyed(model)
    log("Truck #%d detectado en %s | destruido=%s (%s) | attrs: %s",
        entry.Id, tostring(anchor.Position), tostring(destroyed), why, attrsText(model))
    return entry
end

local function scanTrucks(fullScan)
    local structFolder = workspace:FindFirstChild("Structures")
    if structFolder then
        for _, child in ipairs(structFolder:GetChildren()) do
            pcall(registerTruck, child)
        end
    end
    if fullScan then
        -- Escaneo amplio una sola vez al cargar / manual: modelos truck cargados.
        pcall(function()
            for _, desc in ipairs(workspace:GetDescendants()) do
                if desc:IsA("Model") and desc.Name:lower() == "truck" then
                    registerTruck(desc)
                end
            end
        end)
    end
end

task.spawn(function()
    scanTrucks(true)
    workspace.DescendantAdded:Connect(function(desc)
        if desc:IsA("Model") and desc.Name:lower() == "truck" then
            task.wait(0.2)
            pcall(registerTruck, desc)
        elseif desc:IsA("VehicleSeat") and desc.Name == "DriveSeat" then
            task.wait(0.2)
            local parentModel = desc:FindFirstAncestorOfClass("Model")
            if parentModel then pcall(registerTruck, parentModel) end
        end
    end)
end)

-- Truck destruido mas cercano que toque intentar ahora (sin cooldown).
local function getNearestDestroyedTruck(currentPos, maxDist)
    local best, shortest = nil, maxDist
    local now = tick()
    for _, entry in ipairs(TruckRegistry) do
        if entry.State ~= "fine" and entry.State ~= "done" then
            if entry.State ~= "cooldown" or now >= entry.CooldownUntil then
                local model, anchor = entry.Model, entry.Anchor
                if model and model.Parent and anchor and anchor.Parent then
                    entry.LastPos = anchor.Position
                    if not isInsideBase(anchor.Position) then
                        local destroyed, why = isTruckDestroyed(model)
                        if destroyed then
                            local d = (anchor.Position - currentPos).Magnitude
                            if d <= shortest then
                                shortest = d
                                best = { Entry = entry, Model = model, Anchor = anchor, Pos = anchor.Position, Dist = d, Why = why }
                            end
                        elseif entry.State == "unknown" then
                            -- Sano o ya suyo: ignorar para siempre, sin marca.
                            entry.State = "fine"
                            log("Truck #%d sano/suyo (%s): se ignora, sin marca.", entry.Id, why)
                        end
                    end
                end
            end
        end
    end
    return best
end

-- ==============================================================================
-- REPARAR / DESBLOQUEAR TRUCK DESTRUIDO (un intento por visita, sin bucle)
-- ==============================================================================
local function logTruckSnapshot(entry, model, anchor, label)
    local hp, maxHp, ratio, src = getTruckHealth(model)
    log("--- Truck #%d %s ---", entry.Id, label)
    log("Nombre: %s | ruta: %s | posicion: %s", model.Name, model:GetFullName(), tostring(anchor.Position))
    log("Vida: %s/%s (%.0f%%, fuente %s) | Dead=%s | intentos previos=%d",
        tostring(hp), tostring(maxHp), ratio * 100, src,
        tostring(model:GetAttribute("Dead")), entry.Attempts)
    log("Atributos modelo: %s", attrsText(model))
    local config = model:FindFirstChild("Configuration", true) or model:FindFirstChild("Config", true)
    if config then
        log("Atributos %s: %s", config.Name, attrsText(config))
    end
    local seat = model:FindFirstChild("DriveSeat")
    if seat then
        log("DriveSeat: Occupant=%s | attrs: %s",
            tostring(seat.Occupant and seat.Occupant.Parent and seat.Occupant.Parent.Name or nil),
            attrsText(seat))
    end
    local promptCount = 0
    for _, desc in ipairs(model:GetDescendants()) do
        if desc:IsA("ProximityPrompt") then
            promptCount = promptCount + 1
            log("Prompt: Object='%s' Action='%s' Enabled=%s Hold=%.1f Dist=%s | padre=%s (%s)",
                tostring(desc.ObjectText), tostring(desc.ActionText), tostring(desc.Enabled),
                desc.HoldDuration, tostring(desc.MaxActivationDistance),
                desc.Parent and desc.Parent:GetFullName() or "?",
                desc.Parent and desc.Parent.ClassName or "?")
        end
    end
    if promptCount == 0 then log("Prompts: ninguno en el truck") end
    log("Chatarra detectable: %s", scrapSnapshot())
end

-- Prompts del truck que parezcan reparar/desbloquear/usar.
-- Se excluyen los de sentarse/manejar (DriveSeat) para no subirse al truck.
local function getTruckActionPrompts(model)
    local result = {}
    for _, desc in ipairs(model:GetDescendants()) do
        if desc:IsA("ProximityPrompt") and desc.Enabled then
            local text = ((desc.ObjectText or "") .. " " .. (desc.ActionText or "")):lower()
            local parentName = desc.Parent and desc.Parent.Name:lower() or ""
            local isSeat = parentName:find("seat") or text:find("sit") or text:find("drive")
                or text:find("sentar") or text:find("manejar") or text:find("enter")
            local isAction = text:find("repair") or text:find("repar")
                or text:find("unlock") or text:find("desbloq")
                or text:find("fix") or text:find("use") or text:find("usar")
                or text:find("build") or text:find("construir")
            if isAction and not isSeat then
                table.insert(result, desc)
            end
        end
    end
    return result
end

-- Martillo de reparacion (chatarrero.lua repairCarWithHammer, acotado en tiempo)
local function repairWithHammer(model)
    local char = lp.Character
    local hum = getHumanoid()
    local bp = lp:FindFirstChild("Backpack")
    if not char or not hum or not bp then
        log("Martillo: sin personaje/humanoid/mochila")
        return false
    end
    local hammer = char:FindFirstChild("Repair Hammer") or bp:FindFirstChild("Repair Hammer")
    if not hammer then
        log("Martillo: sin 'Repair Hammer' en inventario")
        return false
    end

    local previousTool = char:FindFirstChildOfClass("Tool")
    local deadline = tick() + Config.TruckAttemptSeconds
    local swings = 0
    while State.Running and tick() < deadline do
        local destroyed = isTruckDestroyed(model)
        if not destroyed then break end
        local repairEvent = hammer:FindFirstChild("Repair")
        if repairEvent and repairEvent:IsA("RemoteEvent") then
            pcall(function() repairEvent:FireServer() end)
        end
        if hammer.Parent == bp then
            pcall(function() hum:EquipTool(hammer) end)
            task.wait(0.04)
        end
        pcall(function() hammer:Activate() end)
        swings = swings + 1
        task.wait(0.15)
    end
    log("Martillo: %d golpes en el intento", swings)

    if previousTool and previousTool ~= hammer and previousTool.Parent == bp then
        pcall(function() hum:EquipTool(previousTool) end)
    end
    return true
end

local function truckNowRepaired(model)
    if model:GetAttribute("Dead") == true then return false end
    local _, _, ratio, src = getTruckHealth(model)
    if src == "Desconocido" then
        -- Sin lectura de vida: si ya no hay prompt de accion habilitado,
        -- probablemente quedo desbloqueado.
        return #getTruckActionPrompts(model) == 0
    end
    return ratio > Config.RepairedRatio
end

-- UNA visita = UN intento. Si falla: cooldown largo y a seguir con cofres.
local function attemptTruckRepair(target)
    local entry, model, anchor = target.Entry, target.Model, target.Anchor
    entry.Attempts = entry.Attempts + 1
    State.TotalTruckAttempts = State.TotalTruckAttempts + 1
    State.CurrentStatus = string.format("🚚 Truck destruido #%d a %d studs: yendo a reparar...",
        entry.Id, math.floor(target.Dist))
    log("Desvio a truck #%d destruido (%s), intento %d", entry.Id, target.Why, entry.Attempts)

    -- Acercarse al costado del truck, no encima del asiento.
    local root = getRootPart()
    local approachPos = anchor.Position
    if root then
        local away = Vector3.new(root.Position.X - anchor.Position.X, 0, root.Position.Z - anchor.Position.Z)
        if away.Magnitude > 0.1 then
            approachPos = anchor.Position + away.Unit * 6
        end
    end
    flyMoveTo3D(approachPos, Config.FlySpeed, 3.0)
    if not State.Running then return end
    task.wait(0.3)

    if not model.Parent then
        log("Truck #%d desaparecio antes del intento; cooldown corto.", entry.Id)
        entry.State = "cooldown"
        entry.CooldownUntil = tick() + 60
        return
    end

    -- Re-verificar al llegar: si ya esta bien, no tocar nada.
    local stillDestroyed, whyNow = isTruckDestroyed(model)
    if not stillDestroyed then
        entry.State = "fine"
        log("Truck #%d ya esta bien al llegar (%s): se ignora, sin marca.", entry.Id, whyNow)
        return
    end

    logTruckSnapshot(entry, model, anchor, "ANTES del intento")
    State.CurrentStatus = string.format("🔧 Reparando truck #%d (intento %d)...", entry.Id, entry.Attempts)

    -- 1) Prompts de reparar/desbloquear/usar: una vez cada uno, maximo 3.
    local prompts = getTruckActionPrompts(model)
    log("Prompts de accion habilitados: %d", #prompts)
    for i, prompt in ipairs(prompts) do
        if i > 3 or not State.Running then break end
        local fired = firePromptOnce(prompt)
        log("Prompt disparado: Object='%s' Action='%s' fired=%s",
            tostring(prompt.ObjectText), tostring(prompt.ActionText), tostring(fired))
        task.wait(0.6)
        if truckNowRepaired(model) then break end
    end

    -- 2) Repair Hammer unos segundos, solo si sigue destruido.
    if State.Running and not truckNowRepaired(model) then
        repairWithHammer(model)
    end
    task.wait(0.5)

    logTruckSnapshot(entry, model, anchor, "DESPUES del intento")

    if truckNowRepaired(model) then
        entry.State = "done"
        State.TotalTrucksRepaired = State.TotalTrucksRepaired + 1
        State.CurrentStatus = string.format("✅ Truck #%d reparado/desbloqueado. Sigo con cofres.", entry.Id)
        log("RESULTADO truck #%d: REPARADO en intento %d. No se vuelve a visitar.", entry.Id, entry.Attempts)
    else
        entry.State = "cooldown"
        entry.CooldownUntil = tick() + Config.TruckRetryCooldown
        State.CurrentStatus = string.format("⏳ Truck #%d no se pudo (¿chatarra?). Reintento en %d min; sigo con cofres.",
            entry.Id, math.floor(Config.TruckRetryCooldown / 60))
        log("RESULTADO truck #%d: FALLO en intento %d. Cooldown %ds (sin bucle). Chatarra: %s",
            entry.Id, entry.Attempts, Config.TruckRetryCooldown, scrapSnapshot())
    end
end

-- ==============================================================================
-- APAGADO / RETORNO
-- ==============================================================================
local function executeImmediateStopAndClean()
    State.Running = false
    State.Paused = false
    State.NoclipEnabled = false
    State.ReturningToBase = false
    removeAllModifications()
    State.CurrentStatus = "Detenido. Modificaciones eliminadas (personaje normal)."
    log("STOP manual. Cofres=%d trucks reparados=%d intentos=%d",
        State.TotalChestsLooted, State.TotalTrucksRepaired, State.TotalTruckAttempts)
end

local function executeReturnToBaseAndShutdown()
    if not State.Running then
        State.Running = true
        secureFlightStart()
        State.NoclipEnabled = true
    end
    State.ReturningToBase = true
    State.CurrentStatus = "🚀 Volviendo a la base..."
    flyMoveTo3D(BaseCenter + Vector3.new(0, 3.5, 0), Config.FlySpeed, 4.0)
    executeImmediateStopAndClean()
    State.CurrentStatus = "🟢 En base: todo apagado."
end

-- ==============================================================================
-- GUI NATIVA (estilo cofres.lua, sin Fluent)
-- ==============================================================================
local GuiParent = (gethui and gethui()) or CoreGui:FindFirstChild("RobloxGui") or lp:WaitForChild("PlayerGui")
local oldGui = GuiParent:FindFirstChild("CofresYAutosGui")
if oldGui then oldGui:Destroy() end

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "CofresYAutosGui"
ScreenGui.ResetOnSpawn = false
ScreenGui.Parent = GuiParent

local MainFrame = Instance.new("Frame")
MainFrame.Size = UDim2.new(0, 440, 0, 430)
MainFrame.Position = UDim2.new(0.5, -220, 0.5, -215)
MainFrame.BackgroundColor3 = Color3.fromRGB(15, 17, 23)
MainFrame.Active = true
MainFrame.Draggable = true
MainFrame.Parent = ScreenGui
local MainCorner = Instance.new("UICorner")
MainCorner.CornerRadius = UDim.new(0, 10)
MainCorner.Parent = MainFrame

local TitleBar = Instance.new("TextLabel")
TitleBar.Size = UDim2.new(1, 0, 0, 36)
TitleBar.BackgroundColor3 = Color3.fromRGB(24, 28, 38)
TitleBar.Text = "  📦🚚 COFRES Y AUTOS V1 (truck destruido = reparar)"
TitleBar.TextColor3 = Color3.fromRGB(255, 170, 0)
TitleBar.TextSize = 11
TitleBar.Font = Enum.Font.GothamBold
TitleBar.TextXAlignment = Enum.TextXAlignment.Left
TitleBar.Parent = MainFrame
local TitleCorner = Instance.new("UICorner")
TitleCorner.CornerRadius = UDim.new(0, 10)
TitleCorner.Parent = TitleBar

local StatusBox = Instance.new("TextLabel")
StatusBox.Size = UDim2.new(1, -20, 0, 84)
StatusBox.Position = UDim2.new(0, 10, 0, 44)
StatusBox.BackgroundColor3 = Color3.fromRGB(10, 12, 16)
StatusBox.TextColor3 = Color3.fromRGB(0, 255, 170)
StatusBox.TextSize = 10
StatusBox.Font = Enum.Font.Code
StatusBox.TextXAlignment = Enum.TextXAlignment.Left
StatusBox.TextYAlignment = Enum.TextYAlignment.Top
StatusBox.TextWrapped = true
StatusBox.Text = "Iniciando sistema..."
StatusBox.Parent = MainFrame
local StatusCorner = Instance.new("UICorner")
StatusCorner.CornerRadius = UDim.new(0, 6)
StatusCorner.Parent = StatusBox

local function createBtn(text, color, pos, size, callback)
    local btn = Instance.new("TextButton")
    btn.Size = size
    btn.Position = pos
    btn.BackgroundColor3 = color
    btn.Text = text
    btn.TextColor3 = Color3.fromRGB(255, 255, 255)
    btn.TextSize = 10
    btn.Font = Enum.Font.GothamBold
    btn.Parent = MainFrame
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 6)
    corner.Parent = btn
    btn.MouseButton1Click:Connect(callback)
    return btn
end

createBtn("▶ INICIAR", Color3.fromRGB(30, 150, 70), UDim2.new(0, 10, 0, 136), UDim2.new(0.48, -5, 0, 38), function()
    if State.Running then return end
    State.Running = true
    State.Paused = false
    State.NoclipEnabled = false
    State.ReturningToBase = false
    State.PatrolStep = 1
    table.clear(VisitedChests)
    logHeader()
    log("Inicio: cofres=%s trucks=%s", tostring(State.ChestsEnabled), tostring(State.TrucksEnabled))
    State.CurrentStatus = "Iniciando fly seguro..."
    secureFlightStart()
    task.spawn(function()
        for s = 3, 1, -1 do
            if not State.Running then break end
            State.CurrentStatus = string.format("Fly activo. Noclip en %ds...", s)
            task.wait(1)
        end
        if State.Running then
            State.NoclipEnabled = true
            State.CurrentStatus = "Explorando: cofres + trucks destruidos..."
        end
    end)
end)

createBtn("🏠 BASE Y APAGAR", Color3.fromRGB(40, 130, 80), UDim2.new(0.52, 0, 0, 136), UDim2.new(0.48, -10, 0, 38), executeReturnToBaseAndShutdown)

local ChestsBtn
ChestsBtn = createBtn("📦 COFRES: ON", Color3.fromRGB(180, 110, 20), UDim2.new(0, 10, 0, 182), UDim2.new(0.48, -5, 0, 34), function()
    State.ChestsEnabled = not State.ChestsEnabled
    ChestsBtn.Text = State.ChestsEnabled and "📦 COFRES: ON" or "📦 COFRES: OFF"
    ChestsBtn.BackgroundColor3 = State.ChestsEnabled and Color3.fromRGB(180, 110, 20) or Color3.fromRGB(45, 50, 65)
    log("Toggle cofres: %s", tostring(State.ChestsEnabled))
end)

local TrucksBtn
TrucksBtn = createBtn("🚚 TRUCKS: ON", Color3.fromRGB(160, 90, 10), UDim2.new(0.52, 0, 0, 182), UDim2.new(0.48, -10, 0, 34), function()
    State.TrucksEnabled = not State.TrucksEnabled
    TrucksBtn.Text = State.TrucksEnabled and "🚚 TRUCKS: ON" or "🚚 TRUCKS: OFF"
    TrucksBtn.BackgroundColor3 = State.TrucksEnabled and Color3.fromRGB(160, 90, 10) or Color3.fromRGB(45, 50, 65)
    log("Toggle trucks: %s", tostring(State.TrucksEnabled))
end)

-- STOP de emergencia: grande y rojo
createBtn("🛑 STOP DE EMERGENCIA", Color3.fromRGB(200, 30, 40), UDim2.new(0, 10, 0, 224), UDim2.new(1, -20, 0, 40), executeImmediateStopAndClean)

createBtn("⏸ PAUSA / REANUDAR", Color3.fromRGB(60, 65, 80), UDim2.new(0, 10, 0, 272), UDim2.new(0.48, -5, 0, 32), function()
    if State.Running then
        State.Paused = not State.Paused
        State.CurrentStatus = State.Paused and "Pausado manualmente" or "Reanudado"
    end
end)

createBtn("📋 COPIAR DATOS", Color3.fromRGB(40, 130, 80), UDim2.new(0.52, 0, 0, 272), UDim2.new(0.48, -10, 0, 32), function()
    local data = table.concat(LogLines, "\n")
    if data == "" then
        State.CurrentStatus = "Sin datos todavia. Inicia primero."
        return
    end
    local copied = false
    pcall(function()
        if setclipboard then setclipboard(data); copied = true
        elseif toclipboard then toclipboard(data); copied = true end
    end)
    State.CurrentStatus = copied and "✅ Datos copiados. Pegamelos en el chat."
        or "⚠️ No pude copiar (executor sin setclipboard)."
end)

local CooldownBtn
local function refreshCooldownBtn()
    CooldownBtn.Text = string.format("⏳ REINTENTO TRUCK: %d MIN (click +5)", math.floor(Config.TruckRetryCooldown / 60))
end
CooldownBtn = createBtn("", Color3.fromRGB(35, 40, 50), UDim2.new(0, 10, 0, 312), UDim2.new(1, -20, 0, 30), function()
    Config.TruckRetryCooldown = Config.TruckRetryCooldown + 300
    if Config.TruckRetryCooldown > 1800 then Config.TruckRetryCooldown = 300 end
    refreshCooldownBtn()
    log("Cooldown de reintento truck: %ds", Config.TruckRetryCooldown)
end)
refreshCooldownBtn()

createBtn("🔄 RE-ESCANEAR TRUCKS", Color3.fromRGB(35, 40, 50), UDim2.new(0, 10, 0, 350), UDim2.new(0.48, -5, 0, 30), function()
    task.spawn(function()
        scanTrucks(true)
        State.CurrentStatus = string.format("Trucks registrados: %d", #TruckRegistry)
        log("Re-escaneo manual: %d trucks registrados", #TruckRegistry)
    end)
end)

createBtn("🧹 LIMPIAR REGISTRO", Color3.fromRGB(35, 40, 50), UDim2.new(0.52, 0, 0, 350), UDim2.new(0.48, -10, 0, 30), function()
    table.clear(LogLines)
    logHeader()
    State.CurrentStatus = "Registro limpio."
end)

local FloatBtn = Instance.new("TextButton")
FloatBtn.Size = UDim2.new(0, 48, 0, 48)
FloatBtn.Position = UDim2.new(0.04, 0, 0.40, 0)
FloatBtn.BackgroundColor3 = Color3.fromRGB(220, 120, 20)
FloatBtn.Text = "📦🚚\nAUTO"
FloatBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
FloatBtn.TextSize = 10
FloatBtn.Font = Enum.Font.GothamBold
FloatBtn.Active = true
FloatBtn.Draggable = true
FloatBtn.Parent = ScreenGui
local FloatCorner = Instance.new("UICorner")
FloatCorner.CornerRadius = UDim.new(1, 0)
FloatCorner.Parent = FloatBtn
FloatBtn.MouseButton1Click:Connect(function()
    MainFrame.Visible = not MainFrame.Visible
end)

-- ==============================================================================
-- BUCLE PRINCIPAL
-- Prioridad: truck destruido cercano > cofre cercano > patrulla.
-- ==============================================================================
task.spawn(function()
    local lastTruckScan = 0
    while true do
        task.wait(0.3)

        if State.Running and not State.Paused and not State.ReturningToBase then
            if not State.NoclipEnabled then
                task.wait(0.3)
                continue
            end

            local hum = getHumanoid()
            if hum and hum.Health <= 0 then
                State.CurrentStatus = "💀 Personaje muerto: esperando respawn..."
                task.wait(1)
                continue
            end

            local root = getRootPart()
            local myPos = root and root.Position or BaseCenter

            -- Re-escaneo periodico de trucks (streaming), acotado.
            if State.TrucksEnabled and tick() - lastTruckScan > 20 then
                lastTruckScan = tick()
                task.spawn(scanTrucks)
            end

            local truckTarget = State.TrucksEnabled
                and getNearestDestroyedTruck(myPos, Config.TruckScanRadius) or nil

            if truckTarget then
                local ok, err = pcall(attemptTruckRepair, truckTarget)
                if not ok then
                    log("ERROR en intento truck #%d: %s (cooldown aplicado)",
                        truckTarget.Entry.Id, tostring(err))
                    truckTarget.Entry.State = "cooldown"
                    truckTarget.Entry.CooldownUntil = tick() + Config.TruckRetryCooldown
                end
            else
                local chest = nil
                if State.ChestsEnabled then
                    scanLoadedChests()
                    chest = getNearestUnvisitedChest(myPos, Config.NearbyRadarRadius)
                end

                if chest then
                    local ok, err = pcall(lootChest, chest)
                    if not ok then
                        log("ERROR saqueando cofre '%s': %s", chest.Name, tostring(err))
                        VisitedChests[chest.Instance] = true
                    end
                else
                    local waypoints = buildExplorationWaypoints()
                    if #waypoints > 0 then
                        if State.PatrolStep > #waypoints then
                            State.PatrolStep = 1
                        end
                        local targetWp = waypoints[State.PatrolStep]
                        local distToWp = (Vector3.new(targetWp.X, 0, targetWp.Z)
                            - Vector3.new(myPos.X, 0, myPos.Z)).Magnitude
                        State.CurrentStatus = string.format("🚀 Explorando punto #%d/%d (%d studs)...",
                            State.PatrolStep, #waypoints, math.floor(distToWp))
                        local reached = flyMoveTo3D(targetWp, Config.FlySpeed, 25.0)
                        if reached or distToWp <= 28.0 then
                            State.PatrolStep = State.PatrolStep + 1
                        end
                    end
                end
            end
        elseif not State.Running then
            removeAllModifications()
        end
    end
end)

-- Monitor de estado
task.spawn(function()
    while true do
        task.wait(0.3)
        local cooldownCount = 0
        for _, entry in ipairs(TruckRegistry) do
            if entry.State == "cooldown" then cooldownCount = cooldownCount + 1 end
        end
        StatusBox.Text = string.format(
            "ESTADO: %s\nCofres: %s | Trucks: %s | reintento: %d min\n" ..
            "Cofres saqueados: %d | Trucks reparados: %d | intentos: %d\n" ..
            "Trucks registrados: %d | en cooldown: %d | lineas de registro: %d",
            State.CurrentStatus,
            State.ChestsEnabled and "ON" or "OFF",
            State.TrucksEnabled and "ON" or "OFF",
            math.floor(Config.TruckRetryCooldown / 60),
            State.TotalChestsLooted, State.TotalTrucksRepaired, State.TotalTruckAttempts,
            #TruckRegistry, cooldownCount, #LogLines)
    end
end)

logHeader()
log("Script cargado. Pulsa INICIAR. Trucks registrados al cargar: %d", #TruckRegistry)

-- TELETRANSPORTADOR DE CHATARRA ZHUB (de spider, alcance 12, a base)
local zhubOn=true; local zhubRecientes={}
local guiZ=Instance.new("ScreenGui"); guiZ.Name="ZhubHud"; guiZ.ResetOnSpawn=false; guiZ.Parent=lp.PlayerGui
local btnZ=Instance.new("TextButton"); btnZ.Size=UDim2.new(0,54,0,54); btnZ.Position=UDim2.new(1,-70,0,260); btnZ.Text="ZHUB"; btnZ.Font=Enum.Font.GothamBold; btnZ.TextColor3=Color3.new(1,1,1); btnZ.BackgroundColor3=Color3.fromRGB(30,150,70); btnZ.Parent=guiZ
local esquinaZ=Instance.new("UICorner"); esquinaZ.CornerRadius=UDim.new(1,0); esquinaZ.Parent=btnZ
btnZ.MouseButton1Click:Connect(function() zhubOn=not zhubOn; btnZ.BackgroundColor3=zhubOn and Color3.fromRGB(30,150,70) or Color3.fromRGB(90,40,40); log("Teletransportador ZHUB: "..(zhubOn and "ON" or "OFF")) end)
task.spawn(function()
  while true do
    task.wait(0.12)
    if zhubOn then
      local root=getRootPart(); local dropped=workspace:FindFirstChild("DroppedItems")
      if root and dropped then
        local enviados=0
        for _,item in ipairs(dropped:GetChildren()) do
          if enviados>=4 then break end
          local n=item.Name:lower(); local itemType=tostring(item:GetAttribute("ItemType") or ""):lower()
          local drag=item:FindFirstChild("ItemDrag",true) or item:FindFirstChildWhichIsA("DragDetector",true)
          local esRecurso=drag and itemType~="food" and not n:find("carrot") and (((n=="fuel" or n=="refined fuel" or n:find("fuel") or n:find("gas")) and not n:find("mask")) or n:find("scrap") or n:find("refined metal") or n:find("metal") or n:find("chatarra") or n:find("barrel") or n:find("sheet") or itemType=="resource")
          if esRecurso and not (zhubRecientes[item] and tick()<zhubRecientes[item]) then
            local parte=item:IsA("BasePart") and item or (item.PrimaryPart or item:FindFirstChildWhichIsA("BasePart"))
            if parte and (parte.Position-root.Position).Magnitude<=12 and Vector3.new(parte.Position.X,0,parte.Position.Z).Magnitude>45 then
              zhubRecientes[item]=tick()+0.15; enviados=enviados+1
              if item:IsA("Model") then for _,p in ipairs(item:GetDescendants()) do if p:IsA("BasePart") then p.Anchored=false end end; item:PivotTo(CFrame.new(8+(math.random()-0.5)*4,2.6,29.4+(math.random()-0.5)*4))
              else parte.Anchored=false; parte.CFrame=CFrame.new(8+(math.random()-0.5)*4,2.6,29.4+(math.random()-0.5)*4) end
              parte.AssemblyLinearVelocity=Vector3.zero; parte.AssemblyAngularVelocity=Vector3.zero
            end
          end
        end
      end
    end
  end
end)
