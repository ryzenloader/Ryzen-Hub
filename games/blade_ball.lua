do -- bladeball.lua
-- ============================================================================
--  Blade Ball  Place 13772394625  |  Universe 4777817887
-- ============================================================================
local B = (...) or B or (type(getgenv) == "function" and getgenv().BASED) or _G.BASED
local S, Config, Window = B.S, B.Config, B.Window
local LP = B.LP
local Players = S.Players
local RunService = S.RunService
local UIS = S.UserInputService
local Workspace = S.Workspace
local RS = S.ReplicatedStorage
local HttpService = S.HttpService
local Camera = Workspace.CurrentCamera

local defaults = {
	autoParry = false,
	accuracy = 100,
	curve = "camera",
	spam = false,
	spamCps = 80,
	showSpamBtn = false,
	showSpeed = false,
	abilityEsp = false,
	headless = false,
	korblox = false,
	avatarSpoof = false,
	avatarId = "",
	noRender = false,
	unlockAll = false,
}

local started, O = false, nil

-- Unlock / skin state (Ryzen unlock suite)
local Unlock = {
	running = false,
	conns = {},
	hooked = {},
	cards = setmetatable({}, { __mode = "k" }),
	swordsFolder = nil,
	swordsModule = nil,
	swordsController = nil,
	pickerGui = nil,
	refreshPicker = nil,
	slashName = "SlashEffect",
}

local SAVE_FOLDER, SAVE_FILE = "UnlockSuite", "UnlockSuite/auto_config.json"
local HOOK_REMOTES = { "ParrySuccessAll", "ParryAttempt", "ParrySuccess", "PlaySound", "PlayVisuals" }
local PAGE_NAMES = { "Sword", "Explosion", "Emote", "Emotes" }
local EMOTE_PAGES = { Emote = true, Emotes = true }

