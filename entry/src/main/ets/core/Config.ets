export interface AppShellConfig {
  readonly webUrl: string;
  readonly offlineFallbackUrl: string;
  readonly allowedOrigins: readonly string[];
}

export const DEFAULT_CONFIG: AppShellConfig = {
  webUrl: 'https://fungame.farfarfun.com',
  offlineFallbackUrl: 'resource://rawfile/web/index.html',
  allowedOrigins: ['https://fungame.farfarfun.com', 'http://127.0.0.1:8808'],
};
