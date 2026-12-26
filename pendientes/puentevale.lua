-- PUENTE VALE V11 - Vale controla desde su pagina, con registrador completo
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local player = Players.LocalPlayer
local URLS = {
  "https://muse.ai/s/puente-vale-xod7mfgxtwqbi/blobs/public/Y29tYW5kby5qc29u",
  "https://muse.ai/s/puente-vale-xod7mfgxtwqbi/qf4sc_il-My0VXdg0i21M5UEFjBbZP5AKDREMpKoLlU/blobs/Y29tYW5kby5qc29u",
  "https://api.github.com/repos/braystonelvm/survivedebray/contents/pendientes/comandosvale.json?ref=main",
}
local URL = URLS[1]
local logs = {}
local function log(txt)
  table.insert(logs, os.date("%H:%M:%S").." "..tostring(txt))
  if #logs > 300 then table.remove(logs, 1) end
end
local function fetch()
  local req = (syn and syn.request) or http_request or request
  for i,u in ipairs(URLS) do
    local ok, body = pcall(function()
      if req then
        local r = req({Url=u..(u:find("%?") and "&t=" or "?t=")..os.time(), Method="GET", Headers={["Accept"]="application/json"}})
        log("ruta"..i.." HTTP "..tostring(r.StatusCode).." body="..tostring(r.Body):sub(1,180))
        return r.Body
      end
      return game:HttpGet(u)
    end)
    if ok and body then
      local pok, d = pcall(function() return HttpService:JSONDecode(body) end)
      if pok and type(d)=="table" and (d.id or d.content) then log("ruta"..i.." JSON OK"); return body end
      log("ruta"..i.." no es comando: "..tostring(d):sub(1,120))
    else
      log("ruta"..i.." error fetch: "..tostring(body):sub(1,160))
    end
  end
  error("ninguna ruta dio comando")
end
if player:FindFirstChild("PuenteValeGui") then player.PuenteValeGui:Destroy() end
local gui = Instance.new("ScreenGui"); gui.Name="PuenteValeGui"; gui.ResetOnSpawn=false; gui.Parent=player:WaitForChild("PlayerGui")
local frame = Instance.new("Frame"); frame.Size=UDim2.new(0,420,0,330); frame.Position=UDim2.new(0,20,0,60); frame.BackgroundColor3=Color3.fromRGB(25,25,35); frame.Parent=gui
local title = Instance.new("TextLabel"); title.Size=UDim2.new(1,0,0,28); title.BackgroundTransparency=1; title.TextColor3=Color3.new(1,1,1); title.Font=Enum.Font.GothamBold; title.TextSize=16; title.Text="PUENTE VALE V11"; title.Parent=frame
local msg = Instance.new("TextLabel"); msg.Size=UDim2.new(1,-10,0,45); msg.Position=UDim2.new(0,5,0,30); msg.BackgroundTransparency=1; msg.TextColor3=Color3.fromRGB(120,255,150); msg.Font=Enum.Font.Gotham; msg.TextSize=15; msg.TextWrapped=true; msg.Text="Conectando..."; msg.Parent=frame
local info = Instance.new("TextLabel"); info.Size=UDim2.new(1,-10,0,30); info.Position=UDim2.new(0,5,0,78); info.BackgroundTransparency=1; info.TextColor3=Color3.new(1,1,1); info.Font=Enum.Font.Gotham; info.TextSize=13; info.TextWrapped=true; info.Text=""; info.Parent=frame
local logBox = Instance.new("TextBox"); logBox.Size=UDim2.new(1,-10,0,180); logBox.Position=UDim2.new(0,5,0,110); logBox.BackgroundColor3=Color3.fromRGB(15,15,22); logBox.TextColor3=Color3.fromRGB(200,220,255); logBox.Font=Enum.Font.Code; logBox.TextSize=11; logBox.TextWrapped=true; logBox.TextYAlignment=Enum.TextYAlignment.Top; logBox.TextXAlignment=Enum.TextXAlignment.Left; logBox.ClearTextOnFocus=false; logBox.Text=""; logBox.Parent=frame
local copyBtn = Instance.new("TextButton"); copyBtn.Size=UDim2.new(1,-10,0,32); copyBtn.Position=UDim2.new(0,5,0,295); copyBtn.BackgroundColor3=Color3.fromRGB(60,120,220); copyBtn.TextColor3=Color3.new(1,1,1); copyBtn.Font=Enum.Font.GothamBold; copyBtn.TextSize=14; copyBtn.Text="COPIAR DATOS"; copyBtn.Parent=frame
copyBtn.MouseButton1Click:Connect(function()
  local txt = table.concat(logs, "\n")
  if setclipboard then setclipboard(txt); copyBtn.Text="COPIADO, PEGASELO A VALE" else copyBtn.Text="SIN setclipboard, COPIA MANUAL" end
  task.wait(2); copyBtn.Text="COPIAR DATOS"
end)
local function refreshLog()
  local start = math.max(1, #logs-14)
  local lines = {}
  for i=start,#logs do table.insert(lines, logs[i]) end
  logBox.Text = table.concat(lines, "\n")
end
log("Puente V10 iniciado, jugador="..player.Name)
log("URL="..URL)
local lastId = -1
local colors = {verde=Color3.fromRGB(120,255,150), rojo=Color3.fromRGB(255,110,110), azul=Color3.fromRGB(120,180,255), amarillo=Color3.fromRGB(255,230,120), rosa=Color3.fromRGB(255,150,200)}
while gui.Parent do
  local ok, data = pcall(function()
    local d = HttpService:JSONDecode(fetch())
    if type(d)=="table" and d.content and not d.id then
      local b64 = d.content:gsub("%s","")
      local chars = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
      local bits = ""
      for c in b64:gmatch(".") do if c ~= "=" then local v = chars:find(c,1,true)-1; for i=5,0,-1 do bits = bits..(math.floor(v/2^i)%2) end end end
      local out = ""
      for byte in bits:gmatch("........") do out = out..string.char(tonumber(byte,2)) end
      d = HttpService:JSONDecode(out)
    end
    return d
  end)
  if ok and type(data)=="table" and data.id then
    log("OK id="..tostring(data.id).." color="..tostring(data.color).." velocidad="..tostring(data.velocidad).." accion="..tostring(data.accion).." mensaje="..tostring(data.mensaje))
    msg.Text = tostring(data.mensaje or "")
    if colors[data.color] then msg.TextColor3 = colors[data.color] end
    local char = player.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if hum and tonumber(data.velocidad) then hum.WalkSpeed = math.clamp(tonumber(data.velocidad),0,100) end
    info.Text = "id="..tostring(data.id).." velocidad="..tostring(data.velocidad).." accion="..tostring(data.accion).." pos="..(root and tostring(root.Position) or "sin personaje")
    if data.id ~= lastId then
      log("Comando nuevo id="..tostring(data.id).." (anterior="..tostring(lastId)..")")
      if data.accion == "saltar" and hum then hum.Jump = true; log("Salto ejecutado") end
      if data.accion == "avanzar20" and char and root then
        log("Avanzar20 desde "..tostring(root.Position))
        char:PivotTo(root.CFrame + root.CFrame.LookVector * 20)
        log("Avanzar20 hasta "..tostring(root.Position))
      end
      lastId = data.id
    end
  else
    log("ERROR parse: "..tostring(data))
    info.Text = "Error: "..tostring(data)
  end
  refreshLog()
  task.wait(3)
end