local function track(c)
	Unlock.conns[#Unlock.conns + 1] = c
	return c
end

local function readSave()
	local ok, data = pcall(function()
		return HttpService:JSONDecode(readfile(SAVE_FILE))
	end)
	return ok and type(data) == "table" and data or {}
end

local function writeSave(key, value)
	local data = readSave()
	data[key] = value
	pcall(function()
		if isfolder and not isfolder(SAVE_FOLDER) then makefolder(SAVE_FOLDER) end
		if writefile then writefile(SAVE_FILE, HttpService:JSONEncode(data)) end
	end)
end

local function env()
	return getgenv()
end

local function isSwordName(name)
	if Unlock.swordsFolder and Unlock.swordsFolder:FindFirstChild(name) then return true end
	if not Unlock.swordsModule then return false end
	local ok, res = pcall(function() return Unlock.swordsModule:GetSword(name) end)
	return ok and res ~= nil
end

local function getSlashName(name)
	local ok, data = pcall(function() return Unlock.swordsModule:GetSword(name) end)
	return (ok and data and data.SlashName) or "SlashEffect"
end

local function getFxSword()
	local e = env()
	return (e.swordFX ~= "" and e.swordFX) or e.swordModel or ""
end

local function refreshSlashName()
	local fx = getFxSword()
	Unlock.slashName = (fx ~= "" and Unlock.swordsModule) and getSlashName(fx) or "SlashEffect"
	env().slashName = Unlock.slashName
end

local function getSwordNames()
	local names = {}
	for _, item in ipairs(Unlock.swordsFolder and Unlock.swordsFolder:GetChildren() or {}) do
		names[#names + 1] = item.Name
	end
	table.sort(names, function(a, b) return a:lower() < b:lower() end)
	return names
end

local function getEmotes()
	local names, seen = {}, {}
	for _, object in ipairs(RS:GetDescendants()) do
		if object.Name:lower():find("emote", 1, true) and (object:IsA("Folder") or object:IsA("Configuration")) then
			for _, child in ipairs(object:GetChildren()) do
				if not seen[child.Name] then
					seen[child.Name] = true
					names[#names + 1] = child.Name
				end
			end
		end
	end
	return names
end

local function isEmoteName(name)
	return table.find(getEmotes(), name) ~= nil
end

local function rewriteArgs(args)
	local fxSword = getFxSword()
	if fxSword == "" then return end
	refreshSlashName()
	local slashFound, swordFound = false, false
	for index, arg in ipairs(args) do
		if type(arg) == "string" then
			if not slashFound and (arg:match("Slash") or arg == "Default" or arg:match("Effect")) then
				args[index] = Unlock.slashName
				slashFound = true
			elseif not swordFound and (isSwordName(arg) or arg == LP:GetAttribute("CurrentlyEquippedSword")) then
				args[index] = fxSword
				swordFound = true
			end
		end
	end
	if not slashFound and type(args[1]) == "string" then args[1] = Unlock.slashName end
	if not swordFound and type(args[3]) == "string" then args[3] = fxSword end
end

local function isLocalEvent(args)
	for _, arg in ipairs(args) do
		if tostring(arg) == LP.Name or arg == LP or arg == LP.Character then return true end
	end
	return false
end

local function setSword()
	local e = env()
	if not e.skinChanger or not Unlock.swordsModule or not LP.Character then return end
	if e.swordModel ~= "" then
		pcall(function()
			local equipFunc = rawget(Unlock.swordsModule, "EquipSwordTo")
			if equipFunc and getupvalues then
				local ups = getupvalues(equipFunc)
				for index, value in ipairs(ups) do
					if type(value) == "boolean" then
						setupvalue(equipFunc, index, false)
						break
					end
				end
			end
		end)
		pcall(function() Unlock.swordsModule:EquipSwordTo(LP.Character, e.swordModel) end)
	end
	task.spawn(function()
		local attempts = 0
		while not Unlock.swordsController and attempts < 20 do
			attempts += 1
			task.wait(0.5)
		end
		if not Unlock.swordsController then return end
		local fxSword = getFxSword()
		local animSword = e.swordAnimations ~= "" and e.swordAnimations or e.swordModel
		if animSword ~= "" then
			pcall(function() Unlock.swordsController:SetSword(animSword) end)
		end
		if fxSword ~= "" then
			pcall(function()
				RS.Remotes.FireSwordInfo:FireServer(fxSword)
				Unlock.swordsController.currentSword = fxSword
				Unlock.swordsController.SwordFX = fxSword
			end)
		end
	end)
end

local function updateSword()
	local e = env()
	refreshSlashName()
	writeSave("Skin.Sword.Model", e.swordModel or "")
	writeSave("Skin.Sword.Animation", e.swordAnimations or "")
	writeSave("Skin.Sword.Effect", e.swordFX or "")
	setSword()
	if Unlock.refreshPicker then Unlock.refreshPicker() end
end

local function setSkin(mode, name)
	local e = env()
	if mode == "all" or mode == "model" then e.swordModel = name end
	if mode == "all" or mode == "animation" then e.swordAnimations = name end
	if mode == "all" or mode == "effect" then e.swordFX = name end
	e.skinChanger = true
	task.spawn(updateSword)
end

local function resetSkin()
	local e = env()
	e.swordModel, e.swordAnimations, e.swordFX = "", "", ""
	e.skinChanger = false
	Unlock.slashName = "SlashEffect"
	writeSave("Skin.Sword.Model", "")
	writeSave("Skin.Sword.Animation", "")
	writeSave("Skin.Sword.Effect", "")
	if Unlock.refreshPicker then Unlock.refreshPicker() end
end

local function equipEmote(name)
	local e = env()
	e.emoteFX = name
	e.emoteVFXEnabled = true
	writeSave("Skin.LastEquippedEmote", name)
	for _, object in ipairs(RS:GetDescendants()) do
		if object:IsA("RemoteEvent") and object.Name:lower():find("emote", 1, true) then
			pcall(function() object:FireServer(name) end)
		end
	end
end

local function equipSkin(name)
	local e = env()
	if isSwordName(name) then
		setSkin("all", name)
		return
	end
	if isEmoteName(name) or e._usCurrentInfoKind == "Emote" then
		equipEmote(name)
		return
	end
	e.explosionFX = name
	e.explosionChanger = true
	writeSave("Skin.LastEquippedExplosion", name)
	if e.updateExplosion then task.spawn(e.updateExplosion) end
end

local function setButtonText(button, text)
	for _, object in ipairs(button:GetDescendants()) do
		if object:IsA("TextLabel") or object:IsA("TextButton") or object:IsA("TextBox") then
			object.Text = text
		end
	end
	if button:IsA("TextButton") then button.Text = text end
end

local function getShopItemName(shop)
	local ok, name = pcall(function() return shop.Holder.InfoBG.Namer.Text end)
	if ok and name ~= "" and name ~= "Title" then return name end
	return env()._usCurrentInfoItem or ""
end

local function equipShopItem(shop, button)
	local itemName = getShopItemName(shop)
	if itemName == "" then return end
	equipSkin(itemName)
	setButtonText(button, "Equipped")
	task.spawn(function()
		local untilTime = os.clock() + 2.5
		while button.Parent and os.clock() < untilTime do
			setButtonText(button, "Equipped")
			task.wait(0.05)
		end
	end)
end

local function unlockCard(page, lock)
	lock.Visible = false
	local card = lock.Parent
	if not card or not card:IsA("GuiObject") then return end
	card.LayoutOrder = 0
	if card.Parent and card.Parent.Name == "Unowned" then
		local owned = page:FindFirstChild("Owned", true)
		if owned then card.Parent = owned end
	end
	if Unlock.cards[card] then return end
	Unlock.cards[card] = true
	local title = card:FindFirstChild("Title", true) or card:FindFirstChild("ItemName", true) or card:FindFirstChild("Name", true)
	local itemName = title and title:IsA("TextLabel") and title.Text ~= "" and title.Text or card.Name
	local kind = EMOTE_PAGES[page.Name] and "Emote" or page.Name
	track(card.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			env()._usCurrentInfoItem = itemName
			env()._usCurrentInfoKind = kind
		end
	end))
end

local function findActionButton(info)
	local button = info:FindFirstChild("BuyButton") or info:FindFirstChild("EquipButton")
	if button then return button end
	for _, child in ipairs(info:GetChildren()) do
		if (child:IsA("TextButton") or child:IsA("ImageButton")) and not child.Name:lower():find("close", 1, true) then
			return child
		end
	end
end

local function unlockShop(shop)
	if env()._usUnlockLoop then return end
	env()._usUnlockLoop = true
	env().explosionChanger = true
	task.spawn(function()
		while Unlock.running and shop.Parent do
			local holder = shop:FindFirstChild("Holder")
			local pages = holder and holder:FindFirstChild("Pages")
			for _, pageName in ipairs(PAGE_NAMES) do
				local page = pages and pages:FindFirstChild(pageName)
				if not page then continue end
				local header = page:FindFirstChild("HeaderTitle")
				if header then header.Visible = false end
				for _, object in ipairs(page:GetDescendants()) do
					if object.Name == "Lock" and object:IsA("GuiObject") then
						unlockCard(page, object)
					end
				end
			end
			local info = holder and holder:FindFirstChild("InfoBG")
			local button = info and findActionButton(info)
			if button then
				button.Visible = true
				if not Unlock.cards[button] then
					Unlock.cards[button] = true
					track(button.MouseButton1Click:Connect(function()
						equipShopItem(shop, button)
					end))
				end
				if not (button:IsA("TextButton") and button.Text == "Equipped") then
					setButtonText(button, "Equip")
				end
			end
			task.wait(0.15)
		end
		env()._usUnlockLoop = false
	end)
end

local function enableEverything()
	local playerGui = LP:WaitForChild("PlayerGui")
	local shop = playerGui:FindFirstChild("Shop")
	if shop then
		unlockShop(shop)
	else
		task.spawn(function()
			local found = playerGui:WaitForChild("Shop", 15)
			if found then unlockShop(found) end
		end)
	end
	env().emoteVFXEnabled = true
	if env().setBladeBallEmoteUnlock then env().setBladeBallEmoteUnlock(true) end
	if env().skinChanger then task.spawn(updateSword) end
end

local function createPicker()
	local mode = "all"
	local e = env()
	Unlock.pickerGui = Instance.new("ScreenGui")
	Unlock.pickerGui.Name = "RyzenSkinPicker"
	Unlock.pickerGui.ResetOnSpawn = false
	Unlock.pickerGui.DisplayOrder = 1000
	Unlock.pickerGui.Parent = (gethui and gethui()) or LP:WaitForChild("PlayerGui")

	local function makeBtn(parent, text)
		local button = Instance.new("TextButton")
		button.AutoButtonColor = false
		button.BackgroundColor3 = Color3.fromRGB(24, 24, 28)
		button.BorderSizePixel = 0
		button.Font = Enum.Font.Gotham
		button.Text = text
		button.TextColor3 = Color3.fromRGB(235, 235, 235)
		button.TextSize = 13
		button.TextWrapped = true
		button.Parent = parent
		Instance.new("UICorner", button).CornerRadius = UDim.new(0, 6)
		return button
	end

	local frame = Instance.new("Frame")
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.Size = UDim2.fromOffset(380, 440)
	frame.BackgroundColor3 = Color3.fromRGB(14, 14, 16)
	frame.BorderSizePixel = 0
	frame.Visible = false
	frame.Parent = Unlock.pickerGui
	Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 8)
	local stroke = Instance.new("UIStroke", frame)
	stroke.Color = Color3.fromRGB(255, 255, 255)

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, 0, 0, 34)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBold
	title.Text = "Sword Skin Changer"
	title.TextColor3 = Color3.fromRGB(255, 255, 255)
	title.TextSize = 15
	title.Parent = frame

	-- drag
	do
		local dragging, dragStart, startPos
		track(title.InputBegan:Connect(function(input)
			if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then return end
			dragging, dragStart, startPos = true, input.Position, frame.Position
			track(input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then dragging = false end
			end))
		end))
		track(UIS.InputChanged:Connect(function(input)
			if not dragging then return end
			if input.UserInputType ~= Enum.UserInputType.MouseMovement and input.UserInputType ~= Enum.UserInputType.Touch then return end
			local delta = input.Position - dragStart
			frame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
		end))
	end

	local search = Instance.new("TextBox")
	search.Position = UDim2.fromOffset(10, 40)
	search.Size = UDim2.new(1, -20, 0, 28)
	search.BackgroundColor3 = Color3.fromRGB(22, 22, 26)
	search.BorderSizePixel = 0
	search.ClearTextOnFocus = false
	search.Font = Enum.Font.Gotham
	search.PlaceholderText = "search swords..."
	search.Text = ""
	search.TextColor3 = Color3.fromRGB(235, 235, 235)
	search.TextSize = 13
	search.Parent = frame
	Instance.new("UICorner", search).CornerRadius = UDim.new(0, 6)

	local modeRow = Instance.new("Frame")
	modeRow.Position = UDim2.fromOffset(10, 74)
	modeRow.Size = UDim2.new(1, -20, 0, 28)
	modeRow.BackgroundTransparency = 1
	modeRow.Parent = frame
	Instance.new("UIListLayout", modeRow).FillDirection = Enum.FillDirection.Horizontal
	modeRow:FindFirstChildOfClass("UIListLayout").Padding = UDim.new(0, 6)

	local modeButtons = {}
	for _, info in ipairs({ { "all", "All" }, { "model", "Model" }, { "animation", "Anim" }, { "effect", "FX" } }) do
		local button = makeBtn(modeRow, info[2])
		button.Size = UDim2.new(0.25, -5, 1, 0)
		modeButtons[info[1]] = button
	end

	local grid = Instance.new("ScrollingFrame")
	grid.Position = UDim2.fromOffset(10, 108)
	grid.Size = UDim2.new(1, -20, 1, -156)
	grid.BackgroundColor3 = Color3.fromRGB(18, 18, 22)
	grid.BorderSizePixel = 0
	grid.ScrollBarThickness = 4
	grid.AutomaticCanvasSize = Enum.AutomaticSize.Y
	grid.CanvasSize = UDim2.new()
	grid.Parent = frame
	Instance.new("UICorner", grid).CornerRadius = UDim.new(0, 6)
	local pad = Instance.new("UIPadding", grid)
	pad.PaddingTop, pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 6), UDim.new(0, 6), UDim.new(0, 6)
	local layout = Instance.new("UIGridLayout", grid)
	layout.CellSize = UDim2.fromOffset(108, 44)
	layout.CellPadding = UDim2.fromOffset(6, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder

	local random = makeBtn(frame, "Random")
	random.Position = UDim2.new(0, 10, 1, -40)
	random.Size = UDim2.new(0.33, -10, 0, 30)
	local reset = makeBtn(frame, "Reset")
	reset.Position = UDim2.new(0.33, 4, 1, -40)
	reset.Size = UDim2.new(0.33, -8, 0, 30)
	local close = makeBtn(frame, "Close")
	close.Position = UDim2.new(0.66, 4, 1, -40)
	close.Size = UDim2.new(0.34, -14, 0, 30)

	local function isSelected(name)
		if mode == "model" then return e.swordModel == name end
		if mode == "animation" then return e.swordAnimations == name end
		if mode == "effect" then return e.swordFX == name end
		return e.swordModel == name and e.swordAnimations == name and e.swordFX == name
	end

	Unlock.refreshPicker = function()
		for _, child in ipairs(grid:GetChildren()) do
			if child:IsA("TextButton") then child:Destroy() end
		end
		for key, button in pairs(modeButtons) do
			button.BackgroundColor3 = key == mode and Color3.fromRGB(60, 60, 70) or Color3.fromRGB(24, 24, 28)
		end
		local query = search.Text:lower()
		for _, name in ipairs(getSwordNames()) do
			if query ~= "" and not name:lower():find(query, 1, true) then continue end
			local tile = makeBtn(grid, name)
			tile.BackgroundColor3 = isSelected(name) and Color3.fromRGB(40, 90, 60) or Color3.fromRGB(26, 26, 32)
			tile.MouseButton1Click:Connect(function() setSkin(mode, name) end)
		end
	end

	for key, button in pairs(modeButtons) do
		track(button.MouseButton1Click:Connect(function()
			mode = key
			Unlock.refreshPicker()
		end))
	end
	track(search:GetPropertyChangedSignal("Text"):Connect(Unlock.refreshPicker))
	track(random.MouseButton1Click:Connect(function()
		local names = getSwordNames()
		if #names > 0 then setSkin(mode, names[math.random(1, #names)]) end
	end))
	track(reset.MouseButton1Click:Connect(resetSkin))
	track(close.MouseButton1Click:Connect(function() frame.Visible = false end))

	env().toggleSkinPicker = function()
		frame.Visible = not frame.Visible
		if frame.Visible then Unlock.refreshPicker() end
	end
	env().setSkin = setSkin
	env().resetSkin = resetSkin
	env().updateSword = updateSword
	env().equipSkin = equipSkin
	env().equipEmote = equipEmote
	env().listSkins = function()
		for _, name in ipairs(getSwordNames()) do print("Sword:", name) end
		for _, name in ipairs(getEmotes()) do print("Emote:", name) end
	end

	track(UIS.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == Enum.KeyCode.RightShift then
			env().toggleSkinPicker()
		end
	end))

	-- no floating Skins button; use RightShift or hub controls
	Unlock.refreshPicker()
