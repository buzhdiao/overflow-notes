import { DiaryMerge } from './DiaryMerge'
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

async function importCredential(tx: relationalStore.Transaction, first: PrivateRecord): Promise<boolean> {
  const rows = await tx.querySql("SELECT salt, encrypted FROM private_diary WHERE stamp='key'")
  try {
    if (rows.goToFirstRow()) return rows.getString(0) === first.salt && rows.getString(1) === first.encrypted
  } finally {
    rows.close()
  }
  await tx.execute("INSERT INTO private_diary VALUES ('key', ?, ?)", [first.salt, first.encrypted])
  return true
}

export async function restorePrivate(stream: BackupStream, merge: DiaryMerge): Promise<boolean> {
  const first = JSON.parse(await stream.readText()) as PrivateRecord
  if (first.stamp !== 'key' || typeof first.salt !== 'string' || !first.salt ||
    typeof first.encrypted !== 'string' || !first.encrypted) throw new Error('Invalid protected data')
  const tx = merge.transaction()
  let conflict = false
  let checked = false
  let previous = ''
  let text = await stream.readText()
  while (text !== 'ENDPRIVATE') {
    const item = JSON.parse(text) as PrivateRecord
    if (typeof item.stamp !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(item.stamp) ||
      dayKey(localDay(item.stamp)) !== item.stamp || item.stamp <= previous ||
      typeof item.encrypted !== 'string' || !item.encrypted) throw new Error('Invalid protected entry')
    previous = item.stamp
    const selected = merge.options.privateDiary && merge.inRange(item.stamp)
    // 没选中任何隐私日记时，不能写入或比对该区的独立密钥。
    if (selected && !checked) {
      conflict = !await importCredential(tx, first)
      checked = true
    }
    if (selected && !conflict) {
      await tx.execute(`INSERT OR IGNORE INTO private_diary SELECT ?, '', ?
        WHERE NOT EXISTS (SELECT 1 FROM private_removed WHERE stamp=?)`, [item.stamp, item.encrypted, item.stamp])
    }
    text = await stream.readText()
  }
  // 兼容仅设置了密码、尚无日记的旧备份。限定日期时不导入空区。
  if (!previous && merge.options.privateDiary && !merge.options.startDay && !merge.options.endDay) {
    return !await importCredential(tx, first)
  }
  return conflict
}
