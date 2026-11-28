-- [[ ⚽ RYZEN HUB — UNIVERSAL ENGINE ⚽ ]]
-- Supported: Universal movement & utility fallback

local cloneref = cloneref or function(v) return v end
local Players = cloneref(game:GetService("Players"))
local StarterGui = cloneref(game:GetService("StarterGui"))
local LocalPlayer = Players.LocalPlayer

pcall(function()
    StarterGui:SetCore("SendNotification", {
        Title = "Ryzen Hub",
        Text = "Game not specifically supported. Universal active!",
        Duration = 3.5,
    })
end)

print("[Ryzen Hub] Universal loaded successfully!")
