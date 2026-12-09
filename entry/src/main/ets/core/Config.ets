import { SHELL_VARIANT, ShellVariant } from './Variant';

export interface AppShellConfig {
  readonly webUrl: string;
  readonly variant: ShellVariant;
  readonly allowedOrigins: readonly string[];
}

export interface PassthroughRoute {
  readonly kind: 'passthrough';
}

export interface NotFoundRoute {
  readonly kind: 'not_found';
}

export interface OfflineBlockedRoute {
  readonly kind: 'offline_blocked';
}

export interface BundledAssetRoute {
  readonly kind: 'asset';
  readonly rawFilePath: string;
  readonly fallbackToIndex: boolean;
}

export type BundledAssetRouteResult =
  | PassthroughRoute
  | NotFoundRoute
  | OfflineBlockedRoute
  | BundledAssetRoute;

const PASSTHROUGH_ROUTE: PassthroughRoute = { kind: 'passthrough' };
const NOT_FOUND_ROUTE: NotFoundRoute = { kind: 'not_found' };
const OFFLINE_BLOCKED_ROUTE: OfflineBlockedRoute = { kind: 'offline_blocked' };
const OFFLINE_FLAG_SCRIPT: string = '<script>window.__FUNGAME_OFFLINE__=true;</script>';

export function resolveAllowedOrigins(
  webUrl: string,
  variant: ShellVariant = SHELL_VARIANT,
): readonly string[] {
  if (variant === 'offline') {
    return [webUrl];
  }
  return [
    webUrl,
    'https://id.farfarfun.com',
    'http://127.0.0.1:8808',
  ];
}

export const DEFAULT_CONFIG: AppShellConfig = {
  webUrl: 'https://fungame.farfarfun.com',
  variant: SHELL_VARIANT,
  allowedOrigins: resolveAllowedOrigins('https://fungame.farfarfun.com', SHELL_VARIANT),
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

export function resolveStartUrl(
  webUrl: string,
  variant: ShellVariant = DEFAULT_CONFIG.variant,
): string {
  if (variant !== 'offline') {
    return webUrl;
  }
  const origin = extractNormalizedOrigin(webUrl);
  if (origin) {
    return `${origin}/offline`;
  }
  const trimmed = webUrl.trim().replace(/\/+$/, '');
  return `${trimmed}/offline`;
}

export function injectOfflineFlag(html: string): string {
  if (html.includes('window.__FUNGAME_OFFLINE__')) {
    return html;
  }
  const headOpenMatch = html.match(/<head(?:\s[^>]*)?>/i);
  if (headOpenMatch && headOpenMatch.index !== undefined) {
    const insertAt = headOpenMatch.index + headOpenMatch[0].length;
    return `${html.slice(0, insertAt)}${OFFLINE_FLAG_SCRIPT}${html.slice(insertAt)}`;
  }
  const headCloseMatch = html.match(/<\/head>/i);
  if (headCloseMatch && headCloseMatch.index !== undefined) {
    return `${html.slice(0, headCloseMatch.index)}${OFFLINE_FLAG_SCRIPT}${html.slice(headCloseMatch.index)}`;
  }
  return `${OFFLINE_FLAG_SCRIPT}${html}`;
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

function extractRawPath(requestUrl: string): string {
  const trimmed = requestUrl.trim();
  const schemeEnd = trimmed.indexOf('://');
  if (schemeEnd <= 0) {
    return '/';
  }
  const afterScheme = trimmed.slice(schemeEnd + 3);
  const pathStart = afterScheme.search(/[/?#]/);
  if (pathStart < 0 || afterScheme.charAt(pathStart) !== '/') {
    return '/';
  }
  const pathAndMore = afterScheme.slice(pathStart);
  const endIdx = pathAndMore.search(/[?#]/);
  return endIdx >= 0 ? pathAndMore.slice(0, endIdx) : pathAndMore;
}

export function resolveBundledAssetRequest(
  requestUrl: string,
  method: string,
  webUrl: string = DEFAULT_CONFIG.webUrl,
  variant: ShellVariant = DEFAULT_CONFIG.variant,
): BundledAssetRouteResult {
  if (variant === 'cloud') {
    return PASSTHROUGH_ROUTE;
  }

  const isOfflineOnly = variant === 'offline';
  const upperMethod = method.trim().toUpperCase();
  if (upperMethod !== 'GET' && upperMethod !== 'HEAD') {
    return isOfflineOnly ? OFFLINE_BLOCKED_ROUTE : PASSTHROUGH_ROUTE;
  }

  const webOrigin = extractNormalizedOrigin(webUrl);
  const requestOrigin = extractNormalizedOrigin(requestUrl);
  if (!webOrigin || !requestOrigin || requestOrigin !== webOrigin) {
    return isOfflineOnly ? OFFLINE_BLOCKED_ROUTE : PASSTHROUGH_ROUTE;
  }

  const rawPath = extractRawPath(requestUrl);
  if (rawPath.includes('..') || rawPath.includes('\\')) {
    return NOT_FOUND_ROUTE;
  }

  let decodedPath = rawPath;
  try {
    decodedPath = decodeURIComponent(rawPath);
  } catch {
    return NOT_FOUND_ROUTE;
  }

  if (decodedPath.includes('..') || decodedPath.includes('\\')) {
    return NOT_FOUND_ROUTE;
  }

  if (decodedPath === '/api' || decodedPath.startsWith('/api/')) {
    return isOfflineOnly ? OFFLINE_BLOCKED_ROUTE : PASSTHROUGH_ROUTE;
  }

  if (decodedPath.toLowerCase() === '/sw.js') {
    return NOT_FOUND_ROUTE;
  }

  const stripped = decodedPath.replace(/^\/+/, '').replace(/\/+$/, '');
  const cleaned = stripped.length > 0 ? stripped : 'index.html';
  const segments = cleaned.split('/');
  const lastSeg = segments.length > 0 ? segments[segments.length - 1] : '';
  const fallbackToIndex = !lastSeg.includes('.');

  const assetRoute: BundledAssetRoute = {
    kind: 'asset',
    rawFilePath: `web/${cleaned}`,
    fallbackToIndex,
  };
  return assetRoute;
}
