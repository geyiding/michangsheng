-- ============================================================================
-- ResultScreen：出丹结算（≥50% 屏宽无框大丹图 + 品质缎带 + 丹纹 + 废丹诊断 + 广告）
-- ============================================================================

local UI = require("urhox-libs/UI")
local Theme = require("ui/Theme")
local Atlas = require("ui/Atlas")
local NineSlice = require("ui/NineSlice")
local Components = require("ui/Components")
local Defs = require("data/Defs")
local AdService = require("game/AdService")
local G = require("game/GameState")

local ResultScreen = {}
local C = Theme.C

local FAIL_ADVICE = {
    hot     = "炉内偏热：加寒性药或甘草",
    cold    = "炉内偏寒：加热性药或甘草",
    weak    = "药力不足：让臣药邻格相生",
    mixed   = "药性不符：核对君臣所需药性",
    ke      = "君药受克：避开克制君药之行",
    explode = "炉温爆表：勿长按至百℃以上",
    raw     = "火候不足：多留温度于金区",
}

local root, heroStage, titleLbl, tierLbl, statLbl, comboLbl, adviceLbl, adBtn, retryAdBtn
local adUsed = false

function ResultScreen.Build(onDone, onAgain)
    titleLbl = UI.Label { text = "成丹", fontSize = 22, fontWeight = "bold", fontColor = C.ink, textAlign = "center" }
    tierLbl  = UI.Label { text = "上品 · 品质75", fontSize = 16, fontWeight = "bold", fontColor = C.cinnabar, textAlign = "center" }

    heroStage = Components.HeroStage { width = 220, height = 200 }

    statLbl  = UI.Label { text = "出丹 ×1 · 丹纹 0", fontSize = 15, fontWeight = "normal", fontColor = C.ink, textAlign = "center" }
    comboLbl = UI.Label { text = "", fontSize = 14, fontWeight = "bold", fontColor = C.gold, textAlign = "center" }
    adviceLbl = UI.Label {
        text = "", fontSize = 15, fontWeight = "normal", fontColor = C.bad,
        whiteSpace = "normal", textAlign = "center", width = "100%",
    }

    adBtn = Components.GameButton {
        text = "再加一颗", variant = "secondary", grow = true,
        onClick = function()
            local r = G.lastResult
            if not r or adUsed then return end
            local slot = r.ok and "extra" or "recover"
            local idleTxt = r.ok and "再加一颗" or "挽回药材"
            adBtn:SetDisabled(true)
            retryAdBtn:SetDisabled(true)
            adBtn:SetText("加载中")
            AdService.ShowRewarded(G.state, slot, {
                onRestore = function()
                    adBtn:SetText(idleTxt)
                    ResultScreen.Refresh()
                end,
                onReward = function()
                    adUsed = true
                    if r.ok then
                        local id = r.pill.id
                        local piles = G.state.pills[id]
                        if piles and piles[1] then piles[1][3] = piles[1][3] + 1 end
                        G.Toast("额外获得一颗！", "gold")
                    else
                        for hid, cnt in pairs(r.usedHerbs or {}) do
                            local ret = math.max(1, math.floor(cnt * 0.5))
                            G.state.herbs[hid] = (G.state.herbs[hid] or 0) + ret
                        end
                        G.Toast("已挽回半数药材", "good")
                    end
                    ResultScreen.Refresh()
                end,
                onFail = function()
                    G.Toast("广告暂未就绪", "info")
                end,
            })
        end,
    }

    retryAdBtn = Components.GameButton {
        text = "逆转炉火", variant = "primary", grow = true,
        onClick = function()
            local r = G.lastResult
            if not r or r.ok or adUsed or not G.pendingResult then return end
            adBtn:SetDisabled(true)
            retryAdBtn:SetDisabled(true)
            retryAdBtn:SetText("加载中")
            AdService.ShowRewarded(G.state, "retry_fire", {
                onRestore = function()
                    retryAdBtn:SetText("逆转炉火")
                    ResultScreen.Refresh()
                end,
                onReward = function()
                    adUsed = true
                    G.RetryLastBrew()
                    G.Toast("逆转炉火，重掌火候", "gold")
                end,
                onFail = function()
                    G.Toast("广告暂未就绪", "info")
                end,
            })
        end,
    }
    retryAdBtn:SetVisible(false)

    local storeBtn = Components.GameButton {
        text = "入丹柜", variant = "secondary", grow = true,
        onClick = function()
            AdService.CancelActive("user_leave")
            if onDone then onDone() end
        end,
    }
    local againBtn = Components.GameButton {
        text = "再炼", variant = "primary", grow = true,
        onClick = function()
            AdService.CancelActive("user_leave")
            if onAgain then onAgain() end
        end,
    }

    local card = UI.Column {
        width = "92%", maxWidth = 420, padding = 16, gap = 10, alignItems = "center",
        children = {
            NineSlice { position = "absolute", left = 0, top = 0, width = "100%", height = "100%", preset = "panel" },
            titleLbl,
            tierLbl,
            heroStage,
            statLbl,
            comboLbl,
            adviceLbl,
            UI.Row { width = "100%", gap = 10, children = { adBtn, retryAdBtn } },
            UI.Row { width = "100%", gap = 10, children = { storeBtn, againBtn } },
        },
    }

    root = UI.Panel {
        position = "absolute", left = 0, top = 0, width = "100%", height = "100%",
        backgroundColor = C.overlay, alignItems = "center", justifyContent = "center",
        zIndex = 55,
        children = { card },
    }
    root:SetVisible(false)
    return root
