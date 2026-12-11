-- ============================================================================
-- DingView：配伍九宫大鼎 / 火候炉温弧表 / 丹劫雷环三态核心舞台
-- ============================================================================

local UI = require("urhox-libs/UI")
local Theme = require("ui/Theme")
local Icons = require("ui/Icons")
local Atlas = require("ui/Atlas")
local Defs = require("data/Defs")
local Herbs = require("data/Herbs")
local Alchemy = require("game/Alchemy")
local Fire = require("game/Fire")
local G = require("game/GameState")

local DingView = UI.Widget:Extend("DingView")
local C = Theme.C
local col = Theme.nvg
local floor, min, max, sin, cos, pi = math.floor, math.min, math.max, math.sin, math.cos, math.pi

local ROLE_COLOR = { zuo = C.inkSoft, chen = C.bronze, jun = C.gold }

function DingView:Init(props)
    props = props or {}
    local selfRef = self
    props.onClick = function(a, b)
        local ev = (type(a) == "table" and a.x ~= nil) and a or b
        if ev and ev.x ~= nil then selfRef:HandleTap(ev.x, ev.y) end
    end
    UI.Widget.Init(self, props)
    self.mode = props.mode or "compose"   -- compose / fire / tribulation
    self.selectedCell = 5
    self.cellsRect = {}
    for i = 1, 9 do self.cellsRect[i] = { x = 0, y = 0, s = 0 } end
end

function DingView:HandleTap(x, y)
    if self.mode == "compose" then
        for i = 1, 9 do
            local r = self.cellsRect[i]
            if x >= r.x and x <= r.x + r.s and y >= r.y and y <= r.y + r.s then
                self.selectedCell = i
                if self.props.onCellTap then self.props.onCellTap(i) end
                return
            end
        end
    elseif self.mode == "tribulation" then
        if self.props.onTribTap then self.props.onTribTap() end
    end
end

local function cellCenter(r)
    return r.x + r.s * 0.5, r.y + r.s * 0.5
end

