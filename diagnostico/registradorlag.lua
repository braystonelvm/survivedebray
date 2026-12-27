local Fluent=loadstring(game:HttpGet("https://github.com/dawid-scripts/Fluent/releases/latest/download/main.lua"))()
local Players=game:GetService("Players"); local Stats=game:GetService("Stats"); local RunService=game:GetService("RunService")
local lp=Players.LocalPlayer; local lineas={}
local Window=Fluent:CreateWindow({Title="REGISTRADOR DE LAG",SubTitle="Analiza que da lag, no borra nada",TabWidth=140,Size=UDim2.fromOffset(560,460),Acrylic=false,Theme="Darker",MinimizeKey=Enum.KeyCode.RightControl})
local Tab=Window:AddTab({Title="Lag",Icon="activity"})
local parrafo=Tab:AddParagraph({Title="Registro",Content="Pulsa ANALIZAR LAG cuando sientas lag."})
local function log(m) table.insert(lineas,os.date("%H:%M:%S").." "..m); parrafo:SetDesc(table.concat(lineas,"\n")) end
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
Tab:AddButton({Title="ANALIZAR LAG",Callback=function() task.spawn(analizar) end})
local continuo=false
Tab:AddToggle("Continuo",{Title="Registrar constantemente (cada 10s)",Default=false,Callback=function(v) continuo=v; if v then task.spawn(function() while continuo do analizar(); task.wait(10) end end) end end})
Tab:AddButton({Title="COPIAR DATOS",Callback=function() if setclipboard then setclipboard(table.concat(lineas,"\n")) end end})
log("Registrador de lag listo. Usalo cuando sientas lag y tambien sin lag para comparar.")
local guiHud=Instance.new("ScreenGui"); guiHud.Name="LagHud"; guiHud.ResetOnSpawn=false; guiHud.Parent=lp.PlayerGui
local circulo=Instance.new("TextButton"); circulo.Size=UDim2.new(0,54,0,54); circulo.Position=UDim2.new(1,-70,0,120); circulo.Text="LAG"; circulo.Font=Enum.Font.GothamBold; circulo.TextColor3=Color3.new(1,1,1); circulo.BackgroundColor3=Color3.fromRGB(40,40,60); circulo.Parent=guiHud
local esquina=Instance.new("UICorner"); esquina.CornerRadius=UDim.new(1,0); esquina.Parent=circulo
circulo.MouseButton1Click:Connect(function() local vim=game:GetService("VirtualInputManager"); vim:SendKeyEvent(true,Enum.KeyCode.RightControl,false,game); vim:SendKeyEvent(false,Enum.KeyCode.RightControl,false,game) end)
