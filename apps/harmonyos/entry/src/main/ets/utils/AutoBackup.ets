import { relationalStore } from '@kit.ArkData'
import { cryptoFramework } from '@kit.CryptoArchitectureKit'
import { fileIo } from '@kit.CoreFileKit'
import { util } from '@kit.ArkTS'
import { DatabaseHelper } from '../database/DatabaseHelper'
import { DiaryStore } from '../database/DiaryStore'
import { dayKey, localDay } from '../model/Diary'
import { ArchiveOutput, saveArchive } from './ArchiveOutput'
import { RestoreOptions } from './DiaryMerge'
import { ArchiveSource, writeArchive, mergeFile } from './DiaryBackup'

class LocalConfig {
  enabled: boolean = false
  password: string = ''
}

export class AutoStatus {
  pending: boolean = true
  saved: number = 0
  revision: number = 0
}

let tracked: relationalStore.RdbStore | undefined = undefined

// 追踪所有参与备份的业务表，包括从其他页面提交的笔记和天气。
// 事务撤销时版本号一并撤销，预览不会触发新一轮备份。
async function trackChanges(): Promise<void> {
  const db = DatabaseHelper.getInstance().getStore()
  if (tracked === db) return
  await db.executeSql(`CREATE TABLE IF NOT EXISTS auto_status (
    id INTEGER PRIMARY KEY, revision INTEGER NOT NULL, archived INTEGER NOT NULL, saved INTEGER NOT NULL)`)
  await db.executeSql('INSERT OR IGNORE INTO auto_status VALUES (1,0,-1,0)')
  for (const table of ['diary', 'diary_incoming', 'daily_weather', 'diary_reviews', 'notebooks', 'notes', 'private_diary']) {
    for (const event of ['INSERT', 'UPDATE', 'DELETE']) {
      await db.executeSql('CREATE TRIGGER IF NOT EXISTS auto_' + table + '_' + event +
        ' AFTER ' + event + ' ON ' + table +
        ' BEGIN UPDATE auto_status SET revision=revision+1 WHERE id=1; END')
    }
  }
  tracked = db
}

export async function autoStatus(): Promise<AutoStatus> {
  await trackChanges()
  const rows = await DatabaseHelper.getInstance().getStore().querySql(
    'SELECT revision,archived,saved FROM auto_status WHERE id=1')
  try {
    const status = new AutoStatus()
    if (rows.goToFirstRow()) {
      status.revision = rows.getLong(0)
      status.saved = rows.getLong(2)
      status.pending = status.revision !== rows.getLong(1) ||
        dayKey(new Date(status.saved)) !== dayKey(new Date())
    }
    return status
  } finally {
    rows.close()
  }
}

async function readConfig(): Promise<LocalConfig> {
  const db = DatabaseHelper.getInstance().getStore()
  await db.executeSql(`CREATE TABLE IF NOT EXISTS auto_backup (
    id INTEGER PRIMARY KEY, enabled INTEGER NOT NULL, password TEXT NOT NULL)`)
  const config = new LocalConfig()
  const rows = await db.querySql('SELECT enabled, password FROM auto_backup WHERE id=1')
  try {
    if (rows.goToFirstRow()) {
      config.enabled = rows.getLong(0) === 1
      config.password = rows.getString(1)
    }
  } finally {
    rows.close()
  }
  return config
}

export async function autoEnabled(): Promise<boolean> {
  return (await readConfig()).enabled
}

async function localPassword(): Promise<string> {
  const config = await readConfig()
  if (config.password) return config.password
  // 创建恢复前备份不应打开自动备份。并发调用以实际入库的密钥为准。
  const random = await cryptoFramework.createRandom().generateRandom(32)
  const password = new util.Base64Helper().encodeToStringSync(random.data)
  random.data.fill(0)
  await DatabaseHelper.getInstance().getStore().executeSql('INSERT OR IGNORE INTO auto_backup VALUES (1,0,?)', [password])
  const saved = await readConfig()
  if (!saved.password) throw new Error('Missing local backup key')
  return saved.password
}

export async function setAutoEnabled(enabled: boolean): Promise<void> {
  if (enabled) await localPassword()
  else await readConfig()
  await DatabaseHelper.getInstance().getStore().executeSql('UPDATE auto_backup SET enabled=? WHERE id=1', [enabled ? 1 : 0])
}

export async function extendedRetention(): Promise<boolean> {
  const db = DatabaseHelper.getInstance().getStore()
  await db.executeSql('CREATE TABLE IF NOT EXISTS backup_retention (id INTEGER PRIMARY KEY, enabled INTEGER NOT NULL)')
  const rows = await db.querySql('SELECT enabled FROM backup_retention WHERE id=1')
  try {
    return rows.goToFirstRow() && rows.getLong(0) === 1
  } finally {
    rows.close()
  }
}

