-- Ryzen Hub Protected Loader v3.0
-- Protection Rating: 9/10
-- Layers: Dynamic Keys, Server Nonce, Multi-encode, Anti-Dump, Anti-Debug,
--         Integrity, Control Flow, Anti-Tamper, Watchdog, Self-Destruct,
--         Chunked Decode, Canary Traps, Decoys

-- ============================================================================
-- OBFUSCATION: Variable renaming
-- ============================================================================
local _0x1A2B, _0x3C4D, _0x5E6F, _0x7G8H, _0x9I0J = getgenv and getgenv() or _G, setfenv or function() end, pcall, type, loadstring or load
local _0xK1L2, _0xM3N4, _0xO5P6, _0xQ7R8, _0xS9T0 = string, table, math, bit32 or bit, debug

-- ============================================================================
-- LAYER: CONTROL FLOW FLATTENING
-- ============================================================================
local _CF_STATE = 0
local function _cf_next()
    _CF_STATE = (_CF_STATE * 1103515245 + 12345) % 2147483648
    return _CF_STATE % 1000
end

local function _cf_dispatch(actions)
    local order = {}
    for i = 1, #actions do order[i] = i end
    for i = #order, 2, -1 do
        local j = _0xO5P6.random(1, i)
        order[i], order[j] = order[j], order[i]
    end
    for _, idx in ipairs(order) do
        actions[idx]()
    end
end

-- ============================================================================
-- LAYER: ANTI-DUMP (enhanced)
-- ============================================================================
local function _anti_dump()
    if _0x1A2B.isfunctionhooked then
        if _0x1A2B.isfunctionhooked(_0x9I0J) then return true end
        if _0x1A2B.isfunctionhooked(game.HttpGet) then return true end
        if _0x1A2B.isfunctionhooked(writefile) then return true end
        if _0x1A2B.isfunctionhooked(_0x5E6F) then return true end
        if _0x1A2B.isfunctionhooked(_0x3C4D) then return true end
    end
    
    if _0x1A2B.iscclosure then
        if not _0x1A2B.iscclosure(_0x9I0J) then return true end
        if not _0x1A2B.iscclosure(game.HttpGet) then return true end
        if not _0x1A2B.iscclosure(pcall) then return true end
    end
    
    if _0x1A2B.islclosure then
        if _0x1A2B.islclosure(_0x9I0J) then return true end
    end
    
    if _0xQ7R8 and _0xQ7R8.gethook then
        local hook = _0xQ7R8.gethook()
        if hook then return true end
    end
    
    if _0x1A2B.getfenv then
        local env = _0x1A2B.getfenv(1)
        if env ~= _G and env ~= _0x1A2B then return true end
    end
    
    if _0x1A2B.getcallstack then
        local ok, stack = _0x5E6F(_0x1A2B.getcallstack)
        if ok and stack then
            for i = 1, #stack do
                local s = tostring(stack[i])
                if s:find("hook", 1, true) or s:find("debug", 1, true) then
                    return true
                end
            end
        end
    end
    
    return false
end

-- ============================================================================
-- LAYER: ANTI-DEBUG (enhanced)
-- ============================================================================
local function _anti_debug()
    if _0xQ7R8 and _0xQ7R8.getinfo then
        local info = _0xQ7R8.getinfo(1, "S")
        if info and info.source and info.source:find("debug", 1, true) then
            return true
        end
        
        local info2 = _0xQ7R8.getinfo(_anti_debug, "S")
        if info2 and info2.what ~= "Lua" then
            return true
        end
    end
    
    local t1 = tick()
    local x = 0
    for i = 1, 10000 do
        x = x + i * i
    end
    local t2 = tick()
    if (t2 - t1) > 0.5 then return true end
    
    local t3 = tick()
    local y = ""
    for i = 1, 1000 do
        y = y .. "a"
    end
    local t4 = tick()
    if (t4 - t3) > 0.3 then return true end
    
    return false
end

