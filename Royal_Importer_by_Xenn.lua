--[[
    ROYAL IMPORTER by Xenn
    Impor file RBXM / RBXL dari link GitHub  |  TANPA BATAS IMPOR
    Cara pakai: tempel link GitHub (blob / raw) -> tekan IMPOR SEKARANG
]]

local Players      = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UIS          = game:GetService("UserInputService")
local RunService   = game:GetService("RunService")
local LP           = Players.LocalPlayer

-- =====================================================================
--  PARSER RBXM / RBXL (biner)
-- =====================================================================
local band, rshift = bit32.band, bit32.rshift
local sbyte, schar, ssub = string.byte, string.char, string.sub
local unpackf = table.unpack or unpack

local function lz4(src)
    local out, o, i, n = {}, 0, 1, #src
    while i <= n do
        local token = sbyte(src, i); i = i + 1
        local lit = rshift(token, 4)
        if lit == 15 then
            local b
            repeat b = sbyte(src, i); i = i + 1; lit = lit + b until b ~= 255
        end
        for k = 1, lit do out[o + k] = sbyte(src, i + k - 1) end
        o = o + lit; i = i + lit
        if i > n then break end
        local off = sbyte(src, i) + sbyte(src, i + 1) * 256; i = i + 2
        local ml = band(token, 15)
        if ml == 15 then
            local b
            repeat b = sbyte(src, i); i = i + 1; ml = ml + b until b ~= 255
        end
        ml = ml + 4
        local st = o - off
        for k = 1, ml do out[o + k] = out[st + k] end
        o = o + ml
    end
    local parts = {}
    for a = 1, o, 4096 do
        parts[#parts + 1] = schar(unpackf(out, a, math.min(a + 4095, o)))
    end
    return table.concat(parts)
end

local function u32(s, p) return (string.unpack("<I4", s, p)) end
local function f32(s, p) return (string.unpack("<f", s, p)) end
local function zz(v) if v % 2 == 0 then return v / 2 else return -(v + 1) / 2 end end

local function deint(s, p, n)
    local r = {}
    for i = 0, n - 1 do
        r[i + 1] = ((sbyte(s, p + i) * 256 + sbyte(s, p + n + i)) * 256 + sbyte(s, p + 2 * n + i)) * 256 + sbyte(s, p + 3 * n + i)
    end
    return r, p + 4 * n
end
local function ints(s, p, n)
    local r; r, p = deint(s, p, n)
    for i = 1, n do r[i] = zz(r[i]) end
    return r, p
end
local function rf(v)
    local bit = v % 2
    local x = (v - bit) / 2 + bit * 2147483648
    return (string.unpack("<f", string.pack("<I4", x)))
end
local function floats(s, p, n)
    local r; r, p = deint(s, p, n)
    for i = 1, n do r[i] = rf(r[i]) end
    return r, p
end
local function accum(t)
    local a = 0
    for i = 1, #t do a = a + t[i]; t[i] = a end
    return t
end
local function str(s, p)
    local l = u32(s, p)
    return ssub(s, p + 4, p + 3 + l), p + 4 + l
end

local ROT = {
    [0x02] = {1,0,0, 0,1,0, 0,0,1},   [0x03] = {1,0,0, 0,0,-1, 0,1,0},
    [0x05] = {1,0,0, 0,-1,0, 0,0,-1}, [0x06] = {1,0,0, 0,0,1, 0,-1,0},
    [0x07] = {0,1,0, 1,0,0, 0,0,-1},  [0x09] = {0,0,1, 1,0,0, 0,1,0},
    [0x0a] = {0,-1,0, 1,0,0, 0,0,1},  [0x0c] = {0,0,-1, 1,0,0, 0,-1,0},
    [0x0d] = {0,1,0, 0,0,1, 1,0,0},   [0x0e] = {0,0,-1, 0,1,0, 1,0,0},
    [0x10] = {0,-1,0, 0,0,-1, 1,0,0}, [0x11] = {0,0,1, 0,-1,0, 1,0,0},
    [0x14] = {-1,0,0, 0,1,0, 0,0,-1}, [0x15] = {-1,0,0, 0,0,1, 0,1,0},
    [0x17] = {-1,0,0, 0,-1,0, 0,0,1}, [0x18] = {-1,0,0, 0,0,-1, 0,-1,0},
    [0x19] = {0,1,0, -1,0,0, 0,0,1},  [0x1b] = {0,0,-1, -1,0,0, 0,1,0},
    [0x1c] = {0,-1,0, -1,0,0, 0,0,-1},[0x1e] = {0,0,1, -1,0,0, 0,-1,0},
    [0x1f] = {0,1,0, 0,0,-1, -1,0,0}, [0x20] = {0,0,1, 0,1,0, -1,0,0},
    [0x22] = {0,-1,0, 0,0,1, -1,0,0}, [0x23] = {0,0,-1, 0,-1,0, -1,0,0},
}

local function readValues(ty, s, p, n)
    local v = {}
    if ty == 1 then
        for i = 1, n do local sv; sv, p = str(s, p); v[i] = sv end
    elseif ty == 2 then
        for i = 1, n do v[i] = sbyte(s, p + i - 1) == 1 end
    elseif ty == 3 then
        v = ints(s, p, n)
    elseif ty == 4 then
        v = floats(s, p, n)
    elseif ty == 5 then
        for i = 1, n do v[i] = (string.unpack("<d", s, p + (i - 1) * 8)) end
    elseif ty == 6 then
        local a, b; a, p = floats(s, p, n); b = ints(s, p, n)
        for i = 1, n do v[i] = UDim.new(a[i], b[i]) end
    elseif ty == 7 then
        local sx, sy, ox, oy
        sx, p = floats(s, p, n); sy, p = floats(s, p, n)
        ox, p = ints(s, p, n); oy = ints(s, p, n)
        for i = 1, n do v[i] = UDim2.new(sx[i], ox[i], sy[i], oy[i]) end
    elseif ty == 11 then
        local r = deint(s, p, n)
        for i = 1, n do v[i] = BrickColor.new(r[i]) end
    elseif ty == 12 then
        local r, g, b
        r, p = floats(s, p, n); g, p = floats(s, p, n); b = floats(s, p, n)
        for i = 1, n do v[i] = Color3.new(r[i], g[i], b[i]) end
    elseif ty == 13 then
        local x, y; x, p = floats(s, p, n); y = floats(s, p, n)
        for i = 1, n do v[i] = Vector2.new(x[i], y[i]) end
    elseif ty == 14 then
        local x, y, z
        x, p = floats(s, p, n); y, p = floats(s, p, n); z = floats(s, p, n)
        for i = 1, n do v[i] = Vector3.new(x[i], y[i], z[i]) end
    elseif ty == 16 then
        local rots = {}
        for i = 1, n do
            local id = sbyte(s, p); p = p + 1
            if id == 0 then
                local m = {}
                for k = 1, 9 do m[k] = f32(s, p + (k - 1) * 4) end
                p = p + 36; rots[i] = m
            else
                rots[i] = ROT[id]
            end
        end
        local x, y, z
        x, p = floats(s, p, n); y, p = floats(s, p, n); z = floats(s, p, n)
        for i = 1, n do
            local m = rots[i] or ROT[0x02]
            v[i] = CFrame.new(x[i], y[i], z[i], m[1], m[2], m[3], m[4], m[5], m[6], m[7], m[8], m[9])
        end
    elseif ty == 18 then
        v = deint(s, p, n)
    elseif ty == 19 then
        v = accum(ints(s, p, n))
    elseif ty == 21 then
        for i = 1, n do
            local c = u32(s, p); p = p + 4
            local kp = {}
            for k = 1, c do
                kp[k] = NumberSequenceKeypoint.new(f32(s, p), f32(s, p + 4), f32(s, p + 8)); p = p + 12
            end
            v[i] = NumberSequence.new(kp)
        end
    elseif ty == 22 then
        for i = 1, n do
            local c = u32(s, p); p = p + 4
            local kp = {}
            for k = 1, c do
                kp[k] = ColorSequenceKeypoint.new(f32(s, p), Color3.new(f32(s, p + 4), f32(s, p + 8), f32(s, p + 12))); p = p + 20
            end
            v[i] = ColorSequence.new(kp)
        end
    elseif ty == 23 then
        for i = 1, n do v[i] = NumberRange.new(f32(s, p), f32(s, p + 4)); p = p + 8 end
    elseif ty == 25 then
        for i = 1, n do
            local custom = sbyte(s, p); p = p + 1
            if custom == 1 then
                v[i] = PhysicalProperties.new(f32(s, p), f32(s, p + 4), f32(s, p + 8), f32(s, p + 12), f32(s, p + 16))
                p = p + 20
            else
                v[i] = false
            end
        end
    elseif ty == 26 then
        local r, g, b = {}, {}, {}
        for i = 1, n do r[i] = sbyte(s, p + i - 1) end; p = p + n
        for i = 1, n do g[i] = sbyte(s, p + i - 1) end; p = p + n
        for i = 1, n do b[i] = sbyte(s, p + i - 1) end
        for i = 1, n do v[i] = Color3.fromRGB(r[i], g[i], b[i]) end
    else
        return nil
    end
    return v
end

local MAP  = { Color3uint8 = "Color", CoordinateFrame = "CFrame", size = "Size" }
local SKIP = { Tags = 1, AttributesSerialize = 1, SourceAssetId = 1, UniqueId = 1, HistoryId = 1 }
local SKIPCLASS = { Camera = 1, Terrain = 1 }
local ENUMCACHE = {}

local function setp(o, k, v) o[k] = v end
local function setEnum(o, k, num)
    local cur = o[k]
    if typeof(cur) ~= "EnumItem" then return end
    local et = cur.EnumType
    local c = ENUMCACHE[et]
    if not c then
        c = {}
        for _, it in ipairs(et:GetEnumItems()) do c[it.Value] = it end
        ENUMCACHE[et] = c
    end
    if c[num] then o[k] = c[num] end
end

local function parse(data, status)
    assert(ssub(data, 1, 8) == "<roblox!", "Bukan file RBXM/RBXL biner (format XML belum didukung)")
    local pos = 33
    local classes, inst, isSvc, pend, parents = {}, {}, {}, {}, {}
    local work = 0
    local function tick()
        work = work + 1
        if work % 3000 == 0 then task.wait() end
    end

    while pos <= #data do
        local nm = ssub(data, pos, pos + 3):match("^%a+")
        local clen, ulen = u32(data, pos + 4), u32(data, pos + 8)
        pos = pos + 16
        local body
        if clen == 0 then
            body = ssub(data, pos, pos + ulen - 1); pos = pos + ulen
        else
            body = lz4(ssub(data, pos, pos + clen - 1)); pos = pos + clen
        end

        if nm == "INST" then
            local cid = u32(body, 1)
            local cname, p = str(body, 5)
            local hasSvc = sbyte(body, p)
            local n = u32(body, p + 1); p = p + 5
            local rl; rl, p = ints(body, p, n); accum(rl)
            classes[cid] = { name = cname, refs = rl }
            for i = 1, n do
                local ref, o = rl[i], nil
                if hasSvc == 1 and sbyte(body, p + i - 1) == 1 then
                    isSvc[ref] = true
                    pcall(function() o = game:GetService(cname) end)
                elseif not SKIPCLASS[cname] then
                    pcall(function() o = Instance.new(cname) end)
                end
                inst[ref] = o
                tick()
            end
            status("Membuat instance: " .. cname)

        elseif nm == "PROP" then
            local cid = u32(body, 1)
            local pname, p = str(body, 5)
            local ty = sbyte(body, p); p = p + 1
            local cl = classes[cid]
            pname = MAP[pname] or pname
            if cl and not SKIP[pname] then
                local n = #cl.refs
                local ok, vals = pcall(readValues, ty, body, p, n)
                if ok and vals then
                    for i = 1, n do
                        local ref = cl.refs[i]
                        local o, val = inst[ref], vals[i]
                        if o and not isSvc[ref] and val ~= nil and val ~= false then
                            if ty == 19 then
                                if val >= 0 then pend[#pend + 1] = { o, pname, val } end
                            elseif ty == 18 then
                                pcall(setEnum, o, pname, val)
                            else
                                pcall(setp, o, pname, val)
                            end
                            tick()
                        end
                    end
                end
            end

        elseif nm == "PRNT" then
            local n = u32(body, 2)
            local p = 6
            local ch, pa
            ch, p = ints(body, p, n); pa = ints(body, p, n)
            accum(ch); accum(pa)
            for i = 1, n do parents[#parents + 1] = { ch[i], pa[i] } end

        elseif nm == "END" then
            break
        end
    end

    status("Menyusun hierarki...")
    local roots, later, hasService = {}, {}, false
    for _, pr in ipairs(parents) do
        local cref, pref = pr[1], pr[2]
        local c = inst[cref]
        if c and not isSvc[cref] then
            if pref == -1 then
                roots[#roots + 1] = c
            else
                local po = inst[pref]
                if po then
                    if isSvc[pref] then
                        hasService = true
                        later[#later + 1] = { c, po }
                    else
                        pcall(setp, c, "Parent", po)
                    end
                end
            end
        end
        tick()
    end
    for _, l in ipairs(later) do pcall(setp, l[1], "Parent", l[2]); tick() end
    for _, r in ipairs(pend) do
        local target = inst[r[3]]
        if target then pcall(setp, r[1], r[2], target) end
    end

    local count = 0
    for _ in pairs(inst) do count = count + 1 end
    return roots, count, hasService
end

-- =====================================================================
--  UNDUH (GitHub)
-- =====================================================================
local function normURL(u)
    u = u:match("^%s*(.-)%s*$") or ""
    u = u:gsub("^https?://github%.com/([^/]+)/([^/]+)/blob/(.+)$", "https://raw.githubusercontent.com/%1/%2/%3")
    u = u:gsub("^https?://github%.com/([^/]+)/([^/]+)/raw/(.+)$", "https://raw.githubusercontent.com/%1/%2/%3")
    u = u:gsub("%?raw=true$", "")
    u = u:gsub(" ", "%%20")
    return u
end

local function fetch(url)
    local ok, res = pcall(function() return game:HttpGet(url) end)
    if ok and type(res) == "string" and #res > 0 then return res end
    local req = (syn and syn.request) or http_request or request
    if req then
        local ok2, r = pcall(req, { Url = url, Method = "GET" })
        if ok2 and r and r.Body and #r.Body > 0 then return r.Body end
    end
    return nil
end

-- =====================================================================
--  GUI EMAS & HITAM
-- =====================================================================
local BG        = Color3.fromRGB(10, 9, 8)
local PANEL     = Color3.fromRGB(21, 18, 14)
local GOLD      = Color3.fromRGB(212, 175, 55)
local GOLD_LT   = Color3.fromRGB(250, 233, 165)
local GOLD_DK   = Color3.fromRGB(128, 98, 24)
local TXT       = Color3.fromRGB(240, 230, 200)
local MUTED     = Color3.fromRGB(150, 138, 110)
local RED       = Color3.fromRGB(230, 110, 100)
local GREEN     = Color3.fromRGB(150, 220, 140)
local goldSeq   = ColorSequence.new({
    ColorSequenceKeypoint.new(0, GOLD_DK),
    ColorSequenceKeypoint.new(0.5, GOLD_LT),
    ColorSequenceKeypoint.new(1, GOLD_DK),
})

local function new(cls, props, parent)
    local o = Instance.new(cls)
    for k, v in pairs(props or {}) do o[k] = v end
    if parent then o.Parent = parent end
    return o
end

local host
pcall(function() host = gethui and gethui() end)
if not host then pcall(function() host = game:GetService("CoreGui") end) end
if not host then host = LP:WaitForChild("PlayerGui") end
pcall(function()
    local old = host:FindFirstChild("RoyalImporterXenn")
    if old then old:Destroy() end
end)

local gui = new("ScreenGui", { Name = "RoyalImporterXenn", ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, IgnoreGuiInset = true }, host)

local main = new("Frame", {
    Name = "Main", Size = UDim2.fromOffset(380, 430), Position = UDim2.fromScale(0.5, 0.5),
    AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Active = true,
}, gui)
new("UICorner", { CornerRadius = UDim.new(0, 16) }, main)
new("UIGradient", { Color = ColorSequence.new(Color3.fromRGB(28, 23, 16), Color3.fromRGB(8, 7, 6)), Rotation = 90 }, main)
local stroke = new("UIStroke", { Color = GOLD, Thickness = 1.8, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, main)
local strokeGrad = new("UIGradient", { Color = goldSeq }, stroke)

local cam = workspace.CurrentCamera
local baseScale = 1
if cam then
    baseScale = math.min(1, (cam.ViewportSize.Y - 30) / 430, (cam.ViewportSize.X - 20) / 380)
end
local scaleObj = new("UIScale", { Scale = 0 }, main)

-- Header
local header = new("Frame", { Size = UDim2.new(1, 0, 0, 62), BackgroundTransparency = 1, Active = true }, main)
local title = new("TextLabel", {
    Position = UDim2.fromOffset(20, 10), Size = UDim2.fromOffset(270, 26), BackgroundTransparency = 1,
    Text = "ROYAL IMPORTER", Font = Enum.Font.GothamBlack, TextSize = 21, TextColor3 = Color3.new(1, 1, 1),
    TextXAlignment = Enum.TextXAlignment.Left,
}, header)
new("UIGradient", { Color = goldSeq }, title)
new("TextLabel", {
    Position = UDim2.fromOffset(20, 37), Size = UDim2.fromOffset(270, 16), BackgroundTransparency = 1,
    Text = "RBXM  •  RBXL  •  UNLIMITED IMPORT", Font = Enum.Font.Gotham, TextSize = 11, TextColor3 = MUTED,
    TextXAlignment = Enum.TextXAlignment.Left,
}, header)

local function headBtn(txt, x)
    local b = new("TextButton", {
        Position = UDim2.fromOffset(x, 16), Size = UDim2.fromOffset(26, 26), BackgroundColor3 = PANEL, AutoButtonColor = false,
        Text = txt, Font = Enum.Font.GothamBold, TextSize = 16, TextColor3 = GOLD, BorderSizePixel = 0,
    }, header)
    new("UICorner", { CornerRadius = UDim.new(1, 0) }, b)
    new("UIStroke", { Color = GOLD_DK, Thickness = 1 }, b)
    return b
end
local btnMin = headBtn("-", 308)
local btnClose = headBtn("x", 340)

local divider = new("Frame", { Position = UDim2.fromOffset(20, 64), Size = UDim2.fromOffset(340, 1), BackgroundColor3 = GOLD, BorderSizePixel = 0 }, main)
new("UIGradient", { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0), NumberSequenceKeypoint.new(1, 1) }) }, divider)

local function label(txt, y)
    return new("TextLabel", {
        Position = UDim2.fromOffset(22, y), Size = UDim2.fromOffset(336, 14), BackgroundTransparency = 1, Text = txt,
        Font = Enum.Font.GothamBold, TextSize = 11, TextColor3 = GOLD, TextXAlignment = Enum.TextXAlignment.Left,
    }, main)
end

-- Input link
label("LINK GITHUB", 76)
local inputBox = new("Frame", { Position = UDim2.fromOffset(20, 94), Size = UDim2.fromOffset(340, 40), BackgroundColor3 = Color3.fromRGB(14, 12, 9), BorderSizePixel = 0 }, main)
new("UICorner", { CornerRadius = UDim.new(0, 10) }, inputBox)
local inStroke = new("UIStroke", { Color = GOLD_DK, Thickness = 1 }, inputBox)
local box = new("TextBox", {
    Position = UDim2.fromOffset(12, 0), Size = UDim2.new(1, -24, 1, 0), BackgroundTransparency = 1, ClearTextOnFocus = false,
    Text = "", PlaceholderText = "https://github.com/user/repo/blob/main/Model.rbxm", PlaceholderColor3 = Color3.fromRGB(110, 100, 78),
    Font = Enum.Font.Gotham, TextSize = 13, TextColor3 = TXT, TextXAlignment = Enum.TextXAlignment.Left, ClipsDescendants = true,
}, inputBox)
box.Focused:Connect(function() TweenService:Create(inStroke, TweenInfo.new(0.2), { Color = GOLD_LT }):Play() end)
box.FocusLost:Connect(function() TweenService:Create(inStroke, TweenInfo.new(0.2), { Color = GOLD_DK }):Play() end)

-- Pills
local function styleSel(b, sel)
    local g = b:FindFirstChildOfClass("UIGradient")
    if sel then
        b.BackgroundColor3 = Color3.new(1, 1, 1); b.TextColor3 = Color3.fromRGB(20, 15, 5); if g then g.Enabled = true end
    else
        b.BackgroundColor3 = PANEL; b.TextColor3 = GOLD; if g then g.Enabled = false end
    end
end
local function pill(txt, x, y, w)
    local b = new("TextButton", {
        Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, 32), AutoButtonColor = false, Text = txt,
        Font = Enum.Font.GothamBold, TextSize = 12, BorderSizePixel = 0,
    }, main)
    new("UICorner", { CornerRadius = UDim.new(0, 9) }, b)
    new("UIStroke", { Color = GOLD_DK, Thickness = 1 }, b)
    new("UIGradient", { Color = goldSeq, Rotation = 90 }, b)
    return b
end

label("TUJUAN", 146)
local targetName = "Workspace"
local pW = pill("Workspace", 20, 164, 164)
local pR = pill("ReplicatedStorage", 196, 164, 164)
local function refreshTarget() styleSel(pW, targetName == "Workspace"); styleSel(pR, targetName == "ReplicatedStorage") end
pW.MouseButton1Click:Connect(function() targetName = "Workspace"; refreshTarget() end)
pR.MouseButton1Click:Connect(function() targetName = "ReplicatedStorage"; refreshTarget() end)
refreshTarget()

local spawnNear = true
local pN = pill("", 20, 204, 340)
local function refreshNear() pN.Text = "Spawn dekat pemain:  " .. (spawnNear and "ON" or "OFF"); styleSel(pN, spawnNear) end
pN.MouseButton1Click:Connect(function() spawnNear = not spawnNear; refreshNear() end)
refreshNear()

-- Tombol impor
local importBtn = new("TextButton", {
    Position = UDim2.fromOffset(20, 246), Size = UDim2.fromOffset(340, 46), BackgroundColor3 = Color3.new(1, 1, 1), AutoButtonColor = false,
    Text = "IMPOR SEKARANG", Font = Enum.Font.GothamBlack, TextSize = 16, TextColor3 = Color3.fromRGB(22, 16, 4), BorderSizePixel = 0,
}, main)
new("UICorner", { CornerRadius = UDim.new(0, 12) }, importBtn)
new("UIGradient", { Color = goldSeq, Rotation = 90 }, importBtn)
local btnStroke = new("UIStroke", { Color = GOLD_LT, Thickness = 1, Transparency = 0.5 }, importBtn)
importBtn.MouseEnter:Connect(function() TweenService:Create(btnStroke, TweenInfo.new(0.2), { Transparency = 0, Thickness = 2 }):Play() end)
importBtn.MouseLeave:Connect(function() TweenService:Create(btnStroke, TweenInfo.new(0.2), { Transparency = 0.5, Thickness = 1 }):Play() end)

local statusLbl = new("TextLabel", {
    Position = UDim2.fromOffset(20, 298), Size = UDim2.fromOffset(340, 40), BackgroundTransparency = 1, Text = "Siap. Tempel link GitHub lalu tekan IMPOR.",
    Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = MUTED, TextWrapped = true,
}, main)
local function setStatus(t, c) statusLbl.Text = t; statusLbl.TextColor3 = c or GOLD end

local totalLbl = new("TextLabel", {
    Position = UDim2.fromOffset(22, 342), Size = UDim2.fromOffset(336, 16), BackgroundTransparency = 1, Text = "TOTAL IMPOR: 0   |   BATAS: TIDAK ADA",
    Font = Enum.Font.GothamBold, TextSize = 11, TextColor3 = GOLD, TextXAlignment = Enum.TextXAlignment.Left,
}, main)

local hist = new("ScrollingFrame", {
    Position = UDim2.fromOffset(20, 362), Size = UDim2.fromOffset(340, 56), BackgroundColor3 = Color3.fromRGB(14, 12, 9), BorderSizePixel = 0,
    ScrollBarThickness = 3, ScrollBarImageColor3 = GOLD, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
}, main)
new("UICorner", { CornerRadius = UDim.new(0, 10) }, hist)
new("UIStroke", { Color = GOLD_DK, Thickness = 1 }, hist)
new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 2) }, hist)
new("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 4) }, hist)

local total, order = 0, 0
local function addHistory(txt)
    order = order - 1
    new("TextLabel", {
        Size = UDim2.new(1, -10, 0, 16), BackgroundTransparency = 1, Text = txt, Font = Enum.Font.Gotham, TextSize = 11,
        TextColor3 = TXT, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, LayoutOrder = order,
    }, hist)
end

-- =====================================================================
--  LOGIKA IMPOR
-- =====================================================================
local busy = false
local function place(roots, hasService, fname)
    if #roots == 0 then return end
    local target = (targetName == "Workspace") and workspace or game:GetService("ReplicatedStorage")
    local m = Instance.new("Model")
    m.Name = "Import_" .. fname
    for _, r in ipairs(roots) do pcall(setp, r, "Parent", m) end
    m.Parent = target
    if spawnNear and target == workspace then
        pcall(function()
            local hrp = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
            if hrp then
                local cf, sz = m:GetBoundingBox()
                local want = hrp.Position + hrp.CFrame.LookVector * (math.max(sz.X, sz.Z) / 2 + 8) + Vector3.new(0, sz.Y / 2 - 3, 0)
                m:TranslateBy(want - cf.Position)
            end
        end)
    end
end

local function doImport()
    if busy then return end
    local url = normURL(box.Text)
    if url == "" then setStatus("Masukkan link GitHub dulu.", RED); return end
    busy = true
    importBtn.Text = "MEMPROSES..."
    task.spawn(function()
        local fname = (url:match("([^/]+)$") or "File"):gsub("%%20", " "):gsub("%.[%w]+$", "")
        setStatus("Mengunduh file...", GOLD)
        local data = fetch(url)
        if not data then
            setStatus("Gagal mengunduh. Pastikan link benar dan repo public.", RED)
        else
            setStatus(string.format("Memproses file (%d KB)...", math.floor(#data / 1024)), GOLD)
            local ok, roots, count, hasService = pcall(parse, data, function(t) setStatus(t, GOLD) end)
            if not ok then
                setStatus("Gagal: " .. tostring(roots), RED)
            else
                local ok2, err = pcall(place, roots, hasService, fname)
                if ok2 then
                    total = total + 1
                    totalLbl.Text = "TOTAL IMPOR: " .. total .. "   |   BATAS: TIDAK ADA"
                    addHistory("• " .. fname .. "  (" .. count .. " instance)")
                    setStatus("Berhasil! " .. count .. " instance diimpor.", GREEN)
                else
                    setStatus("Gagal menempatkan: " .. tostring(err), RED)
                end
            end
        end
        importBtn.Text = "IMPOR SEKARANG"
        busy = false
    end)
end
importBtn.MouseButton1Click:Connect(doImport)

-- =====================================================================
--  DRAG, MINIMIZE, CLOSE, ANIMASI
-- =====================================================================
local dragging, ds, sp
header.InputBegan:Connect(function(i)
    if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
        dragging = true; ds = i.Position; sp = main.Position
    end
end)
UIS.InputChanged:Connect(function(i)
    if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
        local d = i.Position - ds
        main.Position = UDim2.new(sp.X.Scale, sp.X.Offset + d.X, sp.Y.Scale, sp.Y.Offset + d.Y)
    end
end)
UIS.InputEnded:Connect(function(i)
    if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then dragging = false end
end)

local orb = new("TextButton", {
    Size = UDim2.fromOffset(46, 46), Position = UDim2.new(0, 16, 0.5, -23), BackgroundColor3 = Color3.new(1, 1, 1), AutoButtonColor = false,
    Text = "R", Font = Enum.Font.GothamBlack, TextSize = 22, TextColor3 = Color3.fromRGB(22, 16, 4), Visible = false, BorderSizePixel = 0,
}, gui)
new("UICorner", { CornerRadius = UDim.new(1, 0) }, orb)
new("UIGradient", { Color = goldSeq, Rotation = 90 }, orb)
new("UIStroke", { Color = GOLD_LT, Thickness = 1.5 }, orb)

local function openUI()
    orb.Visible = false; main.Visible = true
    TweenService:Create(scaleObj, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = baseScale }):Play()
end
local function minimizeUI()
    local t = TweenService:Create(scaleObj, TweenInfo.new(0.2), { Scale = 0 })
    t:Play(); t.Completed:Wait()
    main.Visible = false; orb.Visible = true
end
btnMin.MouseButton1Click:Connect(minimizeUI)
orb.MouseButton1Click:Connect(openUI)

local rot = 0
local conn = RunService.RenderStepped:Connect(function(dt)
    rot = (rot + dt * 45) % 360
    strokeGrad.Rotation = rot
end)
btnClose.MouseButton1Click:Connect(function()
    if conn then conn:Disconnect() end
    gui:Destroy()
end)

TweenService:Create(scaleObj, TweenInfo.new(0.5, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = baseScale }):Play()
