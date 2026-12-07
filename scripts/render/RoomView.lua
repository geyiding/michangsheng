-- ============================================================================
-- RoomView：主界面丹房场景（全屏 NanoVG 等距绘制，位于 HUD 之下）
--   画风对齐参考图：暖米宣纸底 + 赭红木梁柱 + 米白灰墙 + 青铜方鼎（顶面九宫玉格）+ 红砖炉台
--                   + 窗外山水 + 挂轴「丹鼎」+ 百子药柜 + 书案 + 蒲团 + 橘猫阿橘 + 四角祥云
--   绘制顺序：底色/远山 → 地面/地毯/光斑 → 墙面与墙饰 → 家具（由后到前）→ 光柱 → 粒子 → 牌子 → 前景祥云
--   交互：点物件或物件牌子 → props.onHotspot(id)；炉况（待机/炼制/丹成）驱动火势、蒸汽、金光
--   约定：Init 里建好粒子池与热点表；Tick/Render 不新建表、不拼字符串
-- ============================================================================

local UI = require("urhox-libs/UI")
local Theme = require("ui/Theme")
local Icons = require("ui/Icons")
local Atlas = require("ui/Atlas")
local Iso = require("render/Iso")
local Herbs = require("data/Herbs")
local Defs = require("data/Defs")
local DecorData = require("data/DecorData")
local D = require("game/GameState")

local P, Box, Quad = Iso.P, Iso.Box, Iso.Quad
local col = Theme.nvg
local C = Theme.C
local sin, cos, floor, min, max, abs, random, pi = math.sin, math.cos, math.floor, math.min, math.max, math.abs, math.random, math.pi

local N = 8            -- 房间 8×8 砖
local WH = 4.4         -- 墙高（z 单位）
local MAX_PARTS = 140

-- ---------------------------------------------------------------------------
-- 场景配色（只读常量）
-- ---------------------------------------------------------------------------
local K = {
    paperTop = { 247, 242, 230, 255 }, paperBot = { 236, 226, 205, 255 },
    farHill = { 200, 208, 194, 255 }, nearHill = { 178, 192, 176, 255 },
    floor = { 234, 224, 204, 255 }, floorLine = { 214, 201, 177, 255 }, floorEdge = { 196, 180, 152, 255 },
    plaster = { 243, 236, 222, 255 }, plasterR = { 234, 225, 207, 255 },
    wood = { 124, 56, 36, 255 }, woodDark = { 92, 40, 26, 255 }, woodLight = { 154, 82, 52, 255 },
    woodTop = { 108, 48, 30, 255 }, woodPale = { 176, 112, 72, 255 },
    brick = { 184, 84, 60, 255 }, brickR = { 152, 66, 46, 255 }, brickLine = { 122, 50, 36, 255 },
    stone = { 204, 194, 176, 255 }, stoneL = { 180, 168, 150, 255 }, stoneR = { 156, 146, 130, 255 },
    bronze = { 64, 124, 106, 255 }, bronzeR = { 46, 96, 82, 255 }, bronzeTop = { 112, 164, 148, 255 },
    bronzeLine = { 34, 74, 62, 255 }, bronzeHi = { 140, 190, 170, 255 }, patina = { 128, 182, 160, 255 },
    jade = { 210, 230, 214, 255 }, jadeEdge = { 150, 184, 164, 255 }, jadeLock = { 132, 150, 138, 255 },
    gold = { 226, 184, 102, 255 }, goldHi = { 255, 226, 150, 255 },
    rug = { 152, 54, 42, 255 }, rugIn = { 170, 66, 50, 255 }, rugBorder = { 214, 172, 98, 255 },
    fireDark = { 58, 26, 18, 255 }, fire = { 244, 150, 56, 255 }, fireHi = { 255, 214, 122, 255 }, fireCore = { 255, 246, 214, 255 },
    sky = { 216, 232, 230, 255 }, skyLo = { 240, 238, 224, 255 }, hill1 = { 150, 178, 160, 255 }, hill2 = { 112, 148, 130, 255 },
    pine = { 70, 104, 80, 255 },
    scroll = { 246, 240, 226, 255 }, scrollInk = { 52, 40, 32, 255 }, seal = { 186, 52, 40, 255 },
    labelPaper = { 236, 214, 168, 255 }, brass = { 206, 166, 88, 255 },
    straw = { 202, 166, 104, 255 }, strawLo = { 164, 126, 70, 255 }, strawLine = { 140, 104, 56, 255 },
    porcelain = { 236, 240, 240, 255 }, porcelainTop = { 216, 222, 222, 255 }, blue = { 74, 104, 160, 255 },
    leaf = { 86, 140, 80, 255 }, leafLo = { 58, 104, 60, 255 },
    cat = { 236, 150, 66, 255 }, catLo = { 196, 108, 40, 255 }, catBelly = { 250, 226, 196, 255 }, catLine = { 150, 80, 30, 255 },
    lantern = { 200, 56, 42, 255 }, lanternHi = { 236, 104, 70, 255 },
    cloud = { 244, 238, 226, 255 }, cloudLine = { 204, 192, 172, 255 },
    steam = { 255, 255, 255, 255 }, smoke = { 150, 140, 130, 255 },
    light = { 255, 236, 186, 255 }, ink = { 58, 40, 30, 255 },
    tagBg = { 250, 244, 232, 245 }, tagLine = { 170, 52, 40, 255 }, tagGold = { 226, 170, 60, 255 },
    shadow = { 60, 40, 20, 46 },
}

-- 各炉品开放的九宫格（预先建好查表）
local OPEN = {}
for lv, f in ipairs(Defs.FURNACE) do
    OPEN[lv] = {}
    for _, c in ipairs(f.cells) do OPEN[lv][c] = true end
end

-- 热点：tag 为牌子文字（2 字，预先拆成单字，绘制时不切字符串）
local HOTSPOTS = {
    { id = "door",    tag = "出门", tagAt = { 5.95, 0.05, 3.85 }, body = { 6.5, 0.1, 1.6 }, r = 1.0 },
    { id = "cabinet", tag = "药柜", tagAt = { 2.1, 0.45, 3.75 }, body = { 2.1, 0.5, 1.6 }, r = 1.2 },
    { id = "shelf",   tag = "丹柜", tagAt = { 0.42, 2.1, 2.45 }, body = { 0.42, 2.1, 0.8 }, r = 0.9 },
    { id = "desk",    tag = "丹录", tagAt = { 0.95, 6.3, 2.0 }, body = { 0.95, 6.3, 0.8 }, r = 1.1 },
    { id = "ding",    tag = "丹鼎", tagAt = { 3.2, 5.2, 3.2 }, body = { 4.3, 4.3, 1.9 }, r = 1.3 },
    { id = "cushion", tag = "修行", tagAt = { 6.6, 5.3, 1.25 }, body = { 6.6, 5.3, 0.2 }, r = 0.7 },
    { id = "cat",     tag = nil,    tagAt = nil, body = { 6.15, 6.75, 0.25 }, r = 0.6 },
}
for _, h in ipairs(HOTSPOTS) do
    if h.tag then
        h.c1 = h.tag:sub(1, 3)          -- UTF-8 汉字 3 字节
        h.c2 = h.tag:sub(4, 6)
    end
    h.tx, h.ty, h.tw, h.th = 0, 0, 0, 0     -- 牌子屏幕矩形（Render 里更新）
    h.bx, h.by, h.br = 0, 0, 0              -- 物件命中圆
end
local READY_C1, READY_C2 = "丹", "成"
local SCROLL_C1, SCROLL_C2 = "丹", "鼎"
local ZZ = "z"

-- 粒子种类
local K_STEAM, K_EMBER, K_MOTE, K_SPARK, K_ZZ, K_SMOKE = 1, 2, 3, 4, 5, 6

local RoomView = UI.Widget:Extend("RoomView")
RoomView.HOTSPOTS = HOTSPOTS        -- 测试用：读牌子/物件命中区
RoomView.K = K                      -- 测试用：静态键名核对

