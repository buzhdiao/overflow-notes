// 引用检查涵盖路由、Ability、测试清单、字体以及本地 ArkTS 模块。
const assert = require('node:assert/strict')
const fs = require('node:fs')
const path = require('node:path')
const ts = require('typescript')
process.chdir(__dirname + '/../apps/harmonyos/entry/src/main')
const seen = new Set()
function scan(file) {
  const absolute = path.resolve(file)
  if (seen.has(absolute)) return
  seen.add(absolute)
  const source = fs.readFileSync(absolute, 'utf8')
  for (const [, names, modulePath] of source.matchAll(/import\s*\{([^}]+)\}\s*from ['"](\.[^'"]+)['"]/g)) {
    const file = path.resolve(path.dirname(absolute), modulePath + '.ets')
    const exported = fs.readFileSync(file, 'utf8')
    for (const member of names
      .split(',')
      .map((name) => name.trim().split(' as ')[0])
      .filter(Boolean)) {
      const declaration = new RegExp(
        'export (?:async )?(?:interface|struct|class|enum|function|const|type) ' + member + '\\b',
      )
      assert.ok(declaration.test(exported), file + ' missing ' + member)
    }
  }
  for (const [, name] of source.matchAll(/from ['"](\.[^'"]+)['"]/g)) {
    scan(path.resolve(path.dirname(absolute), name + '.ets'))
  }
  for (const [, name] of source.matchAll(/\$rawfile\(['"]([^'"]+)['"]\)/g)) {
    assert.ok(fs.existsSync('resources/rawfile/' + name), name)
  }
}
const mod = JSON.parse(fs.readFileSync('module.json5', 'utf8')).module
for (const item of mod.abilities.concat(mod.extensionAbilities)) scan(item.srcEntry)
for (const route of JSON.parse(fs.readFileSync('resources/base/profile/main_pages.json', 'utf8')).src) {
  scan('ets/' + route + '.ets')
}
scan('../test/List.test.ets')
scan('../ohosTest/ets/test/List.test.ets')
console.log('本地源码依赖和资源入口检查通过，共 ' + seen.size + ' 个模块')

function source(name) {
  return fs
    .readFileSync('ets/' + name + '.ets', 'utf8')
    .replace(/^import .*$/gm, '')
    .replaceAll('export default ', '')
    .replaceAll('export ', '')
}
const code =
  ['model/Diary', 'common/DailySchedule', 'entryability/DailyWork'].map(source).join('\n') +
  '\nreturn { DailyWork, scheduleDaily, nextOne }'
const compiled = ts.transpileModule(code, {
  reportDiagnostics: true,
  compilerOptions: { target: ts.ScriptTarget.ES2022 },
})
assert.deepEqual(compiled.diagnostics, [])
const jobs = [],
  calls = []
class Store {
  async ensureThrough() {
    calls.push('day')
  }
}
let permission = false
const { DailyWork, scheduleDaily, nextOne } = new Function(
  'WorkSchedulerExtensionAbility',
  'DiaryStore',
  'workScheduler',
  'openDiary',
  'backgroundAllowed',
  'collectToday',
  'runAutoBackup',
  compiled.outputText,
)(
  class {},
  Store,
  { obtainAllWorks: () => jobs, startWork: (job) => jobs.push(job) },
  async () => {},
  () => permission,
  async () => {
    calls.push('location')
    throw Error('offline')
  },
  async () => {
    calls.push('backup')
  },
)
;(async () => {
  const work = new DailyWork()
  const context = { applicationInfo: { name: 'test' } }
  await scheduleDaily(context)
  await scheduleDaily(context)
  assert.equal(jobs.length, 1)
  assert.equal(nextOne(new Date(2024, 2, 10, 1)).getHours(), 1)
  assert.equal(nextOne(new Date(2024, 2, 10, 1)).getDate(), 11)
  await work.run()
  assert.deepEqual(calls, ['day', 'backup'])
  permission = true
  await assert.rejects(work.run(), /offline/)
  assert.deepEqual(calls.slice(2), ['day', 'location', 'backup'])
  work.onWorkStop()
  await work.run()
  assert.equal(calls.length, 6)
  console.log('调度去重、天气权限与失败后独立备份通过')
})().catch((error) => {
  console.error(error)
  process.exit(1)
})
