-- ============================================================================
-- FateModals：渡劫飞升结业弹窗 + 寿元耗尽（续命/广告/坐化轮回）终局弹窗
--   · 全部按钮 ≤ 4 字、文案精短、ModalShell 定高 0px 跳变、零框中框
-- ============================================================================

local UI = require("urhox-libs/UI")
local Theme = require("ui/Theme")
local Components = require("ui/Components")
local Calendar = require("game/Calendar")
local Cultivation = require("game/Cultivation")
local Achievements = require("game/Achievements")
local AdService = require("game/AdService")
local Save = require("game/Save")
local Audio = require("game/Audio")
local G = require("game/GameState")

local FateModals = {}
local C = Theme.C
local floor = math.floor

local ascendModal, ascStat1Lbl, ascStat2Lbl
local lifespanModal, lifeInfoLbl, lifePillBtn, lifeAdBtn
local offlineModal, offInfoLbl, offSubLbl, offDoubleBtn
local onRebirthCb = nil

local function doRebirth()
    local s = G.state
    if not s then return end
    Cultivation.Rebirth(s, Cultivation.BestKnownPillId(s))
    Achievements.CheckAll(s)
    Save.SaveLocal(s)
    if ascendModal then ascendModal:SetVisible(false) end
    if lifespanModal then lifespanModal:SetVisible(false) end
    Audio.PlaySFX("breakthrough")
    G.Toast("转世重修，丹录犹存", "gold")
    G.Bump()
    if onRebirthCb then onRebirthCb() end
end

local function refreshAscend()
    if not ascendModal or not G.state then return end
    local s = G.state
    local p = s.player
    local st = s.stats or {}
    ascStat1Lbl:SetText(string.format("道龄%d岁 · 第%d世 · 成丹%d炉", floor(p.age or 16), (s.rebirth or 0) + 1, st.brewSuccess or 0))
    ascStat2Lbl:SetText(string.format("神品%d颗 · 丹录%d/%d", st.shenCount or 0, G.KnownCount(), G.CollectionTotal()))
end

local function refreshLifespan()
    if not lifespanModal or not G.state then return end
    local s = G.state
    local p = s.player
    lifeInfoLbl:SetText(string.format("%s · 寿元%d/%d岁", G.RealmText(), floor(p.age or 16), floor(p.lifespan or 100)))

    local cnt, _ = Cultivation.CountLifespanPills(s)
    if cnt > 0 then
        lifePillBtn:SetText("服丹续命")
        lifePillBtn:SetDisabled(false)
    else
        lifePillBtn:SetText("无延寿丹")
        lifePillBtn:SetDisabled(true)
    end

    local adLeft = AdService.Remaining(s, "lifespan")
    lifeAdBtn:SetText("天机续寿")
    lifeAdBtn:SetDisabled(adLeft <= 0)
end

