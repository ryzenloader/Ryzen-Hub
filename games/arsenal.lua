do -- arsenal.lua
-- ============================================================================
--  Arsenal (ROLVe)  Place 286090429  |  Universe 111958650
-- ============================================================================
local B = (...) or B or (type(getgenv) == "function" and getgenv().BASED) or _G.BASED
local S, Config, Window = B.S, B.Config, B.Window
local LP = B.LP
local Players = S.Players
local RunService = S.RunService
local UIS = S.UserInputService
local Workspace = S.Workspace
local Lighting = S.Lighting
local RS = S.ReplicatedStorage
local Camera = Workspace.CurrentCamera

local defaults = {
	hitbox = false, hitboxSize = 18, hitboxVis = 4, hitboxTeam = "Team-Based",
	lockOn = false, lockSmooth = true, lockSmoothness = 20, lockTeam = "Enemies",
	trigger = false, triggerTeam = "Team-Based",
	ragebot = false,
	infAmmoCurse = false, infAmmoOverride = false,
	instantReload = false, rapidFire = false, forceAuto = false,
	noSpread = false, noRecoil = false,
	fly = false, flySpeed = 50,
	walkSpeed = 16, forceWalk = false, infJump = false, noclip = false,
	antiAim = false, spinSpeed = 10,
	pickupTp = false, pickupFilter = "Both",
	esp = true, espName = true, espBox = true, espChams = false,
	espAmmo = false, espHp = false,
	fullbright = false, noFog = false, noShadows = false, xray = false,
	fovOverride = false, fovValue = 70,
	antiLag = false, fpsBoost = false,
	armSkin = false, armMat = "Plastic",
	gunSkin = false, gunMat = "Plastic",
	rainbowWave = false, rainbowPulse = false,
	spoofLevel = false, spoofName = false,
	badgeChad = false, badgeVIP = false, badgeOldVIP = false, badgeRomin = false, badgeAdmin = false,
	timeScale = 1,
}

local started, O = false, nil

local function isEnemy(plr, mode)
	if not plr or plr == LP then return false end
	if mode == "Everyone" or mode == "FFA" then return true end
	if not plr.Team or not LP.Team then return true end
	return plr.Team ~= LP.Team
end

local function alive(plr)
	if not plr or plr == LP then return false end
	local char = plr.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not (char and hum and hum.Health > 0) then return false end
	if char:FindFirstChild("ForceField") then return false end
	local st = plr:FindFirstChild("Status")
	if st and st:FindFirstChild("Alive") and st.Alive:IsA("BoolValue") and not st.Alive.Value then return false end
	if plr.Team and plr.Team.Name == "Spectator" then return false end
	return true
end

local function wkspc()
	return RS:FindFirstChild("wkspc")
end