function RoomView:Init(props)
    props = props or {}
    local selfRef = self
    props.onClick = function(a, b)
        local ev = (type(a) == "table" and a.x ~= nil) and a or b
        if ev and ev.x ~= nil then selfRef:HandleTap(ev.x, ev.y) end
    end
    UI.Widget.Init(self, props)
    self.t = 0
    self.parts = {}
    for i = 1, MAX_PARTS do
        self.parts[i] = { alive = false, kind = 0, x = 0, y = 0, z = 0, vx = 0, vy = 0, vz = 0, life = 0, max = 1, s = 1 }
    end
    self.cursor = 1
    self.emit = { steam = 0, ember = 0, mote = 0, spark = 0, zz = 0, smoke = 0 }
    self.ripple = { t = 1, x = 0, y = 0 }
    self.catPet = 0          -- 摸猫后的爱心计时
    self.stage = nil         -- 由 Hud 指定：场景要放进的舞台区域控件
    self.tile = 48
    self.lastState = "idle"
    -- 炼制时鼎面九宫要显示的药材五行色（按 DemoState 当前丹方的标准摆法）
    self.cellCol = {}
    print("[RoomView] 粒子池 " .. MAX_PARTS .. "，热点 " .. #HOTSPOTS)
end

-- ---------------------------------------------------------------------------
-- 粒子
-- ---------------------------------------------------------------------------
function RoomView:Emit(kind, x, y, z, vx, vy, vz, life, s)
    local p = self.parts[self.cursor]
    self.cursor = self.cursor % MAX_PARTS + 1
    p.alive, p.kind = true, kind
    p.x, p.y, p.z, p.vx, p.vy, p.vz = x, y, z, vx, vy, vz
    p.life, p.max, p.s = life, life, s or 1
end

local function rnd(a, b) return a + (b - a) * random() end

function RoomView:Tick(dt)
    self.t = self.t + dt
    Icons.time = self.t
    local st = D.FurnaceState()
    if st ~= self.lastState then
        self.lastState = st
        self:RefreshCells()
        print("[RoomView] 炉况 → " .. st)
    end
    local e = self.emit
    -- 发射频率（每秒个数）随炉况变化
    local steamRate = (st == "brewing") and 7 or ((st == "ready") and 3 or 0.8)
    local emberRate = (st == "brewing") and 7 or 1.2
    local sparkRate = (st == "ready") and 9 or 0
    e.steam = e.steam + dt * steamRate
    while e.steam >= 1 do
        e.steam = e.steam - 1
        self:Emit(K_STEAM, rnd(3.9, 4.7), rnd(3.9, 4.7), 2.8, rnd(-0.08, 0.08), rnd(-0.08, 0.08), rnd(0.5, 0.8),
            rnd(1.8, 2.6), (st == "brewing") and 1.4 or 1)
    end
    e.ember = e.ember + dt * emberRate
    while e.ember >= 1 do
        e.ember = e.ember - 1
        if random() < 0.5 then
            self:Emit(K_EMBER, rnd(3.9, 4.7), 5.62, 0.35, rnd(-0.1, 0.1), rnd(0.15, 0.35), rnd(0.3, 0.7), rnd(0.6, 1.0))
        else
            self:Emit(K_EMBER, 5.62, rnd(3.9, 4.7), 0.35, rnd(0.15, 0.35), rnd(-0.1, 0.1), rnd(0.3, 0.7), rnd(0.6, 1.0))
        end
    end
    e.spark = e.spark + dt * sparkRate
    while e.spark >= 1 do
        e.spark = e.spark - 1
        local a = rnd(0, pi * 2)
        self:Emit(K_SPARK, 4.3 + cos(a) * 0.5, 4.3 + sin(a) * 0.5, rnd(3.0, 3.8), cos(a) * 0.3, sin(a) * 0.3, rnd(0.1, 0.4), rnd(0.6, 1.1))
    end
    -- 光柱里的浮尘
    e.mote = e.mote + dt * 2
    while e.mote >= 1 do
        e.mote = e.mote - 1
        self:Emit(K_MOTE, rnd(0.3, 3.2), rnd(1.4, 4.2), rnd(0.4, 3.0), rnd(0.03, 0.1), rnd(-0.04, 0.04), rnd(-0.04, 0.04), rnd(2.5, 4))
    end
    -- 书案香炉的细烟
    e.smoke = e.smoke + dt * 2.2
    while e.smoke >= 1 do
        e.smoke = e.smoke - 1
        self:Emit(K_SMOKE, 1.25, 7.0, 1.28, rnd(-0.03, 0.03), rnd(-0.03, 0.03), rnd(0.35, 0.5), rnd(2.0, 2.8))
    end
    -- 阿橘打呼
    e.zz = e.zz + dt * 0.6
    if e.zz >= 1 then
        e.zz = 0
        self:Emit(K_ZZ, 5.9, 6.9, 0.65, 0.05, -0.12, 0.35, 2.2)
    end
    -- 更新粒子
    for i = 1, MAX_PARTS do
        local p = self.parts[i]
        if p.alive then
            p.life = p.life - dt
            if p.life <= 0 then
                p.alive = false
            else
                p.x = p.x + p.vx * dt
                p.y = p.y + p.vy * dt
                p.z = p.z + p.vz * dt
                if p.kind == K_STEAM then
                    p.vx = p.vx + rnd(-0.3, 0.3) * dt
                    p.vy = p.vy + rnd(-0.3, 0.3) * dt
                end
            end
        end
    end
    if self.ripple.t < 1 then self.ripple.t = self.ripple.t + dt * 2.6 end
    if self.catPet > 0 then self.catPet = self.catPet - dt end
end

--- 鼎面九宫的颜色：炼制中显示当前丹方摆法的五行色
function RoomView:RefreshCells()
    local cc = self.cellCol
    for i = 1, 9 do cc[i] = false end
    local grid = D.compose and D.compose.grid
    if grid then
        for i = 1, 9 do
            local h = grid[i] and Herbs.byId[grid[i]]
            if h then cc[i] = Defs.WX[h.wx].color end
        end
    end
end

-- ---------------------------------------------------------------------------
-- 交互
-- ---------------------------------------------------------------------------
function RoomView:HandleTap(x, y)
    self.ripple.t, self.ripple.x, self.ripple.y = 0, x, y
    -- 先看牌子（小而明确），再看物件（从前往后）
    for i = #HOTSPOTS, 1, -1 do
        local h = HOTSPOTS[i]
        if h.tag and x >= h.tx and x <= h.tx + h.tw and y >= h.ty and y <= h.ty + h.th then
            return self:Fire(h.id)
        end
    end
    for i = #HOTSPOTS, 1, -1 do
        local h = HOTSPOTS[i]
        local dx, dy = x - h.bx, y - h.by
        if dx * dx + dy * dy <= h.br * h.br then
            return self:Fire(h.id)
        end
    end
end

function RoomView:Fire(id)
    print("[RoomView] 点击热点 " .. id)
    if id == "cat" then
        self.catPet = 1.6
        for _ = 1, 5 do
            self:Emit(K_SPARK, rnd(5.9, 6.4), rnd(6.5, 7.0), rnd(0.6, 0.9), 0, 0, rnd(0.3, 0.5), rnd(0.8, 1.2), 2)
        end
    end
    local cb = self.props.onHotspot
    if cb then cb(id) end
end

-- ---------------------------------------------------------------------------
-- 绘制工具
-- ---------------------------------------------------------------------------
local function fillRect(nvg, x, y, w, h, c)
    nvgBeginPath(nvg); nvgRect(nvg, x, y, w, h); nvgFillColor(nvg, c); nvgFill(nvg)
end
local function line(nvg, x1, y1, x2, y2, c, w)
    nvgBeginPath(nvg); nvgMoveTo(nvg, x1, y1); nvgLineTo(nvg, x2, y2)
    nvgStrokeColor(nvg, c); nvgStrokeWidth(nvg, w); nvgStroke(nvg)
end
local function ellipse(nvg, x, y, rx, ry, c)
    nvgBeginPath(nvg); nvgEllipse(nvg, x, y, rx, ry); nvgFillColor(nvg, c); nvgFill(nvg)
end
local function circle(nvg, x, y, r, c)
    nvgBeginPath(nvg); nvgCircle(nvg, x, y, r); nvgFillColor(nvg, c); nvgFill(nvg)
end

--- 竖直圆柱（等距下顶/底是轴对齐椭圆）
local function cylinder(nvg, gx, gy, z0, z1, r, side, top, tw)
    local rx, ry = r * tw * 0.7071, r * tw * 0.3536
    local bx, by = P(gx, gy, z0)
    local tx, ty = P(gx, gy, z1)
    ellipse(nvg, bx, by, rx, ry, side)
    fillRect(nvg, bx - rx, ty, rx * 2, by - ty, side)
    ellipse(nvg, tx, ty, rx, ry, top)
    return tx, ty, rx, ry
end

--- 一朵祥云：几团圆 + 描边 + 卷纹
local function cloudPuffs(nvg, x, y, s, f, grow)
    nvgBeginPath(nvg)
    nvgCircle(nvg, x, y, s * 0.55 + grow)
    nvgCircle(nvg, x + f * s * 0.62, y + s * 0.12, s * 0.42 + grow)
    nvgCircle(nvg, x - f * s * 0.6, y + s * 0.18, s * 0.38 + grow)
    nvgCircle(nvg, x + f * s * 1.1, y + s * 0.3, s * 0.28 + grow)
    nvgEllipse(nvg, x + f * s * 0.1, y + s * 0.36, s * 1.25 + grow, s * 0.2 + grow)
end
local function cloud(nvg, x, y, s, flip)
    local f = flip and -1 or 1
    -- 先画放大一圈的描边色，再画云身：得到干净的外轮廓（内部不出现交叉线）
    cloudPuffs(nvg, x, y, s, f, 1.6)
    nvgFillColor(nvg, col(K.cloudLine)); nvgFill(nvg)
    cloudPuffs(nvg, x, y, s, f, 0)
    nvgFillColor(nvg, col(K.cloud)); nvgFill(nvg)
    nvgBeginPath(nvg)
    nvgArc(nvg, x - f * s * 0.08, y + s * 0.02, s * 0.26, 0, pi * 1.5, NVG_CW)
    nvgArc(nvg, x - f * s * 0.08, y - s * 0.02, s * 0.12, pi * 1.5, pi * 3, NVG_CW)
    nvgStrokeColor(nvg, col(K.cloudLine)); nvgStrokeWidth(nvg, 1.4); nvgStroke(nvg)
end

-- 手绘底图 bg_room_empty.png 对应的归一化热点坐标（0~1 屏幕坐标，主体位于 14%~68% 高度带）
local TEX_HOTSPOTS = {
    door    = { bx = 0.89, by = 0.44, tx = 0.88, ty = 0.41, r = 0.09 },
    cabinet = { bx = 0.55, by = 0.36, tx = 0.53, ty = 0.23, r = 0.11 },
    shelf   = { bx = 0.72, by = 0.38, tx = 0.72, ty = 0.27, r = 0.08 },
    desk    = { bx = 0.25, by = 0.45, tx = 0.24, ty = 0.32, r = 0.10 },
    ding    = { bx = 0.67, by = 0.51, tx = 0.77, ty = 0.50, r = 0.13 },
    cushion = { bx = 0.28, by = 0.66, tx = 0.27, ty = 0.62, r = 0.08 },
    cat     = { bx = 0.82, by = 0.67, r = 0.07 },
}

local DECOR_SLOT_TEX = {
    slot_wall  = { x = 0.37, y = 0.26, w = 0.12 },
    slot_table = { x = 0.43, y = 0.59, w = 0.11 },
    slot_floor = { x = 0.13, y = 0.55, w = 0.14 },
    slot_desk  = { x = 0.22, y = 0.45, w = 0.10 },
    slot_door  = { x = 0.86, y = 0.56, w = 0.12 },
}

function RoomView:RenderTexturedRoom(nvg, l, t, st)
    -- 按 Cover 比例计算背景实际映射矩形，保证各分辨率(360x667 / 390x844)下物件与热区完全对齐
    local bgId = Atlas.Get(nvg, "image/bg/bg_room_empty.png")
    local iw, ih = _G.nvgImageSize(nvg, bgId)
    local s = max(l.w / iw, l.h / ih)
    local dw, dh = iw * s, ih * s
    local dx, dy = l.x + (l.w - dw) * 0.5, l.y + (l.h - dh) * 0.5
    local paint = _G.nvgImagePattern(nvg, dx, dy, dw, dh, 0, bgId, 1.0)
    nvgBeginPath(nvg); nvgRect(nvg, l.x, l.y, l.w, l.h)
    nvgFillPaint(nvg, paint); nvgFill(nvg)

    -- 炉品>=2 升级后才在原炉台坐标精准覆盖更高阶方鼎（1品直接复用背景图自带绿铜方鼎，零重影）
    local dingLv = (D.state and D.state.furnace) or 1
    if dingLv >= 2 then
        local dW = dw * 0.26
        local dX = dx + dw * 0.67 - dW * 0.5
        local dY = dy + dh * 0.495 - dW * 0.52
        Atlas.DrawContain(nvg, "image/prop/ding_" .. dingLv .. ".png", dX, dY, dW, dW, 1.0)
    end

    -- 炉火呼吸暖光（随炉况变化）
    local hot = (st == "brewing") and 1.0 or ((st == "ready") and 0.85 or 0.5)
    local fx, fy = dx + dw * 0.61, dy + dh * 0.625
    local gr = dw * (0.09 + 0.04 * hot)
    nvgBeginPath(nvg); nvgCircle(nvg, fx, fy, gr)
    nvgFillPaint(nvg, nvgRadialGradient(nvg, fx, fy, gr * 0.1, gr, col(K.fireHi, 0.38 * hot * (0.88 + 0.12 * sin(t * 9))), col(K.fire, 0)))
    nvgFill(nvg)

    -- 丹房五行陈设精灵（按槽位摆入真实物品）
    local placed = D.state and D.state.decorPlaced or {}
    for slotId, decorId in pairs(placed) do
        local dec = DecorData.byId[decorId]
        local sp = DECOR_SLOT_TEX[slotId]
        if dec and sp then
            local sw = dw * sp.w
            Atlas.DrawContain(nvg, dec.image, dx + dw * sp.x - sw * 0.5, dy + dh * sp.y - sw * 0.5, sw, sw, 1.0)
        end
    end

    -- 竖排热区牌子与热点同步
    local w, h = 24, 40
    for i = 1, #HOTSPOTS do
        local hs = HOTSPOTS[i]
        local tp = TEX_HOTSPOTS[hs.id]
        if tp then
            hs.bx, hs.by, hs.br = dx + dw * tp.bx, dy + dh * tp.by, dw * tp.r
            if hs.tag and tp.tx then
                local ax, ay = dx + dw * tp.tx, dy + dh * tp.ty
                local isDing = hs.id == "ding"
                local hotTag = isDing and st == "ready"
                local bob = hotTag and (abs(sin(t * 4)) * -6) or (sin(t * 1.5 + i) * 1.5)
                local x, y = ax - w * 0.5, ay - h + bob
                hs.tx, hs.ty, hs.tw, hs.th = ax - 22, y - 4, 44, h + 8
                line(nvg, ax, y + h, ax, ay + 6, col(K.tagLine, 0.45), 1)
                nvgBeginPath(nvg); nvgRoundedRect(nvg, x, y, w, h, 4)
                nvgFillColor(nvg, col(hotTag and K.goldHi or K.tagBg)); nvgFill(nvg)
                nvgStrokeColor(nvg, col(hotTag and K.tagGold or K.tagLine)); nvgStrokeWidth(nvg, 1.5); nvgStroke(nvg)
                nvgFontFace(nvg, Theme.FONT_BOLD); nvgFontSize(nvg, 14)
                nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
                nvgFillColor(nvg, col(hotTag and K.ink or K.tagLine))
                nvgText(nvg, ax, y + h * 0.3, hotTag and READY_C1 or hs.c1)
                nvgText(nvg, ax, y + h * 0.72, hotTag and READY_C2 or hs.c2)
            end
        end
    end

    -- 摸猫飘爱心粒子（局部屏幕坐标）
    if self.catPet > 0 then
        local cx, cy = dx + dw * TEX_HOTSPOTS.cat.bx, dy + dh * TEX_HOTSPOTS.cat.by - 20
        local prog = 1 - self.catPet / 1.6
        for k = 1, 3 do
            local hx = cx + sin(t * 3 + k * 2) * 12
            local hy = cy - prog * 36 - k * 10
            local s = 5
            nvgBeginPath(nvg)
            nvgMoveTo(nvg, hx, hy + s)
            nvgBezierTo(nvg, hx - s * 2, hy - s * 0.5, hx - s * 0.6, hy - s * 2, hx, hy - s * 0.6)
            nvgBezierTo(nvg, hx + s * 0.6, hy - s * 2, hx + s * 2, hy - s * 0.5, hx, hy + s)
            nvgFillColor(nvg, col(K.lanternHi, max(0, 1 - prog))); nvgFill(nvg)
        end
    end
end

-- ---------------------------------------------------------------------------
-- Render
-- ---------------------------------------------------------------------------
function RoomView:Render(nvg)
    local l = self:GetAbsoluteLayout()
    local t = self.t
    local st = self.lastState

    if Atlas.Get(nvg, "image/bg/bg_room_empty.png") then
        self:RenderTexturedRoom(nvg, l, t, st)
        local rp = self.ripple
        if rp.t < 1 then
            nvgBeginPath(nvg); nvgCircle(nvg, rp.x, rp.y, 8 + rp.t * 26)
            nvgStrokeColor(nvg, col(K.gold, 1 - rp.t)); nvgStrokeWidth(nvg, 2); nvgStroke(nvg)
        end
        return
    end

    local bandY, bandH = l.y + l.h * 0.16, l.h * 0.6
    if self.stage then
        local s = self.stage:GetAbsoluteLayout()
        if s and s.h and s.h > 40 then bandY, bandH = s.y, s.h end
    end
    local tw = min(l.w / 7.0, bandH * 0.98 / ((N + WH) * 0.5))
    tw = max(tw, 24)
    self.tile = tw
    local ox = l.x + l.w * 0.5
    local totalH = (N + WH) * tw * 0.5
    local oy = bandY + (bandH - totalH) * 0.5 + WH * tw * 0.5
    Iso.Setup(ox, oy, tw)

    self:DrawBackdrop(nvg, l, oy, tw, t)
    self:DrawFloor(nvg, tw, t)
    self:DrawWalls(nvg, tw, t)
    self:DrawCabinet(nvg, tw)
    self:DrawShelf(nvg, tw)
    self:DrawPlant(nvg, tw, t)
    self:DrawBasket(nvg, tw)
    self:DrawPlatform(nvg, tw)
    self:DrawFurnace(nvg, tw, t, st)
    self:DrawTeaTable(nvg, tw)
    self:DrawCushion(nvg, tw)
    self:DrawCat(nvg, tw, t)
    self:DrawLightBeam(nvg, tw, t)
    self:DrawParticles(nvg, tw, t)
    self:DrawTags(nvg, tw, t, st)
    self:DrawFrontClouds(nvg, l, oy, tw, t)
    -- 点击涟漪
    local rp = self.ripple
    if rp.t < 1 then
        nvgBeginPath(nvg); nvgCircle(nvg, rp.x, rp.y, 8 + rp.t * 26)
        nvgStrokeColor(nvg, col(K.gold, 1 - rp.t)); nvgStrokeWidth(nvg, 2); nvgStroke(nvg)
    end
end

-- 底色 + 远山 + 后景祥云
function RoomView:DrawBackdrop(nvg, l, oy, tw, t)
    nvgBeginPath(nvg); nvgRect(nvg, l.x, l.y, l.w, l.h)
    nvgFillPaint(nvg, nvgLinearGradient(nvg, l.x, l.y, l.x, l.y + l.h, col(K.paperTop), col(K.paperBot)))
    nvgFill(nvg)
    -- 远山：墙顶之后两层淡墨山
    local baseY = oy - WH * tw * 0.5 + tw * 0.4
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, l.x, baseY)
    nvgQuadTo(nvg, l.x + l.w * 0.12, baseY - tw * 1.3, l.x + l.w * 0.26, baseY - tw * 0.5)
    nvgQuadTo(nvg, l.x + l.w * 0.4, baseY - tw * 1.9, l.x + l.w * 0.58, baseY - tw * 0.6)
    nvgQuadTo(nvg, l.x + l.w * 0.78, baseY - tw * 1.5, l.x + l.w, baseY - tw * 0.4)
    nvgLineTo(nvg, l.x + l.w, baseY + tw); nvgLineTo(nvg, l.x, baseY + tw); nvgClosePath(nvg)
    nvgFillPaint(nvg, nvgLinearGradient(nvg, 0, baseY - tw * 1.9, 0, baseY + tw * 0.5, col(K.farHill, 0.55), col(K.farHill, 0)))
    nvgFill(nvg)
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, l.x, baseY + tw * 0.2)
    nvgQuadTo(nvg, l.x + l.w * 0.2, baseY - tw * 0.8, l.x + l.w * 0.36, baseY)
    nvgQuadTo(nvg, l.x + l.w * 0.66, baseY - tw * 1.1, l.x + l.w, baseY + tw * 0.1)
    nvgLineTo(nvg, l.x + l.w, baseY + tw); nvgLineTo(nvg, l.x, baseY + tw); nvgClosePath(nvg)
    nvgFillPaint(nvg, nvgLinearGradient(nvg, 0, baseY - tw, 0, baseY + tw * 0.6, col(K.nearHill, 0.45), col(K.nearHill, 0)))
    nvgFill(nvg)
    -- 飞鸟两只
    local bx = l.x + l.w * 0.7 + sin(t * 0.3) * 10
    local by = baseY - tw * 1.6
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, bx - 6, by); nvgQuadTo(nvg, bx - 3, by - 3, bx, by); nvgQuadTo(nvg, bx + 3, by - 3, bx + 6, by)
    nvgMoveTo(nvg, bx + 12, by + 6); nvgQuadTo(nvg, bx + 14, by + 4, bx + 16, by + 6); nvgQuadTo(nvg, bx + 18, by + 4, bx + 20, by + 6)
    nvgStrokeColor(nvg, col(K.ink, 0.45)); nvgStrokeWidth(nvg, 1.2); nvgStroke(nvg)
