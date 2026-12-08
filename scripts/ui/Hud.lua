-- ============================================================================
-- Hud：主界面与全屏状态机调度中心（叠在 RoomView 之上，挂载所有页面）
--   · 整棵树只在 Build 中建一次；切页只 Show/Hide；数据变更后按 G.version 增量刷新
--   · 顶栏右侧 110px 留空避让平台胶囊；全部弹窗使用 NineSlice 贴图框体
-- ============================================================================

local UI = require("urhox-libs/UI")
local Theme = require("ui/Theme")
local Icons = require("ui/Icons")
local NineSlice = require("ui/NineSlice")
local Components = require("ui/Components")
local Defs = require("data/Defs")
local StoryData = require("data/StoryData")
local Calendar = require("game/Calendar")
local Garden = require("game/Garden")
local AdService = require("game/AdService")
local Audio = require("game/Audio")
local G = require("game/GameState")

local TitleOverlay      = require("ui/screens/TitleOverlay")
local UpdateNotesDialog = require("ui/screens/UpdateNotesDialog")
local SettingsModal     = require("ui/screens/SettingsModal")
local ComposeScreen     = require("ui/screens/ComposeScreen")
local FireScreen        = require("ui/screens/FireScreen")
local ResultScreen      = require("ui/screens/ResultScreen")
local CodexScreen       = require("ui/screens/CodexScreen")
local StorageScreen     = require("ui/screens/StorageScreen")
local CultivationScreen = require("ui/screens/CultivationScreen")
local GardenScreen      = require("ui/screens/GardenScreen")
local MarketScreen      = require("ui/screens/MarketScreen")
local TravelScreen      = require("ui/screens/TravelScreen")
local OrdersScreen      = require("ui/screens/OrdersScreen")
local DecorScreen       = require("ui/screens/DecorScreen")
local GuideDialog       = require("ui/screens/GuideDialog")
local FateModals        = require("ui/screens/FateModals")

local Hud = {}
local C = Theme.C
local col = Theme.nvg
local floor, min, max = math.floor, math.min, math.max

local CAPSULE_W = 110
local TOAST_TIME = 2.2

local refs = {}
local shown = {}
local toastT = 0
local toastSeq = -1
local lastScreen = "room"

-- 进度条控件（零分配自绘）
local Bar = UI.Widget:Extend("DanBar")
function Bar:Init(props)
    props = props or {}
    props.pointerEvents = "none"
    UI.Widget.Init(self, props)
    self.value = props.value or 0
end
function Bar:Render(nvg)
    local l = self:GetAbsoluteLayout()
    local v = max(0, min(1, self.value))
    local r = l.h * 0.5
    nvgBeginPath(nvg); nvgRoundedRect(nvg, l.x, l.y, l.w, l.h, r)
    nvgFillColor(nvg, col(C.paperDeep)); nvgFill(nvg)
    if v > 0 then
        local w = max(l.h, l.w * v)
        nvgBeginPath(nvg); nvgRoundedRect(nvg, l.x, l.y, w, l.h, r)
        nvgFillPaint(nvg, nvgLinearGradient(nvg, l.x, l.y, l.x + l.w, l.y, col(C.bronze), col(C.gold)))
        nvgFill(nvg)
    end
end

local function Chip(kind, text, color, onClick)
    local lbl = UI.Label { text = text, fontSize = 13, fontWeight = "bold", fontColor = color or C.ink }
    local row = UI.Row {
        height = 30, paddingHorizontal = 8, gap = 4, alignItems = "center",
        children = {
            NineSlice { position = "absolute", left = 0, top = 0, width = "100%", height = "100%", preset = "cell" },
            Icons.Widget { kind = kind, size = 16 },
            lbl,
        },
        onClick = onClick,
    }
    return row, lbl
end

local function RailButton(kind, label, onClick)
    local sub = UI.Label { text = label, fontSize = 12, fontWeight = "bold", fontColor = C.ink }
    local colBox = UI.Column {
        width = 56, height = 58, paddingVertical = 4, alignItems = "center", justifyContent = "center", gap = 2,
        children = {
            NineSlice { position = "absolute", left = 0, top = 0, width = "100%", height = "100%", preset = "cell" },
            Icons.Widget { kind = kind, size = 19 },
            sub,
        },
        onClick = onClick,
    }
    return colBox, sub
end

