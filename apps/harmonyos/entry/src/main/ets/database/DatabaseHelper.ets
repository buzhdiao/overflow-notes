import { relationalStore } from '@kit.ArkData'

import { migrateDiary } from './DiarySchema'
import { openEncryptedStore } from './EncryptedStore'

const SQL_CREATE_TABLE = `
  CREATE TABLE IF NOT EXISTS notes (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    title TEXT NOT NULL, content TEXT NOT NULL, tags TEXT DEFAULT '',
    pinned INTEGER DEFAULT 0, created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL,
    type TEXT DEFAULT 'note'
  )
`

export class DatabaseHelper {
  private store: relationalStore.RdbStore | null = null
  private static instance: DatabaseHelper | null = null
  private initPromise: Promise<void> | null = null

  static getInstance(): DatabaseHelper {
    if (!DatabaseHelper.instance) DatabaseHelper.instance = new DatabaseHelper()
    return DatabaseHelper.instance
  }

  async initialize(context: Context): Promise<void> {
    if (this.store) return
    if (this.initPromise) return this.initPromise
    this.initPromise = (async () => {
      try {
        const store = await openEncryptedStore(context)
        try {
          await store.executeSql(SQL_CREATE_TABLE)
          await migrateDiary(store)
          this.store = store
        } catch (e) {
          await store.close()
          throw new Error(String(e))
        }
        console.info('[OverflowNotes] database initialized')
      } catch (e) {
        console.error('[OverflowNotes] initialize error:', JSON.stringify(e))
        this.initPromise = null
        throw new Error(String(e))
      }
    })()
    return this.initPromise
  }

  getStore(): relationalStore.RdbStore {
    if (!this.store) throw new Error('Database not initialized')
    return this.store
  }
}
