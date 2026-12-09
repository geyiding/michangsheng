-- ============================================================================
-- 炉火纯青：炼丹房（michangsheng）· 正式入口
--   · UrhoX / Lua 5.4 / urhox-libs/UI（Yoga + NanoVG）
--   · 接入 GameState、双端存档 StartupSync、Audio、AdService、dt 钳制
-- ============================================================================

local UI = require("urhox-libs/UI")
local Theme = require("ui/Theme")
local G = require("game/GameState")
local Save = require("game/Save")
local Audio = require("game/Audio")
local AdService = require("game/AdService")
local RoomView = require("render/RoomView")
local Hud = require("ui/Hud")
local TitleOverlay = require("ui/screens/TitleOverlay")

local CONFIG = {
    Title = "炉火纯青：炼丹房",
}

local scene_ = nil

function Start()
    graphics.windowTitle = CONFIG.Title
    ApplyPortraitOrientation()

    local fontRegular = "Fonts/MiSans-Regular.ttf"
    local fontBold = "Fonts/MiSans-Bold.ttf"
    if type(cache) ~= "nil" and cache.Exists and not cache:Exists(fontBold) then
        fontBold = fontRegular
    end
    UI.Init({
        theme = "default-dark",
        fonts = {
            { family = "sans", weights = {
                normal = fontRegular,
                bold = fontBold,
            } },
        },
        scale = UI.Scale.DEFAULT,
    })
    Theme.InitFonts(UI)

    G.Init()
    scene_ = RoomView { position = "absolute", left = 0, top = 0, width = "100%", height = "100%" }
    UI.SetRoot(Hud.Build(scene_))

    -- 启动双端对齐（无本地档且云失败时弹防覆盖确认）
    local localPeek = Save.PeekLocal()
    if localPeek then
        G.ApplyLoadedData(localPeek)
    end
    if Save.IsCloudAvailable() then
        if not localPeek then TitleOverlay.ShowChecking() end
        Save.StartupSync(function(res)
            TitleOverlay.HandleSyncResult(res)
        end)
    end
    Hud.CheckGuides()

    Audio.PlayBGM("room")

    SubscribeToEvent("Update", "HandleUpdate")
    SubscribeToEvent("ApplicationFocusChanged", "HandleFocusChanged")
    SubscribeToEvent("ExitRequested", "HandleExit")
end

function Stop()
    if G.state then
        Save.SaveLocal(G.ExportData())
    end
    Audio.SetPaused(true)
    UI.Shutdown()
end

function HandleFocusChanged(eventType, eventData)
    local active = true
    if eventData and eventData["Active"] then
        active = eventData["Active"]:GetBool()
    end
    if not active then
        Audio.SetPaused(true)
        if G.state then Save.SaveLocal(G.ExportData()) end
    else
        Audio.SetPaused(false)
    end
end

function HandleExit()
    if G.state then Save.SaveLocal(G.ExportData()) end
end

function HandleUpdate(eventType, eventData)
    local dt = math.min(math.max(eventData["TimeStep"]:GetFloat(), 0), 0.05)
    Audio.Tick(dt)
    AdService.Update(dt)
    G.Update(dt)
    if scene_ then scene_:Tick(dt) end
    Hud.Tick(dt)
end

function ApplyPortraitOrientation()
    if not common or not common.setDeviceOrientation then return end
    common.setDeviceOrientation({
        value = "portrait",
        onSuccess = function() end,
        onError = function() end,
    })
end
