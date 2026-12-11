-- ============================================================================
-- GardenView：等距 3×3 九畦药圃场景（手绘 bg_garden.png + 药草成长 + 灵株星芒）
-- ============================================================================

local UI = require("urhox-libs/UI")
local Theme = require("ui/Theme")
local Icons = require("ui/Icons")
local Atlas = require("ui/Atlas")
local Garden = require("game/Garden")
local Herbs = require("data/Herbs")
local G = require("game/GameState")

local GardenView = UI.Widget:Extend("GardenView")
local C = Theme.C
local col = Theme.nvg
local floor, min, max, sin = math.floor, math.min, math.max, math.sin

-- bg_garden.png 中 3×3 九畦地块的中心坐标（对应画面中部等距菱形排布）
local PLOT_POS = {
    { 0.509, 0.499 }, { 0.666, 0.531 }, { 0.826, 0.567 },
    { 0.347, 0.532 }, { 0.508, 0.570 }, { 0.672, 0.612 },
    { 0.188, 0.570 }, { 0.324, 0.618 }, { 0.498, 0.668 },
}

function GardenView:Init(props)
    props = props or {}
    local selfRef = self
    props.onClick = function(a, b)
        local ev = (type(a) == "table" and a.x ~= nil) and a or b
        if ev and ev.x ~= nil then selfRef:HandleTap(ev.x, ev.y) end
    end
    UI.Widget.Init(self, props)
    self.selectedPlot = 1
    self.hitRects = {}
    for i = 1, 9 do self.hitRects[i] = { x = 0, y = 0, r = 28 } end
    self.pressAt = 0
end

function GardenView:HandleTap(x, y)
    for i = 1, 9 do
        local h = self.hitRects[i]
        local dx, dy = x - h.x, y - h.y
        if dx * dx + dy * dy <= h.r * h.r then
            self.selectedPlot = i
            self.pressAt = Icons.time
            if self.props.onPlotTap then self.props.onPlotTap(i) end
            return
        end
    end
end

function GardenView:Render(nvg)
    local l = self:GetAbsoluteLayout()
    local t = Icons.time
    local bgId = Atlas.Get(nvg, "image/bg/bg_garden.png")
    local dx, dy, dw, dh = l.x, l.y, l.w, l.h
    if bgId and type(_G.nvgImageSize) == "function" then
        local iw, ih = _G.nvgImageSize(nvg, bgId)
        local s = max(l.w / iw, l.h / ih)
        dw, dh = iw * s, ih * s
        dx, dy = l.x + (l.w - dw) * 0.5, l.y + (l.h - dh) * 0.5
        local paint = _G.nvgImagePattern(nvg, dx, dy, dw, dh, 0, bgId, 1.0)
        nvgBeginPath(nvg); nvgRect(nvg, l.x, l.y, l.w, l.h)
        nvgFillPaint(nvg, paint); nvgFill(nvg)
    else
        nvgBeginPath(nvg); nvgRect(nvg, l.x, l.y, l.w, l.h)
        nvgFillColor(nvg, col(C.paper)); nvgFill(nvg)
    end

    local plots = (G.state and G.state.garden) or {}
    local cellR = min(dw, dh) * 0.085
    for i = 1, 9 do
        local pt = PLOT_POS[i]
        local cx, cy = dx + dw * pt[1], dy + dh * pt[2]
        self.hitRects[i].x, self.hitRects[i].y, self.hitRects[i].r = cx, cy, cellR * 1.15
        local p = plots[i]
        local isSel = (self.selectedPlot == i)

        if isSel then
            local press = max(0, 1 - (Icons.time - (self.pressAt or 0)) / 0.25)
            nvgBeginPath(nvg); nvgEllipse(nvg, cx, cy + cellR * 0.1, cellR * (1.05 + press * 0.12), cellR * (0.55 + press * 0.06))
            nvgStrokeColor(nvg, col(C.gold)); nvgStrokeWidth(nvg, 2.8 + press * 1.2); nvgStroke(nvg)
        end

        if not p or not p.unlocked then
            nvgBeginPath(nvg); nvgCircle(nvg, cx, cy, cellR * 0.45)
            nvgFillColor(nvg, col(C.ink, 0.35)); nvgFill(nvg)
            Icons.Draw(nvg, "lock", cx, cy, cellR * 0.7, t)
        elseif not p.herbId then
            nvgBeginPath(nvg); nvgCircle(nvg, cx, cy, cellR * 0.38)
            nvgFillColor(nvg, col(C.paperCard, 0.7)); nvgFill(nvg)
            nvgFontFace(nvg, Theme.FONT_BOLD); nvgFontSize(nvg, 18)
            nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
            nvgFillColor(nvg, col(C.wood)); nvgText(nvg, cx, cy, "+")
        else
            local ready = Garden.IsReady(p)
            local ratio = (p.growDays > 0) and min(1, p.progress / p.growDays) or 0
            local bob = ready and (sin(t * 4 + i) * 3) or 0
            if ready then
                local gc = p.spirit and C.gold or C.good
                nvgBeginPath(nvg); nvgCircle(nvg, cx, cy - 6 + bob, cellR * 0.9)
                nvgFillPaint(nvg, nvgRadialGradient(nvg, cx, cy - 6 + bob, cellR * 0.1, cellR * 0.9, col(gc, 0.5), col(gc, 0)))
                nvgFill(nvg)
            end
            local scale = 0.55 + 0.45 * ratio
            local sz = cellR * 1.35 * scale
            Icons.Herb(nvg, p.herbId, cx - sz * 0.5, cy - sz * 0.65 + bob, sz, sz, 1.0)
            -- 进度小条
            local bw, bh = cellR * 1.1, 5
            nvgBeginPath(nvg); nvgRoundedRect(nvg, cx - bw * 0.5, cy + cellR * 0.38, bw, bh, 2.5)
            nvgFillColor(nvg, col(C.woodDark, 0.7)); nvgFill(nvg)
            nvgBeginPath(nvg); nvgRoundedRect(nvg, cx - bw * 0.5, cy + cellR * 0.38, bw * ratio, bh, 2.5)
            nvgFillColor(nvg, col(ready and C.gold or C.good)); nvgFill(nvg)
        end
    end
end

return GardenView