function FateModals.Build(onRebirthDone)
    onRebirthCb = onRebirthDone

    -- 1. 渡劫飞升结业弹窗
    ascStat1Lbl = UI.Label { text = "", fontSize = 14, fontWeight = "bold", fontColor = C.ink, width = "100%", textAlign = "center" }
    ascStat2Lbl = UI.Label { text = "", fontSize = 14, fontWeight = "normal", fontColor = C.inkSoft, width = "100%", textAlign = "center" }
    ascendModal = Components.ModalShell {
        title = "九天飞升",
        height = 368,
        maxWidth = 344,
        zIndex = 88,
        blockOutside = true,
        hideClose = true,
        children = {
            UI.Row {
                width = "100%", justifyContent = "center",
                children = { Components.HeroStage { width = 124, height = 124, imgPath = "image/portrait/hero_meditate.png", glowColor = C.gold } },
            },
            UI.Label { text = "渡劫飞升，得证仙道", fontSize = 16, fontWeight = "bold", fontColor = C.cinnabar, width = "100%", textAlign = "center" },
            UI.Column { width = "100%", height = 48, justifyContent = "center", gap = 4, children = { ascStat1Lbl, ascStat2Lbl } },
            UI.Row {
                width = "100%", gap = 10,
                children = {
                    Components.GameButton {
                        text = "留世全收", variant = "secondary", grow = true, height = 44, fontSize = 15,
                        onClick = function() Audio.PlaySFX("click"); ascendModal:SetVisible(false) end,
                    },
                    Components.GameButton {
                        text = "携蕴轮回", variant = "primary", grow = true, height = 44, fontSize = 15,
                        onClick = doRebirth,
                    },
                },
            },
        },
    }
    ascendModal:SetVisible(false)

    -- 2. 大限已至终局弹窗
    lifeInfoLbl = UI.Label { text = "", fontSize = 15, fontWeight = "bold", fontColor = C.bad, width = "100%", textAlign = "center" }
    lifePillBtn = Components.GameButton {
        text = "服丹续命", variant = "secondary", grow = true, height = 42, fontSize = 14,
        onClick = function()
            local best = Cultivation.FindBestLifespanPill(G.state)
            if not best then G.Toast("暂无延寿丹", "bad"); return end
            local ok = G.ConsumeStoredPill(best.pillId, best.slotIdx)
            if ok and not Calendar.IsLifespanExhausted(G.state) then
                lifespanModal:SetVisible(false)
            else
                refreshLifespan()
            end
        end,
    }
    lifeAdBtn = Components.GameButton {
        text = "天机续寿", variant = "primary", grow = true, height = 42, fontSize = 14,
        onClick = function()
            if AdService.Remaining(G.state, "lifespan") <= 0 then
                G.Toast("今日天机已尽", "info"); return
            end
            lifeAdBtn:SetDisabled(true)
            lifeAdBtn:SetText("加载中")
            AdService.ShowRewarded(G.state, "lifespan", {
                onRestore = function() refreshLifespan() end,
                onReward = function()
                    local p = G.state.player
                    p.lifespan = p.lifespan + 15
                    Save.SaveLocal(G.state)
                    Audio.PlaySFX("success")
                    G.Toast("天机续寿+15年", "gold")
                    if not Calendar.IsLifespanExhausted(G.state) then
                        lifespanModal:SetVisible(false)
                    else
                        refreshLifespan()
                    end
                    G.Bump()
                end,
                onFail = function() G.Toast("广告暂未就绪", "info") end,
            })
        end,
    }
    local lifeRebirthBtn = Components.GameButton {
        text = "坐化轮回", variant = "danger", grow = true, height = 44, fontSize = 15,
        onClick = doRebirth,
    }

    lifespanModal = Components.ModalShell {
        title = "大限已至",
        height = 376,
        maxWidth = 344,
        zIndex = 90,
        blockOutside = true,
        hideClose = true,
        children = {
            UI.Row {
                width = "100%", justifyContent = "center",
                children = { Components.HeroStage { width = 104, height = 104, imgPath = "image/ui/icon_hourglass.png", glowColor = C.bad } },
            },
            UI.Column {
                width = "100%", height = 48, justifyContent = "center", gap = 4,
                children = {
                    lifeInfoLbl,
                    UI.Label { text = "寿终将近，请择续命或轮回", fontSize = 14, fontWeight = "normal", fontColor = C.inkSoft, width = "100%", textAlign = "center" },
                },
            },
            UI.Row { width = "100%", gap = 8, children = { lifePillBtn, lifeAdBtn } },
            UI.Row { width = "100%", children = { lifeRebirthBtn } },
        },
    }
    lifespanModal:SetVisible(false)

    -- 3. 离线收益结算与双倍领取弹窗
    offInfoLbl = UI.Label { text = "", fontSize = 15, fontWeight = "bold", fontColor = C.ink, width = "100%", textAlign = "center" }
    offSubLbl  = UI.Label { text = "", fontSize = 13, fontWeight = "normal", fontColor = C.inkSoft, width = "100%", textAlign = "center" }
    offDoubleBtn = Components.GameButton {
        text = "双倍领取", variant = "primary", grow = true, height = 44, fontSize = 15,
        onClick = function()
            local info = G.pendingOffline
            if not info or (info.cultGain or 0) <= 0 then
                G.pendingOffline = nil
                offlineModal:SetVisible(false)
                return
            end
            if AdService.Remaining(G.state, "offline_double") <= 0 then
                G.Toast("今日翻倍已尽", "info"); return
            end
            offDoubleBtn:SetDisabled(true)
            offDoubleBtn:SetText("加载中")
            AdService.ShowRewarded(G.state, "offline_double", {
                onRestore = function() FateModals.RefreshOffline() end,
                onReward = function()
                    local bonus = info.cultGain or 0
                    G.state.player.cult = G.state.player.cult + bonus
                    G.pendingOffline = nil
                    Save.SaveLocal(G.state)
                    offlineModal:SetVisible(false)
                    Audio.PlaySFX("success")
                    G.Toast("双倍修为 +" .. Theme.FormatNum(bonus), "gold")
                    G.Bump()
                end,
                onFail = function() G.Toast("广告暂未就绪", "info") end,
            })
        end,
    }
    offlineModal = Components.ModalShell {
        title = "闭关归来",
        height = 336,
        maxWidth = 344,
        zIndex = 86,
        blockOutside = true,
        hideClose = true,
        children = {
            UI.Row {
                width = "100%", justifyContent = "center",
                children = { Components.HeroStage { width = 104, height = 104, imgPath = "image/portrait/hero_meditate.png", glowColor = C.gold } },
            },
            UI.Column {
                width = "100%", height = 48, justifyContent = "center", gap = 4,
                children = { offInfoLbl, offSubLbl },
            },
            UI.Row {
                width = "100%", gap = 10,
                children = {
                    Components.GameButton {
                        text = "直接收下", variant = "secondary", grow = true, height = 44, fontSize = 15,
                        onClick = function()
                            Audio.PlaySFX("click")
                            G.pendingOffline = nil
                            offlineModal:SetVisible(false)
                            G.Bump()
                        end,
                    },
                    offDoubleBtn,
                },
            },
        },
    }
    offlineModal:SetVisible(false)

    return ascendModal, lifespanModal, offlineModal
