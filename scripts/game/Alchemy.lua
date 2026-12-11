-- ============================================================================
-- Alchemy：九宫炼丹结算（纯逻辑，无 UI / 引擎依赖，可在纯 Lua 测试中运行）
--   这是 docs/设计方案.md 第 5 章规则的「参考实现」，数值以本文件为准
--
--   九宫编号        角色
--   1 2 3          佐 臣 佐
--   4 5 6    →     臣 君 臣
--   7 8 9          佐 臣 佐
--
--   结算顺序：炸炉 → 君药受克(毒丹) → 寒热失衡(焦丹/寒丹) → 丹方匹配(残丹/浊丹) → 火候不足(生丹) → 成丹
--
-- 用法：
--   local r = Alchemy.Evaluate({ [5] = "huangjing", [2] = "gancao", [8] = "huangjing" },
--                              { furnace = 1, fire = 20, season = "mu", known = {} })
--   r.ok / r.pill / r.quality / r.tier / r.yield / r.wen / r.combos / r.breakdown ...
-- ============================================================================

local Defs = require("data/Defs")
local Herbs = require("data/Herbs")
local Pills = require("data/Pills")

local Alchemy = {}

local floor, max, min, abs = math.floor, math.max, math.min, math.abs

-- 系数（改动请同步文档 5.x 节）
Alchemy.K = {
    BASE_Q = 30,          -- 基础品质
    BALANCE = { [0] = 20, [1] = 10, [2] = 0 },   -- 寒热偏差 → 品质；≥3 废丹
    FAIL_T = 3,           -- 寒热偏差达到此值即废丹
    EDGE_SHENG = 3,       -- 每条相生边
    EDGE_SAME = 1,        -- 每条同行边
    EDGE_KE = -4,         -- 每条相克边
    EDGE_CAP = 12,        -- 五行分上下限
    MULT_STEP = 0.25,     -- 每个生/克邻居对药力的影响
    MULT_MIN = 0.25, MULT_MAX = 2.0,
    JUN_KE_FAIL = 2,      -- 君药被 ≥2 个邻居克 → 毒丹
    PURITY_W = 30,        -- 纯度惩罚权重
    FIRE_MAX = 30,        -- 火候分上限
    FIRE_RAW = 6,         -- 火候分低于此值 → 生丹
    FURNACE_STEP = 3, FURNACE_CAP = 9,   -- 炉品高于丹品每级 +3，最多 +9
    SEASON = 5,           -- 应时
    LINGYUN = 3, LINGYUN_CAP = 6,
    JUDAN_CAP = 2,
    YIELD_STEP = 0.5,     -- 药力满足度每多 0.5 倍多出 1 颗
    WEN_FROM = 80,        -- 品质 ≥80 开始有丹纹
}

-- ---------------------------------------------------------------------------
-- 五行关系：a 对 b 是 生 / 克 / 同 / nil
-- ---------------------------------------------------------------------------
local function rel(wa, wb)
    if wa == wb then return "same" end
    if Defs.SHENG[wa] == wb then return "sheng" end
    if Defs.KE[wa] == wb then return "ke" end
    return nil
end
Alchemy.Rel = rel

local function unitPower(grade) return Defs.POWER[grade] end

-- ---------------------------------------------------------------------------
-- 奇丹条件
-- ---------------------------------------------------------------------------
Alchemy.CONDS = {
    allsame = function(s) return s.count >= 5 and s.sameHerb end,
    yinyang = function(s) return s.Teff == 0 and s.hasMinus2 and s.hasPlus2 end,
    wuxing  = function(s) return s.wxKinds == 5 and s.edges.ke == 0 end,
    junchen = function(s) return s.junSheng == 4 end,
    full9   = function(s) return s.count == 9 and s.edges.ke == 0 end,
    summer  = function(s) return s.season == "huo" end,
    winter  = function(s) return s.season == "shui" end,
}

local function tierOf(q)
    local t = Defs.TIERS[1]
    for _, tt in ipairs(Defs.TIERS) do
        if q >= tt.min then t = tt end
    end
    return t
end
Alchemy.TierOf = tierOf

local function failResult(reason, s)
    local f = Pills.failByReason[reason]
    return {
        ok = false, fail = reason, pill = f, quality = 0, tier = Defs.TIERS[1],
        yield = 1, wen = 0, toxin = f.toxin, exp = 2, isNew = s and s.known and not s.known[f.id] or false,
        stats = s,
    }
