-- ============================================================================
-- Garden：9 畦药圃（初开 3 畦）、种植、当令+30%、5% 灵株变异、灵泉加速
-- ============================================================================

local Herbs = require("data/Herbs")
local Calendar = require("game/Calendar")

local Garden = {}

local floor, min = math.floor, math.min

Garden.MAX_PLOTS = 9
Garden.UNLOCK_COSTS = { 0, 0, 0, 200, 1000, 5000, 20000, 80000, 300000 }

function Garden.NewPlots()
    local plots = {}
    for i = 1, Garden.MAX_PLOTS do
        plots[i] = {
            unlocked = (i <= 3),
            herbId = nil,
            progress = 0,     -- 已生长天数（浮点）
            growDays = 0,
            spirit = false,   -- 是否变异灵株
        }
    end
    return plots
end

function Garden.UnlockCost(idx)
    return Garden.UNLOCK_COSTS[idx] or 300000
end

function Garden.UnlockPlot(state, idx)
    local plot = state.garden[idx]
    if not plot or plot.unlocked then return false, "已开垦" end
    local cost = Garden.UnlockCost(idx)
    if state.stones < cost then return false, "灵石不足" end
    state.stones = state.stones - cost
    plot.unlocked = true
    return true
end

function Garden.Plant(state, idx, herbId)
    local plot = state.garden[idx]
    if not plot or not plot.unlocked then return false, "未开垦" end
    if plot.herbId then return false, "已有药材" end
    local h = Herbs.byId[herbId]
    if not h or not h.grow then return false, "不可种植" end
    local seeds = state.seeds or {}
    if (seeds[herbId] or 0) <= 0 then return false, "种子不足" end
    seeds[herbId] = seeds[herbId] - 1
    plot.herbId = herbId
    plot.progress = 0
    plot.growDays = h.grow
    plot.spirit = false
    return true
end

function Garden.AdvanceDays(state, days, rng)
    if days <= 0 then return end
    local wx = Calendar.SeasonWx(state)
    for _, plot in ipairs(state.garden) do
        if plot.unlocked and plot.herbId and plot.progress < plot.growDays then
            local h = Herbs.byId[plot.herbId]
            local mult = (h and h.wx == wx) and 1.3 or 1.0
            plot.progress = min(plot.growDays, plot.progress + days * mult)
            if plot.progress >= plot.growDays and not plot.spiritRolled then
                plot.spiritRolled = true
                local r = rng and rng() or math.random()
                if r < 0.05 then plot.spirit = true end
            end
        end
    end
end

function Garden.IsReady(plot)
    return plot and plot.unlocked and plot.herbId ~= nil and plot.progress >= plot.growDays
end

function Garden.Harvest(state, idx)
    local plot = state.garden[idx]
    if not Garden.IsReady(plot) then return nil end
    local hid = plot.herbId
    local spirit = plot.spirit
    state.herbs[hid] = (state.herbs[hid] or 0) + 1
    state.knownHerbs[hid] = true
    if spirit then
        state.spiritHerbs[hid] = (state.spiritHerbs[hid] or 0) + 1
        state.knownSpiritHerbs[hid] = true
        state.stats.spiritHarvested = (state.stats.spiritHarvested or 0) + 1
    end
    -- 收获时 60% 掉一颗种子回本
    if math.random() < 0.60 then
        state.seeds[hid] = (state.seeds[hid] or 0) + 1
    end
    plot.herbId = nil
    plot.progress = 0
    plot.growDays = 0
    plot.spirit = false
    plot.spiritRolled = nil
    return { herbId = hid, spirit = spirit }
end

function Garden.HarvestAll(state)
    local got = {}
    for i = 1, Garden.MAX_PLOTS do
        local r = Garden.Harvest(state, i)
        if r then got[#got + 1] = r end
    end
    return got
end

function Garden.WaterSpring(state, idx, byAd)
    local plot = state.garden[idx]
    if not plot or not plot.unlocked or not plot.herbId then return false, "请先选已种畦位" end
    if plot.progress >= plot.growDays then return false, "已成熟" end
    if not byAd then
        if (state.springLeft or 0) <= 0 then return false, "本节气灵泉已尽" end
        state.springLeft = state.springLeft - 1
    end
    plot.progress = min(plot.growDays, plot.progress + 5)
    if plot.progress >= plot.growDays and not plot.spiritRolled then
        plot.spiritRolled = true
        if math.random() < 0.05 then plot.spirit = true end
    end
    return true
end

function Garden.ReadyCount(state)
    local n = 0
    for _, plot in ipairs(state.garden or {}) do
        if Garden.IsReady(plot) then n = n + 1 end
    end
    return n
end

return Garden
