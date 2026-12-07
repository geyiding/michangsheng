-- ============================================================================
-- 生成每个丹方的「标准丹方」摆法（玩家拿到丹方卷轴时看到的参考摆法）
--   对每个丹药：炉品 = 丹品，只用 ≤ 丹品的药材，君药固定为同品对应药材
--   目标：能炼出该丹且 ≥ 中品（火候按 20 分估）→ 用料尽量少、尽量省钱
--   （标准丹方故意只是「够用」，把五行排布、调和、冲神品的优化空间留给玩家）
--   结果写入 scripts/data/StdLayouts.lua，同时是 tests/test_alchemy.lua 的可解性证明
-- 运行：python3 tests/run_lua.py devtools/gen_layouts.lua
-- ============================================================================

local Defs = require("data/Defs")
local Herbs = require("data/Herbs")
local Pills = require("data/Pills")
local Alchemy = require("game/Alchemy")

math.randomseed(20261207)

local FIRE = 20
local avgPrice = {}
for g = 1, 6 do
    local s = 0
    for _, h in ipairs(Herbs.byGrade[g]) do s = s + h.price end
    avgPrice[g] = s / #Herbs.byGrade[g]
end

-- 奇丹的手工起点（条件苛刻，随机搜索难以命中）
local MANUAL = {
    -- 五行俱全且无相克：金君，水臣在上、土臣在下，木角挨水、火角挨土
    wuxinggy = { [5] = "zijinteng", [2] = "xuelian", [8] = "dilonggen", [1] = "danggui", [7] = "shengjiang" },
    -- 四臣皆火（火生土），四角用寒性金药压住寒热
    -- 大寒 + 大热同炉且寒热归零：大热药放角上，不挨着金性君药
    yinyang = { [5] = "shihu", [6] = "heshouwu", [7] = "shengjiang", [8] = "danggui", [9] = "huanglian" },
    -- 九宫填满且无一相克：土君，甘草铺角
    jiugong = { [1] = "gancao", [2] = "gancao", [3] = "gancao", [4] = "longlinguo", [5] = "zifulinggen",
        [6] = "qiannianshen", [7] = "gancao", [8] = "chixueteng", [9] = "gancao" },
    junchen = { [5] = "dilonggen", [2] = "huolingguo", [4] = "chixueteng", [6] = "xuelingzhi", [8] = "chixueteng",
        [1] = "tiegucao", [3] = "tiegucao", [7] = "bohe", [9] = "shihu" },
}

local function seasonFor(p)
    if p.cond == "summer" then return "huo" end
    if p.cond == "winter" then return "shui" end
    return nil
end

local function cost(grid, p)
    local c, n = 0, 0
    for i = 1, 9 do
        if grid[i] and i ~= 5 then
            c = c + Herbs.byId[grid[i]].price / avgPrice[p.grade]
            n = n + 1
        end
    end
    return c, n
end

--- 目标函数：成功 ≥1000；失败按「离成功多近」给分，便于搜索爬坡
local function success(r, p) return r and r.ok and r.pill and r.pill.id == p.id end

local function objective(grid, p, furnace)
    local r = Alchemy.Evaluate(grid, { furnace = furnace, fire = FIRE, season = seasonFor(p) })
    if r.ok and r.pill.id == p.id then
        local c, n = cost(grid, p)
        local okTier = r.quality >= 40 and 0 or -300
        return 1000 + okTier + r.quality * 0.5 - c * 4 - n * 6, r
    end
    local s = r.stats
    if not s then return -3000, r end
    local u = Defs.POWER[p.grade]
    local sc = -1000
    for _, n in ipairs(p.need) do sc = sc + 40 * math.min(1, (s.power[n[1]] or 0) / (n[2] * u)) end
    sc = sc - 15 * math.max(0, math.abs(s.T) - 2) - 30 * math.max(0, (s.junKe or 0) - 1)
    return sc, r
end

local function copy(g)
    local t = {}
    for k, v in pairs(g) do t[k] = v end
    return t
end

local function junHerb(p)
    for _, h in ipairs(Herbs.byGrade[p.grade]) do
        if h.jun == p.jun then return h end
    end
    error("没有君药: " .. p.id)
end

