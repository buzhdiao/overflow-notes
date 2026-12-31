import { relationalStore } from '@kit.ArkData'
import { cryptoFramework } from '@kit.CryptoArchitectureKit'
import { fileIo } from '@kit.CoreFileKit'
import { util } from '@kit.ArkTS'
import { DatabaseHelper } from '../database/DatabaseHelper'
import { DiaryStore } from '../database/DiaryStore'
import { dayKey, localDay } from '../model/Diary'
import { ArchiveOutput, saveArchive } from './ArchiveOutput'
import { RestoreOptions } from './DiaryMerge'
import { ArchiveSource, writeArchive } from './DiaryBackup'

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

export async function setAutoEnabled(enabled: boolean): Promise<void> {
  const config = await readConfig()
  const db = DatabaseHelper.getInstance().getStore()
  // 密钥只保存在本机加密数据库中，关闭自动备份仍可恢复已有文件。
  if (!config.password && enabled) {
    const random = await cryptoFramework.createRandom().generateRandom(32)
    const password = new util.Base64Helper().encodeToStringSync(random.data)
    random.data.fill(0)
    await db.executeSql('INSERT OR IGNORE INTO auto_backup VALUES (1,1,?)', [password])
  }
  await db.executeSql('UPDATE auto_backup SET enabled=? WHERE id=1', [enabled ? 1 : 0])
}

export function autoFiles(files: string[]): string[] {
  return files.filter((name: string) => {
    const date = name.slice(5, 15)
    return /^auto-\d{4}-\d{2}-\d{2}\.pdca$/.test(name) && dayKey(localDay(date)) === date
  }).sort().reverse()
}

export async function localBackups(context: Context): Promise<string[]> {
  return autoFiles(await fileIo.listFile(context.filesDir))
}

// 前台和后台任务可能同时运行。发布时才短暂持有写锁，避免旧快照覆盖刚生成的新文件。
async function publishAuto(temp: string, target: string, revision: number): Promise<boolean> {
  const db = DatabaseHelper.getInstance().getStore()
  const tx = await db.createTransaction()
  try {
    await tx.execute('UPDATE auto_status SET archived=archived WHERE id=1')
    const rows = await db.querySql(`SELECT s.revision,b.enabled
      FROM auto_status s JOIN auto_backup b ON b.id=s.id WHERE s.id=1`)
    let current = false
    try {
      current = rows.goToFirstRow() && rows.getLong(0) === revision && rows.getLong(1) === 1
    } finally {
      rows.close()
    }
    if (current) {
      await fileIo.rename(temp, target)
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
  const name = 'auto-' + dayKey(new Date()) + '.pdca'
  const dir = context.filesDir + '/'
  const all = await fileIo.listFile(context.filesDir)
  // 仅清理往日中断留下的加密临时文件，避免删除另一进程正在生成的备份。
  for (const file of all) {
    if (file < name && /^auto-\d{4}-\d{2}-\d{2}\.pdca\.[0-9a-f-]{36}\.tmp$/i.test(file)) await fileIo.unlink(dir + file)
  }
  const files = autoFiles(all)
  if (status.pending || !files.includes(name)) {
    const temp = dir + name + '.' + util.generateRandomUUID() + '.tmp'
    try {
      await saveArchive(temp, true, async (output: ArchiveOutput) => {
        await writeArchive(output, store, config.password, () => {})
      })
      if (!await publishAuto(temp, dir + name, status.revision)) return false
    } finally {
      try { await fileIo.unlink(temp) } catch (_) {}
    }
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
  if (!autoFiles([name]).length) throw new Error('Invalid backup name')
  return new ArchiveSource(context.filesDir + '/' + name, false)
}

export async function restoreLocal(source: ArchiveSource, store: DiaryStore,
  progress: (message: string) => void, skipConflicts: boolean, options: RestoreOptions): Promise<string> {
  const config = await readConfig()
  return source.read(store, config.password, progress, skipConflicts, options)
}
