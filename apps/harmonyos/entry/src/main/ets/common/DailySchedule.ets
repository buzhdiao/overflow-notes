import { workScheduler } from '@kit.BackgroundTasksKit'
import { nextOne } from '../model/Diary'

const DAILY_ID = 101

export async function scheduleDaily(context: Context): Promise<void> {
  const works = await workScheduler.obtainAllWorks()
  if (works.some((work: workScheduler.WorkInfo) => work.workId === DAILY_ID)) return
  const now = new Date()
  const task: workScheduler.WorkInfo = {
    workId: DAILY_ID,
    bundleName: context.applicationInfo.name,
    abilityName: 'DailyWork',
    isPersisted: true,
    earliestStartTime: nextOne(now).getTime() - now.getTime(),
    isRepeat: true,
    repeatCycleTime: 24 * 60 * 60 * 1000
  }
  workScheduler.startWork(task)
}
