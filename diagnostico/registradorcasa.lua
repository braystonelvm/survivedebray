-- REGISTRADOR DE CASA V1
-- Casa/tienda que spider detecta como pista: registra alrededor (60 studs)
-- y la estructura que lincoln clickee con SELECCIONAR. Solo registra.
local Players=game:GetService("Players")
local UIS=game:GetService("UserInputService")
local lp=Players.LocalPlayer
local pg=lp:WaitForChild("PlayerGui")
local mouse=lp:GetMouse()
if pg:FindFirstChild("RegistradorCasa") then pg.RegistradorCasa:Destroy() end
getgenv().RegistradorCasaGen=(getgenv().RegistradorCasaGen or 0)+1
local GEN=getgenv().RegistradorCasaGen
local lineas={}
local function hora() return os.date("%H:%M:%S") end
local gui=Instance.new("ScreenGui"); gui.Name="RegistradorCasa"; gui.ResetOnSpawn=false; gui.Parent=pg
local frame=Instance.new("Frame"); frame.Size=UDim2.new(0,580,0,430); frame.Position=UDim2.new(0,20,0,80)
frame.BackgroundColor3=Color3.fromRGB(25,25,35); frame.BorderSizePixel=0; frame.Active=true; frame.Draggable=true; frame.Parent=gui
local titulo=Instance.new("TextLabel"); titulo.Size=UDim2.new(1,0,0,30); titulo.BackgroundColor3=Color3.fromRGB(200,120,40)
titulo.TextColor3=Color3.new(1,1,1); titulo.Font=Enum.Font.GothamBold; titulo.TextSize=15
titulo.Text="🏠 REGISTRADOR DE CASA V1"; titulo.Parent=frame
local caja=Instance.new("TextBox"); caja.Size=UDim2.new(1,-16,1,-130); caja.Position=UDim2.new(0,8,0,38)
caja.BackgroundColor3=Color3.fromRGB(15,15,22); caja.TextColor3=Color3.fromRGB(220,220,220); caja.Font=Enum.Font.Code
caja.TextSize=12; caja.TextXAlignment=Enum.TextXAlignment.Left; caja.TextYAlignment=Enum.TextYAlignment.Top
caja.MultiLine=true; caja.ClearTextOnFocus=false; caja.TextEditable=true; caja.Text=""; caja.Parent=frame
local function log(m)
 if getgenv().RegistradorCasaGen~=GEN then return end
 table.insert(lineas,"["..hora().."] "..m); if #lineas>4000 then table.remove(lineas,1) end
 caja.Text=table.concat(lineas,"\n")
end
local function attrs(inst)
 local t={}; local ok,a=pcall(function() return inst:GetAttributes() end)
 if ok then for k,v in pairs(a) do table.insert(t,k.."="..tostring(v)) end end
 table.sort(t); return #t>0 and table.concat(t,", ") or "(sin atributos)"
end
local function posDe(inst)
 if inst:IsA("BasePart") then return inst.Position, inst.Size end
 if inst:IsA("Model") then local ok,cf,size=pcall(function() return inst:GetBoundingBox() end)
  if ok then return cf.Position,size end
  local p=inst:FindFirstChildWhichIsA("BasePart",true); if p then return p.Position,nil end end
 return nil,nil
end
local function describir(inst,dist)
 local pos,size=posDe(inst)
 log(string.format("%s [%s] dist=%s pos=%s size=%s TileType=%s attrs: %s | %s",
  inst.Name,inst.ClassName,dist and string.format("%.0f",dist) or "?",
  pos and string.format("%.1f,%.1f,%.1f",pos.X,pos.Y,pos.Z) or "?",
  size and string.format("%.0f,%.0f,%.0f",size.X,size.Y,size.Z) or "?",
  tostring(inst:GetAttribute("TileType")),attrs(inst),inst:GetFullName()))
end
local function rootPos()
 local c=lp.Character; local r=c and c:FindFirstChild("HumanoidRootPart"); return r and r.Position
end
local function registrarAlrededor()
 local rp=rootPos(); if not rp then log("❌ Sin personaje") return end
 log("=== ALREDEDOR 60 studs, jugador en "..string.format("%.1f,%.1f,%.1f",rp.X,rp.Y,rp.Z).." ===")
 local vistos={}
 local function revisar(contenedor,nombre)
  if not contenedor then log(nombre..": no existe") return end
  local n=0
  for _,inst in ipairs(contenedor:GetChildren()) do
   local pos=posDe(inst)
   if pos then local d=(pos-rp).Magnitude
    if d<=60 and not vistos[inst] then vistos[inst]=true; n=n+1; describir(inst,d) end end
  end
  log(nombre..": "..n.." dentro de 60 studs")
 end
 local map=workspace:FindFirstChild("Map")
 revisar(map and map:FindFirstChild("Tiles"),"Map.Tiles")
 revisar(workspace:FindFirstChild("Structures"),"Structures")
 -- modelos sueltos de workspace (casas/tiendas pueden vivir ahi)
 local n=0
 for _,inst in ipairs(workspace:GetChildren()) do
  if inst:IsA("Model") and inst~=lp.Character and not Players:GetPlayerFromCharacter(inst) then
   local pos=posDe(inst); if pos then local d=(pos-rp).Magnitude
    if d<=60 and not vistos[inst] then vistos[inst]=true; n=n+1; describir(inst,d) end end
  end
 end
 log("Workspace modelos: "..n.." dentro de 60 studs")
 log("=== FIN ALREDEDOR ===")
