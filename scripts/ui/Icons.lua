-- ============================================================================
-- Icons：程序化图标（NanoVG），HUD / 弹窗 / 导航共用；正式美术到位后可逐个替换为贴图
--   Icons.Draw(nvg, kind, cx, cy, size, t)  —— size 为图标外框边长，t 为动画时间
--   Icons.Pill(...) 丹药；Icons.Widget 是可直接放进布局的图标控件
--   约定：颜色在模块加载时预建为 {r,g,b,a}，绘制时不新建表
-- ============================================================================

local UI = require("urhox-libs/UI")
local Theme = require("ui/Theme")
local Atlas = require("ui/Atlas")

local Icons = {}
local C = Theme.C
local col = Theme.nvg
local pi, sin, cos, floor, min = math.pi, math.sin, math.cos, math.floor, math.min

local K = {
    stone = { 92, 168, 196, 255 }, stoneHi = { 196, 236, 246, 255 }, stoneLo = { 52, 110, 140, 255 },
    sand = { 222, 186, 120, 255 }, glass = { 220, 232, 236, 200 },
    skin = { 248, 222, 196, 255 }, hair = { 46, 34, 30, 255 }, robe = { 72, 112, 120, 255 },
    leaf = { 94, 150, 84, 255 }, leafLo = { 60, 108, 58, 255 },
    gourd = { 214, 160, 78, 255 }, gourdLo = { 168, 112, 50, 255 }, cord = { 170, 52, 40, 255 },
    bronze = { 63, 125, 107, 255 }, bronzeLo = { 40, 88, 74, 255 }, bronzeHi = { 120, 176, 156, 255 },
    paper = { 246, 236, 214, 255 }, rod = { 122, 52, 34, 255 },
    pouch = { 196, 60, 46, 255 }, pouchLo = { 140, 36, 28, 255 },
    roof = { 122, 52, 34, 255 }, wall = { 240, 230, 210, 255 },
    coin = { 226, 184, 102, 255 }, coinLo = { 170, 128, 52, 255 },
    mount = { 92, 132, 116, 255 }, mountLo = { 60, 96, 84, 255 },
    lotus = { 232, 140, 150, 255 }, lotusLo = { 196, 92, 108, 255 },
    cat = { 232, 146, 64, 255 }, catLo = { 186, 102, 36, 255 },
    lock = { 140, 128, 112, 255 }, white = { 255, 255, 255, 255 }, ink = { 58, 40, 30, 255 },
    fire = { 244, 154, 58, 255 }, fireHi = { 255, 214, 122, 255 },
    shadow = { 0, 0, 0, 40 },
}
Icons.K = K

local function circle(nvg, x, y, r, c)
    nvgBeginPath(nvg); nvgCircle(nvg, x, y, r); nvgFillColor(nvg, c); nvgFill(nvg)
end
local function ellipse(nvg, x, y, rx, ry, c)
    nvgBeginPath(nvg); nvgEllipse(nvg, x, y, rx, ry); nvgFillColor(nvg, c); nvgFill(nvg)
end
local function rrect(nvg, x, y, w, h, r, c)
    nvgBeginPath(nvg); nvgRoundedRect(nvg, x, y, w, h, r); nvgFillColor(nvg, c); nvgFill(nvg)
end
local function stroke(nvg, c, w)
    nvgStrokeColor(nvg, c); nvgStrokeWidth(nvg, w); nvgStroke(nvg)
end
Icons.circle, Icons.ellipse, Icons.rrect, Icons.stroke = circle, ellipse, rrect, stroke

-- 明暗缓存：同一颜色表只算一次，绘制时不再分配
local shadeCache = {}
local function shades(c)
    local e = shadeCache[c]
    if not e then
        e = { hi = Theme.shade(c, 1.45), lo = Theme.shade(c, 0.72) }
        shadeCache[c] = e
    end
    return e
end
Icons.shades = shades

