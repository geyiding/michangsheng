-- ============================================================================
-- 全系统逻辑单测 + 双端存档防覆盖 + 广告看门狗 + 74 丹录可达性 + 蒙特卡洛
-- 运行：python3 tests/run_lua.py tests/test_systems.lua
-- ============================================================================

local Stubs = require("stubs")
local Defs = require("data/Defs")
local Herbs = require("data/Herbs")
local Pills = require("data/Pills")
local Std = require("data/StdLayouts")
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
local AdService = require("game/AdService")
local Save = require("game/Save")
local G = require("game/GameState")

local passed, failed = 0, 0
local function check(cond, msg)
    if cond then passed = passed + 1 else failed = failed + 1; print("✗ " .. msg) end
end

-- 简易内存文件系统与 JSON 解析桩，专供 Save 双端测试
local memFS = {}
local cloudStore = { ok = true, data = {} }
Save.SetIOBackend({
    dir = "mem/",
    read = function(p) return memFS[p] end,
    write = function(p, c) memFS[p] = c; return true end,
    remove = function(p) memFS[p] = nil; return true end,
    cloud = {
        available = function() return true end,
        batchGet = function(keys, cb)
            if not cloudStore.ok then cb(false, nil); return end
            local res = {}
            for _, k in ipairs(keys) do res[k] = cloudStore.data[k] end
            cb(true, res)
        end,
        batchSet = function(entries, cb)
            if not cloudStore.ok then cb(false, "err"); return end
            for _, e in ipairs(entries) do cloudStore.data[e.key] = e.val end
            cb(true)
        end,
    },
})