export async function setExtendedRetention(value: boolean): Promise<void> {
  if (value === await extendedRetention()) return
  await trackChanges()
  const tx = await DatabaseHelper.getInstance().getStore().createTransaction()
  try {
    await tx.execute('INSERT OR REPLACE INTO backup_retention VALUES (1,?)', [value ? 1 : 0])
    await tx.execute('UPDATE auto_status SET revision=revision+1 WHERE id=1')
    await tx.commit()
  } catch (error) {
    await tx.rollback()
    throw new Error(String(error))
  }
}

function datedFiles(files: string[], prefix: string): string[] {
  return files.filter((name: string) => {
    if (!name.startsWith(prefix)) return false
    const date = name.slice(prefix.length, -5)
    return /^\d{4}-\d{2}-\d{2}$/.test(date) && name.endsWith('.pdca') && dayKey(localDay(date)) === date
  }).sort().reverse()
}

export function autoFiles(files: string[]): string[] {
  return datedFiles(files, 'auto-')
}

function safetyFiles(files: string[]): string[] {
  return files.filter((name: string) => /^before-restore-\d{13}\.pdca$/.test(name)).sort().reverse()
}

function listedFiles(files: string[]): string[] {
  return safetyFiles(files).concat(autoFiles(files), datedFiles(files, 'weekly-'), datedFiles(files, 'monthly-'))
}

export function localBackupLabel(name: string): string {
  if (safetyFiles([name]).length) return '恢复前 · ' + new Date(Number(name.slice(15, -5))).toLocaleString()
  if (name.startsWith('weekly-')) return '周备份 · ' + name.slice(7, -5)
  if (name.startsWith('monthly-')) return '月备份 · ' + name.slice(8, -5)
  return '每日备份 · ' + name.slice(5, -5)
}

export async function localBackups(context: Context): Promise<string[]> {
  return listedFiles(await fileIo.listFile(context.filesDir))
}

async function verifiedBackup(temp: string, store: DiaryStore, password: string): Promise<string> {
  const digest = await saveArchive(temp, true, async (output: ArchiveOutput) => {
    await writeArchive(output, store, password, () => {})
  })
  // 摘要验证写入，回滚预演额外验证密码、格式和数据能否恢复。
  const options = new RestoreOptions()
  options.preview = true
  const file = await fileIo.open(temp, fileIo.OpenMode.READ_ONLY)
  try {
    await mergeFile(file.fd, store, false, password, () => {}, false, options)
  } finally {
    await fileIo.close(file)
  }
  return digest
}

// 同日临时件可能由另一进程写入。只处理本应用生成、日期早于今天的临时文件。
async function removeOldTemps(dir: string, files: string[], day: string): Promise<void> {
  for (const file of files) {
    const match = /^(.+\.pdca)\.[0-9a-f-]{36}\.tmp$/i.exec(file)
    if (!match || !listedFiles([match[1]]).length) continue
    const stamp = match[1].startsWith('before-restore-') ?
      dayKey(new Date(Number(match[1].slice(15, -5)))) : match[1].slice(-15, -5)
    if (stamp < day) {
      try { await fileIo.unlink(dir + file) } catch (_) {}
    }
  }
}

let savingSafety: boolean = false

export async function saveSafetyBackup(context: Context, store: DiaryStore, sourceName: string): Promise<void> {
  if (savingSafety) throw new Error('Safety backup in progress')
  savingSafety = true
  try {
    const password = await localPassword()
    const revision = (await autoStatus()).revision
    const dir = context.filesDir + '/'
    const all = await fileIo.listFile(context.filesDir)
    await removeOldTemps(dir, all, dayKey(new Date()))
    const files = safetyFiles(all)
    const source = sourceName.slice(sourceName.lastIndexOf('/') + 1)
    let stamp = Date.now()
    while (files.includes('before-restore-' + stamp + '.pdca') || source === 'before-restore-' + stamp + '.pdca') stamp++
    const path = dir + 'before-restore-' + stamp + '.pdca'
    const temp = path + '.' + util.generateRandomUUID() + '.tmp'
    try {
      await verifiedBackup(temp, store, password)
      if ((await autoStatus()).revision !== revision) throw new Error('Diary changed during safety backup')
      await fileIo.rename(temp, path)
    } finally {
      try { await fileIo.unlink(temp) } catch (_) {}
    }
    const keep = files.includes(source) ? source : files[0]
    for (const old of files) {
      if (old !== keep) await fileIo.unlink(dir + old)
    }
  } finally {
    savingSafety = false
  }
}

