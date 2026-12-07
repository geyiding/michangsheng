-- ============================================================================
-- TravelData：8 处历练地点、解锁境界、掉落池与二选一事件卡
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

-- 通用 + 特色事件卡模板（每句严格 ≤ 20 字）
TravelData.EVENTS = {
    {
        id = "herb_patch", kind = "gather", title = "发现药丛",
        desc = "岩缝长出灵草，采还是寻根",
        aText = "采叶即走", bText = "深挖根茎",
    },
    {
        id = "old_farmer", kind = "npc", title = "遇老药农",
        desc = "老药农背篓采药，邀你换物",
        aText = "赠石换方", bText = "请教药理",
    },
    {
        id = "rabbit", kind = "encounter", title = "灵兔叼药",
        desc = "灰兔叼走灵草，追还是放",
        aText = "施法追回", bText = "赠草结缘",
    },
    {
        id = "trap_hazard", kind = "hazard", title = "地煞险境",
        desc = "前方灵气紊乱，需小心应对",
        aText = "护体硬闯", bText = "绕路缓行",
    },
    {
        id = "rest_spring", kind = "rest", title = "山涧灵泉",
        desc = "泉水清冽，饮下可复气血",
        aText = "饮泉调息", bText = "取水洗药",
    },
    {
        id = "ancient_ash", kind = "wonder", title = "古炉遗灰",
        desc = "废墟残鼎中有温热灰烬",
        aText = "收集炉灰", bText = "搜寻残页",
    },
}

return TravelData
