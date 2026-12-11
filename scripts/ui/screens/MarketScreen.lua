-- ============================================================================
-- MarketScreen：青云坊市（掌柜立于木柜后药铺内景 + 4×4 雕木货架即柜台正面 + 底部购入栏）
-- ============================================================================

local UI = require("urhox-libs/UI")
local Theme = require("ui/Theme")
local Atlas = require("ui/Atlas")
local Icons = require("ui/Icons")
local NineSlice = require("ui/NineSlice")
local Components = require("ui/Components")
local Defs = require("data/Defs")
local Market = require("game/Market")
local AdService = require("game/AdService")
local Audio = require("game/Audio")
local G = require("game/GameState")

local MarketScreen = {}
local C = Theme.C
local col = Theme.nvg
local min, max = math.min, math.max

local PAGE_SIZE = 16
local COLS = 4
local ROWS = 4
local GRID_GAP = 5

-- 预建只读颜色常量（Render 内零表分配）
local BG_SCRIM_TOP = { 42, 24, 14, 150 }
local BG_SCRIM_CLR = { 42, 24, 14, 0 }
local CAB_BG       = { 54, 32, 20, 224 }
local CAB_INNER    = { 72, 44, 28, 198 }
local CAB_RIM_DARK = { 34, 18, 10, 255 }
local CAB_RIM_GOLD = { 201, 154, 59, 175 }

-- 上半区药铺内景控件：锚定顶部少量裁边保掌柜头顶留白，底部紧贴木柜台沿
local ShopHeaderBg = UI.Widget:Extend("MarketShopHeaderBg")
function ShopHeaderBg:Init(props)
    props = props or {}
    props.pointerEvents = "none"
    UI.Widget.Init(self, props)
end
function ShopHeaderBg:Render(nvg)
    local l = self:GetAbsoluteLayout()
    if l.w <= 2 or l.h <= 2 then return end
    local id = Atlas.Get(nvg, "image/bg/bg_market_top.png")
    if id and type(_G.nvgImageSize) == "function" and type(_G.nvgImagePattern) == "function" then
        local iw, ih = _G.nvgImageSize(nvg, id)
        if iw and iw > 0 and ih and ih > 0 then
            local s = max(l.w / iw, l.h / ih)
            local dw, dh = iw * s, ih * s
            local dx = l.x + (l.w - dw) * 0.5
            local overflowY = max(0, dh - l.h)
            local dy = l.y - overflowY * 0.14
            nvgSave(nvg)
            nvgIntersectScissor(nvg, l.x, l.y, l.w, l.h)
            local paint = _G.nvgImagePattern(nvg, dx, dy, dw, dh, 0, id, 1.0)
            nvgBeginPath(nvg); nvgRect(nvg, l.x, l.y, l.w, l.h)
            nvgFillPaint(nvg, paint); nvgFill(nvg)
            nvgRestore(nvg)
        end
    else
        nvgBeginPath(nvg); nvgRect(nvg, l.x, l.y, l.w, l.h)
        nvgFillColor(nvg, col(C.paper)); nvgFill(nvg)
    end
    -- 顶部木梁微压暗渐变，确保顶栏按钮与牌匾清晰可读
    nvgBeginPath(nvg); nvgRect(nvg, l.x, l.y, l.w, 46)
    nvgFillPaint(nvg, nvgLinearGradient(nvg, l.x, l.y, l.x, l.y + 46, col(BG_SCRIM_TOP), col(BG_SCRIM_CLR)))
    nvgFill(nvg)
end

-- 下半区雕木柜台正面底墙
local CabinetWallBg = UI.Widget:Extend("MarketCabinetWallBg")
function CabinetWallBg:Init(props)
    props = props or {}
    props.pointerEvents = "none"
    UI.Widget.Init(self, props)
end
function CabinetWallBg:Render(nvg)
    local l = self:GetAbsoluteLayout()
    if l.w <= 2 or l.h <= 2 then return end
    if not Atlas.DrawCover(nvg, "image/bg/bg_market.png", l.x, l.y, l.w, l.h, 1.0) then
        nvgBeginPath(nvg); nvgRect(nvg, l.x, l.y, l.w, l.h)
        nvgFillColor(nvg, col(C.woodDark)); nvgFill(nvg)
    end
