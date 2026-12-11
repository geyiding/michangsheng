-- ============================================================================
-- Components：商业级通用 UI 组件（复用 NineSlice 贴图框，零裸线框、零框中框）
-- ============================================================================

local UI = require("urhox-libs/UI")
local Defs = require("data/Defs")
local Theme = require("ui/Theme")
local Icons = require("ui/Icons")
local Atlas = require("ui/Atlas")
local NineSlice = require("ui/NineSlice")

local Components = {}
local C = Theme.C
local col = Theme.nvg
local min, max = math.min, math.max

--- 统一动作按钮（复用 btn_primary / btn_secondary 贴图，≤4 字短语，≥16px 加粗）
function Components.GameButton(opts)
    local isPri = opts.variant == "primary"
    local isDanger = opts.variant == "danger"
    local ns = NineSlice {
        position = "absolute", left = 0, top = 0, width = "100%", height = "100%",
        preset = isPri and "btn_primary" or "btn_secondary",
    }
    local txtColor = isDanger and C.bad or (isPri and C.paper or C.ink)
    local lbl = UI.Label {
        text = opts.text or "确认",
        fontSize = opts.fontSize or 16,
        fontWeight = "bold",
        fontColor = txtColor,
        textAlign = "center",
    }
    local kids = { ns }
    if opts.icon then kids[#kids + 1] = Icons.Widget { kind = opts.icon, size = 18 } end
    kids[#kids + 1] = lbl
    if opts.badge then kids[#kids + 1] = opts.badge end
    local btn
    btn = UI.Row {
        width = opts.width,
        height = opts.height or 44,
        minWidth = opts.minWidth,
        flexGrow = opts.grow and 1 or 0,
        flexBasis = opts.grow and 0 or "auto",
        paddingHorizontal = opts.padH or (type(opts.width) == "number" and opts.width <= 84 and 6 or 12),
        alignItems = "center",
        justifyContent = "center",
        gap = 6,
        overflow = "visible",
        transition = "scale 0.1s easeOut",
        children = kids,
        onPointerDown = function()
            if not btn._disabled and btn and btn.SetStyle then btn:SetStyle({ scale = 0.94 }) end
        end,
        onPointerUp = function()
            if btn and btn.SetStyle then btn:SetStyle({ scale = 1.0 }) end
        end,
        onPointerLeave = function()
            if btn and btn.SetStyle then btn:SetStyle({ scale = 1.0 }) end
        end,
        onClick = function()
            if btn._disabled then return end
            if opts.onClick then opts.onClick(btn) end
        end,
    }
    btn._lbl = lbl
    btn._ns = ns
    btn.SetText = function(self, s) lbl:SetText(s) end
    btn.SetDisabled = function(self, d)
        btn._disabled = d == true
        btn:SetStyle({ opacity = d and 0.55 or 1.0 })
    end
    btn.SetVariant = function(self, v)
        local p = (v == "primary")
        ns:SetPreset(p and "btn_primary" or "btn_secondary")
        lbl:SetFontColor((v == "danger") and C.bad or (p and C.paper or C.ink))
    end
    return btn
end

--- 更新公告红点徽章（挂载在按钮右上角，按钮自身必须 overflow = "visible"）
function Components.UpdateBadge()
    local Badge = UI.Widget:Extend("UpdateBadge")
    function Badge:Init(props)
        props = props or {}
        props.position = "absolute"
        props.right = -4
        props.top = -4
        props.width = 16
        props.height = 16
        props.zIndex = 20
        props.pointerEvents = "none"
        UI.Widget.Init(self, props)
    end
    local MARK = "!"
    function Badge:Render(nvg)
        local l = self:GetAbsoluteLayout()
        local cx, cy, r = l.x + l.w * 0.5, l.y + l.h * 0.5, min(l.w, l.h) * 0.5
        nvgBeginPath(nvg); nvgCircle(nvg, cx, cy, r)
        nvgFillColor(nvg, col(C.cinnabar)); nvgFill(nvg)
        nvgStrokeColor(nvg, col(C.paper)); nvgStrokeWidth(nvg, 1.8); nvgStroke(nvg)
        nvgFontFace(nvg, Theme.FONT_BOLD); nvgFontSize(nvg, 12)
        nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        nvgFillColor(nvg, col(C.paper)); nvgText(nvg, cx, cy + 0.5, MARK)
    end
    return Badge {}
end

--- 自适应包高弹窗外框（NineSlice panel + pill_bar 标题 + 关闭钮，杜绝底部按钮探出）
function Components.ModalShell(opts)
    local titleLbl = UI.Label {
        text = opts.title or "", fontSize = 18, fontWeight = "bold",
        fontColor = C.ink, textAlign = "center",
    }
    local headerChildren = {
        NineSlice { position = "absolute", left = 0, top = 0, width = "100%", height = "100%", preset = "pill_bar" },
        titleLbl,
    }
    if not opts.hideClose then
        headerChildren[#headerChildren + 1] = UI.Panel {
            position = "absolute", right = 6, top = 5, width = 32, height = 32,
            alignItems = "center", justifyContent = "center",
            children = { Icons.Widget { kind = "close", size = 22 } },
            onClick = function() if opts.onClose then opts.onClose() end end,
        }
    end
    local header = UI.Row {
        width = "100%", height = 42, alignItems = "center", justifyContent = "center",
        children = headerChildren,
    }
    local bodyCol = UI.Column {
        width = "100%", gap = 10,
        children = opts.children or {},
    }
    local card = UI.Column {
        width = "92%", maxWidth = opts.maxWidth or 440,
        height = opts.height, maxHeight = "92%",
        padding = 14, gap = 10,
        children = {
            NineSlice { position = "absolute", left = 0, top = 0, width = "100%", height = "100%", preset = "panel" },
            header,
            bodyCol,
        },
        onClick = function() end, -- 阻止穿透关闭
    }
    local overlay = UI.Panel {
        position = "absolute", left = 0, top = 0, width = "100%", height = "100%",
        backgroundColor = C.overlay, alignItems = "center", justifyContent = "center",
        zIndex = opts.zIndex or 50,
        children = { card },
        onClick = function()
            if not opts.blockOutside and opts.onClose then opts.onClose() end
        end,
    }
    overlay._title = titleLbl
    overlay._card = card
    overlay._body = bodyCol
    overlay.SetTitle = function(self, s) titleLbl:SetText(s) end
    return overlay
end

--- 纯图网格槽位（0 行格内文字，仅图 + 右上角数字/锁/选中发光）
local SlotWidget = UI.Widget:Extend("PureSlotWidget")
function SlotWidget:Init(props)
    props = props or {}
    UI.Widget.Init(self, props)
    self.selected = false
    self.locked = false
    self.empty = false
    self.grade = nil
    self.badgeText = ""
    self.badgeColor = C.cinnabar
    self.imgPath = nil
    self.fallbackKind = nil
    self.glowColor = nil
    self.pillColor = nil
    self.wen = 0
end
function SlotWidget:Render(nvg)
    local l = self:GetAbsoluteLayout()
    if l.w <= 2 or l.h <= 2 then return end
    if self.empty then
        if not Atlas.DrawContain(nvg, "image/ui_kit/cell.png", l.x, l.y, l.w, l.h, 0.30) then
            nvgBeginPath(nvg); nvgRoundedRect(nvg, l.x, l.y, l.w, l.h, 8)
            nvgFillColor(nvg, col(C.paperDeep, 0.45)); nvgFill(nvg)
        end
        return
    end
    local presetImg = self.selected and "image/ui_kit/cell_sel.png" or "image/ui_kit/cell.png"
    if not Atlas.DrawContain(nvg, presetImg, l.x, l.y, l.w, l.h, 1.0) then
        local bg = self.selected and C.paperCard or C.paperDeep
        local bd = self.selected and C.gold or C.woodLight
        nvgBeginPath(nvg); nvgRoundedRect(nvg, l.x, l.y, l.w, l.h, 8)
        nvgFillColor(nvg, col(bg)); nvgFill(nvg)
        nvgStrokeColor(nvg, col(bd)); nvgStrokeWidth(nvg, self.selected and 2.5 or 1.2); nvgStroke(nvg)
    end
    local side = min(l.w, l.h)
    local sx0 = l.x + (l.w - side) * 0.5
    local sy0 = l.y + (l.h - side) * 0.5
    local gs = (self.grade and not self.locked) and Defs.GRADE_STYLE[self.grade] or nil
    if gs then
        local inset = max(4, side * 0.085)
        local ix, iy, iwBox = sx0 + inset, sy0 + inset, side - inset * 2
        nvgBeginPath(nvg); nvgRoundedRect(nvg, ix, iy, iwBox, iwBox, 5)
        nvgFillPaint(nvg, nvgLinearGradient(nvg, ix, iy, ix, iy + iwBox, col(gs.bgTop), col(gs.bgBot)))
        nvgFill(nvg)
        if not self.selected then
            nvgStrokeColor(nvg, col(gs.border)); nvgStrokeWidth(nvg, 1.5); nvgStroke(nvg)
        end
    end
    local pad = max(4, side * 0.08)
    local iw, ih = side - pad * 2, side - pad * 2
    local glowCol = self.glowColor or (gs and gs.glow)
    if glowCol and not self.locked then
        local cx, cy = l.x + l.w * 0.5, l.y + l.h * 0.5
        local glowAlpha = (self.grade and self.grade >= 5) and 0.42 or 0.35
        nvgBeginPath(nvg); nvgCircle(nvg, cx, cy, iw * 0.48)
        nvgFillPaint(nvg, nvgRadialGradient(nvg, cx, cy, iw * 0.1, iw * 0.48, col(glowCol, glowAlpha), col(glowCol, 0)))
        nvgFill(nvg)
    end
    if self.imgPath then
        local alpha = self.locked and 0.20 or 1.0
        if not Atlas.DrawContain(nvg, self.imgPath, sx0 + pad, sy0 + pad, iw, ih, alpha) then
            if self.pillColor then
                Icons.Pill(nvg, l.x + l.w * 0.5, l.y + l.h * 0.5, min(iw, ih) * 0.35, self.pillColor, self.glowColor, self.wen, self.locked, Icons.time)
            elseif self.fallbackKind then
                Icons.Draw(nvg, self.fallbackKind, l.x + l.w * 0.5, l.y + l.h * 0.5, min(iw, ih) * 0.8)
            end
        end
    end
    if self.locked then
        Icons.Draw(nvg, "lock", sx0 + side - 14, sy0 + 14, 18, 0)
    elseif self.badgeText and self.badgeText ~= "" then
        local bw = (#self.badgeText > 2) and 28 or 20
        local bx, by = sx0 + side - bw * 0.5 - 3, sy0 + 13
        nvgBeginPath(nvg); nvgRoundedRect(nvg, bx - bw * 0.5, by - 9, bw, 18, 5)
        nvgFillColor(nvg, col(self.badgeColor or C.cinnabar)); nvgFill(nvg)
        nvgFontFace(nvg, Theme.FONT_BOLD); nvgFontSize(nvg, 12)
        nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        nvgFillColor(nvg, col(C.paper)); nvgText(nvg, bx, by + 0.5, self.badgeText)
    end
end
Components.PureSlot = SlotWidget

--- 无框大立绘舞台（中心透明主图 + 柔和径向光晕，绝不套小框）
local HeroStageWidget = UI.Widget:Extend("HeroStageWidget")
function HeroStageWidget:Init(props)
    props = props or {}
    props.pointerEvents = "none"
    UI.Widget.Init(self, props)
    self.imgPath = props.imgPath
    if props.noGlow then self.glowColor = nil else self.glowColor = props.glowColor or C.gold end
    self.fallbackKind = props.fallbackKind or "avatar"
    self.locked = false
end
function HeroStageWidget:Render(nvg)
    local l = self:GetAbsoluteLayout()
    if l.w <= 4 or l.h <= 4 then return end
    local cx, cy = l.x + l.w * 0.5, l.y + l.h * 0.52
    local r = min(l.w, l.h) * 0.48
    if not self.locked and self.glowColor then
        nvgBeginPath(nvg); nvgCircle(nvg, cx, cy, r)
        nvgFillPaint(nvg, nvgRadialGradient(nvg, cx, cy, r * 0.15, r, col(self.glowColor, 0.42), col(self.glowColor, 0)))
        nvgFill(nvg)
    end
    if self.imgPath then
        local ok = Atlas.DrawContain(nvg, self.imgPath, l.x, l.y, l.w, l.h, self.locked and 0.25 or 1.0)
        if not ok then
            Icons.Draw(nvg, self.fallbackKind, cx, cy, min(l.w, l.h) * 0.72, Icons.time)
        end
    else
        Icons.Draw(nvg, self.fallbackKind, cx, cy, min(l.w, l.h) * 0.72, Icons.time)
    end
end
Components.HeroStage = HeroStageWidget

--- 显式翻页木栏（◀  1 / N  ▶）
function Components.PagerBar(opts)
    local btnH = opts.btnHeight or 34
    local pageLbl = UI.Label {
        text = "1 / 1", fontSize = 14, fontWeight = "bold",
        fontColor = opts.labelColor or C.ink, textAlign = "center", minWidth = 56,
    }
    local prevBtn = Components.GameButton { text = "上页", width = 66, height = btnH, fontSize = 14, onClick = opts.onPrev }
    local nextBtn = Components.GameButton { text = "下页", width = 66, height = btnH, fontSize = 14, onClick = opts.onNext }
    local row = UI.Row {
        width = "100%", height = opts.height or 38, alignItems = "center", justifyContent = "center", gap = opts.gap or 16,
        children = { prevBtn, pageLbl, nextBtn },
    }
    row.SetPage = function(self, cur, total)
        pageLbl:SetText(string.format("%d / %d", cur, max(1, total)))
        prevBtn:SetDisabled(cur <= 1)
        nextBtn:SetDisabled(cur >= total)
    end
    return row
end

return Components
