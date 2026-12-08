-- ============================================================================
-- MarketScreen：坊市（掌柜横幅 + 上无框通透大图下铭牌 3 列分页货架 + 拍卖）
-- ============================================================================

local UI = require("urhox-libs/UI")
local Theme = require("ui/Theme")
local Atlas = require("ui/Atlas")
local NineSlice = require("ui/NineSlice")
local Components = require("ui/Components")
local Defs = require("data/Defs")
local Market = require("game/Market")
local AdService = require("game/AdService")
local Audio = require("game/Audio")
local G = require("game/GameState")

local MarketScreen = {}
local C = Theme.C
local min, max = math.min, math.max

local PAGE_SIZE = 6
local root, tabBtns, cards, pagerBar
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
    local topBar = UI.Row {
        width = "100%", height = 40, paddingRight = 110, alignItems = "center", justifyContent = "space-between",
        children = {
            Components.GameButton { text = "返回", width = 68, height = 34, fontSize = 14, onClick = onBack },
            UI.Label { text = "青云坊市", fontSize = 18, fontWeight = "bold", fontColor = C.ink },
            UI.Label { text = "节气调价", fontSize = 13, fontWeight = "normal", fontColor = C.inkSoft },
        },
    }

    -- 王掌柜柜台微横幅
    local npcBanner = UI.Row {
        width = "100%", height = 74, paddingHorizontal = 12, alignItems = "center", gap = 12,
        children = {
            NineSlice { position = "absolute", left = 0, top = 0, width = "100%", height = "100%", preset = "cell" },
            Components.HeroStage { width = 62, height = 62, imgPath = "image/portrait/npc_wang.png", glowColor = C.gold },
            UI.Column {
                flexGrow = 1, gap = 2,
                children = {
                    UI.Label { text = "王掌柜", fontSize = 16, fontWeight = "bold", fontColor = C.ink },
                    UI.Label { text = "当令药材八五折，童叟无欺！", fontSize = 14, fontWeight = "normal", fontColor = C.inkSoft },
                },
            },
        },
    }

    tabBtns = {}
    local tabs = { { id = "herb", name = "药材" }, { id = "seed", name = "种子" }, { id = "recipe", name = "丹方" }, { id = "mat", name = "炉材" } }
    local tabRowChildren = {}
    for _, tb in ipairs(tabs) do
        local b = Components.GameButton {
            text = tb.name, grow = true, height = 34, fontSize = 15,
            onClick = function() cat = tb.id; page = 1; selIdx = 1; MarketScreen.Refresh() end,
        }
        tabBtns[tb.id] = b
        tabRowChildren[#tabRowChildren + 1] = b
    end

    -- 3 列纯图货架（格内 0 行文字，仅商品大图 + 右上角价格角标）
    cards = {}
    local gridChildren = {}
    for i = 1, PAGE_SIZE do
        local slot = Components.PureSlot {
            height = 92,
            onClick = function()
                selIdx = (page - 1) * PAGE_SIZE + i
                MarketScreen.Refresh()
            end,
        }
        cards[i] = slot
        gridChildren[#gridChildren + 1] = slot
    end
    local grid = UI.SimpleGrid { columns = 3, gap = 10, width = "100%", children = gridChildren }
    local gridWrap = UI.Panel { width = "100%", height = 194, flexShrink = 0, children = { grid } }

    pagerBar = Components.PagerBar {
        onPrev = function() if page > 1 then page = page - 1; selIdx = (page - 1) * PAGE_SIZE + 1; MarketScreen.Refresh() end end,
        onNext = function()
            local tp = max(1, math.ceil(#filtered / PAGE_SIZE))
            if page < tp then page = page + 1; selIdx = (page - 1) * PAGE_SIZE + 1; MarketScreen.Refresh() end
        end,
    }

    detTitle = UI.Label { text = "请选商品", fontSize = 16, fontWeight = "bold", fontColor = C.ink }
    detSub   = UI.Label { text = "", fontSize = 13, fontWeight = "normal", fontColor = C.inkSoft }
    buyBtn = Components.GameButton {
        text = "购入", variant = "primary", width = 92, height = 40,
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
        text = "刷新", variant = "secondary", width = 76, height = 40,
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
        width = "100%", paddingHorizontal = 16, paddingVertical = 12, alignItems = "center", justifyContent = "space-between", gap = 8,
        children = {
            NineSlice { position = "absolute", left = 0, top = 0, width = "100%", height = "100%", preset = "panel" },
            UI.Column { flexGrow = 1, flexBasis = 0, gap = 2, children = { detTitle, detSub } },
            UI.Row { gap = 6, children = { refreshBtn, buyBtn } },
        },
    }

    root = UI.Column {
        position = "absolute", left = 0, top = 0, width = "100%", height = "100%",
        backgroundColor = C.paper, paddingHorizontal = 12, paddingTop = 8, paddingBottom = 10, gap = 6,
        justifyContent = "space-between",
        children = {
            topBar, npcBanner,
            UI.Row { width = "100%", gap = 6, children = tabRowChildren },
            gridWrap, pagerBar, dock,
        },
    }
    root:SetVisible(false)
    return root
end

function MarketScreen.Refresh()
    if not root or not G.state then return end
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
            card.imgPath = imgForItem(it)
            card.glowColor = it.discount and C.good or C.goldSoft
            card.selected = (idx == selIdx)
            card.badgeText = Theme.FormatNum(it.price) .. "石"
            card.badgeColor = it.discount and C.good or C.cinnabar
            card:SetVisible(true)
        else
            card.empty = true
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
