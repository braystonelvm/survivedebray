-- ==============================================================================
-- CHATARRERO (combinado/chatarrero.lua)
-- Script combinado de chatarra de lincoln: ruta grabada a zona militar +
-- farmeo de carreteras cercanas a base estilo spider, en un solo archivo y
-- con nombre/carpeta nuevos para diferenciarlo de spider.lua y de
-- survivedebrayCAMINATA/main.lua.
--
-- Reutiliza/adapta con criterio:
--   * survivedebrayCAMINATA/main.lua : grabacion/import/export de ruta,
--     conduccion por puntos, deteccion dia/noche por GUI + Lighting.
--   * spider.lua                     : Auto-Pistas, busqueda de chatarra
--     radio 450 y teletransporte ZHUB Instant CFrame / CFrame puro a base.
--   * saltar.lua                     : desatascamiento Triple Pivot, volver
--     al asiento, checks de vida/hambre, comer zanahorias del suelo.
--   * main.lua / gasolina.lua        : coordenadas de gasolineras e
--     interaccion con el surtidor por ProximityPrompt.
--   * cuestiones2.lua                : equipar arma del slot 2.
--   * survivedebrayCAMINATA/reporte.lua : reparacion fantasma con
--     "Repair Hammer" (swap instantaneo).
--   * secundarios/parachoquesletaloptimo.lua : parachoques letal optimizado
--     (hitbox +8 studs, smash 440, dano fantasma, debounce 0.6s).
--   * secundarios/AntiLAG.lua        : SOLO referencia. Aqui el AntiLAG es
--     un modo de prueba apagado por defecto, conservador y reversible
--     (desactiva emisores lejanos, no destruye nada).
--
-- EXPERIMENTAL (probar con cuidado, ver README):
--   * Repostaje automatico completo (sacar gasolina y echarla al auto):
--     la interaccion exacta no esta confirmada en el codigo anterior, por
--     eso incluye registrador de repostaje con boton "Copiar Datos".
--   * Reparacion del auto destruido antes de volver a sentarse.
--   * AntiLAG de prueba.
--
-- Sin Fluent (nada de cargar librerias "latest"): GUI propia ligera.
-- Al re-ejecutar, la instancia anterior se limpia sola (sin loops dobles).
-- ==============================================================================

-- Limpieza de una ejecucion anterior de este mismo script
if getgenv and getgenv().ChatarreroCleanup then
    pcall(getgenv().ChatarreroCleanup)
end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StatsService = game:GetService("Stats")
local lp = Players.LocalPlayer

-- ==============================================================================
-- CONFIGURACION (todo ajustable aqui)
-- ==============================================================================
local Config = {
    -- Base / entrega ZHUB (de spider.lua)
    BaseCenter = Vector3.new(0, 0, 0),
    ZhubDeliveryPoint = Vector3.new(8.0, 2.6, 29.4),
    GeneratorSafeRadius = 45,

    -- Conduccion
    VehicleSpeed = 95,          -- velocidad de crucero por ruta
    RoadFarmSpeed = 115,        -- velocidad farmeando carreteras (spider)
    PointTolerance = 9.5,       -- studs para dar un punto por alcanzado
    PointTimeoutBase = 6,       -- segundos minimos por punto de ruta
    PointTimeoutPerStud = 0.08, -- + segundos segun distancia al punto
    MaxUnstucksPerPoint = 2,    -- tras esto, el punto se salta
    RecordStepDist = 30,        -- distancia entre puntos al grabar

    -- Desatascamiento (saltar.lua)
    StuckTimeout = 3.5,
    StuckMinMove = 2,
    MaxWheelDisplacement = 12,

    -- Dia / noche / regreso
    NightClockStart = 18.2,
    DayClockStart = 5.8,
    ReturnMarginSeconds = 45,   -- colchon extra antes de la noche
    AssumedDayLengthSeconds = 600, -- solo si la GUI no da mm:ss (estimacion)

    -- Personaje / auto
    EatBeforeLeaving = true,
    EatHungerThreshold = 80,    -- comer si hambre <= esto (%)
    EatHealthThreshold = 60,    -- comer dorada si vida <= esto (%)
    EmergencyHpPct = 30,        -- escapar a base si vida <= esto
    EmergencyCarRatio = 0.15,   -- escapar a base si auto <= esto (0-1)
    EatScanRadius = 24,

    -- Gasolina
    LowFuelThreshold = 50,      -- repostar si gasolina < 50 (no en todas)
    StationDetourRadius = 420,  -- desvio maximo a una gasolinera en ruta
    StationCooldownSeconds = 165, -- ~2.5-3 min por estacion
    TwoGallonsFromDay = 100,    -- desde ~dia 100 la estacion da 2 galones

    -- Seguridad al bajarse (regla de lincoln, explicita y configurable)
    MaxZombiesToExit = 8,       -- con hasta 8 se baja; con 10 no (9 tampoco)
    ZombieCheckRadius = 45,     -- radio de conteo alrededor del punto
    DenseClusterRadius = 12,    -- "pocos studs": radio de agrupamiento
    DenseClusterMax = 4,        -- si >4 zombis caben en ese radio: NO bajar
    NearestZombieMinDist = 7,   -- si el mas cercano esta a menos: NO bajar

    -- Farmeo de carreteras (spider.lua)
    ScrapSearchRadius = 450,
    RoadFarmMaxBaseDist = 500,  -- carreteras cercanas a base
    CrushOvershoot = 16,

    -- Teletransporte ZHUB (toggle, apagado por defecto)
    ZhubEnabled = false,
    ZhubReachDistance = 12,
    ZhubItemsPerPulse = 2,      -- menos por pulso = entregas mas suaves
    ZhubPulseInterval = 0.35,   -- espera entre pulsos
    -- Entrega suave (para que los metales no se danen al llegar a base).
    -- spider.lua entregaba en (8, 2.6, 29.4) con reparto aleatorio +-2 y
    -- velocidad cero solo DESPUES; aqui se frena antes y despues, se
    -- conserva orientacion estable, se reparte en rejilla escalonada y
    -- se verifica la llegada. Ajustar tras probar en juego:
    ZhubDeliveryHeight = 1.2,   -- altura sobre el punto de entrega (minima)
    ZhubGridSpacing = 3.2,      -- separacion entre puntos de la rejilla
    ZhubGridCols = 4,           -- columnas de la rejilla de entrega
    ZhubStaggerDelay = 0.18,    -- espera entre objetos del mismo pulso
    ZhubSettleTime = 0.25,      -- tiempo quieto tras entregar antes de soltar
    ZhubVerifyRadius = 14,      -- llegada OK si queda a <= esto del punto

    -- Parachoques letal (toggle, encendido por defecto: ayuda con chatarra)
    BumperEnabled = true,
    BumperExpansion = 8.0,
    BumperSmashForce = 440,
    BumperGhostDamage = true,
    BumperDebounce = 0.6,

    -- AntiLAG de prueba (apagado por defecto, conservador y reversible)
    AntiLagTestEnabled = false,
    AntiLagInterval = 60,
    AntiLagFarDistance = 250,   -- solo emisores mas lejos que esto

    -- Registrador temporal de monticulos dorados (quitar al aprender el tiempo)
    GoldenLoggerEnabled = true,
}

-- Gasolineras conocidas (main.lua + gasolina.lua, sin duplicados evidentes)
local GAS_STATIONS = {
    Vector3.new(63.0, 2.1, -160.9),
    Vector3.new(176.6, 2.1, 161.5),
    Vector3.new(221.1, 2.3, 181.5),
    Vector3.new(341.0, 2.3, -56.4),
    Vector3.new(116.6, 2.3, -259.1),
    Vector3.new(1135.5, 1.7, -198.1),
    Vector3.new(1143.5, 1.6, -224.3),
}

local FOOD_NAMES = {
    "carrot", "bloxy cola", "cake", "chips", "mre",
    "apple", "bread", "soup", "cookie", "ration", "canned",
}

-- ==============================================================================
-- ESTADO
-- ==============================================================================
local State = {
    Generation = 0,          -- invalida loops de ejecuciones anteriores
    Running = false,         -- rutina automatica activa
    Phase = "Inactivo",
    Status = "Listo. Graba/importa una ruta y pulsa INICIAR RUTINA.",
    Recording = false,
    Waypoints = {},
    LastRecordPos = nil,
    LastKnownCar = nil,
    StationCooldownUntil = {}, -- [indice] = tick() hasta el que esperar
    Refueling = false,
    OnFootCombat = false,    -- solo a pie y solo en ese momento
    EmergencyReturn = false,
    Fps = 0,
    Alive = true, -- false solo al limpiar/reemplazar el script
}

local Connections = {}
local MarkerInstances = {}
local MarkersFolder = nil

local function connect(signal, fn)
    local c = signal:Connect(fn)
    table.insert(Connections, c)
    return c
end

local function setStatus(phase, text)
    if phase then State.Phase = phase end
    if text then State.Status = text end
end

local function copyToClipboard(text)
    if setclipboard then
        setclipboard(text)
        return true
    elseif toclipboard then
        toclipboard(text)
        return true
    end
    print(text)
    return false
end

-- ==============================================================================
-- REGISTRADORES (todos con boton "Copiar Datos", regla de lincoln)
-- ==============================================================================
local function makeLogger(title)
    local logger = { Title = title, Lines = {} }
    function logger:Add(fmt, ...)
        local line = string.format("[%s] ", os.date("%H:%M:%S")) ..
            (select("#", ...) > 0 and string.format(fmt, ...) or fmt)
        table.insert(self.Lines, line)
        if #self.Lines > 800 then table.remove(self.Lines, 1) end
        print("[CHATARRERO:" .. self.Title .. "] " .. line)
    end
    function logger:Copy()
        local header = "=== CHATARRERO - " .. self.Title .. " ===\n" ..
            "Fecha: " .. os.date("%Y-%m-%d %H:%M:%S") .. "\n"
        return copyToClipboard(header .. table.concat(self.Lines, "\n"))
    end
    function logger:Clear()
        table.clear(self.Lines)
    end
    return logger
end

local RouteLogger = makeLogger("Ruta")
local RefuelLogger = makeLogger("Repostaje (experimental)")
local GoldenLogger = makeLogger("Monticulos dorados (temporal)")
local ZhubLogger = makeLogger("Teletransporte ZHUB")

