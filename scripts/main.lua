-- ============================================================================
-- 炉火纯青（暂定名）· 主界面 Demo
--   中式修仙炼丹模拟：九宫丹鼎配伍（君臣佐使 + 五行生克 + 寒热调和）→ 火候 → 出丹 → 集丹录
--   本 Demo 只做「丹房主界面」：等距丹房场景（NanoVG 程序化绘制）+ HUD + 开炉/收丹闭环
--   完整玩法方案见 docs/设计方案.md；美术规范与出图提示词见 docs/美术风格与提示词.md
-- ============================================================================

local UI = require("urhox-libs/UI")
local Theme = require("ui/Theme")
local D = require("game/DemoState")
local RoomView = require("render/RoomView")
local Hud = require("ui/Hud")

local CONFIG = {
    Title = "炉火纯青",
}

---@type Widget|nil
local scene_ = nil

-- ============================================================================
-- 生命周期
-- ============================================================================

function Start()
    graphics.windowTitle = CONFIG.Title
    ApplyPortraitOrientation()
    print("[main] 屏幕 " .. graphics:GetWidth() .. "x" .. graphics:GetHeight())

    UI.Init({
        theme = "default-dark",
        fonts = {
            { family = "sans", weights = {
                normal = "Fonts/MiSans-Regular.ttf",
                bold = "Fonts/MiSans-Bold.ttf",
            } },
        },
        scale = UI.Scale.DEFAULT,
    })
    Theme.InitFonts(UI)

    D.Init()
    scene_ = RoomView { position = "absolute", left = 0, top = 0, width = "100%", height = "100%" }
    UI.SetRoot(Hud.Build(scene_))

    SubscribeToEvent("Update", "HandleUpdate")
    print("[main] === Game Started: " .. CONFIG.Title .. " ===")
end

function Stop()
    UI.Shutdown()
end

function HandleUpdate(eventType, eventData)
    -- 切后台回来时单帧 dt 可能很大，钳制住（炼制计时、粒子都按 dt 走）
    local dt = math.min(eventData["TimeStep"]:GetFloat(), 0.05)
    D.Update(dt)
    if scene_ then scene_:Tick(dt) end
    Hud.Tick(dt)
end

-- ============================================================================
-- 初始化
-- ============================================================================

--- 手机端锁定竖屏；桌面 / WASM 不支持时忽略
function ApplyPortraitOrientation()
    if not common or not common.setDeviceOrientation then
        return
    end
    common.setDeviceOrientation({
        value = "portrait",
        onSuccess = function()
            print("[main] portrait orientation accepted")
        end,
        onError = function(err)
            print("[main] portrait orientation unsupported: " .. tostring(err and err.errMsg))
        end,
    })
end