end

function FateModals.RefreshOffline()
    if not offlineModal or not G.state then return end
    local info = G.pendingOffline or { elapsed = 3600, cultGain = 0, gardenDays = 0 }
    local durTxt = Cultivation.FormatOfflineDuration(info.elapsed or 0)
    offInfoLbl:SetText(string.format("离别%s，静坐得修为 +%s", durTxt, Theme.FormatNum(info.cultGain or 0)))
    local gd = info.gardenDays or 0
    offSubLbl:SetText(gd > 0 and string.format("药圃生长%d天 · 看广告修为翻倍", gd) or "看广告可令本次离线修为翻倍")
    local canDbl = (info.cultGain or 0) > 0 and AdService.Remaining(G.state, "offline_double") > 0
    offDoubleBtn:SetText("双倍领取")
    offDoubleBtn:SetDisabled(not canDbl)
end

function FateModals.ShowOffline()
    if not offlineModal or not G.pendingOffline then return end
    FateModals.RefreshOffline()
    offlineModal:SetVisible(true)
end

function FateModals.IsOfflineVisible()
    return offlineModal ~= nil and offlineModal:IsVisible() == true
end

function FateModals.ShowAscend()
    if not ascendModal then return end
    refreshAscend()
    ascendModal:SetVisible(true)
end

function FateModals.ShowLifespan()
    if not lifespanModal then return end
    refreshLifespan()
    lifespanModal:SetVisible(true)
end

function FateModals.HideAll()
    if ascendModal then ascendModal:SetVisible(false) end
    if lifespanModal then lifespanModal:SetVisible(false) end
    if offlineModal then offlineModal:SetVisible(false) end
end

function FateModals.IsAscendVisible()
    return ascendModal ~= nil and ascendModal:IsVisible() == true
end

function FateModals.IsLifespanVisible()
    return lifespanModal ~= nil and lifespanModal:IsVisible() == true
end

return FateModals
