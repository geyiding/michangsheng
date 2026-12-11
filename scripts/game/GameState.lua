-- ============================================================================
-- GameState：完整游戏主状态机与数据中枢（替代 DemoState）
--   · 所有 UI 只读 GameState.state 并订阅 GameState.version（变更时 Bump）
--   · 所有耗时行动推进 Calendar / Garden / Orders / Market / Achievements
-- ============================================================================

local Defs = require("data/Defs")
local Herbs = require("data/Herbs")
local Pills = require("data/Pills")
local Std = require("data/StdLayouts")
local CalData = require("data/CalendarData")
local DecorData = require("data/DecorData")
local StoryData = require("data/StoryData")
local RedeemCodes = require("data/RedeemCodes")
local UpdateNotes = require("data/UpdateNotes")

local Alchemy = require("game/Alchemy")
local Calendar = require("game/Calendar")
local Fire = require("game/Fire")
local Cultivation = require("game/Cultivation")
local Garden = require("game/Garden")
local Market = require("game/Market")
local Travel = require("game/Travel")
local Orders = require("game/Orders")
local Talents = require("game/Talents")
local Achievements = require("game/Achievements")
local Save = require("game/Save")
local Audio = require("game/Audio")

local G = {
    version = 0,
    toast = { text = "", kind = "info", seq = 0 },
    screen = "room",     -- room / compose / fire / tribulation / result / garden / market / travel / cultivate
    modal = nil,         -- codex / storage / orders / decor / settings / notes / confirm_reset1 / confirm_reset2 / cloud_fail
    state = nil,
    prefs = nil,
    compose = { grid = {}, spirit = {}, preview = nil },
    fireSession = nil,
    tribSession = nil,
    travelSession = nil,
    lastResult = nil,
    pendingResult = nil,
    lastCollect = nil,
    pendingOffline = nil,
    brewCount = 0,       -- 本局炼制次数（用于新手前3炉保底）
    tutorialStep = 1,
    guideOpen = false,
}

local floor, min, max = math.floor, math.min, math.max

function G.Bump()
    G.version = G.version + 1
end

function G.Toast(text, kind)
    G.toast.text = text or ""
    G.toast.kind = kind or "info"
    G.toast.seq = G.toast.seq + 1
    G.Bump()
end

function G.NewState()
    local s = {
        v = Save.VERSION,
        savedAt = Save.ServerTime(),
        saveSeq = 1,
        player = {
            name = "青崖",
            realm = 1, stage = 1, cult = 0,
            age = 16.0, lifespan = 100,
            dandu = 0, toxinCap = 100,
            bottleneckBonus = 0, reviveCount = 0,
            pillsEatenTotal = 0, meditateAcc = 0,
            resist = {},
            attr = { genji = 0, shenshi = 0, wuxing = 0, xinjing = 0, tipo = 0, qixue = 100, qixueMax = 100 },
        },
        time = Calendar.NewTime(),
        stones = 120,
        fame = 0,
        furnace = 1,
        danLevel = 1,
        danExp = 0,
        talents = {},
        permanentQ = 0,
        gradeBonusQ = 0,
        herbs = { huangjing = 6, gancao = 6, danggui = 2, bohe = 2, huanglian = 2, shengjiang = 2 },
        spiritHerbs = {},
        seeds = { huangjing = 3, gancao = 3, bohe = 2 },
        mats = {},
        pills = {}, -- [pillId] = { { q, wen, count }, ... }
        known = {}, -- [pillId] = { bestQ, bestWen, count, first, selfLearned }
        knownHerbs = { huangjing = true, gancao = true, danggui = true, bohe = true, huanglian = true, shengjiang = true },
        knownSpiritHerbs = {},
        unlockedRecipes = { juqi = true, huichun = true, bigu = true },
        mastery = {}, -- [pillId] = 上品以上次数
        bestFire = {}, -- [pillId] = 历史最好火候分
        fragments = {}, -- [pillId] = count
        garden = Garden.NewPlots(),
        springLeft = 1,
        trialLeft = 3,
        fuyuanLeft = 3,
        adCounts = {},
        market = nil,
        auctions = {},
        orders = {},
        decorOwned = {},
        decorPlaced = {},
        visitedLocs = {},
        achievements = {},
        redeemedCodes = {},
        cat = { favor = 0, fedToday = false },
        rebirth = 0,
        ascended = false,
        stats = {
            brewSuccess = 0, exploded = 0, bestQ = 0, bestWen = 0, shenCount = 0,
            comboYinyang = 0, comboJunchen = 0, comboWuxing = 0, comboJiugong = 0,
            fedCandy = 0, catPetCount = 0, selfLearned = 0, spiritHarvested = 0, ordersDone = 0,
        },
        flags = { tutorial = 1, firstBreakDone = false, laojunAsh = false, guidesSeen = {}, guideMuted = false },
        settings = { seenUpdateNoteId = "" },
        brew = { active = false, pillId = nil, t = 0, dur = 0, result = nil },
        ready = false,
    }
    Market.BuildStock(s)
    Orders.RefreshBoard(s)
    return s
