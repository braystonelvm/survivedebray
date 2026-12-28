-- ==============================================================================
-- RADAR BRUTE: BRILLO + LÍNEAS GUÍA FINAS (SOLO NOCHE DE LUNA ROJA | ANTI-LAG)
-- ==============================================================================

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local CoreGui = game:GetService("CoreGui")
local lp = Players.LocalPlayer

-- Limpiar ejecución previa si se re-ejecuta
if _G.BruteRadar_RenderConn then _G.BruteRadar_RenderConn:Disconnect() end
if _G.BruteRadar_LinesFolder and _G.BruteRadar_LinesFolder.Parent then
    _G.BruteRadar_LinesFolder:Destroy()
end
_G.BruteRadar_Running = false
task.wait(0.05)
_G.BruteRadar_Running = true

-- ==============================================================================
-- 1. CONFIGURACIÓN
-- ==============================================================================
local Config = {
    MaxDist = 300,          -- Distancia máxima de detección (studs)
    MaxLines = 10,          -- Máximo de líneas simultáneas
    HideLinesAbove = 15,    -- Si hay >15 Brutes cerca, oculta las líneas por lag
    ScanInterval = 0.4,     -- Escaneo ligero cada 0.4s
    ForceActive = false,    -- true = probarlo de día sin esperar Luna Roja
    LineThickness = 0.09,   -- Grosor fino de la línea guía
    LineMaxLength = 26,     -- Largo máximo de la línea guía (se acorta si está cerca)
    GlowColor = Color3.fromRGB(255, 55, 55),
    LineColor = Color3.fromRGB(255, 75, 45)
}

-- ==============================================================================
-- 2. POOL FIJO DE 10 LÍNEAS EN CURRENTCAMERA (0% LAG, SIN COLISIONES)
-- ==============================================================================
local linesFolder = Instance.new("Folder")
linesFolder.Name = "BruteGuideLines_Pool"
linesFolder.Parent = workspace.CurrentCamera or workspace
_G.BruteRadar_LinesFolder = linesFolder

local linePool = {}
for i = 1, Config.MaxLines do
    local p = Instance.new("Part")
    p.Name = "BruteLine_" .. i
    p.Anchored = true
    p.CanCollide = false
    p.CanQuery = false
    p.CanTouch = false
    p.CastShadow = false
    p.Massless = true
    p.Material = Enum.Material.Neon
    p.Color = Config.LineColor
    p.Transparency = 1
    p.Size = Vector3.new(Config.LineThickness, Config.LineThickness, 10)
    p.Parent = linesFolder
    linePool[i] = p
end

local activeBrutes = {}   -- Lista ordenada por distancia: { model, root, dist }
local highlights = {}     -- Caché de Highlight por modelo
local isBloodMoonNow = false
local totalBrutesNear = 0

-- ==============================================================================
-- 3. DETECCIÓN DE NOCHE DE LUNA ROJA
-- ==============================================================================
local function isBloodMoon()
    if Config.ForceActive then
        return true
    end

    -- 1. Verificar que sea de noche
    local nightAttr = workspace:GetAttribute("Night")
    local isNight = (nightAttr == true) or (nightAttr == nil and (Lighting.ClockTime >= 18 or Lighting.ClockTime <= 6))
    if not isNight then
        return false
    end

    -- 2. Atributos típicos de Luna Roja en workspace
    if workspace:GetAttribute("BloodMoon") == true or workspace:GetAttribute("RedMoon") == true then
        return true
    end
    local ev = tostring(workspace:GetAttribute("Event") or workspace:GetAttribute("NightType") or ""):lower()
    if ev:find("blood", 1, true) or ev:find("red", 1, true) or ev:find("roja", 1, true) then
        return true
    end

    -- 3. Tinte rojizo en Lighting / ColorCorrection (fallback visual)
    for _, obj in ipairs(Lighting:GetChildren()) do
        if obj:IsA("ColorCorrectionEffect") and obj.Enabled then
            local c = obj.TintColor
            if c.R > 0.75 and (c.R - c.G) > 0.22 and (c.R - c.B) > 0.22 then
                return true
            end
        end
    end
    local amb = Lighting.Ambient
    if amb.R > 0.45 and (amb.R - amb.G) > 0.20 and (amb.R - amb.B) > 0.20 then
        return true
    end

    -- 4. Etiqueta en HUD (solo si contiene texto de luna roja / blood moon)
    local pg = lp:FindFirstChild("PlayerGui")
    if pg then
        local topUI = pg:FindFirstChild("TopUI")
        local searchRoot = topUI or pg
        for _, lbl in ipairs(searchRoot:GetDescendants()) do
            if lbl:IsA("TextLabel") and lbl.Visible and lbl.Text ~= "" then
                local t = lbl.Text:lower()
                if t:find("blood moon", 1, true) or t:find("luna roja", 1, true) or t:find("red moon", 1, true) then
                    return true
                end
            end
        end
    end

    return false
