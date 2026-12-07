-- ============================================================================
-- RedeemCodes：礼包兑换码纯数据表（不区分大小写）
-- ============================================================================

local RedeemCodes = {
    ["LUHUO666"] = { stones = 666, herbs = { huangjing = 5, gancao = 5 }, desc = "灵石+666，黄精甘草各五" },
    ["AJU2026"]  = { stones = 300, catFavor = 5, herbs = { gancao = 10 }, desc = "灵石+300，甘草十株" },
    ["DANDAO88"] = { stones = 888, frags = { zhuji = 1 }, desc = "灵石+888，筑基丹残页一" },
}

return RedeemCodes
