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

export function extractNormalizedOrigin(rawUrl: string): string | null {
  const trimmed = rawUrl.trim();
  if (trimmed.length === 0) {
    return null;
  }
  const schemeEnd = trimmed.indexOf('://');
  if (schemeEnd <= 0) {
    return null;
  }
  const scheme = trimmed.slice(0, schemeEnd).toLowerCase();
  if (scheme !== 'http' && scheme !== 'https') {
    return null;
  }
  const rest = trimmed.slice(schemeEnd + 3);
  const pathStart = rest.search(/[/?#]/);
  const authority = pathStart >= 0 ? rest.slice(0, pathStart) : rest;
  if (authority.length === 0 || authority.includes('@')) {
    return null;
  }
  const colonIdx = authority.lastIndexOf(':');
  let host = authority.toLowerCase();
  let port = '';
  if (colonIdx > 0 && !authority.includes(']')) {
    host = authority.slice(0, colonIdx).toLowerCase();
    port = authority.slice(colonIdx + 1);
    if (!/^\d+$/.test(port)) {
      return null;
    }
  }
  if (host.length === 0) {
    return null;
  }
  const defaultPort = scheme === 'https' ? '443' : '80';
  const normalizedPort = (port.length === 0 || port === defaultPort) ? '' : `:${port}`;
  return `${scheme}://${host}${normalizedPort}`;
}

export function isAllowedNavigationUrl(
  requestUrl: string,
  allowedOrigins: readonly string[] = DEFAULT_CONFIG.allowedOrigins,
): boolean {
  const trimmed = requestUrl.trim();
  if (trimmed === 'about:blank') {
    return true;
  }
  const origin = extractNormalizedOrigin(trimmed);
  if (!origin) {
    return false;
  }
  for (let i = 0; i < allowedOrigins.length; i++) {
    const allowed = extractNormalizedOrigin(allowedOrigins[i]);
    if (allowed && allowed === origin) {
      return true;
    }
  }
  return false;
}