end

function G.Init(opts)
    opts = opts or {}
    G.prefs = Save.LoadPrefs()
    Audio.SetPrefs(G.prefs.bgm, G.prefs.sfx)
    if opts.initialData then
        G.ApplyLoadedData(opts.initialData)
    else
        G.state = G.NewState()
        G.state.settings.seenUpdateNoteId = G.prefs.seenUpdateNoteId or ""
        -- 初始载入默认聚气丹摆法方便新手第一炉体验
        G.ApplyRecipe("juqi")
    end
    Achievements.CheckAll(G.state)
    G.Bump()
end

function G.ApplyLoadedData(data)
    data = Save.Migrate(data) or G.NewState()
    -- 补全缺失字段，保障向前迁移不丢档
    local fresh = G.NewState()
    for k, v in pairs(fresh) do
        if data[k] == nil then data[k] = v end
    end
    for k, v in pairs(fresh.stats) do
        if data.stats[k] == nil then data.stats[k] = v end
    end
    if not data.settings then data.settings = {} end
    if not data.flags then data.flags = {} end
    if not data.flags.guidesSeen then data.flags.guidesSeen = {} end
    if G.prefs and G.prefs.seenUpdateNoteId ~= "" then
        data.settings.seenUpdateNoteId = G.prefs.seenUpdateNoteId
    end
    G.state = data
    -- 计算离线时间收益（药圃/委托 + 打坐）
    local now = Save.ServerTime()
    local elapsed = max(0, now - (data.savedAt or now))
    if elapsed >= 60 then
        local gDays = Calendar.CalcOfflineGardenDays(elapsed)
        if gDays > 0 then
            Garden.AdvanceDays(G.state, gDays)
            Orders.AdvanceDays(G.state, gDays)
        end
        local cultGain = Cultivation.Meditate(G.state, elapsed, true)
        if cultGain > 0 or gDays > 0 then
            G.pendingOffline = { elapsed = elapsed, cultGain = cultGain, gardenDays = gDays }
        end
    end
    if not G.state.market then Market.BuildStock(G.state) end
    if not G.state.orders or #G.state.orders == 0 then Orders.RefreshBoard(G.state) end
    G.ApplyRecipe("juqi")
    Achievements.CheckAll(G.state)
    G.Bump()
end

function G.ExportData()
    return G.state
end

-- ---------------------------------------------------------------------------
-- 快捷只读查询（兼容 RoomView 与 HUD）
-- ---------------------------------------------------------------------------
function G.SeasonWx()
    return Calendar.SeasonWx(G.state)
end

function G.RealmText()
    return Cultivation.RealmText(G.state.player)
end

function G.ReqCult()
    local p = G.state.player
    return Cultivation.ReqCult(p.realm, p.stage)
end

function G.KnownCount()
    local n = 0
    for _ in pairs(G.state.known or {}) do n = n + 1 end
    return n
end

function G.CollectionTotal()
    return #Pills.list + #Pills.fails
end

function G.StockTotal()
    local n = 0
    for _, piles in pairs(G.state.pills or {}) do
        for _, slot in ipairs(piles) do n = n + slot[3] end
    end
    return n
end

function G.HerbTotal()
    local n = 0
    for _, v in pairs(G.state.herbs or {}) do n = n + v end
    return n
end

function G.FurnaceState()
    if G.screen == "fire" then return "brewing" end
    if G.screen == "result" and G.lastResult and G.lastResult.ok then return "ready" end
    return "idle"
