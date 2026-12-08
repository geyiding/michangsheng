-- ============================================================================
-- TravelScreen：八荒历练（8 节点舆图 + 4×3 迷雾盲盒秘境 + 奇遇秘匣 + 结算）
--   · 复用 Hud 常驻底栏 navBar，历练内部绝不另起第二套导航栏
--   · 功能按键布局于顶栏角落（服丹）与底边栏（神识/满载撤离/深入下层）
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
local AdService = require("game/AdService")
local Audio = require("game/Audio")
local G = require("game/GameState")

local TravelScreen = {}
local C = Theme.C
local col = Theme.nvg
local min, max, floor, sin, pi = math.min, math.max, math.floor, math.sin, math.pi

local COL_DARK_TRACK = { 56, 36, 26, 225 }
local COL_GROUT_BED  = { 34, 30, 24, 240 }
local COL_SLAB_BG    = { 86, 98, 82, 235 }
local COL_BEAST_BG   = { 110, 42, 34, 235 }
local COL_GOLD_BG    = { 150, 114, 48, 235 }
local COL_PORTAL_BG  = { 54, 112, 118, 235 }
local COL_TILE_LINE  = { 110, 96, 72, 200 }
local COL_AURA_GOLD  = { 255, 208, 76, 255 }
local COL_AURA_JADE  = { 72, 212, 138, 255 }
local COL_AURA_RED   = { 244, 72, 54, 255 }

-- altar_platform.png (780×815) 内庭矩形精确外扩比例（左/右 70/640，上 48/444，下含崖壁石阶 323/444）
local ALTAR_PAD_L = 0.1094
local ALTAR_PAD_R = 0.1094
local ALTAR_PAD_T = 0.1081
local ALTAR_PAD_B = 0.7275

local function drawImageRect(nvg, relPath, x, y, w, h, alpha)
    local id = Atlas.Get(nvg, relPath)
    if not id or type(_G.nvgImagePattern) ~= "function" then return false end
    local paint = _G.nvgImagePattern(nvg, x, y, w, h, 0, id, alpha or 1.0)
    nvgBeginPath(nvg); nvgRect(nvg, x, y, w, h)
    nvgFillPaint(nvg, paint); nvgFill(nvg)
    return true
end

local root, mapView, realmView
local mapWidget, mapCostLbl, locNameLbl, locDescLbl, startBtn
local realmLayerLbl, hpBarWidget, tickerLbl
local bagHerbLbl, bagFragLbl, bagMatLbl, bagStoneLbl, healBtn
local boardWidget, senseBtn, evacBtn, descendBtn
local chestModal, chestStage, chestTitleLbl, chestDescLbl, chestHintLbl, chestBtnA, chestBtnB
local defeatModal, defeatSummaryLbl, defeatReviveBtn
local settleModal, settleScroll, settleTitleLbl, settleSubLbl, settleSummaryLbl, settleExtraLbl, settleOkBtn
---@type Widget[]
local settleRows = {}
---@type Widget[]
local settleIcons = {}
---@type Label[]
local settleNames = {}
---@type Label[]
local settleQties = {}

local selectedLoc = 1
local animClock = 0
local floatNotes = {} -- { x, y, text, color, life, maxLife }

local function pushFloat(x, y, text, color)
    floatNotes[#floatNotes + 1] = {
        x = x, y = y, text = text, color = color or C.ink,
        life = 0.95, maxLife = 0.95,
    }
end

-- ---------------------------------------------------------------------------
-- 八荒舆图画布（保持 TravelMapCanvas 类名兼容渲染回归测试）
-- ---------------------------------------------------------------------------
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

    nvgBeginPath(nvg)
    for i, loc in ipairs(TravelData.LOCATIONS) do
        local px, py = dx + dw * loc.pos[1], dy + dh * loc.pos[2]
        self.nodePos[i].x, self.nodePos[i].y = px, py
        if i == 1 then nvgMoveTo(nvg, px, py) else nvgLineTo(nvg, px, py) end
    end
    nvgStrokeColor(nvg, col(C.gold, 0.7)); nvgStrokeWidth(nvg, 2.5); nvgStroke(nvg)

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

-- ---------------------------------------------------------------------------
-- 秘境全屏迷雾背景 & 紧凑气血条
-- ---------------------------------------------------------------------------
local RealmBgWidget = UI.Widget:Extend("RealmBgWidget")
function RealmBgWidget:Init(props) UI.Widget.Init(self, props or {}) end
function RealmBgWidget:Render(nvg)
    local l = self:GetAbsoluteLayout()
    if not Atlas.DrawCover(nvg, "image/bg/bg_secret_realm.png", l.x, l.y, l.w, l.h, 1.0) then
        nvgBeginPath(nvg); nvgRect(nvg, l.x, l.y, l.w, l.h)
        nvgFillColor(nvg, col(C.paperDeep)); nvgFill(nvg)
    end
end

local HpMiniBar = UI.Widget:Extend("RealmHpBar")
function HpMiniBar:Init(props)
    props = props or {}
    UI.Widget.Init(self, props)
    self.cur = 100
    self.maxV = 100
