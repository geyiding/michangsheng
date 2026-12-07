-- ============================================================================
-- Audio：UrhoX 音频管理（首次触摸解锁、50ms SFX 节流、切后台暂停、独立开关）
-- ============================================================================

local Audio = {
    unlocked = false,
    bgmEnabled = true,
    sfxEnabled = true,
    paused = false,
    currentBgm = nil,
    bgmNode = nil,
    bgmSource = nil,
    sfxSource = nil,
    lastPlay = {},
    time = 0,
    SFX_COOLDOWN = 0.05,
}

local SFX_FILES = {
    click        = "audio/sfx_click.wav",
    ding         = "audio/sfx_ding.wav",
    bellows      = "audio/sfx_bellows.wav",
    fire         = "audio/sfx_fire.wav",
    success      = "audio/sfx_success.wav",
    fail         = "audio/sfx_fail.wav",
    thunder      = "audio/sfx_thunder.wav",
    cat          = "audio/sfx_cat.wav",
    breakthrough = "audio/sfx_breakthrough.wav",
}

local BGM_FILES = {
    room   = "audio/bgm_room.wav",
    garden = "audio/bgm_garden.wav",
    travel = "audio/bgm_travel.wav",
}

local function engineReady()
    return type(audio) ~= "nil" and type(cache) ~= "nil" and type(Sound) ~= "nil"
end

function Audio.Unlock()
    if Audio.unlocked then return end
    Audio.unlocked = true
    if Audio.currentBgm and Audio.bgmEnabled and not Audio.paused then
        Audio.PlayBGM(Audio.currentBgm, true)
    end
end

function Audio.SetPrefs(bgm, sfx)
    Audio.bgmEnabled = bgm ~= false
    Audio.sfxEnabled = sfx ~= false
    if not engineReady() then return end
    pcall(function()
        if Audio.bgmSource then
            Audio.bgmSource:SetGain(Audio.bgmEnabled and not Audio.paused and 0.35 or 0.0)
        end
    end)
    if Audio.bgmEnabled and Audio.unlocked and Audio.currentBgm and not Audio.paused then
        Audio.PlayBGM(Audio.currentBgm, false)
    elseif not Audio.bgmEnabled and Audio.bgmSource then
        pcall(function() Audio.bgmSource:Stop() end)
    end
end

function Audio.PlayBGM(kind, force)
    local file = BGM_FILES[kind] or BGM_FILES.room
    if not force and Audio.currentBgm == kind and Audio.bgmSource then
        return
    end
    Audio.currentBgm = kind
    if not Audio.unlocked or not Audio.bgmEnabled or Audio.paused or not engineReady() then
        return
    end
    pcall(function()
        if not Audio.bgmNode then
            local sc = Scene()
            Audio.bgmNode = sc:CreateChild("BgmNode")
            Audio.bgmSource = Audio.bgmNode:CreateComponent("SoundSource")
            Audio.sfxSource = Audio.bgmNode:CreateComponent("SoundSource")
        end
        local snd = cache:GetResource("Sound", file)
        if snd then
            snd:SetLooped(true)
            Audio.bgmSource:SetGain(0.35)
            Audio.bgmSource:Play(snd)
        end
    end)
end

function Audio.PlaySFX(kind)
    if not Audio.sfxEnabled or Audio.paused then return false end
    local now = Audio.time
    local prev = Audio.lastPlay[kind]
    if prev and (now - prev) < Audio.SFX_COOLDOWN then
        return false
    end
    Audio.lastPlay[kind] = now
    if not Audio.unlocked or not engineReady() then return true end
    local file = SFX_FILES[kind]
    if not file then return false end
    pcall(function()
        if not Audio.sfxSource then
            local sc = Scene()
            Audio.bgmNode = Audio.bgmNode or sc:CreateChild("BgmNode")
            Audio.sfxSource = Audio.bgmNode:CreateComponent("SoundSource")
        end
        local snd = cache:GetResource("Sound", file)
        if snd then
            snd:SetLooped(false)
            Audio.sfxSource:SetGain(0.65)
            Audio.sfxSource:Play(snd)
        end
    end)
    return true
end

function Audio.SetPaused(paused)
    Audio.paused = paused == true
    if not engineReady() then return end
    pcall(function()
        if Audio.bgmSource then
            Audio.bgmSource:SetGain((not Audio.paused and Audio.bgmEnabled) and 0.35 or 0.0)
        end
    end)
end

function Audio.Tick(dt)
    Audio.time = Audio.time + math.min(math.max(dt or 0, 0), 0.05)
end

return Audio
