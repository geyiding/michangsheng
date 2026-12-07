-- ============================================================================
-- Pills：丹方 / 丹药表（6 品 × 10 = 60 常规丹 + 7 奇丹 + 7 废丹 = 74 条图鉴）
--   jun  = 君药药性（中宫药材的君效必须是它；丹品 = 君药品阶，且炉品 ≥ 丹品）
--   need = 臣药需求 { {药性, 单位数}, ... }，1 单位 = 同品药材 1 份药力（3^(品-1)）
--   cond = 奇丹额外条件（见 Alchemy.CONDS）；满足时优先于同君药的常规丹方
--   effect 字段：xiuwei 修为 / breakthrough 突破至境界 id / bottleneck 练气瓶颈成功率% /
--     shouyuan 寿元(年) / qixue 气血回复 / qixueMax 气血上限 / shenshi 神识 / wuxing 悟性 /
--     xinjing 心境 / tipo 体魄 / genji 根基 / dandu 丹毒变化 / toxinCap 丹毒上限 / revive 历练免死次数
--   toxin = 服用时增加的丹毒；price = 中品参考售价（灵石）
-- ============================================================================

local P = {
    -- ============================ 一品 · 练气 ============================
    { id = "juqi",    name = "聚气丹", grade = 1, cat = "xiuwei",   jun = "lingqi",   need = { { "qingxin", 1 }, { "guben", 1 } },   effect = { xiuwei = 60 },             toxin = 2, price = 20, desc = "修为+60，入门第一炉" },
    { id = "juling",  name = "聚灵丹", grade = 1, cat = "xiuwei",   jun = "lingqi",   need = { { "lingqi", 1 }, { "guben", 1 } },    effect = { xiuwei = 100 },            toxin = 4, price = 30, desc = "灵气更足，丹毒稍重" },
    { id = "yangyuan", name = "养元丹", grade = 1, cat = "genji",   jun = "peiyuan",  need = { { "guben", 2 } },                     effect = { genji = 1, xiuwei = 20 },  toxin = 2, price = 24, desc = "根基+1" },
    { id = "bigu",    name = "辟谷丹", grade = 1, cat = "liaoshang", jun = "peiyuan", need = { { "lingqi", 1 }, { "guben", 1 } },    effect = { xiuwei = 30, qixue = 30 }, toxin = 1, price = 26, desc = "凡人最爱，坊市好卖" },
    { id = "huichun", name = "回春丹", grade = 1, cat = "liaoshang", jun = "huoxue",  need = { { "yanshou", 1 }, { "guben", 1 } },   effect = { qixue = 80 },              toxin = 1, price = 22, desc = "气血+80" },
    { id = "ningshendan", name = "宁神丹", grade = 1, cat = "shenhun", jun = "ningshen",  need = { { "qingxin", 1 }, { "peiyuan", 1 } }, effect = { shenshi = 1 },             toxin = 3, price = 30, desc = "神识+1，控火更稳" },
    { id = "qingxindan", name = "清心丹", grade = 1, cat = "qingxin",  jun = "qingxin",  need = { { "huoxue", 1 }, { "peiyuan", 1 } },  effect = { dandu = -8, xinjing = 1 }, toxin = 0, price = 28, desc = "丹毒-8，心境+1" },
    { id = "duangu",  name = "锻骨丹", grade = 1, cat = "tipo",     jun = "guben",    need = { { "lingqi", 1 }, { "yanshou", 1 } },  effect = { tipo = 1 },                toxin = 3, price = 26, desc = "体魄+1" },
    { id = "yishou",  name = "益寿丸", grade = 1, cat = "shouyuan", jun = "yanshou",  need = { { "lingqi", 1 }, { "peiyuan", 1 } },  effect = { shouyuan = 1 },            toxin = 3, price = 32, desc = "寿元+1年" },
    { id = "pozhang", name = "破障丹", grade = 1, cat = "tupo",     jun = "pojing",   need = { { "peiyuan", 1 }, { "yanshou", 1 } }, effect = { bottleneck = 20 },         toxin = 5, price = 40, desc = "练气瓶颈成功率+20%" },

    -- ============================ 二品 · 筑基 ============================
    { id = "zhuji",   name = "筑基丹", grade = 2, cat = "tupo",     jun = "pojing",   need = { { "peiyuan", 1 }, { "guben", 1 }, { "lingqi", 1 } }, effect = { breakthrough = 2 }, toxin = 10, price = 300, desc = "突破筑基的关键" },
    { id = "ningqi",  name = "凝气丹", grade = 2, cat = "xiuwei",   jun = "lingqi",   need = { { "peiyuan", 1 }, { "lingqi", 1 } },  effect = { xiuwei = 400 },            toxin = 5, price = 150, desc = "修为+400" },
    { id = "lingquan", name = "灵泉丹", grade = 2, cat = "xiuwei",  jun = "lingqi",   need = { { "lingqi", 2 } },                    effect = { xiuwei = 600 },            toxin = 8, price = 200, desc = "修为+600" },
    { id = "huayu",   name = "化瘀丹", grade = 2, cat = "liaoshang", jun = "huoxue",  need = { { "yanshou", 1 } },                   effect = { qixue = 300 },             toxin = 2, price = 110, desc = "气血+300" },
    { id = "xisui",   name = "洗髓丹", grade = 2, cat = "genji",    jun = "peiyuan",  need = { { "qingxin", 1 }, { "guben", 1 } },   effect = { genji = 2, dandu = -5 },   toxin = 0, price = 180, desc = "根基+2，洗去杂质" },
    { id = "yanghun", name = "养魂丹", grade = 2, cat = "shenhun",  jun = "ningshen", need = { { "ningshen", 1 }, { "qingxin", 1 } }, effect = { shenshi = 2 },             toxin = 5, price = 170, desc = "神识+2" },
    { id = "qiling",  name = "启灵丹", grade = 2, cat = "shenhun",  jun = "ningshen", need = { { "peiyuan", 1 }, { "lingqi", 1 } },  effect = { wuxing = 1 },              toxin = 6, price = 200, desc = "悟性+1" },
    { id = "jingxin", name = "静心丹", grade = 2, cat = "qingxin",  jun = "qingxin",  need = { { "peiyuan", 1 }, { "huoxue", 1 } },  effect = { dandu = -20, xinjing = 2 }, toxin = 0, price = 160, desc = "丹毒-20，心境+2" },
    { id = "tiegu",   name = "铁骨丹", grade = 2, cat = "tipo",     jun = "guben",    need = { { "huoxue", 1 }, { "guben", 1 } },    effect = { tipo = 2 },                toxin = 6, price = 170, desc = "体魄+2" },
    { id = "xuming",  name = "续命丹", grade = 2, cat = "shouyuan", jun = "yanshou",  need = { { "peiyuan", 1 }, { "yanshou", 1 } }, effect = { shouyuan = 5 },            toxin = 6, price = 220, desc = "寿元+5年" },

    -- ============================ 三品 · 金丹 ============================
    { id = "ningjin", name = "凝金丹", grade = 3, cat = "tupo",     jun = "pojing",   need = { { "peiyuan", 1 }, { "lingqi", 1 }, { "ningshen", 1 } }, effect = { breakthrough = 3 }, toxin = 15, price = 2600, desc = "结成金丹" },
    { id = "xuanling", name = "玄灵丹", grade = 3, cat = "xiuwei",  jun = "lingqi",   need = { { "lingqi", 1 }, { "peiyuan", 1 } },  effect = { xiuwei = 2500 },           toxin = 8, price = 1200, desc = "修为+2500" },
    { id = "zifu",    name = "紫府丹", grade = 3, cat = "xiuwei",   jun = "lingqi",   need = { { "lingqi", 2 }, { "yanshou", 1 } },  effect = { xiuwei = 3800, shouyuan = 2 }, toxin = 12, price = 1800, desc = "修为+3800，寿元+2" },
    { id = "huisheng", name = "回生丹", grade = 3, cat = "liaoshang", jun = "huoxue", need = { { "yanshou", 1 }, { "qingxin", 1 } }, effect = { qixue = 2000, qixueMax = 50 }, toxin = 4, price = 1100, desc = "气血全满，上限+50" },
    { id = "dinghun", name = "定魂丹", grade = 3, cat = "shenhun",  jun = "ningshen", need = { { "ningshen", 1 }, { "peiyuan", 1 } }, effect = { shenshi = 3 },             toxin = 8, price = 1300, desc = "神识+3" },
    { id = "kaiqiao", name = "开窍丹", grade = 3, cat = "shenhun",  jun = "ningshen", need = { { "qingxin", 1 }, { "lingqi", 1 } },  effect = { wuxing = 2 },              toxin = 8, price = 1500, desc = "悟性+2" },
    { id = "bingxin", name = "冰心丹", grade = 3, cat = "qingxin",  jun = "qingxin",  need = { { "guben", 1 }, { "yanshou", 1 } },   effect = { dandu = -35, xinjing = 3 }, toxin = 0, price = 1200, desc = "丹毒-35，心境+3" },
    { id = "jingang", name = "金刚丹", grade = 3, cat = "tipo",     jun = "guben",    need = { { "guben", 1 }, { "huoxue", 1 } },    effect = { tipo = 3 },                toxin = 8, price = 1250, desc = "体魄+3" },
    { id = "yanshoudan", name = "延寿丹", grade = 3, cat = "shouyuan", jun = "yanshou",  need = { { "peiyuan", 1 }, { "yanshou", 1 } }, effect = { shouyuan = 20 },           toxin = 8, price = 2000, desc = "寿元+20年" },
    { id = "peiyuangb", name = "培元固本丹", grade = 3, cat = "genji", jun = "peiyuan", need = { { "guben", 1 }, { "peiyuan", 1 }, { "qingxin", 1 } }, effect = { genji = 3 }, toxin = 6, price = 1600, desc = "根基+3" },

    -- ============================ 四品 · 元婴 ============================
    { id = "huaying", name = "化婴丹", grade = 4, cat = "tupo",     jun = "pojing",   need = { { "ningshen", 1 }, { "peiyuan", 1 }, { "lingqi", 1 } }, effect = { breakthrough = 4 }, toxin = 20, price = 22000, desc = "碎丹成婴" },
    { id = "jinyuan", name = "金元丹", grade = 4, cat = "xiuwei",   jun = "lingqi",   need = { { "lingqi", 1 }, { "peiyuan", 1 } },  effect = { xiuwei = 15000 },          toxin = 10, price = 9000, desc = "修为+1.5万" },
    { id = "taiqing", name = "太清丹", grade = 4, cat = "xiuwei",   jun = "lingqi",   need = { { "lingqi", 1 }, { "ningshen", 1 }, { "qingxin", 1 } }, effect = { xiuwei = 22000, shenshi = 1 }, toxin = 12, price = 13000, desc = "修为+2.2万，神识+1" },
    { id = "longxue", name = "龙血丹", grade = 4, cat = "liaoshang", jun = "huoxue",  need = { { "guben", 1 }, { "yanshou", 1 } },   effect = { qixueMax = 200, tipo = 2 }, toxin = 10, price = 9500, desc = "气血上限+200" },
    { id = "tianxin", name = "天心丹", grade = 4, cat = "shenhun",  jun = "ningshen", need = { { "qingxin", 1 }, { "ningshen", 1 } }, effect = { shenshi = 4 },             toxin = 10, price = 10000, desc = "神识+4" },
    { id = "putiwudao", name = "菩提悟道丹", grade = 4, cat = "shenhun", jun = "ningshen", need = { { "peiyuan", 1 }, { "qingxin", 1 }, { "yanshou", 1 } }, effect = { wuxing = 3 }, toxin = 12, price = 14000, desc = "悟性+3" },
    { id = "yuqing",  name = "玉清丹", grade = 4, cat = "qingxin",  jun = "qingxin",  need = { { "lingqi", 1 }, { "peiyuan", 1 } },  effect = { dandu = -50, xinjing = 4 }, toxin = 0, price = 9000, desc = "丹毒-50，心境+4" },
    { id = "longgu",  name = "龙骨丹", grade = 4, cat = "tipo",     jun = "guben",    need = { { "guben", 1 }, { "huoxue", 1 } },    effect = { tipo = 4 },                toxin = 10, price = 9500, desc = "体魄+4" },
    { id = "wanshou", name = "万寿丹", grade = 4, cat = "shouyuan", jun = "yanshou",  need = { { "yanshou", 1 }, { "peiyuan", 1 } }, effect = { shouyuan = 60 },           toxin = 12, price = 16000, desc = "寿元+60年" },
    { id = "xuanyuan", name = "玄元丹", grade = 4, cat = "genji",   jun = "peiyuan",  need = { { "peiyuan", 1 }, { "guben", 1 } },   effect = { genji = 4 },               toxin = 8, price = 11000, desc = "根基+4" },

    -- ============================ 五品 · 化神 ============================
    { id = "huashen", name = "化神丹", grade = 5, cat = "tupo",     jun = "pojing",   need = { { "ningshen", 1 }, { "peiyuan", 1 }, { "qingxin", 1 } }, effect = { breakthrough = 5 }, toxin = 25, price = 180000, desc = "元神出窍" },
    { id = "tianyuan", name = "天元丹", grade = 5, cat = "xiuwei",  jun = "lingqi",   need = { { "lingqi", 1 }, { "peiyuan", 1 } },  effect = { xiuwei = 80000 },          toxin = 12, price = 70000, desc = "修为+8万" },
    { id = "dayan",   name = "大衍丹", grade = 5, cat = "xiuwei",   jun = "lingqi",   need = { { "lingqi", 1 }, { "ningshen", 1 }, { "yanshou", 1 } }, effect = { xiuwei = 120000 }, toxin = 16, price = 100000, desc = "修为+12万" },
    { id = "jiuzhuan", name = "九转还魂丹", grade = 5, cat = "shouyuan", jun = "yanshou", need = { { "huoxue", 1 }, { "yanshou", 1 } }, effect = { shouyuan = 150, revive = 1 }, toxin = 15, price = 150000, desc = "寿元+150，历练免死" },
    { id = "zaohua",  name = "造化丹", grade = 5, cat = "liaoshang", jun = "huoxue",  need = { { "guben", 1 }, { "peiyuan", 1 } },   effect = { qixueMax = 800, tipo = 3 }, toxin = 12, price = 80000, desc = "气血上限+800" },
    { id = "ziji",    name = "紫极丹", grade = 5, cat = "shenhun",  jun = "ningshen", need = { { "ningshen", 1 }, { "qingxin", 1 } }, effect = { shenshi = 5 },             toxin = 12, price = 85000, desc = "神识+5" },
    { id = "taisu",   name = "太素清心丹", grade = 5, cat = "qingxin", jun = "qingxin", need = { { "huoxue", 1 }, { "peiyuan", 1 } }, effect = { dandu = -80, xinjing = 5 }, toxin = 0, price = 75000, desc = "丹毒-80，心境+5" },
    { id = "xuanhuang", name = "玄黄丹", grade = 5, cat = "tipo",   jun = "guben",    need = { { "guben", 1 }, { "yanshou", 1 } },   effect = { tipo = 5, toxinCap = 10 }, toxin = 12, price = 82000, desc = "体魄+5，丹毒上限+10" },
    { id = "guiyuan", name = "归元丹", grade = 5, cat = "genji",    jun = "peiyuan",  need = { { "peiyuan", 1 }, { "lingqi", 1 }, { "guben", 1 } }, effect = { genji = 5 }, toxin = 10, price = 95000, desc = "根基+5" },
    { id = "tianji",  name = "天机丹", grade = 5, cat = "shenhun",  jun = "ningshen", need = { { "peiyuan", 1 }, { "yanshou", 1 } }, effect = { wuxing = 4 },              toxin = 14, price = 110000, desc = "悟性+4" },

    -- ============================ 六品 · 渡劫 ============================
    { id = "dujie",   name = "渡劫丹", grade = 6, cat = "tupo",     jun = "pojing",   need = { { "pojing", 1 }, { "ningshen", 1 }, { "peiyuan", 1 }, { "lingqi", 1 } }, effect = { breakthrough = 6 }, toxin = 30, price = 1500000, desc = "渡天劫，证长生" },
    { id = "hunyuan", name = "混元丹", grade = 6, cat = "xiuwei",   jun = "lingqi",   need = { { "lingqi", 1 }, { "peiyuan", 1 } },  effect = { xiuwei = 450000 },         toxin = 15, price = 600000, desc = "修为+45万" },
    { id = "hongmeng", name = "鸿蒙丹", grade = 6, cat = "xiuwei",  jun = "lingqi",   need = { { "lingqi", 1 }, { "ningshen", 1 }, { "pojing", 1 } }, effect = { xiuwei = 650000 }, toxin = 20, price = 900000, desc = "修为+65万" },
    { id = "changsheng", name = "长生丹", grade = 6, cat = "shouyuan", jun = "yanshou", need = { { "yanshou", 1 }, { "peiyuan", 1 }, { "qingxin", 1 } }, effect = { shouyuan = 500 }, toxin = 20, price = 1200000, desc = "寿元+500年" },
    { id = "niepan",  name = "涅槃丹", grade = 6, cat = "liaoshang", jun = "huoxue",  need = { { "guben", 1 }, { "yanshou", 1 } },   effect = { qixueMax = 3000, revive = 1 }, toxin = 15, price = 700000, desc = "浴火重生" },
    { id = "taixu",   name = "太虚丹", grade = 6, cat = "shenhun",  jun = "ningshen", need = { { "ningshen", 1 }, { "qingxin", 1 } }, effect = { shenshi = 6 },             toxin = 15, price = 650000, desc = "神识+6" },
    { id = "taiyi",   name = "太乙清心丹", grade = 6, cat = "qingxin", jun = "qingxin", need = { { "peiyuan", 1 }, { "huoxue", 1 } }, effect = { dandu = -100, xinjing = 6 }, toxin = 0, price = 600000, desc = "丹毒清空，心境+6" },
    { id = "bumie",   name = "不灭金身丹", grade = 6, cat = "tipo", jun = "guben",    need = { { "guben", 1 }, { "huoxue", 1 } },    effect = { tipo = 6 },                toxin = 15, price = 680000, desc = "体魄+6" },
    { id = "taichu",  name = "太初培元丹", grade = 6, cat = "genji", jun = "peiyuan", need = { { "peiyuan", 1 }, { "guben", 1 } },   effect = { genji = 6 },               toxin = 12, price = 720000, desc = "根基+6" },
    { id = "daoxin",  name = "道心丹", grade = 6, cat = "shenhun",  jun = "ningshen", need = { { "peiyuan", 1 }, { "lingqi", 1 }, { "yanshou", 1 } }, effect = { wuxing = 5, xinjing = 3 }, toxin = 18, price = 900000, desc = "悟性+5，心境+3" },

    -- ============================ 奇丹（隐藏） ============================
    { id = "gancaotang", name = "甘草糖", grade = 1, cat = "qi", hidden = true, jun = "peiyuan", need = { { "qingxin", 2 } }, cond = "allsame", effect = { catFavor = 5 }, toxin = 0, price = 1, desc = "甜的。阿橘很喜欢" },
    { id = "yinyang", name = "阴阳和合丹", grade = 2, cat = "qi", hidden = true, jun = "qingxin", need = { { "peiyuan", 1 } }, cond = "yinyang", effect = { xinjing = 5, dandu = -10 }, toxin = 0, price = 600, desc = "大寒大热，相济而和" },
    { id = "wuxinggy", name = "五行归元丹", grade = 3, cat = "qi", hidden = true, jun = "peiyuan", need = { { "peiyuan", 1 } }, cond = "wuxing", effect = { genji = 1, tipo = 1, shenshi = 1, wuxing = 1, xinjing = 1 }, toxin = 5, price = 5000, desc = "五行俱全，诸属性+1" },
    { id = "junchen", name = "君臣相生丹", grade = 3, cat = "qi", hidden = true, jun = "guben", need = { { "guben", 1 } }, cond = "junchen", effect = { genji = 2, tipo = 3 }, toxin = 5, price = 4000, desc = "四臣生君，固若金汤" },
    { id = "jiugong", name = "九宫圆满丹", grade = 4, cat = "qi", hidden = true, jun = "lingqi", need = { { "lingqi", 1 } }, cond = "full9", effect = { xiuwei = 40000 }, toxin = 10, price = 30000, desc = "九宫满盈，无一相克" },
    { id = "chunyang", name = "纯阳丹", grade = 4, cat = "qi", hidden = true, jun = "pojing", need = { { "pojing", 1 } }, cond = "summer", effect = { bottleneck = 15 }, toxin = 15, price = 28000, desc = "盛夏离火所成" },
    { id = "taiyin",  name = "太阴丹", grade = 5, cat = "qi", hidden = true, jun = "qingxin", need = { { "qingxin", 1 } }, cond = "winter", effect = { xinjing = 8, dandu = -100 }, toxin = 0, price = 200000, desc = "隆冬太阴所凝" },
}