end

--- 统计盘面（不含丹方匹配）。grid[1..9] = herbId 或 nil
function Alchemy.Analyze(grid, opts)
    opts = opts or {}
    local furnace = Defs.FURNACE[opts.furnace or 1] or Defs.FURNACE[1]
    local open = {}
    for _, c in ipairs(furnace.cells) do open[c] = true end

    local s = {
        herbs = {}, count = 0, T = 0, hasMinus2 = false, hasPlus2 = false, hasCold = false, hasHot = false,
        shengIn = {}, keIn = {}, mult = {}, edges = { sheng = 0, ke = 0, same = 0 }, edgeScore = 0,
        power = {}, totalPower = 0, affix = {}, wxSet = {}, wxKinds = 0, sameHerb = true,
        season = opts.season, known = opts.known, furnace = furnace,
    }
    local firstId = nil
    for c = 1, 9 do
        local id = grid[c]
        if id then
            local h = Herbs.byId[id]
            if not h then return nil, "unknown_herb:" .. tostring(id) end
            if not open[c] then return nil, "locked_cell:" .. c end
            s.herbs[c] = h
            s.count = s.count + 1
            s.T = s.T + h.temp
            if h.temp <= -2 then s.hasMinus2 = true end
            if h.temp >= 2 then s.hasPlus2 = true end
            if h.temp < 0 then s.hasCold = true end
            if h.temp > 0 then s.hasHot = true end
            if not s.wxSet[h.wx] then s.wxSet[h.wx] = true; s.wxKinds = s.wxKinds + 1 end
            if firstId == nil then firstId = id elseif firstId ~= id then s.sameHerb = false end
            s.shengIn[c], s.keIn[c] = 0, 0
        end
    end
    s.jun = s.herbs[Defs.CELL_JUN]
    if not s.jun then return nil, "no_jun" end

    -- 相邻生克
    local K = Alchemy.K
    for _, e in ipairs(Defs.EDGES) do
        local a, b = e[1], e[2]
        local ha, hb = s.herbs[a], s.herbs[b]
        if ha and hb then
            if ha.wx == hb.wx then
                s.edges.same = s.edges.same + 1
            else
                local ab, ba = rel(ha.wx, hb.wx), rel(hb.wx, ha.wx)
                if ab == "sheng" then s.shengIn[b] = s.shengIn[b] + 1; s.edges.sheng = s.edges.sheng + 1 end
                if ba == "sheng" then s.shengIn[a] = s.shengIn[a] + 1; s.edges.sheng = s.edges.sheng + 1 end
                if ab == "ke" then s.keIn[b] = s.keIn[b] + 1; s.edges.ke = s.edges.ke + 1 end
                if ba == "ke" then s.keIn[a] = s.keIn[a] + 1; s.edges.ke = s.edges.ke + 1 end
            end
        end
    end
    local keVal = K.EDGE_KE + (opts.keReduce or 0)
    s.edgeScore = s.edges.sheng * K.EDGE_SHENG + s.edges.same * K.EDGE_SAME + s.edges.ke * keVal
    s.edgeScore = max(-K.EDGE_CAP, min(K.EDGE_CAP, s.edgeScore))
    local shengStep = K.MULT_STEP + (opts.shengBonus or 0)
    for c, _ in pairs(s.herbs) do
        local m = 1 + shengStep * s.shengIn[c] - K.MULT_STEP * s.keIn[c]
        s.mult[c] = max(K.MULT_MIN, min(K.MULT_MAX, m))
    end
    s.junSheng = s.shengIn[Defs.CELL_JUN]
    s.junKe = s.keIn[Defs.CELL_JUN]

    -- 臣药药力池
    for _, c in ipairs(Defs.CELL_CHEN) do
        local h = s.herbs[c]
        if h then
            local p = unitPower(h.grade) * s.mult[c]
            s.power[h.chen] = (s.power[h.chen] or 0) + p
            s.totalPower = s.totalPower + p
        end
    end
    -- 佐使词条
    for _, c in ipairs(Defs.CELL_ZUO) do
        local h = s.herbs[c]
        if h and h.shi then s.affix[h.shi] = (s.affix[h.shi] or 0) + 1 end
    end
    -- 寒热（调和词条每个抵 1 点偏差）
    local dev = abs(s.T) - (s.affix.tiaohe or 0)
    s.Teff = max(0, dev)
    return s
