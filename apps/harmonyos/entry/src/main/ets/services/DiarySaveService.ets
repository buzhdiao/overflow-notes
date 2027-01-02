import { DiaryHistory } from '../database/DiaryHistory'
import { DiaryStore } from '../database/DiaryStore'
import { Diary, validCards } from '../model/Diary'
import { queueBackup } from '../common/BackupQueue'

// 一个页面只有一个保存队列，页面在切换日期和路由前等待 flush。
export class DiarySaveService {
  private timer: number = -1
  private revision: number = 0
  private saved: number = 0
  private writing: Promise<boolean> | null = null
  private snapshotAt: number = 0
  private store: DiaryStore

  constructor(store: DiaryStore) {
    this.store = store
  }

  clean(): boolean {
    return this.revision === this.saved
  }

  saving(): boolean {
    return this.writing !== null
  }

  checkpoint(): void {
    this.snapshotAt = 0
  }

  changed(): void {
    this.revision++
  }

  schedule(save: () => void): void {
    this.changed()
    clearTimeout(this.timer)
    this.timer = setTimeout(save, 600)
  }

  private async write(entry: Diary, status: (value: string) => void): Promise<boolean> {
    try {
      while (!this.clean()) {
        const version = this.revision
        status('保存中…')
        if (Date.now() - this.snapshotAt >= 300000) {
          await new DiaryHistory().snapshot(entry.day)
          this.snapshotAt = Date.now()
        }
        await this.store.save(entry)
        entry.removed = false
        this.saved = version
        queueBackup()
      }
      status(entry.hasContent() ? '已保存' : '输入后自动保存')
      return true
    } catch (_) {
      status('保存失败，请重试')
      return false
    } finally {
      this.writing = null
    }
  }

  async flush(entry: Diary, status: (value: string) => void): Promise<boolean> {
    clearTimeout(this.timer)
    if (this.writing) return this.writing
    if (this.clean()) return true
    if (!validCards(entry.cards, entry.photos)) {
      status('卡片内容无效或过长，未保存')
      return false
    }
    this.writing = this.write(entry, status)
    return this.writing
  }
}
