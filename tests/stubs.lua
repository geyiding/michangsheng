-- ============================================================================
-- 纯 Lua 测试桩：NanoVG（严格参数检查）+ urhox-libs/UI（最小控件树）+ 引擎全局
--   严格模式：nvg 调用收到 nil / NaN / inf / 非整数颜色分量立即报错；Save/Restore 必须配平
--             UI 颜色属性必须是 4 个 0~255 整数；Label 文本必须是字符串；字号 ≥ 12
-- ============================================================================

local Stubs = { calls = 0, saveDepth = 0 }

local function fail(msg) error(msg, 3) end

local function checkNum(fname, i, v)
    if type(v) ~= "number" then fail(string.format("%s: 第 %d 个参数应为数字，实际 %s", fname, i, type(v))) end
    if v ~= v or v == math.huge or v == -math.huge then fail(string.format("%s: 第 %d 个参数是 NaN/inf", fname, i)) end
end
local function ctx(fname, vg) if vg == nil then fail(fname .. ": nvg 上下文是 nil") end end

-- ---------------------------------------------------------------------------
-- NanoVG
-- ---------------------------------------------------------------------------
local SIG = {
    nvgBeginPath = 0, nvgClosePath = 0, nvgFill = 0, nvgStroke = 0, nvgResetScissor = 0,
    nvgMoveTo = 2, nvgLineTo = 2, nvgQuadTo = 4, nvgBezierTo = 6,
    nvgRect = 4, nvgRoundedRect = 5, nvgCircle = 3, nvgEllipse = 4, nvgArc = 6,
    nvgStrokeWidth = 1, nvgTranslate = 2, nvgRotate = 1, nvgScale = 2, nvgScissor = 4, nvgIntersectScissor = 4,
    nvgGlobalAlpha = 1, nvgFontSize = 1, nvgTextAlign = 1, nvgTransform = 6,
}
for name, n in pairs(SIG) do
    _G[name] = function(vg, ...)
        ctx(name, vg)
        for i = 1, n do checkNum(name, i, (select(i, ...))) end
        Stubs.calls = Stubs.calls + 1
    end
end
function nvgSave(vg) ctx("nvgSave", vg); Stubs.saveDepth = Stubs.saveDepth + 1 end
function nvgRestore(vg)
    ctx("nvgRestore", vg)
    Stubs.saveDepth = Stubs.saveDepth - 1
    if Stubs.saveDepth < 0 then fail("nvgRestore 多于 nvgSave") end
end
function nvgRGBA(r, g, b, a)
    local t = { r, g, b, a }
    for i = 1, 4 do
        checkNum("nvgRGBA", i, t[i])
        if t[i] < 0 or t[i] > 255 or math.floor(t[i]) ~= t[i] then
            fail("nvgRGBA: 分量越界或非整数: " .. tostring(t[i]))
        end
    end
    return { __nvgColor = true }
end
local function isColor(c) return type(c) == "table" and c.__nvgColor end
local function isPaint(p) return type(p) == "table" and p.__nvgPaint end
function nvgFillColor(vg, c) ctx("nvgFillColor", vg); if not isColor(c) then fail("nvgFillColor: 不是颜色") end end
function nvgStrokeColor(vg, c) ctx("nvgStrokeColor", vg); if not isColor(c) then fail("nvgStrokeColor: 不是颜色") end end
function nvgFillPaint(vg, p) ctx("nvgFillPaint", vg); if not isPaint(p) then fail("nvgFillPaint: 不是 paint") end end
local function gradient(name, n)
    return function(vg, ...)
        ctx(name, vg)
        local a = { ... }
        for i = 1, n do checkNum(name, i, a[i]) end
        if not isColor(a[n + 1]) or not isColor(a[n + 2]) then fail(name .. ": 需要两个颜色") end
        return { __nvgPaint = true }
    end
