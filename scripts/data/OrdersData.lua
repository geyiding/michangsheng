-- ============================================================================
-- OrdersData：4 位委托人 + 按品阶组织的委托模板
-- ============================================================================

local OrdersData = {}

OrdersData.CLIENTS = {
    wang    = { id = "wang",    name = "王掌柜",   badge = "坊市", avatar = "npc_wang",    mult = 1.45 },
    zhishi  = { id = "zhishi",  name = "青云执事", badge = "宗门", avatar = "npc_zhishi",  mult = 1.60 },
    village = { id = "village", name = "山脚村老", badge = "凡尘", avatar = "npc_yaonong", mult = 1.30, merit = 1 },
    shenmi  = { id = "shenmi",  name = "神秘客",   badge = "隐世", avatar = "npc_shenmi",  mult = 2.00 },
}

-- 按品阶定义委托池（共计 ~60 条变体组合）
OrdersData.TEMPLATES = {
    -- 一品委托
    { grade = 1, client = "wang",    pillId = "juqi",       count = 3, minTier = "zhong", days = 30, fama = 10 },
    { grade = 1, client = "wang",    pillId = "juling",     count = 2, minTier = "zhong", days = 30, fama = 12 },
    { grade = 1, client = "village", pillId = "bigu",       count = 3, minTier = "xia",   days = 30, fama = 10, xinjing = 1 },
    { grade = 1, client = "village", pillId = "huichun",    count = 2, minTier = "zhong", days = 30, fama = 10, xinjing = 1 },
    { grade = 1, client = "zhishi",  pillId = "pozhang",    count = 1, minTier = "shang", days = 45, fama = 18 },
    { grade = 1, client = "wang",    pillId = "yangyuan",   count = 2, minTier = "zhong", days = 30, fama = 12 },
    { grade = 1, client = "wang",    pillId = "ningshendan",count = 2, minTier = "zhong", days = 30, fama = 12 },
    { grade = 1, client = "zhishi",  pillId = "qingxindan", count = 2, minTier = "shang", days = 35, fama = 15 },
    { grade = 1, client = "wang",    pillId = "duangu",     count = 2, minTier = "zhong", days = 30, fama = 12 },
    { grade = 1, client = "shenmi",  pillId = "gancaotang", count = 1, minTier = "zhong", days = 45, fama = 25 },

    -- 二品委托
    { grade = 2, client = "zhishi",  pillId = "zhuji",      count = 1, minTier = "shang", days = 45, fama = 35 },
    { grade = 2, client = "wang",    pillId = "ningqi",     count = 2, minTier = "zhong", days = 35, fama = 24 },
    { grade = 2, client = "wang",    pillId = "lingquan",   count = 2, minTier = "shang", days = 40, fama = 28 },
    { grade = 2, client = "village", pillId = "huayu",      count = 2, minTier = "zhong", days = 30, fama = 20, xinjing = 1 },
    { grade = 2, client = "zhishi",  pillId = "xisui",      count = 2, minTier = "shang", days = 40, fama = 28 },
    { grade = 2, client = "wang",    pillId = "yanghun",    count = 2, minTier = "zhong", days = 35, fama = 24 },
    { grade = 2, client = "zhishi",  pillId = "qiling",     count = 1, minTier = "shang", days = 40, fama = 26 },
    { grade = 2, client = "village", pillId = "jingxin",    count = 2, minTier = "zhong", days = 35, fama = 22, xinjing = 1 },
    { grade = 2, client = "wang",    pillId = "tiegu",      count = 2, minTier = "zhong", days = 35, fama = 24 },
    { grade = 2, client = "shenmi",  pillId = "yinyang",    count = 1, minTier = "shang", days = 60, fama = 45 },

    -- 三品委托
    { grade = 3, client = "zhishi",  pillId = "ningjin",    count = 1, minTier = "shang", days = 60, fama = 60 },
    { grade = 3, client = "wang",    pillId = "xuanling",   count = 2, minTier = "zhong", days = 45, fama = 42 },
    { grade = 3, client = "wang",    pillId = "zifu",       count = 1, minTier = "shang", days = 45, fama = 48 },
    { grade = 3, client = "village", pillId = "huisheng",   count = 2, minTier = "zhong", days = 45, fama = 40, xinjing = 1 },
    { grade = 3, client = "zhishi",  pillId = "dinghun",    count = 2, minTier = "shang", days = 45, fama = 46 },
    { grade = 3, client = "wang",    pillId = "kaiqiao",    count = 1, minTier = "shang", days = 45, fama = 45 },
    { grade = 3, client = "zhishi",  pillId = "bingxin",    count = 2, minTier = "shang", days = 45, fama = 46 },
    { grade = 3, client = "wang",    pillId = "jingang",    count = 2, minTier = "zhong", days = 45, fama = 42 },
    { grade = 3, client = "shenmi",  pillId = "wuxinggy",   count = 1, minTier = "shang", days = 75, fama = 80 },
    { grade = 3, client = "shenmi",  pillId = "junchen",    count = 1, minTier = "shang", days = 75, fama = 80 },

    -- 四品委托
    { grade = 4, client = "zhishi",  pillId = "huaying",    count = 1, minTier = "shang", days = 75, fama = 110 },
    { grade = 4, client = "wang",    pillId = "jinyuan",    count = 2, minTier = "zhong", days = 60, fama = 80 },
    { grade = 4, client = "wang",    pillId = "taiqing",    count = 1, minTier = "shang", days = 60, fama = 85 },
    { grade = 4, client = "zhishi",  pillId = "longxue",    count = 2, minTier = "shang", days = 60, fama = 85 },
    { grade = 4, client = "wang",    pillId = "tianxin",    count = 2, minTier = "zhong", days = 60, fama = 80 },
    { grade = 4, client = "zhishi",  pillId = "putiwudao",  count = 1, minTier = "shang", days = 60, fama = 90 },
    { grade = 4, client = "wang",    pillId = "yuqing",     count = 2, minTier = "zhong", days = 60, fama = 80 },
    { grade = 4, client = "wang",    pillId = "longgu",     count = 2, minTier = "zhong", days = 60, fama = 80 },
    { grade = 4, client = "shenmi",  pillId = "jiugong",    count = 1, minTier = "ji",    days = 90, fama = 140 },
    { grade = 4, client = "shenmi",  pillId = "chunyang",   count = 1, minTier = "shang", days = 90, fama = 130 },

    -- 五品委托
    { grade = 5, client = "zhishi",  pillId = "huashen",    count = 1, minTier = "shang", days = 90, fama = 180 },
    { grade = 5, client = "wang",    pillId = "tianyuan",   count = 1, minTier = "shang", days = 75, fama = 130 },
    { grade = 5, client = "wang",    pillId = "dayan",      count = 1, minTier = "shang", days = 75, fama = 140 },
    { grade = 5, client = "zhishi",  pillId = "jiuzhuan",   count = 1, minTier = "shang", days = 90, fama = 160 },
    { grade = 5, client = "wang",    pillId = "zaohua",     count = 1, minTier = "zhong", days = 75, fama = 125 },
    { grade = 5, client = "wang",    pillId = "ziji",       count = 1, minTier = "shang", days = 75, fama = 135 },
    { grade = 5, client = "zhishi",  pillId = "taisu",      count = 1, minTier = "shang", days = 75, fama = 135 },
    { grade = 5, client = "wang",    pillId = "xuanhuang",  count = 1, minTier = "zhong", days = 75, fama = 130 },
    { grade = 5, client = "shenmi",  pillId = "taiyin",     count = 1, minTier = "ji",    days = 105, fama = 220 },

    -- 六品委托
    { grade = 6, client = "zhishi",  pillId = "dujie",      count = 1, minTier = "ji",    days = 120, fama = 350 },
    { grade = 6, client = "wang",    pillId = "hunyuan",    count = 1, minTier = "shang", days = 90,  fama = 240 },
    { grade = 6, client = "wang",    pillId = "hongmeng",   count = 1, minTier = "shang", days = 90,  fama = 260 },
    { grade = 6, client = "zhishi",  pillId = "changsheng", count = 1, minTier = "ji",    days = 105, fama = 300 },
    { grade = 6, client = "wang",    pillId = "niepan",     count = 1, minTier = "shang", days = 90,  fama = 250 },
    { grade = 6, client = "wang",    pillId = "taixu",      count = 1, minTier = "shang", days = 90,  fama = 245 },
    { grade = 6, client = "zhishi",  pillId = "taiyi",      count = 1, minTier = "shang", days = 90,  fama = 240 },
    { grade = 6, client = "shenmi",  pillId = "daoxin",     count = 1, minTier = "shen",  days = 150, fama = 500, xian = true },
    { grade = 6, client = "shenmi",  pillId = "bumie",      count = 1, minTier = "shen",  days = 150, fama = 500, xian = true },
}

return OrdersData
