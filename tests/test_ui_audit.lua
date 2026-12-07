-- ============================================================================
-- 静态边界审计（B1–B6）+ 跨表键名核对（纯 Lua 读源码，不执行 UI）
--   · 刷新函数里不建控件；不 ClearChildren / Destroy / 反复 SetRoot
--   · 贴边 absolute 容器 left/right ≥ 8；不混写 borderWidth 与单边 borderXxxWidth
--   · 字号 ≥ 12、按钮字号 ≥ 16；按钮文字 ≤ 4 字、Toast ≤ 12 字；无 emoji；无 Lua 5.1 已移除 API
--   · 遮罩 alpha 100~135；顶栏右侧避让胶囊 ≥ 96
--   · C.xxx / K.xxx / Defs.XXX / D.xxx 引用的键全部存在
-- 运行：python3 tests/run_lua.py tests/test_ui_audit.lua
-- ============================================================================

require("stubs")
local Theme = require("ui/Theme")
local Icons = require("ui/Icons")
local RoomView = require("render/RoomView")
local Defs = require("data/Defs")
local D = require("game/DemoState")

local passed, failed = 0, 0
local function check(cond, msg)
    if cond then passed = passed + 1 else failed = failed + 1; print("✗ " .. msg) end
end

local FILES = {
    "scripts/main.lua", "scripts/ui/Hud.lua", "scripts/ui/Icons.lua", "scripts/ui/Theme.lua",
    "scripts/render/RoomView.lua", "scripts/render/Iso.lua", "scripts/game/DemoState.lua",
}
local SRC = {}
for _, f in ipairs(FILES) do
    local h = assert(io.open(f, "r"), "读不到 " .. f)
    SRC[f] = h:read("a")
    h:close()
end

local function lines(f)
    local t = {}
    for l in (SRC[f] .. "\n"):gmatch("(.-)\n") do t[#t + 1] = l end
    return t
end

--- 取某个函数体（从 "function name" 到下一个顶格 end）
local function body(f, header)
    local ls = lines(f)
    local out, inside = {}, false
    for _, l in ipairs(ls) do
        if not inside and l:find(header, 1, true) then inside = true end
        if inside then
            out[#out + 1] = l
            if l == "end" then break end
        end
    end
    return table.concat(out, "\n")
end

-- 1) UI 只建一次
for _, f in ipairs(FILES) do
    local s = SRC[f]
    check(not s:find("ClearChildren", 1, true), f .. " 用了 ClearChildren")
    check(not s:find(":Destroy(", 1, true), f .. " 用了 Destroy")
    local n = select(2, s:gsub("UI%.SetRoot%(", ""))
    check((f == "scripts/main.lua" and n == 1) or (f ~= "scripts/main.lua" and n == 0), f .. " SetRoot 次数不对: " .. n)
end
for _, fn in ipairs({ "function Hud.Refresh", "function Hud.Tick", "RefreshBrewDetail = function", "local function OnHotspot",
    "OpenBrew = function", "OpenInfo = function", "OpenSettings = function", "CloseModal = function" }) do
    local b = body("scripts/ui/Hud.lua", fn)
    check(#b > 0, "找不到函数 " .. fn)
    check(not b:find("UI%.%u%a*%s*[{(]") and not b:find("Icons%.Widget") and not b:find("GameButton%s*{"),
        fn .. " 里新建了控件")
end
for _, fn in ipairs({ "function RoomView:Tick", "function RoomView:Render" }) do
    local b = body("scripts/render/RoomView.lua", fn)
    check(#b > 0 and not b:find("%f[%w]{%s*[%w_]+%s*=") , fn .. " 里每帧建表")
end

-- 2) B2 贴边 absolute：left/right 取值 0~7 只允许出现在铺满（width = "100%"）的层上
for _, f in ipairs(FILES) do
    for i, l in ipairs(lines(f)) do
        if l:find('position = "absolute"', 1, true) then
            for side in ("left right"):gmatch("%a+") do
                local v = tonumber(l:match(side .. " = (%-?%d+)"))
                if v and v >= 0 and v < 8 then
                    check(l:find('width = "100%"', 1, true) ~= nil, string.format("%s:%d %s = %d 贴边不足 8", f, i, side, v))
                end
            end
        end
    end
end

-- 3) B4 边框：同一行不混写 borderWidth 与单边宽度
for _, f in ipairs(FILES) do
    for i, l in ipairs(lines(f)) do
        if l:find("borderWidth =", 1, true) then
            check(not l:find("border%u%l+Width"), string.format("%s:%d borderWidth 与单边宽度混写", f, i))
        end
    end
end

-- 4) 字号与文字长度
for _, f in ipairs(FILES) do
    for i, l in ipairs(lines(f)) do
        for v in l:gmatch("fontSize = (%d+)") do
            check(tonumber(v) >= 12, string.format("%s:%d 字号 %s < 12", f, i, v))
        end
        if l:find("GameButton {", 1, true) then
            local fs = tonumber(l:match("fontSize = (%d+)") or "16")
            check(fs >= 16, string.format("%s:%d 按钮字号 %d < 16", f, i, fs))
            local txt = l:match('text = "([^"]*)"')
            if txt then check(utf8.len(txt) <= 4, string.format("%s:%d 按钮文字超过 4 字：%s", f, i, txt)) end
        end
        for msg in l:gmatch('D%.Toast%("([^"]*)"') do
            check(utf8.len(msg) <= 12, string.format("%s:%d Toast 超过 12 字：%s", f, i, msg))
        end
    end
