import { webview } from '@kit.ArkWeb';
import { DEFAULT_CONFIG } from '../core/Config';
import { WebBridge } from '../bridge/WebBridge';

@Entry
@Component
struct Index {
  private readonly controller: webview.WebviewController = new webview.WebviewController();
  private readonly bridge: WebBridge = new WebBridge();
  @State private currentUrl: string = DEFAULT_CONFIG.webUrl;

  build() {
    Column() {
      Web({ src: this.currentUrl, controller: this.controller })
        .javaScriptAccess(true)
        .domStorageAccess(true)
        .databaseAccess(true)
        .fileAccess(true)
        .javaScriptProxy({
          object: this.bridge,
          name: 'fungameHarmonyBridge',
          methodList: ['getPlatformInfo', 'vibrate'],
          controller: this.controller,
        })
        .onErrorReceive(() => {
          if (this.currentUrl !== DEFAULT_CONFIG.offlineFallbackUrl) {
            this.currentUrl = DEFAULT_CONFIG.offlineFallbackUrl;
          }
        })
        .width('100%')
        .height('100%')
    }
    .width('100%')
    .height('100%')
  }
}
