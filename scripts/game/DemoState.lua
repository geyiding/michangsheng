-- ============================================================================
-- DemoState：主界面 Demo 的数据层（UI 只读它；改动后 Bump 版本号，Hud 按版本刷新）
--   演示闭环：开炉（选丹方，按「标准丹方」摆药，用真实 Alchemy 规则预测成丹）
--             → 炉中炼制（Demo 用 8 秒自动火候代替「火候小游戏」，见设计方案 §6）
--             → 丹成（鼎上冒金光）→ 收丹（入丹柜、首次炼出点亮丹录）
--   其它入口（药圃 / 坊市 / 历练 / 修行 / 委托 / 福缘）在 Demo 里只弹说明卡，正式实现见设计方案
-- ============================================================================

local Defs = require("data/Defs")
local Herbs = require("data/Herbs")
local Pills = require("data/Pills")
local Std = require("data/StdLayouts")
local Alchemy = require("game/Alchemy")

local D = {}

D.BREW_SECONDS = 8          -- Demo 自动炼制时长（正式版由火候小游戏决定，约 25~40 秒）
D.FIRE_DEMO = 22            -- Demo 自动火候得分（0~30）
D.DAY_SECONDS = 45          -- 现实多少秒 = 游戏里 1 天（Demo 加速）
D.DAYS_PER_TERM = 15        -- 每个节气 15 天

-- 二十四节气（从立春起）；每季 6 个，第 6 个（谷雨/大暑/霜降/大寒）属土
D.TERMS = {
    "立春", "雨水", "惊蛰", "春分", "清明", "谷雨",
    "立夏", "小满", "芒种", "夏至", "小暑", "大暑",
    "立秋", "处暑", "白露", "秋分", "寒露", "霜降",
    "立冬", "小雪", "大雪", "冬至", "小寒", "大寒",
}
local CN_NUM = { "一", "二", "三", "四", "五", "六", "七", "八", "九", "十" }
D.CN_NUM = CN_NUM

-- Demo 丹方菜单（开炉弹窗里的 6 格）：一品 4 + 二品 2，含 1 个「未炼出」的新丹方
D.MENU = { "juqi", "huichun", "bigu", "ningshendan", "ningqi", "zhuji" }

D.state = {
    version = 0,
    name = "青崖",
    realm = 1, stage = 3,           -- 练气·三层
    cult = 198, cultMax = 320,      -- 修为（练气每层所需 = 160 × (1 + 0.5 × (层 - 1))，见设计方案 §9.3）
    stones = 2860,                  -- 灵石
    age = 17, lifespan = 100,       -- 寿元
    term = 19, termDay = 3,         -- 立冬·第 3 天
    dayT = 0,
    furnace = 2,                    -- 二品丹炉（开 7 格）
    danLevel = 3,                   -- 丹道等级
    stock = { juqi = 3, huichun = 2 },   -- 丹柜存货
    stockTotal = 5,
    known = { juqi = true, huichun = true, bigu = true },
    knownCount = 3,
    orders = 2,                     -- 可交付委托
    gardenRipe = 3,                 -- 药圃可收
    giftReady = true,               -- 福缘（激励视频）可领
    brew = { active = false, pillId = nil, t = 0, dur = D.BREW_SECONDS, result = nil },
    ready = false,
    bgm = true, sfx = true,
    toastMsg = nil, toastKind = "info", toastSeq = 0,
}

-- 预测缓存：每个菜单项 { pill, std, cost, result }；季节变化时重算
D.menu = {}

-- ---------------------------------------------------------------------------
-- 工具
-- ---------------------------------------------------------------------------
function D.Bump()
    D.state.version = D.state.version + 1
end

function D.Toast(msg, kind)
    local s = D.state
    s.toastMsg = msg
    s.toastKind = kind or "info"
    s.toastSeq = s.toastSeq + 1
    print("[Toast] " .. msg)
end

