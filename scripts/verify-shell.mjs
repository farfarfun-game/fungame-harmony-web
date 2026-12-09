#!/usr/bin/env node
import assert from 'node:assert/strict'
import fs from 'node:fs'
import moduleApi from 'node:module'
import path from 'node:path'

const root = path.resolve(import.meta.dirname, '..')
const required = [
  'AppScope/app.json5',
  'AppScope/resources/base/media/app_icon.png',
  'AppScope/resources/base/element/string.json',
  'build-profile.json5',
  'oh-package.json5',
  'hvigorfile.ts',
  'entry/hvigorfile.ts',
  'entry/oh-package.json5',
  'entry/build-profile.json5',
  'entry/src/main/module.json5',
  'entry/src/main/resources/base/profile/main_pages.json',
  'entry/src/main/resources/base/element/string.json',
  'entry/src/main/resources/base/element/color.json',
  'entry/src/main/resources/base/media/icon.png',
  'entry/src/main/ets/entryability/EntryAbility.ets',
  'entry/src/main/ets/pages/Index.ets',
  'entry/src/main/ets/core/Variant.ets',
  'entry/src/main/ets/core/Config.ets',
  'entry/src/main/ets/bridge/WebBridge.ets',
]

for (const rel of required) {
  const full = path.join(root, rel)
  if (!fs.existsSync(full)) {
    throw new Error(`Missing HarmonyOS ArkWeb shell file: ${rel}`)
  }
}

const indexSrc = fs.readFileSync(path.join(root, 'entry/src/main/ets/pages/Index.ets'), 'utf8')
for (const token of [
  'resolveBundledAssetRequest',
  'resolveStartUrl',
  'resolveAllowedOrigins',
  'injectOfflineFlag',
  'offline_blocked',
  'onInterceptRequest',
  'application/wasm',
  'onLoadIntercept',
  'allowedOrigins',
  'isMainFrame()',
  'onBackPress',
  'loadFailed',
  '{"detail":"Offline edition"}',
]) {
  if (!indexSrc.includes(token)) {
    throw new Error(`Index.ets is missing required symbol/guard: ${token}`)
  }
}
if (indexSrc.includes('离线模式 · 切在线') || indexSrc.includes('showModeBanner')) {
  throw new Error('Index.ets must not render the legacy floating mode-toggle overlay button')
}

const bridgeSrc = fs.readFileSync(path.join(root, 'entry/src/main/ets/bridge/WebBridge.ets'), 'utf8')
for (const token of ['SHELL_VARIANT', 'variant', 'offlineCapable', 'offlineOnly']) {
  if (!bridgeSrc.includes(token)) {
    throw new Error(`WebBridge.ets is missing required field/symbol: ${token}`)
  }
}

async function loadArkTsModule(relPath, importRelPath) {
  const variantSrc = fs.readFileSync(path.join(root, 'entry/src/main/ets/core/Variant.ets'), 'utf8')
  const targetSrc = fs.readFileSync(path.join(root, relPath), 'utf8')
  const escapedImport = importRelPath.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')
  const importRegex = new RegExp(`^import\\s+\\{[^}]*\\}\\s+from\\s+['"]${escapedImport}['"];?\\s*$`, 'm')
  const strippedSrc = targetSrc.replace(importRegex, '')
  const combinedTs = `${variantSrc}\n${strippedSrc}`
  if (typeof moduleApi.stripTypeScriptTypes !== 'function') {
    throw new Error('Node.js runtime must provide module.stripTypeScriptTypes (Node 22.6+)')
  }
  const jsCode = moduleApi.stripTypeScriptTypes(combinedTs, { mode: 'strip' })
  const dataUrl = `data:text/javascript;base64,${Buffer.from(jsCode, 'utf8').toString('base64')}`
  return await import(dataUrl)
}

const {
  SHELL_VARIANT,
  DEFAULT_CONFIG,
  extractNormalizedOrigin,
  resolveStartUrl,
  resolveAllowedOrigins,
  injectOfflineFlag,
  isAllowedNavigationUrl,
  resolveBundledAssetRequest,
} = await loadArkTsModule('entry/src/main/ets/core/Config.ets', './Variant')