end

-- 4×4 雕木药柜嵌框
local CabinetFrame = UI.Widget:Extend("MarketCabinetFrame")
function CabinetFrame:Init(props)
    props = props or {}
    props.pointerEvents = "none"
    UI.Widget.Init(self, props)
end
function CabinetFrame:Render(nvg)
    local l = self:GetAbsoluteLayout()
    if l.w <= 4 or l.h <= 4 then return end
    nvgBeginPath(nvg); nvgRoundedRect(nvg, l.x, l.y + 2, l.w, l.h, 12)
    nvgFillColor(nvg, col(CAB_RIM_DARK)); nvgFill(nvg)
    nvgBeginPath(nvg); nvgRoundedRect(nvg, l.x, l.y, l.w, l.h, 12)
    nvgFillColor(nvg, col(CAB_BG)); nvgFill(nvg)
    nvgBeginPath(nvg); nvgRoundedRect(nvg, l.x + 4, l.y + 4, l.w - 8, l.h - 8, 9)
    nvgFillColor(nvg, col(CAB_INNER)); nvgFill(nvg)
    nvgBeginPath(nvg); nvgRoundedRect(nvg, l.x + 3, l.y + 3, l.w - 6, l.h - 6, 10)
    nvgStrokeColor(nvg, col(CAB_RIM_GOLD)); nvgStrokeWidth(nvg, 1.4); nvgStroke(nvg)
    nvgBeginPath(nvg); nvgRoundedRect(nvg, l.x, l.y, l.w, l.h, 12)
    nvgStrokeColor(nvg, col(CAB_RIM_DARK)); nvgStrokeWidth(nvg, 1.8); nvgStroke(nvg)
end

local root, tabBtns, cards, pagerBar, stonesLbl
local detTitle, detSub, buyBtn, refreshBtn
local cat = "herb" -- herb / seed / recipe / mat
local page = 1
local selIdx = 1
local filtered = {}

local function imgForItem(it)
    if it.kind == "herb" or it.kind == "seed" then return Atlas.HerbImg(it.id)
    elseif it.kind == "recipe" then return Atlas.UiImg("icon_recipe")
    else return Atlas.MatImg(it.id) end
end

