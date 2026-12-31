import { relationalStore } from '@kit.ArkData'
import { Note, CreateNoteParams, UpdateNoteParams } from '../model/NoteModel'

import { openEncryptedStore } from './EncryptedStore'

const SQL_CREATE_TABLE = `
  CREATE TABLE IF NOT EXISTS notes (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    title TEXT NOT NULL, content TEXT NOT NULL, tags TEXT DEFAULT '',
    pinned INTEGER DEFAULT 0, created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL,
    type TEXT DEFAULT 'note'
  )
`

const SQL_MIGRATE_ADD_TYPE = `
  ALTER TABLE notes ADD COLUMN type TEXT DEFAULT 'note'
`

const SQL_MIGRATE_ADD_CARD_STYLE = `
  ALTER TABLE notes ADD COLUMN card_style TEXT DEFAULT ''
`

const SQL_CREATE_STUDY_SESSIONS = `
  CREATE TABLE IF NOT EXISTS study_sessions (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    start_time INTEGER NOT NULL,
    end_time INTEGER DEFAULT 0,
    duration INTEGER DEFAULT 0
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

  /**
   * 确保数据库已初始化（多次调用安全，只初始化一次）
   */
  private async ensureReady(): Promise<void> {
    if (this.store) return
    if (this.initPromise) {
      await this.initPromise
      return
    }
    // 如果 initialize 还没被调过，这里不应该发生
    console.warn('[OverflowNotes] ensureReady: initialize() was not called')
  }

  async initialize(context: Context): Promise<void> {
    if (this.store) return
    if (this.initPromise) return this.initPromise
    this.initPromise = (async () => {
      try {
        const store = await openEncryptedStore(context)
        try {
          await store.executeSql(SQL_CREATE_TABLE)
          try { await store.executeSql(SQL_MIGRATE_ADD_TYPE) } catch (_) {}
          try { await store.executeSql(SQL_MIGRATE_ADD_CARD_STYLE) } catch (_) {}
          await store.executeSql(SQL_CREATE_STUDY_SESSIONS)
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

  async createNote(params: CreateNoteParams): Promise<number> {
    try {
      await this.ensureReady()
      const now = Date.now()
      const vb: relationalStore.ValuesBucket = {
        title: params.title, content: params.content, tags: params.tags ?? '',
        pinned: params.pinned ?? 0, created_at: now, updated_at: now,
        type: params.type ?? 'note',
        card_style: params.cardStyle ?? ''
      }
      return await this.getStore().insert('notes', vb)
    } catch (e) {
      console.error('[OverflowNotes] createNote error:', JSON.stringify(e))
      throw new Error(String(e))
    }
  }

  async getNote(id: number): Promise<Note | null> {
    try {
      await this.ensureReady()
      const store = this.getStore()
      const predicates = new relationalStore.RdbPredicates('notes')
      predicates.equalTo('id', id)
      const rs = await store.query(predicates)
      if (rs.goToFirstRow()) { const note = this.rowToNote(rs); rs.close(); return note }
      rs.close(); return null
    } catch (e) {
      console.error('[OverflowNotes] getNote error:', JSON.stringify(e))
      throw new Error(String(e))
    }
  }

  async getAllNotes(): Promise<Note[]> {
    try {
      await this.ensureReady()
      const store = this.getStore()
      const predicates = new relationalStore.RdbPredicates('notes')
      predicates.orderByDesc('pinned'); predicates.orderByDesc('updated_at')
      const rs = await store.query(predicates)
      const notes: Note[] = []
      while (rs.goToNextRow()) notes.push(this.rowToNote(rs))
      rs.close(); return notes
    } catch (e) {
      console.error('[OverflowNotes] getAllNotes error:', JSON.stringify(e))
      throw new Error(String(e))
    }
  }

  async updateNote(id: number, params: UpdateNoteParams): Promise<number> {
    try {
      await this.ensureReady()
      const store = this.getStore()
      const vb: relationalStore.ValuesBucket = { updated_at: Date.now() }
      if (params.title !== undefined) vb.title = params.title
      if (params.content !== undefined) vb.content = params.content
      if (params.tags !== undefined) vb.tags = params.tags
      if (params.pinned !== undefined) vb.pinned = params.pinned
      if (params.cardStyle !== undefined) vb.card_style = params.cardStyle
      const predicates = new relationalStore.RdbPredicates('notes')
      predicates.equalTo('id', id)
      return await store.update(vb, predicates)
    } catch (e) {
      console.error('[OverflowNotes] updateNote error:', JSON.stringify(e))
      throw new Error(String(e))
    }
  }

  async deleteNote(id: number): Promise<number> {
    try {
      await this.ensureReady()
      const predicates = new relationalStore.RdbPredicates('notes')
      predicates.equalTo('id', id)
      return await this.getStore().delete(predicates)
    } catch (e) {
      console.error('[OverflowNotes] deleteNote error:', JSON.stringify(e))
      throw new Error(String(e))
    }
  }

  async searchNotes(keyword: string): Promise<Note[]> {
    try {
      await this.ensureReady()
      const sql = `SELECT * FROM notes WHERE title LIKE ? OR content LIKE ? OR tags LIKE ? ORDER BY pinned DESC, updated_at DESC`
      const pattern = `%${keyword}%`
      const rs = await this.getStore().querySql(sql, [pattern, pattern, pattern])
      const notes: Note[] = []
      while (rs.goToNextRow()) notes.push(this.rowToNote(rs))
      rs.close(); return notes
    } catch (e) {
      console.error('[OverflowNotes] searchNotes error:', JSON.stringify(e))
      throw new Error(String(e))
    }
  }


  async getTodayCount(): Promise<number> {
    try {
      await this.ensureReady()
      const today = new Date()
      today.setHours(0, 0, 0, 0)
      const startOfDay = today.getTime()
      const store = this.getStore()
      const rs = await store.querySql(
        "SELECT COUNT(*) as cnt FROM notes WHERE created_at >= ?",
        [startOfDay]
      )
      let count = 0
      if (rs.goToFirstRow()) {
        count = rs.getLong(rs.getColumnIndex("cnt"))
      }
      rs.close()
      return count
    } catch (e) {
      console.error("[OverflowNotes] getTodayCount error:", JSON.stringify(e))
      throw new Error(String(e))
    }
  }

  /**
   * 开始一次学习会话，返回会话 ID
   */
  async startSession(): Promise<number> {
    try {
      await this.ensureReady()
      const vb: relationalStore.ValuesBucket = {
        start_time: Date.now(),
        end_time: 0,
        duration: 0
      }
      const id = await this.getStore().insert('study_sessions', vb)
      console.info('[OverflowNotes] session started, id=' + id)
      return id
    } catch (e) {
      console.error('[OverflowNotes] startSession error:', JSON.stringify(e))
      return -1
    }
  }

  /**
   * 结束学习会话，更新时长
   */
  async endSession(sessionId: number): Promise<void> {
    try {
      if (sessionId < 0) return
      await this.ensureReady()
      const store = this.getStore()
      const predicates = new relationalStore.RdbPredicates('study_sessions')
      predicates.equalTo('id', sessionId)
      const now = Date.now()
      // 先查 start_time 计算 duration
      const rs = await store.query(predicates)
      if (rs.goToFirstRow()) {
        const startTime = rs.getLong(rs.getColumnIndex('start_time'))
        const duration = Math.floor((now - startTime) / 1000)
        rs.close()
        const vb: relationalStore.ValuesBucket = {
          end_time: now,
          duration: duration
        }
        const p2 = new relationalStore.RdbPredicates('study_sessions')
        p2.equalTo('id', sessionId)
        await store.update(vb, p2)
        console.info('[OverflowNotes] session ended, duration=' + duration + 's')
      } else {
        rs.close()
      }
    } catch (e) {
      console.error('[OverflowNotes] endSession error:', JSON.stringify(e))
    }
  }

  /**
   * 获取总学习时长（秒）
   */
  async getTotalStudySeconds(): Promise<number> {
    try {
      await this.ensureReady()
      const rs = await this.getStore().querySql(
        'SELECT COALESCE(SUM(duration), 0) as total FROM study_sessions'
      )
      let total = 0
      if (rs.goToFirstRow()) {
        total = rs.getLong(rs.getColumnIndex('total'))
      }
      rs.close()
      return total
    } catch (e) {
      console.error('[OverflowNotes] getTotalStudySeconds error:', JSON.stringify(e))
      return 0
    }
  }

  /**
   * 获取连续打卡天数
   */
  async getStreakDays(): Promise<number> {
    try {
      await this.ensureReady()
      const today = new Date()
      today.setHours(0, 0, 0, 0)
      let streak = 0
      for (let d = 0; d < 365; d++) {
        const checkDate = new Date(today)
        checkDate.setDate(today.getDate() - d)
        const dayStart = checkDate.getTime()
        const dayEnd = dayStart + 86400000
        const rs = await this.getStore().querySql(
          'SELECT COUNT(*) as cnt FROM notes WHERE created_at >= ? AND created_at < ?',
          [dayStart, dayEnd]
        )
        let cnt = 0
        if (rs.goToFirstRow()) {
          cnt = rs.getLong(rs.getColumnIndex('cnt'))
        }
        rs.close()
        if (cnt > 0) {
          streak++
        } else if (d > 0) {
          break
        }
      }
      return streak
    } catch (e) {
      console.error('[OverflowNotes] getStreakDays error:', JSON.stringify(e))
      return 0
    }
  }

  /**
   * 获取本周活跃天数（有笔记或卡片创建的天数）
   */
  async getWeekActiveDays(): Promise<number> {
    try {
      await this.ensureReady()
      const now = new Date()
      const weekStart = new Date(now)
      weekStart.setDate(now.getDate() - now.getDay())
      weekStart.setHours(0, 0, 0, 0)
      const rs = await this.getStore().querySql(
        'SELECT COUNT(DISTINCT CAST(created_at / 86400000 AS INTEGER)) as cnt FROM notes WHERE created_at >= ?',
        [weekStart.getTime()]
      )
      let cnt = 0
      if (rs.goToFirstRow()) {
        cnt = rs.getLong(rs.getColumnIndex('cnt'))
      }
      rs.close()
      return cnt
    } catch (e) {
      console.error('[OverflowNotes] getWeekActiveDays error:', JSON.stringify(e))
      return 0
    }
  }

  private rowToNote(rs: relationalStore.ResultSet): Note {
    const typeIdx = rs.getColumnIndex('type')
    const styleIdx = rs.getColumnIndex('card_style')
    return {
      id: rs.getLong(rs.getColumnIndex('id')),
      title: rs.getString(rs.getColumnIndex('title')),
      content: rs.getString(rs.getColumnIndex('content')),
      tags: rs.getString(rs.getColumnIndex('tags')),
      pinned: rs.getLong(rs.getColumnIndex('pinned')),
      createdAt: rs.getLong(rs.getColumnIndex('created_at')),
      updatedAt: rs.getLong(rs.getColumnIndex('updated_at')),
      type: typeIdx >= 0 ? rs.getString(typeIdx) : 'note',
      cardStyle: styleIdx >= 0 ? rs.getString(styleIdx) : ''
    }
  }
}

