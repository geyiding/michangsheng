-- ============================================================================
-- NineSlice：同画风贴图边框与四层笔触兜底控件
--   · 支持 panel / cell / cell_sel / pill_bar / btn_primary / btn_secondary
--   · 严禁使用裸 borderWidth + borderRadius 几何线框替代正式弹窗/按钮
-- ============================================================================

local UI = require("urhox-libs/UI")
local Theme = require("ui/Theme")
local Atlas = require("ui/Atlas")

local NineSlice = UI.Widget:Extend("NineSlice")
local C = Theme.C
local col = Theme.nvg
local floor, min, max = math.floor, math.min, math.max

local PRESETS = {
    panel         = { img = "image/ui_kit/panel.png",         bg = C.paper,     edge = C.wood,     hi = C.gold,     r = 12, pad = 6 },
    cell          = { img = "image/ui_kit/cell.png",          bg = C.paperDeep, edge = C.woodLight,hi = C.goldSoft, r = 8,  pad = 2 },
    cell_sel      = { img = "image/ui_kit/cell_sel.png",      bg = C.paperCard, edge = C.gold,     hi = C.white,    r = 8,  pad = 2 },
    pill_bar      = { img = "image/ui_kit/pill_bar.png",      bg = C.wood,      edge = C.woodDark, hi = C.gold,     r = 10, pad = 2 },
    btn_primary   = { img = "image/ui_kit/btn_primary.png",   bg = C.cinnabar,  edge = C.woodDark, hi = C.gold,     r = 10, pad = 2 },
    btn_secondary = { img = "image/ui_kit/btn_secondary.png", bg = C.paperCard, edge = C.woodLight,hi = C.white,    r = 10, pad = 2 },
}

function NineSlice:Init(props)
    props = props or {}
    props.pointerEvents = props.pointerEvents or "none"
    UI.Widget.Init(self, props)
    self._preset = props.preset or "panel"
end

function NineSlice:SetPreset(preset)
    self._preset = preset or "panel"
end

-- 绘制四层手绘边框（贴图未加载时的纯矢量商业兜底：外深描边 → 主体填充 → 顶高光 → 底厚度 + 金角饰）
local function drawLayeredFrame(nvg, x, y, w, h, p)
    local r = min(p.r, min(w, h) * 0.35)
    -- 1. 底部立体厚度边
    nvgBeginPath(nvg); nvgRoundedRect(nvg, x, y + 2, w, h, r)
    nvgFillColor(nvg, col(p.edge)); nvgFill(nvg)
    -- 2. 主体填色
    nvgBeginPath(nvg); nvgRoundedRect(nvg, x, y, w, h, r)
    nvgFillColor(nvg, col(p.bg)); nvgFill(nvg)
    -- 3. 顶部亮高光边
    nvgBeginPath(nvg); nvgRoundedRect(nvg, x + 2, y + 2, max(2, w - 4), max(2, h - 4), max(1, r - 2))
    nvgStrokeColor(nvg, col(p.hi, 0.55)); nvgStrokeWidth(nvg, 1.5); nvgStroke(nvg)
    -- 4. 外轮廓暖墨线
    nvgBeginPath(nvg); nvgRoundedRect(nvg, x, y, w, h, r)
    nvgStrokeColor(nvg, col(C.woodDark)); nvgStrokeWidth(nvg, 1.8); nvgStroke(nvg)
end

function NineSlice:Render(nvg)
    local l = self:GetAbsoluteLayout()
    if l.w <= 1 or l.h <= 1 then return end
    local p = PRESETS[self._preset] or PRESETS.panel
    local id = Atlas.Get(nvg, p.img)
    if id and type(_G.nvgImageSize) == "function" and type(_G.nvgImagePattern) == "function" then
        local iw, ih = _G.nvgImageSize(nvg, id)
        if iw and iw > 0 and ih and ih > 0 then
            -- 扁长条贴图（按钮 / 牌匾）直接做水平三宫格切边，防止上下切边把按钮压碎
            if self._preset == "pill_bar" or self._preset == "btn_primary" or self._preset == "btn_secondary" then
                local capSrc = min(floor(ih * 0.45), floor(iw * 0.25))
                local capDst = floor(min(l.h * 0.42, l.w * 0.30))
                local swMid = max(1, iw - capSrc * 2 - 4)
                local dwMid = max(1, floor(l.w) - capDst * 2)
                local segs = {
                    { 0, capSrc, floor(l.x), capDst },
                    { capSrc + 2, swMid, floor(l.x) + capDst, dwMid },
                    { iw - capSrc, capSrc, floor(l.x + l.w) - capDst, capDst },
                }
                local syScale = l.h / ih
                for _, seg in ipairs(segs) do
                    local sx, sw, dx, dw = seg[1], seg[2], seg[3], seg[4]
                    local sxScale = dw / sw
                    local ox = dx - sx * sxScale
                    nvgSave(nvg)
                    nvgIntersectScissor(nvg, dx, l.y, dw + 1, l.h)
                    local paint = _G.nvgImagePattern(nvg, ox, l.y, iw * sxScale, ih * syScale, 0, id, 1.0)
                    nvgBeginPath(nvg); nvgRect(nvg, dx, l.y, dw + 1, l.h)
                    nvgFillPaint(nvg, paint); nvgFill(nvg)
                    nvgRestore(nvg)
                end
                return
            end

            -- 方形框体（panel / cell / cell_sel）使用标准九宫格 + Scissor 裁剪（中心片向内缩 2px 防双线性采样溢出接缝）
            local cap = (self._preset == "panel") and floor(min(iw, ih) * 0.22) or floor(min(iw, ih) * 0.14)
            local capDst = floor(min(cap * 0.35, min(l.w, l.h) * 0.35))
            local lx, ly, lw, lh = floor(l.x), floor(l.y), floor(l.w), floor(l.h)
            local sx0, sx1, sx2 = 0, cap + 2, iw - cap
            local sy0, sy1, sy2 = 0, cap + 2, ih - cap
            local dx0, dx1, dx2 = lx, lx + capDst, lx + lw - capDst
            local dy0, dy1, dy2 = ly, ly + capDst, ly + lh - capDst
            local swMid, shMid = max(1, iw - cap * 2 - 4), max(1, ih - cap * 2 - 4)
            local dwMid, dhMid = max(1, lw - capDst * 2), max(1, lh - capDst * 2)

            local cols = { { sx0, cap, dx0, capDst }, { sx1, swMid, dx1, dwMid }, { sx2, cap, dx2, capDst } }
            local rows = { { sy0, cap, dy0, capDst }, { sy1, shMid, dy1, dhMid }, { sy2, cap, dy2, capDst } }

            for _, ry in ipairs(rows) do
                for _, rx in ipairs(cols) do
                    local scaleX = rx[4] / rx[2]
                    local scaleY = ry[4] / ry[2]
                    local ox = rx[3] - rx[1] * scaleX
                    local oy = ry[3] - ry[1] * scaleY
                    nvgSave(nvg)
                    nvgIntersectScissor(nvg, rx[3], ry[3], rx[4] + 1, ry[4] + 1)
                    local paint = _G.nvgImagePattern(nvg, ox, oy, iw * scaleX, ih * scaleY, 0, id, 1.0)
                    nvgBeginPath(nvg)
                    nvgRect(nvg, rx[3], ry[3], rx[4] + 1, ry[4] + 1)
                    nvgFillPaint(nvg, paint)
                    nvgFill(nvg)
                    nvgRestore(nvg)
                end
            end
            return
        end
    end
    drawLayeredFrame(nvg, l.x, l.y, l.w, l.h, p)
end

return NineSlice