end

local function startUnlockSuite()
	if Unlock.running then return end
	Unlock.running = true
	-- detach previous
	if shared and shared.RyzenUnlock and shared.RyzenUnlock.detach then
		pcall(shared.RyzenUnlock.detach)
	end
	shared = shared or {}
	shared.RyzenUnlock = {
		detach = function()
			Unlock.running = false
			for _, c in ipairs(Unlock.conns) do pcall(function() c:Disconnect() end) end
			Unlock.conns = {}
			if Unlock.pickerGui then Unlock.pickerGui:Destroy(); Unlock.pickerGui = nil end
		end,
	}

	local e = env()
	local savedData = readSave()
	local function saved(key)
		return type(savedData[key]) == "string" and savedData[key] or ""
	end
	local function pick(cur, fb)
		return type(cur) == "string" and cur ~= "" and cur or fb
	end
	local legacy = saved("Skin.LastEquippedSword")
	e.swordModel = pick(e.swordModel, pick(saved("Skin.Sword.Model"), legacy))
	e.swordAnimations = pick(e.swordAnimations, pick(saved("Skin.Sword.Animation"), legacy))
	e.swordFX = pick(e.swordFX, pick(saved("Skin.Sword.Effect"), legacy))
	e.explosionFX = pick(e.explosionFX, saved("Skin.LastEquippedExplosion"))
	e.emoteFX = pick(e.emoteFX, saved("Skin.LastEquippedEmote"))
	e.skinChanger = e.skinChanger or e.swordModel ~= "" or e.swordAnimations ~= "" or e.swordFX ~= ""
	e.explosionChanger = e.explosionChanger or e.explosionFX ~= ""

	task.spawn(function()
		local folder = RS
		for _, name in ipairs({ "Shared", "ReplicatedInstances", "Swords" }) do
			folder = folder:WaitForChild(name, 9e9)
		end
		Unlock.swordsFolder = folder
		if setthreadidentity then setthreadidentity(2) end
		local ok, mod = pcall(require, folder)
		if setthreadidentity then setthreadidentity(8) end
		if ok then
			Unlock.swordsModule = mod
			refreshSlashName()
		end
		if Unlock.refreshPicker then Unlock.refreshPicker() end
	end)

	task.spawn(function()
		local remotes = RS:WaitForChild("Remotes", 9e9)
		local infoRemote = remotes:WaitForChild("FireSwordInfo", 9e9)
		while Unlock.running and not Unlock.swordsController do
			if getconnections then
				local ok, connections = pcall(getconnections, infoRemote.OnClientEvent)
				for _, connection in ipairs(ok and connections or {}) do
					local func = connection.Function
					if func and (not islclosure or islclosure(func)) then
						local ok2, ups = pcall(getupvalues, func)
						if ok2 and #ups == 1 and type(ups[1]) == "table" then
							Unlock.swordsController = ups[1]
							break
						end
					end
				end
			end
			task.wait(0.25)
		end
	end)

	task.spawn(function()
		local remotes = RS:WaitForChild("Remotes", 9e9)
		while Unlock.running do
			if getconnections then
				for _, remoteName in ipairs(HOOK_REMOTES) do
					local remote = remotes:FindFirstChild(remoteName)
					local ok, connections = pcall(function()
						return remote and remote:IsA("RemoteEvent") and getconnections(remote.OnClientEvent)
					end)
					for _, connection in ipairs(ok and connections or {}) do
						local func = connection.Function
						if not func or Unlock.hooked[func] then continue end
						Unlock.hooked[func] = true
						pcall(function() connection:Disable() end)
						local wrapper = function(...)
							local args = { ... }
							if env().skinChanger and isLocalEvent(args) then rewriteArgs(args) end
							if setthreadidentity then setthreadidentity(2) end
							pcall(func, unpack(args))
						end
						Unlock.hooked[wrapper] = true
						track(remote.OnClientEvent:Connect(wrapper))
					end
				end
			end
			task.wait(1)
		end
	end)

	task.spawn(function()
		while Unlock.running do
			local character = LP.Character
			local e2 = env()
			if e2.skinChanger and e2.swordModel ~= "" and character then
				if LP:GetAttribute("CurrentlyEquippedSword") ~= e2.swordModel or not character:FindFirstChild(e2.swordModel) then
					setSword()
				end
				for _, child in ipairs(character:GetChildren()) do
					if child:IsA("Model") and child.Name ~= e2.swordModel and isSwordName(child.Name) then
						child:Destroy()
					end
				end
			end
			task.wait(1)
		end
	end)

	track(LP.CharacterAdded:Connect(function()
		if not env().skinChanger then return end
		env().skinChanger = false
		task.wait(2)
		env().skinChanger = true
		task.wait(0.5)
		updateSword()
	end))

	createPicker()
	enableEverything()
