local Fluent=loadstring(game:HttpGet("https://github.com/dawid-scripts/Fluent/releases/latest/download/main.lua"))()
local Players=game:GetService("Players"); local Stats=game:GetService("Stats")
local lp=Players.LocalPlayer; local lineas={}
local Window=Fluent:CreateWindow({Title="LIMPIA MEMORIA",SubTitle="Como recien entrado, sin salir de la partida",TabWidth=140,Size=UDim2.fromOffset(560,460),Acrylic=false,Theme="Darker",MinimizeKey=Enum.KeyCode.RightControl})
local Tab=Window:AddTab({Title="Memoria",Icon="trash"})
local parrafo=Tab:AddParagraph({Title="Registro",Content="Memoria ahora: "..math.floor(Stats:GetTotalMemoryUsageMb()).." MB"})
local function log(m) table.insert(lineas,os.date("%H:%M:%S").." "..m); parrafo:SetDesc(table.concat(lineas,"\n")) end
local function pos() local c=lp.Character; local r=c and c:FindFirstChild("HumanoidRootPart"); return r and r.Position or Vector3.zero end
local function limpiar(nivel)
  local antes=Stats:GetTotalMemoryUsageMb(); local borrados=0; local miPos=pos()
  for _,d in ipairs(workspace:GetDescendants()) do
    local borrar=false
    if d:IsA("ParticleEmitter") or d:IsA("Trail") or d:IsA("Beam") or d:IsA("Smoke") or d:IsA("Fire") or d:IsA("Sparkles") then borrar=true end
    if nivel>=2 and (d:IsA("Sound") or d:IsA("Decal") or d:IsA("Texture")) then borrar=true end
    if nivel>=3 and d:IsA("BasePart") and not d:IsDescendantOf(lp.Character or workspace) then
      local dist=(d.Position-miPos).Magnitude
      local enBase=Vector3.new(d.Position.X,0,d.Position.Z).Magnitude<200
      if dist>900 and not enBase and not d:FindFirstChildWhichIsA("ProximityPrompt",true) then borrar=true end
    end
    if borrar then pcall(function() d:Destroy() end); borrados=borrados+1 end
  end
  pcall(function() collectgarbage("collect") end)
  task.wait(1)
  log("Nivel "..nivel..": borrados "..borrados.." | memoria "..math.floor(antes).." -> "..math.floor(Stats:GetTotalMemoryUsageMb()).." MB")
end
Tab:AddButton({Title="LIMPIEZA SUAVE (efectos)",Callback=function() task.spawn(limpiar,1) end})
Tab:AddButton({Title="LIMPIEZA MEDIA (+ sonidos y texturas)",Callback=function() task.spawn(limpiar,2) end})
Tab:AddButton({Title="LIMPIEZA FUERTE (+ mapa lejano, no tu base)",Callback=function() task.spawn(limpiar,3) end})
local auto=false
Tab:AddToggle("Auto",{Title="Limpieza media automatica cada 5 min",Default=false,Callback=function(v) auto=v; if v then task.spawn(function() while auto do task.wait(300); if auto then limpiar(2) end end end) end end})
Tab:AddButton({Title="COPIAR DATOS",Callback=function() if setclipboard then setclipboard(table.concat(lineas,"\n")) end end})
local guiHud=Instance.new("ScreenGui"); guiHud.Name="MemoriaHud"; guiHud.ResetOnSpawn=false; guiHud.Parent=lp.PlayerGui
local circulo=Instance.new("TextButton"); circulo.Size=UDim2.new(0,54,0,54); circulo.Position=UDim2.new(1,-70,0,190); circulo.Text="RAM"; circulo.Font=Enum.Font.GothamBold; circulo.TextColor3=Color3.new(1,1,1); circulo.BackgroundColor3=Color3.fromRGB(40,60,40); circulo.Parent=guiHud
local esquina=Instance.new("UICorner"); esquina.CornerRadius=UDim.new(1,0); esquina.Parent=circulo
circulo.MouseButton1Click:Connect(function() local vim=game:GetService("VirtualInputManager"); vim:SendKeyEvent(true,Enum.KeyCode.RightControl,false,game); vim:SendKeyEvent(false,Enum.KeyCode.RightControl,false,game) end)
log("Listo. Prueba primero la suave y mira cuanta memoria baja.")