local function startFeatures()
	if started then return end
	started = true
	local map = {}
	for id, default in pairs(defaults) do
		Config.define("ar." .. id, default)
		map[id] = "ar." .. id
	end
	O = Config.mirror(map)

	local hitboxBackup = {}
	local PARTS = { "UpperTorso", "Head", "HumanoidRootPart", "Torso" }
	local flyFlag, bodyVel = false, nil
	local lockTarget = nil
	local triggerHeld, rageHeld = false, false
	local noclipped = {}
	local weaponBak = { ReloadTime = {}, EReloadTime = {}, FireRate = {}, Auto = {}, Spread = {}, Recoil = {} }
	local xraySaved, matSaved, fxSaved = {}, {}, {}
	local spinAng = 0
	local hue = 0
	local armColor = Color3.fromRGB(50, 50, 50)
	local gunColor = Color3.fromRGB(50, 50, 50)
	Config.define("ar.armColor", armColor)
	Config.define("ar.gunColor", gunColor)
	Config.on("ar.armColor", function(v) if typeof(v) == "Color3" then armColor = v end end)
	Config.on("ar.gunColor", function(v) if typeof(v) == "Color3" then gunColor = v end end)

	local function restoreHitbox(plr)
		local bak = hitboxBackup[plr]
		if not bak then return end
		local char = plr.Character
		if char then
			for name, props in pairs(bak) do
				local p = char:FindFirstChild(name)
				if p and p:IsA("BasePart") then
					p.CanCollide = props.CanCollide
					p.Transparency = props.Transparency
					p.Size = props.Size
				end
			end
		end
		hitboxBackup[plr] = nil
	end

	local function expandHitboxes()
		if not O.hitbox then
			for plr in pairs(hitboxBackup) do restoreHitbox(plr) end
			return
		end
		local seen, size, vis = {}, O.hitboxSize or 18, math.clamp((O.hitboxVis or 4) / 10, 0, 1)
		for _, plr in ipairs(Players:GetPlayers()) do
			if plr ~= LP and alive(plr) and isEnemy(plr, O.hitboxTeam) then
				seen[plr] = true
				local char = plr.Character
				hitboxBackup[plr] = hitboxBackup[plr] or {}
				for _, name in ipairs(PARTS) do
					local part = char and char:FindFirstChild(name)
					if part and part:IsA("BasePart") then
						if not hitboxBackup[plr][name] then
							hitboxBackup[plr][name] = { CanCollide = part.CanCollide, Transparency = part.Transparency, Size = part.Size }
						end
						part.CanCollide = false
						part.Transparency = 1 - vis
						part.Size = Vector3.new(size, size, size)
					end
				end
			elseif hitboxBackup[plr] then
				restoreHitbox(plr)
			end
		end
		for plr in pairs(hitboxBackup) do
			if not seen[plr] then restoreHitbox(plr) end
		end
	end

	local function pickLockTarget()
		local myChar = LP.Character
		local myHead = myChar and myChar:FindFirstChild("Head")
		if not myHead then return nil end
		local origin, best, bestDist = myHead.Position, nil, 200
		local rp = RaycastParams.new()
		rp.FilterType = Enum.RaycastFilterType.Exclude
		rp.FilterDescendantsInstances = { myChar }
		local mode = O.lockTeam == "Everyone" and "Everyone" or "Team-Based"
		for _, plr in ipairs(Players:GetPlayers()) do
			if alive(plr) and isEnemy(plr, mode) then
				local head = plr.Character:FindFirstChild("Head")
				if head then
					local dist = (head.Position - origin).Magnitude
					if dist < bestDist then
						local hit = Workspace:Raycast(origin, (head.Position - origin).Unit * dist, rp)
						if hit and hit.Instance and hit.Instance:IsDescendantOf(plr.Character) then
							best, bestDist = plr, dist
						end
					end
				end
			end
		end
		return best
	end

	local function nearestEnemy()
		local root = B.root()
		if not root then return nil end
		local best, bestDist = nil, math.huge
		for _, plr in ipairs(Players:GetPlayers()) do
			if alive(plr) and isEnemy(plr, "Team-Based") then
				local hrp = plr.Character:FindFirstChild("HumanoidRootPart")
				if hrp then
					local d = (hrp.Position - root.Position).Magnitude
					if d < bestDist then best, bestDist = plr, d end
				end
			end
		end
		return best
	end

	local function applyGunMods()
		local weapons = RS:FindFirstChild("Weapons")
		if not weapons then return end
		local function bakSet(store, inst, newVal)
			if newVal ~= nil then
				if store[inst] == nil then store[inst] = inst.Value end
				inst.Value = newVal
			elseif store[inst] ~= nil then
				inst.Value = store[inst]
				store[inst] = nil
			end
		end
		for _, w in ipairs(weapons:GetChildren()) do
			local rt = w:FindFirstChild("ReloadTime")
			if rt and (rt:IsA("NumberValue") or rt:IsA("IntValue")) then
				bakSet(weaponBak.ReloadTime, rt, O.instantReload and 0.01 or nil)
			end
			local ert = w:FindFirstChild("EReloadTime")
			if ert and (ert:IsA("NumberValue") or ert:IsA("IntValue")) then
				bakSet(weaponBak.EReloadTime, ert, O.instantReload and 0.01 or nil)
			end
			local auto = w:FindFirstChild("Auto")
			if auto and auto:IsA("BoolValue") then
				if O.forceAuto then
					if weaponBak.Auto[auto] == nil then weaponBak.Auto[auto] = auto.Value end
					auto.Value = true
				elseif weaponBak.Auto[auto] ~= nil then
					auto.Value = weaponBak.Auto[auto]
					weaponBak.Auto[auto] = nil
				end
			end
		end
		for _, d in ipairs(weapons:GetDescendants()) do
			if (d.Name == "FireRate" or d.Name == "BFireRate") and (d:IsA("NumberValue") or d:IsA("IntValue")) then
				if O.rapidFire then
					if weaponBak.FireRate[d] == nil then weaponBak.FireRate[d] = d.Value end
					d.Value = 0.05
				elseif weaponBak.FireRate[d] ~= nil then
					d.Value = weaponBak.FireRate[d]
					weaponBak.FireRate[d] = nil
				end
			end
			if (d.Name == "MaxSpread" or d.Name == "Spread" or d.Name == "SpreadControl") and (d:IsA("NumberValue") or d:IsA("IntValue")) then
				if O.noSpread then
					if weaponBak.Spread[d] == nil then weaponBak.Spread[d] = d.Value end
					d.Value = 0
				elseif weaponBak.Spread[d] ~= nil then
					d.Value = weaponBak.Spread[d]
					weaponBak.Spread[d] = nil
				end
			end
			if (d.Name == "Recoil" or d.Name == "MaxRecoil" or d.Name == "RecoilControl" or d.Name == "RecoilSpeed") and (d:IsA("NumberValue") or d:IsA("IntValue")) then
				if O.noRecoil then
					if weaponBak.Recoil[d] == nil then weaponBak.Recoil[d] = d.Value end
					d.Value = 0
				elseif weaponBak.Recoil[d] ~= nil then
					d.Value = weaponBak.Recoil[d]
					weaponBak.Recoil[d] = nil
				end
			end
		end
	end

	local gunAcc = 0
	local function enableFly()
		if flyFlag then return end
		local char = LP.Character
		local head = char and char:FindFirstChild("Head")
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if not (head and hum) then return end
		hum.PlatformStand = true
		bodyVel = Instance.new("BodyVelocity")
		bodyVel.MaxForce = Vector3.new(1e5, 1e5, 1e5)
		bodyVel.Velocity = Vector3.zero
		bodyVel.P = 1000
		bodyVel.Parent = head
		flyFlag = true
		hum.Died:Once(function() flyFlag = false; bodyVel = nil end)
	end
	local function disableFly()
		if not flyFlag then return end
		local hum = B.humanoid()
		if hum then hum.PlatformStand = false end
		if bodyVel then bodyVel:Destroy() end
		bodyVel, flyFlag = nil, false
	end

	local function setBadge(name, on)
		if on then
			if not LP:FindFirstChild(name) then
				local v = Instance.new("IntValue")
				v.Name = name
				v.Parent = LP
			end
		else
			local v = LP:FindFirstChild(name)
			if v then v:Destroy() end
		end
	end

	B.connect(Players.PlayerRemoving, function(p) restoreHitbox(p) end, "ar.plrrem")

	B.connect(RunService.Heartbeat, function(dt)
		Camera = Workspace.CurrentCamera
		expandHitboxes()

		local w = wkspc()
		if w then
			local curse = w:FindFirstChild("CurrentCurse")
			if curse and curse:IsA("StringValue") then
				if O.infAmmoCurse or O.ragebot then
					curse.Value = "Infinite Ammo"
				elseif curse.Value == "Infinite Ammo" then
					curse.Value = ""
				end
			end
			local ts = w:FindFirstChild("TimeScale")
			if ts and (ts:IsA("NumberValue") or ts:IsA("IntValue")) then
				local want = O.ragebot and 12 or (tonumber(O.timeScale) or 1)
				if math.abs(ts.Value - want) > 0.01 then ts.Value = want end
			end
		end

		if O.infAmmoOverride then
			pcall(function()
				local gui = LP.PlayerGui:FindFirstChild("GUI")
				local vars = gui and gui:FindFirstChild("Client") and gui.Client:FindFirstChild("Variables")
				if vars then
					if vars:FindFirstChild("ammocount") then vars.ammocount.Value = 99 end
					if vars:FindFirstChild("ammocount2") then vars.ammocount2.Value = 99 end
				end
			end)
		end

		gunAcc = gunAcc + dt
		if gunAcc >= 0.5 then
			gunAcc = 0
			applyGunMods()
		end

		local hum = B.humanoid()
		local root = B.root()
		if hum and (O.forceWalk or O.walkSpeed ~= 16) and hum.WalkSpeed ~= O.walkSpeed then
			hum.WalkSpeed = O.walkSpeed
		end

		if O.fly then
			if not flyFlag then enableFly() end
			if flyFlag and root and Camera then
				local move, cf, spd = Vector3.zero, Camera.CFrame, O.flySpeed or 50
				if UIS:IsKeyDown(Enum.KeyCode.W) then move = move + cf.LookVector end
				if UIS:IsKeyDown(Enum.KeyCode.S) then move = move - cf.LookVector end
				if UIS:IsKeyDown(Enum.KeyCode.A) then move = move - cf.RightVector end
				if UIS:IsKeyDown(Enum.KeyCode.D) then move = move + cf.RightVector end
				if UIS:IsKeyDown(Enum.KeyCode.Space) then move = move + Vector3.yAxis end
				if UIS:IsKeyDown(Enum.KeyCode.LeftShift) then move = move - Vector3.yAxis end
				if move.Magnitude > 0 then move = move.Unit * spd end
				if bodyVel then bodyVel.Velocity = move end
				local _, y = cf:ToEulerAnglesYXZ()
				root.CFrame = CFrame.new(root.Position) * CFrame.Angles(0, y, 0)
			end
		elseif flyFlag then
			disableFly()
		end

		if O.antiAim and root then
			spinAng = spinAng + (O.spinSpeed or 10) * dt * 6
			root.CFrame = CFrame.new(root.Position) * CFrame.Angles(0, spinAng, 0)
		end

		if O.pickupTp and root then
			local filter = O.pickupFilter or "Both"
			for _, obj in ipairs(Workspace:GetDescendants()) do
				local n = obj.Name
				local match = (filter == "Both" and (n == "DeadHP" or n == "DeadAmmo"))
					or (filter == "Health" and n == "DeadHP")
					or (filter == "Ammo" and n == "DeadAmmo")
				if match and obj:IsA("BasePart") then
					obj.CFrame = root.CFrame
				elseif match and obj:IsA("Model") and obj.PrimaryPart then
					obj:PivotTo(root.CFrame)
				end
			end
		end

		if O.ragebot and root and Camera then
			local w2 = wkspc()
			local roundOver = w2 and w2:FindFirstChild("Status") and w2.Status:FindFirstChild("RoundOver")
			local meAlive = true
			if LP:FindFirstChild("Status") and LP.Status:FindFirstChild("Alive") then
				meAlive = LP.Status.Alive.Value
			end
			if (roundOver and roundOver.Value) or meAlive == false then
				if rageHeld then rageHeld = false; if mouse1release then mouse1release() end end
			else
				local t = nearestEnemy()
				if t and t.Character then
					local th = t.Character:FindFirstChild("HumanoidRootPart")
					local head = t.Character:FindFirstChild("Head")
					if th then
						local look = th.CFrame.LookVector
						root.CFrame = CFrame.new(th.Position - look * 2 + Vector3.new(0, 2, 0))
					end
					if head then
						Camera.CFrame = CFrame.lookAt(Camera.CFrame.Position, head.Position)
					end
					if not rageHeld then
						rageHeld = true
						if mouse1press then mouse1press() end
					end
				elseif rageHeld then
					rageHeld = false
					if mouse1release then mouse1release() end
				end
			end
		elseif rageHeld then
			rageHeld = false
			if mouse1release then mouse1release() end
		end

		if O.trigger and Camera and not O.ragebot then
			local char = LP.Character
			if char then
				local rp = RaycastParams.new()
				rp.FilterType = Enum.RaycastFilterType.Exclude
				rp.FilterDescendantsInstances = { char }
				local mid = Camera.ViewportSize / 2
				local ray = Camera:ViewportPointToRay(mid.X, mid.Y)
				local hit = Workspace:Raycast(ray.Origin, ray.Direction * 5000, rp)
				local should = false
				if hit and hit.Instance then
					local model = hit.Instance:FindFirstAncestorOfClass("Model")
					local plr = model and Players:GetPlayerFromCharacter(model)
					if plr and alive(plr) and isEnemy(plr, O.triggerTeam) then should = true end
				end
				if should and not triggerHeld then
					triggerHeld = true
					if mouse1press then mouse1press() end
				elseif not should and triggerHeld then
					triggerHeld = false
					if mouse1release then mouse1release() end
				end
			end
		elseif triggerHeld and not O.ragebot then
			triggerHeld = false
			if mouse1release then mouse1release() end
		end

		if O.fullbright then
			Lighting.Brightness = 2
			Lighting.ClockTime = 14
			Lighting.FogEnd = 1e6
			Lighting.GlobalShadows = false
		end
		if O.noFog then Lighting.FogEnd = 1e6 end
		if O.noShadows then Lighting.GlobalShadows = false end

		setBadge("IsChad", O.badgeChad)
		setBadge("VIP", O.badgeVIP)
		setBadge("OldVIP", O.badgeOldVIP)
		setBadge("Romin", O.badgeRomin)
		setBadge("IsAdmin", O.badgeAdmin)

		if O.spoofLevel then
			pcall(function()
				local c = LP:FindFirstChild("CareerStatsCache")
				if c then
					if c:FindFirstChild("Score") then c.Score.Value = 999999 end
					if c:FindFirstChild("Kills") then c.Kills.Value = 999999 end
				end
			end)
		end
	end, "ar.main")

	B.connect(RunService.RenderStepped, function()
		Camera = Workspace.CurrentCamera
		if not Camera then return end
		if O.lockOn and not O.ragebot then
			if not lockTarget or not alive(lockTarget) then lockTarget = pickLockTarget() end
			if lockTarget and lockTarget.Character then
				local head = lockTarget.Character:FindFirstChild("Head")
				local myHead = LP.Character and LP.Character:FindFirstChild("Head")
				if head and myHead then
					local rp = RaycastParams.new()
					rp.FilterType = Enum.RaycastFilterType.Exclude
					rp.FilterDescendantsInstances = { LP.Character }
					local dir = head.Position - myHead.Position
					local hit = Workspace:Raycast(myHead.Position, dir.Unit * math.min(dir.Magnitude, 200), rp)
					if hit and hit.Instance and hit.Instance:IsDescendantOf(lockTarget.Character) then
						local goal = CFrame.lookAt(Camera.CFrame.Position, head.Position)
						if O.lockSmooth then
							Camera.CFrame = Camera.CFrame:Lerp(goal, math.clamp((O.lockSmoothness or 20) / 100, 0.02, 1))
						else
							Camera.CFrame = goal
						end
					else
						lockTarget = nil
					end
				end
			end
		else
			lockTarget = nil
		end
		if O.fovOverride then Camera.FieldOfView = O.fovValue end

		local arms = Camera:FindFirstChild("Arms")
		if arms then
			if O.armSkin then
				for _, d in ipairs(arms:GetDescendants()) do
					if (d.Name == "Right Arm" or d.Name == "Left Arm") and d:IsA("BasePart") then
						pcall(function() d.Material = Enum.Material[O.armMat] or Enum.Material.Plastic end)
						d.Color = armColor
					end
				end
			end
			if O.gunSkin or O.rainbowWave or O.rainbowPulse then
				hue = (hue + 0.002) % 1
				local col = gunColor
				if O.rainbowWave then
					col = Color3.fromHSV((math.acos(math.cos(hue * math.pi * 20)) / math.pi), 1, 1)
				elseif O.rainbowPulse then
					col = Color3.fromHSV(hue, 1, 1)
				end
				for _, d in ipairs(arms:GetDescendants()) do
					if d:IsA("MeshPart") then
						if O.gunSkin then
							pcall(function() d.Material = Enum.Material[O.gunMat] or Enum.Material.Plastic end)
						end
						d.Color = col
					end
				end
			end
		end
	end, "ar.render")

	B.connect(UIS.JumpRequest, function()
		if O.infJump then
			local h = B.humanoid()
			if h then h:ChangeState(Enum.HumanoidStateType.Jumping) end
		end
	end, "ar.jump")

	B.connect(RunService.Stepped, function()
		local ch = B.character()
		if O.noclip and ch then
			for _, p in ipairs(ch:GetDescendants()) do
				if p:IsA("BasePart") and p.CanCollide then
					noclipped[p] = true
					p.CanCollide = false
				end
			end
		elseif next(noclipped) then
			for p in pairs(noclipped) do if p.Parent then p.CanCollide = true end end
			table.clear(noclipped)
		end
	end, "ar.noclip")

	local pool = {}
	local worldBill = {}
	local function make(plr)
		local e = { Name = Drawing.new("Text"), Box = Drawing.new("Square"), Outline = Drawing.new("Square") }
		e.Name.Size, e.Name.Center, e.Name.Outline, e.Name.Font = 13, true, true, 2
		e.Box.Thickness, e.Box.Filled = 1, false
		e.Outline.Thickness, e.Outline.Filled, e.Outline.Color = 3, false, Color3.new(0,0,0)
		pool[plr] = e
	end
	local function hide(e)
		e.Name.Visible, e.Box.Visible, e.Outline.Visible = false, false, false
	end
	local function destroy(plr)
		local e = pool[plr]
		if not e then return end
		e.Name:Remove(); e.Box:Remove(); e.Outline:Remove()
		pool[plr] = nil
		local h = plr:FindFirstChild("__ar_cham")
		if h then h:Destroy() end
	end
	for _, p in ipairs(Players:GetPlayers()) do if p ~= LP then make(p) end end
	B.connect(Players.PlayerAdded, function(p) if p ~= LP then make(p) end end, "ar.esp.add")
	B.connect(Players.PlayerRemoving, destroy, "ar.esp.rem")

	B.connect(RunService.RenderStepped, function()
		Camera = Workspace.CurrentCamera
		if not Camera then return end
		for plr, e in pairs(pool) do
			local char = plr.Character
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			local root = char and char:FindFirstChild("HumanoidRootPart")
			local head = char and char:FindFirstChild("Head")
			if not (O.esp and char and hum and root and head and hum.Health > 0) then
				hide(e)
				local h = plr:FindFirstChild("__ar_cham")
				if h then h.Enabled = false end
				continue
			end
			local top = Camera:WorldToViewportPoint(head.Position + Vector3.new(0, 0.5, 0))
			local bot = Camera:WorldToViewportPoint(root.Position - Vector3.new(0, 3, 0))
			if top.Z < 0 then hide(e); continue end
			local hh = math.abs(bot.Y - top.Y)
			local ww = hh * 0.55
			local cx = (top.X + bot.X) / 2
			local pos = Vector2.new(cx - ww / 2, top.Y)
			local size = Vector2.new(ww, hh)
			local col = isEnemy(plr, "Team-Based") and Color3.fromRGB(255, 80, 80) or Color3.fromRGB(80, 180, 255)
			e.Outline.Visible = O.espBox
			e.Box.Visible = O.espBox
			if O.espBox then
				e.Outline.Position, e.Outline.Size = pos, size
				e.Box.Position, e.Box.Size, e.Box.Color = pos, size, col
			end
			e.Name.Visible = O.espName
			if O.espName then
				e.Name.Text = plr.DisplayName
				e.Name.Position = Vector2.new(cx, top.Y - 14)
				e.Name.Color = col
			end
			if O.espChams then
				local ch = plr:FindFirstChild("__ar_cham")
				if not ch then
					ch = Instance.new("Highlight")
					ch.Name = "__ar_cham"
					ch.FillTransparency = 0.55
					ch.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
					ch.Parent = plr
				end
				ch.Adornee = char
				ch.FillColor, ch.OutlineColor, ch.Enabled = col, col, true
			else
				local ch = plr:FindFirstChild("__ar_cham")
				if ch then ch.Enabled = false end
			end
		end

		if O.espAmmo or O.espHp then
			for _, obj in ipairs(Workspace:GetDescendants()) do
				local want = (O.espAmmo and obj.Name == "DeadAmmo") or (O.espHp and obj.Name == "DeadHP")
				if want then
					local part = obj:IsA("BasePart") and obj or (obj:IsA("Model") and (obj.PrimaryPart or obj:FindFirstChildWhichIsA("BasePart")))
					if part and not worldBill[obj] then
						local b = Instance.new("BillboardGui")
						b.Size = UDim2.new(0, 80, 0, 20)
						b.AlwaysOnTop = true
						b.Adornee = part
						b.Parent = part
						local t = Instance.new("TextLabel")
						t.Size = UDim2.fromScale(1, 1)
						t.BackgroundTransparency = 1
						t.Text = obj.Name == "DeadAmmo" and "Ammo" or "HP"
						t.TextColor3 = obj.Name == "DeadAmmo" and Color3.fromRGB(255, 220, 80) or Color3.fromRGB(80, 255, 120)
						t.Font = Enum.Font.GothamBold
						t.TextSize = 12
						t.Parent = b
						worldBill[obj] = b
					end
				end
			end
		else
			for _, b in pairs(worldBill) do if b then b:Destroy() end end
			table.clear(worldBill)
		end
	end, "ar.esp")

	local perfAcc = 0
	B.connect(RunService.Heartbeat, function(dt)
		perfAcc = perfAcc + dt
		if perfAcc < 1 then return end
		perfAcc = 0
		if O.xray then
			for _, p in ipairs(Workspace:GetDescendants()) do
				if p:IsA("BasePart") then
					local model = p:FindFirstAncestorOfClass("Model")
					if not (model and model:FindFirstChildOfClass("Humanoid")) then
						if xraySaved[p] == nil then xraySaved[p] = p.Transparency end
						if p.Transparency < 0.5 then p.Transparency = 0.5 end
					end
				end
			end
		elseif next(xraySaved) then
			for p, t in pairs(xraySaved) do if p.Parent then p.Transparency = t end end
			table.clear(xraySaved)
		end
		if O.antiLag or O.fpsBoost then
			for _, p in ipairs(Workspace:GetDescendants()) do
				if p:IsA("BasePart") and not (p.Parent and p.Parent:FindFirstChildOfClass("Humanoid")) then
					if matSaved[p] == nil then matSaved[p] = p.Material end
					p.Material = Enum.Material.SmoothPlastic
					p.Reflectance = 0
				elseif p:IsA("ParticleEmitter") or p:IsA("Trail") then
					p.Enabled = false
				end
			end
			if O.fpsBoost then
				Lighting.GlobalShadows = false
				Lighting.FogEnd = 1e6
			end
		end
	end, "ar.perf")
