-- ============================================================================
-- TravelScreen：八荒历练地图（bg_travel.png + 8 节点 + 二选一事件弹窗）
-- ============================================================================

local UI = require("urhox-libs/UI")
local Theme = require("ui/Theme")
local Atlas = require("ui/Atlas")
local Icons = require("ui/Icons")
local NineSlice = require("ui/NineSlice")
local Components = require("ui/Components")
local TravelData = require("data/TravelData")
local Defs = require("data/Defs")
local Travel = require("game/Travel")
local Audio = require("game/Audio")
local G = require("game/GameState")

local TravelScreen = {}
local C = Theme.C
local col = Theme.nvg
local min, max = math.min, math.max

local root, mapWidget, locNameLbl, locDescLbl, startBtn
local evModal, evStage, evTitleLbl, evDescLbl, evHpLbl, evChoiceA, evChoiceB, evDoneBtn
local selectedLoc = 1

local MapCanvas = UI.Widget:Extend("TravelMapCanvas")
function MapCanvas:Init(props)
    props = props or {}
    local selfRef = self
    props.onClick = function(a, b)
        local ev = (type(a) == "table" and a.x ~= nil) and a or b
        if ev and ev.x ~= nil then selfRef:HandleTap(ev.x, ev.y) end
    end
    UI.Widget.Init(self, props)
    self.nodePos = {}
    for i = 1, #TravelData.LOCATIONS do self.nodePos[i] = { x = 0, y = 0 } end
end
function MapCanvas:HandleTap(x, y)
    for i = 1, #TravelData.LOCATIONS do
        local p = self.nodePos[i]
        local dx, dy = x - p.x, y - p.y
        if dx * dx + dy * dy <= 28 * 28 then
            selectedLoc = i
            if self.props.onSelect then self.props.onSelect(i) end
            return
        end
    end
end
function MapCanvas:Render(nvg)
    local l = self:GetAbsoluteLayout()
    local bgId = Atlas.Get(nvg, "image/bg/bg_travel.png")
    local dx, dy, dw, dh = l.x, l.y, l.w, l.h
    if bgId and type(_G.nvgImageSize) == "function" then
        local iw, ih = _G.nvgImageSize(nvg, bgId)
        local s = max(l.w / iw, l.h / ih)
        dw, dh = iw * s, ih * s
        dx, dy = l.x + (l.w - dw) * 0.5, l.y + (l.h - dh) * 0.5
        local paint = _G.nvgImagePattern(nvg, dx, dy, dw, dh, 0, bgId, 1.0)
        nvgBeginPath(nvg); nvgRect(nvg, l.x, l.y, l.w, l.h)
        nvgFillPaint(nvg, paint); nvgFill(nvg)
    else
        nvgBeginPath(nvg); nvgRect(nvg, l.x, l.y, l.w, l.h)
        nvgFillColor(nvg, col(C.paper)); nvgFill(nvg)
    end

    -- 节点连线
    nvgBeginPath(nvg)
    for i, loc in ipairs(TravelData.LOCATIONS) do
        local px, py = dx + dw * loc.pos[1], dy + dh * loc.pos[2]
        self.nodePos[i].x, self.nodePos[i].y = px, py
        if i == 1 then nvgMoveTo(nvg, px, py) else nvgLineTo(nvg, px, py) end
    end
    nvgStrokeColor(nvg, col(C.gold, 0.7)); nvgStrokeWidth(nvg, 2.5); nvgStroke(nvg)

    -- 绘制 8 处地点徽标
    for i, loc in ipairs(TravelData.LOCATIONS) do
        local p = self.nodePos[i]
        local unlocked = Travel.IsUnlocked(G.state, loc.id)
        local isSel = (i == selectedLoc)
        nvgBeginPath(nvg); nvgCircle(nvg, p.x, p.y, isSel and 18 or 14)
        nvgFillColor(nvg, col(unlocked and (isSel and C.cinnabar or C.wood) or C.inkFaint)); nvgFill(nvg)
        nvgStrokeColor(nvg, col(isSel and C.gold or C.paper)); nvgStrokeWidth(nvg, isSel and 3 or 1.8); nvgStroke(nvg)

        nvgFontFace(nvg, Theme.FONT_BOLD); nvgFontSize(nvg, 13)
        local lblW = #loc.name * 4.8 + 18
        local lblH = 20
        local ly = (loc.pos[2] > 0.80) and (p.y - 38) or (p.y + 18)
        nvgBeginPath(nvg); nvgRoundedRect(nvg, p.x - lblW * 0.5, ly, lblW, lblH, 6)
        nvgFillColor(nvg, col(isSel and C.paperCard or C.paper, 0.90)); nvgFill(nvg)
        nvgStrokeColor(nvg, col(isSel and C.gold or C.woodLight, 0.85)); nvgStrokeWidth(nvg, 1.2); nvgStroke(nvg)
        nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        nvgFillColor(nvg, col(C.ink))
        nvgText(nvg, p.x, ly + lblH * 0.5, loc.name)
    end
