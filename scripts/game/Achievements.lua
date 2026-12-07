-- ============================================================================
-- Achievements：40 条成就实时检测、一品全集永久品质+1 与发奖
-- ============================================================================

local AchData = require("data/AchievementsData")
local Pills = require("data/Pills")
local Herbs = require("data/Herbs")
local TravelData = require("data/TravelData")
local Talents = require("game/Talents")

local Achievements = {}

local function countMap(tbl)
    local n = 0
    for _ in pairs(tbl or {}) do n = n + 1 end
    return n
end

local function gradeFullCount(state, grade)
    local total, got = 0, 0
    for _, p in ipairs(Pills.list) do
        if not p.hidden and p.grade == grade then
            total = total + 1
            if state.known[p.id] then got = got + 1 end
        end
    end
    return got, total
end

function Achievements.CheckAll(state)
    state.achievements = state.achievements or {}
    local newly = {}
    local st = state.stats or {}

    local function unlock(id)
        if state.achievements[id] then return end
        local def = AchData.byId[id]
        if not def then return end
        state.achievements[id] = true
        if def.rewardStones then state.stones = state.stones + def.rewardStones end
        if def.rewardDecor then
            state.decorOwned[def.rewardDecor] = true
        end
        newly[#newly + 1] = def
    end

    local brewTotal = st.brewSuccess or 0
    if brewTotal >= 1 then unlock("first_pill") end
    if brewTotal >= 10 then unlock("brew_10") end
    if brewTotal >= 50 then unlock("brew_50") end
    if brewTotal >= 200 then unlock("brew_200") end
    if (st.bestQ or 0) >= 80 then unlock("first_ji") end
    if (st.bestQ or 0) >= 95 and (st.shenCount or 0) >= 1 then unlock("first_shen") end
    if (st.bestWen or 0) >= 5 then unlock("wen_5") end
    if (st.bestWen or 0) >= 9 then unlock("wen_9") end
    if (st.comboYinyang or 0) >= 50 then unlock("combo_yinyang") end
    if (st.comboJunchen or 0) >= 1 then unlock("combo_junchen") end
    if (st.comboWuxing or 0) >= 1 then unlock("combo_wuxing") end
    if (st.comboJiugong or 0) >= 1 then unlock("combo_jiugong") end
    if (st.exploded or 0) >= 1 then unlock("explode_1") end
    if (st.exploded or 0) >= 10 then unlock("explode_10") end

    local failGot = 0
    for _, f in ipairs(Pills.fails) do
        if state.known[f.id] then failGot = failGot + 1 end
    end
    if failGot >= #Pills.fails then unlock("fail_all") end

    if (st.fedCandy or 0) >= 1 then unlock("feed_candy") end
    if (st.catPetCount or 0) >= 20 then unlock("pet_cat_20") end
    if (st.selfLearned or 0) >= 5 then unlock("self_learn_5") end

    local qiGot, qiTotal = 0, 0
    for _, p in ipairs(Pills.list) do
        if p.hidden then
            qiTotal = qiTotal + 1
            if state.known[p.id] then qiGot = qiGot + 1 end
        end
    end
    if qiGot >= qiTotal then unlock("qi_all") end

    local gradeBonusQ = 0
    for g = 1, 6 do
        local got, tot = gradeFullCount(state, g)
        if got >= tot then
            gradeBonusQ = gradeBonusQ + 1
            unlock("grade_" .. g .. "_full")
        end
    end
    state.gradeBonusQ = gradeBonusQ

    if countMap(state.known) >= (#Pills.list + #Pills.fails) then unlock("codex_74") end
    if countMap(state.knownHerbs) >= #Herbs.list then unlock("herbs_all") end
    if (st.spiritHarvested or 0) >= 1 then unlock("spirit_herb") end

    local r = state.player.realm or 1
    if r >= 2 then
        unlock("realm_zhuji")
        if (state.player.pillsEatenTotal or 0) == 0 then unlock("no_pill_zhuji") end
    end
    if r >= 3 then unlock("realm_jindan") end
    if r >= 4 then unlock("realm_yuanying") end
    if r >= 5 then unlock("realm_huashen") end
    if r >= 6 then unlock("realm_dujie") end
    if state.ascended then unlock("ascend_1") end
    if (state.rebirth or 0) >= 1 then unlock("rebirth_1") end
    if (state.furnace or 1) >= 6 then unlock("furnace_6") end
    if (st.ordersDone or 0) >= 10 then unlock("orders_10") end
    if countMap(state.visitedLocs) >= #TravelData.LOCATIONS then unlock("travel_all") end

    local _, allFive = Talents.FengshuiBonus(state, nil)
    if allFive then unlock("fengshui_5") end

    return newly
end

return Achievements
