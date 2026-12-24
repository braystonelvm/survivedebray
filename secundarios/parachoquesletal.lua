-- ==============================================================================
-- PARACHOQUES LETAL (antes dano.lua)
-- Resumen: hitbox invisible 360° alrededor del auto; si un zombi la toca, lo
-- aplasta contra el suelo y le aplica el daño de tu arma sin equiparla
-- (daño fantasma). Incluye registrador de choques: avisa cada impacto, por
-- qué lado y a qué distancia, y confirma si la vida del zombi bajó de verdad
-- (para comprobar si el servidor acepta el daño). Interruptor para ver la
-- hitbox en rojo. Lincoln no estaba seguro de si funcionaba; con el registro
-- se puede comprobar en partida.
-- ==============================================================================
-- ==============================================================================
-- VEHICLE OMNI-RAM & GROUND SMASH (OPTIMIZADO PARA MANEJO ZHUB / 0% LAG)
-- ==============================================================================

local Fluent = loadstring(game:HttpGet("https://github.com/dawid-scripts/Fluent/releases/latest/download/main.lua"))()

local Players = game:GetService("Players")
local lp = Players.LocalPlayer

local Config = {
    Enabled = true,
    OmniHitbox = true,           -- Hitbox 360° (frente, laterales y cola)
    HitboxExpansion = 4.0,       -- Studs expandidos alrededor del auto
    SmashForce = 320,            -- Fuerza vertical de aplastamiento contra el suelo
    GhostDamage = true,          -- Disparo fantasma de armas en mochila
    Logger = true,               -- Registrador de choques (para comprobar si funciona)
    ShowHitbox = false           -- Mostrar la hitbox en rojo semitransparente
}

local CurrentCar = nil
local CurrentSeat = nil
local TouchConnections = {}
local HitboxParts = {}
local HitDebounce = {}
local Stats = { Hits = 0, DamageConfirmed = 0, LastHit = "Sin choques todavía" }
local LogLines = {}

-- 1. VENTANA PRINCIPAL
local Window = Fluent:CreateWindow({
    Title = "ZHUB RAM EXTENDER",
    SubTitle = "Sobrevive al Apocalipsis",
    TabWidth = 140,
    Size = UDim2.fromOffset(480, 360),
    Acrylic = false,
    Theme = "Darker",
    MinimizeKey = Enum.KeyCode.RightControl
})

local Tab = Window:AddTab({ Title = "Parachoques", Icon = "shield" })

local StatusParagraph = Tab:AddParagraph({
    Title = "Estado del Auto",
    Content = "Sube a tu vehículo..."
})

local LogParagraph = Tab:AddParagraph({
    Title = "📋 Registrador de Choques",
    Content = "Choques: 0 | Daño confirmado: 0\nSin choques todavía"
})

local function updateLog()
    LogParagraph:SetDesc(string.format("Choques: %d | Daño confirmado: %d\n%s",
        Stats.Hits, Stats.DamageConfirmed, Stats.LastHit))
end

local function addLogLine(line)
    table.insert(LogLines, string.format("[%s] %s", os.date("%H:%M:%S"), line))
    print("[PARACHOQUES] " .. line)
end

-- FUNCIÓN PARA OBTENER ARMAS DE MOCHILA O MANO
local function getGhostWeaponEvent()
    local char = lp.Character
    local bp = lp:FindFirstChild("Backpack")

    local function search(folder)
        if not folder then return nil end
        for _, tool in ipairs(folder:GetChildren()) do
            if tool:IsA("Tool") then
                local hitTargets = tool:FindFirstChild("HitTargets")
                if hitTargets and hitTargets:IsA("RemoteEvent") then
                    return hitTargets, "melee", tool
                end
                local projHit = tool:FindFirstChild("ProjectileHit")
                if projHit and projHit:IsA("RemoteEvent") then
                    return projHit, "gun", tool
                end
            end
        end
        return nil
    end

    local ev, tType, tool = search(char)
    if ev then return ev, tType, tool end
    return search(bp)
end

