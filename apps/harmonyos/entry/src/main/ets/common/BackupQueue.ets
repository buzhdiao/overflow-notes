import { DiaryStore } from '../database/DiaryStore'
import { runAutoBackup } from '../utils/AutoBackup'

let pending: number = -1
let application: Context | undefined = undefined

export function prepareBackup(context: Context): void {
  application = context.getApplicationContext()
}

export function queueBackup(): void {
  clearTimeout(pending)
  pending = setTimeout(() => {
    if (application) {
      runAutoBackup(application, new DiaryStore()).catch(() => { console.warn('Automatic backup pending') })
    }
  }, 15000)
}
