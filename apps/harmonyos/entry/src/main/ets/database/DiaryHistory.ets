import { deferredPlan } from './DeferredPlan'
import { Diary, validCards, storedCardText, StoredCards, StoredCardValue, DIARY_SECTIONS, DIARY_ORDER } from '../model/Diary'
import { DiaryStore } from './DiaryStore'
import { relationalStore } from '@kit.ArkData'
import { DatabaseHelper } from './DatabaseHelper'

const CONTENT = 'plan, action, review, improve, weather, photos, manual_plan, journal, score, is_scored, mood, tags, favorite, plan_snapshot, positives, negatives, lessons, cards, card_text'
const SAVE_STATE = `INSERT INTO diary_history (recorded,removed,day,${CONTENT})
      SELECT ?,?,day,${CONTENT} FROM diary WHERE day=? AND removed=0`
// 主动清空和恢复要保留自动继承状态。仅定时快照忽略空白模板。
const SNAPSHOT = SAVE_STATE + ` AND
      (cards<>'' OR plan_snapshot<>'' OR mood<>'' OR tags<>'[]' OR favorite=1 OR plan<>'' OR action<>'' OR review<>'' OR improve<>'' OR journal<>'' OR positives<>'' OR negatives<>'' OR lessons<>'' OR weather<>'' OR
       photos<>'[]' OR is_scored=1 OR manual_plan=1)`
const MONTH = 30 * 86400000

function describeCards(value: string): string {
  if (!value) return '默认布局'
  const data = JSON.parse(value) as StoredCards
  const summary = [data.template.name + ' · 版本 ' + data.template.version]
  for (const item of data.template.items) {
    const content = data.values.find((field: StoredCardValue) => field.id === item.id)
    if (content) summary.push(item.title + '：' + content.text + (item.unit || ''))
  }
  return summary.join('\n')
}

export class Revision {
  id: number = 0
  day: string = ''
  recorded: number = 0
  removed: boolean = false
  snippet: string = ''
}

export class RevisionDifference {
  label: string
  current: string
  previous: string

  constructor(label: string, current: string, previous: string) {
    this.label = label
    this.current = current
    this.previous = previous
  }
}

export class DiaryHistory {
  private db: relationalStore.RdbStore = DatabaseHelper.getInstance().getStore()

  static async beforeMerge(tx: relationalStore.Transaction, day: string): Promise<void> {
    await tx.execute(SNAPSHOT, [Date.now(), 0, day])
  }

  async snapshot(day: string): Promise<void> {
    await this.db.executeSql(SNAPSHOT, [Date.now(), 0, day])
  }

  async remove(day: string): Promise<void> {
    const tx = await this.db.createTransaction()
    try {
      const current = await new DiaryStore().read(day, undefined, tx)
      await tx.execute(current.hasContent() ? SAVE_STATE : SNAPSHOT, [Date.now(), 1, day])
      await tx.execute('DELETE FROM diary_task_drafts WHERE scope=?', ['day:' + day])
      await tx.execute(`UPDATE diary SET plan='', action='', review='', improve='', journal='', positives='', negatives='', lessons='', weather='',
        photos='[]', cards='', card_text='', plan_snapshot='', mood='', tags='[]', favorite=0, removed=1, manual_plan=1, score=0, is_scored=0 WHERE day=?`, [day])
      await tx.commit()
    } catch (_) {
      await tx.rollback()
      throw new Error('Removal failed')
    }
  }

  async list(day: string, trash: boolean, before: number = 0): Promise<Revision[]> {
    const rows = await this.db.querySql(`SELECT id,day,recorded,removed,
      COALESCE(NULLIF(substr(trim(journal||' '||positives||' '||negatives||' '||lessons||' '||card_text||' '||plan||' '||action||' '||review||' '||improve),1,60),''),
        CASE WHEN cards<>'' THEN '卡片记录' ELSE '' END)
      FROM diary_history WHERE recorded>=? AND (?=0 OR id<?) AND
      ((?=1 AND removed=1) OR (?=0 AND removed=0 AND day=?)) ORDER BY id DESC LIMIT 30`,
      [Date.now() - MONTH, before, before, trash ? 1 : 0, trash ? 1 : 0, day])
    const items: Revision[] = []
    try {
      while (rows.goToNextRow()) {
        const item = new Revision()
        item.id = rows.getLong(0)
        item.day = rows.getString(1)
        item.recorded = rows.getLong(2)
        item.removed = rows.getLong(3) === 1
        item.snippet = rows.getString(4)
        items.push(item)
      }
      return items
    } finally {
      rows.close()
    }
  }