-- ==============================================================================
-- PERSONAJE / VEHICULO / ESTADISTICAS
-- ==============================================================================
local function getCharacterParts()
    local char = lp.Character
    local root = char and (char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Torso"))
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    return char, root, hum
end

local function getPlayerStats()
    local char, _, hum = getCharacterParts()
    if not hum then return 100, 100 end
    local hpPct = math.floor((hum.Health / math.max(hum.MaxHealth, 1)) * 100)
    local hunger = char:GetAttribute("Hunger") or lp:GetAttribute("Hunger")
    local maxHunger = char:GetAttribute("MaxHunger") or lp:GetAttribute("MaxHunger") or 100
    local hungerPct = 100
    if type(hunger) == "number" then
        hungerPct = math.floor((hunger / math.max(maxHunger, 1)) * 100)
    else
        local hVal = char:FindFirstChild("Hunger") or lp:FindFirstChild("Hunger")
        if hVal and (hVal:IsA("NumberValue") or hVal:IsA("IntValue")) then
            hungerPct = math.floor(hVal.Value)
        end
    end
    return hpPct, hungerPct
end

local function getVehicleRootModel(seat)
    if not seat then return nil end
    local current = seat
    local topModel = seat:FindFirstAncestorOfClass("Model")
    while current and current ~= workspace do
        if current:IsA("Model") then
            topModel = current
            local pName = current.Parent and current.Parent.Name:lower() or ""
            if current.Parent == workspace or pName == "structures"
                or pName == "vehicles" or pName == "map" then
                return current
            end
        end
        current = current.Parent
    end
    return topModel
end

local function getCurrentVehicle()
    local _, _, hum = getCharacterParts()
    if hum and hum.SeatPart and hum.SeatPart:IsA("VehicleSeat") then
        local seat = hum.SeatPart
        local model = getVehicleRootModel(seat)
        if model then State.LastKnownCar = model end
        return model, seat
    end
    return nil, nil
end

local function isSeated()
    local _, _, hum = getCharacterParts()
    return hum ~= nil and hum.SeatPart ~= nil and hum.SeatPart:IsA("VehicleSeat")
end

-- Vida del auto (saltar.lua getTruckHealth, resumido)
local function getCarHealth(car)
    if not car then return 2500, 2500, 1.0 end
    local foundHP, foundMax = nil, nil
    local config = car:FindFirstChild("Configuration", true) or car:FindFirstChild("Config", true)
    if config then
        local h = config:GetAttribute("Health") or config:GetAttribute("HP")
        local mh = config:GetAttribute("MaxHealth") or config:GetAttribute("MaxHP")
        if type(h) == "number" then foundHP = h end
        if type(mh) == "number" then foundMax = mh end
        if not foundHP then
            local vH = config:FindFirstChild("Health") or config:FindFirstChild("HP")
            if vH and vH:IsA("ValueBase") then foundHP = vH.Value end
            local vM = config:FindFirstChild("MaxHealth") or config:FindFirstChild("MaxHP")
            if vM and vM:IsA("ValueBase") then foundMax = vM.Value end
        end
    end
    if not foundHP then
        for _, obj in ipairs({car, car.PrimaryPart}) do
            if obj then
                for _, attr in ipairs({"Health", "HP", "Durability", "Vida"}) do
                    local val = obj:GetAttribute(attr)
                    if type(val) == "number" then
                        foundHP = val
                        foundMax = obj:GetAttribute("Max" .. attr) or 2500
                        break
                    end
                end
            end
            if foundHP then break end
        end
    end
    if not foundHP then
        local mock = car:FindFirstChild("MockHumanoid", true) or car:FindFirstChildOfClass("Humanoid")
        if mock then
            foundHP = mock:GetAttribute("Health") or (mock:IsA("Humanoid") and mock.Health)
            foundMax = mock:GetAttribute("MaxHealth") or (mock:IsA("Humanoid") and mock.MaxHealth)
        end
    end
    foundMax = foundMax or 2500
    foundHP = foundHP or foundMax
    local ratio = (foundMax > 0) and (foundHP / foundMax) or 1.0
    return foundHP, foundMax, ratio
end

-- Gasolina del auto (spider.lua getTruckFuel)
local function getCarFuel(car)
    if not car then return 100, 100, 100 end
    local foundFuel, foundMax = nil, nil
    local config = car:FindFirstChild("Configuration", true) or car:FindFirstChild("Config", true)
    if config then
        for _, attr in ipairs({"Fuel", "Gas", "Gasoline", "Petrol"}) do
            local val = config:GetAttribute(attr)
            if type(val) == "number" then
                foundFuel = val
                foundMax = config:GetAttribute("Max" .. attr) or 100
                break
            end
        end
    end
    if not foundFuel then
        for _, attr in ipairs({"Fuel", "Gas", "Gasoline", "Petrol"}) do
            local val = car:GetAttribute(attr)
            if type(val) == "number" then
                foundFuel = val
                foundMax = car:GetAttribute("Max" .. attr) or 100
                break
            end
        end
    end
    foundFuel = foundFuel or 100
    foundMax = foundMax or 100
    local pct = math.clamp(math.floor((foundFuel / math.max(foundMax, 1)) * 100), 0, 100)
    return foundFuel, foundMax, pct
end

local function getCurrentDay()
    local d = workspace:GetAttribute("CurrentDay")
    if type(d) == "number" then return d end
    return 0
end

-- Dia/noche + segundos restantes (caminata/main.lua, con cache de 1s)
local DayNightCache = { At = 0, IsDay = true, Remaining = 9999 }
local function scanDayNight()
    if tick() - DayNightCache.At < 1 then
        return DayNightCache.IsDay, DayNightCache.Remaining
    end
    local isDay = true
    local remaining = 9999
    local pGui = lp:FindFirstChild("PlayerGui")
    if pGui then
        for _, lbl in ipairs(pGui:GetDescendants()) do
            if lbl:IsA("TextLabel") and lbl.Visible then
                local txt = lbl.Text:lower()
                if txt:find("noche") or txt:find("night") then
                    isDay = false
                end
                local m, s = txt:match("(%d+):(%d+)")
                if m and s and not txt:find("revivir") and not txt:find("espera")
                    and not txt:find("survived") then
                    local secs = (tonumber(m) * 60) + tonumber(s)
                    if secs > 0 and secs < remaining then remaining = secs end
                end
            end
        end
    end
    local clock = Lighting.ClockTime
    if clock < Config.DayClockStart or clock > Config.NightClockStart then
        isDay = false
    end
    if isDay and remaining == 9999 then
        -- Estimacion por reloj: fraccion del dia que queda hasta la noche
        local span = Config.NightClockStart - Config.DayClockStart
        local left = math.clamp((Config.NightClockStart - clock) / span, 0, 1)
        remaining = math.floor(left * Config.AssumedDayLengthSeconds)
    end
    DayNightCache = { At = tick(), IsDay = isDay, Remaining = remaining }
    return isDay, remaining
end

local function flatDist(a, b)
    local dx, dz = a.X - b.X, a.Z - b.Z
    return math.sqrt(dx * dx + dz * dz)
end

local function myPosition()
    local car, seat = getCurrentVehicle()
    if car and seat then return seat.Position end
    local _, root = getCharacterParts()
    return root and root.Position or Config.BaseCenter
end

-- Tiempo estimado de regreso a base desde una posicion
local function estimateReturnSeconds(fromPos)
    local dist = flatDist(fromPos, Config.BaseCenter)
    return (dist / math.max(Config.VehicleSpeed * 0.65, 1)) + Config.ReturnMarginSeconds
end

local function mustReturnNow()
    local isDay, remaining = scanDayNight()
    if not isDay then return true, "Ya es de noche" end
    local need = estimateReturnSeconds(myPosition())
    if remaining <= need then
        return true, string.format("Quedan ~%ds y el regreso toma ~%ds", remaining, math.floor(need))
    end
    return false, nil
end

-- ==============================================================================
-- ZOMBIS: CONTEO + DENSIDAD (solo para decidir bajarse / pelear a pie)
-- ==============================================================================
local ZombieCache = { At = 0, List = {} }
local function scanZombies(maxDist)
    if tick() - ZombieCache.At < 0.4 then
        return ZombieCache.List
    end
    local list = {}
    local char, root = getCharacterParts()
    local center = root and root.Position or Config.BaseCenter
    local folder = workspace:FindFirstChild("Characters") or workspace
    for _, ent in ipairs(folder:GetChildren()) do
        if ent:IsA("Model") and ent ~= char and not Players:GetPlayerFromCharacter(ent) then
            local eRoot = ent:FindFirstChild("HumanoidRootPart") or ent:FindFirstChild("Torso") or ent.PrimaryPart
            local eHum = ent:FindFirstChildOfClass("Humanoid")
            if eRoot and (not eHum or eHum.Health > 0) then
                if flatDist(eRoot.Position, center) <= (maxDist or 200) then
                    table.insert(list, { Model = ent, Root = eRoot, Pos = eRoot.Position })
                end
            end
        end
    end
    ZombieCache = { At = tick(), List = list }
    return list
end

-- Regla explicita: se baja si total <= MaxZombiesToExit (8) Y ningun grupo
-- apretado supera DenseClusterMax dentro de DenseClusterRadius studs Y el
-- zombi mas cercano no esta pegado. Con 10 (o 9) no se baja.
local function exitSafety(centerPos)
    local zombies = scanZombies(220)
    local near = {}
    local nearest = math.huge
    for _, z in ipairs(zombies) do
        local d = flatDist(z.Pos, centerPos)
        if d <= Config.ZombieCheckRadius then
            table.insert(near, z)
            if d < nearest then nearest = d end
        end
    end
    local worstCluster = 0
    for _, a in ipairs(near) do
        local count = 0
        for _, b in ipairs(near) do
            if flatDist(a.Pos, b.Pos) <= Config.DenseClusterRadius then
                count = count + 1
            end
        end
        if count > worstCluster then worstCluster = count end
    end
    local total = #near
    local safe = total <= Config.MaxZombiesToExit
        and worstCluster <= Config.DenseClusterMax
        and nearest >= Config.NearestZombieMinDist
    local reason
    if total > Config.MaxZombiesToExit then
        reason = string.format("%d zombis (max %d)", total, Config.MaxZombiesToExit)
    elseif worstCluster > Config.DenseClusterMax then
        reason = string.format("grupo apretado de %d en %d studs", worstCluster, Config.DenseClusterRadius)
    elseif nearest < Config.NearestZombieMinDist then
        reason = string.format("zombi pegado a %.0f studs", nearest)
    else
        reason = string.format("%d zombis repartidos, grupo max %d", total, worstCluster)
    end
    return safe, total, worstCluster, nearest, reason
end

local function nearestZombie(maxDist)
    local _, root = getCharacterParts()
    if not root then return nil, math.huge end
    local best, bestDist = nil, maxDist or 80
    for _, z in ipairs(scanZombies(220)) do
        local d = flatDist(z.Pos, root.Position)
        if d < bestDist then
            best, bestDist = z, d
        end
    end
    return best, bestDist
end

-- ==============================================================================
-- COMER (saltar.lua / spider.lua / reporte.lua)
-- ==============================================================================
local PickUpRemote = nil
task.spawn(function()
    local rem = ReplicatedStorage:FindFirstChild("Remotes")
    local inter = rem and rem:FindFirstChild("Interaction")
    if inter then
        PickUpRemote = inter:FindFirstChild("PickUpItem")
    end
end)

local function isFoodTool(tool)
    if not tool or not tool:IsA("Tool") then return false end
    if tool:GetAttribute("ItemType") == "Food" then return true end
    local n = tool.Name:lower()
    for _, f in ipairs(FOOD_NAMES) do
        if n:find(f) then return true end
    end
    return false
end

local function findFoodTool()
    local char = lp.Character
    local bp = lp:FindFirstChild("Backpack")
    for _, cont in ipairs({char, bp}) do
        if cont then
            for _, item in ipairs(cont:GetChildren()) do
                if isFoodTool(item) then return item end
            end
        end
    end
    return nil
end

local function isGoldenCarrot(item)
    if item:GetAttribute("Golden") == true or item:GetAttribute("Rarity") == "Golden" then
        return true
    end
    local mainPart = item:FindFirstChild("MainPart") or item:FindFirstChildWhichIsA("BasePart")
    if mainPart and (mainPart.Material == Enum.Material.Metal or mainPart.Color.R > 0.9) then
        return true
    end
    return false
end

local function findGroundFood(onlyGolden)
    local _, root = getCharacterParts()
    local dropped = workspace:FindFirstChild("DroppedItems")
    if not root or not dropped then return nil end
    local best, bestDist = nil, Config.EatScanRadius
    for _, item in ipairs(dropped:GetChildren()) do
        local isFood = (item:GetAttribute("ItemType") == "Food") or item.Name:lower():find("carrot")
        if isFood and item:GetAttribute("CanPickUp") ~= false then
            if not onlyGolden or isGoldenCarrot(item) then
                local part = item:IsA("BasePart") and item
                    or (item.PrimaryPart or item:FindFirstChildWhichIsA("BasePart"))
                if part then
                    local d = flatDist(part.Position, root.Position)
                    if d < bestDist then
                        best, bestDist = item, d
                    end
                end
            end
        end
    end
    return best
end

local Eating = false
local function eatOnce(onlyGolden)
    if Eating then return false end
    local char, _, hum = getCharacterParts()
    if not hum or hum.Health <= 0 then return false end
    Eating = true
    local previousTool = char:FindFirstChildOfClass("Tool")
    local foodTool = findFoodTool()
    if not foodTool and PickUpRemote then
        local ground = findGroundFood(onlyGolden)
        if ground then
            pcall(function() PickUpRemote:FireServer(ground) end)
            local startWait = tick()
            while tick() - startWait < 0.6 and not foodTool do
                foodTool = findFoodTool()
                if not foodTool then task.wait(0.04) end
            end
        end
    end
    local ate = false
    if foodTool then
        if foodTool.Parent ~= char then
            hum:EquipTool(foodTool)
            task.wait(0.05)
        end
        pcall(function() foodTool:Activate() end)
        local useRemote = foodTool:FindFirstChild("Use") or foodTool:FindFirstChild("Consume")
        if useRemote and useRemote:IsA("RemoteEvent") then
            pcall(function() useRemote:FireServer() end)
        end
        task.wait(0.2)
        ate = true
    end
    if previousTool and previousTool.Parent and previousTool.Parent ~= char then
        pcall(function() hum:EquipTool(previousTool) end)
    end
    Eating = false
    return ate
end

-- Comer antes de salir: repite hasta superar el umbral o quedarse sin comida
local function eatBeforeLeaving()
    if not Config.EatBeforeLeaving then return end
    for _ = 1, 6 do
        local hpPct, hungerPct = getPlayerStats()
        if hungerPct > Config.EatHungerThreshold and hpPct > Config.EatHealthThreshold then
            break
        end
        setStatus("Preparacion", string.format(
            "Comiendo antes de salir (vida %d%%, hambre %d%%)...", hpPct, hungerPct))
        if not eatOnce(hpPct <= Config.EatHealthThreshold) then
            setStatus("Preparacion", "Sin comida a mano; sale igual.")
            break
        end
        task.wait(0.4)
    end
end

-- ==============================================================================
-- ARMA SLOT 2 + AUTO-DISPARO A PIE (cuestiones2.lua + dano.lua)
-- Solo se usa a pie, de dia y en el momento de repostar/defenderse.
-- ==============================================================================
local function getToolForSlot(slotNum)
    local slotStr = tostring(slotNum)
    local pg = lp:FindFirstChild("PlayerGui")
    local bpg = pg and pg:FindFirstChild("BackpackGui")
    local toolName = nil
    if bpg then
        for _, desc in ipairs(bpg:GetDescendants()) do
            if desc.Name == slotStr and desc:IsA("GuiObject") then
                for _, child in ipairs(desc:GetChildren()) do
                    if child:IsA("ObjectValue") and child.Value and child.Value:IsA("Tool") then
                        return child.Value
                    elseif child:IsA("TextLabel") and child.Text ~= ""
                        and child.Text ~= slotStr and not child.Text:match("^%d+$") then
                        toolName = child.Text
                        break
                    end
                end
            end
        end
    end
    if not toolName and slotNum == 2 then toolName = "LMG" end
    if toolName then
        local char = lp.Character
        local t = char and char:FindFirstChild(toolName)
        if t and t:IsA("Tool") then return t end
        local bp = lp:FindFirstChild("Backpack")
        t = bp and bp:FindFirstChild(toolName)
        if t and t:IsA("Tool") then return t end
    end
    -- Respaldo: cualquier herramienta con remote de dano que no sea comida
    local bp = lp:FindFirstChild("Backpack")
    for _, cont in ipairs({lp.Character, bp}) do
        if cont then
            for _, tool in ipairs(cont:GetChildren()) do
                if tool:IsA("Tool") and not isFoodTool(tool)
                    and tool.Name ~= "Repair Hammer"
                    and (tool:FindFirstChild("ProjectileHit") or tool:FindFirstChild("HitTargets")) then
                    return tool
                end
            end
        end
    end
    return nil
end

local function ensureWeaponEquipped()
    local char, _, hum = getCharacterParts()
    if not char or not hum or hum.Health <= 0 then return nil end
    local weapon = getToolForSlot(2)
    if not weapon then return nil end
    if char:FindFirstChildOfClass("Tool") == weapon then return weapon end
    local current = char:FindFirstChildOfClass("Tool")
    if current and current ~= weapon then
        hum:UnequipTools()
        task.wait(0.04)
    end
    hum:EquipTool(weapon)
    task.wait(0.05)
    return weapon
end

-- Un paso de defensa a pie: esquiva al zombi cercano y dispara al mas cercano
local function onFootDefendStep()
    local char, root, hum = getCharacterParts()
    if not root or not hum or hum.Health <= 0 then return end
    local zombie, dist = nearestZombie(70)
    if not zombie then return end
    local weapon = ensureWeaponEquipped()
    -- Esquiva: alejarse en perpendicular si esta cerca
    if dist < 16 then
        local away = Vector3.new(root.Position.X - zombie.Pos.X, 0, root.Position.Z - zombie.Pos.Z)
        if away.Magnitude > 0.1 then
            local side = Vector3.new(-away.Z, 0, away.X).Unit
            local dodgePos = root.Position + away.Unit * 10 + side * 6
            hum:MoveTo(dodgePos)
        end
    end
    -- Apuntar y disparar
    local lookAt = Vector3.new(zombie.Pos.X, root.Position.Y, zombie.Pos.Z)
    if flatDist(lookAt, root.Position) > 1 then
        root.CFrame = CFrame.lookAt(root.Position, lookAt)
    end
    if weapon then
        pcall(function() weapon:Activate() end)
        local proj = weapon:FindFirstChild("ProjectileHit")
        local melee = weapon:FindFirstChild("HitTargets")
        if proj and proj:IsA("RemoteEvent") then
            pcall(function() proj:FireServer(zombie.Root, zombie.Root.Position) end)
        elseif melee and melee:IsA("RemoteEvent") and dist < 14 then
            pcall(function() melee:FireServer({zombie.Model}) end)
        end
    end
end

-- ==============================================================================
-- DESATASCAMIENTO TRIPLE PIVOT (saltar.lua) + CONDUCCION POR PUNTOS
-- ==============================================================================
local function zeroCarVelocity(car)
    for _, p in ipairs(car:GetDescendants()) do
        if p:IsA("BasePart") then
            p.AssemblyLinearVelocity = Vector3.zero
            p.AssemblyAngularVelocity = Vector3.zero
        end
    end
end

local function areWheelsIntact(car, seat)
    if not car or not seat then return false end
    for _, part in ipairs(car:GetDescendants()) do
        if part:IsA("BasePart") then
            local n = part.Name:lower()
            if n:find("wheel") or n:find("tire") or n:find("rueda") or n:find("llanta") then
                if (part.Position - seat.Position).Magnitude > Config.MaxWheelDisplacement then
                    return false
                end
            end
        end
    end
    return true
end

local function executeTriplePivot(car, seat)
    if not car or not seat then return end
    local cf = car:GetPivot()
    local look = Vector3.new(cf.LookVector.X, 0, cf.LookVector.Z)
    if look.Magnitude < 0.1 then look = Vector3.new(0, 0, 1) else look = look.Unit end
    local steps = {
        cf.Position + Vector3.new(0, 4.0, 0) - look * 4.0,
        nil, nil,
    }
    car:PivotTo(CFrame.lookAt(steps[1], steps[1] + look))
    zeroCarVelocity(car)
    task.wait(0.1)
    local p2 = car:GetPivot().Position + Vector3.new(0, 4.5, 0)
    car:PivotTo(CFrame.lookAt(p2, p2 + look))
    zeroCarVelocity(car)
    task.wait(0.1)
    local p3 = car:GetPivot().Position + Vector3.new(0, 5.0, 0)
    car:PivotTo(CFrame.lookAt(p3, p3 + look))
    zeroCarVelocity(car)
end

local function brakeCar()
    local car, seat = getCurrentVehicle()
    if car then zeroCarVelocity(car) end
    if seat then
        seat.Throttle = 0
        seat.Steer = 0
    end
end

-- Conduce a un punto con timeout; si no avanza, Triple Pivot; si aun asi no
-- llega, devuelve false y el llamador salta al siguiente punto.
-- opts: { Speed=, Tolerance=, Timeout=, Phase=, Label= }
local function driveTo(targetPos, opts)
    opts = opts or {}
    local speed = opts.Speed or Config.VehicleSpeed
    local tolerance = opts.Tolerance or Config.PointTolerance
    local startDist = flatDist(myPosition(), targetPos)
    local timeout = opts.Timeout
        or (Config.PointTimeoutBase + startDist * Config.PointTimeoutPerStud)
    local startT = tick()
    local lastMovePos = myPosition()
    local lastMoveTick = tick()
    local unstucks = 0
    local lastFaceTick = 0

    while State.Running and tick() - startT < timeout do
        local car, seat = getCurrentVehicle()
        local _, root, hum = getCharacterParts()
        if not root or not hum or hum.Health <= 0 then return false end
        if not car or not seat then
            -- Se bajo o lo sacaron: intentar volver al asiento una vez
            if not reseatInCar() then return false end
            car, seat = getCurrentVehicle()
            if not car or not seat then return false end
        end
        local myPos = seat.Position
        local delta = Vector3.new(targetPos.X - myPos.X, 0, targetPos.Z - myPos.Z)
        if delta.Magnitude <= tolerance then
            return true
        end
        -- Watchdog de atasco
        if flatDist(myPos, lastMovePos) >= Config.StuckMinMove then
            lastMovePos = myPos
            lastMoveTick = tick()
        elseif tick() - lastMoveTick >= Config.StuckTimeout then
            if unstucks >= Config.MaxUnstucksPerPoint then
                setStatus(opts.Phase, "Punto imposible tras desatascar: se salta.")
                RouteLogger:Add("Punto saltado (atasco) en (%.0f, %.0f, %.0f)",
                    targetPos.X, targetPos.Y, targetPos.Z)
                return false
            end
            unstucks = unstucks + 1
            if areWheelsIntact(car, seat) then
                setStatus(opts.Phase, "Atasco detectado: Triple Pivot...")
                executeTriplePivot(car, seat)
            else
                setStatus(opts.Phase, "Llanta desplazada: no se desatasca, se salta el punto.")
                return false
            end
            lastMovePos = myPosition()
            lastMoveTick = tick()
            startT = tick() -- dar otra oportunidad tras desatascar
        end
        -- Orientar el auto hacia el punto (no en cada frame)
        if tick() - lastFaceTick > 0.3 and delta.Magnitude > 2 then
            lastFaceTick = tick()
            pcall(function()
                car:PivotTo(CFrame.lookAt(myPos,
                    Vector3.new(targetPos.X, myPos.Y, targetPos.Z)))
            end)
        end
        local dir = delta.Unit
        seat.Throttle = 1
        seat.AssemblyLinearVelocity = Vector3.new(
            dir.X * speed, seat.AssemblyLinearVelocity.Y, dir.Z * speed)
        seat.AssemblyAngularVelocity = Vector3.zero
        task.wait(0.08)
    end
    if State.Running then
        RouteLogger:Add("Punto saltado (timeout %.0fs) en (%.0f, %.0f, %.0f)",
            timeout, targetPos.X, targetPos.Y, targetPos.Z)
    end
    return false
end

-- ==============================================================================
-- VOLVER AL ASIENTO + REPARACION FANTASMA (saltar.lua + reporte.lua)
-- ==============================================================================
local function locateTargetCar()
    local _, root = getCharacterParts()
    if not root then return nil, nil end
    if State.LastKnownCar and State.LastKnownCar.Parent then
        local seat = State.LastKnownCar:FindFirstChild("DriveSeat")
            or State.LastKnownCar:FindFirstChildWhichIsA("VehicleSeat", true)
        if seat then return State.LastKnownCar, seat end
    end
    local bestSeat, bestModel, bestDist = nil, nil, 400
    local container = workspace:FindFirstChild("Structures") or workspace
    for _, model in ipairs(container:GetChildren()) do
        if model:IsA("Model") then
            local seat = model:FindFirstChild("DriveSeat")
                or model:FindFirstChildWhichIsA("VehicleSeat", true)
            if seat then
                local d = flatDist(seat.Position, root.Position)
                if d < bestDist then
                    bestDist, bestSeat, bestModel = d, seat, model
                end
            end
        end
    end
    return bestModel, bestSeat
end

-- Reparacion fantasma: swap al Repair Hammer, martillar, volver al arma.
-- EXPERIMENTAL: depende de que el martillo repare el auto destruido.
local function repairCarWithHammer(car)
    local char, root, hum = getCharacterParts()
    local bp = lp:FindFirstChild("Backpack")
    if not char or not root or not hum or not bp then return false end
    local hammer = char:FindFirstChild("Repair Hammer") or bp:FindFirstChild("Repair Hammer")
    if not hammer then
        RefuelLogger:Add("Reparacion: sin 'Repair Hammer' en inventario")
        return false
    end
    local previousTool = char:FindFirstChildOfClass("Tool")
    setStatus(State.Phase, "Auto destruido: reparando con martillo (experimental)...")
    for _ = 1, 14 do
        if not State.Running then break end
        local _, _, ratio = getCarHealth(car)
        if car:GetAttribute("Dead") ~= true and ratio > 0.2 then break end
        local repairEvent = hammer:FindFirstChild("Repair")
        if repairEvent and repairEvent:IsA("RemoteEvent") then
            pcall(function() repairEvent:FireServer() end)
        end
        if hammer.Parent == bp then
            hum:EquipTool(hammer)
            task.wait(0.04)
        end
        pcall(function() hammer:Activate() end)
        task.wait(0.12)
    end
    if previousTool and previousTool.Parent == bp then
        pcall(function() hum:EquipTool(previousTool) end)
    end
    local _, _, ratio = getCarHealth(car)
    RefuelLogger:Add("Reparacion terminada: vida auto %.0f%%, Dead=%s",
        ratio * 100, tostring(car:GetAttribute("Dead")))
    return car:GetAttribute("Dead") ~= true
end

-- Salto rapido al auto y sentarse; si esta destruido, reparar antes.
function reseatInCar()
    if isSeated() then return true end
    local char, root, hum = getCharacterParts()
    if not root or not hum or hum.Health <= 0 then return false end
    local car, seat = locateTargetCar()
    if not car or not seat then
        setStatus(State.Phase, "No se encontro el auto para volver a subirse.")
        return false
    end
    State.LastKnownCar = car
    local _, _, ratio = getCarHealth(car)
    if car:GetAttribute("Dead") == true or ratio <= 0.05 then
        repairCarWithHammer(car)
    end
    local deadline = tick() + 9
    while tick() < deadline do
        if isSeated() then return true end
        local hoodPos = (seat.CFrame * CFrame.new(0, 0, -6.5)).Position
        if flatDist(hoodPos, root.Position) > 7 then
            -- Salto rapido hacia el auto esquivando zombis pegados
            local zombie, zdist = nearestZombie(20)
            local target = hoodPos
            if zombie and zdist < 12 then
                local away = Vector3.new(root.Position.X - zombie.Pos.X, 0,
                    root.Position.Z - zombie.Pos.Z)
                if away.Magnitude > 0.1 then
                    target = hoodPos + away.Unit * 5
                end
            end
            hum:MoveTo(target)
            hum.Jump = true
            task.wait(0.45)
        else
            if car:GetAttribute("Dead") == true then
                local p = car:FindFirstChildWhichIsA("ProximityPrompt", true)
                if p and fireproximityprompt then
                    pcall(function() fireproximityprompt(p) end)
                    pcall(function() fireproximityprompt(p, 0) end)
                end
                task.wait(0.2)
            end
            local sitPrompt = seat:FindFirstChild("SitPrompt")
                or seat:FindFirstChildOfClass("ProximityPrompt")
            if sitPrompt and fireproximityprompt then
                pcall(function() fireproximityprompt(sitPrompt) end)
                pcall(function() fireproximityprompt(sitPrompt, 0) end)
            end
            hum:ChangeState(Enum.HumanoidStateType.Seated)
            pcall(function() seat:Sit(hum) end)
            task.wait(0.3)
        end
    end
    return isSeated()
end

local function exitCar()
    local _, _, hum = getCharacterParts()
    if hum and hum.SeatPart then
        hum.Sit = false
        hum.Jump = true
        task.wait(0.35)
    end
    brakeCar()
end

-- ==============================================================================
-- RUTA: MARCADORES, GRABAR, IMPORTAR/EXPORTAR, BORRAR PUNTOS MALOS
-- ==============================================================================
local function ensureMarkersFolder()
    if MarkersFolder and MarkersFolder.Parent then return MarkersFolder end
    MarkersFolder = workspace:FindFirstChild("ChatarreroRouteMarkers")
    if not MarkersFolder then
        MarkersFolder = Instance.new("Folder")
        MarkersFolder.Name = "ChatarreroRouteMarkers"
        MarkersFolder.Parent = workspace
    end
    return MarkersFolder
end

local function redrawMarkers()
    local folder = ensureMarkersFolder()
    folder:ClearAllChildren()
    table.clear(MarkerInstances)
    for i, pos in ipairs(State.Waypoints) do
        local marker = Instance.new("Part")
        marker.Name = "ChatarreroNode_" .. i
        marker.Shape = Enum.PartType.Ball
        marker.Size = Vector3.new(1.8, 1.8, 1.8)
        marker.Material = Enum.Material.Neon
        marker.Color = (i == 1) and Color3.fromRGB(0, 255, 120)
            or Color3.fromRGB(255, 220, 0)
        marker.Anchored = true
        marker.CanCollide = false
        marker.CanTouch = false
        marker.CanQuery = false
        marker.CastShadow = false
        marker.Position = pos - Vector3.new(0, 1.4, 0)
        marker.Parent = folder
        table.insert(MarkerInstances, marker)
    end
end

local function addWaypoint(pos)
    table.insert(State.Waypoints, pos)
    State.LastRecordPos = pos
    redrawMarkers()
    RouteLogger:Add("Punto %d: (%.1f, %.1f, %.1f)", #State.Waypoints, pos.X, pos.Y, pos.Z)
end

local function exportRoute()
    if #State.Waypoints == 0 then
        setStatus(State.Phase, "Sin puntos para exportar.")
        return
    end
    local clean = {}
    for _, v in ipairs(State.Waypoints) do
        table.insert(clean, {
            math.floor(v.X * 10) / 10,
            math.floor(v.Y * 10) / 10,
            math.floor(v.Z * 10) / 10,
        })
    end
    local json = HttpService:JSONEncode(clean)
    copyToClipboard(json)
    RouteLogger:Add("Ruta exportada: %d puntos copiados", #State.Waypoints)
    setStatus(State.Phase, string.format("Ruta de %d puntos copiada al portapapeles.", #State.Waypoints))
end

local function importRoute(text)
    if not text or #text < 5 then
        setStatus(State.Phase, "Pega el JSON de la ruta primero.")
        return false
    end
    local ok, decoded = pcall(function() return HttpService:JSONDecode(text) end)
    if not ok or type(decoded) ~= "table" then
        setStatus(State.Phase, "Formato de ruta invalido.")
        return false
    end
    table.clear(State.Waypoints)
    for _, pt in ipairs(decoded) do
        if type(pt) == "table" and pt[1] and pt[2] and pt[3] then
            table.insert(State.Waypoints, Vector3.new(pt[1], pt[2], pt[3]))
        end
    end
    redrawMarkers()
    RouteLogger:Add("Ruta importada: %d puntos", #State.Waypoints)
    setStatus(State.Phase, string.format("Ruta cargada: %d puntos.", #State.Waypoints))
    return true
end

-- Seguir la ruta grabada (ida). Salta puntos imposibles.
local function followRoute(reverse)
    local points = State.Waypoints
    if #points < 2 then return false end
    local from = reverse and #points or 1
    local to = reverse and 1 or #points
    local step = reverse and -1 or 1
    for i = from, to, step do
        if not State.Running then return false end
        if State.EmergencyReturn and not reverse then return false end
        local must, why = mustReturnNow()
        if must and not reverse then
            setStatus("Regreso", why .. ". Cortando ruta.")
            return false
        end
        setStatus(reverse and "Regreso por ruta" or "Zona militar",
            string.format("Punto %d/%d", i, #points))
        observeGoldenPiles()
        driveTo(points[i], { Phase = State.Phase })
        maybeRefuelOnRoute()
    end
    return true
end

-- ==============================================================================
-- MONTICULOS DE CHATARRA + REGISTRADOR TEMPORAL DE DORADOS
-- ==============================================================================
local function partOf(obj)
    if obj:IsA("BasePart") then return obj end
    return obj.PrimaryPart or obj:FindFirstChildWhichIsA("BasePart")
end

local function isScrapPile(obj)
    local n = obj.Name:lower()
    local itemType = tostring(obj:GetAttribute("ItemType") or ""):lower()
    if itemType == "food" or n:find("carrot") then return false end
    -- Objetos sueltos arrastrables (ItemDrag) no son monticulos: son del ZHUB
    if obj:FindFirstChild("ItemDrag", true) then return false end
    return n:find("scrap") or n:find("chatarra") or n:find("refined")
        or n:find("metal pile") or n:find("junk")
end

local function isGoldenPile(obj)
    local n = obj.Name:lower()
    return n:find("refined") or n:find("golden") or n:find("dorad")
        or obj:GetAttribute("Golden") == true
        or obj:GetAttribute("Rarity") == "Golden"
end

local function scanScrapPiles(centerPos, radius)
    local piles = {}
    for _, folderName in ipairs({"Structures", "DroppedItems"}) do
        local folder = workspace:FindFirstChild(folderName)
        if folder then
            for _, obj in ipairs(folder:GetChildren()) do
                if (obj:IsA("Model") or obj:IsA("BasePart")) and isScrapPile(obj) then
                    local part = partOf(obj)
                    if part and flatDist(part.Position, centerPos) <= radius then
                        table.insert(piles, {
                            Obj = obj, Part = part, Pos = part.Position,
                            Golden = isGoldenPile(obj),
                        })
                    end
                end
            end
        end
    end
    return piles
end

-- Registrador temporal: anota cuando aparecen/desaparecen monticulos dorados
-- cerca de la ruta militar, con dia y hora, para aprender el respawn.
local GoldenSeen = {} -- [clave posicion] = { FirstSeen=, LastSeen=, Present= }
function observeGoldenPiles()
    if not Config.GoldenLoggerEnabled then return end
    local piles = scanScrapPiles(myPosition(), 160)
    local now = tick()
    local presentKeys = {}
    for _, pile in ipairs(piles) do
        if pile.Golden then
            local key = string.format("%.0f,%.0f",
                math.floor(pile.Pos.X / 5) * 5, math.floor(pile.Pos.Z / 5) * 5)
            presentKeys[key] = true
            local rec = GoldenSeen[key]
            if not rec then
                GoldenSeen[key] = { FirstSeen = now, LastSeen = now, Present = true }
                GoldenLogger:Add(
                    "DORADO presente en (%.0f, %.0f, %.0f) | dia %d | reloj %.2f",
                    pile.Pos.X, pile.Pos.Y, pile.Pos.Z, getCurrentDay(), Lighting.ClockTime)
            else
                if not rec.Present then
                    GoldenLogger:Add(
                        "DORADO REAPARECIO en (%s) tras %.0fs ausente | dia %d | reloj %.2f",
                        key, now - rec.LastSeen, getCurrentDay(), Lighting.ClockTime)
                    rec.FirstSeen = now
                end
                rec.Present = true
                rec.LastSeen = now
            end
        end
    end
    for key, rec in pairs(GoldenSeen) do
        if rec.Present and not presentKeys[key] then
            -- Solo marcar ausente si estamos cerca de donde estaba
            local kx, kz = key:match("^(-?%d+),(-?%d+)$")
            if kx and flatDist(myPosition(), Vector3.new(tonumber(kx), 0, tonumber(kz))) < 160 then
                rec.Present = false
                rec.LastSeen = now
                GoldenLogger:Add("DORADO ya no esta en (%s) | dia %d | reloj %.2f",
                    key, getCurrentDay(), Lighting.ClockTime)
            end
        end
    end
end

-- ==============================================================================
-- CARRETERAS CERCANAS A BASE (spider.lua Auto-Pistas, simplificado)
-- ==============================================================================
local RoadNodes = {}
local RoadNodesScanned = false
local function scanRoadNodes()
    if RoadNodesScanned then return end
    RoadNodesScanned = true
    local mapFolder = workspace:FindFirstChild("Map")
        or workspace:FindFirstChild("Tiles") or workspace
    local count = 0
    for _, desc in ipairs(mapFolder:GetDescendants()) do
        if desc:IsA("BasePart") or desc:IsA("Model") then
            local n = desc.Name:lower()
            local isRoad = (n:find("straight") or n:find("road") or n:find("pista")
                or n:find("corner") or n:find("tsection"))
                and not (n:find("sign") or n:find("light") or n:find("lamp") or n:find("railing"))
            if isRoad then
                local part = partOf(desc)
                if part then
                    local pos = part.Position
                    local distBase = flatDist(pos, Config.BaseCenter)
                    if distBase >= 92 and distBase <= Config.RoadFarmMaxBaseDist + 120 then
                        local duplicate = false
                        for _, node in ipairs(RoadNodes) do
                            if flatDist(node.Pos, pos) < 20 then
                                duplicate = true
                                break
                            end
                        end
                        if not duplicate then
                            table.insert(RoadNodes, {
                                Pos = Vector3.new(pos.X, 0.6, pos.Z),
                                LastVisited = 0,
                            })
                            count = count + 1
                        end
                    end
                end
            end
        end
    end
    RouteLogger:Add("Carreteras mapeadas cerca de base: %d nodos", count)
end

local IgnoredPilesUntil = {}
local function farmRoadsStep()
    scanRoadNodes()
    local myPos = myPosition()
    -- 1) Monticulo de chatarra mas cercano dentro del radio de busqueda
    local piles = scanScrapPiles(myPos, Config.ScrapSearchRadius)
    local best, bestDist = nil, math.huge
    for _, pile in ipairs(piles) do
        local ignoredUntil = IgnoredPilesUntil[pile.Obj]
        if not ignoredUntil or tick() > ignoredUntil then
            if flatDist(pile.Pos, Config.BaseCenter) <= Config.RoadFarmMaxBaseDist + 80 then
                local d = flatDist(pile.Pos, myPos)
                if d < bestDist then
                    best, bestDist = pile, d
                end
            end
        end
    end
    if best then
        setStatus("Carreteras", string.format(
            "Aplastando monticulo a %.0f studs%s", bestDist, best.Golden and " (dorado)" or ""))
        local dir = Vector3.new(best.Pos.X - myPos.X, 0, best.Pos.Z - myPos.Z)
        local overshoot = best.Pos
        if dir.Magnitude > 1 then
            overshoot = best.Pos + dir.Unit * Config.CrushOvershoot
        end
        local reached = driveTo(overshoot, {
            Speed = Config.RoadFarmSpeed, Tolerance = 7,
            Timeout = 10 + bestDist * 0.06, Phase = "Carreteras",
        })
        if not reached then
            IgnoredPilesUntil[best.Obj] = tick() + 60
        end
        return
    end
    -- 2) Sin monticulos: ir al nodo de carretera menos visitado cercano
    local bestNode, bestScore = nil, math.huge
    for _, node in ipairs(RoadNodes) do
        if flatDist(node.Pos, Config.BaseCenter) <= Config.RoadFarmMaxBaseDist then
            local d = flatDist(node.Pos, myPos)
            if d > 25 and d < 320 then
                local score = d - math.min(tick() - node.LastVisited, 180)
                if score < bestScore then
                    bestScore, bestNode = score, node
                end
            end
        end
    end
    if bestNode then
        bestNode.LastVisited = tick()
        setStatus("Carreteras", "Recorriendo carreteras cercanas a base...")
        driveTo(bestNode.Pos, {
            Speed = Config.RoadFarmSpeed, Tolerance = 16,
            Timeout = 14, Phase = "Carreteras",
        })
    else
        setStatus("Carreteras", "Sin carreteras/monticulos cerca; esperando...")
        task.wait(2)
    end
end

-- ==============================================================================
-- GASOLINA (main.lua/gasolina.lua + spider.lua) - EXPERIMENTAL
-- Secuencia: acercarse, contar zombis/densidad, bajarse solo si es seguro,
-- equipar arma y defenderse a pie, sacar gasolina del surtidor, echarla al
-- auto, repetir galones segun el dia, volver a subirse y continuar.
-- Todo queda en el registrador de repostaje con boton "Copiar Datos".
-- ==============================================================================
local function stationReady(index)
    local untilTick = State.StationCooldownUntil[index]
    return not untilTick or tick() >= untilTick
end

local function nearestStation(fromPos, maxDist, onlyReady)
    local best, bestIndex, bestDist = nil, nil, maxDist or math.huge
    for i, pos in ipairs(GAS_STATIONS) do
        if not onlyReady or stationReady(i) then
            local d = flatDist(pos, fromPos)
            if d < bestDist then
                best, bestIndex, bestDist = pos, i, d
            end
        end
    end
    return best, bestIndex, bestDist
end

local function triggerGasPrompt(stationPos)
    local fired = 0
    for _, prompt in ipairs(workspace:GetDescendants()) do
        if prompt:IsA("ProximityPrompt") then
            local parent = prompt.Parent
            local pos = parent and (parent:IsA("BasePart") and parent.Position
                or (parent:IsA("Attachment") and parent.WorldPosition))
            if pos and (pos - stationPos).Magnitude <= 32 then
                local text = (prompt.ObjectText .. " " .. prompt.ActionText):lower()
                if text:find("gas") or text:find("fuel") or text:find("surtidor")
                    or text:find("usar") or text:find("use") then
                    prompt.HoldDuration = 0
                    prompt.RequiresLineOfSight = false
                    prompt.MaxActivationDistance = 50
                    if fireproximityprompt then
                        pcall(function() fireproximityprompt(prompt) end)
                        pcall(function() fireproximityprompt(prompt, 0) end)
                        fired = fired + 1
                    end
                    RefuelLogger:Add("Prompt surtidor: '%s' / '%s' a %.0f studs",
                        prompt.ObjectText, prompt.ActionText, (pos - stationPos).Magnitude)
                end
            end
        end
    end
    return fired
end

local function findFuelCanTool()
    local char = lp.Character
    local bp = lp:FindFirstChild("Backpack")
    for _, cont in ipairs({char, bp}) do
        if cont then
            for _, tool in ipairs(cont:GetChildren()) do
                if tool:IsA("Tool") then
                    local n = tool.Name:lower()
                    if (n == "fuel" or n == "refined fuel" or n:find("fuel")
                        or n:find("gasolina")) and not n:find("mask") then
                        return tool
                    end
                end
            end
        end
    end
    return nil
end

local function getFuelReceptor(car, seat)
    for _, desc in ipairs(car:GetDescendants()) do
        if desc:IsA("BasePart") then
            local n = desc.Name:lower()
            if n:find("fuel") or n:find("tank") or n:find("gas") or n:find("cap") then
                return desc, desc.Position
            end
        end
    end
    local refCF = (seat and seat.CFrame) or CFrame.new()
    return car.PrimaryPart or seat, (refCF * CFrame.new(-3.4, 0.8, 5.2)).Position
end

-- Echar un galon al auto: herramienta en mano junto al tanque y/o acoplar
-- el galon suelto al receptor (metodo spider.lua). EXPERIMENTAL.
local function pourFuelIntoCar(car, seat)
    local char, root, hum = getCharacterParts()
    if not char or not root or not hum then return false end
    local receptor, tankPos = getFuelReceptor(car, seat)
    local fuelTool = findFuelCanTool()
    if fuelTool then
        RefuelLogger:Add("Galon en inventario: '%s', equipando junto al tanque", fuelTool.Name)
        hum:MoveTo(tankPos)
        task.wait(0.8)
        if fuelTool.Parent ~= char then
            hum:EquipTool(fuelTool)
            task.wait(0.1)
        end
        pcall(function() fuelTool:Activate() end)
        for _, remoteName in ipairs({"Use", "Pour", "Refuel", "Consume"}) do
            local remote = fuelTool:FindFirstChild(remoteName)
            if remote and remote:IsA("RemoteEvent") then
                pcall(function() remote:FireServer(car) end)
                RefuelLogger:Add("Remote de galon disparado: %s", remoteName)
            end
        end
        task.wait(0.6)
        return true
    end
    -- Galon suelto en el suelo cerca: acoplarlo al tanque (spider.lua)
    local dropped = workspace:FindFirstChild("DroppedItems")
    if dropped then
        for _, item in ipairs(dropped:GetChildren()) do
            local n = item.Name:lower()
            if (n == "fuel" or n == "refined fuel" or n:find("fuel"))
                and not n:find("mask") then
                local part = partOf(item)
                if part and flatDist(part.Position, root.Position) <= 45 then
                    RefuelLogger:Add("Galon suelto '%s' a %.0f studs: acoplando al tanque",
                        item.Name, flatDist(part.Position, root.Position))
                    if item:IsA("Model") then
                        for _, p in ipairs(item:GetDescendants()) do
                            if p:IsA("BasePart") then p.Anchored = false end
                        end
                        item:PivotTo(CFrame.new(tankPos))
                    else
                        part.Anchored = false
                        part.CFrame = CFrame.new(tankPos)
                    end
                    if firetouchinterest and receptor then
                        pcall(function()
                            firetouchinterest(part, receptor, 0)
                            firetouchinterest(part, receptor, 1)
                        end)
                    end
                    task.wait(0.6)
                    return true
                end
            end
        end
    end
    RefuelLogger:Add("No se encontro galon ni en inventario ni suelto cerca")
    return false
end

local function refuelAtStation(stationPos, stationIndex)
    local car, seat = getCurrentVehicle()
    if not car or not seat then return false end
    local isDay = scanDayNight()
    if not isDay then
        RefuelLogger:Add("Repostaje cancelado: es de noche")
        return false
    end
    local _, _, fuelBefore = getCarFuel(car)
    RefuelLogger:Add("=== Repostaje estacion %d en (%.0f, %.0f) | gasolina %d%% | dia %d ===",
        stationIndex, stationPos.X, stationPos.Z, fuelBefore, getCurrentDay())

    -- Acercarse en auto
    setStatus("Gasolina", "Acercandose a la gasolinera...")
    driveTo(stationPos, { Tolerance = 14, Timeout = 40, Phase = "Gasolina" })
    brakeCar()
    car, seat = getCurrentVehicle()
    if not car or not seat then return false end

    -- Contar zombis y densidad antes de bajarse
    local safe, total, cluster, nearest, reason = exitSafety(stationPos)
    RefuelLogger:Add("Seguridad: total=%d grupo=%d cercano=%.0f -> %s (%s)",
        total, cluster, nearest, safe and "SE BAJA" or "NO SE BAJA", reason)
    if not safe then
        setStatus("Gasolina", "No se baja: " .. reason)
        State.StationCooldownUntil[stationIndex] = tick() + 60
        return false
    end

    State.Refueling = true
    State.OnFootCombat = true
    exitCar()
    ensureWeaponEquipped()

    local gallonsWanted = (getCurrentDay() >= Config.TwoGallonsFromDay) and 2 or 1
    RefuelLogger:Add("Galones a echar: %d (dia %d)", gallonsWanted, getCurrentDay())
    local poured = 0
    for gallon = 1, gallonsWanted do
        if not State.Running then break end
        -- Defender a pie mientras se acerca al surtidor
        local _, root, hum = getCharacterParts()
        if root and hum then
            hum:MoveTo(stationPos)
        end
        local walkDeadline = tick() + 6
        while tick() < walkDeadline do
            onFootDefendStep()
            local _, r = getCharacterParts()
            if r and flatDist(r.Position, stationPos) <= 10 then break end
            task.wait(0.25)
        end
        -- Sacar gasolina del surtidor
        local fired = triggerGasPrompt(stationPos)
        RefuelLogger:Add("Galon %d: prompts disparados=%d", gallon, fired)
        local waitDeadline = tick() + 3
        while tick() < waitDeadline and not findFuelCanTool() do
            onFootDefendStep()
            task.wait(0.3)
        end
        -- Echarla al auto (defendiendose entre tanto)
        onFootDefendStep()
        local carNow, seatNow = locateTargetCar()
        if carNow and pourFuelIntoCar(carNow, seatNow) then
            poured = poured + 1
        end
        local _, _, fuelNow = getCarFuel(carNow or car)
        RefuelLogger:Add("Galon %d echado: gasolina ahora %d%%", gallon, fuelNow)
        onFootDefendStep()
    end

    State.StationCooldownUntil[stationIndex] = tick() + Config.StationCooldownSeconds
    local _, _, fuelAfter = getCarFuel(car)
    RefuelLogger:Add("=== Fin repostaje: %d galones, gasolina %d%% -> %d%%, cooldown %ds ===",
        poured, fuelBefore, fuelAfter, Config.StationCooldownSeconds)
    State.OnFootCombat = false
    State.Refueling = false
    setStatus("Gasolina", "Volviendo al auto...")
    reseatInCar()
    return poured > 0
end

-- Si la gasolina baja de 50 y hay una estacion lista cerca de la ruta, parar.
-- No para en todas: solo cuando la encuentra en el camino.
function maybeRefuelOnRoute()
    if not State.Running or State.Refueling then return false end
    local car = getCurrentVehicle()
    if not car then return false end
    local _, _, fuelPct = getCarFuel(car)
    if fuelPct >= Config.LowFuelThreshold then return false end
    local isDay = scanDayNight()
    if not isDay then return false end
    local stationPos, index, dist = nearestStation(
        myPosition(), Config.StationDetourRadius, true)
    if not stationPos then return false end
    setStatus("Gasolina", string.format(
        "Gasolina %d%%: desvio a gasolinera a %.0f studs", fuelPct, dist))
    return refuelAtStation(stationPos, index)
end

-- Al salir de base con gasolina baja: buscar gasolina ANTES de zona militar
local function refuelBeforeMilitaryIfNeeded()
    local car = getCurrentVehicle()
    if not car then return end
    local _, _, fuelPct = getCarFuel(car)
    if fuelPct >= Config.LowFuelThreshold then return end
    setStatus("Gasolina", string.format(
        "Sale con %d%%: buscando gasolina antes de la zona militar", fuelPct))
    local stationPos, index = nearestStation(myPosition(), 900, true)
    if stationPos then
        refuelAtStation(stationPos, index)
    else
        setStatus("Gasolina", "Sin gasolinera lista cerca; sigue a zona militar.")
    end
end

-- ==============================================================================
-- TELETRANSPORTE ZHUB INSTANT CFRAME CON ENTREGA SUAVE (toggle)
-- Base: spider.lua (alcance 8-12 studs, CFrame puro a base, ItemDrag vivo).
-- Mejora pedida por lincoln: que los metales/chatarra no se danen al llegar.
-- spider.lua entregaba todos en el mismo punto +-2 studs aleatorios, a
-- Y=2.6, con velocidad cero solo despues del salto y 4 objetos por pulso
-- cada 0.12s: podian caer unos sobre otros y golpearse.
-- Aqui: freno total antes y despues, orientacion estable (sin giro),
-- altura minima configurable, rejilla de entrega repartida y escalonada
-- en el tiempo, menos objetos por pulso, verificacion de llegada y
-- registro completo con boton "Copiar Datos".
-- OJO: no se afirma que elimine el dano sin probarlo en juego.
-- ==============================================================================
local ZhubDeliveryIndex = 0
local function nextDeliveryPoint()
    ZhubDeliveryIndex = ZhubDeliveryIndex + 1
    local cols = math.max(Config.ZhubGridCols, 1)
    local idx = (ZhubDeliveryIndex - 1) % (cols * cols)
    local col = idx % cols
    local row = math.floor(idx / cols)
    local offsetX = (col - (cols - 1) / 2) * Config.ZhubGridSpacing
    local offsetZ = (row - (cols - 1) / 2) * Config.ZhubGridSpacing
    return Config.ZhubDeliveryPoint
        + Vector3.new(offsetX, Config.ZhubDeliveryHeight, offsetZ)
end

local function isMovableResource(entity)
    if not entity or not entity.Parent then return false end
    local n = entity.Name:lower()
    local itemType = tostring(entity:GetAttribute("ItemType") or ""):lower()
    if itemType == "food" or n:find("carrot") then return false end
    -- Debe tener ItemDrag vivo para no volverse fantasma (spider.lua)
    local drag = entity:FindFirstChild("ItemDrag", true)
        or entity:FindFirstChildWhichIsA("DragDetector", true)
    if not drag then return false end
    local isFuel = (n == "fuel" or n == "refined fuel" or n:find("fuel")
        or n:find("gas")) and not n:find("mask")
    local isMetalOrScrap = n:find("scrap") or n:find("refined metal")
        or n:find("metal") or n:find("chatarra") or n:find("barrel") or n:find("sheet")
    return isFuel or isMetalOrScrap or itemType == "resource"
end

local function freezePart(part)
    part.AssemblyLinearVelocity = Vector3.zero
    part.AssemblyAngularVelocity = Vector3.zero
end

local function deliverItemGently(entity, mainPart)
    if not entity or not entity.Parent or not mainPart or not mainPart.Parent then
        return false
    end
    local beforePos = mainPart.Position
    local beforeVel = mainPart.AssemblyLinearVelocity.Magnitude
    -- 1) Frenar ANTES del salto y desanclar
    if entity:IsA("Model") then
        for _, p in ipairs(entity:GetDescendants()) do
            if p:IsA("BasePart") then
                p.Anchored = false
                freezePart(p)
            end
        end
    else
        mainPart.Anchored = false
        freezePart(mainPart)
    end
    -- 2) Punto de entrega repartido en rejilla, altura minima, sin giro:
    --    se conserva solo el yaw actual para que no caiga de canto girando
    local dest = nextDeliveryPoint()
    local _, yaw = mainPart.CFrame:ToEulerAnglesYXZ()
    local targetCF = CFrame.new(dest) * CFrame.Angles(0, yaw, 0)
    if entity:IsA("Model") then
        entity:PivotTo(targetCF)
    else
        mainPart.CFrame = targetCF
    end
    -- 3) Frenar DESPUES y dejar asentar quieto un instante
    freezePart(mainPart)
    task.wait(Config.ZhubSettleTime)
    if mainPart.Parent then
        freezePart(mainPart)
    end
    -- 4) Verificacion de llegada
    local afterPos = mainPart.Parent and mainPart.Position or nil
    local afterVel = mainPart.Parent and mainPart.AssemblyLinearVelocity.Magnitude or -1
    local arrived = afterPos ~= nil
        and flatDist(afterPos, Config.ZhubDeliveryPoint) <= Config.ZhubVerifyRadius
        and afterVel < 5
    ZhubLogger:Add(
        "%s | antes (%.0f, %.0f, %.0f) vel %.1f -> destino (%.1f, %.1f, %.1f) "
        .. "-> despues %s vel %.1f | %s",
        entity.Name, beforePos.X, beforePos.Y, beforePos.Z, beforeVel,
        dest.X, dest.Y, dest.Z,
        afterPos and string.format("(%.0f, %.0f, %.0f)", afterPos.X, afterPos.Y, afterPos.Z)
            or "desaparecio",
        afterVel, arrived and "LLEGO OK" or "REVISAR")
    return arrived
end

local RecentlyTeleported = {}
local function zhubPulse(gen)
    local _, root = getCharacterParts()
    local dropped = workspace:FindFirstChild("DroppedItems")
    if not root or not dropped then return end
    local candidates = {}
    for _, item in ipairs(dropped:GetChildren()) do
        if not (RecentlyTeleported[item] and tick() < RecentlyTeleported[item]) then
            if isMovableResource(item) then
                local mainPart = partOf(item)
                if mainPart then
                    local distToMe = (mainPart.Position - root.Position).Magnitude
                    local distToBase = flatDist(mainPart.Position, Config.ZhubDeliveryPoint)
                    if distToBase > Config.GeneratorSafeRadius
                        and distToMe <= Config.ZhubReachDistance then
                        table.insert(candidates, {
                            Entity = item, Part = mainPart, Dist = distToMe,
                        })
                    end
                end
            end
        end
    end
    table.sort(candidates, function(a, b) return a.Dist < b.Dist end)
    local count = math.min(#candidates, Config.ZhubItemsPerPulse)
    for i = 1, count do
        if gen ~= State.Generation or not Config.ZhubEnabled then break end
        local c = candidates[i]
        RecentlyTeleported[c.Entity] = tick() + 2
        deliverItemGently(c.Entity, c.Part)
        -- Escalonar: no soltar el siguiente encima del anterior
        if i < count then
            task.wait(Config.ZhubStaggerDelay)
        end
    end
end

-- ==============================================================================
-- PARACHOQUES LETAL OPTIMIZADO (toggle)
-- ==============================================================================
local Bumper = { Hitbox = nil, Connection = nil, Car = nil, Debounce = {}, WeaponRemote = nil, WeaponType = nil }

local function bumperClear()
    if Bumper.Connection then
        Bumper.Connection:Disconnect()
        Bumper.Connection = nil
    end
    if Bumper.Hitbox and Bumper.Hitbox.Parent then
        Bumper.Hitbox:Destroy()
    end
    Bumper.Hitbox = nil
    Bumper.Car = nil
    table.clear(Bumper.Debounce)
end

local function bumperWeaponRemote()
    if Bumper.WeaponRemote and Bumper.WeaponRemote.Parent then
        return Bumper.WeaponRemote, Bumper.WeaponType
    end
    Bumper.WeaponRemote, Bumper.WeaponType = nil, nil
    local bp = lp:FindFirstChild("Backpack")
    for _, cont in ipairs({lp.Character, bp}) do
        if cont then
            for _, tool in ipairs(cont:GetChildren()) do
                if tool:IsA("Tool") then
                    local melee = tool:FindFirstChild("HitTargets")
                    local gun = tool:FindFirstChild("ProjectileHit")
                    if melee and melee:IsA("RemoteEvent") then
                        Bumper.WeaponRemote, Bumper.WeaponType = melee, "melee"
                        return melee, "melee"
                    elseif gun and gun:IsA("RemoteEvent") then
                        Bumper.WeaponRemote, Bumper.WeaponType = gun, "gun"
                        return gun, "gun"
                    end
                end
            end
        end
    end
    return nil, nil
end

local function bumperSetup(car, seat)
    bumperClear()
    if not Config.BumperEnabled or not car or not seat then return end
    Bumper.Car = car
    local hitbox = Instance.new("Part")
    hitbox.Name = "ChatarreroBumperHitbox"
    hitbox.Size = car:GetExtentsSize()
        + Vector3.new(Config.BumperExpansion, 1.5, Config.BumperExpansion)
    hitbox.CFrame = seat.CFrame
    hitbox.Transparency = 1
    hitbox.CanCollide = false
    hitbox.CanTouch = true
    hitbox.Massless = true
    hitbox.Parent = car
    local weld = Instance.new("WeldConstraint")
    weld.Part0 = seat
    weld.Part1 = hitbox
    weld.Parent = hitbox
    Bumper.Hitbox = hitbox
    Bumper.Connection = hitbox.Touched:Connect(function(hit)
        if not Config.BumperEnabled or not hit or not hit.Parent then return end
        local model = hit:FindFirstAncestorOfClass("Model")
        if not model or model == lp.Character
            or Players:GetPlayerFromCharacter(model) then
            return
        end
        -- Solo zombis y monticulos: ayuda a destruir chatarra al rozarla
        local isPile = isScrapPile(model)
        local hum = model:FindFirstChildOfClass("Humanoid")
        if not isPile and not (hum and hum.Health > 0) then return end
        if Bumper.Debounce[model] then return end
        Bumper.Debounce[model] = true
        task.delay(Config.BumperDebounce, function()
            Bumper.Debounce[model] = nil
        end)
        local root = model:FindFirstChild("HumanoidRootPart")
            or model:FindFirstChild("Torso") or model.PrimaryPart
        if root then
            pcall(function()
                root.AssemblyLinearVelocity = Vector3.new(0, -Config.BumperSmashForce, 0)
            end)
        end
        if Config.BumperGhostDamage and hum and hum.Health > 0 and root then
            local remote, rType = bumperWeaponRemote()
            if remote then
                pcall(function()
                    if rType == "melee" then
                        remote:FireServer({model})
                    else
                        remote:FireServer(root, root.Position)
                    end
                end)
            end
        end
    end)
end

-- ==============================================================================
-- ANTILAG DE PRUEBA (apagado por defecto, conservador y reversible)
-- No destruye nada: desactiva emisores de particulas/haces muy lejanos y
-- los restaura al apagar. Muestra FPS/RAM en el panel.
-- ==============================================================================
local AntiLagDisabled = {} -- [instancia] = Enabled original
local function antiLagRestore()
    for inst, wasEnabled in pairs(AntiLagDisabled) do
        if inst and inst.Parent then
            pcall(function() inst.Enabled = wasEnabled end)
        end
    end
    table.clear(AntiLagDisabled)
end

local function antiLagStep()
    local _, root = getCharacterParts()
    if not root then return end
    local changed = 0
    for _, folderName in ipairs({"Debris", "Ignore", "Characters"}) do
        local folder = workspace:FindFirstChild(folderName)
        if folder then
            for _, desc in ipairs(folder:GetDescendants()) do
                if (desc:IsA("ParticleEmitter") or desc:IsA("Beam") or desc:IsA("Trail"))
                    and desc.Enabled and not AntiLagDisabled[desc] then
                    local parentPart = desc:FindFirstAncestorOfClass("BasePart")
                    if parentPart
                        and flatDist(parentPart.Position, root.Position) > Config.AntiLagFarDistance then
                        AntiLagDisabled[desc] = desc.Enabled
                        pcall(function() desc.Enabled = false end)
                        changed = changed + 1
                    end
                end
            end
        end
    end
    if changed > 0 then
        RouteLogger:Add("AntiLAG prueba: %d emisores lejanos desactivados (reversible)", changed)
    end
end

-- ==============================================================================
-- EMERGENCIA + RUTINA AUTOMATICA DE DIA
-- Sin reanudar donde iba: cada activacion decide segun dia/noche y empieza
-- de cero. De dia: comer, revisar, gasolina si falta, zona militar por ruta
-- grabada, carreteras cercanas, regreso calculado antes de la noche.
-- ==============================================================================
local function checkEmergency()
    local hpPct = getPlayerStats()
    local car = getCurrentVehicle() or State.LastKnownCar
    local _, _, carRatio = getCarHealth(car)
    if hpPct <= Config.EmergencyHpPct then
        return true, string.format("Vida personaje %d%%", hpPct)
    end
    if car and carRatio <= Config.EmergencyCarRatio then
        return true, string.format("Vida auto %.0f%%", carRatio * 100)
    end
    local safe, total, cluster = exitSafety(myPosition())
    if not isSeated() and not safe and total > Config.MaxZombiesToExit then
        return true, string.format("Rodeado a pie: %d zombis (grupo %d)", total, cluster)
    end
    return false, nil
end

local function returnToBase()
    setStatus("Regreso", "Volviendo a la base...")
    if not isSeated() then
        reseatInCar()
    end
    -- Si esta lejos y hay ruta, volver en reversa por la ruta grabada
    local distBase = flatDist(myPosition(), Config.BaseCenter)
    if #State.Waypoints >= 2 and distBase > 350 then
        followRoute(true)
    end
    driveTo(Config.ZhubDeliveryPoint, {
        Tolerance = 22, Timeout = 90, Phase = "Regreso",
    })
    brakeCar()
    setStatus("En base", "En la base. Esperando el siguiente dia.")
end

local function routineLoop(gen)
    while gen == State.Generation and State.Running do
        local isDay, remaining = scanDayNight()
        if not isDay then
            -- De noche no farmea: si esta fuera, regresa; si no, espera
            if flatDist(myPosition(), Config.BaseCenter) > 120 then
                returnToBase()
            else
                setStatus("Noche", "Es de noche. Esperando el amanecer en base.")
                task.wait(3)
            end
        else
            State.EmergencyReturn = false
            -- 1) Preparacion: comer y revisar todo antes de salir
            eatBeforeLeaving()
            local hpPct, hungerPct = getPlayerStats()
            local car = getCurrentVehicle()
            if not car then
                setStatus("Preparacion", "Subiendose al auto para salir...")
                reseatInCar()
                car = getCurrentVehicle()
            end
            if not car then
                setStatus("Preparacion", "Sin auto: no puede salir. Reintentando...")
                task.wait(4)
            else
                local _, _, carRatio = getCarHealth(car)
                local _, _, fuelPct = getCarFuel(car)
                setStatus("Preparacion", string.format(
                    "Vida %d%% | Hambre %d%% | Auto %.0f%% | Gasolina %d%% | Dia %d | Quedan ~%ds",
                    hpPct, hungerPct, carRatio * 100, fuelPct, getCurrentDay(), remaining))
                -- 2) Gasolina antes de la zona militar si sale baja
                refuelBeforeMilitaryIfNeeded()
                -- 3) Zona militar por ruta grabada (monticulos dorados)
                if State.Running and #State.Waypoints >= 2 then
                    local must = mustReturnNow()
                    if not must then
                        setStatus("Zona militar", "Siguiendo ruta grabada...")
                        followRoute(false)
                    end
                elseif State.Running then
                    setStatus("Zona militar",
                        "Sin ruta grabada: se salta a carreteras. Graba/importa una ruta.")
                end
                -- 4) Carreteras cercanas a base hasta que toque regresar
                while gen == State.Generation and State.Running do
                    local emergency, why = checkEmergency()
                    if emergency then
                        State.EmergencyReturn = true
                        setStatus("Emergencia", why .. ": escapando a la base.")
                        break
                    end
                    local must, whyReturn = mustReturnNow()
                    if must then
                        setStatus("Regreso", whyReturn)
                        break
                    end
                    if not isSeated() then
                        reseatInCar()
                    end
                    maybeRefuelOnRoute()
                    farmRoadsStep()
                    task.wait(0.15)
                end
                -- 5) Regreso calculado antes de la noche / emergencia
                if gen == State.Generation and State.Running then
                    returnToBase()
                end
            end
        end
        task.wait(0.5)
    end
