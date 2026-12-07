-- ============================================================================
-- Hud：主界面 UI（叠在 RoomView 丹房场景之上）
--   竖屏三段：顶部状态（头像/境界/修为 + 灵石/寿元/节气/设置）→ 中间舞台（场景 + 两侧悬浮入口）
--             → 底部操作（炉况卡 + 药柜/丹柜/开炉炼丹 + 一级导航）
--   规则：整棵树只在 Build 里建一次；之后只按 DemoState.version 改属性（值没变不 set）
--         顶栏右侧 110px 留空避让平台胶囊；高频操作全部在屏幕下 40%
--   弹窗：一个固定尺寸卡片复用三种页面（开炉选方 / 说明 / 设置），切页 0 像素跳动，遮罩 alpha 118
-- ============================================================================

local UI = require("urhox-libs/UI")
local Theme = require("ui/Theme")
local Icons = require("ui/Icons")
local Defs = require("data/Defs")
local Herbs = require("data/Herbs")
local D = require("game/DemoState")

local Hud = {}
local C = Theme.C
local col = Theme.nvg
local floor, min, max, sin = math.floor, math.min, math.max, math.sin

local CAPSULE_W = 110      -- 平台胶囊避让宽度
local MODAL_H = 480        -- 弹窗卡片固定高度（360×667 下仍有余量）
local TOAST_TIME = 2.2

local refs = {}
local shown = {}
local toastT = 0
local toastSeq = -1
local modalPage = nil
local brewSel = 1
local infoAction = nil

-- ---------------------------------------------------------------------------
-- 小控件
-- ---------------------------------------------------------------------------

--- 进度条（自绘）：value 0~1，或 props.getter() 每帧取值（不分配）
local Bar = UI.Widget:Extend("DanBar")
function Bar:Init(props)
    props = props or {}
    props.pointerEvents = "none"
    UI.Widget.Init(self, props)
    self.value = props.value or 0
end
function Bar:Render(nvg)
    local l = self:GetAbsoluteLayout()
    local v = self.props.getter and self.props.getter() or self.value
    v = max(0, min(1, v))
    local r = l.h * 0.5
    nvgBeginPath(nvg); nvgRoundedRect(nvg, l.x, l.y, l.w, l.h, r)
    nvgFillColor(nvg, col(self.props.track or C.paperDeep)); nvgFill(nvg)
    if v > 0 then
        local w = max(l.h, l.w * v)
        nvgBeginPath(nvg); nvgRoundedRect(nvg, l.x, l.y, w, l.h, r)
        nvgFillPaint(nvg, nvgLinearGradient(nvg, l.x, l.y, l.x + l.w, l.y,
            col(self.props.c1 or C.bronze), col(self.props.c2 or C.gold)))
        nvgFill(nvg)
    end
end

--- 菜单格里的丹药图（读 DemoState.menu[index]）
local PillArt = UI.Widget:Extend("PillArt")
function PillArt:Init(props)
    props = props or {}
    props.pointerEvents = "none"
    UI.Widget.Init(self, props)
end
local NEW_MARK = "新"
function PillArt:Render(nvg)
    local m = D.menu[self.props.index]
    if not m then return end
    local l = self:GetAbsoluteLayout()
    local cx, cy = l.x + l.w * 0.5, l.y + l.h * 0.52
    local r = min(l.w, l.h) * 0.3
    local res = m.result
    local glow = (res and res.ok) and res.tier.color or nil
    Icons.Pill(nvg, cx, cy, r, Defs.PROP[m.pill.jun].color, glow, 0, m.locked, Icons.time)
    if m.locked then
        Icons.Draw(nvg, "lock", cx, cy, r * 1.4, 0)
    elseif not m.known then
        local sx, sy = l.x + l.w - 16, l.y + 14
        nvgBeginPath(nvg); nvgRoundedRect(nvg, sx - 10, sy - 10, 20, 20, 3)
        nvgFillColor(nvg, col(C.cinnabar)); nvgFill(nvg)
        nvgFontFace(nvg, Theme.FONT_BOLD); nvgFontSize(nvg, 13)
        nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        nvgFillColor(nvg, col(C.paper)); nvgText(nvg, sx, sy + 1, NEW_MARK)
    end
end

-- 药材名在九宫小格里的分行（预先切好，绘制时不切字符串）
local HERB_LINES = {}
for _, h in ipairs(Herbs.list) do
    local n = utf8.len(h.name)
    if n <= 3 then
        HERB_LINES[h.id] = { h.name }
    else
        local cut = utf8.offset(h.name, 3)
        HERB_LINES[h.id] = { h.name:sub(1, cut - 1), h.name:sub(cut) }
    end
end
local ROLE_COL = { zuo = C.inkFaint, chen = C.bronze, jun = C.gold }

--- 九宫摆法预览（读 DemoState.menu[brewSel].std.grid）
local LayoutView = UI.Widget:Extend("LayoutView")
function LayoutView:Init(props)
    props = props or {}
    props.pointerEvents = "none"
    UI.Widget.Init(self, props)