end

function RoomView:DrawFloor(nvg, tw, t)
    -- 地台边沿（厚度）
    Quad(nvg, col(K.floorEdge), 0, N, 0, N, N, 0, N, N, -0.35, 0, N, -0.35)
    Quad(nvg, col(Theme.C.woodDark), N, 0, 0, N, N, 0, N, N, -0.35, N, 0, -0.35)
    Quad(nvg, col(K.floor), 0, 0, 0, N, 0, 0, N, N, 0, 0, N, 0)
    nvgBeginPath(nvg)
    for i = 1, N - 1 do
        local x1, y1 = P(i, 0, 0); local x2, y2 = P(i, N, 0)
        nvgMoveTo(nvg, x1, y1); nvgLineTo(nvg, x2, y2)
        x1, y1 = P(0, i, 0); x2, y2 = P(N, i, 0)
        nvgMoveTo(nvg, x1, y1); nvgLineTo(nvg, x2, y2)
    end
    nvgStrokeColor(nvg, col(K.floorLine)); nvgStrokeWidth(nvg, 1); nvgStroke(nvg)
    -- 地毯（炉台下）
    nvgSave(nvg)
    Iso.PlaneZ(nvg, 0.01)
    fillRect(nvg, 2.35, 2.35, 3.9, 3.9, col(K.rug))
    nvgBeginPath(nvg); nvgRect(nvg, 2.5, 2.5, 3.6, 3.6)
    nvgStrokeColor(nvg, col(K.rugBorder)); nvgStrokeWidth(nvg, 0.06); nvgStroke(nvg)
    nvgBeginPath(nvg); nvgRect(nvg, 2.65, 2.65, 3.3, 3.3)
    nvgStrokeColor(nvg, col(K.rugBorder, 0.6)); nvgStrokeWidth(nvg, 0.03); nvgStroke(nvg)
    -- 四角回纹
    for i = 0, 3 do
        local cx = (i % 2 == 0) and 2.85 or 5.75
        local cy = (i < 2) and 2.85 or 5.75
        nvgBeginPath(nvg); nvgRect(nvg, cx - 0.12, cy - 0.12, 0.24, 0.24)
        nvgMoveTo(nvg, cx - 0.05, cy); nvgLineTo(nvg, cx + 0.05, cy)
        nvgStrokeColor(nvg, col(K.rugBorder)); nvgStrokeWidth(nvg, 0.03); nvgStroke(nvg)
    end
    nvgRestore(nvg)
    -- 窗光落在地上的光斑
    local a = 0.32 + 0.04 * sin(t * 0.7)
    nvgBeginPath(nvg)
    Iso.QuadPath(nvg, 1.6, 1.65, 0, 1.6, 3.85, 0, 3.75, 4.6, 0, 3.75, 2.4, 0)
    nvgFillColor(nvg, col(K.light, a)); nvgFill(nvg)
