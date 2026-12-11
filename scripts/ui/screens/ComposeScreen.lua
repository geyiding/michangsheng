-- ============================================================================
-- ComposeScreen：九宫配伍界面（P0）
--   上：DingView 九宫大鼎（≥80% 宽）
--   中：预测条 + 寒热温度计 + 需求药力条 + 横幅预览
--   下：4 列分页纯图药柜网格（格内 0 行字）+ 品阶筛选 + 翻页栏
--   底：清空 / 试药 / 丹方 / 开火
-- ============================================================================

local UI = require("urhox-libs/UI")
local Theme = require("ui/Theme")
local Icons = require("ui/Icons")
local Atlas = require("ui/Atlas")
local NineSlice = require("ui/NineSlice")
local Components = require("ui/Components")
local DingView = require("render/DingView")
local Defs = require("data/Defs")
local Herbs = require("data/Herbs")
local Pills = require("data/Pills")
local Talents = require("game/Talents")
local G = require("game/GameState")

local ComposeScreen = {}
local C = Theme.C
local min, max = math.min, math.max

local PAGE_SIZE = 8
local REC_PAGE_SIZE = 6

local root, dingView, predLbl, tempLbl, needLbl, comboLbl
local diagCol, diagRows, diagIcons, diagNameLbls, diagBarLbls, diagValLbls, diagHintLbl
local slots, pagerBar, gradeBtns
local gradeFilter = 0 -- 0=全部 1..6
local page = 1
local filteredHerbs = {}

-- 丹方速选与量产弹窗
local recipeModal, recSlots, recPager, recTitleLbl, recDescLbl, recHerbLbl, recMasteryLbl, recApplyBtn, recMassBtn
local recScroll
local recPage = 1
local recSelectedIdx = 1
local recList = {}

