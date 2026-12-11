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
local floor, min, max, abs, sin, cos, pi = math.floor, math.min, math.max, math.abs, math.sin, math.cos, math.pi

local ROLE_COLOR = { zuo = C.inkSoft, chen = C.bronze, jun = C.gold }

-- 预建火候渲染只读色表（炉内视角 + 通透宣纸曲线，Render 内零表分配）
local GRID_HAIR    = { 122, 84, 52, 52 }
local AXIS_LINE    = { 118, 80, 48, 86 }
local MATURE_LINE  = { 176, 54, 40, 128 }
local BAND_FILL    = { 222, 174, 78, 72 }
local CURVE_TARGET = { 176, 118, 34, 222 }
local TRACE_LIVE   = { 196, 50, 34, 255 }
local TRACE_GLOW   = { 246, 142, 48, 138 }
local TRACE_CORE   = { 255, 242, 186, 255 }
local ZONE_OX      = { 63, 125, 107, 175 }
local ZONE_SEAL    = { 170, 72, 46, 185 }
local ZONE_HOT     = { 201, 142, 42, 185 }
local FLAME_CORE   = { 255, 244, 188, 225 }
local FLAME_MID    = { 252, 186, 66, 205 }
local FLAME_OUT_OX = { 236, 98, 30, 195 }
local FLAME_OUT_RD = { 188, 44, 26, 195 }
local SPARK_COL    = { 255, 192, 82, 245 }
local SMOKE_COL    = { 86, 74, 66, 140 }
local SMOKE_CLR    = { 86, 74, 66, 0 }
local TEMP_BASE    = { 246, 226, 182, 255 }
local TEMP_WARM    = { 255, 196, 106, 255 }
local TEMP_GOLD    = { 255, 218, 112, 255 }
local TEMP_HOT     = { 255, 118, 88, 255 }
local TEMP_SHAD    = { 42, 22, 10, 195 }
local FIRE_WORD    = { 248, 234, 206, 255 }
local CURVE_LBL    = { 72, 48, 30, 235 }
local PILL_GOOD    = { 84, 134, 96, 232 }
local PILL_WARN    = { 176, 56, 42, 236 }
local PILL_NORM    = { 146, 102, 54, 224 }
local PILL_TXT     = { 252, 246, 234, 255 }
local QI_STREAM    = { 255, 216, 118, 135 }
local QI_RING      = { 255, 228, 148, 110 }
local ELIXIR_CORE  = { 255, 248, 214, 250 }
local ELIXIR_HALO  = { 248, 178, 62, 168 }
local ELIXIR_HOT   = { 246, 92, 52, 180 }
local ELIXIR_ZERO  = { 255, 214, 108, 0 }
local HERB_RIM     = { 252, 148, 42, 132 }
local HERB_RIM_HI  = { 255, 204, 96, 165 }
local HERB_RIM_CLR = { 252, 148, 42, 0 }
local LEDGE_HALO   = { 246, 230, 198, 155 }
local LEDGE_TXT    = { 62, 38, 22, 245 }
local LEDGE_GOOD   = { 34, 108, 66, 255 }
local LEDGE_BAD    = { 156, 34, 26, 255 }

