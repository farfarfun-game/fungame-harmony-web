import { webview } from '@kit.ArkWeb';
import { common, Want } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import {
  BundledAssetRouteResult,
  DEFAULT_CONFIG,
  extractNormalizedOrigin,
  injectOfflineFlag,
  isAllowedNavigationUrl,
  resolveAllowedOrigins,
  resolveBundledAssetRequest,
  resolveStartUrl,
} from '../core/Config';
import { WebBridge } from '../bridge/WebBridge';

function guessMimeType(path: string): string {
  const lower = path.toLowerCase();
  if (lower.endsWith('.html') || lower.endsWith('.htm')) return 'text/html';
  if (lower.endsWith('.js') || lower.endsWith('.mjs')) return 'application/javascript';
  if (lower.endsWith('.css')) return 'text/css';
  if (lower.endsWith('.json')) return 'application/json';
  if (lower.endsWith('.webmanifest')) return 'application/manifest+json';
  if (lower.endsWith('.wasm')) return 'application/wasm';
  if (lower.endsWith('.svg')) return 'image/svg+xml';
  if (lower.endsWith('.png')) return 'image/png';
  if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
  if (lower.endsWith('.webp')) return 'image/webp';
  if (lower.endsWith('.ico')) return 'image/x-icon';
  if (lower.endsWith('.woff2')) return 'font/woff2';
  if (lower.endsWith('.woff')) return 'font/woff';
  if (lower.endsWith('.ttf')) return 'font/ttf';
  if (lower.endsWith('.mp3')) return 'audio/mpeg';
  if (lower.endsWith('.ogg')) return 'audio/ogg';
  if (lower.endsWith('.wav')) return 'audio/wav';
  if (lower.endsWith('.txt')) return 'text/plain';
  if (lower.endsWith('.xml')) return 'application/xml';
  return 'application/octet-stream';
}

function isTextMime(mime: string): boolean {
  return mime.startsWith('text/')
    || mime === 'application/javascript'
    || mime === 'application/json'
    || mime === 'application/manifest+json'
    || mime === 'application/xml'
    || mime === 'image/svg+xml';
}

function decodeUtf8(data: Uint8Array): string {
  const decoder: util.TextDecoder = util.TextDecoder.create('utf-8', { ignoreBOM: true });
  return decoder.decodeToString(data);
}

@Entry
@Component
struct Index {
  private readonly controller: webview.WebviewController = new webview.WebviewController();
  private readonly bridge: WebBridge = new WebBridge();
  private readonly startUrl: string = resolveStartUrl(DEFAULT_CONFIG.webUrl, DEFAULT_CONFIG.variant);
  @State private loadProgress: number = 0;
  @State private loadFailed: boolean = false;
  @State private loadErrorText: string = '';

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

  private reloadUrl(targetUrl: string): void {
    this.loadFailed = false;
    this.loadErrorText = '';
    this.loadProgress = 0;
    try {
      this.controller.loadUrl(targetUrl);
    } catch {
      // Controller may not be attached yet during initial mount.
    }
  }

  private createNotFoundResponse(): WebResourceResponse {
    const resp = new WebResourceResponse();
    resp.setResponseData('Not Found');
    resp.setResponseEncoding('utf-8');
    resp.setResponseMimeType('text/plain');
    resp.setResponseCode(404);
    resp.setReasonMessage('Not Found');
    resp.setResponseIsReady(true);
    return resp;
  }

  private createOfflineBlockedResponse(): WebResourceResponse {
    const resp = new WebResourceResponse();
    resp.setResponseData('{"detail":"Offline edition"}');
    resp.setResponseEncoding('utf-8');
    resp.setResponseMimeType('application/json');
    resp.setResponseCode(503);
    resp.setReasonMessage('Service Unavailable');
    resp.setResponseIsReady(true);
    return resp;
  }