const { WebBridge } = await loadArkTsModule('entry/src/main/ets/bridge/WebBridge.ets', '../core/Variant')
const bridgeInfo = JSON.parse(new WebBridge().getPlatformInfo())
assert.deepEqual(bridgeInfo, {
  platform: 'harmonyos-arkweb',
  variant: SHELL_VARIANT,
  wasmSupported: true,
  offlineCapable: SHELL_VARIANT !== 'cloud',
  offlineOnly: SHELL_VARIANT === 'offline',
})

const EXPECTED_BUNDLES = {
  cloud: 'com.farfarfun.fungame.web',
  bundled: 'com.farfarfun.fungame.web.bundled',
  offline: 'com.farfarfun.fungame.web.offline',
}
assert.ok(
  Object.prototype.hasOwnProperty.call(EXPECTED_BUNDLES, SHELL_VARIANT),
  `Unexpected SHELL_VARIANT: ${SHELL_VARIANT}`,
)
assert.equal(DEFAULT_CONFIG.variant, SHELL_VARIANT)
assert.equal(DEFAULT_CONFIG.webUrl, 'https://fungame.farfarfun.com')

const appJson = JSON.parse(fs.readFileSync(path.join(root, 'AppScope/app.json5'), 'utf8'))
const expectedBundleName = EXPECTED_BUNDLES[SHELL_VARIANT]
assert.equal(
  appJson.app?.bundleName,
  expectedBundleName,
  `AppScope/app.json5 bundleName (${appJson.app?.bundleName}) does not match SHELL_VARIANT=${SHELL_VARIANT} (expected ${expectedBundleName})`,
)

// extractNormalizedOrigin tests
assert.equal(extractNormalizedOrigin('https://fungame.farfarfun.com/play/2048?x=1'), 'https://fungame.farfarfun.com')
assert.equal(extractNormalizedOrigin('https://FUNGAME.farfarfun.com:443/'), 'https://fungame.farfarfun.com')
assert.equal(extractNormalizedOrigin('http://127.0.0.1:8808/api'), 'http://127.0.0.1:8808')
assert.equal(extractNormalizedOrigin('http://example.com:80/a'), 'http://example.com')
assert.equal(extractNormalizedOrigin('javascript:alert(1)'), null)
assert.equal(extractNormalizedOrigin('file:///etc/passwd'), null)
assert.equal(extractNormalizedOrigin('https://user:pass@fungame.farfarfun.com/'), null)
assert.equal(extractNormalizedOrigin(''), null)

// resolveStartUrl tests
const webUrl = 'https://fungame.farfarfun.com'
assert.equal(resolveStartUrl(webUrl, 'cloud'), 'https://fungame.farfarfun.com')
assert.equal(resolveStartUrl(webUrl, 'bundled'), 'https://fungame.farfarfun.com')
assert.equal(resolveStartUrl(webUrl, 'offline'), 'https://fungame.farfarfun.com/offline')
assert.equal(resolveStartUrl('https://fungame.farfarfun.com:443/play', 'offline'), 'https://fungame.farfarfun.com/offline')

// injectOfflineFlag tests
assert.equal(
  injectOfflineFlag('<!doctype html><html><head><meta charset="utf-8"></head><body></body></html>'),
  '<!doctype html><html><head><script>window.__FUNGAME_OFFLINE__=true;</script><meta charset="utf-8"></head><body></body></html>',
)
assert.equal(
  injectOfflineFlag('<html><HEAD data-app="fg"><title>FunGame</title></HEAD></html>'),
  '<html><HEAD data-app="fg"><script>window.__FUNGAME_OFFLINE__=true;</script><title>FunGame</title></HEAD></html>',
)
assert.equal(
  injectOfflineFlag('<html></head><body></body></html>'),
  '<html><script>window.__FUNGAME_OFFLINE__=true;</script></head><body></body></html>',
)
assert.equal(
  injectOfflineFlag('<div>bare</div>'),
  '<script>window.__FUNGAME_OFFLINE__=true;</script><div>bare</div>',
)
assert.equal(
  injectOfflineFlag('<head><script>window.__FUNGAME_OFFLINE__=true;</script></head>'),
  '<head><script>window.__FUNGAME_OFFLINE__=true;</script></head>',
)