local function rebuildHerbFilter()
    filteredHerbs = {}
    local s = G.state
    for _, h in ipairs(Herbs.list) do
        local cnt = (s.herbs[h.id] or 0)
        if cnt > 0 and (gradeFilter == 0 or h.grade == gradeFilter) then
            filteredHerbs[#filteredHerbs + 1] = h
        end
    end
    local maxP = max(1, math.ceil(#filteredHerbs / PAGE_SIZE))
    page = min(page, maxP)
end

local function recipeNeedText(p)
    local u = Defs.POWER[p.grade] or 1
    local parts = {}
    for _, n in ipairs(p.need) do
        parts[#parts + 1] = string.format("%s%.0f", Defs.PROP[n[1]].name, n[2] * u)
    end
    return table.concat(parts, " · ")
end

--- 列出能提供某药性的具体药材（优先背包已有的，其次同品，再低品/高品）
local function chenCandidates(prop, pillGrade, maxCount)
    local powers = Defs.POWER --[[@as integer[] ]]
    local owned, same, lower, higher = {}, {}, {}, {}
    for _, h in ipairs(Herbs.list) do
        if h.chen == prop then
            local tag = string.format("%s(%d)", h.name, powers[h.grade] or 1)
            if (G.state.herbs[h.id] or 0) > 0 then
                owned[#owned + 1] = tag
            elseif h.grade == pillGrade then
                same[#same + 1] = tag
            elseif h.grade < pillGrade then
                lower[#lower + 1] = tag
            else
                higher[#higher + 1] = tag
            end
        end
    end
    local list = {}
    for _, t in ipairs(owned) do list[#list + 1] = t end
    for _, t in ipairs(same) do list[#list + 1] = t end
    for _, t in ipairs(lower) do list[#list + 1] = t end
    for _, t in ipairs(higher) do list[#list + 1] = t end
    local shown = {}
    for i = 1, math.min(#list, maxCount or 4) do shown[#shown + 1] = list[i] end
    return table.concat(shown, " "), #list > (maxCount or 4)
end

local function recipeHerbText(p)
    local lines = {}

    -- 君药：必须同品且君药性一致
    local junNames = {}
    for _, h in ipairs(Herbs.list) do
        if h.jun == p.jun and h.grade == p.grade then junNames[#junNames + 1] = h.name end
    end
    if #junNames > 0 then
        lines[#lines + 1] = "君药：" .. table.concat(junNames, " / ")
    else
        lines[#lines + 1] = "君药：无同品同君药性药材"
    end

    -- 臣药：逐条需求列出具体药材与单株出力
    local u = Defs.POWER[p.grade] or 1
    for _, n in ipairs(p.need) do
        local txt, more = chenCandidates(n[1], p.grade, 4)
        lines[#lines + 1] = string.format("%s%d：%s%s", Defs.PROP[n[1]].name, n[2] * u, txt, more and " 等" or "")
    end

    lines[#lines + 1] = "缺药可去坊市、药圃或对应产地历练获取"
    return table.concat(lines, "\n")
end

local function refreshRecipeModal()
    if not recipeModal or not recipeModal:IsVisible() then return end
    recList = {}
    for _, p in ipairs(Pills.list) do
        if G.state.unlockedRecipes[p.id] then
            recList[#recList + 1] = p
        end
    end
    local totalP = max(1, math.ceil(#recList / REC_PAGE_SIZE))
    recPage = min(recPage, totalP)
    recPager:SetPage(recPage, totalP)

    local startIdx = (recPage - 1) * REC_PAGE_SIZE
    for i = 1, REC_PAGE_SIZE do
        local p = recList[startIdx + i]
        local sw = recSlots[i]
        if p then
            sw.empty = false
            sw.imgPath = Atlas.PillImg(p.id)
            sw.pillColor = Defs.PROP[p.jun].color
            sw.locked = p.grade > G.state.furnace
            sw.selected = (startIdx + i == recSelectedIdx)
            local m = G.state.mastery[p.id] or 0
            sw.badgeText = m >= 10 and "熟" or ""
            sw.badgeColor = C.gold
            sw:SetVisible(true)
        else
            sw.empty = true
            sw.imgPath = nil
            sw.pillColor = nil
            sw.locked = false
            sw.selected = false
            sw.badgeText = ""
            sw:SetVisible(true)
        end
    end

    local sel = recList[recSelectedIdx]
    if sel then
        recTitleLbl:SetText(sel.name .. " · " .. Defs.GRADE_NAME[sel.grade])
        recDescLbl:SetText(string.format("君·%s ｜ 需 %s", Defs.PROP[sel.jun].name, recipeNeedText(sel)))
        recHerbLbl:SetText(recipeHerbText(sel))
        local m = G.state.mastery[sel.id] or 0
        recMasteryLbl:SetText(string.format("%s · 丹毒%d · 价%d · 熟练%d/10", sel.desc or "", sel.toxin or 0, sel.price or 0, m))
        recMassBtn:SetDisabled(m < 10 or sel.grade > G.state.furnace)
        recApplyBtn:SetDisabled(sel.grade > G.state.furnace)
    else
        recTitleLbl:SetText("暂无已录丹方")
        recDescLbl:SetText("")
        recHerbLbl:SetText("")
        recMasteryLbl:SetText("")
        recMassBtn:SetDisabled(true)
        recApplyBtn:SetDisabled(true)
    end
end

function ComposeScreen.Build(onBack, onFireStarted)
    dingView = DingView {
        width = "100%", flexGrow = 1, minHeight = 152, maxHeight = 228, mode = "compose",
        onCellTap = function(cellIdx)
            -- 点击已有药材的格子且未选新药时可撤回
            local cur = G.compose.grid[cellIdx]
            if cur then
                G.SetComposeCell(cellIdx, nil)
                ComposeScreen.Refresh()
            end
        end,
    }
    predLbl = UI.Label { text = "可成：—", fontSize = 16, fontWeight = "bold", fontColor = C.ink }
    tempLbl = UI.Label { text = "寒热：0 平", fontSize = 14, fontWeight = "normal", fontColor = C.bronze }
    needLbl = UI.Label { text = "请摆入君药与臣药", fontSize = 14, fontWeight = "normal", fontColor = C.inkSoft }
    comboLbl = UI.Label { text = "", fontSize = 14, fontWeight = "normal", fontColor = C.gold }

    -- 预测行下方：药力诊断面板（8 药性池 + 需求 + 生克 + 失败原因）
    diagRows, diagIcons, diagNameLbls, diagBarLbls, diagValLbls = {}, {}, {}, {}, {}
    local diagChildren = {}
    for i = 1, 8 do
        local prop = Defs.PROPS[i]
        local icon = UI.Panel {
            width = 8, height = 8, borderRadius = 4, backgroundColor = prop.color,
        }
        local nameLbl = UI.Label { text = prop.name, fontSize = 12, fontWeight = "normal", fontColor = C.inkSoft }
        local barLbl = UI.Label { text = "", fontSize = 12, fontWeight = "normal", fontColor = C.inkSoft, flexShrink = 1 }
        local valLbl = UI.Label { text = "", fontSize = 12, fontWeight = "bold", fontColor = C.ink }
        local row = UI.Row {
            width = "100%", height = 20, alignItems = "center", gap = 6,
            children = { icon, nameLbl, barLbl, valLbl },
        }
        diagRows[i], diagIcons[i], diagNameLbls[i], diagBarLbls[i], diagValLbls[i] = row, icon, nameLbl, barLbl, valLbl
        diagChildren[i] = row
    end
    diagHintLbl = UI.Label {
        text = "", fontSize = 12, fontWeight = "normal", fontColor = C.bad,
        width = "100%", whiteSpace = "normal",
    }
    diagCol = UI.Column {
        width = "100%", gap = 2, paddingVertical = 4,
        children = {
            UI.Row {
                width = "100%", alignItems = "center", gap = 6,
                children = {
                    UI.Label { text = "药力", fontSize = 12, fontWeight = "bold", fontColor = C.wood },
                    UI.Label { text = "臣药出力 · 相邻生克会放大或压低", fontSize = 12, fontWeight = "normal", fontColor = C.inkSoft, flexShrink = 1 },
                },
            },
            UI.Column { width = "100%", gap = 0, children = diagChildren },
            diagHintLbl,
        },
    }

    local predRow = UI.Row {
        width = "100%", paddingHorizontal = 10, paddingVertical = 6,
        alignItems = "center", justifyContent = "space-between",
        children = {
            NineSlice { position = "absolute", left = 0, top = 0, width = "100%", height = "100%", preset = "cell" },
            UI.Column { gap = 2, children = { predLbl, needLbl } },
            UI.Column { alignItems = "flex-end", gap = 2, children = { tempLbl, comboLbl } },
        },
    }

    -- 品阶筛选条
    gradeBtns = {}
    local filterChildren = {}
    local labels = { "全部", "一", "二", "三", "四", "五", "六" }
    for idx = 0, 6 do
        local gf = idx
        local b = Components.GameButton {
            text = labels[idx + 1], width = idx == 0 and 52 or 38, height = 30, fontSize = 13, padH = 4,
            onClick = function()
                gradeFilter = gf
                page = 1
                ComposeScreen.Refresh()
            end,
        }
        gradeBtns[idx] = b
        filterChildren[#filterChildren + 1] = b
    end
    local filterRow = UI.Row {
        width = "100%", justifyContent = "space-between", alignItems = "center",
        children = filterChildren,
    }

    -- 4×2 纯图药柜网格（格内 0 行文字）
    slots = {}
    local gridChildren = {}
    for i = 1, PAGE_SIZE do
        local sw = Components.PureSlot {
            height = 66,
            onClick = function()
                local h = filteredHerbs[(page - 1) * PAGE_SIZE + i]
                if not h then return end
                local cell = dingView.selectedCell or 5
                local isSpirit = (G.state.spiritHerbs[h.id] or 0) > 0
                local ok, err = G.SetComposeCell(cell, h.id, isSpirit)
                if not ok then G.Toast(err, "bad") end
                ComposeScreen.Refresh()
            end,
        }
        slots[i] = sw
        gridChildren[#gridChildren + 1] = sw
    end
    local grid = UI.SimpleGrid { columns = 4, gap = 8, width = "100%", children = gridChildren }
    local gridWrap = UI.Panel { width = "100%", height = 140, flexShrink = 0, children = { grid } }

    pagerBar = Components.PagerBar {
        onPrev = function() if page > 1 then page = page - 1; ComposeScreen.Refresh() end end,
        onNext = function()
            local maxP = max(1, math.ceil(#filteredHerbs / PAGE_SIZE))
            if page < maxP then page = page + 1; ComposeScreen.Refresh() end
        end,
    }

    -- 底部动作行
    local trialBtn = Components.GameButton {
        text = "试药", width = 66, height = 42, fontSize = 15,
        onClick = function() G.TrialCompose(); ComposeScreen.Refresh() end,
    }
    local clearBtn = Components.GameButton {
        text = "清空", width = 66, height = 42, fontSize = 15,
        onClick = function() G.ClearCompose(); ComposeScreen.Refresh() end,
    }
    local recipeBtn = Components.GameButton {
        text = "丹方", width = 66, height = 42, fontSize = 15,
        onClick = function()
            recipeModal:SetVisible(true)
            refreshRecipeModal()
        end,
    }
    local fireBtn = Components.GameButton {
        text = "开火", variant = "primary", grow = true, height = 42, fontSize = 17,
        onClick = function()
            local ok = G.StartManualBrew()
            if ok and onFireStarted then onFireStarted() end
        end,
    }

    local topBar = UI.Row {
        width = "100%", height = 40, paddingRight = 110, alignItems = "center", justifyContent = "space-between",
        children = {
            Components.GameButton { text = "返回", width = 68, height = 34, fontSize = 14, onClick = onBack },
            UI.Label { text = "九宫配伍", fontSize = 18, fontWeight = "bold", fontColor = C.ink },
            UI.Label { text = "点格摆药", fontSize = 13, fontWeight = "normal", fontColor = C.inkSoft },
        },
    }

    root = UI.Column {
        position = "absolute", left = 0, top = 0, width = "100%", height = "100%",
        backgroundColor = C.paper, paddingHorizontal = 12, paddingTop = 8, paddingBottom = 12, gap = 6,
        justifyContent = "space-between",
        children = {
            topBar,
            dingView,
            predRow,
            diagCol,
            filterRow,
            gridWrap,
            pagerBar,
            UI.Row { width = "100%", gap = 8, children = { clearBtn, trialBtn, recipeBtn, fireBtn } },
        },
    }
    root._trialBtn = trialBtn

    -- 丹方套用 / 一键量产子弹窗
    recSlots = {}
    local recCells = {}
    for i = 1, REC_PAGE_SIZE do
        local sw = Components.PureSlot {
            height = 70,
            onClick = function()
                recSelectedIdx = (recPage - 1) * REC_PAGE_SIZE + i
                refreshRecipeModal()
            end,
        }
        recSlots[i] = sw
        recCells[#recCells + 1] = sw
    end
    recPager = Components.PagerBar {
        onPrev = function() if recPage > 1 then recPage = recPage - 1; refreshRecipeModal() end end,
        onNext = function()
            local tp = max(1, math.ceil(#recList / REC_PAGE_SIZE))
            if recPage < tp then recPage = recPage + 1; refreshRecipeModal() end
        end,
    }
    recTitleLbl = UI.Label { text = "", fontSize = 16, fontWeight = "bold", fontColor = C.ink, width = "100%", whiteSpace = "normal" }
    recDescLbl = UI.Label { text = "", fontSize = 13, fontWeight = "normal", fontColor = C.inkSoft, whiteSpace = "normal", width = "100%" }
    recHerbLbl = UI.Label { text = "", fontSize = 12, fontWeight = "normal", fontColor = C.wood, whiteSpace = "normal", width = "100%" }
    recMasteryLbl = UI.Label { text = "", fontSize = 12, fontWeight = "normal", fontColor = C.bronze, whiteSpace = "normal", width = "100%" }
    recScroll = UI.ScrollView {
        width = "100%", height = 158, flexShrink = 0, scrollDirection = "vertical",
        children = {
            UI.Column { width = "100%", gap = 4, children = { recTitleLbl, recDescLbl, recHerbLbl, recMasteryLbl } },
        },
    }
    recApplyBtn = Components.GameButton {
        text = "套用", variant = "primary", grow = true,
        onClick = function()
            local sel = recList[recSelectedIdx]
            if sel then
                G.ApplyRecipe(sel.id)
                recipeModal:SetVisible(false)
                ComposeScreen.Refresh()
            end
        end,
    }
    recMassBtn = Components.GameButton {
        text = "量产", variant = "secondary", grow = true,
        onClick = function()
            local sel = recList[recSelectedIdx]
            if sel then
                local ok, r = G.MassProduce(sel.id, 1)
                if ok then
                    recipeModal:SetVisible(false)
                    ComposeScreen.Refresh()
                elseif r then
                    G.Toast(r, "bad")
                end
            end
        end,
    }
    recipeModal = Components.ModalShell {
        title = "已录丹方",
        height = 540,
        zIndex = 70,
        onClose = function() recipeModal:SetVisible(false) end,
        children = {
            UI.Panel { width = "100%", height = 148, flexShrink = 0, children = { UI.SimpleGrid { columns = 3, gap = 8, width = "100%", children = recCells } } },
            recPager,
            recScroll,
            UI.Row { width = "100%", height = 44, flexShrink = 0, gap = 10, children = { recMassBtn, recApplyBtn } },
        },
    }
    recipeModal:SetVisible(false)
    root:AddChild(recipeModal)

    root:SetVisible(false)
    return root
end

function ComposeScreen.Refresh()
    if not root or not G.state then return end
    local r = G.UpdateComposePreview()
    local diag = G.compose.diag
    local mods = Talents.GetAlchemyModifiers(G.state)
    local st = r and r.stats

    -- 药力诊断面板：每行「药性 当前/需求 [差额]」
    if diag then
        local focus = nil
        if diag.needs and next(diag.needs) then focus = diag.needs end
        for i, prop in ipairs(Defs.PROPS) do
            local have = diag.power and diag.power[prop.id] or 0
            local need = focus and focus[prop.id]
            local lacking = diag.lacking and diag.lacking[prop.id]
            local row = diagRows[i]
            if need then
                row:SetVisible(true)
                diagNameLbls[i]:SetFontColor(C.ink)
                diagBarLbls[i]:SetText(string.format("需 %.0f", need))
                diagValLbls[i]:SetText(string.format("%.0f/%.0f", have, need))
                if lacking then
                    diagValLbls[i]:SetFontColor(C.bad)
                    diagBarLbls[i]:SetFontColor(C.bad)
                    diagBarLbls[i]:SetText(string.format("缺 %.0f", lacking))
                else
                    diagValLbls[i]:SetFontColor(C.good)
                    diagBarLbls[i]:SetFontColor(C.inkSoft)
                end
            elseif have > 0 then
                row:SetVisible(true)
                diagNameLbls[i]:SetFontColor(C.inkSoft)
                diagBarLbls[i]:SetText("盈余")
                diagBarLbls[i]:SetFontColor(C.inkSoft)
                diagValLbls[i]:SetText(string.format("%.0f", have))
                diagValLbls[i]:SetFontColor(C.inkSoft)
            else
                row:SetVisible(false)
            end
        end
        diagHintLbl:SetText(diag.failReason or "")
        diagHintLbl:SetFontColor(diag.failReason and C.bad or C.good)

        -- 把生克倍率喂给盘面，让连线上直接显示具体数值
        if dingView then
            local mults = {}
            for _, e in ipairs(diag.edges or {}) do
                mults[e.a] = e.multA
                mults[e.b] = e.multB
            end
            dingView.props.mults = mults
        end
    end

    if st then
        local t = st.T or 0
        local tag = t == 0 and "平" or (t > 0 and ("偏热+" .. t) or ("偏寒" .. t))
        tempLbl:SetText("寒热：" .. tag)
        tempLbl:SetFontColor((st.Teff >= 3) and C.bad or (st.Teff == 0 and C.good or C.wood))
    else
        tempLbl:SetText("寒热：0 平")
        tempLbl:SetFontColor(C.bronze)
    end

    if r and r.ok then
        local isKnown = G.state.known[r.pill.id] or G.state.unlockedRecipes[r.pill.id]
        if isKnown then
            local sat = mods.showSatisfaction and string.format(" %.0f%%", r.rmin * 100) or ""
            predLbl:SetText(string.format("可成：%s · %s ×%d%s", r.pill.name, r.tier.name, r.yield, sat))
        else
            local hint = mods.revealUnknownGrade and (Defs.GRADE_NAME[r.pill.grade] .. " ") or ""
            predLbl:SetText("似有所成 · " .. hint .. "？？？")
        end
        predLbl:SetFontColor(C.good)
        needLbl:SetText(string.format("无火品质 %d · 丹毒 %d", r.qNoFire, r.toxin))
        comboLbl:SetText(table.concat(r.combos or {}, " "))
    elseif r and r.pill then
        predLbl:SetText("恐成废丹：" .. r.pill.name)
        predLbl:SetFontColor(C.bad)
        needLbl:SetText(r.pill.desc)
        comboLbl:SetText("")
    else
        predLbl:SetText("可成：—")
        predLbl:SetFontColor(C.ink)
        needLbl:SetText(diag and diag.failReason or "请先在中宫置入君药")
        comboLbl:SetText("")
    end

    root._trialBtn:SetText("试药" .. (G.state.trialLeft or 0))
    for i = 0, 6 do
        gradeBtns[i]:SetVariant(gradeFilter == i and "primary" or "secondary")
    end

    rebuildHerbFilter()
    local totalP = max(1, math.ceil(#filteredHerbs / PAGE_SIZE))
    pagerBar:SetPage(page, totalP)

    local startIdx = (page - 1) * PAGE_SIZE
    for i = 1, PAGE_SIZE do
        local h = filteredHerbs[startIdx + i]
        local sw = slots[i]
        if h then
            sw.empty = false
            sw.grade = h.grade
            sw.imgPath = Atlas.HerbImg(h.id)
            sw.glowColor = Defs.WX[h.wx].color
            sw.badgeText = tostring(G.state.herbs[h.id] or 0)
            sw.badgeColor = C.wood
            sw:SetVisible(true)
        else
            sw.empty = true
            sw.grade = nil
            sw.imgPath = nil
            sw.glowColor = nil
            sw.badgeText = ""
            sw:SetVisible(true)
        end
    end
end

function ComposeScreen.Show()
    if root then
        page = 1
        ComposeScreen.Refresh()
        root:SetVisible(true)
    end
end

function ComposeScreen.Hide()
    if root then root:SetVisible(false) end
end

return ComposeScreen
