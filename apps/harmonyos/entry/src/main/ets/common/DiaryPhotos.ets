import { readBlock } from './BlockIO'
import { fileIo } from '@kit.CoreFileKit'
import { photoAccessHelper } from '@kit.MediaLibraryKit'
import { util } from '@kit.ArkTS'
import { DatabaseHelper } from '../database/DatabaseHelper'

// 不超过结果集单行限制，且非末块可直接拼接成 Base64。
const BLOCK_SIZE = 192 * 1024
const OLD_IMAGE = /^[0-3]_[a-f0-9-]{36}$/i

export async function photoBlocks(name: string, consume: (bytes: Uint8Array) => Promise<void>): Promise<number> {
  const rows = await DatabaseHelper.getInstance().getStore().querySql(
    'SELECT part, data FROM diary_images WHERE name = ? ORDER BY part', [name])
  let count = 0
  let previous = BLOCK_SIZE
  try {
    while (rows.goToNextRow()) {
      const bytes = rows.getBlob(1)
      if (rows.getLong(0) !== count || previous !== BLOCK_SIZE || !bytes.length || bytes.length > BLOCK_SIZE) {
        throw new Error('Incomplete photo')
      }
      previous = bytes.length
      await consume(bytes)
      count++
    }
    return count
  } finally {
    rows.close()
  }
}

export async function photoBuffer(name: string): Promise<ArrayBuffer> {
  const db = DatabaseHelper.getInstance().getStore()
  const size = await db.querySql('SELECT SUM(length(data)) FROM diary_images WHERE name = ?', [name])
  let length = 0
  try {
    if (size.goToFirstRow()) length = size.getLong(0)
  } finally {
    size.close()
  }
  if (length <= 0) throw new Error('Missing image')
  const buffer = new ArrayBuffer(length)
  const bytes = new Uint8Array(buffer)
  let offset = 0
  await photoBlocks(name, async (part: Uint8Array) => {
    bytes.set(part, offset)
    offset += part.length
  })
  if (offset !== length) throw new Error('Incomplete image')
  return buffer
}

export async function discardPhoto(name: string): Promise<void> {
  await DatabaseHelper.getInstance().getStore().executeSql('DELETE FROM diary_images WHERE name = ?', [name])
}

async function importPhoto(uri: string, name: string, verify: boolean): Promise<void> {
  const file = await fileIo.open(uri, fileIo.OpenMode.READ_ONLY)
  try {
    const db = DatabaseHelper.getInstance().getStore()
    const length = (await fileIo.stat(file.fd)).size
    if (length <= 0) throw new Error('Empty photo')
    for (let offset = 0; offset < length; offset += BLOCK_SIZE) {
      const bytes = await readBlock(file.fd, Math.min(length - offset, BLOCK_SIZE))
      const part = offset / BLOCK_SIZE
      await db.executeSql('INSERT OR REPLACE INTO diary_images(name, part, data) VALUES (?, ?, ?)',
        [name, part, bytes])
      if (verify) {
        const check = await db.querySql('SELECT data FROM diary_images WHERE name = ? AND part = ?', [name, part])
        try {
          if (!check.goToFirstRow()) throw new Error('Missing migrated block')
          const saved = check.getBlob(0)
          if (saved.length !== bytes.length) throw new Error('Image size mismatch')
          for (let i = 0; i < bytes.length; i++) {
            if (saved[i] !== bytes[i]) throw new Error('Image verification failed')
          }
        } finally {
          check.close()
        }
      }
    }
    if (verify) {
      await db.executeSql('DELETE FROM diary_images WHERE name=? AND part>=?', [name, Math.ceil(length / BLOCK_SIZE)])
    }
  } finally {
    await fileIo.close(file)
  }
}

export async function migratePhotos(context: Context): Promise<void> {
  await DatabaseHelper.getInstance().getStore().executeSql(`CREATE TABLE IF NOT EXISTS diary_images (
    name TEXT NOT NULL, part INTEGER NOT NULL, data BLOB NOT NULL, PRIMARY KEY(name, part))`)
  // 旧版只在 filesDir 根目录保存 UUID 图片。中断后保留原件，下次启动可重试。
  const files = await fileIo.listFile(context.filesDir)
  for (const name of files) {
    if (!OLD_IMAGE.test(name)) continue
    const path = context.filesDir + '/' + name
    await importPhoto(path, name, true)
    await fileIo.unlink(path)
  }
}

export async function pickPhotos(index: number): Promise<string[]> {
  const options = new photoAccessHelper.PhotoSelectOptions()
  options.MIMEType = photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE
  options.maxSelectNumber = 9
  const selection = await new photoAccessHelper.PhotoViewPicker().select(options)
  const names: string[] = []
  try {
    for (const uri of selection.photoUris) {
      const name = index + '_' + util.generateRandomUUID()
      names.push(name)
      await importPhoto(uri, name, false)
    }
    return names
  } catch (_) {
    for (const name of names) await discardPhoto(name)
    throw new Error('Image import failed')
  }
}