function DingView:RenderCompose(nvg, l, t)
    local s = min(l.w * 0.92, l.h * 0.94)
    local x0 = l.x + (l.w - s) * 0.5
    local y0 = l.y + (l.h - s) * 0.5

    -- 外鼎青铜底座
    nvgBeginPath(nvg); nvgRoundedRect(nvg, x0, y0, s, s, 14)
    nvgFillColor(nvg, col(Icons.K.bronzeLo)); nvgFill(nvg)
    nvgStrokeColor(nvg, col(C.gold, 0.7)); nvgStrokeWidth(nvg, 2.5); nvgStroke(nvg)

    local pad = 10
    local gap = 8
    local cs = (s - pad * 2 - gap * 2) / 3

    local state = G.state
    local fl = Defs.FURNACE[(state and state.furnace) or 1]
    local openMap = {}
    for _, idx in ipairs(fl.cells) do openMap[idx] = true end

    local grid = (G.compose and G.compose.grid) or {}

    -- 先算并记录 9 格坐标
    for i = 1, 9 do
        local r, c = (i - 1) // 3, (i - 1) % 3
        self.cellsRect[i].x = x0 + pad + c * (cs + gap)
        self.cellsRect[i].y = y0 + pad + r * (cs + gap)
        self.cellsRect[i].s = cs
    end

    -- 绘制格子底板与药材
    for i = 1, 9 do
        local rc = self.cellsRect[i]
        local open = openMap[i]
        local isSel = (self.selectedCell == i)
        local herbId = grid[i]
        local h = herbId and Herbs.byId[herbId]

        if not open then
            nvgBeginPath(nvg); nvgRoundedRect(nvg, rc.x, rc.y, rc.s, rc.s, 8)
            nvgFillColor(nvg, col(C.inkFaint, 0.35)); nvgFill(nvg)
            Icons.Draw(nvg, "lock", rc.x + rc.s * 0.5, rc.y + rc.s * 0.5, rc.s * 0.38, t)
        else
            local tileImg = isSel and "image/ui_kit/cell_sel.png" or "image/ui_kit/cell.png"
            if not Atlas.DrawContain(nvg, tileImg, rc.x, rc.y, rc.s, rc.s, 1.0) then
                nvgBeginPath(nvg); nvgRoundedRect(nvg, rc.x, rc.y, rc.s, rc.s, 8)
                nvgFillColor(nvg, col(isSel and C.paperCard or C.jade)); nvgFill(nvg)
                nvgStrokeColor(nvg, col(isSel and C.gold or C.bronze)); nvgStrokeWidth(nvg, isSel and 2.5 or 1.4); nvgStroke(nvg)
            end

            local role = Defs.CELL_ROLE[i]
            if h then
                -- 五行微光晕
                local wxCol = Defs.WX[h.wx].color
                local cx, cy = cellCenter(rc)
                nvgBeginPath(nvg); nvgCircle(nvg, cx, cy, rc.s * 0.38)
                nvgFillPaint(nvg, nvgRadialGradient(nvg, cx, cy, rc.s * 0.08, rc.s * 0.38, col(wxCol, 0.32), col(wxCol, 0)))
                nvgFill(nvg)
                Icons.Herb(nvg, h.id, rc.x + rc.s * 0.10, rc.y + rc.s * 0.10, rc.s * 0.80, rc.s * 0.80, 1.0)
            else
                -- 空格位绘制无字阵纹印徽（君=金焰双环 / 臣=青铜菱印 / 佐=素玉小环）
                local cx, cy = cellCenter(rc)
                local colR = ROLE_COLOR[role]
                if role == "jun" then
                    nvgBeginPath(nvg); nvgCircle(nvg, cx, cy, rc.s * 0.28)
                    nvgStrokeColor(nvg, col(colR, 0.55)); nvgStrokeWidth(nvg, 2.0); nvgStroke(nvg)
                    Icons.Draw(nvg, "fire", cx, cy, rc.s * 0.34, t)
                elseif role == "chen" then
                    local d = rc.s * 0.22
                    nvgBeginPath(nvg)
                    nvgMoveTo(nvg, cx, cy - d); nvgLineTo(nvg, cx + d, cy)
                    nvgLineTo(nvg, cx, cy + d); nvgLineTo(nvg, cx - d, cy); nvgClosePath(nvg)
                    nvgStrokeColor(nvg, col(colR, 0.55)); nvgStrokeWidth(nvg, 1.8); nvgStroke(nvg)
                else
                    nvgBeginPath(nvg); nvgCircle(nvg, cx, cy, rc.s * 0.14)
                    nvgStrokeColor(nvg, col(colR, 0.45)); nvgStrokeWidth(nvg, 1.6); nvgStroke(nvg)
                end
            end
        end
    end

    -- 绘制相邻五行生克连线（生=绿流光 / 同=淡金 / 克=红烟）
    for _, edge in ipairs(Defs.EDGES) do
        local a, b = edge[1], edge[2]
        local ha, hb = grid[a] and Herbs.byId[grid[a]], grid[b] and Herbs.byId[grid[b]]
        if ha and hb then
            local ra, rb = self.cellsRect[a], self.cellsRect[b]
            local ax, ay = cellCenter(ra)
            local bx, by = cellCenter(rb)
            local mx, my = (ax + bx) * 0.5, (ay + by) * 0.5
            local relAB = Alchemy.Rel(ha.wx, hb.wx)
            local relBA = Alchemy.Rel(hb.wx, ha.wx)
            local lineCol, w, sym = nil, 2.5, nil
            if relAB == "sheng" or relBA == "sheng" then
                lineCol = C.good; w = 3.2; sym = "生"
            elseif relAB == "ke" or relBA == "ke" then
                lineCol = C.bad; w = 3.2; sym = "克"
            elseif relAB == "same" then
                lineCol = C.gold; w = 2.0
            end
            if lineCol then
                nvgBeginPath(nvg); nvgMoveTo(nvg, ax, ay); nvgLineTo(nvg, bx, by)
                nvgStrokeColor(nvg, col(lineCol, 0.72)); nvgStrokeWidth(nvg, w); nvgStroke(nvg)
                if sym then
                    nvgBeginPath(nvg); nvgCircle(nvg, mx, my, 13)
                    nvgFillColor(nvg, col(lineCol)); nvgFill(nvg)
                    nvgFontFace(nvg, Theme.FONT_REGULAR); nvgFontSize(nvg, 14)
                    nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
                    nvgFillColor(nvg, col(C.white)); nvgText(nvg, mx, my + 0.5, sym)

                    -- 连线中点下方直接标出倍率，玩家不必猜"生克到底加了多少"
                    local multA = self.props.mults and self.props.mults[a]
                    local multB = self.props.mults and self.props.mults[b]
                    if multA and multB then
                        local txt = string.format("%.2f/%.2f", multA, multB)
                        nvgFontFace(nvg, Theme.FONT_REGULAR); nvgFontSize(nvg, 10)
                        nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
                        nvgFillColor(nvg, col(C.woodDark, 0.92))
                        nvgText(nvg, mx, my + 21, txt)
                    end
                end
            end
        end
    end
end

