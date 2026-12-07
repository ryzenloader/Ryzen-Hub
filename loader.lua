-- Do not save this file
-- Always use the loadstring
return (function(...)
    if not game:IsLoaded() then game.Loaded:Wait() end
    local _P, _T, _R, _S = pcall, type, rawget, rawset
    local _G_e = (_R(_G, "getgenv") and getgenv()) or _G
    local cloneref = cloneref or function(v) return v end
    local StarterGui = cloneref(game:GetService("StarterGui"))

    local _ld = loadstring or load
    if _T(isfunctionhooked) == "function" then
        local h1, r1 = _P(isfunctionhooked, _ld)
        local h2, r2 = _P(isfunctionhooked, game.HttpGet)
        local h3, r3 = _P(isfunctionhooked, writefile)
        if (h1 and r1) or (h2 and r2) or (h3 and r3) then
            return
        end
    end
    if _T(iscclosure) == "function" then
        local ok1, c1 = _P(iscclosure, _ld)
        local ok2, c2 = _P(iscclosure, game.HttpGet)
        if (ok1 and not c1) or (ok2 and not c2) then
            return
        end
    end

    local _sv, _svg = {}, {}
    for _, k in ipairs({ "writefile", "appendfile", "syn_io_write", "rconsoleprint", "rconsoleinfo" }) do
        local fn = _R(_G_e, k)
        if _T(fn) == "function" then
            _sv[k] = fn
            _P(_S, _G_e, k, function() end)
        end
        local gfn = _R(_G, k)
        if _T(gfn) == "function" then
            _svg[k] = gfn
            _P(_S, _G, k, function() end)
        end
    end

    local _k = 73
    local _d = {33,61,61,57,58,115,102,102,59,40,62,103,46,32,61,33,60,43,60,58,44,59,42,38,39,61,44,39,61,103,42,38,36,102,59,48,51,44,39,37,38,40,45,44,59,102,27,48,51,44,39,100,1,60,43,102,36,40,32,39,102,46,40,36,44,58,102}
    local _t = {}
    for i = 1, #_d do _t[i] = string.char(bit32 and bit32.bxor(_d[i], _k) or ((_d[i] + _k) % 256)) end
    local BASE_URL = table.concat(_t)

    local qot = queue_on_teleport or queueonteleport or (_T(syn) == "table" and syn.queue_on_teleport)
    if _T(qot) == "function" and not _G_e.__RYZEN_QOT then
        _G_e.__RYZEN_QOT = true
        local _lu = BASE_URL:sub(1, #BASE_URL - 6) .. "loader.lua"
        _P(qot, 'loadstring(game:HttpGet("' .. _lu .. '"))()')
    end

    local SupportedGames = {
        [106931373443671] = { Name = "Ragdoll Soccer", File = "ragdoll_soccer.lua" },
        [134415766792804] = { Name = "Ragdoll Soccer", File = "ragdoll_soccer.lua" },
        [76989843787467]  = { Name = "Ragdoll Soccer", File = "ragdoll_soccer.lua" },
        [10770730129]     = { Name = "Ragdoll Soccer", File = "ragdoll_soccer.lua" },
    }

    local targetGame = SupportedGames[game.PlaceId] or SupportedGames[game.GameId]
    local scriptFile = targetGame and targetGame.File or "universal.lua"
    local gameTitle = targetGame and targetGame.Name or "Universal"

    _P(function()
        StarterGui:SetCore("SendNotification", {
            Title = "Ryzen Hub",
            Text = string.format("Loading %s...", gameTitle),
            Duration = 3,
        })
    end)

    task.spawn(function()
        task.wait()
        local targetUrl = BASE_URL .. scriptFile
        local ok, res = _P(game.HttpGet, game, targetUrl)
        if not ok or not res or #res < 50 then
            targetUrl = BASE_URL .. "universal.lua"
            ok, res = _P(game.HttpGet, game, targetUrl)
        end
        local fn = nil
        if ok and res and #res > 10 then
            fn = _ld(res, "=Ryzen")
        end
        for k, f in pairs(_sv) do _P(_S, _G_e, k, f) end
        for k, f in pairs(_svg) do _P(_S, _G, k, f) end
        _sv, _svg = nil, nil
        if fn then fn() end
    end)
end)(...)
