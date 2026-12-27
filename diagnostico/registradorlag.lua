local Players=game:GetService("Players"); local Stats=game:GetService("Stats"); local RunService=game:GetService("RunService")
local lp=Players.LocalPlayer; local lineas={}
local gui=Instance.new("ScreenGui"); gui.Name="RegistradorLag"; gui.ResetOnSpawn=false; gui.Parent=lp.PlayerGui
local caja=Instance.new("TextBox"); caja.Size=UDim2.new(0,460,0,300); caja.Position=UDim2.new(0,10,0,60); caja.TextWrapped=true; caja.TextXAlignment=Enum.TextXAlignment.Left; caja.TextYAlignment=Enum.TextYAlignment.Top; caja.Font=Enum.Font.Code; caja.TextSize=12; caja.TextColor3=Color3.fromRGB(200,255,200); caja.BackgroundColor3=Color3.fromRGB(15,15,20); caja.Parent=gui
local function log(m) table.insert(lineas,os.date("%H:%M:%S").." "..m); caja.Text=table.concat(lineas,"\n") end
local function btn(t,x,f) local b=Instance.new("TextButton"); b.Size=UDim2.new(0,150,0,36); b.Position=UDim2.new(0,x,0,365); b.Text=t; b.Font=Enum.Font.GothamBold; b.TextColor3=Color3.new(1,1,1); b.BackgroundColor3=Color3.fromRGB(60,60,90); b.Parent=gui; b.MouseButton1Click:Connect(f) end
local function analizar()
  log("=== ANALISIS LAG ===")
  local frames=0; local t0=tick(); local conn=RunService.RenderStepped:Connect(function() frames=frames+1 end); task.wait(3); conn:Disconnect()
  log(string.format("FPS aprox: %.0f | Ping: %s ms | Memoria: %.0f MB",frames/(tick()-t0),tostring(math.floor(lp:GetNetworkPing()*1000)),Stats:GetTotalMemoryUsageMb()))
  local clases,nombres={},{}
  local total,sinAncla,particulas,sonidos,luces,restricciones=0,0,0,0,0,0
  for _,d in ipairs(workspace:GetDescendants()) do
    total=total+1; clases[d.ClassName]=(clases[d.ClassName] or 0)+1
    if d:IsA("BasePart") and not d.Anchored then sinAncla=sinAncla+1 end
    if d:IsA("ParticleEmitter") then particulas=particulas+1 end
    if d:IsA("Sound") then sonidos=sonidos+1 end
    if d:IsA("Light") then luces=luces+1 end
    if d:IsA("Constraint") then restricciones=restricciones+1 end
  end
  log("Descendientes workspace: "..total.." | sin ancla: "..sinAncla.." | particulas: "..particulas.." | sonidos: "..sonidos.." | luces: "..luces.." | constraints: "..restricciones)
  local lista={}; for k,v in pairs(clases) do table.insert(lista,{k,v}) end; table.sort(lista,function(a,b) return a[2]>b[2] end)
  for i=1,math.min(15,#lista) do log("Clase "..lista[i][1]..": "..lista[i][2]) end
  for _,h in ipairs(workspace:GetChildren()) do log("Workspace/"..h.Name.." ("..h.ClassName..") hijos: "..#h:GetChildren().." descendientes: "..#h:GetDescendants()) end
  local chars=workspace:FindFirstChild("Characters")
  if chars then local zombies=0; for _,m in ipairs(chars:GetChildren()) do if not Players:GetPlayerFromCharacter(m) then zombies=zombies+1; nombres[m.Name]=(nombres[m.Name] or 0)+1 end end; log("Zombies en Characters: "..zombies); for k,v in pairs(nombres) do log("Zombie "..k..": "..v) end end
  local tiles=workspace.Map and workspace.Map:FindFirstChild("Tiles"); if tiles then log("Tiles del mapa: "..#tiles:GetChildren()) end
  log("=== FIN, copia y pasame esto ===")
end
btn("ANALIZAR LAG",10,function() task.spawn(analizar) end)
btn("COPIAR DATOS",170,function() if setclipboard then setclipboard(table.concat(lineas,"\n")) end end)
log("Registrador de lag listo. Usalo cuando sientas lag y tambien sin lag para comparar.")
