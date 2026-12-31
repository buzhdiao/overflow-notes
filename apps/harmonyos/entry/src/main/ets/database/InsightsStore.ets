import { relationalStore } from '@kit.ArkData'
import { DatabaseHelper } from './DatabaseHelper'
import { dayKey } from '../model/Diary'
import { DaySummary, periodStart, Review, SearchFilter, SearchResult } from '../model/Insights'

const RECORDED = `(d.is_scored = 1 OR d.photos <> '[]' OR
  trim(d.plan || d.action || d.review || d.improve || d.journal, char(9,10,13,32)) <> '')`
const PLAN = "CASE WHEN d.manual_plan = 1 OR d.plan <> '' THEN d.plan ELSE COALESCE(p.improve, '') END"
const FIELDS: string[] = [PLAN, 'd.action', 'd.review', 'd.improve', 'd.journal']
export const PAGE_SIZE = 40

export class InsightsStore {
  private db: relationalStore.RdbStore

  constructor(db: relationalStore.RdbStore = DatabaseHelper.getInstance().getStore()) {
    this.db = db
  }

  async summaries(today: string): Promise<DaySummary[]> {
    // 不把自动创建的空日记、仅有天气或继承计划的日期计作打卡。
    const rows = await this.db.querySql(`SELECT d.day, d.score, d.is_scored, d.photos <> '[]',
        substr(COALESCE(NULLIF(trim(d.journal),''),NULLIF(trim(d.action),''),NULLIF(trim(d.review),''),
          NULLIF(trim(d.plan),''),d.improve),1,80), substr(d.improve,1,120)
      FROM diary d WHERE d.day <= ? AND ${RECORDED} ORDER BY d.day DESC`, [today])
    const days: DaySummary[] = []
    try {
      while (rows.goToNextRow()) {
        days.push(new DaySummary(rows.getString(0), rows.getLong(1), rows.getLong(2) === 1,
          rows.getLong(3) === 1, rows.getString(4), rows.getString(5)))
      }
      return days
    } finally {
      rows.close()
    }
  }

  async review(kind: string, day: string): Promise<Review> {
    const item = new Review(kind, day)
    const rows = await this.db.querySql(`SELECT start_day,plan,action,review,improve,manual_plan
      FROM diary_reviews WHERE kind = ? AND start_day IN (?,?)`, [kind, item.start, periodStart(kind, day, -1)])
    try {
      let previous = ''
      while (rows.goToNextRow()) {
        if (rows.getString(0) === item.start) {
          for (let i = 0; i < 4; i++) item.fields[i] = rows.getString(i + 1)
          item.manual = rows.getLong(5) === 1
        } else {
          previous = rows.getString(4)
        }
      }
      item.load(item.fields[0], item.manual, previous)
      return item
    } finally {
      rows.close()
    }
  }

  async save(item: Review): Promise<void> {
    await this.db.executeSql(`INSERT OR REPLACE INTO diary_reviews
      (kind,start_day,plan,action,review,improve,manual_plan) VALUES (?,?,?,?,?,?,?)`,
      [item.kind, item.start, item.manual ? item.fields[0] : '', item.fields[1], item.fields[2], item.fields[3],
        item.manual ? 1 : 0])
  }

  async search(filter: SearchFilter, offset: number): Promise<SearchResult[]> {
    const start = filter.start || '1900-01-01'
    const end = filter.end || dayKey(new Date())
    const field = filter.section >= 0 ? FIELDS[filter.section] :
      [FIELDS[4], FIELDS[1], FIELDS[2], FIELDS[3], FIELDS[0]].join(" || char(10) || ")
    const term = filter.term.trim()
    const args: relationalStore.ValueType[] = [start, end]
    let sql = `SELECT d.day AS day, '' AS book_id, '' AS note_id, '' AS title, substr(trim(${field}),1,180) AS excerpt
      FROM diary d LEFT JOIN diary p ON p.day = date(d.day,'-1 day')
      LEFT JOIN daily_weather w ON w.day = d.day
      WHERE d.day BETWEEN ? AND ? AND (${RECORDED} OR trim(${PLAN}) <> '')`
    if (term) {
      sql += ` AND instr(lower(${field}),lower(?)) > 0`
      args.push(term)
    } else if (filter.section >= 0) {
      sql += ` AND (trim(${field}) <> '' OR instr(d.photos, ?) > 0)`
      args.push('"' + filter.section + '_')
    }
    if (filter.min || filter.max) {
      sql += ' AND d.is_scored = 1 AND d.score BETWEEN ? AND ?'
      args.push(Number(filter.min || '0'), Number(filter.max || '100'))
    }
    if (filter.photos) sql += " AND d.photos <> '[]'"
    if (filter.location) {
      sql += " AND instr(lower(COALESCE(w.place,'') || ' ' || d.weather),lower(?)) > 0"
      args.push(filter.location.trim())
    }
    if (filter.weather) {
      sql += " AND instr(lower(COALESCE(w.summary,'') || ' ' || d.weather),lower(?)) > 0"
      args.push(filter.weather.trim())
    }
    if (filter.section === -1 && !filter.min && !filter.max && !filter.photos && !filter.weather && !filter.location) {
      sql += ` UNION ALL SELECT date(n.updated_at / 1000,'unixepoch','localtime'), n.book_id, n.note_uuid,
          b.name || ' · ' || COALESCE(NULLIF(n.title,''),'无标题'), substr(n.content,1,180)
        FROM notes n JOIN notebooks b ON b.id = n.book_id
        WHERE n.type = 'note' AND n.deleted_at = 0 AND b.salt = '' AND b.proof = ''
          AND date(n.updated_at / 1000,'unixepoch','localtime') BETWEEN ? AND ?
          AND instr(lower(n.title || char(10) || n.content),lower(?)) > 0`
      args.push(start, end, term)
    }
    args.push(PAGE_SIZE, offset)
    const rows = await this.db.querySql(sql + ' ORDER BY day DESC, note_id LIMIT ? OFFSET ?', args)
    const results: SearchResult[] = []
    try {
      while (rows.goToNextRow()) {
        const item = new SearchResult()
        item.day = rows.getString(0)
        item.bookId = rows.getString(1)
        item.noteId = rows.getString(2)
        item.title = rows.getString(3)
        item.excerpt = rows.getString(4).trim()
        results.push(item)
      }
      return results
    } finally {
      rows.close()
    }
  }
}
