import { common } from '@kit.AbilityKit'
import { reminderAgentManager } from '@kit.BackgroundTasksKit'
import { notificationManager } from '@kit.NotificationKit'

const REMINDER_ID = 20261231

async function currentReminder(): Promise<reminderAgentManager.ReminderInfo | undefined> {
  const items = await reminderAgentManager.getAllValidReminders()
  return items.find((item: reminderAgentManager.ReminderInfo) => item.reminderReq.notificationId === REMINDER_ID)
}

export async function reminderTime(): Promise<string> {
  const item = await currentReminder()
  if (!item) return ''
  const alarm = item.reminderReq as reminderAgentManager.ReminderRequestAlarm
  return String(alarm.hour).padStart(2, '0') + ':' + String(alarm.minute).padStart(2, '0')
}

export async function configureReminder(context: common.UIAbilityContext, time: string): Promise<void> {
  if (time && !/^([01]\d|2[0-3]):[0-5]\d$/.test(time)) throw new Error('Invalid time')
  if (time && !await notificationManager.isNotificationEnabled()) {
    await notificationManager.requestEnableNotification(context)
    if (!await notificationManager.isNotificationEnabled()) throw new Error('Notifications disabled')
  }
  const item = await currentReminder()
  if (!time) {
    if (item) await reminderAgentManager.cancelReminder(item.reminderId)
    return
  }
  const alarm: reminderAgentManager.ReminderRequestAlarm = {
    reminderType: reminderAgentManager.ReminderType.REMINDER_TYPE_ALARM,
    hour: Number(time.slice(0, 2)), minute: Number(time.slice(3)), daysOfWeek: [1, 2, 3, 4, 5, 6, 7],
    title: 'PDCA 日记', content: '记下今天的收获，想想明天的计划。', notificationId: REMINDER_ID,
    wantAgent: { pkgName: context.applicationInfo.name, abilityName: 'EntryAbility' }
  }
  if (item) await reminderAgentManager.updateReminder(item.reminderId, alarm)
  else await reminderAgentManager.publishReminder(alarm)
}
