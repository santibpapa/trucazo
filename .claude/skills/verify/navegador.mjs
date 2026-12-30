// En las sesiones en la nube el Chromium instalado no es el que busca Playwright.
// Este archivo le indica cuál usar, sin tocar las pruebas:
//   NODE_OPTIONS="--import $PWD/.claude/skills/verify/navegador.mjs" npm run check:match-chat:browser
import { existsSync } from 'node:fs'
import { createRequire } from 'node:module'

const executablePath = '/opt/pw-browsers/chromium'
if (existsSync(executablePath)) {
  const { chromium } = createRequire(process.cwd() + '/package.json')('playwright')
  const launch = chromium.launch.bind(chromium)
  const persistent = chromium.launchPersistentContext.bind(chromium)
  chromium.launch = options => launch({ ...options, channel: undefined, executablePath })
  chromium.launchPersistentContext = (folder, options) => persistent(folder, { ...options, channel: undefined, executablePath })
}
