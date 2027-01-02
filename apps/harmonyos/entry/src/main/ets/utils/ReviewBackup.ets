import { relationalStore } from '@kit.ArkData'
import { DatabaseHelper } from '../database/DatabaseHelper'
import { dayKey, localDay } from '../model/Diary'
import { BackupStream } from './BackupStream'

interface ReviewRecord {
  kind: string
  start: string
  fields: string[]
  manual: number
}

export function validReviewPeriod(kind: string, start: string): boolean {
  if (typeof start !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(start)) return false
  const date = localDay(start)
  if (dayKey(date) !== start) return false
  if (kind === 'week') return date.getDay() === 1
  if (kind === 'month') return date.getDate() === 1
  if (kind === 'quarter') return date.getDate() === 1 && date.getMonth() % 3 === 0
  return kind === 'year' && date.getMonth() === 0 && date.getDate() === 1
}

export async function writeReviews(stream: BackupStream): Promise<void> {
  const rows = await DatabaseHelper.getInstance().getStore().querySql(
    'SELECT kind,start_day,plan,action,review,improve,manual_plan FROM diary_reviews ORDER BY kind,start_day')
  try {
    let started = false
    while (rows.goToNextRow()) {
      if (!started) {
        await stream.writeText('REVIEWS1')
        started = true
      }
      const item: ReviewRecord = {
        kind: rows.getString(0), start: rows.getString(1), manual: rows.getLong(6),
        fields: [rows.getString(2), rows.getString(3), rows.getString(4), rows.getString(5)]
      }
      await stream.writeText(JSON.stringify(item))
    }
    if (started) await stream.writeText('ENDREVIEWS')
  } finally {
    rows.close()
  }
}

export async function restoreReviews(stream: BackupStream, tx: relationalStore.Transaction,
  selected: boolean): Promise<number> {
  let count = 0
  let text = await stream.readText()
  while (text !== 'ENDREVIEWS') {
    const item = JSON.parse(text) as ReviewRecord
    if (!validReviewPeriod(item.kind, item.start) || (item.manual !== 0 && item.manual !== 1) ||
      !Array.isArray(item.fields) || item.fields.length !== 4 ||
      item.fields.some((field: string) => typeof field !== 'string')) throw new Error('Invalid review')
    if (selected) {
      await tx.execute(`INSERT OR IGNORE INTO diary_reviews
        (kind,start_day,plan,action,review,improve,manual_plan) VALUES (?,?,?,?,?,?,?)`,
        [item.kind, item.start, item.fields[0], item.fields[1], item.fields[2], item.fields[3], item.manual])
      count++
    }
    text = await stream.readText()
  }
  return count
}
