-- ============================================================================
-- Fire：三段火候控制与丹劫/天劫判定（纯逻辑，零引擎依赖）
--   三段：文火（8s 40~60 满分8）→ 武火（12s 70~85 满分14）→ 收丹（6s 30~50+点击 满分8）
--   公式：dT/dt = (holding and +38 or -24) + T_herb * 2
--   炸炉：temp >= 100 累计超过 (1.5 + explodeBonus) 秒 → exploded = true
-- ============================================================================

local Defs = require("data/Defs")

local Fire = {}

local floor, min, max, abs = math.floor, math.min, math.max, math.abs

Fire.STAGES = {
    { id = "wenhuo", name = "文火温养", dur = 8.0,  lo = 40, hi = 60, maxScore = 8 },
    { id = "wuhuo",  name = "武火炼化", dur = 12.0, lo = 70, hi = 85, maxScore = 14 },
    { id = "shoudan",name = "收丹凝形", dur = 6.0,  lo = 30, hi = 50, maxScore = 8, needTap = true },
}

Fire.HEAT_RATE = 38.0
Fire.COOL_RATE = -24.0
Fire.EXPLODE_TEMP = 100.0
Fire.EXPLODE_LIMIT = 1.5

--- 创建火候会话
-- opts: { furnace=1..6, herbTemp=-10..10, wenhuo=bool, shenshi=0.., bandTalent=0..,
--         explodeBonus=0.., autoWenhuo=bool, tutorialEasy=bool }
function Fire.NewSession(opts)
    opts = opts or {}
    local fl = Defs.FURNACE[opts.furnace or 1] or Defs.FURNACE[1]
    local band = fl.band
        * (opts.wenhuo and 1.2 or 1.0)
        * (1 + (opts.shenshi or 0) * 0.02)
        * (1 + (opts.bandTalent or 0))
        * (opts.tutorialEasy and 1.5 or 1.0)

    local s = {
        stageIdx = 1,
        stageTime = 0,
        totalTime = 0,
        temp = 35.0,
        holding = false,
        herbTemp = opts.herbTemp or 0,
        bandMult = band,
        explodeLimit = Fire.EXPLODE_LIMIT + (opts.explodeBonus or 0),
        overheatAcc = 0,
        exploded = false,
        finished = false,
        autoWenhuo = opts.autoWenhuo == true,
        collectTapped = false,
        collectReady = false,
        stageInZone = { 0, 0, 0 },
        stageScores = {},
        stageMiao = {},
        score = 0,
        lastMsg = nil,
    }
    return s
end

--- 计算指定段当前有效目标区间 [lo, hi]
function Fire.GetBand(s, idx)
    local st = Fire.STAGES[idx or s.stageIdx]
    if not st then return 40, 60 end
    local mid = (st.lo + st.hi) * 0.5
    local half = (st.hi - st.lo) * 0.5 * s.bandMult
    return max(5, mid - half), min(95, mid + half)
end

function Fire.SetHolding(s, holding)
    if s.finished or s.exploded then return end
    s.holding = holding == true
end

function Fire.TapCollect(s)
    if s.finished or s.exploded then return false end
    local st = Fire.STAGES[s.stageIdx]
    if st and st.needTap and s.collectReady and not s.collectTapped then
        s.collectTapped = true
        return true
    end
    return false
end

local function finishStage(s, idx)
    local st = Fire.STAGES[idx]
    local ratio = min(1, s.stageInZone[idx] / st.dur)
    local sc = st.maxScore * ratio
    if st.needTap then
        sc = sc * (s.collectTapped and 1.0 or 0.5)
    end
    sc = floor(sc + 0.5)
    s.stageScores[idx] = sc
    s.stageMiao[idx] = (ratio >= 0.90) and (not st.needTap or s.collectTapped)
    s.lastMsg = string.format("%s %d/%d", st.name:sub(1, 6), sc, st.maxScore)
end

