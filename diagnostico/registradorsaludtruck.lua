local lp = game:GetService("Players").LocalPlayer
local char = lp.Character
local hum = char and char:FindFirstChildOfClass("Humanoid")
local mySeat = hum and hum.SeatPart
local structs = workspace:FindFirstChild("Structures")

local out = {}
if structs then
    local i = 0
    for _, m in ipairs(structs:GetChildren()) do
        if m:IsA("Model") and m.Name == "Truck" then
            i = i + 1
            local seat = m:FindFirstChild("DriveSeat") or m:FindFirstChildWhichIsA("VehicleSeat", true)
            local mock = m:FindFirstChild("MockHumanoid", true)
            local hp = mock and mock:GetAttribute("Health") or "N/A"
            local maxHp = mock and mock:GetAttribute("MaxHealth") or "N/A"
            local isMine = (mySeat and seat == mySeat) and " [TU ASIENTO]" or ""
            local pos = seat and string.format("(%.1f, %.1f, %.1f)", seat.Position.X, seat.Position.Y, seat.Position.Z) or "sin pos"
            table.insert(out, string.format("Truck #%d%s | HP: %s / %s | Pos: %s", i, isMine, tostring(hp), tostring(maxHp), pos))
        end
    end
end

local txt = (#out > 0) and table.concat(out, "\n") or "No se encontraron Trucks."
if setclipboard then setclipboard(txt) elseif toclipboard then toclipboard(txt) end
print(txt)