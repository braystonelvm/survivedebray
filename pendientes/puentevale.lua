-- PUENTE VALE (prueba) - Vale controla opciones desde GitHub
-- Revisa pendientes/comandosvale.json cada 3s y aplica: mensaje, color, velocidad, accion
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local player = Players.LocalPlayer
local URL = "https://api.github.com/repos/braystonelvm/survivedebray/contents/pendientes/comandosvale.json?ref=main"
local function fetch()
  local req = (syn and syn.request) or http_request or request
  if req then
    local r = req({Url=URL.."&t="..os.time(), Method="GET", Headers={["Accept"]="application/vnd.github.raw+json"}})
    return r.Body
  end
  return game:HttpGet("https://raw.githubusercontent.com/braystonelvm/survivedebray/main/pendientes/comandosvale.json?t="..os.time())
end
if player:FindFirstChild("PuenteValeGui") then player.PuenteValeGui:Destroy() end
local gui = Instance.new("ScreenGui"); gui.Name="PuenteValeGui"; gui.ResetOnSpawn=false; gui.Parent=player:WaitForChild("PlayerGui")
local frame = Instance.new("Frame"); frame.Size=UDim2.new(0,320,0,150); frame.Position=UDim2.new(0,20,0,80); frame.BackgroundColor3=Color3.fromRGB(25,25,35); frame.Parent=gui
local title = Instance.new("TextLabel"); title.Size=UDim2.new(1,0,0,30); title.BackgroundTransparency=1; title.TextColor3=Color3.new(1,1,1); title.Font=Enum.Font.GothamBold; title.TextSize=16; title.Text="PUENTE VALE V7"; title.Parent=frame
local msg = Instance.new("TextLabel"); msg.Size=UDim2.new(1,-10,0,60); msg.Position=UDim2.new(0,5,0,35); msg.BackgroundTransparency=1; msg.TextColor3=Color3.fromRGB(120,255,150); msg.Font=Enum.Font.Gotham; msg.TextSize=15; msg.TextWrapped=true; msg.Text="Conectando..."; msg.Parent=frame
local info = Instance.new("TextLabel"); info.Size=UDim2.new(1,-10,0,40); info.Position=UDim2.new(0,5,0,100); info.BackgroundTransparency=1; info.TextColor3=Color3.new(1,1,1); info.Font=Enum.Font.Gotham; info.TextSize=13; info.Text=""; info.Parent=frame
local lastId = 0
local colors = {verde=Color3.fromRGB(120,255,150), rojo=Color3.fromRGB(255,110,110), azul=Color3.fromRGB(120,180,255), amarillo=Color3.fromRGB(255,230,120), rosa=Color3.fromRGB(255,150,200)}
while gui.Parent do
  local ok, data = pcall(function() return HttpService:JSONDecode(fetch()) end)
  if ok and type(data)=="table" then
    msg.Text = tostring(data.mensaje or "")
    if colors[data.color] then msg.TextColor3 = colors[data.color] end
    local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
    if hum and tonumber(data.velocidad) then hum.WalkSpeed = math.clamp(tonumber(data.velocidad),0,100) end
    info.Text = "id="..tostring(data.id).." velocidad="..tostring(data.velocidad).." accion="..tostring(data.accion)
    if data.id ~= lastId then
      if data.accion == "saltar" and hum then hum.Jump = true end
      if data.accion == "avanzar20" then
        local char = player.Character
        local root = char and char:FindFirstChild("HumanoidRootPart")
        if char and root then
          local destino = root.CFrame + root.CFrame.LookVector * 20
          char:PivotTo(destino)
          info.Text = info.Text.." pos="..tostring(root.Position)
        else
          info.Text = info.Text.." sin personaje"
        end
      end
      lastId = data.id
    end
  else
    info.Text = "Error: "..tostring(data)
  end
  task.wait(3)
end