end

local function refreshEventModal()
    local ses = G.travelSession
    if not ses then return end
    local p = G.state.player
    evHpLbl:SetText(string.format("气血 %d/%d · 第%d/%d幕", p.attr.qixue, p.attr.qixueMax, ses.idx, #ses.cards))
    if ses.finished then
        evTitleLbl:SetText(ses.defeated and "重伤撤回" or "历练满载")
        local hCnt = 0
        for _, v in pairs(ses.loot.herbs) do hCnt = hCnt + v end
        local fCnt = 0
        for _, v in pairs(ses.loot.frags) do fCnt = fCnt + v end
        evDescLbl:SetText(string.format("得草药%d株 · 残页%d · 灵石+%d", hCnt, fCnt, ses.loot.stones or 0))
        evChoiceA:SetVisible(false)
        evChoiceB:SetVisible(false)
        evDoneBtn:SetVisible(true)
    else
        local card = ses.cards[ses.idx]
        evTitleLbl:SetText(card.title)
        evDescLbl:SetText(ses.lastLog ~= "" and (ses.lastLog .. "\n" .. card.desc) or card.desc)
        evChoiceA:SetText(card.aText)
        evChoiceB:SetText(card.bText)
        evChoiceA:SetVisible(true)
        evChoiceB:SetVisible(true)
        evDoneBtn:SetVisible(false)
    end
end

function TravelScreen.Build(onBack)
    -- 预留右上角 108×44 小游戏平台胶囊净空
    local topBar = UI.Row {
        width = "100%", height = 40, paddingRight = 108, alignItems = "center", justifyContent = "space-between",
        children = {
            Components.GameButton { text = "返回", width = 68, height = 34, fontSize = 14, onClick = onBack },
            UI.Label { text = "八荒历练", fontSize = 18, fontWeight = "bold", fontColor = C.ink },
            UI.Label { text = "消耗15天", fontSize = 13, fontWeight = "normal", fontColor = C.inkSoft },
        },
    }

    mapWidget = MapCanvas {
        width = "100%", flexGrow = 1,
        onSelect = function() TravelScreen.Refresh() end,
    }

    locNameLbl = UI.Label { text = "后山", fontSize = 17, fontWeight = "bold", fontColor = C.ink }
    locDescLbl = UI.Label { text = "", fontSize = 14, fontWeight = "normal", fontColor = C.inkSoft }
    startBtn = Components.GameButton {
        text = "出发历练", variant = "primary", width = 112, height = 44,
        onClick = function()
            local loc = TravelData.LOCATIONS[selectedLoc]
            if not loc then return end
            local ok, sesOrErr = Travel.Start(G.state, loc.id, nil, G.OnTermChanged)
            if not ok then
                G.Toast(sesOrErr, "bad")
                return
            end
            G.travelSession = sesOrErr
            evStage.imgPath = "image/portrait/npc_yaonong.png"
            refreshEventModal()
            evModal:SetVisible(true)
            G.Bump(); TravelScreen.Refresh()
        end,
    }

    local dock = UI.Row {
        width = "100%", padding = 12, alignItems = "center", justifyContent = "space-between", gap = 10,
        children = {
            NineSlice { position = "absolute", left = 0, top = 0, width = "100%", height = "100%", preset = "panel" },
            UI.Column { flexGrow = 1, flexBasis = 0, gap = 2, children = { locNameLbl, locDescLbl } },
            startBtn,
        },
    }

    -- 历练事件二选一弹窗
    evStage = Components.HeroStage { width = 136, height = 136, imgPath = "image/portrait/npc_yaonong.png", glowColor = C.gold }
    evHpLbl = UI.Label { text = "", fontSize = 14, fontWeight = "bold", fontColor = C.cinnabar }
    evTitleLbl = UI.Label { text = "", fontSize = 18, fontWeight = "bold", fontColor = C.ink, width = "100%", textAlign = "center" }
    evDescLbl = UI.Label { text = "", fontSize = 15, fontWeight = "normal", fontColor = C.inkSoft, whiteSpace = "normal", textAlign = "center", width = "100%" }

    evChoiceA = Components.GameButton {
        text = "选项一", variant = "secondary", grow = true,
        onClick = function()
            Travel.Choose(G.state, G.travelSession, "a")
            Audio.PlaySFX("click")
            refreshEventModal()
            G.Bump()
        end,
    }
    evChoiceB = Components.GameButton {
        text = "选项二", variant = "primary", grow = true,
        onClick = function()
            Travel.Choose(G.state, G.travelSession, "b")
            Audio.PlaySFX("click")
            refreshEventModal()
            G.Bump()
        end,
    }
    evDoneBtn = Components.GameButton {
        text = "满载而归", variant = "primary", grow = true,
        onClick = function()
            G.travelSession = nil
            evModal:SetVisible(false)
            G.Bump()
            TravelScreen.Refresh()
        end,
    }
    evDoneBtn:SetVisible(false)

    evModal = Components.ModalShell {
        title = "途中奇遇",
        blockOutside = true,
        zIndex = 70,
        children = {
            evHpLbl,
            UI.Row { width = "100%", justifyContent = "center", children = { evStage } },
            evTitleLbl,
            evDescLbl,
            UI.Row { width = "100%", gap = 10, children = { evChoiceA, evChoiceB } },
            UI.Row { width = "100%", children = { evDoneBtn } },
        },
    }
    evModal:SetVisible(false)

    root = UI.Column {
        position = "absolute", left = 0, top = 0, width = "100%", height = "100%",
        backgroundColor = C.paper, paddingHorizontal = 12, paddingVertical = 8, gap = 8,
        children = { topBar, mapWidget, dock },
    }
    root:AddChild(evModal)
    root:SetVisible(false)
    return root
end

function TravelScreen.Refresh()
    if not root or not G.state then return end
    local loc = TravelData.LOCATIONS[selectedLoc]
    if not loc then return end
    local unlocked = Travel.IsUnlocked(G.state, loc.id)
    locNameLbl:SetText(loc.name .. (unlocked and "" or "（未解锁）"))
    local reqR = Defs.REALMS[loc.reqRealm].name
    locDescLbl:SetText(unlocked and loc.desc or string.format("需达%s·%d层", reqR, loc.reqStage))
    startBtn:SetDisabled(not unlocked)
end

function TravelScreen.Show(locIdx)
    if locIdx then selectedLoc = locIdx end
    TravelScreen.Refresh()
    if G.travelSession then
        refreshEventModal()
        if evModal then evModal:SetVisible(true) end
    elseif evModal then
        evModal:SetVisible(false)
    end
    if root then root:SetVisible(true) end
end

function TravelScreen.Hide()
    if root then root:SetVisible(false) end
end

return TravelScreen