end

function RoomView:DrawWalls(nvg, tw, t)
    local hw = tw * 0.5
    -- 左墙（gx = 0）
    nvgSave(nvg)
    Iso.PlaneX(nvg, 0, WH)
    fillRect(nvg, 0, 0, N, WH, col(K.plaster))
    fillRect(nvg, 0, 0, N, 0.32, col(K.wood))                -- 顶梁
    fillRect(nvg, 0, 0.32, N, 0.06, col(K.woodDark))
    fillRect(nvg, 0, WH - 0.28, N, 0.28, col(K.wood))         -- 踢脚
    fillRect(nvg, 0, 0, 0.22, WH, col(K.woodLight))           -- 墙柱
    fillRect(nvg, 4.0, 0, 0.22, WH, col(K.wood))
    fillRect(nvg, 7.78, 0, 0.22, WH, col(K.wood))
    -- 窗：u 1.1~3.3，v 1.0~2.9
    fillRect(nvg, 0.98, 0.88, 2.44, 2.14, col(K.woodDark))
    nvgBeginPath(nvg); nvgRect(nvg, 1.1, 1.0, 2.2, 1.9)
    nvgFillPaint(nvg, nvgLinearGradient(nvg, 0, 1.0, 0, 2.9, col(K.sky), col(K.skyLo)))
    nvgFill(nvg)
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, 1.1, 2.3); nvgQuadTo(nvg, 1.6, 1.55, 2.1, 2.1); nvgQuadTo(nvg, 2.6, 1.4, 3.3, 2.0)
    nvgLineTo(nvg, 3.3, 2.9); nvgLineTo(nvg, 1.1, 2.9); nvgClosePath(nvg)
    nvgFillColor(nvg, col(K.hill1)); nvgFill(nvg)
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, 1.1, 2.6); nvgQuadTo(nvg, 1.9, 2.05, 2.5, 2.5); nvgQuadTo(nvg, 2.9, 2.2, 3.3, 2.45)
    nvgLineTo(nvg, 3.3, 2.9); nvgLineTo(nvg, 1.1, 2.9); nvgClosePath(nvg)
    nvgFillColor(nvg, col(K.hill2)); nvgFill(nvg)
    circle(nvg, 2.85, 1.35, 0.13, col(K.fireHi, 0.85))       -- 远日
    -- 窗棂（方格）
    nvgBeginPath(nvg)
    for i = 1, 3 do
        local u = 1.1 + i * 0.55
        nvgMoveTo(nvg, u, 1.0); nvgLineTo(nvg, u, 2.9)
    end
    for j = 1, 2 do
        local v = 1.0 + j * 0.633
        nvgMoveTo(nvg, 1.1, v); nvgLineTo(nvg, 3.3, v)
    end
    nvgStrokeColor(nvg, col(K.wood)); nvgStrokeWidth(nvg, 0.05); nvgStroke(nvg)
    fillRect(nvg, 0.9, 2.98, 2.6, 0.1, col(K.woodLight))       -- 窗台
    -- 挂轴：u 5.0~6.3，v 0.55~3.2
    fillRect(nvg, 5.0, 0.62, 1.3, 2.5, col(K.woodPale))
    fillRect(nvg, 5.08, 0.7, 1.14, 2.34, col(K.scroll))
    fillRect(nvg, 4.92, 0.52, 1.46, 0.12, col(K.woodDark))
    fillRect(nvg, 4.92, 3.1, 1.46, 0.12, col(K.woodDark))
    nvgBeginPath(nvg); nvgMoveTo(nvg, 5.2, 0.52); nvgLineTo(nvg, 5.65, 0.15); nvgLineTo(nvg, 6.1, 0.52)
    nvgStrokeColor(nvg, col(K.woodDark)); nvgStrokeWidth(nvg, 0.03); nvgStroke(nvg)
    fillRect(nvg, 5.85, 2.55, 0.18, 0.18, col(K.seal))
    -- 挂轴字（缩回像素尺度绘制，避免字体放大发糊）
    nvgScale(nvg, 1 / hw, 1 / hw)
    nvgFontFace(nvg, Theme.FONT_BOLD)
    nvgFontSize(nvg, tw * 0.42)
    nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    nvgFillColor(nvg, col(K.scrollInk))
    nvgText(nvg, 5.62 * hw, 1.35 * hw, SCROLL_C1)
    nvgText(nvg, 5.62 * hw, 2.05 * hw, SCROLL_C2)
    nvgRestore(nvg)

    -- 右墙（gy = 0）
    nvgSave(nvg)
    Iso.PlaneY(nvg, 0, WH)
    fillRect(nvg, 0, 0, N, WH, col(K.plasterR))
    fillRect(nvg, 0, 0, N, 0.32, col(K.wood))
    fillRect(nvg, 0, 0.32, N, 0.06, col(K.woodDark))
    fillRect(nvg, 0, WH - 0.28, N, 0.28, col(K.wood))
    fillRect(nvg, 0, 0, 0.22, WH, col(K.woodLight))
    fillRect(nvg, 4.9, 0, 0.22, WH, col(K.wood))
    fillRect(nvg, 7.78, 0, 0.22, WH, col(K.wood))
    -- 门：u 5.45~7.55，v 0.85~WH
    fillRect(nvg, 5.35, 0.78, 2.3, WH - 0.78, col(K.woodDark))
    for d = 0, 1 do
        local u0 = 5.45 + d * 1.06
        fillRect(nvg, u0, 0.88, 1.0, WH - 0.95, col(K.wood))
        fillRect(nvg, u0 + 0.1, 1.0, 0.8, 1.6, col(K.labelPaper))
        nvgBeginPath(nvg)
        for i = 1, 3 do
            local u = u0 + 0.1 + i * 0.2
            nvgMoveTo(nvg, u, 1.0); nvgLineTo(nvg, u, 2.6)
        end
        for j = 1, 3 do
            local v = 1.0 + j * 0.4
            nvgMoveTo(nvg, u0 + 0.1, v); nvgLineTo(nvg, u0 + 0.9, v)
        end
        nvgStrokeColor(nvg, col(K.woodDark)); nvgStrokeWidth(nvg, 0.04); nvgStroke(nvg)
        fillRect(nvg, u0 + 0.1, 2.8, 0.8, 1.2, col(K.woodLight))
        circle(nvg, u0 + (d == 0 and 0.88 or 0.12), 2.7, 0.06, col(K.brass))
    end
    fillRect(nvg, 5.3, 0.7, 2.4, 0.12, col(K.woodLight))      -- 门楣
    nvgRestore(nvg)

    -- 墙顶横梁（有厚度）
    Box(nvg, -0.3, -0.3, WH, 0, N, WH + 0.25, col(K.woodTop), col(K.woodDark), col(K.wood))
    Box(nvg, -0.3, -0.3, WH, N, 0, WH + 0.25, col(K.woodTop), col(K.wood), col(K.woodDark))

    -- 灯笼（挂在右墙梁下，轻轻摆）
    local lx, ly = P(4.4, 0.35, WH - 0.05)
    local sway = sin(t * 1.3) * 0.06
    nvgSave(nvg)
    nvgTranslate(nvg, lx, ly)
    nvgRotate(nvg, sway)
    line(nvg, 0, 0, 0, tw * 0.35, col(K.woodDark), 1.2)
    local cy = tw * 0.62
    ellipse(nvg, 0, cy, tw * 0.22, tw * 0.27, col(K.lantern))
    ellipse(nvg, -tw * 0.05, cy - tw * 0.06, tw * 0.08, tw * 0.15, col(K.lanternHi, 0.6))
    fillRect(nvg, -tw * 0.12, cy - tw * 0.31, tw * 0.24, tw * 0.06, col(K.gold))
    fillRect(nvg, -tw * 0.12, cy + tw * 0.25, tw * 0.24, tw * 0.06, col(K.gold))
    line(nvg, 0, cy + tw * 0.31, 0, cy + tw * 0.5, col(K.seal), 2)
    nvgRestore(nvg)
