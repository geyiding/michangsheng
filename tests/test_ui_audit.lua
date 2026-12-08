-- ============================================================================
-- 静态边界审计（B1–B6）+ 跨表键名核对（覆盖全量正式版脚本）
-- 运行：python3 tests/run_lua.py tests/test_ui_audit.lua
-- ============================================================================

require("stubs")
local Theme = require("ui/Theme")
local Icons = require("ui/Icons")
local RoomView = require("render/RoomView")
local Defs = require("data/Defs")
local G = require("game/GameState")

local passed, failed = 0, 0
local function check(cond, msg)
    if cond then passed = passed + 1 else failed = failed + 1; print("✗ " .. msg) end
end

local FILES = {
    "scripts/main.lua",
    "scripts/ui/Theme.lua", "scripts/ui/Atlas.lua", "scripts/ui/NineSlice.lua",
    "scripts/ui/Icons.lua", "scripts/ui/Components.lua", "scripts/ui/Hud.lua",
    "scripts/ui/screens/TitleOverlay.lua", "scripts/ui/screens/UpdateNotesDialog.lua",
    "scripts/ui/screens/SettingsModal.lua", "scripts/ui/screens/ComposeScreen.lua",
    "scripts/ui/screens/FireScreen.lua", "scripts/ui/screens/ResultScreen.lua",
    "scripts/ui/screens/CodexScreen.lua", "scripts/ui/screens/StorageScreen.lua",
    "scripts/ui/screens/CultivationScreen.lua", "scripts/ui/screens/GardenScreen.lua",
    "scripts/ui/screens/MarketScreen.lua", "scripts/ui/screens/TravelScreen.lua",
    "scripts/ui/screens/OrdersScreen.lua", "scripts/ui/screens/DecorScreen.lua",
    "scripts/ui/screens/GuideDialog.lua",
    "scripts/data/GuideData.lua",
    "scripts/render/RoomView.lua", "scripts/render/DingView.lua", "scripts/render/GardenView.lua",
    "scripts/game/GameState.lua", "scripts/game/Alchemy.lua", "scripts/game/Save.lua",
    "scripts/game/Cultivation.lua", "scripts/game/Fire.lua",
}

local SRC = {}
for _, f in ipairs(FILES) do
    local fp = assert(io.open(f, "r"), "找不到 " .. f)
    SRC[f] = fp:read("*a"); fp:close()
end

local function lines(f)
    local t = {}
    for l in (SRC[f] .. "\n"):gmatch("(.-)\n") do t[#t + 1] = l end
    return t
end

-- 1) 无动态新建控件 / 销毁 / 反复 SetRoot
for _, f in ipairs(FILES) do
    if f:find("/ui/", 1, true) or f:find("/render/", 1, true) then
        local s = SRC[f]
        check(not s:find("ClearChildren", 1, true), f .. " 用了 ClearChildren")
        check(not s:find(":Destroy(", 1, true), f .. " 用了 Destroy")
    end
end
do
    local n = 0
    for _ in SRC["scripts/main.lua"]:gmatch("UI%.SetRoot") do n = n + 1 end
    check(n == 1, "UI.SetRoot 应只调用 1 次，实际 " .. n)
end

-- 2) 贴边 absolute 容器（left=0/right=0 时必须是 full-bleed 才合法）
for _, f in ipairs(FILES) do
    for i, l in ipairs(lines(f)) do
        if l:find('position = "absolute"', 1, true) then
            local full = l:find('width = "100%"', 1, true) ~= nil
            local zero = l:find("left = 0", 1, true) or l:find("right = 0", 1, true)
            if zero and not full then
                check(false, string.format("%s:%d 非全宽 absolute 控件贴边=0", f, i))
            end
        end
    end
end

-- 3) 边框不混写
for _, f in ipairs(FILES) do
    for i, l in ipairs(lines(f)) do
        if l:find("borderWidth", 1, true) and l:find("border[LRTB]%a+Width") then
            check(false, string.format("%s:%d 混写了 borderWidth 与单边边框", f, i))
        end
    end
end

-- 4) 字号 >= 12，按钮文字 <= 4 字，Toast <= 12 字
for _, f in ipairs(FILES) do
    for i, l in ipairs(lines(f)) do
        for v in l:gmatch("fontSize = (%d+)") do
            check(tonumber(v) >= 12, string.format("%s:%d 字号 %s < 12", f, i, v))
        end
        if l:find("GameButton {", 1, true) then
            local txt = l:match('text = "([^"]*)"')
            if txt then check(utf8.len(txt) <= 4, string.format("%s:%d 按钮文字超过 4 字：%s", f, i, txt)) end
        end
        for msg in l:gmatch('G%.Toast%("([^"]*)"') do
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
        local okCtx = at and s:sub(at - 6, at - 1) == "table."
        check(not at or okCtx, f .. " 用了已移除的 " .. api)
    end
end

-- 6) 遮罩 / 胶囊 / dt 钳制
local ov = Theme.C.overlay[4]
check(ov >= 100 and ov <= 135, "遮罩 alpha " .. ov .. " 不在 100~135")
local cap = tonumber(SRC["scripts/ui/Hud.lua"]:match("CAPSULE_W = (%d+)"))
check(cap and cap >= 96 and cap <= 120, "胶囊避让宽度不在 96~120")
check(SRC["scripts/ui/Hud.lua"]:find("paddingRight = CAPSULE_W", 1, true) ~= nil, "顶栏没用胶囊避让")
check(SRC["scripts/main.lua"]:find("0.05)", 1, true) ~= nil, "主循环没钳制 dt")

-- 7) 跨表键名与图标画法核对
for _, f in ipairs({ "scripts/ui/Hud.lua", "scripts/ui/Icons.lua", "scripts/render/RoomView.lua" }) do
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