end
nvgLinearGradient = gradient("nvgLinearGradient", 4)
nvgRadialGradient = gradient("nvgRadialGradient", 4)
nvgBoxGradient = gradient("nvgBoxGradient", 6)
function nvgFontFace(vg, f)
    ctx("nvgFontFace", vg)
    if type(f) ~= "string" then fail("nvgFontFace: 字体名必须是字符串") end
end
function nvgText(vg, x, y, s)
    ctx("nvgText", vg); checkNum("nvgText", 1, x); checkNum("nvgText", 2, y)
    if type(s) ~= "string" then fail("nvgText: 文本必须是字符串，实际 " .. type(s)) end
    Stubs.calls = Stubs.calls + 1
end
NVG_ALIGN_LEFT, NVG_ALIGN_CENTER, NVG_ALIGN_RIGHT = 1, 2, 4
NVG_ALIGN_TOP, NVG_ALIGN_MIDDLE, NVG_ALIGN_BOTTOM, NVG_ALIGN_BASELINE = 8, 16, 32, 64
NVG_CW, NVG_CCW = 2, 1

-- ---------------------------------------------------------------------------
-- 引擎全局
-- ---------------------------------------------------------------------------
Stubs.screenW, Stubs.screenH = 390, 844
graphics = {
    windowTitle = "",
    GetWidth = function() return Stubs.screenW * 3 end,
    GetHeight = function() return Stubs.screenH * 3 end,
}
common = { setDeviceOrientation = function(opts)
    assert(opts.value == "portrait", "必须锁竖屏")
    if opts.onSuccess then opts.onSuccess() end
end }
Stubs.subscribed = {}
function SubscribeToEvent(ev, fn) Stubs.subscribed[ev] = fn end

-- ---------------------------------------------------------------------------
-- UI 库
-- ---------------------------------------------------------------------------
local function checkColorProp(owner, k, v)
    if type(v) == "string" then return end      -- "#RRGGBB" 也合法
    if type(v) ~= "table" then error(owner .. "." .. k .. " 颜色不是表: " .. tostring(v), 4) end
    for i = 1, 4 do
        local c = v[i]
        if type(c) ~= "number" or c < 0 or c > 255 or math.floor(c) ~= c then
            error(owner .. "." .. k .. " 颜色分量非法: " .. tostring(c), 4)
        end
    end
end
local function checkProps(owner, props)
    for k, v in pairs(props) do
        if type(k) == "string" and k:match("[Cc]olor$") then checkColorProp(owner, k, v) end
        if k == "textStroke" then checkColorProp(owner, "textStroke.color", v.color) end
    end
    if props.fontSize and props.fontSize < 12 then
        error(owner .. " 字号 " .. props.fontSize .. " 低于下限 12", 4)
    end
end

local Widget = {}
Widget.__index = Widget
Stubs.allWidgets = {}

local function construct(cls, props)
    local o = setmetatable({}, { __index = cls })
    o:Init(props or {})
    return o
end

function Widget:Extend(name)
    local cls = setmetatable({ __name = name }, { __index = self, __call = construct })
    return cls
