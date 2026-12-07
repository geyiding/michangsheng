-- ============================================================================
-- Talents & Fengshui：丹道升级、天赋点加点与丹房五行风水汇总
-- ============================================================================

local TalentsData = require("data/TalentsData")
local DecorData = require("data/DecorData")

local Talents = {}

local floor, min = math.floor, math.min

function Talents.TitleForLevel(lv)
    local name = "丹徒"
    for _, t in ipairs(TalentsData.TITLES) do
        if lv >= t.level then name = t.name end
    end
    return name
end

function Talents.SpentPoints(state)
    local sum = 0
    for _, v in pairs(state.talents or {}) do sum = sum + v end
    return sum
end

function Talents.FreePoints(state)
    return (state.danLevel or 1) - 1 - Talents.SpentPoints(state)
end

function Talents.AddExp(state, exp)
    if exp <= 0 then return false end
    local leveled = false
    state.danExp = (state.danExp or 0) + exp
    while state.danLevel < TalentsData.MAX_LEVEL do
        local req = TalentsData.EXP_REQ[state.danLevel]
        if state.danExp >= req then
            state.danExp = state.danExp - req
            state.danLevel = state.danLevel + 1
            leveled = true
        else
            break
        end
    end
    return leveled
end

function Talents.Upgrade(state, nodeId)
    local node = TalentsData.byId[nodeId]
    if not node then return false, "天赋不存在" end
    if Talents.FreePoints(state) <= 0 then return false, "天赋点不足" end
    local cur = (state.talents and state.talents[nodeId]) or 0
    if cur >= node.maxRank then return false, "已满级" end
    if node.req and ((state.talents and state.talents[node.req]) or 0) <= 0 then
        return false, "需先修习前置"
    end
    state.talents[nodeId] = cur + 1
    return true
end

--- 计算丹房陈设的五行统计与风水加成
function Talents.FengshuiBonus(state, junWx)
    local counts = { jin = 0, mu = 0, shui = 0, huo = 0, tu = 0 }
    for _, decorId in pairs(state.decorPlaced or {}) do
        local d = DecorData.byId[decorId]
        if d then counts[d.wx] = (counts[d.wx] or 0) + 1 end
    end
    local allFive = counts.jin >= 1 and counts.mu >= 1 and counts.shui >= 1 and counts.huo >= 1 and counts.tu >= 1
    local qBonus = allFive and 1 or 0
    if junWx and (counts[junWx] or 0) >= 3 then
        qBonus = qBonus + 2
    end
    return qBonus, allFive, counts
end

--- 汇总当前玩家所有天赋、成就、陈设与丹录满集加成的炼丹修正参数
function Talents.GetAlchemyModifiers(state, junWx)
    local t = state.talents or {}
    local fsQ = Talents.FengshuiBonus(state, junWx)
    return {
        bandBonus = (t.fire_1 or 0) * 0.05,
        explodeBonus = (t.fire_2 or 0) * 0.5,
        autoWenhuo = (t.fire_3 or 0) > 0,
        massFireMult = 0.90 + (t.fire_4 or 0) * 0.025,
        tribWindow = (t.fire_5 or 0) > 0 and 0.20 or 0,

        keReduce = (t.peiwu_1 or 0),
        purityReduce = (t.peiwu_2 or 0) * 0.20,
        shengBonus = (t.peiwu_3 or 0) * 0.05,
        judanExtraCap = (t.peiwu_4 or 0) > 0 and 1 or 0,
        showSatisfaction = (t.peiwu_5 or 0) > 0,

        extraQ = (t.danxin_1 or 0) + (state.permanentQ or 0) + (state.gradeBonusQ or 0) + fsQ,
        revealUnknownGrade = (t.danxin_2 or 0) > 0,
        selfLearnMult = (t.danxin_3 or 0) > 0 and 1.5 or 1.0,
        extraTrialCount = (t.danxin_4 or 0) > 0 and 2 or 0,
        wenPlusOn90 = (t.danxin_5 or 0) > 0,
    }
end

return Talents
