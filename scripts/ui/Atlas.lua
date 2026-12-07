-- ============================================================================
-- Atlas：NanoVG 贴图加载与安全缓存（自动兼容引擎运行与纯 Lua 测试桩）
-- ============================================================================

local Atlas = {
    cache = {},   -- [path] = nvgImgId or false
    logged = {},
}

local function fileExists(relPath)
    if type(fileSystem) ~= "nil" and fileSystem.FileExists then
        if fileSystem:FileExists("assets/" .. relPath) then return "assets/" .. relPath end
        if fileSystem:FileExists(relPath) then return relPath end
    end
    if type(io) == "table" and io.open then
        local f = io.open("assets/" .. relPath, "rb")
        if f then f:close(); return "assets/" .. relPath end
        local f2 = io.open(relPath, "rb")
        if f2 then f2:close(); return relPath end
    end
    return nil
end

--- 加载或读取缓存的 NanoVG 图像句柄（未找到或桩环境返回 nil）
function Atlas.Get(nvg, relPath)
    if not nvg or not relPath or relPath == "" then return nil end
    local v = Atlas.cache[relPath]
    if v ~= nil then return v or nil end
    if type(_G.nvgCreateImage) ~= "function" then
        Atlas.cache[relPath] = false
        return nil
    end
    -- UrhoX 引擎以 assets/ 为资源根路径，或回退带 assets/ 前缀
    local candidates = { relPath, "assets/" .. relPath }
    local id = 0
    for _, p in ipairs(candidates) do
        local ok, res = pcall(_G.nvgCreateImage, nvg, p, 0)
        if ok and type(res) == "number" and res > 0 then
            id = res
            break
        end
    end
    if id > 0 then
        Atlas.cache[relPath] = id
        return id
    end
    Atlas.cache[relPath] = false
    return nil
end

--- 判断是否可用背景/贴图资源（UI.Panel 的 backgroundImage 路径规则：不带 assets/）
function Atlas.ResolveUIPath(relPath)
    if not relPath then return nil end
    if fileExists(relPath) then return relPath end
    return nil
end

--- 在矩形内保持比例居中绘制贴图（alpha 默认 1，可选暗影剪影 tint）
function Atlas.DrawContain(nvg, relPath, x, y, w, h, alpha)
    local id = Atlas.Get(nvg, relPath)
    if not id or type(_G.nvgImageSize) ~= "function" or type(_G.nvgImagePattern) ~= "function" then
        return false
    end
    local iw, ih = _G.nvgImageSize(nvg, id)
    if not iw or iw <= 0 or not ih or ih <= 0 then return false end
    local s = math.min(w / iw, h / ih)
    local dw, dh = iw * s, ih * s
    local dx, dy = x + (w - dw) * 0.5, y + (h - dh) * 0.5
    local paint = _G.nvgImagePattern(nvg, dx, dy, dw, dh, 0, id, alpha or 1.0)
    nvgBeginPath(nvg)
    nvgRect(nvg, dx, dy, dw, dh)
    nvgFillPaint(nvg, paint)
    nvgFill(nvg)
    return true
end

--- 铺满矩形绘制背景图（Cover 模式）
function Atlas.DrawCover(nvg, relPath, x, y, w, h, alpha)
    local id = Atlas.Get(nvg, relPath)
    if not id or type(_G.nvgImageSize) ~= "function" or type(_G.nvgImagePattern) ~= "function" then
        return false
    end
    local iw, ih = _G.nvgImageSize(nvg, id)
    if not iw or iw <= 0 or not ih or ih <= 0 then return false end
    local s = math.max(w / iw, h / ih)
    local dw, dh = iw * s, ih * s
    local dx, dy = x + (w - dw) * 0.5, y + (h - dh) * 0.5
    nvgSave(nvg)
    nvgIntersectScissor(nvg, x, y, w, h)
    local paint = _G.nvgImagePattern(nvg, dx, dy, dw, dh, 0, id, alpha or 1.0)
    nvgBeginPath(nvg)
    nvgRect(nvg, dx, dy, dw, dh)
    nvgFillPaint(nvg, paint)
    nvgFill(nvg)
    nvgRestore(nvg)
    return true
end

function Atlas.HerbImg(herbId) return "image/herb/" .. herbId .. ".png" end
function Atlas.PillImg(pillId) return "image/pill/" .. pillId .. ".png" end
function Atlas.MatImg(matId)   return "image/mat/" .. matId .. ".png" end
function Atlas.AffixImg(id)    return "image/affix/" .. id .. ".png" end
function Atlas.PortraitImg(id) return "image/portrait/" .. id .. ".png" end
function Atlas.UiImg(name)     return "image/ui/" .. name .. ".png" end
function Atlas.KitImg(name)    return "image/ui_kit/" .. name .. ".png" end

return Atlas
