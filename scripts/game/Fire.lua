-- ============================================================================
-- Fire：热惯性柴薪炼丹炉温控制（参考烧窑控火：预热 → 升温 → 风门调焰 → 丹熟止火 → 缓急冷）+ 丹劫
--   纯逻辑模块，零引擎依赖；所有提示文案严格 ≤ 16 字
-- ============================================================================

local Defs = require("data/Defs")

local Fire = {}

local floor, min, max, abs = math.floor, math.min, math.max, math.abs

Fire.STAGES = {
    { id = "yure",    name = "文火预热", tEnd = 6.0 },
    { id = "shengwen",name = "武火升温", tEnd = 11.0 },
    { id = "lianhua", name = "调焰炼化", tEnd = 18.0 },
    { id = "danshu",  name = "凝丹待收", tEnd = 24.0 },
}

Fire.PLAN = {
    preheatEnd = 600,
    redStart   = 960,
    matureT    = 1220,
    overT      = 1320,
    explodeT   = 1390,
}

Fire.EXPLODE_TEMP  = Fire.PLAN.explodeT
Fire.EXPLODE_LIMIT = 2.0
Fire.AUTO_STOP_T   = 55.0

-- 黑体辐射近似（℃ → RGB 0..1）
local BB = {
    { 500,  0,    0,    0 },
    { 600,  0.22, 0.02, 0 },
    { 800,  0.60, 0.08, 0.01 },
    { 950,  0.90, 0.24, 0.03 },
    { 1100, 1.00, 0.45, 0.08 },
    { 1200, 1.00, 0.62, 0.20 },
    { 1300, 1.00, 0.76, 0.38 },
    { 1400, 1.00, 0.88, 0.62 },
}

local function lerp(a, b, k) return a + (b - a) * k end
local function clamp(x, a, b) return max(a, min(b, x)) end

function Fire.Blackbody(T)
    if T <= BB[1][1] then return 0, 0, 0 end
    for i = 1, #BB - 1 do
        local a, b = BB[i], BB[i + 1]
        if T <= b[1] then
            local k = (T - a[1]) / (b[1] - a[1])
            return lerp(a[2], b[2], k), lerp(a[3], b[3], k), lerp(a[4], b[4], k)
        end
    end
    return 1.0, 0.95, 0.85
end

function Fire.FireWord(T)
    if T < 550  then return "未见红" end
    if T < 750  then return "暗红" end
    if T < 900  then return "樱红" end
    if T < 1050 then return "橘红" end
    if T < 1180 then return "橘黄" end
    if T < 1260 then return "金黄" end
    return "白炽"
end

function Fire.TargetT(s, t)
    local pk = (s and s.peakT) or 1255
    if t <= 6  then return lerp(60, 600, t / 6) end
    if t <= 11 then return lerp(600, 980, (t - 6) / 5) end
    if t <= 18 then return lerp(980, 1245, (t - 11) / 7) end
    if t <= 24 then return lerp(1245, pk, (t - 18) / 6) end
    return pk
end

--- 创建新一炉控火会话
function Fire.NewSession(opts)
    opts = opts or {}
    local furnaceLv = opts.furnace or 1
    local fl = Defs.FURNACE[furnaceLv] or Defs.FURNACE[1]
    local band = fl.band
        * (opts.wenhuo and 1.2 or 1.0)
        * (1 + (opts.shenshi or 0) * 0.02)
        * (1 + (opts.bandTalent or 0))
        * (opts.tutorialEasy and 1.35 or 1.0)

    local ht = opts.herbTemp or 0
    local preferMode = (ht >= 1) and "open" or "seal"
    local peakT = clamp(1255 + ht * 5, 1245, 1285)

    return {
        furnace = furnaceLv,
        herbTemp = ht,
        preferMode = preferMode, -- "open"=全程宜开 / "seal"=千度后宜关
        peakT = peakT,
        bandMult = band,
        tol = 90 * band,
        explodeLimit = Fire.EXPLODE_LIMIT + (opts.explodeBonus or 0),
        autoWenhuo = opts.autoWenhuo == true,

        -- 核心热惯性状态
        T = 60.0,
        temp = 60.0,
        fuel = 1.1,
        open = true,
        rate = 0,
        t = 0,
        stageIdx = 1,
        stageTime = 0,
        totalTime = 0,

        -- 过程评估指标
        preheat = 0,
        smoke = 0,
        redWin = 0,
        redTime = 0,
        maturity = 0,
        overfire = 0,
        overheatAcc = 0,
        peak = 60.0,
        curveSum = 0,
        curveW = 0,
        curve = 1.0,
        onTrack = true,

        -- 动画与视觉表现插值
        burst = 0,
        woodPress = 0,
        damperK = 0,
        smokeA = 0,
        fireRed = 0,
        fireI = 0.3,

        -- 阶段状态
        stopped = false,
        awaitCool = false,
        fastCool = nil,
        quenchWen = false,
        exploded = false,
        finished = false,
        score = 0,

        -- 曲线采样（预分配平行数组，零 GC）
        histT = {},
        histV = {},
        histC = {},
        histN = 0,
        histAcc = 0,
    }
