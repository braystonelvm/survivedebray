-- REGISTRADOR MARTILLO V2 COPIA UTIL SIN DELAY
-- Espia como se usa el Repair Hammer a mano: inventario/tools y atributos,
-- equipar/desequipar, activaciones, remotos FireServer/InvokeServer,
-- prompts de reparacion cercanos, asiento/coche y acciones del muneco.
-- Objetivo: saber si se puede reparar el coche desde adentro / automatico.
-- Solo registra, no mueve ni activa nada. PAUSA/REANUDAR + COPIAR DATOS.
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local lp = Players.LocalPlayer
local pg = lp:WaitForChild("PlayerGui")
local bp = lp:WaitForChild("Backpack")
-- funciones del executor capturadas como globales peladas (asi copian los scripts que si funcionan)
local _setclipboard, _toclipboard, _writeclipboard, _getclipboard =
	setclipboard, toclipboard, writeclipboard, getclipboard
local _syn = syn

if pg:FindFirstChild("RegistradorMartillo") then pg.RegistradorMartillo:Destroy() end
if getgenv().RegistradorMartilloActivo then
	getgenv().RegistradorMartilloActivo = false -- la anterior deja de registrar
	task.wait(0.1)
end
getgenv().RegistradorMartilloActivo = true

local pausado = false
local eventosPausados = 0
local lineas = {}
local cajaSucia = false
local function hora() return os.date("%H:%M:%S") end

-- ===== GUI =====
local gui = Instance.new("ScreenGui")
gui.Name = "RegistradorMartillo"
gui.ResetOnSpawn = false
gui.Parent = pg

local frame = Instance.new("Frame")
frame.Size = UDim2.new(0, 560, 0, 430)
frame.Position = UDim2.new(0, 20, 0, 80)
frame.BackgroundColor3 = Color3.fromRGB(25, 25, 35)
frame.BorderSizePixel = 0
frame.Active = true
frame.Draggable = true
frame.Parent = gui

local titulo = Instance.new("TextLabel")
titulo.Size = UDim2.new(1, 0, 0, 30)
titulo.BackgroundColor3 = Color3.fromRGB(180, 110, 30)
titulo.TextColor3 = Color3.new(1, 1, 1)
titulo.Font = Enum.Font.GothamBold
titulo.TextSize = 15
titulo.Text = "🔨 REGISTRADOR MARTILLO V2 - copia util, sin delay"
titulo.Parent = frame

local caja = Instance.new("TextBox")
caja.Size = UDim2.new(1, -16, 1, -116)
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

local animacionesFiltradas = 0
local function log(msg, forzar)
	if not getgenv().RegistradorMartilloActivo then return end
	if pausado and not forzar then
		eventosPausados = eventosPausados + 1
		return
	end
	-- solo registro util: lo que entra aqui es lo que se copia, nada mas
	table.insert(lineas, "[" .. hora() .. "] " .. msg)
	if #lineas > 3000 then table.remove(lineas, 1) end
	caja.Text = table.concat(lineas, "\n") -- inmediato, sin delay
end

local function boton(texto, x, fila, color, fn)
	local b = Instance.new("TextButton")
	b.Size = UDim2.new(0.5, -12, 0, 34)
	b.Position = UDim2.new(x, 8, 1, fila)
	b.BackgroundColor3 = color
	b.TextColor3 = Color3.new(1, 1, 1)
	b.Font = Enum.Font.GothamBold
	b.TextSize = 14
	b.Text = texto
	b.Parent = frame
	b.MouseButton1Click:Connect(fn)
	return b
end

