-- ============================================================================
-- Market：坊市货架、节气浮动、卖丹递减、金丹拍卖行
-- ============================================================================

local Defs = require("data/Defs")
local Herbs = require("data/Herbs")
local Pills = require("data/Pills")
local Calendar = require("game/Calendar")

local Market = {}

local floor, min, max = math.floor, math.min, math.max

--- 生成本节气货架（按玩家境界开放对应品阶，并随节气波动 ±30%、当令 -15%）
function Market.BuildStock(state, rng)
    local realm = state.player.realm or 1
    local maxGrade = max(1, min(6, realm + 1))
    local wx = Calendar.SeasonWx(state)
    local items = {}
    local rfn = rng or math.random

    -- 药材（1~maxGrade，五六品稀有上架）
    for _, h in ipairs(Herbs.list) do
        if h.grade <= maxGrade then
            if h.grade <= 4 or rfn() < 0.45 then
                local fluc = 0.70 + rfn() * 0.60
                if h.wx == wx then fluc = fluc * 0.85 end
                local price = max(1, floor(h.price * fluc + 0.5))
                local qty = (h.grade == 1) and 12 or ((h.grade <= 3) and 6 or 2)
                items[#items + 1] = {
                    kind = "herb", id = h.id, name = h.name, grade = h.grade,
                    price = price, qty = qty, wx = h.wx, discount = (h.wx == wx),
                }
            end
        end
    end

    -- 种子（仅可种植的 1~4 品）
    for _, h in ipairs(Herbs.list) do
        if h.grow and h.grade <= maxGrade then
            local price = max(1, floor(h.price * 0.65 + 0.5))
            items[#items + 1] = {
                kind = "seed", id = h.id, name = h.name .. "种", grade = h.grade,
                price = price, qty = 5,
            }
        end
    end

    -- 未知常规丹方卷轴（挑选 2~3 个同阶可买丹方）
    local addedRecipes = 0
    for _, p in ipairs(Pills.list) do
        if not p.hidden and p.grade <= realm and not state.unlockedRecipes[p.id] and addedRecipes < 3 then
            addedRecipes = addedRecipes + 1
            items[#items + 1] = {
                kind = "recipe", id = p.id, name = p.name .. "方", grade = p.grade,
                price = max(30, floor(p.price * 1.8)), qty = 1,
            }
        end
    end

    -- 炉材（至多比当前炉品高 1 级）
    local fLv = state.furnace or 1
    if fLv < 6 then
        local targetG = fLv + 1
        local baseCost = math.floor((Defs.FURNACE[targetG].cost or 500) * 0.25)
        items[#items + 1] = {
            kind = "mat", id = "lucai_" .. targetG, name = Defs.GRADE_NAME[targetG] .. "炉材",
            grade = targetG, price = max(60, baseCost), qty = 2,
        }
    end

    state.market = {
        items = items,
        soldCount = {}, -- 同种丹本节气连续卖出次数
    }
    return state.market
end

function Market.Buy(state, idx, count)
    count = count or 1
    local m = state.market
    local item = m and m.items[idx]
    if not item or item.qty < count then return false, "货架余量不足" end
    local cost = item.price * count
    if state.stones < cost then return false, "灵石不足" end

    state.stones = state.stones - cost
    item.qty = item.qty - count
    if item.kind == "herb" then
        state.herbs[item.id] = (state.herbs[item.id] or 0) + count
        state.knownHerbs[item.id] = true
    elseif item.kind == "seed" then
        state.seeds[item.id] = (state.seeds[item.id] or 0) + count
    elseif item.kind == "recipe" then
        state.unlockedRecipes[item.id] = true
    elseif item.kind == "mat" then
        state.mats[item.id] = (state.mats[item.id] or 0) + count
    end
    return true, "购入" .. item.name
end

--- 计算丹药当前售价（考虑品质、丹纹与同种连续卖出递减）
function Market.SellPrice(state, pillId, quality, wen)
    local p = Pills.byId[pillId]
    if not p then return 1 end
    if p.fail then return p.price or 1 end
    local tier = Defs.TIERS[1]
    for _, t in ipairs(Defs.TIERS) do
        if quality >= t.min then tier = t end
    end
    local soldN = (state.market and state.market.soldCount and state.market.soldCount[pillId]) or 0
    local decay = max(0.4, 1.0 - soldN * 0.03)
    local wenMult = 1 + (wen or 0) * 0.10
    return max(1, floor(p.price * tier.price * wenMult * decay + 0.5))
end

--- 金丹解锁拍卖行：挂单极品/神品丹，下一节气 ×1.2~1.8 结算
function Market.ListAuction(state, pillId, quality, wen)
    if (state.player.realm or 1) < 3 then return false, "金丹期解锁拍卖" end
    if (quality or 0) < 80 then return false, "仅收极品神品丹" end
    state.auctions = state.auctions or {}
    if #state.auctions >= 5 then return false, "拍卖位已满" end
    local base = Market.SellPrice(state, pillId, quality, wen)
    state.auctions[#state.auctions + 1] = { pillId = pillId, quality = quality, wen = wen, basePrice = base }
    return true
end

function Market.SettleAuctions(state, rng)
    local list = state.auctions or {}
    if #list == 0 then return 0 end
    local rfn = rng or math.random
    local total = 0
    for _, a in ipairs(list) do
        local mult = 1.2 + rfn() * 0.6
        total = total + floor(a.basePrice * mult + 0.5)
    end
    state.stones = state.stones + total
    state.auctions = {}
    return total
end

return Market
