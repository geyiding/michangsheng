-- ============================================================================
-- FireScreen：热惯性窑炉控火（风门调焰 + 添柴控温 + 丹熟止火 + 缓急退火）+ 丹劫
-- ============================================================================

local UI = require("urhox-libs/UI")
local Theme = require("ui/Theme")
local Atlas = require("ui/Atlas")
local Icons = require("ui/Icons")
local NineSlice = require("ui/NineSlice")
local Components = require("ui/Components")
local DingView = require("render/DingView")
local Fire = require("game/Fire")
local Audio = require("game/Audio")
local G = require("game/GameState")

local FireScreen = {}
local C = Theme.C
local col = Theme.nvg
local floor, min, max, sin, pi = math.floor, math.min, math.max, math.sin, math.pi

-- 预建炉内窑火与石台高对比只读颜色常量（Render 内零表分配）
local FALLBACK_BG   = { 58, 38, 24, 255 }
local TOP_TITLE_COL = { 252, 236, 198, 255 }
local TOP_TIME_COL  = { 246, 224, 174, 255 }
local APRON_TXT     = { 246, 232, 206, 255 }
local APRON_SUB     = { 222, 198, 162, 235 }
local APRON_WARN    = { 255, 196, 92, 255 }
local DAMPER_OPEN   = { 196, 162, 114, 255 }
local DAMPER_SHUT   = { 132, 62, 36, 255 }
local DAMPER_RIM    = { 226, 184, 112, 210 }
local KNOB_OPEN     = { 251, 242, 220, 255 }
local KNOB_SHUT     = { 242, 206, 134, 255 }
local RING_WARN     = { 236, 86, 64, 255 }
local RING_GOLD     = { 238, 182, 72, 255 }
local WOOD_GLOW_IN  = { 216, 96, 28, 115 }
local WOOD_GLOW_OUT = { 216, 96, 28, 0 }
local WOOD_BTN_HI   = { 184, 66, 38, 255 }
local WOOD_BTN_LO   = { 108, 34, 20, 255 }
local WOOD_ARC      = { 238, 178, 66, 240 }
local WOOD_TXT      = { 252, 246, 234, 255 }
local WOOD_SUB_CLR  = { 246, 226, 186, 240 }

local root, stageLbl, timerLbl, infoLbl, dingView
local damperWidget, woodWidget, stopBtn, fireBottom, coolBar, coolCaption, tribBottom, tribTapBtn, tribSkipBtn

-- 炉内火膛全屏底图
local FireBgWidget = UI.Widget:Extend("FireInteriorBg")
function FireBgWidget:Init(props)
    props = props or {}
    props.pointerEvents = "none"
    UI.Widget.Init(self, props)
end
function FireBgWidget:Render(nvg)
    local l = self:GetAbsoluteLayout()
    if l.w <= 2 or l.h <= 2 then return end
    if not Atlas.DrawCover(nvg, "image/bg/bg_fire_interior.png", l.x, l.y, l.w, l.h, 1.0) then
        nvgBeginPath(nvg); nvgRect(nvg, l.x, l.y, l.w, l.h)
        nvgFillColor(nvg, col(FALLBACK_BG)); nvgFill(nvg)
    end
end

-- 左侧风门拨钮（开=清烟/助燃 · 关=闷炉蕴灵）
local DamperWidget = UI.Widget:Extend("KilnDamperWidget")
function DamperWidget:Init(props)
    props = props or {}
    props.onClick = function()
        local fs = G.fireSession
        if fs and Fire.ToggleDamper(fs) ~= nil then
            Audio.PlaySFX("click")
        end
    end
    UI.Widget.Init(self, props)