  private serveBundledAsset(rawFilePath: string, fallbackToIndex: boolean): WebResourceResponse {
    const context = getContext(this) as common.UIAbilityContext;
    const resMgr = context.resourceManager;
    let targetPath: string = rawFilePath;
    let data: Uint8Array;
    try {
      data = resMgr.getRawFileContentSync(targetPath);
    } catch {
      if (fallbackToIndex) {
        try {
          targetPath = 'web/index.html';
          data = resMgr.getRawFileContentSync(targetPath);
        } catch {
          return this.createNotFoundResponse();
        }
      } else {
        return this.createNotFoundResponse();
      }
    }

    const mime: string = guessMimeType(targetPath);
    const resp = new WebResourceResponse();
    if (DEFAULT_CONFIG.variant === 'offline' && targetPath === 'web/index.html') {
      const html: string = injectOfflineFlag(decodeUtf8(data));
      resp.setResponseData(html);
      resp.setResponseEncoding('utf-8');
    } else {
      resp.setResponseData(data.buffer);
      resp.setResponseEncoding(isTextMime(mime) ? 'utf-8' : '');
    }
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
    Stack({ alignContent: Alignment.Center }) {
      Column() {
        if (this.loadProgress > 0 && this.loadProgress < 100) {
          Progress({ value: this.loadProgress, total: 100, type: ProgressType.Linear })
            .width('100%')
            .height(3)
            .color('#ec4622')
        }

        Web({ src: this.startUrl, controller: this.controller })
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
            const requestUrl: string = event.data.getRequestUrl();
            if (!requestUrl) {
              return false;
            }
            const allowedOrigins: readonly string[] = resolveAllowedOrigins(
              DEFAULT_CONFIG.webUrl,
              DEFAULT_CONFIG.variant,
            );
            if (isAllowedNavigationUrl(requestUrl, allowedOrigins)) {
              return false;
            }
            if (DEFAULT_CONFIG.variant !== 'offline' && event.data.isMainFrame()) {
              this.openExternalUrl(requestUrl);
            }
            return true;
          })
          .onInterceptRequest((event): WebResourceResponse | null => {
            if (!event || !event.request) {
              return null;
            }
            const url: string = event.request.getRequestUrl();
            let method: string = 'GET';
            try {
              const reqMethod: string = event.request.getRequestMethod();
              if (reqMethod && reqMethod.length > 0) {
                method = reqMethod;
              }
            } catch {
              method = 'GET';
            }

            const route: BundledAssetRouteResult = resolveBundledAssetRequest(
              url,
              method,
              DEFAULT_CONFIG.webUrl,
              DEFAULT_CONFIG.variant,
            );
            if (route.kind === 'passthrough') {
              return null;
            }
            if (route.kind === 'not_found') {
              return this.createNotFoundResponse();
            }
            if (route.kind === 'offline_blocked') {
              return this.createOfflineBlockedResponse();
            }
            return this.serveBundledAsset(route.rawFilePath, route.fallbackToIndex);
          })
          .onPageBegin(() => {
            this.loadFailed = false;
            this.loadErrorText = '';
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
            this.loadFailed = true;
            this.loadErrorText = event.error ? event.error.getErrorInfo() : '';
          })
          .layoutWeight(1)
          .width('100%')
      }
      .width('100%')
      .height('100%')
      .backgroundColor('#fffaf3')
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])

      if (this.loadFailed) {
        Column({ space: 14 }) {
          Text('页面加载失败')
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor('#220736')

          Text(DEFAULT_CONFIG.variant === 'bundled'
            ? '当前网络异常，可重试加载或直接进入离线玩法。'
            : DEFAULT_CONFIG.variant === 'offline'
              ? '离线资源加载失败，请点击重试。'
              : '当前网络异常，请检查网络连接后重试。')
            .fontSize(14)
            .fontColor('#5c4a6b')
            .textAlign(TextAlign.Center)

          if (this.loadErrorText.length > 0) {
            Text(this.loadErrorText)
              .fontSize(12)
              .fontColor('#8a7a96')
              .textAlign(TextAlign.Center)
          }

          Row({ space: 12 }) {
            Button('重试')
              .fontSize(15)
              .fontColor('#ffffff')
              .backgroundColor('#ec4622')
              .borderRadius(22)
              .height(44)
              .padding({ left: 24, right: 24 })
              .onClick(() => {
                this.reloadUrl(this.startUrl);
              })

            if (DEFAULT_CONFIG.variant === 'bundled') {
              Button('离线游玩')
                .fontSize(15)
                .fontColor('#ffffff')
                .backgroundColor('#220736')
                .borderRadius(22)
                .height(44)
                .padding({ left: 24, right: 24 })
                .onClick(() => {
                  this.reloadUrl(`${DEFAULT_CONFIG.webUrl}/offline`);
                })
            }
          }
          .margin({ top: 6 })
        }
        .width('84%')
        .padding(24)
        .backgroundColor('#ffffff')
        .borderRadius(20)
        .shadow({ radius: 24, color: '#1f220736', offsetX: 0, offsetY: 8 })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#fffaf3')
  }
}
