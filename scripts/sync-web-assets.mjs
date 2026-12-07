import fs from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..')
const webDist = path.resolve(root, '../fungame-web/dist')
const target = path.join(root, 'entry/src/main/resources/rawfile/web')

if (fs.existsSync(path.join(webDist, 'index.html'))) {
  fs.rmSync(target, { recursive: true, force: true })
  fs.cpSync(webDist, target, { recursive: true })
  console.log(`Synced offline web bundle -> ${target}`)
} else {
  console.log('fungame-web/dist not built yet; skipping rawfile/web sync')
}