end

local function tabs(hub)
	B.try("arsenal.start", startFeatures)
	pcall(function()
		Window.toast({ title = "Arsenal", text = "All tabs loaded.", icon = "crosshair", tone = "ok", time = 4 })
	end)

	hub:page({ id = "combat", title = "Combat", icon = "swords", build = function(page)
		local hb = page:section({ title = "Hitbox", icon = "box" })
		hb:toggle({ id = "ar.hitbox", label = "Hitbox expander", default = false })
		hb:slider({ id = "ar.hitboxSize", label = "Hitbox size", min = 1, max = 30, step = 1, default = 18 })
		hb:slider({ id = "ar.hitboxVis", label = "Hitbox visibility", min = 0, max = 10, step = 1, default = 4 })
		hb:segmented({ id = "ar.hitboxTeam", label = "Team check", options = {{"Team-Based","Team-Based"},{"FFA","FFA"},{"Everyone","Everyone"}}, default = "Team-Based" })
		local lk = page:section({ title = "Lock on", icon = "focus" })
		lk:toggle({ id = "ar.lockOn", label = "Lock on", default = false })
		lk:toggle({ id = "ar.lockSmooth", label = "Smooth lock", default = true })
		lk:slider({ id = "ar.lockSmoothness", label = "Smoothness", min = 1, max = 50, step = 1, default = 20 })
		lk:segmented({ id = "ar.lockTeam", label = "Targets", options = {{"Enemies","Enemies"},{"Everyone","Everyone"}}, default = "Enemies" })
		local tr = page:section({ title = "Triggerbot", icon = "mouse-pointer-click" })
		tr:toggle({ id = "ar.trigger", label = "Triggerbot", default = false })
		tr:segmented({ id = "ar.triggerTeam", label = "Team mode", options = {{"Team-Based","Team-Based"},{"FFA","FFA"},{"Everyone","Everyone"}}, default = "Team-Based" })
		local rg = page:section({ title = "Ragebot", icon = "skull" })
		rg:toggle({ id = "ar.ragebot", label = "Ragebot / autofarm", default = false, desc = "Blatant" })
	end })

	hub:page({ id = "weapon", title = "Weapon", icon = "crosshair", build = function(page)
		local am = page:section({ title = "Ammunition", icon = "package" })
		am:toggle({ id = "ar.infAmmoCurse", label = "Infinite ammo (curse)", default = false })
		am:toggle({ id = "ar.infAmmoOverride", label = "Infinite ammo (override)", default = false })
		local fr = page:section({ title = "Firing", icon = "zap" })
		fr:toggle({ id = "ar.instantReload", label = "Instant reload", default = false })
		fr:toggle({ id = "ar.rapidFire", label = "Rapid fire", default = false })
		fr:toggle({ id = "ar.forceAuto", label = "Force auto", default = false })
		local st = page:section({ title = "Stability", icon = "shield" })
		st:toggle({ id = "ar.noSpread", label = "No spread", default = false })
		st:toggle({ id = "ar.noRecoil", label = "No recoil", default = false })
	end })

	hub:page({ id = "move", title = "Movement", icon = "user", build = function(page)
		local m = page:section({ title = "Movement", icon = "footprints" })
		m:toggle({ id = "ar.fly", label = "Fly", default = false })
		m:slider({ id = "ar.flySpeed", label = "Fly speed", min = 10, max = 150, step = 5, default = 50 })
		m:toggle({ id = "ar.forceWalk", label = "Force walkspeed", default = false })
		m:slider({ id = "ar.walkSpeed", label = "Walk speed", min = 16, max = 100, step = 1, default = 16 })
		m:toggle({ id = "ar.infJump", label = "Infinite jump", default = false })
		m:toggle({ id = "ar.noclip", label = "Noclip", default = false })
		local aa = page:section({ title = "Anti-aim", icon = "rotate-cw" })
		aa:toggle({ id = "ar.antiAim", label = "Anti-aim (spin)", default = false })
		aa:slider({ id = "ar.spinSpeed", label = "Spin speed", min = 1, max = 40, step = 1, default = 10 })
		local pk = page:section({ title = "Pickup TP", icon = "gift" })
		pk:toggle({ id = "ar.pickupTp", label = "Pickup teleport", default = false })
		pk:segmented({ id = "ar.pickupFilter", label = "Filter", options = {{"Both","Both"},{"Health","Health"},{"Ammo","Ammo"}}, default = "Both" })
	end })

	hub:page({ id = "visuals", title = "Visuals", icon = "eye", build = function(page)
		local e = page:section({ title = "Player ESP", icon = "scan" })
		e:toggle({ id = "ar.esp", label = "ESP", default = true })
		e:toggle({ id = "ar.espName", label = "Names", default = true })
		e:toggle({ id = "ar.espBox", label = "Boxes", default = true })
		e:toggle({ id = "ar.espChams", label = "Chams", default = false })
		local we = page:section({ title = "World ESP", icon = "map" })
		we:toggle({ id = "ar.espAmmo", label = "Ammo ESP", default = false })
		we:toggle({ id = "ar.espHp", label = "Health ESP", default = false })
	end })

	hub:page({ id = "world", title = "World", icon = "globe", build = function(page)
		local l = page:section({ title = "Lighting", icon = "sun" })
		l:toggle({ id = "ar.fullbright", label = "Full bright", default = false })
		l:toggle({ id = "ar.noFog", label = "No fog", default = false })
		l:toggle({ id = "ar.noShadows", label = "No shadows", default = false })
		l:toggle({ id = "ar.xray", label = "X-Ray", default = false })
		local c = page:section({ title = "Camera", icon = "camera" })
		c:toggle({ id = "ar.fovOverride", label = "FOV override", default = false })
		c:slider({ id = "ar.fovValue", label = "FOV", min = 40, max = 120, step = 1, default = 70 })
		local p = page:section({ title = "Performance", icon = "gauge" })
		p:toggle({ id = "ar.antiLag", label = "Anti-lag", default = false })
		p:toggle({ id = "ar.fpsBoost", label = "FPS boost", default = false })
		local g = page:section({ title = "Game speed", icon = "timer" })
		g:slider({ id = "ar.timeScale", label = "Time scale", min = 0.5, max = 12, step = 0.5, default = 1 })
	end })

	hub:page({ id = "skins", title = "Skins", icon = "palette", build = function(page)
		local a = page:section({ title = "Arm skin", icon = "hand" })
		a:toggle({ id = "ar.armSkin", label = "Enable arm skin", default = false })
		a:segmented({ id = "ar.armMat", label = "Material", options = {{"Plastic","Plastic"},{"ForceField","ForceField"},{"Wood","Wood"},{"Grass","Grass"}}, default = "Plastic" })
		local g = page:section({ title = "Gun skin", icon = "crosshair" })
		g:toggle({ id = "ar.gunSkin", label = "Enable gun skin", default = false })
		g:segmented({ id = "ar.gunMat", label = "Material", options = {{"Plastic","Plastic"},{"ForceField","ForceField"},{"Wood","Wood"},{"Grass","Grass"}}, default = "Plastic" })
		local r = page:section({ title = "Rainbow", icon = "sparkles" })
		r:toggle({ id = "ar.rainbowWave", label = "Rainbow (wave)", default = false })
		r:toggle({ id = "ar.rainbowPulse", label = "Rainbow (pulse)", default = false })
	end })

	hub:page({ id = "misc", title = "Misc", icon = "puzzle", build = function(page)
		local s = page:section({ title = "Profile spoof", icon = "user" })
		s:toggle({ id = "ar.spoofLevel", label = "Spoof level / stats", default = false })
		s:toggle({ id = "ar.spoofName", label = "Spoof name (client UI)", default = false })
		local b = page:section({ title = "Chat badges", icon = "badge" })
		b:toggle({ id = "ar.badgeChad", label = "Chad badge", default = false })
		b:toggle({ id = "ar.badgeVIP", label = "VIP badge", default = false })
		b:toggle({ id = "ar.badgeOldVIP", label = "Old VIP badge", default = false })
		b:toggle({ id = "ar.badgeRomin", label = "Romin badge", default = false })
		b:toggle({ id = "ar.badgeAdmin", label = "Admin badge", default = false })
	end })
end

B.game({
	id = "arsenal",
	name = "Arsenal",
	tagline = "Full combat suite.",
	places = { 286090429 },
	universes = { 111958650 },
	names = { "arsenal" },
	icon = "crosshair",
	universal = { "visuals" },
	tabs = tabs,
})
print("[Ryzen] Arsenal registered (full)")
end