end
function DamperWidget:Render(nvg)
    local l = self:GetAbsoluteLayout()
    local fs = G.fireSession
    if not fs or l.w <= 4 or l.h <= 4 then return end
    local closed = not fs.open
    local needToggle, actTip, isWarn = Fire.NeedDamperToggle(fs)
    local sx = l.x + (l.w - 68) * 0.5
    local sy = l.y + 8
    local t = Icons.time

    if needToggle then
        local pulse = 0.55 + 0.45 * sin(t * 7)
        nvgBeginPath(nvg); nvgRoundedRect(nvg, sx - 4, sy - 4, 76, 38, 19)
        nvgStrokeColor(nvg, col(isWarn and RING_WARN or RING_GOLD, pulse))
        nvgStrokeWidth(nvg, 2.5); nvgStroke(nvg)
    end

    nvgBeginPath(nvg); nvgRoundedRect(nvg, sx, sy, 68, 30, 15)
    nvgFillColor(nvg, col(closed and DAMPER_SHUT or DAMPER_OPEN)); nvgFill(nvg)
    nvgStrokeColor(nvg, col(needToggle and RING_GOLD or DAMPER_RIM, 0.90))
    nvgStrokeWidth(nvg, 1.5); nvgStroke(nvg)

    local kx = sx + 15 + (fs.damperK or 0) * 38
    nvgBeginPath(nvg); nvgCircle(nvg, kx, sy + 15, 11)
    nvgFillColor(nvg, col(closed and KNOB_SHUT or KNOB_OPEN)); nvgFill(nvg)

    nvgFontFace(nvg, Theme.FONT_BOLD); nvgFontSize(nvg, 12)
    nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_TOP)
    nvgFillColor(nvg, col(closed and APRON_WARN or APRON_TXT))
    nvgText(nvg, l.x + l.w * 0.5, sy + 35, closed and "风门·关" or "风门·开")

    local tip = actTip or ((fs.preferMode == "open") and "全程宜开" or "千度宜关")
    nvgFontFace(nvg, Theme.FONT); nvgFontSize(nvg, 12)
    nvgFillColor(nvg, col(needToggle and (isWarn and RING_WARN or APRON_WARN) or APRON_SUB))
    nvgText(nvg, l.x + l.w * 0.5, sy + 52, tip)
end

-- 中间圆形添柴主钮（按节拍点击投柴，附余火燃料弧与脉冲指引环）
local WoodWidget = UI.Widget:Extend("KilnWoodWidget")
function WoodWidget:Init(props)
    props = props or {}
    props.onClick = function()
        local fs = G.fireSession
        if fs and Fire.AddWood(fs) then
            Audio.PlaySFX("bellows")
        end
    end
    UI.Widget.Init(self, props)
end
function WoodWidget:Render(nvg)
    local l = self:GetAbsoluteLayout()
    local fs = G.fireSession
    if not fs or l.w <= 4 or l.h <= 4 then return end
    local cx, cy = l.x + l.w * 0.5, l.y + l.h * 0.5
    local press = fs.woodPress or 0
    local k = 1.0 - 0.08 * press
    local r = min(l.w, l.h) * 0.42 * k
    local t = Icons.time

    local warnStop = not fs.stopped and ((fs.T < Fire.PLAN.preheatEnd and fs.rate > 115) or fs.T > Fire.PLAN.overT or fs.maturity > 1.15)
    local needWood = not fs.stopped and not warnStop and fs.T >= Fire.PLAN.preheatEnd and fs.T < Fire.PLAN.matureT and fs.fuel < 2.2

    -- 炭火底辉
    nvgBeginPath(nvg); nvgCircle(nvg, cx, cy + 4, r + 14)
    nvgFillPaint(nvg, nvgRadialGradient(nvg, cx, cy + 4, r * 0.4, r + 14, col(WOOD_GLOW_IN), col(WOOD_GLOW_OUT)))
    nvgFill(nvg)

    -- 主圆钮
    nvgBeginPath(nvg); nvgCircle(nvg, cx, cy, r)
    nvgFillPaint(nvg, nvgRadialGradient(nvg, cx, cy - r * 0.25, r * 0.1, r * 1.1, col(WOOD_BTN_HI), col(WOOD_BTN_LO)))
    nvgFill(nvg)
    nvgStrokeColor(nvg, col(RING_GOLD, 0.55)); nvgStrokeWidth(nvg, 1.4); nvgStroke(nvg)

    -- 燃料余量弧（提示热惯性）
    local fk = max(0, min(1, (fs.fuel or 0) / 5.5))
    if fk > 0.02 and not fs.stopped then
        nvgBeginPath(nvg); nvgArc(nvg, cx, cy, r + 4, -pi * 0.5, -pi * 0.5 + pi * 2 * fk, NVG_CW)
        nvgStrokeColor(nvg, col(WOOD_ARC)); nvgStrokeWidth(nvg, 2.8); nvgStroke(nvg)
    end

    if warnStop or needWood then
        local pulse = 0.55 + 0.45 * sin(t * (warnStop and 9 or 5.5))
        nvgBeginPath(nvg); nvgCircle(nvg, cx, cy, r + 8)
        nvgStrokeColor(nvg, col(warnStop and RING_WARN or RING_GOLD, pulse))
        nvgStrokeWidth(nvg, warnStop and 3.0 or 2.2); nvgStroke(nvg)
    end

    local alphaMul = fs.stopped and 0.45 or 1.0
    nvgFontFace(nvg, Theme.FONT_BOLD); nvgFontSize(nvg, floor(18 * k + 0.5))
    nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    nvgFillColor(nvg, col(WOOD_TXT, alphaMul)); nvgText(nvg, cx, cy - 7, "添柴")

    local sub = warnStop and "暂缓" or (needWood and "加柴" or "点按")
    nvgFontFace(nvg, Theme.FONT); nvgFontSize(nvg, 12)
    nvgFillColor(nvg, col(warnStop and RING_WARN or (needWood and RING_GOLD or WOOD_SUB_CLR), alphaMul))
    nvgText(nvg, cx, cy + 13, sub)
