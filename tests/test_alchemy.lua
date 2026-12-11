-- ============================================================================
-- 炼丹规则 / 数据一致性测试（纯 Lua）
-- 运行：python3 tests/run_lua.py tests/test_alchemy.lua
-- ============================================================================

local Defs = require("data/Defs")
local Herbs = require("data/Herbs")
local Pills = require("data/Pills")
local Std = require("data/StdLayouts")
local Alchemy = require("game/Alchemy")

local passed, failed = 0, 0
local function check(cond, msg)
    if cond then passed = passed + 1 else failed = failed + 1; print("✗ " .. msg) end
end

-- 1) 药材表结构：每品 8 味，君效/臣效各覆盖 8 种药性，寒热分布固定，五行齐全
local TEMPS = { -2, -1, -1, 0, 0, 1, 1, 2 }
for g = 1, 6 do
    local list = Herbs.byGrade[g]
    check(#list == 8, g .. "品药材不是 8 味")
    local jun, chen, wx, temps = {}, {}, {}, {}
    for _, h in ipairs(list) do
        check(Defs.PROP[h.jun] ~= nil and Defs.PROP[h.chen] ~= nil, h.name .. " 药性 id 错误")
        check(h.jun ~= h.chen, h.name .. " 君效与臣效相同")
        check(Defs.WX[h.wx] ~= nil, h.name .. " 五行错误")
        check(h.shi == nil or Defs.AFFIX[h.shi] ~= nil, h.name .. " 使效 id 错误")
        jun[h.jun] = true; chen[h.chen] = true; wx[h.wx] = true
        temps[#temps + 1] = h.temp
    end
    local nj, nc, nw = 0, 0, 0
    for _ in pairs(jun) do nj = nj + 1 end
    for _ in pairs(chen) do nc = nc + 1 end
    for _ in pairs(wx) do nw = nw + 1 end
    check(nj == 8 and nc == 8, g .. "品君效/臣效没有覆盖 8 种药性")
    check(nw == 5, g .. "品五行不全")
    table.sort(temps)
    local same = true
    for i = 1, 8 do if temps[i] ~= TEMPS[i] then same = false end end
    check(same, g .. "品寒热分布不是 {-2,-1,-1,0,0,1,1,2}")
end

-- 2) 丹方表：字段合法；每个君药性在每品都有君药
local seen = {}
for _, p in ipairs(Pills.list) do
    check(not seen[p.id], "丹药 id 重复: " .. p.id)
    seen[p.id] = true
    check(Defs.PROP[p.jun] ~= nil, p.name .. " 君药性错误")
    for _, n in ipairs(p.need) do
        check(Defs.PROP[n[1]] ~= nil and n[2] >= 1, p.name .. " 臣药需求错误")
    end
    check(p.cond == nil or Alchemy.CONDS[p.cond] ~= nil, p.name .. " 条件 id 错误")
    check(#p.desc > 0 and #p.desc <= 60, p.name .. " 描述为空或过长")
end
local count = { 0, 0, 0, 0, 0, 0 }
for _, p in ipairs(Pills.list) do if not p.hidden then count[p.grade] = count[p.grade] + 1 end end
for g = 1, 6 do check(count[g] == 10, g .. "品常规丹不是 10 种") end

-- 3) 可解性：每个丹方的标准摆法在「炉品 = 丹品、火候 20」下能炼出该丹且 ≥ 中品
for _, p in ipairs(Pills.list) do
    local s = Std[p.id]
    check(s ~= nil, p.name .. " 缺少标准摆法")
    if s then
        local season = (p.cond == "summer" and "huo") or (p.cond == "winter" and "shui") or nil
        local r = Alchemy.Evaluate(s.grid, { furnace = s.furnace, fire = 20, season = season })
        check(r.ok and r.pill.id == p.id, p.name .. " 标准摆法炼不出（得到 " .. tostring(r.pill and r.pill.name or r.err) .. "）")
        if r.ok then
            check(r.quality >= 40, p.name .. " 标准摆法低于中品")
            for c, id in pairs(s.grid) do
                check(Herbs.byId[id].grade <= p.grade, p.name .. " 标准摆法用了高于丹品的药材")
                check(c >= 1 and c <= 9, p.name .. " 格子越界")
            end
        end
    end
end

-- 4) 新手第一炉：黄精为君，甘草、黄精为臣 → 聚气丹，且无相克
do
    local r = Alchemy.Evaluate({ [5] = "huangjing", [2] = "gancao", [8] = "huangjing" }, { furnace = 1, fire = 18, known = {} })
    check(r.ok and r.pill.id == "juqi", "新手第一炉不是聚气丹")
    check(r.isNew, "首次炼出没有标记新丹方")
    check(r.stats.edges.ke == 0, "新手第一炉出现相克")
    check(r.tier.id == "shang" or r.tier.id == "zhong", "新手第一炉品质不在中/上品")
end

-- 5) 七种废丹都能触发
local function failOf(grid, opts)
    local r = Alchemy.Evaluate(grid, opts)
    return r.fail