-- ---------------------------------------------------------------------------
-- 丹药：优先使用手绘贴图（image/pill/<id>.png），未加载时走程序化圆丹
-- ---------------------------------------------------------------------------
function Icons.Pill(nvg, cx, cy, r, c, glowC, wen, locked, t, pillId)
    t = t or 0
    if locked then
        if pillId and Atlas.DrawContain(nvg, Atlas.PillImg(pillId), cx - r * 1.15, cy - r * 1.15, r * 2.3, r * 2.3, 0.22) then
            return
        end
        circle(nvg, cx, cy, r, col(C.inkFaint, 0.35))
        circle(nvg, cx - r * 0.3, cy - r * 0.3, r * 0.25, col(C.white, 0.18))
        return
    end
    if glowC then
        nvgBeginPath(nvg); nvgCircle(nvg, cx, cy, r * 1.6)
        nvgFillPaint(nvg, nvgRadialGradient(nvg, cx, cy, r * 0.6, r * 1.6, col(glowC, 0.55 + 0.15 * sin(t * 3)), col(glowC, 0)))
        nvgFill(nvg)
    end
    if pillId and Atlas.DrawContain(nvg, Atlas.PillImg(pillId), cx - r * 1.15, cy - r * 1.15, r * 2.3, r * 2.3, 1.0) then
        for i = 1, min(wen or 0, 3) do
            nvgBeginPath(nvg)
            nvgEllipse(nvg, cx, cy, r * (0.8 + i * 0.12), r * (0.28 + i * 0.05))
            stroke(nvg, col(C.gold, 0.75), 1.2)
        end
        return
    end
    ellipse(nvg, cx, cy + r * 0.92, r * 0.8, r * 0.22, col(K.shadow))
    local sh = shades(c)
    nvgBeginPath(nvg); nvgCircle(nvg, cx, cy, r)
    nvgFillPaint(nvg, nvgRadialGradient(nvg, cx - r * 0.35, cy - r * 0.4, r * 0.1, r * 1.15, col(sh.hi), col(sh.lo)))
    nvgFill(nvg)
    -- 丹纹：绕丹的细金圈
    for i = 1, min(wen or 0, 3) do
        nvgBeginPath(nvg)
        nvgEllipse(nvg, cx, cy, r * (0.55 + i * 0.12), r * (0.18 + i * 0.05))
        stroke(nvg, col(C.gold, 0.85), 1)
    end
    circle(nvg, cx - r * 0.35, cy - r * 0.38, r * 0.22, col(C.white, 0.75))
end

-- ---------------------------------------------------------------------------
-- 各类图标
-- ---------------------------------------------------------------------------
local DRAW = {}

-- 头像：散修半身（发髻 + 脸 + 青袍），外圈金边圆章
DRAW.avatar = function(nvg, x, y, s)
    local r = s * 0.5
    circle(nvg, x, y, r, col(C.paperDeep))
    nvgSave(nvg)
    nvgScissor(nvg, x - r, y - r, r * 2, r * 2)
    ellipse(nvg, x, y + r * 0.95, r * 0.78, r * 0.55, col(K.robe))
    nvgBeginPath(nvg); nvgMoveTo(nvg, x - r * 0.22, y + r * 0.42); nvgLineTo(nvg, x, y + r * 0.72); nvgLineTo(nvg, x + r * 0.22, y + r * 0.42)
    stroke(nvg, col(C.paper), r * 0.08)
    ellipse(nvg, x, y + r * 0.02, r * 0.34, r * 0.4, col(K.skin))
    ellipse(nvg, x, y - r * 0.26, r * 0.38, r * 0.2, col(K.hair))
    circle(nvg, x, y - r * 0.5, r * 0.17, col(K.hair))
    rrect(nvg, x - r * 0.24, y - r * 0.44, r * 0.48, r * 0.06, r * 0.03, col(C.gold))
    circle(nvg, x - r * 0.13, y + r * 0.04, r * 0.04, col(K.ink))
    circle(nvg, x + r * 0.13, y + r * 0.04, r * 0.04, col(K.ink))
    nvgRestore(nvg)
    nvgBeginPath(nvg); nvgCircle(nvg, x, y, r - 1)
    stroke(nvg, col(C.gold), 2)
