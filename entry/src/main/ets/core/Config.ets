export interface AppShellConfig {
  readonly webUrl: string;
  readonly offlineOrigin: string;
  readonly offlineStartUrl: string;
  readonly allowedOrigins: readonly string[];
}

export const DEFAULT_CONFIG: AppShellConfig = {
  webUrl: 'https://fungame.farfarfun.com',
  offlineOrigin: 'https://appassets.fungame.local',
  offlineStartUrl: 'https://appassets.fungame.local/offline',
  allowedOrigins: [
    'https://fungame.farfarfun.com',
    'https://id.farfarfun.com',
    'https://appassets.fungame.local',
    'http://127.0.0.1:8808',
  ],
};