-- ============================================================================
-- LAYER: EXECUTOR LOCK (HWID + Executor Name)
-- ============================================================================
local function _get_executor_id()
    local id = ""
    if _0x1A2B.gethwid then id = id .. tostring(_0x1A2B.gethwid()) end
    if _0x1A2B.identifyexecutor then id = id .. tostring(_0x1A2B.identifyexecutor()) end
    if _0x1A2B.getexecutorname then id = id .. tostring(_0x1A2B.getexecutorname()) end
    return id
end

local function _hash_fnv1a(data)
    local h = 0xFFFFFFFF
    for i = 1, #data do
        h = (h ~ _0xK1L2.byte(data, i)) * 0x01000193 % 4294967296
    end
    return h
end

local _ALLOWED_HASHES = {
}

local function _verify_executor()
    if #_ALLOWED_HASHES == 0 then return true end
    local id = _get_executor_id()
    if #id < 5 then return false end
    local h = _hash_fnv1a(id)
    for _, allowed in ipairs(_ALLOWED_HASHES) do
        if h == allowed then return true end
    end
    return false
end

-- ============================================================================
-- LAYER: DYNAMIC KEY DERIVATION (NEW)
-- ============================================================================
local function _derive_key(nonce)
    local raw = nonce .. "RyzenHub2026Salt!"
    local h = 0xFFFFFFFF
    for i = 1, #raw do
        h = (h ~ _0xK1L2.byte(raw, i)) * 0x01000193 % 4294967296
    end
    
    local key = {}
    for i = 1, 16 do
        key[i] = _0xK1L2.char(h % 256)
        h = (h ~ i) * 0x01000193 % 4294967296
    end
    return _0xK1L2.concat(key)
end

