-- REGISTRADOR GASOLINERA V1 (lincoln) - detecta gasolineras y su punto de gasolina, con registro
local Players=game:GetService("Players"); local player=Players.LocalPlayer
if player.PlayerGui:FindFirstChild("RegGasGui") then player.PlayerGui.RegGasGui:Destroy() end
local gui=Instance.new("ScreenGui"); gui.Name="RegGasGui"; gui.ResetOnSpawn=false; gui.Parent=player.PlayerGui
local frame=Instance.new("Frame"); frame.Size=UDim2.new(0,420,0,360); frame.Position=UDim2.new(0,10,0,80); frame.BackgroundColor3=Color3.fromRGB(25,25,35); frame.Parent=gui
local title=Instance.new("TextLabel"); title.Size=UDim2.new(1,0,0,28); title.Text="REGISTRADOR GASOLINERA V1"; title.TextColor3=Color3.new(1,1,1); title.BackgroundTransparency=1; title.Font=Enum.Font.GothamBold; title.Parent=frame
local box=Instance.new("TextBox"); box.Size=UDim2.new(1,-20,0,250); box.Position=UDim2.new(0,10,0,32); box.TextWrapped=true; box.TextXAlignment=Enum.TextXAlignment.Left; box.TextYAlignment=Enum.TextYAlignment.Top; box.Font=Enum.Font.Code; box.TextSize=12; box.TextColor3=Color3.fromRGB(200,255,200); box.BackgroundColor3=Color3.fromRGB(15,15,20); box.Parent=frame
local lineas={}
local function log(m) table.insert(lineas,os.date("%H:%M:%S").." "..m); if #lineas>200 then table.remove(lineas,1) end; box.Text=table.concat(lineas,"\n") end
local function rootPos() local c=player.Character; local r=c and c:FindFirstChild("HumanoidRootPart"); return r and r.Position end
local function escanear()
  lineas={}; local rp=rootPos(); log("Escaneo, jugador en "..tostring(rp))
  local tiles=workspace:FindFirstChild("Map") and workspace.Map:FindFirstChild("Tiles")
  if not tiles then log("ERROR: no existe workspace.Map.Tiles"); return end
  local encontradas={}
  for _,tile in ipairs(tiles:GetChildren()) do
    local tipo=tile:GetAttribute("TileType")
    if tipo=="Gas Station" or tile.Name=="Gas Station" then table.insert(encontradas,tile) end
  end
  log("Gasolineras encontradas: "..#encontradas)
  table.sort(encontradas,function(a,b) local pa=a:IsA("Model") and a:GetPivot().Position or a.Position; local pb=b:IsA("Model") and b:GetPivot().Position or b.Position; return rp and (pa-rp).Magnitude<(pb-rp).Magnitude end)
  for i,tile in ipairs(encontradas) do
    local pos=tile:IsA("Model") and tile:GetPivot().Position or tile.Position
    log(i..") "..tile:GetFullName().." pos="..tostring(pos).." dist="..(rp and math.floor((pos-rp).Magnitude) or "?"))
    for _,d in ipairs(tile:GetDescendants()) do
      if d:IsA("ProximityPrompt") then
        local pp=d.Parent; local ppos=pp:IsA("BasePart") and pp.Position or pos
        log("   PROMPT en "..pp.Name.." ("..pp.ClassName..") pos="..tostring(ppos).." Action="..d.ActionText.." Object="..d.ObjectText.." Enabled="..tostring(d.Enabled).." Hold="..d.HoldDuration.." MaxDist="..d.MaxActivationDistance)
      end
    end
  end
  -- prompts cercanos sueltos por si el punto no esta dentro del tile
  if rp then
    local cerca=0
    for _,d in ipairs(workspace:GetDescendants()) do
      if d:IsA("ProximityPrompt") and d.Parent:IsA("BasePart") and (d.Parent.Position-rp).Magnitude<80 then
        cerca=cerca+1; log("Prompt cercano: "..d.Parent:GetFullName().." Action="..d.ActionText.." Enabled="..tostring(d.Enabled).." Hold="..d.HoldDuration)
      end
    end
    log("Prompts a menos de 80 studs: "..cerca)
  end
  log("Fin. COPIAR DATOS y pegaselo a Vale")
end
local function boton(txt,x,fn) local b=Instance.new("TextButton"); b.Size=UDim2.new(0,190,0,36); b.Position=UDim2.new(0,x,0,292); b.Text=txt; b.Font=Enum.Font.GothamBold; b.TextColor3=Color3.new(1,1,1); b.BackgroundColor3=Color3.fromRGB(60,60,90); b.Parent=frame; b.MouseButton1Click:Connect(fn) end
boton("RE-ESCANEAR",10,escanear)
boton("COPIAR DATOS",220,function() if setclipboard then setclipboard(table.concat(lineas,"\n")); log("Copiado") end end)
escanear()
