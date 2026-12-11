-- ============================================================================
-- StorageScreen：丹柜 / 药柜 / 残页 主从纯图网格分页弹窗（P1）
--   支持：服丹 / 出售 / 挂拍（金丹）/ 喂阿橘 / 残页三合一
-- ============================================================================

local UI = require("urhox-libs/UI")
local Theme = require("ui/Theme")
local Atlas = require("ui/Atlas")
local Components = require("ui/Components")
local Defs = require("data/Defs")
local Herbs = require("data/Herbs")
local Pills = require("data/Pills")
local Cultivation = require("game/Cultivation")
local Market = require("game/Market")
local G = require("game/GameState")

local StorageScreen = {}
local C = Theme.C
local min, max = math.min, math.max

local PAGE_SIZE = 12
local root, tabBtns, slots, pagerBar
local detStage, detTitle, detSub, detDesc, btn1, btn2, btn3
local mode = "pill" -- pill / herb / frag
local page = 1
local selIdx = 1
local entries = {}

local function buildEntries()
    entries = {}
    local s = G.state
    if mode == "pill" then
        for _, p in ipairs(Pills.list) do
            local piles = s.pills[p.id]
            if piles then
                for si, slot in ipairs(piles) do
                    if slot[3] > 0 then
                        entries[#entries + 1] = { kind = "pill", pill = p, slotIdx = si, q = slot[1], wen = slot[2], count = slot[3] }
                    end
                end
            end
        end
        for _, f in ipairs(Pills.fails) do
            local piles = s.pills[f.id]
            if piles then
                for si, slot in ipairs(piles) do
                    if slot[3] > 0 then
                        entries[#entries + 1] = { kind = "fail", pill = f, slotIdx = si, q = 0, wen = 0, count = slot[3] }
                    end
                end
            end
        end
    elseif mode == "herb" then
        for _, h in ipairs(Herbs.list) do
            local cnt = s.herbs[h.id] or 0
            if cnt > 0 then
                entries[#entries + 1] = { kind = "herb", herb = h, count = cnt, spirit = s.spiritHerbs[h.id] or 0 }
            end
        end
    else
        for _, p in ipairs(Pills.list) do
            local cnt = s.fragments[p.id] or 0
            if cnt > 0 then
                entries[#entries + 1] = { kind = "frag", pill = p, count = cnt }
            end
        end
    end
    local tp = max(1, math.ceil(#entries / PAGE_SIZE))
    page = min(page, tp)
    selIdx = min(selIdx, max(1, #entries))
end

local function refreshDetail()
    local item = entries[selIdx]
    if not item then
        detStage.imgPath = nil
        detTitle:SetText("空空如也")
        detSub:SetText("")
        detDesc:SetText("暂无此类藏品")
        btn1:SetVisible(false); btn2:SetVisible(false); btn3:SetVisible(false)
        return
    end
    if item.kind == "pill" then
        local p = item.pill
        local tier = Cultivation.TierOfQuality(item.q)
        local price = Market.SellPrice(G.state, p.id, item.q, item.wen)
        detStage.imgPath = Atlas.PillImg(p.id)
        detStage.glowColor = tier.color
        detTitle:SetText(string.format("%s · %s×%d", p.name, tier.name, item.count))
        detSub:SetText(string.format("品质%d · %d纹 · 价%d", item.q, item.wen, price))
        detDesc:SetText(p.desc)
        btn1:SetVisible(true); btn1:SetText(p.id == "gancaotang" and "喂猫" or "服用")
        btn2:SetVisible(true); btn2:SetText("出售")
        btn3:SetVisible((G.state.player.realm or 1) >= 3 and item.q >= 80); btn3:SetText("拍卖")
    elseif item.kind == "fail" then
        local f = item.pill
        detStage.imgPath = Atlas.PillImg(f.id)
        detStage.glowColor = C.inkFaint
        detTitle:SetText(f.name .. "×" .. item.count)
        detSub:SetText("废丹 · 郎中收价 1 灵石")
        detDesc:SetText(f.desc)
        btn1:SetVisible(true); btn1:SetText("喂猫")
        btn2:SetVisible(true); btn2:SetText("卖郎中")
        btn3:SetVisible(false)
    elseif item.kind == "herb" then
        local h = item.herb
        detStage.imgPath = Atlas.HerbImg(h.id)
        detStage.glowColor = Defs.WX[h.wx].color
        detTitle:SetText(h.name .. "×" .. item.count)
        detSub:SetText(string.format("%s·%s·%s", Defs.GRADE_NAME[h.grade], Defs.WX[h.wx].name, Defs.TEMP_NAME[h.temp]))
        local power = Defs.POWER[h.grade] or 1
        local lines = {
            string.format("君·%s 定%s｜臣·%s 出力%d", Defs.PROP[h.jun].name, Defs.GRADE_NAME[h.grade], Defs.PROP[h.chen].name, power),
        }
        if h.shi and Defs.AFFIX[h.shi] then
            lines[#lines + 1] = string.format("佐使·%s（%s）", Defs.AFFIX[h.shi].name, Defs.AFFIX[h.shi].desc)
        else
            lines[#lines + 1] = "佐使位：无词条"
        end
        lines[#lines + 1] = "相邻 生×1.25 ｜ 克×0.75"
        detDesc:SetText(table.concat(lines, "\n"))
        btn1:SetVisible(false); btn2:SetVisible(false); btn3:SetVisible(false)
    else
        local p = item.pill
        detStage.imgPath = Atlas.UiImg("icon_fragment")
        detStage.glowColor = C.gold
        detTitle:SetText(p.name .. "残页")
        detSub:SetText(string.format("已有 %d / 3 页", item.count))
        detDesc:SetText("集齐三页可合成完整丹方")
        btn1:SetVisible(true); btn1:SetText("合成"); btn1:SetDisabled(item.count < 3)
        btn2:SetVisible(false); btn3:SetVisible(false)
    end
end

function StorageScreen.Build(onClose)
    tabBtns = {}
    local tabs = { { id = "pill", name = "丹柜" }, { id = "herb", name = "药柜" }, { id = "frag", name = "残页" } }
    local tabChildren = {}
    for _, tb in ipairs(tabs) do
        local b = Components.GameButton {
            text = tb.name, grow = true, height = 36, fontSize = 15,
            onClick = function()
                mode = tb.id; page = 1; selIdx = 1
                StorageScreen.Refresh()
            end,
        }
        tabBtns[tb.id] = b
        tabChildren[#tabChildren + 1] = b
    end

    slots = {}
    local gridChildren = {}
    for i = 1, PAGE_SIZE do
        local sw = Components.PureSlot {
            height = 64,
            onClick = function()
                selIdx = (page - 1) * PAGE_SIZE + i
                StorageScreen.Refresh()
            end,
        }
        slots[i] = sw
        gridChildren[#gridChildren + 1] = sw
    end
    local grid = UI.SimpleGrid { columns = 4, gap = 8, width = "100%", children = gridChildren }

    local gridWrap = UI.Panel { width = "100%", height = 208, flexShrink = 0, children = { grid } }

    pagerBar = Components.PagerBar {
        onPrev = function() if page > 1 then page = page - 1; selIdx = (page - 1) * PAGE_SIZE + 1; StorageScreen.Refresh() end end,
        onNext = function()
            local tp = max(1, math.ceil(#entries / PAGE_SIZE))
            if page < tp then page = page + 1; selIdx = (page - 1) * PAGE_SIZE + 1; StorageScreen.Refresh() end
        end,
    }

    detStage = Components.HeroStage { width = 84, height = 84 }
    detTitle = UI.Label { text = "", fontSize = 16, fontWeight = "bold", fontColor = C.ink }
    detSub   = UI.Label { text = "", fontSize = 13, fontWeight = "normal", fontColor = C.bronze }
    detDesc  = UI.Label { text = "", fontSize = 13, fontWeight = "normal", fontColor = C.inkSoft, whiteSpace = "normal", width = "100%" }

    btn1 = Components.GameButton {
        text = "服用", variant = "primary", grow = true, height = 36, fontSize = 15,
        onClick = function()
            local item = entries[selIdx]
            if not item then return end
            if item.kind == "pill" then
                if item.pill.id == "gancaotang" then G.FeedCat(item.pill.id, item.slotIdx)
                else G.ConsumeStoredPill(item.pill.id, item.slotIdx) end
            elseif item.kind == "fail" then
                G.FeedCat(item.pill.id, item.slotIdx)
            elseif item.kind == "frag" then
                G.CombineFragment(item.pill.id)
            end
            StorageScreen.Refresh()
        end,
    }
    btn2 = Components.GameButton {
        text = "出售", variant = "secondary", grow = true, height = 36, fontSize = 15,
        onClick = function()
            local item = entries[selIdx]
            if item and (item.kind == "pill" or item.kind == "fail") then
                G.SellStoredPill(item.pill.id, item.slotIdx)
                StorageScreen.Refresh()
            end
        end,
    }
    btn3 = Components.GameButton {
        text = "拍卖", variant = "secondary", grow = true, height = 36, fontSize = 15,
        onClick = function()
            local item = entries[selIdx]
            if item and item.kind == "pill" then
                local ok, err = Market.ListAuction(G.state, item.pill.id, item.q, item.wen)
                if ok then
                    G.TakePillFromStorage(item.pill.id, item.slotIdx)
                    G.Toast("已挂拍，下节气结算", "gold")
                    G.Bump()
                else
                    G.Toast(err, "bad")
                end
                StorageScreen.Refresh()
            end
        end,
    }

    local detDock = UI.Column {
        width = "100%", height = 144, flexShrink = 0, gap = 6, justifyContent = "space-between",
        children = {
            UI.Row {
                width = "100%", height = 100, alignItems = "center", gap = 10,
                children = { detStage, UI.Column { flexGrow = 1, flexBasis = 0, gap = 2, children = { detTitle, detSub, detDesc } } },
            },
            UI.Row { width = "100%", height = 38, flexShrink = 0, gap = 8, children = { btn1, btn2, btn3 } },
        },
    }

    root = Components.ModalShell {
        title = "随身百宝",
        height = 536,
        zIndex = 60,
        onClose = onClose,
        children = { UI.Row { width = "100%", gap = 8, children = tabChildren }, gridWrap, pagerBar, detDock },
    }
    root:SetVisible(false)
    return root
end

function StorageScreen.Refresh()
    if not root or not G.state then return end
    for k, b in pairs(tabBtns) do b:SetVariant(mode == k and "primary" or "secondary") end
    buildEntries()
    local tp = max(1, math.ceil(#entries / PAGE_SIZE))
    pagerBar:SetPage(page, tp)

    local startIdx = (page - 1) * PAGE_SIZE
    for i = 1, PAGE_SIZE do
        local idx = startIdx + i
        local item = entries[idx]
        local sw = slots[i]
        if item then
            sw.empty = false
            sw.selected = (idx == selIdx)
            sw.locked = false
            if item.kind == "pill" or item.kind == "fail" then
                sw.imgPath = Atlas.PillImg(item.pill.id)
                sw.grade = (item.kind == "pill") and item.pill.grade or nil
                sw.glowColor = item.kind == "pill" and Cultivation.TierOfQuality(item.q).color or nil
            elseif item.kind == "herb" then
                sw.imgPath = Atlas.HerbImg(item.herb.id)
                sw.grade = item.herb.grade
                sw.glowColor = Defs.WX[item.herb.wx].color
            else
                sw.imgPath = Atlas.UiImg("icon_fragment")
                sw.grade = item.pill.grade
                sw.glowColor = C.gold
            end
            sw.badgeText = tostring(item.count)
            sw.badgeColor = C.wood
            sw:SetVisible(true)
        else
            sw.empty = true; sw.grade = nil; sw.imgPath = nil; sw.selected = false; sw.locked = false; sw.glowColor = nil; sw.badgeText = ""; sw:SetVisible(true)
        end
    end
    refreshDetail()
end

function StorageScreen.Show(initMode)
    if initMode then mode = initMode end
    page = 1; selIdx = 1
    StorageScreen.Refresh()
    if root then root:SetVisible(true) end
end

function StorageScreen.Hide()
    if root then root:SetVisible(false) end
end

return StorageScreen