end

local function stopUnlockSuite()
	if shared and shared.RyzenUnlock and shared.RyzenUnlock.detach then
		shared.RyzenUnlock.detach()
	end
	Unlock.running = false
end

local function ballsFolder()
	return Workspace:FindFirstChild("Balls")
end
local function trainingBalls()
	return Workspace:FindFirstChild("TrainingBalls")
end
local function aliveFolder()
	return Workspace:FindFirstChild("Alive")
end

local function isAlive()
	local char = LP.Character
	if not char then return false end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then return false end
	local af = aliveFolder()
	if af and not af:FindFirstChild(LP.Name) then return false end
	return true
end

local function getBall()
	local function scan(folder)
		if not folder then return nil end
		for _, b in ipairs(folder:GetChildren()) do
			if b:GetAttribute("realBall") then return b end
		end
		return nil
	end
	return scan(ballsFolder()) or scan(trainingBalls())
end

local function ballVelocity(ball)
	local z = ball and ball:FindFirstChild("zoomies")
	if z and z.VectorVelocity then return z.VectorVelocity end
	if ball and ball:IsA("BasePart") then return ball.AssemblyLinearVelocity end
	return Vector3.zero
end

local function fireParry(curveCF)
	local r = RS:FindFirstChild("Remotes")
	local attempt = r and r:FindFirstChild("ParryAttempt")
	if not attempt then return end
	local char = LP.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then return end
	local look = curveCF or Camera.CFrame
	pcall(function() attempt:FireServer(0.5, look, {}, { 0, 0 }, { 0, 0 }, false) end)
	pcall(function() attempt:FireServer(look) end)
