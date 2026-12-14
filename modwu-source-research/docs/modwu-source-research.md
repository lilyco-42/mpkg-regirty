# MODWU 站点源码开放程度调研

- 调研日期：2026-12-15
- 目标站点：<https://www.modwu.com/>
- 结论一句话：**整站源码无法公开取得**；站点使用的子比主题（Zibll）有官方开源版，但**版本与线上不一致**，子主题及业务代码为私有定制。

## 结论

| 项目 | 是否可公开获取 | 说明 |
| --- | --- | --- |
| MODWU 整站源码（含子主题、钱包/USDT、Telegram 登录、社区 API 等业务代码） | ❌ 否 | 未发现公开仓库或可直读的服务端源码；`functions.php` 等核心 PHP 被服务端执行/拦截，无法拿到明文 |
| 站点前台 HTML/CSS/JS | ✅ 部分 | 首页、登录页与静态资源可直接访问；可用于还原前端结构，但不含业务逻辑源码 |
| 父主题 Zibll 官方开源版 | ✅ 是 | `github.com/wpzibll/zibll`，GPL-2.0-or-later，当前开源 `v1.0.0`，基于商业 `8.8.1` 整理 |
| 与线上完全一致的主题源码 | ❌ 否 | 线上父主题为 `9.2`（资源带 `9.2.1`），开源版为 `1.0.0`/基线 `8.8.1`；子主题 `zibll-child` 为私有定制，无公开源 |

## 技术栈识别

- CMS：WordPress（`/wp-json/` 返回 200，`name=MODWU`，描述为原创二游 MOD 分享平台）。
- 父主题：`wp-content/themes/zibll`，`style.css` 声明 `Theme Name: 子比主题`、`Version: 9.2`、作者 `瑞浩网络-Qinver`。
- 子主题：`wp-content/themes/zibll-child`，`style.css` 声明 `Theme Name: Zibll Child - Enhanced Payment`、`Version: 9.2.1`、`Template: zibll`，描述含“付费阅读增强/基于历史购买记录的动态定价”。
- 前端资源版本：首页多处出现 `ver=9.2.1-*`（支付、订阅、Telegram 等模块）。
- 站点暴露的 REST 命名空间（`evidence/wp-json-routes.txt`）：
  - `wp/v2`、`zibll-child/v1`、`mod-wallet/v1`、`usdt/v1`、`akismet/v1`、`google-site-kit/v1` 等。
  - `zibll-child/v1` 含 `/me`、`/me/purchases`、`/me/subscriptions`、`/me/points`、`/community/boards`、`/community/posts` 等；匿名请求返回 `invalid_token: 缺少访问令牌`。
  - `usdt/v1/status` 匿名返回 `rest_forbidden` 401。
- 登录方式：Cloudflare 前置，登录页含 Turnstile 验证、Telegram 登录/绑定、二维码，标题 `用户登录-MODWU`。
- `wp-sitemap.xml` 暴露的自定义taxonomy：`plate_cat`、`forum_topic`、`forum_tag`、`shop_product` —— 与论坛/商城功能一致。

## 访问证据

`/forums` 重定向链（`evidence/forums.headers.txt`）：

```text
GET /forums
  -> HTTP/2 302  Location: /wp-login.php?redirect_to=.../forums
  -> HTTP/2 302  Location: /user-sign-4?tab=signin&redirect_to=.../forums
  -> HTTP/2 200  (server: cloudflare; PHPSESSID + wordpress_test_cookie)
```

关键 URL 状态：

| URL / 路径 | 结果 |
| --- | --- |
| `/wp-json/` | 200，可读取路由与命名空间 |
| `/wp-json/wp/v2/posts?per_page=1` | 200 |
| `/wp-json/bbpress/v3/forums` | 404（论坛非 bbPress 公开接口） |
| `/wp-content/themes/` | 403 |
| `/readme.html` | 200（标准 WordPress 说明，无精确版本号） |
| `/wp-content/themes/zibll/style.css` | 200，仅主题头，927 字节 |
| `/wp-content/themes/zibll/functions.php` | 500，0 字节 |
| `/wp-content/themes/zibll/header.php` | 500，仅 Cloudflare 注入片段，非完整源码 |
| `/wp-content/themes/zibll/footer.php` | 200，仅 75 字节片段 |
| `/wp-content/themes/zibll-child/functions.php` | 200，0 字节 |
| `/wp-config.php.bak` / `.env` / `.git/config` | 403 / 404 / 404 |

静态资源可直接读取（均为编译/前端产物，非服务端逻辑）：`zibll/js/main.js`、`zibll/js/loader.js`、`zibll/inc/functions/bbs/assets/js/main.min.js`、`zibll/inc/functions/bbs/assets/css/main.min.css`、`zibll-child/inc/telegram/assets/js/telegram-login.js` 等。主要资源的 SHA256 见 `evidence/asset-hashes.txt`。注意：`telegram-login.js` 头注释含 `2026-11-25, Codex ...` 等开发记录，说明子主题最近仍在活跃开发。

## 公开源码来源

| 来源 | 许可/状态 | 可用性 |
| --- | --- | --- |
| `github.com/wpzibll/zibll`（官方） | GPL-2.0-or-later；`v1.0.0` 基于商业 `8.8.1`；2026-05-16 更新 | ✅ 可获取开源版父主题，但版本与线上 `9.2/9.2.1` 不同 |
| `github.com/tonmfy/zibll`（第三方） | 2020 年“免费破解版” | ⚠️ 存在但陈旧、来源不明，不建议使用 |

`wpzibll/zibll` README 明确：自 `1.0.0` 起以 GPL-2.0-or-later 发布，公开源码、社区协作；历史商业版在线更新/授权限制不适用于开源版。OpenAPI 与 SaaS 等业务接口代码仅在站点管理员配置第三方服务后生效，仓库不内置真实密钥。

## 判断与建议

1. **无法克隆出与 MODWU 线上一致的站点源码**：核心 PHP 不可公开读取，定制子主题与业务 REST 模块无公开仓库。
2. 若目标是“学习/二次开发同类论坛”：以官方开源版 `wpzibll/zibll` 为基线，再按本报告的路由/资源清单自行实现论坛、支付、Telegram 登录等模块。
3. 若目标是“复刻 MODWU 线上页面”：可用落盘的 HTML/CSS/JS 证据还原前端与接口形态，但不要期待拿到服务端逻辑。
4. 合规：线上静态资源受站点/主题版权约束，本仓库只保留必要的头信息、状态与哈希作为证据，不分发完整第三方源码；开源父主题请直接使用官方 GPL 仓库。

## 证据清单（本仓库内）

为遵守站点/主题版权，只保留必要的头信息、状态与哈希，不分发完整第三方源码或整页 HTML：

- `evidence/forums.headers.txt` — `/forums` 重定向与 Cookie 头
- `evidence/wp-json-routes.txt` — REST 路由与命名空间摘要
- `evidence/asset-hashes.txt` — 主要静态资源的 SHA256（调研时可直接读取）
- `evidence/theme-src/` — 可直读静态资源的短摘录（头部注释/版本信息）
- `evidence/robots.txt.txt` — 站点抓取策略
- `docs/modwu-source-research.md` — 本报告（含首页/登录页特征与状态表）
