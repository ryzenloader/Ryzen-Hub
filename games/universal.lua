--!nocheck
--!nolint
-- [[ ⚽ RYZEN HUB — UNIVERSAL ENGINE ⚽ ]]

local cloneref = cloneref or function(v) return v end
local Players = cloneref(game:GetService("Players"))
local StarterGui = cloneref(game:GetService("StarterGui"))
local LocalPlayer = Players.LocalPlayer

pcall(function()
    StarterGui:SetCore("SendNotification", {
        Title = "Ryzen Hub",
        Text = "Universal script active! (Game not specifically listed)",
        Duration = 4,
    })
end)

print("RYZEN UNIVERSAL LOADED")
