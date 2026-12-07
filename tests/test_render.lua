-- ============================================================================
-- 主界面渲染冒烟测试（纯 Lua，不依赖引擎）
--   用严格 NanoVG / UI 桩把 Start → Update → Render 跑一遍：
--     待机态 → 交互态（开炉选方 6 格、开炉、炼制、丹成、收丹、全部热点 / 侧栏 / 导航 / 设置）→ 极值态
--   另测：多屏幕尺寸、六个炉品、二十四节气、dt 钳制、空闲帧内存增长
-- 运行：python3 tests/run_lua.py tests/test_render.lua
-- ============================================================================

local Stubs = require("stubs")

local passed, failed = 0, 0
local function check(cond, msg)
    if cond then passed = passed + 1 else failed = failed + 1; print("✗ " .. msg) end
end

require("main")
Start()
check(Stubs.uiInited, "没有 UI.Init")
check(Stubs.root ~= nil, "没有 UI.SetRoot")
check(Stubs.setRootCalls == 1, "SetRoot 调用了多次")
check(type(Stubs.subscribed.Update) == "string" or type(Stubs.subscribed.Update) == "function", "没订阅 Update")

local D = require("game/DemoState")
local Hud = require("ui/Hud")
local RoomView = require("render/RoomView")
local Defs = require("data/Defs")

-- 找到场景控件与舞台
local scene
for _, w in ipairs(Stubs.allWidgets) do
    if w.__name == "RoomView" then scene = w end
end
check(scene ~= nil, "找不到 RoomView")
Stubs.stage = scene.stage
check(Stubs.stage ~= nil, "Hud 没把舞台交给场景")

local function layout(W, H)
    Stubs.screenW, Stubs.screenH = W, H
    -- 舞台：顶栏 96 + 安全区 44 之下，到底部操作区之上
    Stubs.Layout(Stubs.root, W, H, { 0, 140, W, H - 140 - 196 })
end
layout(390, 844)

local function step(seconds)
    local fn = Stubs.subscribed.Update
    if type(fn) == "string" then fn = _G[fn] end
    local ev = { TimeStep = { GetFloat = function() return 1 / 60 end } }
    for _ = 1, math.floor(seconds * 60 + 0.5) do fn("Update", ev) end
end

local function find(pred)
    for _, w in ipairs(Stubs.allWidgets) do if pred(w) then return w end end
end
local function click(w) assert(w and w.props.onClick, "控件不可点"); w.props.onClick(w, { x = -1, y = -1 }) end

-- ============================================================================
-- 1) 待机态
-- ============================================================================
print("— 待机态")
step(1)
check(D.FurnaceState() == "idle", "初始不是待机")
check(Stubs.RenderAll("待机") > 500, "待机绘制调用过少，场景可能没画")
check(not Hud.IsModalOpen(), "启动就弹窗了（应 10 秒内直接可玩）")