end
function LayoutView:Render(nvg)
    local m = D.menu[brewSel]
    if not m then return end
    local l = self:GetAbsoluteLayout()
    local s = min(l.w, l.h)
    local x0, y0 = l.x + (l.w - s) * 0.5, l.y + (l.h - s) * 0.5
    nvgBeginPath(nvg); nvgRoundedRect(nvg, x0, y0, s, s, 6)
    nvgFillColor(nvg, col(Icons.K.bronzeLo)); nvgFill(nvg)
    local g = 3
    local cs = (s - g * 4) / 3
    local fl = Defs.FURNACE[D.state.furnace]
    nvgFontFace(nvg, Theme.FONT_BOLD)
    nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    for i = 1, 9 do
        local r, c = (i - 1) // 3, (i - 1) % 3
        local x, y = x0 + g + c * (cs + g), y0 + g + r * (cs + g)
        local open = false
        for k = 1, #fl.cells do if fl.cells[k] == i then open = true end end
        local id = m.std.grid[i]
        if not open then
            nvgBeginPath(nvg); nvgRoundedRect(nvg, x, y, cs, cs, 3)
            nvgFillColor(nvg, col(C.inkFaint, 0.5)); nvgFill(nvg)
        elseif id then
            local h = Herbs.byId[id]
            nvgBeginPath(nvg); nvgRoundedRect(nvg, x, y, cs, cs, 3)
            nvgFillColor(nvg, col(Defs.WX[h.wx].color)); nvgFill(nvg)
            local lines = HERB_LINES[id]
            nvgFontSize(nvg, 12)
            nvgFillColor(nvg, col(C.white))
            if #lines == 1 then
                nvgText(nvg, x + cs * 0.5, y + cs * 0.5, lines[1])
            else
                nvgText(nvg, x + cs * 0.5, y + cs * 0.32, lines[1])
                nvgText(nvg, x + cs * 0.5, y + cs * 0.7, lines[2])
            end
        else
            nvgBeginPath(nvg); nvgRoundedRect(nvg, x, y, cs, cs, 3)
            nvgFillColor(nvg, col(Theme.C.jade)); nvgFill(nvg)
        end
        if i == 5 then
            nvgBeginPath(nvg); nvgRoundedRect(nvg, x + 1, y + 1, cs - 2, cs - 2, 3)
            nvgStrokeColor(nvg, col(ROLE_COL.jun)); nvgStrokeWidth(nvg, 2); nvgStroke(nvg)
        end
    end
end

--- 按钮：Panel + 图标 + 文字，按下缩放 0.94；variant = primary / secondary / gold
local BTN = {
    primary = { bg = C.cinnabar, fg = C.paper, border = C.cinnabarLo },
    secondary = { bg = C.paperCard, fg = C.wood, border = C.woodLight },
    gold = { bg = C.gold, fg = C.woodDark, border = C.woodLight },
    dim = { bg = C.paperDeep, fg = C.inkFaint, border = C.inkFaint },
}
local function SetBtnVariant(btn, variant)
    if btn._variant == variant then return end
    btn._variant = variant
    local v = BTN[variant] or BTN.secondary
    btn:SetStyle({ backgroundColor = v.bg, borderColor = v.border })
    btn._label:SetFontColor(v.fg)
end

