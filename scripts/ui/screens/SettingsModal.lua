-- ============================================================================
-- SettingsModal：总设置（音乐/音效开关·无震动、双端存档、兑换码、更新公告、两次红字确认重置）
-- ============================================================================

local UI = require("urhox-libs/UI")
local Theme = require("ui/Theme")
local Components = require("ui/Components")
local Save = require("game/Save")
local G = require("game/GameState")
local UpdateNotesDialog = require("ui/screens/UpdateNotesDialog")

local SettingsModal = {}
local C = Theme.C

local root, resetStep1, resetStep2
local bgmBtn, sfxBtn, localLbl, cloudLbl, saveBtn, codeField, codeMsgLbl, notesBadge
local onResetDoneCb, onResetGuidesCb

function SettingsModal.Build(onResetDone, onResetGuides)
    onResetDoneCb = onResetDone
    onResetGuidesCb = onResetGuides

    bgmBtn = Components.GameButton {
        text = "开", width = 76, height = 36,
        onClick = function() G.SetAudio("bgm", not G.prefs.bgm); SettingsModal.Refresh() end,
    }
    sfxBtn = Components.GameButton {
        text = "开", width = 76, height = 36,
        onClick = function() G.SetAudio("sfx", not G.prefs.sfx); SettingsModal.Refresh() end,
    }
    local audioRow = UI.Row {
        width = "100%", alignItems = "center", justifyContent = "space-between",
        children = {
            UI.Row { alignItems = "center", gap = 6, children = {
                UI.Label { text = "音乐", fontSize = 15, fontWeight = "normal", fontColor = C.ink },
                bgmBtn,
            } },
            UI.Row { alignItems = "center", gap = 6, children = {
                UI.Label { text = "音效", fontSize = 15, fontWeight = "normal", fontColor = C.ink },
                sfxBtn,
            } },
        },
    }

    localLbl = UI.Label { text = "本地：未保存", fontSize = 14, fontWeight = "normal", fontColor = C.ink }
    cloudLbl = UI.Label { text = "云端：未同步", fontSize = 14, fontWeight = "normal", fontColor = C.ink }
    local autoHint = UI.Label { text = "自动：本地30秒 · 云120秒", fontSize = 13, fontWeight = "normal", fontColor = C.inkSoft }

    saveBtn = Components.GameButton {
        text = "保存", variant = "primary", grow = true, height = 40,
        onClick = function()
            saveBtn:SetDisabled(true)
            saveBtn:SetText("保存中")
            Save.SaveLocal(G.ExportData())
            local dispatched = Save.SaveCloud(G.ExportData(), function(ok)
                saveBtn:SetText("保存")
                saveBtn:SetDisabled(false)
                SettingsModal.Refresh()
                G.Toast(ok and "双端已保存" or "云端保存失败", ok and "good" or "bad")
            end)
            if not dispatched then
                saveBtn:SetText("保存")
                saveBtn:SetDisabled(false)
                SettingsModal.Refresh()
                G.Toast("本地已保存", "good")
            end
        end,
    }
    local readCloudBtn = Components.GameButton {
        text = "读云档", variant = "secondary", grow = true, height = 40,
        onClick = function()
            Save.StartupSync(function(res)
                if res.data then
                    G.ApplyLoadedData(res.data)
                    G.Toast("已读取云档", "good")
                elseif res.action == "need_confirm" then
                    G.Toast("云端读取失败", "bad")
                else
                    G.Toast("云端暂无存档", "info")
                end
                SettingsModal.Refresh()
            end)
        end,
    }

    codeField = UI.TextField {
        placeholder = "输入兑换码", fontSize = 15, height = 38,
        flexGrow = 1, flexBasis = 0, backgroundColor = C.paperDeep,
        paddingHorizontal = 10, borderRadius = 8,
    }
    codeMsgLbl = UI.Label { text = "", fontSize = 13, fontWeight = "normal", fontColor = C.good }
    local codeBtn = Components.GameButton {
        text = "兑换", variant = "secondary", width = 76, height = 38,
        onClick = function()
            local txt = codeField.GetText and codeField:GetText() or (codeField.props and codeField.props.text) or ""
            local ok, msg = G.RedeemCode(txt)
            codeMsgLbl:SetFontColor(ok and C.good or C.bad)
            codeMsgLbl:SetText(msg or "")
            if ok and codeField.SetText then codeField:SetText("") end
        end,
    }
    local codeRow = UI.Row { width = "100%", gap = 8, alignItems = "center", children = { codeField, codeBtn } }

    notesBadge = Components.UpdateBadge()
    local notesBtn = Components.GameButton {
        text = "更新公告", variant = "secondary", grow = true, height = 40, fontSize = 14,
        badge = notesBadge,
        onClick = function()
            G.MarkNotesRead()
            SettingsModal.Refresh()
            UpdateNotesDialog.Show()
        end,
    }
    local replayGuideBtn = Components.GameButton {
        text = "重开指引", variant = "secondary", grow = true, height = 40, fontSize = 14,
        onClick = function()
            G.ResetGuides()
            SettingsModal.Hide()
            G.Toast("新手指引已重开", "good")
            if onResetGuidesCb then onResetGuidesCb() end
        end,
    }
    local resetBtn = Components.GameButton {
        text = "重置游戏", variant = "danger", grow = true, height = 40, fontSize = 14,
        onClick = function()
            resetStep1:SetVisible(true)
        end,
    }
    local bottomRow = UI.Row {
        width = "100%", gap = 6, overflow = "visible",
        children = { notesBtn, replayGuideBtn, resetBtn },
    }

    root = Components.ModalShell {
        title = "游戏设置",
        zIndex = 65,
        onClose = function() SettingsModal.Hide() end,
        children = {
            audioRow,
            autoHint,
            localLbl,
            cloudLbl,
            UI.Row { width = "100%", gap = 10, children = { saveBtn, readCloudBtn } },
            codeRow,
            codeMsgLbl,
            bottomRow,
        },
    }
    root:SetVisible(false)

    -- 两次红色警告确认弹窗 1/2
    resetStep1 = Components.ModalShell {
        title = "危险警告",
        zIndex = 85,
        onClose = function() resetStep1:SetVisible(false) end,
        children = {
            UI.Label {
                text = "将永久清除本地与云端进度，不可恢复。",
                fontSize = 16, fontWeight = "bold", fontColor = C.bad,
                whiteSpace = "normal", textAlign = "center", width = "100%",
            },
            UI.Row {
                width = "100%", gap = 12,
                children = {
                    Components.GameButton { text = "取消", grow = true, onClick = function() resetStep1:SetVisible(false) end },
                    Components.GameButton {
                        text = "继续重置", variant = "danger", grow = true,
                        onClick = function()
                            resetStep1:SetVisible(false)
                            resetStep2:SetVisible(true)
                        end,
                    },
                },
            },
        },
    }
    resetStep1:SetVisible(false)

    -- 两次红色警告确认弹窗 2/2
    resetStep2 = Components.ModalShell {
        title = "最后确认",
        zIndex = 86,
        onClose = function() resetStep2:SetVisible(false) end,
        children = {
            UI.Label {
                text = "再次确认彻底删档重开？此操作无法撤销。",
                fontSize = 16, fontWeight = "bold", fontColor = C.bad,
                whiteSpace = "normal", textAlign = "center", width = "100%",
            },
            UI.Row {
                width = "100%", gap = 12,
                children = {
                    Components.GameButton { text = "保留存档", grow = true, onClick = function() resetStep2:SetVisible(false) end },
                    Components.GameButton {
                        text = "彻底清空", variant = "danger", grow = true,
                        onClick = function()
                            resetStep2:SetVisible(false)
                            SettingsModal.Hide()
                            Save.ResetAll(function()
                                G.Init()
                                G.Toast("已重开新局", "info")
                                if onResetDoneCb then onResetDoneCb() end
                            end)
                        end,
                    },
                },
            },
        },
    }
    resetStep2:SetVisible(false)

    return root, resetStep1, resetStep2
end

function SettingsModal.Refresh()
    if not root or not G.state then return end
    bgmBtn:SetText(G.prefs.bgm and "开" or "关")
    bgmBtn:SetVariant(G.prefs.bgm and "primary" or "secondary")
    sfxBtn:SetText(G.prefs.sfx and "开" or "关")
    sfxBtn:SetVariant(G.prefs.sfx and "primary" or "secondary")

    localLbl:SetText("本地：" .. (Save.localTimeStr or "未保存"))
    localLbl:SetFontColor(Save.localSaveFailed and C.bad or C.ink)
    cloudLbl:SetText("云端：" .. (Save.cloudTimeStr or "未同步"))
    cloudLbl:SetFontColor(Save.cloudSaveFailed and C.bad or C.ink)

    notesBadge:SetVisible(G.HasUnreadNotes())
end

function SettingsModal.Show()
    SettingsModal.Refresh()
    if root then root:SetVisible(true) end
end

function SettingsModal.Hide()
    if root then root:SetVisible(false) end
end

return SettingsModal
