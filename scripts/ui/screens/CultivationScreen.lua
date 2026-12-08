-- ============================================================================
-- CultivationScreen：道途修行（山地静室打坐道台 + 境界印与修为条 + 六维图文徽章卷 + 闭关突破）
-- ============================================================================

local UI = require("urhox-libs/UI")
local Theme = require("ui/Theme")
local Atlas = require("ui/Atlas")
local Icons = require("ui/Icons")
local NineSlice = require("ui/NineSlice")
local Components = require("ui/Components")
local Defs = require("data/Defs")
local Pills = require("data/Pills")
local TalentsData = require("data/TalentsData")
local StoryData = require("data/StoryData")
local Cultivation = require("game/Cultivation")
local Talents = require("game/Talents")
local Achievements = require("game/Achievements")
local AdService = require("game/AdService")
local Audio = require("game/Audio")
local FateModals = require("ui/screens/FateModals")
local G = require("game/GameState")

local CultivationScreen = {}
local C = Theme.C
local col = Theme.nvg
local floor, min, max, sin, cos, pi = math.floor, math.min, math.max, math.sin, math.cos, math.pi

-- 预建只读颜色常量（Render 内零表分配）
local BG_DIM      = { 246, 240, 228, 206 }
local WASH_TOP    = { 58, 40, 30, 0 }
local WASH_BOT    = { 58, 40, 30, 82 }
local AURA_IN     = { 255, 228, 148, 120 }
local AURA_OUT    = { 226, 184, 102, 0 }
local RING_GLOW   = { 246, 214, 134, 195 }
local RING_SOFT   = { 226, 184, 102, 95 }
local MOTE_COL    = { 255, 232, 160, 165 }
local BAR_TROUGH  = { 72, 34, 24, 235 }
local BAR_BORDER  = { 174, 126, 62, 230 }
local BAR_FILL_LO = { 218, 144, 52, 255 }
local BAR_FILL_HI = { 248, 210, 118, 255 }
local BAR_TXT     = { 251, 247, 238, 255 }

local ATTR_META = {
    { key = "genji",   name = "根基", img = "image/ui/attr_genji.png" },
    { key = "xinjing", name = "心境", img = "image/ui/attr_xinjing.png" },
    { key = "shenshi", name = "神识", img = "image/ui/attr_shenshi.png" },
    { key = "tipo",    name = "体魄", img = "image/ui/attr_tipo.png" },
    { key = "wuxing",  name = "悟性", img = "image/ui/attr_wuxing.png" },
    { key = "qixue",   name = "气血", img = "image/ui/attr_qixue.png" },
}

-- 全屏静室背景控件（含子页签柔雾遮罩与灵气微粒）
local CultivateBg = UI.Widget:Extend("CultivateBg")
function CultivateBg:Init(props)
    props = props or {}
    props.pointerEvents = "none"
    UI.Widget.Init(self, props)
    self.dimScrim = false
end
function CultivateBg:Render(nvg)
    local l = self:GetAbsoluteLayout()
    if l.w <= 2 or l.h <= 2 then return end
    if not Atlas.DrawCover(nvg, "image/bg/bg_cultivate.png", l.x, l.y, l.w, l.h, 1.0) then
        nvgBeginPath(nvg); nvgRect(nvg, l.x, l.y, l.w, l.h)
        nvgFillColor(nvg, col(C.paper)); nvgFill(nvg)
    end
    if self.dimScrim then
        nvgBeginPath(nvg); nvgRect(nvg, l.x, l.y, l.w, l.h)
        nvgFillColor(nvg, col(BG_DIM)); nvgFill(nvg)
        return
    end
    local grad = nvgLinearGradient(nvg, l.x, l.y + l.h * 0.72, l.x, l.y + l.h, col(WASH_TOP), col(WASH_BOT))
    nvgBeginPath(nvg); nvgRect(nvg, l.x, l.y + l.h * 0.72, l.w, l.h * 0.28)
    nvgFillPaint(nvg, grad); nvgFill(nvg)
    local t = Icons.time or 0
    for i = 1, 6 do
        local px = l.x + l.w * (0.14 + 0.14 * i + 0.03 * sin(t * 0.8 + i * 1.7))
        local py = l.y + l.h * (0.18 + ((i * 0.09 + t * 0.025) % 0.26))
        nvgBeginPath(nvg); nvgCircle(nvg, px, py, 2.2 + (i % 2) * 1.0)
        nvgFillColor(nvg, col(MOTE_COL)); nvgFill(nvg)
    end