-- APLICAR DAÑO LETAL AL ZOMBIE (SIN TOCAR EL AUTO)
local function applyImpactToZombie(model)
    if not Config.Enabled then return end
    if HitDebounce[model] then return end
    HitDebounce[model] = true

    local hum = model:FindFirstChildOfClass("Humanoid")
    local root = model:FindFirstChild("HumanoidRootPart") or model:FindFirstChild("Torso") or model.PrimaryPart

    if hum and hum.Health > 0 and root then
        local hpBefore = hum.Health
        if Config.Logger then
            Stats.Hits += 1
            local side, dist = "?", 0
            if CurrentSeat then
                local rel = root.Position - CurrentSeat.Position
                dist = rel.Magnitude
                local fwd = rel:Dot(CurrentSeat.CFrame.LookVector)
                local right = rel:Dot(CurrentSeat.CFrame.RightVector)
                if math.abs(fwd) >= math.abs(right) then
                    side = fwd >= 0 and "frente" or "cola"
                else
                    side = right >= 0 and "costado derecho" or "costado izquierdo"
                end
            end
            Stats.LastHit = string.format("💥 ¡Choqué %s por el %s a %.1f studs! Vida: %.0f",
                model.Name, side, dist, hpBefore)
            addLogLine(Stats.LastHit)
            updateLog()
            task.delay(0.35, function()
                if hum and hum.Parent then
                    if hum.Health < hpBefore then
                        Stats.DamageConfirmed += 1
                        Stats.LastHit = string.format("✅ Daño confirmado en %s: %.0f → %.0f",
                            model.Name, hpBefore, hum.Health)
                    else
                        Stats.LastHit = string.format("❌ Sin daño en %s (vida sigue en %.0f): el servidor lo rechazó o no llegó",
                            model.Name, hum.Health)
                    end
                    addLogLine(Stats.LastHit)
                    updateLog()
                end
            end)
        end

        -- 1. Aplastamiento al suelo
        pcall(function()
            root.AssemblyLinearVelocity = Vector3.new(0, -Config.SmashForce, 0)
        end)

        -- 2. Daño fantasma de arma
        if Config.GhostDamage then
            local remote, tType, tool = getGhostWeaponEvent()
            if remote then
                pcall(function()
                    if tType == "melee" then
                        remote:FireServer({model})
                    elseif tType == "gun" then
                        remote:FireServer(root, root.Position)
                    end
                end)
            end
        end
    end

    task.delay(0.2, function()
        HitDebounce[model] = nil
    end)
end

-- LIMPIEZA DE CONEXIONES
local function clearHitboxes()
    for _, conn in ipairs(TouchConnections) do
        conn:Disconnect()
    end
    table.clear(TouchConnections)

    for _, p in ipairs(HitboxParts) do
        if p and p.Parent then p:Destroy() end
    end
    table.clear(HitboxParts)
    table.clear(HitDebounce)

    CurrentCar = nil
    CurrentSeat = nil
end

-- CREAR HITBOX 360° TRANSPARENTE
local function setupOmniHitbox(car, seat)
    clearHitboxes()
    CurrentCar = car
    CurrentSeat = seat

    local hitbox = Instance.new("Part")
    hitbox.Name = "OmniRamHitbox"
    hitbox.Size = (car:GetExtentsSize()) + Vector3.new(Config.HitboxExpansion, 1.5, Config.HitboxExpansion)
    hitbox.CFrame = seat.CFrame
    hitbox.Transparency = Config.ShowHitbox and 0.6 or 1
    hitbox.Color = Color3.fromRGB(255, 0, 0)
    hitbox.Material = Enum.Material.ForceField
    hitbox.CanCollide = false
    hitbox.CanTouch = true
    hitbox.Massless = true
    hitbox.Parent = car

    local weld = Instance.new("WeldConstraint")
    weld.Part0 = seat
    weld.Part1 = hitbox
    weld.Parent = hitbox

    table.insert(HitboxParts, hitbox)

    local conn = hitbox.Touched:Connect(function(hit)
        if not hit or not hit.Parent then return end
        local model = hit:FindFirstAncestorOfClass("Model")
        if model and model ~= lp.Character and not Players:GetPlayerFromCharacter(model) then
            applyImpactToZombie(model)
        end
    end)
    table.insert(TouchConnections, conn)

    for _, p in ipairs(car:GetDescendants()) do
        if p:IsA("BasePart") then
            local n = p.Name:lower()
            if n:find("bump") or n:find("plow") or n == "bumper" then
                p.CanTouch = true
                p.CanCollide = false
                local bConn = p.Touched:Connect(function(hit)
                    if not hit or not hit.Parent then return end
                    local model = hit:FindFirstAncestorOfClass("Model")
                    if model and model ~= lp.Character and not Players:GetPlayerFromCharacter(model) then
                        applyImpactToZombie(model)
                    end
                end)
                table.insert(TouchConnections, bConn)
            end
        end
    end

    StatusParagraph:SetDesc(string.format("✅ Conectado a [%s]\nHitbox 360° activa (+%.1f studs). Cero aceleración forzada.", car.Name, Config.HitboxExpansion))
end

-- CONTROLES DEL MENÚ
Tab:AddToggle("MasterToggle", {
    Title = "Parachoques Letal Activo",
    Default = true,
    Callback = function(v)
        Config.Enabled = v
        if v and CurrentCar and CurrentSeat then
            setupOmniHitbox(CurrentCar, CurrentSeat)
        end
    end
})