end

-- 5) 无 emoji、无 Lua 5.1 已移除 API
for _, f in ipairs(FILES) do
    local s = SRC[f]
    for _, cp in utf8.codes(s) do
        local emoji = (cp >= 0x1F300 and cp <= 0x1FAFF) or (cp >= 0x2600 and cp <= 0x27BF)
        if emoji then check(false, f .. string.format(" 含 emoji U+%X", cp)); break end
    end
    for _, api in ipairs({ "unpack(", "math.log10", "setfenv", "table.getn", "loadstring" }) do
        local at = s:find(api, 1, true)
        local okCtx = at and s:sub(at - 6, at - 1) == "table."      -- table.unpack 合法
        check(not at or okCtx, f .. " 用了已移除的 " .. api)
    end
end

-- 6) 遮罩 / 胶囊
local ov = Theme.C.overlay[4]
check(ov >= 100 and ov <= 135, "遮罩 alpha " .. ov .. " 不在 100~135")
local cap = tonumber(SRC["scripts/ui/Hud.lua"]:match("CAPSULE_W = (%d+)"))
check(cap and cap >= 96 and cap <= 120, "胶囊避让宽度不在 96~120")
check(SRC["scripts/ui/Hud.lua"]:find("paddingRight = CAPSULE_W", 1, true) ~= nil, "顶栏没用胶囊避让")
check(SRC["scripts/main.lua"]:find("math.min(eventData[\"TimeStep\"]:GetFloat(), 0.05)", 1, true) ~= nil, "主循环没钳制 dt")

-- 7) 跨表键名核对
local function keysExist(f, pattern, tbl, name)
    local missing = {}
    -- 去掉「xxx.K.」「xxx.C.」这类带前缀的引用，避免把 Icons.K.gourd 当成本地 K.gourd
    local src = SRC[f]:gsub("[%w_]+%.([KCD])%.", "%1_ext.")
    if pattern:find("Icons", 1, true) or pattern:find("Theme", 1, true) then src = SRC[f] end
    for k in src:gmatch(pattern) do
        if tbl[k] == nil then missing[k] = true end
    end
    for k in pairs(missing) do check(false, string.format("%s 引用了不存在的 %s.%s", f, name, k)) end
    passed = passed + 1
end
for _, f in ipairs({ "scripts/ui/Hud.lua", "scripts/ui/Icons.lua", "scripts/render/RoomView.lua" }) do
    keysExist(f, "%f[%w]C%.([%a_][%w_]*)", Theme.C, "Theme.C")
    keysExist(f, "Theme%.C%.([%a_][%w_]*)", Theme.C, "Theme.C")
    keysExist(f, "Defs%.([%a_][%w_]*)", Defs, "Defs")
    keysExist(f, "%f[%w]D%.([%a_][%w_]*)", D, "DemoState")
end
keysExist("scripts/render/RoomView.lua", "%f[%w]K%.([%a_][%w_]*)", RoomView.K, "RoomView.K")
keysExist("scripts/render/RoomView.lua", "Icons%.K%.([%a_][%w_]*)", Icons.K, "Icons.K")
keysExist("scripts/ui/Icons.lua", "%f[%w]K%.([%a_][%w_]*)", Icons.K, "Icons.K")
keysExist("scripts/ui/Hud.lua", "Icons%.K%.([%a_][%w_]*)", Icons.K, "Icons.K")
-- 图标种类：代码里用到的 kind 都有画法
for _, f in ipairs({ "scripts/ui/Hud.lua" }) do
    for kind in SRC[f]:gmatch('kind = "([%a_]+)"') do
        check(Icons.DRAW[kind] ~= nil, f .. " 用了没有画法的图标 " .. kind)
    end
    for kind in SRC[f]:gmatch('icon = "([%a_]+)"') do
        check(Icons.DRAW[kind] ~= nil, f .. " 用了没有画法的图标 " .. kind)
    end
    for kind in SRC[f]:gmatch('RailButton%("([%a_]+)"') do
        check(Icons.DRAW[kind] ~= nil, f .. " 侧栏图标没有画法 " .. kind)
    end
    for kind in SRC[f]:gmatch('Chip%("([%a_]+)"') do
        check(Icons.DRAW[kind] ~= nil, f .. " 胶囊图标没有画法 " .. kind)
    end
end

print(string.format("test_ui_audit: %d 通过, %d 失败", passed, failed))
if failed > 0 then error("test_ui_audit 失败") end
