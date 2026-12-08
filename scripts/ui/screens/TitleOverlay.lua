-- ============================================================================
-- TitleOverlay：启动云同步与换设备防覆盖确认弹窗
-- ============================================================================

local UI = require("urhox-libs/UI")
local Theme = require("ui/Theme")
local Components = require("ui/Components")
local Save = require("game/Save")

local TitleOverlay = {}
local C = Theme.C

local root, msgLbl, retryBtn, newBtn, onResolveCb

function TitleOverlay.Build(onResolve)
    onResolveCb = onResolve
    msgLbl = UI.Label {
        text = "正在校验云端存档…",
        fontSize = 15, fontWeight = "normal", fontColor = C.ink,
        whiteSpace = "normal", textAlign = "center", width = "100%",
    }
    retryBtn = Components.GameButton {
        text = "重试读取", variant = "primary", grow = true,
        onClick = function()
            TitleOverlay.ShowChecking()
            Save.StartupSync(function(res) TitleOverlay.HandleSyncResult(res) end)
        end,
    }
    newBtn = Components.GameButton {
        text = "开始新档", variant = "secondary", grow = true,
        onClick = function()
            Save.ConfirmNewGameResetLock()
            TitleOverlay.Hide()
            if onResolveCb then onResolveCb({ action = "new_game" }) end
        end,
    }
    local btnRow = UI.Row {
        width = "100%", gap = 12,
        children = { newBtn, retryBtn },
    }
    root = Components.ModalShell {
        title = "云端同步",
        blockOutside = true,
        zIndex = 90,
        children = { msgLbl, btnRow },
    }
    root._btnRow = btnRow
    root:SetVisible(false)
    return root
end

function TitleOverlay.ShowChecking()
    if not root then return end
    root:SetTitle("云端同步")
    msgLbl:SetText("正在校验云端存档…")
    root._btnRow:SetVisible(false)
    root:SetVisible(true)
end

function TitleOverlay.ShowConfirm()
    if not root then return end
    root:SetTitle("读取失败")
    msgLbl:SetText("云存档读取超时或失败，为防覆盖旧进度请先重试读取。") -- @ui-gate: allow
    root._btnRow:SetVisible(true)
    root:SetVisible(true)
end

function TitleOverlay.Hide()
    if root then root:SetVisible(false) end
end

function TitleOverlay.IsVisible()
    return root and root.IsVisible and root:IsVisible() or false
end

function TitleOverlay.HandleSyncResult(res)
    if res.action == "need_confirm" then
        TitleOverlay.ShowConfirm()
    else
        TitleOverlay.Hide()
        if onResolveCb then onResolveCb(res) end
    end
end

return TitleOverlay
