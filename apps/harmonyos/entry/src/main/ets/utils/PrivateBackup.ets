import { dayKey, localDay } from '../model/Diary'
import { relationalStore } from '@kit.ArkData'
import { DatabaseHelper } from '../database/DatabaseHelper'
import { BackupStream } from './BackupStream'

interface PrivateRecord {
  stamp: string
  salt: string
  encrypted: string
}

// 备份仅搬运独立密文。阅读版 ZIP 不访问该表。
export async function writePrivate(stream: BackupStream): Promise<void> {
  const db = DatabaseHelper.getInstance().getStore()
  const rows = await db.querySql(
    "SELECT stamp, salt, encrypted FROM private_diary ORDER BY stamp = 'key' DESC, stamp")
  try {
    let started = false
    while (rows.goToNextRow()) {
      if (!started) {
        await stream.writeText('PRIVATE1')
        started = true
      }
      const item: PrivateRecord = {
        stamp: rows.getString(0), salt: rows.getString(1), encrypted: rows.getString(2)
      }
      await stream.writeText(JSON.stringify(item))
    }
    if (started) await stream.writeText('ENDPRIVATE')
  } finally {
    rows.close()
  }
}

export async function restorePrivate(stream: BackupStream, tx: relationalStore.Transaction,
  skipConflicts: boolean): Promise<boolean> {
  const first = JSON.parse(await stream.readText()) as PrivateRecord
  if (first.stamp !== 'key' || typeof first.salt !== 'string' || !first.salt ||
    typeof first.encrypted !== 'string' || !first.encrypted) throw new Error('Invalid protected data')
  const db = DatabaseHelper.getInstance().getStore()
  let conflict = false
  const rows = await db.querySql("SELECT salt, encrypted FROM private_diary WHERE stamp='key'")
  try {
    if (rows.goToFirstRow() && (rows.getString(0) !== first.salt || rows.getString(1) !== first.encrypted)) {
      if (!skipConflicts) throw new Error('Protected conflict')
      conflict = true
    }
  } finally {
    rows.close()
  }
  if (!conflict) await tx.execute("INSERT OR IGNORE INTO private_diary VALUES ('key', ?, ?)", [first.salt, first.encrypted])
  let previous = ''
  let text = await stream.readText()
  while (text !== 'ENDPRIVATE') {
    const item = JSON.parse(text) as PrivateRecord
    if (typeof item.stamp !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(item.stamp) ||
      dayKey(localDay(item.stamp)) !== item.stamp || item.stamp <= previous ||
      typeof item.encrypted !== 'string' || !item.encrypted) throw new Error('Invalid protected entry')
    previous = item.stamp
    if (!conflict) {
      await tx.execute(`INSERT OR IGNORE INTO private_diary SELECT ?, '', ?
        WHERE NOT EXISTS (SELECT 1 FROM private_removed WHERE stamp=?)`, [item.stamp, item.encrypted, item.stamp])
    }
    text = await stream.readText()
  }
  return conflict
}