end

-- 灵石：六棱晶体
DRAW.stone = function(nvg, x, y, s)
    local w, h = s * 0.36, s * 0.44
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, x, y - h); nvgLineTo(nvg, x + w, y - h * 0.35); nvgLineTo(nvg, x + w * 0.8, y + h * 0.6)
    nvgLineTo(nvg, x, y + h); nvgLineTo(nvg, x - w * 0.8, y + h * 0.6); nvgLineTo(nvg, x - w, y - h * 0.35)
    nvgClosePath(nvg)
    nvgFillPaint(nvg, nvgLinearGradient(nvg, x - w, y - h, x + w, y + h, col(K.stoneHi), col(K.stoneLo)))
    nvgFill(nvg)
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, x, y - h); nvgLineTo(nvg, x - w * 0.25, y + h * 0.1); nvgLineTo(nvg, x, y + h)
    nvgMoveTo(nvg, x - w * 0.25, y + h * 0.1); nvgLineTo(nvg, x + w, y - h * 0.35)
    stroke(nvg, col(C.white, 0.6), 1)
end

-- 寿元：沙漏
DRAW.hourglass = function(nvg, x, y, s)
    local w, h = s * 0.3, s * 0.4
    rrect(nvg, x - w - 2, y - h - 3, (w + 2) * 2, 4, 2, col(K.rod))
    rrect(nvg, x - w - 2, y + h - 1, (w + 2) * 2, 4, 2, col(K.rod))
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, x - w, y - h); nvgLineTo(nvg, x + w, y - h); nvgLineTo(nvg, x + 2, y)
    nvgLineTo(nvg, x + w, y + h); nvgLineTo(nvg, x - w, y + h); nvgLineTo(nvg, x - 2, y); nvgClosePath(nvg)
    nvgFillColor(nvg, col(K.glass)); nvgFill(nvg)
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, x - w * 0.55, y - h * 0.45); nvgLineTo(nvg, x + w * 0.55, y - h * 0.45); nvgLineTo(nvg, x, y)
    nvgClosePath(nvg)
    nvgMoveTo(nvg, x - w * 0.8, y + h); nvgLineTo(nvg, x, y + h * 0.45); nvgLineTo(nvg, x + w * 0.8, y + h)
    nvgClosePath(nvg)
    nvgFillColor(nvg, col(K.sand)); nvgFill(nvg)
end

-- 设置：齿轮
DRAW.gear = function(nvg, x, y, s)
    local r = s * 0.34
    nvgBeginPath(nvg)
    for i = 0, 7 do
        local a = i * pi / 4
        local ca, sa = cos(a), sin(a)
        local px, py = x + ca * r * 1.05, y + sa * r * 1.05
        nvgCircle(nvg, px, py, r * 0.28)
    end
    nvgFillColor(nvg, col(C.woodLight)); nvgFill(nvg)
    circle(nvg, x, y, r, col(C.woodLight))
    circle(nvg, x, y, r * 0.42, col(C.paper))
end

-- 药材：两片叶 + 茎
DRAW.herb = function(nvg, x, y, s)
    local r = s * 0.42
    nvgBeginPath(nvg); nvgMoveTo(nvg, x, y + r); nvgQuadTo(nvg, x - r * 0.1, y, x + r * 0.1, y - r * 0.9)
    stroke(nvg, col(K.leafLo), 2)
    nvgBeginPath(nvg); nvgMoveTo(nvg, x, y + r * 0.2)
    nvgQuadTo(nvg, x - r * 1.0, y - r * 0.1, x - r * 0.7, y - r * 0.8); nvgQuadTo(nvg, x - r * 0.1, y - r * 0.5, x, y + r * 0.2)
    nvgFillColor(nvg, col(K.leaf)); nvgFill(nvg)
    nvgBeginPath(nvg); nvgMoveTo(nvg, x + r * 0.05, y - r * 0.1)
    nvgQuadTo(nvg, x + r * 1.0, y - r * 0.3, x + r * 0.8, y - r * 0.95); nvgQuadTo(nvg, x + r * 0.15, y - r * 0.8, x + r * 0.05, y - r * 0.1)
    nvgFillColor(nvg, col(K.leafLo)); nvgFill(nvg)
    circle(nvg, x + r * 0.1, y - r * 0.92, r * 0.16, col(C.cinnabarHi))