end

function FireScreen.Build()
    stageLbl = UI.Label { text = "文火预热", fontSize = 18, fontWeight = "bold", fontColor = TOP_TITLE_COL }
    timerLbl = UI.Label { text = "0.0s", fontSize = 15, fontWeight = "bold", fontColor = TOP_TIME_COL }
    infoLbl  = UI.Label { text = "", fontSize = 13, fontWeight = "normal", fontColor = TOP_TIME_COL }

    local topBar = UI.Row {
        width = "100%", height = 32, flexShrink = 0, paddingRight = 110,
        alignItems = "center", justifyContent = "space-between",
        children = { stageLbl, timerLbl },
    }

    dingView = DingView {
        flexGrow = 1, width = "100%", mode = "fire",
        getRootLayout = function() return root and root:GetAbsoluteLayout() end,
        onTribTap = function()
            if G.tribSession then
                local res = Fire.TapTribulation(G.tribSession)
                if res == "perfect" then G.Toast("完美挡劫！", "gold")
                elseif res == "hit" then G.Toast("成功挡下", "good")
                elseif res == "miss" then G.Toast("惜败一雷", "bad") end
                Audio.PlaySFX(res == "miss" and "fail" or "ding")
            end
        end,
    }

    damperWidget = DamperWidget { width = 96, height = 82 }
    woodWidget   = WoodWidget { width = 96, height = 96 }
    stopBtn = Components.GameButton {
        text = "止火", variant = "primary", width = 96, height = 46, fontSize = 17,
        onClick = function()
            if G.fireSession and Fire.StopFire(G.fireSession, false) then
                Audio.PlaySFX("ding")
                FireScreen.Refresh()
            end
        end,
    }
    stopBtn:SetDisabled(true)

    fireBottom = UI.Row {
        width = "100%", height = 104, flexShrink = 0,
        alignItems = "center", justifyContent = "space-between",
        paddingHorizontal = 4,
        children = {
            damperWidget,
            woodWidget,
            UI.Row { width = 96, height = 82, alignItems = "center", justifyContent = "flex-end", children = { stopBtn } },
        },
    }

    coolCaption = UI.Label {
        text = "缓冷稳妥保质 · 急冷搏高丹纹", fontSize = 13, fontWeight = "normal",
        fontColor = APRON_TXT, textAlign = "center", width = "100%",
    }
    coolBar = UI.Column {
        width = "100%", height = 104, flexShrink = 0,
        justifyContent = "center", gap = 10,
        children = {
            UI.Row {
                width = "100%", height = 46, gap = 12,
                children = {
                    Components.GameButton {
                        text = "缓冷养丹", variant = "secondary", grow = true, height = 46, fontSize = 16,
                        onClick = function()
                            if G.fireSession and Fire.ChooseCool(G.fireSession, false) then
                                Audio.PlaySFX("click")
                                G.FinishFireSession()
                            end
                        end,
                    },
                    Components.GameButton {
                        text = "急冷淬纹", variant = "primary", grow = true, height = 46, fontSize = 16,
                        onClick = function()
                            if G.fireSession and Fire.ChooseCool(G.fireSession, true) then
                                Audio.PlaySFX("ding")
                                G.FinishFireSession()
                            end
                        end,
                    },
                },
            },
            coolCaption,
        },
    }
    coolBar:SetVisible(false)

    tribTapBtn = Components.GameButton {
        text = "御雷挡劫", variant = "primary", grow = true, height = 56, fontSize = 18,
        onClick = function()
            if G.tribSession then
                local res = Fire.TapTribulation(G.tribSession)
                Audio.PlaySFX(res == "miss" and "fail" or "ding")
            end
        end,
    }
    tribSkipBtn = Components.GameButton {
        text = "跳过天劫", variant = "secondary", width = 104, height = 56, fontSize = 15,
        onClick = function()
            if G.tribSession then
                Fire.SkipTribulation(G.tribSession)
                G.FinishTribulation()
            end
        end,
    }
    tribBottom = UI.Row {
        width = "100%", height = 72, flexShrink = 0, alignItems = "center", gap = 12,
        children = { tribSkipBtn, tribTapBtn },
    }
    tribBottom:SetVisible(false)

    local contentCol = UI.Column {
        width = "100%", height = "100%",
        paddingHorizontal = 12, paddingTop = 8, paddingBottom = 8, gap = 4,
        children = { topBar, dingView, fireBottom, coolBar, tribBottom },
    }

    root = UI.Column {
        position = "absolute", left = 0, top = 0, width = "100%", height = "100%", zIndex = 55,
        backgroundColor = FALLBACK_BG,
        children = {
            FireBgWidget { position = "absolute", left = 0, top = 0, width = "100%", height = "100%" },
            contentCol,
        },
    }
    root:SetVisible(false)
    return root
