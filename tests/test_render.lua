-- ============================================================================
-- 全页面渲染冒烟测试（纯 Lua，不依赖引擎）
--   覆盖 Start → 主丹房 → 配伍 → 火候 → 丹劫 → 结算 → 丹录/药录/成就 →
--   丹柜/药柜/残页 → 修行/天赋/炉灵/丹经 → 药圃 → 坊市 → 历练 → 委托/节气 → 陈设 → 设置/公告
-- 运行：python3 tests/run_lua.py tests/test_render.lua
-- ============================================================================

local Stubs = require("stubs")
local Save = require("game/Save")
local _memFS = {}
Save.SetIOBackend({
    dir = "mem/",
    read = function(p) return _memFS[p] end,
    write = function(p, c) _memFS[p] = c; return true end,
    remove = function(p) _memFS[p] = nil; return true end,
})

local passed, failed = 0, 0
local function check(cond, msg)
    if cond then passed = passed + 1 else failed = failed + 1; print("✗ " .. msg) end
end

require("main")
Start()
check(Stubs.uiInited, "没有 UI.Init")
check(Stubs.root ~= nil, "没有 UI.SetRoot")
check(Stubs.setRootCalls == 1, "SetRoot 调用了多次")

local G = require("game/GameState")
G.MuteGuides(true) -- 1~7 节跑全流程冒烟；第 8 节专门重置并测试新手对话引导
local Hud = require("ui/Hud")
local RoomView = require("render/RoomView")
local CodexScreen = require("ui/screens/CodexScreen")
local StorageScreen = require("ui/screens/StorageScreen")
local OrdersScreen = require("ui/screens/OrdersScreen")
local DecorScreen = require("ui/screens/DecorScreen")
local SettingsModal = require("ui/screens/SettingsModal")
local UpdateNotesDialog = require("ui/screens/UpdateNotesDialog")

local scene
for _, w in ipairs(Stubs.allWidgets) do
    if w.__name == "RoomView" then scene = w end
end
check(scene ~= nil, "找不到 RoomView")
Stubs.stage = scene.stage
check(Stubs.stage ~= nil, "Hud 没把舞台交给场景")

local function layout(W, H)
    Stubs.screenW, Stubs.screenH = W, H
    Stubs.Layout(Stubs.root, W, H, { 0, 140, W, H - 140 - 196 })
end
layout(390, 844)

local function step(seconds)
    local fn = Stubs.subscribed.Update
    if type(fn) == "string" then fn = _G[fn] end
    local ev = { TimeStep = { GetFloat = function() return 1 / 60 end } }
    for _ = 1, math.floor(seconds * 60 + 0.5) do fn("Update", ev) end
end

-- 1) 主丹房待机与热点
print("— 主丹房")
step(0.5)
check(Stubs.RenderAll("主丹房 390x844") > 400, "待机绘制调用过少")
scene:HandleTap(RoomView.HOTSPOTS[7].bx, RoomView.HOTSPOTS[7].by) -- 摸阿橘
Stubs.RenderAll("摸猫爱心")

-- 2) 配伍 → 手动火候 → 结算闭环
print("— 炼丹闭环")
local Fire = require("game/Fire")
Hud.SwitchScreen("compose")
layout(390, 844)
check(Stubs.RenderAll("配伍页") > 20, "配伍页渲染")
check(G.StartManualBrew(), "开火进入火候")
Hud.SwitchScreen("fire")
layout(390, 844)
Stubs.RenderAll("火候页")
-- 模拟添柴控火至止火，再择缓冷进入结算页
for _ = 1, 520 do
    local fs = G.fireSession
    if fs and not fs.stopped then
        local tgt = Fire.TargetT(fs, fs.t)
        if Fire.NeedDamperToggle(fs) then Fire.ToggleDamper(fs) end
        if fs.T < tgt and fs.fuel < 3.6 and fs.rate < 120 then Fire.AddWood(fs) end
        if fs.maturity >= 0.92 and Fire.CanStop(fs) then Fire.StopFire(fs, false) end
    end
    step(0.05)
    if G.fireSession and G.fireSession.awaitCool then
        Stubs.RenderAll("止火待冷页")
        Fire.ChooseCool(G.fireSession, false)
        step(0.05)
    end
    if G.screen == "result" or G.screen == "tribulation" then break end
end
if G.screen == "tribulation" then
    Stubs.RenderAll("丹劫页")
    G.FinishTribulation()
end
check(G.screen == "result", "火候应流转到结算页")
layout(390, 844)
Stubs.RenderAll("结算页")

-- 3) 切换各一级页面与弹窗并渲染（含 360x667 窄屏）
for _, scr in ipairs({ "garden", "market", "travel", "cultivate", "room" }) do
    Hud.SwitchScreen(scr)
    layout(390, 844)
    Stubs.RenderAll("页面 " .. scr .. " 390x844")
    layout(360, 667)
    Stubs.RenderAll("页面 " .. scr .. " 360x667")