end

-- 丹柜：葫芦
DRAW.gourd = function(nvg, x, y, s)
    local r = s * 0.22
    circle(nvg, x, y + r * 0.9, r * 1.25, col(K.gourd))
    circle(nvg, x, y - r * 0.7, r * 0.8, col(K.gourd))
    circle(nvg, x - r * 0.45, y + r * 0.5, r * 0.4, col(C.white, 0.35))
    rrect(nvg, x - r * 0.2, y - r * 1.9, r * 0.4, r * 0.6, 2, col(K.rod))
    nvgBeginPath(nvg); nvgMoveTo(nvg, x - r * 0.75, y - r * 0.05); nvgLineTo(nvg, x + r * 0.75, y - r * 0.05)
    stroke(nvg, col(K.cord), 2.5)
    nvgBeginPath(nvg); nvgMoveTo(nvg, x + r * 0.5, y - r * 0.05); nvgLineTo(nvg, x + r * 0.9, y + r * 0.7)
    stroke(nvg, col(K.cord), 2)
end

-- 丹鼎：青铜方鼎（双耳四足）
DRAW.ding = function(nvg, x, y, s)
    local w, h = s * 0.62, s * 0.36
    local top = y - h * 0.4
    rrect(nvg, x - w * 0.42, top - h * 0.55, w * 0.16, h * 0.55, 2, col(K.bronzeLo))
    rrect(nvg, x + w * 0.26, top - h * 0.55, w * 0.16, h * 0.55, 2, col(K.bronzeLo))
    rrect(nvg, x - w * 0.5, top, w, h, 3, col(K.bronze))
    rrect(nvg, x - w * 0.56, top - 2, w * 1.12, 5, 2, col(K.bronzeHi))
    nvgBeginPath(nvg); nvgMoveTo(nvg, x - w * 0.36, top + h * 0.45); nvgLineTo(nvg, x + w * 0.36, top + h * 0.45)
    stroke(nvg, col(K.bronzeLo), 1.5)
    rrect(nvg, x - w * 0.42, top + h, w * 0.12, h * 0.5, 1, col(K.bronzeLo))
    rrect(nvg, x + w * 0.30, top + h, w * 0.12, h * 0.5, 1, col(K.bronzeLo))
end

-- 委托：卷轴
DRAW.scroll = function(nvg, x, y, s)
    local w, h = s * 0.56, s * 0.5
    rrect(nvg, x - w * 0.5, y - h * 0.5, w, h, 2, col(K.paper))
    rrect(nvg, x - w * 0.6, y - h * 0.62, w * 1.2, h * 0.16, 3, col(K.rod))
    rrect(nvg, x - w * 0.6, y + h * 0.46, w * 1.2, h * 0.16, 3, col(K.rod))
    for i = 0, 2 do
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, x - w * 0.3, y - h * 0.22 + i * h * 0.22); nvgLineTo(nvg, x + w * 0.3, y - h * 0.22 + i * h * 0.22)
        stroke(nvg, col(C.inkSoft), 1.5)
    end
end

-- 福缘：红福袋
DRAW.pouch = function(nvg, x, y, s)
    local r = s * 0.34
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, x - r * 0.45, y - r * 0.55)
    nvgBezierTo(nvg, x - r * 1.3, y - r * 0.1, x - r * 1.1, y + r * 1.05, x, y + r * 1.05)
    nvgBezierTo(nvg, x + r * 1.1, y + r * 1.05, x + r * 1.3, y - r * 0.1, x + r * 0.45, y - r * 0.55)
    nvgClosePath(nvg)
    nvgFillColor(nvg, col(K.pouch)); nvgFill(nvg)
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, x - r * 0.45, y - r * 0.55); nvgLineTo(nvg, x - r * 0.7, y - r * 1.0)
    nvgLineTo(nvg, x + r * 0.7, y - r * 1.0); nvgLineTo(nvg, x + r * 0.45, y - r * 0.55); nvgClosePath(nvg)
    nvgFillColor(nvg, col(K.pouchLo)); nvgFill(nvg)
    rrect(nvg, x - r * 0.55, y - r * 0.66, r * 1.1, r * 0.2, 2, col(C.gold))
    circle(nvg, x, y + r * 0.3, r * 0.36, col(C.gold))
    circle(nvg, x, y + r * 0.3, r * 0.2, col(K.pouch))
