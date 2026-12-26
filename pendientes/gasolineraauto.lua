-- GASOLINERA AUTO V22 SIN RUBBER (lincoln) - va a la gasolinera cercana, saca gasolina y registra todo
local Players=game:GetService("Players"); local player=Players.LocalPlayer
getgenv().GasAutoVersion=(getgenv().GasAutoVersion or 0)+1; local MI_VERSION=getgenv().GasAutoVersion
if player.PlayerGui:FindFirstChild("GasAutoGui") then player.PlayerGui.GasAutoGui:Destroy() end
local gui=Instance.new("ScreenGui"); gui.Name="GasAutoGui"; gui.ResetOnSpawn=false; gui.Parent=player.PlayerGui
local frame=Instance.new("Frame"); frame.Size=UDim2.new(0,430,0,380); frame.Position=UDim2.new(0,10,0,70); frame.BackgroundColor3=Color3.fromRGB(25,25,35); frame.Parent=gui
local title=Instance.new("TextLabel"); title.Size=UDim2.new(1,0,0,28); title.Text="GASOLINERA AUTO V22 SIN RUBBER"; title.TextColor3=Color3.new(1,1,1); title.BackgroundTransparency=1; title.Font=Enum.Font.GothamBold; title.Parent=frame
local box=Instance.new("TextBox"); box.Size=UDim2.new(1,-20,0,270); box.Position=UDim2.new(0,10,0,32); box.TextWrapped=true; box.TextXAlignment=Enum.TextXAlignment.Left; box.TextYAlignment=Enum.TextYAlignment.Top; box.Font=Enum.Font.Code; box.TextSize=12; box.TextColor3=Color3.fromRGB(200,255,200); box.BackgroundColor3=Color3.fromRGB(15,15,20); box.Parent=frame
local lineas={}
local function log(m) table.insert(lineas,os.date("%H:%M:%S").." "..m); if #lineas>250 then table.remove(lineas,1) end; box.Text=table.concat(lineas,"\n") end
local function root() local c=player.Character; return c and c:FindFirstChild("HumanoidRootPart") end
local function inventario(tag)
  local items={}
  for _,c in ipairs({player:FindFirstChild("Backpack"),player.Character}) do
    if c then for _,i in ipairs(c:GetChildren()) do if i:IsA("Tool") then table.insert(items,i.Name) end end end
  end
  log(tag.." herramientas: "..(#items>0 and table.concat(items,", ") or "ninguna"))
end
local function gasolineras()
  local lista={}; local tiles=workspace.Map and workspace.Map:FindFirstChild("Tiles")
  if not tiles then return lista end
  for _,tile in ipairs(tiles:GetChildren()) do
    if tile:GetAttribute("TileType")=="Gas Station" or tile.Name=="Gas Station" then
      for _,d in ipairs(tile:GetDescendants()) do
        if d:IsA("ProximityPrompt") and d.ObjectText=="Gas Pump" then
          local parte=d.Parent:IsA("BasePart") and d.Parent or d.Parent:FindFirstChildWhichIsA("BasePart",true)
          table.insert(lista,{tile=tile,prompt=d,parte=parte,pos=parte and parte.Position or tile:GetPivot().Position})
        end
      end
    end
  end
  local r=root(); if r then table.sort(lista,function(a,b) return (a.pos-r.Position).Magnitude<(b.pos-r.Position).Magnitude end) end
  return lista
end
local function volarA(destino)
  local r=root(); if not r then return false end
  local hum=player.Character:FindFirstChildOfClass("Humanoid"); hum.WalkSpeed=22
  local Pathfinding=game:GetService("PathfindingService")
  for intento=1,8 do
    if getgenv().GasAutoVersion~=MI_VERSION then log("Version antigua detenida"); return false end
    local path=Pathfinding:CreatePath({AgentRadius=2,AgentHeight=5,AgentCanJump=true,WaypointSpacing=4})
    local ok,err=pcall(function() path:ComputeAsync(r.Position,destino) end)
    if ok and path.Status==Enum.PathStatus.Success then
      local puntos=path:GetWaypoints(); log("Ruta intento "..intento..": "..#puntos.." puntos, primer punto "..tostring(puntos[1] and puntos[1].Position))
      local atascado=false
      for i,wp in ipairs(puntos) do
        if wp.Action==Enum.PathWaypointAction.Jump or wp.Position.Y-r.Position.Y>3 then hum.Jump=true end
        if wp.Position.Y-r.Position.Y>3.5 then log("Punto alto, trepo al andamio"); local meta=wp.Position+Vector3.new(0,3,0)
          for paso=1,20 do r.CFrame=CFrame.new(r.Position:Lerp(meta,paso/20)); task.wait(0.05) end
          log("Ya estoy arriba en "..tostring(r.Position)) end
        log("Punto "..i.."/"..#puntos.." en "..tostring(wp.Position).." yo en "..tostring(r.Position)); hum:MoveTo(wp.Position)
        local t=os.clock(); local ultimaDist=999; local ultimoAvance=os.clock()
        while ((Vector3.new(r.Position.X,0,r.Position.Z)-Vector3.new(wp.Position.X,0,wp.Position.Z)).Magnitude>3 or wp.Position.Y-r.Position.Y>4) and os.clock()-t<8 do
          local distAhora=(Vector3.new(r.Position.X,0,r.Position.Z)-Vector3.new(wp.Position.X,0,wp.Position.Z)).Magnitude
          if distAhora< (ultimaDist or 999)-1 then ultimaDist=distAhora; ultimoAvance=os.clock() end
          if os.clock()-ultimoAvance>1.2 then
            log("Trabado: doble salto y costados")
            local dirW=(wp.Position-r.Position); dirW=Vector3.new(dirW.X,0,dirW.Z).Unit
            local ladoW=Vector3.new(-dirW.Z,0,dirW.X)
            hum.Jump=true; task.wait(0.35); hum.Jump=true; hum:MoveTo(r.Position+ladoW*10); task.wait(0.8)
            hum.Jump=true; task.wait(0.35); hum.Jump=true; hum:MoveTo(r.Position-ladoW*10); task.wait(0.8)
            nivelEscape=nivelEscape+2
            local dir=(destino-r.Position); dir=Vector3.new(dir.X,0,dir.Z).Unit
            local lado=Vector3.new(-dir.Z,0,dir.X)
            if nivelEscape==1 then
              log("Escape 1: salto y camino de lado")
              hum.Jump=true; hum:MoveTo(r.Position+lado*8); task.wait(1)
            elseif nivelEscape==2 then
              log("Escape 2: trepo la montanita saltando hacia adelante")
              for i=1,6 do hum.Jump=true; hum:MoveTo(r.Position+dir*8); task.wait(0.45) end
            elseif nivelEscape==3 then
              log("Escape 3: empujon hacia arriba y adelante")
              r.AssemblyLinearVelocity=dir*25+Vector3.new(0,45,0); task.wait(1)
            elseif nivelEscape==4 then
              log("Escape 4: subo por arriba de la casa y avanzo")
              for paso=1,25 do r.CFrame=CFrame.new(r.Position+Vector3.new(0,0.9,0)+dir*0.5); task.wait(0.05) end
              for paso=1,25 do r.CFrame=CFrame.new(r.Position+dir*1.4); task.wait(0.05) end
            else
              log("Escape 5 ULTIMO: noclip atravesando hasta salir")
              local partes={}
              for _,d in ipairs(player.Character:GetDescendants()) do if d:IsA("BasePart") then partes[d]=d.CanCollide; d.CanCollide=false end end
              for paso=1,40 do r.CFrame=CFrame.new(r.Position+dir*1.5+Vector3.new(0,0.2,0)); task.wait(0.05) end
              for d,v in pairs(partes) do if d.Parent then d.CanCollide=v end end
              nivelEscape=0
            end
            log("Escape nivel "..nivelEscape.." hecho, ahora en "..tostring(r.Position))
            atascado=true; break
          end
          -- evitar zombies: solo circulo alrededor
          local partes=workspace:GetPartBoundsInRadius(r.Position,30)
          local vistos={}
          for _,parte in ipairs(partes) do
            local m=parte:FindFirstAncestorOfClass("Model")
            if m and m~=player.Character and not vistos[m] and m:FindFirstChildOfClass("Humanoid") then
              vistos[m]=true
              local hr=m:FindFirstChild("HumanoidRootPart") or parte
              if (hr.Position-r.Position).Magnitude<20 then
                log("Zombie en mi circulo ("..m.Name.."), me aparto")
                local lejos=(r.Position-hr.Position); lejos=Vector3.new(lejos.X,0,lejos.Z).Unit
                hum.Jump=true; hum:MoveTo(r.Position+lejos*14); task.wait(0.9); hum:MoveTo(wp.Position)
                break
              end
            end
          end
          task.wait(0.15)
        end
        if atascado then break end
      end
      if not atascado then break end
      log("Recalculando ruta desde la nueva posicion")
    else
      log("Sin ruta calculada ("..tostring(err or path.Status).."), caminando directo")
      hum:MoveTo(Vector3.new(destino.X,r.Position.Y,destino.Z)); task.wait(3); break
    end
  end
  hum:MoveTo(r.Position)
  log("Llegue, dist="..math.floor((r.Position-destino).Magnitude))
  return true
end
local corriendo=false; local nivelEscape=0
local function irYSacar()
  if corriendo then return end; corriendo=true
  task.spawn(function()
    inventario("Antes")
    nivelEscape=0; local lista=gasolineras(); log("Gasolineras: "..#lista)
    if #lista==0 then corriendo=false; return end
    local g=lista[1]; log("Cercana en "..tostring(g.pos).." parte="..(g.parte and g.parte:GetFullName() or "?"))
    volarA(g.pos+Vector3.new(0,0,6))
    task.wait(0.5)
    if (root().Position-g.pos).Magnitude>10 then
      log("Ultimo tramo volando hasta el Pump, dist="..math.floor((root().Position-g.pos).Magnitude))
      local rr=root(); for paso=1,20 do rr.CFrame=CFrame.new(rr.Position:Lerp(g.pos+Vector3.new(0,3,6),paso/20)); task.wait(0.05) end
    end
    local distFinal=(root().Position-g.pos).Magnitude
    if distFinal>12 then log("NO llegue (dist="..math.floor(distFinal).."), no activo el prompt. COPIAR DATOS"); corriendo=false; return end
    log("Prompt Enabled="..tostring(g.prompt.Enabled).." Hold="..g.prompt.HoldDuration)
    if fireproximityprompt then
      local holdOriginal=g.prompt.HoldDuration
      g.prompt.HoldDuration=0
      log("Instant prompt: Hold "..holdOriginal.." -> 0, activando al instante...")
      local ok,err=pcall(function() fireproximityprompt(g.prompt,0) end)
      log("fireproximityprompt ok="..tostring(ok).." "..tostring(err or ""))
      task.wait(0.5); g.prompt.HoldDuration=holdOriginal; log("Hold restaurado a "..holdOriginal)
    else log("ERROR: executor sin fireproximityprompt") end
    task.wait(2); inventario("Despues")
    -- buscar gasolina en el suelo cerca
    local r=root(); local hallados=0
    for _,d in ipairs(workspace:GetDescendants()) do
      if (d:IsA("Tool") or d:IsA("Model")) and d.Name:lower():find("gas") and not d:IsDescendantOf(workspace.Map.Tiles) then
        local p=d:IsA("Model") and d:GetPivot().Position or (d:FindFirstChildWhichIsA("BasePart",true) and d:FindFirstChildWhichIsA("BasePart",true).Position)
        if p and r and (p-r.Position).Magnitude<60 then hallados=hallados+1; log("Objeto gas cerca: "..d:GetFullName().." pos="..tostring(p)) end
      end
    end
    log("Objetos gas cerca: "..hallados..". COPIAR DATOS y pegaselo a Vale")
    corriendo=false
  end)
end
local function boton(txt,x,y,fn) local b=Instance.new("TextButton"); b.Size=UDim2.new(0,195,0,36); b.Position=UDim2.new(0,x,0,y); b.Text=txt; b.Font=Enum.Font.GothamBold; b.TextColor3=Color3.new(1,1,1); b.BackgroundColor3=Color3.fromRGB(60,60,90); b.Parent=frame; b.MouseButton1Click:Connect(fn) end
boton("IR Y SACAR GASOLINA",10,312,irYSacar)
boton("DETENER / REINICIAR",10,356,function() getgenv().GasAutoVersion=getgenv().GasAutoVersion+1; corriendo=false; local h=player.Character and player.Character:FindFirstChildOfClass("Humanoid"); if h then h:MoveTo(root().Position) end; log("Detenido. Dale IR para volver a la gasolina") end)
boton("COPIAR DATOS",225,312,function() if setclipboard then setclipboard(table.concat(lineas,"\n")); log("Copiado") end end)
log("Listo. Dale IR Y SACAR GASOLINA")
inventario("Inicio")
