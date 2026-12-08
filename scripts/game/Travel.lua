-- ============================================================================
-- Travel：秘境 4×3 迷雾盲盒翻格 · 无限深入见好就收 · 神识探查 · 随身服丹
-- ============================================================================

local TravelData = require("data/TravelData")
local Defs = require("data/Defs")
local Herbs = require("data/Herbs")
local Pills = require("data/Pills")
local Calendar = require("game/Calendar")

local Travel = {}

local floor, min, max = math.floor, math.min, math.max

local function addLoot(tbl, key, n)
    tbl[key] = (tbl[key] or 0) + (n or 1)
end

local function auraOf(kind)
    if kind == "frag" or kind == "chest" or kind == "portal" or kind == "mat" then
        return "gold"
    elseif kind == "beast" then
        return "crimson"
    end
    return "jade"
end

local function buildLayerTiles(loc, layerIdx, rfn)
    local cfg = TravelData.LayerConfig(layerIdx)
    local deck = {}
    local order = { "herb", "stone", "mat", "frag", "spring", "chest", "portal", "beast" }
    for _, kind in ipairs(order) do
        local n = cfg.counts[kind] or 0
        for _ = 1, n do
            deck[#deck + 1] = kind
        end
    end
    while #deck < 12 do deck[#deck + 1] = "herb" end
    for i = #deck, 2, -1 do
        local j = 1 + floor(rfn() * i)
        deck[i], deck[j] = deck[j], deck[i]
    end
    local tiles = {}
    for i = 1, 12 do
        local kind = deck[i]
        tiles[i] = {
            idx = i,
            kind = kind,
            aura = auraOf(kind),
            revealed = false,
            peeked = false,
            itemId = nil,
            qty = 0,
            badge = nil,
            popAt = 0,
        }
    end
    return tiles, cfg
end

local function calcDmg(state, session)
    local p = state.player
    local cfg = TravelData.LayerConfig(session.layer)
    local red = min(0.70, (p.attr.tipo or 0) * 0.05)
    return max(1, floor(session.loc.dmg * (cfg.dmgMult or 1.0) * (1 - red) + 0.5))
end

local function scaleQty(mult, rfn)
    local base = floor(mult)
    if rfn() < (mult - base) then base = base + 1 end
    return max(1, base)
end

function Travel.ConfirmDefeat(state, session)
    if not session then return false end
    local p = state.player
    session.defeated = true
    session.finished = true
    session.pendingDefeat = false
    session.pendingEvent = nil
    local loot = session.loot
    for k, v in pairs(loot.herbs) do loot.herbs[k] = max(0, floor(v * 0.5)) end
    for k, v in pairs(loot.frags) do loot.frags[k] = max(0, floor(v * 0.5)) end
    for k, v in pairs(loot.mats)  do loot.mats[k]  = max(0, floor(v * 0.5)) end
    loot.stones = floor((loot.stones or 0) * 0.5)
    p.attr.qixue = max(1, floor(p.attr.qixueMax * 0.2))
    session.settledLog = "气血耗尽，减半撤回"
    session.lastLog = session.settledLog
    Travel.ApplyLoot(state, loot)
    return true, session.settledLog
end

function Travel.ReviveByAd(state, session)
    if not session or not session.pendingDefeat then return false end
    local p = state.player
    session.pendingDefeat = false
    session.adRevived = true
    p.attr.qixue = max(1, floor(p.attr.qixueMax * 0.6))
    session.lastLog = "金蝉脱壳！满囊再探"
    return true, session.lastLog
end

function Travel.RefillSense(session, amount)
    if not session or session.finished then return false end
    session.senseLeft = (session.senseLeft or 0) + (amount or 2)
    session.lastLog = "神识回复+" .. (amount or 2)
    return true, session.lastLog
end

function Travel.DurationDays(loc)
    local grade = (loc and loc.matGrade) or 1
    return (Defs.TRAVEL_DAYS and Defs.TRAVEL_DAYS[grade]) or 30
end

local function checkDefeat(state, session, msg, allowAdRevive)
    local p = state.player
    if p.attr.qixue > 0 then return false, msg end

    if (p.reviveCount or 0) > 0 then
        p.reviveCount = p.reviveCount - 1
        p.attr.qixue = max(1, floor(p.attr.qixueMax * 0.5))
        return false, (msg ~= "" and (msg .. "，护命丹救险") or "护命丹显灵救险")
    end

    if allowAdRevive and not session.adRevived then
        session.pendingDefeat = true
        session.pendingEvent = nil
        session.lastLog = "气血耗尽，危在旦夕"
        return true, session.lastLog
    end

    Travel.ConfirmDefeat(state, session)
    return true, session.settledLog
end

function Travel.IsUnlocked(state, locId)
    local loc = TravelData.byId[locId]
    if not loc then return false end
    local p = state.player
    if p.realm > loc.reqRealm then return true end
    if p.realm == loc.reqRealm and p.stage >= loc.reqStage then return true end
    return false
end

--- 开启秘境探索（3 层 4×3 盲盒石板）
function Travel.Start(state, locId, rng, onNewTerm)
    local loc = TravelData.byId[locId]
    if not loc then return false, "地点不存在" end
    if not Travel.IsUnlocked(state, locId) then return false, "境界未达标" end
    if state.player.attr.qixue <= 0 then return false, "气血不足" end

    local rfn = rng or math.random
    local p = state.player
    local tiles, cfg = buildLayerTiles(loc, 1, rfn)
    local senseLeft = min(5, 2 + floor(((p.attr and p.attr.shenshi) or 0) / 5))
    local days = Travel.DurationDays(loc)

    state.visitedLocs[locId] = true
    Calendar.AdvanceDays(state, days, true, onNewTerm)

    return true, {
        locId = locId,
        loc = loc,
        daysCost = days,
        layer = 1,
        layerName = cfg.name,
        mult = cfg.mult,
        tiles = tiles,
        revealedCount = 0,
        portalFound = false,
        senseLeft = senseLeft,
        pendingEvent = nil,
        pendingDefeat = false,
        adRevived = false,
        chestIdx = 0,
        loot = { herbs = {}, frags = {}, mats = {}, stones = 0, extraQ = 0 },
        finished = false,
        defeated = false,
        evacuated = false,
        lastLog = "点迷雾石板寻宝",
        settledLog = "",
    }
end

--- 翻开第 idx 号迷雾盲盒石板
function Travel.RevealTile(state, session, idx, rng, allowAdRevive)
    if not session or session.finished then return false, "历练已结束" end
    if session.pendingDefeat then return false, "危在旦夕，请先抉择" end
    if session.pendingEvent then return false, "请先抉择奇遇" end
    local tile = session.tiles and session.tiles[idx]
    if not tile then return false, "石板不存在" end
    if tile.revealed then return false, "此格已翻开" end

    local rfn = rng or math.random
    local loc = session.loc
    local p = state.player
    local loot = session.loot
    local mult = session.mult or 1.0
    local hPick = loc.herbs[1 + floor(rfn() * #loc.herbs)]
    local fPick = loc.frags[1 + floor(rfn() * #loc.frags)]
    local matKey = "lucai_" .. loc.matGrade

    tile.revealed = true
    tile.peeked = false
    session.revealedCount = (session.revealedCount or 0) + 1

    local msg = ""
    if tile.kind == "herb" then
        local qty = scaleQty(mult, rfn)
        addLoot(loot.herbs, hPick, qty)
        tile.itemId = hPick
        tile.qty = qty
        tile.badge = "×" .. qty
        msg = "采得" .. Herbs.byId[hPick].name .. "×" .. qty
    elseif tile.kind == "stone" then
        local amt = floor((18 + loc.matGrade * 16) * mult + 0.5)
        loot.stones = loot.stones + amt
        tile.qty = amt
        tile.badge = "+" .. amt
        msg = "拾得灵石+" .. amt
    elseif tile.kind == "mat" then
        local qty = (session.layer >= 3 and rfn() < 0.4) and 2 or 1
        addLoot(loot.mats, matKey, qty)
        tile.itemId = matKey
        tile.qty = qty
        tile.badge = "×" .. qty
        msg = "获" .. Defs.GRADE_NAME[loc.matGrade] .. "炉材×" .. qty
    elseif tile.kind == "frag" then
        local qty = (session.layer >= 3 and rfn() < 0.35) and 2 or 1
        addLoot(loot.frags, fPick, qty)
        tile.itemId = fPick
        tile.qty = qty
        tile.badge = "×" .. qty
        msg = "现" .. Pills.byId[fPick].name .. "残页"
    elseif tile.kind == "spring" then
        local heal = max(12, floor(p.attr.qixueMax * min(0.5, 0.22 + 0.04 * session.layer)))
        p.attr.qixue = min(p.attr.qixueMax, p.attr.qixue + heal)
        tile.qty = heal
        tile.badge = "+" .. heal
        msg = "灵泉回血+" .. heal
    elseif tile.kind == "portal" then
        session.portalFound = true
        tile.badge = "古门"
        msg = "现古门：可入第" .. (session.layer + 1) .. "层"
    elseif tile.kind == "chest" then
        session.chestIdx = (session.chestIdx or 0) + 1
        local evIdx = 1 + ((session.chestIdx - 1 + floor(rfn() * #TravelData.CHEST_EVENTS)) % #TravelData.CHEST_EVENTS)
        local ev = TravelData.CHEST_EVENTS[evIdx]
        -- 预先定下本次奇遇的具体灵草与残页，供弹窗预告与结算保持一致
        session.pendingEvent = { tileIdx = idx, event = ev, herb = hPick, frag = fPick }
        tile.badge = "奇遇"
        msg = "开启" .. ev.title
    elseif tile.kind == "beast" then
        local dmg = calcDmg(state, session)
        p.attr.qixue = max(0, p.attr.qixue - dmg)
        tile.qty = dmg
        tile.badge = "-" .. dmg
        if p.attr.qixue > 0 then
            local bonus = floor((12 + loc.matGrade * 10) * mult)
            loot.stones = loot.stones + bonus
            msg = "妖兽伤" .. dmg .. " 获石+" .. bonus
        else
            msg = "遇妖兽重伤"
        end
    end

    local _, finalMsg = checkDefeat(state, session, msg, allowAdRevive)
    session.lastLog = finalMsg
    return true, { tile = tile, msg = finalMsg, needEvent = (session.pendingEvent ~= nil) }
end

--- 抉择秘匣奇遇 ("a" 稳妥 / "b" 博弈)
function Travel.ResolveEvent(state, session, choice, rng, allowAdRevive)
    if not session or session.finished or session.pendingDefeat or not session.pendingEvent then return nil end
    local pending = session.pendingEvent
    local ev = pending.event
    local loc = session.loc
    local p = state.player
    local loot = session.loot
    local mult = session.mult or 1.0
    local rfn = rng or math.random

    local hPick = pending.herb or loc.herbs[1 + floor(rfn() * #loc.herbs)]
    local fPick = pending.frag or loc.frags[1 + floor(rfn() * #loc.frags)]
    local matKey = "lucai_" .. loc.matGrade
    local dmg = calcDmg(state, session)
    local msg = ""

    if ev.id == "sealed_box" then
        if choice == "a" then
            addLoot(loot.herbs, hPick, 1)
            msg = "稳取" .. Herbs.byId[hPick].name
        else
            local avoidChance = min(0.65, (p.attr.shenshi + p.attr.xinjing) * 0.04 + 0.25)
            local hurt = 0
            if rfn() >= avoidChance then
                hurt = max(1, floor(dmg * 0.9))
                p.attr.qixue = max(0, p.attr.qixue - hurt)
            end
            addLoot(loot.frags, fPick, 1)
            addLoot(loot.mats, matKey, 1)
            msg = hurt > 0 and ("强启伤" .. hurt .. " 得残页炉材") or "妙解封禁 得残页炉材"
        end
    elseif ev.id == "old_farmer" then
        if choice == "b" and state.stones >= 20 then
            state.stones = state.stones - 20
            addLoot(loot.frags, fPick, 1)
            addLoot(loot.mats, matKey, 1)
            msg = "20石换得残页与炉材"
        else
            local qty = session.layer >= 2 and 2 or 1
            addLoot(loot.herbs, hPick, qty)
            msg = (choice == "b" and "灵石不足，改赠" or "药农赠") .. Herbs.byId[hPick].name
        end
    elseif ev.id == "ancient_ash" then
        if choice == "a" then
            local qty = session.layer >= 2 and 2 or 1
            addLoot(loot.frags, fPick, qty)
            msg = "拾得残页×" .. qty
        else
            if not state.flags.laojunAsh then
                state.flags.laojunAsh = true
                loot.extraQ = 1
                msg = "得炉灰：品质永久+1"
            else
                local st = floor(90 * mult)
                loot.stones = loot.stones + st
                msg = "获古铜灵石+" .. st
            end
        end
    elseif ev.id == "spirit_rabbit" then
        if choice == "a" then
            addLoot(loot.herbs, hPick, 2)
            msg = "结缘获灵草×2"
        else
            local hurt = max(1, floor(dmg * 0.55))
            p.attr.qixue = max(0, p.attr.qixue - hurt)
            local st = floor(35 * mult)
            addLoot(loot.mats, matKey, 1)
            loot.stones = loot.stones + st
            msg = "夺宝伤" .. hurt .. " 得炉材灵石"
        end
    end

    session.pendingEvent = nil
    local _, finalMsg = checkDefeat(state, session, msg, allowAdRevive)
    session.lastLog = finalMsg
    return finalMsg
end

Travel.Choose = Travel.ResolveEvent

--- 神识探查：透视至多 3 块未翻迷雾石板的气息光晕（金=大宝/古门，绿=灵草/灵泉，红=妖兽）
function Travel.UseSense(state, session, rng)
    if not session or session.finished then return false, 0, "历练已结束" end
    if session.pendingDefeat then return false, 0, "危在旦夕，请先抉择" end
    if session.pendingEvent then return false, 0, "先完成当前奇遇" end
    if (session.senseLeft or 0) <= 0 then return false, 0, "神识次数已尽" end

    local golds, reds, jades = {}, {}, {}
    for _, t in ipairs(session.tiles) do
        if not t.revealed and not t.peeked then
            if t.aura == "gold" then golds[#golds + 1] = t
            elseif t.aura == "crimson" then reds[#reds + 1] = t
            else jades[#jades + 1] = t end
        end
    end
    local totalAvail = #golds + #reds + #jades
    if totalAvail == 0 then return false, 0, "无可探查石板" end

    local rfn = rng or math.random
    local function pickFrom(list)
        if #list == 0 then return nil end
        local idx = 1 + floor(rfn() * #list)
        return table.remove(list, idx)
    end

    local picked = {}
    local g = pickFrom(golds)
    if g then picked[#picked + 1] = g end
    local r = pickFrom(reds)
    if r then picked[#picked + 1] = r end
    local rest = {}
    for _, v in ipairs(golds) do rest[#rest + 1] = v end
    for _, v in ipairs(reds) do rest[#rest + 1] = v end
    for _, v in ipairs(jades) do rest[#rest + 1] = v end
    while #picked < 3 and #rest > 0 do
        picked[#picked + 1] = pickFrom(rest)
    end

    for _, t in ipairs(picked) do t.peeked = true end
    session.senseLeft = session.senseLeft - 1
    session.lastLog = string.format("神识显灵：辨出%d格气息", #picked)
    return true, #picked, session.lastLog
end

--- 踏入更深一层（收益倍率提升、险境伤害亦略增）
function Travel.Descend(state, session, rng)
    if not session or session.finished then return false, "历练已结束" end
    if session.pendingDefeat then return false, "危在旦夕，请先抉择" end
    if session.pendingEvent then return false, "先完成当前奇遇" end
    if not session.portalFound then return false, "尚未找到秘境古门" end

    local rfn = rng or math.random
    local nextLayer = session.layer + 1
    local tiles, cfg = buildLayerTiles(session.loc, nextLayer, rfn)
    session.layer = nextLayer
    session.layerName = cfg.name
    session.mult = cfg.mult
    session.tiles = tiles
    session.revealedCount = 0
    session.portalFound = false
    session.lastLog = string.format("踏入第%d层·%s（×%.1f）", nextLayer, cfg.name, cfg.mult)
    return true, session.lastLog
end

--- 见好就收：带着临时行囊 100% 落袋撤离
function Travel.Evacuate(state, session)
    if not session then return false, "无进行中历练" end
    if session.pendingDefeat then return false, "危在旦夕，请先抉择" end
    if session.finished then return true, session.settledLog end
    session.finished = true
    session.evacuated = true
    session.defeated = false
    session.pendingEvent = nil
    session.settledLog = string.format("携宝自第%d层安然撤离", session.layer or 1)
    session.lastLog = session.settledLog
    Travel.ApplyLoot(state, session.loot)
    return true, session.settledLog
end

--- 汇总临时行囊数量
function Travel.LootSummary(loot)
    local h, f, m = 0, 0, 0
    for _, v in pairs((loot and loot.herbs) or {}) do h = h + v end
    for _, v in pairs((loot and loot.frags) or {}) do f = f + v end
    for _, v in pairs((loot and loot.mats)  or {}) do m = m + v end
    return { herbs = h, frags = f, mats = m, stones = (loot and loot.stones) or 0 }
end

--- 临时行囊明细：灵草按品阶→名称排序，随后残页、炉材、灵石
function Travel.LootDetail(loot)
    ---@type { kind: string, id: string, name: string, qty: integer, grade?: integer }[]
    local rows = {}
    if not loot then return rows end

    for id, n in pairs(loot.herbs or {}) do
        if n > 0 then
            local h = Herbs.byId[id]
            rows[#rows + 1] = {
                kind = "herb", id = id, name = h and h.name or id,
                qty = n, grade = h and h.grade or 1,
            }
        end
    end
    table.sort(rows, function(a, b)
        if a.grade ~= b.grade then return a.grade < b.grade end
        return a.name < b.name
    end)

    local frags = {}
    for id, n in pairs(loot.frags or {}) do
        if n > 0 then
            local p = Pills.byId[id]
            frags[#frags + 1] = { kind = "fragment", id = id, name = (p and p.name or id) .. "残页", qty = n }
        end
    end
    table.sort(frags, function(a, b) return a.name < b.name end)
    for _, r in ipairs(frags) do rows[#rows + 1] = r end

    local gradeNames = Defs.GRADE_NAME --[[@as string[] ]]
    local mats = {}
    for id, n in pairs(loot.mats or {}) do
        if n > 0 then
            local g = tonumber(string.match(id, "lucai_(%d+)")) or 1
            mats[#mats + 1] = { kind = "ding", id = id, name = (gradeNames[g] or "一品") .. "炉材", qty = n, grade = g }
        end
    end
    table.sort(mats, function(a, b) return a.grade < b.grade end)
    for _, r in ipairs(mats) do rows[#rows + 1] = r end

    if (loot.stones or 0) > 0 then
        rows[#rows + 1] = { kind = "stone", id = "stones", name = "灵石", qty = loot.stones }
    end
    return rows
end

--- 奇遇弹窗的奖励预告：把本次预定的具体灵草 / 残页明示给玩家
function Travel.EventRewardHint(session)
    local pe = session and session.pendingEvent
    if not pe then return "" end
    local ev = pe.event
    local h = Herbs.byId[pe.herb]
    local fp = Pills.byId[pe.frag]
    local hname = h and h.name or "灵草"
    local fname = (fp and fp.name or "丹方") .. "残页"
    local qty = session.layer >= 2 and 2 or 1

    if ev.id == "sealed_box" then
        return "稳取 " .. hname .. " ｜ 强启 " .. fname .. "+炉材"
    elseif ev.id == "old_farmer" then
        return "得 " .. hname .. "×" .. qty .. " ｜ 20石换 " .. fname .. "+炉材"
    elseif ev.id == "ancient_ash" then
        return "残页 " .. fname .. "×" .. qty .. " ｜ 炉灰或灵石"
    elseif ev.id == "spirit_rabbit" then
        return "赠 " .. hname .. "×2 ｜ 追宝炉材+灵石"
    end
    return ""
end

--- 统计与查找背包中最适合当前伤势的回血丹药
function Travel.CountHealPills(state)
    local total = 0
    local best = nil
    for pillId, piles in pairs((state and state.pills) or {}) do
        local p = Pills.byId[pillId]
        local qx = p and p.effect and p.effect.qixue
        if qx and qx > 0 then
            for slotIdx, slot in ipairs(piles) do
                if (slot[3] or 0) > 0 then
                    total = total + slot[3]
                    if not best or qx > best.heal then
                        best = { pillId = pillId, slotIdx = slotIdx, name = p.name, heal = qx }
                    end
                end
            end
        end
    end
    return total, best
end

function Travel.FindBestHealPill(state)
    local total, best = Travel.CountHealPills(state)
    return best, total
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