-- ============================================================================
-- 2) 交互态
-- ============================================================================
print("— 交互态")
-- 2.1 点丹鼎（物件命中圆）→ 开炉弹窗
local HS = {}
for _, h in ipairs(RoomView.HOTSPOTS) do HS[h.id] = h end
local function tapBody(id) scene:HandleTap(HS[id].bx, HS[id].by) end
local function tapTag(id) local h = HS[id]; scene:HandleTap(h.tx + h.tw / 2, h.ty + h.th / 2) end
tapBody("ding")
check(Hud.ModalPage() == "brew", "点丹鼎没打开开炉弹窗")
-- 6 格逐个选中并渲染（详情区固定高度，只换内容）
local cells = {}
for _, w in ipairs(Stubs.allWidgets) do
    if w.props.onClick and w.props.height == 100 and w.props.flexGrow == 1 then cells[#cells + 1] = w end
end
check(#cells == 6, "开炉弹窗不是 6 格: " .. #cells)
for i, c in ipairs(cells) do
    click(c)
    Stubs.RenderAll("开炉弹窗 选第" .. i .. "格")
end
-- 选回第 1 格（聚气丹）开炉
click(cells[1])
local stones0 = D.state.stones
local brewBtn = find(function(w) return w._label and w._label.props.text == "开炉" end)
check(brewBtn ~= nil, "找不到开炉按钮")
click(brewBtn)
check(D.state.brew.active, "开炉失败")
check(D.state.stones < stones0, "开炉没扣药材灵石")
check(not Hud.IsModalOpen(), "开炉后弹窗没关")
step(0.5)
check(D.FurnaceState() == "brewing", "开炉后不是炼制中")
Stubs.RenderAll("炼制中")
-- 炼制中再点丹鼎：只提示，不开弹窗
tapBody("ding")
check(not Hud.IsModalOpen(), "炼制中点丹鼎不该开弹窗")
step(D.BREW_SECONDS)
check(D.FurnaceState() == "ready", "炼制时间到了没丹成")
step(0.2)
Stubs.RenderAll("丹成")
-- 收丹：点「丹成」牌子
local stock0, known0 = D.state.stockTotal, D.state.knownCount
tapTag("ding")
check(D.FurnaceState() == "idle", "收丹后炉况没回待机")
check(D.state.stockTotal > stock0, "收丹没入丹柜")
step(0.2)
Stubs.RenderAll("收丹后")

-- 2.2 炼一个新丹方（宁神丹未炼过）→ 丹录 +1
local ningIdx
for i, m in ipairs(D.menu) do if m.pill.id == "ningshendan" then ningIdx = i end end
check(ningIdx ~= nil and not D.menu[ningIdx].known, "菜单里应有未炼过的宁神丹")
Hud.OpenBrew()
click(cells[ningIdx])
click(brewBtn)
step(D.BREW_SECONDS + 0.2)
Hud.OnHotspot("ding")
check(D.state.knownCount == known0 + 1, "新丹方没点亮丹录")
check(D.state.toastMsg and D.state.toastMsg:find("新丹录"), "新丹方没有提示")

-- 2.3 灵石不足 / 炉品不足
D.state.stones = 0
Hud.OpenBrew(); click(cells[1]); click(brewBtn)
check(not D.state.brew.active and D.state.toastMsg == "灵石不足", "灵石不足没拦住")
Hud.CloseModal()
D.state.stones = 5000

-- 2.4 全部热点（牌子与物件）
for _, id in ipairs({ "door", "cabinet", "shelf", "desk", "cushion" }) do
    tapTag(id)
    check(Hud.ModalPage() == "info", "点牌子 " .. id .. " 没开说明页")
    Stubs.RenderAll("热点 " .. id)
    Hud.CloseModal()
    tapBody(id)
    check(Hud.IsModalOpen(), "点物件 " .. id .. " 没反应")
    Hud.CloseModal()
end
tapBody("cat")
check(D.state.toastMsg == "阿橘：喵～", "摸猫没反应")
step(0.3)
Stubs.RenderAll("摸猫爱心")

-- 2.5 侧栏 / 资源胶囊 / 导航 / 设置
local function byCaption(text)
    return find(function(w) return w._caption and w._caption.props.text == text end)
end
click(byCaption("委托")); check(Hud.ModalPage() == "info", "委托没开"); Hud.CloseModal()
click(byCaption("福缘"))
local okBtn = find(function(w) return w._label and w._label.props.text == "领取" end)
local s0 = D.state.stones
click(okBtn)
check(D.state.stones == s0 + 300 and not D.state.giftReady, "福缘领取失败")
check(not Hud.IsModalOpen(), "领取后弹窗没关")
click(byCaption("福缘")); check(Hud.IsModalOpen(), "已领福缘也应能查看"); Hud.CloseModal()
local navTabs = {}
for _, w in ipairs(Stubs.allWidgets) do
    if w.props.height == 60 and w.props.flexDirection == "column" and w.props.onClick then navTabs[#navTabs + 1] = w end
end
check(#navTabs == 5, "导航不是 5 个: " .. #navTabs)
for i, tab in ipairs(navTabs) do
    click(tab)
    if i == 1 then
        check(not Hud.IsModalOpen(), "点当前页丹房不该弹窗")
    else
        check(Hud.ModalPage() == "info", "导航第 " .. i .. " 个没反应")
        Stubs.RenderAll("导航 " .. i)
        Hud.CloseModal()
    end
end
Hud.OpenSettings()
local bgmBtn = find(function(w) return w._label and w._label.props.text == "开" end)
click(bgmBtn)
step(0.1)
check(D.state.bgm == false or D.state.sfx == false, "音频开关无效")
Stubs.RenderAll("设置")
-- 点遮罩外侧关闭；点卡片内部不关
local modal = find(function(w) return w.props.backgroundColor == require("ui/Theme").C.overlay end)
check(modal ~= nil, "找不到弹窗遮罩")
local card = modal.children[1]
card._layout = { x = 20, y = 200, w = 350, h = 480 }
card.props.onClick(card, { x = 100, y = 300 })
check(Hud.IsModalOpen(), "点卡片内部误关了弹窗")
modal.props.onClick(modal, { x = 5, y = 5 })
check(not Hud.IsModalOpen(), "点遮罩没关闭")
check(modal.props.backgroundColor[4] >= 100 and modal.props.backgroundColor[4] <= 135, "遮罩 alpha 不在 100~135")

-- ============================================================================
-- 3) 极值态
-- ============================================================================
print("— 极值态")
local s = D.state
s.stones, s.cult, s.cultMax, s.age, s.lifespan = 9876543210, 99999999, 100000000, 2999, 3000
s.orders, s.gardenRipe, s.stockTotal, s.knownCount = 99, 99, 9999, D.CollectionTotal()
s.realm, s.stage = 6, 1
D.Bump(); step(0.1)
local stoneLbl = find(function(w) return w._label and w.props.height == 32 end)
check(stoneLbl and stoneLbl._label.props.text == "98.8亿", "大数字没走紧凑格式: " .. tostring(stoneLbl and stoneLbl._label.props.text))
Stubs.RenderAll("极值 大数字")
s.realm, s.stage = 1, 3
-- 六个炉品（一品锁 4 角，二品锁上两角）
for lv = 1, 6 do
    s.furnace = lv
    D.RebuildMenu(); D.Bump(); step(0.05)
    Hud.OpenBrew()
    Stubs.RenderAll("炉品 " .. lv)
    Hud.CloseModal()
end
s.furnace = 1; D.RebuildMenu()
check(D.menu[6].locked, "一品炉应锁住筑基丹")
s.furnace = 2; D.RebuildMenu()
-- 二十四节气
for term = 1, 24 do
    s.term = term
    D.RebuildMenu(); D.Bump(); step(0.02)
    check(Defs.WX[D.SeasonWx()] ~= nil, "节气 " .. term .. " 当令五行错误")
end
Stubs.RenderAll("节气轮转后")
-- 丹成态 + 弹窗同时存在
Hud.OpenBrew(); click(cells[1]); click(brewBtn)
step(D.BREW_SECONDS + 0.1)
Hud.OpenSettings()
Stubs.RenderAll("丹成 + 弹窗")
Hud.CloseModal()
-- 粒子池打满
for _ = 1, 400 do scene:Emit(1, 4, 4, 3, 0, 0, 1, 2, 1.4) end
Stubs.RenderAll("粒子打满")
-- 多屏幕尺寸
for _, sz in ipairs({ { 360, 667 }, { 412, 915 }, { 768, 1024 }, { 1024, 1366 }, { 320, 480 } }) do
    layout(sz[1], sz[2])
    Stubs.RenderAll(string.format("屏幕 %dx%d", sz[1], sz[2]))
    check(scene.tile >= 24, "砖块过小")
end
layout(390, 844)
-- 舞台缺失时走默认比例
local st = scene.stage
scene.stage = nil
Stubs.RenderAll("无舞台")
scene.stage = st

-- 4) dt 钳制：切后台回来一帧 5 秒，炼制只前进 0.05 秒
Hud.OnHotspot("ding")             -- 先收掉上一炉
Hud.OpenBrew(); click(cells[1]); click(brewBtn)
local t0 = D.state.brew.t
local fn = Stubs.subscribed.Update
if type(fn) == "string" then fn = _G[fn] end
fn("Update", { TimeStep = { GetFloat = function() return 5 end } })
check(math.abs(D.state.brew.t - t0 - 0.05) < 1e-6, "dt 没钳制到 0.05")

-- 5) 空闲帧不分配：300 帧 Tick（不含渲染桩本身）
step(D.BREW_SECONDS + 0.2)
Hud.OnHotspot("ding")
step(3)          -- 让 Toast 结束
collectgarbage("collect")
collectgarbage("stop")
local kb0 = collectgarbage("count")
local textCalls0 = Stubs.setTextCalls or 0
local ev = { TimeStep = { GetFloat = function() return 1 / 60 end } }
for _ = 1, 300 do
    D.Update(1 / 60)
    scene:Tick(1 / 60)
    Hud.Tick(1 / 60)
end
local grow = collectgarbage("count") - kb0
collectgarbage("restart")
print(string.format("  空闲 300 帧内存增长 %.1f KB，SetText %d 次", grow, (Stubs.setTextCalls or 0) - textCalls0))
check(grow < 16, "空闲帧有分配：增长 " .. grow .. " KB")
check((Stubs.setTextCalls or 0) - textCalls0 <= 2, "空闲帧在反复 SetText")

print(string.format("test_render: %d 通过, %d 失败（绘制调用累计 %d）", passed, failed, Stubs.calls))
if failed > 0 then error("test_render 失败") end