--- 当前节气的当令五行：每季前 5 个节气按季（春木夏火秋金冬水），第 6 个属土
function D.SeasonWx()
    local t = D.state.term
    if t % 6 == 0 then return "tu" end
    return Defs.SEASON_WX[(t - 1) // 6 + 1]
end

function D.RealmText()
    local s = D.state
    local r = Defs.REALMS[s.realm]
    if r.stages == 1 then return r.name end
    return r.name .. "·" .. (CN_NUM[s.stage] or tostring(s.stage)) .. "层"
end

function D.TermName()
    return D.TERMS[D.state.term]
end

function D.TermText()
    local d = D.state.termDay
    return D.TERMS[D.state.term] .. "·第" .. (CN_NUM[d] or tostring(d)) .. "日"
end

local function layoutCost(grid)
    local c = 0
    for _, id in pairs(grid) do c = c + Herbs.byId[id].price end
    return c
end

--- 重算菜单预测（规则与正式版完全一致：Alchemy.Evaluate）
function D.RebuildMenu()
    local s = D.state
    local wx = D.SeasonWx()
    for i, id in ipairs(D.MENU) do
        local p = Pills.byId[id]
        local std = Std[id]
        local m = D.menu[i] or {}
        D.menu[i] = m
        m.pill, m.std = p, std
        m.cost = layoutCost(std.grid)
        m.known = s.known[id] == true
        m.locked = p.grade > s.furnace
        m.result = Alchemy.Evaluate(std.grid, { furnace = s.furnace, fire = D.FIRE_DEMO, season = wx, known = s.known })
    end
    print(string.format("[DemoState] 菜单预测已更新（当令 %s）", Defs.WX[wx].name))
end

-- ---------------------------------------------------------------------------
-- 生命周期
-- ---------------------------------------------------------------------------
function D.Init()
    local n, k = 0, 0
    for _, v in pairs(D.state.stock) do n = n + v end
    for _ in pairs(D.state.known) do k = k + 1 end
    D.state.stockTotal, D.state.knownCount = n, k
    D.RebuildMenu()
    D.Bump()
    print(string.format("[DemoState] 初始化：%s %s 灵石 %d 丹柜 %d 丹录 %d/%d",
        D.state.name, D.RealmText(), D.state.stones, n, k, D.CollectionTotal()))
end

--- 丹录总条目：常规 60 + 奇丹 7 + 废丹 7
function D.CollectionTotal()
    return #Pills.list + #Pills.fails
end

function D.Update(dt)
    local s = D.state
    -- 炉中炼制
    local b = s.brew
    if b.active and not s.ready then
        b.t = b.t + dt
        if b.t >= b.dur then
            b.t = b.dur
            s.ready = true
            D.Toast("丹成！点丹鼎收丹", "good")
            D.Bump()
            print("[DemoState] 丹成：" .. b.result.pill.name)
        end
    end
    -- 游戏日历（Demo 加速）
    s.dayT = s.dayT + dt
    if s.dayT >= D.DAY_SECONDS then
        s.dayT = s.dayT - D.DAY_SECONDS
        s.termDay = s.termDay + 1
        if s.termDay > D.DAYS_PER_TERM then
            s.termDay = 1
            local oldWx = D.SeasonWx()
            s.term = s.term % 24 + 1
            if D.SeasonWx() ~= oldWx then D.RebuildMenu() end
            D.Toast("节气：" .. D.TERMS[s.term], "info")
        end
        D.Bump()
    end
end

-- ---------------------------------------------------------------------------
-- 炼丹
-- ---------------------------------------------------------------------------
--- 开炉：i 为菜单序号。返回 ok, 原因
function D.StartBrew(i)
    local s = D.state
    local m = D.menu[i]
    if not m then return false, "no_item" end
    if s.brew.active then return false, "busy" end
    if m.locked then return false, "furnace_low" end
    if s.stones < m.cost then return false, "no_money" end
    if not m.result.ok then return false, "bad_layout" end
    s.stones = s.stones - m.cost
    local b = s.brew
    b.active, b.pillId, b.t, b.dur, b.result = true, m.pill.id, 0, D.BREW_SECONDS, m.result
    s.ready = false
    D.Bump()
    print(string.format("[DemoState] 开炉：%s 花费 %d 灵石，预测 %s Q=%d ×%d",
        m.pill.name, m.cost, m.result.tier.name, m.result.quality, m.result.yield))
    return true
end

--- 收丹：返回结果（失败时 nil）
function D.Collect()
    local s = D.state
    if not s.ready then return nil end
    local r = s.brew.result
    local id = r.pill.id
    s.stock[id] = (s.stock[id] or 0) + r.yield
    s.stockTotal = s.stockTotal + r.yield
    local isNew = not s.known[id]
    if isNew then
        s.known[id] = true
        s.knownCount = s.knownCount + 1
    end
    s.brew.active, s.brew.t, s.brew.result = false, 0, nil
    s.ready = false
    D.RebuildMenu()
    if isNew then
        D.Toast("新丹录：" .. r.pill.name, "gold")
    else
        D.Toast(r.pill.name .. " " .. r.tier.name .. " ×" .. r.yield, "good")
    end
    D.Bump()
    print(string.format("[DemoState] 收丹：%s %s ×%d（新丹方 %s）", r.pill.name, r.tier.name, r.yield, tostring(isNew)))
    return r, isNew
end

--- 炼制进度 0~1（UI 每帧读取，不分配）
function D.BrewProgress()
    local b = D.state.brew
    if not b.active then return 0 end
    return math.min(1, b.t / b.dur)
end

--- 炉况：idle / brewing / ready
function D.FurnaceState()
    local s = D.state
    if s.ready then return "ready" end
    if s.brew.active then return "brewing" end
    return "idle"
end

-- ---------------------------------------------------------------------------
-- 其它入口（Demo 占位）
-- ---------------------------------------------------------------------------
function D.ClaimGift()
    local s = D.state
    if not s.giftReady then return false end
    s.giftReady = false
    s.stones = s.stones + 300
    D.Toast("福缘：灵石+300", "gold")
    D.Bump()
    return true
end

function D.SetAudio(kind, on)
    local s = D.state
    if kind == "bgm" then s.bgm = on else s.sfx = on end
    D.Bump()
    print("[DemoState] 音频 " .. kind .. " = " .. tostring(on))
end

return D
