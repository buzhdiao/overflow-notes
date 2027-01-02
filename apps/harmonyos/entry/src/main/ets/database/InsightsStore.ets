import { relationalStore } from '@kit.ArkData'
import { DatabaseHelper } from './DatabaseHelper'
import { deferredRange, mergeDeferred, deferredPlan } from './DeferredPlan'
import { TaskStats, diaryWords } from '../model/Tasks'
import { dayKey, previousDay } from '../model/Diary'
import { DaySummary, periodStart, Review, ReviewLayout, ReviewSources, validLayout, PERIODS, SearchFilter, SearchResult } from '../model/Insights'

const RECORDED = `(d.favorite = 1 OR d.mood <> '' OR d.tags <> '[]' OR d.is_scored = 1 OR d.photos <> '[]' OR
  trim(d.plan || d.action || d.review || d.improve || d.journal || d.positives || d.negatives || d.lessons || d.card_text, char(9,10,13,32)) <> '')`
const PLAN = "CASE WHEN d.manual_plan = 1 OR d.plan <> '' THEN d.plan ELSE COALESCE(NULLIF(p.improve,''),d.plan_snapshot) END"
const FIELDS: string[] = [PLAN, 'd.action', 'd.review', 'd.improve', 'd.journal', 'd.positives', 'd.negatives', 'd.lessons']
export const PAGE_SIZE = 40
let draftWrites: Promise<boolean> = Promise.resolve(true)
const pendingInputs = new Map<string, string>()

export class InsightsStore {
  private db: relationalStore.RdbStore

  constructor(db: relationalStore.RdbStore = DatabaseHelper.getInstance().getStore()) {
    this.db = db
  }

  async sourcePlan(kind: string, day: string, delayed: boolean): Promise<string> {
    if (delayed) return deferredPlan(this.db, day, '')
    if (kind === 'year') return ''
    const parent = kind === 'day' ? 'week' : kind === 'week' ? 'month' : 'year'
    return (await this.review(parent, day)).fields[0]
  }

  async draft(scope: string): Promise<string> {
    await draftWrites
    if (pendingInputs.has(scope)) return pendingInputs.get(scope) ?? ''
    const rows = await this.db.querySql('SELECT draft FROM diary_task_drafts WHERE scope = ?', [scope])
    try {
      return rows.goToFirstRow() ? rows.getString(0) : ''
    } finally {
      rows.close()
    }
  }

  // 快速输入只提交最新版本，切日和折叠组件不取消已经排队的写入。
  saveDraft(scope: string, value: string): Promise<boolean> {
    pendingInputs.set(scope, value)
    draftWrites = draftWrites.then(async () => {
      if (pendingInputs.get(scope) !== value) return true
      try {
        if (value) {
          await this.db.executeSql('INSERT OR REPLACE INTO diary_task_drafts VALUES (?,?)', [scope, value])
        } else {
          await this.db.executeSql('DELETE FROM diary_task_drafts WHERE scope = ?', [scope])
        }
        if (pendingInputs.get(scope) === value) pendingInputs.delete(scope)
        return true
      } catch (_) {
        return false
      }
    })
    return draftWrites
  }

