-- ============================================================================
-- CultivationScreen：修行（无框大立绘 + 修为/丹毒/寿元 + 闭关/突破/天赋/炉灵/轮回）
-- ============================================================================

local UI = require("urhox-libs/UI")
local Theme = require("ui/Theme")
local Atlas = require("ui/Atlas")
local NineSlice = require("ui/NineSlice")
local Components = require("ui/Components")
local Defs = require("data/Defs")
local Pills = require("data/Pills")
local TalentsData = require("data/TalentsData")
local StoryData = require("data/StoryData")
local Cultivation = require("game/Cultivation")
local Talents = require("game/Talents")
local Achievements = require("game/Achievements")
local Audio = require("game/Audio")
local G = require("game/GameState")

local CultivationScreen = {}
local C = Theme.C
local floor, min, max = math.floor, math.min, math.max

local root, heroStage, realmLbl, cultLbl, toxinLbl, lifeLbl
local attrLbls = {}
local subTabBtns = {}
local mainView, talentView, furnaceView, storyView
local subMode = "main" -- main / talent / furnace / story

-- 天赋控件引用
local talentPtsLbl, talentTitleLbl, talentNodeRows = nil, nil, {}
local talentBranch = "fire"
local branchBtns = {}

-- 炉灵控件引用
local furnaceStage, furnaceNameLbl, furnaceDescLbl, furnaceCostLbl, furnaceUpBtn

-- 丹经控件引用
local storyTitleLbl, storyLinesLbl

local function bestStoredBreakPill(realm)
    local pid = Cultivation.NeededBreakPill(realm)
    if not pid then return nil, nil end
    local piles = G.state.pills[pid]
    if not piles or #piles == 0 then return nil, nil end
    local bestIdx, bestQ = nil, -1
    for i, slot in ipairs(piles) do
        if slot[3] > 0 and slot[1] > bestQ then
            bestQ = slot[1]; bestIdx = i
        end
    end
    return pid, bestIdx, bestQ
end

