-- ============================================================================
-- GuideData：渐进式场景新手引导（大白话师叔对话 + 玩家小白反问，先基础后进阶）
--   · 每次只讲当前场景这一件事；每段严格 2 行短句（单行 ≤ 12 字，零换行裁切）
--   · 触发顺序：初入丹房 → 配伍摆药 → 控火炼丹 → 首颗成丹 → 药圃/坊市/修行/历练 → 3炉/高丹毒进阶
-- ============================================================================

local GuideData = {}

GuideData.LIST = {
    {
        id = "prologue",
        screen = "room",
        nextId = "welcome",
        steps = {
            {
                npc = "青崖",
                portrait = "image/portrait/hero_resolve.png",
                tag = "前尘问心 · 1/3",
                lines = {
                    "百岁光阴不过弹指一瞬，",
                    "村中故人已逐一老去……",
                },
                sub = "凡人寿不过百，怎甘化作尘土？",
            },
            {
                npc = "青崖",
                portrait = "image/portrait/hero_focus.png",
                tag = "师尊遗鼎 · 2/3",
                lines = {
                    "师尊临终留下这尊丹鼎，",
                    "言道炼丹破境可逆天延寿。",
                },
                sub = "跨大境寿元倍增，丹道可通长生",
            },
            {
                npc = "青崖",
                portrait = "image/portrait/hero_calm.png",
                tag = "踏入仙途 · 3/3",
                lines = {
                    "趁我年方十六寿元尚足，",
                    "定要炼成神丹，觅得长生！",
                },
                sub = "自今日起，开炉炼丹踏长生路",
            },
        },
    },
    {
        id = "welcome",
        screen = "room",
        npc = "白眉师叔",
        portrait = "image/portrait/npc_yaonong.png",
        tag = "入门指点",
        intro = {
            "好志气！初掌丹房别贪多，",
            "先炼第一炉聚气丹吧！",
        },
        qa = {
            {
                q = "问：咋样炼丹？",
                a = {
                    "点开炉炼丹进去，",
                    "套现成丹方就能开火！",
                },
            },
            {
                q = "问：底栏干嘛？",
                a = {
                    "炼丹、种草、买卖，",
                    "历练找药和修行突破！",
                },
            },
        },
    },
    {
        id = "compose_basic",
        screen = "compose",
        npc = "白眉师叔",
        portrait = "image/portrait/npc_yaonong.png",
        tag = "入门配伍",
        intro = {
            "点草药再点鼎格放入，",
            "正中为主药，四周打下手。",
        },
        qa = {
            {
                q = "问：乱放能成？",
                a = {
                    "乱放容易炼成废丹哦！",
                    "新手先用丹方一键套用。",
                },
            },
            {
                q = "问：四角咋锁？",
                a = {
                    "一品丹炉先开五格，",
                    "以后升炉就会全解锁！",
                },
            },
        },
    },
    {
        id = "fire_basic",
        screen = "fire",
        npc = "白眉师叔",
        portrait = "image/portrait/npc_yaonong.png",
        tag = "控火要诀",
        intro = {
            "点添柴控炉温贴近金线，",
            "火色转黄后再调风门！",
        },
        qa = {
            {
                q = "问：添柴会怎样？",
                a = {
                    "柴火有余温会惯性上升，",
                    "先慢添后勤添防爆炉！",
                },
            },
            {
                q = "问：何时点止火？",
                a = {
                    "千二百度见丹熟九成后，",
                    "点止火再选缓冷或急冷！",
                },
            },
        },
    },
    {
        id = "first_pill",
        screen = "room",
        npc = "白眉师叔",
        portrait = "image/portrait/npc_yaonong.png",
        tag = "成丹妙用",
        intro = {
            "恭喜出丹！丹在丹柜里，",
            "能吃涨修为也能卖灵石。",
        },
        qa = {
            {
                q = "问：品质有啥用？",
                a = {
                    "品质越高涨修为越多，",
                    "拿去坊市卖也更值钱！",
                },
            },
            {
                q = "问：先吃还是卖？",
                a = {
                    "前期建议打开丹柜服用，",
                    "早日突破炼更高级丹！",
                },
            },
        },
    },
    {
        id = "garden_intro",
        screen = "garden",
        npc = "白眉师叔",
        portrait = "image/portrait/npc_yaonong.png",
        tag = "药圃指引",
        intro = {
            "自己种草最省灵石！",
            "点空地播种、成熟全收。",
        },
        qa = {
            {
                q = "问：种子哪来？",
                a = {
                    "坊市可以买各种种子，",
                    "出门历练也常能捡到！",
                },
            },
            {
                q = "问：能催熟吗？",
                a = {
                    "点灵泉浇水立刻催熟，",
                    "每天都有免费次数哦！",
                },
            },
        },
    },
    {
        id = "market_intro",
        screen = "market",
        npc = "王掌柜",
        portrait = "image/portrait/npc_wang.png",
        tag = "坊市门道",
        intro = {
            "欢迎光临青云坊市！",
            "草药种子丹方这里全有。",
        },
        qa = {
            {
                q = "问：绿签是啥？",
                a = {
                    "那是当令八五折特惠，",
                    "遇见绿签多囤点最划算！",
                },
            },
            {
                q = "问：咋赚灵石？",
                a = {
                    "回丹房接左侧委托板，",
                    "按单交丹赏银最丰厚！",
                },
            },
        },
    },
    {
        id = "cultivate_intro",
        screen = "cultivate",
        npc = "白眉师叔",
        portrait = "image/portrait/npc_yaonong.png",
        tag = "修行突破",
        intro = {
            "修为攒满点冲击突破，",
            "平时也能闭关静坐攒修。",
        },
        qa = {
            {
                q = "问：闭关代价？",
                a = {
                    "闭关会消耗寿元岁数，",
                    "还是吃丹涨修为最划算！",
                },
            },
            {
                q = "问：失败咋办？",
                a = {
                    "会损本层部分修为与寿元，",
                    "但攒底蕴且可护法保修！",
                },
            },
        },
    },
    {
        id = "travel_intro",
        screen = "travel",
        npc = "白眉师叔",
        portrait = "image/portrait/npc_yaonong.png",
        tag = "历练须知",
        intro = {
            "秘境点石板开盲盒寻宝，",
            "还能用神识透视避险哦！",
        },
        qa = {
            {
                q = "问：深入有啥好？",
                a = {
                    "找古门进深层收益翻倍，",
                    "也能随时见好就收撤离！",
                },
            },
            {
                q = "问：重伤咋办？",
                a = {
                    "右上可随时服丹回血，",
                    "重伤撤回也能保半数收获！",
                },
            },
        },
    },
    {
        id = "advanced_alchemy",
        screen = "compose",
        npc = "白眉师叔",
        portrait = "image/portrait/npc_yaonong.png",
        tag = "进阶丹道",
        intro = {
            "炼丹上手啦！看寒热条，",
            "寒热调平品质会大涨哦。",
        },
        qa = {
            {
                q = "问：寒热咋调？",
                a = {
                    "寒配热或放一株甘草，",
                    "甘草性平专治各种不调！",
                },
            },
            {
                q = "问：丹毒高了？",
                a = {
                    "过六十服丹吸收打七折，",
                    "吃清心丹或闭关可清毒。",
                },
            },
        },
    },
}

