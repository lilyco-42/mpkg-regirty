/**
 * 2026-11-25，Codex，M3.2/C80。绑定弹窗装配父页脚视图并处理组件缺席。
 * Telegram 一键登录 + 账户安全页绑定入口。
 *
 * 1. 登录页、访客社交栏与弹窗共用 PHP 入口的挑战交互。
 * 2. 账户安全页的 PHP 绑定行：接管二维码、状态更新和解绑交互。
 * 开发信息 2026-11-23，Codex，C80，挂载服务端登录挑战与账户绑定弹窗。
 * 2026-11-25，Codex，M3.2/C80。账户操作接入统一确认组件。
 * 2026-11-26，Codex，M3.2/C16/C80。账户行按当前绑定挑战的持久回执更新。
 * 2026-11-26，Codex，M3.2/C80。按账户视图生命周期回收绑定请求。
 * 2026-11-27，Codex，M3.2/C80。账户操作更新 PHP 提示节点。
 * 2026-11-28，Codex，M3.2/C80。账户状态沿用持久回执的 PHP 视图。
 * 2026-11-28，Codex，M3.2/C80。回读账户视图后恢复当前操作按钮的焦点。
 * 2026-11-28，Codex，M3.2/C80。将发起绑定的账户行交给确认弹窗管理。
 * 2026-11-28，Codex，M3.2/C80。登录及绑定弹窗使用共用二维码生命周期。
 * 2026-11-28，Codex，M3.2/C80。同步同页账户回执及局部替换后的绑定锚点。
 * 2026-11-29，Codex，M3.2/C80。登录和绑定使用已校验的挑战回执。
 * 2026-11-29，Codex，M3.2/C80。只有有效登录状态才能继续轮询或领取会话。
 * 2026-12-01，Codex，M3.2/C80。深链跟随父账户面板替换并在定位后释放观察。
 */
(function ($) {
    'use strict';

    var CFG = window.ZibllChildTgLogin || {};
    var T = CFG.texts || {};
    var POLL_INTERVAL = 2500;
    var ACCOUNT_ROW_ID = 'zctg-telegram-bind';

    function t(key, fallback) {
        return T[key] || fallback || '';
    }

    function clientId() {
        var key = 'zctg_login_client';
        var value = '';
        try {
            value = window.localStorage.getItem(key) || '';
        } catch (e) {
            value = '';
        }
... [excerpt; full source hashed in evidence/asset-hashes.txt]
