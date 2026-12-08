-- ============================================================================
-- GuideDialog：渐进式 NPC 对话引导弹窗（上方纯透明半身立绘 + 下方 0px 定高对话与反问面板）
--   · 人物立绘置于对话框上方纯透明悬浮（noGlow = true），无任何底框或光晕遮挡背景
--   · 对话框固定于立绘下方（top = 132）且悬浮于常驻 navBar 上方（paddingBottom = 74）
-- ============================================================================

local UI = require("urhox-libs/UI")
local Theme = require("ui/Theme")
local NineSlice = require("ui/NineSlice")
local Components = require("ui/Components")
local GuideData = require("data/GuideData")
local Audio = require("game/Audio")
local G = require("game/GameState")

local GuideDialog = {}
local C = Theme.C

local root, portraitStage, npcNameLbl, tagLbl, speechLbl, qBtn1, qBtn2, qaCol, storyWrap, storySubLbl, muteBtn, okBtn
local curGuide = nil
local curStepIdx = 1

local function renderStep()
    if not curGuide or not curGuide.steps then return end
    local st = curGuide.steps[curStepIdx]
    if not st then return end
    portraitStage.imgPath = st.portrait
    npcNameLbl:SetText(st.npc)
    tagLbl:SetText(st.tag)
    speechLbl:SetText(table.concat(st.lines, "\n"))
    storySubLbl:SetText(st.sub or "")
    qaCol:SetVisible(false)
    storyWrap:SetVisible(true)
    muteBtn:SetText("跳过剧情")
    okBtn:SetText(curStepIdx < #curGuide.steps and "继续" or "启程修仙")
end

local function finishStory(skipToNext)
    local nextId = curGuide and curGuide.nextId
    if curGuide then G.MarkGuideSeen(curGuide.id) end
    if skipToNext and nextId and GuideData.BY_ID[nextId] then
        GuideDialog.Show(nextId)
    else
        GuideDialog.Hide()
    end
end

local function askQuestion(idx)
    if not curGuide or not curGuide.qa then return end
    local qa = curGuide.qa[idx]
    if not qa then return end
    Audio.PlaySFX("click")
    speechLbl:SetText(table.concat(qa.a, "\n"))
    qBtn1:SetVariant(idx == 1 and "primary" or "secondary")
    qBtn2:SetVariant(idx == 2 and "primary" or "secondary")
end

function GuideDialog.Build()
    portraitStage = Components.HeroStage {
        position = "absolute", left = 18, top = 0, width = 148, height = 148,
        noGlow = true,
    }

    npcNameLbl = UI.Label { text = "白眉师叔", fontSize = 16, fontWeight = "bold", fontColor = C.wood }
    tagLbl     = UI.Label { text = "入门指点", fontSize = 13, fontWeight = "normal", fontColor = C.bronze }
    local headerRow = UI.Row {
        width = "100%", height = 22, flexShrink = 0, alignItems = "center", gap = 8,
        children = { npcNameLbl, tagLbl },
    }

    speechLbl = UI.Label {
        text = "", fontSize = 15, fontWeight = "normal", fontColor = C.ink,
        whiteSpace = "normal", width = "100%",
    }
    local speechWrap = UI.Column {
        width = "100%", height = 46, flexShrink = 0, justifyContent = "center",
        children = { speechLbl },
    }

    qBtn1 = Components.GameButton {
        text = "问：...", variant = "secondary", width = "100%", height = 38, fontSize = 14,
        onClick = function() askQuestion(1) end,
    }
    qBtn2 = Components.GameButton {
        text = "问：...", variant = "secondary", width = "100%", height = 38, fontSize = 14,
        onClick = function() askQuestion(2) end,
    }
    qaCol = UI.Column {
        width = "100%", height = 82, flexShrink = 0, gap = 6,
        children = { qBtn1, qBtn2 },
    }
    storySubLbl = UI.Label {
        text = "", fontSize = 14, fontWeight = "normal", fontColor = C.wood,
        whiteSpace = "normal", textAlign = "center", width = "100%",
    }
    storyWrap = UI.Column {
        width = "100%", height = 82, flexShrink = 0, justifyContent = "center", alignItems = "center", gap = 8,
        children = {
            storySubLbl,
            UI.Label { text = "点击下方继续阅读", fontSize = 12, fontWeight = "normal", fontColor = C.inkFaint },
        },
    }
    storyWrap:SetVisible(false)

    muteBtn = Components.GameButton {
        text = "暂不提示", variant = "secondary", width = 104, height = 40, fontSize = 14,
        onClick = function()
            Audio.PlaySFX("click")
            if curGuide and curGuide.steps then
                finishStory(true)
                return
            end
            G.MuteGuides(true)
            GuideDialog.Hide()
            G.Toast("可在设置重开指引", "info")
        end,
    }
    okBtn = Components.GameButton {
        text = "我明白了", variant = "primary", grow = true, height = 40, fontSize = 16,
        onClick = function()
            Audio.PlaySFX("click")
            if curGuide and curGuide.steps then
                if curStepIdx < #curGuide.steps then
                    curStepIdx = curStepIdx + 1
                    renderStep()
                else
                    finishStory(true)
                end
                return
            end
            if curGuide then G.MarkGuideSeen(curGuide.id) end
            GuideDialog.Hide()
        end,
    }
    local actRow = UI.Row {
        width = "100%", height = 40, flexShrink = 0, gap = 8,
        children = { muteBtn, okBtn },
    }

    local card = UI.Column {
        position = "absolute", left = 0, top = 132, width = "100%", height = 250,
        paddingHorizontal = 20, paddingVertical = 16, gap = 8,
        children = {
            NineSlice { position = "absolute", left = 0, top = 0, width = "100%", height = "100%", preset = "panel" },
            headerRow,
            speechWrap,
            qaCol,
            storyWrap,
            actRow,
        },
    }

    local stage = UI.Panel {
        width = "100%", maxWidth = 420, height = 382, flexShrink = 0, overflow = "visible",
        children = { portraitStage, card },
    }

    root = UI.Column {
        position = "absolute", left = 0, top = 0, width = "100%", height = "100%",
        zIndex = 95, backgroundColor = C.overlay,
        alignItems = "center", justifyContent = "flex-end",
        paddingHorizontal = 6, paddingBottom = 74,
        children = { stage },
        onClick = function() end,
    }
    root._card = card
    root:SetVisible(false)
    return root
end

function GuideDialog.Show(guideId)
    if not root then return false end
    local g = GuideData.BY_ID[guideId]
    if not g then return false end
    curGuide = g
    curStepIdx = 1
    if g.steps then
        renderStep()
    else
        storyWrap:SetVisible(false)
        qaCol:SetVisible(true)
        portraitStage.imgPath = g.portrait
        npcNameLbl:SetText(g.npc)
        tagLbl:SetText(g.tag)
        speechLbl:SetText(table.concat(g.intro, "\n"))
        qBtn1:SetText(g.qa[1].q); qBtn1:SetVariant("secondary")
        qBtn2:SetText(g.qa[2].q); qBtn2:SetVariant("secondary")
        muteBtn:SetText("暂不提示")
        okBtn:SetText("我明白了")
    end
    G.guideOpen = true
    root:SetVisible(true)
    return true
end

function GuideDialog.TryTrigger(screen)
    if not root or not G.state or G.guideOpen then return false end
    local id = GuideData.PickNext(G.state, screen or G.screen)
    if not id then return false end
    return GuideDialog.Show(id)
end

function GuideDialog.Hide()
    G.guideOpen = false
    if root then root:SetVisible(false) end
end

function GuideDialog.IsVisible()
    return root and root.IsVisible and root:IsVisible() or false
end

return GuideDialog
