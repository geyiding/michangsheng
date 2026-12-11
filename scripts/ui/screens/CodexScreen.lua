-- ============================================================================
-- CodexScreen：丹录(74) / 药录(48) / 成就(40) 主从纯图网格分页弹窗（P1）
-- ============================================================================

local UI = require("urhox-libs/UI")
local Theme = require("ui/Theme")
local Atlas = require("ui/Atlas")
local Components = require("ui/Components")
local Defs = require("data/Defs")
local Herbs = require("data/Herbs")
local Pills = require("data/Pills")
local Std = require("data/StdLayouts")
local AchData = require("data/AchievementsData")
local G = require("game/GameState")

local CodexScreen = {}
local C = Theme.C
local min, max = math.min, math.max

local PAGE_SIZE = 12
local RIDDLES = {
    gancaotang = "谜：国老独坐五方",
    yinyang    = "谜：至寒遇至热",
    wuxinggy   = "谜：五气朝元不克",
    junchen    = "谜：四臣辅一君",
    jiugong    = "谜：九宫无缺不克",
    chunyang   = "谜：离火当令时",
    taiyin     = "谜：坎水当令时",
}

local root, tabBtns, slots, pagerBar
local detStage, detTitle, detSub, detDesc, detExtra
local mode = "pill"   -- pill / herb / ach
local page = 1
local selIdx = 1
local entries = {}