--- 第一步：枚举四个臣位（候选 = 各需求药性的同品/低一品提供者 + 空），四角贪心补
local function enumerate(p, furnace, allCands)
    local jun = junHerb(p)
    local chenC = { false }
    for _, n in ipairs(p.need) do
        for _, h in ipairs(Herbs.list) do
            if h.chen == n[1] and (h.grade == p.grade or h.grade == p.grade - 1) then chenC[#chenC + 1] = h.id end
        end
    end
    local open = {}
    for _, c in ipairs(Defs.FURNACE[furnace].cells) do open[c] = true end
    local corners = {}
    for _, c in ipairs(Defs.CELL_ZUO) do if open[c] then corners[#corners + 1] = c end end

    local best, bestScore, bestR = nil, -math.huge, nil
    local nC = #chenC
    for a = 1, nC do for b = 1, nC do for c = 1, nC do for d = 1, nC do
        local grid = { [5] = jun.id }
        grid[2] = chenC[a] or nil
        grid[4] = chenC[b] or nil
        grid[6] = chenC[c] or nil
        grid[8] = chenC[d] or nil
        local sc, r = objective(grid, p, furnace)
        -- 四角贪心两轮
        if #corners > 0 and sc < 1200 then
            for _ = 1, 2 do
                for _, cc in ipairs(corners) do
                    local keep, keepSc, keepR = grid[cc], sc, r
                    for _, id in ipairs(allCands) do
                        grid[cc] = id or nil
                        local s2, r2 = objective(grid, p, furnace)
                        if s2 > keepSc then keep, keepSc, keepR = grid[cc], s2, r2 end
                    end
                    grid[cc], sc, r = keep, keepSc, keepR
                end
            end
        end
        if sc > bestScore then best, bestScore, bestR = copy(grid), sc, r end
    end end end end
    return best, bestScore, bestR
end

--- 第二步：从最好的解出发做随机爬山（换药 / 交换两格），进一步省料提品
local function polish(p, furnace, start, allCands)
    local open = {}
    for _, c in ipairs(Defs.FURNACE[furnace].cells) do
        if c ~= 5 then open[#open + 1] = c end
    end
    local cur = copy(start)
    local curScore, curR = objective(cur, p, furnace)
    local best, bestScore, bestR = copy(cur), curScore, curR
    for _ = 1, 2500 do
        local nxt = copy(cur)
        if math.random() < 0.25 then
            local a, b = open[math.random(#open)], open[math.random(#open)]
            nxt[a], nxt[b] = nxt[b], nxt[a]
        else
            local c = open[math.random(#open)]
            nxt[c] = allCands[math.random(#allCands)] or nil
        end
        local sc, r = objective(nxt, p, furnace)
        if sc > curScore or (sc == curScore and math.random() < 0.3) then
            cur, curScore, curR = nxt, sc, r
            if sc > bestScore then best, bestScore, bestR = copy(nxt), sc, r end
        end
    end
    return best, bestScore, bestR
end

local lines = {
    "-- ============================================================================",
    "-- StdLayouts：标准丹方摆法（自动生成，勿手改）",
    "--   生成：python3 tests/run_lua.py devtools/gen_layouts.lua",
    "--   furnace = 所需炉品；q / tier / yield 为火候 20 分时的参考结果",
    "-- ============================================================================",
    "",
    "return {",
}
local failed = 0
for _, p in ipairs(Pills.list) do
    local furnace = p.grade
    local allCands = { false }
    for _, h in ipairs(Herbs.list) do
        if h.grade <= p.grade then allCands[#allCands + 1] = h.id end
    end
    local grid, score, r
    if MANUAL[p.id] then
        grid = MANUAL[p.id]
        score, r = objective(grid, p, furnace)
    else
        grid, score, r = enumerate(p, furnace, allCands)
    end
    if success(r, p) then
        local g2, s2, r2 = polish(p, furnace, grid, allCands)
        if s2 > score and success(r2, p) then grid, score, r = g2, s2, r2 end
    end
    if not grid or not success(r, p) then
        failed = failed + 1
        print(string.format("✗ %s（%s）找不到可行摆法 score=%.1f", p.name, p.id, score))
    else
        local cells, names = {}, {}
        for c = 1, 9 do
            if grid[c] then
                cells[#cells + 1] = string.format("[%d] = %q", c, grid[c])
                names[#names + 1] = c .. Herbs.byId[grid[c]].name
            end
        end
        lines[#lines + 1] = string.format("    %s = { furnace = %d, q = %d, tier = %q, yield = %d, grid = { %s } },",
            p.id, furnace, r.quality, r.tier.name, r.yield, table.concat(cells, ", "))
        print(string.format("✓ %-6s %d品 Q=%3d %s ×%d  %s  %s", p.name, p.grade, r.quality, r.tier.name, r.yield,
            table.concat(names, " "), table.concat(r.combos, "/")))
    end
end
lines[#lines + 1] = "}"
lines[#lines + 1] = ""

if failed > 0 then
    error("有 " .. failed .. " 个丹方不可解，请调整数据")
end
local f = assert(io.open("scripts/data/StdLayouts.lua", "w"))
f:write(table.concat(lines, "\n"))
f:close()
print("已写入 scripts/data/StdLayouts.lua")