--- 推进一帧火候模拟
function Fire.Step(s, dt)
    if s.finished or s.exploded then return end
    dt = min(max(dt or 0, 0), 0.05)
    if dt <= 0 then return end

    local st = Fire.STAGES[s.stageIdx]
    local lo, hi = Fire.GetBand(s, s.stageIdx)

    -- 天赋「温养」：第一段文火自动保持在区间中段
    if s.stageIdx == 1 and s.autoWenhuo then
        local mid = (lo + hi) * 0.5
        if s.temp < mid - 1.5 then
            s.temp = min(mid, s.temp + Fire.HEAT_RATE * dt)
        elseif s.temp > mid + 1.5 then
            s.temp = max(mid, s.temp + Fire.COOL_RATE * dt)
        end
    else
        local rate = s.holding and Fire.HEAT_RATE or Fire.COOL_RATE
        rate = rate + (s.herbTemp or 0) * 2.0
        s.temp = max(0, min(115, s.temp + rate * dt))
    end

    -- 炸炉检测
    if s.temp >= Fire.EXPLODE_TEMP then
        s.overheatAcc = s.overheatAcc + dt
        if s.overheatAcc >= s.explodeLimit then
            s.exploded = true
            s.finished = true
            s.score = 0
            return
        end
    else
        s.overheatAcc = max(0, s.overheatAcc - dt * 0.5)
    end

    -- 区间累计
    if s.temp >= lo and s.temp <= hi then
        s.stageInZone[s.stageIdx] = s.stageInZone[s.stageIdx] + dt
    end

    s.stageTime = s.stageTime + dt
    s.totalTime = s.totalTime + dt

    if st.needTap and s.stageTime >= st.dur * 0.5 then
        s.collectReady = true
    end

    if s.stageTime >= st.dur then
        finishStage(s, s.stageIdx)
        if s.stageIdx < #Fire.STAGES then
            s.stageIdx = s.stageIdx + 1
            s.stageTime = 0
        else
            s.finished = true
            local sum = 0
            for i = 1, #Fire.STAGES do
                sum = sum + (s.stageScores[i] or 0)
            end
            s.score = max(0, min(30, floor(sum + 0.5)))
        end
    end
end

-- ---------------------------------------------------------------------------
-- 丹劫 / 飞升天劫（3 道或 9 道雷环收缩判定）
-- ---------------------------------------------------------------------------
function Fire.NewTribulation(totalBolts, bonusWindow)
    totalBolts = totalBolts or 3
    local mult = 1 + (bonusWindow or 0)
    return {
        total = totalBolts,
        index = 1,
        interval = 1.15,
        t = 0,
        ring = 1.0,       -- 从 1.0 缩到 0.0；理想点 0.25
        target = 0.25,
        hitWindow = 0.18 * mult,
        perfWindow = 0.07 * mult,
        acted = false,
        hits = 0,
        perfects = 0,
        lastResult = nil, -- "perfect" / "hit" / "miss"
        finished = false,
    }
end

function Fire.TapTribulation(tr)
    if tr.finished or tr.acted then return nil end
    tr.acted = true
    local diff = abs(tr.ring - tr.target)
    if diff <= tr.perfWindow then
        tr.hits = tr.hits + 1
        tr.perfects = tr.perfects + 1
        tr.lastResult = "perfect"
    elseif diff <= tr.hitWindow then
        tr.hits = tr.hits + 1
        tr.lastResult = "hit"
    else
        tr.lastResult = "miss"
    end
    return tr.lastResult
end

function Fire.SkipTribulation(tr)
    if tr.finished then return end
    tr.finished = true
end

function Fire.StepTribulation(tr, dt)
    if tr.finished then return end
    dt = min(max(dt or 0, 0), 0.05)
    tr.t = tr.t + dt
    tr.ring = max(0, 1.0 - tr.t / tr.interval)
    if tr.t >= tr.interval then
        if not tr.acted then
            tr.lastResult = "miss"
        end
        if tr.index < tr.total then
            tr.index = tr.index + 1
            tr.t = 0
            tr.ring = 1.0
            tr.acted = false
        else
            tr.finished = true
        end
    end
end

return Fire