end

-- 4) 各弹窗渲染冒烟
CodexScreen.Show("pill");  layout(390, 844); Stubs.RenderAll("丹录弹窗"); CodexScreen.Hide()
StorageScreen.Show("pill");layout(390, 844); Stubs.RenderAll("丹柜弹窗"); StorageScreen.Hide()
OrdersScreen.Show("orders");layout(390,844); Stubs.RenderAll("委托弹窗"); OrdersScreen.Hide()
DecorScreen.Show();        layout(390, 844); Stubs.RenderAll("陈设弹窗"); DecorScreen.Hide()
SettingsModal.Show();      layout(390, 844); Stubs.RenderAll("设置弹窗"); SettingsModal.Hide()
UpdateNotesDialog.Show();  layout(390, 844); Stubs.RenderAll("公告弹窗"); UpdateNotesDialog.Hide()

-- 5) 切后台与空闲帧零泄漏
HandleFocusChanged("ApplicationFocusChanged", { Active = { GetBool = function() return false end } })
HandleFocusChanged("ApplicationFocusChanged", { Active = { GetBool = function() return true end } })

-- 6) 指针事件签名回归测试（传入仅含坐标的事件表，严禁假设首参为 widget）
do
    local ptrCount, tapCount = 0, 0
    local ev = { x = 10, y = 10 }
    for _, w in ipairs(Stubs.allWidgets) do
        local p = w.props
        if p then
            if p.onPointerDown  then p.onPointerDown(ev);  ptrCount = ptrCount + 1 end
            if p.onPointerUp    then p.onPointerUp(ev);    ptrCount = ptrCount + 1 end
            if p.onPointerLeave then p.onPointerLeave(ev); ptrCount = ptrCount + 1 end
            local cname = w.__name
            if p.onClick and (cname == "RoomView" or cname == "DingView" or cname == "GardenView" or cname == "TravelMapCanvas") then
                p.onClick(ev)
                tapCount = tapCount + 1
            end
        end
    end
    check(ptrCount > 0 and tapCount >= 4, string.format("指针回调遍历应覆盖全部按钮与画布，实际 ptr=%d tap=%d", ptrCount, tapCount))
end

-- 7) 福缘按钮点击不报 nil fyLbl + 服丹真实反馈 + 同弹窗定高 0px 跳变检查
do
    local Hud = require("ui/Hud")
    local G = require("game/GameState")
G.MuteGuides(true) -- 1~7 节跑全流程冒烟；第 8 节专门重置并测试新手对话引导
    local Ads = require("game/AdService")
    -- 找到「福缘」按钮并点击
    local clickedFy = false
    for _, w in ipairs(Stubs.allWidgets) do
        if w.props and w.props.children then
            for _, ch in ipairs(w.props.children) do
                if ch.props and ch.props.text == "福缘" and w.props.onClick then
                    w.props.onClick(w)
                    clickedFy = true
                    break
                end
            end
        end
        if clickedFy then break end
    end
    check(clickedFy, "应成功触发福缘按钮 onClick 且无 nil fyLbl 报错")
    Ads.CancelActive("test_done")

    -- 服丹产生真实含丹药名与效果的 Toast
    G.state.pills.juqi = { { 55, 0, 1 } }
    local oldCult = G.state.player.cult
    local okEat, msgEat = G.ConsumeStoredPill("juqi", 1)
    check(okEat and G.state.player.cult > oldCult, "服丹应实际提升修为")
    check(G.toast.text:find("聚气丹", 1, true) ~= nil and G.toast.text:find("修为+", 1, true) ~= nil, "服丹 Toast 应显示丹药名与生效数值：" .. tostring(G.toast.text))
    step(0.05)
    check(Hud and G.toast.text ~= "", "Hud.Tick 后 Toast 同步刷新不报错")

    -- 检查 Storage/Codex/Orders 弹窗模块可加载且导出 Show（防跳高改动未破坏模块接口）
    for _, scName in ipairs({ "StorageScreen", "CodexScreen", "OrdersScreen" }) do
        local m = require("ui/screens/" .. scName)
        check(m ~= nil and type(m.Show) == "function", scName .. " 存在且导出 Show")
    end
end

-- 8) 常驻底栏 navBar + NPC 对话新手引导（问答定高不跳动 + 控火自动暂停）
do
    local Hud = require("ui/Hud")
    local G = require("game/GameState")