end
function HpMiniBar:SetValues(cur, maxV)
    self.cur = max(0, floor(cur or 0))
    self.maxV = max(1, floor(maxV or 1))
end
function HpMiniBar:Render(nvg)
    local l = self:GetAbsoluteLayout()
    local r = l.h * 0.5
    nvgBeginPath(nvg); nvgRoundedRect(nvg, l.x, l.y, l.w, l.h, r)
    nvgFillColor(nvg, col(COL_DARK_TRACK)); nvgFill(nvg)

    local ratio = min(1, max(0, self.cur / self.maxV))
    if ratio > 0 then
        local fw = max(l.h * 0.9, l.w * ratio)
        nvgBeginPath(nvg); nvgRoundedRect(nvg, l.x, l.y, fw, l.h, r)
        nvgFillColor(nvg, col(ratio <= 0.30 and C.bad or C.cinnabarHi)); nvgFill(nvg)
    end
    nvgBeginPath(nvg); nvgRoundedRect(nvg, l.x, l.y, l.w, l.h, r)
    nvgStrokeColor(nvg, col(C.gold, 0.85)); nvgStrokeWidth(nvg, 1.2); nvgStroke(nvg)

    nvgFontFace(nvg, Theme.FONT_BOLD); nvgFontSize(nvg, 11)
    nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    nvgFillColor(nvg, col(C.white))
    nvgText(nvg, l.x + l.w * 0.5, l.y + l.h * 0.5, string.format("气血 %d/%d", self.cur, self.maxV))
end

-- ---------------------------------------------------------------------------
-- 4×3 秘境盲盒棋盘画布（NanoVG + 透明精灵图 + 神识光晕 + 翻牌动画）
-- ---------------------------------------------------------------------------
local RealmBoardCanvas = UI.Widget:Extend("RealmBoardCanvas")
function RealmBoardCanvas:Init(props)
    props = props or {}
    local selfRef = self
    props.onClick = function(a, b)
        local ev = (type(a) == "table" and a.x ~= nil) and a or b
        if ev and ev.x ~= nil then selfRef:HandleTap(ev.x, ev.y) end
    end
    UI.Widget.Init(self, props)
    self.tileRects = {}
    for i = 1, 12 do self.tileRects[i] = { x = 0, y = 0, s = 0 } end
end

function RealmBoardCanvas:HandleTap(x, y)
    for i = 1, 12 do
        local r = self.tileRects[i]
        if r.s > 0 and x >= r.x and x <= r.x + r.s and y >= r.y and y <= r.y + r.s then
            if self.props.onTapTile then self.props.onTapTile(i, r.x + r.s * 0.5, r.y + r.s * 0.35) end
            return
        end
    end
end

local function tileTexture(tile)
    local k = tile.kind
    if k == "herb" then return "image/travel/tile_herb.png"
    elseif k == "mat" then return "image/travel/tile_mat.png"
    elseif k == "frag" then return "image/travel/tile_scroll.png"
    elseif k == "stone" then return "image/travel/tile_stone.png"
    elseif k == "spring" then return "image/travel/tile_spring.png"
    elseif k == "chest" then return "image/travel/tile_chest.png"
    elseif k == "portal" then return "image/travel/tile_portal.png"
    elseif k == "beast" then return "image/travel/tile_beast.png"
    end
    return "image/travel/tile_herb.png"
end

local function slabTexture(kind)
    if kind == "frag" or kind == "chest" or kind == "mat" then
        return "image/travel/slab_open_gold.png", COL_GOLD_BG, COL_AURA_GOLD
    elseif kind == "beast" then
        return "image/travel/slab_open_crimson.png", COL_BEAST_BG, COL_AURA_RED
    elseif kind == "portal" then
        return "image/travel/slab_open_jade.png", COL_PORTAL_BG, COL_AURA_JADE
    end
    return "image/travel/slab_open_jade.png", COL_SLAB_BG, COL_AURA_JADE
end