end

-- ==============================================================================
-- 4. GESTIÓN DE BRILLO (HIGHLIGHT) EN BRUTES
-- ==============================================================================
local function setBruteHighlight(model, enable)
    local hl = highlights[model]
    if enable then
        if not hl or not hl.Parent then
            hl = Instance.new("Highlight")
            hl.Name = "BruteGlow"
            hl.Adornee = model
            hl.FillColor = Config.GlowColor
            hl.FillTransparency = 0.65
            hl.OutlineColor = Color3.fromRGB(255, 210, 60)
            hl.OutlineTransparency = 0.1
            hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
            hl.Parent = model
            highlights[model] = hl
        end
        hl.Enabled = true
    else
        if hl then
            hl.Enabled = false
        end
    end
end

local function clearAllVisuals()
    for m, hl in pairs(highlights) do
        if hl and hl.Parent then
            hl.Enabled = false
        end
        if not m or not m.Parent then
            highlights[m] = nil
        end
    end
    for i = 1, Config.MaxLines do
        if linePool[i].Transparency ~= 1 then
            linePool[i].Transparency = 1
        end
    end
    table.clear(activeBrutes)
    totalBrutesNear = 0
end

-- ==============================================================================
-- 5. ESCANEO LIGERO CADA 0.4s
-- ==============================================================================
local statusLbl = nil

task.spawn(function()
    while _G.BruteRadar_Running do
        task.wait(Config.ScanInterval)

        isBloodMoonNow = isBloodMoon()
        local char = lp.Character
        local root = char and char:FindFirstChild("HumanoidRootPart")

        if not isBloodMoonNow or not root then
            clearAllVisuals()
            if statusLbl then
                statusLbl.Text = string.format("🌙 Luna Roja: NO | Brutes: 0")
            end
            continue
        end

        local myPos = root.Position
        local charsFolder = workspace:FindFirstChild("Characters") or workspace
        local found = {}
        local seen = {}

        for _, model in ipairs(charsFolder:GetChildren()) do
            if model:IsA("Model") and model ~= char and not Players:GetPlayerFromCharacter(model) then
                if model.Name:lower():find("brute", 1, true) then
                    local hum = model:FindFirstChildOfClass("Humanoid")
                    local bRoot = model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart
                    if bRoot and hum and hum.Health > 0 and model:GetAttribute("Dead") ~= true then
                        local dist = (bRoot.Position - myPos).Magnitude
                        if dist <= Config.MaxDist then
                            seen[model] = true
                            table.insert(found, { model = model, root = bRoot, dist = dist })
                        end
                    end
                end
            end
        end

        -- Ordenar del más cercano al más lejano
        table.sort(found, function(a, b) return a.dist < b.dist end)
        activeBrutes = found
        totalBrutesNear = #found

        -- Encender brillo a los Brutes detectados y apagar/limpiar los que ya no están
        for _, entry in ipairs(found) do
            setBruteHighlight(entry.model, true)
        end
        for m, hl in pairs(highlights) do
            if not m or not m.Parent then
                if hl and hl.Parent then hl:Destroy() end
                highlights[m] = nil
            elseif not seen[m] then
                hl.Enabled = false
            end
        end

        if statusLbl then
            local linesState = (totalBrutesNear > Config.HideLinesAbove) and "OCULTAS (>15)" or tostring(math.min(totalBrutesNear, Config.MaxLines))
            statusLbl.Text = string.format("🩸 Brutes: %d | Líneas: %s", totalBrutesNear, linesState)
        end
    end
end)

