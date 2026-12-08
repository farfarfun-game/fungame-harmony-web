#!/usr/bin/env node
import fs from 'node:fs'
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
if (!indexSrc.includes('onInterceptRequest') || !indexSrc.includes('application/wasm') || !indexSrc.includes('onBackPress')) {
  throw new Error('Index.ets must implement onInterceptRequest (with application/wasm) and onBackPress')
}
if (!indexSrc.includes('onLoadIntercept') || !indexSrc.includes('allowedOrigins')) {
  throw new Error('Index.ets must enforce DEFAULT_CONFIG.allowedOrigins via onLoadIntercept')
}
if (!indexSrc.includes('isMainFrame')) {
  throw new Error('Index.ets must guard onErrorReceive / onLoadIntercept with isMainFrame()')
}

console.log(`HarmonyOS ArkWeb shell structure verified (${required.length} required files + offline interceptor + origin guard OK).`)