function RealmBoardCanvas:Render(nvg)
    local ses = G.travelSession
    if not ses or not ses.tiles then return end
    local l = self:GetAbsoluteLayout()
    local gap = 3
    local maxS_w = floor((l.w / (1 + ALTAR_PAD_L + ALTAR_PAD_R) - gap * 3 - 4) / 4)
    local maxS_h = floor(((l.h - 14) / (1 + ALTAR_PAD_T + ALTAR_PAD_B) - gap * 2) / 3)
    local s = max(46, min(maxS_w, maxS_h, 78))
    local gridW = s * 4 + gap * 3
    local gridH = s * 3 + gap * 2

    local padL = gridW * ALTAR_PAD_L
    local padR = gridW * ALTAR_PAD_R
    local padT = gridH * ALTAR_PAD_T
    local padB = gridH * ALTAR_PAD_B
    local altarW = gridW + padL + padR
    local altarH = gridH + padT + padB

    local ox = l.x + (l.w - gridW) * 0.5
    -- 下偏少许留出上方山门云海构图，下方悬崖石阶自然衔接到操控按钮
    local topSlack = max(0, l.h - altarH)
    local oy = l.y + floor(topSlack * 0.68) + padT

    -- 1. 崖顶古石坛与下垂石阶底座
    if not drawImageRect(nvg, "image/travel/altar_platform.png", ox - padL, oy - padT, altarW, altarH, 1.0) then
        nvgBeginPath(nvg); nvgRoundedRect(nvg, ox - 10, oy - 10, gridW + 20, gridH + 20, 12)
        nvgFillColor(nvg, col(C.woodDark, 0.72)); nvgFill(nvg)
    end

    -- 2. 深色嵌缝底床（杜绝 3px 石缝漏透底色）
    nvgBeginPath(nvg); nvgRoundedRect(nvg, ox - 3, oy - 3, gridW + 6, gridH + 6, 6)
    nvgFillColor(nvg, col(COL_GROUT_BED)); nvgFill(nvg)

    -- 3. 4×3 紧致镶嵌石板
    for idx = 1, 12 do
        local tile = ses.tiles[idx]
        local c = (idx - 1) % 4
        local r = floor((idx - 1) / 4)
        local tx = ox + c * (s + gap)
        local ty = oy + r * (s + gap)
        self.tileRects[idx].x, self.tileRects[idx].y, self.tileRects[idx].s = tx, ty, s

        local popScale = 1.0
        if tile.revealed and tile.popAt and tile.popAt > 0 then
            local age = max(0, animClock - tile.popAt)
            if age < 0.22 then
                popScale = 0.88 + 0.12 * sin((age / 0.22) * pi * 0.5)
            end
        end
        local ds = s * popScale
        local dx = tx + (s - ds) * 0.5
        local dy = ty + (s - ds) * 0.5

        if not tile.revealed then
            -- 未翻开：正交青灰云纹古石板全铺
            if not drawImageRect(nvg, "image/travel/slab_fog.png", dx, dy, ds, ds, 1.0) then
                nvgBeginPath(nvg); nvgRoundedRect(nvg, dx, dy, ds, ds, 6)
                nvgFillColor(nvg, col(COL_SLAB_BG)); nvgFill(nvg)
            end
            if tile.peeked then
                local ac = (tile.aura == "gold" and COL_AURA_GOLD) or (tile.aura == "crimson" and COL_AURA_RED) or COL_AURA_JADE
                local pulse = 0.68 + 0.30 * sin(animClock * 4.5 + idx)
                nvgBeginPath(nvg); nvgRoundedRect(nvg, dx + 1, dy + 1, ds - 2, ds - 2, 5)
                nvgFillColor(nvg, col(ac, 0.18 * pulse)); nvgFill(nvg)
                nvgBeginPath(nvg); nvgRoundedRect(nvg, dx + 0.5, dy + 0.5, ds - 1, ds - 1, 5)
                nvgStrokeColor(nvg, col(ac, 0.42 * pulse)); nvgStrokeWidth(nvg, 5.0); nvgStroke(nvg)
                nvgBeginPath(nvg); nvgRoundedRect(nvg, dx + 1, dy + 1, ds - 2, ds - 2, 4)
                nvgStrokeColor(nvg, col(ac, pulse)); nvgStrokeWidth(nvg, 2.2); nvgStroke(nvg)

                nvgFontFace(nvg, Theme.FONT_BOLD); nvgFontSize(nvg, 10)
                nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
                local tag = (tile.aura == "gold" and "宝兆") or (tile.aura == "crimson" and "凶煞") or "灵草"
                nvgBeginPath(nvg); nvgRoundedRect(nvg, dx + ds * 0.5 - 16, dy + ds - 16, 32, 13, 4)
                nvgFillColor(nvg, col(ac, 0.94)); nvgFill(nvg)
                nvgFillColor(nvg, col(C.white))
                nvgText(nvg, dx + ds * 0.5, dy + ds - 9.5, tag)
            end
        else
            -- 已翻出：发光灵石底板 + 居中大型主物件精灵
            local k = tile.kind
            local slabImg, fallbackBg, rim = slabTexture(k)
            if not drawImageRect(nvg, slabImg, dx, dy, ds, ds, 1.0) then
                nvgBeginPath(nvg); nvgRoundedRect(nvg, dx, dy, ds, ds, 6)
                nvgFillColor(nvg, col(fallbackBg)); nvgFill(nvg)
                nvgStrokeColor(nvg, col(rim, 0.92)); nvgStrokeWidth(nvg, 2.0); nvgStroke(nvg)
            end

            -- 中央圣物柔光
            nvgBeginPath(nvg); nvgCircle(nvg, dx + ds * 0.5, dy + ds * 0.48, ds * 0.36)
            nvgFillColor(nvg, col(rim, 0.16)); nvgFill(nvg)

            local p1 = tileTexture(tile)
            local pad = floor(ds * 0.06)
            if not Atlas.DrawContain(nvg, p1, dx + pad, dy + pad * 0.5, ds - pad * 2, ds - pad * 1.8, 1.0) then
                nvgBeginPath(nvg); nvgCircle(nvg, dx + ds * 0.5, dy + ds * 0.45, ds * 0.24)
                nvgFillColor(nvg, col(rim, 0.85)); nvgFill(nvg)
            end

            if tile.badge and tile.badge ~= "" then
                nvgFontFace(nvg, Theme.FONT_BOLD); nvgFontSize(nvg, 10)
                local bw = min(ds - 6, #tile.badge * 4.2 + 12)
                nvgBeginPath(nvg); nvgRoundedRect(nvg, dx + ds - bw - 3, dy + ds - 16, bw, 14, 4)
                nvgFillColor(nvg, col(k == "beast" and C.bad or C.woodDark, 0.88)); nvgFill(nvg)
                nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
                nvgFillColor(nvg, col(C.white))
                nvgText(nvg, dx + ds - bw * 0.5 - 3, dy + ds - 9.0, tile.badge)
            end
        end
    end

    -- 飘字提示
    for _, f in ipairs(floatNotes) do
        local p = 1 - (f.life / f.maxLife)
        local alpha = min(1, f.life * 2.2)
        nvgFontFace(nvg, Theme.FONT_BOLD); nvgFontSize(nvg, 14)
        nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        nvgFillColor(nvg, col(C.woodDark, alpha * 0.75))
        nvgText(nvg, f.x + 1, f.y - p * 26 + 1, f.text)
        nvgFillColor(nvg, col(f.color, alpha))
        nvgText(nvg, f.x, f.y - p * 26, f.text)
    end
end

-- ---------------------------------------------------------------------------
-- 刷新逻辑
-- ---------------------------------------------------------------------------
local function refreshChestModal()
    local ses = G.travelSession
    if not ses or not ses.pendingEvent then
        chestModal:SetVisible(false)
        return
    end
    local ev = ses.pendingEvent.event
    chestStage.imgPath = "image/travel/tile_chest.png"
    chestTitleLbl:SetText(ev.title)
    chestDescLbl:SetText(ev.desc)
    chestHintLbl:SetText(Travel.EventRewardHint(ses))
    chestBtnA:SetText(ev.aText)
    chestBtnB:SetText(ev.bText)
    chestModal:SetVisible(true)
end

local function refreshSettleModal()
    local ses = G.travelSession
    if not ses or not ses.finished then
        settleModal:SetVisible(false)
        return
    end
    local sum = Travel.LootSummary(ses.loot)
    settleTitleLbl:SetText(ses.defeated and "重伤撤回" or "满载而归")
    settleTitleLbl:SetFontColor(ses.defeated and C.bad or C.good)
    settleSubLbl:SetText(string.format("探至第%d层 · 收益×%.1f", ses.layer or 1, ses.mult or 1.0))
    settleSummaryLbl:SetText(string.format("灵草%d · 残页%d · 炉材%d · 灵石+%d", sum.herbs, sum.frags, sum.mats, sum.stones))
    local extra = (ses.loot.extraQ or 0) > 0 and "额外：获老君炉灰（品质+1）" or (ses.defeated and "重伤损耗半数临时收获" or "临时行囊已全额收入丹房")
    settleExtraLbl:SetText(extra)

    local detail = Travel.LootDetail(ses.loot)
    for i = 1, #settleRows do
        local item = detail[i]
        if item then
            settleRows[i]:SetVisible(true)
            settleIcons[i].props.kind = item.kind
            settleNames[i]:SetText(item.name)
            settleQties[i]:SetText(item.kind == "stone" and ("+" .. Theme.FormatNum(item.qty)) or ("×" .. tostring(item.qty)))
        else
            settleRows[i]:SetVisible(false)
        end
    end
    settleModal:SetVisible(true)
end

local function canAdRevive(ses)
    return ses and not ses.adRevived and AdService.Remaining(G.state, "travel_revive") > 0
end

local function refreshDefeatModal()
    local ses = G.travelSession
    if not ses or not ses.pendingDefeat or ses.finished then
        defeatModal:SetVisible(false)
        return
    end
    local sum = Travel.LootSummary(ses.loot)
    defeatSummaryLbl:SetText(string.format("暂存：灵草%d 残页%d 石%d", sum.herbs, sum.frags, sum.stones))
    defeatReviveBtn:SetText("金蝉脱壳")
    defeatReviveBtn:SetDisabled(AdService.Remaining(G.state, "travel_revive") <= 0)
    defeatModal:SetVisible(true)
end

local function refreshRealmView()
    local ses = G.travelSession
    if not ses then
        realmView:SetVisible(false)
        mapView:SetVisible(true)
        chestModal:SetVisible(false)
        defeatModal:SetVisible(false)
        settleModal:SetVisible(false)
        return
    end
    mapView:SetVisible(false)
    realmView:SetVisible(true)

    local p = G.state.player
    realmLayerLbl:SetText(string.format("%s·%d层 ×%.1f", ses.loc.name, ses.layer or 1, ses.mult or 1.0))
    hpBarWidget:SetValues(p.attr.qixue, p.attr.qixueMax)

    local sum = Travel.LootSummary(ses.loot)
    bagHerbLbl:SetText(tostring(sum.herbs))
    bagFragLbl:SetText(tostring(sum.frags))
    bagMatLbl:SetText(tostring(sum.mats))
    bagStoneLbl:SetText(Theme.FormatNum(sum.stones))

    local healCnt = Travel.CountHealPills(G.state)
    healBtn:SetText("服丹(" .. healCnt .. ")")
    healBtn:SetDisabled(healCnt <= 0 or ses.finished or ses.pendingDefeat or p.attr.qixue >= p.attr.qixueMax)

    tickerLbl:SetText(ses.lastLog or "点迷雾石板寻宝")
    local senseLeft = ses.senseLeft or 0
    local blocked = ses.finished or ses.pendingEvent ~= nil or ses.pendingDefeat
    if senseLeft > 0 then
        senseBtn:SetText("神识(" .. senseLeft .. ")")
        senseBtn:SetVariant("secondary")
        senseBtn:SetDisabled(blocked)
    elseif AdService.Remaining(G.state, "travel_sense") > 0 then
        senseBtn:SetText("补神识")
        senseBtn:SetVariant("primary")
        senseBtn:SetDisabled(blocked)
    else
        senseBtn:SetText("神识(0)")
        senseBtn:SetVariant("secondary")
        senseBtn:SetDisabled(true)
    end

    evacBtn:SetDisabled(blocked)
    if p.attr.qixue <= p.attr.qixueMax * 0.38 then
        evacBtn:SetVariant("primary")
    else
        evacBtn:SetVariant("secondary")
    end

    if ses.portalFound then
        descendBtn:SetText("深入下层")
        descendBtn:SetDisabled(blocked)
    else
        descendBtn:SetText("寻古门")
        descendBtn:SetDisabled(true)
    end

    refreshChestModal()
    refreshDefeatModal()
    refreshSettleModal()
end

-- ---------------------------------------------------------------------------
-- 构建界面
-- ---------------------------------------------------------------------------
function TravelScreen.Build(onBack)
    -- 1. 世界八荒舆图视图（未入秘境时显示）
    mapCostLbl = UI.Label { text = "耗时30天", fontSize = 13, fontWeight = "normal", fontColor = C.inkSoft }
    local topBar = UI.Row {
        width = "100%", height = 40, paddingRight = 108, alignItems = "center", justifyContent = "space-between",
        children = {
            Components.GameButton { text = "返回", width = 68, height = 34, fontSize = 14, onClick = onBack },
            UI.Label { text = "八荒历练", fontSize = 18, fontWeight = "bold", fontColor = C.ink },
            mapCostLbl,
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
            floatNotes = {}
            G.travelSession = sesOrErr
            Audio.PlaySFX("click")
            G.Bump(); TravelScreen.Refresh()
        end,
    }

    local dock = UI.Row {
        width = "100%", paddingHorizontal = 16, paddingVertical = 12, alignItems = "center", justifyContent = "space-between", gap = 10,
        children = {
            NineSlice { position = "absolute", left = 0, top = 0, width = "100%", height = "100%", preset = "panel" },
            UI.Column { flexGrow = 1, flexBasis = 0, gap = 2, children = { locNameLbl, locDescLbl } },
            startBtn,
        },
    }

    mapView = UI.Column {
        width = "100%", height = "100%", paddingHorizontal = 12, paddingTop = 8, paddingBottom = 10, gap = 8,
        children = { topBar, mapWidget, dock },
    }

    -- 2. 秘境 4×3 盲盒探宝视图（与底栏 navBar 无冲突，按角边放置操控按键）
    realmLayerLbl = UI.Label { text = "后山·1层 ×1.0", fontSize = 13, fontWeight = "bold", fontColor = C.ink }
    hpBarWidget = HpMiniBar { width = 108, height = 20, flexShrink = 0 }
    local realmTopBar = UI.Row {
        width = "100%", height = 38, paddingRight = 108, alignItems = "center", justifyContent = "space-between", gap = 6,
        children = {
            UI.Row {
                height = 30, paddingHorizontal = 24, alignItems = "center",
                children = {
                    NineSlice { position = "absolute", left = 0, top = 0, width = "100%", height = "100%", preset = "pill_bar" },
                    realmLayerLbl,
                },
            },
            hpBarWidget,
        },
    }

    bagHerbLbl  = UI.Label { text = "0", fontSize = 13, fontWeight = "bold", fontColor = C.ink }
    bagFragLbl  = UI.Label { text = "0", fontSize = 13, fontWeight = "bold", fontColor = C.wood }
    bagMatLbl   = UI.Label { text = "0", fontSize = 13, fontWeight = "bold", fontColor = C.bronze }
    bagStoneLbl = UI.Label { text = "0", fontSize = 13, fontWeight = "bold", fontColor = C.ink }
    healBtn = Components.GameButton {
        text = "服丹(0)", variant = "secondary", width = 78, height = 30, fontSize = 12,
        onClick = function()
            local best = Travel.FindBestHealPill(G.state)
            if not best then G.Toast("丹柜暂无回血丹", "info"); return end
            if G.state.player.attr.qixue >= G.state.player.attr.qixueMax then
                G.Toast("气血已满", "info"); return
            end
            G.ConsumeStoredPill(best.pillId, best.slotIdx)
            refreshRealmView()
        end,
    }

    local function bagPair(kind, lbl)
        return UI.Row {
            alignItems = "center", gap = 3,
            children = { Icons.Widget { kind = kind, size = 18 }, lbl },
        }
    end
    local lootStrip = UI.Row {
        width = "100%", height = 42, paddingHorizontal = 12, alignItems = "center", gap = 10, flexShrink = 0,
        children = {
            NineSlice { position = "absolute", left = 0, top = 0, width = "100%", height = "100%", preset = "panel" },
            bagPair("herb", bagHerbLbl),
            bagPair("fragment", bagFragLbl),
            bagPair("ding", bagMatLbl),
            bagPair("stone", bagStoneLbl),
            UI.Spacer(),
            healBtn,
        },
    }

    tickerLbl = UI.Label { text = "点迷雾石板寻宝", fontSize = 13, fontWeight = "bold", fontColor = C.ink }
    local tickerPill = UI.Row {
        height = 28, paddingHorizontal = 26, alignSelf = "center", alignItems = "center", justifyContent = "center", flexShrink = 0,
        children = {
            NineSlice { position = "absolute", left = 0, top = 0, width = "100%", height = "100%", preset = "pill_bar" },
            tickerLbl,
        },
    }

    boardWidget = RealmBoardCanvas {
        width = "100%", flexGrow = 1, flexShrink = 1,
        onTapTile = function(idx, cx, cy)
            local ses = G.travelSession
            if not ses or ses.finished then return end
            local ok, res = Travel.RevealTile(G.state, ses, idx, nil, canAdRevive(ses))
            if not ok then
                if res then G.Toast(res, "info") end
                return
            end
            res.tile.popAt = animClock
            if res.tile.kind == "beast" then
                Audio.PlaySFX("fail")
                pushFloat(cx, cy, "-" .. (res.tile.qty or 0), C.bad)
            elseif res.tile.kind == "spring" then
                Audio.PlaySFX("success")
                pushFloat(cx, cy, "+" .. (res.tile.qty or 0) .. "气血", C.good)
            elseif res.tile.kind == "frag" or res.tile.kind == "portal" or res.tile.kind == "chest" then
                Audio.PlaySFX("success")
                pushFloat(cx, cy, res.tile.badge or "奇遇", C.cinnabar)
            else
                Audio.PlaySFX("click")
                pushFloat(cx, cy, res.tile.badge or "收获", C.ink)
            end
            G.Bump(); refreshRealmView()
        end,
    }

    senseBtn = Components.GameButton {
        text = "神识(2)", variant = "secondary", width = 96, height = 46, fontSize = 13,
        onClick = function()
            local ses = G.travelSession
            if not ses or ses.finished or ses.pendingDefeat or ses.pendingEvent then return end
            if (ses.senseLeft or 0) > 0 then
                local ok, _, msg = Travel.UseSense(G.state, ses)
                if not ok then G.Toast(msg, "info"); return end
                Audio.PlaySFX("click")
                G.Toast(msg, "gold")
                refreshRealmView()
            elseif AdService.Remaining(G.state, "travel_sense") > 0 then
                senseBtn:SetDisabled(true)
                senseBtn:SetText("加载中")
                AdService.ShowRewarded(G.state, "travel_sense", {
                    onRestore = function() refreshRealmView() end,
                    onReward = function()
                        Travel.RefillSense(ses, 2)
                        Audio.PlaySFX("success")
                        G.Toast("神识探查+2次", "gold")
                        refreshRealmView()
                    end,
                    onFail = function() G.Toast("广告暂未就绪", "info") end,
                })
            end
        end,
    }
    evacBtn = Components.GameButton {
        text = "满载撤离", variant = "secondary", grow = true, height = 46, fontSize = 14,
        onClick = function()
            local ses = G.travelSession
            if not ses or ses.finished then return end
            Travel.Evacuate(G.state, ses)
            Audio.PlaySFX("success")
            G.Bump(); refreshRealmView()
        end,
    }
    descendBtn = Components.GameButton {
        text = "寻古门", variant = "primary", width = 110, height = 46, fontSize = 13,
        onClick = function()
            local ses = G.travelSession
            local ok, msg = Travel.Descend(G.state, ses)
            if not ok then G.Toast(msg, "info"); return end
            floatNotes = {}
            Audio.PlaySFX("success")
            G.Toast(msg, "gold")
            refreshRealmView()
        end,
    }

    local realmActRow = UI.Row {
        width = "100%", height = 46, gap = 8, flexShrink = 0,
        children = { senseBtn, evacBtn, descendBtn },
    }

    local realmTopCol = UI.Column {
        width = "100%", paddingHorizontal = 10, gap = 6, flexShrink = 0,
        children = { realmTopBar, lootStrip, tickerPill },
    }
    local realmBotCol = UI.Column {
        width = "100%", paddingHorizontal = 10, flexShrink = 0,
        children = { realmActRow },
    }
    local realmFG = UI.Column {
        width = "100%", height = "100%", paddingTop = 8, paddingBottom = 8, gap = 4,
        children = { realmTopCol, boardWidget, realmBotCol },
    }
    realmView = UI.Panel {
        position = "absolute", left = 0, top = 0, width = "100%", height = "100%",
        children = {
            RealmBgWidget { position = "absolute", left = 0, top = 0, width = "100%", height = "100%" },
            realmFG,
        },
    }
    realmView:SetVisible(false)

    -- 3. 奇遇秘匣二选一弹窗（定高 0px 跳变）
    chestStage = Components.HeroStage { width = 112, height = 112, imgPath = "image/travel/tile_chest.png", glowColor = C.gold }
    chestTitleLbl = UI.Label { text = "封印金匣", fontSize = 18, fontWeight = "bold", fontColor = C.ink, width = "100%", textAlign = "center" }
    chestDescLbl = UI.Label { text = "", fontSize = 15, fontWeight = "normal", fontColor = C.inkSoft, whiteSpace = "normal", textAlign = "center", width = "100%" }
    chestHintLbl = UI.Label {
        text = "", fontSize = 12, fontWeight = "normal", fontColor = C.wood,
        width = "100%", textAlign = "center", whiteSpace = "normal",
    }
    chestBtnA = Components.GameButton {
        text = "稳妥取宝", variant = "secondary", grow = true, height = 44,
        onClick = function()
            Travel.ResolveEvent(G.state, G.travelSession, "a", nil, canAdRevive(G.travelSession))
            Audio.PlaySFX("click")
            G.Bump(); refreshRealmView()
        end,
    }
    chestBtnB = Components.GameButton {
        text = "强启秘宝", variant = "primary", grow = true, height = 44,
        onClick = function()
            Travel.ResolveEvent(G.state, G.travelSession, "b", nil, canAdRevive(G.travelSession))
            Audio.PlaySFX("click")
            G.Bump(); refreshRealmView()
        end,
    }
    chestModal = Components.ModalShell {
        title = "秘境奇遇",
        blockOutside = true,
        zIndex = 72,
        onClose = function()
            Travel.ResolveEvent(G.state, G.travelSession, "a", nil, canAdRevive(G.travelSession))
            Audio.PlaySFX("click")
            G.Bump(); refreshRealmView()
        end,
        children = {
            UI.Row { width = "100%", justifyContent = "center", children = { chestStage } },
            chestTitleLbl,
            UI.Column { width = "100%", height = 42, justifyContent = "center", children = { chestDescLbl } },
            UI.Column { width = "100%", height = 22, justifyContent = "center", children = { chestHintLbl } },
            UI.Row { width = "100%", gap = 10, children = { chestBtnA, chestBtnB } },
        },
    }
    chestModal:SetVisible(false)

    -- 3.5 气血耗尽危在旦夕（看广告金蝉脱壳保包 / 重伤撤回）
    defeatSummaryLbl = UI.Label { text = "", fontSize = 14, fontWeight = "bold", fontColor = C.ink, width = "100%", textAlign = "center" }
    defeatReviveBtn = Components.GameButton {
        text = "金蝉脱壳", variant = "primary", grow = true, height = 44, fontSize = 14,
        onClick = function()
            local ses = G.travelSession
            if not ses or not ses.pendingDefeat then return end
            defeatReviveBtn:SetDisabled(true)
            defeatReviveBtn:SetText("加载中")
            AdService.ShowRewarded(G.state, "travel_revive", {
                onRestore = function() refreshDefeatModal() end,
                onReward = function()
                    Travel.ReviveByAd(G.state, ses)
                    defeatModal:SetVisible(false)
                    Audio.PlaySFX("success")
                    G.Toast("金蝉脱壳，满囊再探", "gold")
                    G.Bump(); refreshRealmView()
                end,
                onFail = function() G.Toast("广告暂未就绪", "info") end,
            })
        end,
    }
    defeatModal = Components.ModalShell {
        title = "危在旦夕",
        height = 316,
        maxWidth = 340,
        zIndex = 76,
        blockOutside = true,
        hideClose = true,
        children = {
            UI.Row {
                width = "100%", justifyContent = "center",
                children = { Components.HeroStage { width = 96, height = 96, imgPath = "image/travel/tile_beast.png", glowColor = C.bad } },
            },
            UI.Column {
                width = "100%", height = 46, justifyContent = "center", gap = 4,
                children = {
                    UI.Label { text = "气血已尽，撤回将失半数战利品", fontSize = 14, fontWeight = "normal", fontColor = C.bad, width = "100%", textAlign = "center" },
                    defeatSummaryLbl,
                },
            },
            UI.Row {
                width = "100%", gap = 10,
                children = {
                    Components.GameButton {
                        text = "重伤撤回", variant = "secondary", grow = true, height = 44, fontSize = 14,
                        onClick = function()
                            Travel.ConfirmDefeat(G.state, G.travelSession)
                            defeatModal:SetVisible(false)
                            G.Bump(); refreshRealmView()
                        end,
                    },
                    defeatReviveBtn,
                },
            },
        },
    }
    defeatModal:SetVisible(false)

    -- 4. 撤离 / 战败结算弹窗（定高 0px 跳变）
    settleTitleLbl   = UI.Label { text = "满载而归", fontSize = 20, fontWeight = "bold", fontColor = C.good, width = "100%", textAlign = "center" }
    settleSubLbl     = UI.Label { text = "", fontSize = 14, fontWeight = "bold", fontColor = C.wood, width = "100%", textAlign = "center" }
    settleSummaryLbl = UI.Label { text = "", fontSize = 15, fontWeight = "bold", fontColor = C.ink, width = "100%", textAlign = "center" }
    settleExtraLbl   = UI.Label { text = "", fontSize = 13, fontWeight = "normal", fontColor = C.inkSoft, width = "100%", textAlign = "center" }

    -- 明细行固定池（不动态增删控件）：结算时按实际所得逐行显示具体灵草
    settleRows, settleIcons, settleNames, settleQties = {}, {}, {}, {}
    local detailChildren = {}
    for i = 1, 20 do
        local icon = Icons.Widget { kind = "herb", size = 18 }
        local nameLbl = UI.Label { text = "", fontSize = 13, fontWeight = "normal", fontColor = C.ink, flexShrink = 1 }
        local qtyLbl = UI.Label { text = "", fontSize = 13, fontWeight = "bold", fontColor = C.wood }
        local row = UI.Row {
            width = "100%", height = 24, alignItems = "center", gap = 8, visible = false,
            children = { icon, nameLbl, UI.Spacer(), qtyLbl },
        }
        settleRows[i], settleIcons[i], settleNames[i], settleQties[i] = row, icon, nameLbl, qtyLbl
        detailChildren[i] = row
    end
    settleScroll = UI.ScrollView {
        width = "100%", height = 150, scrollDirection = "vertical",
        children = { UI.Column { width = "100%", gap = 2, children = detailChildren } },
    }

    local function closeSettle()
        G.travelSession = nil
        floatNotes = {}
        settleModal:SetVisible(false)
        Audio.PlaySFX("click")
        G.Bump(); TravelScreen.Refresh()
    end
    settleOkBtn = Components.GameButton {
        text = "收入囊中", variant = "primary", grow = true, height = 44,
        onClick = closeSettle,
    }
    settleModal = Components.ModalShell {
        title = "历练结算",
        blockOutside = true,
        zIndex = 74,
        onClose = closeSettle,
        children = {
            settleTitleLbl,
            settleSubLbl,
            UI.Label { text = "所得明细", fontSize = 13, fontWeight = "bold", fontColor = C.wood, width = "100%", textAlign = "center" },
            settleScroll,
            UI.Column { width = "100%", height = 44, justifyContent = "center", gap = 2, children = { settleSummaryLbl, settleExtraLbl } },
            UI.Row { width = "100%", children = { settleOkBtn } },
        },
    }
    settleModal:SetVisible(false)

    root = UI.Panel {
        position = "absolute", left = 0, top = 0, width = "100%", height = "100%",
        backgroundColor = C.paper,
        children = { mapView, realmView, chestModal, defeatModal, settleModal },
    }
    root:SetVisible(false)
    return root
end

function TravelScreen.Tick(dt)
    animClock = animClock + (dt or 0)
    for i = #floatNotes, 1, -1 do
        floatNotes[i].life = floatNotes[i].life - (dt or 0)
        if floatNotes[i].life <= 0 then table.remove(floatNotes, i) end
    end
end

function TravelScreen.Refresh()
    if not root or not G.state then return end
    local loc = TravelData.LOCATIONS[selectedLoc]
    if loc then
        local unlocked = Travel.IsUnlocked(G.state, loc.id)
        local days = Travel.DurationDays(loc)
        if mapCostLbl then
            mapCostLbl:SetText(days >= 360 and string.format("耗时%d年", floor(days / 360)) or string.format("耗时%d天", days))
        end
        locNameLbl:SetText(loc.name .. (unlocked and "" or "（未解锁）"))
        local reqR = Defs.REALMS[loc.reqRealm].name
        locDescLbl:SetText(unlocked and loc.desc or string.format("需达%s·%d层", reqR, loc.reqStage))
        startBtn:SetDisabled(not unlocked)
    end
    refreshRealmView()
end

function TravelScreen.Show(locIdx)
    if locIdx then selectedLoc = locIdx end
    TravelScreen.Refresh()
    if root then root:SetVisible(true) end
end

function TravelScreen.Hide()
    if root then root:SetVisible(false) end
end

return TravelScreen