local function NavTab(kind, title, id)
    local lbl = UI.Label { text = title, fontSize = 12, fontWeight = "bold", fontColor = C.paper }
    local dot = UI.Panel {
        position = "absolute", right = 12, top = 4, width = 8, height = 8,
        borderRadius = 4, backgroundColor = C.cinnabarHi,
    }
    dot:SetVisible(false)
    local tab = UI.Column {
        flexGrow = 1, flexBasis = 0, height = "100%", alignItems = "center", justifyContent = "center", gap = 2,
        children = { Icons.Widget { kind = kind, size = 24 }, lbl, dot },
        onClick = function() Hud.SwitchScreen(id) end,
    }
    return { box = tab, lbl = lbl, dot = dot, id = id }
end

local function setTextIf(key, widget, val)
    if shown[key] ~= val then
        shown[key] = val
        widget:SetText(val)
    end
end

local function closeAllModals()
    CodexScreen.Hide()
    StorageScreen.Hide()
    OrdersScreen.Hide()
    DecorScreen.Hide()
    SettingsModal.Hide()
    UpdateNotesDialog.Hide()
    GuideDialog.Hide()
end

function Hud.CheckGuides()
    if TitleOverlay.IsVisible and TitleOverlay.IsVisible() then return false end
    return GuideDialog.TryTrigger(G.screen)
end

function Hud.SwitchScreen(target)
    if (G.screen == "fire" or G.screen == "tribulation") and target ~= "fire" and target ~= "tribulation" and target ~= "result" then return end
    closeAllModals()
    G.screen = target
    ComposeScreen.Hide()
    FireScreen.Hide()
    ResultScreen.Hide()
    GardenScreen.Hide()
    MarketScreen.Hide()
    TravelScreen.Hide()
    CultivationScreen.Hide()

    if target == "compose" then
        ComposeScreen.Show()
        Audio.PlayBGM("room")
    elseif target == "fire" or target == "tribulation" then
        FireScreen.Show()
        Audio.PlayBGM("room")
    elseif target == "result" then
        ResultScreen.Show()
    elseif target == "garden" then
        GardenScreen.Show()
        Audio.PlayBGM("garden")
    elseif target == "market" then
        MarketScreen.Show()
        Audio.PlayBGM("room")
    elseif target == "travel" then
        TravelScreen.Show()
        Audio.PlayBGM("travel")
    elseif target == "cultivate" then
        CultivationScreen.Show("main")
        Audio.PlayBGM("room")
    else
        G.screen = "room"
        Audio.PlayBGM("room")
    end
    if refs.roomHud then refs.roomHud:SetVisible(G.screen == "room") end
    G.Bump()
    Hud.Refresh()
    Hud.CheckGuides()
end