end

-- 丹录：线装书
DRAW.book = function(nvg, x, y, s)
    local w, h = s * 0.56, s * 0.66
    rrect(nvg, x - w * 0.5, y - h * 0.5, w, h, 2, col(C.bronze))
    rrect(nvg, x - w * 0.12, y - h * 0.38, w * 0.42, h * 0.62, 1, col(K.paper))
    for i = 0, 3 do
        circle(nvg, x - w * 0.38, y - h * 0.36 + i * h * 0.24, 1.6, col(K.paper))
    end
end

-- 导航：丹房（屋顶 + 门）
DRAW.house = function(nvg, x, y, s)
    local w = s * 0.4
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, x - w * 1.25, y - w * 0.15); nvgQuadTo(nvg, x - w * 0.6, y - w * 0.4, x, y - w * 1.0)
    nvgQuadTo(nvg, x + w * 0.6, y - w * 0.4, x + w * 1.25, y - w * 0.15); nvgClosePath(nvg)
    nvgFillColor(nvg, col(K.roof)); nvgFill(nvg)
    rrect(nvg, x - w * 0.8, y - w * 0.2, w * 1.6, w * 1.15, 1, col(K.wall))
    rrect(nvg, x - w * 0.25, y + w * 0.25, w * 0.5, w * 0.7, 1, col(K.roof))
end

-- 导航：药圃（嫩芽）
DRAW.sprout = function(nvg, x, y, s)
    local r = s * 0.4
    ellipse(nvg, x, y + r * 0.75, r * 0.95, r * 0.28, col(C.woodLight))
    nvgBeginPath(nvg); nvgMoveTo(nvg, x, y + r * 0.7); nvgLineTo(nvg, x, y - r * 0.1)
    stroke(nvg, col(K.leafLo), 2.2)
    nvgBeginPath(nvg); nvgMoveTo(nvg, x, y)
    nvgQuadTo(nvg, x - r * 1.0, y - r * 0.1, x - r * 0.85, y - r * 0.8); nvgQuadTo(nvg, x - r * 0.15, y - r * 0.6, x, y)
    nvgFillColor(nvg, col(K.leaf)); nvgFill(nvg)
    nvgBeginPath(nvg); nvgMoveTo(nvg, x, y - r * 0.1)
    nvgQuadTo(nvg, x + r * 1.0, y - r * 0.25, x + r * 0.8, y - r * 0.95); nvgQuadTo(nvg, x + r * 0.15, y - r * 0.75, x, y - r * 0.1)
    nvgFillColor(nvg, col(K.leaf)); nvgFill(nvg)
end

-- 导航：坊市（方孔铜钱）
DRAW.coin = function(nvg, x, y, s)
    local r = s * 0.38
    circle(nvg, x, y, r, col(K.coin))
    nvgBeginPath(nvg); nvgCircle(nvg, x, y, r * 0.86); stroke(nvg, col(K.coinLo), 1.2)
    rrect(nvg, x - r * 0.3, y - r * 0.3, r * 0.6, r * 0.6, 1, col(C.navBg))
end

