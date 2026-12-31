import { cryptoFramework } from '@kit.CryptoArchitectureKit'
import { fileIo } from '@kit.CoreFileKit'
import { util } from '@kit.ArkTS'
import { DatabaseHelper } from '../database/DatabaseHelper'
import { DiaryStore } from '../database/DiaryStore'
import { dayKey, localDay } from '../model/Diary'
import { ArchiveOutput, saveArchive } from './ArchiveOutput'
import { mergeFile, writeArchive } from './DiaryBackup'

class LocalConfig {
  enabled: boolean = false
  password: string = ''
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

async function generateAuto(context: Context, store: DiaryStore): Promise<void> {
  const config = await readConfig()
  if (!config.enabled) return
  const name = 'auto-' + dayKey(new Date()) + '.pdca'
  const dir = context.filesDir + '/'
  const files = await localBackups(context)
  if (!files.includes(name)) {
    const temp = dir + name + '.' + util.generateRandomUUID() + '.tmp'
    try {
      await saveArchive(temp, true, async (output: ArchiveOutput) => {
        await writeArchive(output, store, config.password, () => {})
      })
      if (!await autoEnabled()) return
      await fileIo.rename(temp, dir + name)
      files.unshift(name)
    } finally {
      try { await fileIo.unlink(temp) } catch (_) {}
    }
  }
  // 仅在今日备份已成功发布后淘汰，删除失败时下一次运行会重试。
  for (const old of files.slice(7)) await fileIo.unlink(dir + old)
}

let running: Promise<void> | undefined = undefined

export async function runAutoBackup(context: Context, store: DiaryStore): Promise<void> {
  if (running) return running
  running = generateAuto(context, store)
  try {
    await running
  } finally {
    running = undefined
  }
}

export async function restoreLocal(context: Context, store: DiaryStore, name: string,
  progress: (message: string) => void, skipConflicts: boolean): Promise<string> {
  if (!autoFiles([name]).length) throw new Error('Invalid backup name')
  const config = await readConfig()
  const file = await fileIo.open(context.filesDir + '/' + name, fileIo.OpenMode.READ_ONLY)
  try {
    return await mergeFile(file.fd, store, false, config.password, progress, skipConflicts)
  } finally {
    await fileIo.close(file)
  }
}