-- ==============================================================================
-- 6. ACTUALIZACIÓN DE LÍNEAS GUÍA EN RENDERSTEPPED (MÁX 10 | OCULTAR SI >15)
-- ==============================================================================
_G.BruteRadar_RenderConn = RunService.RenderStepped:Connect(function()
    if not _G.BruteRadar_Running then return end

    local char = lp.Character
    local myRoot = char and char:FindFirstChild("HumanoidRootPart")

    if not isBloodMoonNow or not myRoot or totalBrutesNear == 0 or totalBrutesNear > Config.HideLinesAbove then
        for i = 1, Config.MaxLines do
            if linePool[i].Transparency ~= 1 then
                linePool[i].Transparency = 1
            end
        end
        return
    end

    local myPos = myRoot.Position
    local countToDraw = math.min(#activeBrutes, Config.MaxLines)

    for i = 1, Config.MaxLines do
        local line = linePool[i]
        if i <= countToDraw then
            local target = activeBrutes[i]
            if target and target.root and target.root.Parent then
                local diff = target.root.Position - myPos
                local dist = diff.Magnitude
                if dist > 1.0 then
                    local dir = diff / dist
                    local len = math.min(Config.LineMaxLength, dist - 1.0)
                    if len > 0.5 then
                        local startPos = myPos + Vector3.new(0, -1.0, 0) + (dir * 2.0)
                        local midPos = startPos + (dir * (len * 0.5))
                        if math.abs(line.Size.Z - len) > 0.25 then
                            line.Size = Vector3.new(Config.LineThickness, Config.LineThickness, len)
                        end
                        line.CFrame = CFrame.lookAt(midPos, midPos + dir)
                        if line.Transparency ~= 0.2 then
                            line.Transparency = 0.2
                        end
                    else
                        line.Transparency = 1
                    end
                else
                    line.Transparency = 1
                end
            else
                line.Transparency = 1
            end
        else
            if line.Transparency ~= 1 then
                line.Transparency = 1
            end
        end
    end
end)

-- ==============================================================================
-- 7. MINI PANEL FLOTANTE (SOLO ESTADO + BOTÓN PARA PROBAR DE DÍA)
-- ==============================================================================
local GuiParent = gethui and gethui() or (CoreGui:FindFirstChild("RobloxGui") or lp:WaitForChild("PlayerGui"))
local oldGui = GuiParent:FindFirstChild("BruteRadarGui")
if oldGui then oldGui:Destroy() end

local sg = Instance.new("ScreenGui")
sg.Name = "BruteRadarGui"
sg.ResetOnSpawn = false
sg.Parent = GuiParent

local frame = Instance.new("Frame")
frame.Size = UDim2.new(0, 210, 0, 58)
frame.Position = UDim2.new(0.04, 0, 0.22, 0)
frame.BackgroundColor3 = Color3.fromRGB(20, 14, 16)
frame.Active = true
frame.Draggable = true
frame.Parent = sg
Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 8)

statusLbl = Instance.new("TextLabel")
statusLbl.Size = UDim2.new(1, -12, 0, 22)
statusLbl.Position = UDim2.new(0, 8, 0, 4)
statusLbl.BackgroundTransparency = 1
statusLbl.Text = "🌙 Luna Roja: NO | Brutes: 0"
statusLbl.TextColor3 = Color3.fromRGB(255, 195, 185)
statusLbl.TextSize = 10
statusLbl.Font = Enum.Font.Code
statusLbl.TextXAlignment = Enum.TextXAlignment.Left
statusLbl.Parent = frame

local forceBtn = Instance.new("TextButton")
forceBtn.Size = UDim2.new(1, -16, 0, 24)
forceBtn.Position = UDim2.new(0, 8, 0, 28)
forceBtn.BackgroundColor3 = Color3.fromRGB(65, 45, 50)
forceBtn.Text = "Modo: Solo Luna Roja"
forceBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
forceBtn.TextSize = 9
forceBtn.Font = Enum.Font.GothamBold
forceBtn.Parent = frame
Instance.new("UICorner", forceBtn).CornerRadius = UDim.new(0, 6)

forceBtn.MouseButton1Click:Connect(function()
    Config.ForceActive = not Config.ForceActive
    forceBtn.BackgroundColor3 = Config.ForceActive and Color3.fromRGB(175, 45, 45) or Color3.fromRGB(65, 45, 50)
    forceBtn.Text = Config.ForceActive and "Modo: FORZADO (Siempre ON)" or "Modo: Solo Luna Roja"
end)