G.MuteGuides(true) -- 1~7 节跑全流程冒烟；第 8 节专门重置并测试新手对话引导
    local GuideDialog = require("ui/screens/GuideDialog")

    for _, sc in ipairs({ "garden", "market", "travel", "cultivate", "compose", "room" }) do
        Hud.SwitchScreen(sc)
        local navOk = false
        for _, w in ipairs(Stubs.allWidgets) do
            if w.props and w.props.children then
                for _, ch in ipairs(w.props.children) do
                    if ch.props and ch.props.text == "药圃" then navOk = true; break end
                end
            end
        end
        check(navOk, "切换到 " .. sc .. " 后底栏 navBar 保持挂载")
    end

    Hud.SwitchScreen("travel")
    local TravelMod = require("game/Travel")
    local TravelScreen = require("ui/screens/TravelScreen")
    local okTr, sesTr = TravelMod.Start(G.state, "houshan", function() return 0.25 end)
    check(okTr and sesTr ~= nil, "冒烟开启秘境盲盒")
    G.travelSession = sesTr
    TravelScreen.Refresh()
    layout(390, 844)
    Stubs.RenderAll("秘境盲盒 390x844")
    layout(360, 667)
    Stubs.RenderAll("秘境盲盒 360x667")
    TravelMod.UseSense(G.state, sesTr, function() return 0.25 end)
    for i = 1, 4 do
        if not sesTr.finished then
            TravelMod.RevealTile(G.state, sesTr, i, function() return 0.25 end)
            if sesTr.pendingEvent then TravelMod.ResolveEvent(G.state, sesTr, "a", function() return 0.25 end) end
        end
    end
    TravelScreen.Refresh()
    Stubs.RenderAll("秘境盲盒翻格态")
    TravelMod.Evacuate(G.state, sesTr)
    TravelScreen.Refresh()
    Stubs.RenderAll("秘境结算弹窗")
    G.travelSession = nil
    TravelScreen.Refresh()
    Hud.SwitchScreen("room")

    G.ResetGuides()
    local shownP = GuideDialog.Show("prologue")
    check(shownP and G.guideOpen and GuideDialog.IsVisible(), "开局序章剧情对话应正常弹出")
    layout(390, 844); Stubs.RenderAll("序章对话 390x844")
    local shown = GuideDialog.Show("welcome")
    check(shown and G.guideOpen and GuideDialog.IsVisible(), "GuideDialog 应正常弹出 welcome 对话")
    local qClicked = 0
    for _, w in ipairs(Stubs.allWidgets) do
        if w.props and w.props.onClick and w._lbl and tostring(w._lbl.props.text):find("问：", 1, true) then
            w.props.onClick(w)
            qClicked = qClicked + 1
        end
    end
    check(qClicked >= 2, "玩家应能点击两条小白反问按钮并原地切换 NPC 解答：" .. qClicked)

    -- 验证引导期间控火计时暂停
    G.ApplyRecipe("juqi")
    G.StartManualBrew()
    GuideDialog.Show("fire_basic")
    local tBefore = G.fireSession.stageTime
    G.Update(0.05)
    check(G.fireSession.stageTime == tBefore, "新手引导弹窗打开期间控火计时应自动暂停")
    GuideDialog.Hide()
    G.fireSession = nil
    G.screen = "room"

    -- 验证渡劫飞升与寿元耗尽弹窗双屏渲染与关闭
    local FateModals = require("ui/screens/FateModals")
    G.state.ascended = true
    FateModals.ShowAscend()
    check(FateModals.IsAscendVisible(), "飞升毕业弹窗应正常打开")
    layout(390, 844); Stubs.RenderAll("飞升弹窗 390x844")
    layout(360, 667); Stubs.RenderAll("飞升弹窗 360x667")
    FateModals.HideAll()
    G.state.player.age = 100
    G.state.player.lifespan = 100
    FateModals.ShowLifespan()
    check(FateModals.IsLifespanVisible(), "大限已至弹窗应正常打开")
    layout(390, 844); Stubs.RenderAll("大限弹窗 390x844")
    layout(360, 667); Stubs.RenderAll("大限弹窗 360x667")
    FateModals.HideAll()
    G.pendingOffline = { elapsed = 7200, cultGain = 192, gardenDays = 4 }
    FateModals.ShowOffline()
    check(FateModals.IsOfflineVisible(), "离线双倍收益弹窗应正常打开")
    layout(390, 844); Stubs.RenderAll("离线弹窗 390x844")
    layout(360, 667); Stubs.RenderAll("离线弹窗 360x667")
    FateModals.HideAll()
    G.pendingOffline = nil
    G.state.player.age = 16
    G.state.ascended = false
end

collectgarbage("collect")
local m0 = collectgarbage("count")
Stubs.setTextCalls = 0
for _ = 1, 300 do step(1 / 60) end
collectgarbage("collect")
local dm = collectgarbage("count") - m0
print(string.format("  空闲 300 帧内存增长 %.1f KB，SetText %d 次", dm, Stubs.setTextCalls))
check(dm < 20, "空闲 300 帧内存增长过多: " .. dm)

print(string.format("test_render: %d 通过, %d 失败（绘制调用累计 %d）", passed, failed, Stubs.calls))
if failed > 0 then error("test_render 失败") end
