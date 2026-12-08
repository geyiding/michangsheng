-- ============================================================================
-- TravelData：8 处历练地点、无限层秘境盲盒盘面与奇遇秘匣（每句 ≤ 18 字）
-- ============================================================================

local TravelData = {}

TravelData.LOCATIONS = {
    {
        id = "houshan", name = "后山", reqRealm = 1, reqStage = 1,
        pos = { 0.28, 0.84 }, matGrade = 1, desc = "青草遍地，新手采药",
        herbs = { "huangjing", "gancao", "danggui", "bohe", "shengjiang" },
        frags = { "juqi", "huichun", "bigu", "yangyuan", "pozhang" },
        dmg = 8,
    },
    {
        id = "qingshi", name = "青石涧", reqRealm = 1, reqStage = 3,
        pos = { 0.68, 0.75 }, matGrade = 1, desc = "清溪怪石，药农常往",
        herbs = { "gouqi", "mahuang", "huanglian", "fuling", "heshouwu" },
        frags = { "ningqi", "lingquan", "xisui", "zhuji" },
        dmg = 15,
    },
    {
        id = "chiyan", name = "赤焰谷", reqRealm = 2, reqStage = 1,
        pos = { 0.25, 0.64 }, matGrade = 2, desc = "地火喷涌，火性灵草",
        herbs = { "chixueteng", "chongxiao", "huolingguo", "xuelingzhi", "fengxuehua" },
        frags = { "zhuji", "huayu", "ningjin", "xuanling" },
        dmg = 35,
    },
    {
        id = "hantan", name = "寒潭", reqRealm = 2, reqStage = 1,
        pos = { 0.72, 0.55 }, matGrade = 2, desc = "寒雾冰晶，寒性宝药",
        herbs = { "shihu", "tiegucao", "xuelian", "bingxinlian", "xuanbinghua" },
        frags = { "jingxin", "tiegu", "xuming", "bingxin" },
        dmg = 38,
    },
    {
        id = "yunwu", name = "云雾山", reqRealm = 3, reqStage = 1,
        pos = { 0.34, 0.44 }, matGrade = 3, desc = "云海深处，千年灵药",
        herbs = { "tianma", "zilingzhi", "qiannianshen", "jiuyezhi", "dilonggen", "zijinteng", "yuehuacao", "zifulinggen" },
        frags = { "ningjin", "zifu", "huisheng", "huaying" },
        dmg = 80,
    },
    {
        id = "guzhan", name = "古战场", reqRealm = 4, reqStage = 1,
        pos = { 0.66, 0.34 }, matGrade = 4, desc = "残魂遗宝，四品灵根",
        herbs = { "qixingcao", "taisui", "putiye", "longlinguo" },
        frags = { "huaying", "jinyuan", "taiqing", "putiwudao" },
        dmg = 220,
    },
    {
        id = "donghai", name = "东海仙岛", reqRealm = 5, reqStage = 1,
        pos = { 0.32, 0.23 }, matGrade = 5, desc = "潮汐有时，五品仙株",
        herbs = { "hanyuegui", "guixucao", "chilongxian", "huanhuncao", "jinwuguo" },
        frags = { "huashen", "tianyuan", "jiuzhuan", "zaohua" },
        dmg = 650,
    },
    {
        id = "kunlun", name = "昆仑墟", reqRealm = 6, reqStage = 1,
        pos = { 0.54, 0.13 }, matGrade = 6, desc = "天劫余波，神药所在",
        herbs = { "tianxingteng", "xuanhuangshisui", "qinglianzi", "buzhoushisui", "jiutianxuanzhi", "taiyinyuehua", "jianmuzhi", "fusangguo", "xingheru", "hundunlianxin", "longyuancao" },
        frags = { "dujie", "hunyuan", "hongmeng", "changsheng" },
        dmg = 1800,
    },
}

TravelData.byId = {}
for i, loc in ipairs(TravelData.LOCATIONS) do
    loc.index = i
    TravelData.byId[loc.id] = loc
end

-- 秘境前三层基础配置（每层 4×3 = 12 格迷雾石板）；第 4 层起由 LayerConfig 无限生成
TravelData.LAYERS = {
    {
        layer = 1, name = "外围", mult = 1.0, dmgMult = 0.85,
        counts = { portal = 1, herb = 4, stone = 2, spring = 1, chest = 1, frag = 1, beast = 2 },
    },
    {
        layer = 2, name = "腹地", mult = 1.5, dmgMult = 1.15,
        counts = { portal = 1, herb = 3, mat = 1, stone = 1, spring = 1, chest = 1, frag = 1, beast = 3 },
    },
    {
        layer = 3, name = "深处", mult = 2.2, dmgMult = 1.45,
        counts = { portal = 1, herb = 1, mat = 2, stone = 1, spring = 1, chest = 1, frag = 2, beast = 3 },
    },
}

-- 第 4 层起无限深入：层名循环、收益与危险随深度线性增长，石板构成固定且必有古门
---@type string[]
local DEEP_NAMES = { "深渊", "幽冥", "黄泉", "忘川", "无间" }

function TravelData.LayerConfig(layerIdx)
    local cfg = TravelData.LAYERS[layerIdx]
    if cfg then return cfg end
    local extra = layerIdx - #TravelData.LAYERS
    return {
        layer = layerIdx,
        name = DEEP_NAMES[1 + (extra - 1) % #DEEP_NAMES],
        mult = 2.2 + 0.55 * extra,
        dmgMult = 1.45 + 0.22 * extra,
        counts = { portal = 1, herb = 2, mat = 1, stone = 1, spring = 1, chest = 1, frag = 2, beast = 3 },
    }
end

-- 秘匣奇遇（二选一，每句 ≤ 16 字，按钮 ≤ 6 字）
TravelData.CHEST_EVENTS = {
    {
        id = "sealed_box", title = "封印金匣",
        desc = "古匣封禁严密，稳取还是强启？",
        aText = "稳取灵草", bText = "耗血强启",
    },
    {
        id = "old_farmer", title = "游方散修",
        desc = "散修背篓藏珍，愿以灵石相换",
        aText = "请教采药", bText = "20石换囊",
    },
    {
        id = "ancient_ash", title = "古炉残阵",
        desc = "废墟残鼎尚有温热炉灰与残页",
        aText = "拾取残页", bText = "收取炉灰",
    },
    {
        id = "spirit_rabbit", title = "灵兔藏宝",
        desc = "灵兔守着洞口，追寻还是结缘？",
        aText = "赠草结缘", bText = "施法追宝",
    },
}

TravelData.EVENTS = TravelData.CHEST_EVENTS

return TravelData
