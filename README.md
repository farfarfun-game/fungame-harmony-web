# fungame-harmony-web (Public · HarmonyOS NEXT ArkWeb Thin Shell)

FunGame 鸿蒙 **ArkWeb 薄壳**仓库（Public，不含任何游戏核心逻辑与私有业务源码）。

## 三形态（Variants）

| 形态 | `SHELL_VARIANT` | `bundleName` | 资源形态 | 说明 |
| --- | --- | --- | --- | --- |
| **云端版 (`cloud`)** | `'cloud'` | `com.farfarfun.fungame.web` | 无 `rawfile/web` | UI 云端 + API 云端，直连 `https://fungame.farfarfun.com` |
| **完整打包版 (`bundled`)** | `'bundled'` | `com.farfarfun.fungame.web.bundled` | 内置 `rawfile/web/` | UI 打包 + API 云端：在真实云端源 `https://fungame.farfarfun.com` 上通过 `onInterceptRequest` 本地瞬时响应静态资源 / `application/wasm` / SPA 路由，`/api/*` 与 Casdoor OIDC 原生透传 HTTPS，拦截 `/sw.js` 返回 `404` |
| **完全离线版 (`offline`)** | `'offline'` | `com.farfarfun.fungame.web.offline` | 内置 `rawfile/web/` | UI 打包 + 完整离线活动包，零云端 API 依赖：直达 `/offline`，在 `web/index.html` 中前置注入 `window.__FUNGAME_OFFLINE__=true`，拦截 `/api/*`、非 `GET`/`HEAD` 与跨源请求返回 `503` JSON，导航白名单仅允许 `webUrl` 源（阻断 Casdoor） |

## 本地切换与校验

```bash
# 切换为云端版（清空 rawfile/web）
node scripts/sync-web-assets.mjs --variant=cloud
node scripts/verify-shell.mjs

# 切换为完整打包版（同步 ../fungame-web/dist 或指定 --web-dist=<dir>）
node scripts/sync-web-assets.mjs --variant=bundled
node scripts/verify-shell.mjs

# 切换为完全离线版（同步 ../fungame-web/dist，零云端 API 依赖）
node scripts/sync-web-assets.mjs --variant=offline
node scripts/verify-shell.mjs
```

## 关键能力

- 统一使用真实云端源 `https://fungame.farfarfun.com`（`offline` 版启动路径为 `https://fungame.farfarfun.com/offline`），不再使用虚构离线域名或遮挡游戏界面的悬浮切换按钮。
- `WebBridge.getPlatformInfo()` 向前端暴露 `platform`、`variant`（`'cloud'` / `'bundled'` / `'offline'`）、`wasmSupported`、`offlineCapable` 与 `offlineOnly`。
- `onLoadIntercept` 严格校验 `resolveAllowedOrigins(DEFAULT_CONFIG.webUrl, DEFAULT_CONFIG.variant)` 并结合 `isMainFrame()` 控制外部跳转；`offline` 版完全阻断 Casdoor 与跨源导航。
- `onErrorReceive` 仅处理主帧错误：云端版与离线版提供重试，完整打包版同时提供重试与直达 `/offline` 离线游玩入口。
- 与纯原生 ArkUI + `.so` 版（`clients/fungame-harmony`）拆分为独立应用，可独立打包上架。
