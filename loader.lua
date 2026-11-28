--!nocheck
--!nolint
-- [[ ⚽ RYZEN HUB — UNIVERSAL DISPATCHER ⚽ ]]

if not game:IsLoaded() then game.Loaded:Wait() end

local cloneref = cloneref or function(v) return v end
local Players = cloneref(game:GetService("Players"))
local StarterGui = cloneref(game:GetService("StarterGui"))
local LocalPlayer = Players.LocalPlayer

-- Change this to your GitHub username / repo
local GITHUB_USER = "YOUR_GITHUB_USERNAME"
local GITHUB_REPO = "Ryzen-Hub"
local BRANCH = "main"

local BASE_URL = string.format("https://raw.githubusercontent.com/%s/%s/%s/games/", GITHUB_USER, GITHUB_REPO, BRANCH)

local SupportedGames = {
    -- Ragdoll Soccer
    [106931373443671] = { Name = "Ragdoll Soccer", File = "ragdoll_soccer.lua" },
    [134415766792804] = { Name = "Ragdoll Soccer", File = "ragdoll_soccer.lua" },
    [76989843787467]  = { Name = "Ragdoll Soccer", File = "ragdoll_soccer.lua" },
    [10770730129]     = { Name = "Ragdoll Soccer", File = "ragdoll_soccer.lua" },

    -- Blade Ball
    [13772394625]     = { Name = "Blade Ball", File = "blade_ball.lua" },
    [14732610803]     = { Name = "Blade Ball", File = "blade_ball.lua" },

    -- Arsenal
    [286090429]       = { Name = "Arsenal", File = "arsenal.lua" },

    -- Da Hood
    [2788229376]      = { Name = "Da Hood", File = "da_hood.lua" },
    [16033173781]     = { Name = "Da Hood", File = "da_hood.lua" },
}

local placeId = game.PlaceId
local gameId = game.GameId
local targetGame = SupportedGames[placeId] or SupportedGames[gameId]

local scriptFile = "universal.lua"
local gameTitle = "Universal"

if targetGame then
    scriptFile = targetGame.File
    gameTitle = targetGame.Name
end

pcall(function()
    StarterGui:SetCore("SendNotification", {
        Title = "Ryzen Hub",
        Text = string.format("Loading %s...", gameTitle),
        Duration = 3,
    })
end)

task.spawn(function()
    local targetUrl = BASE_URL .. scriptFile
    local ok, res = pcall(game.HttpGet, game, targetUrl)
    
    if not ok or not res or #res < 50 then
        targetUrl = BASE_URL .. "universal.lua"
        res = game:HttpGet(targetUrl)
    end
    
    local fn, err = loadstring(res)
    if fn then
        fn()
    else
        warn("[Ryzen Hub] Load error:", err)
    end
end)
