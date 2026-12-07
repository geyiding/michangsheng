-- ============================================================================
-- TalentsData：丹道等级（1~30）、称号与三系天赋（控火 / 配伍 / 丹心）
-- ============================================================================

local TalentsData = {}

TalentsData.MAX_LEVEL = 30

-- 每级所需经验（平滑递增）
TalentsData.EXP_REQ = {}
for lv = 1, TalentsData.MAX_LEVEL do
    TalentsData.EXP_REQ[lv] = math.floor(40 * (1.28 ^ (lv - 1)))
end

TalentsData.TITLES = {
    { level = 1,  name = "丹徒" },
    { level = 6,  name = "丹士" },
    { level = 12, name = "丹师" },
    { level = 18, name = "丹宗" },
    { level = 24, name = "丹圣" },
    { level = 30, name = "丹仙" },
}

-- 三系 × 5 层（每层可点 1~2 点）
TalentsData.BRANCHES = {
    { id = "fire",   name = "控火", color = { 210, 80, 58, 255 } },
    { id = "peiwu",  name = "配伍", color = { 63, 125, 107, 255 } },
    { id = "danxin", name = "丹心", color = { 201, 154, 59, 255 } },
}

TalentsData.NODES = {
    -- 控火系
    { id = "fire_1", branch = "fire", tier = 1, maxRank = 2, name = "聚焰", desc = "火候带宽+5%" },
    { id = "fire_2", branch = "fire", tier = 2, maxRank = 2, name = "定鼎", desc = "炸炉阈值+0.5秒", req = "fire_1" },
    { id = "fire_3", branch = "fire", tier = 3, maxRank = 1, name = "温养", desc = "文火自动稳温", req = "fire_2" },
    { id = "fire_4", branch = "fire", tier = 4, maxRank = 2, name = "熟火", desc = "量产火候系数提升", req = "fire_3" },
    { id = "fire_5", branch = "fire", tier = 5, maxRank = 1, name = "御雷", desc = "丹劫判定圈+20%", req = "fire_4" },

    -- 配伍系
    { id = "peiwu_1", branch = "peiwu", tier = 1, maxRank = 2, name = "化克", desc = "相克边扣分减1", req = nil },
    { id = "peiwu_2", branch = "peiwu", tier = 2, maxRank = 2, name = "提纯", desc = "纯度惩罚减20%", req = "peiwu_1" },
    { id = "peiwu_3", branch = "peiwu", tier = 3, maxRank = 2, name = "引生", desc = "相生倍率+0.05", req = "peiwu_2" },
    { id = "peiwu_4", branch = "peiwu", tier = 4, maxRank = 1, name = "聚灵", desc = "聚丹上限+1", req = "peiwu_3" },
    { id = "peiwu_5", branch = "peiwu", tier = 5, maxRank = 1, name = "通玄", desc = "预测显示满足度", req = "peiwu_4" },

    -- 丹心系
    { id = "danxin_1", branch = "danxin", tier = 1, maxRank = 5, name = "精研", desc = "成品品质+1", req = nil },
    { id = "danxin_2", branch = "danxin", tier = 2, maxRank = 1, name = "灵觉", desc = "未知丹显品阶", req = "danxin_1" },
    { id = "danxin_3", branch = "danxin", tier = 3, maxRank = 1, name = "妙悟", desc = "自悟经验×1.5", req = "danxin_2" },
    { id = "danxin_4", branch = "danxin", tier = 4, maxRank = 1, name = "百草", desc = "每节气试药+2", req = "danxin_3" },
    { id = "danxin_5", branch = "danxin", tier = 5, maxRank = 1, name = "丹纹", desc = "九十品以上纹+1", req = "danxin_4" },
}

TalentsData.byId = {}
for _, n in ipairs(TalentsData.NODES) do TalentsData.byId[n.id] = n end

return TalentsData
