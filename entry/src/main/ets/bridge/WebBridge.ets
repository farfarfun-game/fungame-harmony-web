import { SHELL_VARIANT, ShellVariant } from '../core/Variant';

interface PlatformInfo {
  readonly platform: string;
  readonly variant: ShellVariant;
  readonly wasmSupported: boolean;
  readonly offlineCapable: boolean;
  readonly offlineOnly: boolean;
}

export class WebBridge {
  getPlatformInfo(): string {
    const info: PlatformInfo = {
      platform: 'harmonyos-arkweb',
      variant: SHELL_VARIANT,
      wasmSupported: true,
      offlineCapable: SHELL_VARIANT !== 'cloud',
      offlineOnly: SHELL_VARIANT === 'offline',
    };
    return JSON.stringify(info);
  }

  vibrate(durationMs: number): void {
    void durationMs;
  }
}
