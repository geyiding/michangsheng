-- ============================================================================
-- FireScreen：三段控火小游戏（按住风箱）+ 丹劫（收缩雷环）
-- ============================================================================

local UI = require("urhox-libs/UI")
local Theme = require("ui/Theme")
local NineSlice = require("ui/NineSlice")
local Components = require("ui/Components")
local DingView = require("render/DingView")
local Fire = require("game/Fire")
local Audio = require("game/Audio")
local G = require("game/GameState")

local FireScreen = {}
local C = Theme.C

local root, stageLbl, timerLbl, scoreLbl, msgLbl, dingView
local bellowsBtn, collectBtn, tribTapBtn, tribSkipBtn, fireBottom, tribBottom

function FireScreen.Build()
    stageLbl = UI.Label { text = "文火温养", fontSize = 18, fontWeight = "bold", fontColor = C.ink }
    timerLbl = UI.Label { text = "0.0s", fontSize = 15, fontWeight = "normal", fontColor = C.wood }
    scoreLbl = UI.Label { text = "", fontSize = 14, fontWeight = "normal", fontColor = C.bronze }
    msgLbl   = UI.Label { text = "按住风箱升温", fontSize = 15, fontWeight = "normal", fontColor = C.inkSoft }

    local topBar = UI.Row {
        width = "100%", paddingRight = 110, alignItems = "center", justifyContent = "space-between",
        children = { stageLbl, timerLbl },
    }
    local infoBar = UI.Row {
        width = "100%", paddingHorizontal = 12, paddingVertical = 6,
        alignItems = "center", justifyContent = "space-between",
        children = {
            NineSlice { position = "absolute", left = 0, top = 0, width = "100%", height = "100%", preset = "cell" },
            msgLbl, scoreLbl,
        },
    }

    dingView = DingView {
        flexGrow = 1, width = "100%", mode = "fire",
        onTribTap = function()
            if G.tribSession then
                local res = Fire.TapTribulation(G.tribSession)
                if res == "perfect" then G.Toast("完美挡劫！", "gold")
                elseif res == "hit" then G.Toast("成功挡下", "good")
                elseif res == "miss" then G.Toast("惜败一雷", "bad") end
                Audio.PlaySFX(res == "miss" and "fail" or "ding")
            end
        end,
    }

    -- 底部巨型风箱按住钮（≥120×120）
    bellowsBtn = UI.Column {
        width = 144, height = 132, alignItems = "center", justifyContent = "center",
        transition = "scale 0.08s easeOut",
        children = {
            NineSlice { position = "absolute", left = 0, top = 0, width = "100%", height = "100%", preset = "btn_primary" },
            UI.Label { text = "按住鼓风", fontSize = 18, fontWeight = "bold", fontColor = C.paper },
            UI.Label { text = "松开降温", fontSize = 13, fontWeight = "normal", fontColor = C.goldSoft },
        },
        onPointerDown = function()
            if bellowsBtn and bellowsBtn.SetStyle then bellowsBtn:SetStyle({ scale = 0.94 }) end
            if G.fireSession then
                Fire.SetHolding(G.fireSession, true)
                Audio.PlaySFX("bellows")
            end
        end,
        onPointerUp = function()
            if bellowsBtn and bellowsBtn.SetStyle then bellowsBtn:SetStyle({ scale = 1.0 }) end
            if G.fireSession then Fire.SetHolding(G.fireSession, false) end
        end,
        onPointerLeave = function()
            if bellowsBtn and bellowsBtn.SetStyle then bellowsBtn:SetStyle({ scale = 1.0 }) end
            if G.fireSession then Fire.SetHolding(G.fireSession, false) end
        end,
    }

    collectBtn = Components.GameButton {
        text = "收丹", variant = "primary", width = 104, height = 64, fontSize = 18,
        onClick = function()
            if G.fireSession and Fire.TapCollect(G.fireSession) then
                Audio.PlaySFX("ding")
                G.Toast("凝丹成功！", "gold")
            end
        end,
    }
    collectBtn:SetVisible(false)

    fireBottom = UI.Row {
        width = "100%", height = 146, alignItems = "center", justifyContent = "center", gap = 16,
        children = { bellowsBtn, collectBtn },
    }

    tribTapBtn = Components.GameButton {
        text = "御雷挡劫", variant = "primary", grow = true, height = 56, fontSize = 18,
        onClick = function()
            if G.tribSession then
                local res = Fire.TapTribulation(G.tribSession)
                Audio.PlaySFX(res == "miss" and "fail" or "ding")
            end
        end,
    }
    tribSkipBtn = Components.GameButton {
        text = "跳过天劫", variant = "secondary", width = 104, height = 56, fontSize = 15,
        onClick = function()
            if G.tribSession then
                Fire.SkipTribulation(G.tribSession)
                G.FinishTribulation()
            end
        end,
    }
    tribBottom = UI.Row {
        width = "100%", height = 72, alignItems = "center", gap = 12,
        children = { tribSkipBtn, tribTapBtn },
    }
    tribBottom:SetVisible(false)

    root = UI.Column {
        position = "absolute", left = 0, top = 0, width = "100%", height = "100%", zIndex = 55,
        backgroundColor = C.paper, paddingHorizontal = 14, paddingVertical = 10, gap = 8,
        children = { topBar, infoBar, dingView, fireBottom, tribBottom },
    }
    root:SetVisible(false)
    return root
end

function FireScreen.Refresh()
    if not root or not root:IsVisible() then return end
    if G.screen == "tribulation" and G.tribSession then
        local tr = G.tribSession
        dingView.mode = "tribulation"
        fireBottom:SetVisible(false)
        tribBottom:SetVisible(true)
        stageLbl:SetText("神品丹劫")
        timerLbl:SetText(string.format("第 %d/%d 道", tr.index, tr.total))
        scoreLbl:SetText(string.format("挡%d 完美%d", tr.hits, tr.perfects))
        msgLbl:SetText("光环重合中心金圈时点击")
        return
    end

    local fs = G.fireSession
    if not fs then return end
    dingView.mode = "fire"
    fireBottom:SetVisible(true)
    tribBottom:SetVisible(false)
    local st = Fire.STAGES[fs.stageIdx]
    stageLbl:SetText(st.name)
    local rem = math.max(0, st.dur - fs.stageTime)
    timerLbl:SetText(string.format("余 %.1fs", rem))

    local parts = {}
    for i = 1, 3 do
        if fs.stageScores[i] then
            local miao = fs.stageMiao[i] and "妙" or ""
            parts[#parts + 1] = string.format("%d/%d%s", fs.stageScores[i], Fire.STAGES[i].maxScore, miao)
        end
    end
    scoreLbl:SetText(#parts > 0 and table.concat(parts, " ") or "三段控火")

    local lo, hi = Fire.GetBand(fs, fs.stageIdx)
    if fs.temp >= Fire.EXPLODE_TEMP then
        msgLbl:SetText("炉温过热！速松风箱")
        msgLbl:SetFontColor(C.bad)
    elseif fs.temp >= lo and fs.temp <= hi then
        msgLbl:SetText("火候正好，稳住")
        msgLbl:SetFontColor(C.good)
    else
        msgLbl:SetText(string.format("目标区间 %d~%d℃", math.floor(lo), math.floor(hi)))
        msgLbl:SetFontColor(C.inkSoft)
    end
    collectBtn:SetVisible(fs.collectReady and not fs.collectTapped)
end

function FireScreen.Show()
    if root then root:SetVisible(true); FireScreen.Refresh() end
end

function FireScreen.Hide()
    if root then root:SetVisible(false) end
end

return FireScreen