end

-- 百子药柜（靠右墙）
function RoomView:DrawCabinet(nvg, tw)
    local x0, x1, y1, z1 = 0.7, 3.5, 0.85, 3.1
    Box(nvg, x0, 0, 0, x1, y1, z1, col(K.woodTop), col(K.wood), col(K.woodDark))
    nvgSave(nvg)
    Iso.PlaneY(nvg, y1, z1)
    local cols, rows = 5, 5
    local dw, dh = (x1 - x0 - 0.2) / cols, 2.15 / rows
    for r = 0, rows - 1 do
        for c = 0, cols - 1 do
            local u, v = x0 + 0.1 + c * dw, 0.12 + r * dh
            fillRect(nvg, u + 0.03, v + 0.03, dw - 0.06, dh - 0.06, col(K.woodLight))
            fillRect(nvg, u + dw * 0.3, v + 0.08, dw * 0.4, dh * 0.3, col(K.labelPaper))
            circle(nvg, u + dw * 0.5, v + dh * 0.68, 0.045, col(K.brass))
        end
    end
    fillRect(nvg, x0 + 0.1, 2.38, x1 - x0 - 0.2, 0.62, col(K.woodDark))
    fillRect(nvg, x0 + 0.16, 2.44, (x1 - x0 - 0.38) * 0.5, 0.5, col(K.woodLight))
    fillRect(nvg, x0 + 0.22 + (x1 - x0 - 0.38) * 0.5, 2.44, (x1 - x0 - 0.38) * 0.5, 0.5, col(K.woodLight))
    nvgRestore(nvg)
    -- 柜顶：瓷罐两只 + 书一摞
    cylinder(nvg, 1.2, 0.42, z1, z1 + 0.45, 0.2, col(K.porcelain), col(K.porcelainTop), tw)
    cylinder(nvg, 1.75, 0.42, z1, z1 + 0.3, 0.16, col(K.blue), col(K.porcelain), tw)
    Box(nvg, 2.6, 0.2, z1, 3.2, 0.7, z1 + 0.12, col(K.labelPaper), col(K.bronze), col(K.bronzeR))
    Box(nvg, 2.65, 0.25, z1 + 0.12, 3.15, 0.65, z1 + 0.22, col(K.scroll), col(K.seal), col(K.lantern))
end

-- 丹柜（窗下矮柜，柜顶摆葫芦与丹瓶）
function RoomView:DrawShelf(nvg, tw)
    local x1, y0, y1, z1 = 0.85, 1.0, 3.2, 1.35
    Box(nvg, 0, y0, 0, x1, y1, z1, col(K.woodTop), col(K.wood), col(K.woodLight))
    nvgSave(nvg)
    Iso.PlaneX(nvg, x1, z1)
    fillRect(nvg, y0 + 0.1, 0.1, y1 - y0 - 0.2, 0.3, col(K.wood))
    fillRect(nvg, y0 + 0.1, 0.5, (y1 - y0 - 0.25) * 0.5, 0.72, col(K.wood))
    fillRect(nvg, y0 + 0.15 + (y1 - y0 - 0.25) * 0.5, 0.5, (y1 - y0 - 0.25) * 0.5, 0.72, col(K.wood))
    circle(nvg, (y0 + y1) * 0.5 - 0.1, 0.86, 0.05, col(K.brass))
    circle(nvg, (y0 + y1) * 0.5 + 0.1, 0.86, 0.05, col(K.brass))
    circle(nvg, (y0 + y1) * 0.5, 0.25, 0.04, col(K.brass))
    nvgRestore(nvg)
    -- 葫芦
    local gx, gy = P(0.42, 1.45, z1)
    local r = tw * 0.13
    ellipse(nvg, gx, gy - r * 0.9, r * 1.1, r * 1.0, col(Icons.K.gourd))
    ellipse(nvg, gx, gy - r * 2.3, r * 0.72, r * 0.66, col(Icons.K.gourd))
    fillRect(nvg, gx - r * 0.15, gy - r * 3.2, r * 0.3, r * 0.4, col(K.woodDark))
    line(nvg, gx - r * 0.6, gy - r * 1.75, gx + r * 0.6, gy - r * 1.75, col(K.seal), 2)
    -- 丹瓶两只
    cylinder(nvg, 0.42, 2.2, z1, z1 + 0.42, 0.17, col(K.porcelain), col(K.porcelainTop), tw)
    local px, py = P(0.42, 2.2, z1 + 0.42)
    fillRect(nvg, px - tw * 0.05, py - tw * 0.12, tw * 0.1, tw * 0.1, col(K.seal))
    cylinder(nvg, 0.42, 2.85, z1, z1 + 0.32, 0.15, col(K.bronze), col(K.bronzeTop), tw)
end

-- 盆景（门左侧墙柱前）
function RoomView:DrawPlant(nvg, tw, t)
    local tx, ty = cylinder(nvg, 5.1, 0.6, 0, 0.5, 0.28, col(K.porcelain), col(K.woodDark), tw)
    local bx, by = P(5.1, 0.6, 0.25)
    fillRect(nvg, bx - tw * 0.198, by - tw * 0.03, tw * 0.396, tw * 0.06, col(K.blue))
    local sw = sin(t * 0.9) * tw * 0.02
    for i = 0, 4 do
        local a = -pi * 0.5 + (i - 2) * 0.35
        local len = tw * (0.75 + 0.12 * ((i + 1) % 3))
        local ex, ey = tx + cos(a) * len * 0.5 + sw, ty + sin(a) * len
        line(nvg, tx, ty, ex, ey, col(K.leafLo), 1.5)
        nvgSave(nvg)
        nvgTranslate(nvg, ex, ey)
        nvgRotate(nvg, a + pi * 0.5)
        ellipse(nvg, 0, 0, tw * 0.16, tw * 0.07, col((i % 2 == 0) and K.leaf or K.leafLo))
        nvgRestore(nvg)
    end
end