end

-- 中上盘坐道台与环绕灵火舞台（零内框）
local MeditateStage = UI.Widget:Extend("MeditateStage")
function MeditateStage:Init(props)
    props = props or {}
    props.pointerEvents = "none"
    UI.Widget.Init(self, props)
end
function MeditateStage:Render(nvg)
    local l = self:GetAbsoluteLayout()
    if l.w <= 4 or l.h <= 4 then return end
    local t = Icons.time or 0
    local cx = l.x + l.w * 0.5
    local floatY = sin(t * 2.1) * 2.5
    local side = min(l.w * 0.68, l.h * 0.90)
    local baseY = l.y + l.h * 0.83

    -- 脚下金色太极阵法光晕与双层聚灵环
    local rx, ry = side * 0.66, max(18, side * 0.17)
    nvgBeginPath(nvg); nvgEllipse(nvg, cx, baseY, rx * 1.15, ry * 1.35)
    nvgFillPaint(nvg, nvgRadialGradient(nvg, cx, baseY, rx * 0.12, rx * 1.15, col(AURA_IN), col(AURA_OUT)))
    nvgFill(nvg)

    nvgBeginPath(nvg); nvgEllipse(nvg, cx, baseY, rx, ry)
    nvgStrokeColor(nvg, col(RING_GLOW)); nvgStrokeWidth(nvg, 2.0); nvgStroke(nvg)
    nvgBeginPath(nvg); nvgEllipse(nvg, cx, baseY, rx * 0.78, ry * 0.76)
    nvgStrokeColor(nvg, col(RING_SOFT)); nvgStrokeWidth(nvg, 1.2); nvgStroke(nvg)

    -- 环绕丹童的温润金火灵珠
    for k = 0, 1 do
        local ang = t * 1.3 + k * pi
        local ox = cx + cos(ang) * side * 0.44
        local oy = l.y + l.h * 0.48 + sin(ang * 2.0) * 8
        nvgBeginPath(nvg); nvgCircle(nvg, ox, oy, 11)
        nvgFillPaint(nvg, nvgRadialGradient(nvg, ox, oy, 2, 11, col(AURA_IN), col(AURA_OUT)))
        nvgFill(nvg)
        nvgBeginPath(nvg); nvgCircle(nvg, ox, oy, 4.2)
        nvgFillColor(nvg, col(C.goldSoft)); nvgFill(nvg)
    end

    local ix = cx - side * 0.5
    local iy = baseY - side * 0.84 + floatY
    if not Atlas.DrawContain(nvg, "image/portrait/hero_meditate.png", ix, iy, side, side, 1.0) then
        if not Atlas.DrawContain(nvg, "image/portrait/hero_calm.png", ix, iy, side, side, 1.0) then
            Icons.Draw(nvg, "avatar", cx, l.y + l.h * 0.5, side * 0.72, t)
        end
    end
end

-- 修为进度条（左标签 + 右琥珀金条与居中数值）
local CultBar = UI.Widget:Extend("CultBar")
function CultBar:Init(props)
    props = props or {}
    props.pointerEvents = "none"
    UI.Widget.Init(self, props)
    self.ratio = 0
    self.valueText = "0 / 160"