end

function Fire.GetBand(s, _idx)
    local tgt = Fire.TargetT(s, s.t or 0)
    local tol = (s and s.tol) or 90
    return max(20, tgt - tol), min(1450, tgt + tol)
end

function Fire.AddWood(s)
    if not s or s.stopped or s.finished then return false end
    s.fuel = min(9.0, s.fuel + 1.0)
    s.burst = 1.0
    s.woodPress = 1.0
    return true
end

function Fire.ToggleDamper(s)
    if not s or s.stopped or s.finished then return nil end
    s.open = not s.open
    return s.open
end

function Fire.CanStop(s)
    if not s or s.stopped or s.finished then return false end
    return s.T >= 1120 or s.maturity >= 0.20
end

function Fire.StopFire(s, auto)
    if not s or s.stopped or s.finished then return false end
    s.stopped = true
    s.awaitCool = true
    s.autoStopped = auto == true
    return true
end

function Fire.ChooseCool(s, fastCool)
    if not s or not s.awaitCool or s.finished then return nil end
    s.fastCool = fastCool == true
    s.awaitCool = false
    s.finished = true

    -- 总分 30：曲线贴合(0~15) + 丹熟时机(0~11) + 风门配合(0~4) ± 冷却与失误扣分
    local curvePts = clamp(s.curve, 0, 1) * 15
    local mat = s.maturity
    local matPts
    if mat >= 0.88 and mat <= 1.15 then
        matPts = 11
    elseif mat < 0.88 then
        matPts = clamp(mat / 0.88, 0, 1) * 10
    else
        matPts = max(3, 11 - (mat - 1.15) * 14)
    end

    local redRatio = (s.redWin > 0.5) and clamp(s.redTime / s.redWin, 0, 1) or 0.5
    local ventRatio = (s.preferMode == "open") and (1 - redRatio) or redRatio
    local ventPts = ventRatio * 4

    local pen = min(6, s.preheat * 3.5) + min(5, s.smoke * 5) + min(10, s.overfire * 10)
    local coolDelta = 0
    if s.fastCool then
        if mat >= 0.85 and mat <= 1.18 and s.curve >= 0.70 and s.overfire < 0.25 then
            coolDelta = 3
            s.quenchWen = true
        else
            coolDelta = -3
        end
    else
        if s.overfire < 0.35 then
            coolDelta = 1
        end
    end

    local raw = curvePts + matPts + ventPts - pen + coolDelta
    s.score = clamp(floor(raw + 0.5), 0, 30)
    return s.score
end

--- 判断此时是否应切换风门，返回 (needToggle, shortTip, isWarn)
function Fire.NeedDamperToggle(s)
    if not s or s.stopped or s.finished then return false, nil, false end
    if not s.open and s.T < 900 then return true, "快开·清烟", true end
    if s.preferMode == "open" and not s.open and s.T >= Fire.PLAN.redStart then
        return true, "快开·明火", false
    end
    if s.preferMode == "seal" and s.open and s.T >= Fire.PLAN.redStart then
        return true, "快关·蕴灵", false
    end
    return false, nil, false
end

--- 当前控火单行提示（严格 ≤ 16 字，返回 msg, isWarn, isGood）
function Fire.Hint(s)
    if not s then return "按节奏添柴控温", false, false end
    if s.awaitCool then
        return (s.autoStopped and "柴尽封炉，择法退火" or "止火封鼎，择法退火"), false, true
    end
    if s.T >= Fire.PLAN.explodeT then return "炉温过热！停柴免炸炉", true, false end
    if s.preheat >= 1.0 then return "预热太猛！药气受惊了", true, false end
    if s.T < Fire.PLAN.preheatEnd and s.rate > 115 then return "预热要慢，暂缓添柴", true, false end
    if not s.open and s.T < 900 then return "风门关太早，黑烟熏药", true, false end
    if s.T < Fire.PLAN.preheatEnd then return "文火预热：轻点添柴", false, false end
    if s.T < Fire.PLAN.redStart then return "水汽已散，加柴催温", false, false end
    if s.preferMode == "open" and not s.open then return "阳烈之药需开风助燃", true, false end
    if s.preferMode == "seal" and s.open then return "火色转黄，关风门蕴灵", false, false end
    if s.T < Fire.PLAN.matureT then return "勤添柴火，冲至金黄", false, false end
    if s.T > Fire.PLAN.overT then return "火势过猛，莫再添柴", true, false end
    if s.maturity < 0.88 then return "稳住炉火，静候丹熟", false, true end
    if s.maturity <= 1.15 then return "丹香盈炉，快点止火！", false, true end
    return "炼过火候了，速点止火", true, false
end

local function calcStageIdx(t)
    if t < Fire.STAGES[1].tEnd then return 1 end
    if t < Fire.STAGES[2].tEnd then return 2 end
    if t < Fire.STAGES[3].tEnd then return 3 end
    return 4
end

