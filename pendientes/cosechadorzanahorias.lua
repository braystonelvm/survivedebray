-- COSECHADOR DE ZANAHORIAS V3 DRAG+MANO
-- Despega/levanta las Carrot de parcela (OnShelf=true) dentro del radio
-- y las bota hacia un lado (offset lateral 8 studs, arriba 3). Una por una.
local Players = game:GetService("Players")
local lp = Players.LocalPlayer
local pg = lp:WaitForChild("PlayerGui")

if pg:FindFirstChild("CosechadorZanahorias") then pg.CosechadorZanahorias:Destroy() end

local radio = 60
local cosechando = false
local lineas = {}

local gui = Instance.new("ScreenGui")
gui.Name = "CosechadorZanahorias"
gui.ResetOnSpawn = false
gui.Parent = pg

local frame = Instance.new("Frame")
frame.Size = UDim2.new(0, 520, 0, 496)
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
titulo.Text = "🥕 COSECHADOR DE ZANAHORIAS V3 DRAG+MANO"
titulo.Parent = frame

local caja = Instance.new("TextBox")
caja.Size = UDim2.new(1, -16, 1, -228)
caja.Position = UDim2.new(0, 8, 0, 38)
caja.BackgroundColor3 = Color3.fromRGB(15, 15, 22)
caja.TextColor3 = Color3.fromRGB(220, 220, 220)
caja.Font = Enum.Font.Code
caja.TextSize = 12
caja.TextXAlignment = Enum.TextXAlignment.Left
caja.TextYAlignment = Enum.TextYAlignment.Top
caja.MultiLine = true
caja.ClearTextOnFocus = false
caja.Text = "Listo. Pulsa COSECHAR cerca de las parcelas."
caja.Parent = frame

local function log(m)
	table.insert(lineas, os.date("%H:%M:%S") .. " " .. m)
	if #lineas > 300 then table.remove(lineas, 1) end
	caja.Text = table.concat(lineas, "\n")
end

local function boton(texto, pos, size, color, fn)
	local b = Instance.new("TextButton")
	b.Size = size
	b.Position = pos
	b.BackgroundColor3 = color
	b.TextColor3 = Color3.new(1, 1, 1)
	b.Font = Enum.Font.GothamBold
	b.TextSize = 14
	b.Text = texto
	b.BorderSizePixel = 0
	b.Parent = frame
	b.MouseButton1Click:Connect(fn)
	return b
end

local btnRadio = boton("RADIO: 60", UDim2.new(0, 8, 1, -184), UDim2.new(0.34, -8, 0, 34), Color3.fromRGB(60, 60, 80), function() end)
boton("➖", UDim2.new(0.34, 4, 1, -184), UDim2.new(0.16, -8, 0, 34), Color3.fromRGB(90, 60, 60), function()
	radio = math.max(10, radio - 10)
	btnRadio.Text = "RADIO: " .. radio
	log("Radio: " .. radio)
end)
boton("➕", UDim2.new(0.5, 4, 1, -184), UDim2.new(0.16, -8, 0, 34), Color3.fromRGB(60, 90, 60), function()
	radio = math.min(300, radio + 10)
	btnRadio.Text = "RADIO: " .. radio
	log("Radio: " .. radio)
end)
boton("COPIAR DATOS", UDim2.new(0.66, 4, 1, -184), UDim2.new(0.34, -12, 0, 34), Color3.fromRGB(40, 90, 160), function()
	if setclipboard then
		setclipboard("=== COSECHA ZANAHORIAS ===\n" .. table.concat(lineas, "\n") .. "\n=== FIN, copia y pasame esto ===")
		log("Datos copiados al portapapeles.")
	else
		log("Sin setclipboard en este ejecutor.")
	end
end)

local function rootPos()
	local ch = lp.Character
	local r = ch and ch:FindFirstChild("HumanoidRootPart")
	return r and r.Position or Vector3.new(0, 0, 0)
end