end

function FireScreen.Refresh()
    if not root or not root:IsVisible() then return end
    if G.screen == "tribulation" and G.tribSession then
        local tr = G.tribSession
        dingView.mode = "tribulation"
        fireBottom:SetVisible(false)
        coolBar:SetVisible(false)
        tribBottom:SetVisible(true)
        stageLbl:SetText("神品丹劫")
        timerLbl:SetText(string.format("第 %d/%d 道", tr.index, tr.total))
        return
    end

    local fs = G.fireSession
    if not fs then return end
    dingView.mode = "fire"
    tribBottom:SetVisible(false)

    if fs.awaitCool then
        fireBottom:SetVisible(false)
        coolBar:SetVisible(true)
        stageLbl:SetText("止火待冷")
        timerLbl:SetText(string.format("峰温 %d℃", floor(fs.peak + 0.5)))
        if fs.maturity >= 0.85 and fs.maturity <= 1.18 and fs.curve >= 0.70 then
            coolCaption:SetText("丹候恰好！急冷可冲额外丹纹")
        else
            coolCaption:SetText("缓冷稳妥保质 · 急冷搏高丹纹")
        end
        return
    end

    fireBottom:SetVisible(true)
    coolBar:SetVisible(false)
    local st = Fire.STAGES[fs.stageIdx or 1] or Fire.STAGES[1]
    stageLbl:SetText(st.name)
    timerLbl:SetText(string.format("%.1fs", fs.t or 0))
    stopBtn:SetDisabled(not Fire.CanStop(fs))
end

function FireScreen.Show()
    if root then root:SetVisible(true); FireScreen.Refresh() end
end

function FireScreen.Hide()
    if root then root:SetVisible(false) end
end

return FireScreen