  // 按可视年份读取，补足跨月周和趋势窗口。不把自动创建的空模板或仅继承计划的日期算作打卡。
  async summaries(today: string, start: string = '1900-01-01', history: boolean = false): Promise<DaySummary[]> {
    const incoming = history ? null : await deferredRange(this.db, start, today)
    const range = history ? 'd.day < ? AND substr(d.day,6) = ?' : 'd.day BETWEEN ? AND ?'
    const details = history ? '' : ', ' + PLAN + ', d.manual_plan, d.action || d.review || d.improve || d.journal || d.positives || d.negatives || d.lessons || d.card_text'
    const previous = history ? '' : "LEFT JOIN diary p ON p.day = date(d.day,'-1 day') AND p.removed = 0"
    const rows = await this.db.querySql(`SELECT d.day, d.score, d.is_scored, d.photos <> '[]',
        substr(COALESCE(NULLIF(trim(d.journal),''),NULLIF(trim(d.positives),''),NULLIF(trim(d.negatives),''),NULLIF(trim(d.lessons),''),NULLIF(trim(d.action),''),NULLIF(trim(d.review),''),
          NULLIF(trim(d.plan),''),NULLIF(trim(d.improve),''),d.card_text),1,80), substr(d.improve,1,120)${details}
      FROM diary d ${previous}
      WHERE d.removed = 0 AND ${range} AND ${RECORDED} ORDER BY d.day DESC`,
      history ? [today, today.slice(5)] : [start, today])
    const days: DaySummary[] = []
    try {
      while (rows.goToNextRow()) {
        const row = new DaySummary(rows.getString(0), rows.getLong(1), rows.getLong(2) === 1,
          rows.getLong(3) === 1, rows.getString(4), rows.getString(5))
        if (incoming) {
          const raw = rows.getString(6)
          const plan = rows.getLong(7) ? raw : mergeDeferred(raw, incoming.get(row.day))
          row.words = diaryWords([plan, rows.getString(8)])
          row.tasks = new TaskStats(plan)
        }
        days.push(row)
      }
    } finally {
      rows.close()
    }
    if (!history && days.length && days[days.length - 1].day === start) {
      days[days.length - 1].priorStreak = await this.streakBefore(start)
    }
    return days
  }

  private async streakBefore(start: string): Promise<number> {
    const rows = await this.db.querySql(`SELECT day FROM diary d
      WHERE d.removed = 0 AND d.day < ? AND ${RECORDED} ORDER BY d.day DESC`, [start])
    let cursor = previousDay(start)
    let count = 0
    try {
      while (rows.goToNextRow() && rows.getString(0) === cursor) {
        count++
        cursor = previousDay(cursor)
      }
      return count
    } finally {
      rows.close()
    }
  }

  private async ensureLayouts(): Promise<void> {
    await this.db.executeSql('CREATE TABLE IF NOT EXISTS diary_review_layouts (kind TEXT PRIMARY KEY, layout TEXT NOT NULL)')
  }

  async layout(kind: string): Promise<ReviewLayout> {
    await this.ensureLayouts()
    const rows = await this.db.querySql('SELECT layout FROM diary_review_layouts WHERE kind=?', [kind])
    try {
      if (rows.goToFirstRow()) {
        const layout = JSON.parse(rows.getString(0)) as ReviewLayout
        if (validLayout(layout)) return layout
      }
      return new ReviewLayout()
    } finally {
      rows.close()
    }
  }

  async saveLayout(kind: string, layout: ReviewLayout): Promise<void> {
    if (!PERIODS.includes(kind) || !validLayout(layout)) throw new Error('Invalid review layout')
    await this.ensureLayouts()
    await this.db.executeSql('INSERT OR REPLACE INTO diary_review_layouts (kind,layout) VALUES (?,?)',
      [kind, JSON.stringify(layout)])
  }