end

function G.BrewProgress()
    if not G.fireSession then return 0 end
    return min(1, (G.fireSession.totalTime or 0) / 24.0)
end

function G.CurrentTermName()
    return Calendar.CurrentTerm(G.state).name
end

-- ---------------------------------------------------------------------------
-- 行动推进日历 + 节气切换联动
-- ---------------------------------------------------------------------------
function G.OnTermChanged(oldTerm, newTerm)
    local s = G.state
    local mods = Talents.GetAlchemyModifiers(s)
    s.springLeft = 1
    s.trialLeft = 3 + mods.extraTrialCount
    s.fuyuanLeft = 3
    s.adCounts = {}
    s.cat.fedToday = false
    Market.BuildStock(s)
    local aucIncome = Market.SettleAuctions(s)
    Orders.RefreshBoard(s)
    local term = CalData.TERMS[newTerm]
    if aucIncome > 0 then
        G.Toast(term.name .. "拍卖进账+" .. aucIncome, "gold")
    else
        G.Toast("节气：" .. term.name, "info")
    end
end

function G.AdvanceTime(days, ageAdvance)
    local s = G.state
    Calendar.AdvanceDays(s, days, ageAdvance, G.OnTermChanged)
    Garden.AdvanceDays(s, days)
    Orders.AdvanceDays(s, days)
    if ageAdvance ~= false and s.player.dandu > 0 then
        s.player.dandu = max(0, s.player.dandu - days)
    end
end

-- ---------------------------------------------------------------------------
-- 配伍 & 试药 & 火候 & 丹劫 & 结算
-- ---------------------------------------------------------------------------
function G.UpdateComposePreview()
    local s = G.state
    local grid = G.compose.grid
    local junHerb = grid[Defs.CELL_JUN] and Herbs.byId[grid[Defs.CELL_JUN]]
    local mods = Talents.GetAlchemyModifiers(s, junHerb and junHerb.wx or nil)
    local opts = {
        furnace = s.furnace,
        fire = nil,
        season = G.SeasonWx(),
        known = s.known,
        extraQ = mods.extraQ,
        keReduce = mods.keReduce,
        purityReduce = mods.purityReduce,
        shengBonus = mods.shengBonus,
        judanExtraCap = mods.judanExtraCap,
        wenPlusOn90 = mods.wenPlusOn90,
        selfLearnMult = mods.selfLearnMult,
        spiritJun = G.compose.spirit[Defs.CELL_JUN] == true,
    }
    G.compose.preview = Alchemy.Evaluate(grid, opts)
    G.compose.diag = Alchemy.Diagnose(grid, opts)
    G.Bump()
    return G.compose.preview
end

function G.SetComposeCell(cell, herbId, isSpirit)
    local s = G.state
    local fl = Defs.FURNACE[s.furnace]
    local open = false
    for _, c in ipairs(fl.cells) do if c == cell then open = true; break end end
    if not open then return false, "炉格未开" end
    G.compose.grid[cell] = herbId
    G.compose.spirit[cell] = isSpirit == true
    G.UpdateComposePreview()
    return true
end

function G.ClearCompose()
    G.compose.grid = {}
    G.compose.spirit = {}
    G.UpdateComposePreview()
end

function G.ApplyRecipe(pillId)
    local std = Std[pillId]
    if not std then return false, "暂无丹方" end
    local s = G.state
    local fl = Defs.FURNACE[s.furnace]
    local open = {}
    for _, c in ipairs(fl.cells) do open[c] = true end
    G.compose.grid = {}
    G.compose.spirit = {}
    for c = 1, 9 do
        if std.grid[c] and open[c] then
            G.compose.grid[c] = std.grid[c]
        end
    end
    G.UpdateComposePreview()
    return true
end

--- 统计当前盘面所需药材数量
function G.NeededHerbs()
    local need = {}
    for c = 1, 9 do
        local id = G.compose.grid[c]
        if id then need[id] = (need[id] or 0) + 1 end
    end
    return need
end

