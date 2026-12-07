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
    windup_seconds = 1.05,
    windup_speed = 0.15,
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

local function validObj(o)
    if not o then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    if ok then return v == true end
    return true
end

local function engine()
    local gets = {
        function() return FindFirstOf("GameEngine") end,
        function() return StaticFindObject("/Script/Engine.Default__GameEngine") end,
    }
    for _, f in ipairs(gets) do
        local ok, e = pcall(f)
        if ok and validObj(e) then return e end
    end
    return nil
end

local function getPC()
    local ok, pc = pcall(function() return FindFirstOf("PlayerController") end)
    if ok and validObj(pc) then return pc end
    for _, p in ipairs(collect("PlayerController", 4)) do
        if validObj(p) then return p end
    end
    return nil
end

-- 通路 1：GameEngine:AddOnScreenDebugMessage —— 屏幕中央、可放大字号
local function bigText(text, seconds)
    if not cfg.big_text then return false end
    local e = engine()
    if not e then dbg("no GameEngine") return false end
    local life = seconds or cfg.message_lifetime
    local ok, err = pcall(function()
        e:AddOnScreenDebugMessage(20251206, life,
            { R = 255, G = 40, B = 40, A = 255 }, text, true, { X = 3.0, Y = 3.0 })
    end)
    if ok then return true end
    dbg("AddOnScreenDebugMessage(scale) failed: " .. tostring(err))
    ok, err = pcall(function()
        e:AddOnScreenDebugMessage(20251206, life, { R = 255, G = 40, B = 40, A = 255 }, text)
    end)
    if ok then return true end
    dbg("AddOnScreenDebugMessage(plain) failed: " .. tostring(err))
    return false
end

-- 通路 2：KismetSystemLibrary:PrintString —— 蓝图 Print String 的底层
local function printString(text, seconds)
    local pc = getPC()
    if not pc then dbg("no PlayerController for PrintString") return false end
    local ksl = StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")
    if not validObj(ksl) then dbg("no KismetSystemLibrary CDO") return false end
    local ok, err = pcall(function()
        ksl:PrintString(pc, text, true, false,
            { R = 1.0, G = 0.1, B = 0.1, A = 1.0 }, seconds or cfg.message_lifetime, "DGWarning")
    end)
    if ok then return true end
    dbg("PrintString failed: " .. tostring(err))
    return false
end

-- 通路 3：PlayerController:ClientMessage —— 走游戏自己的 HUD 消息条
local function hudText(text)
    local pc = getPC()
    if not pc then dbg("no PlayerController for ClientMessage") return false end
    local tries = {
        function() pc:ClientMessage(text, "DGWarning", cfg.message_lifetime) end,
        function() pc:ClientMessage(text) end,
    }
    for i, f in ipairs(tries) do
        local ok, err = pcall(f)
        if ok then return true end
        dbg(string.format("ClientMessage try %d failed: %s", i, tostring(err)))
    end
    return false
end

-- 通路 4（唯一可用的）：创建游戏自带的警告 Widget 并塞自定义文字
-- UE4SS 4.0 + UE 5.8 下 AddOnScreenDebugMessage/PrintString 都拿不到可用实例，
-- ClientMessage 会锁死游戏线程，所以屏幕提示只能走 UMG。
-- 游戏大版本更新若挪动了 UI 资源，改这一行路径即可。
local WIDGET_PATH = "/Game/UI/_MAIN/UI_ExterminatorEnterWarning.UI_ExterminatorEnterWarning_C"

local function showWidget(text)
    local ubl = StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary")
    local cls = StaticFindObject(WIDGET_PATH)
    local pc = getPC()
    if not (ubl and cls and pc) then
        dbg("widget: missing ubl/cls/pc")
        return false
    end

    local ok, w = pcall(function() return ubl:Create(pc, cls, pc) end)
    if not (ok and w) then
        dbg("widget Create failed: " .. tostring(w))
        return false
    end

    if text and text ~= "" then
        local ktl = StaticFindObject("/Script/Engine.Default__KismetTextLibrary")
        if ktl then
            local ok2, ft = pcall(function() return ktl:Conv_StringToText(text) end)
            if ok2 and ft then
                pcall(function() w.AlertTextText = ft end)
            end
        end
    end

    pcall(function() w:SetVisibility(0) end)
    local ok3, err3 = pcall(function() w:AddToViewport(150) end)
    if not ok3 then
        dbg("AddToViewport failed: " .. tostring(err3))
        return false
    end

    ExecuteWithDelay(math.floor((cfg.message_lifetime or 2.0) * 1000), function()
        pcall(function() w:RemoveFromParent() end)
    end)
    return true
end

local function pushMessage(text)
    if showWidget(text) then return "widget" end
    return "none"
end

local function playWarningSound()
    -- PlaySound2D 需要 8 个参数且 ConcurrencySettings 不接受 CDO，暂时关闭
    if not cfg.play_sound then return end
    dbg("sound channel disabled in this build")
end

-- 前摇：把灭杀员的时间流速压下去，攻击动作会明显变慢，玩家能躲
-- 实测：hook 回调里的 self 是 AActor 但调不动 SetCustomTimeDilation，所以优先去场景里找真身
local function isLevelActor(o)
    if not o then return false end
    local nm = nil
    pcall(function() nm = o:GetFullName() end)
    if type(nm) ~= "string" then return false end
    return nm:find("/Game/", 1, true) ~= nil
