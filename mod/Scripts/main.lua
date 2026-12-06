--[[
    DGExterminatorWarning
    灭杀员（Exterminator）攻击/踢飞浣熊前，先给玩家一个明显提示 + 前摇。

    实现方式：UE4SS Lua，运行期挂钩（hook）BP_Exterminator_C 上的攻击相关 UFunction，
    命中时弹出屏幕中央警示文字 + 播放警示音 + 把攻击动画瞬间减速（前摇）。
    不改游戏原文件，不写 pak，纯运行期注入。
]]

-- 读配置：优先同目录 config.lua，读不到就用内置默认值（保证脚本不会因此挂掉）
local DEFAULTS = {
    enabled = true,
    windup_seconds = 0.85,
    warn_cooldown_seconds = 2.5,
    message_text = "灭杀员要打你了！",
    message_lifetime = 2.0,
    big_text = true,
    play_sound = true,
    sound_path = "/Game/Sounds/temp/UI/sfx_UI_LastPlayerLeftAlert_Cue.sfx_UI_LastPlayerLeftAlert_Cue",
    freeze_animation = true,
    max_hooks = 4,
    hook_retry_ms = 2000,
    hook_retry_limit = 30,
    poll_fallback = true,
    poll_interval_ms = 700,
    test_key = "F9",
    debug = false,
}

local cfg = DEFAULTS
do
    local ok, loaded = pcall(require, "config")
    if ok and type(loaded) == "table" then
        local merged = {}
        for k, v in pairs(DEFAULTS) do merged[k] = v end
        for k, v in pairs(loaded) do merged[k] = v end
        cfg = merged
    else
        local ok2, loaded2 = pcall(dofile, "Mods/DGExterminatorWarning/Scripts/config.lua")
        if ok2 and type(loaded2) == "table" then
            local merged = {}
            for k, v in pairs(DEFAULTS) do merged[k] = v end
            for k, v in pairs(loaded2) do merged[k] = v end
            cfg = merged
        else
            print("[DGExterminatorWarning] config.lua not loaded, using defaults\n")
        end
    end
end

local function out(msg)
    print("[DGExterminatorWarning] " .. tostring(msg) .. "\n")
end

local function dbg(msg)
    if cfg.debug then out(msg) end
end

-- ---------------------------------------------------------------- helpers

local function collect(cls, count)
    local ok, r = pcall(function()
        return FindObjects(count, cls, "", "", 0, false)
    end)
    if ok and type(r) == "table" and #r > 0 then return r end
    ok, r = pcall(function() return FindObjects(count, cls) end)
    if ok and type(r) == "table" and #r > 0 then return r end
    ok, r = pcall(function()
        local one = FindFirstOf(cls)
        if one then return { one } end
        return {}
    end)
    if ok then return r end
    return {}
end

local function engine()
    for _, cls in ipairs({ "GameEngine", "Engine" }) do
        local ok, e = pcall(function() return FindFirstOf(cls) end)
        if ok and e then return e end
    end
    return nil
end

-- 屏幕中央大字，最醒目的一条通路
local function bigText(text, seconds)
    if not cfg.big_text then return false end
    local e = engine()
    if not e then return false end
    local ok = pcall(function()
        e:AddOnScreenDebugMessage(-1, seconds or cfg.message_lifetime,
            { R = 255, G = 40, B = 40, A = 255 }, text, true, { X = 2.0, Y = 2.0 })
    end)
    if ok then return true end
    -- 兼容 float 颜色 + 默认字号
    ok = pcall(function()
        e:AddOnScreenDebugMessage(-1, seconds or cfg.message_lifetime,
            { R = 1.0, G = 0.15, B = 0.15, A = 1.0 }, text)
    end)
    return ok
end

-- 每个玩家控制器的 HUD 消息（兜底，单人房一般也能看到）
local function hudText(text)
    local sent = false
    for _, pc in ipairs(collect("PlayerController", 8)) do
        pcall(function()
            pc:ClientMessage(text, "DGWarning", cfg.message_lifetime, "", true)
        end)
        sent = true
    end
    return sent
end

local function pushMessage(text)
    if bigText(text, cfg.message_lifetime) then return true end
    return hudText(text)
end

local function playWarningSound()
    if not cfg.play_sound then return end
    local ok = pcall(function()
        local gs = StaticFindObject("/Script/Engine.Default__GameplayStatics")
        local pc = FindFirstOf("PlayerController")
        gs:PlaySound2D(pc, cfg.sound_path, 1.0, 1.0, 0.0)
    end)
    if not ok then
        pcall(function()
            local gs = StaticFindObject("/Script/Engine.Default__GameplayStatics")
            gs:PlaySound2D(nil, cfg.sound_path, 1.0, 1.0, 0.0)
        end)
    end
end

