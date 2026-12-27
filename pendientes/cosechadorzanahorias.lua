-- COSECHADOR DE ZANAHORIAS V1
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
frame.Size = UDim2.new(0, 520, 0, 400)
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
titulo.Text = "🥕 COSECHADOR DE ZANAHORIAS V1"
titulo.Parent = frame

local caja = Instance.new("TextBox")
caja.Size = UDim2.new(1, -16, 1, -132)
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

local btnRadio = boton("RADIO: 60", UDim2.new(0, 8, 1, -88), UDim2.new(0.34, -8, 0, 34), Color3.fromRGB(60, 60, 80), function() end)
boton("➖", UDim2.new(0.34, 4, 1, -88), UDim2.new(0.16, -8, 0, 34), Color3.fromRGB(90, 60, 60), function()
	radio = math.max(10, radio - 10)
	btnRadio.Text = "RADIO: " .. radio
	log("Radio: " .. radio)
end)
boton("➕", UDim2.new(0.5, 4, 1, -88), UDim2.new(0.16, -8, 0, 34), Color3.fromRGB(60, 90, 60), function()
	radio = math.min(300, radio + 10)
	btnRadio.Text = "RADIO: " .. radio
	log("Radio: " .. radio)
end)
boton("COPIAR DATOS", UDim2.new(0.66, 4, 1, -88), UDim2.new(0.34, -12, 0, 34), Color3.fromRGB(40, 90, 160), function()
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

boton("🥕 COSECHAR", UDim2.new(0, 8, 1, -46), UDim2.new(0.5, -12, 0, 38), Color3.fromRGB(40, 140, 60), cosechar)
boton("🛑 DETENER", UDim2.new(0.5, 4, 1, -46), UDim2.new(0.5, -12, 0, 38), Color3.fromRGB(160, 40, 40), function()
	cosechando = false
	log("Detener pedido.")
end)

log("Cosechador listo. Radio " .. radio .. ". Solo Carrot con OnShelf=true (parcela).")