  async compare(item: Revision): Promise<RevisionDifference[]> {
    const current = await new DiaryStore().read(item.day)
    const rows = await this.db.querySql(`SELECT ${CONTENT},
      COALESCE((SELECT improve FROM diary WHERE day=date(diary_history.day,'-1 day') AND removed=0),'')
      FROM diary_history WHERE id=? AND day=? AND recorded>=?`,
      [item.id, item.day, Date.now() - MONTH])
    const before = new Diary(item.day)
    try {
      if (!rows.goToFirstRow()) throw new Error('Expired version')
      for (let i = 0; i < 4; i++) before.fields[i] = rows.getString(i)
      before.fields[4] = rows.getString(7)
      for (let i = 0; i < 3; i++) before.fields[5 + i] = rows.getString(14 + i)
      before.cards = rows.getString(17)
      before.weather = rows.getString(4)
      before.loadPlan(rows.getString(0), rows.getLong(6) === 1, rows.getString(19) || rows.getString(13))
      before.photos = JSON.parse(rows.getString(5)) as string[]
      before.score = rows.getLong(8)
      before.scored = rows.getLong(9) === 1
      before.mood = rows.getString(10)
      before.tags = JSON.parse(rows.getString(11)) as string[]
      before.favorite = rows.getLong(12) === 1
    } finally {
      rows.close()
    }
    if (!before.manualPlan) before.fields[0] = await deferredPlan(this.db, item.day, before.fields[0])
    const diff: RevisionDifference[] = []
    diff.push(new RevisionDifference('天气文本', current.weather, before.weather))
    if (current.removed) diff.push(new RevisionDifference('状态', '已删除', '恢复日记'))
    for (const i of DIARY_ORDER) {
      diff.push(new RevisionDifference(DIARY_SECTIONS[i],
        i === 0 && !current.manualPlan ? '自动继承\n' + current.fields[i] : current.fields[i],
        i === 0 && !before.manualPlan ? '自动继承\n' + before.fields[i] : before.fields[i]))
    }
    diff.push(new RevisionDifference('每日分数', current.scored ? String(current.score) : '未评分',
      before.scored ? String(before.score) : '未评分'))
    if (current.cards !== before.cards) {
      const now = describeCards(current.cards)
      const then = describeCards(before.cards)
      diff.push(new RevisionDifference('模板与卡片', now, then === now ? then + '（布局设置不同）' : then))
    }
    diff.push(new RevisionDifference('心情', current.mood, before.mood))
    diff.push(new RevisionDifference('标签', current.tags.join('、'), before.tags.join('、')))
    diff.push(new RevisionDifference('收藏', current.favorite ? '是' : '否', before.favorite ? '是' : '否'))
    const removed = current.photos.filter((name: string) => !before.photos.includes(name)).length
    const added = before.photos.filter((name: string) => !current.photos.includes(name)).length
    if (removed || added) {
      diff.push(new RevisionDifference('图片', current.photos.length + ' 张',
        before.photos.length + ' 张（增加 ' + added + '，移除 ' + removed + '）'))
    }
    return diff.filter((part: RevisionDifference) => part.current !== part.previous)
  }

  async restore(item: Revision): Promise<void> {
    const tx = await this.db.createTransaction()
    try {
      let cards = ''
      const rows = await tx.querySql('SELECT cards,photos FROM diary_history WHERE id=? AND day=? AND recorded>=?',
        [item.id, item.day, Date.now() - MONTH])
      try {
        if (!rows.goToFirstRow()) throw new Error('Expired revision')
        cards = rows.getString(0)
        if (!validCards(cards, JSON.parse(rows.getString(1)) as string[])) throw new Error('Invalid snapshot')
      } finally {
        rows.close()
      }
      await tx.execute(SAVE_STATE, [Date.now(), 0, item.day])
      await tx.execute('UPDATE diary_history SET removed=0,card_text=? WHERE id=?', [storedCardText(cards), item.id])
      await tx.execute(`INSERT OR REPLACE INTO diary (day,${CONTENT})
        SELECT day,${CONTENT} FROM diary_history WHERE id=?`, [item.id])
      await tx.commit()
    } catch (_) {
      await tx.rollback()
      throw new Error('Restore failed')
    }
  }

  async purge(): Promise<void> {
    // 只检查即将过期的引用，避免误删选择器或导入事务尚未挂接的图片。
    const limit = Date.now() - MONTH
    const rows = await this.db.querySql("SELECT photos FROM diary_history WHERE recorded<? AND photos<>'[]'", [limit])
    const names = new Set<string>()
    try {
      while (rows.goToNextRow()) {
        for (const name of JSON.parse(rows.getString(0)) as string[]) names.add(name)
      }
    } finally {
      rows.close()
    }
    for (const name of Array.from(names)) {
      await this.db.executeSql(`DELETE FROM diary_images WHERE name=? AND
        NOT EXISTS (SELECT 1 FROM diary WHERE instr(photos,?)>0) AND
        NOT EXISTS (SELECT 1 FROM diary_history WHERE recorded>=? AND instr(photos,?)>0)`,
        [name, name, limit, name])
    }
    if (names.size) await this.db.executeSql('DELETE FROM diary_thumbnails WHERE name NOT IN (SELECT name FROM diary_images)')
    await this.db.executeSql('DELETE FROM diary_history WHERE recorded<?', [limit])
  }
}
