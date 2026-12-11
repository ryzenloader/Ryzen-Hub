--!nocheck
--!nolint
-- [[ ⚽ RYZEN HUB — UNIVERSAL GAME GATEWAY ⚽ ]]

if not game:IsLoaded() then game.Loaded:Wait() end

local cloneref = cloneref or function(v) return v end
local Players = cloneref(game:GetService("Players"))
local StarterGui = cloneref(game:GetService("StarterGui"))
local LocalPlayer = Players.LocalPlayer

local GITHUB_USER = "ryzenloader"
local GITHUB_REPO = "Ryzen-Hub"
local BRANCH = "main"

local BASE_URL = string.format("https://raw.githubusercontent.com/%s/%s/%s/games/", GITHUB_USER, GITHUB_REPO, BRANCH)

local SupportedGames = {
	[106931373443671] = { Name = "Ragdoll Soccer", File = "ragdoll_soccer.lua" },
	[134415766792804] = { Name = "Ragdoll Soccer", File = "ragdoll_soccer.lua" },
	[76989843787467]  = { Name = "Ragdoll Soccer", File = "ragdoll_soccer.lua" },
	[10770730129]     = { Name = "Ragdoll Soccer", File = "ragdoll_soccer.lua" },
	[78884249003161]  = { Name = "Voxel Wars", File = "voxel_wars.lua" },
	[10449761463]     = { Name = "The Strongest Battlegrounds", File = "the_strongest_battlegrounds.lua" },
}

local placeId = game.PlaceId
local gameId = game.GameId
local targetGame = SupportedGames[placeId] or SupportedGames[gameId]

local scriptFile = nil
local gameTitle = nil

if targetGame then
	scriptFile = targetGame.File
	gameTitle = targetGame.Name
elseif placeId == 123974602339071 then
	scriptFile = "universal.lua"
	gameTitle = "Universal"
end

if not scriptFile then
	pcall(function()
		StarterGui:SetCore("SendNotification", {
			Title = "Ryzen Hub",
			Text = "This game is not supported.",
			Duration = 3,
		})
	end)
	return
end

pcall(function()
	StarterGui:SetCore("SendNotification", {
		Title = "Ryzen Hub",
		Text = string.format("Loading %s...", gameTitle),
		Duration = 3,
	})
end)

task.defer(function()
	local targetUrl = BASE_URL .. scriptFile

	local success, response = pcall(function()
		return game:HttpGet(targetUrl)
	end)

	if not success or not response or #response < 50 then
		warn(string.format("[Ryzen Hub] Failed to fetch %s.", scriptFile))
		return
	end

	task.wait()

	local execute, err = loadstring(response)
	response = nil

	if execute then
		collectgarbage("setpause", 110)
		task.wait()
		task.defer(execute)
	else
		warn("[Ryzen Hub] Error executing script:", err)
	end
end)