local function buildEntries()
    entries = {}
    if mode == "pill" then
        for _, p in ipairs(Pills.list) do entries[#entries + 1] = { kind = "pill", data = p } end
        for _, f in ipairs(Pills.fails) do entries[#entries + 1] = { kind = "fail", data = f } end
    elseif mode == "herb" then
        for _, h in ipairs(Herbs.list) do entries[#entries + 1] = { kind = "herb", data = h } end
    else
        for _, a in ipairs(AchData.LIST) do entries[#entries + 1] = { kind = "ach", data = a } end
    end
    local tp = max(1, math.ceil(#entries / PAGE_SIZE))
    page = min(page, tp)
    selIdx = min(selIdx, max(1, #entries))
end

local function refreshDetail()
    local item = entries[selIdx]
    if not item then return end
    local s = G.state
    if item.kind == "pill" or item.kind == "fail" then
        local p = item.data
        local rec = s.known[p.id]
        local unlocked = rec ~= nil
        detStage.imgPath = Atlas.PillImg(p.id)
        detStage.locked = not unlocked
        detStage.glowColor = unlocked and (p.jun and Defs.PROP[p.jun].color or C.inkFaint) or nil
        if unlocked then
            detTitle:SetText(p.name)
            if p.fail then
                detSub:SetText("废丹 · 已收 " .. (rec.count or 1) .. " 次")
            else
                detSub:SetText(string.format("%s · 品质%d · %d纹", Defs.GRADE_NAME[p.grade], rec.bestQ or 0, rec.bestWen or 0))
            end
            detDesc:SetText(p.desc)
            if not p.fail and Std[p.id] and Std[p.id].grid[5] then
                local jh = Herbs.byId[Std[p.id].grid[5]]
                detExtra:SetText("标准君药：" .. (jh and jh.name or ""))
            else
                detExtra:SetText("")
            end
        else
            detTitle:SetText(p.hidden and "奇丹 · 未录" or (p.fail and "废丹 · 未录" or (p.name .. " · 未录")))
            detSub:SetText(p.grade and Defs.GRADE_NAME[p.grade] or "炼丹副产")
            detDesc:SetText(RIDDLES[p.id] or "待君炼出以入录")
            detExtra:SetText("")
        end
    elseif item.kind == "herb" then
        local h = item.data
        local known = s.knownHerbs[h.id] == true
        detStage.imgPath = Atlas.HerbImg(h.id)
        detStage.locked = not known
        detStage.glowColor = known and Defs.WX[h.wx].color or nil
        detTitle:SetText(known and h.name or "未知草药")
        detSub:SetText(string.format("%s · %s · %s", Defs.GRADE_NAME[h.grade], Defs.WX[h.wx].name, Defs.TEMP_NAME[h.temp]))
        detDesc:SetText(known and string.format("君·%s ｜ 臣·%s 出力%d", Defs.PROP[h.jun].name, Defs.PROP[h.chen].name, Defs.POWER[h.grade] or 1) or "采集或购入后解锁")
        detExtra:SetText(h.shi and ("使效·" .. Defs.AFFIX[h.shi].name .. "（" .. Defs.AFFIX[h.shi].desc .. "）") or (h.desc or ""))
    else
        local a = item.data
        local done = s.achievements[a.id] == true
        detStage.imgPath = Atlas.UiImg("icon_achieve")
        detStage.locked = not done
        detStage.glowColor = done and C.gold or nil
        detTitle:SetText(a.name)
        detSub:SetText(done and "已达成" or "未达成")
        detDesc:SetText(a.desc)
        detExtra:SetText(a.rewardStones and ("奖励灵石+" .. a.rewardStones) or "")
    end
end

function CodexScreen.Build(onClose)
    tabBtns = {}
    local tabs = { { id = "pill", name = "丹录" }, { id = "herb", name = "药录" }, { id = "ach", name = "成就" } }
    local tabChildren = {}
    for _, tb in ipairs(tabs) do
        local b = Components.GameButton {
            text = tb.name, grow = true, height = 36, fontSize = 15,
            onClick = function()
                mode = tb.id
                page = 1
                selIdx = 1
                CodexScreen.Refresh()
            end,
        }
        tabBtns[tb.id] = b
        tabChildren[#tabChildren + 1] = b
    end
    local tabRow = UI.Row { width = "100%", gap = 8, children = tabChildren }

    slots = {}
    local gridChildren = {}
    for i = 1, PAGE_SIZE do
        local sw = Components.PureSlot {
            height = 64,
            onClick = function()
                selIdx = (page - 1) * PAGE_SIZE + i
                CodexScreen.Refresh()
            end,
        }
        slots[i] = sw
        gridChildren[#gridChildren + 1] = sw
    end
    local grid = UI.SimpleGrid { columns = 4, gap = 8, width = "100%", children = gridChildren }
    local gridWrap = UI.Panel { width = "100%", height = 208, flexShrink = 0, children = { grid } }

    pagerBar = Components.PagerBar {
        onPrev = function() if page > 1 then page = page - 1; selIdx = (page - 1) * PAGE_SIZE + 1; CodexScreen.Refresh() end end,
        onNext = function()
            local tp = max(1, math.ceil(#entries / PAGE_SIZE))
            if page < tp then page = page + 1; selIdx = (page - 1) * PAGE_SIZE + 1; CodexScreen.Refresh() end
        end,
    }

    detStage = Components.HeroStage { width = 92, height = 92 }
    detTitle = UI.Label { text = "", fontSize = 17, fontWeight = "bold", fontColor = C.ink }
    detSub   = UI.Label { text = "", fontSize = 13, fontWeight = "normal", fontColor = C.bronze }
    detDesc  = UI.Label { text = "", fontSize = 14, fontWeight = "normal", fontColor = C.inkSoft, whiteSpace = "normal", width = "100%" }
    detExtra = UI.Label { text = "", fontSize = 13, fontWeight = "normal", fontColor = C.wood }

    local detDock = UI.Row {
        width = "100%", height = 104, flexShrink = 0, alignItems = "center", gap = 10,
        children = {
            detStage,
            UI.Column { flexGrow = 1, flexBasis = 0, gap = 2, children = { detTitle, detSub, detDesc, detExtra } },
        },
    }

    root = Components.ModalShell {
        title = "丹道图鉴",
        height = 496,
        zIndex = 60,
        onClose = onClose,
        children = { tabRow, gridWrap, pagerBar, detDock },
    }
    root:SetVisible(false)
    return root
end

function CodexScreen.Refresh()
    if not root or not G.state then return end
    for k, b in pairs(tabBtns) do b:SetVariant(mode == k and "primary" or "secondary") end
    buildEntries()
    local tp = max(1, math.ceil(#entries / PAGE_SIZE))
    pagerBar:SetPage(page, tp)

    local s = G.state
    local startIdx = (page - 1) * PAGE_SIZE
    for i = 1, PAGE_SIZE do
        local idx = startIdx + i
        local item = entries[idx]
        local sw = slots[i]
        if item then
            sw.empty = false
            sw.selected = (idx == selIdx)
            if item.kind == "pill" or item.kind == "fail" then
                local p = item.data
                local rec = s.known[p.id]
                sw.imgPath = Atlas.PillImg(p.id)
                sw.locked = (rec == nil)
                sw.grade = (rec and item.kind == "pill") and p.grade or nil
                sw.glowColor = rec and (p.jun and Defs.PROP[p.jun].color or C.inkFaint) or nil
                sw.badgeText = rec and (rec.bestQ > 0 and tostring(rec.bestQ) or "废") or ""
                sw.badgeColor = rec and C.bronze or C.inkSoft
            elseif item.kind == "herb" then
                local h = item.data
                local known = s.knownHerbs[h.id] == true
                sw.imgPath = Atlas.HerbImg(h.id)
                sw.locked = not known
                sw.grade = known and h.grade or nil
                sw.glowColor = known and Defs.WX[h.wx].color or nil
                sw.badgeText = known and Defs.GRADE_NAME[h.grade]:sub(1, 3) or ""
                sw.badgeColor = C.wood
            else
                local a = item.data
                local done = s.achievements[a.id] == true
                sw.imgPath = Atlas.UiImg("icon_achieve")
                sw.locked = not done
                sw.grade = nil
                sw.glowColor = done and C.gold or nil
                sw.badgeText = ""
            end
            sw:SetVisible(true)
        else
            sw.empty = true
            sw.grade = nil
            sw.imgPath = nil
            sw.selected = false
            sw.locked = false
            sw.glowColor = nil
            sw.badgeText = ""
            sw:SetVisible(true)
        end
    end
    refreshDetail()
end

function CodexScreen.Show(initMode)
    if initMode then mode = initMode end
    page = 1; selIdx = 1
    CodexScreen.Refresh()
    if root then root:SetVisible(true) end
end

function CodexScreen.Hide()
    if root then root:SetVisible(false) end
end

return CodexScreen