-- 前摇：把灭杀员的动画播放速率压下去，攻击动作会明显变慢，玩家能躲
local function applyWindup(self)
    if not cfg.freeze_animation then return end
    if cfg.windup_seconds <= 0 then return end

    local ok = pcall(function()
        local mesh = self.Mesh or self:GetComponentByClass(StaticFindObject("/Script/Engine.SkeletalMeshComponent"))
        if not mesh then return end
        local prev = mesh:GetPlayRate()
        if prev == nil or prev <= 0 then prev = 1.0 end
        mesh:SetPlayRate(0.15)
        ExecuteWithDelay(math.floor(cfg.windup_seconds * 1000), function()
            pcall(function() mesh:SetPlayRate(prev) end)
        end)
    end)
    if not ok then dbg("windup via mesh failed") end
end

-- ---------------------------------------------------------------- warning

local lastWarn = {}     -- key -> os.clock()
local lastWarnAny = 0

local function shouldWarn(key)
    local now = os.clock()
    if cfg.warn_cooldown_seconds > 0 and (now - lastWarnAny) < cfg.warn_cooldown_seconds then
        return false
    end
    local prev = lastWarn[key]
    if prev and (now - prev) < cfg.warn_cooldown_seconds then return false end
    lastWarn[key] = now
    lastWarnAny = now
    return true
end

local function triggerWarning(self, source)
    local key = "global"
    pcall(function() key = self:GetFullName() end)
    if not shouldWarn(key) then return end

    out(string.format("WARNING fired (%s)", tostring(source)))
    pushMessage(cfg.message_text)
    playWarningSound()
    applyWindup(self)
end

-- ---------------------------------------------------------------- hooks

local function noopCallback() end

-- 覆盖"抬手 → 判定 → 命中"整条链，任一环命中都能提醒
local HOOK_CANDIDATES = {
    { name = "MC_PlayAttackMontageOnClients", note = "attack montage multicast to clients" },
    { name = "Server_AttemptToAttackRaccoon", note = "server-side attack request" },
    { name = "AttemptToAttackRaccoon_Int", note = "attack attempt entry" },
    { name = "ExterminatorDamageTrace_Int", note = "damage trace before hit" },
    { name = "HandleExterminatorDamageTrace", note = "damage handling" },
}

local CLASS_PATH = "/Game/BP/Characters/BP_Exterminator.BP_Exterminator_C"

local registered = 0
local attempts = 0
local hookSet = {}

local function onAttackHook(self, p1, p2, p3, p4)
    pcall(function()
        triggerWarning(self, p1 or "hook")
    end)
end

local function tryRegisterHooks()
    attempts = attempts + 1
    for _, cand in ipairs(HOOK_CANDIDATES) do
        if registered >= cfg.max_hooks then return true end
        if not hookSet[cand.name] then
            local full = CLASS_PATH .. ":" .. cand.name
            local ok, id = pcall(function()
                return RegisterHook(full, onAttackHook, noopCallback)
            end)
            if ok and id then
                hookSet[cand.name] = id
                registered = registered + 1
                out(string.format("hook OK -> %s (id %s)  %s", cand.name, tostring(id), cand.note))
            else
                if attempts == 1 or attempts % 15 == 0 then
                    dbg(string.format("hook not ready -> %s", cand.name))
                end
            end
        end
    end
    return registered >= cfg.max_hooks
end

if cfg.enabled then
    out(string.format("loaded. windup=%.2fs cooldown=%.1fs hooks<=%d",
        cfg.windup_seconds, cfg.warn_cooldown_seconds, cfg.max_hooks))

    if tryRegisterHooks() then
        out("all hooks registered immediately")
    else
        local tries = 0
        local limit = cfg.hook_retry_limit
        LoopAsync(cfg.hook_retry_ms, function()
            tries = tries + 1
            local done = tryRegisterHooks()
            if done or tries >= limit then
                if not done then
                    out(string.format("stopped retrying after %d tries, %d hook(s) live", tries, registered))
                end
                return true
            end
            return false
        end)
    end

    -- 兜底：定时器轮询场上所有灭杀员，发现攻击状态跳变也提醒
    if cfg.poll_fallback then
        local last = {}
        LoopAsync(cfg.poll_interval_ms, function()
            local ok = pcall(function()
                for _, ext in ipairs(collect("BP_Exterminator_C", 16)) do
                    local key = ext:GetFullName()
                    local v = nil
                    pcall(function() v = ext.ExterminatorIsAttackAttached end)
                    if v ~= nil then
                        local old = last[key]
                        if old ~= nil and old ~= v and v == true then
                            triggerWarning(ext, "poll")
                        end
                        last[key] = v
                    end
                end
            end)
            if not ok then dbg("poll failed") end
            return false
        end)
    end

    if cfg.test_key and cfg.test_key ~= "" then
        pcall(function()
            RegisterKeyBind(Key[cfg.test_key], function()
                ExecuteInGameThread(function()
                    out("test key pressed")
                    pushMessage(cfg.message_text)
                    playWarningSound()
                end)
            end)
            out("test key bound: " .. cfg.test_key)
        end)
    end
end
