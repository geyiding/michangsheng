-- ============================================================================
-- Iso：2:1 等距投影工具（丹房场景用）
--   世界坐标：gx 向右下、gy 向左下、gz 向上；单位 = 1 块地砖
--   屏幕坐标：sx = ox + (gx - gy) * TW/2 ；sy = oy + (gx + gy) * TH/2 - gz * ZH
--   约定：每帧 Render 开头调用 Iso.Setup 设定原点与砖块尺寸；所有函数不分配表
-- ============================================================================

local Iso = {}

local ox, oy, HW, HH, ZH = 0, 0, 24, 12, 24

--- 设定投影：(originX, originY) 是世界 (0,0,0) 的屏幕位置；tw 是一块砖的屏幕宽
function Iso.Setup(originX, originY, tw)
    ox, oy = originX, originY
    HW = tw * 0.5
    HH = tw * 0.25
    ZH = tw * 0.5
end

function Iso.TileW() return HW * 2 end
function Iso.Origin() return ox, oy end

--- 世界 → 屏幕
function Iso.P(gx, gy, gz)
    return ox + (gx - gy) * HW, oy + (gx + gy) * HH - (gz or 0) * ZH
end

--- 用 4 个世界点画一个闭合四边形路径（调用方负责 BeginPath 之后的 Fill/Stroke）
function Iso.QuadPath(nvg, x1, y1, z1, x2, y2, z2, x3, y3, z3, x4, y4, z4)
    local P = Iso.P
    local sx, sy = P(x1, y1, z1)
    nvgMoveTo(nvg, sx, sy)
    sx, sy = P(x2, y2, z2); nvgLineTo(nvg, sx, sy)
    sx, sy = P(x3, y3, z3); nvgLineTo(nvg, sx, sy)
    sx, sy = P(x4, y4, z4); nvgLineTo(nvg, sx, sy)
    nvgClosePath(nvg)
end

--- 填充一个四边形
function Iso.Quad(nvg, col, x1, y1, z1, x2, y2, z2, x3, y3, z3, x4, y4, z4)
    nvgBeginPath(nvg)
    Iso.QuadPath(nvg, x1, y1, z1, x2, y2, z2, x3, y3, z3, x4, y4, z4)
    nvgFillColor(nvg, col)
    nvgFill(nvg)
end

--- 立方体：顶面 top、左前面（gy = y1）left、右前面（gx = x1）right；edge 可选描边色
function Iso.Box(nvg, x0, y0, z0, x1, y1, z1, top, left, right, edge)
    if left then
        Iso.Quad(nvg, left, x0, y1, z0, x1, y1, z0, x1, y1, z1, x0, y1, z1)
    end
    if right then
        Iso.Quad(nvg, right, x1, y0, z0, x1, y1, z0, x1, y1, z1, x1, y0, z1)
    end
    if top then
        Iso.Quad(nvg, top, x0, y0, z1, x1, y0, z1, x1, y1, z1, x0, y1, z1)
    end
    if edge then
        nvgBeginPath(nvg)
        local P = Iso.P
        local ax, ay = P(x0, y1, z1)
        local bx, by = P(x1, y1, z1)
        local cx, cy = P(x1, y0, z1)
        local dx, dy = P(x0, y0, z1)
        nvgMoveTo(nvg, ax, ay); nvgLineTo(nvg, bx, by); nvgLineTo(nvg, cx, cy)
        nvgLineTo(nvg, dx, dy); nvgClosePath(nvg)
        local ex, ey = P(x1, y1, z0)
        nvgMoveTo(nvg, bx, by); nvgLineTo(nvg, ex, ey)
        local fx, fy = P(x0, y1, z0)
        local gx2, gy2 = P(x1, y0, z0)
        nvgMoveTo(nvg, ax, ay); nvgLineTo(nvg, fx, fy); nvgLineTo(nvg, ex, ey); nvgLineTo(nvg, gx2, gy2)
        nvgLineTo(nvg, cx, cy)
        nvgStrokeColor(nvg, edge)
        nvgStrokeWidth(nvg, 1)
        nvgStroke(nvg)
    end
end

-- ---------------------------------------------------------------------------
-- 平面局部坐标系：在墙面 / 柜面 / 台面上画「正视」的 2D 图，NanoVG 自动错切成等距
--   调用前 nvgSave，画完 nvgRestore
-- ---------------------------------------------------------------------------

--- 平面 gx = c（左墙及平行面）：u 沿 +gy，v 从 ztop 向下
function Iso.PlaneX(nvg, c, ztop)
    local ex, ey = Iso.P(c, 0, ztop)
    nvgTransform(nvg, -HW, HH, 0, ZH, ex, ey)
end

--- 平面 gy = c（右墙及平行面）：u 沿 +gx，v 从 ztop 向下
function Iso.PlaneY(nvg, c, ztop)
    local ex, ey = Iso.P(0, c, ztop)
    nvgTransform(nvg, HW, HH, 0, ZH, ex, ey)
end

--- 水平面 gz = c：u 沿 +gx，v 沿 +gy
function Iso.PlaneZ(nvg, c)
    local ex, ey = Iso.P(0, 0, c)
    nvgTransform(nvg, HW, HH, -HW, HH, ex, ey)
end

return Iso
