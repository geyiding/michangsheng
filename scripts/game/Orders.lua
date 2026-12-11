-- ============================================================================
-- Orders：坊市/宗门/村落/神秘客 委托板（同时 3 单，节气刷新）
-- ============================================================================

local OrdersData = require("data/OrdersData")
local Pills = require("data/Pills")
local Defs = require("data/Defs")

local Orders = {}

local floor, min, max = math.floor, math.min, math.max

local function tierMinQ(tierId)
    for _, t in ipairs(Defs.TIERS) do
        if t.id == tierId then return t.min end
    end
    return 0
end

function Orders.RefreshBoard(state, rng)
    local realm = state.player.realm or 1
    local pool = {}
    for _, tpl in ipairs(OrdersData.TEMPLATES) do
        if tpl.grade <= max(1, realm) then
            if not tpl.xian or state.ascended then
                pool[#pool + 1] = tpl
            end
        end
    end
    if #pool == 0 then pool = OrdersData.TEMPLATES end

    local rfn = rng or math.random
    local out = {}
    local used = {}
    for i = 1, 3 do
        local pick = pool[1 + floor(rfn() * #pool)]
        local guard = 0
        while used[pick.pillId] and guard < 12 do
            pick = pool[1 + floor(rfn() * #pool)]
            guard = guard + 1
        end
        used[pick.pillId] = true
        local pill = Pills.byId[pick.pillId]
        local client = OrdersData.CLIENTS[pick.client]
        local rewardStones = max(20, floor((pill and pill.price or 20) * pick.count * client.mult))
        out[i] = {
            uid = (state.time.day or 0) .. "_" .. i,
            client = pick.client,
            pillId = pick.pillId,
            count = pick.count,
            minTier = pick.minTier,
            minQ = tierMinQ(pick.minTier),
            daysLeft = pick.days,
            rewardStones = rewardStones,
            rewardFama = pick.fama,
            rewardXinjing = pick.xinjing or 0,
            done = false,
        }
    end
    state.orders = out
    return out
end

function Orders.AdvanceDays(state, days)
    for _, o in ipairs(state.orders or {}) do
        if not o.done then
            o.daysLeft = o.daysLeft - days
        end
    end
end

--- 手动刷新委托板：花费灵石重抽三单（至少清掉一单已结束的委托才允许）
function Orders.RefreshCost()
    return 30
end

function Orders.CanRefresh(state)
    local blocked = 0
    for _, o in ipairs(state.orders or {}) do
        if o.done or o.daysLeft < 0 then blocked = blocked + 1 end
    end
    return blocked > 0
end

function Orders.RefreshManually(state, rng)
    if not Orders.CanRefresh(state) then return false, "委托尚在进行" end
    local cost = Orders.RefreshCost()
    if (state.stones or 0) < cost then return false, "灵石不足" end
    state.stones = state.stones - cost
    Orders.RefreshBoard(state, rng)
    return true, "已换新委托"
end

--- 检查库存里符合该委托品质的可用数量
function Orders.AvailableCount(state, ord)
    local piles = state.pills[ord.pillId]
    if not piles then return 0 end
    local sum = 0
    for _, slot in ipairs(piles) do
        if slot[1] >= ord.minQ then sum = sum + slot[3] end
    end
    return sum
end

--- 交付委托（从低到高消耗满足品质的丹药）
function Orders.Deliver(state, idx)
    local ord = state.orders and state.orders[idx]
    if not ord or ord.done then return false, "委托已结束" end
    if ord.daysLeft < 0 then return false, "委托已过期" end
    if Orders.AvailableCount(state, ord) < ord.count then
        return false, "合品丹药不足"
    end

    local piles = state.pills[ord.pillId]
    -- 排序确保先消耗低品质合格丹，保留高纹丹给玩家
    table.sort(piles, function(a, b) return a[1] < b[1] end)
    local rem = ord.count
    for i = 1, #piles do
        local slot = piles[i]
        if slot[1] >= ord.minQ and rem > 0 then
            local take = min(rem, slot[3])
            slot[3] = slot[3] - take
            rem = rem - take
        end
    end
    for i = #piles, 1, -1 do
        if piles[i][3] <= 0 then table.remove(piles, i) end
    end

    ord.done = true
    state.stones = state.stones + ord.rewardStones
    state.fame = (state.fame or 0) + ord.rewardFama
    if ord.rewardXinjing > 0 then
        state.player.attr.xinjing = state.player.attr.xinjing + ord.rewardXinjing
    end
    state.stats.ordersDone = (state.stats.ordersDone or 0) + 1
    return true, "灵石+" .. ord.rewardStones
end

return Orders