function G.HasComposeHerbs()
    local s = G.state
    local need = G.NeededHerbs()
    if next(need) == nil then return false, "请先摆入药材" end
    if not G.compose.grid[Defs.CELL_JUN] then return false, "中宫需置君药" end
    for id, cnt in pairs(need) do
        if (s.herbs[id] or 0) < cnt then
            return false, (Herbs.byId[id] and Herbs.byId[id].name or id) .. "不足"
        end
    end
    local junH = Herbs.byId[G.compose.grid[Defs.CELL_JUN]]
    if junH and junH.grade > s.furnace then
        return false, "丹炉品阶不足"
    end
    return true
end

--- 试药（只用一品药材，每节气免费 3+N 次，不出丹仅提示成丹名称）
function G.TrialCompose()
    local s = G.state
    if (s.trialLeft or 0) <= 0 then return false, "本节气试药已尽" end
    if not G.compose.grid[Defs.CELL_JUN] then return false, "中宫需置君药" end
    for c = 1, 9 do
        local id = G.compose.grid[c]
        if id and Herbs.byId[id].grade > 1 then
            return false, "试药仅限一品药"
        end
    end
    s.trialLeft = s.trialLeft - 1
    local r = Alchemy.Evaluate(G.compose.grid, { furnace = s.furnace, fire = 20, season = G.SeasonWx(), known = s.known })
    G.Bump()
    if r.ok then
        G.Toast("试药可得：" .. r.pill.name, "good")
    elseif r.pill then
        G.Toast("试药恐成：" .. r.pill.name, "bad")
    else
        G.Toast("配伍未成丹", "bad")
    end
    return true, r
end

--- 扣除药材并开启火候控制
function G.StartManualBrew()
    local ok, err = G.HasComposeHerbs()
    if not ok then
        G.Toast(err, "bad")
        return false, err
    end
    local s = G.state
    local need = G.NeededHerbs()
    for id, cnt in pairs(need) do
        s.herbs[id] = s.herbs[id] - cnt
    end
    -- 灵株标记同步扣减
    local spiritJun = false
    local junId = G.compose.grid[Defs.CELL_JUN]
    if G.compose.spirit[Defs.CELL_JUN] and junId and (s.spiritHerbs[junId] or 0) > 0 then
        s.spiritHerbs[junId] = s.spiritHerbs[junId] - 1
        spiritJun = true
    end

    local preview = G.UpdateComposePreview()
    local herbTemp = (preview and preview.stats and preview.stats.T) or 0
    local wenhuo = (preview and preview.stats and preview.stats.affix and preview.stats.affix.wenhuo) and true or false
    local mods = Talents.GetAlchemyModifiers(s)

    G.brewCount = G.brewCount + 1
    G.fireSession = Fire.NewSession({
        furnace = s.furnace,
        herbTemp = herbTemp,
        wenhuo = wenhuo,
        shenshi = s.player.attr.shenshi,
        bandTalent = mods.bandBonus,
        explodeBonus = mods.explodeBonus,
        autoWenhuo = mods.autoWenhuo,
        tutorialEasy = (G.brewCount <= 3),
    })
    G.pendingResult = {
        grid = {},
        spiritJun = spiritJun,
        usedHerbs = need,
    }
    for c = 1, 9 do G.pendingResult.grid[c] = G.compose.grid[c] end

    if s.flags.tutorial == 2 then s.flags.tutorial = 3 end
    G.screen = "fire"
    Audio.PlaySFX("ding")
    G.Bump()
    return true
end