-- 废丹：炼丹失败的产物，也收进图鉴（失败图鉴）
local F = {
    { id = "jiaodan",  name = "焦丹", reason = "hot",     toxin = 10, price = 1, desc = "火气太重，焦黑一团" },
    { id = "handan",   name = "寒丹", reason = "cold",    toxin = 10, price = 1, desc = "寒气凝结，冰冷硌牙" },
    { id = "candan",   name = "残丹", reason = "weak",    toxin = 8,  price = 1, desc = "药力未足，形散神散" },
    { id = "zhuodan",  name = "浊丹", reason = "mixed",   toxin = 12, price = 1, desc = "诸药相杂，浊气缠身" },
    { id = "dudan",    name = "毒丹", reason = "ke",      toxin = 25, price = 2, desc = "君药受制，反生毒性" },
    { id = "luhui",    name = "炉灰", reason = "explode", toxin = 0,  price = 0, desc = "一声巨响，只剩炉灰" },
    { id = "shengdan", name = "生丹", reason = "raw",     toxin = 6,  price = 1, desc = "火候未到，夹生半熟" },
}

local Pills = { list = P, fails = F, byId = {}, failByReason = {} }
for i, p in ipairs(P) do
    p.index = i
    Pills.byId[p.id] = p
end
for i, f in ipairs(F) do
    f.index = i
    f.fail = true
    Pills.byId[f.id] = f
    Pills.failByReason[f.reason] = f
end

return Pills