end

--- 丹方是否满足（返回满足度 rmin；不满足返回 nil）
local function matchRecipe(p, s)
    if p.jun ~= s.jun.jun then return nil end
    local u = unitPower(p.grade)
    local rmin = math.huge
    for _, n in ipairs(p.need) do
        local have = s.power[n[1]] or 0
        local r = have / (n[2] * u)
        if r < 1 - 1e-9 then return nil end
        if r < rmin then rmin = r end
    end
    if p.cond then
        local f = Alchemy.CONDS[p.cond]
        if not f or not f(s) then return nil end
    end
    return rmin
end

local function totalNeed(p)
    local t = 0
    for _, n in ipairs(p.need) do t = t + n[2] end
    return t
end

local function purityOf(p, s)
    if s.totalPower <= 0 then return 1 end
    local rel_ = 0
    for _, n in ipairs(p.need) do rel_ = rel_ + (s.power[n[1]] or 0) end
    return rel_ / s.totalPower
end

--- 候选排序：奇丹优先 → 丹品高 → 需求总量大 → 需求种类多 → 纯度高 → 表内顺序
local function better(a, b)
    if (a.p.cond ~= nil) ~= (b.p.cond ~= nil) then return a.p.cond ~= nil end
    if a.p.grade ~= b.p.grade then return a.p.grade > b.p.grade end
    local ta, tb = totalNeed(a.p), totalNeed(b.p)
    if ta ~= tb then return ta > tb end
    if #a.p.need ~= #b.p.need then return #a.p.need > #b.p.need end
    if abs(a.purity - b.purity) > 1e-9 then return a.purity > b.purity end
    return a.p.index < b.p.index
end