function G.FinishFireSession()
    local fs = G.fireSession
    local pr = G.pendingResult
    if not fs or not pr then return nil end
    local s = G.state
    local junHerb = Herbs.byId[pr.grid[Defs.CELL_JUN]]
    local mods = Talents.GetAlchemyModifiers(s, junHerb and junHerb.wx or nil)

    local evalOpts = {
        furnace = s.furnace,
        fire = fs.score,
        fireResult = fs.exploded and "explode" or nil,
        season = G.SeasonWx(),
        known = s.known,
        extraQ = mods.extraQ,
        keReduce = mods.keReduce,
        purityReduce = mods.purityReduce,
        shengBonus = mods.shengBonus,
        judanExtraCap = mods.judanExtraCap,
        wenPlusOn90 = mods.wenPlusOn90,
        selfLearnMult = mods.selfLearnMult,
        spiritJun = pr.spiritJun,
    }
    local r = Alchemy.Evaluate(pr.grid, evalOpts)
    r.usedHerbs = pr.usedHerbs
    r.fireScore = fs.score
    if r.ok and fs.quenchWen then
        r.wen = min(9, (r.wen or 0) + 1)
        r.combos = r.combos or {}
        r.combos[#r.combos + 1] = "急冷淬纹"
    end
    G.lastResult = r
    G.fireSession = nil

    if r.ok and r.needTribulation then
        G.tribSession = Fire.NewTribulation(3, mods.tribWindow)
        G.screen = "tribulation"
        Audio.PlaySFX("thunder")
    else
        G.ApplyBrewOutcome(r)
        G.screen = "result"
    end
    G.Bump()
    return r
end

function G.FinishTribulation()
    local tr = G.tribSession
    local r = G.lastResult
    if tr and r then
        Alchemy.ApplyTribulation(r, tr.hits, tr.perfects)
    end
    G.tribSession = nil
    if r then G.ApplyBrewOutcome(r) end
    G.screen = "result"
    G.Bump()
    return r
end

function G.ApplyBrewOutcome(r)
    if not r or r._committed then return end
    r._committed = true
    local s = G.state

    for id, _ in pairs(r.usedHerbs or {}) do
        s.knownHerbs[id] = true
    end

    if r.ok then
        local id = r.pill.id
        -- 存入丹柜 [quality, wen, count]
        s.pills[id] = s.pills[id] or {}
        local merged = false
        for _, slot in ipairs(s.pills[id]) do
            if slot[1] == r.quality and slot[2] == r.wen then
                slot[3] = slot[3] + r.yield
                merged = true
                break
            end
        end
        if not merged then
            s.pills[id][#s.pills[id] + 1] = { r.quality, r.wen, r.yield }
        end

        local wasKnown = s.known[id] ~= nil
        local wasRecipe = s.unlockedRecipes[id] == true
        local rec = s.known[id] or { bestQ = 0, bestWen = 0, count = 0, first = s.time.day }
        rec.bestQ = max(rec.bestQ, r.quality)
        rec.bestWen = max(rec.bestWen, r.wen)
        rec.count = rec.count + r.yield
        if not wasKnown and not wasRecipe then
            rec.selfLearned = true
            s.stats.selfLearned = (s.stats.selfLearned or 0) + 1
        end
        s.known[id] = rec
        s.unlockedRecipes[id] = true

        if r.quality >= 60 then
            s.mastery[id] = (s.mastery[id] or 0) + 1
        end
        if (r.fireScore or 0) > (s.bestFire[id] or 0) then
            s.bestFire[id] = r.fireScore or 0
        end

        s.stats.brewSuccess = (s.stats.brewSuccess or 0) + 1
        if r.quality > (s.stats.bestQ or 0) then s.stats.bestQ = r.quality end
        if r.wen > (s.stats.bestWen or 0) then s.stats.bestWen = r.wen end
        if r.tier.id == "shen" then s.stats.shenCount = (s.stats.shenCount or 0) + 1 end
        for _, cb in ipairs(r.combos or {}) do
            if cb == "阴阳调和" then s.stats.comboYinyang = (s.stats.comboYinyang or 0) + 1
            elseif cb == "君臣相生" then s.stats.comboJunchen = (s.stats.comboJunchen or 0) + 1
            elseif cb == "五行俱全" then s.stats.comboWuxing = (s.stats.comboWuxing or 0) + 1
            elseif cb == "九宫圆满" then s.stats.comboJiugong = (s.stats.comboJiugong or 0) + 1 end
        end

        Talents.AddExp(s, r.exp or 10)
        Audio.PlaySFX("success")
    else
        local fid = r.pill and r.pill.id
        if fid then
            s.pills[fid] = s.pills[fid] or {}
            local merged = false
            for _, slot in ipairs(s.pills[fid]) do
                slot[3] = slot[3] + 1
                merged = true
                break
            end
            if not merged then
                s.pills[fid][1] = { 0, 0, 1 }
            end
            if not s.known[fid] then
                s.known[fid] = { bestQ = 0, bestWen = 0, count = 1, first = s.time.day }
            else
                s.known[fid].count = s.known[fid].count + 1
            end
        end
        if r.fail == "explode" then s.stats.exploded = (s.stats.exploded or 0) + 1 end
        Talents.AddExp(s, 2)
        Audio.PlaySFX("fail")
    end

    if s.flags.tutorial == 3 then s.flags.tutorial = 4
    elseif s.flags.tutorial == 4 then s.flags.tutorial = 5
    elseif s.flags.tutorial == 5 then s.flags.tutorial = 6
    elseif s.flags.tutorial == 6 then s.flags.tutorial = 99 end

    local brewGrade = (r.pill and r.pill.grade) or s.furnace or 1
    local brewDays = (Defs.BREW_DAYS and Defs.BREW_DAYS[brewGrade]) or 15
    G.AdvanceTime(brewDays, true)
    Achievements.CheckAll(s)
    Save.SaveLocal(s)
end

--- 逆转炉火：保留原配伍药材立即重开一轮控火（消耗 1 颗刚产出的废丹记录，不再扣草药）
function G.RetryLastBrew()
    local s = G.state
    local pr = G.pendingResult
    local lr = G.lastResult
    if not s or not pr or not lr or lr.ok then return false, "无可重炼废丹" end

    local fid = lr.pill and lr.pill.id
    if fid and s.pills[fid] and s.pills[fid][1] and s.pills[fid][1][3] > 0 then
        s.pills[fid][1][3] = s.pills[fid][1][3] - 1
        if s.pills[fid][1][3] <= 0 then table.remove(s.pills[fid], 1) end
    end

    local preview = Alchemy.Analyze(pr.grid, { furnace = s.furnace, season = G.SeasonWx(), known = s.known })
    local herbTemp = (preview and preview.T) or 0
    local wenhuo = (preview and preview.affix and preview.affix.wenhuo) and true or false
    local mods = Talents.GetAlchemyModifiers(s)

    G.lastResult = nil
    G.fireSession = Fire.NewSession({
        furnace = s.furnace,
        herbTemp = herbTemp,
        wenhuo = wenhuo,
        shenshi = s.player.attr.shenshi,
        bandTalent = mods.bandBonus,
        explodeBonus = mods.explodeBonus,
        autoWenhuo = mods.autoWenhuo,
        tutorialEasy = (G.brewCount <= 3),
    })
    G.screen = "fire"
    Audio.PlaySFX("ding")
    G.Bump()
    return true
end

--- 一键量产（需该丹方熟练度 >= 10，火候取历史最好 × massFireMult，不出神品）
function G.MassProduce(pillId, count)
    count = max(1, min(10, floor(count or 1)))
    local s = G.state
    if (s.mastery[pillId] or 0) < 10 then return false, "上品十次方可量产" end
    local std = Std[pillId]
    if not std then return false, "暂无标准丹方" end

    local need = {}
    for c = 1, 9 do
        if std.grid[c] then need[std.grid[c]] = (need[std.grid[c]] or 0) + count end
    end
    for id, cnt in pairs(need) do
        if (s.herbs[id] or 0) < cnt then
            return false, Herbs.byId[id].name .. "不足"
        end
    end
    for id, cnt in pairs(need) do s.herbs[id] = s.herbs[id] - cnt end

    local mods = Talents.GetAlchemyModifiers(s, Herbs.byId[std.grid[5]].wx)
    local fireScore = floor((s.bestFire[pillId] or 22) * mods.massFireMult + 0.5)
    local totalYield = 0
    local lastR = nil
    for _ = 1, count do
        local r = Alchemy.Evaluate(std.grid, {
            furnace = s.furnace, fire = fireScore, season = G.SeasonWx(), known = s.known,
            extraQ = mods.extraQ, keReduce = mods.keReduce, purityReduce = mods.purityReduce,
            shengBonus = mods.shengBonus, judanExtraCap = mods.judanExtraCap,
        })
        if r.ok then
            if r.quality >= 95 then r.quality = 94; r.tier = Defs.TIERS[4]; r.needTribulation = false end
            totalYield = totalYield + r.yield
        end
        G.ApplyBrewOutcome(r)
        lastR = r
    end
    G.Toast("量产成丹×" .. totalYield, "gold")
    G.Bump()
    return true, lastR
end

-- ---------------------------------------------------------------------------
-- 丹药使用 / 出售 / 喂猫 / 残页 / 炉灵 / 陈设 / 兑换码
-- ---------------------------------------------------------------------------
function G.TakePillFromStorage(pillId, slotIdx)
    local piles = G.state.pills[pillId]
    local slot = piles and piles[slotIdx]
    if not slot or slot[3] <= 0 then return false end
    slot[3] = slot[3] - 1
    if slot[3] <= 0 then table.remove(piles, slotIdx) end
    return slot[1], slot[2]
end

function G.ConsumeStoredPill(pillId, slotIdx)
    local piles = G.state.pills[pillId]
    local slot = piles and piles[slotIdx]
    if not slot or slot[3] <= 0 then return false, "丹药不足" end
    local ok, msg = Cultivation.ConsumePill(G.state, pillId, slot[1])
    if not ok then
        G.Toast(msg, "bad")
        return false, msg
    end
    G.TakePillFromStorage(pillId, slotIdx)
    Audio.PlaySFX("success")
    local pname = Pills.byId[pillId] and Pills.byId[pillId].name or "丹药"
    local toastTxt = (msg and msg ~= "") and (pname .. "：" .. msg) or ("服下" .. pname)
    G.Toast(toastTxt, "good")
    Achievements.CheckAll(G.state)
    Save.SaveLocal(G.state)
    G.Bump()
    return true, msg
end

function G.SellStoredPill(pillId, slotIdx)
    local piles = G.state.pills[pillId]
    local slot = piles and piles[slotIdx]
    if not slot or slot[3] <= 0 then return false, "数量不足" end
    local price = Market.SellPrice(G.state, pillId, slot[1], slot[2])
    G.TakePillFromStorage(pillId, slotIdx)
    G.state.stones = G.state.stones + price
    if G.state.market then
        G.state.market.soldCount[pillId] = (G.state.market.soldCount[pillId] or 0) + 1
    end
    Audio.PlaySFX("click")
    G.Toast("售出灵石+" .. price, "gold")
    G.Bump()
    return true
end

function G.FeedCat(pillId, slotIdx)
    local piles = G.state.pills[pillId]
    local slot = piles and piles[slotIdx]
    if not slot or slot[3] <= 0 then return false end
    if pillId ~= "gancaotang" then
        Audio.PlaySFX("cat")
        G.Toast("阿橘嗅了嗅，扭头走了", "info")
        return false
    end
    G.TakePillFromStorage(pillId, slotIdx)
    G.state.cat.favor = (G.state.cat.favor or 0) + 5
    G.state.stats.fedCandy = (G.state.stats.fedCandy or 0) + 1
    Audio.PlaySFX("cat")
    G.Toast("阿橘开心吃掉甘草糖", "gold")
    Achievements.CheckAll(G.state)
    G.Bump()
    return true
end

function G.PetCat()
    G.state.cat.favor = (G.state.cat.favor or 0) + 1
    G.state.stats.catPetCount = (G.state.stats.catPetCount or 0) + 1
    Audio.PlaySFX("cat")
    local idx = 1 + ((G.state.stats.catPetCount - 1) % #StoryData.CAT_LINES)
    G.Toast(StoryData.CAT_LINES[idx], "info")
    Achievements.CheckAll(G.state)
    G.Bump()
end

function G.CombineFragment(pillId)
    local s = G.state
    if (s.fragments[pillId] or 0) < 3 then return false, "残页不足三张" end
    s.fragments[pillId] = s.fragments[pillId] - 3
    s.unlockedRecipes[pillId] = true
    Audio.PlaySFX("success")
    G.Toast("悟得" .. Pills.byId[pillId].name .. "方", "gold")
    G.Bump()
    return true
end

function G.UpgradeFurnace()
    local s = G.state
    if s.furnace >= 6 then return false, "已达六品绝巅" end
    local nextLv = s.furnace + 1
    local fl = Defs.FURNACE[nextLv]
    local matKey = "lucai_" .. nextLv
    if s.stones < fl.cost then return false, "灵石不足" end
    if (s.mats[matKey] or 0) < 1 then return false, "缺" .. Defs.GRADE_NAME[nextLv] .. "炉材" end
    s.stones = s.stones - fl.cost
    s.mats[matKey] = s.mats[matKey] - 1
    s.furnace = nextLv
    Audio.PlaySFX("breakthrough")
    G.Toast("丹炉晋升" .. Defs.GRADE_NAME[nextLv], "gold")
    Achievements.CheckAll(s)
    Save.SaveLocal(s)
    G.Bump()
    return true
end

function G.BuyAndPlaceDecor(decorId)
    local s = G.state
    local d = DecorData.byId[decorId]
    if not d then return false end
    if not s.decorOwned[decorId] then
        if s.stones < d.price then G.Toast("灵石不足", "bad"); return false end
        s.stones = s.stones - d.price
        s.decorOwned[decorId] = true
    end
    s.decorPlaced[d.slot] = decorId
    Achievements.CheckAll(s)
    G.Toast("已摆入" .. d.name, "good")
    G.Bump()
    return true
end

function G.RedeemCode(rawCode)
    local code = tostring(rawCode or ""):gsub("%s+", ""):upper()
    if code == "" then return false, "请输入兑换码" end
    local cfg = RedeemCodes[code]
    if not cfg then return false, "兑换码无效" end
    if G.state.redeemedCodes[code] then return false, "该码已领取过" end

    G.state.redeemedCodes[code] = true
    if cfg.stones then G.state.stones = G.state.stones + cfg.stones end
    if cfg.catFavor then G.state.cat.favor = (G.state.cat.favor or 0) + cfg.catFavor end
    for id, cnt in pairs(cfg.herbs or {}) do
        G.state.herbs[id] = (G.state.herbs[id] or 0) + cnt
        G.state.knownHerbs[id] = true
    end
    for id, cnt in pairs(cfg.frags or {}) do
        G.state.fragments[id] = (G.state.fragments[id] or 0) + cnt
    end
    Audio.PlaySFX("success")
    Save.SaveLocal(G.state)
    G.Bump()
    return true, cfg.desc
end

function G.SetAudio(kind, on)
    if kind == "bgm" then G.prefs.bgm = on else G.prefs.sfx = on end
    Audio.SetPrefs(G.prefs.bgm, G.prefs.sfx)
    Save.SavePrefs(G.prefs)
    G.Bump()
end

function G.MarkNotesRead()
    if UpdateNotes.MarkRead(G.state) then
        G.prefs.seenUpdateNoteId = G.state.settings.seenUpdateNoteId
        Save.SavePrefs(G.prefs)
        Save.SaveLocal(G.state)
        G.Bump()
    end
end

function G.HasUnreadNotes()
    return UpdateNotes.HasUnread(G.state)
end

function G.MarkGuideSeen(id)
    if not G.state or not id then return end
    G.state.flags = G.state.flags or {}
    G.state.flags.guidesSeen = G.state.flags.guidesSeen or {}
    G.state.flags.guidesSeen[id] = true
    Save.SaveLocal(G.state)
    G.Bump()
end

function G.MuteGuides(muted)
    if not G.state then return end
    G.state.flags = G.state.flags or {}
    G.state.flags.guideMuted = muted == true
    Save.SaveLocal(G.state)
    G.Bump()
end

function G.ResetGuides()
    if not G.state then return end
    G.state.flags = G.state.flags or {}
    G.state.flags.guidesSeen = {}
    G.state.flags.guideMuted = false
    Save.SaveLocal(G.state)
    G.Bump()
end

-- ---------------------------------------------------------------------------
-- 每帧更新（打坐修为 + 控火/丹劫 + 自动存档）
-- ---------------------------------------------------------------------------
function G.Update(dt)
    if not G.state then return end
    dt = min(max(dt or 0, 0), 0.05)

    -- 在线打坐修为
    local gained = Cultivation.Meditate(G.state, dt, false)
    if gained > 0 then G.Bump() end

    -- 控火模拟（新手引导对话打开时自动暂停计时）
    if G.screen == "fire" and G.fireSession and not G.guideOpen then
        Fire.Step(G.fireSession, dt)
        if G.fireSession.finished then
            G.FinishFireSession()
        end
    elseif G.screen == "tribulation" and G.tribSession and not G.guideOpen then
        Fire.StepTribulation(G.tribSession, dt)
        if G.tribSession.finished then
            G.FinishTribulation()
        end
    end

    Save.Tick(dt, G.screen == "room" and not G.modal and not G.guideOpen, G.ExportData)
end

return G
