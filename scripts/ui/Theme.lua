-- ============================================================================
-- Theme：「宣纸丹房」配色与字体（所有界面与场景绘制共用）
--   取色参照：暖米宣纸地 + 朱红/赭红木作 + 青铜绿鼎 + 金线点缀
-- ============================================================================

local Theme = {}

-- 基础色（{r, g, b, a}，UI 控件直接用；NanoVG 用 Theme.nvg(...) 转）
Theme.C = {
    paper      = { 246, 240, 228, 255 },   -- 宣纸底
    paperDeep  = { 236, 226, 206, 255 },
    paperCard  = { 251, 247, 238, 242 },   -- 卡片（略透）
    ink        = { 58, 40, 30, 255 },      -- 正文墨色
    inkSoft    = { 120, 98, 80, 255 },     -- 次要文字
    inkFaint   = { 160, 142, 122, 255 },   -- 辅助文字
    wood       = { 122, 52, 34, 255 },     -- 赭红木
    woodDark   = { 84, 36, 26, 255 },
    woodLight  = { 166, 92, 58, 255 },
    cinnabar   = { 170, 52, 40, 255 },     -- 朱砂（主按钮 / 印章）
    cinnabarHi = { 196, 72, 54, 255 },
    cinnabarLo = { 132, 36, 28, 255 },
    gold       = { 226, 184, 102, 255 },   -- 金线
    goldSoft   = { 240, 214, 150, 255 },
    bronze     = { 63, 125, 107, 255 },    -- 青铜绿
    jade       = { 207, 227, 210, 255 },
    good       = { 86, 140, 78, 255 },     -- 增益
    bad        = { 186, 58, 44, 255 },     -- 损失
    navBg      = { 92, 42, 30, 248 },
    overlay    = { 40, 26, 18, 118 },      -- 弹窗遮罩（≈46% 不透明，场景仍清晰）
    white      = { 255, 255, 255, 255 },
    transparent = { 0, 0, 0, 0 },
}

Theme.FONT = "sans"
Theme.FONT_BOLD = "sans"

--- UI.Init 之后调用：取主题注册的字体名（NanoVG 自绘文字要用）
function Theme.InitFonts(UI)
    if UI and UI.Theme and UI.Theme.FontFace then
        local ok, f = pcall(UI.Theme.FontFace, "sans", "normal")
        if ok and f then Theme.FONT = f end
        local ok2, fb = pcall(UI.Theme.FontFace, "sans", "bold")
        if ok2 and fb then Theme.FONT_BOLD = fb end
    end
end

-- 不带 alphaMul 的颜色按表缓存（颜色表全部是只读常量），绘制时不重复创建
local nvgCache = setmetatable({}, { __mode = "k" })

--- {r,g,b,a} → NVGcolor（a 可被 alphaMul 缩放）
function Theme.nvg(c, alphaMul)
    if not alphaMul then
        local v = nvgCache[c]
        if v then return v end
        v = nvgRGBA(c[1], c[2], c[3], c[4] or 255)
        nvgCache[c] = v
        return v
    end
    local a = c[4] or 255
    if alphaMul then a = a * alphaMul end
    if a < 0 then a = 0 elseif a > 255 then a = 255 end
    return nvgRGBA(c[1], c[2], c[3], math.floor(a))
end

--- 明暗：k < 1 变暗，k > 1 变亮（向白插值）
function Theme.shade(c, k)
    local r, g, b = c[1], c[2], c[3]
    if k <= 1 then
        return { math.floor(r * k), math.floor(g * k), math.floor(b * k), c[4] or 255 }
    end
    local t = math.min(1, k - 1)
    return { math.floor(r + (255 - r) * t), math.floor(g + (255 - g) * t), math.floor(b + (255 - b) * t), c[4] or 255 }
end

--- 大数字紧凑显示（≥10万 显示“12.5万”，≥1亿 显示“1.2亿”）
function Theme.FormatNum(n)
    n = math.floor(n or 0)
    if n >= 100000000 then return string.format("%.1f亿", n / 100000000) end
    if n >= 100000 then return string.format("%.1f万", n / 10000) end
    local s = tostring(n)
    local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    if out:sub(1, 1) == "," then out = out:sub(2) end
    return out
end

return Theme