GuideData.BY_ID = {}
for _, g in ipairs(GuideData.LIST) do
    GuideData.BY_ID[g.id] = g
end

--- 按玩家当前页面与游戏进度，拣出下一条尚未读过的新手引导（无则返回 nil）
function GuideData.PickNext(state, screen)
    if not state or not state.flags or state.flags.guideMuted then return nil end
    local seen = state.flags.guidesSeen or {}
    local brewOk = (state.stats and state.stats.brewSuccess) or 0
    local dandu = (state.player and state.player.dandu) or 0

    if screen == "room" then
        if not seen.prologue then return "prologue" end
        if not seen.welcome then return "welcome" end
        if brewOk >= 1 and not seen.first_pill then return "first_pill" end
        if dandu >= 40 and not seen.advanced_alchemy then return "advanced_alchemy" end
    elseif screen == "compose" then
        if not seen.compose_basic then return "compose_basic" end
        if brewOk >= 3 and not seen.advanced_alchemy then return "advanced_alchemy" end
    elseif screen == "fire" then
        if not seen.fire_basic then return "fire_basic" end
    elseif screen == "garden" then
        if not seen.garden_intro then return "garden_intro" end
    elseif screen == "market" then
        if not seen.market_intro then return "market_intro" end
    elseif screen == "cultivate" then
        if not seen.cultivate_intro then return "cultivate_intro" end
        if dandu >= 40 and not seen.advanced_alchemy then return "advanced_alchemy" end
    elseif screen == "travel" then
        if not seen.travel_intro then return "travel_intro" end
    end
    return nil
end

return GuideData