local function GameButton(opts)
    local v = BTN[opts.variant or "secondary"]
    local lbl = UI.Label {
        text = opts.text or "", fontSize = opts.fontSize or 16, fontWeight = "bold",
        fontColor = v.fg, textAlign = "center", flexShrink = 1, maxLines = 1,
    }
    local ch = {}
    if opts.icon then ch[#ch + 1] = Icons.Widget { kind = opts.icon, size = opts.iconSize or 22 } end
    ch[#ch + 1] = lbl
    local btn = UI.Panel {
        flexDirection = "row", justifyContent = "center", alignItems = "center", gap = 4,
        minHeight = 44, height = opts.height, width = opts.width, minWidth = opts.minWidth,
        flexGrow = opts.grow or 0, flexBasis = opts.grow and 0 or "auto", flexShrink = opts.grow and 1 or 0,
        alignSelf = opts.alignSelf,
        paddingHorizontal = opts.padH or 12, borderRadius = opts.radius or 12,
        backgroundColor = v.bg, borderColor = v.border, borderWidth = 2,
        transition = "scale 0.1s easeOut",
        onPointerDown = function(e, w) w:SetStyle({ scale = 0.94 }) end,
        onPointerUp = function(e, w) w:SetStyle({ scale = 1.0 }) end,
        onPointerLeave = function(e, w) w:SetStyle({ scale = 1.0 }) end,
        onClick = function(w, e)
            print("[Hud] 按钮 " .. tostring(w._label.props.text))
            if opts.onClick then opts.onClick(w, e) end
        end,
        children = ch,
    }
    btn._label = lbl
    btn._variant = opts.variant or "secondary"
    return btn
end

--- 角标：数字红点（text 为空字符串时只显示小红点）
local function Badge()
    local lbl = UI.Label { text = "", fontSize = 12, fontWeight = "bold", fontColor = C.white, textAlign = "center" }
    local b = UI.Panel {
        position = "absolute", top = -2, right = -2, minWidth = 18, height = 18, borderRadius = 9,
        paddingHorizontal = 4, backgroundColor = C.cinnabar, borderColor = C.paper, borderWidth = 1.5,
        justifyContent = "center", alignItems = "center", pointerEvents = "none",
        children = { lbl },
    }
    b._label = lbl
    return b
end
local function SetBadge(b, n, dotOnly)
    local key = tostring(n) .. (dotOnly and "d" or "")
    if b._key == key then return end
    b._key = key
    if not n or n == 0 then
        b:SetVisible(false)
        return
    end
    b:SetVisible(true)
    b._label:SetText(dotOnly and "" or tostring(n))
end

--- 侧边悬浮入口：圆形图标按钮 + 下方短名（整列都是点击区）
local function RailButton(kind, caption, onClick)
    local badge = Badge()
    local cap = UI.Label { text = caption, fontSize = 13, fontWeight = "bold", fontColor = C.wood, textAlign = "center",
        width = "100%", maxLines = 1, textStroke = { width = 2, color = C.paper } }
    local bubble = UI.Panel {
        width = 52, height = 52, borderRadius = 26, backgroundColor = C.paperCard, flexDirection = "row",
        borderColor = C.woodLight, borderWidth = 2, justifyContent = "center", alignItems = "center",
        children = { Icons.Widget { kind = kind, size = 32 }, badge },
    }
    local w = UI.Panel {
        width = 60, flexDirection = "column", alignItems = "center", gap = 2,
        transition = "scale 0.1s easeOut",
        onPointerDown = function(e, wd) wd:SetStyle({ scale = 0.94 }) end,
        onPointerUp = function(e, wd) wd:SetStyle({ scale = 1.0 }) end,
        onPointerLeave = function(e, wd) wd:SetStyle({ scale = 1.0 }) end,
        onClick = function() print("[Hud] 侧栏 " .. caption); onClick() end,
        children = { bubble, cap },
    }
    w._badge, w._caption = badge, cap
    return w
end

--- 资源胶囊：图标 + 数值（一行）
local function Chip(kind, onClick)
    local lbl = UI.Label { text = "", fontSize = 15, fontWeight = "bold", fontColor = C.ink, maxLines = 1 }
    local chip = UI.Panel {
        flexDirection = "row", alignItems = "center", gap = 4, height = 32, flexShrink = 0,
        paddingLeft = 6, paddingRight = 10, borderRadius = 16,
        backgroundColor = C.paperCard, borderColor = C.woodLight, borderWidth = 1,
        onClick = onClick,
        children = { Icons.Widget { kind = kind, size = 22 }, lbl },
    }
    chip._label = lbl
    return chip
end

local function Set(lbl, key, text)
    if shown[key] == text then return end
    shown[key] = text
    lbl:SetText(text)
end

-- ---------------------------------------------------------------------------
-- Toast
-- ---------------------------------------------------------------------------
local TOAST_COL = { info = C.paper, good = { 180, 230, 170, 255 }, gold = C.goldSoft, bad = { 255, 170, 160, 255 } }

local function BuildToast()
    refs.toastLabel = UI.Label { text = "", fontSize = 15, fontWeight = "bold", fontColor = C.paper, maxLines = 1 }
    refs.toastPill = UI.Panel {
        height = 38, paddingHorizontal = 18, borderRadius = 19, flexDirection = "row", alignItems = "center",
        backgroundColor = { 58, 40, 30, 228 }, borderColor = C.gold, borderWidth = 1,
        children = { refs.toastLabel },
    }
    -- 放在舞台底部居中（舞台在安全区内，不会压到顶栏；也不挡鼎上升的蒸汽）
    refs.toast = UI.Panel {
        position = "absolute", left = 8, right = 8, bottom = 8, flexDirection = "row", justifyContent = "center",
        pointerEvents = "none", children = { refs.toastPill },
    }
    refs.toast:SetVisible(false)
    return refs.toast
end

-- ---------------------------------------------------------------------------
-- 弹窗（单例，三页复用）
-- ---------------------------------------------------------------------------
local OpenBrew, OpenInfo, OpenSettings, CloseModal, RefreshBrewDetail

local function ModalHeader()
    refs.modalTitle = UI.Label { text = "", fontSize = 20, fontWeight = "bold", fontColor = C.wood, flexShrink = 1, maxLines = 1 }
    local close = UI.Panel {
        width = 44, height = 44, justifyContent = "center", alignItems = "center", flexShrink = 0,
        onClick = function() CloseModal() end,
        children = { Icons.Widget { kind = "close", size = 36 } },
    }
    return UI.Row { width = "100%", height = 44, flexShrink = 0, alignItems = "center", gap = 8,
        children = { Icons.Widget { kind = "ding", size = 28 }, refs.modalTitle, UI.Spacer(), close } }
end

local function BuildBrewPage()
    refs.brewCells = {}
    local rows = {}
    for r = 0, 1 do
        local rowCells = {}
        for c = 1, 3 do
            local i = r * 3 + c
            local name = UI.Label { text = "", fontSize = 14, fontWeight = "bold", fontColor = C.ink,
                width = "100%", textAlign = "center", maxLines = 1 }
            local num = UI.Label { text = "", fontSize = 13, fontWeight = "bold", fontColor = C.inkSoft,
                width = "100%", textAlign = "center", maxLines = 1 }
            local cell = UI.Panel {
                flexGrow = 1, flexBasis = 0, height = 100, flexDirection = "column", alignItems = "center",
                paddingBottom = 4, borderRadius = 10, backgroundColor = C.paperCard,
                borderColor = C.paperDeep, borderWidth = 2,
                onClick = function() brewSel = i; RefreshBrewDetail() end,
                children = { PillArt { index = i, width = "100%", flexGrow = 1 }, name, num },
            }
            refs.brewCells[i] = { cell = cell, name = name, num = num }
            rowCells[c] = cell
        end
        rows[#rows + 1] = UI.Row { width = "100%", gap = 8, flexShrink = 0, children = rowCells }
    end
    refs.bdTitle = UI.Label { text = "", fontSize = 16, fontWeight = "bold", fontColor = C.ink, width = "100%", maxLines = 1 }
    refs.bdEffect = UI.Label { text = "", fontSize = 14, fontColor = C.inkSoft, width = "100%", maxLines = 1 }
    refs.bdPredict = UI.Label { text = "", fontSize = 15, fontWeight = "bold", fontColor = C.bronze, width = "100%", maxLines = 1 }
    refs.bdCost = UI.Label { text = "", fontSize = 14, fontColor = C.inkSoft, width = "100%", maxLines = 1 }
    local detail = UI.Row {
        width = "100%", height = 118, flexShrink = 0, gap = 10, padding = 10, alignItems = "center",
        borderRadius = 12, backgroundColor = C.paperCard, borderColor = C.paperDeep, borderWidth = 1,
        children = {
            LayoutView { width = 98, height = 98, flexShrink = 0 },
            UI.Column { flexGrow = 1, flexShrink = 1, flexBasis = 0, minWidth = 0, gap = 2, justifyContent = "center",
                children = { refs.bdTitle, refs.bdEffect, refs.bdPredict, refs.bdCost } },
        },
    }
    refs.brewBtn = GameButton { text = "开炉", icon = "fire", variant = "primary", fontSize = 18, width = "58%",
        minWidth = 148, height = 48, onClick = function(w)
            local ok, why = D.StartBrew(brewSel)
            if ok then
                CloseModal()
                D.Toast("开炉！文火起", "good")
            else
                local msg = ({ busy = "炉中有丹", furnace_low = "丹炉品阶不足", no_money = "灵石不足" })[why] or "摆法有误"
                D.Toast(msg, "bad")
            end
        end }
    refs.brewPage = UI.Column {
        position = "absolute", top = 0, left = 0, width = "100%", height = "100%", gap = 10,
        children = {
            rows[1], rows[2], detail, UI.Spacer(),
            UI.Row { width = "100%", height = 52, flexShrink = 0, justifyContent = "center", alignItems = "center",
                children = { refs.brewBtn } },
        },
    }
    return refs.brewPage
end

local function BuildInfoPage()
    refs.infoIcon = Icons.Widget { kind = "scroll", size = 96 }
    refs.infoHead = UI.Label { text = "", fontSize = 18, fontWeight = "bold", fontColor = C.wood, width = "100%", textAlign = "center" }
    refs.infoDesc = UI.Label { text = "", fontSize = 15, fontColor = C.ink, width = "100%", whiteSpace = "normal",
        textAlign = "center", lineHeight = 1.45 }
    refs.infoBtn = GameButton { text = "知道了", variant = "primary", width = "58%", minWidth = 148, height = 48,
        onClick = function()
            local a = infoAction
            CloseModal()
            if a then a() end
        end }
    refs.infoPage = UI.Column {
        position = "absolute", top = 0, left = 0, width = "100%", height = "100%", gap = 10,
        children = {
            UI.ScrollView { width = "100%", flexGrow = 1, flexBasis = 0, minHeight = 0, scrollY = true,
                children = { UI.Column { width = "100%", alignItems = "center", gap = 12, paddingTop = 12,
                    children = { refs.infoIcon, refs.infoHead, refs.infoDesc } } } },
            UI.Row { width = "100%", height = 52, flexShrink = 0, justifyContent = "center", alignItems = "center",
                children = { refs.infoBtn } },
        },
    }
    return refs.infoPage
end

local function SettingRow(title, kind)
    local btn
    btn = GameButton { text = "开", variant = "gold", width = 76, height = 40, onClick = function()
        local on = not D.state[kind]
        D.SetAudio(kind, on)
    end }
    refs["set_" .. kind] = btn
    return UI.Row { width = "100%", height = 52, flexShrink = 0, alignItems = "center", paddingHorizontal = 4,
        children = { UI.Label { text = title, fontSize = 16, fontWeight = "bold", fontColor = C.ink }, UI.Spacer(), btn } }
end

local function BuildSettingsPage()
    refs.saveInfo = UI.Label { text = "本地 —  云端 —", fontSize = 14, fontColor = C.inkSoft, flexShrink = 1,
        minWidth = 0, maxLines = 1 }
    local saveBtn = GameButton { text = "保存", variant = "secondary", height = 40, onClick = function()
        -- Demo：正式版同时写本地与云端，并显示两端的实际时间或「保存失败」（设计方案 §15）
        local tm = os.date("%H:%M:%S")
        refs.saveInfo:SetText("本地 " .. tm .. "  云端 " .. tm)
        D.Toast("已保存", "good")
    end }
    refs.settingsPage = UI.Column {
        position = "absolute", top = 0, left = 0, width = "100%", height = "100%", gap = 4,
        children = {
            SettingRow("音乐", "bgm"),
            SettingRow("音效", "sfx"),
            UI.Row { width = "100%", height = 52, flexShrink = 0, alignItems = "center", gap = 8, paddingHorizontal = 4,
                children = { refs.saveInfo, UI.Spacer(), saveBtn } },
            UI.Spacer(),
            UI.Label { text = "Demo v0.1 · 主界面演示", fontSize = 12, fontColor = C.inkFaint, width = "100%", textAlign = "center" },
        },
    }
    return refs.settingsPage
end

local function BuildModal()
    local card = UI.Panel {
        width = "90%", maxWidth = 440, height = MODAL_H, flexDirection = "column", gap = 10,
        padding = 16, borderRadius = 16, backgroundColor = C.paper, borderColor = C.wood, borderWidth = 2,
        onClick = function() end,           -- 卡片吞掉点击，防误关
        children = {
            ModalHeader(),
            UI.Panel { width = "100%", flexGrow = 1, flexBasis = 0, minHeight = 0, flexDirection = "column",
                children = { BuildBrewPage(), BuildInfoPage(), BuildSettingsPage() } },
        },
    }
    refs.modalCard = card
    refs.modal = UI.Panel {
        position = "absolute", top = 0, left = 0, width = "100%", height = "100%",
        backgroundColor = C.overlay, justifyContent = "center", alignItems = "center",
        onClick = function(w, e)
            local l = card:GetAbsoluteLayout()
            if e and e.x and (e.x < l.x or e.x > l.x + l.w or e.y < l.y or e.y > l.y + l.h) then
                CloseModal()
            end
        end,
        children = { card },
    }
    refs.modal:SetVisible(false)
    return refs.modal
end

local function ShowPage(name)
    modalPage = name
    refs.brewPage:SetVisible(name == "brew")
    refs.infoPage:SetVisible(name == "info")
    refs.settingsPage:SetVisible(name == "settings")
    refs.modal:SetVisible(true)
    print("[Hud] 打开弹窗 " .. name)
end

CloseModal = function()
    if not modalPage then return end
    print("[Hud] 关闭弹窗 " .. modalPage)
    modalPage = nil
    infoAction = nil
    refs.modal:SetVisible(false)
end

RefreshBrewDetail = function()
    for i, c in ipairs(refs.brewCells) do
        local m = D.menu[i]
        local sel = (i == brewSel)
        local key = (m and m.pill.id or "") .. (sel and "*" or "") .. (m and m.known and "k" or "") .. (m and m.locked and "l" or "")
        if c._key ~= key then
            c._key = key
            c.cell:SetStyle({ borderColor = sel and C.gold or C.paperDeep, backgroundColor = sel and C.paperDeep or C.paperCard })
            if m then
                c.name:SetText(m.pill.name)
                c.num:SetText(m.locked and "炉品不足" or (m.cost .. "灵石"))
                c.num:SetFontColor(m.locked and C.inkFaint or C.inkSoft)
            end
        end
    end
    local m = D.menu[brewSel]
    if not m then return end
    local p, r = m.pill, m.result
    Set(refs.bdTitle, "bdTitle", p.name .. " · " .. Defs.GRADE_NAME[p.grade])
    Set(refs.bdEffect, "bdEffect", p.desc)
    if m.locked then
        Set(refs.bdPredict, "bdPredict", "需" .. Defs.GRADE_NAME[p.grade] .. "丹炉")
        refs.bdPredict:SetFontColor(C.bad)
    elseif r and r.ok then
        Set(refs.bdPredict, "bdPredict", "预计 " .. r.tier.name .. " ×" .. r.yield)
        refs.bdPredict:SetFontColor(r.tier.color)
    else
        Set(refs.bdPredict, "bdPredict", "摆法有误")
        refs.bdPredict:SetFontColor(C.bad)
    end
    local season = (r and r.ok and r.breakdown and r.breakdown.season or 0) > 0 and " · 应时" or ""
    Set(refs.bdCost, "bdCost", "药材 " .. m.cost .. " 灵石" .. season)
    local busy = D.state.brew.active
    SetBtnVariant(refs.brewBtn, (busy or m.locked) and "dim" or "primary")
    Set(refs.brewBtn._label, "brewBtn", busy and "炉中有丹" or "开炉")
end

OpenBrew = function()
    refs.modalTitle:SetText("开炉 · 选丹方")
    if brewSel < 1 or brewSel > #D.menu then brewSel = 1 end
    RefreshBrewDetail()
    ShowPage("brew")
end

--- spec = { title, icon, head, desc, btn, action }
OpenInfo = function(spec)
    refs.modalTitle:SetText(spec.title)
    refs.infoIcon.props.kind = spec.icon or "scroll"
    refs.infoHead:SetText(spec.head or "")
    refs.infoDesc:SetText(spec.desc or "")
    refs.infoBtn._label:SetText(spec.btn or "知道了")
    infoAction = spec.action
    ShowPage("info")
end

OpenSettings = function()
    refs.modalTitle:SetText("设置")
    ShowPage("settings")
end

Hud.OpenBrew, Hud.OpenInfo, Hud.OpenSettings, Hud.CloseModal = OpenBrew, OpenInfo, OpenSettings, CloseModal
function Hud.IsModalOpen() return modalPage ~= nil end
function Hud.ModalPage() return modalPage end

-- ---------------------------------------------------------------------------
-- 入口说明（Demo 占位：正式实现见 docs/设计方案.md 对应章节）
-- ---------------------------------------------------------------------------
local INFO = {
    garden = { title = "药圃", icon = "sprout", head = "九畦灵田 · 3 畦可收",
        desc = "种药、浇灵泉、按节气收成；稀有药株会变异。\n（正式玩法见设计方案 §10）" },
    market = { title = "坊市", icon = "coin", head = "买药 · 卖丹 · 淘丹方残页",
        desc = "药价随节气浮动，丹药按品质定价，神品可拍卖。\n（正式玩法见设计方案 §10）" },
    travel = { title = "历练", icon = "mountain", head = "八处秘境 · 采高品药材",
        desc = "派遣自己外出采药，路上遇奇遇与丹方残页。\n（正式玩法见设计方案 §10）" },
    cultivate = { title = "修行", icon = "lotus", head = "服丹 · 打坐 · 突破",
        desc = "服丹涨修为，丹毒与耐药限制连吃；寿元将尽须突破或轮回。\n（正式玩法见设计方案 §9）" },
    cabinet = { title = "百子药柜", icon = "herb", head = "药材 48 味 · 六品八性",
        desc = "君药定丹，臣药定方，佐使调性。五行相邻生克，寒热须调和。\n（配伍界面见设计方案 §5）" },
    door = { title = "出门", icon = "mountain", head = "外出：坊市 / 历练 / 宗门委托",
        desc = "Demo 里从底部导航进入。" },
}

local function OpenCollection()
    local s = D.state
    OpenInfo({ title = "丹录", icon = "book",
        head = string.format("已录 %d / %d", s.knownCount, D.CollectionTotal()),
        desc = "常规丹 60 · 奇丹 7（隐藏条件）· 废丹 7。\n首次炼出点亮；品质最高纪录与丹纹另有收藏奖励。" })
end

local function OpenStock()
    local s = D.state
    local lines = {}
    for _, m in ipairs(D.menu) do
        local n = s.stock[m.pill.id]
        if n and n > 0 then lines[#lines + 1] = m.pill.name .. " ×" .. n end
    end
    OpenInfo({ title = "丹柜", icon = "gourd", head = "存丹 " .. s.stockTotal .. " 枚",
        desc = (#lines > 0 and table.concat(lines, "　") or "空空如也") .. "\n\n可服用、出售或交付委托。" })
end

local function OpenOrders()
    OpenInfo({ title = "委托", icon = "scroll", head = "可交付 " .. D.state.orders .. " 单",
        desc = "王掌柜：回春丹 ×2（中品以上）\n青云宗：聚气丹 ×3（上品）\n\n交付得灵石、声望与丹方残页。" })
end

local function OpenGift()
    if D.state.giftReady then
        OpenInfo({ title = "福缘", icon = "pouch", head = "看一段视频，得 300 灵石",
            desc = "每日 3 次，完整看完才发放。\n（Demo 直接发放）", btn = "领取",
            action = function() D.ClaimGift() end })
    else
        OpenInfo({ title = "福缘", icon = "pouch", head = "今日福缘已领", desc = "明日再来。" })
    end
end

local function OpenTerm()
    local wx = D.SeasonWx()
    OpenInfo({ title = "节气", icon = "hourglass", head = D.TermText() .. " · 当令" .. Defs.WX[wx].name,
        desc = "当令五行的君药品质 +5（应时）。\n每个节气 15 天，有专属奇丹与时令药材。" })
end

-- ---------------------------------------------------------------------------
-- 热点（场景物件被点）
-- ---------------------------------------------------------------------------
local function OnHotspot(id)
    if Hud.IsModalOpen() then return end
    if id == "ding" then
        local st = D.FurnaceState()
        if st == "ready" then
            D.Collect()
        elseif st == "brewing" then
            D.Toast("文火慢炼，稍候", "info")
        else
            OpenBrew()
        end
    elseif id == "cabinet" then OpenInfo(INFO.cabinet)
    elseif id == "shelf" then OpenStock()
    elseif id == "desk" then OpenCollection()
    elseif id == "cushion" then OpenInfo(INFO.cultivate)
    elseif id == "door" then OpenInfo(INFO.door)
    elseif id == "cat" then D.Toast("阿橘：喵～", "gold")
    end
end
Hud.OnHotspot = OnHotspot

local function OnMainAction()
    local st = D.FurnaceState()
    if st == "ready" then D.Collect()
    elseif st == "brewing" then D.Toast("文火慢炼，稍候", "info")
    else OpenBrew() end
end

-- ---------------------------------------------------------------------------
-- 构建
-- ---------------------------------------------------------------------------
local function BuildTopBar()
    refs.name = UI.Label { text = "", fontSize = 16, fontWeight = "bold", fontColor = C.ink, maxLines = 1, flexShrink = 1 }
    refs.realm = UI.Label { text = "", fontSize = 13, fontWeight = "bold", fontColor = C.paper, maxLines = 1 }
    refs.cultBar = Bar { height = 8, flexGrow = 1, flexShrink = 1, flexBasis = 0 }
    refs.cultLabel = UI.Label { text = "", fontSize = 12, fontWeight = "bold", fontColor = C.inkSoft, maxLines = 1, flexShrink = 0 }
    local avatar = UI.Panel {
        width = 44, height = 44, flexShrink = 0,
        onClick = function() OpenInfo(INFO.cultivate) end,
        children = { Icons.Widget { kind = "avatar", size = 44 } },
    }
    return UI.Row {
        width = "100%", height = 48, flexShrink = 0, alignItems = "center", gap = 8,
        paddingLeft = 8, paddingRight = CAPSULE_W,
        children = {
            avatar,
            UI.Column { flexGrow = 1, flexShrink = 1, flexBasis = 0, minWidth = 0, gap = 4, justifyContent = "center",
                children = {
                    UI.Row { alignItems = "center", gap = 6, children = {
                        refs.name,
                        UI.Panel { height = 20, paddingHorizontal = 6, borderRadius = 10, backgroundColor = C.cinnabar,
                            justifyContent = "center", flexShrink = 0, children = { refs.realm } },
                    } },
                    UI.Row { width = "100%", alignItems = "center", gap = 6, children = { refs.cultBar, refs.cultLabel } },
                } },
        },
    }
end

local function BuildResRow()
    refs.stoneChip = Chip("stone", function() OpenInfo(INFO.market) end)
    refs.lifeChip = Chip("hourglass", function() OpenInfo(INFO.cultivate) end)
    refs.termLabel = UI.Label { text = "", fontSize = 15, fontWeight = "bold", fontColor = C.cinnabar, maxLines = 1 }
    refs.wxLabel = UI.Label { text = "", fontSize = 13, fontWeight = "bold", fontColor = C.white }
    refs.wxDot = UI.Panel { width = 22, height = 22, borderRadius = 11, backgroundColor = C.bronze,
        justifyContent = "center", alignItems = "center", children = { refs.wxLabel } }
    local termChip = UI.Panel {
        flexDirection = "row", alignItems = "center", gap = 4, height = 32, flexShrink = 0,
        paddingLeft = 10, paddingRight = 5, borderRadius = 16,
        backgroundColor = C.paperCard, borderColor = C.cinnabar, borderWidth = 1,
        onClick = function() OpenTerm() end,
        children = { refs.termLabel, refs.wxDot },
    }
    local gear = UI.Panel {
        width = 44, height = 44, borderRadius = 22, flexShrink = 0, justifyContent = "center", alignItems = "center",
        backgroundColor = C.paperCard, borderColor = C.woodLight, borderWidth = 1,
        onClick = function() OpenSettings() end,
        children = { Icons.Widget { kind = "gear", size = 30 } },
    }
    return UI.Row {
        width = "100%", height = 48, flexShrink = 0, alignItems = "center", gap = 8, paddingHorizontal = 8,
        children = { refs.stoneChip, refs.lifeChip, termChip, UI.Spacer(), gear },
    }
end

local function BuildStage()
    refs.railOrders = RailButton("scroll", "委托", OpenOrders)
    refs.railGift = RailButton("pouch", "福缘", OpenGift)
    refs.railBook = RailButton("book", "丹录", OpenCollection)
    refs.stage = UI.Panel {
        width = "100%", flexGrow = 1, flexBasis = 0, minHeight = 0, pointerEvents = "box-none", flexDirection = "row",
        children = {
            BuildToast(),
            UI.Column { position = "absolute", left = 8, top = 8, gap = 12, pointerEvents = "box-none",
                children = { refs.railOrders, refs.railGift } },
            UI.Column { position = "absolute", right = 8, top = 8, gap = 12, pointerEvents = "box-none",
                children = { refs.railBook } },
        },
    }
    return refs.stage
end

local function BuildStatusCard()
    refs.stTitle = UI.Label { text = "", fontSize = 16, fontWeight = "bold", fontColor = C.ink, maxLines = 1, flexShrink = 1 }
    refs.stState = UI.Label { text = "", fontSize = 14, fontWeight = "bold", fontColor = C.inkSoft, maxLines = 1, flexShrink = 0 }
    refs.stSub = UI.Label { text = "", fontSize = 14, fontColor = C.inkSoft, maxLines = 1, width = "100%" }
    refs.stBar = Bar { width = "100%", height = 6, getter = D.BrewProgress, c1 = C.cinnabar, c2 = C.gold }
    refs.stBarWrap = UI.Panel { position = "absolute", left = 12, right = 12, bottom = 5, height = 6, pointerEvents = "none",
        children = { refs.stBar } }
    return UI.Row {
        marginHorizontal = 12, height = 60, flexShrink = 0, alignItems = "center", gap = 10, paddingHorizontal = 12,
        borderRadius = 14, backgroundColor = C.paperCard, borderColor = C.woodLight, borderWidth = 1,
        onClick = function() OnMainAction() end,
        children = {
            Icons.Widget { kind = "ding", size = 40 },
            UI.Column { flexGrow = 1, flexShrink = 1, flexBasis = 0, minWidth = 0, gap = 2, children = {
                UI.Row { width = "100%", alignItems = "center", gap = 6, children = { refs.stTitle, UI.Spacer(), refs.stState } },
                refs.stSub,
            } },
            refs.stBarWrap,
        },
    }
end

local function BuildActionRow()
    refs.btnHerb = GameButton { text = "药柜", icon = "herb", variant = "secondary", height = 52,
        onClick = function() OpenInfo(INFO.cabinet) end }
    refs.stockBadge = Badge()
    refs.btnStock = GameButton { text = "丹柜", icon = "gourd", variant = "secondary", height = 52,
        onClick = function() OpenStock() end }
    refs.btnStock:AddChild(refs.stockBadge)
    refs.btnMain = GameButton { text = "开炉炼丹", icon = "fire", iconSize = 26, variant = "primary", fontSize = 18,
        grow = 1, height = 56, radius = 16, onClick = function() OnMainAction() end }
    return UI.Row {
        width = "100%", height = 64, flexShrink = 0, alignItems = "center", gap = 10, paddingHorizontal = 12,
        children = { refs.btnHerb, refs.btnStock, refs.btnMain },
    }
end

local NAV = {
    { id = "room", text = "丹房", icon = "house" },
    { id = "garden", text = "药圃", icon = "sprout" },
    { id = "market", text = "坊市", icon = "coin" },
    { id = "travel", text = "历练", icon = "mountain" },
    { id = "cultivate", text = "修行", icon = "lotus" },
}

local function BuildNav()
    local tabs = {}
    refs.navBadges = {}
    for i, n in ipairs(NAV) do
        local active = (n.id == "room")
        local badge = Badge()
        refs.navBadges[n.id] = badge
        tabs[i] = UI.Panel {
            flexGrow = 1, flexBasis = 0, height = 60, flexDirection = "column", alignItems = "center", justifyContent = "center",
            gap = 2, borderRadius = 12, backgroundColor = active and { 255, 255, 255, 28 } or C.transparent,
            onClick = function()
                print("[Hud] 导航 " .. n.id)
                if n.id ~= "room" then OpenInfo(INFO[n.id]) end
            end,
            children = {
                UI.Panel { width = 30, height = 30, flexDirection = "row", children = { Icons.Widget { kind = n.icon, size = 30 }, badge } },
                UI.Label { text = n.text, fontSize = 14, fontWeight = "bold",
                    fontColor = active and C.goldSoft or { 236, 214, 190, 255 } },
            },
        }
    end
    return UI.Row {
        width = "100%", height = 68, flexShrink = 0, alignItems = "center", paddingHorizontal = 6, paddingTop = 4,
        backgroundColor = C.navBg, borderColor = C.gold, borderTopWidth = 2, borderLeftWidth = 0, borderRightWidth = 0,
        borderBottomWidth = 0,
        children = tabs,
    }
end

function Hud.Build(scene)
    print("[Hud] 构建主界面")
    local safe = UI.SafeAreaView {
        position = "absolute", top = 0, left = 0, width = "100%", height = "100%",
        nativeMenuInset = false, pointerEvents = "box-none", flexDirection = "column",
        children = {
            BuildTopBar(),
            BuildResRow(),
            BuildStage(),
            BuildStatusCard(),
            BuildActionRow(),
            BuildNav(),
        },
    }
    scene.stage = refs.stage
    scene.props.onHotspot = OnHotspot
    local root = UI.Panel {
        width = "100%", height = "100%", backgroundColor = C.paper,
        flexDirection = "column",
        children = { scene, safe, BuildModal() },
    }
    Hud.Refresh(true)
    return root
end

-- ---------------------------------------------------------------------------
-- 刷新（按版本号；值没变不 set）
-- ---------------------------------------------------------------------------
local STATE_TEXT = { idle = "炉火已熄", brewing = "炼制中", ready = "丹成" }
local STATE_COL = { idle = C.inkFaint, brewing = C.cinnabar, ready = C.good }

function Hud.Refresh(force)
    local s = D.state
    if not force and shown.version == s.version then return end
    shown.version = s.version
    Set(refs.name, "name", s.name)
    Set(refs.realm, "realm", D.RealmText())
    refs.cultBar.value = s.cult / s.cultMax
    Set(refs.cultLabel, "cult", Theme.FormatNum(s.cult) .. "/" .. Theme.FormatNum(s.cultMax))
    Set(refs.stoneChip._label, "stones", Theme.FormatNum(s.stones))
    Set(refs.lifeChip._label, "life", s.age .. "/" .. s.lifespan)
    Set(refs.termLabel, "term", D.TermName())
    local wx = D.SeasonWx()
    if shown.wx ~= wx then
        shown.wx = wx
        refs.wxLabel:SetText(Defs.WX[wx].name)
        refs.wxDot:SetStyle({ backgroundColor = Defs.WX[wx].color })
    end
    SetBadge(refs.railOrders._badge, s.orders)
    SetBadge(refs.railGift._badge, s.giftReady and 1 or 0, true)
    Set(refs.railBook._caption, "book", s.knownCount .. "/" .. D.CollectionTotal())
    SetBadge(refs.stockBadge, s.stockTotal)
    SetBadge(refs.navBadges.garden, s.gardenRipe)

    -- 炉况卡 + 主按钮
    local st = D.FurnaceState()
    Set(refs.stTitle, "stTitle", Defs.GRADE_NAME[s.furnace] .. "丹炉")
    if shown.st ~= st then
        shown.st = st
        refs.stState:SetFontColor(STATE_COL[st])
        refs.stBarWrap:SetVisible(st == "brewing")
        SetBtnVariant(refs.btnMain, st == "ready" and "gold" or (st == "brewing" and "dim" or "primary"))
        Set(refs.btnMain._label, "btnMain", st == "ready" and "收丹" or (st == "brewing" and "炼制中" or "开炉炼丹"))
        shown.secLeft = nil
    end
    if st == "idle" then
        Set(refs.stState, "stState", STATE_TEXT.idle)
        Set(refs.stSub, "stSub", "当令" .. Defs.WX[wx].name .. "：" .. Defs.WX[wx].name .. "性君药品质+5")
    elseif st == "ready" then
        local r = s.brew.result
        Set(refs.stState, "stState", STATE_TEXT.ready)
        Set(refs.stSub, "stSub", r.pill.name .. " " .. r.tier.name .. " ×" .. r.yield .. " · 点收丹")
    else
        local r = s.brew.result
        Set(refs.stSub, "stSub", r.pill.name .. " · 文火温养")
    end
    if modalPage == "brew" then RefreshBrewDetail() end
    if modalPage == "settings" then
        Set(refs.set_bgm._label, "bgm", s.bgm and "开" or "关")
        Set(refs.set_sfx._label, "sfx", s.sfx and "开" or "关")
        SetBtnVariant(refs.set_bgm, s.bgm and "gold" or "dim")
        SetBtnVariant(refs.set_sfx, s.sfx and "gold" or "dim")
    end
end

--- 每帧（dt 已钳制）：Toast 计时、炼制倒计时（整秒变化才 set）、按版本刷新
function Hud.Tick(dt)
    Hud.Refresh(false)
    local s = D.state
    if s.toastSeq ~= toastSeq then
        toastSeq = s.toastSeq
        if s.toastMsg then
            refs.toastLabel:SetText(s.toastMsg)
            refs.toastLabel:SetFontColor(TOAST_COL[s.toastKind] or C.paper)
            refs.toast:SetVisible(true)
            toastT = TOAST_TIME
        end
    end
    if toastT > 0 then
        toastT = toastT - dt
        if toastT <= 0 then refs.toast:SetVisible(false) end
    end
    if D.FurnaceState() == "brewing" then
        local left = math.ceil(s.brew.dur - s.brew.t)
        if shown.secLeft ~= left then
            shown.secLeft = left
            refs.stState:SetText(STATE_TEXT.brewing .. " " .. left .. "秒")
            shown.stState = nil
        end
    end
end

return Hud