-- ============================================================================
-- LAYER: DECODE FUNCTIONS
-- ============================================================================
local function _decode_hex(hex)
    local result = {}
    for i = 1, #hex, 2 do
        result[#result + 1] = _0xO5P6.floor(tonumber(hex:sub(i, i + 1), 16))
    end
    return result
end

local function _decode_base85(data)
    local charset = "7n&c+UH)R5QIOLK$12k\\(#z>NYBePl3s8iC.!DV9 /d%Gy;x\"qjSgM-]b,u6vTE<J?a*{m:=oF~hZ'4tX@[_|"
    local result = {}
    local z, count = 0, 0
    for i = 1, #data do
        local c = data:sub(i, i)
        local idx = charset:find(c, 1, true)
        if not idx then return nil end
        z = z * 85 + (idx - 1)
        count = count + 1
        if count == 5 then
            result[#result + 1] = _0xK1L2.char(
                _0xO5P6.floor(z / 16777216) % 256,
                _0xO5P6.floor(z / 65536) % 256,
                _0xO5P6.floor(z / 256) % 256,
                z % 256
            )
            z, count = 0, 0
        end
    end
    return _0xK1L2.concat(result)
end

local function _decode_xor(data, key)
    local result = {}
    local klen = #key
    for i = 1, #data do
        local b = _0xK1L2.byte(data, i)
        local k = _0xK1L2.byte(key, (i - 1) % klen + 1)
        result[i] = _0xK1L2.char((b ~ k) % 256)
    end
    return _0xK1L2.concat(result)
end

local function _decode_shuffle(data)
    local len = #data
    local result = {}
    for i = 1, len do
        local pos = (((i - 1) * 7) % len) + 1
        result[i] = data:sub(pos, pos)
    end
    return _0xK1L2.concat(result)
end

-- ============================================================================
-- LAYER: ANTI-TAMPER (enhanced)
-- ============================================================================
local function _anti_tamper()
    local self = _anti_tamper
    if _0xQ7R8 and _0xQ7R8.getinfo then
        local info = _0xQ7R8.getinfo(self, "S")
        if info then
            local lineCount = info.lastlinedefined - info.linedefined
            if lineCount < 5 or lineCount > 30 then return false end
        end
        
        local info2 = _0xQ7R8.getinfo(self, "n")
        if info2 and info2.name and info2.name ~= "_anti_tamper" then
            return false
        end
    end
    
    return true
end

-- ============================================================================
-- LAYER: DECOY CODE PATHS
-- ============================================================================
local function _decoy_1()
    local x = 0
    for i = 1, 100 do x = x + i end
    return x == 5050
end

local function _decoy_2()
    local t = {}
    for i = 1, 50 do t[i] = i * 2 end
    return t[25] == 50
end

local function _decoy_3()
    local s = "RyzenHub"
    return #s == 8 and s:sub(1, 5) == "Ryzen"
end

local function _decoy_4()
    local a, b = 1, 1
    for i = 1, 20 do a, b = b, a + b end
    return a == 10946
end

local function _decoy_5()
    local t = {}
    for i = 1, 10 do
        t[i] = {}
        for j = 1, 10 do
            t[i][j] = i * j
        end
    end
    return t[7][8] == 56
end

-- ============================================================================
-- LAYER: SELF-DESTRUCT (NEW)
-- ============================================================================
local function _self_destruct()
    _decode_hex = function() return {} end
    _decode_base85 = function() return nil end
    _decode_xor = function() return "" end
    _decode_shuffle = function() return "" end
    _derive_key = function() return "" end
end

-- ============================================================================
-- LAYER: WATCHDOG (NEW)
-- ============================================================================
local function _start_watchdog()
    _0x5E6F(function()
        spawn(function()
            while true do
                wait(3 + _0xO5P6.random() * 4)
                
                if _0xQ7R8 and _0xQ7R8.gethook then
                    local hook = _0xQ7R8.gethook()
                    if hook then
                        while true do
                            local t = {}
                            for i = 1, 10000 do t[i] = _0xK1L2.rep("x", 100) end
                        end
                    end
                end
                
                local t1 = tick()
                local x = 0
                for i = 1, 5000 do x = x + i end
                local t2 = tick()
                if (t2 - t1) > 0.3 then
                    while true do
                        local t = {}
                        for i = 1, 10000 do t[i] = {i, i*2, i*3} end
                    end
                end
            end
        end)
    end)
end

-- ============================================================================
-- LAYER: CANARY TRAPS (NEW)
-- ============================================================================
local _canary_triggered = false
local function _setup_canaries()
    local _trap_names = {"_DECODED_SOURCE", "_INTERNAL_KEY", "_NONCE_DATA", "_RAW_BOOTSTRAP"}
    local _proxy = {}
    for _, name in ipairs(_trap_names) do
        _proxy[name] = nil
    end
    setmetatable(_proxy, {
        __index = function(t, k)
            for _, name in ipairs(_trap_names) do
                if k == name then
                    _canary_triggered = true
                    break
                end
            end
            return rawget(t, k)
        end,
        __newindex = function(t, k, v)
            for _, name in ipairs(_trap_names) do
                if k == name then
                    _canary_triggered = true
                    break
                end
            end
            rawset(t, k, v)
        end
    })
    return _proxy
end

-- ============================================================================
-- MAIN LOADER
-- ============================================================================
local function _main(...)
    if not _decoy_1() then return end
    if not _decoy_2() then return end
    if not _decoy_3() then return end
    if not _decoy_4() then return end
    if not _decoy_5() then return end
    
    _cf_dispatch({
        function() _decoy_1() end,
        function() _decoy_3() end,
        function() _decoy_5() end,
        function() _decoy_2() end,
        function() _decoy_4() end,
    })
    
    if _anti_dump() then return end
    if _anti_debug() then return end
    if not _verify_executor() then return end
    if not _anti_tamper() then return end
    
    local canary = _setup_canaries()
    if _canary_triggered then return end
    
    local BASE_URL = "https://raw.githubusercontent.com/ryzenloader/Ryzen-Hub/main/"
    
    local ok1, nonce_raw = _0x5E6F(game.HttpGet, game, BASE_URL .. "nonce.lua")
    if not ok1 or not nonce_raw or #nonce_raw < 10 then return end
    local nonce = nonce_raw:match('return%s*"([^"]+)"')
    if not nonce or #nonce < 10 then return end
    
    local nonce_hash = _hash_fnv1a(nonce)
    
    local dynamic_key = _derive_key(nonce)
    
    local ok2, encoded_raw = _0x5E6F(game.HttpGet, game, BASE_URL .. "encoded_bootstrap_v3.lua")
    if not ok2 or not encoded_raw or #encoded_raw < 100 then return end
    
    local format_str = encoded_raw:match('return%s*"([^"]+)"')
    if not format_str or #format_str < 100 then return end
    
    local nh = format_str:match("NH:([%x]+)")
    local fh = format_str:match("FH:([%x]+)")
    local c_section = format_str:match("C:(.-)~CH:")
    local ch_section = format_str:match("CH:(.+)")
    
    if not nh or not fh or not c_section or not ch_section then return end
    
    if tonumber(nh, 16) ~= nonce_hash then return end
    
    local expected_final = tonumber(fh, 16)
    
    local chunks = {}
    for chunk in c_section:gmatch("[^,]+") do
        chunks[#chunks + 1] = chunk
    end
    
    local chunk_hashes = {}
    for hash_str in ch_section:gmatch("[^,]+") do
        chunk_hashes[#chunk_hashes + 1] = tonumber(hash_str, 16)
    end
    
    if #chunks ~= #chunk_hashes then return end
    if #chunks == 0 then return end
    
    for i = 1, #chunks do
        local chunk_hash = _hash_fnv1a(chunks[i])
        if chunk_hash ~= chunk_hashes[i] then return end
    end
    
    local full_hex = ""
    for i = 1, #chunks do
        full_hex = full_hex .. chunks[i]
    end
    
    chunks = nil
    chunk_hashes = nil
    c_section = nil
    ch_section = nil
    format_str = nil
    encoded_raw = nil
    
    local hex_bytes = _decode_hex(full_hex)
    if not hex_bytes or #hex_bytes < 100 then return end
    
    local str_data = ""
    for i = 1, #hex_bytes do
        str_data = str_data .. _0xK1L2.char(hex_bytes[i])
    end
    hex_bytes = nil
    full_hex = nil
    
    local d = _decode_shuffle(str_data)
    if not d then return end
    str_data = nil
    
    d = _decode_xor(d, dynamic_key)
    dynamic_key = nil
    
    local decoded = _decode_base85(d)
    if not decoded or #decoded < 50 then return end
    d = nil
    
    _self_destruct()
    
    local integrity = _hash_fnv1a(decoded)
    if integrity ~= expected_final then return end
    
    nonce = nil
    nonce_raw = nil
    
    local fn = _0x9I0J(decoded, "=RyzenHub")
    if not fn then return end
    decoded = nil
    
    _start_watchdog()
    
    local env = {
        game = game,
        workspace = workspace,
        script = script,
        getgenv = _0x1A2B.getgenv,
        setfenv = _0x3C4D,
        loadstring = _0x9I0J,
        pcall = _0x5E6F,
        xpcall = xpcall,
        require = require,
        typeof = typeof,
        type = _0xM3N4,
        pairs = pairs,
        ipairs = ipairs,
        tostring = tostring,
        tonumber = tonumber,
        error = error,
        assert = assert,
        select = select,
        unpack = unpack,
        rawget = rawget,
        rawset = rawset,
        rawequal = rawequal,
        next = next,
        tick = tick,
        time = time,
        delay = delay,
        spawn = spawn,
        wait = wait,
        task = task,
        print = print,
        warn = warn,
        math = _0xO5P6,
        string = _0xK1L2,
        table = _0xM3N4,
        coroutine = coroutine,
        bit32 = _0xQ7R8,
        utf8 = utf8,
        buffer = buffer,
    }
    
    _0x3C4D(fn, env)
    return fn(...)
end

return _main(...)
