-- ============================================================================
-- Cultivation：修为曲线、服丹（耐药+丹毒）、打坐、闭关、突破、飞升与轮回
-- ============================================================================

local Defs = require("data/Defs")
local Pills = require("data/Pills")
local Calendar = require("game/Calendar")

local Cultivation = {}

local floor, min, max = math.floor, math.min, math.max

-- 每层基础修为 B（§9.3）：每层所需 = B * (1 + 0.5 * (stage - 1))
Cultivation.BASE_REQ = { 160, 3600, 24000, 145000, 800000, 25000000 }
-- 突破基础成功率
Cultivation.BASE_RATE = { 0.70, 0.50, 0.45, 0.40, 0.35, 0.30 }

function Cultivation.ReqCult(realm, stage)
    local b = Cultivation.BASE_REQ[realm or 1] or 25000000
    return floor(b * (1 + 0.5 * ((stage or 1) - 1)))
end

function Cultivation.RealmText(player)
    local r = Defs.REALMS[player.realm]
    if not r then return "飞升真仙" end
    if player.realm == 6 then return r.name end
    return string.format("%s·%d层", r.name, player.stage)
end

function Cultivation.TierOfQuality(q)
    local tier = Defs.TIERS[1]
    for _, t in ipairs(Defs.TIERS) do
        if q >= t.min then tier = t end
    end
    return tier
end

--- 前世福泽修为加成（每次轮回 +10%，上限 +50%）
function Cultivation.RebirthMult(state)
    return 1 + min(0.5, (state.rebirth or 0) * 0.10)
end

--- 耐药系数：同一种丹在当前大境界第 n 次服用 = 0.85^(n-1)，最低 0.2
function Cultivation.ResistFactor(state, pillId)
    local n = (state.player.resist and state.player.resist[pillId]) or 0
    return max(0.2, 0.85 ^ n)
end

--- 丹毒是否超标影响修炼
function Cultivation.DanduPenalty(state)
    return (state.player.dandu or 0) >= 60 and 0.70 or 1.0
end

--- 修为获取（应用丹毒惩罚与前世福泽）
function Cultivation.AddCult(state, amount)
    if amount <= 0 then return 0 end
    local p = state.player
    local gain = floor(amount * Cultivation.DanduPenalty(state) * Cultivation.RebirthMult(state) + 0.5)
    p.cult = p.cult + gain
    return gain
end

