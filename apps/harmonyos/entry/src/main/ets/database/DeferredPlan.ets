import { relationalStore } from '@kit.ArkData'
import { appendTask, PlanItem, tasks } from '../model/Tasks'

// 来源计划仍是唯一依据，补写、撤销或删除不需要修改目的日期。统计时一次读取整个区间。
export async function deferredRange(db: relationalStore.RdbStore, start: string,
  end: string, tx?: relationalStore.Transaction): Promise<Map<string, PlanItem[]>> {
  const args: relationalStore.ValueType[] = [end]
  let sql = "SELECT day,plan,rowid AS seq FROM diary WHERE removed=0 AND instr(plan,'〔延期至 ')>0 AND day < ?"
  if (start === end) {
    sql += ' AND instr(plan, ?) > 0'
    args.push('〔延期至 ' + start + '〕')
  }
  sql += ' UNION ALL SELECT source,task,rowid FROM diary_incoming WHERE target BETWEEN ? AND ?'
  args.push(start, end)
  sql += ' ORDER BY day DESC,seq'
  const rows = tx ? await tx.querySql(sql, args) : await db.querySql(sql, args)
  const result = new Map<string, PlanItem[]>()
  try {
    while (rows.goToNextRow()) {
      for (const item of tasks(rows.getString(1))) {
        if (item.due < start || item.due > end || item.due <= rows.getString(0)) continue
        const items: PlanItem[] = result.get(item.due) ?? []
        item.sourceDay = rows.getString(0)
        items.push(item)
        result.set(item.due, items)
      }
    }
    return result
  } finally {
    rows.close()
  }
}

export function mergeDeferred(plan: string, incoming: PlanItem[] | undefined): string {
  if (!incoming) return plan
  let result = plan
  for (const item of incoming) result = appendTask(result, item.text, item.count)
  return result
}

export async function deferredPlan(db: relationalStore.RdbStore, day: string, plan: string): Promise<string> {
  const range = await deferredRange(db, day, day)
  return mergeDeferred(plan, range.get(day))
}
