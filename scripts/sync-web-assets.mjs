#!/usr/bin/env node
import fs from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'

const VARIANT_META = {
  cloud: {
    bundleName: 'com.farfarfun.fungame.web',
    appName: '趣玩游戏·云端版',
    bundlesWebAssets: false,
  },
  bundled: {
    bundleName: 'com.farfarfun.fungame.web.bundled',
    appName: '趣玩游戏·完整版',
    bundlesWebAssets: true,
  },
  offline: {
    bundleName: 'com.farfarfun.fungame.web.offline',
    appName: '趣玩游戏·离线版',
    bundlesWebAssets: true,
  },
}

function parseArgs(argv) {
  let variant = 'bundled'
  let webDist = null
  for (let i = 0; i < argv.length; i++) {
    const arg = argv[i]
    if (arg.startsWith('--variant=')) {
      variant = arg.slice('--variant='.length).trim()
    } else if (arg === '--variant' && i + 1 < argv.length) {
      variant = argv[++i].trim()
    } else if (arg.startsWith('--web-dist=')) {
      webDist = arg.slice('--web-dist='.length).trim()
    } else if (arg === '--web-dist' && i + 1 < argv.length) {
      webDist = argv[++i].trim()
    } else {
      throw new Error(`Unknown argument: ${arg}`)
    }
  }
  if (!Object.prototype.hasOwnProperty.call(VARIANT_META, variant)) {
    throw new Error(`Invalid --variant value "${variant}". Expected "cloud", "bundled", or "offline".`)
  }
  return { variant, webDist }
}

function updateStringJson(filePath, updates) {
  if (!fs.existsSync(filePath)) {
    return false
  }
  const parsed = JSON.parse(fs.readFileSync(filePath, 'utf8'))
  if (!Array.isArray(parsed.string)) {
    return false
  }
  let changed = false
  for (const item of parsed.string) {
    if (item && typeof item.name === 'string' && Object.prototype.hasOwnProperty.call(updates, item.name)) {
      if (item.value !== updates[item.name]) {
        item.value = updates[item.name]
        changed = true
      }
    }
  }
  if (changed) {
    fs.writeFileSync(filePath, `${JSON.stringify(parsed, null, 2)}\n`, 'utf8')
  }
  return changed
}

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..')
const { variant, webDist: explicitWebDist } = parseArgs(process.argv.slice(2))
const meta = VARIANT_META[variant]

// 1. Write Variant.ets
const variantFile = path.join(root, 'entry/src/main/ets/core/Variant.ets')
const variantSource = [
  "export type ShellVariant = 'cloud' | 'bundled' | 'offline';",
  '',
  `export const SHELL_VARIANT: ShellVariant = '${variant}';`,
  '',
].join('\n')
fs.writeFileSync(variantFile, variantSource, 'utf8')

// 2. Update AppScope/app.json5 bundleName
const appJsonPath = path.join(root, 'AppScope/app.json5')
const appJsonRaw = fs.readFileSync(appJsonPath, 'utf8')
const bundleNameRegex = /("bundleName"\s*:\s*)"[^"]*"/
if (!bundleNameRegex.test(appJsonRaw)) {
  throw new Error(`Could not locate "bundleName" in ${appJsonPath}`)
}
const updatedAppJson = appJsonRaw.replace(bundleNameRegex, `$1"${meta.bundleName}"`)
if (updatedAppJson !== appJsonRaw) {
  fs.writeFileSync(appJsonPath, updatedAppJson, 'utf8')
}

// 3. Update app_name (and EntryAbility_label if present) in string.json files
updateStringJson(path.join(root, 'AppScope/resources/base/element/string.json'), {
  app_name: meta.appName,
})
updateStringJson(path.join(root, 'entry/src/main/resources/base/element/string.json'), {
  app_name: meta.appName,
  EntryAbility_label: meta.appName,
})

// 4. Sync or clean rawfile/web
const target = path.join(root, 'entry/src/main/resources/rawfile/web')
if (!meta.bundlesWebAssets) {
  fs.rmSync(target, { recursive: true, force: true })
  console.log(`Configured HarmonyOS ArkWeb shell for variant=${variant} (bundleName=${meta.bundleName}, removed rawfile/web).`)
} else {
  const webDist = explicitWebDist
    ? path.resolve(process.cwd(), explicitWebDist)
    : path.resolve(root, '../fungame-web/dist')
  const indexHtml = path.join(webDist, 'index.html')
  if (fs.existsSync(indexHtml)) {
    fs.rmSync(target, { recursive: true, force: true })
    fs.cpSync(webDist, target, { recursive: true })
    console.log(`Configured HarmonyOS ArkWeb shell for variant=${variant} (bundleName=${meta.bundleName}, synced ${webDist} -> ${target}).`)
  } else if (explicitWebDist) {
    throw new Error(`Specified --web-dist does not contain index.html: ${webDist}`)
  } else {
    console.log(`Configured HarmonyOS ArkWeb shell for variant=${variant} (bundleName=${meta.bundleName}); fungame-web/dist not built yet, skipping rawfile/web sync.`)
  }
}