-- 导航：历练（远山）
DRAW.mountain = function(nvg, x, y, s)
    local r = s * 0.44
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, x - r, y + r * 0.6); nvgLineTo(nvg, x - r * 0.3, y - r * 0.6); nvgLineTo(nvg, x + r * 0.1, y + r * 0.6)
    nvgClosePath(nvg); nvgFillColor(nvg, col(K.mountLo)); nvgFill(nvg)
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, x - r * 0.3, y + r * 0.6); nvgLineTo(nvg, x + r * 0.35, y - r * 0.85); nvgLineTo(nvg, x + r, y + r * 0.6)
    nvgClosePath(nvg); nvgFillColor(nvg, col(K.mount)); nvgFill(nvg)
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, x + r * 0.35, y - r * 0.85); nvgLineTo(nvg, x + r * 0.15, y - r * 0.4); nvgLineTo(nvg, x + r * 0.55, y - r * 0.4)
    nvgClosePath(nvg); nvgFillColor(nvg, col(C.white, 0.85)); nvgFill(nvg)
    circle(nvg, x - r * 0.62, y - r * 0.62, r * 0.18, col(C.cinnabarHi))
end

-- 导航：修行（莲花）
DRAW.lotus = function(nvg, x, y, s)
    local r = s * 0.42
    for i = -2, 2 do
        local a = i * 0.42
        nvgSave(nvg)
        nvgTranslate(nvg, x, y + r * 0.45)
        nvgRotate(nvg, a)
        nvgBeginPath(nvg); nvgEllipse(nvg, 0, -r * 0.55, r * 0.26, r * 0.58)
        nvgFillColor(nvg, col(i == 0 and K.lotus or K.lotusLo)); nvgFill(nvg)
        nvgRestore(nvg)
    end
    ellipse(nvg, x, y + r * 0.62, r * 0.95, r * 0.16, col(K.leaf))
end

-- 关闭：叉
DRAW.close = function(nvg, x, y, s)
    local r = s * 0.22
    circle(nvg, x, y, s * 0.4, col(C.paperDeep))
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, x - r, y - r); nvgLineTo(nvg, x + r, y + r)
    nvgMoveTo(nvg, x + r, y - r); nvgLineTo(nvg, x - r, y + r)
    stroke(nvg, col(C.inkSoft), 2.4)
end

-- 锁
DRAW.lock = function(nvg, x, y, s)
    local r = s * 0.3
    nvgBeginPath(nvg); nvgArc(nvg, x, y - r * 0.15, r * 0.55, pi, 0, NVG_CW)
    stroke(nvg, col(K.lock), r * 0.22)
    rrect(nvg, x - r * 0.8, y - r * 0.15, r * 1.6, r * 1.2, r * 0.2, col(K.lock))
end

-- 阿橘：猫头
DRAW.cat = function(nvg, x, y, s)
    local r = s * 0.34
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, x - r * 0.95, y - r * 0.2); nvgLineTo(nvg, x - r * 0.75, y - r * 1.15); nvgLineTo(nvg, x - r * 0.2, y - r * 0.75)
    nvgMoveTo(nvg, x + r * 0.95, y - r * 0.2); nvgLineTo(nvg, x + r * 0.75, y - r * 1.15); nvgLineTo(nvg, x + r * 0.2, y - r * 0.75)
    nvgFillColor(nvg, col(K.catLo)); nvgFill(nvg)
    ellipse(nvg, x, y, r, r * 0.85, col(K.cat))
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, x - r * 0.5, y - r * 0.1); nvgQuadTo(nvg, x - r * 0.35, y - r * 0.25, x - r * 0.2, y - r * 0.1)
    nvgMoveTo(nvg, x + r * 0.2, y - r * 0.1); nvgQuadTo(nvg, x + r * 0.35, y - r * 0.25, x + r * 0.5, y - r * 0.1)
    stroke(nvg, col(K.ink), 1.5)
    circle(nvg, x, y + r * 0.22, r * 0.08, col(C.cinnabarHi))
end

-- 火（炉况）
DRAW.fire = function(nvg, x, y, s, t)
    local r = s * 0.4
    local k = 1 + 0.08 * sin((t or 0) * 9)
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, x, y - r * 1.05 * k)
    nvgBezierTo(nvg, x + r * 0.9, y - r * 0.2, x + r * 0.8, y + r * 0.9, x, y + r * 0.9)
    nvgBezierTo(nvg, x - r * 0.8, y + r * 0.9, x - r * 0.9, y - r * 0.2, x, y - r * 1.05 * k)
    nvgFillColor(nvg, col(K.fire)); nvgFill(nvg)
    ellipse(nvg, x, y + r * 0.4, r * 0.38, r * 0.45, col(K.fireHi))