// resolveAllowedOrigins & isAllowedNavigationUrl tests across all 3 variants
for (const onlineVariant of ['cloud', 'bundled']) {
  const allowed = resolveAllowedOrigins(webUrl, onlineVariant)
  assert.equal(isAllowedNavigationUrl('https://fungame.farfarfun.com/offline', allowed), true)
  assert.equal(isAllowedNavigationUrl('https://id.farfarfun.com/login/oauth/authorize', allowed), true)
  assert.equal(isAllowedNavigationUrl('http://127.0.0.1:8808/health', allowed), true)
  assert.equal(isAllowedNavigationUrl('about:blank', allowed), true)
  assert.equal(isAllowedNavigationUrl('https://evil.example.com/', allowed), false)
  assert.equal(isAllowedNavigationUrl('https://fungame.farfarfun.com.evil.com/', allowed), false)
  assert.equal(isAllowedNavigationUrl('https://appassets.fungame.local/offline', allowed), false)
}

const offlineAllowed = resolveAllowedOrigins(webUrl, 'offline')
assert.equal(isAllowedNavigationUrl('https://fungame.farfarfun.com/offline', offlineAllowed), true)
assert.equal(isAllowedNavigationUrl('about:blank', offlineAllowed), true)
assert.equal(isAllowedNavigationUrl('https://id.farfarfun.com/login/oauth/authorize', offlineAllowed), false)
assert.equal(isAllowedNavigationUrl('http://127.0.0.1:8808/health', offlineAllowed), false)
assert.equal(isAllowedNavigationUrl('https://evil.example.com/', offlineAllowed), false)

// resolveBundledAssetRequest tests — cloud variant (everything passes through)
for (const url of [
  'https://fungame.farfarfun.com/',
  'https://fungame.farfarfun.com/assets/index.js',
  'https://fungame.farfarfun.com/wasm/fungame_core.wasm',
  'https://fungame.farfarfun.com/api/v1/me',
  'https://fungame.farfarfun.com/sw.js',
]) {
  assert.deepEqual(
    resolveBundledAssetRequest(url, 'GET', webUrl, 'cloud'),
    { kind: 'passthrough' },
    `Expected cloud passthrough for ${url}`,
  )
}

// resolveBundledAssetRequest tests — bundled variant
assert.deepEqual(resolveBundledAssetRequest('https://fungame.farfarfun.com/api', 'GET', webUrl, 'bundled'), { kind: 'passthrough' })
assert.deepEqual(resolveBundledAssetRequest('https://fungame.farfarfun.com/api/v1/user/profile?lang=zh', 'GET', webUrl, 'bundled'), { kind: 'passthrough' })
assert.deepEqual(resolveBundledAssetRequest('https://fungame.farfarfun.com/play/2048', 'POST', webUrl, 'bundled'), { kind: 'passthrough' })
assert.deepEqual(resolveBundledAssetRequest('https://fungame.farfarfun.com/assets/app.js', 'PUT', webUrl, 'bundled'), { kind: 'passthrough' })
assert.deepEqual(resolveBundledAssetRequest('https://id.farfarfun.com/login/oauth/authorize', 'GET', webUrl, 'bundled'), { kind: 'passthrough' })

// resolveBundledAssetRequest tests — offline variant (blocks /api, non-GET/HEAD, and cross-origin)
assert.deepEqual(resolveBundledAssetRequest('https://fungame.farfarfun.com/api', 'GET', webUrl, 'offline'), { kind: 'offline_blocked' })
assert.deepEqual(resolveBundledAssetRequest('https://fungame.farfarfun.com/api/v1/user/profile?lang=zh', 'GET', webUrl, 'offline'), { kind: 'offline_blocked' })
assert.deepEqual(resolveBundledAssetRequest('https://fungame.farfarfun.com/api/v1/score', 'POST', webUrl, 'offline'), { kind: 'offline_blocked' })
assert.deepEqual(resolveBundledAssetRequest('https://fungame.farfarfun.com/play/2048', 'POST', webUrl, 'offline'), { kind: 'offline_blocked' })
assert.deepEqual(resolveBundledAssetRequest('https://fungame.farfarfun.com/assets/app.js', 'PUT', webUrl, 'offline'), { kind: 'offline_blocked' })
assert.deepEqual(resolveBundledAssetRequest('https://id.farfarfun.com/login/oauth/authorize', 'GET', webUrl, 'offline'), { kind: 'offline_blocked' })
assert.deepEqual(resolveBundledAssetRequest('https://cdn.example.com/script.js', 'GET', webUrl, 'offline'), { kind: 'offline_blocked' })

