--!nocheck
--!nolint
-- [[ ⚽ RYZEN HUB — UNIVERSAL GAME GATEWAY ⚽ ]]

if not game:IsLoaded() then game.Loaded:Wait() end

local cloneref = cloneref or function(v) return v end
local getgenv = getgenv or function() return _G end
local Players = cloneref(game:GetService("Players"))
local StarterGui = cloneref(game:GetService("StarterGui"))
local LocalPlayer = Players.LocalPlayer

-- Auto-re-execute on teleport / rejoin
local qot = queue_on_teleport or queueonteleport or (type(syn) == "table" and syn.queue_on_teleport)
if type(qot) == "function" and not getgenv().__RYZEN_QOT then
    getgenv().__RYZEN_QOT = true
    pcall(qot, [[loadstring(game:HttpGet("https://raw.githubusercontent.com/ryzenloader/Ryzen-Hub/main/loader.lua"))()]])
end

-- CONFIGURATION: Change this to your GitHub username and repo name!
local GITHUB_USER = "ryzenloader"
local GITHUB_REPO = "Ryzen-Hub"
local BRANCH = "main"

local BASE_URL = string.format("https://raw.githubusercontent.com/%s/%s/%s/games/", GITHUB_USER, GITHUB_REPO, BRANCH)

-- 🎮 GAME MANIFEST
-- One entry per game. `Places` is a list of PlaceIds and/or GameIds (both are
-- checked). To add a game: put games/<file>.lua in the repo, then add an entry.
local Games = {
    {
        Name = "Ragdoll Soccer",
        File = "ragdoll_soccer.lua",
        Places = {
            106931373443671,
            134415766792804,
            76989843787467,
            10770730129,
        },
    },
}

local SupportedGames = {}
for _, entry in ipairs(Games) do
    for _, id in ipairs(entry.Places) do
        SupportedGames[id] = entry
    end
end

-- 🔍 DETECT GAME
local placeId = game.PlaceId
local gameId = game.GameId
local targetGame = SupportedGames[placeId] or SupportedGames[gameId]

local scriptFile = "universal.lua"
local gameTitle = "Universal Emotes & Animations"

if targetGame then
    scriptFile = targetGame.File
    gameTitle = targetGame.Name
end

-- 🔔 NOTIFY PLAYER
pcall(function()
    StarterGui:SetCore("SendNotification", {
        Title = "Ryzen Hub",
        Text = string.format("Loading %s...", gameTitle),
        Duration = 3,
    })
end)

-- 🚀 FETCH & EXECUTE
task.spawn(function()
    local targetUrl = BASE_URL .. scriptFile
    
    local success, response = pcall(function()
        return game:HttpGet(targetUrl)
    end)

    if not success or not response or #response < 50 then
        -- If specific game script fails to fetch, fallback to universal
        warn(string.format("[Ryzen Hub] Failed to fetch %s. Falling back to universal...", scriptFile))
        targetUrl = BASE_URL .. "universal.lua"
        response = game:HttpGet(targetUrl)
    end

    local execute, err = loadstring(response)
    if execute then
        execute()
    else
        warn("[Ryzen Hub] Error executing script:", err)
    end
end)
