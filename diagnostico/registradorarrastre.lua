-- REGISTRADOR DE ARRASTRE V2
-- Espia como cosecha lincoln a mano: remotos FireServer/InvokeServer,
-- eventos DragDetector de zanahorias cercanas, cambios OnShelf y posicion.
-- Solo registra, no mueve nada. Botones COPIAR DATOS y LIMPIAR.
local Players = game:GetService("Players")
local lp = Players.LocalPlayer
local pg = lp:WaitForChild("PlayerGui")

if pg:FindFirstChild("RegistradorArrastre") then pg.RegistradorArrastre:Destroy() end
if getgenv().RegistradorArrastreActivo then
	-- la version anterior sigue con su hook; se marca para que deje de registrar
	getgenv().RegistradorArrastreActivo = false
	task.wait(0.1)
end
getgenv().RegistradorArrastreActivo = true

local lineas = {}
local function hora() return os.date("%H:%M:%S") end

local gui = Instance.new("ScreenGui")
gui.Name = "RegistradorArrastre"
gui.ResetOnSpawn = false
gui.Parent = pg

local frame = Instance.new("Frame")
frame.Size = UDim2.new(0, 560, 0, 400)
frame.Position = UDim2.new(0, 20, 0, 80)
frame.BackgroundColor3 = Color3.fromRGB(25, 25, 35)
frame.BorderSizePixel = 0
frame.Active = true
frame.Draggable = true
frame.Parent = gui

local titulo = Instance.new("TextLabel")
titulo.Size = UDim2.new(1, 0, 0, 30)
titulo.BackgroundColor3 = Color3.fromRGB(160, 60, 180)
titulo.TextColor3 = Color3.new(1, 1, 1)
titulo.Font = Enum.Font.GothamBold
titulo.TextSize = 15
titulo.Text = "🕵️ REGISTRADOR DE ARRASTRE V2 - cosecha una a mano"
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
caja.TextEditable = true -- seleccionable para copiar manual (Ctrl+A, Ctrl+C)
caja.Text = ""
caja.Parent = frame

local function refrescar()
	-- log completo en la caja, seleccionable para copiar a mano
	caja.Text = table.concat(lineas, "\n")
end

local function log(msg)
	if not getgenv().RegistradorArrastreActivo then return end
	table.insert(lineas, "[" .. hora() .. "] " .. msg)
	if #lineas > 3000 then table.remove(lineas, 1) end
	refrescar()
end

local function boton(texto, x, color, fn)
	local b = Instance.new("TextButton")
	b.Size = UDim2.new(0.5, -12, 0, 34)
	b.Position = UDim2.new(x, 8, 1, -42)
	b.BackgroundColor3 = color
	b.TextColor3 = Color3.new(1, 1, 1)
	b.Font = Enum.Font.GothamBold
	b.TextSize = 14
	b.Text = texto
	b.Parent = frame
	b.MouseButton1Click:Connect(fn)
	return b
end

