-- ============================================================================
-- Herbs：药材表（6 品 × 8 味 = 48 味）
--   每一品内：8 味药材的「君效」恰好覆盖 8 种药性各一次，「臣效」也各一次，且君效 ≠ 臣效
--   寒热分布每品固定为 {-2, -1, -1, 0, 0, +1, +1, +2}，五行 5 种齐全
--   jun  = 做君药（中宫）时的药性；chen = 做臣药（四正）时的药性
--   temp = 寒热；wx = 五行；shi = 使效（只在四角佐使位生效）
--   price = 坊市参考价（灵石）；grow = 药圃种植天数（nil = 不可种，只能采集/购买）
--   from = 主要产地（历练地点 id，见 docs/设计方案.md §10.3）
-- ============================================================================

local H = {
    -- ===================== 一品 · 凡草（药力 1） =====================
    { id = "huangjing",  name = "黄精",   grade = 1, wx = "tu",   temp = 0,  jun = "lingqi",   chen = "guben",    price = 4,  grow = 10, from = "houshan", desc = "补气养阴，入门第一味" },
    { id = "gancao",     name = "甘草",   grade = 1, wx = "tu",   temp = 0,  jun = "peiyuan",  chen = "qingxin",  price = 3,  grow = 8,  from = "houshan", shi = "tiaohe", desc = "调和诸药，国老之名" },
    { id = "danggui",    name = "当归",   grade = 1, wx = "mu",   temp = 1,  jun = "huoxue",   chen = "peiyuan",  price = 5,  grow = 12, from = "houshan", desc = "补血活血，性温" },
    { id = "bohe",       name = "薄荷",   grade = 1, wx = "jin",  temp = -1, jun = "ningshen", chen = "yanshou",  price = 3,  grow = 6,  from = "houshan", desc = "清利头目，凉意沁心" },
    { id = "huanglian",  name = "黄连",   grade = 1, wx = "shui", temp = -2, jun = "qingxin",  chen = "ningshen", price = 6,  grow = 15, from = "qingshi", desc = "大苦大寒，清心降火" },
    { id = "shengjiang", name = "生姜",   grade = 1, wx = "huo",  temp = 2,  jun = "guben",    chen = "pojing",   price = 3,  grow = 8,  from = "houshan", desc = "辛热驱寒，可作药引" },
    { id = "gouqi",      name = "枸杞",   grade = 1, wx = "shui", temp = -1, jun = "yanshou",  chen = "lingqi",   price = 5,  grow = 12, from = "qingshi", desc = "滋补肝肾，延年之果" },
    { id = "mahuang",    name = "麻黄",   grade = 1, wx = "jin",  temp = 1,  jun = "pojing",   chen = "huoxue",   price = 6,  grow = 14, from = "qingshi", desc = "发散通窍，冲关之草" },

    -- ===================== 二品 · 灵草（药力 3） =====================
    { id = "fuling",     name = "茯苓",   grade = 2, wx = "tu",   temp = 0,  jun = "lingqi",   chen = "qingxin",  price = 28, grow = 30, from = "qingshi", shi = "chunhua", desc = "松根之精，安神利湿" },
    { id = "tianma",     name = "天麻",   grade = 2, wx = "mu",   temp = -1, jun = "ningshen", chen = "guben",    price = 32, grow = 30, from = "yunwu",   shi = "wenhuo", desc = "定风之草，稳火良材" },
    { id = "chixueteng", name = "赤血藤", grade = 2, wx = "huo",  temp = 1,  jun = "huoxue",   chen = "lingqi",   price = 30, grow = 36, from = "chiyan",  desc = "藤汁如血，行气活络" },
    { id = "heshouwu",   name = "何首乌", grade = 2, wx = "shui", temp = 0,  jun = "yanshou",  chen = "peiyuan",  price = 40, grow = 45, from = "qingshi", desc = "乌发延年，百岁可期" },
    { id = "shihu",      name = "石斛",   grade = 2, wx = "jin",  temp = -1, jun = "qingxin",  chen = "yanshou",  price = 34, grow = 36, from = "hantan",  desc = "生于石上，清润养阴" },
    { id = "zilingzhi",  name = "紫灵芝", grade = 2, wx = "tu",   temp = 1,  jun = "peiyuan",  chen = "ningshen", price = 45, grow = 45, from = "yunwu",   desc = "紫气东来，培元固本" },
    { id = "tiegucao",   name = "铁骨草", grade = 2, wx = "jin",  temp = -2, jun = "guben",    chen = "pojing",   price = 38, grow = 40, from = "hantan",  desc = "茎硬如铁，寒气逼人" },
    { id = "chongxiao",  name = "冲霄花", grade = 2, wx = "huo",  temp = 2,  jun = "pojing",   chen = "huoxue",   price = 50, grow = nil, from = "chiyan", desc = "花开冲霄，破关要药" },

    -- ===================== 三品 · 宝药（药力 9） =====================
    { id = "qiannianshen", name = "千年参", grade = 3, wx = "tu",  temp = 1,  jun = "yanshou",  chen = "lingqi",   price = 260, grow = 120, from = "yunwu",  desc = "千年成形，吊命续元" },
    { id = "xuelian",    name = "雪莲",   grade = 3, wx = "shui", temp = -2, jun = "qingxin",  chen = "peiyuan",  price = 300, grow = nil, from = "hantan",  shi = "jiedu", desc = "雪线之上，涤尽丹毒" },
    { id = "huolingguo", name = "火灵果", grade = 3, wx = "huo",  temp = 2,  jun = "pojing",   chen = "guben",    price = 320, grow = nil, from = "chiyan",  desc = "岩浆旁结果，烫手" },
    { id = "jiuyezhi",   name = "九叶芝", grade = 3, wx = "mu",   temp = 0,  jun = "lingqi",   chen = "ningshen", price = 280, grow = 120, from = "yunwu",  shi = "lingyun", desc = "九叶层叠，灵韵天成" },
    { id = "xuelingzhi", name = "血灵芝", grade = 3, wx = "huo",  temp = 1,  jun = "huoxue",   chen = "yanshou",  price = 240, grow = 100, from = "chiyan", desc = "芝色如血，生肌续骨" },
    { id = "bingxinlian", name = "冰心莲", grade = 3, wx = "shui", temp = -1, jun = "ningshen", chen = "qingxin",  price = 250, grow = 100, from = "hantan", desc = "莲心如冰，照见本心" },
    { id = "dilonggen",  name = "地龙根", grade = 3, wx = "tu",   temp = 0,  jun = "guben",    chen = "pojing",   price = 220, grow = 90,  from = "yunwu",  desc = "根如盘龙，固本培土" },
    { id = "zijinteng",  name = "紫金藤", grade = 3, wx = "jin",  temp = -1, jun = "peiyuan",  chen = "huoxue",   price = 230, grow = 90,  from = "yunwu",  desc = "藤身紫金，坚韧通脉" },

    -- ===================== 四品 · 灵根（药力 27） =====================
    { id = "putiye",     name = "菩提叶", grade = 4, wx = "mu",   temp = 0,  jun = "ningshen", chen = "qingxin",  price = 2400, grow = 360, from = "guzhan", shi = "wudao", desc = "一叶一菩提，悟道之资" },
    { id = "longlinguo", name = "龙鳞果", grade = 4, wx = "jin",  temp = 1,  jun = "guben",    chen = "lingqi",   price = 2200, grow = nil, from = "guzhan", desc = "果皮如鳞，龙气内蕴" },
    { id = "yuehuacao",  name = "月华草", grade = 4, wx = "shui", temp = -1, jun = "qingxin",  chen = "yanshou",  price = 2000, grow = 300, from = "yunwu",  desc = "只在月下舒展" },
    { id = "taisui",     name = "太岁",   grade = 4, wx = "tu",   temp = 0,  jun = "yanshou",  chen = "guben",    price = 2600, grow = nil, from = "guzhan", shi = "judan", desc = "肉灵芝，生生不息" },
    { id = "fengxuehua", name = "凤血花", grade = 4, wx = "huo",  temp = 2,  jun = "huoxue",   chen = "pojing",   price = 2800, grow = nil, from = "chiyan", desc = "凤凰泣血所化" },
    { id = "xuanbinghua", name = "玄冰花", grade = 4, wx = "shui", temp = -2, jun = "peiyuan", chen = "ningshen", price = 2500, grow = nil, from = "hantan", desc = "万载玄冰中盛开" },
    { id = "qixingcao",  name = "七星草", grade = 4, wx = "jin",  temp = 1,  jun = "pojing",   chen = "peiyuan",  price = 3000, grow = nil, from = "guzhan", desc = "叶生七点，应北斗" },
    { id = "zifulinggen", name = "紫府灵根", grade = 4, wx = "tu", temp = -1, jun = "lingqi",  chen = "huoxue",   price = 2300, grow = 360, from = "yunwu",  desc = "洞天紫府之根" },

    -- ===================== 五品 · 仙株（药力 81） =====================
    { id = "huanhuncao", name = "还魂草", grade = 5, wx = "mu",   temp = 1,  jun = "yanshou",  chen = "huoxue",   price = 18000, grow = nil, from = "donghai", desc = "死者闻之，可还三魂" },
    { id = "jinwuguo",   name = "金乌果", grade = 5, wx = "huo",  temp = 2,  jun = "pojing",   chen = "lingqi",   price = 24000, grow = nil, from = "donghai", desc = "扶桑金乌啄落之果" },
    { id = "hanyuegui",  name = "寒月桂", grade = 5, wx = "shui", temp = -2, jun = "qingxin",  chen = "guben",    price = 20000, grow = nil, from = "donghai", desc = "广寒宫外一枝" },
    { id = "xuanhuangshisui", name = "玄黄石髓", grade = 5, wx = "tu", temp = 0, jun = "guben", chen = "yanshou", price = 22000, grow = nil, from = "kunlun", shi = "judan", desc = "天地玄黄，石中之髓" },
    { id = "tianxingteng", name = "天星藤", grade = 5, wx = "jin", temp = -1, jun = "ningshen", chen = "pojing",  price = 21000, grow = nil, from = "kunlun",  desc = "藤上缀满星屑" },
    { id = "chilongxian", name = "赤龙涎", grade = 5, wx = "huo",  temp = 1,  jun = "huoxue",  chen = "peiyuan",  price = 19000, grow = nil, from = "donghai", desc = "赤龙吐涎，凝而成晶" },
    { id = "qinglianzi", name = "青莲子", grade = 5, wx = "mu",   temp = 0,  jun = "lingqi",   chen = "qingxin",  price = 23000, grow = nil, from = "kunlun",  shi = "lingyun", desc = "青莲结子，一子一灵" },
    { id = "guixucao",   name = "归墟草", grade = 5, wx = "shui", temp = -1, jun = "peiyuan",  chen = "ningshen", price = 20000, grow = nil, from = "donghai", desc = "万水归墟处所生" },

    -- ===================== 六品 · 神药（药力 243） =====================
    { id = "fusangguo",  name = "扶桑果", grade = 6, wx = "huo",  temp = 2,  jun = "pojing",   chen = "yanshou",  price = 180000, grow = nil, from = "kunlun", desc = "日出扶桑，果蕴大日" },
    { id = "jianmuzhi",  name = "建木枝", grade = 6, wx = "mu",   temp = 1,  jun = "yanshou",  chen = "peiyuan",  price = 160000, grow = nil, from = "kunlun", desc = "通天建木之一枝" },
    { id = "taiyinyuehua", name = "太阴月华", grade = 6, wx = "shui", temp = -2, jun = "qingxin", chen = "lingqi", price = 170000, grow = nil, from = "kunlun", desc = "太阴星君洒落的光" },
    { id = "buzhoushisui", name = "不周石髓", grade = 6, wx = "tu", temp = 0,  jun = "guben",   chen = "ningshen", price = 175000, grow = nil, from = "kunlun", shi = "judan", desc = "不周山倾，石髓外溢" },
    { id = "jiutianxuanzhi", name = "九天玄芝", grade = 6, wx = "jin", temp = 0, jun = "lingqi", chen = "pojing", price = 190000, grow = nil, from = "kunlun", desc = "生于九天罡风之中" },
    { id = "hundunlianxin", name = "混沌莲心", grade = 6, wx = "shui", temp = -1, jun = "peiyuan", chen = "qingxin", price = 200000, grow = nil, from = "kunlun", shi = "lingyun", desc = "开天前的一粒莲心" },
    { id = "longyuancao", name = "龙元草", grade = 6, wx = "huo",  temp = 1,  jun = "huoxue",   chen = "guben",    price = 165000, grow = nil, from = "kunlun", desc = "真龙元气所化" },
    { id = "xingheru",   name = "星河露", grade = 6, wx = "jin",  temp = -1, jun = "ningshen", chen = "huoxue",   price = 172000, grow = nil, from = "kunlun", desc = "银河垂露，一滴千星" },
}

local Herbs = { list = H, byId = {}, byGrade = { {}, {}, {}, {}, {}, {} } }
for i, h in ipairs(H) do
    h.index = i
    Herbs.byId[h.id] = h
    local g = Herbs.byGrade[h.grade]
    g[#g + 1] = h
end

return Herbs
