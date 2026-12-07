# fungame-harmony-web (Public · HarmonyOS NEXT ArkWeb Thin Shell)

FunGame 鸿蒙 **ArkWeb 薄壳**仓库（Public，不含任何游戏核心逻辑与私有业务源码）。

- 承载 `@farfarfun/fungame-web` 静态构建产物与 `fungame_core.wasm` + 离线活动包（`rawfile/web/`）。
- 提供 ArkWeb JSBridge（安全区、触觉反馈、登录回调、离线资源拦截）。
- 与纯原生 ArkUI + `.so` 版（`clients/fungame-harmony`）拆分为独立应用，可独立打包上架。
