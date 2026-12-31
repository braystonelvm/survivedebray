local lp = game:GetService("Players").LocalPlayer
local root = lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
if not root then return end

local out = {}
for _, obj in ipairs(workspace:GetDescendants()) do
    if obj:IsA("Model") and (obj:FindFirstChild("MockHumanoid", true) or obj:FindFirstChildWhichIsA("VehicleSeat", true)) then
        local ok, cf = pcall(function() return obj:GetPivot() end)
        if ok and cf then
            local d = (cf.Position - root.Position).Magnitude
            if d <= 60 then
                local mock = obj:FindFirstChild("MockHumanoid", true)
                local hp = mock and tostring(mock:GetAttribute("Health")) or "N/A"
                local maxHp = mock and tostring(mock:GetAttribute("MaxHealth")) or "N/A"
                local dead = tostring(obj:GetAttribute("Dead"))
                table.insert(out, string.format("%s | Ruta: %s | Dist: %.1fst | Dead=%s | HP: %s/%s",
                    obj.Name, obj:GetFullName(), d, dead, hp, maxHp))
            end
        end
    end
end

local txt = (#out > 0) and table.concat(out, "\n") or "No se encontraron vehículos a <= 60 studs."
if setclipboard then setclipboard(txt) elseif toclipboard then toclipboard(txt) end
print(txt)