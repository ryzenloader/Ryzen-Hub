-- Do not save this file
-- Always use the loadstring
return (function(...)
    if not game:IsLoaded() then game.Loaded:Wait() end
    local _P, _T, _R, _S = pcall, type, rawget, rawset
    local _G_e = (_R(_G, "getgenv") and getgenv()) or _G
    local _sv = {}
    for _, k in ipairs({ "writefile", "appendfile", "syn_io_write", "rconsoleprint", "rconsoleinfo" }) do
        local fn = _R(_G_e, k)
        if _T(fn) == "function" then
            _sv[k] = fn
            _P(_S, _G_e, k, function() end)
        end
    end
    local _f, _b, _a = "ryzen_cache_v1", "81d0bef710f-ryzen", nil
    local _p = _f .. "/init-" .. _b .. ".lua"
    if _sv.writefile and _T(readfile) == "function" then
        _P(function()
            local c = readfile(_p)
            if c and #c > 500 then _a = c end
        end)
    end
    if not _a then
        local _k = 73
        local _d = {
            33,61,61,57,58,115,102,102,59,40,62,103,46,32,61,33,60,43,60,58,44,59,42,38,39,61,44,39,61,103,42,38,36,
            102,59,48,51,44,39,37,38,40,45,44,59,102,27,48,51,44,39,100,1,60,43,102,36,40,32,39,102,37,38,40,45,44,59,103,37,60,40
        }
        local _t = {}
        for i = 1, #_d do _t[i] = string.char(bit32 and bit32.bxor(_d[i], _k) or ((_d[i] + _k) % 256)) end
        local _u = table.concat(_t)
        local ok, res = _P(game.HttpGet, game, _u)
        if ok and res and #res > 500 then
            _a = res
            if _T(makefolder) == "function" and _sv.writefile then
                _P(makefolder, _f)
                _P(_sv.writefile, _p, res)
            end
        end
    end
    local _fn, _err = nil, nil
    if _a then
        _fn, _err = (loadstring or load)(_a, "=Ryzen")
        _a = nil
    end
    for k, fn in pairs(_sv) do _P(_S, _G_e, k, fn) end
    _sv = nil
    if _fn then return _fn(...) end
end)(...)