function CultivationScreen.Build(onBack)
    local topBar = UI.Row {
        width = "100%", height = 40, paddingRight = 110, alignItems = "center", justifyContent = "space-between",
        children = {
            Components.GameButton { text = "返回", width = 68, height = 34, fontSize = 14, onClick = onBack },
            UI.Label { text = "道途修行", fontSize = 18, fontWeight = "bold", fontColor = C.ink },
            UI.Label { text = "", fontSize = 13, fontWeight = "normal", fontColor = C.inkSoft },
        },
    }

    local tabs = { { id = "main", name = "境界" }, { id = "talent", name = "天赋" }, { id = "furnace", name = "炉灵" }, { id = "story", name = "丹经" } }
    local tabChildren = {}
    for _, tb in ipairs(tabs) do
        local b = Components.GameButton {
            text = tb.name, grow = true, height = 34, fontSize = 15,
            onClick = function() subMode = tb.id; CultivationScreen.Refresh() end,
        }
        subTabBtns[tb.id] = b
        tabChildren[#tabChildren + 1] = b
    end
    local tabRow = UI.Row { width = "100%", gap = 6, children = tabChildren }

    -- 1) 主修行视图（无框大立绘 ≥ 144px）
    heroStage = Components.HeroStage { width = 160, height = 148, imgPath = "image/portrait/hero_calm.png", glowColor = C.gold }
    realmLbl = UI.Label { text = "练气·1层", fontSize = 20, fontWeight = "bold", fontColor = C.ink }
    cultLbl  = UI.Label { text = "修为 0/160", fontSize = 15, fontWeight = "normal", fontColor = C.bronze }
    toxinLbl = UI.Label { text = "丹毒 0/100", fontSize = 14, fontWeight = "normal", fontColor = C.inkSoft }
    lifeLbl  = UI.Label { text = "寿元 16/100岁", fontSize = 14, fontWeight = "normal", fontColor = C.wood }

    -- 2×3 紧凑属性微条（总高 ≤ 96px）
    local attrGridChildren = {}
    for i = 1, 6 do
        local lbl = UI.Label { text = "", fontSize = 14, fontWeight = "normal", fontColor = C.ink }
        attrLbls[i] = lbl
        attrGridChildren[#attrGridChildren + 1] = UI.Row {
            paddingHorizontal = 10, paddingVertical = 3, alignItems = "center",
            children = {
                NineSlice { position = "absolute", left = 0, top = 0, width = "100%", height = "100%", preset = "cell" },
                lbl,
            },
        }
    end
    local attrGrid = UI.SimpleGrid { columns = 2, gap = 5, width = "100%", children = attrGridChildren }

    local retreat1 = Components.GameButton {
        text = "闭关一年", grow = true, height = 40, fontSize = 15,
        onClick = function()
            local g = Cultivation.Retreat(G.state, 1, G.OnTermChanged)
            G.Toast("闭关一年，修为+" .. g, "good")
            G.Bump(); CultivationScreen.Refresh()
        end,
    }
    local retreat3 = Components.GameButton {
        text = "闭关三年", grow = true, height = 40, fontSize = 15,
        onClick = function()
            local g = Cultivation.Retreat(G.state, 3, G.OnTermChanged)
            G.Toast("闭关三年，修为+" .. g, "good")
            G.Bump(); CultivationScreen.Refresh()
        end,
    }
    local breakBtn = Components.GameButton {
        text = "冲击突破", variant = "primary", grow = true, height = 46, fontSize = 17,
        onClick = function()
            local p = G.state.player
            local r = Defs.REALMS[p.realm]
            local major = r and (p.stage >= r.stages)
            local pid, slotIdx, q = bestStoredBreakPill(p.realm)
            local usedQ = nil
            if major and p.realm < 6 then
                if not slotIdx then
                    G.Toast("缺" .. (Pills.byId[pid] and Pills.byId[pid].name or "突破丹"), "bad")
                    return
                end
                usedQ = G.TakePillFromStorage(pid, slotIdx)
            end
            local res = Cultivation.AttemptBreak(G.state, usedQ)
            Audio.PlaySFX(res.ok and "breakthrough" or "fail")
            G.Toast(res.msg, res.ok and "gold" or "bad")
            Achievements.CheckAll(G.state)
            G.Bump(); CultivationScreen.Refresh()
        end,
    }
    local rebirthM1, rebirthM2
    rebirthM1 = Components.ModalShell {
        title = "轮回重修",
        zIndex = 80,
        maxWidth = 340,
        onClose = function() rebirthM1:SetVisible(false) end,
        children = {
            UI.Label {
                text = "将重置境界寿元，保留丹录", fontSize = 16, fontWeight = "bold",
                fontColor = C.bad, whiteSpace = "normal", width = "100%", textAlign = "center",
            },
            UI.Row {
                width = "100%", gap = 10,
                children = {
                    Components.GameButton { text = "取消", variant = "secondary", grow = true, onClick = function() rebirthM1:SetVisible(false) end },
                    Components.GameButton { text = "继续重修", variant = "danger", grow = true, onClick = function() rebirthM1:SetVisible(false); rebirthM2:SetVisible(true) end },
                },
            },
        },
    }
    rebirthM1:SetVisible(false)

    rebirthM2 = Components.ModalShell {
        title = "最终确认",
        zIndex = 85,
        maxWidth = 340,
        onClose = function() rebirthM2:SetVisible(false) end,
        children = {
            UI.Label {
                text = "重修不可撤销，确定转世？", fontSize = 16, fontWeight = "bold",
                fontColor = C.bad, whiteSpace = "normal", width = "100%", textAlign = "center",
            },
            UI.Row {
                width = "100%", gap = 10,
                children = {
                    Components.GameButton { text = "取消", variant = "secondary", grow = true, onClick = function() rebirthM2:SetVisible(false) end },
                    Components.GameButton {
                        text = "确认重修", variant = "danger", grow = true,
                        onClick = function()
                            rebirthM2:SetVisible(false)
                            local bestId, bestQ = nil, -1
                            for id, rec in pairs(G.state.known or {}) do
                                if (rec.bestQ or 0) > bestQ then bestQ = rec.bestQ; bestId = id end
                            end
                            Cultivation.Rebirth(G.state, bestId)
                            Achievements.CheckAll(G.state)
                            G.Toast("转世重修，丹录犹存", "gold")
                            G.Bump(); CultivationScreen.Refresh()
                        end,
                    },
                },
            },
        },
    }
    rebirthM2:SetVisible(false)

    local rebirthBtn = Components.GameButton {
        text = "轮回重修", variant = "danger", width = 104, height = 46, fontSize = 15,
        onClick = function() rebirthM1:SetVisible(true) end,
    }

    mainView = UI.Column {
        width = "100%", flexGrow = 1, gap = 8, alignItems = "center", justifyContent = "space-between",
        children = {
            heroStage,
            UI.Column { width = "100%", alignItems = "center", gap = 2, children = { realmLbl, cultLbl, toxinLbl, lifeLbl } },
            attrGrid,
            UI.Row { width = "100%", gap = 8, children = { retreat1, retreat3 } },
            UI.Row { width = "100%", gap = 8, children = { rebirthBtn, breakBtn } },
        },
    }

    -- 2) 天赋子视图
    talentTitleLbl = UI.Label { text = "丹徒 · 1级", fontSize = 17, fontWeight = "bold", fontColor = C.ink }
    talentPtsLbl   = UI.Label { text = "余点：0", fontSize = 15, fontWeight = "bold", fontColor = C.cinnabar }
    local brChildren = {}
    for _, br in ipairs(TalentsData.BRANCHES) do
        local b = Components.GameButton {
            text = br.name, grow = true, height = 34, fontSize = 15,
            onClick = function() talentBranch = br.id; CultivationScreen.Refresh() end,
        }
        branchBtns[br.id] = b
        brChildren[#brChildren + 1] = b
    end
    local nodeList = {}
    for i = 1, 5 do
        local nl = UI.Label { text = "", fontSize = 15, fontWeight = "bold", fontColor = C.ink }
        local dl = UI.Label { text = "", fontSize = 13, fontWeight = "normal", fontColor = C.inkSoft }
        local rk = UI.Label { text = "0/1", fontSize = 14, fontWeight = "bold", fontColor = C.bronze }
        local upBtn = Components.GameButton {
            text = "领悟", width = 70, height = 34, fontSize = 14,
            onClick = function()
                local nd = talentNodeRows[i]._node
                if nd then
                    local ok, err = Talents.Upgrade(G.state, nd.id)
                    if not ok then G.Toast(err, "bad") else Audio.PlaySFX("success"); G.Bump() end
                    CultivationScreen.Refresh()
                end
            end,
        }
        local row = UI.Row {
            width = "100%", padding = 10, alignItems = "center", justifyContent = "space-between",
            children = {
                NineSlice { position = "absolute", left = 0, top = 0, width = "100%", height = "100%", preset = "cell" },
                UI.Column { gap = 2, children = { nl, dl } },
                UI.Row { alignItems = "center", gap = 10, children = { rk, upBtn } },
            },
        }
        row._nl, row._dl, row._rk, row._btn = nl, dl, rk, upBtn
        talentNodeRows[i] = row
        nodeList[#nodeList + 1] = row
    end
    talentView = UI.Column {
        width = "100%", flexGrow = 1, gap = 8,
        children = {
            UI.Row { width = "100%", justifyContent = "space-between", children = { talentTitleLbl, talentPtsLbl } },
            UI.Row { width = "100%", gap = 8, children = brChildren },
            UI.Column { width = "100%", gap = 6, children = nodeList },
        },
    }
    talentView:SetVisible(false)

    -- 3) 炉灵子视图
    furnaceStage = Components.HeroStage { width = 180, height = 160, glowColor = C.bronze }
    furnaceNameLbl = UI.Label { text = "一品丹炉", fontSize = 20, fontWeight = "bold", fontColor = C.ink }
    furnaceDescLbl = UI.Label { text = "", fontSize = 15, fontWeight = "normal", fontColor = C.inkSoft }
    furnaceCostLbl = UI.Label { text = "", fontSize = 15, fontWeight = "normal", fontColor = C.wood }
    furnaceUpBtn = Components.GameButton {
        text = "升品炉灵", variant = "primary", width = 180, height = 46, fontSize = 17,
        onClick = function() G.UpgradeFurnace(); CultivationScreen.Refresh() end,
    }
    furnaceView = UI.Column {
        width = "100%", flexGrow = 1, gap = 12, alignItems = "center", justifyContent = "center",
        children = { furnaceStage, furnaceNameLbl, furnaceDescLbl, furnaceCostLbl, furnaceUpBtn },
    }
    furnaceView:SetVisible(false)

    -- 4) 丹经残卷（每个大境界 3~4 句叙事）
    storyTitleLbl = UI.Label { text = "卷一 · 炉火初燃", fontSize = 18, fontWeight = "bold", fontColor = C.ink }
    storyLinesLbl = UI.Label {
        text = "", fontSize = 15, fontWeight = "normal", fontColor = C.ink,
        whiteSpace = "normal", width = "100%", textAlign = "center",
    }
    storyView = UI.Column {
        width = "100%", flexGrow = 1, gap = 14, alignItems = "center", justifyContent = "center", padding = 12,
        children = {
            Components.HeroStage { width = 120, height = 120, imgPath = "image/ui/icon_book.png", glowColor = C.gold },
            storyTitleLbl,
            storyLinesLbl,
        },
    }
    storyView:SetVisible(false)

    root = UI.Column {
        position = "absolute", left = 0, top = 0, width = "100%", height = "100%",
        backgroundColor = C.paper, paddingHorizontal = 14, paddingVertical = 10, gap = 8,
        children = { topBar, tabRow, mainView, talentView, furnaceView, storyView, rebirthM1, rebirthM2 },
    }
    root._rebirthBtn = rebirthBtn
    root:SetVisible(false)
    return root
