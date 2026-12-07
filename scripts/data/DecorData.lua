-- ============================================================================
-- DecorData：丹房陈设（9 件五行风水陈设，固定槽位摆放）
-- ============================================================================

local DecorData = {}

DecorData.SLOTS = {
    { id = "slot_wall",  name = "墙架", pos = { 3.6, 0.45, 2.75 } },
    { id = "slot_table", name = "茶案", pos = { 2.3, 6.2, 0.85 } },
    { id = "slot_floor", name = "窗隅", pos = { 0.75, 4.1, 0.15 } },
    { id = "slot_desk",  name = "书案", pos = { 1.35, 6.65, 1.05 } },
    { id = "slot_door",  name = "门侧", pos = { 7.1, 1.4, 0.15 } },
}

DecorData.ITEMS = {
    { id = "decor_bell",     name = "青铜编钟", wx = "jin",  slot = "slot_wall",  price = 1200,  image = "image/prop/decor_bell.png",     desc = "金系陈设，声振丹房" },
    { id = "decor_mirror",   name = "青铜镜",   wx = "jin",  slot = "slot_desk",  price = 900,   image = "image/prop/decor_mirror.png",   desc = "金系陈设，照见火候" },
    { id = "decor_screen",   name = "竹屏风",   wx = "mu",   slot = "slot_floor", price = 1000,  image = "image/prop/decor_screen.png",   desc = "木系陈设，青翠雅致" },
    { id = "decor_orchid",   name = "兰花盆",   wx = "mu",   slot = "slot_table", price = 800,   image = "image/prop/decor_orchid.png",   desc = "木系陈设，幽香凝神" },
    { id = "decor_fishbowl", name = "青瓷鱼缸", wx = "shui", slot = "slot_floor", price = 1100,  image = "image/prop/decor_fishbowl.png", desc = "水系陈设，锦鲤游弋" },
    { id = "decor_inkstone", name = "雨花石砚", wx = "shui", slot = "slot_desk",  price = 950,   image = "image/prop/decor_inkstone.png", desc = "水系陈设，润泽清心" },
    { id = "decor_censer",   name = "博山炉",   wx = "huo",  slot = "slot_table", price = 1300,  image = "image/prop/decor_censer.png",   desc = "火系陈设，篆烟袅袅" },
    { id = "decor_candle",   name = "红烛台",   wx = "huo",  slot = "slot_wall",  price = 850,   image = "image/prop/decor_candle.png",   desc = "火系陈设，长明添暖" },
    { id = "decor_pottery",  name = "彩陶罐",   wx = "tu",   slot = "slot_door",  price = 1000,  image = "image/prop/decor_pottery.png",  desc = "土系陈设，厚德载物" },
}

DecorData.byId = {}
for i, d in ipairs(DecorData.ITEMS) do
    d.index = i
    DecorData.byId[d.id] = d
end

return DecorData