end
local seleccionando=false
local function registrarSeleccion(inst)
 log("=== SELECCIONADO: "..inst.Name.." ["..inst.ClassName.."] ===")
 local rp=rootPos(); local pos=posDe(inst)
 describir(inst,(rp and pos) and (pos-rp).Magnitude or nil)
 log("-- Ancestros --")
 local a=inst.Parent
 while a and a~=game do describir(a,nil); a=a.Parent end
 log("-- Hijos directos --")
 for _,h in ipairs(inst:GetChildren()) do describir(h,nil) end
 log("-- Descendientes (max 80) --")
 local desc=inst:GetDescendants(); log("Total descendientes: "..#desc)
 for i=1,math.min(#desc,80) do describir(desc[i],nil) end
 log("=== FIN SELECCION ===")
end
local function boton(texto,col,fila,color,fn)
 local b=Instance.new("TextButton"); b.Size=UDim2.new(0.5,-12,0,36)
 b.Position=UDim2.new(col,8,1,-86+fila*42); b.BackgroundColor3=color; b.TextColor3=Color3.new(1,1,1)
 b.Font=Enum.Font.GothamBold; b.TextSize=13; b.Text=texto; b.Parent=frame
 b.MouseButton1Click:Connect(fn); return b
end
boton("🏠 REGISTRAR ALREDEDOR",0,0,Color3.fromRGB(200,120,40),registrarAlrededor)
local btnSel=boton("🎯 SELECCIONAR (click casa)",0.5,0,Color3.fromRGB(60,100,200),function()
 seleccionando=not seleccionando
 btnSel.Text=seleccionando and "🎯 CLICKEA LA CASA..." or "🎯 SELECCIONAR (click casa)"
 if seleccionando then log("🎯 Modo seleccion: clickea la casa/tienda") end
end)
UIS.InputBegan:Connect(function(input,gp)
 if not seleccionando or gp then return end
 if input.UserInputType~=Enum.UserInputType.MouseButton1 then return end
 seleccionando=false; btnSel.Text="🎯 SELECCIONAR (click casa)"
 local target=mouse.Target
 if not target then log("❌ Click sin objetivo") return end
 -- subir al modelo/estructura padre mas alto bajo Tiles/Structures/Workspace
 local inst=target
 while inst.Parent and inst.Parent~=workspace and not inst.Parent:IsA("Folder") do inst=inst.Parent end
 registrarSeleccion(inst)
end)
local btnCopiar=boton("📋 COPIAR DATOS",0,1,Color3.fromRGB(40,140,70),function() end)
btnCopiar.MouseButton1Click:Connect(function()
 local texto="=== REGISTRO CASA "..hora().." ===\nJugador: "..lp.Name.."\n"..table.concat(lineas,"\n").."\n=== FIN ==="
 caja.Text=texto
 local copio,como,err=false,nil,nil
 for _,nombre in ipairs({"setclipboard","toclipboard","writeclipboard"}) do
  local fn=(getgenv and getgenv()[nombre]) or _G[nombre]
  if type(fn)=="function" then local ok,e=pcall(fn,texto)
   if ok then copio,como=true,nombre break else err=tostring(e) end end
 end
 if copio then btnCopiar.Text="✅ COPIADO ("..#lineas.." líneas)"; log("📋 COPIADO con "..como)
 else btnCopiar.Text="❌ NO COPIÓ - copia manual"; log("❌ No copió"..(err and ": "..err or "").." - Ctrl+A/Ctrl+C en la caja") end
 task.delay(3,function() btnCopiar.Text="📋 COPIAR DATOS" end)
end)
boton("🧹 LIMPIAR",0.5,1,Color3.fromRGB(120,60,60),function() lineas={}; caja.Text="" end)
-- bolita circular HUD + minimizar
local bolita=Instance.new("TextButton"); bolita.Name="BolitaHUD"; bolita.Size=UDim2.new(0,56,0,56)
bolita.Position=UDim2.new(0,20,0,530); bolita.BackgroundColor3=Color3.fromRGB(200,120,40)
bolita.TextColor3=Color3.new(1,1,1); bolita.Font=Enum.Font.GothamBold; bolita.TextSize=22; bolita.Text="🏠"
bolita.Active=true; bolita.Draggable=true; bolita.Parent=gui
Instance.new("UICorner",bolita).CornerRadius=UDim.new(1,0)
bolita.MouseButton1Click:Connect(function() frame.Visible=not frame.Visible end)
local btnMin=Instance.new("TextButton"); btnMin.Size=UDim2.new(0,36,0,30); btnMin.Position=UDim2.new(1,-40,0,0)
btnMin.BackgroundColor3=Color3.fromRGB(90,90,110); btnMin.TextColor3=Color3.new(1,1,1)
btnMin.Font=Enum.Font.GothamBold; btnMin.TextSize=16; btnMin.Text="—"; btnMin.Parent=frame
btnMin.MouseButton1Click:Connect(function() frame.Visible=false end)
log("🏠 Registrador de casa V1 listo. REGISTRAR ALREDEDOR o SELECCIONAR y clickear la casa.")