end
function CultBar:Render(nvg)
    local l = self:GetAbsoluteLayout()
    if l.w <= 40 or l.h <= 10 then return end
    local tagW = 60
    local gap = 6
    local barX = l.x + tagW + gap
    local barW = max(40, l.w - tagW - gap)
    local cy = l.y + l.h * 0.5

    -- 左侧「修为」小牌（复用 btn_secondary 贴图保证饱满比例）
    if not Atlas.DrawContain(nvg, "image/ui_kit/btn_secondary.png", l.x, l.y, tagW, l.h, 1.0) then
        nvgBeginPath(nvg); nvgRoundedRect(nvg, l.x, l.y, tagW, l.h, l.h * 0.5)
        nvgFillColor(nvg, col(C.paperDeep)); nvgFill(nvg)
    end
    nvgFontFace(nvg, Theme.FONT); nvgFontSize(nvg, 13)
    nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    nvgFillColor(nvg, col(C.ink)); nvgText(nvg, l.x + tagW * 0.5, cy + 0.5, "修为")

    -- 右侧木框修为条
    local r = l.h * 0.5
    nvgBeginPath(nvg); nvgRoundedRect(nvg, barX, l.y, barW, l.h, r)
    nvgFillColor(nvg, col(BAR_TROUGH)); nvgFill(nvg)
    local v = max(0, min(1, self.ratio))
    if v > 0 then
        local fw = max(l.h, (barW - 4) * v)
        local g = nvgLinearGradient(nvg, barX + 2, l.y, barX + 2 + fw, l.y, col(BAR_FILL_LO), col(BAR_FILL_HI))
        nvgBeginPath(nvg); nvgRoundedRect(nvg, barX + 2, l.y + 2, fw, l.h - 4, max(4, r - 2))
        nvgFillPaint(nvg, g); nvgFill(nvg)
    end
    nvgBeginPath(nvg); nvgRoundedRect(nvg, barX, l.y, barW, l.h, r)
    nvgStrokeColor(nvg, col(BAR_BORDER)); nvgStrokeWidth(nvg, 1.6); nvgStroke(nvg)

    nvgFontFace(nvg, Theme.FONT_BOLD); nvgFontSize(nvg, 13)
    nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    nvgFillColor(nvg, col(v >= 0.58 and C.ink or BAR_TXT))
    nvgText(nvg, barX + barW * 0.5, cy + 0.5, self.valueText)
end

-- 无边框通用小贴图徽章
local SpriteIcon = UI.Widget:Extend("CultSpriteIcon")
function SpriteIcon:Init(props)
    props = props or {}
    props.pointerEvents = "none"
    UI.Widget.Init(self, props)
    self.imgPath = props.imgPath
    self.fallbackKind = props.fallbackKind or "lotus"
end
function SpriteIcon:Render(nvg)
    local l = self:GetAbsoluteLayout()
    if l.w <= 2 or l.h <= 2 then return end
    if not self.imgPath or not Atlas.DrawContain(nvg, self.imgPath, l.x, l.y, l.w, l.h, 1.0) then
        Icons.Draw(nvg, self.fallbackKind, l.x + l.w * 0.5, l.y + l.h * 0.5, min(l.w, l.h) * 0.88, Icons.time)
    end
end