-- 竹匾（晒药）
function RoomView:DrawBasket(nvg, tw)
    local tx, ty, rx, ry = cylinder(nvg, 2.5, 2.0, 0, 0.14, 0.62, col(K.strawLo), col(K.straw), tw)
    nvgBeginPath(nvg); nvgEllipse(nvg, tx, ty, rx * 0.8, ry * 0.8)
    nvgStrokeColor(nvg, col(K.strawLine)); nvgStrokeWidth(nvg, 1); nvgStroke(nvg)
    -- 药材：几片叶 + 几段根
    for i = 0, 5 do
        local a = i * 1.05
        local px, py = tx + cos(a) * rx * 0.45, ty + sin(a) * ry * 0.45
        ellipse(nvg, px, py, tw * 0.07, tw * 0.035, col((i % 3 == 0) and K.leaf or ((i % 3 == 1) and K.catLo or K.seal)))
    end
    -- 背篓
    local bx, by = P(4.3, 1.1, 0)
    cylinder(nvg, 4.3, 1.1, 0, 0.75, 0.3, col(K.strawLo), col(K.woodDark), tw)
    nvgBeginPath(nvg)
    for i = 1, 3 do
        local yy = by - tw * 0.09 * i * 1.25
        nvgMoveTo(nvg, bx - tw * 0.21, yy); nvgLineTo(nvg, bx + tw * 0.21, yy)
    end
    nvgStrokeColor(nvg, col(K.strawLine)); nvgStrokeWidth(nvg, 1); nvgStroke(nvg)
    local tx2, ty2 = P(4.3, 1.1, 0.75)
    ellipse(nvg, tx2 - tw * 0.05, ty2 - tw * 0.05, tw * 0.1, tw * 0.05, col(K.leaf))
    ellipse(nvg, tx2 + tw * 0.06, ty2 - tw * 0.08, tw * 0.09, tw * 0.045, col(K.leafLo))
end

-- 木台 + 书案 + 香炉
function RoomView:DrawPlatform(nvg, tw)
    Box(nvg, 0, 4.4, 0, 2.4, N, 0.3, col(K.woodPale), col(K.wood), col(K.woodDark))
    nvgSave(nvg)
    Iso.PlaneZ(nvg, 0.3)
    nvgBeginPath(nvg)
    for i = 1, 5 do
        local u = i * 0.4
        nvgMoveTo(nvg, u, 4.4); nvgLineTo(nvg, u, N)
    end
    nvgStrokeColor(nvg, col(K.woodLight)); nvgStrokeWidth(nvg, 0.02); nvgStroke(nvg)
    nvgRestore(nvg)
    -- 书案
    Box(nvg, 0.4, 5.3, 0.3, 0.55, 5.45, 0.95, nil, col(K.woodDark), col(K.woodDark))
    Box(nvg, 1.4, 5.3, 0.3, 1.55, 5.45, 0.95, nil, col(K.woodDark), col(K.woodDark))
    Box(nvg, 0.4, 7.15, 0.3, 0.55, 7.3, 0.95, nil, col(K.woodDark), col(K.woodDark))
    Box(nvg, 1.4, 7.15, 0.3, 1.55, 7.3, 0.95, nil, col(K.woodDark), col(K.woodDark))
    Box(nvg, 0.3, 5.2, 0.95, 1.65, 7.4, 1.08, col(K.wood), col(K.woodDark), col(K.woodDark))
    -- 摊开的书 + 砚台
    nvgSave(nvg)
    Iso.PlaneZ(nvg, 1.085)
    fillRect(nvg, 0.55, 5.55, 0.9, 1.1, col(K.scroll))
    nvgBeginPath(nvg); nvgMoveTo(nvg, 1.0, 5.55); nvgLineTo(nvg, 1.0, 6.65)
    for i = 1, 3 do
        nvgMoveTo(nvg, 0.62, 5.6 + i * 0.25); nvgLineTo(nvg, 0.92, 5.6 + i * 0.25)
        nvgMoveTo(nvg, 1.08, 5.6 + i * 0.25); nvgLineTo(nvg, 1.38, 5.6 + i * 0.25)
    end
    nvgStrokeColor(nvg, col(K.scrollInk, 0.5)); nvgStrokeWidth(nvg, 0.025); nvgStroke(nvg)
    fillRect(nvg, 0.6, 6.85, 0.35, 0.25, col(K.ink))
    nvgRestore(nvg)
    -- 香炉
    cylinder(nvg, 1.25, 7.0, 1.08, 1.25, 0.12, col(K.bronzeR), col(K.bronzeTop), tw)
end

-- 炉台 + 青铜方鼎
function RoomView:DrawFurnace(nvg, tw, t, st)
    local hot = (st == "brewing") and 1 or ((st == "ready") and 0.6 or 0.3)
    local flick = 0.85 + 0.15 * sin(t * 11) * sin(t * 7.3)
    -- 炉台（红砖）
    Box(nvg, 3.0, 3.0, 0, 5.6, 5.6, 0.95, nil, col(K.brick), col(K.brickR))
    self:DrawBrickFace(nvg, "y", 5.6, hot, flick, t)
    self:DrawBrickFace(nvg, "x", 5.6, hot, flick, t)
    Box(nvg, 2.9, 2.9, 0.95, 5.7, 5.7, 1.12, col(K.stone), col(K.stoneL), col(K.stoneR))
    -- 鼎足
    Box(nvg, 3.55, 3.55, 1.12, 3.8, 3.8, 1.45, nil, col(K.bronzeR), col(K.bronzeR))
    Box(nvg, 4.8, 3.55, 1.12, 5.05, 3.8, 1.45, nil, col(K.bronze), col(K.bronzeR))
    Box(nvg, 3.55, 4.8, 1.12, 3.8, 5.05, 1.45, nil, col(K.bronze), col(K.bronzeR))
    Box(nvg, 4.8, 4.8, 1.12, 5.05, 5.05, 1.45, nil, col(K.bronze), col(K.bronzeR))
    -- 鼎身
    local b0, b1, z0, z1 = 3.45, 5.15, 1.45, 2.6
    Box(nvg, b0, b0, z0, b1, b1, z1, nil, col(K.bronze), col(K.bronzeR))
    self:DrawDingFace(nvg, "y", b1, b0, z1)
    self:DrawDingFace(nvg, "x", b1, b0, z1)
    -- 鼎沿
    Box(nvg, 3.35, 3.35, z1, 5.25, 5.25, 2.75, col(K.bronzeTop), col(K.bronze), col(K.bronzeR))
    -- 鼎面九宫玉格
    nvgSave(nvg)
    Iso.PlaneZ(nvg, 2.752)
    fillRect(nvg, 3.45, 3.45, 1.7, 1.7, col(K.bronzeLine))
    local s, g = 1.6, 0.045
    local cs = (s - 2 * g) / 3
    local open = OPEN[D.state.furnace] or OPEN[1]
    local cc = self.cellCol
    for r = 0, 2 do
        for c = 0, 2 do
            local i = r * 3 + c + 1
            local u, v = 3.5 + c * (cs + g), 3.5 + r * (cs + g)
            if not open[i] then
                fillRect(nvg, u, v, cs, cs, col(K.jadeLock))
            elseif cc[i] then
                fillRect(nvg, u, v, cs, cs, col(K.jade))
                fillRect(nvg, u + 0.06, v + 0.06, cs - 0.12, cs - 0.12, col(cc[i], 0.55 + 0.25 * sin(t * 4 + i)))
            else
                fillRect(nvg, u, v, cs, cs, col(K.jade))
                fillRect(nvg, u + 0.04, v + 0.04, cs - 0.08, 0.06, col(C.white, 0.5))
            end
            if i == 5 then
                nvgBeginPath(nvg); nvgRect(nvg, u + 0.03, v + 0.03, cs - 0.06, cs - 0.06)
                nvgStrokeColor(nvg, col(K.gold)); nvgStrokeWidth(nvg, 0.04); nvgStroke(nvg)
            end
        end
    end
    -- 炼制中 / 丹成：鼎面辉光
    if st ~= "idle" then
        local gc = (st == "ready") and K.goldHi or K.fireHi
        nvgBeginPath(nvg); nvgRect(nvg, 3.35, 3.35, 1.9, 1.9)
        nvgFillPaint(nvg, nvgRadialGradient(nvg, 4.3, 4.3, 0.1, 1.2, col(gc, 0.55 + 0.2 * sin(t * 3)), col(gc, 0)))
        nvgFill(nvg)
    end
    nvgRestore(nvg)
    -- 鼎耳（立在后两边的沿上）
    nvgSave(nvg)
    Iso.PlaneY(nvg, 3.42, 3.25)
    nvgBeginPath(nvg); nvgRoundedRect(nvg, 4.0, 0.06, 0.6, 0.46, 0.08)
    nvgStrokeColor(nvg, col(K.bronzeR)); nvgStrokeWidth(nvg, 0.13); nvgStroke(nvg)
    nvgRestore(nvg)
    nvgSave(nvg)
    Iso.PlaneX(nvg, 3.42, 3.25)
    nvgBeginPath(nvg); nvgRoundedRect(nvg, 4.0, 0.06, 0.6, 0.46, 0.08)
    nvgStrokeColor(nvg, col(K.bronze)); nvgStrokeWidth(nvg, 0.13); nvgStroke(nvg)
    nvgRestore(nvg)
    -- 丹成：金丹浮在鼎上
    if st == "ready" then
        local px, py = P(4.3, 4.3, 3.55)
        py = py + sin(t * 2.4) * tw * 0.08
        nvgBeginPath(nvg); nvgCircle(nvg, px, py, tw * 0.9)
        nvgFillPaint(nvg, nvgRadialGradient(nvg, px, py, tw * 0.1, tw * 0.9, col(K.goldHi, 0.7), col(K.goldHi, 0)))
        nvgFill(nvg)
        for i = 0, 7 do
            local a = t * 0.6 + i * pi / 4
            local r1, r2 = tw * 0.32, tw * (0.62 + 0.08 * sin(t * 3 + i))
            line(nvg, px + cos(a) * r1, py + sin(a) * r1, px + cos(a) * r2, py + sin(a) * r2, col(K.goldHi, 0.7), 2)
        end
        local r = D.state.brew.result
        local glow = (r and r.tier) and r.tier.color or K.gold
        Icons.Pill(nvg, px, py, tw * 0.22, K.gold, glow, r and r.wen or 0, false, t)
    end
