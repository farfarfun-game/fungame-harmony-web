import { webview } from '@kit.ArkWeb';
import { common, Want } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { DEFAULT_CONFIG, extractNormalizedOrigin, isAllowedNavigationUrl } from '../core/Config';
import { WebBridge } from '../bridge/WebBridge';

function guessMimeType(path: string): string {
  const lower = path.toLowerCase();
  if (lower.endsWith('.html') || lower.endsWith('.htm')) return 'text/html';
  if (lower.endsWith('.js') || lower.endsWith('.mjs')) return 'application/javascript';
  if (lower.endsWith('.css')) return 'text/css';
  if (lower.endsWith('.json')) return 'application/json';
  if (lower.endsWith('.wasm')) return 'application/wasm';
  if (lower.endsWith('.svg')) return 'image/svg+xml';
  if (lower.endsWith('.png')) return 'image/png';
  if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
  if (lower.endsWith('.webp')) return 'image/webp';
  if (lower.endsWith('.ico')) return 'image/x-icon';
  if (lower.endsWith('.woff2')) return 'font/woff2';
  if (lower.endsWith('.mp3')) return 'audio/mpeg';
  return 'application/octet-stream';
}

function isTextMime(mime: string): boolean {
  return mime.startsWith('text/')
    || mime === 'application/javascript'
    || mime === 'application/json'
    || mime === 'image/svg+xml';
}

@Entry
@Component
struct Index {
  private readonly controller: webview.WebviewController = new webview.WebviewController();
  private readonly bridge: WebBridge = new WebBridge();
  @State private offlineMode: boolean = true;
  @State private loadProgress: number = 0;
  @State private showModeBanner: boolean = true;
  @State private statusBarTopVp: number = 44;

  aboutToAppear(): void {
    try {
      const context = getContext(this) as common.UIAbilityContext;
      window.getLastWindow(context).then((win) => {
        const avoidArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
        if (avoidArea && avoidArea.topRect && avoidArea.topRect.height > 0) {
          this.statusBarTopVp = Math.ceil(px2vp(avoidArea.topRect.height));
        }
      }).catch(() => {
        // Keep safe fallback status bar offset.
      });
    } catch {
      // Keep safe fallback status bar offset.
    }
  }

  private openExternalUrl(requestUrl: string): void {
    if (!extractNormalizedOrigin(requestUrl)) {
      return;
    }
    try {
      const context = getContext(this) as common.UIAbilityContext;
      const want: Want = {
        action: 'ohos.want.action.viewData',
        entities: ['entity.system.browsable'],
        uri: requestUrl,
      };
      context.startAbility(want).catch(() => {
        // Ignore if no external browser handler is available.
      });
    } catch {
      // Ignore external launch errors.
    }
  }

  private currentStartUrl(): string {
    return this.offlineMode ? DEFAULT_CONFIG.offlineStartUrl : DEFAULT_CONFIG.webUrl;
  }

  private switchMode(offline: boolean): void {
    this.offlineMode = offline;
    this.loadProgress = 0;
    try {
      this.controller.loadUrl(this.currentStartUrl());
    } catch {
      // Controller may not be attached yet during initial mount.
    }
  }

  private serveOfflineAsset(requestUrl: string): WebResourceResponse | null {
    if (!requestUrl.startsWith(DEFAULT_CONFIG.offlineOrigin)) {
      return null;
    }
    const rawPath = requestUrl.slice(DEFAULT_CONFIG.offlineOrigin.length).split('?')[0].split('#')[0];
    const cleaned = rawPath.replace(/^\/+/, '') || 'index.html';
    if (cleaned.includes('..')) {
      return null;
    }

    const context = getContext(this) as common.UIAbilityContext;
    const resMgr = context.resourceManager;
    let targetPath = `web/${cleaned}`;
    let data: Uint8Array;
    try {
      data = resMgr.getRawFileContentSync(targetPath);
    } catch {
      // SPA route fallback for extensionless paths (e.g. /offline)
      const lastSeg = cleaned.split('/').pop() ?? '';
      if (!lastSeg.includes('.')) {
        try {
          targetPath = 'web/index.html';
          data = resMgr.getRawFileContentSync(targetPath);
        } catch {
          return null;
        }
      } else {
        return null;
      }
    }

    const mime = guessMimeType(targetPath);
    const resp = new WebResourceResponse();
    resp.setResponseData(data.buffer);
    resp.setResponseEncoding(isTextMime(mime) ? 'utf-8' : '');
    resp.setResponseMimeType(mime);
    resp.setResponseCode(200);
    resp.setReasonMessage('OK');
    resp.setResponseIsReady(true);
    return resp;
  }

  onBackPress(): boolean {
    try {
      if (this.controller.accessBackward()) {
        this.controller.backward();
        return true;
      }
    } catch {
      // Fall through to default system back behavior.
    }
    return false;
  }

  build() {
    Stack({ alignContent: Alignment.TopEnd }) {
      Column() {
        if (this.loadProgress > 0 && this.loadProgress < 100) {
          Progress({ value: this.loadProgress, total: 100, type: ProgressType.Linear })
            .width('100%')
            .height(3)
            .color('#ec4622')
        }

        Web({ src: this.currentStartUrl(), controller: this.controller })
          .javaScriptAccess(true)
          .domStorageAccess(true)
          .databaseAccess(true)
          .fileAccess(false)
          .mixedMode(MixedMode.None)
          .cacheMode(CacheMode.Default)
          .javaScriptProxy({
            object: this.bridge,
            name: 'fungameHarmonyBridge',
            methodList: ['getPlatformInfo', 'vibrate'],
            controller: this.controller,
          })
          .onLoadIntercept((event): boolean => {
            if (!event || !event.data) {
              return false;
            }
            const requestUrl = event.data.getRequestUrl();
            if (!requestUrl) {
              return false;
            }
            if (isAllowedNavigationUrl(requestUrl, DEFAULT_CONFIG.allowedOrigins)) {
              return false;
            }
            if (event.data.isMainFrame()) {
              this.openExternalUrl(requestUrl);
            }
            return true;
          })
          .onInterceptRequest((event) => {
            if (!event || !event.request) {
              return null;
            }
            return this.serveOfflineAsset(event.request.getRequestUrl());
          })
          .onProgressChange((event) => {
            if (event) {
              this.loadProgress = event.newProgress;
            }
          })
          .onErrorReceive((event) => {
            if (!event || !event.request || !event.request.isMainFrame()) {
              return;
            }
            if (!this.offlineMode) {
              this.switchMode(true);
            }
          })
          .layoutWeight(1)
          .width('100%')
      }
      .width('100%')
      .height('100%')
      .backgroundColor('#fffaf3')
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])

      if (this.showModeBanner) {
        Row({ space: 6 }) {
          Button(this.offlineMode ? '离线模式 · 切在线' : '在线模式 · 切离线')
            .fontSize(13)
            .fontColor('#ffffff')
            .backgroundColor(this.offlineMode ? '#c91d55' : '#220736')
            .borderRadius(22)
            .height(44)
            .padding({ left: 14, right: 14 })
            .opacity(0.92)
            .onClick(() => {
              this.switchMode(!this.offlineMode);
            })
        }
        .margin({ top: this.statusBarTopVp + 56, right: 12 })
      }
    }
    .width('100%')
    .height('100%')
  }
}
