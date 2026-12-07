-- ============================================================================
-- UpdateNotesDialog：倒序更新公告弹窗（复用控件 + ScrollToTop + 防裁剪）
-- ============================================================================

local UI = require("urhox-libs/UI")
local Theme = require("ui/Theme")
local Components = require("ui/Components")
local NineSlice = require("ui/NineSlice")
local UpdateNotes = require("data/UpdateNotes")

local UpdateNotesDialog = {}
local C = Theme.C

local root, scrollView

function UpdateNotesDialog.Build()
    local entries = UpdateNotes.entries or {}
    local latestDate = entries[1] and entries[1].date or ""
    local sumLeft = UI.Label {
        text = latestDate ~= "" and ("最新 · " .. latestDate) or "暂无更新记录",
        fontSize = 14, fontWeight = "normal", fontColor = C.inkSoft,
    }
    local sumRight = UI.Label {
        text = string.format("共 %d 期", #entries),
        fontSize = 14, fontWeight = "bold", fontColor = C.cinnabar,
    }
    local sumRow = UI.Row {
        width = "100%", alignItems = "center", justifyContent = "space-between",
        children = { sumLeft, sumRight },
    }

    local cards = {}
    for idx, entry in ipairs(entries) do
        local isLatest = (idx == 1)
        local itemRows = {}
        for _, line in ipairs(entry.items or {}) do
            itemRows[#itemRows + 1] = UI.Row {
                width = "100%", alignItems = "flex-start", gap = 6,
                children = {
                    UI.Label { text = "·", fontSize = 15, fontWeight = "bold", fontColor = C.cinnabar, flexShrink = 0 },
                    UI.Panel {
                        flexGrow = 1, flexBasis = 0, flexShrink = 1, minWidth = 0,
                        children = {
                            UI.Label {
                                text = line, fontSize = 14, fontWeight = "normal",
                                fontColor = C.ink, whiteSpace = "normal", width = "100%",
                            },
                        },
                    },
                },
            }
        end
        cards[#cards + 1] = UI.Column {
            width = "100%", padding = 10, gap = 6,
            children = {
                NineSlice {
                    position = "absolute", left = 0, top = 0, width = "100%", height = "100%",
                    preset = isLatest and "cell_sel" or "cell",
                },
                UI.Row {
                    width = "100%", alignItems = "center", gap = 8,
                    children = {
                        UI.Label { text = entry.date, fontSize = 13, fontWeight = "bold", fontColor = C.wood },
                        UI.Label { text = entry.title, fontSize = 15, fontWeight = "bold", fontColor = C.ink, flexShrink = 1 },
                        UI.Spacer(),
                        isLatest and UI.Label { text = "最新", fontSize = 13, fontWeight = "bold", fontColor = C.cinnabar } or nil,
                    },
                },
                UI.Column { width = "100%", gap = 4, children = itemRows },
            },
        }
    end

    scrollView = UI.ScrollView {
        width = "100%", height = 290,
        scrollDirection = "vertical",
        children = {
            UI.Column { width = "100%", gap = 8, children = cards },
        },
    }

    local closeBtn = Components.GameButton {
        text = "知道了", variant = "primary", grow = true,
        onClick = function() UpdateNotesDialog.Hide() end,
    }

    root = Components.ModalShell {
        title = "更新公告",
        zIndex = 80,
        onClose = function() UpdateNotesDialog.Hide() end,
        children = { sumRow, scrollView, UI.Row { width = "100%", children = { closeBtn } } },
    }
    root:SetVisible(false)
    return root
end

function UpdateNotesDialog.Show()
    if not root then return end
    if scrollView and scrollView.ScrollToTop then
        pcall(function() scrollView:ScrollToTop() end)
    end
    root:SetVisible(true)
end

function UpdateNotesDialog.Hide()
    if root then root:SetVisible(false) end
end

return UpdateNotesDialog