end

-- ==============================================================================
-- GUI PROPIA LIGERA (sin Fluent)
-- ==============================================================================
local Gui = {}
local function makeGui()
    local screenGui = Instance.new("ScreenGui")
    screenGui.Name = "ChatarreroGui"
    screenGui.ResetOnSpawn = false
    if gethui then
        screenGui.Parent = gethui()
    elseif syn and syn.protect_gui then
        syn.protect_gui(screenGui)
        screenGui.Parent = game:GetService("CoreGui")
    else
        screenGui.Parent = lp:WaitForChild("PlayerGui")
    end
    Gui.Screen = screenGui

    local frame = Instance.new("Frame")
    frame.Name = "Main"
    frame.Size = UDim2.new(0, 330, 0, 560)
    frame.Position = UDim2.new(0, 14, 0.5, -280)
    frame.BackgroundColor3 = Color3.fromRGB(22, 24, 30)
    frame.BorderSizePixel = 0
    frame.Active = true
    frame.Draggable = true
    frame.Parent = screenGui
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 10)
    corner.Parent = frame
    Gui.Frame = frame

    local title = Instance.new("TextLabel")
    title.Size = UDim2.new(1, 0, 0, 30)
    title.BackgroundTransparency = 1
    title.Text = "🚜 CHATARRERO"
    title.TextColor3 = Color3.fromRGB(255, 220, 120)
    title.Font = Enum.Font.GothamBold
    title.TextSize = 17
    title.Parent = frame

    local y = 34
    local function button(text, color, height, callback)
        local btn = Instance.new("TextButton")
        btn.Size = UDim2.new(1, -16, 0, height or 32)
        btn.Position = UDim2.new(0, 8, 0, y)
        btn.BackgroundColor3 = color
        btn.TextColor3 = Color3.fromRGB(255, 255, 255)
        btn.Font = Enum.Font.GothamBold
        btn.TextSize = 13
        btn.Text = text
        btn.AutoButtonColor = true
        btn.Parent = frame
        local c = Instance.new("UICorner")
        c.CornerRadius = UDim.new(0, 7)
        c.Parent = btn
        y = y + (height or 32) + 6
        if callback then
            connect(btn.MouseButton1Click, callback)
        end
        return btn
    end
    local function halfButtons(leftText, leftColor, leftCb, rightText, rightColor, rightCb)
        local left = Instance.new("TextButton")
        left.Size = UDim2.new(0.5, -11, 0, 30)
        left.Position = UDim2.new(0, 8, 0, y)
        left.BackgroundColor3 = leftColor
        left.TextColor3 = Color3.fromRGB(255, 255, 255)
        left.Font = Enum.Font.GothamBold
        left.TextSize = 11
        left.Text = leftText
        left.Parent = frame
        local right = left:Clone()
        right.Position = UDim2.new(0.5, 3, 0, y)
        right.BackgroundColor3 = rightColor
        right.Text = rightText
        right.Parent = frame
        for _, b in ipairs({left, right}) do
            local c = Instance.new("UICorner")
            c.CornerRadius = UDim.new(0, 7)
            c.Parent = b
        end
        y = y + 36
        if leftCb then connect(left.MouseButton1Click, leftCb) end
        if rightCb then connect(right.MouseButton1Click, rightCb) end
        return left, right
    end

    -- BOTON DE PARADA DE EMERGENCIA: primero y prominente
    Gui.StopButton = button("🛑 PARADA DE EMERGENCIA", Color3.fromRGB(200, 30, 40), 46,
        function() stopAll("Parada de emergencia pulsada.") end)

    local status = Instance.new("TextLabel")
    status.Size = UDim2.new(1, -16, 0, 74)
    status.Position = UDim2.new(0, 8, 0, y)
    status.BackgroundColor3 = Color3.fromRGB(34, 38, 48)
    status.TextColor3 = Color3.fromRGB(235, 240, 250)
    status.Font = Enum.Font.Gotham
    status.TextSize = 12
    status.TextWrapped = true
    status.TextYAlignment = Enum.TextYAlignment.Top
    status.Text = "Estado..."
    status.Parent = frame
    local sc = Instance.new("UICorner")
    sc.CornerRadius = UDim.new(0, 7)
    sc.Parent = status
    Gui.Status = status
    y = y + 80

    Gui.StartButton = button("▶ INICIAR RUTINA DE DIA", Color3.fromRGB(30, 150, 70), 38,
        function()
            if State.Running then
                stopRoutine()
            else
                startRoutine()
            end
        end)

    Gui.RecordButton = button("⏺ GRABAR RUTA: OFF", Color3.fromRGB(70, 80, 110), 32,
        function()
            State.Recording = not State.Recording
            State.LastRecordPos = nil
            Gui.RecordButton.Text = State.Recording
                and "⏺ GRABANDO RUTA... (maneja tu)" or "⏺ GRABAR RUTA: OFF"
            Gui.RecordButton.BackgroundColor3 = State.Recording
                and Color3.fromRGB(190, 60, 60) or Color3.fromRGB(70, 80, 110)
            if State.Recording then
                RouteLogger:Add("Grabacion iniciada (%d puntos previos)", #State.Waypoints)
            else
                RouteLogger:Add("Grabacion detenida: %d puntos", #State.Waypoints)
            end
        end)

    halfButtons("＋ AÑADIR PUNTO", Color3.fromRGB(60, 110, 160), function()
        addWaypoint(myPosition())
        setStatus(State.Phase, "Punto añadido: total " .. #State.Waypoints)
    end, "⌫ BORRAR ULTIMO", Color3.fromRGB(120, 90, 50), function()
        if #State.Waypoints > 0 then
            table.remove(State.Waypoints)
            redrawMarkers()
            RouteLogger:Add("Ultimo punto borrado: quedan %d", #State.Waypoints)
            setStatus(State.Phase, "Punto malo borrado: quedan " .. #State.Waypoints)
        end
    end)

    halfButtons("📋 COPIAR RUTA", Color3.fromRGB(60, 110, 160), exportRoute,
        "🗑 BORRAR RUTA", Color3.fromRGB(140, 50, 50), function()
            table.clear(State.Waypoints)
            redrawMarkers()
            RouteLogger:Add("Ruta borrada por completo")
            setStatus(State.Phase, "Ruta borrada.")
        end)

    local importBox = Instance.new("TextBox")
    importBox.Size = UDim2.new(1, -16, 0, 30)
    importBox.Position = UDim2.new(0, 8, 0, y)
    importBox.BackgroundColor3 = Color3.fromRGB(40, 44, 56)
    importBox.TextColor3 = Color3.fromRGB(255, 255, 255)
    importBox.Font = Enum.Font.Gotham
    importBox.TextSize = 11
    importBox.PlaceholderText = "Pega aqui el JSON de la ruta..."
    importBox.Text = ""
    importBox.Parent = frame
    Gui.ImportBox = importBox
    y = y + 36

    button("📥 IMPORTAR RUTA PEGADA", Color3.fromRGB(60, 110, 160), 30, function()
        importRoute(importBox.Text)
    end)

    local function toggleButton(label, getValue, setValue)
        local btn
        local function refresh()
            btn.Text = label .. (getValue() and ": ON" or ": OFF")
            btn.BackgroundColor3 = getValue()
                and Color3.fromRGB(35, 140, 80) or Color3.fromRGB(70, 80, 110)
        end
        btn = button(label .. ": OFF", Color3.fromRGB(70, 80, 110), 30, function()
            setValue(not getValue())
            refresh()
        end)
        refresh()
        return btn
    end

    toggleButton("⚡ TELETRANSPORTE ZHUB SUAVE", function() return Config.ZhubEnabled end,
        function(v)
            Config.ZhubEnabled = v
            ZhubLogger:Add("ZHUB %s", v and "ACTIVADO" or "desactivado")
            setStatus(State.Phase, "Teletransporte ZHUB " .. (v and "ON" or "OFF"))
        end)
    toggleButton("🛡 PARACHOQUES LETAL", function() return Config.BumperEnabled end,
        function(v)
            Config.BumperEnabled = v
            if v then
                local car, seat = getCurrentVehicle()
                bumperSetup(car, seat)
            else
                bumperClear()
            end
        end)
    toggleButton("🌟 REGISTRADOR DORADOS", function() return Config.GoldenLoggerEnabled end,
        function(v) Config.GoldenLoggerEnabled = v end)
    toggleButton("🧪 ANTILAG PRUEBA", function() return Config.AntiLagTestEnabled end,
        function(v)
            Config.AntiLagTestEnabled = v
            if not v then antiLagRestore() end
            setStatus(State.Phase, "AntiLAG de prueba " .. (v and "ON (reversible)" or "OFF"))
        end)

    halfButtons("📋 Copiar Datos ZHUB", Color3.fromRGB(90, 70, 140), function()
        ZhubLogger:Copy()
        setStatus(State.Phase, "Datos ZHUB copiados.")
    end, "📋 Copiar Datos Gasolina", Color3.fromRGB(90, 70, 140), function()
        RefuelLogger:Copy()
        setStatus(State.Phase, "Datos de repostaje copiados.")
    end)
    halfButtons("📋 Copiar Datos Dorados", Color3.fromRGB(90, 70, 140), function()
        GoldenLogger:Copy()
        setStatus(State.Phase, "Datos de dorados copiados.")
    end, "📋 Copiar Datos Ruta", Color3.fromRGB(90, 70, 140), function()
        RouteLogger:Copy()
        setStatus(State.Phase, "Datos de ruta copiados.")
    end)

    frame.Size = UDim2.new(0, 330, 0, y + 8)
    return screenGui
end

local function refreshStatus()
    if not Gui.Status then return end
    local hpPct, hungerPct = getPlayerStats()
    local car = getCurrentVehicle() or State.LastKnownCar
    local _, _, carRatio = getCarHealth(car)
    local _, _, fuelPct = getCarFuel(car)
    local isDay, remaining = scanDayNight()
    local ram = 0
    pcall(function() ram = math.floor(StatsService:GetTotalMemoryUsageMb()) end)
    Gui.Status.Text = string.format(
        "[%s] %s\nVida %d%% | Hambre %d%% | Auto %.0f%% | Gas %d%%\n"
        .. "%s | Quedan ~%ds | Ruta %d pts | FPS %d | RAM %d MB",
        State.Phase, State.Status, hpPct, hungerPct, carRatio * 100, fuelPct,
        isDay and "DIA" or "NOCHE", remaining, #State.Waypoints, State.Fps, ram)
    if Gui.StartButton then
        Gui.StartButton.Text = State.Running
            and "⏸ DETENER RUTINA" or "▶ INICIAR RUTINA DE DIA"
        Gui.StartButton.BackgroundColor3 = State.Running
            and Color3.fromRGB(170, 110, 30) or Color3.fromRGB(30, 150, 70)
    end
end

-- ==============================================================================
-- ARRANQUE / PARADA / LIMPIEZA
-- ==============================================================================
function startRoutine()
    if State.Running then return end
    State.Generation = State.Generation + 1
    local gen = State.Generation
    State.Running = true
    State.EmergencyReturn = false
    -- Empieza de cero segun dia/noche: nada de reanudar donde iba
    local isDay = scanDayNight()
    setStatus("Arranque", isDay
        and "Rutina de dia iniciada desde cero."
        or "Es de noche: esperara/regresara a base y saldra al amanecer.")
    RouteLogger:Add("Rutina iniciada | %s | ruta %d puntos | dia %d",
        isDay and "DIA" or "NOCHE", #State.Waypoints, getCurrentDay())
    task.spawn(function() routineLoop(gen) end)
end

function stopRoutine()
    State.Running = false
    State.Generation = State.Generation + 1
    State.OnFootCombat = false
    State.Refueling = false
    brakeCar()
    setStatus("Detenido", "Rutina detenida. Los toggles siguen como estan.")
end

function stopAll(reason)
    State.Running = false
    State.Recording = false
    State.OnFootCombat = false
    State.Refueling = false
    State.Generation = State.Generation + 1
    Config.ZhubEnabled = false
    brakeCar()
    bumperClear()
    antiLagRestore()
    setStatus("PARADA", reason or "Todo detenido.")
end

local function cleanupEverything()
    State.Alive = false
    stopAll("Script reemplazado/limpiado.")
    for _, c in ipairs(Connections) do
        pcall(function() c:Disconnect() end)
    end
    table.clear(Connections)
    if MarkersFolder then
        pcall(function() MarkersFolder:Destroy() end)
        MarkersFolder = nil
    end
    if Gui.Screen then
        pcall(function() Gui.Screen:Destroy() end)
        Gui.Screen = nil
    end
end

if getgenv then
    getgenv().ChatarreroCleanup = cleanupEverything
end

-- ==============================================================================
-- LOOPS DE APOYO (ligeros, con intervalos razonables y cache)
-- ==============================================================================
makeGui()
redrawMarkers()
setStatus("Listo", "Graba/importa la ruta militar y pulsa INICIAR RUTINA DE DIA.")
print("[CHATARRERO] Cargado. GUI propia sin Fluent. ZHUB suave apagado por defecto.")

-- Grabador de ruta mientras maneja
task.spawn(function()
    while State.Alive do
        task.wait(0.3)
        if State.Recording then
            local pos = myPosition()
            if not State.LastRecordPos
                or flatDist(pos, State.LastRecordPos) >= Config.RecordStepDist then
                addWaypoint(pos)
            end
        end
    end
end)

-- Teletransporte ZHUB (solo si el toggle esta ON)
task.spawn(function()
    while State.Alive do
        task.wait(Config.ZhubPulseInterval)
        if Config.ZhubEnabled then
            local gen = State.Generation
            pcall(zhubPulse, gen)
        end
    end
end)

-- Parachoques: conectar al sentarse, limpiar al bajarse
task.spawn(function()
    local lastSeat = nil
    while State.Alive do
        task.wait(0.6)
        local car, seat = getCurrentVehicle()
        if seat ~= lastSeat then
            lastSeat = seat
            if car and seat and Config.BumperEnabled then
                bumperSetup(car, seat)
            else
                bumperClear()
            end
        end
    end
end)

-- AntiLAG de prueba + FPS
task.spawn(function()
    local frames, lastCount = 0, tick()
    connect(RunService.RenderStepped, function()
        frames = frames + 1
    end)
    local lastAntiLag = 0
    while State.Alive do
        task.wait(1)
        local now = tick()
        State.Fps = math.floor(frames / math.max(now - lastCount, 0.01))
        frames, lastCount = 0, now
        if Config.AntiLagTestEnabled and now - lastAntiLag >= Config.AntiLagInterval then
            lastAntiLag = now
            pcall(antiLagStep)
        end
    end
end)

-- Panel de estado
task.spawn(function()
    while State.Alive do
        task.wait(0.7)
        pcall(refreshStatus)
    end
end)

-- Defensa a pie de emergencia si lo sacan del auto rodeado (solo de dia)
task.spawn(function()
    while State.Alive do
        task.wait(0.35)
        if State.Running and State.OnFootCombat and not isSeated() then
            local isDay = scanDayNight()
            if isDay then
                pcall(onFootDefendStep)
            end
        end
    end
end)
