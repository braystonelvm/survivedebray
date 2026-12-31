local lp = game:GetService("Players").LocalPlayer
local truck = workspace:FindFirstChild("Structures") and workspace.Structures:FindFirstChild("Truck")
local out = {}
local function log(s) table.insert(out, s) end

if truck then
    log("=== ATRIBUTOS EN DESCENDIENTES DE TRUCK ===")
    for _, d in ipairs(truck:GetDescendants()) do
        for k, v in pairs(d:GetAttributes()) do
            local kl = k:lower()
            if kl:find("hp") or kl:find("health") or kl:find("durab") or kl:find("vida") or kl:find("dmg") or kl:find("damage") then
                log(d:GetFullName() .. " | " .. k .. " = " .. tostring(v))
            end
        end
        if (d:IsA("NumberValue") or d:IsA("IntValue")) then
            local nl = d.Name:lower()
            if nl:find("hp") or nl:find("health") or nl:find("durab") or nl:find("vida") then
                log(d:GetFullName() .. " (" .. d.ClassName .. ") = " .. tostring(d.Value))
            end
        end
    end
else
    log("No se encontró Workspace.Structures.Truck")
end

local pg = lp:FindFirstChild("PlayerGui")
if pg then
    log("=== TEXTOS EN PLAYERGUI CON HP/HEALTH/TRUCK/CAR ===")
    for _, g in ipairs(pg:GetDescendants()) do
        if g:IsA("TextLabel") and g.Visible and g.Text ~= "" then
            local n = g:GetFullName():lower()
            if n:find("truck") or n:find("car") or n:find("vehic") or n:find("health") or n:find("hp") then
                log(g:GetFullName() .. " => '" .. g.Text .. "'")
            end
        end
    end
end

local txt = table.concat(out, "\n")
if setclipboard then setclipboard(txt) elseif toclipboard then toclipboard(txt) end
print(txt)