import { relationalStore } from '@kit.ArkData'
import { DatabaseHelper } from './DatabaseHelper'

const CONTENT = 'plan, action, review, improve, weather, photos, manual_plan, journal, score, is_scored'
const SNAPSHOT = `INSERT INTO diary_history (recorded,removed,day,${CONTENT})
      SELECT ?,?,day,${CONTENT} FROM diary WHERE day=? AND
      (plan<>'' OR action<>'' OR review<>'' OR improve<>'' OR journal<>'' OR weather<>'' OR
       photos<>'[]' OR is_scored=1 OR manual_plan=1)`
const MONTH = 30 * 86400000

export class Revision {
  id: number = 0
  day: string = ''
  recorded: number = 0
  removed: boolean = false
  snippet: string = ''
}

export class DiaryHistory {
  private db: relationalStore.RdbStore = DatabaseHelper.getInstance().getStore()

  async snapshot(day: string): Promise<void> {
    await this.db.executeSql(SNAPSHOT, [Date.now(), 0, day])
  }

  async remove(day: string): Promise<void> {
    const tx = await this.db.createTransaction()
    try {
      await tx.execute(SNAPSHOT, [Date.now(), 1, day])
      await tx.execute(`UPDATE diary SET plan='', action='', review='', improve='', journal='', weather='',
        photos='[]', manual_plan=1, score=0, is_scored=0 WHERE day=?`, [day])
      await tx.commit()
    } catch (_) {
      await tx.rollback()
      throw new Error('Removal failed')
    }
  }

  async list(day: string, trash: boolean, before: number = 0): Promise<Revision[]> {
    const rows = await this.db.querySql(`SELECT id,day,recorded,removed,
      substr(trim(journal||' '||plan||' '||action||' '||review||' '||improve),1,60)
      FROM diary_history WHERE recorded>=? AND (?=0 OR id<?) AND
      ((?=1 AND removed=1) OR (?=0 AND day=?)) ORDER BY id DESC LIMIT 30`,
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

  async restore(item: Revision): Promise<void> {
    const tx = await this.db.createTransaction()
    try {
      const rows = await tx.querySql('SELECT id FROM diary_history WHERE id=? AND day=? AND recorded>=?',
        [item.id, item.day, Date.now() - MONTH])
      try {
        if (!rows.goToFirstRow()) throw new Error('Expired revision')
      } finally {
        rows.close()
      }
      await tx.execute(SNAPSHOT, [Date.now(), 0, item.day])
      await tx.execute('UPDATE diary_history SET removed=0 WHERE id=?', [item.id])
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
    await this.db.executeSql('DELETE FROM diary_history WHERE recorded<?', [limit])
  }
}