// 扩展留存使用刚通过预演的同一份密文。逐块复制并再次比对摘要，避免将不同版本混在一起。
async function copyVerified(source: string, target: string, digest: string): Promise<void> {
  const file = await fileIo.open(source, fileIo.OpenMode.READ_ONLY)
  try {
    const copied = await saveArchive(target, true, async (output: ArchiveOutput) => {
      const buffer = new ArrayBuffer(192 * 1024)
      while (true) {
        const count = await fileIo.read(file.fd, buffer)
        if (!count) break
        await output.write(new Uint8Array(buffer, 0, count))
      }
    })
    if (copied !== digest) throw new Error('Backup copy mismatch')
  } finally {
    await fileIo.close(file)
  }
}

async function trimPeriods(dir: string, files: string[], weekly: boolean): Promise<void> {
  const prefix = weekly ? 'weekly-' : 'monthly-'
  const kept = new Set<string>()
  for (const name of datedFiles(files, prefix)) {
    const day = localDay(name.slice(prefix.length, -5))
    if (weekly) day.setDate(day.getDate() - (day.getDay() + 6) % 7)
    const period = weekly ? dayKey(day) : dayKey(day).slice(0, 7)
    if (kept.has(period) || kept.size >= (weekly ? 4 : 12)) await fileIo.unlink(dir + name)
    else kept.add(period)
  }
}

// 前台和后台任务可能同时运行。发布时才短暂持有写锁，避免旧快照覆盖刚生成的新文件。
async function publishAuto(targets: string[], suffix: string, revision: number): Promise<boolean> {
  const db = DatabaseHelper.getInstance().getStore()
  const tx = await db.createTransaction()
  try {
    await tx.execute('UPDATE auto_status SET archived=archived WHERE id=1')
    const rows = await tx.querySql(`SELECT s.revision,b.enabled
      FROM auto_status s JOIN auto_backup b ON b.id=s.id WHERE s.id=1`)
    let current = false
    try {
      current = rows.goToFirstRow() && rows.getLong(0) === revision && rows.getLong(1) === 1
    } finally {
      rows.close()
    }
    if (current) {
      for (const target of targets) await fileIo.rename(target + suffix, target)
      await tx.execute('UPDATE auto_status SET archived=?,saved=? WHERE id=1', [revision, Date.now()])
    }
    await tx.commit()
    return current
  } catch (error) {
    await tx.rollback()
    throw new Error(String(error))
  }
}

async function generateAuto(context: Context, store: DiaryStore): Promise<boolean> {
  const config = await readConfig()
  if (!config.enabled) return true
  const status = await autoStatus()
  const day = dayKey(new Date())
  const name = 'auto-' + day + '.pdca'
  const extended = await extendedRetention()
  const dir = context.filesDir + '/'
  const all = await fileIo.listFile(context.filesDir)
  await removeOldTemps(dir, all, day)
  const files = autoFiles(all)
  if (status.pending || !files.includes(name)) {
    const targets = [dir + name]
    if (extended) targets.push(dir + 'weekly-' + day + '.pdca', dir + 'monthly-' + day + '.pdca')
    const suffix = '.' + util.generateRandomUUID() + '.tmp'
    try {
      const digest = await verifiedBackup(targets[0] + suffix, store, config.password)
      for (const target of targets.slice(1)) await copyVerified(targets[0] + suffix, target + suffix, digest)
      if (!await publishAuto(targets, suffix, status.revision)) return false
    } finally {
      for (const target of targets) {
        try { await fileIo.unlink(target + suffix) } catch (_) {}
      }
    }
  }
  if (extended) {
    const latest = await fileIo.listFile(context.filesDir)
    await trimPeriods(dir, latest, true)
    await trimPeriods(dir, latest, false)
  }
  for (const old of files.filter((file: string) => file !== name).slice(6)) await fileIo.unlink(dir + old)
  return true
}

let running: Promise<void> | undefined = undefined
let requested: boolean = false

async function runPending(context: Context, store: DiaryStore): Promise<void> {
  do {
    requested = false
    // 写入期间版本变化时再取一次快照。持续修改则等待下一次排队，避免无限重试。
    if (!await generateAuto(context, store) && !requested) await generateAuto(context, store)
  } while (requested)
}

export async function runAutoBackup(context: Context, store: DiaryStore, force: boolean = false): Promise<void> {
  if (force) {
    await trackChanges()
    await DatabaseHelper.getInstance().getStore().executeSql('UPDATE auto_status SET archived=-1 WHERE id=1')
  }
  if (running) {
    requested = true
    return running
  }
  running = runPending(context, store)
  try {
    await running
  } finally {
    running = undefined
  }
}

export function localSource(context: Context, name: string): ArchiveSource {
  if (!listedFiles([name]).length) throw new Error('Invalid backup name')
  return new ArchiveSource(context.filesDir + '/' + name, false)
}

export async function restoreLocal(source: ArchiveSource, store: DiaryStore,
  progress: (message: string) => void, skipConflicts: boolean, options: RestoreOptions): Promise<string> {
  const config = await readConfig()
  return source.read(store, config.password, progress, skipConflicts, options)
}