  async reviewSources(start: string, end: string): Promise<ReviewSources> {
    const rows = await this.db.querySql(`SELECT day,substr(improve,1,160),substr(journal,1,160),
      substr(positives,1,160),substr(negatives,1,160),substr(lessons,1,160),cards
      FROM diary WHERE removed=0 AND day BETWEEN ? AND ? ORDER BY day DESC`, [start, end])
    const result = new ReviewSources()
    try {
      while (rows.goToNextRow()) {
        const fields: string[] = []
        for (let index = 1; index <= 5; index++) fields.push(rows.getString(index))
        result.collect(rows.getString(0), fields, rows.getString(6))
      }
      return result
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

  // 仅计算有延期任务的目标日。将匹配日期交回 SQL，和普通笔记一起过滤、排序、分页。
  private async delayedMatches(start: string, end: string, term: string): Promise<Map<string, string>> {
    const incoming = await deferredRange(this.db, start, end)
    const days = Array.from(incoming.keys())
    const matches = new Map<string, string>()
    const needle = term.toLowerCase()
    for (let i = 0; i < days.length; i += 300) {
      const batch = days.slice(i, i + 300)
      const params = batch.map(() => '?').join(',')
      const rows = await this.db.querySql(`SELECT d.day,${PLAN} FROM diary d
        LEFT JOIN diary p ON p.day=date(d.day,'-1 day') AND p.removed=0
        WHERE d.removed=0 AND d.manual_plan=0 AND d.plan='' AND d.day IN (${params})`, batch)
      try {
        while (rows.goToNextRow()) {
          const day = rows.getString(0)
          const visible = mergeDeferred(rows.getString(1), incoming.get(day))
          const index = visible.toLowerCase().indexOf(needle)
          if (index >= 0) matches.set(day, visible.slice(Math.max(0, index - 40), index + 140))
        }
      } finally {
        rows.close()
      }
    }
    return matches
  }

  async search(filter: SearchFilter, offset: number): Promise<SearchResult[]> {
    const start = filter.start || '1900-01-01'
    const end = filter.end || dayKey(new Date())
    const field = filter.section >= 0 ? FIELDS[filter.section] :
      [FIELDS[4], FIELDS[5], FIELDS[6], FIELDS[7], FIELDS[1], FIELDS[2], FIELDS[3], FIELDS[0], 'd.card_text'].join(" || char(10) || ")
    const term = filter.term.trim()
    const delayed = filter.section <= 0 ? await this.delayedMatches(start, end, term) : new Map<string, string>()
    const args: relationalStore.ValueType[] = [start, end]
    let sql = `SELECT d.day AS day, '' AS book_id, '' AS note_id,
          '日记' || CASE WHEN d.favorite=1 THEN ' ★' ELSE '' END || ' ' || d.mood AS title,
          substr(trim(${field}),1,180) AS excerpt
      FROM diary d LEFT JOIN diary p ON p.day = date(d.day,'-1 day') AND p.removed=0
      ${filter.location || filter.weather ? 'LEFT JOIN daily_weather w ON w.day = d.day' : ''}
      WHERE d.removed = 0 AND d.day BETWEEN ? AND ? AND ((${RECORDED} OR trim(${PLAN}) <> '')`
    if (term) {
      sql += ` AND instr(lower(${field}),lower(?)) > 0`
      args.push(term)
    } else if (filter.section >= 0) {
      sql += ` AND (trim(${field}) <> '' OR instr(d.photos, ?) > 0)`
      args.push('"' + filter.section + '_')
    }
    if (delayed.size) {
      sql += " OR (d.manual_plan=0 AND d.plan='' AND instr(?, ',' || d.day || ',') > 0)"
      args.push(',' + Array.from(delayed.keys()).join(',') + ',')
    }
    sql += ')'
    if (filter.min || filter.max) {
      sql += ' AND d.is_scored = 1 AND d.score BETWEEN ? AND ?'
      args.push(Number(filter.min || '0'), Number(filter.max || '100'))
    }
    if (filter.favorite) sql += ' AND d.favorite = 1'
    if (filter.mood.trim()) {
      sql += ' AND instr(lower(d.mood),lower(?)) > 0'
      args.push(filter.mood.trim())
    }
    if (filter.tag.trim()) {
      sql += ' AND instr(lower(d.tags),lower(?)) > 0'
      args.push(JSON.stringify(filter.tag.trim()))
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
    if (filter.section === -1 && !filter.min && !filter.max && !filter.photos && !filter.weather && !filter.location &&
        !filter.favorite && !filter.mood.trim() && !filter.tag.trim()) {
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
        if (!item.noteId && delayed.has(item.day) &&
          (filter.section === 0 || !item.excerpt || !item.excerpt.toLowerCase().includes(term.toLowerCase()))) {
          item.excerpt = delayed.get(item.day) ?? ''
        }
        results.push(item)
      }
      return results
    } finally {
      rows.close()
    }
  }
}