--- 服丹结算：返回 ok, info/reason
function Cultivation.ConsumePill(state, pillId, quality)
    local pill = Pills.byId[pillId]
    if not pill or pill.fail then return false, "不可服用废丹" end
    local p = state.player
    local ef = pill.effect or {}
    local toxinAdd = pill.toxin or 0

    -- 如果是突破丹，提示走突破页面服用（但也可记为突破丹药效，此处限制为专丹专用）
    if ef.breakthrough then
        return false, "请在突破界面服用"
    end

    if toxinAdd > 0 and p.dandu >= (p.toxinCap or 100) then
        return false, "丹毒已满，请先清心"
    end

    local tier = Cultivation.TierOfQuality(quality or 50)
    local resFactor = Cultivation.ResistFactor(state, pillId)
    local scale = tier.mult * resFactor

    local logs = {}
    p.pillsEatenTotal = (p.pillsEatenTotal or 0) + 1
    p.resist[pillId] = (p.resist[pillId] or 0) + 1

    if ef.xiuwei then
        local g = Cultivation.AddCult(state, ef.xiuwei * scale)
        logs[#logs + 1] = "修为+" .. g
    end
    if ef.genji then
        local v = max(1, floor(ef.genji * tier.mult + 0.5))
        p.attr.genji = p.attr.genji + v
        logs[#logs + 1] = "根基+" .. v
    end
    if ef.shenshi then
        local v = max(1, floor(ef.shenshi * tier.mult + 0.5))
        p.attr.shenshi = p.attr.shenshi + v
        logs[#logs + 1] = "神识+" .. v
    end
    if ef.wuxing then
        local v = max(1, floor(ef.wuxing * tier.mult + 0.5))
        p.attr.wuxing = p.attr.wuxing + v
        logs[#logs + 1] = "悟性+" .. v
    end
    if ef.xinjing then
        local v = max(1, floor(ef.xinjing * tier.mult + 0.5))
        p.attr.xinjing = p.attr.xinjing + v
        logs[#logs + 1] = "心境+" .. v
    end
    if ef.tipo then
        local v = max(1, floor(ef.tipo * tier.mult + 0.5))
        p.attr.tipo = p.attr.tipo + v
        logs[#logs + 1] = "体魄+" .. v
    end
    if ef.qixueMax then
        local v = max(10, floor(ef.qixueMax * tier.mult + 0.5))
        p.attr.qixueMax = p.attr.qixueMax + v
        p.attr.qixue = min(p.attr.qixueMax, p.attr.qixue + v)
        logs[#logs + 1] = "气血上限+" .. v
    end
    if ef.qixue then
        local v = max(10, floor(ef.qixue * tier.mult + 0.5))
        p.attr.qixue = min(p.attr.qixueMax, p.attr.qixue + v)
        logs[#logs + 1] = "气血+" .. v
    end
    if ef.shouyuan then
        local v = max(1, floor(ef.shouyuan * tier.mult + 0.5))
        p.lifespan = p.lifespan + v
        logs[#logs + 1] = "寿元+" .. v
    end
    if ef.toxinCap then
        p.toxinCap = (p.toxinCap or 100) + ef.toxinCap
        logs[#logs + 1] = "毒限+" .. ef.toxinCap
    end
    if ef.dandu then
        p.dandu = max(0, p.dandu + ef.dandu)
        logs[#logs + 1] = "丹毒" .. ef.dandu
    end
    if ef.bottleneck then
        p.bottleneckBonus = (p.bottleneckBonus or 0) + floor(ef.bottleneck * tier.mult + 0.5)
        logs[#logs + 1] = "破障+" .. ef.bottleneck .. "%"
    end
    if ef.revive then
        p.reviveCount = (p.reviveCount or 0) + ef.revive
        logs[#logs + 1] = "免死+" .. ef.revive
    end
    if ef.catFavor then
        state.cat.favor = (state.cat.favor or 0) + ef.catFavor
        logs[#logs + 1] = "阿橘好感+" .. ef.catFavor
    end

    if toxinAdd > 0 then
        p.dandu = min(p.toxinCap or 100, p.dandu + toxinAdd)
    end

    return true, table.concat(logs, " ")
end

--- 在线/离线打坐速率（修为/分钟）
function Cultivation.MeditatePerMin(state)
    local realm = state.player.realm or 1
    return 10 * (6 ^ (realm - 1))
end

--- 格式化离线时长短文案
function Cultivation.FormatOfflineDuration(seconds)
    local mins = max(1, floor((seconds or 0) / 60))
    if mins < 60 then return mins .. "分钟" end
    return floor(mins / 60) .. "小时"
end

--- 打坐结算（seconds 在线每秒；offline 为 true 时最多 8 小时 50% 效率，且单次离线封顶当前层需求×1.2）
function Cultivation.Meditate(state, seconds, offline)
    if offline then
        seconds = min(8 * 3600, max(0, seconds or 0)) * 0.5
    end
    local mins = seconds / 60
    local raw = Cultivation.MeditatePerMin(state) * mins
    if raw <= 0 then return 0 end
    local p = state.player
    local gain = raw * Cultivation.DanduPenalty(state) * Cultivation.RebirthMult(state)
    if offline then
        local cap = max(60, floor(Cultivation.ReqCult(p.realm, p.stage) * 1.2))
        local wholeGain = min(cap, floor(gain + 0.5))
        if wholeGain > 0 then
            p.cult = p.cult + wholeGain
            return wholeGain
        end
        return 0
    end
    p.meditateAcc = (p.meditateAcc or 0) + gain
    local whole = floor(p.meditateAcc)
    if whole >= 1 then
        p.meditateAcc = p.meditateAcc - whole
        p.cult = p.cult + whole
        return whole
    end
    return 0
end

--- 闭关（1 / 3 / 10 年）：推进时间、修为 = 打坐速率 * 时长 * 1.5、丹毒每年 -20
function Cultivation.Retreat(state, years, onNewTerm)
    years = max(1, floor(years or 1))
    local p = state.player
    -- 假定闭关 1 年等效 30 分钟打坐强度 * 1.5，保证缺丹时能推进又不取代炼丹
    local gain = floor(Cultivation.MeditatePerMin(state) * 30 * years * 1.5 + 0.5)
    local actual = Cultivation.AddCult(state, gain)
    p.dandu = max(0, p.dandu - years * 20)
    Calendar.AdvanceDays(state, years * 360, true, onNewTerm)
    return actual
end

--- 当前境界所需突破丹 id
function Cultivation.NeededBreakPill(realm)
    local map = {
        [1] = "zhuji",
        [2] = "ningjin",
        [3] = "huaying",
        [4] = "huashen",
        [5] = "dujie",
    }
    return map[realm]
end

--- 计算突破成功率（0~1）
function Cultivation.BreakRate(state, pillQuality)
    local p = state.player
    local r = Defs.REALMS[p.realm]
    if not r then return 0 end
    local pity = (p.breakPity or 0) / 100
    local boost = (p.breakBoost or 0) / 100
    -- 小境界（同大境界内层数提升）
    if p.stage < r.stages then
        -- 练气 3 层首次新手必成
        if p.realm == 1 and p.stage == 3 and not (state.flags and state.flags.firstBreakDone) then
            return 1.0
        end
        local base = 0.85
        if p.realm == 1 and (p.stage == 3 or p.stage == 6) then
            base = 0.65 + (p.bottleneckBonus or 0) / 100
        end
        return min(1.0, base + p.attr.genji * 0.02 + p.attr.xinjing * 0.03 + pity + boost)
    end
    -- 大境界突破
    local base = Cultivation.BASE_RATE[p.realm] or 0.30
    local bonus = p.attr.genji * 0.03 + p.attr.xinjing * 0.05 + pity + boost
    if pillQuality then
        if pillQuality >= 95 then return 1.0 end
        if pillQuality >= 80 then bonus = bonus + 0.20
        elseif pillQuality >= 60 then bonus = bonus + 0.10 end
    end
    return min(1.0, base + bonus)
end

--- 突破前信息预览（成功率、成功收益、失败惩罚、提示）
function Cultivation.PreviewBreak(state, pillQuality)
    local p = state.player
    local r = Defs.REALMS[p.realm]
    local req = Cultivation.ReqCult(p.realm, p.stage)
    local major = r and (p.stage >= r.stages) or false
    local needPillId = major and Cultivation.NeededBreakPill(p.realm) or nil
    local needPill = needPillId and Pills.byId[needPillId] or nil
    local hasPill = (not major) or (p.realm >= 6) or (pillQuality ~= nil)
    local ratePct = floor(Cultivation.BreakRate(state, pillQuality) * 100 + 0.5)

    local targetText = "飞升真仙"
    local gainText = "渡劫飞升，证长生道"
    if r then
        if not major then
            targetText = string.format("%s·%d层", r.name, p.stage + 1)
            gainText = "气血上限+15"
        elseif p.realm < 6 then
            local nr = Defs.REALMS[p.realm + 1]
            targetText = string.format("%s·1层", nr.name)
            gainText = string.format("寿元→%d岁 气血+%d", nr.lifespan, (p.realm + 1) * 100)
        end
    end

    local lostCult = min(p.cult or 0, max(1, floor(req * 0.30)))
    local lostLife = major and (10 * (p.realm or 1)) or 5
    local lossText = string.format("修为-%s · 寿元-%d年", tostring(lostCult), lostLife)

    local boostTip
    if major and not hasPill then
        boostTip = "缺" .. (needPill and needPill.name or "突破丹") .. "，先炼制"
    elseif ratePct >= 100 then
        boostTip = "十拿九稳，可安心冲击"
    else
        boostTip = string.format("失败攒10%%底蕴(现+%d%%)", p.breakPity or 0)
    end

    return {
        targetText = targetText,
        ratePct = ratePct,
        major = major,
        req = req,
        needPillId = needPillId,
        needPillName = needPill and needPill.name or nil,
        hasPill = hasPill,
        gainText = gainText,
        lossText = lossText,
        boostTip = boostTip,
        lostCult = lostCult,
        lostLife = lostLife,
    }
end

--- 执行突破：返回 { ok, major, ascended, lostCult, lostLife, msg }
function Cultivation.AttemptBreak(state, pillQuality, rng)
    local p = state.player
    local req = Cultivation.ReqCult(p.realm, p.stage)
    if p.cult < req then
        return { ok = false, reason = "cult_low", msg = "修为尚浅" }
    end
    local r = Defs.REALMS[p.realm]
    if not r then return { ok = false, msg = "已臻仙途" } end

    local major = (p.stage >= r.stages)
    if major and p.realm < 6 and not pillQuality then
        return { ok = false, reason = "need_pill", msg = "需备对应突破丹" }
    end

    local rate = Cultivation.BreakRate(state, pillQuality)
    p.breakBoost = 0
    local roll = rng and rng() or math.random()
    if p.realm == 1 and p.stage == 3 then
        state.flags.firstBreakDone = true
    end

    if roll <= rate then
        p.cult = p.cult - req
        p.bottleneckBonus = 0
        p.breakPity = 0
        if not major then
            p.stage = p.stage + 1
            p.attr.qixueMax = p.attr.qixueMax + 15
            p.attr.qixue = min(p.attr.qixueMax, p.attr.qixue + 15)
            return { ok = true, major = false, msg = "破境成功：" .. Cultivation.RealmText(p) .. " 气血+15" }
        else
            if p.realm == 6 then
                state.ascended = true
                return { ok = true, major = true, ascended = true, msg = "渡劫飞升，得证仙道！" }
            end
            p.realm = p.realm + 1
            p.stage = 1
            local nr = Defs.REALMS[p.realm]
            p.lifespan = max(p.lifespan, nr.lifespan)
            p.attr.qixueMax = p.attr.qixueMax + p.realm * 100
            p.attr.qixue = p.attr.qixueMax
            p.resist = {} -- 突破大境界清零耐药
            return { ok = true, major = true, msg = "大境突破：" .. Cultivation.RealmText(p) }
        end
    else
        local lostCult = min(p.cult, max(1, floor(req * 0.30)))
        local lostLife = major and (10 * (p.realm or 1)) or 5
        p.cult = max(0, p.cult - lostCult)
        p.lifespan = max(floor(p.age) + 1, p.lifespan - lostLife)
        p.breakPity = min(30, (p.breakPity or 0) + 10)
        return {
            ok = false, major = major, lostCult = lostCult, lostLife = lostLife,
            msg = string.format("突破失利，损修为%d 寿-%d年", lostCult, lostLife),
        }
    end
end

function Cultivation.RestoreBreakLoss(state, lostCult, lostLife)
    local p = state and state.player
    if not p then return false end
    p.cult = (p.cult or 0) + max(0, floor(lostCult or 0))
    p.lifespan = (p.lifespan or 100) + max(0, floor(lostLife or 0))
    return true
end

--- 统计与查找背包中最适合续命的延寿丹
function Cultivation.CountLifespanPills(state)
    local total = 0
    local best = nil
    for pillId, piles in pairs((state and state.pills) or {}) do
        local p = Pills.byId[pillId]
        local yrs = p and p.effect and p.effect.shouyuan
        if yrs and yrs > 0 then
            for slotIdx, slot in ipairs(piles) do
                if (slot[3] or 0) > 0 then
                    total = total + slot[3]
                    if not best or yrs > best.years then
                        best = { pillId = pillId, slotIdx = slotIdx, name = p.name, years = yrs }
                    end
                end
            end
        end
    end
    return total, best
end

function Cultivation.FindBestLifespanPill(state)
    local total, best = Cultivation.CountLifespanPills(state)
    return best, total
end

function Cultivation.BestKnownPillId(state)
    local bestId, bestQ = nil, -1
    for id, rec in pairs((state and state.known) or {}) do
        if (rec.bestQ or 0) > bestQ then
            bestQ = rec.bestQ
            bestId = id
        end
    end
    return bestId
end

--- 轮回重修（保留丹录、药录、50% 丹道等级、天赋点、阿橘好感、陈设）
function Cultivation.Rebirth(state, bestPillId)
    state.rebirth = (state.rebirth or 0) + 1
    local keepDanLv = max(1, floor((state.danLevel or 1) * 0.5))
    state.danLevel = keepDanLv
    state.danExp = 0
    -- 重置修行、灵石、药材、丹炉
    state.player = {
        name = state.player.name or "青崖",
        realm = 1, stage = 1, cult = 0,
        age = 16, lifespan = 100,
        dandu = 0, toxinCap = 100,
        bottleneckBonus = 0, reviveCount = 0,
        pillsEatenTotal = 0, meditateAcc = 0,
        resist = {},
        attr = { genji = 0, shenshi = 0, wuxing = 0, xinjing = 0, tipo = 0, qixue = 100, qixueMax = 100 },
    }
    state.stones = 200
    state.furnace = 1
    state.herbs = { huangjing = 6, gancao = 6, danggui = 2, bohe = 2 }
    state.pills = {}
    state.brew = { active = false, pillId = nil, t = 0, result = nil }
    state.ready = false
    if bestPillId then
        state.unlockedRecipes[bestPillId] = true
    end
    return true
end

return Cultivation
