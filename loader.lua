--!nocheck
--!nolint
-- [[ ⚽ RYZEN HUB — PROTECTED LOADER ⚽ ]]

if not game:IsLoaded() then game.Loaded:Wait() end

local cloneref = cloneref or function(v) return v end
local Players = cloneref(game:GetService("Players"))
local StarterGui = cloneref(game:GetService("StarterGui"))
local CoreGui = cloneref(game:GetService("CoreGui"))
local UserInputService = cloneref(game:GetService("UserInputService"))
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

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "RyzenHub_Loading"
ScreenGui.ResetOnSpawn = false
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
ScreenGui.DisplayOrder = 999

local Frame = Instance.new("Frame")
Frame.Size = UDim2.new(1, 0, 1, 0)
Frame.BackgroundColor3 = Color3.fromRGB(15, 15, 15)
Frame.BackgroundTransparency = 0.1
Frame.BorderSizePixel = 0
Frame.Parent = ScreenGui

local UICorner = Instance.new("UICorner")
UICorner.CornerRadius = UDim.new(0, 0)
UICorner.Parent = Frame

local Title = Instance.new("TextLabel")
Title.Size = UDim2.new(1, 0, 0, 50)
Title.Position = UDim2.new(0, 0, 0.35, 0)
Title.BackgroundTransparency = 1
Title.Text = "RYZEN HUB"
Title.TextColor3 = Color3.fromRGB(255, 255, 255)
Title.Font = Enum.Font.GothamBold
Title.TextSize = 32
Title.Parent = Frame

local Subtitle = Instance.new("TextLabel")
Subtitle.Size = UDim2.new(1, 0, 0, 30)
Subtitle.Position = UDim2.new(0, 0, 0.45, 0)
Subtitle.BackgroundTransparency = 1
Subtitle.Text = "Loading " .. gameTitle .. "..."
Subtitle.TextColor3 = Color3.fromRGB(180, 180, 180)
Subtitle.Font = Enum.Font.Gotham
Subtitle.TextSize = 18
Subtitle.Parent = Frame

local LoadingBar = Instance.new("Frame")
LoadingBar.Size = UDim2.new(0.4, 0, 0, 4)
LoadingBar.Position = UDim2.new(0.3, 0, 0.55, 0)
LoadingBar.BackgroundColor3 = Color3.fromRGB(40, 40, 40)
LoadingBar.BorderSizePixel = 0
LoadingBar.Parent = Frame

local LoadingCorner = Instance.new("UICorner")
LoadingCorner.CornerRadius = UDim.new(0, 2)
LoadingCorner.Parent = LoadingBar

local LoadingFill = Instance.new("Frame")
LoadingFill.Size = UDim2.new(0, 0, 1, 0)
LoadingFill.BackgroundColor3 = Color3.fromRGB(100, 150, 255)
LoadingFill.BorderSizePixel = 0
LoadingFill.Parent = LoadingBar

local FillCorner = Instance.new("UICorner")
FillCorner.CornerRadius = UDim.new(0, 2)
FillCorner.Parent = LoadingFill

pcall(function()
	ScreenGui.Parent = CoreGui
end)
if not ScreenGui.Parent then
	ScreenGui.Parent = LocalPlayer:WaitForChild("PlayerGui")
end

task.spawn(function()
	for i = 0, 0.9, 0.1 do
		LoadingFill.Size = UDim2.new(i, 0, 1, 0)
		task.wait(0.1)
	end
end)

task.spawn(function()
	local targetUrl = BASE_URL .. scriptFile

	local success, response = pcall(function()
		return game:HttpGet(targetUrl)
	end)

	if not success or not response or #response < 50 then
		LoadingFill.BackgroundColor3 = Color3.fromRGB(255, 80, 80)
		Subtitle.Text = "Failed to load script."
		task.wait(2)
		ScreenGui:Destroy()
		return
	end

	LoadingFill.Size = UDim2.new(1, 0, 1, 0)
	Subtitle.Text = "Executing..."
	task.wait(0.3)

	local execute, err = loadstring(response)
	if execute then
		ScreenGui:Destroy()
		execute()
	else
		LoadingFill.BackgroundColor3 = Color3.fromRGB(255, 80, 80)
		Subtitle.Text = "Execution error."
		task.wait(2)
		ScreenGui:Destroy()
		warn("[Ryzen Hub] Error:", err)
	end
end)
