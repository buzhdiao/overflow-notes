import { WorkSchedulerExtensionAbility, workScheduler } from '@kit.BackgroundTasksKit'
import { backgroundAllowed, collectToday } from '../common/DiaryWeather'
import { DiaryStore } from '../database/DiaryStore'
import { dayKey } from '../model/Diary'

export default class DailyWork extends WorkSchedulerExtensionAbility {
  private stopped: boolean = false

  onWorkStart(work: workScheduler.WorkInfo): void {
    this.stopped = false
    this.run().catch(() => { console.warn('Daily diary task incomplete') })
  }

  private async run(): Promise<void> {
    const store = new DiaryStore()
    await store.open(this.context)
    const day = dayKey(new Date())
    await store.ensureThrough(day)
    if (!this.stopped && backgroundAllowed(this.context)) await collectToday(store, day)
  }

  onWorkStop(work: workScheduler.WorkInfo): void {
    this.stopped = true
  }
}
