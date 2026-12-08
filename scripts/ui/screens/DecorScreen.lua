-- ============================================================================
-- DecorScreen：丹房五行陈设与风水加成弹窗（P2）
-- ============================================================================

local UI = require("urhox-libs/UI")
local Theme = require("ui/Theme")
local Components = require("ui/Components")
local Defs = require("data/Defs")
local DecorData = require("data/DecorData")
local Talents = require("game/Talents")
local G = require("game/GameState")

local DecorScreen = {}
local C = Theme.C

local root, fsLbl, slots, detStage, detTitle, detDesc, actBtn
local selIdx = 1

function DecorScreen.Build(onClose)
    fsLbl = UI.Label { text = "风水：未聚行", fontSize = 14, fontWeight = "bold", fontColor = C.bronze }

    slots = {}
    local cells = {}
    for i = 1, 9 do
        local sw = Components.PureSlot {
            height = 68,
            onClick = function() selIdx = i; DecorScreen.Refresh() end,
        }
        slots[i] = sw
        cells[#cells + 1] = sw
    end
    local grid = UI.SimpleGrid { columns = 3, gap = 8, width = "100%", children = cells }

    detStage = Components.HeroStage { width = 80, height = 80 }
    detTitle = UI.Label { text = "", fontSize = 16, fontWeight = "bold", fontColor = C.ink }
    detDesc  = UI.Label { text = "", fontSize = 13, fontWeight = "normal", fontColor = C.inkSoft, whiteSpace = "normal", width = "100%" }
    actBtn = Components.GameButton {
        text = "摆放", variant = "primary", width = 76, height = 40,
        onClick = function()
            local d = DecorData.ITEMS[selIdx]
            if d then G.BuyAndPlaceDecor(d.id); DecorScreen.Refresh() end
        end,
    }

    local dock = UI.Row {
        width = "100%", height = 84, flexShrink = 0, alignItems = "center", gap = 8,
        children = {
            detStage,
            UI.Column { flexGrow = 1, flexBasis = 0, gap = 2, children = { detTitle, detDesc } },
            actBtn,
        },
    }

    root = Components.ModalShell {
        title = "丹房陈设",
        height = 426,
        zIndex = 60,
        onClose = onClose,
        children = { fsLbl, grid, dock },
    }
    root:SetVisible(false)
    return root
end

function DecorScreen.Refresh()
    if not root or not G.state then return end
    local s = G.state
    local _, allFive, counts = Talents.FengshuiBonus(s, nil)
    local parts = {}
    for _, wx in ipairs(Defs.WX_ORDER) do
        parts[#parts + 1] = Defs.WX[wx].name .. (counts[wx] or 0)
    end
    fsLbl:SetText(table.concat(parts, " ") .. (allFive and " · 五行调和+1" or ""))

    for i = 1, 9 do
        local d = DecorData.ITEMS[i]
        local sw = slots[i]
        local owned = s.decorOwned[d.id] == true
        local placed = (s.decorPlaced[d.slot] == d.id)
        sw.imgPath = d.image
        sw.selected = (i == selIdx)
        sw.locked = false
        sw.glowColor = Defs.WX[d.wx].color
        sw.badgeText = placed and "置" or (owned and "藏" or "")
        sw.badgeColor = placed and C.gold or C.wood
    end

    local d = DecorData.ITEMS[selIdx]
    if d then
        local owned = s.decorOwned[d.id] == true
        local placed = (s.decorPlaced[d.slot] == d.id)
        detStage.imgPath = d.image
        detStage.glowColor = Defs.WX[d.wx].color
        detTitle:SetText(d.name .. " · " .. Defs.WX[d.wx].name)
        detDesc:SetText(owned and d.desc or (d.desc .. " · " .. d.price .. "石"))
        if placed then
            actBtn:SetText("已摆"); actBtn:SetDisabled(true)
        elseif owned then
            actBtn:SetText("摆放"); actBtn:SetDisabled(false)
        else
            actBtn:SetText("购摆"); actBtn:SetDisabled(s.stones < d.price)
        end
    end
end

function DecorScreen.Show()
    DecorScreen.Refresh()
    if root then root:SetVisible(true) end
end

function DecorScreen.Hide()
    if root then root:SetVisible(false) end
end

return DecorScreen
