-- ============================================================================
-- OrdersScreen：委托板（富媒体单列卡：头像+徽章 / 封面 / 完成印）+ 节气日历活动
-- ============================================================================

local UI = require("urhox-libs/UI")
local Theme = require("ui/Theme")
local Atlas = require("ui/Atlas")
local NineSlice = require("ui/NineSlice")
local Components = require("ui/Components")
local Defs = require("data/Defs")
local Pills = require("data/Pills")
local OrdersData = require("data/OrdersData")
local Orders = require("game/Orders")
local Calendar = require("game/Calendar")
local Audio = require("game/Audio")
local G = require("game/GameState")

local OrdersScreen = {}
local C = Theme.C

local root, tabBtns, refreshBtn, ordersCol, seasonCol
local rows = {}
local seasonTermLbl, seasonWxLbl, seasonEvTitle, seasonEvDesc, seasonEvBtn
local mode = "orders" -- orders / season

local function tierName(id)
    for _, t in ipairs(Defs.TIERS) do if t.id == id then return t.name end end
    return "下品"
end

function OrdersScreen.Build(onClose)
    tabBtns = {}
    local b1 = Components.GameButton { text = "委托板", grow = true, height = 36, onClick = function() mode = "orders"; OrdersScreen.Refresh() end }
    local b2 = Components.GameButton { text = "节气令", grow = true, height = 36, onClick = function() mode = "season"; OrdersScreen.Refresh() end }
    tabBtns.orders, tabBtns.season = b1, b2

    rows = {}
    local rowWidgets = {}
    for i = 1, 3 do
        local avatar = Components.HeroStage { width = 44, height = 44, glowColor = C.goldSoft }
        local cover  = Components.HeroStage { width = 52, height = 52, glowColor = C.bronze }
        local clientLbl = UI.Label { text = "", fontSize = 14, fontWeight = "bold", fontColor = C.wood }
        local badgeLbl  = UI.Label { text = "", fontSize = 13, fontWeight = "normal", fontColor = C.cinnabar }
        local titleLbl  = UI.Label { text = "", fontSize = 15, fontWeight = "bold", fontColor = C.ink }
        local rewardLbl = UI.Label { text = "", fontSize = 13, fontWeight = "normal", fontColor = C.inkSoft }
        local sealLbl   = UI.Label { text = "", fontSize = 13, fontWeight = "bold", fontColor = C.bad }
        sealLbl:SetVisible(false)
        local btn = Components.GameButton {
            text = "交付", variant = "primary", width = 74, height = 38,
            onClick = function()
                local ok, msg = Orders.Deliver(G.state, i)
                Audio.PlaySFX(ok and "success" or "fail")
                G.Toast(msg, ok and "gold" or "bad")
                G.Bump(); OrdersScreen.Refresh()
            end,
        }
        local card = UI.Row {
            width = "100%", padding = 10, alignItems = "center", gap = 8,
            children = {
                NineSlice { position = "absolute", left = 0, top = 0, width = "100%", height = "100%", preset = "cell" },
                cover,
                UI.Column {
                    flexGrow = 1, flexBasis = 0, gap = 2,
                    children = {
                        UI.Row { alignItems = "center", gap = 6, children = { avatar, clientLbl, badgeLbl } },
                        titleLbl,
                        rewardLbl,
                    },
                },
                UI.Column { gap = 4, alignItems = "center", children = { btn, sealLbl } },
            },
        }
        card._avatar, card._cover, card._client, card._badge = avatar, cover, clientLbl, badgeLbl
        card._title, card._reward, card._btn, card._seal = titleLbl, rewardLbl, btn, sealLbl
        rows[i] = card
        rowWidgets[#rowWidgets + 1] = card
    end
    ordersCol = UI.Column { position = "absolute", left = 0, top = 0, width = "100%", gap = 8, children = rowWidgets }
    refreshBtn = Components.GameButton {
        text = "刷新", variant = "secondary", width = 86, height = 36,
        onClick = function()
            local ok, msg = Orders.RefreshManually(G.state)
            Audio.PlaySFX(ok and "success" or "fail")
            G.Toast(msg, ok and "gold" or "bad")
            G.Bump(); OrdersScreen.Refresh()
        end,
    }

    seasonTermLbl = UI.Label { text = "立春 · 第1/15天", fontSize = 18, fontWeight = "bold", fontColor = C.ink }
    seasonWxLbl   = UI.Label { text = "当令木：木性君药品质+5", fontSize = 15, fontWeight = "normal", fontColor = C.good }
    seasonEvTitle = UI.Label { text = "暂无时令盛会", fontSize = 16, fontWeight = "bold", fontColor = C.wood }
    seasonEvDesc  = UI.Label { text = "春木夏火秋金冬水，顺时而炼", fontSize = 14, fontWeight = "normal", fontColor = C.inkSoft, whiteSpace = "normal", width = "100%" }
    seasonEvBtn = Components.GameButton {
        text = "领时令礼", variant = "primary", grow = true,
        onClick = function()
            local ev = Calendar.ActiveEvent(G.state)
            if not ev then return end
            G.state.flags.evClaimed = G.state.flags.evClaimed or {}
            local key = ev.id .. "_" .. G.state.time.term
            if G.state.flags.evClaimed[key] then G.Toast("本节气已领过", "info"); return end
            if ev.herbId and (G.state.herbs[ev.herbId] or 0) < (ev.herbCount or 1) then
                G.Toast("草药不足", "bad"); return
            end
            if ev.herbId then G.state.herbs[ev.herbId] = G.state.herbs[ev.herbId] - ev.herbCount end
            G.state.flags.evClaimed[key] = true
            G.state.stones = G.state.stones + (ev.bonusStones or 200)
            if ev.rewardDecor then G.state.decorOwned[ev.rewardDecor] = true end
            Audio.PlaySFX("success")
            G.Toast("获时令厚礼！", "gold")
            G.Bump(); OrdersScreen.Refresh()
        end,
    }
    ordersCol = UI.Column { position = "absolute", left = 0, top = 0, width = "100%", gap = 8, children = rowWidgets }
    local seasonStage = UI.Column {
        position = "absolute", left = 0, top = 0, width = "100%", gap = 10, alignItems = "center", padding = 10,
        children = {
            Components.HeroStage { width = 96, height = 96, imgPath = "image/ui/icon_hourglass.png", glowColor = C.gold },
            seasonTermLbl, seasonWxLbl, seasonEvTitle, seasonEvDesc,
            UI.Row { width = "100%", children = { seasonEvBtn } },
        },
    }
    seasonCol = seasonStage
    seasonCol:SetVisible(false)

    local bodyWrap = UI.Panel {
        width = "100%", height = 310, flexShrink = 0,
        children = { ordersCol, seasonCol },
    }

    root = Components.ModalShell {
        title = "坊市委托",
        height = 436,
        zIndex = 60,
        onClose = onClose,
        children = {
            UI.Row { width = "100%", gap = 8, alignItems = "center", children = { b1, b2, refreshBtn } },
            bodyWrap,
        },
    }
    root:SetVisible(false)
    return root
end

function OrdersScreen.Refresh()
    if not root or not G.state then return end
    tabBtns.orders:SetVariant(mode == "orders" and "primary" or "secondary")
    tabBtns.season:SetVariant(mode == "season" and "primary" or "secondary")
    refreshBtn:SetVisible(mode == "orders")
    ordersCol:SetVisible(mode == "orders")
    seasonCol:SetVisible(mode == "season")

    if mode == "orders" then
        local cost = Orders.RefreshCost()
        local canRefresh = Orders.CanRefresh(G.state)
        refreshBtn:SetText("刷新" .. cost .. "石")
        refreshBtn:SetDisabled((not canRefresh) or (G.state.stones or 0) < cost)

        for i = 1, 3 do
            local ord = G.state.orders[i]
            local row = rows[i]
            if ord then
                local client = OrdersData.CLIENTS[ord.client]
                local pill = Pills.byId[ord.pillId]
                row._avatar.imgPath = Atlas.PortraitImg(client.avatar)
                row._cover.imgPath = Atlas.PillImg(ord.pillId)
                row._client:SetText(client.name)
                row._badge:SetText("[" .. client.badge .. "]")
                row._title:SetText(string.format("%s×%d (%s↑)", pill.name, ord.count, tierName(ord.minTier)))
                row._reward:SetText(string.format("赏%d石 · 限%d天", ord.rewardStones, math.max(0, ord.daysLeft)))
                if ord.done then
                    row._btn:SetText("已交付"); row._btn:SetDisabled(true)
                    row._cover.locked = true
                    row._seal:SetText("[已结]"); row._seal:SetFontColor(C.good); row._seal:SetVisible(true)
                elseif ord.daysLeft < 0 then
                    row._btn:SetText("已逾期"); row._btn:SetDisabled(true)
                    row._cover.locked = true
                    row._seal:SetText("[已逾期]"); row._seal:SetFontColor(C.bad); row._seal:SetVisible(true)
                else
                    local has = Orders.AvailableCount(G.state, ord)
                    row._btn:SetText("交付"); row._btn:SetDisabled(has < ord.count)
                    row._cover.locked = false
                    row._seal:SetVisible(false)
                end
                row:SetVisible(true)
            else
                row:SetVisible(false)
            end
        end
    else
        local term = Calendar.CurrentTerm(G.state)
        local wx = Defs.WX[term.wx]
        seasonTermLbl:SetText(string.format("%s · 第%d/15天", term.name, G.state.time.termDay))
        seasonWxLbl:SetText("当令" .. wx.name .. "：该行君药品质+5")
        local ev = Calendar.ActiveEvent(G.state)
        if ev then
            seasonEvTitle:SetText(ev.name)
            seasonEvDesc:SetText(ev.desc)
            seasonEvBtn:SetVisible(true)
        else
            seasonEvTitle:SetText("本节气暂无盛会")
            seasonEvDesc:SetText("端午与冬至期间可参与节气赠礼")
            seasonEvBtn:SetVisible(false)
        end
    end
end

function OrdersScreen.Show(initMode)
    if initMode then mode = initMode end
    OrdersScreen.Refresh()
    if root then root:SetVisible(true) end
end

function OrdersScreen.Hide()
    if root then root:SetVisible(false) end
end

return OrdersScreen