--- 诊断：把当前盘面「为什么成/为什么废」拆成可显示的数据
--- 返回 { power = {药性=当前药力}, needs = {药性=需求}, lacking = {药性=缺口},
---        edges = { {a,b,rel,multA,multB} }, affix = {词条=层数}, failReason = string }
function Alchemy.Diagnose(grid, opts)
    opts = opts or {}
    local s, err = Alchemy.Analyze(grid, opts)
    local out = {
        power = {}, needs = {}, lacking = {}, edges = {}, affix = {},
        failReason = nil, junOk = false, Teff = 0, T = 0,
        furnaceLow = false, junKe = 0, noJun = false,
    }
    if not s then
        if err == "no_jun" then
            out.noJun = true
            out.failReason = "中宫未置君药"
        elseif err and err:find("locked_cell") then
            out.failReason = "该格尚未开炉"
        elseif err and err:find("unknown_herb") then
            out.failReason = "未知药材"
        else
            out.failReason = "盘面无效"
        end
        return out
    end

    local K = Alchemy.K
    out.Teff = s.Teff
    out.T = s.T
    out.junKe = s.junKe or 0
    out.junOk = true
    for prop, v in pairs(s.power) do out.power[prop] = v end
    for prop, v in pairs(s.affix) do out.affix[prop] = v end

    -- 相邻生克：把倍率直接摊开（臣药被生 ×1.25 / 被克 ×0.75）
    local function relName(wa, wb)
        if wa == wb then return "same" end
        if Defs.SHENG[wa] == wb then return "sheng" end
        if Defs.KE[wa] == wb then return "ke" end
        return nil
    end
    for _, e in ipairs(Defs.EDGES) do
        local a, b = e[1], e[2]
        local ha, hb = s.herbs[a], s.herbs[b]
        if ha and hb then
            local r = relName(ha.wx, hb.wx)
            out.edges[#out.edges + 1] = {
                a = a, b = b, rel = r or "none",
                multA = s.mult[a], multB = s.mult[b],
            }
        end
    end

    -- 逐条判定失败原因（与 Evaluate 的顺序一致）
    local r = Alchemy.Evaluate(grid, opts)
    if r.ok then
        local p = r.pill
        local u = unitPower(p.grade)
        for _, n in ipairs(p.need) do
            local have = s.power[n[1]] or 0
            out.needs[n[1]] = n[2] * u
            if have + 1e-9 < n[2] * u then
                out.lacking[n[1]] = n[2] * u - have
            end
        end
        out.failReason = nil
        out.pill = p
        return out
    end

    -- 失败：定位到具体原因
    if opts.fireResult == "explode" then
        out.failReason = "炸炉：火候失控"
        return out
    end
    if s.junKe >= K.JUN_KE_FAIL then
        out.failReason = string.format("君药被 %d 格相克，成毒丹", s.junKe)
        return out
    end
    if s.Teff >= K.FAIL_T then
        out.failReason = string.format("寒热偏差 %d 点，成%s", s.Teff, s.T > 0 and "焦丹" or "寒丹")
        return out
    end
    if s.jun.grade > s.furnace.level then
        out.furnaceLow = true
        out.failReason = string.format("%s君药超出%d品炉", Defs.GRADE_NAME[s.jun.grade], s.furnace.level)
        return out
    end

    -- 有候选丹方：算出每个候选缺哪味药力，取「最接近」的那个做解释
    local bestNear = nil
    for _, p in ipairs(Pills.list) do
        if p.grade == s.jun.grade and p.jun == s.jun.jun then
            local u = unitPower(p.grade)
            local lackTotal, lackDetail = 0, {}
            local allHave = true
            for _, n in ipairs(p.need) do
                local need = n[2] * u
                local have = s.power[n[1]] or 0
                if have + 1e-9 < need then
                    allHave = false
                    lackTotal = lackTotal + (need - have)
                    lackDetail[n[1]] = need - have
                end
            end
            if not p.cond or Alchemy.CONDS[p.cond](s) then
                local score = lackTotal
                if not bestNear or score < bestNear.score then
                    bestNear = { p = p, score = score, lacks = lackDetail, need = {} }
                    for _, n in ipairs(p.need) do
                        bestNear.need[n[1]] = n[2] * u
                    end
                end
            end
        end
    end
    if bestNear then
        out.needs = bestNear.need
        out.lacking = bestNear.lacks
        local names = {}
        for prop, gap in pairs(bestNear.lacks) do
            names[#names + 1] = string.format("%s缺%.0f", Defs.PROP[prop].name, gap)
        end
        table.sort(names)
        if #names > 0 then
            out.failReason = string.format("%s：%s", bestNear.p.name, table.concat(names, "、"))
        else
            out.failReason = string.format("%s：特殊条件未满足", bestNear.p.name)
        end
        out.pill = bestNear.p
        return out
    end

    -- 连候选都没有：君药药性不对
    out.failReason = string.format("无丹方以「%s」为君药", Defs.PROP[s.jun.jun] and Defs.PROP[s.jun.jun].name or s.jun.jun)
    return out
end

--- 完整结算
-- opts.furnace   炉品 1~6
-- opts.fire      火候分 0~30（nil = 预览，按 0 计并给出 qNoFire）
-- opts.fireResult "explode" = 炸炉
-- opts.season    当前季节五行（"mu"/"huo"/"jin"/"shui"/"tu"）
-- opts.known     已知丹方集合 { [pillId] = true }
-- opts.extraQ    其它加成（天赋、丹房风水）
function Alchemy.Evaluate(grid, opts)
    opts = opts or {}
    local s, err = Alchemy.Analyze(grid, opts)
    if not s then return { ok = false, err = err } end
    local K = Alchemy.K

    if opts.fireResult == "explode" then return failResult("explode", s) end
    if s.junKe >= K.JUN_KE_FAIL then return failResult("ke", s) end
    if s.Teff >= K.FAIL_T then return failResult(s.T > 0 and "hot" or "cold", s) end

    -- 丹方匹配：君药定品阶（丹品 = 君药品阶），且炉品必须 ≥ 丹品
    if s.jun.grade > s.furnace.level then return { ok = false, err = "furnace_low" } end
    local best = nil
    local anyPartial = false
    for _, p in ipairs(Pills.list) do
        if p.grade == s.jun.grade and p.jun == s.jun.jun then
            local rmin = matchRecipe(p, s)
            if rmin then
                local c = { p = p, rmin = rmin, purity = purityOf(p, s) }
                if not best or better(c, best) then best = c end
            elseif not p.cond then
                local all = true
                for _, n in ipairs(p.need) do
                    if (s.power[n[1]] or 0) <= 0 then all = false; break end
                end
                if all then anyPartial = true end
            end
        end
    end
    if not best then return failResult(anyPartial and "weak" or "mixed", s) end

    local fire = opts.fire
    if fire ~= nil and fire < K.FIRE_RAW then return failResult("raw", s) end

    local p = best.p
    -- 品质分解
    local bd = {}
    bd.base = K.BASE_Q
    bd.balance = K.BALANCE[s.Teff] or 0
    bd.wuxing = s.edgeScore
    local purityPenalty = (1 - best.purity) * K.PURITY_W
    if s.affix.chunhua then purityPenalty = purityPenalty * 0.5 end
    if opts.purityReduce and opts.purityReduce > 0 then
        purityPenalty = purityPenalty * max(0, 1 - opts.purityReduce)
    end
    bd.purity = -floor(purityPenalty + 0.5)
    bd.fire = fire and max(0, min(K.FIRE_MAX, floor(fire + 0.5))) or 0
    bd.furnace = max(0, min(K.FURNACE_CAP, (s.furnace.level - p.grade) * K.FURNACE_STEP))
    bd.season = (opts.season and s.jun.wx == opts.season) and K.SEASON or 0
    bd.lingyun = min(K.LINGYUN_CAP, (s.affix.lingyun or 0) * K.LINGYUN)
    bd.extra = (opts.extraQ or 0) + (opts.spiritJun and 5 or 0)

    local q = 0
    for _, v in pairs(bd) do q = q + v end
    q = max(0, min(100, q))
    local qNoFire = max(0, min(100, q - bd.fire))
    local tier = tierOf(q)

    -- 出丹数
    local yield = 1 + floor((best.rmin - 1) / K.YIELD_STEP + 1e-9)
    local judanCap = K.JUDAN_CAP + (opts.judanExtraCap or 0)
    yield = yield + min(judanCap, s.affix.judan or 0)
    if s.junSheng >= 3 then yield = yield + 1 end
    yield = max(1, min(s.furnace.yieldCap, yield))

    -- 组合（演出用横幅）
    local combos = {}
    if s.Teff == 0 and s.hasCold and s.hasHot then combos[#combos + 1] = "阴阳调和" end
    if s.junSheng == 4 then combos[#combos + 1] = "君臣相生"
    elseif s.junSheng == 3 then combos[#combos + 1] = "众星拱月" end
    if s.wxKinds == 5 and s.edges.ke == 0 then combos[#combos + 1] = "五行俱全" end
    if s.count == 9 and s.edges.ke == 0 then combos[#combos + 1] = "九宫圆满" end
    if bd.season > 0 then combos[#combos + 1] = "应时" end

    -- 丹纹
    local wen = 0
    if q >= K.WEN_FROM then wen = floor((q - K.WEN_FROM) / 5) + 1 end
    if wen > 0 and s.wxKinds == 5 and s.edges.ke == 0 then wen = wen + 1 end
    if opts.wenPlusOn90 and q >= 90 then wen = wen + 1 end
    wen = min(9, wen)

    local isNew = opts.known ~= nil and not opts.known[p.id]
    local selfMult = (isNew and opts.selfLearnMult) and opts.selfLearnMult or 1
    local exp = 10 * unitPower(p.grade) * (isNew and 5 or 1) * selfMult * tier.mult
    if s.affix.wudao then exp = exp * 1.5 end

    return {
        ok = true, pill = p, quality = q, qNoFire = qNoFire, tier = tier, yield = yield, wen = wen,
        needTribulation = tier.id == "shen", combos = combos, breakdown = bd,
        purity = best.purity, rmin = best.rmin, isNew = isNew,
        toxin = s.affix.jiedu and floor(p.toxin * 0.5) or p.toxin,
        exp = floor(exp + 0.5), fireBand = s.affix.wenhuo and 1.2 or 1.0,
        stats = s,
    }
end

--- 丹劫结算：hits = 挡住的雷数（0~3），perfects = 其中完美的数
--- 每漏一雷品质 -6；完美每次丹纹 +1。品质跌出神品则降为极品
function Alchemy.ApplyTribulation(r, hits, perfects)
    if not r.ok or not r.needTribulation then return r end
    local miss = 3 - hits
    r.quality = max(0, r.quality - miss * 6)
    r.tier = tierOf(r.quality)
    r.wen = min(9, r.wen + perfects)
    r.needTribulation = false
    return r
end

return Alchemy
