-- REGISTRADOR DE ZANAHORIAS V1
-- Solo registra: nombre exacto, clase, ruta, posicion, distancia, atributos, ItemDrag/DragDetector
-- No mueve ni toca nada. Botones RE-ESCANEAR y COPIAR DATOS.
local Players = game:GetService("Players")
local lp = Players.LocalPlayer
local pg = lp:WaitForChild("PlayerGui")

if pg:FindFirstChild("RegistradorZanahorias") then pg.RegistradorZanahorias:Destroy() end

local gui = Instance.new("ScreenGui")
gui.Name = "RegistradorZanahorias"
gui.ResetOnSpawn = false
gui.Parent = pg

local frame = Instance.new("Frame")
frame.Size = UDim2.new(0, 520, 0, 380)
frame.Position = UDim2.new(0, 20, 0, 80)
frame.BackgroundColor3 = Color3.fromRGB(25, 25, 35)
frame.BorderSizePixel = 0
frame.Active = true
frame.Draggable = true
frame.Parent = gui

local titulo = Instance.new("TextLabel")
titulo.Size = UDim2.new(1, 0, 0, 30)
titulo.BackgroundColor3 = Color3.fromRGB(200, 100, 20)
titulo.TextColor3 = Color3.new(1, 1, 1)
titulo.Font = Enum.Font.GothamBold
titulo.TextSize = 15
titulo.Text = "🥕 REGISTRADOR DE ZANAHORIAS V1"
titulo.Parent = frame

local caja = Instance.new("TextBox")
caja.Size = UDim2.new(1, -16, 1, -86)
caja.Position = UDim2.new(0, 8, 0, 38)
caja.BackgroundColor3 = Color3.fromRGB(15, 15, 22)
caja.TextColor3 = Color3.fromRGB(220, 220, 220)
caja.Font = Enum.Font.Code
caja.TextSize = 12
caja.TextXAlignment = Enum.TextXAlignment.Left
caja.TextYAlignment = Enum.TextYAlignment.Top
caja.MultiLine = true
caja.ClearTextOnFocus = false
caja.Text = "Escaneando..."
caja.Parent = frame

local function boton(texto, x, color)
	local b = Instance.new("TextButton")
	b.Size = UDim2.new(0.5, -12, 0, 34)
	b.Position = UDim2.new(x, 8, 1, -42)
	b.BackgroundColor3 = color
	b.TextColor3 = Color3.new(1, 1, 1)
	b.Font = Enum.Font.GothamBold
	b.TextSize = 14
	b.Text = texto
	b.Parent = frame
	return b
end

local btnEscanear = boton("🔄 RE-ESCANEAR", 0, Color3.fromRGB(40, 90, 160))
local btnCopiar = boton("📋 COPIAR DATOS", 0.5, Color3.fromRGB(40, 140, 70))

local lineas = {}
local function log(m)
	table.insert(lineas, m)
	caja.Text = table.concat(lineas, "\n")
end

local function rutaCompleta(inst)
	local partes = {}
	local actual = inst
	while actual and actual ~= game do
		table.insert(partes, 1, actual.Name)
		actual = actual.Parent
	end
	return table.concat(partes, ".")
end

local function posicionDe(inst)
	if inst:IsA("BasePart") then return inst.Position end
	if inst:IsA("Model") then
		local ok, cf = pcall(function() return inst:GetPivot() end)
		if ok and cf then return cf.Position end
		local parte = inst:FindFirstChildWhichIsA("BasePart", true)
		if parte then return parte.Position end
	end
	local parte = inst:FindFirstChildWhichIsA("BasePart", true)
	if parte then return parte.Position end
	return nil
end

local function esZanahoria(inst)
	local nombre = inst.Name:lower()
	if nombre:find("carrot") or nombre:find("zanahoria") then return true end
	for k, v in pairs(inst:GetAttributes()) do
		local texto = (tostring(k) .. "=" .. tostring(v)):lower()
		if texto:find("carrot") or texto:find("zanahoria") then return true end
		if tostring(k):lower() == "itemtype" and tostring(v):lower() == "food" then return true end
	end
	return false