end

--- 炉台砖面：axis = "y"（左前面，gy = c）或 "x"（右前面，gx = c）；带拱形火口
function RoomView:DrawBrickFace(nvg, axis, c, hot, flick, t)
    nvgSave(nvg)
    if axis == "y" then Iso.PlaneY(nvg, c, 0.95) else Iso.PlaneX(nvg, c, 0.95) end
    local u0, u1 = 3.0, 5.6
    nvgBeginPath(nvg)
    for r = 1, 4 do
        local v = r * 0.19
        nvgMoveTo(nvg, u0, v); nvgLineTo(nvg, u1, v)
    end
    for r = 0, 4 do
        local off = (r % 2) * 0.22
        local v0, v1 = r * 0.19, min(0.95, (r + 1) * 0.19)
        local u = u0 + 0.44 - off
        while u < u1 do
            nvgMoveTo(nvg, u, v0); nvgLineTo(nvg, u, v1)
            u = u + 0.44
        end
    end
    nvgStrokeColor(nvg, col(K.brickLine, 0.7)); nvgStrokeWidth(nvg, 0.025); nvgStroke(nvg)
    -- 火口
    local cu, r = 4.3, 0.42
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, cu - r, 0.95); nvgLineTo(nvg, cu - r, 0.6)
    nvgArc(nvg, cu, 0.6, r, pi, pi * 2, NVG_CW)
    nvgLineTo(nvg, cu + r, 0.95); nvgClosePath(nvg)
    nvgFillPaint(nvg, nvgRadialGradient(nvg, cu, 0.95, 0.05, 0.75, col(K.fire, min(1, hot * 1.6 * flick)), col(K.fireDark)))
    nvgFill(nvg)
    nvgStrokeColor(nvg, col(K.stoneR)); nvgStrokeWidth(nvg, 0.06); nvgStroke(nvg)
    -- 火苗
    local fh = 0.25 + 0.4 * hot
    for i = -1, 1 do
        local fu = cu + i * 0.17
        local h = fh * (1 - abs(i) * 0.3) * (0.85 + 0.15 * sin(t * 9 + i * 2))
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, fu - 0.1, 0.93)
        nvgQuadTo(nvg, fu - 0.1, 0.93 - h * 0.6, fu, 0.93 - h)
        nvgQuadTo(nvg, fu + 0.1, 0.93 - h * 0.6, fu + 0.1, 0.93)
        nvgClosePath(nvg)
        nvgFillColor(nvg, col(i == 0 and K.fireHi or K.fire, 0.9)); nvgFill(nvg)
    end
    nvgRestore(nvg)
    -- 炉口暖光（叠加）
    local fx, fy
    if axis == "y" then fx, fy = P(cu, c, 0.35) else fx, fy = P(c, cu, 0.35) end
    local tw = self.tile
    nvgBeginPath(nvg); nvgCircle(nvg, fx, fy, tw * (0.9 + hot * 0.6))
    nvgFillPaint(nvg, nvgRadialGradient(nvg, fx, fy, tw * 0.1, tw * (0.9 + hot * 0.6), col(K.fire, 0.28 * hot * flick), col(K.fire, 0)))
    nvgFill(nvg)
end

--- 鼎身纹饰：上缘回纹带 + 中央饕餮 + 扉棱
function RoomView:DrawDingFace(nvg, axis, c, u0, ztop)
    nvgSave(nvg)
    if axis == "y" then Iso.PlaneY(nvg, c, ztop) else Iso.PlaneX(nvg, c, ztop) end
    local u1 = 5.15
    local w = u1 - u0
    fillRect(nvg, u0, 0.08, w, 0.26, col(K.bronzeLine, 0.35))
    nvgBeginPath(nvg)
    local n = 6
    for i = 0, n - 1 do
        local uu = u0 + 0.06 + i * (w - 0.12) / n
        local ww = (w - 0.12) / n
        nvgRect(nvg, uu + 0.04, 0.12, ww - 0.08, 0.18)
        nvgMoveTo(nvg, uu + ww * 0.5, 0.12); nvgLineTo(nvg, uu + ww * 0.5, 0.22)
    end
    nvgStrokeColor(nvg, col(K.bronzeLine)); nvgStrokeWidth(nvg, 0.025); nvgStroke(nvg)
    -- 饕餮：双目 + 鼻梁 + 卷角
    local cu = (u0 + u1) * 0.5
    ellipse(nvg, cu - 0.3, 0.68, 0.11, 0.08, col(K.bronzeLine))
    ellipse(nvg, cu + 0.3, 0.68, 0.11, 0.08, col(K.bronzeLine))
    circle(nvg, cu - 0.3, 0.68, 0.035, col(K.bronzeHi))
    circle(nvg, cu + 0.3, 0.68, 0.035, col(K.bronzeHi))
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, cu, 0.45); nvgLineTo(nvg, cu, 0.95)
    nvgMoveTo(nvg, cu - 0.12, 0.52); nvgQuadTo(nvg, cu - 0.55, 0.38, cu - 0.62, 0.62)
    nvgMoveTo(nvg, cu + 0.12, 0.52); nvgQuadTo(nvg, cu + 0.55, 0.38, cu + 0.62, 0.62)
    nvgMoveTo(nvg, cu - 0.15, 0.95); nvgQuadTo(nvg, cu - 0.4, 0.88, cu - 0.5, 0.98)
    nvgMoveTo(nvg, cu + 0.15, 0.95); nvgQuadTo(nvg, cu + 0.4, 0.88, cu + 0.5, 0.98)
    nvgStrokeColor(nvg, col(K.bronzeLine)); nvgStrokeWidth(nvg, 0.035); nvgStroke(nvg)
    -- 扉棱（两侧竖棱）
    fillRect(nvg, u0 + 0.02, 0.36, 0.07, 0.75, col(K.bronzeHi, 0.6))
    fillRect(nvg, u1 - 0.09, 0.36, 0.07, 0.75, col(K.bronzeLine, 0.5))
    -- 铜锈斑
    circle(nvg, u0 + 0.35, 1.0, 0.06, col(K.patina, 0.5))
    circle(nvg, u1 - 0.4, 0.42, 0.05, col(K.patina, 0.45))
    nvgRestore(nvg)
end

-- 茶几 + 茶具
function RoomView:DrawTeaTable(nvg, tw)
    Box(nvg, 6.0, 2.5, 0, 6.1, 2.6, 0.55, nil, col(K.woodDark), col(K.woodDark))
    Box(nvg, 7.0, 2.5, 0, 7.1, 2.6, 0.55, nil, col(K.woodDark), col(K.woodDark))
    Box(nvg, 6.0, 3.5, 0, 6.1, 3.6, 0.55, nil, col(K.woodDark), col(K.woodDark))
    Box(nvg, 7.0, 3.5, 0, 7.1, 3.6, 0.55, nil, col(K.woodDark), col(K.woodDark))
    Box(nvg, 5.9, 2.4, 0.55, 7.2, 3.7, 0.66, col(K.wood), col(K.woodDark), col(K.woodDark))
    local px, py = P(6.55, 3.0, 0.66)
    ellipse(nvg, px, py - tw * 0.12, tw * 0.17, tw * 0.13, col(K.porcelain))
    ellipse(nvg, px, py - tw * 0.25, tw * 0.07, tw * 0.03, col(K.blue))
    line(nvg, px + tw * 0.15, py - tw * 0.15, px + tw * 0.27, py - tw * 0.24, col(K.porcelain), 2.5)
    local cx, cy = P(6.25, 3.4, 0.66)
    ellipse(nvg, cx, cy - tw * 0.04, tw * 0.07, tw * 0.05, col(K.porcelain))
    cx, cy = P(6.9, 3.35, 0.66)
    ellipse(nvg, cx, cy - tw * 0.04, tw * 0.07, tw * 0.05, col(K.porcelain))
end

-- 蒲团
function RoomView:DrawCushion(nvg, tw)
    local tx, ty, rx, ry = cylinder(nvg, 6.6, 5.3, 0, 0.2, 0.52, col(K.strawLo), col(K.straw), tw)
    for i = 1, 3 do
        nvgBeginPath(nvg); nvgEllipse(nvg, tx, ty, rx * i * 0.27, ry * i * 0.27)
        nvgStrokeColor(nvg, col(K.strawLine, 0.8)); nvgStrokeWidth(nvg, 1); nvgStroke(nvg)
    end
end

