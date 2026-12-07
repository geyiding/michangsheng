-- ============================================================================
-- CalendarData：24 节气、当令五行、节气时令活动
-- ============================================================================

local CalendarData = {}

CalendarData.DAYS_PER_TERM = 15
CalendarData.TERMS_PER_YEAR = 24
CalendarData.DAYS_PER_YEAR = 360

-- 每个节气 15 天：春木(1~5) 谷雨土(6) / 夏火(7~11) 大暑土(12) /
--               秋金(13~17) 霜降土(18) / 冬水(19~23) 大寒土(24)
CalendarData.TERMS = {
    { id = 1,  name = "立春", wx = "mu",   season = "spring" },
    { id = 2,  name = "雨水", wx = "mu",   season = "spring" },
    { id = 3,  name = "惊蛰", wx = "mu",   season = "spring" },
    { id = 4,  name = "春分", wx = "mu",   season = "spring" },
    { id = 5,  name = "清明", wx = "mu",   season = "spring" },
    { id = 6,  name = "谷雨", wx = "tu",   season = "spring" },
    { id = 7,  name = "立夏", wx = "huo",  season = "summer" },
    { id = 8,  name = "小满", wx = "huo",  season = "summer" },
    { id = 9,  name = "芒种", wx = "huo",  season = "summer" },
    { id = 10, name = "夏至", wx = "huo",  season = "summer" },
    { id = 11, name = "小暑", wx = "huo",  season = "summer" },
    { id = 12, name = "大暑", wx = "tu",   season = "summer" },
    { id = 13, name = "立秋", wx = "jin",  season = "autumn" },
    { id = 14, name = "处暑", wx = "jin",  season = "autumn" },
    { id = 15, name = "白露", wx = "jin",  season = "autumn" },
    { id = 16, name = "秋分", wx = "jin",  season = "autumn" },
    { id = 17, name = "寒露", wx = "jin",  season = "autumn" },
    { id = 18, name = "霜降", wx = "tu",   season = "autumn" },
    { id = 19, name = "立冬", wx = "shui", season = "winter" },
    { id = 20, name = "小雪", wx = "shui", season = "winter" },
    { id = 21, name = "大雪", wx = "shui", season = "winter" },
    { id = 22, name = "冬至", wx = "shui", season = "winter" },
    { id = 23, name = "小寒", wx = "shui", season = "winter" },
    { id = 24, name = "大寒", wx = "tu",   season = "winter" },
}

-- 时令活动（冬至腊八药粥、端午雄黄丹）
CalendarData.EVENTS = {
    {
        id = "duanwu",
        name = "端午药香",
        terms = { [9] = true, [10] = true }, -- 芒种 ~ 夏至
        desc = "端午制丹，可获艾草香囊陈设",
        rewardDecor = "decor_censer",
        bonusStones = 200,
    },
    {
        id = "dongzhi",
        name = "腊八药粥",
        terms = { [22] = true, [23] = true }, -- 冬至 ~ 小寒
        desc = "冬至暖炉，交付草药可得灵石",
        herbId = "huangjing",
        herbCount = 3,
        bonusStones = 350,
    },
}

return CalendarData