local btnCopiar = boton("📋 COPIAR DATOS", 0, -80, Color3.fromRGB(40, 140, 70), function() end)
btnCopiar.MouseButton1Click:Connect(function()
	-- solo el registro util (lineas ya viene filtrado), copia inmediata sin delay
	local texto = "=== REGISTRO MARTILLO " .. hora() .. " ===\n"
		.. "Jugador: " .. lp.Name .. "\n"
		.. table.concat(lineas, "\n")
		.. "\n=== FIN ==="
	caja.Text = texto
	local candidatas = {}
	local function agregar(nombre, fn)
		if type(fn) == "function" then table.insert(candidatas, { nombre, fn }) end
	end
	agregar("setclipboard", _setclipboard)
	agregar("toclipboard", _toclipboard)
	agregar("writeclipboard", _writeclipboard)
	if _syn then agregar("syn.write_clipboard", _syn.write_clipboard) end
	local okG, genv = pcall(getgenv)
	if okG and type(genv) == "table" then
		agregar("getgenv.setclipboard", genv.setclipboard)
		agregar("getgenv.toclipboard", genv.toclipboard)
		agregar("getgenv.writeclipboard", genv.writeclipboard)
	end
	if type(Clipboard) == "table" then agregar("Clipboard.set", Clipboard.set) end
	local intentos, errores = {}, {}
	for _, c in ipairs(candidatas) do
		local ok, e = pcall(c[2], texto)
		table.insert(intentos, c[1] .. (ok and "=ok" or "=ERROR"))
		if not ok then table.insert(errores, c[1] .. ": " .. tostring(e)) end
	end
	-- verificacion real si el executor permite leer el portapapeles
	local verificado = nil
	if type(_getclipboard) == "function" then
		local ok, leido = pcall(_getclipboard)
		if ok and type(leido) == "string" then verificado = (leido == texto) end
	end
	if verificado == true then
		btnCopiar.Text = "✅ COPIADO Y VERIFICADO (" .. #lineas .. " líneas)"
		log("📋 COPIADO Y VERIFICADO leyendo el portapapeles (" .. #lineas .. " líneas utiles, "
			.. #texto .. " caracteres) via " .. table.concat(intentos, ", "), true)
	elseif verificado == false then
		btnCopiar.Text = "❌ NO SE GUARDÓ - copia manual"
		log("❌ NO se guardo en el portapapeles (verificado leyendo: no coincide). Intentos: "
			.. table.concat(intentos, ", "), true)
		log("👉 Copia manual: clic en la caja, Ctrl+A y Ctrl+C.", true)
	elseif #intentos > 0 and #errores < #candidatas then
		btnCopiar.Text = "⚠️ ENVIADO, PEGA PARA COMPROBAR"
		log("⚠️ Copia enviada a " .. table.concat(intentos, ", ")
			.. " pero este executor no deja leer el portapapeles para verificar. Pega (Ctrl+V) para comprobar.", true)
	else
		btnCopiar.Text = "❌ NO COPIÓ - copia manual"
		log("❌ Sin funcion de portapapeles que funcione. "
			.. (#errores > 0 and table.concat(errores, " | ") or "ninguna encontrada"), true)
		log("👉 Copia manual: clic en la caja, Ctrl+A y Ctrl+C.", true)
	end
end)

local btnPausa = boton("⏸️ PAUSAR REGISTRO", 0.5, -80, Color3.fromRGB(170, 130, 30), function() end)
btnPausa.MouseButton1Click:Connect(function()
	pausado = not pausado
	if pausado then
		btnPausa.Text = "▶️ REANUDAR REGISTRO"
		btnPausa.BackgroundColor3 = Color3.fromRGB(40, 140, 70)
		log("⏸️ REGISTRO PAUSADO (lo que pase ahora no se anota)", true)
	else
		btnPausa.Text = "⏸️ PAUSAR REGISTRO"
		btnPausa.BackgroundColor3 = Color3.fromRGB(170, 130, 30)
		log("▶️ REGISTRO REANUDADO (se saltaron " .. eventosPausados .. " eventos en pausa)", true)
		eventosPausados = 0
	end
end)

-- bolita circular HUD + minimizar (como todos los scripts de lincoln)
local bolita = Instance.new("TextButton")
bolita.Name = "BolitaHUD"
bolita.Size = UDim2.new(0, 56, 0, 56)
bolita.Position = UDim2.new(0, 20, 0, 530)
bolita.BackgroundColor3 = Color3.fromRGB(180, 110, 30)
bolita.TextColor3 = Color3.new(1, 1, 1)
bolita.Font = Enum.Font.GothamBold
bolita.TextSize = 22
bolita.Text = "🔨"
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

-- ===== utilidades =====
local function atributos(inst)
	local partes = {}
	local ok, attrs = pcall(function() return inst:GetAttributes() end)
	if ok then
		for k, v in pairs(attrs) do
			table.insert(partes, k .. "=" .. tostring(v))
		end
	end
	table.sort(partes)
	return #partes > 0 and table.concat(partes, ", ") or "(sin atributos)"
end

local function esMartillo(inst)
	local n = inst.Name:lower()
	return n:find("hammer") or n:find("martillo") or n:find("repair") or n:find("repar")
end

local function raiz()
	local ch = lp.Character
	return ch and ch:FindFirstChild("HumanoidRootPart")
end

local function posTexto(inst)
	local p
	if inst:IsA("Model") then
		local ok, cf = pcall(function() return inst:GetPivot() end)
		if ok then p = cf.Position end
	elseif inst:IsA("BasePart") then
		p = inst.Position
	else
		local parte = inst:FindFirstChildWhichIsA("BasePart", true)
		p = parte and parte.Position
	end
	return p and string.format("%.1f,%.1f,%.1f", p.X, p.Y, p.Z) or "?"
end

-- ===== inventario / tools =====
local toolsVigiladas = {}

local function describirTool(tool, donde, forzar)
	log("🧰 TOOL '" .. tool.Name .. "' en " .. donde
		.. " | ToolTip='" .. tostring(tool.ToolTip) .. "'"
		.. " RequiresHandle=" .. tostring(tool.RequiresHandle)
		.. " CanBeDropped=" .. tostring(tool.CanBeDropped)
		.. " Enabled=" .. tostring(tool.Enabled), forzar)
	log("   atributos: " .. atributos(tool), forzar)
	local hijos = tool:GetDescendants()
	log("   descendientes (" .. #hijos .. "):", forzar)
	for i, d in ipairs(hijos) do
		if i > 40 then
			log("   ... y " .. (#hijos - 40) .. " mas", forzar)
			break
		end
		local extra = ""
		if d:IsA("ValueBase") then extra = " valor=" .. tostring(d.Value) end
		if d:IsA("ProximityPrompt") then
			extra = " Action='" .. d.ActionText .. "' Object='" .. d.ObjectText
				.. "' Hold=" .. d.HoldDuration .. " Enabled=" .. tostring(d.Enabled)
		end
		log("   - " .. d.ClassName .. " '" .. d.Name .. "' ruta=" .. d:GetFullName() .. extra, forzar)
		if esMartillo(tool) then
			local a = atributos(d)
			if a ~= "(sin atributos)" then log("     atributos: " .. a, forzar) end
		end
	end
end

local function vigilarTool(tool)
	if toolsVigiladas[tool] then return end
	toolsVigiladas[tool] = true
	tool.Equipped:Connect(function()
		log("✋ EQUIPADO '" .. tool.Name .. "' (padre=" .. tostring(tool.Parent and tool.Parent.Name) .. ")")
	end)
	tool.Unequipped:Connect(function()
		log("🖐️ DESEQUIPADO '" .. tool.Name .. "'")
	end)
	tool.Activated:Connect(function()
		local r = raiz()
		log("⚡ ACTIVADO '" .. tool.Name .. "' pos=" .. (r and posTexto(r) or "?"))
	end)
	tool.Deactivated:Connect(function()
		log("💤 DESACTIVADO '" .. tool.Name .. "'")
	end)
	tool.AttributeChanged:Connect(function(nombre)
		log("🏷️ Atributo '" .. nombre .. "' de '" .. tool.Name .. "' = " .. tostring(tool:GetAttribute(nombre)))
	end)
	for _, d in ipairs(tool:GetDescendants()) do
		if d:IsA("ValueBase") then
			d.Changed:Connect(function(v)
				log("🔢 Valor '" .. d.Name .. "' (" .. d.ClassName .. ") en '" .. tool.Name .. "' = " .. tostring(v))
			end)
		end
	end
end

local function fotoInventario(forzar)
	log("===== FOTO INVENTARIO =====", forzar)
	local okFoto, errFoto = pcall(function()
		local ch = lp.Character
		log("Personaje: " .. tostring(ch and ch.Name) .. " pos=" .. (raiz() and posTexto(raiz()) or "?"), forzar)
		local hum = ch and ch:FindFirstChildOfClass("Humanoid")
		if hum then
			log("Humanoid: vida=" .. math.floor(hum.Health) .. "/" .. math.floor(hum.MaxHealth)
				.. " Sit=" .. tostring(hum.Sit)
				.. " SeatPart=" .. tostring(hum.SeatPart and hum.SeatPart:GetFullName()), forzar)
		end
		-- mochila fresca cada vez (la vieja puede quedar reemplazada al respawnear)
		local mochila = lp:FindFirstChild("Backpack") or bp
		local contenedores = { { mochila, "Backpack" }, { ch, "MANO/personaje" },
			{ lp:FindFirstChild("StarterGear"), "StarterGear" } }
		local totalTools = 0
		for _, par in ipairs(contenedores) do
			local cont, donde = par[1], par[2]
			if not cont then
				log("Contenedor " .. donde .. ": no existe", forzar)
			else
				local hijos = cont:GetChildren()
				log("Contenedor " .. donde .. " (" .. cont:GetFullName() .. "): " .. #hijos .. " hijos", forzar)
				for _, inst in ipairs(hijos) do
					if inst:IsA("Tool") then
						totalTools = totalTools + 1
						local okT, errT = pcall(function()
							vigilarTool(inst)
							describirTool(inst, donde, forzar)
						end)
						if not okT then
							log("⚠️ Error describiendo tool '" .. inst.Name .. "': " .. tostring(errT), forzar)
						end
					elseif donde == "Backpack" then
						log("🎒 En Backpack (no tool): " .. inst.ClassName .. " '" .. inst.Name .. "'", forzar)
					end
				end
			end
		end
		log("Total tools encontradas: " .. totalTools, forzar)
	end)
	if not okFoto then
		log("⚠️ ERROR en FOTO INVENTARIO: " .. tostring(errFoto), true)
	end
	log("===== FIN FOTO =====", forzar)
end

boton("🧰 FOTO INVENTARIO", 0, -42, Color3.fromRGB(60, 90, 160), function()
	fotoInventario(true)
end)

boton("🧹 LIMPIAR", 0.5, -42, Color3.fromRGB(90, 90, 110), function()
	lineas = {}
	cajaSucia = true
	log("Registro limpio. Repara a mano como siempre.", true)
end)

bp.ChildAdded:Connect(function(inst)
	if inst:IsA("Tool") then
		vigilarTool(inst)
		log("🎒 Tool entra a mochila: '" .. inst.Name .. "'")
		if esMartillo(inst) then describirTool(inst, "Backpack (nuevo)") end
	end
end)
bp.ChildRemoved:Connect(function(inst)
	if inst:IsA("Tool") then log("🎒 Tool sale de mochila: '" .. inst.Name .. "'") end
end)

-- ===== personaje: acciones, asiento, animaciones =====
local function vigilarPersonaje(ch)
	log("🧍 Personaje listo: " .. ch.Name .. " pos=" .. posTexto(ch))
	local hum = ch:WaitForChild("Humanoid", 5)
	if not hum then return end
	hum.StateChanged:Connect(function(viejo, nuevo)
		local n = tostring(nuevo)
		if n:find("Seated") or n:find("Dead") or n:find("Physics") or n:find("Ragdoll") then
			log("🚶 Estado muneco: " .. tostring(viejo) .. " -> " .. n)
		end
	end)
	hum.Seated:Connect(function(sentado, asiento)
		log("💺 Seated=" .. tostring(sentado) .. " asiento=" .. tostring(asiento and asiento:GetFullName()))
		if sentado and asiento then
			local modelo = asiento:FindFirstAncestorOfClass("Model")
			if modelo then
				log("🚗 Coche/modelo del asiento: '" .. modelo.Name .. "' ruta=" .. modelo:GetFullName()
					.. " pos=" .. posTexto(modelo))
				log("   atributos coche: " .. atributos(modelo))
			end
		end
	end)
	hum:GetPropertyChangedSignal("SeatPart"):Connect(function()
		log("💺 SeatPart ahora: " .. tostring(hum.SeatPart and hum.SeatPart:GetFullName()))
	end)
	-- saltos no se registran: ruido, no aporta a la reparacion
	local ultimaVida = hum.Health
	hum.HealthChanged:Connect(function(vida)
		if math.abs(vida - ultimaVida) >= 1 then
			ultimaVida = vida
			log("❤️ Vida muneco: " .. math.floor(vida) .. "/" .. math.floor(hum.MaxHealth))
		end
	end)
	hum.Died:Connect(function() log("💀 Muneco murio") end)
	local animator = hum:FindFirstChildOfClass("Animator")
	if animator then
		animator.AnimationPlayed:Connect(function(track)
			local anim = track.Animation
			local nombre = tostring(anim and anim.Name)
			local bajo = nombre:lower()
			-- solo animaciones utiles; caminar/idle/disparar se filtran (ruido)
			if bajo:find("repair") or bajo:find("hammer") or bajo:find("martillo") or bajo:find("repar") then
				log("🎬 Animacion util: '" .. nombre .. "' id="
					.. tostring(anim and anim.AnimationId) .. " velocidad=" .. tostring(track.Speed))
			else
				animacionesFiltradas = animacionesFiltradas + 1
			end
		end)
	end
	ch.ChildAdded:Connect(function(inst)
		if inst:IsA("Tool") then
			vigilarTool(inst)
			log("✋ Tool en mano/personaje: '" .. inst.Name .. "'")
		end
	end)
	ch.ChildRemoved:Connect(function(inst)
		if inst:IsA("Tool") then log("🖐️ Tool sale del personaje: '" .. inst.Name .. "'") end
	end)
	ch.AttributeChanged:Connect(function(nombre)
		log("🏷️ Atributo personaje '" .. nombre .. "' = " .. tostring(ch:GetAttribute(nombre)))
	end)
end

if lp.Character then task.spawn(vigilarPersonaje, lp.Character) end
lp.CharacterAdded:Connect(function(ch)
	task.spawn(vigilarPersonaje, ch)
	task.delay(1, function() fotoInventario(false) end)
end)

-- entradas: clics y teclas de accion (sin inundar con WASD)
UserInputService.InputBegan:Connect(function(input, procesado)
	if procesado then return end
	local tipo = input.UserInputType
	if tipo == Enum.UserInputType.MouseButton1 or tipo == Enum.UserInputType.MouseButton2 then
		local mano = "ninguna"
		local ch = lp.Character
		if ch then
			local t = ch:FindFirstChildOfClass("Tool")
			if t then mano = t.Name end
		end
		log("🖱️ Clic " .. tostring(tipo) .. " con tool en mano: '" .. mano .. "'")
	elseif tipo == Enum.UserInputType.Keyboard then
		local tecla = input.KeyCode
		if tecla == Enum.KeyCode.E or tecla == Enum.KeyCode.F or tecla == Enum.KeyCode.R
			or tecla.Name:match("^%d$") or tecla.Name:match("^Keypad%d$") then
			log("⌨️ Tecla " .. tecla.Name)
		end
	end
end)

-- ===== prompts cercanos (reparacion y demas) =====
local promptsVistos = {} -- [prompt] = texto ultimo estado
local promptsConectados = {}

local function conectarPrompt(prompt)
	if promptsConectados[prompt] then return end
	promptsConectados[prompt] = true
	prompt.PromptShown:Connect(function()
		log("👁️ Prompt VISIBLE '" .. prompt.ActionText .. "' / '" .. prompt.ObjectText
			.. "' en " .. prompt:GetFullName())
	end)
	prompt.PromptHidden:Connect(function()
		log("🙈 Prompt oculto '" .. prompt.ActionText .. "' / '" .. prompt.ObjectText .. "'")
	end)
	prompt.TriggerBegan:Connect(function(jugador)
		log("🔘 Prompt EMPIEZA '" .. prompt.ActionText .. "' / '" .. prompt.ObjectText
			.. "' por " .. tostring(jugador and jugador.Name) .. " en " .. prompt:GetFullName())
	end)
	prompt.TriggerEnded:Connect(function(jugador)
		log("✅ Prompt TERMINA '" .. prompt.ActionText .. "' / '" .. prompt.ObjectText
			.. "' por " .. tostring(jugador and jugador.Name))
	end)
end

task.spawn(function()
	while getgenv().RegistradorMartilloActivo do
		local r = raiz()
		if r and not pausado then
			local ok, partes = pcall(function()
				return workspace:GetPartBoundsInRadius(r.Position, 60)
			end)
			if ok and partes then
				local ahora = {}
				for _, parte in ipairs(partes) do
					for _, prompt in ipairs(parte:GetChildren()) do
						if prompt:IsA("ProximityPrompt") then
							ahora[prompt] = true
							conectarPrompt(prompt)
							local dist = (parte.Position - r.Position).Magnitude
							local estado = string.format("Action='%s' Object='%s' Enabled=%s Hold=%.1f MaxDist=%.0f dist=%.0f padre=%s",
								prompt.ActionText, prompt.ObjectText, tostring(prompt.Enabled),
								prompt.HoldDuration, prompt.MaxActivationDistance, dist, parte:GetFullName())
							if promptsVistos[prompt] ~= estado then
								local esRepar = (prompt.ActionText .. prompt.ObjectText):lower()
								local marca = (esRepar:find("repair") or esRepar:find("repar")
									or esRepar:find("fix") or esRepar:find("unlock")) and "🔧" or "🔘"
								log(marca .. " Prompt cercano " .. estado)
								promptsVistos[prompt] = estado
							end
						end
					end
				end
				for prompt in pairs(promptsVistos) do
					if not ahora[prompt] then
						log("🔘 Prompt ya no esta cerca: '" .. prompt.ActionText
							.. "' / '" .. prompt.ObjectText .. "'")
						promptsVistos[prompt] = nil
					end
				end
			end
		end
		task.wait(2)
	end
end)

-- ===== coche sentado: valores/atributos que cambian (vida del coche) =====
task.spawn(function()
	local ultimoTexto = ""
	while getgenv().RegistradorMartilloActivo do
		local ch = lp.Character
		local hum = ch and ch:FindFirstChildOfClass("Humanoid")
		local asiento = hum and hum.SeatPart
		if asiento and not pausado then
			local modelo = asiento:FindFirstAncestorOfClass("Model")
			if modelo then
				local partes = { "coche='" .. modelo.Name .. "'", "attrs: " .. atributos(modelo) }
				local n = 0
				for _, d in ipairs(modelo:GetDescendants()) do
					if d:IsA("ValueBase") and n < 25 then
						n = n + 1
						table.insert(partes, d.Name .. "=" .. tostring(d.Value))
					end
					if d:IsA("Configuration") then
						local a = atributos(d)
						if a ~= "(sin atributos)" then
							table.insert(partes, "Config " .. d.Name .. ": " .. a)
						end
					end
				end
				local texto = table.concat(partes, " | ")
				if texto ~= ultimoTexto then
					ultimoTexto = texto
					log("🚗 " .. texto)
				end
			end
		else
			ultimoTexto = ""
		end
		task.wait(1)
	end
end)

-- ===== hook __namecall: FireServer / InvokeServer =====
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
	local args = { ... }
	local partes = {}
	for i = 1, select("#", ...) do
		partes[i] = resumir(args[i])
	end
	return table.concat(partes, ", ")
end

local metodoHook = "namecall"
local mt = getrawmetatable(game)
local namecallOriginal = mt.__namecall
local function alNamecall(self, ...)
	local metodo = getnamecallmethod()
	if getgenv().RegistradorMartilloActivo and not pausado
		and (metodo == "FireServer" or metodo == "InvokeServer")
		and typeof(self) == "Instance"
		and (self:IsA("RemoteEvent") or self:IsA("RemoteFunction")) then
		local ok, resumen = pcall(resumirArgs, ...)
		task.spawn(log, "📡 " .. metodo .. " " .. self.ClassName .. " '" .. self.Name
			.. "' ruta=" .. self:GetFullName()
			.. " args=(" .. (ok and resumen or "?") .. ")")
	elseif getgenv().RegistradorMartilloActivo and pausado
		and (metodo == "FireServer" or metodo == "InvokeServer") then
		eventosPausados = eventosPausados + 1
	end
	return namecallOriginal(self, ...)
end
if type(hookmetamethod) == "function" then
	local okH = pcall(function()
		namecallOriginal = hookmetamethod(game, "__namecall", newcclosure(alNamecall))
	end)
	if okH then metodoHook = "hookmetamethod" end
end
if metodoHook == "namecall" then
	setreadonly(mt, false)
	mt.__namecall = newcclosure(alNamecall)
	setreadonly(mt, true)
end

log("Hook de remotos activo (" .. metodoHook .. "). Solo registro util, no toco nada.", true)
log("Portapapeles disponible: setclipboard=" .. type(_setclipboard)
	.. " toclipboard=" .. type(_toclipboard)
	.. " writeclipboard=" .. type(_writeclipboard)
	.. " getclipboard=" .. type(_getclipboard)
	.. " syn.write_clipboard=" .. type(_syn and _syn.write_clipboard), true)
fotoInventario(true)
log("Listo: equipa el martillo y repara el coche A MANO como siempre (tambien prueba sentado si puedes).", true)
log("Usa PAUSAR cuando no quieras registrar, y al final COPIAR DATOS y pasamelo.", true)