end

local function curveCFrame(method, ball, hrp)
	local cam = Camera.CFrame
	if method == "dot" and ball then return CFrame.lookAt(hrp.Position, ball.Position)
	elseif method == "backwards" then return cam * CFrame.Angles(0, math.pi, 0)
	elseif method == "up" then return cam * CFrame.Angles(-math.rad(45), 0, 0)
	elseif method == "down" then return cam * CFrame.Angles(math.rad(45), 0, 0)
	end
	return cam
end

local function startFeatures()
	if started then return end
	started = true
	local map = {}
	for id, default in pairs(defaults) do
		Config.define("bb." .. id, default)
		map[id] = "bb." .. id
	end
	O = Config.mirror(map)

	local lastParry, spamAcc = 0, 0
	local abilityBills = {}
	local speedLabel

	local gui = Instance.new("ScreenGui")
	gui.Name = "Ryzen_BB_Speed"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.Parent = B.host()
	speedLabel = Instance.new("TextLabel")
	speedLabel.Size = UDim2.fromOffset(160, 28)
	speedLabel.Position = UDim2.new(0.5, -80, 0, 12)
	speedLabel.BackgroundTransparency = 0.4
	speedLabel.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
	speedLabel.TextColor3 = Color3.new(1, 1, 1)
	speedLabel.Font = Enum.Font.GothamBold
	speedLabel.TextSize = 14
	speedLabel.Text = "Ball: --"
	speedLabel.Visible = false
	speedLabel.Parent = gui
	B.own(gui)

	-- floating spam button (optional)
	local spamBtn = Instance.new("TextButton")
	spamBtn.Size = UDim2.fromOffset(90, 36)
	spamBtn.Position = UDim2.new(0.5, -45, 1, -80)
	spamBtn.BackgroundColor3 = Color3.fromRGB(22, 22, 22)
	spamBtn.TextColor3 = Color3.new(1, 1, 1)
	spamBtn.Font = Enum.Font.GothamBold
	spamBtn.TextSize = 14
	spamBtn.Text = "SPAM"
	spamBtn.Visible = false
	spamBtn.Parent = gui
	Instance.new("UICorner", spamBtn).CornerRadius = UDim.new(0, 10)
	spamBtn.MouseButton1Click:Connect(function()
		Config.set("bb.spam", not Config.get("bb.spam"))
	end)
	Config.on("bb.showSpamBtn", function(on)
		spamBtn.Visible = on and true or false
	end)
	Config.on("bb.spam", function(on)
		spamBtn.BackgroundColor3 = on and Color3.fromRGB(60, 120, 60) or Color3.fromRGB(22, 22, 22)
		spamBtn.Text = on and "SPAM ON" or "SPAM"
	end)
	if O.showSpamBtn then spamBtn.Visible = true end

	-- lobby / alive helpers
	local function isInLobby()
		local C = LP.Character
		if not C then return true end
		if LP:GetAttribute("LobbyTraining") then return false end
		local af = aliveFolder()
		if af and C.Parent ~= af and not LP:GetAttribute("LobbyParry") then return true end
		if C:GetAttribute("DoNotParry") or C:GetAttribute("Stunned") then return true end
		return false
	end

	Config.on("bb.unlockAll", function(on)
		if on then startUnlockSuite() else stopUnlockSuite() end
	end)
	if O.unlockAll then task.defer(startUnlockSuite) end

	B.connect(RunService.Heartbeat, function(dt)
		Camera = Workspace.CurrentCamera
		local ball = getBall()
		local char = LP.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")

		if O.showSpeed and speedLabel then
			local spd = ball and ballVelocity(ball).Magnitude or 0
			speedLabel.Visible = true
			speedLabel.Text = string.format("Ball: %.0f", spd)
		elseif speedLabel then
			speedLabel.Visible = false
		end

		if O.autoParry and isAlive() and not isInLobby() and ball and hrp and ball:IsA("BasePart") then
			local vel = ballVelocity(ball)
			local speed = vel.Magnitude
			local dist = (hrp.Position - ball.Position).Magnitude
			local acc = math.clamp((O.accuracy or 100) / 100, 0.2, 1)
			local closing = 0
			if speed > 1 then closing = vel:Dot((hrp.Position - ball.Position).Unit) end
			local tti = speed > 5 and dist / math.max(speed, 1) or 9e9
			local threshold = math.clamp(0.18 / acc, 0.08, 0.45)
			if closing > speed * 0.25 and tti < threshold and (tick() - lastParry) > 0.12 then
				lastParry = tick()
				fireParry(curveCFrame(O.curve or "camera", ball, hrp))
			end
		end

		if O.spam and isAlive() then
			spamAcc += dt
			local interval = 1 / math.max(O.spamCps or 80, 1)
			if spamAcc >= interval then
				spamAcc = 0
				fireParry(Camera.CFrame)
			end
		end

		if char then
			if O.headless then
				local head = char:FindFirstChild("Head")
				if head then
					head.Transparency = 1
					local face = head:FindFirstChildOfClass("Decal")
					if face then face.Transparency = 1 end
				end
			end
			if O.korblox then
				for _, name in ipairs({ "RightLowerLeg", "RightUpperLeg", "RightFoot", "LeftLowerLeg", "LeftUpperLeg", "LeftFoot" }) do
					local p = char:FindFirstChild(name)
					if p and p:IsA("BasePart") then p.Transparency = 1 end
				end
			end
		end
	end, "bb.main")

	B.connect(RunService.Heartbeat, function()
		if not O.abilityEsp then
			for _, d in pairs(abilityBills) do if d.gui then d.gui.Enabled = false end end
			return
		end
		local af = aliveFolder()
		for _, plr in ipairs(Players:GetPlayers()) do
			if plr == LP then continue end
			local char = plr.Character
			local head = char and char:FindFirstChild("Head")
			if not (char and head and af and char.Parent == af) then
				if abilityBills[plr] and abilityBills[plr].gui then abilityBills[plr].gui.Enabled = false end
				continue
			end
			local data = abilityBills[plr]
			if not data then
				local bb = Instance.new("BillboardGui")
				bb.Size = UDim2.fromOffset(280, 24)
				bb.StudsOffset = Vector3.new(0, 3, 0)
				bb.AlwaysOnTop = true
				bb.Adornee = head
				bb.Parent = head
				local lab = Instance.new("TextLabel")
				lab.Size = UDim2.fromScale(1, 1)
				lab.BackgroundTransparency = 1
				lab.TextColor3 = Color3.fromRGB(220, 220, 220)
				lab.TextStrokeTransparency = 0.4
				lab.Font = Enum.Font.GothamBold
				lab.TextSize = 13
				lab.Parent = bb
				data = { gui = bb, label = lab }
				abilityBills[plr] = data
			end
			data.gui.Enabled = true
			data.gui.Adornee = head
			local ability = plr:GetAttribute("EquippedAbility") or ""
			if ability == "" then
				data.label.Text = plr.DisplayName
			else
				local PassiveSet = {
					["Quad Jump"]=true, Luck=true, Reaper=true, Misfortune=true, Martyrdom=true,
					["Golden Ball"]=true, Tact=true, Scopophobia=true, Bounty=true, ["Qi-Charge"]=true,
					["Guardian Angel"]=true, Virus=true,
				}
				local ChargeAbilities = {
					["Guardian Angel"] = "GuardianAngelParriesLeft",
					["Quantum Arena"] = "QuantumArenaCharge",
					Necromancer = "NecromancersLeft",
					Blink = "BlinkLeft",
				}
				local status = "Ready"
				if PassiveSet[ability] then
					status = "Passive"
				elseif ChargeAbilities[ability] then
					local charges = char:GetAttribute(ChargeAbilities[ability]) or plr:GetAttribute(ChargeAbilities[ability]) or 0
					status = charges > 0 and "Ready" or "Empty"
				elseif char:GetAttribute("AbilityActive") then
					status = "ACTIVE"
				end
				data.label.Text = string.format("%s [%s | %s]", plr.DisplayName, ability, status)
			end
		end
	end, "bb.esp")

	local function applyAvatar(userId)
		if not userId or userId == 0 then return end
		task.spawn(function()
			local ok, desc = pcall(function() return Players:GetHumanoidDescriptionFromUserId(userId) end)
			if not ok or not desc then return end
			local char = LP.Character
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			if hum then pcall(function() hum:ApplyDescription(desc) end) end
		end)
	end
	Config.on("bb.avatarSpoof", function(on)
		if on and O then local id = tonumber(O.avatarId); if id then applyAvatar(id) end end
	end)
	Config.on("bb.avatarId", function(v)
		if O and O.avatarSpoof then local id = tonumber(v); if id then applyAvatar(id) end end
	end)
	Config.on("bb.noRender", function(on)
		if on then pcall(function() settings().Rendering.QualityLevel = Enum.QualityLevel.Level01 end) end
	end)
	B.connect(LP.CharacterAdded, function()
		task.wait(1)
		if O and O.avatarSpoof then local id = tonumber(O.avatarId); if id then applyAvatar(id) end end
	end, "bb.char")