end
check(failOf({ [5] = "shengjiang", [2] = "shengjiang", [8] = "danggui" }, { furnace = 1, fire = 20 }) == "hot", "焦丹没触发")
check(failOf({ [5] = "huanglian", [2] = "huanglian", [8] = "bohe" }, { furnace = 1, fire = 20 }) == "cold", "寒丹没触发")
check(failOf({ [5] = "huangjing", [2] = "danggui", [8] = "danggui" }, { furnace = 1, fire = 20 }) == "ke", "毒丹没触发（两味木药克土君）")
-- 枸杞（水）挨着黄精（土）被克，药力 0.75 < 1 → 聚灵丹药力不足
check(failOf({ [5] = "huangjing", [2] = "gouqi", [8] = "huangjing" }, { furnace = 1, fire = 20 }) == "weak", "残丹没触发")
check(failOf({ [5] = "huangjing", [2] = "bohe" }, { furnace = 1, fire = 20 }) == "mixed", "浊丹没触发")
check(failOf({ [5] = "huangjing", [2] = "gancao", [8] = "huangjing" }, { furnace = 1, fireResult = "explode" }) == "explode", "炸炉没触发")
check(failOf({ [5] = "huangjing", [2] = "gancao", [8] = "huangjing" }, { furnace = 1, fire = 3 }) == "raw", "生丹没触发")

-- 6) 锁格 / 炉品不足 / 无君药
check(Alchemy.Evaluate({ [5] = "huangjing", [1] = "gancao" }, { furnace = 1 }).err ~= nil, "一品炉角格没有锁住")
check(Alchemy.Evaluate({ [5] = "fuling", [2] = "chixueteng", [8] = "heshouwu" }, { furnace = 1 }).err == "furnace_low", "炉品不足没拦住")
check(Alchemy.Evaluate({ [2] = "gancao" }, { furnace = 1 }).err == "no_jun", "无君药没拦住")

-- 7) 品质上限：完美火候 + 高炉品 + 应时 + 灵韵 能到神品，丹劫失手会掉回极品
do
    -- 九叶芝(木)为君；千年参(土)被君克，靠角上赤血藤(火生土)补回；雪莲(水)生君；两角金药生雪莲并配平寒热
    local grid = { [5] = "jiuyezhi", [2] = "qiannianshen", [8] = "xuelian",
        [1] = "chixueteng", [7] = "mahuang", [9] = "bohe" }
    local r = Alchemy.Evaluate(grid, { furnace = 6, fire = 30, season = "mu" })
    check(r.ok and r.pill.id == "xuanling", "神品样例没炼出玄灵丹: " .. tostring(r.pill and r.pill.name or r.err))
    if r.ok then
        check(r.quality <= 100, "品质超过 100")
        print(string.format("  神品样例：%s Q=%d %s 纹%d ×%d [%s]", r.pill.name, r.quality, r.tier.name, r.wen, r.yield,
            table.concat(r.combos, "/")))
        if r.needTribulation then
            local wen0 = r.wen
            Alchemy.ApplyTribulation(r, 3, 2)
            check(r.wen == math.min(9, wen0 + 2), "丹劫完美没加丹纹")
        end
    end
    local r2 = Alchemy.Evaluate(grid, { furnace = 6, fire = 30, season = "mu" })
    if r2.needTribulation then
        Alchemy.ApplyTribulation(r2, 0, 0)
        check(r2.tier.id ~= "shen", "丹劫全漏仍是神品")
    end
end

-- 8) 同一盘面结果稳定（无随机）
do
    local g = Std.zhuji.grid
    local a = Alchemy.Evaluate(g, { furnace = 2, fire = 22 })
    local b = Alchemy.Evaluate(g, { furnace = 2, fire = 22 })
    check(a.quality == b.quality and a.yield == b.yield, "同一盘面结果不稳定")
end

-- 9) 诊断：能指出缺哪味药力，且倍率与需求口径正确
do
    local d = Alchemy.Diagnose({ [5] = "huangjing", [2] = "gancao" }, { furnace = 1 })
    check(d.junOk and d.pill and d.pill.id == "juqi", "诊断应定位到聚气丹")
    check(d.lacking.guben ~= nil, "诊断应指出固本缺口")
    check(d.needs.qingxin == 1 and d.needs.guben == 1, "诊断需求应等于丹方需求")
    check(d.power.qingxin == 1, "诊断应给出当前药力")
    check(d.failReason and d.failReason:find("固本缺"), "失败原因应含缺口：" .. tostring(d.failReason))

    local ok = Alchemy.Diagnose({ [5] = "huangjing", [2] = "gancao", [8] = "huangjing" }, { furnace = 1 })
    check(ok.failReason == nil, "成丹时不应有失败原因")

    local empty = Alchemy.Diagnose({}, { furnace = 1 })
    check(empty.noJun and empty.failReason == "中宫未置君药", "空盘应提示缺君药")

    local hot = Alchemy.Diagnose({ [5] = "shengjiang", [2] = "huangjing" }, { furnace = 1 })
    check(hot.edges and #hot.edges >= 1, "诊断应返回生克连线")
end

-- 10) 标准摆法品质分布（打印，便于调数值）
local dist = {}
for _, p in ipairs(Pills.list) do
    local s = Std[p.id]
    dist[s.tier] = (dist[s.tier] or 0) + 1
end
local parts = {}
for _, t in ipairs(Defs.TIERS) do parts[#parts + 1] = t.name .. " " .. (dist[t.name] or 0) end
print("  标准摆法品质分布（火候 20）：" .. table.concat(parts, " / "))

print(string.format("test_alchemy: %d 通过, %d 失败", passed, failed))
if failed > 0 then error("test_alchemy 失败") end