end

local function findExterminator()
    local ok, list = pcall(function() return FindAllOf("BP_Exterminator_C") end)
    if ok and list then
        for _, v in pairs(list) do
            if isLevelActor(v) then return v end
        end
    end
    local ok2, one = pcall(function() return FindFirstOf("BP_Exterminator_C") end)
    if ok2 and one and isLevelActor(one) then return one end
    return nil
end

-- 两种写法都试：UFUNCTION 调用 / 直接写 UPROPERTY，哪个通就用哪个
--
-- 重入保护：连续两次攻击（或 F9 连按）时，第二次读到的 CustomTimeDilation
-- 已经是 0.05，若拿它当"原值"存回去，灭杀员就会永久卡在 0.05。
-- 所以按对象记住首次的原值 base，恢复时只认最后一次请求。
local savedBase = {}
local reqSeq = 0
local lastReqAt = {}

local function slowDown(t, ms, tag)
    if not t then return false end

    local key = nil
    pcall(function() key = t:GetFullName() end)
    if not key then key = tostring(t) end

    if savedBase[key] == nil then
        local b = 1.0
        pcall(function() b = t.CustomTimeDilation end)
        if type(b) ~= "number" then b = tonumber(b) end
        if b == nil or b <= 0 then b = 1.0 end
        savedBase[key] = b
    end
    local base = savedBase[key]
    reqSeq = reqSeq + 1
    local stamp = reqSeq

    local okM, errM = pcall(function() t:SetCustomTimeDilation(cfg.windup_speed) end)
    local how = "method"
    if not okM then
        local okP, errP = pcall(function() t.CustomTimeDilation = cfg.windup_speed end)
        if okP then
            how = "prop"
        else
            savedBase[key] = nil
            lastReqAt[key] = nil
            out("windup: slowDown failed  method=" .. tostring(errM) .. "  prop=" .. tostring(errP))
            return false
        end
    end

    lastReqAt[key] = stamp
    out(string.format("windup[%s/%s]: base=%.2f cur->%.2f for %d ms", tag, how, base, cfg.windup_speed, ms))

    ExecuteWithDelay(ms, function()
        pcall(function()
            -- 只有最后一次请求才负责恢复，避免被后一次覆盖成 0.05
            if lastReqAt[key] ~= stamp then return end
            if not (t and t:IsValid()) then
                savedBase[key] = nil
                lastReqAt[key] = nil
                return
            end
            local okR = pcall(function() t:SetCustomTimeDilation(base) end)
            if not okR then pcall(function() t.CustomTimeDilation = base end) end
            savedBase[key] = nil
            lastReqAt[key] = nil
            out(string.format("windup restore: back to %.2f", base))
        end)
    end)
    return true
end

local function meshFallback(t, ms)
    pcall(function()
        local mesh = t.Mesh
        if not mesh then
            mesh = t:GetComponentByClass(StaticFindObject("/Script/Engine.SkeletalMeshComponent"))
        end
        if not mesh then
            out("windup: no skeletal mesh either")
            return
        end
        local prev = 1.0
        pcall(function() prev = mesh:GetPlayRate() end)
        if prev == nil or prev <= 0 then prev = 1.0 end
        mesh:SetPlayRate(cfg.windup_speed)
        out(string.format("windup[mesh]: %.2f -> %.2f for %d ms", prev, cfg.windup_speed, ms))
        ExecuteWithDelay(ms, function()
            pcall(function() mesh:SetPlayRate(prev) end)
        end)
    end)
end

local function applyWindup(self)
    if not cfg.freeze_animation then return end
    if cfg.windup_seconds <= 0 then return end

    local ms = math.floor(cfg.windup_seconds * 1000)

    -- 1) 场景里的真灭杀员最可靠
    local ext = findExterminator()
    if ext and slowDown(ext, ms, "found") then return end

    -- 2) 退回 hook 给的对象（必须是关卡里的真实例，否则只是空壳）
    if self and isLevelActor(self) and slowDown(self, ms, "hook") then return end

    -- 3) 最后退回骨骼网格播放速率
    if ext then
        meshFallback(ext, ms)
    elseif self and isLevelActor(self) then
        meshFallback(self, ms)
    else
        out("windup: no BP_Exterminator_C in current level")
    end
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
    out(string.format("loaded. windup=%.2fs at %.2fx cooldown=%.1fs hooks<=%d",
        cfg.windup_seconds, cfg.windup_speed, cfg.warn_cooldown_seconds, cfg.max_hooks))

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
                    local ch = pushMessage(cfg.message_text)
                    out("message channel: " .. tostring(ch))
                    playWarningSound()
                    -- 顺便验证前摇：关卡里如果有灭杀员，就减速它
                    local ext = findExterminator()
                    if ext then
                        local nm = tostring(ext)
                        pcall(function() nm = ext:GetFullName() or nm end)
                        out("test windup on " .. tostring(nm))
                        local okA, errA = pcall(function() applyWindup(ext) end)
                        if not okA then out("test windup failed: " .. tostring(errA)) end
                    else
                        out("test windup: no Exterminator in this level")
                    end
                end)
            end)
            out("test key bound: " .. cfg.test_key)
        end)
    end
end