// Shared bundled + offline static asset, SPA fallback, /sw.js, and traversal tests
for (const localVariant of ['bundled', 'offline']) {
  assert.deepEqual(resolveBundledAssetRequest('https://fungame.farfarfun.com/sw.js', 'GET', webUrl, localVariant), { kind: 'not_found' })
  assert.deepEqual(resolveBundledAssetRequest('https://fungame.farfarfun.com/sw.js?v=1', 'GET', webUrl, localVariant), { kind: 'not_found' })
  assert.deepEqual(resolveBundledAssetRequest('https://fungame.farfarfun.com/../etc/passwd', 'GET', webUrl, localVariant), { kind: 'not_found' })
  assert.deepEqual(resolveBundledAssetRequest('https://fungame.farfarfun.com/assets/../../secret', 'GET', webUrl, localVariant), { kind: 'not_found' })
  assert.deepEqual(resolveBundledAssetRequest('https://fungame.farfarfun.com/%2e%2e/secret', 'GET', webUrl, localVariant), { kind: 'not_found' })
  assert.deepEqual(resolveBundledAssetRequest('https://fungame.farfarfun.com/assets/%2E%2E%2Fsecret', 'GET', webUrl, localVariant), { kind: 'not_found' })

  assert.deepEqual(
    resolveBundledAssetRequest('https://fungame.farfarfun.com/', 'GET', webUrl, localVariant),
    { kind: 'asset', rawFilePath: 'web/index.html', fallbackToIndex: false },
  )
  assert.deepEqual(
    resolveBundledAssetRequest('https://fungame.farfarfun.com', 'GET', webUrl, localVariant),
    { kind: 'asset', rawFilePath: 'web/index.html', fallbackToIndex: false },
  )
  assert.deepEqual(
    resolveBundledAssetRequest('https://fungame.farfarfun.com/offline', 'GET', webUrl, localVariant),
    { kind: 'asset', rawFilePath: 'web/offline', fallbackToIndex: true },
  )
  assert.deepEqual(
    resolveBundledAssetRequest('https://fungame.farfarfun.com/play/2048?mode=daily#top', 'GET', webUrl, localVariant),
    { kind: 'asset', rawFilePath: 'web/play/2048', fallbackToIndex: true },
  )
  assert.deepEqual(
    resolveBundledAssetRequest('https://fungame.farfarfun.com/discover/', 'GET', webUrl, localVariant),
    { kind: 'asset', rawFilePath: 'web/discover', fallbackToIndex: true },
  )
  assert.deepEqual(
    resolveBundledAssetRequest('https://fungame.farfarfun.com/api-docs', 'GET', webUrl, localVariant),
    { kind: 'asset', rawFilePath: 'web/api-docs', fallbackToIndex: true },
  )
  assert.deepEqual(
    resolveBundledAssetRequest('https://fungame.farfarfun.com/wasm/fungame_core.wasm', 'GET', webUrl, localVariant),
    { kind: 'asset', rawFilePath: 'web/wasm/fungame_core.wasm', fallbackToIndex: false },
  )
  assert.deepEqual(
    resolveBundledAssetRequest('https://fungame.farfarfun.com/wasm/fungame_core.wasm', 'HEAD', webUrl, localVariant),
    { kind: 'asset', rawFilePath: 'web/wasm/fungame_core.wasm', fallbackToIndex: false },
  )
  assert.deepEqual(
    resolveBundledAssetRequest('https://fungame.farfarfun.com/assets/app-1234.js', 'GET', webUrl, localVariant),
    { kind: 'asset', rawFilePath: 'web/assets/app-1234.js', fallbackToIndex: false },
  )
  assert.deepEqual(
    resolveBundledAssetRequest('https://fungame.farfarfun.com/offline/v1/manifest.json', 'GET', webUrl, localVariant),
    { kind: 'asset', rawFilePath: 'web/offline/v1/manifest.json', fallbackToIndex: false },
  )
}

console.log(
  `HarmonyOS ArkWeb shell verified (${required.length} required files, variant=${SHELL_VARIANT}, bundleName=${expectedBundleName}, origin guard + 3-variant router/startUrl/offlineFlag tests OK).`,
)
