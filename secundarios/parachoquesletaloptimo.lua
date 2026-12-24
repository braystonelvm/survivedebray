-- ==============================================================================
-- PARACHOQUES LETAL ÓPTIMO (versión sin registrador, lista para integrar)
-- Resumen: hitbox invisible 360° alrededor del auto; si un zombi la toca, lo
-- aplasta contra el suelo y le aplica el daño de tu arma sin equiparla.
-- Probado en partida el 2026-12-24 con secundarios/parachoquesletal.lua:
-- la hitbox detecta y a veces confirma daño, pero el servidor rechaza la
-- mayoría de golpes. Esta versión quita registrador, ventana y Fluent, cachea
-- el arma, usa debounce por zombi y detección por eventos: lag casi cero.
-- Para integrarlo en un hub grande, copiar el bloque y conectar Enabled al
-- interruptor del hub.
-- ==============================================================================

local Players = game:GetService("Players")
local lp = Players.LocalPlayer

local Config = {
    Enabled = true,
    HitboxExpansion = 8.0,   -- studs extra alrededor del auto (probado: 8)
    SmashForce = 440,        -- fuerza vertical de aplastamiento (probado: 440)
    GhostDamage = true,      -- daño fantasma del arma sin equiparla
    Debounce = 0.6,          -- segundos entre golpes al mismo zombi
}

local CurrentCar, CurrentSeat, Hitbox, TouchConn = nil, nil, nil, nil
local LastHit = {}           -- [modelo] = instante del último golpe
local CachedRemote, CachedType = nil, nil

-- Arma fantasma: se busca una vez y se cachea; solo se rebusca si desaparece
local function getWeaponRemote()
    if CachedRemote and CachedRemote.Parent then
        return CachedRemote, CachedType
    end
    CachedRemote, CachedType = nil, nil
    local function scan(folder)
        if not folder then return end
        for _, tool in ipairs(folder:GetChildren()) do
            if tool:IsA("Tool") then
                local hit = tool:FindFirstChild("HitTargets")
                if hit and hit:IsA("RemoteEvent") then
                    CachedRemote, CachedType = hit, "melee"
                    return
                end
                local proj = tool:FindFirstChild("ProjectileHit")
                if proj and proj:IsA("RemoteEvent") then
                    CachedRemote, CachedType = proj, "gun"
                    return
                end
            end
        end
    end
    scan(lp.Character)
    if not CachedRemote then scan(lp:FindFirstChild("Backpack")) end
    return CachedRemote, CachedType
end

local function onTouch(hit)
    if not Config.Enabled then return end
    local model = hit and hit:FindFirstAncestorOfClass("Model")
    if not model or model == lp.Character then return end
    local now = os.clock()
    if LastHit[model] and now - LastHit[model] < Config.Debounce then return end
    local hum = model:FindFirstChildOfClass("Humanoid")
    if not hum or hum.Health <= 0 then return end
    if Players:GetPlayerFromCharacter(model) then return end
    local root = model:FindFirstChild("HumanoidRootPart") or model:FindFirstChild("Torso") or model.PrimaryPart
    if not root then return end
    LastHit[model] = now

    root.AssemblyLinearVelocity = Vector3.new(0, -Config.SmashForce, 0)

    if Config.GhostDamage then
        local remote, tType = getWeaponRemote()
        if remote then
            if tType == "melee" then
                remote:FireServer({model})
            else
                remote:FireServer(root, root.Position)
            end
        end
    end
end

local function clearHitbox()
    if TouchConn then TouchConn:Disconnect() TouchConn = nil end
    if Hitbox then Hitbox:Destroy() Hitbox = nil end
    CurrentCar, CurrentSeat = nil, nil
    table.clear(LastHit)
end

local function setupHitbox(car, seat)
    clearHitbox()
    CurrentCar, CurrentSeat = car, seat
    local hb = Instance.new("Part")
    hb.Name = "OmniRamHitbox"
    hb.Size = car:GetExtentsSize() + Vector3.new(Config.HitboxExpansion, 1.5, Config.HitboxExpansion)
    hb.CFrame = seat.CFrame
    hb.Transparency = 1
    hb.CanCollide = false
    hb.CanTouch = true
    hb.Massless = true
    hb.Parent = car
    local weld = Instance.new("WeldConstraint")
    weld.Part0 = seat
    weld.Part1 = hb
    weld.Parent = hb
    Hitbox = hb
    TouchConn = hb.Touched:Connect(onTouch)
end

-- Detección por eventos: cero revisiones periódicas
local function watchCharacter(char)
    local hum = char:WaitForChild("Humanoid", 5)
    if not hum then return end
    local function checkSeat()
        local seat = hum.SeatPart
        if seat and seat:IsA("VehicleSeat") then
            local car = seat:FindFirstAncestorOfClass("Model")
            if car and car ~= CurrentCar then
                setupHitbox(car, seat)
            end
        elseif CurrentCar then
            clearHitbox()
        end
    end
    hum:GetPropertyChangedSignal("SeatPart"):Connect(checkSeat)
    checkSeat()
end

if lp.Character then task.spawn(watchCharacter, lp.Character) end
lp.CharacterAdded:Connect(watchCharacter)