end
function Widget:Init(props)
    checkProps(self.__name or "Widget", props)
    self.props = props
    self.children = {}
    self.visible = true
    for _, c in ipairs(props.children or {}) do self:AddChild(c) end
    Stubs.allWidgets[#Stubs.allWidgets + 1] = self
end
function Widget:AddChild(c)
    assert(type(c) == "table" and c.props, "AddChild: 不是控件")
    c.parent = self
    self.children[#self.children + 1] = c
end
function Widget:GetAbsoluteLayout() return self._layout or { x = 0, y = 0, w = 100, h = 40 } end
function Widget:SetVisible(b)
    assert(type(b) == "boolean", "SetVisible 需要布尔值")
    self.visible = b
end
function Widget:Show() self.visible = true end
function Widget:Hide() self.visible = false end
function Widget:IsVisible() return self.visible end
function Widget:SetStyle(t)
    assert(type(t) == "table", "SetStyle 需要表")
    checkProps(self.__name or "Widget", t)
    for k, v in pairs(t) do self.props[k] = v end
end
function Widget:SetText(s)
    if type(s) ~= "string" then error("SetText: 文本必须是字符串，实际 " .. type(s), 2) end
    self.props.text = s
    Stubs.setTextCalls = (Stubs.setTextCalls or 0) + 1
end
function Widget:GetText() return self.props.text or "" end
function Widget:ScrollToTop() end
function Widget:SetFontColor(c)
    checkColorProp(self.__name or "Label", "fontColor", c)
    self.props.fontColor = c
end
function Widget:EffectiveVisible()
    local w = self
    while w do
        if w.visible == false then return false end
        w = w.parent
    end
    return true
end
setmetatable(Widget, { __call = construct })

local function Kind(name, defaults)
    local cls = Widget:Extend(name)
    return function(props)
        props = props or {}
        for k, v in pairs(defaults or {}) do if props[k] == nil then props[k] = v end end
        return construct(cls, props)
    end
end

local UI = {
    Widget = Widget,
    Theme = { FontFace = function(family, weight) return family .. "-" .. (weight or "normal") end },
    Scale = { DEFAULT = function() return 1 end },
}
UI.Panel = Kind("Panel")
UI.Row = Kind("Row", { flexDirection = "row" })
UI.Column = Kind("Column", { flexDirection = "column" })
UI.ScrollView = Kind("ScrollView")
UI.SafeAreaView = Kind("SafeAreaView")
UI.SimpleGrid = Kind("SimpleGrid")
UI.TextField = Kind("TextField")
local LabelKind = Kind("Label")
UI.Label = function(props)
    assert(type(props.text) == "string", "Label.text 必须是字符串")
    return LabelKind(props)
end
UI.Spacer = function() return construct(Widget:Extend("Spacer"), { flexGrow = 1 }) end
UI.Init = function(cfg)
    assert(cfg.fonts and cfg.fonts[1].weights.normal, "UI.Init 缺字体")
    Stubs.uiInited = true
end
UI.SetRoot = function(r)
    Stubs.setRootCalls = (Stubs.setRootCalls or 0) + 1
    Stubs.root = r
end
UI.Shutdown = function() end
package.preload["urhox-libs/UI"] = function() return UI end
Stubs.UI = UI

-- ---------------------------------------------------------------------------
-- 假布局：按 props 的数值尺寸粗排（只为让 Render 有合理的矩形）
-- ---------------------------------------------------------------------------
function Stubs.Layout(root, W, H, stageRect)
    local function walk(w, x, y, pw, ph)
        local p = w.props
        local lw = type(p.width) == "number" and p.width or pw
        local lh = type(p.height) == "number" and p.height or ph
        if p.position == "absolute" and p.width == "100%" and p.height == "100%" then lw, lh = pw, ph end
        w._layout = { x = x, y = y, w = lw, h = lh }
        for _, c in ipairs(w.children) do walk(c, x + 2, y + 2, math.max(10, lw - 4), math.max(10, lh - 4)) end
    end
    walk(root, 0, 0, W, H)
    if stageRect then
        Stubs.stage._layout = { x = stageRect[1], y = stageRect[2], w = stageRect[3], h = stageRect[4] }
    end
end

--- 渲染所有可见的自定义控件；返回调用数
function Stubs.RenderAll(tag)
    local vg = {}
    local n0 = Stubs.calls
    for _, w in ipairs(Stubs.allWidgets) do
        if w.Render and w:EffectiveVisible() then
            Stubs.saveDepth = 0
            w:Render(vg)
            if Stubs.saveDepth ~= 0 then error(tag .. ": " .. tostring(w.__name) .. " 的 nvgSave/nvgRestore 不配平") end
        end
    end
    local n = Stubs.calls - n0
    print(string.format("  [%s] 绘制调用 %d", tag, n))
    return n
end

return Stubs