--- 推进一帧热惯性模拟
function Fire.Step(s, dt)
    if not s or s.finished or s.exploded then return end
    dt = clamp(dt or 0, 0, 0.05)
    if dt <= 0 then return end

    if not s.stopped then
        s.t = s.t + dt
        s.totalTime = s.t
        s.stageTime = s.t
        s.stageIdx = calcStageIdx(s.t)

        -- 热惯性方程：投柴增燃料，燃料缓燃放热，散失与当前炉温成正比
        local burn = s.fuel * (s.open and 0.21 or 0.17)
        s.fuel = max(0, s.fuel - burn * dt)
        local herbBias = clamp(s.herbTemp or 0, -4, 4) * 3.5
        local heat = burn * 440 * (s.open and 1.0 or 0.92) + herbBias
        local loss = (s.T - 20) * 0.16 * (s.open and 1.0 or 0.90)
        local dT = (heat - loss) * dt

        -- 天赋「温养」：预热阶段自动抑制过猛升温斜率
        if s.autoWenhuo and s.T < Fire.PLAN.preheatEnd and dT > 105 * dt then
            dT = 105 * dt
        end

        s.T = clamp(s.T + dT, 20, 1480)
        s.temp = s.T
        s.rate = lerp(s.rate, dT / max(dt, 1e-4), 0.18)

        -- 过程判定
        if s.T < Fire.PLAN.preheatEnd and s.rate > 125 then
            s.preheat = s.preheat + ((s.rate - 125) / 125) * dt * 0.75
        end
        if not s.open and s.T < 900 then
            s.smoke = min(1.0, s.smoke + dt * 0.14)
        end
        if s.T >= Fire.PLAN.redStart then
            s.redWin = s.redWin + dt
            if not s.open then s.redTime = s.redTime + dt end
        end

        local matMult = 1.0 + ((s.furnace or 1) - 1) * 0.04
        local overMult = max(0.65, 1.0 - ((s.furnace or 1) - 1) * 0.07)
        if s.T >= Fire.PLAN.matureT then
            s.maturity = s.maturity + dt * (0.14 + 0.18 * clamp((s.T - 1220) / 60, 0, 1)) * matMult
        end
        if s.T > Fire.PLAN.overT then
            s.overfire = min(1.0, s.overfire + ((s.T - Fire.PLAN.overT) / 60) * dt * 0.55 * overMult)
        end
        if s.maturity > 1.15 then
            s.overfire = min(1.0, s.overfire + (s.maturity - 1.15) * dt * 0.75 * overMult)
        end

        -- 过热炸炉计时
        if s.T >= Fire.PLAN.explodeT then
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

        if s.T > s.peak then s.peak = s.T end

        -- 曲线贴合度累计（0~36s）
        if s.t <= 36.0 then
            local tgt = Fire.TargetT(s, s.t)
            local err = abs(s.T - tgt)
            local inst = clamp(1 - (err / (s.tol * 1.65)) ^ 1.35, 0, 1)
            s.curveSum = s.curveSum + inst * dt
            s.curveW = s.curveW + dt
            s.curve = s.curveSum / max(s.curveW, 1e-4)
            s.onTrack = (err <= s.tol)
        end

        -- 火候谱历史（0.1s 记一笔）
        s.histAcc = s.histAcc + dt
        if s.histAcc >= 0.10 or s.histN == 0 then
            s.histAcc = 0
            local n = s.histN + 1
            s.histN = n
            s.histT[n] = s.t
            s.histV[n] = s.T
            s.histC[n] = s.open and 0 or 1
        end

        if s.t >= Fire.AUTO_STOP_T then
            Fire.StopFire(s, true)
        end
    else
        s.T = max(20, s.T - dt * 80)
        s.temp = s.T
        s.fuel = max(0, s.fuel - dt * 1.2)
    end

    -- 视觉过渡阻尼
    s.burst = max(0, s.burst - dt * 2.2)
    s.woodPress = max(0, s.woodPress - dt * 6.5)
    local dk = 1 - math.exp(-dt * 14)
    s.damperK = s.damperK + ((s.open and 0 or 1) - s.damperK) * dk
    local targetFireI = s.stopped and max(0, s.fireI - dt * 1.4) or (clamp(s.fuel / 3.2, 0.14, 1.4) + s.burst * 0.5)
    s.fireI = targetFireI
    s.fireRed = lerp(s.fireRed, s.open and 0 or 1, 0.08)
    local targetSmoke = (not s.open and not s.stopped) and (s.T < 900 and 0.90 or 0.25) or 0
    s.smokeA = lerp(s.smokeA, targetSmoke, 0.06)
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
        ring = 1.0,
        target = 0.25,
        hitWindow = 0.18 * mult,
        perfWindow = 0.07 * mult,
        acted = false,
        hits = 0,
        perfects = 0,
        lastResult = nil,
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
    dt = clamp(dt or 0, 0, 0.05)
    tr.t = tr.t + dt
    tr.ring = max(0, 1.0 - tr.t / tr.interval)
    if tr.t >= tr.interval then
        if not tr.acted then tr.lastResult = "miss" end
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
