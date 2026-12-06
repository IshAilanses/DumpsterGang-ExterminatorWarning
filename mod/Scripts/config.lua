-- DGExterminatorWarning 配置
-- 改完保存，重开游戏生效（UE4SS 只在启动时读一次）

return {
    enabled              = true,

    -- 前摇：攻击动画减速持续的秒数（0 = 关闭前摇，只留提示）
    windup_seconds       = 1.05,

    -- 前摇倍率：0.05 = 灭杀员时间流速压到 5%（越小越慢）
    windup_speed         = 0.05,

    -- 同一次攻击的连发去重（秒），防止一条链上多个 hook 重复刷屏
    warn_cooldown_seconds = 2.5,

    -- 提示文字
    message_text         = "灭杀员要打你了！",

    -- 中央大字显示时长（秒）
    message_lifetime     = 2.0,

    -- 是否用屏幕中央大字（false 则退回左上角 HUD 消息）
    big_text             = true,

    -- 提示音
    play_sound           = true,
    sound_path           = "/Game/Sounds/temp/UI/sfx_UI_LastPlayerLeftAlert_Cue.sfx_UI_LastPlayerLeftAlert_Cue",

    -- 前摇实现方式：把攻击动画播放速率压到极低再恢复
    freeze_animation     = true,

    -- 最多同时挂几个 hook（1 = 只挂最关键的一条）
    max_hooks            = 4,
    hook_retry_ms        = 2000,
    hook_retry_limit     = 30,

    -- 兜底轮询：定时检查灭杀员"正在攻击"状态跳变
    poll_fallback        = true,
    poll_interval_ms     = 700,

    -- 测试键：进游戏后按一下就会弹提示（验证 UI/音效通路）
    test_key             = "F9",

    -- 调试日志
    debug = false,
}