-- 阿橘（蜷睡，呼吸起伏；被摸时抬头冒爱心）
function RoomView:DrawCat(nvg, tw, t)
    local cx, cy = P(6.15, 6.75, 0)
    local br = 1 + 0.035 * sin(t * 2.2)
    local pet = self.catPet > 0
    ellipse(nvg, cx, cy, tw * 0.46, tw * 0.15, col(K.shadow))
    -- 尾巴绕到身前
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, cx + tw * 0.32, cy - tw * 0.08)
    nvgQuadTo(nvg, cx + tw * 0.2, cy + tw * 0.14, cx - tw * 0.22, cy + tw * 0.05)
    nvgStrokeColor(nvg, col(K.catLo)); nvgStrokeWidth(nvg, tw * 0.09); nvgStroke(nvg)
    -- 身体
    nvgSave(nvg)
    nvgTranslate(nvg, cx, cy - tw * 0.16)
    nvgScale(nvg, 1, br)
    ellipse(nvg, tw * 0.05, 0, tw * 0.36, tw * 0.2, col(K.cat))
    for i = 0, 2 do
        local sx = tw * (0.02 + i * 0.1)
        nvgBeginPath(nvg); nvgMoveTo(nvg, sx, -tw * 0.19); nvgQuadTo(nvg, sx + tw * 0.04, -tw * 0.1, sx, -tw * 0.02)
        nvgStrokeColor(nvg, col(K.catLine, 0.7)); nvgStrokeWidth(nvg, 1.6); nvgStroke(nvg)
    end
    nvgRestore(nvg)
    -- 头
    local hx, hy = cx - tw * 0.26, cy - tw * (pet and 0.3 or 0.18)
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, hx - tw * 0.15, hy - tw * 0.04); nvgLineTo(nvg, hx - tw * 0.12, hy - tw * 0.22); nvgLineTo(nvg, hx - tw * 0.02, hy - tw * 0.11)
    nvgMoveTo(nvg, hx + tw * 0.15, hy - tw * 0.04); nvgLineTo(nvg, hx + tw * 0.12, hy - tw * 0.22); nvgLineTo(nvg, hx + tw * 0.02, hy - tw * 0.11)
    nvgFillColor(nvg, col(K.catLo)); nvgFill(nvg)
    ellipse(nvg, hx, hy, tw * 0.17, tw * 0.14, col(K.cat))
    ellipse(nvg, hx, hy + tw * 0.05, tw * 0.09, tw * 0.06, col(K.catBelly))
    nvgBeginPath(nvg)
    if pet then
        nvgCircle(nvg, hx - tw * 0.06, hy - tw * 0.01, tw * 0.025)
        nvgCircle(nvg, hx + tw * 0.06, hy - tw * 0.01, tw * 0.025)
        nvgFillColor(nvg, col(K.ink)); nvgFill(nvg)
    else
        nvgMoveTo(nvg, hx - tw * 0.09, hy - tw * 0.01); nvgQuadTo(nvg, hx - tw * 0.06, hy + tw * 0.02, hx - tw * 0.03, hy - tw * 0.01)
        nvgMoveTo(nvg, hx + tw * 0.03, hy - tw * 0.01); nvgQuadTo(nvg, hx + tw * 0.06, hy + tw * 0.02, hx + tw * 0.09, hy - tw * 0.01)
        nvgStrokeColor(nvg, col(K.ink)); nvgStrokeWidth(nvg, 1.3); nvgStroke(nvg)
    end
    -- 前爪
    ellipse(nvg, hx + tw * 0.12, hy + tw * 0.13, tw * 0.07, tw * 0.04, col(K.catBelly))
end

-- 窗光光柱（两片半透明光幕叠出体积感）
function RoomView:DrawLightBeam(nvg, tw, t)
    local a = 0.16 + 0.03 * sin(t * 0.7)
    local wx, wy = P(0, 2.2, 2.45)
    local fx, fy = P(2.7, 3.1, 0)
    nvgBeginPath(nvg)
    Iso.QuadPath(nvg, 0, 1.1, 3.4, 0, 3.3, 3.4, 3.75, 4.6, 0, 3.75, 2.4, 0)
    nvgFillPaint(nvg, nvgLinearGradient(nvg, wx, wy, fx, fy, col(K.light, a), col(K.light, 0.02)))
    nvgFill(nvg)
    nvgBeginPath(nvg)
    Iso.QuadPath(nvg, 0, 1.1, 1.5, 0, 3.3, 1.5, 1.6, 3.85, 0, 1.6, 1.65, 0)
    nvgFillPaint(nvg, nvgLinearGradient(nvg, wx, wy, fx, fy, col(K.light, a * 0.8), col(K.light, 0.02)))
    nvgFill(nvg)
end

function RoomView:DrawParticles(nvg, tw, t)
    for i = 1, MAX_PARTS do
        local p = self.parts[i]
        if p.alive then
            local k = p.life / p.max            -- 1 → 0
            local x, y = P(p.x, p.y, p.z)
            if p.kind == K_STEAM then
                local r = tw * (0.08 + (1 - k) * 0.22) * p.s
                circle(nvg, x, y, r, col(K.steam, 0.42 * k))
            elseif p.kind == K_EMBER then
                circle(nvg, x, y, 1.6, col(K.fireHi, k))
            elseif p.kind == K_MOTE then
                circle(nvg, x, y, 1.2, col(K.goldHi, 0.6 * sin(k * pi)))
            elseif p.kind == K_SPARK then
                local s = (p.s > 1) and 4 or 3
                if p.s > 1 then
                    -- 爱心（摸猫）
                    nvgBeginPath(nvg)
                    nvgMoveTo(nvg, x, y + s)
                    nvgBezierTo(nvg, x - s * 2, y - s * 0.5, x - s * 0.6, y - s * 2, x, y - s * 0.6)
                    nvgBezierTo(nvg, x + s * 0.6, y - s * 2, x + s * 2, y - s * 0.5, x, y + s)
                    nvgFillColor(nvg, col(K.lanternHi, k)); nvgFill(nvg)
                else
                    nvgBeginPath(nvg)
                    nvgMoveTo(nvg, x, y - s); nvgLineTo(nvg, x + s * 0.4, y); nvgLineTo(nvg, x, y + s); nvgLineTo(nvg, x - s * 0.4, y)
                    nvgClosePath(nvg)
                    nvgFillColor(nvg, col(K.goldHi, k)); nvgFill(nvg)
                end
            elseif p.kind == K_ZZ then
                nvgFontFace(nvg, Theme.FONT_BOLD)
                nvgFontSize(nvg, 12 + (1 - k) * 6)
                nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
                nvgFillColor(nvg, col(K.ink, 0.55 * k))
                nvgText(nvg, x, y, ZZ)
            elseif p.kind == K_SMOKE then
                circle(nvg, x + sin(t * 2 + i) * 1.5, y, 1.5 + (1 - k) * 3, col(K.smoke, 0.25 * k))
            end
        end
    end
end

-- 物件牌子：竖排两字小木牌 + 吊线；丹成时鼎牌变金色并跳动
function RoomView:DrawTags(nvg, tw, t, st)
    local fs = 14
    local w, h = 24, 40
    for i = 1, #HOTSPOTS do
        local hs = HOTSPOTS[i]
        local bx, by = P(hs.body[1], hs.body[2], hs.body[3])
        hs.bx, hs.by, hs.br = bx, by, hs.r * tw * 0.6
        if hs.tag then
            local ax, ay = P(hs.tagAt[1], hs.tagAt[2], hs.tagAt[3])
            local isDing = hs.id == "ding"
            local hot = isDing and st == "ready"
            local bob = hot and (abs(sin(t * 4)) * -6) or (sin(t * 1.5 + i) * 1.5)
            local x, y = ax - w * 0.5, ay - h + bob
            -- 命中区放大到 ≥ 44×44
            hs.tx, hs.ty, hs.tw, hs.th = ax - 22, y - 4, 44, h + 8
            line(nvg, ax, y + h, ax, ay + 6, col(K.tagLine, 0.45), 1)
            nvgBeginPath(nvg); nvgRoundedRect(nvg, x, y, w, h, 4)
            nvgFillColor(nvg, col(hot and K.goldHi or K.tagBg)); nvgFill(nvg)
            nvgStrokeColor(nvg, col(hot and K.tagGold or K.tagLine)); nvgStrokeWidth(nvg, 1.5); nvgStroke(nvg)
            nvgFontFace(nvg, Theme.FONT_BOLD)
            nvgFontSize(nvg, fs)
            nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
            nvgFillColor(nvg, col(hot and K.ink or K.tagLine))
            nvgText(nvg, ax, y + h * 0.3, hot and READY_C1 or hs.c1)
            nvgText(nvg, ax, y + h * 0.72, hot and READY_C2 or hs.c2)
        end
    end
end

-- 前景祥云：四角框住画面（参考图的云纹画框）
function RoomView:DrawFrontClouds(nvg, l, oy, tw, t)
    local drift = sin(t * 0.25) * 6
    local bottom = oy + N * tw * 0.5
    local s = tw * 0.9
    cloud(nvg, l.x + s * 0.5 + drift, bottom - s * 0.2, s, false)
    cloud(nvg, l.x + l.w - s * 0.6 - drift, bottom - s * 0.5, s * 1.1, true)
    cloud(nvg, l.x + l.w * 0.5 + drift * 0.5, bottom + s * 0.55, s * 0.7, false)
    local top = oy - WH * tw * 0.5
    cloud(nvg, l.x + s * 0.35 - drift, top + s * 0.1, s * 0.75, true)
    cloud(nvg, l.x + l.w - s * 0.4 + drift, top + s * 0.6, s * 0.65, false)
end

return RoomView