function DingView:RenderFire(nvg, l, t)
    local fs = G.fireSession
    local cx, cy = l.x + l.w * 0.5, l.y + l.h * 0.60
    local dingSize = min(l.w * 0.62, l.h * 0.56)

    -- 弧形炉温表（位于鼎上方）
    local gcx, gcy = l.x + l.w * 0.5, l.y + l.h * 0.44
    local gr = min(l.w * 0.38, l.h * 0.38)
    local a0, a1 = pi * 1.12, pi * 1.88
    local span = a1 - a0

    -- 表盘底弧
    nvgBeginPath(nvg); nvgArc(nvg, gcx, gcy, gr, a0, a1, NVG_CW)
    nvgStrokeColor(nvg, col(C.paperDeep)); nvgStrokeWidth(nvg, 16); nvgStroke(nvg)

    if fs then
        local lo, hi = Fire.GetBand(fs, fs.stageIdx)
        local blo = a0 + (lo / 100) * span
        local bhi = a0 + (hi / 100) * span
        local inZone = (fs.temp >= lo and fs.temp <= hi)
        local hot = (fs.temp >= Fire.EXPLODE_TEMP)

        -- 金色目标带宽区间
        nvgBeginPath(nvg); nvgArc(nvg, gcx, gcy, gr, blo, bhi, NVG_CW)
        nvgStrokeColor(nvg, col(inZone and C.gold or C.bronze, 0.9)); nvgStrokeWidth(nvg, 16); nvgStroke(nvg)

        -- 实时指针与温度点
        local tv = max(0, min(1, fs.temp / 100))
        local pa = a0 + tv * span
        local px, py = gcx + cos(pa) * gr, gcy + sin(pa) * gr
        nvgBeginPath(nvg); nvgMoveTo(nvg, gcx, gcy); nvgLineTo(nvg, px, py)
        nvgStrokeColor(nvg, col(hot and C.bad or C.cinnabar)); nvgStrokeWidth(nvg, 3.5); nvgStroke(nvg)
        nvgBeginPath(nvg); nvgCircle(nvg, gcx, gcy, 6)
        nvgFillColor(nvg, col(C.bronze)); nvgFill(nvg)
        nvgStrokeColor(nvg, col(C.gold)); nvgStrokeWidth(nvg, 1.5); nvgStroke(nvg)
        nvgBeginPath(nvg); nvgCircle(nvg, px, py, 8)
        nvgFillColor(nvg, col(hot and C.bad or (inZone and C.gold or C.cinnabar))); nvgFill(nvg)

        -- 过热震动与红晕
        local shakeX = hot and (sin(t * 55) * 4) or 0
        if inZone or hot then
            local glowC = hot and C.bad or C.gold
            nvgBeginPath(nvg); nvgCircle(nvg, cx + shakeX, cy, dingSize * 0.56)
            nvgFillPaint(nvg, nvgRadialGradient(nvg, cx + shakeX, cy, dingSize * 0.1, dingSize * 0.56, col(glowC, 0.45), col(glowC, 0)))
            nvgFill(nvg)
        end

        local dingLv = (G.state and G.state.furnace) or 1
        if not Atlas.DrawContain(nvg, "image/prop/ding_" .. dingLv .. ".png", cx - dingSize * 0.5 + shakeX, cy - dingSize * 0.45, dingSize, dingSize, 1.0) then
            Icons.Draw(nvg, "ding", cx + shakeX, cy, dingSize * 0.75, t)
        end

        -- 炉温数值读数
        nvgFontFace(nvg, Theme.FONT_BOLD); nvgFontSize(nvg, 22)
        nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        nvgFillColor(nvg, col(hot and C.bad or (inZone and C.good or C.ink)))
        nvgText(nvg, gcx, gcy - gr - 18, string.format("%d℃", floor(fs.temp + 0.5)))
    end
end

function DingView:RenderTribulation(nvg, l, t)
    local tr = G.tribSession
    local cx, cy = l.x + l.w * 0.5, l.y + l.h * 0.52
    local dingSize = min(l.w, l.h) * 0.46
    local maxR = min(l.w, l.h) * 0.44

    -- 金光底座
    nvgBeginPath(nvg); nvgCircle(nvg, cx, cy, maxR * 0.85)
    nvgFillPaint(nvg, nvgRadialGradient(nvg, cx, cy, maxR * 0.1, maxR * 0.85, col(C.gold, 0.35), col(C.gold, 0)))
    nvgFill(nvg)

    local dingLv = (G.state and G.state.furnace) or 1
    if not Atlas.DrawContain(nvg, "image/prop/ding_" .. dingLv .. ".png", cx - dingSize * 0.5, cy - dingSize * 0.5, dingSize, dingSize, 1.0) then
        Icons.Draw(nvg, "ding", cx, cy, dingSize, t)
    end

    if tr then
        -- 中心目标判定环（target = 0.25）
        local trR = maxR * tr.target
        nvgBeginPath(nvg); nvgCircle(nvg, cx, cy, trR)
        nvgStrokeColor(nvg, col(C.gold, 0.9)); nvgStrokeWidth(nvg, 4); nvgStroke(nvg)

        -- 收缩紫霄雷环
        local curR = maxR * tr.ring
        nvgBeginPath(nvg); nvgCircle(nvg, cx, cy, max(4, curR))
        nvgStrokeColor(nvg, col({ 142, 86, 178, 255 }, 0.95)); nvgStrokeWidth(nvg, 5); nvgStroke(nvg)
    end
end

function DingView:Render(nvg)
    local l = self:GetAbsoluteLayout()
    local t = Icons.time
    if self.mode == "compose" then
        self:RenderCompose(nvg, l, t)
    elseif self.mode == "fire" then
        self:RenderFire(nvg, l, t)
    else
        self:RenderTribulation(nvg, l, t)
    end
end

return DingView
