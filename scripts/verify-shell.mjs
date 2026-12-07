import fs from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..')
const required = [
  'AppScope/app.json5',
  'build-profile.json5',
  'oh-package.json5',
  'hvigorfile.ts',
  'entry/src/main/module.json5',
  'entry/src/main/ets/entryability/EntryAbility.ets',
  'entry/src/main/ets/pages/Index.ets',
  'entry/src/main/ets/bridge/WebBridge.ets',
  'entry/src/main/ets/core/Config.ets',
]
for (const rel of required) {
  const full = path.join(root, rel)
  if (!fs.existsSync(full)) {
    throw new Error(`Missing required HarmonyOS ArkWeb file: ${rel}`)
  }
}
console.log(`fungame-harmony-web shell verified (${required.length} files OK)`)