function Hud.Build(scene)
    -- 1. 顶栏状态（避让平台胶囊 110px）
    refs.nameLbl  = UI.Label { text = "青崖", fontSize = 15, fontWeight = "bold", fontColor = C.ink }
    refs.realmLbl = UI.Label { text = "练气·1层", fontSize = 13, fontWeight = "bold", fontColor = C.cinnabar }
    refs.cultBar  = Bar { width = "100%", height = 7 }
    refs.cultLbl  = UI.Label { text = "0/160", fontSize = 12, fontWeight = "normal", fontColor = C.inkSoft }

    local topBar = UI.Row {
        width = "100%", height = 46, paddingLeft = 10, paddingRight = CAPSULE_W,
        alignItems = "center", gap = 8,
        children = {
            UI.Panel {
                width = 38, height = 38, alignItems = "center", justifyContent = "center",
                children = { Icons.Widget { kind = "avatar", size = 38 } },
                onClick = function() Hud.SwitchScreen("cultivate") end,
            },
            UI.Column {
                flexGrow = 1, flexBasis = 0, gap = 2,
                children = {
                    UI.Row { alignItems = "center", gap = 6, children = { refs.nameLbl, refs.realmLbl } },
                    UI.Row { alignItems = "center", gap = 6, children = {
                        UI.Panel { flexGrow = 1, flexBasis = 0, height = 7, children = { refs.cultBar } },
                        refs.cultLbl,
                    } },
                },
            },
        },
    }

    -- 2. 资源行
    local stoneChip, stoneLbl = Chip("stone", "120", C.ink, function() Hud.SwitchScreen("market") end)
    local lifeChip,  lifeLbl  = Chip("hourglass", "16/100岁", C.ink, function() Hud.SwitchScreen("cultivate") end)
    local termChip,  termLbl  = Chip("scroll", "立春·木", C.good, function() OrdersScreen.Show("season") end)
    refs.stoneLbl, refs.lifeLbl, refs.termLbl = stoneLbl, lifeLbl, termLbl

    refs.settingsBadge = Components.UpdateBadge()
    local gearBtn = UI.Panel {
        width = 34, height = 34, alignItems = "center", justifyContent = "center", overflow = "visible",
        children = {
            NineSlice { position = "absolute", left = 0, top = 0, width = "100%", height = "100%", preset = "cell" },
            Icons.Widget { kind = "gear", size = 20 },
            refs.settingsBadge,
        },
        onClick = function() SettingsModal.Show() end,
    }

    local resBar = UI.Row {
        width = "100%", height = 38, paddingHorizontal = 10, alignItems = "center", gap = 6, overflow = "visible",
        children = { stoneChip, lifeChip, termChip, UI.Spacer(), gearBtn },
    }

    -- 3. 中部舞台（左右侧边栏 + 引导气泡 + 全局顶部 Toast）
    local ordBtn = RailButton("scroll", "委托", function() OrdersScreen.Show("orders") end)
    local fyBtn, fyLbl
    fyBtn, fyLbl = RailButton("pouch", "福缘", function()
        if AdService.Remaining(G.state, "fuyuan") <= 0 then
            G.Toast("今日福缘已尽", "info"); return
        end
        if fyLbl then fyLbl:SetText("加载中") end
        AdService.ShowRewarded(G.state, "fuyuan", {
            onRestore = function()
                if fyLbl then fyLbl:SetText("福缘") end
            end,
            onReward = function()
                local gain = 80 * (5 ^ ((G.state.player.realm or 1) - 1))
                G.state.stones = G.state.stones + gain
                G.Toast("福缘灵石+" .. Theme.FormatNum(gain), "gold")
                G.Bump()
            end,
            onFail = function() G.Toast("广告暂未就绪", "info") end,
        })
    end)
    refs.fyBtn = fyBtn

    local leftRail = UI.Column {
        position = "absolute", left = 10, top = 8, gap = 8,
        children = { ordBtn, fyBtn },
    }

    local codexBtn, codexLbl = RailButton("book", "丹录", function() CodexScreen.Show("pill") end)
    local achBtn = RailButton("achieve", "成就", function() CodexScreen.Show("ach") end)
    local decBtn = RailButton("ding", "陈设", function() DecorScreen.Show() end)
    refs.codexLbl = codexLbl

    local rightRail = UI.Column {
        position = "absolute", right = 10, top = 8, gap = 8,
        children = { codexBtn, achBtn, decBtn },
    }

    refs.tutLbl = UI.Label { text = "", fontSize = 13, fontWeight = "bold", fontColor = C.ink }
    refs.tutBox = UI.Row {
        position = "absolute", bottom = 48, alignSelf = "center", paddingHorizontal = 18, paddingVertical = 8,
        children = {
            NineSlice { position = "absolute", left = 0, top = 0, width = "100%", height = "100%", preset = "pill_bar" },
            refs.tutLbl,
        },
    }
    refs.tutBox:SetVisible(false)

    refs.toastLbl = UI.Label { text = "", fontSize = 15, fontWeight = "bold", fontColor = C.ink }
    refs.toastBox = UI.Row {
        position = "absolute", top = 66, alignSelf = "center", paddingHorizontal = 20, paddingVertical = 9,
        zIndex = 120, pointerEvents = "none",
        children = {
            NineSlice { position = "absolute", left = 0, top = 0, width = "100%", height = "100%", preset = "pill_bar" },
            refs.toastLbl,
        },
    }
    refs.toastBox:SetVisible(false)

    refs.stage = UI.Panel {
        width = "100%", flexGrow = 1, pointerEvents = "box-none",
        children = { leftRail, rightRail, refs.tutBox },
    }
    scene.stage = refs.stage

    -- 4. 底部炉况卡 + 操作行 + 一级导航
    refs.furnaceTitle = UI.Label { text = "一品丹炉", fontSize = 15, fontWeight = "bold", fontColor = C.ink }
    refs.furnaceSub   = UI.Label { text = "当令木：木性君药+5", fontSize = 13, fontWeight = "normal", fontColor = C.inkSoft }
    local statusCard = UI.Row {
        width = "100%", height = 58, paddingHorizontal = 14, paddingVertical = 4, alignItems = "center", gap = 10,
        children = {
            NineSlice { position = "absolute", left = 0, top = 0, width = "100%", height = "100%", preset = "panel" },
            Icons.Widget { kind = "ding", size = 30 },
            UI.Column { flexGrow = 1, gap = 2, children = { refs.furnaceTitle, refs.furnaceSub } },
        },
        onClick = function() Hud.SwitchScreen("cultivate"); CultivationScreen.Show("furnace") end,
    }

    local herbBtn = Components.GameButton {
        text = "药柜", width = 78, height = 46,
        onClick = function() StorageScreen.Show("herb") end,
    }
    local pillBtn = Components.GameButton {
        text = "丹柜", width = 78, height = 46,
        onClick = function() StorageScreen.Show("pill") end,
    }
    local brewBtn = Components.GameButton {
        text = "开炉炼丹", variant = "primary", icon = "fire", grow = true, height = 46, fontSize = 17,
        onClick = function() Hud.SwitchScreen("compose") end,
    }
    local actRow = UI.Row { width = "100%", gap = 8, children = { herbBtn, pillBtn, brewBtn } }

    local navTabs = {
        NavTab("house",    "丹房", "room"),
        NavTab("sprout",   "药圃", "garden"),
        NavTab("coin",     "坊市", "market"),
        NavTab("mountain", "历练", "travel"),
        NavTab("lotus",    "修行", "cultivate"),
    }
    refs.navTabs = navTabs
    local navChildren = {}
    for _, nt in ipairs(navTabs) do navChildren[#navChildren + 1] = nt.box end
    local navBar = UI.Row {
        width = "100%", height = 62, flexShrink = 0, backgroundColor = C.navBg, alignItems = "center",
        children = navChildren,
    }
    refs.navBar = navBar

    local bottomCol = UI.Column {
        width = "100%", paddingHorizontal = 10, paddingBottom = 6, gap = 6,
        children = { statusCard, actRow },
    }

    local roomHud = UI.Column {
        position = "absolute", left = 0, top = 0, width = "100%", height = "100%", pointerEvents = "box-none",
        children = { topBar, resBar, refs.stage, bottomCol },
    }
    refs.roomHud = roomHud

    -- 挂载全部子页面与弹窗（所有常规页面置于 contentHost 内，底部常驻 navBar 始终固定可见）
    local sCompose   = ComposeScreen.Build(function() Hud.SwitchScreen("room") end, function() Hud.SwitchScreen("fire") end)
    local sFire      = FireScreen.Build()
    local sResult    = ResultScreen.Build(function() Hud.SwitchScreen("room") end, function() Hud.SwitchScreen("compose") end)
    local sGarden    = GardenScreen.Build(function() Hud.SwitchScreen("room") end)
    local sMarket    = MarketScreen.Build(function() Hud.SwitchScreen("room") end)
    local sTravel    = TravelScreen.Build(function() Hud.SwitchScreen("room") end)
    local sCultivate = CultivationScreen.Build(function() Hud.SwitchScreen("room") end)

    local mCodex   = CodexScreen.Build(function() CodexScreen.Hide() end)
    local mStorage = StorageScreen.Build(function() StorageScreen.Hide() end)
    local mOrders  = OrdersScreen.Build(function() OrdersScreen.Hide() end)
    local mDecor   = DecorScreen.Build(function() DecorScreen.Hide() end)
    local mNotes   = UpdateNotesDialog.Build()
    local mSet, mReset1, mReset2 = SettingsModal.Build(
        function() Hud.SwitchScreen("room") end,
        function() Hud.CheckGuides() end
    )
    local mTitle   = TitleOverlay.Build(function(res)
        if res and res.data then G.ApplyLoadedData(res.data) end
        Hud.Refresh()
        Hud.CheckGuides()
    end)
    local mGuide   = GuideDialog.Build()
    local mAscend, mLifespan, mOffline = FateModals.Build(function() Hud.SwitchScreen("room") end)

    -- RoomView 热点事件绑定
    scene.props.onHotspot = function(id)
        Audio.Unlock()
        if id == "ding" then Hud.SwitchScreen("compose")
        elseif id == "cabinet" then StorageScreen.Show("herb")
        elseif id == "shelf"   then StorageScreen.Show("pill")
        elseif id == "desk"    then CodexScreen.Show("pill")
        elseif id == "cushion" then Hud.SwitchScreen("cultivate")
        elseif id == "door"    then Hud.SwitchScreen("travel")
        elseif id == "cat"     then G.PetCat()
        end
    end

    local contentHost = UI.Panel {
        width = "100%", flexGrow = 1, overflow = "hidden", pointerEvents = "box-none",
        children = { scene, roomHud, sCompose, sGarden, sMarket, sTravel, sCultivate },
    }
    local mainShell = UI.Column {
        width = "100%", height = "100%", pointerEvents = "box-none",
        children = { contentHost, navBar },
    }

    local safe = UI.SafeAreaView {
        nativeMenuInset = false,
        width = "100%", height = "100%",
        children = {
            mainShell,
            sFire, sResult,
            mCodex, mStorage, mOrders, mDecor,
            mSet, mReset1, mReset2, mNotes, mTitle, mAscend, mLifespan, mOffline, mGuide,
            refs.toastBox,
        },
        onPointerDown = function() Audio.Unlock() end,
    }

    Hud.Refresh()
    return safe
end

function Hud.Refresh()
    local s = G.state
    if not s or not refs.nameLbl then return end
    local p = s.player

    setTextIf("name", refs.nameLbl, p.name or "青崖")
    setTextIf("realm", refs.realmLbl, G.RealmText())
    local req = G.ReqCult()
    refs.cultBar.value = min(1, p.cult / max(1, req))
    setTextIf("cult", refs.cultLbl, Theme.FormatNum(p.cult) .. "/" .. Theme.FormatNum(req))

    setTextIf("stones", refs.stoneLbl, Theme.FormatNum(s.stones))
    setTextIf("life", refs.lifeLbl, Calendar.FormatAge(s))
    refs.lifeLbl:SetFontColor(Calendar.IsLifespanWarning(s) and C.bad or C.ink)

    local term = Calendar.CurrentTerm(s)
    local wx = Defs.WX[term.wx]
    setTextIf("term", refs.termLbl, term.name .. "·" .. wx.name)
    refs.termLbl:SetFontColor(wx.color)

    setTextIf("codex", refs.codexLbl, G.KnownCount() .. "/" .. G.CollectionTotal())
    setTextIf("furnace", refs.furnaceTitle, Defs.GRADE_NAME[s.furnace] .. "丹炉")
    setTextIf("fsub", refs.furnaceSub, string.format("当令%s：%s性君药+5", wx.name, wx.name))

    refs.settingsBadge:SetVisible(G.HasUnreadNotes())

    -- 一级导航红点（药圃成熟）与高亮（配伍页归属丹房）
    local readyG = Garden.ReadyCount(s)
    local activeNav = (G.screen == "compose") and "room" or G.screen
    for _, nt in ipairs(refs.navTabs) do
        nt.lbl:SetFontColor(activeNav == nt.id and C.gold or C.paper)
        if nt.id == "garden" then
            nt.dot:SetVisible(readyG > 0)
        end
    end

    -- 新手引导小气泡已升级为 GuideDialog NPC 渐进对话弹窗，保留 tutBox 兼容禁用
    if refs.tutBox then refs.tutBox:SetVisible(false) end

    if refs.roomHud then refs.roomHud:SetVisible(G.screen == "room") end

    -- 自动流转屏幕状态机（火候结束→丹劫→结算）
    if G.screen ~= lastScreen then
        lastScreen = G.screen
        if G.screen == "fire" or G.screen == "tribulation" then
            ComposeScreen.Hide(); ResultScreen.Hide(); FireScreen.Show(); Hud.CheckGuides()
        elseif G.screen == "result" then
            FireScreen.Hide(); ResultScreen.Show()
        end
    end

    -- 寿元耗尽与离线收益弹窗检测（避开炼丹结算、开屏弹窗及新手引导）
    if not TitleOverlay.IsVisible() and not GuideDialog.IsVisible()
        and G.screen ~= "fire" and G.screen ~= "tribulation" and G.screen ~= "result" then
        if Calendar.IsLifespanExhausted(G.state)
            and not FateModals.IsLifespanVisible()
            and not FateModals.IsAscendVisible() then
            FateModals.ShowLifespan()
        elseif G.pendingOffline
            and not FateModals.IsLifespanVisible()
            and not FateModals.IsAscendVisible()
            and not FateModals.IsOfflineVisible() then
            FateModals.ShowOffline()
        end
    end
end

function Hud.Tick(dt)
    if G.version ~= shown.ver then
        shown.ver = G.version
        Hud.Refresh()
    end
    if G.screen == "fire" or G.screen == "tribulation" then
        FireScreen.Refresh()
    elseif G.screen == "travel" and G.travelSession then
        TravelScreen.Tick(dt)
    end
    if G.toast.seq ~= toastSeq then
        toastSeq = G.toast.seq
        if G.toast.text ~= "" then
            local k = G.toast.kind
            local tc = (k == "good" and C.good) or (k == "bad" and C.bad) or (k == "gold" and C.cinnabar) or C.ink
            refs.toastLbl:SetFontColor(tc)
            refs.toastLbl:SetText(G.toast.text)
            refs.toastBox:SetVisible(true)
            toastT = TOAST_TIME
        end
    end
    if toastT > 0 then
        toastT = toastT - dt
        if toastT <= 0 then
            toastT = 0
            refs.toastBox:SetVisible(false)
        end
    end
end

return Hud
