-- CREADOR DE RUTAS V1 (lincoln) - puntos editables con mouse, play recorre con el muneco
local Players=game:GetService("Players"); local UIS=game:GetService("UserInputService")
local player=Players.LocalPlayer; local mouse=player:GetMouse()
if player.PlayerGui:FindFirstChild("CreadorRutasGui") then player.PlayerGui.CreadorRutasGui:Destroy() end
local gui=Instance.new("ScreenGui"); gui.Name="CreadorRutasGui"; gui.ResetOnSpawn=false; gui.Parent=player.PlayerGui
local frame=Instance.new("Frame"); frame.Size=UDim2.new(0,300,0,330); frame.Position=UDim2.new(0,10,0,120); frame.BackgroundColor3=Color3.fromRGB(25,25,35); frame.Parent=gui
local title=Instance.new("TextLabel"); title.Size=UDim2.new(1,0,0,28); title.Text="CREADOR DE RUTAS V1"; title.TextColor3=Color3.new(1,1,1); title.BackgroundTransparency=1; title.Font=Enum.Font.GothamBold; title.Parent=frame
local info=Instance.new("TextLabel"); info.Size=UDim2.new(1,-10,0,44); info.Position=UDim2.new(0,5,0,28); info.TextWrapped=true; info.Text="Puntos: 0"; info.TextColor3=Color3.fromRGB(200,255,200); info.BackgroundTransparency=1; info.Font=Enum.Font.Gotham; info.TextSize=13; info.Parent=frame
local puntos={}; local editando=false; local jugando=false; local arrastrando=nil; local alturaArrastre=0
local folder=Instance.new("Folder"); folder.Name="RutaValePuntos"; folder.Parent=workspace
local function log(m) info.Text=m.." | Puntos: "..#puntos end
local function crearPunto(pos)
  local p=Instance.new("Part"); p.Shape=Enum.PartType.Ball; p.Size=Vector3.new(1.6,1.6,1.6); p.Anchored=true; p.CanCollide=false; p.Material=Enum.Material.Neon; p.Color=Color3.fromRGB(0,255,120); p.Position=pos; p.Parent=folder
  local bb=Instance.new("BillboardGui"); bb.Size=UDim2.new(0,60,0,30); bb.AlwaysOnTop=true; bb.Parent=p
  local t=Instance.new("TextLabel"); t.Size=UDim2.new(1,0,1,0); t.BackgroundTransparency=1; t.TextColor3=Color3.new(1,1,1); t.Font=Enum.Font.GothamBold; t.TextSize=18; t.Parent=bb
  table.insert(puntos,{parte=p,etiqueta=t})
  for i,v in ipairs(puntos) do v.etiqueta.Text=tostring(i) end
  log("Punto "..#puntos.." en "..tostring(pos))
end
local function boton(txt,y,fn)
  local b=Instance.new("TextButton"); b.Size=UDim2.new(1,-20,0,34); b.Position=UDim2.new(0,10,0,y); b.Text=txt; b.Font=Enum.Font.GothamBold; b.TextColor3=Color3.new(1,1,1); b.BackgroundColor3=Color3.fromRGB(60,60,90); b.Parent=frame
  b.MouseButton1Click:Connect(function() fn(b) end); return b
end
boton("AGREGAR PUNTO (donde apunta mouse)",76,function() if mouse.Hit then crearPunto(mouse.Hit.Position+Vector3.new(0,2,0)) end end)
local btnEditar=boton("EDITAR PUNTOS: OFF",114,function(b) editando=not editando; b.Text="EDITAR PUNTOS: "..(editando and "ON - arrastra con mouse, rueda sube/baja" or "OFF"); log(editando and "Edicion ON: arrastra un punto" or "Edicion OFF") end)
boton("BORRAR ULTIMO PUNTO",152,function() local v=table.remove(puntos); if v then v.parte:Destroy() end; for i,x in ipairs(puntos) do x.etiqueta.Text=tostring(i) end; log("Ultimo borrado") end)
boton("BORRAR TODOS",190,function() for _,v in ipairs(puntos) do v.parte:Destroy() end; puntos={}; log("Todos borrados") end)
local btnPlay=boton("PLAY: recorrer ruta",228,function(b)
  if jugando then jugando=false; b.Text="PLAY: recorrer ruta"; log("Detenido"); return end
  if #puntos==0 then log("Agrega puntos primero"); return end
  jugando=true; b.Text="STOP"
  task.spawn(function()
    local char=player.Character; local hum=char and char:FindFirstChildOfClass("Humanoid"); local root=char and char:FindFirstChild("HumanoidRootPart")
    if not hum or not root then jugando=false; return end
    for i,v in ipairs(puntos) do
      if not jugando then break end
      log("Yendo al punto "..i.."/"..#puntos)
      local destino=v.parte.Position
      local inicio=os.clock()
      while jugando and (root.Position-destino).Magnitude>3 and os.clock()-inicio<30 do
        hum:MoveTo(Vector3.new(destino.X,root.Position.Y,destino.Z))
        if destino.Y-root.Position.Y>4 then hum.Jump=true end
        task.wait(0.2)
      end
    end
    jugando=false; b.Text="PLAY: recorrer ruta"; log("Ruta terminada")
  end)
end)
local logBox=Instance.new("TextBox"); logBox.Size=UDim2.new(1,-20,0,34); logBox.Position=UDim2.new(0,10,0,266); logBox.Text=""; logBox.PlaceholderText="datos de la ruta"; logBox.Parent=frame
boton("COPIAR DATOS",304,function()
  local lineas={"Ruta con "..#puntos.." puntos"}
  for i,v in ipairs(puntos) do table.insert(lineas,i..": "..tostring(v.parte.Position)) end
  local txt=table.concat(lineas,"\n"); logBox.Text=txt
  if setclipboard then setclipboard(txt); log("Copiado, pegaselo a Vale") end
end)
UIS.InputBegan:Connect(function(input,gp)
  if gp or not editando then return end
  if input.UserInputType==Enum.UserInputType.MouseButton1 then
    local target=mouse.Target
    for _,v in ipairs(puntos) do if target==v.parte then arrastrando=v; alturaArrastre=v.parte.Position.Y; log("Arrastrando punto, rueda sube/baja"); break end end
  end
end)
UIS.InputEnded:Connect(function(input)
  if input.UserInputType==Enum.UserInputType.MouseButton1 and arrastrando then log("Punto soltado en "..tostring(arrastrando.parte.Position)); arrastrando=nil end
end)
UIS.InputChanged:Connect(function(input)
  if arrastrando and input.UserInputType==Enum.UserInputType.MouseMovement and mouse.Hit then
    local p=mouse.Hit.Position; arrastrando.parte.Position=Vector3.new(p.X,alturaArrastre,p.Z)
  elseif arrastrando and input.UserInputType==Enum.UserInputType.MouseWheel then
    alturaArrastre=alturaArrastre+(input.Position.Z>0 and 1 or -1); local p=arrastrando.parte.Position; arrastrando.parte.Position=Vector3.new(p.X,alturaArrastre,p.Z)
  end
end)
log("Listo: apunta y AGREGAR PUNTO")