end

local function tabs(hub)
	B.try("bladeball.start", startFeatures)
	pcall(function()
		Window.toast({ title = "Blade Ball", text = "Parry + full Unlock suite ready.", icon = "shield", tone = "ok", time = 4 })
	end)

	hub:page({ id = "main", title = "Main", icon = "shield", build = function(page)
		local p = page:section({ title = "Auto parry", icon = "shield-check" })
		p:toggle({ id = "bb.autoParry", label = "Auto parry", default = false })
		p:slider({ id = "bb.accuracy", label = "Accuracy", min = 1, max = 100, step = 1, default = 100 })
		p:segmented({ id = "bb.curve", label = "Curve", options = {{"camera","camera"},{"dot","dot"},{"backwards","backwards"},{"up","up"},{"down","down"}}, default = "camera" })
		local s = page:section({ title = "Spam", icon = "zap" })
		s:toggle({ id = "bb.spam", label = "Manual spam", default = false })
		s:slider({ id = "bb.spamCps", label = "Spam CPS", min = 60, max = 1000, step = 10, default = 80 })
		s:toggle({ id = "bb.showSpamBtn", label = "Show spam button", default = false })
		local v = page:section({ title = "Info", icon = "activity" })
		v:toggle({ id = "bb.showSpeed", label = "Show ball speed", default = false })
	end })

	hub:page({ id = "visuals", title = "Visuals", icon = "eye", build = function(page)
		local e = page:section({ title = "ESP", icon = "scan" })
		e:toggle({ id = "bb.abilityEsp", label = "Ability ESP", default = false })
		local o = page:section({ title = "Character", icon = "user" })
		o:toggle({ id = "bb.headless", label = "Headless", default = false })
		o:toggle({ id = "bb.korblox", label = "Korblox legs", default = false })
		o:toggle({ id = "bb.avatarSpoof", label = "Avatar spoofer", default = false })
		pcall(function() o:input({ id = "bb.avatarId", label = "Avatar userId", default = "", placeholder = "123456789" }) end)
		local n = page:section({ title = "Performance", icon = "gauge" })
		n:toggle({ id = "bb.noRender", label = "No render (low quality)", default = false })
	end })

	hub:page({ id = "unlock", title = "Unlock", icon = "unlock", build = function(page)
		local u = page:section({ title = "Unlock suite", icon = "store" })
		u:toggle({ id = "bb.unlockAll", label = "Unlock all + skins", default = false, desc = "Shop unlock · skin picker (RightShift) · effect hooks" })
		u:button({ label = "List swords / emotes (F9)", text = "Print", bindable = false, run = function()
			if env().listSkins then env().listSkins() end
		end })
		u:button({ label = "Reset sword skin", text = "Reset", bindable = false, run = function()
			if env().resetSkin then env().resetSkin() end
		end })
	end })
end

B.game({
	id = "bladeball",
	name = "Blade Ball",
	tagline = "Parry. Unlock. Skins.",
	places = { 13772394625 },
	universes = { 4777817887 },
	names = { "blade ball", "bladeball" },
	icon = "shield",
	universal = { "visuals" },
	tabs = tabs,
})
print("[Ryzen] Blade Ball registered (full unlock suite)")
end