local btnCopiar = boton("📋 COPIAR DATOS", 0, Color3.fromRGB(40, 140, 70), function() end)
btnCopiar.MouseButton1Click:Connect(function()
	local texto = "=== REGISTRO ARRASTRE " .. hora() .. " ===\n"
		.. "Jugador: " .. lp.Name .. "\n"
		.. table.concat(lineas, "\n")
		.. "\n=== FIN, copia y pasame esto ==="
	caja.Text = texto -- queda el log completo seleccionable en pantalla
	local copio, como, err = false, nil, nil
	for _, nombre in ipairs({"setclipboard", "toclipboard", "writeclipboard"}) do
		local fn = (getgenv and getgenv()[nombre]) or _G[nombre]
		if type(fn) == "function" then
			local ok, e = pcall(fn, texto)
			if ok then copio, como = true, nombre break else err = tostring(e) end
		end
	end
	if copio then
		btnCopiar.Text = "✅ COPIADO (" .. #lineas .. " líneas)"
		log("📋 COPIADO con " .. como .. " (" .. #lineas .. " líneas, " .. #texto .. " caracteres)")
	else
		btnCopiar.Text = "❌ NO COPIÓ - copia manual"
		log("❌ No se pudo copiar al portapapeles" .. (err and (": " .. err) or " (sin función de portapapeles)"))
		log("👉 Copia manual: clic en la caja, Ctrl+A y Ctrl+C. El log completo ya está en la caja.")
	end
	task.delay(3, function() btnCopiar.Text = "📋 COPIAR DATOS" end)
end)

-- bolita circular HUD + minimizar (como todos los scripts de lincoln)
local bolita = Instance.new("TextButton")
bolita.Name = "BolitaHUD"
bolita.Size = UDim2.new(0, 56, 0, 56)
bolita.Position = UDim2.new(0, 20, 0, 500)
bolita.BackgroundColor3 = Color3.fromRGB(160, 60, 180)
bolita.TextColor3 = Color3.new(1, 1, 1)
bolita.Font = Enum.Font.GothamBold
bolita.TextSize = 22
bolita.Text = "🕵️"
bolita.Active = true
bolita.Draggable = true
bolita.Parent = gui
local esquina = Instance.new("UICorner")
esquina.CornerRadius = UDim.new(1, 0)
esquina.Parent = bolita
bolita.MouseButton1Click:Connect(function()
	frame.Visible = not frame.Visible
end)

local minimizar = Instance.new("TextButton")
minimizar.Size = UDim2.new(0, 34, 0, 30)
minimizar.Position = UDim2.new(1, -34, 0, 0)
minimizar.BackgroundColor3 = Color3.fromRGB(70, 70, 90)
minimizar.TextColor3 = Color3.new(1, 1, 1)
minimizar.Font = Enum.Font.GothamBold
minimizar.TextSize = 16
minimizar.Text = "—"
minimizar.Parent = frame
minimizar.MouseButton1Click:Connect(function()
	frame.Visible = false
end)

boton("🧹 LIMPIAR", 0.5, Color3.fromRGB(90, 90, 110), function()
	lineas = {}
	refrescar()
	log("Registro limpio. Cosecha una zanahoria a mano.")
end)

-- ===== resumir argumentos de remotos =====
local function resumir(v, prof)
	prof = prof or 0
	local t = typeof(v)
	if t == "Instance" then
		return v.ClassName .. ":'" .. v.Name .. "' (" .. v:GetFullName() .. ")"
	elseif t == "string" then
		return '"' .. (#v > 60 and v:sub(1, 60) .. "..." or v) .. '"'
	elseif t == "Vector3" then
		return string.format("V3(%.1f,%.1f,%.1f)", v.X, v.Y, v.Z)
	elseif t == "CFrame" then
		local p = v.Position
		return string.format("CF(%.1f,%.1f,%.1f)", p.X, p.Y, p.Z)
	elseif t == "table" then
		if prof >= 1 then return "{...}" end
		local partes, n = {}, 0
		for k, val in pairs(v) do
			n = n + 1
			if n > 6 then table.insert(partes, "...") break end
			table.insert(partes, tostring(k) .. "=" .. resumir(val, prof + 1))
		end
		return "{" .. table.concat(partes, ", ") .. "}"
	else
		return tostring(v)
	end
end

local function resumirArgs(...)
	local args = {...}
	local partes = {}
	for i = 1, select("#", ...) do
		partes[i] = resumir(args[i])
	end
	return table.concat(partes, ", ")
end

-- ===== hook __namecall: FireServer / InvokeServer =====
local mt = getrawmetatable(game)
local namecallOriginal = mt.__namecall
setreadonly(mt, false)
mt.__namecall = newcclosure(function(self, ...)
	local metodo = getnamecallmethod()
	if getgenv().RegistradorArrastreActivo
		and (metodo == "FireServer" or metodo == "InvokeServer")
		and typeof(self) == "Instance"
		and (self:IsA("RemoteEvent") or self:IsA("RemoteFunction")) then
		local ok, resumen = pcall(resumirArgs, ...)
		task.spawn(log, "📡 " .. metodo .. " " .. self.ClassName .. " '" .. self.Name
			.. "' ruta=" .. self:GetFullName()
			.. " args=(" .. (ok and resumen or "?") .. ")")
	end
	return namecallOriginal(self, ...)
end)
setreadonly(mt, true)
log("Hook de remotos activo.")

-- ===== zanahorias cercanas: DragDetector + OnShelf =====
local function posDe(inst)
	if inst:IsA("Model") then
		local ok, cf = pcall(function() return inst:GetPivot() end)
		if ok then return cf.Position end
	elseif inst:IsA("BasePart") then
		return inst.Position
	end
	local parte = inst:FindFirstChildWhichIsA("BasePart", true)
	return parte and parte.Position or nil
end

local function raiz()
	local ch = lp.Character
	return ch and ch:FindFirstChild("HumanoidRootPart")
end

local vigiladas = {} -- [inst] = true, para no conectar dos veces

local function vigilar(inst)
	if vigiladas[inst] then return end
	vigiladas[inst] = true
	local dd = inst:FindFirstChildWhichIsA("DragDetector", true)
	if dd then
		dd.DragStart:Connect(function()
			log("✋ DragStart en '" .. inst.Name .. "' OnShelf=" .. tostring(inst:GetAttribute("OnShelf")))
		end)
		dd.DragContinue:Connect(function()
			-- se registra solo de vez en cuando para no inundar
			if math.random(1, 10) == 1 then
				local p = posDe(inst)
				log("↔️ DragContinue '" .. inst.Name .. "' pos=" .. (p and string.format("%.1f,%.1f,%.1f", p.X, p.Y, p.Z) or "?"))
			end
		end)
		dd.DragEnd:Connect(function()
			local p = posDe(inst)
			log("🖐️ DragEnd en '" .. inst.Name .. "' OnShelf=" .. tostring(inst:GetAttribute("OnShelf"))
				.. " pos=" .. (p and string.format("%.1f,%.1f,%.1f", p.X, p.Y, p.Z) or "?"))
		end)
	end
	inst:GetAttributeChangedSignal("OnShelf"):Connect(function()
		log("🌱 OnShelf de '" .. inst.Name .. "' cambio a " .. tostring(inst:GetAttribute("OnShelf")))
	end)
end

task.spawn(function()
	while getgenv().RegistradorArrastreActivo do
		local r = raiz()
		local di = workspace:FindFirstChild("DroppedItems")
		if r and di then
			for _, inst in ipairs(di:GetChildren()) do
				if inst.Name == "Carrot" then
					local p = posDe(inst)
					if p and (p - r.Position).Magnitude <= 40 then
						vigilar(inst)
					end
				end
			end
		end
		task.wait(2)
	end
end)

-- ===== posicion de la zanahoria mas cercana cada 0.5s =====
task.spawn(function()
	local ultimo = ""
	while getgenv().RegistradorArrastreActivo do
		local r = raiz()
		local di = workspace:FindFirstChild("DroppedItems")
		if r and di then
			local mejor, mejorDist = nil, math.huge
			for _, inst in ipairs(di:GetChildren()) do
				if inst.Name == "Carrot" then
					local p = posDe(inst)
					if p then
						local d = (p - r.Position).Magnitude
						if d < mejorDist then mejor, mejorDist = inst, d end
					end
				end
			end
			if mejor and mejorDist <= 30 then
				local p = posDe(mejor)
				local linea = string.format("🥕 cercana dist=%.1f pos=%.1f,%.1f,%.1f OnShelf=%s",
					mejorDist, p.X, p.Y, p.Z, tostring(mejor:GetAttribute("OnShelf")))
				if linea ~= ultimo then
					ultimo = linea
					log(linea)
				end
			end
		end
		task.wait(0.5)
	end
end)

log("Listo. Acercate a una parcela y cosecha UNA zanahoria a mano, como siempre.")
log("Despues pulsa COPIAR DATOS y pasame el registro.")
