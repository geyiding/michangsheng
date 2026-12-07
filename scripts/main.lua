-- 觅长生 - 空项目入口
-- 竖屏（portrait），后续玩法从这里开始扩展

local UI = require("urhox-libs/UI")

local TITLE = "觅长生"

local uiRoot_ = nil

function Start()
    graphics.windowTitle = TITLE

    -- 手机端锁定竖屏；桌面/WASM 不支持时忽略错误
    common.setDeviceOrientation({
        value = "portrait",
        onError = function(err) end,
    })

    UI.Init({
        theme = "default-dark",
        fonts = {
            { family = "sans", weights = {
                normal = "Fonts/MiSans-Regular.ttf",
            } },
        },
        scale = UI.Scale.DEFAULT,
    })

    uiRoot_ = UI.Panel {
        id = "root",
        width = "100%",
        height = "100%",
        justifyContent = "center",
        alignItems = "center",
        backgroundColor = { 12, 14, 22, 255 },
        children = {
            UI.Label {
                text = TITLE,
                fontSize = 32,
                fontColor = { 235, 226, 200, 255 },
            },
            UI.Label {
                text = "空项目",
                marginTop = 12,
                fontSize = 13,
                fontColor = { 140, 150, 170, 200 },
            },
        },
    }

    UI.SetRoot(uiRoot_)

    print("[觅长生] 空项目启动成功（竖屏）")
end

function Stop()
    UI.Shutdown()
end
