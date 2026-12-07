-- ============================================================================
-- AchievementsData：成就清单（约 40 条）
-- ============================================================================

local AchievementsData = {}

AchievementsData.LIST = {
    { id = "first_pill",    name = "初试丹火",   desc = "首次成功炼成丹药",     rewardStones = 100 },
    { id = "brew_10",       name = "火候渐熟",   desc = "累计成丹十炉",         rewardStones = 200 },
    { id = "brew_50",       name = "炉火不熄",   desc = "累计成丹五十炉",       rewardStones = 800 },
    { id = "brew_200",      name = "百炼成钢",   desc = "累计成丹两百炉",       rewardStones = 3000 },
    { id = "first_ji",      name = "匠心独运",   desc = "首次炼出极品丹药",     rewardStones = 500 },
    { id = "first_shen",    name = "神丹出世",   desc = "首次渡劫炼出神品丹",   rewardStones = 3000 },
    { id = "wen_5",         name = "五纹灵光",   desc = "炼出五纹以上丹药",     rewardStones = 800 },
    { id = "wen_9",         name = "九纹绝品",   desc = "炼出九纹丹药",         rewardStones = 5000, rewardDecor = "decor_bell" },
    { id = "combo_yinyang", name = "阴阳调和",   desc = "触发五十次阴阳调和",   rewardStones = 1000 },
    { id = "combo_junchen", name = "君臣佐使",   desc = "首次触发君臣相生",     rewardStones = 600 },
    { id = "combo_wuxing",  name = "五气朝元",   desc = "首次触发五行俱全",     rewardStones = 800 },
    { id = "combo_jiugong", name = "九宫圆满",   desc = "九格全满且无相克",     rewardStones = 1500 },
    { id = "explode_1",     name = "听个响",     desc = "首次炸炉",             rewardStones = 50 },
    { id = "explode_10",    name = "炸炉专精",   desc = "累计炸炉十次",         rewardStones = 500 },
    { id = "fail_all",      name = "百败丹师",   desc = "集齐全部七种废丹",     rewardStones = 1200 },
    { id = "feed_candy",    name = "猫主欢心",   desc = "喂阿橘吃甘草糖",       rewardStones = 150 },
    { id = "pet_cat_20",    name = "撸猫二十回", desc = "抚摸阿橘二十次",       rewardStones = 200 },
    { id = "self_learn_5",  name = "自成一家",   desc = "自悟五种新丹方",       rewardStones = 800 },
    { id = "qi_all",        name = "奇丹尽得",   desc = "集齐全部七种奇丹",     rewardStones = 6000 },
    { id = "grade_1_full",  name = "一品圆满",   desc = "集齐全部一品丹录",     rewardQ = 1, rewardStones = 300 },
    { id = "grade_2_full",  name = "二品圆满",   desc = "集齐全部二品丹录",     rewardQ = 1, rewardStones = 1000 },
    { id = "grade_3_full",  name = "三品圆满",   desc = "集齐全部三品丹录",     rewardQ = 1, rewardStones = 3000 },
    { id = "grade_4_full",  name = "四品圆满",   desc = "集齐全部四品丹录",     rewardQ = 1, rewardStones = 10000 },
    { id = "grade_5_full",  name = "五品圆满",   desc = "集齐全部五品丹录",     rewardQ = 1, rewardStones = 30000 },
    { id = "grade_6_full",  name = "六品圆满",   desc = "集齐全部六品丹录",     rewardQ = 1, rewardStones = 80000 },
    { id = "codex_74",      name = "丹道至尊",   desc = "点亮全部七十四丹录",   rewardStones = 100000 },
    { id = "herbs_all",     name = "神农尝草",   desc = "收录全部四十八味药",   rewardStones = 5000 },
    { id = "spirit_herb",   name = "灵株现世",   desc = "药圃收获变异灵株",     rewardStones = 600 },
    { id = "no_pill_zhuji", name = "苦修筑基",   desc = "不吃丹修到筑基期",     rewardStones = 3000 },
    { id = "realm_zhuji",   name = "大道筑基",   desc = "突破至筑基期",         rewardStones = 500 },
    { id = "realm_jindan",  name = "结成金丹",   desc = "突破至金丹期",         rewardStones = 2000 },
    { id = "realm_yuanying",name = "碎丹成婴",   desc = "突破至元婴期",         rewardStones = 8000 },
    { id = "realm_huashen", name = "元神化神",   desc = "突破至化神期",         rewardStones = 25000 },
    { id = "realm_dujie",   name = "踏入渡劫",   desc = "突破至渡劫期",         rewardStones = 60000 },
    { id = "ascend_1",      name = "白日飞升",   desc = "渡过飞升天劫",         rewardStones = 100000 },
    { id = "rebirth_1",     name = "再世重修",   desc = "完成首次轮回",         rewardStones = 1000 },
    { id = "furnace_6",     name = "极品宝鼎",   desc = "丹炉升至六品",         rewardStones = 20000 },
    { id = "orders_10",     name = "坊市名家",   desc = "完成十份委托",         rewardStones = 1000 },
    { id = "travel_all",    name = "行遍八荒",   desc = "踏足全部八处历练",     rewardStones = 2000 },
    { id = "fengshui_5",    name = "五行生辉",   desc = "丹房凑齐五行陈设",     rewardDecor = "decor_pottery", rewardStones = 1500 },
}

AchievementsData.byId = {}
for i, a in ipairs(AchievementsData.LIST) do
    a.index = i
    AchievementsData.byId[a.id] = a
end

return AchievementsData