end

function CultivationScreen.Refresh()
    if not root or not G.state then return end
    for k, b in pairs(subTabBtns) do b:SetVariant(subMode == k and "primary" or "secondary") end
    mainView:SetVisible(subMode == "main")
    talentView:SetVisible(subMode == "talent")
    furnaceView:SetVisible(subMode == "furnace")
    storyView:SetVisible(subMode == "story")

    local s = G.state
    local p = s.player
    if subMode == "main" then
        realmLbl:SetText(Cultivation.RealmText(p))
        cultLbl:SetText(string.format("修为 %s / %s", Theme.FormatNum(p.cult), Theme.FormatNum(G.ReqCult())))
        toxinLbl:SetText(string.format("丹毒 %d / %d%s", p.dandu, p.toxinCap or 100, p.dandu >= 60 and "（效率-30%）" or ""))
        toxinLbl:SetFontColor(p.dandu >= 60 and C.bad or C.inkSoft)
        lifeLbl:SetText(string.format("寿元 %d / %d岁（轮回%d次）", floor(p.age), floor(p.lifespan), s.rebirth or 0))
        local a = p.attr
        attrLbls[1]:SetText("根基 " .. a.genji)
        attrLbls[2]:SetText("神识 " .. a.shenshi)
        attrLbls[3]:SetText("悟性 " .. a.wuxing)
        attrLbls[4]:SetText("心境 " .. a.xinjing)
        attrLbls[5]:SetText("体魄 " .. a.tipo)
        attrLbls[6]:SetText(string.format("气血 %d/%d", a.qixue, a.qixueMax))
    elseif subMode == "talent" then
        talentTitleLbl:SetText(string.format("%s · %d级", Talents.TitleForLevel(s.danLevel), s.danLevel))
        talentPtsLbl:SetText("可用点数：" .. Talents.FreePoints(s))
        for k, b in pairs(branchBtns) do b:SetVariant(talentBranch == k and "primary" or "secondary") end
        local list = {}
        for _, n in ipairs(TalentsData.NODES) do
            if n.branch == talentBranch then list[#list + 1] = n end
        end
        for i = 1, 5 do
            local row = talentNodeRows[i]
            local nd = list[i]
            row._node = nd
            if nd then
                local rk = s.talents[nd.id] or 0
                row._nl:SetText(nd.name)
                row._dl:SetText(nd.desc)
                row._rk:SetText(rk .. "/" .. nd.maxRank)
                row._btn:SetDisabled(rk >= nd.maxRank or Talents.FreePoints(s) <= 0)
            end
        end
    elseif subMode == "furnace" then
        local lv = s.furnace or 1
        local fl = Defs.FURNACE[lv]
        furnaceStage.imgPath = "image/prop/ding_" .. lv .. ".png"
        furnaceNameLbl:SetText(Defs.GRADE_NAME[lv] .. "丹炉")
        furnaceDescLbl:SetText(string.format("开%d格 · 出丹上限%d · 带宽×%.2f", #fl.cells, fl.yieldCap, fl.band))
        if lv < 6 then
            local nf = Defs.FURNACE[lv + 1]
            local matKey = "lucai_" .. (lv + 1)
            furnaceCostLbl:SetText(string.format("升品需 %s灵石 + %s炉材(余%d)",
                Theme.FormatNum(nf.cost), Defs.GRADE_NAME[lv + 1], s.mats[matKey] or 0))
            furnaceUpBtn:SetVisible(true)
        else
            furnaceCostLbl:SetText("丹炉已臻六品绝巅")
            furnaceUpBtn:SetVisible(false)
        end
    elseif subMode == "story" then
        local ch = StoryData.CHAPTERS[min(#StoryData.CHAPTERS, p.realm or 1)]
        storyTitleLbl:SetText(ch.title)
        storyLinesLbl:SetText(table.concat(ch.lines, "\n"))
    end
end

function CultivationScreen.Show(initSub)
    if initSub then subMode = initSub end
    CultivationScreen.Refresh()
    if root then root:SetVisible(true) end
end

function CultivationScreen.Hide()
    if root then root:SetVisible(false) end
end

return CultivationScreen
