-- ============================================================================
-- Calendar：游戏内日历、24 节气、寿元与离线折算
-- ============================================================================

local CalData = require("data/CalendarData")

local Calendar = {}

local floor, min, max = math.floor, math.min, math.max

--- 初始化时间结构
function Calendar.NewTime()
    return {
        day = 0,       -- 累计行动天数
        term = 1,      -- 当前节气 1..24
        termDay = 1,   -- 节气内第几天 1..15
    }
end

--- 当前节气信息
function Calendar.CurrentTerm(state)
    local t = state and state.time and state.time.term or 1
    return CalData.TERMS[t] or CalData.TERMS[1]
end

--- 当令五行
function Calendar.SeasonWx(state)
    return Calendar.CurrentTerm(state).wx
end

--- 当令大季节 ("spring"/"summer"/"autumn"/"winter")
function Calendar.SeasonName(state)
    return Calendar.CurrentTerm(state).season
end

--- 推进游戏天数（行动消耗时间：炼丹 3 天、历练 15 天、闭关 N 年）
--- ageAdvance: 是否增加角色年龄（离线折算只推药圃/委托不老，故传 false）
--- onNewTerm: 可选回调 function(oldTerm, newTerm)
function Calendar.AdvanceDays(state, days, ageAdvance, onNewTerm)
    days = max(0, floor(days or 0))
    if days == 0 then return 0 end
    local tm = state.time
    local termChanges = 0

    for _ = 1, days do
        tm.day = tm.day + 1
        tm.termDay = tm.termDay + 1
        if tm.termDay > CalData.DAYS_PER_TERM then
            tm.termDay = 1
            local oldTerm = tm.term
            tm.term = (tm.term % CalData.TERMS_PER_YEAR) + 1
            termChanges = termChanges + 1
            if onNewTerm then onNewTerm(oldTerm, tm.term) end
        end
    end

    if ageAdvance ~= false and state.player then
        state.player.age = state.player.age + days / CalData.DAYS_PER_YEAR
    end

    return termChanges
end

--- 离线时间折算（只用于药圃与委托倒计时，每小时 2 天，上限 30 天）
function Calendar.CalcOfflineGardenDays(offlineSeconds)
    local hours = max(0, (offlineSeconds or 0) / 3600)
    return min(30, floor(hours * 2))
end

--- 寿元剩余比例（<= 0.10 时沙漏变红闪烁）
function Calendar.LifespanRatio(state)
    local p = state.player
    if not p or p.lifespan <= 0 then return 0 end
    return max(0, (p.lifespan - p.age) / p.lifespan)
end

function Calendar.IsLifespanWarning(state)
    return Calendar.LifespanRatio(state) <= 0.10
end

function Calendar.IsLifespanExhausted(state)
    local p = state.player
    return p and p.age >= p.lifespan
end

--- 格式化剩余寿元/年龄
function Calendar.FormatAge(state)
    local p = state.player
    return string.format("%d/%d岁", floor(p.age), floor(p.lifespan))
end

--- 检查当前节气激活的时令活动
function Calendar.ActiveEvent(state)
    local t = state.time and state.time.term or 1
    for _, ev in ipairs(CalData.EVENTS) do
        if ev.terms[t] then return ev end
    end
    return nil
end

return Calendar
