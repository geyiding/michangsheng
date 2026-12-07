-- ============================================================================
-- Travel：8 处历练地点、事件卡生成与二选一判定
-- ============================================================================

local TravelData = require("data/TravelData")
local Herbs = require("data/Herbs")
local Calendar = require("game/Calendar")

local Travel = {}

local floor, min, max = math.floor, math.min, math.max

function Travel.IsUnlocked(state, locId)
    local loc = TravelData.byId[locId]
    if not loc then return false end
    local p = state.player
    if p.realm > loc.reqRealm then return true end
    if p.realm == loc.reqRealm and p.stage >= loc.reqStage then return true end
    return false
end

--- 开始历练（生成 3~5 张事件卡）
function Travel.Start(state, locId, rng, onNewTerm)
    local loc = TravelData.byId[locId]
    if not loc then return false, "地点不存在" end
    if not Travel.IsUnlocked(state, locId) then return false, "境界未达标" end
    if state.player.attr.qixue <= 0 then return false, "气血不足" end

    local rfn = rng or math.random
    local nCards = 3 + floor(rfn() * 3) -- 3..5 张
    local cards = {}
    for i = 1, nCards do
        local pool = TravelData.EVENTS
        local pick = pool[1 + floor(rfn() * (#pool - 1))]
        -- 第 3 张以上才有小概率出奇遇「古炉遗灰」
        if i == nCards and rfn() < 0.12 then
            pick = pool[#pool]
        end
        cards[i] = pick
    end

    state.visitedLocs[locId] = true
    Calendar.AdvanceDays(state, 15, true, onNewTerm)

    return true, {
        locId = locId,
        loc = loc,
        cards = cards,
        idx = 1,
        loot = { herbs = {}, frags = {}, mats = {}, stones = 0, extraQ = 0 },
        finished = false,
        defeated = false,
        lastLog = "",
    }
end

local function addLoot(loot, tbl, key, n)
    tbl[key] = (tbl[key] or 0) + (n or 1)
end

--- 选择事件卡选项 ("a" / "b")
function Travel.Choose(state, session, choice, rng)
    if session.finished then return nil end
    local ev = session.cards[session.idx]
    local loc = session.loc
    local p = state.player
    local rfn = rng or math.random
    local loot = session.loot

    -- 伤害按体魄减伤 5%/点（最多减 70%）
    local red = min(0.70, (p.attr.tipo or 0) * 0.05)
    local dmg = max(1, floor(loc.dmg * (1 - red) + 0.5))

    local hPick = loc.herbs[1 + floor(rfn() * #loc.herbs)]
    local fPick = loc.frags[1 + floor(rfn() * #loc.frags)]
    local matKey = "lucai_" .. loc.matGrade
    local msg = ""

    if ev.id == "herb_patch" then
        if choice == "a" then
            addLoot(loot, loot.herbs, hPick, 1)
            msg = "采得" .. Herbs.byId[hPick].name
        else
            addLoot(loot, loot.herbs, hPick, 2)
            p.attr.qixue = max(0, p.attr.qixue - dmg)
            msg = "掘得二株，微损气血"
        end
    elseif ev.id == "old_farmer" then
        if choice == "a" and state.stones >= 20 then
            state.stones = state.stones - 20
            addLoot(loot, loot.frags, fPick, 1)
            msg = "换得丹方残页"
        else
            addLoot(loot, loot.herbs, hPick, 1)
            msg = "药农相赠草药"
        end
    elseif ev.id == "rabbit" then
        if choice == "a" then
            addLoot(loot, loot.herbs, hPick, 2)
            msg = "追回灵草两株"
        else
            addLoot(loot, loot.mats, matKey, 1)
            msg = "寻得炉材一枚"
        end
    elseif ev.id == "trap_hazard" then
        if choice == "a" then
            -- 神识/心境高可免伤
            if (p.attr.shenshi + p.attr.xinjing) * 0.05 + 0.35 < rfn() then
                p.attr.qixue = max(0, p.attr.qixue - floor(dmg * 1.4))
                msg = "受了些震伤"
            else
                msg = "灵巧化解险境"
            end
            addLoot(loot, loot.mats, matKey, 1)
            loot.stones = loot.stones + loc.matGrade * 25
        else
            addLoot(loot, loot.herbs, hPick, 1)
            msg = "绕路采得一草"
        end
    elseif ev.id == "rest_spring" then
        if choice == "a" then
            local heal = floor(p.attr.qixueMax * 0.30)
            p.attr.qixue = min(p.attr.qixueMax, p.attr.qixue + heal)
            msg = "气血恢复" .. heal
        else
            addLoot(loot, loot.herbs, hPick, 2)
            msg = "洗净灵草两株"
        end
    elseif ev.id == "ancient_ash" then
        if choice == "a" then
            if not state.flags.laojunAsh then
                state.flags.laojunAsh = true
                loot.extraQ = 1
                msg = "得老君炉灰：品质+1"
            else
                loot.stones = loot.stones + 100
                msg = "得古铜灵石百枚"
            end
        else
            addLoot(loot, loot.frags, fPick, 2)
            msg = "拾得残页两枚"
        end
    end

    -- 气血归零判定（免死丹优先生效，否则提前返回并减半收获）
    if p.attr.qixue <= 0 then
        if (p.reviveCount or 0) > 0 then
            p.reviveCount = p.reviveCount - 1
            p.attr.qixue = floor(p.attr.qixueMax * 0.5)
            msg = msg .. "（护命丹显灵）"
        else
            session.defeated = true
            session.finished = true
            for k, v in pairs(loot.herbs) do loot.herbs[k] = max(0, floor(v * 0.5)) end
            for k, v in pairs(loot.frags) do loot.frags[k] = max(0, floor(v * 0.5)) end
            loot.stones = floor(loot.stones * 0.5)
            p.attr.qixue = max(1, floor(p.attr.qixueMax * 0.2))
            session.lastLog = "气血耗尽，减半归来"
            Travel.ApplyLoot(state, loot)
            return session.lastLog
        end
    end

    session.lastLog = msg
    if session.idx < #session.cards then
        session.idx = session.idx + 1
    else
        session.finished = true
        Travel.ApplyLoot(state, loot)
    end
    return msg
end

function Travel.ApplyLoot(state, loot)
    for k, v in pairs(loot.herbs) do
        if v > 0 then
            state.herbs[k] = (state.herbs[k] or 0) + v
            state.knownHerbs[k] = true
        end
    end
    for k, v in pairs(loot.frags) do
        if v > 0 then state.fragments[k] = (state.fragments[k] or 0) + v end
    end
    for k, v in pairs(loot.mats) do
        if v > 0 then state.mats[k] = (state.mats[k] or 0) + v end
    end
    state.stones = state.stones + (loot.stones or 0)
    state.permanentQ = (state.permanentQ or 0) + (loot.extraQ or 0)
end

return Travel