end

function ResultScreen.Refresh()
    local r = G.lastResult
    if not r then return end
    heroStage.imgPath = r.pill and Atlas.PillImg(r.pill.id) or nil
    if r.ok then
        heroStage.glowColor = r.tier.color
        local mark = r.isNew and "【新录】" or ""
        titleLbl:SetText(mark .. r.pill.name)
        tierLbl:SetText(string.format("%s · 品质%d", r.tier.name, r.quality))
        tierLbl:SetFontColor(r.tier.color)
        statLbl:SetText(string.format("出丹×%d  丹纹%d  经验+%d", r.yield, r.wen, r.exp))
        comboLbl:SetText(#(r.combos or {}) > 0 and table.concat(r.combos, " · ") or "")
        adviceLbl:SetText(r.pill.desc)
        adviceLbl:SetFontColor(C.inkSoft)

        local canAd = (r.tier.id ~= "shen") and (not adUsed) and (AdService.Remaining(G.state, "extra") > 0)
        adBtn:SetVisible(r.tier.id ~= "shen")
        adBtn:SetText("再加一颗")
        adBtn:SetDisabled(not canAd)
        retryAdBtn:SetVisible(false)
    else
        heroStage.glowColor = C.bad
        titleLbl:SetText("炼丹失败 · " .. (r.pill and r.pill.name or "废丹"))
        tierLbl:SetText("未成丹")
        tierLbl:SetFontColor(C.bad)
        statLbl:SetText(r.pill and r.pill.desc or "")
        comboLbl:SetText("")
        adviceLbl:SetText(FAIL_ADVICE[r.fail] or "请调整配伍与火候")
        adviceLbl:SetFontColor(C.bad)

        local canRec = (not adUsed) and (AdService.Remaining(G.state, "recover") > 0)
        adBtn:SetVisible(true)
        adBtn:SetText("挽回药材")
        adBtn:SetDisabled(not canRec)

        local canRetry = (not adUsed) and (G.pendingResult ~= nil) and (AdService.Remaining(G.state, "retry_fire") > 0)
        retryAdBtn:SetVisible(true)
        retryAdBtn:SetText("逆转炉火")
        retryAdBtn:SetDisabled(not canRetry)
    end
end

function ResultScreen.Show()
    adUsed = false
    ResultScreen.Refresh()
    if root then root:SetVisible(true) end
end

function ResultScreen.Hide()
    if root then root:SetVisible(false) end
end

return ResultScreen