-- 简易递归下降 JSON 解析器，专供纯 Lua Save 单元测试
_G._TestJsonDecode = function(str)
    if type(str) ~= "string" or str == "" then return nil end
    local pos = 1
    local function skipWs()
        while pos <= #str and str:sub(pos, pos):match("%s") do pos = pos + 1 end
    end
    local parseVal
    local function parseStr()
        pos = pos + 1 -- skip "
        local out = {}
        while pos <= #str do
            local ch = str:sub(pos, pos)
            if ch == '"' then pos = pos + 1; return table.concat(out)
            elseif ch == '\\' then
                pos = pos + 1
                local esc = str:sub(pos, pos)
                if esc == "n" then out[#out + 1] = "\n"
                elseif esc == "r" then out[#out + 1] = "\r"
                elseif esc == "t" then out[#out + 1] = "\t"
                else out[#out + 1] = esc end
                pos = pos + 1
            else
                out[#out + 1] = ch; pos = pos + 1
            end
        end
        return table.concat(out)
    end
    local function parseArr()
        pos = pos + 1; local arr = {}; skipWs()
        if str:sub(pos, pos) == "]" then pos = pos + 1; return arr end
        while pos <= #str do
            arr[#arr + 1] = parseVal(); skipWs()
            local c = str:sub(pos, pos)
            if c == "]" then pos = pos + 1; return arr end
            pos = pos + 1; skipWs()
        end
        return arr
    end
    local function parseObj()
        pos = pos + 1; local obj = {}; skipWs()
        if str:sub(pos, pos) == "}" then pos = pos + 1; return obj end
        while pos <= #str do
            skipWs(); local k = parseStr(); skipWs(); pos = pos + 1; skipWs()
            obj[k] = parseVal(); skipWs()
            local c = str:sub(pos, pos)
            if c == "}" then pos = pos + 1; return obj end
            pos = pos + 1; skipWs()
        end
        return obj
    end
    parseVal = function()
        skipWs()
        local ch = str:sub(pos, pos)
        if ch == '"' then return parseStr()
        elseif ch == "{" then return parseObj()
        elseif ch == "[" then return parseArr()
        elseif str:sub(pos, pos + 3) == "true" then pos = pos + 4; return true
        elseif str:sub(pos, pos + 4) == "false" then pos = pos + 5; return false
        elseif str:sub(pos, pos + 3) == "null" then pos = pos + 4; return nil
        else
            local num = str:match("^-?%d+%.?%d*[eE]?[+-]?%d*", pos)
            if num and #num > 0 then pos = pos + #num; return tonumber(num) end
            return nil
        end
    end
    local ok, res = pcall(parseVal)
    return ok and res or nil
end

-- 1) 热惯性窑炉控火 + 炸炉 + 丹劫
do
    local fs = Fire.NewSession({ furnace = 3, herbTemp = 0, shenshi = 5, tutorialEasy = false })
    for _ = 1, 700 do
        local tgt = Fire.TargetT(fs, fs.t)
        local needT, _, _ = Fire.NeedDamperToggle(fs)
        if needT then Fire.ToggleDamper(fs) end
        if fs.T < tgt and fs.fuel < (fs.t < 6 and 1.3 or 3.6) and fs.rate < 120 then
            Fire.AddWood(fs)
        end
        Fire.Step(fs, 0.05)
        if fs.maturity >= 0.96 and Fire.CanStop(fs) then
            Fire.StopFire(fs, false)
            break
        end
    end
    check(fs.awaitCool and not fs.exploded, "稳火跟线达标应进入止火待冷")
    local sc = Fire.ChooseCool(fs, true)
    check(fs.finished and sc and sc >= 24, "精准控火急冷得分应 >=24, 实际 " .. tostring(sc))

    -- 缓冷路径验证
    local fsSlow = Fire.NewSession({ furnace = 2, herbTemp = 2 })
    for _ = 1, 700 do
        local tgt = Fire.TargetT(fsSlow, fsSlow.t)
        if fsSlow.T < tgt and fsSlow.fuel < 4.0 and fsSlow.rate < 120 then Fire.AddWood(fsSlow) end
        Fire.Step(fsSlow, 0.05)
        if fsSlow.maturity >= 0.95 and Fire.CanStop(fsSlow) then Fire.StopFire(fsSlow, false); break end
    end
    local scSlow = Fire.ChooseCool(fsSlow, false)
    check(fsSlow.finished and not fsSlow.quenchWen and scSlow >= 20, "缓冷应稳妥成丹, 实际 " .. tostring(scSlow))

    -- 猛投柴炸炉测试
    local fsExp = Fire.NewSession({ furnace = 1, herbTemp = 4 })
    for _ = 1, 200 do
        Fire.AddWood(fsExp)
        Fire.Step(fsExp, 0.05)
        if fsExp.exploded then break end
    end
    check(fsExp.exploded, "狂添柴过热应触发炸炉")

    -- 丹劫测试
    local tr = Fire.NewTribulation(3, 0.2)
    for _ = 1, 100 do
        if tr.ring <= tr.target and not tr.acted then Fire.TapTribulation(tr) end
        Fire.StepTribulation(tr, 0.05)
        if tr.finished then break end
    end
    check(tr.finished and tr.hits == 3 and tr.perfects == 3, "三道天雷全完美拦截")
end

-- 2) 日历节气与离线折算
do
    local s = G.NewState()
    check(Calendar.SeasonWx(s) == "mu", "立春应属木")
    Calendar.AdvanceDays(s, 15 * 5, true) -- 推到谷雨(第6节气)
    check(Calendar.CurrentTerm(s).name == "谷雨" and Calendar.SeasonWx(s) == "tu", "谷雨应属土")
    check(Calendar.CalcOfflineGardenDays(3600 * 20) == 30, "离线折算上限 30 天")
end

-- 3) 修行：服丹耐药、丹毒、闭关、突破、轮回
do
    local s = G.NewState()
    s.player.cult = 200
    -- 练气1->2->3
    check(Cultivation.AttemptBreak(s, nil, function() return 0.1 end).ok, "练气1层突破")
    s.player.cult = 300
    check(Cultivation.AttemptBreak(s, nil, function() return 0.1 end).ok, "练气2层突破")
    s.player.cult = 500
    -- 练气3层首次必成
    check(Cultivation.AttemptBreak(s).ok, "练气3层首次新手必成")

    -- 耐药递减
    local r0 = Cultivation.ResistFactor(s, "juqi")
    check(r0 == 1.0, "首颗耐药=1.0")
    Cultivation.ConsumePill(s, "juqi", 60)
    local r1 = Cultivation.ResistFactor(s, "juqi")
    check(math.abs(r1 - 0.85) < 1e-6, "第二颗耐药=0.85")
    s.player.dandu = 100
    local okFull = Cultivation.ConsumePill(s, "juqi", 60)
    check(not okFull, "丹毒100禁服加毒丹")
    local okClean = Cultivation.ConsumePill(s, "qingxindan", 60)
    check(okClean and s.player.dandu < 100, "清心丹可解毒")

    -- 闭关推进年岁和修为
    local age0 = s.player.age
    local g = Cultivation.Retreat(s, 1)
    check(g > 0 and s.player.age > age0 + 0.9, "闭关一年应涨修为与岁数")

    -- 轮回保留丹录
    s.known["juqi"] = { bestQ = 88, bestWen = 2, count = 5 }
    Cultivation.Rebirth(s, "juqi")
    check(s.rebirth == 1 and s.known["juqi"] ~= nil and s.unlockedRecipes["juqi"], "轮回保留丹录与前世丹方")

    -- 延寿丹检索 + 天机续寿广告限额 + 渡劫飞升判定
    s.pills.yishou = { { 60, 0, 1 } }
    s.pills.xuming = { { 60, 0, 2 } }
    local bestL, cntL = Cultivation.FindBestLifespanPill(s)
    check(cntL == 3 and bestL and bestL.pillId == "xuming" and bestL.years == 5, "延寿丹检索应选续命年数最高者")
    check(AdService.Remaining(s, "lifespan") == 2, "每日天机续寿广告限额应为2")

    -- 离线打坐上限封顶（不得暴涨跨层）
    local offS = G.NewState()
    local offGain = Cultivation.Meditate(offS, 8 * 3600, true)
    check(offGain > 0 and offGain <= math.floor(Cultivation.ReqCult(1, 1) * 1.2) + 1, "离线打坐单次应封顶在当前层需求×1.2内")

    -- 道友护法加成 + 突破预览 + 大境界破境失败按本层需求扣修为并攒底蕴
    s.player.realm = 2
    s.player.stage = 4
    s.player.cult = Cultivation.ReqCult(2, 4) * 2
    s.player.lifespan = 200
    s.player.breakPity = 0
    local pv = Cultivation.PreviewBreak(s, 60)
    check(pv and pv.ratePct == 60 and pv.lostLife == 20 and pv.lostCult == math.floor(Cultivation.ReqCult(2, 4) * 0.30), "突破预览应给出准确概率与本层30%扣修为")
    s.player.breakBoost = 15
    local rWithBoost = Cultivation.BreakRate(s, 60)
    s.player.breakBoost = 0
    local rNoBoost = Cultivation.BreakRate(s, 60)
    check(math.abs((rWithBoost - rNoBoost) - 0.15) < 1e-6, "道友护法应提升15%破境率")
    local brFail = Cultivation.AttemptBreak(s, 60, function() return 0.99 end)
    check(brFail and not brFail.ok and brFail.lostCult == pv.lostCult and brFail.lostLife == 20 and s.player.breakPity == 10, "破境失败应只扣本层30%修为并攒10%底蕴")
    local lifeAfterFail = s.player.lifespan
    local cultAfterFail = s.player.cult
    Cultivation.RestoreBreakLoss(s, brFail.lostCult, brFail.lostLife)
    check(s.player.lifespan == lifeAfterFail + 20 and s.player.cult == cultAfterFail + brFail.lostCult, "固本挽修应全额返还修为与寿元")

    -- 渡劫飞升判定
    s.player.realm = 6
    s.player.stage = 1
    s.player.cult = Cultivation.ReqCult(6, 1)
    local asc = Cultivation.AttemptBreak(s, 95, function() return 0.1 end)
    check(asc and asc.ok and asc.ascended and s.ascended, "渡劫期破境应触发飞升毕业标记")
end

-- 4) 药圃 + 坊市 + 历练 + 委托 + 天赋 + 成就 + 风水
do
    local s = G.NewState()
    s.stones = 500
    check(Garden.UnlockPlot(s, 4) and s.garden[4].unlocked, "开垦第4畦")
    s.seeds.huangjing = 2
    check(Garden.Plant(s, 4, "huangjing"), "播种黄精")
    Garden.AdvanceDays(s, 15, function() return 0.01 end) -- 触发5%灵株变异
    check(Garden.IsReady(s.garden[4]) and s.garden[4].spirit, "15天成熟且可变异灵株")
    local harv = Garden.Harvest(s, 4)
    check(harv and harv.spirit and (s.spiritHerbs.huangjing or 0) == 1, "收获灵株入库")

    -- 坊市购买与金丹拍卖
    local stones0 = s.stones
    check(Market.Buy(s, 1, 1) and s.stones < stones0, "坊市购药扣灵石")
    s.player.realm = 3
    check(Market.ListAuction(s, "juqi", 85, 2), "金丹极品可挂拍卖")
    local auc = Market.SettleAuctions(s, function() return 0.5 end)
    check(auc > 0, "下节气拍卖结算进账")

    -- 历练（4×3 迷雾盲盒 + 神识探查 + 深入下层 + 见好就收撤离 + 护命丹）
    local okT, ses = Travel.Start(s, "houshan", function() return 0.2 end)
    check(okT and #ses.tiles == 12 and ses.layer == 1 and ses.senseLeft >= 2, "后山秘境开启12格盲盒")
    local okSense, peekCnt = Travel.UseSense(s, ses, function() return 0.1 end)
    check(okSense and peekCnt >= 1, "神识探查透视气息")
    for idx = 1, 12 do
        if not ses.finished then
            Travel.RevealTile(s, ses, idx, function() return 0.2 end)
            if ses.pendingEvent then Travel.ResolveEvent(s, ses, "a", function() return 0.2 end) end
        end
    end
    if not ses.finished and ses.portalFound then
        local okDesc = Travel.Descend(s, ses, function() return 0.2 end)
        check(okDesc and ses.layer == 2 and ses.mult == 1.5, "踏入第2层收益倍率1.5")
        Travel.RevealTile(s, ses, 1, function() return 0.2 end)
        if ses.pendingEvent then Travel.ResolveEvent(s, ses, "b", function() return 0.2 end) end
    end
    if not ses.finished then
        Travel.Evacuate(s, ses)
    end
    check(ses.finished, "历练顺利结算")
    check(Travel.DurationDays(require("data/TravelData").byId.houshan) == 30 and Travel.DurationDays(require("data/TravelData").byId.kunlun) == 1080, "历练耗日按地区品阶梯增")

    -- 无限深入：第 4 层起继续生成，且收益倍率随深度递增
    local TD = require("data/TravelData")
    local deepCfg = TD.LayerConfig(10)
    check(deepCfg and deepCfg.counts.portal == 1 and deepCfg.mult > TD.LAYERS[3].mult, "第4层起无限生成且必有古门")
    s.player.attr.qixue, s.player.attr.qixueMax = 99999, 99999
    local okInf, sesInf = Travel.Start(s, "houshan", function() return 0.1 end)
    check(okInf, "无限秘境开启")
    sesInf.layer = 3 -- 模拟已探至第 3 层，继续向下验证无上限
    for layer = 4, 6 do
        sesInf.portalFound = true
        check(Travel.Descend(s, sesInf, function() return 0.1 end) and sesInf.layer == layer, "可无限深入第" .. layer .. "层")
        check(sesInf.mult > 2.2, "第" .. layer .. "层收益倍率提升")
    end
    Travel.Evacuate(s, sesInf)
    check(sesInf.finished and sesInf.evacuated, "无限深入后可正常撤离结算")

    -- 秘境神识补充 + 重伤金蝉脱壳保囊
    local okD, sesD = Travel.Start(s, "houshan", function() return 0.2 end)
    check(okD and Travel.RefillSense(sesD, 2) and sesD.senseLeft >= 4, "补神识可追加探查次数")
    s.player.attr.qixue = 1
    s.player.reviveCount = 0
    for idx = 1, 12 do
        if sesD.tiles[idx].kind == "beast" then
            Travel.RevealTile(s, sesD, idx, function() return 0.2 end, true)
            break
        end
    end
    check(sesD.pendingDefeat and not sesD.finished, "触发广告兜底时重伤应先挂起等待金蝉脱壳")
    check(Travel.ReviveByAd(s, sesD) and not sesD.pendingDefeat and s.player.attr.qixue > 1, "金蝉脱壳应满囊复活")

    s.pills.huichun = { { 60, 0, 2 } }
    local bestHeal, healCnt = Travel.FindBestHealPill(s)
    check(bestHeal and bestHeal.pillId == "huichun" and healCnt == 2, "可检索秘境随身回血丹")

    -- 失败逆转炉火重控火
    G.Init()
    G.ApplyRecipe("juqi")
    G.StartManualBrew()
    G.fireSession.exploded = true
    G.fireSession.finished = true
    local failR = G.FinishFireSession()
    check(failR and not failR.ok and G.RetryLastBrew() and G.screen == "fire" and G.fireSession ~= nil, "炼丹失败逆转炉火应免草药重开火候")

    -- 委托
    s.pills.juqi = { { 70, 0, 5 } }
    s.orders = { { uid = "1", client = "wang", pillId = "juqi", count = 3, minTier = "zhong", minQ = 40, daysLeft = 20, rewardStones = 90, rewardFama = 10, rewardXinjing = 0, done = false } }
    check(Orders.Deliver(s, 1) and s.orders[1].done, "委托交付成功")

    -- 委托刷新：全部在途时不可刷；出现已结/逾期单后可花灵石重抽
    s.orders = {
        { uid = "a", client = "wang", pillId = "juqi", count = 1, minTier = "zhong", minQ = 40, daysLeft = 20, rewardStones = 10, rewardFama = 1, rewardXinjing = 0, done = false },
        { uid = "b", client = "wang", pillId = "juqi", count = 1, minTier = "zhong", minQ = 40, daysLeft = 20, rewardStones = 10, rewardFama = 1, rewardXinjing = 0, done = false },
        { uid = "c", client = "wang", pillId = "juqi", count = 1, minTier = "zhong", minQ = 40, daysLeft = 20, rewardStones = 10, rewardFama = 1, rewardXinjing = 0, done = false },
    }
    check(not Orders.CanRefresh(s), "委托全在途时不可刷新")
    check(not Orders.RefreshManually(s), "全在途时刷新应被拒绝")
    s.orders[3].daysLeft = -5
    check(Orders.CanRefresh(s), "存在逾期委托时允许刷新")
    local stonesBefore = s.stones
    check(Orders.RefreshManually(s, function() return 0.3 end) and s.stones == stonesBefore - Orders.RefreshCost() and #s.orders == 3, "有结束委托时可刷新并扣灵石")
    s.orders[1].done = true
    check(Orders.CanRefresh(s), "存在已结委托时允许刷新")
    local okRef = Orders.RefreshManually(s, function() return 0.7 end)
    check(okRef and #s.orders == 3, "已结后刷新成功换新委托")

    -- 天赋 + 风水 + 成就（5 个不同槽位的五行陈设）
    s.danLevel = 5
    check(Talents.Upgrade(s, "danxin_1"), "天赋升级成功")
    for _, did in ipairs({ "decor_bell", "decor_screen", "decor_inkstone", "decor_censer", "decor_pottery" }) do
        local d = require("data/DecorData").byId[did]
        s.decorPlaced[d.slot] = did
    end
    local qB, allFive = Talents.FengshuiBonus(s, "jin")
    check(allFive and qB == 1, "五行俱全风水+1")
    Achievements.CheckAll(s)
    check(s.achievements["fengshui_5"] == true, "成就五行生辉自动解锁")
end

-- 5) 双端存档对齐 + 换设备防覆盖 + 保留时间戳 + 重置清空
do
    memFS = {}
    cloudStore = { ok = false, data = {} } -- 无本地档且云端报错
    local cbRes = nil
    Save.StartupSync(function(res) cbRes = res end)
    check(cbRes and cbRes.action == "need_confirm", "无本地档且云失败必须触发防覆盖确认弹窗")

    -- 云端有更领先的存档，本地无档 -> 拉取云档并保留原时间戳
    cloudStore.ok = true
    local remote = G.NewState()
    remote.savedAt = 1700000500
    remote.saveSeq = 9
    remote.stones = 9999
    cloudStore.data[Save.KEY_HAS] = 1
    cloudStore.data[Save.KEY_META] = Save._jsonEncode({ savedAt = 1700000500, saveSeq = 9, progress = 10000, version = 1 })
    cloudStore.data[Save.KEY_DATA] = Save._jsonEncode(remote)

    Save.StartupSync(function(res) cbRes = res end)
    check(cbRes and cbRes.action == "use_cloud" and cbRes.data.stones == 9999, "拉取领先云档")
    local peek = Save.PeekLocal()
    check(peek and peek.savedAt == 1700000500, "云档回写本地必须保留原时间戳")

    -- 重置后本地清空但 prefs 保留
    Save.SavePrefs({ bgm = false, sfx = true, seenUpdateNoteId = "abc" })
    Save.ResetAll()
    check(Save.PeekLocal() == nil, "ResetAll 后本地清空")
    local prefs = Save.LoadPrefs()
    check(prefs.bgm == false and prefs.seenUpdateNoteId == "abc", "ResetAll 保留 prefs")
end

-- 6) 激励广告防连点 + 10s 看门狗 + 取消防卡死
do
    local s = G.NewState()
    local rewarded = 0
    local capturedCb = nil
    AdService.SetPlatformInvoker(function(_, cb) capturedCb = cb; return true end)
    local ok1 = AdService.ShowRewarded(s, "fuyuan", { onReward = function() rewarded = rewarded + 1 end })
    local ok2 = AdService.ShowRewarded(s, "fuyuan", { onReward = function() rewarded = rewarded + 1 end })
    check(ok1 and not ok2, "广告并发防连点拦截")
    AdService.CancelActive("user_cancel")
    capturedCb({ success = true }) -- 迟到回调必须被丢弃
    check(rewarded == 0, "取消后迟到成功回调严禁发奖")

    -- 超时看门狗
    local failedReason = nil
    AdService.ShowRewarded(s, "fuyuan", { onFail = function(r) failedReason = r.reason end })
    for _ = 1, 220 do AdService.Update(0.05) end
    check(failedReason == "timeout" and not AdService.inFlight, "10s 看门狗超时解除锁定")
    AdService.SetPlatformInvoker(nil)
end

-- 7) 兑换码 + 更新公告指纹
do
    G.Init()
    local okCode = G.RedeemCode("luhuo666")
    local dupCode = G.RedeemCode("LUHUO666")
    check(okCode and not dupCode, "兑换码不区分大小写且防重复领取")
    check(G.HasUnreadNotes(), "初始未读更新公告")
    local id1 = UpdateNotes.LatestId()
    G.MarkNotesRead()
    check(not G.HasUnreadNotes() and id1 ~= "", "已读后红点消除")
end

-- 8) 74 条丹录全部可达 + 蒙特卡洛前期练气节奏验证
do
    local s = G.NewState()
    s.furnace = 6
    -- 验证 67 丹方均可成丹（其中纯阳/太阴需对应夏/冬节气）
    for _, p in ipairs(Pills.list) do
        local season = "mu"
        if p.cond == "summer" then season = "huo"
        elseif p.cond == "winter" then season = "shui" end
        local r = Alchemy.Evaluate(Std[p.id].grid, { furnace = 6, fire = 24, season = season, known = {} })
        check(r.ok and r.pill.id == p.id, "标准丹方可达：" .. p.id)
    end
    -- 验证 7 种废丹均可触发
    local fails = {
        { { [5] = "huangjing", [2] = "shengjiang", [8] = "shengjiang" }, { furnace = 1, fire = 20 }, "hot" },
        { { [5] = "huangjing", [2] = "huanglian", [8] = "huanglian" }, { furnace = 1, fire = 20 }, "cold" },
        -- 残丹：二品炉放 7 号当归(木)克 8 号黄精(土)，导致 guben 药力仅 0.75 < 1
        { { [5] = "huangjing", [2] = "gancao", [8] = "huangjing", [7] = "danggui" }, { furnace = 2, fire = 20 }, "weak" },
        { { [5] = "huangjing", [2] = "bohe" }, { furnace = 1, fire = 20 }, "mixed" },
        { { [5] = "huangjing", [4] = "danggui", [6] = "danggui" }, { furnace = 1, fire = 20 }, "ke" },
        { { [5] = "huangjing" }, { furnace = 1, fireResult = "explode" }, "explode" },
        { Std.juqi.grid, { furnace = 1, fire = 3 }, "raw" },
    }
    for _, c in ipairs(fails) do
        local r = Alchemy.Evaluate(c[1], c[2])
        check(not r.ok and r.fail == c[3], "废丹触发：" .. c[3])
    end

    -- 蒙特卡洛：按真实玩家节奏（前20炉一品丹+卖半数攒500灵石升二品炉，之后炼二品凝气/灵泉）
    local totalBrews = 0
    local trials = 20
    local pillCycle1 = { "juling", "juqi", "bigu" }
    local pillCycle2 = { "lingquan", "ningqi" }
    for _ = 1, trials do
        local ms = G.NewState()
        local brews = 0
        while ms.player.realm == 1 and brews < 60 do
            brews = brews + 1
            if brews == 18 then ms.furnace = 2 end
            local pid = (ms.furnace >= 2) and pillCycle2[1 + (brews % 2)] or pillCycle1[1 + (brews % 3)]
            local r = Alchemy.Evaluate(Std[pid].grid, { furnace = ms.furnace, fire = 22, season = "mu" })
            for _ = 1, r.yield do
                Cultivation.ConsumePill(ms, pid, r.quality)
            end
            Cultivation.Meditate(ms, 90, false)
            if ms.player.dandu >= 60 then
                Cultivation.ConsumePill(ms, "qingxindan", 70)
            end
            while ms.player.cult >= Cultivation.ReqCult(ms.player.realm, ms.player.stage) do
                if ms.player.realm == 1 and ms.player.stage == 9 then
                    ms.furnace = 2
                    local br = Cultivation.AttemptBreak(ms, 70, function() return 0.1 end)
                    if br.ok then break end
                else
                    Cultivation.AttemptBreak(ms, nil, function() return 0.1 end)
                end
            end
        end
        totalBrews = totalBrews + brews
    end
    local avgBrews = totalBrews / trials
    print(string.format("  蒙特卡洛练气→筑基平均需 %.1f 炉（约 %.1f 分钟）", avgBrews, avgBrews * 1.5))
    check(avgBrews <= 60, "练气到筑基应在 1.5 小时(60炉)内可达")
end

-- 8) 渐进式情景新手引导调度（序章问心 → 基础操作 → 进阶 + 免打扰/重开）
do
    local GuideData = require("data/GuideData")
    local s = G.NewState()
    check(GuideData.PickNext(s, "room") == "prologue", "初入丹房应先触发开局序章剧情")
    s.flags.guidesSeen.prologue = true
    check(GuideData.PickNext(s, "room") == "welcome", "序章读完后应接着触发师叔 welcome")
    s.flags.guidesSeen.welcome = true
    check(GuideData.PickNext(s, "room") == nil, "已读 welcome 且未出丹时不重复弹")
    check(GuideData.PickNext(s, "compose") == "compose_basic", "首进配伍触发基础配伍引导")
    check(GuideData.PickNext(s, "fire") == "fire_basic", "首进控火触发控火引导")
    check(GuideData.PickNext(s, "garden") == "garden_intro", "首进药圃触发药圃引导")
    check(GuideData.PickNext(s, "market") == "market_intro", "首进坊市触发王掌柜引导")
    check(GuideData.PickNext(s, "cultivate") == "cultivate_intro", "首进修行触发修行引导")
    check(GuideData.PickNext(s, "travel") == "travel_intro", "首进历练触发历练引导")
    s.flags.guidesSeen.compose_basic = true
    s.stats.brewSuccess = 1
    check(GuideData.PickNext(s, "room") == "first_pill", "首颗出丹后回丹房触发 first_pill")
    s.stats.brewSuccess = 3
    check(GuideData.PickNext(s, "compose") == "advanced_alchemy", "炼丹 3 炉后再进配伍触发进阶寒热/丹毒引导")
    s.flags.guidesSeen = {}
    s.flags.guideMuted = true
    check(GuideData.PickNext(s, "room") == nil, "暂不提示开启后不应弹窗")
end

print(string.format("test_systems: %d 通过, %d 失败", passed, failed))
if failed > 0 then error("test_systems 失败") end
