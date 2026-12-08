-- ============================================================================
-- AdService：激励广告状态机（防连点 + 广告加载中 + 可取消 + 10s 超时看门狗）
-- ============================================================================

local AdService = {
    inFlight = false,
    nextSeq = 0,
    activeReqId = 0,
    elapsed = 0,
    activeOpts = nil,
    LOAD_TIMEOUT = 10.0,
}

AdService.DAILY_LIMITS = {
    fuyuan        = 3, -- 福缘灵石
    extra         = 5, -- 出丹结算+1颗
    recover       = 3, -- 挽回50%药材
    spring        = 3, -- 药圃灵泉
    market        = 2, -- 坊市刷新
    lifespan      = 2, -- 天机续寿+15年
    travel_sense  = 3, -- 秘境补神识+2
    travel_revive = 2, -- 秘境金蝉脱壳保囊
    break_boost   = 2, -- 道友护法破境+15%
    break_save    = 2, -- 固本挽修保修为寿元
    retry_fire    = 3, -- 逆转炉火重控火
    offline_double = 3, -- 离线修为翻倍
}

-- 可由平台适配层注入；无 SDK 时返回未配置，测试可替换
local platformInvoker = nil
function AdService.SetPlatformInvoker(fn)
    platformInvoker = fn
end

function AdService.Remaining(state, slot)
    local cap = AdService.DAILY_LIMITS[slot] or 3
    local used = (state.adCounts and state.adCounts[slot]) or 0
    return math.max(0, cap - used)
end

local function finishActive(reqId, result)
    if reqId ~= AdService.activeReqId or not AdService.inFlight then return end
    local opts = AdService.activeOpts
    AdService.inFlight = false
    AdService.activeReqId = 0
    AdService.elapsed = 0
    AdService.activeOpts = nil
    if opts and opts.onRestore then opts.onRestore(result) end
    if result and result.success and opts and opts.onReward then
        opts.onReward(result)
    elseif opts and opts.onFail and (not result or not result.cancelled) then
        opts.onFail(result)
    end
end

function AdService.ShowRewarded(state, slot, opts)
    opts = opts or {}
    if AdService.inFlight then return false, "in_flight" end
    if AdService.Remaining(state, slot) <= 0 then
        if opts.onFail then opts.onFail({ success = false, reason = "daily_limit" }) end
        return false, "daily_limit"
    end

    AdService.nextSeq = AdService.nextSeq + 1
    local reqId = AdService.nextSeq
    AdService.inFlight = true
    AdService.activeReqId = reqId
    AdService.elapsed = 0
    AdService.activeOpts = opts
    if opts.onLoading then opts.onLoading() end

    local wrappedReward = opts.onReward
    opts.onReward = function(res)
        state.adCounts[slot] = (state.adCounts[slot] or 0) + 1
        if wrappedReward then wrappedReward(res) end
    end

    local invoker = platformInvoker
    if not invoker and type(_G.PlatformShowRewardVideoAd) == "function" then
        invoker = _G.PlatformShowRewardVideoAd
    end
    if not invoker and type(_G.common) == "table" and type(_G.common.showRewardedVideoAd) == "function" then
        invoker = function(unitId, cb)
            local ok = pcall(_G.common.showRewardedVideoAd, {
                adUnitId = unitId or slot,
                onSuccess = function(r) cb({ success = (r == nil or r.isEnded ~= false) }) end,
                onError = function() cb({ success = false, reason = "sdk_error" }) end,
            })
            return ok
        end
    end

    if not invoker then
        -- 离线/未接入平台广告单元时直接告知暂未就绪，绝不静默发奖
        finishActive(reqId, { success = false, reason = "no_ad_sdk" })
        return false, "no_ad_sdk"
    end

    local ok = invoker(opts.adUnitId or slot, function(res)
        finishActive(reqId, res or { success = false })
    end)
    if ok == false then
        finishActive(reqId, { success = false, reason = "sdk_rejected" })
        return false, "sdk_rejected"
    end
    return true
end

function AdService.CancelActive(reason)
    if not AdService.inFlight then return end
    finishActive(AdService.activeReqId, { success = false, cancelled = true, reason = reason or "user_cancel" })
end

function AdService.Update(dt)
    if not AdService.inFlight then return end
    AdService.elapsed = AdService.elapsed + math.min(math.max(dt or 0, 0), 0.05)
    if AdService.elapsed >= AdService.LOAD_TIMEOUT then
        finishActive(AdService.activeReqId, { success = false, reason = "timeout" })
    end
end

return AdService