end

-- 新增系统图标程序化兜底
DRAW.cult = function(nvg, x, y, s)
    circle(nvg, x, y, s * 0.36, col(C.gold))
    circle(nvg, x, y, s * 0.2, col(C.paper))
end
DRAW.fame = function(nvg, x, y, s)
    rrect(nvg, x - s * 0.32, y - s * 0.38, s * 0.64, s * 0.76, s * 0.1, col(C.cinnabar))
end
DRAW.recipe = function(nvg, x, y, s) DRAW.scroll(nvg, x, y, s) end
DRAW.fragment = function(nvg, x, y, s)
    rrect(nvg, x - s * 0.32, y - s * 0.36, s * 0.64, s * 0.72, s * 0.06, col(K.paper))
end
DRAW.seed = function(nvg, x, y, s) DRAW.sprout(nvg, x, y, s) end
DRAW.spring = function(nvg, x, y, s)
    circle(nvg, x, y, s * 0.36, col(K.stone))
end
DRAW.talent = function(nvg, x, y, s)
    circle(nvg, x, y, s * 0.34, col(K.bronze))
end
DRAW.achieve = function(nvg, x, y, s)
    rrect(nvg, x - s * 0.34, y - s * 0.34, s * 0.68, s * 0.68, s * 0.12, col(C.cinnabar))
end
DRAW.tribulation = function(nvg, x, y, s)
    circle(nvg, x, y, s * 0.36, col(C.gold))
end
DRAW.dandu = function(nvg, x, y, s)
    circle(nvg, x, y, s * 0.34, col(K.lotusLo))
end

Icons.DRAW = DRAW

local ICON_TEXTURE_MAP = {
    avatar = "image/portrait/hero_calm.png",
}

function Icons.Draw(nvg, kind, cx, cy, size, t)
    if not kind then return end
    local texPath = ICON_TEXTURE_MAP[kind] or ("image/ui/icon_" .. kind .. ".png")
    if Atlas.DrawContain(nvg, texPath, cx - size * 0.5, cy - size * 0.5, size, size, 1.0) then
        return
    end
    local f = DRAW[kind]
    if f then f(nvg, cx, cy, size, t) end
end

function Icons.Herb(nvg, herbId, x, y, w, h, alpha)
    if herbId and Atlas.DrawContain(nvg, Atlas.HerbImg(herbId), x, y, w, h, alpha or 1.0) then
        return true
    end
    circle(nvg, x + w * 0.5, y + h * 0.5, min(w, h) * 0.35, col(K.leaf, alpha or 1.0))
    return false
end

function Icons.Portrait(nvg, id, x, y, w, h, alpha)
    if id and Atlas.DrawContain(nvg, Atlas.PortraitImg(id), x, y, w, h, alpha or 1.0) then
        return true
    end
    DRAW.avatar(nvg, x + w * 0.5, y + h * 0.5, min(w, h))
    return false
end

-- ---------------------------------------------------------------------------
-- 图标控件：Icon { kind = "stone", size = 20 }（不吃点击，由外层按钮处理）
-- ---------------------------------------------------------------------------
local IconWidget = UI.Widget:Extend("DanIcon")

function IconWidget:Init(props)
    props = props or {}
    local s = props.size or 24
    props.width = props.width or s
    props.height = props.height or s
    props.flexShrink = 0
    props.pointerEvents = "none"
    UI.Widget.Init(self, props)
    self.t = 0
end

function IconWidget:Render(nvg)
    local l = self:GetAbsoluteLayout()
    local s = min(l.w, l.h)
    Icons.Draw(nvg, self.props.kind, l.x + l.w * 0.5, l.y + l.h * 0.5, s, Icons.time)
end

Icons.time = 0
Icons.Widget = IconWidget

return Icons