local root, bgWidget, realmLbl, cultBar, toxinLbl, lifeLbl
local attrValLbls = {}
local subTabBtns = {}
local mainView, talentView, furnaceView, storyView
local subMode = "main" -- main / talent / furnace / story
local boostBtn, breakFailModal, bfLossLbl, bfSaveBtn
local pendingBreakLoss = { cult = 0, life = 0 }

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
    bgWidget = CultivateBg { position = "absolute", left = 0, top = 0, width = "100%", height = "100%" }

    local titlePlaque = UI.Row {
        width = 128, height = 34, alignItems = "center", justifyContent = "center",
        children = {
            NineSlice { position = "absolute", left = 0, top = 0, width = "100%", height = "100%", preset = "pill_bar" },
            UI.Label { text = "道途修行", fontSize = 17, fontWeight = "bold", fontColor = C.ink },
        },
    }
    local topBar = UI.Row {
        width = "100%", height = 38, paddingRight = 104, alignItems = "center", justifyContent = "space-between",
        flexShrink = 0,
        children = {
            Components.GameButton { text = "返回", width = 66, height = 34, fontSize = 14, onClick = onBack },
            titlePlaque,
            UI.Panel { width = 10, height = 1, pointerEvents = "none" },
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
    local tabRow = UI.Row { width = "100%", height = 34, flexShrink = 0, gap = 6, children = tabChildren }

    -- 1) 境界主修行视图
    local medStage = MeditateStage { width = "100%", flexGrow = 1, minHeight = 144 }
    realmLbl = UI.Label { text = "练气·1层", fontSize = 17, fontWeight = "bold", fontColor = C.ink }
    local realmPlaque = UI.Row {
        minWidth = 148, height = 30, paddingHorizontal = 18, alignItems = "center", justifyContent = "center", flexShrink = 0,
        children = {
            NineSlice { position = "absolute", left = 0, top = 0, width = "100%", height = "100%", preset = "pill_bar" },
            realmLbl,
        },
    }

    cultBar = CultBar { width = "100%", height = 26, flexShrink = 0 }

    toxinLbl = UI.Label { text = "丹毒 0/100", fontSize = 13, fontWeight = "normal", fontColor = C.ink }
    lifeLbl  = UI.Label { text = "寿元 16/100岁", fontSize = 13, fontWeight = "normal", fontColor = C.wood }
    local statusRow = UI.Row {
        width = "100%", height = 30, flexShrink = 0, alignItems = "center", justifyContent = "center", gap = 10,
        children = {
            UI.Row {
                height = 30, paddingHorizontal = 18, alignItems = "center", gap = 5,
                children = {
                    NineSlice { position = "absolute", left = 0, top = 0, width = "100%", height = "100%", preset = "pill_bar" },
                    SpriteIcon { width = 16, height = 16, imgPath = "image/ui/icon_dandu.png", fallbackKind = "dandu" },
                    toxinLbl,
                },
            },
            UI.Row {
                height = 30, paddingHorizontal = 18, alignItems = "center", gap = 5,
                children = {
                    NineSlice { position = "absolute", left = 0, top = 0, width = "100%", height = "100%", preset = "pill_bar" },
                    SpriteIcon { width = 16, height = 16, imgPath = "image/ui/icon_hourglass.png", fallbackKind = "hourglass" },
                    lifeLbl,
                },
            },
        },
    }

    -- 六维属性卷轴面板（外层单层 panel 贴图，单行图文徽章，总高 ≤ 108px，0 框中框）
    local attrGridChildren = {}
    for _, meta in ipairs(ATTR_META) do
        local nameLbl = UI.Label { text = meta.name, fontSize = 13, fontWeight = "normal", fontColor = C.inkSoft }
        local valLbl  = UI.Label { text = "0", fontSize = 15, fontWeight = "bold", fontColor = C.ink }
        attrValLbls[meta.key] = valLbl
        attrGridChildren[#attrGridChildren + 1] = UI.Row {
            height = 26, paddingHorizontal = 4, alignItems = "center", gap = 6,
            children = {
                SpriteIcon { width = 26, height = 26, imgPath = meta.img, fallbackKind = "lotus" },
                nameLbl,
                valLbl,
            },
        }
    end
    local attrPanel = UI.Column {
        width = "100%", height = 108, flexShrink = 0, paddingHorizontal = 18, paddingVertical = 13, justifyContent = "center",
        children = {
            NineSlice { position = "absolute", left = 0, top = 0, width = "100%", height = "100%", preset = "panel" },
            UI.SimpleGrid { columns = 2, gap = 2, width = "100%", children = attrGridChildren },
        },
    }

    local retreat1 = Components.GameButton {
        text = "闭关一年", grow = true, height = 38, fontSize = 13,
        onClick = function()
            local g = Cultivation.Retreat(G.state, 1, G.OnTermChanged)
            G.Toast("闭关一年，修为+" .. g, "good")
            G.Bump(); CultivationScreen.Refresh()
        end,
    }
    local retreat3 = Components.GameButton {
        text = "闭关三年", grow = true, height = 38, fontSize = 13,
        onClick = function()
            local g = Cultivation.Retreat(G.state, 3, G.OnTermChanged)
            G.Toast("闭关三年，修为+" .. g, "good")
            G.Bump(); CultivationScreen.Refresh()
        end,
    }
    boostBtn = Components.GameButton {
        text = "道友护法", variant = "secondary", grow = true, height = 38, fontSize = 13,
        onClick = function()
            local p = G.state.player
            if (p.breakBoost or 0) > 0 then G.Toast("已有护法加持", "info"); return end
            if AdService.Remaining(G.state, "break_boost") <= 0 then G.Toast("今日护法已尽", "info"); return end
            boostBtn:SetDisabled(true)
            boostBtn:SetText("加载中")
            AdService.ShowRewarded(G.state, "break_boost", {
                onRestore = function() CultivationScreen.Refresh() end,
                onReward = function()
                    p.breakBoost = 15
                    Audio.PlaySFX("success")
                    G.Toast("道友护法：破境+15%", "gold")
                    G.Bump(); CultivationScreen.Refresh()
                end,
                onFail = function() G.Toast("广告暂未就绪", "info") end,
            })
        end,
    }

    bfLossLbl = UI.Label { text = "", fontSize = 15, fontWeight = "bold", fontColor = C.bad, width = "100%", textAlign = "center" }
    bfSaveBtn = Components.GameButton {
        text = "固本挽修", variant = "primary", grow = true, height = 42, fontSize = 14,
        onClick = function()
            if AdService.Remaining(G.state, "break_save") <= 0 then
                breakFailModal:SetVisible(false)
                G.Toast("今日挽修已尽", "info")
                return
            end
            bfSaveBtn:SetDisabled(true)
            bfSaveBtn:SetText("加载中")
            AdService.ShowRewarded(G.state, "break_save", {
                onRestore = function()
                    bfSaveBtn:SetText("固本挽修")
                    bfSaveBtn:SetDisabled(false)
                end,
                onReward = function()
                    Cultivation.RestoreBreakLoss(G.state, pendingBreakLoss.cult, pendingBreakLoss.life)
                    pendingBreakLoss.cult, pendingBreakLoss.life = 0, 0
                    breakFailModal:SetVisible(false)
                    Audio.PlaySFX("success")
                    G.Toast("固本挽修，修为寿元已复", "gold")
                    G.Bump(); CultivationScreen.Refresh()
                end,
                onFail = function() G.Toast("广告暂未就绪", "info") end,
            })
        end,
    }
    breakFailModal = Components.ModalShell {
        title = "破境失利",
        height = 228,
        maxWidth = 340,
        zIndex = 82,
        blockOutside = true,
        hideClose = true,
        children = {
            UI.Column {
                width = "100%", height = 48, justifyContent = "center", gap = 4,
                children = {
                    UI.Label { text = "冲击受阻，修为寿元受损", fontSize = 14, fontWeight = "normal", fontColor = C.inkSoft, width = "100%", textAlign = "center" },
                    bfLossLbl,
                },
            },
            UI.Row {
                width = "100%", gap = 10,
                children = {
                    Components.GameButton {
                        text = "暂且休整", variant = "secondary", grow = true, height = 42, fontSize = 14,
                        onClick = function() breakFailModal:SetVisible(false) end,
                    },
                    bfSaveBtn,
                },
            },
        },
    }
    breakFailModal:SetVisible(false)

    local bpTargetLbl, bpGainLbl, bpLossLbl, bpTipLbl, bpBoostBtn, bpConfirmBtn
    local breakPreviewModal
    local function refreshBreakPreview()
        local p = G.state.player
        local _, slotIdx, usedQ = bestStoredBreakPill(p.realm)
        local pv = Cultivation.PreviewBreak(G.state, slotIdx and usedQ or nil)
        bpTargetLbl:SetText(string.format("目标：%s · 成功率 %d%%", pv.targetText, pv.ratePct))
        bpTargetLbl:SetFontColor(pv.ratePct >= 85 and C.good or C.cinnabar)
        bpGainLbl:SetText("成功：" .. pv.gainText)
        bpLossLbl:SetText("失败：" .. pv.lossText)
        bpTipLbl:SetText("提示：" .. pv.boostTip)
        if (p.breakBoost or 0) > 0 then
            bpBoostBtn:SetText("已护法")
            bpBoostBtn:SetDisabled(true)
        elseif pv.ratePct >= 100 then
            bpBoostBtn:SetText("道友护法")
            bpBoostBtn:SetDisabled(true)
        elseif AdService.Remaining(G.state, "break_boost") > 0 then
            bpBoostBtn:SetText("道友护法")
            bpBoostBtn:SetDisabled(false)
        else
            bpBoostBtn:SetText("护法已尽")
            bpBoostBtn:SetDisabled(true)
        end
        bpConfirmBtn:SetDisabled(not pv.hasPill)
    end

    bpTargetLbl = UI.Label { text = "", fontSize = 15, fontWeight = "bold", fontColor = C.cinnabar, width = "100%", textAlign = "center" }
    bpGainLbl   = UI.Label { text = "", fontSize = 14, fontWeight = "bold", fontColor = C.good, width = "100%", textAlign = "center" }
    bpLossLbl   = UI.Label { text = "", fontSize = 14, fontWeight = "bold", fontColor = C.bad, width = "100%", textAlign = "center" }
    bpTipLbl    = UI.Label { text = "", fontSize = 13, fontWeight = "normal", fontColor = C.inkSoft, width = "100%", textAlign = "center" }
    bpBoostBtn  = Components.GameButton {
        text = "道友护法", variant = "secondary", width = 102, height = 42, fontSize = 13,
        onClick = function()
            local p = G.state.player
            if (p.breakBoost or 0) > 0 then return end
            if AdService.Remaining(G.state, "break_boost") <= 0 then G.Toast("今日护法已尽", "info"); return end
            bpBoostBtn:SetDisabled(true)
            bpBoostBtn:SetText("加载中")
            AdService.ShowRewarded(G.state, "break_boost", {
                onRestore = function() refreshBreakPreview(); CultivationScreen.Refresh() end,
                onReward = function()
                    p.breakBoost = 15
                    Audio.PlaySFX("success")
                    G.Toast("道友护法：破境+15%", "gold")
                    G.Bump(); refreshBreakPreview(); CultivationScreen.Refresh()
                end,
                onFail = function() G.Toast("广告暂未就绪", "info") end,
            })
        end,
    }
    bpConfirmBtn = Components.GameButton {
        text = "确认冲击", variant = "primary", grow = true, height = 42, fontSize = 14,
        onClick = function()
            local p = G.state.player
            local r = Defs.REALMS[p.realm]
            local major = r and (p.stage >= r.stages)
            local pid, slotIdx = bestStoredBreakPill(p.realm)
            local usedQ = nil
            if major and p.realm < 6 then
                if not slotIdx then
                    G.Toast("缺" .. (Pills.byId[pid] and Pills.byId[pid].name or "突破丹"), "bad")
                    return
                end
                usedQ = G.TakePillFromStorage(pid, slotIdx)
            end
            breakPreviewModal:SetVisible(false)
            local res = Cultivation.AttemptBreak(G.state, usedQ)
            Audio.PlaySFX(res.ok and "breakthrough" or "fail")
            G.Toast(res.msg, res.ok and "gold" or "bad")
            Achievements.CheckAll(G.state)
            G.Bump(); CultivationScreen.Refresh()
            if res.ok and res.ascended then
                FateModals.ShowAscend()
            elseif not res.ok and (res.lostCult or 0) > 0 and AdService.Remaining(G.state, "break_save") > 0 then
                pendingBreakLoss.cult = res.lostCult or 0
                pendingBreakLoss.life = res.lostLife or 0
                bfLossLbl:SetText(string.format("损修为%s · 寿元-%d年", Theme.FormatNum(pendingBreakLoss.cult), pendingBreakLoss.life))
                bfSaveBtn:SetText("固本挽修")
                bfSaveBtn:SetDisabled(false)
                breakFailModal:SetVisible(true)
            end
        end,
    }
    breakPreviewModal = Components.ModalShell {
        title = "冲击破境",
        height = 282,
        maxWidth = 348,
        zIndex = 80,
        onClose = function() breakPreviewModal:SetVisible(false) end,
        children = {
            bpTargetLbl,
            UI.Column {
                width = "100%", height = 78, justifyContent = "center", gap = 6,
                children = { bpGainLbl, bpLossLbl, bpTipLbl },
            },
            UI.Row {
                width = "100%", gap = 6,
                children = {
                    Components.GameButton {
                        text = "暂缓", variant = "secondary", width = 58, height = 42, fontSize = 14,
                        onClick = function() breakPreviewModal:SetVisible(false) end,
                    },
                    bpBoostBtn,
                    bpConfirmBtn,
                },
            },
        },
    }
    breakPreviewModal:SetVisible(false)

    local breakBtn = Components.GameButton {
        text = "冲击突破", variant = "primary", grow = true, height = 44, fontSize = 17,
        onClick = function()
            local p = G.state.player
            local req = Cultivation.ReqCult(p.realm, p.stage)
            if (p.cult or 0) < req then
                G.Toast("修为尚浅", "bad")
                return
            end
            local r = Defs.REALMS[p.realm]
            if not r then G.Toast("已臻仙途", "info"); return end
            refreshBreakPreview()
            breakPreviewModal:SetVisible(true)
        end,
    }
    local rebirthM1, rebirthM2
    rebirthM1 = Components.ModalShell {
        title = "轮回重修",
        height = 176,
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
        height = 176,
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
        text = "轮回重修", variant = "secondary", width = 104, height = 44, fontSize = 15,
        onClick = function() rebirthM1:SetVisible(true) end,
    }

    mainView = UI.Column {
        width = "100%", flexGrow = 1, gap = 6, alignItems = "center", justifyContent = "space-between",
        children = {
            medStage,
            realmPlaque,
            cultBar,
            statusRow,
            attrPanel,
            UI.Row { width = "100%", height = 38, flexShrink = 0, gap = 6, children = { retreat1, retreat3, boostBtn } },
            UI.Row { width = "100%", height = 44, flexShrink = 0, gap = 8, children = { breakBtn, rebirthBtn } },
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
        local rk = UI.Label { text = "0/1", fontSize = 14, fontWeight = "normal", fontColor = C.bronze }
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
        backgroundColor = C.paper, paddingHorizontal = 12, paddingTop = 8, paddingBottom = 12, gap = 6,
        children = { bgWidget, topBar, tabRow, mainView, talentView, furnaceView, storyView, rebirthM1, rebirthM2, breakPreviewModal, breakFailModal },
    }
    root._rebirthBtn = rebirthBtn
    root:SetVisible(false)
    return root
end

function CultivationScreen.Refresh()
    if not root or not G.state then return end
    for k, b in pairs(subTabBtns) do b:SetVariant(subMode == k and "primary" or "secondary") end
    bgWidget.dimScrim = (subMode ~= "main")
    mainView:SetVisible(subMode == "main")
    talentView:SetVisible(subMode == "talent")
    furnaceView:SetVisible(subMode == "furnace")
    storyView:SetVisible(subMode == "story")

    local s = G.state
    local p = s.player
    if subMode == "main" then
        realmLbl:SetText(Cultivation.RealmText(p))
        local req = max(1, G.ReqCult())
        cultBar.ratio = min(1, max(0, (p.cult or 0) / req))
        cultBar.valueText = string.format("%s / %s", Theme.FormatNum(p.cult), Theme.FormatNum(req))

        local cap = p.toxinCap or 100
        toxinLbl:SetText(string.format("丹毒 %d/%d%s", p.dandu, cap, p.dandu >= 60 and " 减效" or ""))
        toxinLbl:SetFontColor(p.dandu >= 60 and C.bad or C.ink)
        local rb = s.rebirth or 0
        lifeLbl:SetText(rb > 0
            and string.format("寿元 %d/%d · 轮回%d", floor(p.age), floor(p.lifespan), rb)
            or string.format("寿元 %d/%d岁", floor(p.age), floor(p.lifespan)))

        local a = p.attr
        attrValLbls.genji:SetText(tostring(a.genji))
        attrValLbls.xinjing:SetText(tostring(a.xinjing))
        attrValLbls.shenshi:SetText(tostring(a.shenshi))
        attrValLbls.tipo:SetText(tostring(a.tipo))
        attrValLbls.wuxing:SetText(tostring(a.wuxing))
        attrValLbls.qixue:SetText(string.format("%d/%d", a.qixue, a.qixueMax))
        if (p.breakBoost or 0) > 0 then
            boostBtn:SetText("已护法")
            boostBtn:SetDisabled(true)
        elseif AdService.Remaining(s, "break_boost") > 0 then
            boostBtn:SetText("道友护法")
            boostBtn:SetDisabled(false)
        else
            boostBtn:SetText("护法已尽")
            boostBtn:SetDisabled(true)
        end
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
