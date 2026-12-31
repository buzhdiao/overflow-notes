import { relationalStore } from '@kit.ArkData'
import { DatabaseHelper } from './DatabaseHelper'

export class AlbumDay {
  day: string
  names: string[]

  constructor(day: string, names: string[]) {
    this.day = day
    this.names = names
  }
}

export class StorageUsage {
  photos: number = 0
  originalBytes: number = 0
  cacheBytes: number = 0
  orphanCount: number = 0
}

const REFERENCES = "SELECT photos FROM diary WHERE photos<>'[]' UNION ALL SELECT photos FROM diary_history WHERE photos<>'[]'"

export class MediaStore {
  private db: relationalStore.RdbStore = DatabaseHelper.getInstance().getStore()

  async days(before: string): Promise<AlbumDay[]> {
    const rows = await this.db.querySql(`SELECT day,photos FROM diary WHERE removed=0 AND photos<>'[]'
      AND day<? ORDER BY day DESC LIMIT 20`, [before || '9999-12-31'])
    const days: AlbumDay[] = []
    try {
      while (rows.goToNextRow()) {
        days.push(new AlbumDay(rows.getString(0), JSON.parse(rows.getString(1)) as string[]))
      }
      return days
    } finally {
      rows.close()
    }
  }

  async cached(name: string): Promise<ArrayBuffer | null> {
    const rows = await this.db.querySql('SELECT data FROM diary_thumbnails WHERE name=?', [name])
    try {
      if (!rows.goToFirstRow()) return null
      const data = rows.getBlob(0)
      return data.buffer.slice(data.byteOffset, data.byteOffset + data.byteLength)
    } finally {
      rows.close()
    }
  }

  async cache(name: string, data: ArrayBuffer): Promise<void> {
    // 单张不超过 128 KiB，最多 256 张，缓存保存在应用加密数据库中。
    if (data.byteLength > 131072) return
    await this.db.executeSql(`INSERT OR REPLACE INTO diary_thumbnails
      SELECT ?,?,? WHERE EXISTS (SELECT 1 FROM diary_images WHERE name=?)`,
      [name, new Uint8Array(data), Date.now(), name])
    await this.db.executeSql(`DELETE FROM diary_thumbnails WHERE name IN
      (SELECT name FROM diary_thumbnails ORDER BY used DESC,name LIMIT -1 OFFSET 256)`)
  }

  private async references(): Promise<Set<string>> {
    const names = new Set<string>()
    const rows = await this.db.querySql(REFERENCES)
    try {
      while (rows.goToNextRow()) {
        const photos = JSON.parse(rows.getString(0)) as string[]
        if (!Array.isArray(photos)) throw new Error('Invalid image list')
        for (const name of photos) {
          if (typeof name !== 'string') throw new Error('Invalid image reference')
          names.add(name)
        }
      }
      return names
    } finally {
      rows.close()
    }
  }

  // 线性遍历，避免相册每打开一次就对每张图片扫描全部历史版本。
  private async scan(usage: StorageUsage): Promise<string[]> {
    const names = await this.references()
    const orphans: string[] = []
    const rows = await this.db.querySql('SELECT name,SUM(length(data)) FROM diary_images GROUP BY name')
    try {
      while (rows.goToNextRow()) {
        usage.photos++
        usage.originalBytes += rows.getLong(1)
        if (!names.has(rows.getString(0))) orphans.push(rows.getString(0))
      }
      usage.orphanCount = orphans.length
      return orphans
    } finally {
      rows.close()
    }
  }

  async usage(): Promise<StorageUsage> {
    const usage = new StorageUsage()
    await this.scan(usage)
    const rows = await this.db.querySql('SELECT COALESCE(SUM(length(data)),0) FROM diary_thumbnails')
    try {
      if (rows.goToFirstRow()) usage.cacheBytes = rows.getLong(0)
      return usage
    } finally {
      rows.close()
    }
  }

  async clearCache(): Promise<void> {
    await this.db.executeSql('DELETE FROM diary_thumbnails')
  }

  // 仅在日记已完成保存并退出编辑页后调用，不按过期的统计结果删除。
  async removeOrphans(): Promise<void> {
    const orphans = await this.scan(new StorageUsage())
    const tx = await this.db.createTransaction()
    try {
      for (const name of orphans) {
        await tx.execute(`DELETE FROM diary_images WHERE name=?
          AND NOT EXISTS (SELECT 1 FROM diary WHERE instr(photos,?)>0)
          AND NOT EXISTS (SELECT 1 FROM diary_history WHERE instr(photos,?)>0)`, [name, name, name])
      }
      await tx.execute('DELETE FROM diary_thumbnails WHERE name NOT IN (SELECT name FROM diary_images)')
      await tx.commit()
    } catch (_) {
      await tx.rollback()
      throw new Error('Cleanup failed')
    }
  }

  async check(): Promise<boolean> {
    const rows = await this.db.querySql('PRAGMA quick_check')
    try {
      if (!rows.goToFirstRow() || rows.getString(0) !== 'ok') return false
    } finally {
      rows.close()
    }
    const images = await this.db.querySql(`SELECT name,COUNT(*),MIN(part),MAX(part),MIN(length(data)),
      MAX(length(data)), MIN(CASE WHEN length(data)<>196608 THEN part ELSE 2147483647 END)
      FROM diary_images GROUP BY name`)
    const names = new Set<string>()
    try {
      while (images.goToNextRow()) {
        if (images.getLong(2) !== 0 || images.getLong(1) !== images.getLong(3) + 1 || images.getLong(4) <= 0 ||
          images.getLong(5) > 192 * 1024 || images.getLong(6) < images.getLong(3)) return false
        names.add(images.getString(0))
      }
    } finally {
      images.close()
    }
    for (const name of Array.from(await this.references())) {
      if (!names.has(name)) return false
    }
    return true
  }
}