end

local function escanear()
	lineas = {}
	local char = lp.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local miPos = root and root.Position or Vector3.new(0, 0, 0)
	log("=== REGISTRO ZANAHORIAS " .. os.date("%H:%M:%S") .. " ===")
	log("Jugador: " .. lp.Name .. " pos: " .. tostring(miPos))

	local encontrados = {}
	local vistos = {}
	local function revisar(inst, origen)
		if vistos[inst] then return end
		if not (inst:IsA("Model") or inst:IsA("BasePart") or inst:IsA("Tool")) then return end
		if char and inst:IsDescendantOf(char) then return end
		if esZanahoria(inst) then
			vistos[inst] = true
			table.insert(encontrados, {inst = inst, origen = origen})
		end
	end

	for _, nombreCarpeta in ipairs({"DroppedItems", "Structures"}) do
		local carpeta = workspace:FindFirstChild(nombreCarpeta)
		if carpeta then
			for _, hijo in ipairs(carpeta:GetChildren()) do revisar(hijo, nombreCarpeta) end
		else
			log("⚠️ No existe workspace." .. nombreCarpeta)
		end
	end
	for _, hijo in ipairs(workspace:GetChildren()) do revisar(hijo, "Workspace") end

	-- conteo agrupado por nombre exacto
	local conteo = {}
	for _, e in ipairs(encontrados) do
		conteo[e.inst.Name] = (conteo[e.inst.Name] or 0) + 1
	end
	log("TOTAL encontrados: " .. #encontrados)
	local nombres = {}
	for n, c in pairs(conteo) do table.insert(nombres, {n, c}) end
	table.sort(nombres, function(a, b) return a[2] > b[2] end)
	for _, par in ipairs(nombres) do
		log("  x" .. par[2] .. "  '" .. par[1] .. "'")
	end

	-- detalle, ordenado por distancia, max 60
	local detalle = {}
	for _, e in ipairs(encontrados) do
		local pos = posicionDe(e.inst)
		local dist = pos and (pos - miPos).Magnitude or 999999
		table.insert(detalle, {e = e, pos = pos, dist = dist})
	end
	table.sort(detalle, function(a, b) return a.dist < b.dist end)

	for i = 1, math.min(60, #detalle) do
		local d = detalle[i]
		local inst = d.e.inst
		local attrs = {}
		for k, v in pairs(inst:GetAttributes()) do
			table.insert(attrs, tostring(k) .. "=" .. tostring(v))
		end
		table.sort(attrs)
		local tieneDrag = inst:FindFirstChild("ItemDrag", true) ~= nil
		local tieneDetector = inst:FindFirstChildWhichIsA("DragDetector", true) ~= nil
		log(string.format("#%d '%s' [%s] origen=%s dist=%.0f pos=%s",
			i, inst.Name, inst.ClassName, d.e.origen, d.dist,
			d.pos and string.format("%.1f, %.1f, %.1f", d.pos.X, d.pos.Y, d.pos.Z) or "sin posicion"))
		log("    ruta: " .. rutaCompleta(inst))
		log("    atributos: " .. (#attrs > 0 and table.concat(attrs, ", ") or "(ninguno)"))
		log("    ItemDrag: " .. tostring(tieneDrag) .. " | DragDetector: " .. tostring(tieneDetector))
	end
	if #detalle > 60 then log("... y " .. (#detalle - 60) .. " mas (solo detalle de los 60 cercanos)") end
	log("=== FIN, copia y pasame esto ===")
end

btnEscanear.MouseButton1Click:Connect(function() task.spawn(escanear) end)
btnCopiar.MouseButton1Click:Connect(function()
	if setclipboard then setclipboard(table.concat(lineas, "\n")) end
end)

task.spawn(escanear)