local function cosechar()
	if cosechando then return end
	cosechando = true
	task.spawn(function()
		local miPos = rootPos()
		local di = workspace:FindFirstChild("DroppedItems")
		local lista = {}
		if di then
			for _, inst in ipairs(di:GetChildren()) do
				if inst.Name == "Carrot" and inst:GetAttribute("OnShelf") == true then
					local ok, piv = pcall(function() return inst:GetPivot() end)
					if ok then
						local dist = (piv.Position - miPos).Magnitude
						if dist <= radio then
							table.insert(lista, {inst = inst, pos = piv.Position, dist = dist})
						end
					end
				end
			end
		end
		table.sort(lista, function(a, b) return a.dist < b.dist end)
		log(string.format("Cosecha: %d zanahorias de parcela en radio %d", #lista, radio))
		local n = 0
		for i, item in ipairs(lista) do
			if not cosechando then
				log("Detenido por el usuario en " .. n .. "/" .. #lista)
				break
			end
			local inst = item.inst
			if inst.Parent then
				local ok, err = pcall(function()
					for _, d in ipairs(inst:GetDescendants()) do
						if d:IsA("BasePart") then
							d.Anchored = false
							d.AssemblyLinearVelocity = Vector3.zero
							d.AssemblyAngularVelocity = Vector3.zero
						end
					end
					local destino = item.pos + Vector3.new(8, 3, 0)
					inst:PivotTo(CFrame.new(destino))
					for _, d in ipairs(inst:GetDescendants()) do
						if d:IsA("BasePart") then
							d.AssemblyLinearVelocity = Vector3.zero
							d.AssemblyAngularVelocity = Vector3.zero
						end
					end
				end)
				if ok then
					n = n + 1
					log(string.format("#%d cosechada dist=%d pos=%.1f,%.1f,%.1f -> +8 lado, +3 arriba", i, math.floor(item.dist), item.pos.X, item.pos.Y, item.pos.Z))
				else
					log("#" .. i .. " ERROR: " .. tostring(err))
				end
			else
				log("#" .. i .. " ya no existe, salto")
			end
			task.wait(0.15)
		end
		log(string.format("FIN cosecha: %d/%d zanahorias despegadas", n, #lista))
		cosechando = false
	end)
end

boton("🥕 COSECHAR", UDim2.new(0, 8, 1, -142), UDim2.new(0.5, -12, 0, 38), Color3.fromRGB(40, 140, 60), cosechar)
boton("🛑 DETENER", UDim2.new(0.5, 4, 1, -142), UDim2.new(0.5, -12, 0, 38), Color3.fromRGB(160, 40, 40), function()
	cosechando = false
	log("Detener pedido.")
end)

-- ===== METODO DRAGDETECTOR REAL =====
local function cosecharDrag()
	if cosechando then return end
	cosechando = true
	task.spawn(function()
		local miPos = rootPos()
		local di = workspace:FindFirstChild("DroppedItems")
		local lista = {}
		if di then
			for _, inst in ipairs(di:GetChildren()) do
				if inst.Name == "Carrot" and inst:GetAttribute("OnShelf") == true then
					local ok, piv = pcall(function() return inst:GetPivot() end)
					if ok then
						local dist = (piv.Position - miPos).Magnitude
						if dist <= radio then
							table.insert(lista, {inst = inst, pos = piv.Position, dist = dist})
						end
					end
				end
			end
		end
		table.sort(lista, function(a, b) return a.dist < b.dist end)
		log(string.format("DRAG: %d zanahorias de parcela en radio %d", #lista, radio))
		local n = 0
		for i, item in ipairs(lista) do
			if not cosechando then
				log("DRAG detenido en " .. n .. "/" .. #lista)
				break
			end
			local inst = item.inst
			if not inst.Parent then
				log("#" .. i .. " DRAG ya no existe, salto")
			else
				local dd = inst:FindFirstChildWhichIsA("DragDetector", true)
				if not dd then
					local f = inst:FindFirstChild("DragDetector", true)
					if f then dd = f end
				end
				local shelfAntes = inst:GetAttribute("OnShelf")
				log(string.format("#%d DRAG inicio dist=%d pos=%.1f,%.1f,%.1f OnShelf=%s DragDetector=%s", i, math.floor(item.dist), item.pos.X, item.pos.Y, item.pos.Z, tostring(shelfAntes), dd and dd:GetFullName() or "NO"))
				if dd then
					pcall(function() log("  dd Enabled=" .. tostring(dd.Enabled) .. " MaxDragDistance=" .. tostring(dd.MaxDragDistance) .. " DragStyle=" .. tostring(dd.DragStyle)) end)
				end
				local ok, err = pcall(function()
					for _, d in ipairs(inst:GetDescendants()) do
						if d:IsA("BasePart") then d.Anchored = false end
					end
					-- DragStart
					if dd and firesignal and dd.DragStart then
						firesignal(dd.DragStart, lp)
						log("  firesignal DragStart OK")
					else
						log("  sin firesignal/DragStart")
					end
					-- mover en pasos suaves hacia un lado + arriba, manteniendo el drag
					local origen = inst:GetPivot()
					local destino = item.pos + Vector3.new(8, 3, 0)
					local pasos = 20
					for paso = 1, pasos do
						if not cosechando then break end
						local t = paso / pasos
						local pos = item.pos:Lerp(destino, t)
						inst:PivotTo(CFrame.new(pos) * (origen - origen.Position))
						if dd and firesignal and dd.DragContinue then
							pcall(function() firesignal(dd.DragContinue, lp) end)
						end
						task.wait(0.03)
					end
					-- DragEnd
					if dd and firesignal and dd.DragEnd then
						firesignal(dd.DragEnd, lp)
						log("  firesignal DragEnd OK")
					end
					for _, d in ipairs(inst:GetDescendants()) do
						if d:IsA("BasePart") then
							d.AssemblyLinearVelocity = Vector3.zero
							d.AssemblyAngularVelocity = Vector3.zero
						end
					end
				end)
				if not ok then log("#" .. i .. " DRAG ERROR: " .. tostring(err)) end
				task.wait(0.5)
				if inst.Parent then
					local shelfDespues = inst:GetAttribute("OnShelf")
					local ok2, piv2 = pcall(function() return inst:GetPivot() end)
					local desp = ok2 and (piv2.Position - item.pos).Magnitude or -1
					local exito = (shelfDespues ~= true) or desp > 4
					if exito then n = n + 1 end
					log(string.format("#%d DRAG resultado: OnShelf %s -> %s | desplazamiento=%.1f | %s", i, tostring(shelfAntes), tostring(shelfDespues), desp, exito and "COSECHADA" or "SIN CAMBIO (servidor no acepto)"))
				else
					n = n + 1
					log("#" .. i .. " DRAG resultado: desaparecio de DroppedItems (recogida?)")
				end
			end
			task.wait(0.15)
		end
		log(string.format("FIN DRAG: %d/%d cosechadas de verdad", n, #lista))
		cosechando = false
	end)
end

boton("✋ COSECHAR DRAG (DragDetector real)", UDim2.new(0, 8, 1, -94), UDim2.new(1, -16, 0, 38), Color3.fromRGB(180, 110, 20), cosecharDrag)

-- ===== ACUMULAR EN MANO =====
local acumulando = false
local btnMano
local function posMano()
	local ch = lp.Character
	if not ch then return rootPos() end
	local mano = ch:FindFirstChild("RightHand") or ch:FindFirstChild("Right Arm") or ch:FindFirstChild("HumanoidRootPart")
	if mano then return mano.Position + Vector3.new(0, 1, 0) end
	return rootPos()
end
local function acumularEnMano()
	if acumulando then
		acumulando = false
		log("ACUMULAR EN MANO: apagar pedido, soltando...")
		return
	end
	if cosechando then log("Espera a que termine la cosecha actual."); return end
	acumulando = true
	if btnMano then btnMano.Text = "✋ ACUMULANDO EN MANO... (toca para soltar)" end
	task.spawn(function()
		local miPos = rootPos()
		local di = workspace:FindFirstChild("DroppedItems")
		local lista = {}
		if di then
			for _, inst in ipairs(di:GetChildren()) do
				if inst.Name == "Carrot" and inst:GetAttribute("OnShelf") == true then
					local ok, piv = pcall(function() return inst:GetPivot() end)
					if ok and (piv.Position - miPos).Magnitude <= radio then
						table.insert(lista, inst)
					end
				end
			end
		end
		log(string.format("ACUMULAR EN MANO: %d zanahorias en radio %d, arrastrando todas a la mano sin soltar", #lista, radio))
		-- DragStart en todas
		for i, inst in ipairs(lista) do
			pcall(function()
				for _, d in ipairs(inst:GetDescendants()) do
					if d:IsA("BasePart") then d.Anchored = false end
				end
				local dd = inst:FindFirstChildWhichIsA("DragDetector", true)
				if dd and firesignal and dd.DragStart then firesignal(dd.DragStart, lp) end
			end)
			if i % 10 == 0 then log("  DragStart en " .. i .. "/" .. #lista) end
		end
		log("  DragStart en todas. Manteniendo acumuladas en la mano...")
		local vueltas = 0
		while acumulando do
			vueltas = vueltas + 1
			local destinoBase = posMano()
			local vivas = 0
			for i, inst in ipairs(lista) do
				if inst.Parent then
					vivas = vivas + 1
					-- rejilla suave alrededor de la mano para que no se encimen en un punto
					local col = (i - 1) % 6
					local fila = math.floor((i - 1) / 6) % 6
					local capa = math.floor((i - 1) / 36)
					local offset = Vector3.new((col - 2.5) * 0.7, capa * 0.7, (fila - 2.5) * 0.7)
					pcall(function()
						inst:PivotTo(CFrame.new(destinoBase + offset))
						local dd = inst:FindFirstChildWhichIsA("DragDetector", true)
						if dd and firesignal and dd.DragContinue then firesignal(dd.DragContinue, lp) end
					end)
				end
			end
			if vueltas % 40 == 0 then
				local shelf = 0
				for _, inst in ipairs(lista) do
					if inst.Parent and inst:GetAttribute("OnShelf") == true then shelf = shelf + 1 end
				end
				log(string.format("  manteniendo: %d vivas, %d siguen OnShelf=true (servidor)", vivas, shelf))
			end
			task.wait(0.05)
		end
		-- soltar: DragEnd en todas
		local soltadas = 0
		for _, inst in ipairs(lista) do
			if inst.Parent then
				pcall(function()
					local dd = inst:FindFirstChildWhichIsA("DragDetector", true)
					if dd and firesignal and dd.DragEnd then firesignal(dd.DragEnd, lp) end
					for _, d in ipairs(inst:GetDescendants()) do
						if d:IsA("BasePart") then
							d.AssemblyLinearVelocity = Vector3.zero
							d.AssemblyAngularVelocity = Vector3.zero
						end
					end
				end)
				soltadas = soltadas + 1
			end
		end
		task.wait(0.5)
		local shelf = 0
		for _, inst in ipairs(lista) do
			if inst.Parent and inst:GetAttribute("OnShelf") == true then shelf = shelf + 1 end
		end
		log(string.format("ACUMULAR EN MANO fin: solte %d, quedan OnShelf=true %d/%d", soltadas, shelf, #lista))
		if btnMano then btnMano.Text = "🤲 ACUMULAR EN MANO" end
	end)
end
btnMano = boton("🤲 ACUMULAR EN MANO", UDim2.new(0, 8, 1, -46), UDim2.new(1, -16, 0, 38), Color3.fromRGB(140, 60, 180), acumularEnMano)

log("Cosechador listo. Radio " .. radio .. ". Solo Carrot con OnShelf=true (parcela).")