-- 炉内入炉药材暂存缓冲（零逐帧表分配）
local _herbIds = {}
local _herbIsJun = {}
local _herbXs = {}
local _herbYs = {}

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
    local x0, y0, w, h = l.x, l.y, l.w, l.h
    if w <= 8 or h <= 8 then return end

    local T = fs and fs.T or 60
    local hot = (T >= Fire.EXPLODE_TEMP)
    local heatK = min(1, max(0, (T - 120) / 1100))
    local chamberCx = x0 + w * 0.5

    local rootL = self.props.getRootLayout and self.props.getRootLayout()
    local fullY = (rootL and rootL.h and rootL.h > 0) and rootL.y or (y0 - 44)
    local fullH = (rootL and rootL.h and rootL.h > 0) and rootL.h or (y0 + h + 112)

    -- 1. 顶部炉温读数 + 火色 + 提示胶囊（直接融于顶部暖雾，零大块黑底）
    local numY = max(y0 + 12, fullY + fullH * 0.064)
    local tempCol = TEMP_BASE
    if T >= Fire.PLAN.overT then
        tempCol = TEMP_HOT
    elseif T >= Fire.PLAN.matureT then
        tempCol = TEMP_GOLD
    elseif T >= 560 then
        tempCol = TEMP_WARM
    end
    local tempStr = string.format("%d℃", floor(T + 0.5))
    nvgFontFace(nvg, Theme.FONT_BOLD); nvgFontSize(nvg, 33)
    nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    nvgFillColor(nvg, col(TEMP_SHAD)); nvgText(nvg, chamberCx, numY + 1.5, tempStr)
    nvgFillColor(nvg, col(tempCol));  nvgText(nvg, chamberCx, numY, tempStr)

    nvgFontFace(nvg, Theme.FONT_BOLD); nvgFontSize(nvg, 13)
    nvgFillColor(nvg, col(TEMP_SHAD)); nvgText(nvg, chamberCx, numY + 24, "火色 · " .. Fire.FireWord(T))
    nvgFillColor(nvg, col(FIRE_WORD)); nvgText(nvg, chamberCx, numY + 23, "火色 · " .. Fire.FireWord(T))

    local hintMsg, isWarn, isGood = Fire.Hint(fs)
    local _, glyphCnt = hintMsg:gsub("[^\128-\191]", "")
    local pillW = min(228, max(132, glyphCnt * 13 + 26))
    local pillY = numY + 34
    nvgBeginPath(nvg); nvgRoundedRect(nvg, chamberCx - pillW * 0.5, pillY, pillW, 21, 10.5)
    nvgFillColor(nvg, col(isWarn and PILL_WARN or (isGood and PILL_GOOD or PILL_NORM))); nvgFill(nvg)
    nvgFontFace(nvg, Theme.FONT_BOLD); nvgFontSize(nvg, 12)
    nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    nvgFillColor(nvg, col(PILL_TXT)); nvgText(nvg, chamberCx, pillY + 10.5, hintMsg)

    -- 2. 开放式「火候谱」大曲线（直接绘制于底图浅米区，零暗框遮罩）
    local cy0 = max(pillY + 25, fullY + fullH * 0.175)
    local cyEnd = fullY + fullH * 0.404
    local ch = max(120, cyEnd - cy0)
    local cx0, cw = x0 + 6, w - 12

    local padX = 8
    local gw = max(40, cw - padX * 2)
    local topLblH, botBarH = 20, 22
    local gh = max(40, ch - topLblH - botBarH)
    local tCur = fs and fs.t or 0
    local tMax = max(26, tCur + 3)
    local function X(sec) return cx0 + padX + (sec / tMax) * gw end
    local function Y(tempC) return cy0 + topLblH + gh - (min(1450, max(0, tempC)) / 1450) * gh end

    -- 竖向分段虚线 + 底轴线 + 600℃ 预热线 + 1220℃ 丹熟线
    local yBase = Y(0)
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, X(0), Y(1420));  nvgLineTo(nvg, X(0), yBase)
    nvgMoveTo(nvg, X(6), Y(1420));  nvgLineTo(nvg, X(6), yBase)
    nvgMoveTo(nvg, X(11), Y(1420)); nvgLineTo(nvg, X(11), yBase)
    if 18 <= tMax then nvgMoveTo(nvg, X(18), Y(1420)); nvgLineTo(nvg, X(18), yBase) end
    nvgMoveTo(nvg, X(0), Y(600));   nvgLineTo(nvg, X(tMax), Y(600))
    nvgStrokeColor(nvg, col(GRID_HAIR)); nvgStrokeWidth(nvg, 1.0); nvgStroke(nvg)

    nvgBeginPath(nvg); nvgMoveTo(nvg, X(0), yBase); nvgLineTo(nvg, X(tMax), yBase)
    nvgStrokeColor(nvg, col(AXIS_LINE)); nvgStrokeWidth(nvg, 1.2); nvgStroke(nvg)

    local yMat = Y(Fire.PLAN.matureT)
    nvgBeginPath(nvg)
    local dxDot = X(0)
    while dxDot < X(tMax) do
        nvgMoveTo(nvg, dxDot, yMat)
        nvgLineTo(nvg, min(dxDot + 5, X(tMax)), yMat)
        dxDot = dxDot + 9
    end
    nvgStrokeColor(nvg, col(MATURE_LINE)); nvgStrokeWidth(nvg, 1.2); nvgStroke(nvg)

    -- 温暖金色容差带 + 标准升温目标线
    local tol = fs and fs.tol or 90
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, X(0), Y(Fire.TargetT(fs, 0) + tol))
    local stp = 0.7
    local ts = stp
    while ts <= tMax do
        nvgLineTo(nvg, X(ts), Y(Fire.TargetT(fs, ts) + tol))
        ts = ts + stp
    end
    ts = tMax
    while ts >= 0 do
        nvgLineTo(nvg, X(ts), Y(Fire.TargetT(fs, ts) - tol))
        ts = ts - stp
    end
    nvgClosePath(nvg)
    nvgFillColor(nvg, col(BAND_FILL)); nvgFill(nvg)

    nvgBeginPath(nvg)
    nvgMoveTo(nvg, X(0), Y(Fire.TargetT(fs, 0)))
    ts = stp
    while ts <= tMax do
        nvgLineTo(nvg, X(ts), Y(Fire.TargetT(fs, ts)))
        ts = ts + stp
    end
    nvgStrokeColor(nvg, col(CURVE_TARGET)); nvgStrokeWidth(nvg, 2.1); nvgStroke(nvg)

    -- 顶部四段阶段名 + 右上角贴合度
    nvgFontFace(nvg, Theme.FONT_BOLD); nvgFontSize(nvg, 12)
    nvgTextAlign(nvg, NVG_ALIGN_LEFT + NVG_ALIGN_TOP)
    nvgFillColor(nvg, col(CURVE_LBL))
    nvgText(nvg, X(0.3),  cy0 + 2, "预热")
    nvgText(nvg, X(6.1),  cy0 + 2, "升温")
    nvgText(nvg, X(11.3), cy0 + 2, "炼化")
    nvgText(nvg, X(18.3), cy0 + 2, "丹熟")

    -- 底部风门引导条（开风清烟 / 关风蕴灵）
    local xSplit = min(X(tMax), X(11.0))
    local zoneY = cy0 + ch - 6
    nvgBeginPath(nvg); nvgRect(nvg, X(0), zoneY, max(2, xSplit - X(0)), 4)
    nvgFillColor(nvg, col(ZONE_OX)); nvgFill(nvg)
    local isOpenPref = fs and fs.preferMode == "open"
    nvgBeginPath(nvg); nvgRect(nvg, xSplit, zoneY, max(2, X(tMax) - xSplit), 4)
    nvgFillColor(nvg, col(isOpenPref and ZONE_HOT or ZONE_SEAL)); nvgFill(nvg)

    nvgFontSize(nvg, 12)
    nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_BOTTOM)
    nvgFillColor(nvg, col(C.bronze))
    nvgText(nvg, (X(0) + xSplit) * 0.5, zoneY - 2, "开风清烟")
    nvgFillColor(nvg, col(isOpenPref and TEMP_GOLD or C.wood))
    nvgText(nvg, (xSplit + X(tMax)) * 0.5, zoneY - 2, isOpenPref and "开风烈淬" or "关风蕴灵")

    -- 实际炉温朱砂折线 + 荧光末端点 + 贴合度
    if fs then
        local N = fs.histN or 0
        if N >= 2 then
            nvgBeginPath(nvg)
            nvgMoveTo(nvg, X(fs.histT[1]), Y(fs.histV[1]))
            for i = 2, N do nvgLineTo(nvg, X(fs.histT[i]), Y(fs.histV[i])) end
            nvgStrokeColor(nvg, col(TRACE_LIVE))
            nvgStrokeWidth(nvg, 2.8); nvgStroke(nvg)
        end
        if N >= 1 then
            local px, py = X(fs.histT[N]), Y(fs.histV[N])
            if fs.onTrack and not fs.stopped then
                nvgBeginPath(nvg); nvgCircle(nvg, px, py, 7.5)
                nvgFillColor(nvg, col(TRACE_GLOW)); nvgFill(nvg)
            end
            nvgBeginPath(nvg); nvgCircle(nvg, px, py, 4.0)
            nvgFillColor(nvg, col(TRACE_LIVE)); nvgFill(nvg)
            nvgBeginPath(nvg); nvgCircle(nvg, px, py, 1.8)
            nvgFillColor(nvg, col(TRACE_CORE)); nvgFill(nvg)
        end

        local fitPct = floor(fs.curve * 100 + 0.5)
        nvgFontFace(nvg, Theme.FONT_BOLD); nvgFontSize(nvg, 12)
        nvgTextAlign(nvg, NVG_ALIGN_RIGHT + NVG_ALIGN_TOP)
        nvgFillColor(nvg, col((fitPct >= 82) and C.good or (fitPct >= 55 and C.wood or C.bad)))
        nvgText(nvg, X(tMax), cy0 + 2, string.format("贴合 %d%%", fitPct))
    end

    -- 3. 炉内火膛动态舞台（无外部丹炉！炭床燃焰 + 配方本炉药材悬炉融丹）
    local chamTop = fullY + fullH * 0.475
    local hearthY = fullY + fullH * 0.744
    local chamH = max(116, hearthY - chamTop)
    local chamW = min(w * 0.68, chamH * 1.18)
    local herbsCy = chamTop + chamH * 0.44
    local shakeX = hot and (sin(t * 55) * 3.5) or 0
    local fireI = fs and fs.fireI or 0.3
    local isRed = fs and fs.fireRed or 0
    local burst = fs and fs.burst or 0

    -- 黑体炉膛暖焰背辉（随实际炉温由暗褐渐变炽红金黄）
    if T >= 140 or hot then
        local br, bg, bb = Fire.Blackbody(T)
        local rI = max(180, min(255, floor((0.72 + br * 0.28) * 255)))
        local gI = max(65,  min(240, floor((0.28 + bg * 0.72) * 255)))
        local bI = max(18,  min(185, floor((0.08 + bb * 0.92) * 255)))
        local aI = hot and 165 or max(42, min(145, floor((0.20 + heatK * 0.46 + burst * 0.14) * 255)))
        local glowY = hearthY - chamH * 0.30
        local glowR = chamW * 0.62
        nvgBeginPath(nvg); nvgCircle(nvg, chamberCx + shakeX, glowY, glowR)
        nvgFillPaint(nvg, nvgRadialGradient(nvg, chamberCx + shakeX, glowY, glowR * 0.10, glowR, nvgRGBA(rI, gI, bI, aI), nvgRGBA(rI, gI, bI, 0)))
        nvgFill(nvg)
    end

    -- 炭床底部错落摇曳火舌（紧贴背景灵炭木垛起火舔舐，止火后收为低炭余火）
    local flameScale = (fs and fs.stopped) and 0.36 or 1.0
    if (not fs or not fs.stopped) or fireI > 0.08 then
        nvgBeginPath(nvg); nvgEllipse(nvg, chamberCx + shakeX, hearthY + 2, chamW * 0.34, 8)
        nvgFillColor(nvg, col(isRed > 0.5 and FLAME_OUT_RD or FLAME_OUT_OX, 0.48 * flameScale)); nvgFill(nvg)
        for i = -4, 4 do
            local dist = abs(i) / 4.0
            local seedH = 0.72 + 0.34 * (((abs(i) * 5 + (i > 0 and 2 or 0)) % 5) / 4)
            local baseShift = sin(i * 2.1) * 4.5
            local fx = chamberCx + i * (chamW * 0.068) + shakeX
            local fy = hearthY + 3 + baseShift * 0.4
            local fH = (chamH * 0.16 + chamH * 0.24 * min(1.35, fireI + heatK * 0.26 + burst * 0.34))
                * (1.0 - dist * 0.44) * seedH * flameScale * (0.86 + 0.14 * sin(t * 10.2 + i * 2.2))
            local fW = chamW * (0.086 - dist * 0.024)
            local sway = sin(t * 6.9 + i * 2.3) * (6.5 + abs(i) * 0.9)
            nvgBeginPath(nvg)
            nvgMoveTo(nvg, fx - fW * 0.78, fy)
            nvgQuadTo(nvg, fx - fW * 1.10, fy - fH * 0.42, fx + sway, fy - fH)
            nvgQuadTo(nvg, fx + fW * 1.10, fy - fH * 0.42, fx + fW * 0.78, fy)
            nvgClosePath(nvg)
            nvgFillColor(nvg, col(isRed > 0.5 and FLAME_OUT_RD or FLAME_OUT_OX, 0.68 * flameScale)); nvgFill(nvg)

            nvgBeginPath(nvg)
            nvgMoveTo(nvg, fx - fW * 0.46, fy)
            nvgQuadTo(nvg, fx - fW * 0.64, fy - fH * 0.32, fx + sway * 0.62, fy - fH * 0.72)
            nvgQuadTo(nvg, fx + fW * 0.64, fy - fH * 0.32, fx + fW * 0.46, fy)
            nvgClosePath(nvg)
            nvgFillColor(nvg, col(FLAME_MID, 0.74 * flameScale)); nvgFill(nvg)

            nvgBeginPath(nvg)
            nvgMoveTo(nvg, fx - fW * 0.24, fy)
            nvgQuadTo(nvg, fx - fW * 0.32, fy - fH * 0.20, fx + sway * 0.35, fy - fH * 0.44)
            nvgQuadTo(nvg, fx + fW * 0.32, fy - fH * 0.20, fx + fW * 0.24, fy)
            nvgClosePath(nvg)
            nvgFillColor(nvg, col(FLAME_CORE, 0.85 * flameScale)); nvgFill(nvg)
        end
    end

    -- 关风低温闷烟（在炉膛内部升腾）
    local smokeA = fs and fs.smokeA or 0
    if smokeA > 0.03 then
        for i = 1, 5 do
            local ph = (t * 0.35 + i * 0.19) % 1
            local sx = chamberCx + sin(t * 2 + i * 1.7) * chamW * 0.28
            local sy = hearthY - 12 - ph * chamH * 0.72
            local sr = chamW * (0.14 + ph * 0.16)
            nvgBeginPath(nvg); nvgCircle(nvg, sx, sy, sr)
            nvgFillPaint(nvg, nvgRadialGradient(nvg, sx, sy, sr * 0.1, sr, col(SMOKE_COL, smokeA * (1 - ph)), col(SMOKE_CLR)))
            nvgFill(nvg)
        end
    end

    -- 收集本炉入炉药材（君药置顶首位，其余按九宫格顺序）
    local grid = (G.pendingResult and G.pendingResult.grid) or (G.compose and G.compose.grid)
    local cnt = 0
    if grid then
        local junId = grid[Defs.CELL_JUN]
        if junId and Herbs.byId[junId] then
            cnt = cnt + 1
            _herbIds[cnt] = junId
            _herbIsJun[cnt] = true
        end
        for i = 1, 9 do
            if i ~= Defs.CELL_JUN then
                local hid = grid[i]
                if hid and Herbs.byId[hid] then
                    cnt = cnt + 1
                    _herbIds[cnt] = hid
                    _herbIsJun[cnt] = false
                end
            end
        end
    end
    if cnt == 0 then
        cnt = 3
        _herbIds[1], _herbIsJun[1] = "huangjing", true
        _herbIds[2], _herbIsJun[2] = "gancao", false
        _herbIds[3], _herbIsJun[3] = "bohe", false
    end

    -- 计算药材悬炉坐标、灵气旋流与中央丹胚聚灵核
    local coreX = chamberCx + shakeX
    local coreY = herbsCy
    local matK = min(1.2, max(0, fs and fs.maturity or 0))
    local pull = 1.0 - min(1.0, matK) * 0.16
    local ringRx = chamW * (cnt <= 5 and 0.31 or 0.34) * pull
    local ringRy = chamH * (cnt <= 5 and 0.28 or 0.31) * pull
    local orbit = t * (0.12 + heatK * 0.24)
    local herbSz
    if cnt <= 3 then     herbSz = min(64, chamH * 0.27)
    elseif cnt <= 5 then herbSz = min(56, chamH * 0.24)
    elseif cnt <= 7 then herbSz = min(48, chamH * 0.20)
    else                 herbSz = min(42, chamH * 0.17) end

    for i = 1, cnt do
        local hx, hy
        local bob = sin(t * 2.1 + i * 1.45) * (3.0 + heatK * 2.0)
        if cnt == 1 then
            hx = coreX
            hy = coreY - chamH * 0.08 + bob
        elseif cnt == 2 then
            local side = (i == 1) and -1 or 1
            hx = coreX + side * ringRx * 0.85
            hy = coreY - chamH * 0.04 + bob
        else
            local ang = -pi * 0.5 + (i - 1) * (pi * 2 / cnt) + orbit
            hx = coreX + cos(ang) * ringRx
            hy = coreY + sin(ang) * ringRy + bob
        end
        _herbXs[i] = hx
        _herbYs[i] = hy
    end

    -- 灵气旋环与药气汇流丝缕
    local coreR = 7 + heatK * 8 + min(1.2, matK) * 7
    if heatK > 0.06 then
        local qA = min(1, heatK * 0.72 + matK * 0.35)
        for k = 1, 2 do
            local rRing = coreR * (1.55 + k * 0.55)
            local a0 = t * (k == 1 and 1.1 or -0.8)
            nvgBeginPath(nvg); nvgArc(nvg, coreX, coreY, rRing, a0, a0 + pi * 1.35, NVG_CW)
            nvgStrokeColor(nvg, col(QI_RING, qA * 0.75)); nvgStrokeWidth(nvg, 1.5); nvgStroke(nvg)
        end
        for i = 1, cnt do
            local hx, hy = _herbXs[i], _herbYs[i]
            local dx, dy = coreX - hx, coreY - hy
            local mx = (hx + coreX) * 0.5 - dy * 0.24
            local my = (hy + coreY) * 0.5 + dx * 0.24
            nvgBeginPath(nvg); nvgMoveTo(nvg, hx, hy); nvgQuadTo(nvg, mx, my, coreX, coreY)
            nvgStrokeColor(nvg, col(QI_STREAM, qA * 0.65)); nvgStrokeWidth(nvg, 1.6); nvgStroke(nvg)
        end
    end

    -- 中央新生丹胚灵核
    local haloR = coreR * 2.5
    local haloCol = hot and ELIXIR_HOT or ELIXIR_HALO
    nvgBeginPath(nvg); nvgCircle(nvg, coreX, coreY, haloR)
    nvgFillPaint(nvg, nvgRadialGradient(nvg, coreX, coreY, coreR * 0.2, haloR, col(haloCol, 0.35 + heatK * 0.50 + min(1, matK) * 0.15), col(ELIXIR_ZERO)))
    nvgFill(nvg)
    nvgBeginPath(nvg); nvgCircle(nvg, coreX, coreY, coreR * 0.45)
    nvgFillColor(nvg, col(ELIXIR_CORE, 0.38 + heatK * 0.55)); nvgFill(nvg)

    -- 绘制本炉悬浮药材（附底部烤火金橙光晕）
    local rimAlpha = 0.28 + heatK * 0.62 + burst * 0.15
    for i = 1, cnt do
        local hx, hy = _herbXs[i], _herbYs[i]
        local sz = _herbIsJun[i] and (herbSz * 1.10) or herbSz
        local rGlow = sz * 0.62
        nvgBeginPath(nvg); nvgCircle(nvg, hx, hy + sz * 0.06, rGlow)
        nvgFillPaint(nvg, nvgRadialGradient(nvg, hx, hy + sz * 0.06, sz * 0.10, rGlow, col(_herbIsJun[i] and HERB_RIM_HI or HERB_RIM, min(1, rimAlpha)), col(HERB_RIM_CLR)))
        nvgFill(nvg)
        Icons.Herb(nvg, _herbIds[i], hx - sz * 0.5, hy - sz * 0.5, sz, sz, 1.0)
    end

    -- 炉内上升火星与余烬粒子
    if (not fs or not fs.stopped) and (burst > 0.05 or fireI > 0.28) then
        local spCnt = burst > 0.05 and 12 or 6
        for i = 1, spCnt do
            local ph = (t * 1.15 + i * 0.21) % 1
            local spx = chamberCx + sin(i * 3.7 + t * 3.8) * chamW * 0.36
            local spy = hearthY - ph * chamH * 0.92
            nvgBeginPath(nvg); nvgCircle(nvg, spx, spy, 2.2 * (1 - ph * 0.45))
            nvgFillColor(nvg, col(SPARK_COL, (1 - ph) * (0.55 + burst * 0.45))); nvgFill(nvg)
        end
    end

    -- 4. 炉口石台缘提示（丹候 · 丹熟 XX% · 可止火 / 止火后提示退火）
    local ledgeY = min(y0 + h - 4, fullY + fullH * 0.822)
    if fs and fs.awaitCool then
        local mPct = floor(min(150, (fs.maturity or 0) * 100) + 0.5)
        local cStr = string.format("已止火 · 丹熟 %d%% · 请择退火", mPct)
        nvgBeginPath(nvg); nvgRoundedRect(nvg, chamberCx - 104, ledgeY - 18, 208, 20, 10)
        nvgFillColor(nvg, col(LEDGE_HALO)); nvgFill(nvg)
        nvgFontFace(nvg, Theme.FONT_BOLD); nvgFontSize(nvg, 13)
        nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_BOTTOM)
        nvgFillColor(nvg, col(LEDGE_GOOD))
        nvgText(nvg, chamberCx, ledgeY, cStr)
    elseif fs and fs.maturity > 0.01 then
        local mPct = floor(min(150, fs.maturity * 100) + 0.5)
        local mStr = string.format("丹候 · 丹熟 %d%%", mPct)
        local mCol = LEDGE_TXT
        if fs.maturity >= 0.88 and fs.maturity <= 1.15 then
            mStr = mStr .. " · 可止火"
            mCol = LEDGE_GOOD
        elseif fs.maturity > 1.15 then
            mStr = mStr .. " · 过火"
            mCol = LEDGE_BAD
        end
        nvgBeginPath(nvg); nvgRoundedRect(nvg, chamberCx - 96, ledgeY - 18, 192, 20, 10)
        nvgFillColor(nvg, col(LEDGE_HALO)); nvgFill(nvg)
        nvgFontFace(nvg, Theme.FONT_BOLD); nvgFontSize(nvg, 13)
        nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_BOTTOM)
        nvgFillColor(nvg, col(mCol))
        nvgText(nvg, chamberCx, ledgeY, mStr)
    elseif fs then
        local stageTxt = string.format("炉内融丹 · 贴合 %d%%", floor(fs.curve * 100 + 0.5))
        nvgBeginPath(nvg); nvgRoundedRect(nvg, chamberCx - 92, ledgeY - 18, 184, 20, 10)
        nvgFillColor(nvg, col(LEDGE_HALO, 0.80)); nvgFill(nvg)
        nvgFontFace(nvg, Theme.FONT_BOLD); nvgFontSize(nvg, 12)
        nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_BOTTOM)
        nvgFillColor(nvg, col(LEDGE_TXT))
        nvgText(nvg, chamberCx, ledgeY, stageTxt)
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