local function buildFiltered()
    filtered = {}
    local m = G.state.market
    if not m then return end
    for rawIdx, it in ipairs(m.items) do
        if it.kind == cat and it.qty > 0 then
            filtered[#filtered + 1] = { rawIdx = rawIdx, item = it }
        end
    end
    local tp = max(1, math.ceil(#filtered / PAGE_SIZE))
    page = min(page, tp)
    selIdx = min(selIdx, max(1, #filtered))
end

function MarketScreen.Build(onBack)
    local titlePlaque = UI.Row {
        height = 32, paddingHorizontal = 12, alignItems = "center", justifyContent = "center",
        children = {
            NineSlice { position = "absolute", left = 0, top = 0, width = "100%", height = "100%", preset = "pill_bar" },
            UI.Label { text = "青云坊市", fontSize = 16, fontWeight = "bold", fontColor = C.ink },
        },
    }
    stonesLbl = UI.Label { text = "0", fontSize = 13, fontWeight = "bold", fontColor = C.ink }
    local stoneChip = UI.Row {
        height = 28, paddingHorizontal = 8, gap = 4, alignItems = "center", justifyContent = "center",
        children = {
            NineSlice { position = "absolute", left = 0, top = 0, width = "100%", height = "100%", preset = "cell" },
            Icons.Widget { kind = "stone", size = 15 },
            stonesLbl,
        },
    }
    local topBar = UI.Row {
        width = "100%", height = 34, flexShrink = 0, paddingRight = 110,
        alignItems = "center", justifyContent = "space-between",
        children = {
            Components.GameButton { text = "返回", width = 58, height = 30, fontSize = 14, onClick = onBack },
            titlePlaque,
            stoneChip,
        },
    }

    local counterRibbon = UI.Row {
        height = 28, flexShrink = 0, paddingHorizontal = 18, alignItems = "center", justifyContent = "center",
        children = {
            NineSlice { position = "absolute", left = 0, top = 0, width = "100%", height = "100%", preset = "pill_bar" },
            UI.Label { text = "王掌柜 · 当令药材八五折", fontSize = 14, fontWeight = "bold", fontColor = C.ink },
        },
    }

    -- 上半区：王掌柜站立于药铺木柜台后方的沉浸场景 + 贴底柜台横幅
    local shopHeader = UI.Column {
        width = "100%", height = "32%", minHeight = 198, maxHeight = 248, flexShrink = 0,
        paddingHorizontal = 10, paddingTop = 6, paddingBottom = 2,
        justifyContent = "space-between", alignItems = "center",
        children = {
            ShopHeaderBg { position = "absolute", left = 0, top = 0, width = "100%", height = "100%" },
            topBar,
            counterRibbon,
        },
    }

    tabBtns = {}
    local tabs = { { id = "herb", name = "药材" }, { id = "seed", name = "种子" }, { id = "recipe", name = "丹方" }, { id = "mat", name = "炉材" } }
    local tabRowChildren = {}
    for _, tb in ipairs(tabs) do
        local b = Components.GameButton {
            text = tb.name, grow = true, height = 30, fontSize = 14,
            onClick = function() cat = tb.id; page = 1; selIdx = 1; MarketScreen.Refresh() end,
        }
        tabBtns[tb.id] = b
        tabRowChildren[#tabRowChildren + 1] = b
    end

    -- 4 行 × 4 列等分纯图货架（自适应填满柜台，翻页/切类 0px 跳变，格内 0 行文字）
    cards = {}
    local rowNodes = {}
    local slotIdx = 0
    for _ = 1, ROWS do
        local rowCells = {}
        for _ = 1, COLS do
            slotIdx = slotIdx + 1
            local mySlot = slotIdx
            local slot = Components.PureSlot {
                flexGrow = 1, flexBasis = 0, height = "100%",
                onClick = function()
                    selIdx = (page - 1) * PAGE_SIZE + mySlot
                    MarketScreen.Refresh()
                end,
            }
            cards[mySlot] = slot
            rowCells[#rowCells + 1] = slot
        end
        rowNodes[#rowNodes + 1] = UI.Row {
            width = "100%", flexGrow = 1, flexBasis = 0, gap = GRID_GAP,
            children = rowCells,
        }
    end
    local gridWrap = UI.Column {
        width = "100%", flexGrow = 1, gap = GRID_GAP,
        children = rowNodes,
    }

    pagerBar = Components.PagerBar {
        height = 28, btnHeight = 26, labelColor = C.paper,
        onPrev = function() if page > 1 then page = page - 1; selIdx = (page - 1) * PAGE_SIZE + 1; MarketScreen.Refresh() end end,
        onNext = function()
            local tp = max(1, math.ceil(#filtered / PAGE_SIZE))
            if page < tp then page = page + 1; selIdx = (page - 1) * PAGE_SIZE + 1; MarketScreen.Refresh() end
        end,
    }

    local cabinetBox = UI.Column {
        width = "100%", flexGrow = 1, paddingHorizontal = 8, paddingTop = 7, paddingBottom = 5, gap = 5,
        children = {
            CabinetFrame { position = "absolute", left = 0, top = 0, width = "100%", height = "100%" },
            UI.Row { width = "100%", height = 30, flexShrink = 0, gap = 6, children = tabRowChildren },
            gridWrap,
            pagerBar,
        },
    }

    detTitle = UI.Label { text = "请选商品", fontSize = 16, fontWeight = "bold", fontColor = C.ink }
    detSub   = UI.Label { text = "", fontSize = 13, fontWeight = "normal", fontColor = C.inkSoft }
    buyBtn = Components.GameButton {
        text = "购入", variant = "primary", width = 88, height = 38,
        onClick = function()
            local ent = filtered[selIdx]
            if not ent then return end
            local ok, msg = Market.Buy(G.state, ent.rawIdx, 1)
            Audio.PlaySFX(ok and "click" or "fail")
            G.Toast(msg, ok and "good" or "bad")
            G.Bump(); MarketScreen.Refresh()
        end,
    }
    refreshBtn = Components.GameButton {
        text = "刷新", variant = "secondary", width = 72, height = 38,
        onClick = function()
            refreshBtn:SetDisabled(true)
            refreshBtn:SetText("广告加载中")
            AdService.ShowRewarded(G.state, "market", {
                onRestore = function()
                    refreshBtn:SetText("刷新")
                    refreshBtn:SetDisabled(false)
                end,
                onReward = function()
                    Market.BuildStock(G.state)
                    G.Toast("货架已上新", "gold")
                    G.Bump(); MarketScreen.Refresh()
                end,
                onFail = function() G.Toast("广告暂未就绪", "info") end,
            })
        end,
    }

    local dock = UI.Row {
        width = "100%", height = 62, flexShrink = 0,
        paddingHorizontal = 14, paddingVertical = 8, alignItems = "center", justifyContent = "space-between", gap = 8,
        children = {
            NineSlice { position = "absolute", left = 0, top = 0, width = "100%", height = "100%", preset = "panel" },
            UI.Column { flexGrow = 1, flexBasis = 0, gap = 2, children = { detTitle, detSub } },
            UI.Row { gap = 6, children = { refreshBtn, buyBtn } },
        },
    }

    -- 下半区：雕木柜台正面墙（紧接上半区木柜台沿，无贴纸、无多余空墙）
    local lowerBody = UI.Column {
        width = "100%", flexGrow = 1,
        paddingHorizontal = 8, paddingTop = 5, paddingBottom = 6, gap = 5,
        children = {
            CabinetWallBg { position = "absolute", left = 0, top = 0, width = "100%", height = "100%" },
            cabinetBox,
            dock,
        },
    }

    root = UI.Column {
        position = "absolute", left = 0, top = 0, width = "100%", height = "100%",
        children = { shopHeader, lowerBody },
    }
    root:SetVisible(false)
    return root
end

function MarketScreen.Refresh()
    if not root or not G.state then return end
    if stonesLbl then stonesLbl:SetText(Theme.FormatNum(G.state.stones or 0)) end
    for k, b in pairs(tabBtns) do b:SetVariant(cat == k and "primary" or "secondary") end
    buildFiltered()
    local tp = max(1, math.ceil(#filtered / PAGE_SIZE))
    pagerBar:SetPage(page, tp)

    local sIdx = (page - 1) * PAGE_SIZE
    for i = 1, PAGE_SIZE do
        local idx = sIdx + i
        local ent = filtered[idx]
        local card = cards[i]
        if ent then
            local it = ent.item
            card.empty = false
            card.grade = it.grade or 1
            card.imgPath = imgForItem(it)
            card.glowColor = it.discount and C.good or nil
            card.selected = (idx == selIdx)
            card.badgeText = Theme.FormatNum(it.price) .. "石"
            card.badgeColor = it.discount and C.good or C.cinnabar
            card:SetVisible(true)
        else
            card.empty = true
            card.grade = nil
            card.imgPath = nil
            card.glowColor = nil
            card.selected = false
            card.badgeText = ""
            card:SetVisible(true)
        end
    end

    local sel = filtered[selIdx]
    if sel then
        local it = sel.item
        detTitle:SetText(string.format("%s · %s", it.name, Defs.GRADE_NAME[it.grade or 1]))
        detSub:SetText(string.format("单价 %d 灵石 · 货余 %d", it.price, it.qty))
        buyBtn:SetDisabled(G.state.stones < it.price)
    else
        detTitle:SetText("货架已售罄")
        detSub:SetText("下个节气或刷新进货")
        buyBtn:SetDisabled(true)
    end
end

function MarketScreen.Show()
    page = 1; selIdx = 1
    MarketScreen.Refresh()
    if root then root:SetVisible(true) end
end

function MarketScreen.Hide()
    if root then root:SetVisible(false) end
end

return MarketScreen