Tab:AddSlider("SizeSlider", {
    Title = "Alcance de la Hitbox (Studs)",
    Description = "Distancia extra para golpear antes de tocar tu carrocería",
    Default = 4.0,
    Min = 2.0,
    Max = 8.0,
    Rounding = 1,
    Callback = function(v)
        Config.HitboxExpansion = v
        if CurrentCar and CurrentSeat then
            setupOmniHitbox(CurrentCar, CurrentSeat)
        end
    end
})

Tab:AddToggle("GhostToggle", {
    Title = "Activar Daño Fantasma de Armas",
    Description = "Aplica el daño de tus armas al golpear con el auto",
    Default = true,
    Callback = function(v) Config.GhostDamage = v end
})

Tab:AddToggle("LoggerToggle", {
    Title = "📋 Registrador de Choques",
    Description = "Avisa cada choque y si la vida del zombi bajó de verdad",
    Default = true,
    Callback = function(v) Config.Logger = v end
})

Tab:AddToggle("ShowHitboxToggle", {
    Title = "👁️ Ver Hitbox (roja)",
    Description = "Muestra el margen invisible alrededor del auto",
    Default = false,
    Callback = function(v)
        Config.ShowHitbox = v
        if CurrentCar and CurrentSeat then
            setupOmniHitbox(CurrentCar, CurrentSeat)
        end
    end
})

Tab:AddButton({
    Title = "📋 Copiar Datos del Registro",
    Description = "Copia todo el registro al portapapeles para pasárselo a Vale",
    Callback = function()
        local report = string.format(
            "PARACHOQUES LETAL - REGISTRO\nChoques: %d | Daño confirmado: %d\nAlcance hitbox: %.1f studs | Fuerza aplastamiento: %d\n----------------------------------------\n%s",
            Stats.Hits, Stats.DamageConfirmed, Config.HitboxExpansion, Config.SmashForce,
            #LogLines > 0 and table.concat(LogLines, "\n") or "(sin registros todavía)")
        local ok = pcall(function()
            if setclipboard then setclipboard(report)
            elseif toclipboard then toclipboard(report)
            else error("sin función de portapapeles") end
        end)
        Fluent:Notify({
            Title = ok and "📋 Registro copiado" or "⚠️ No se pudo copiar",
            Content = ok and "Pégaselo a Vale para que lo revise." or "Tu executor no permite copiar al portapapeles.",
            Duration = 3
        })
    end
})

Tab:AddButton({
    Title = "Reiniciar Contadores",
    Callback = function()
        Stats.Hits = 0
        Stats.DamageConfirmed = 0
        Stats.LastHit = "Sin choques todavía"
        table.clear(LogLines)
        updateLog()
    end
})

Tab:AddSlider("SmashSlider", {
    Title = "Fuerza de Aplastamiento al Zombie",
    Default = 320,
    Min = 150,
    Max = 500,
    Rounding = 0,
    Callback = function(v) Config.SmashForce = v end
})

-- BOTÓN FLOTANTE CÍRCULAR (Y = 0.40)
local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "OmniRamFloatBtn"
ScreenGui.ResetOnSpawn = false
ScreenGui.Parent = lp:WaitForChild("PlayerGui")

local FloatBtn = Instance.new("ImageButton")
FloatBtn.Size = UDim2.new(0, 48, 0, 48)
FloatBtn.Position = UDim2.new(0.04, 0, 0.40, 0)
FloatBtn.BackgroundColor3 = Color3.fromRGB(180, 20, 20)
FloatBtn.Image = "rbxassetid://10723415903"
FloatBtn.Parent = ScreenGui

local UICorner = Instance.new("UICorner")
UICorner.CornerRadius = UDim.new(1, 0)
UICorner.Parent = FloatBtn

local isOpen = true
FloatBtn.MouseButton1Click:Connect(function()
    isOpen = not isOpen
    Window.Root.Visible = isOpen
end)

-- DETECCIÓN DEL ASIENTO (CADA 1.5s)
task.spawn(function()
    while true do
        task.wait(1.5)
        local char = lp.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        local seat = hum and hum.SeatPart

        if seat and seat:IsA("VehicleSeat") then
            local car = seat:FindFirstAncestorOfClass("Model")
            if car and car ~= CurrentCar then
                setupOmniHitbox(car, seat)
            end
        else
            if CurrentCar then
                clearHitboxes()
                StatusParagraph:SetDesc("Esperando a que subas a un vehículo...")
            end
        end
    end
end)

Fluent:Notify({
    Title = "PARACHOQUES 360° LISTO",
    Content = "Sin empujes bruscos. Adaptado para manejo ZHUB.",
    Duration = 3.5
})

Window:SelectTab(1)
