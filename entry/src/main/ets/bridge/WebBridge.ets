export class WebBridge {
  getPlatformInfo(): string {
    return JSON.stringify({
      platform: 'harmonyos-arkweb',
      wasmSupported: true,
      offlineCapable: true,
    });
  }

  vibrate(durationMs: number): void {
    void durationMs;
  }
}
