import { common } from '@kit.AbilityKit'
import { DiaryPalette } from '../model/DiaryPalette'
import { DEFAULT_HINTS, savePrompts } from '../model/DiaryPrompts'
import { DIARY_SECTIONS, DIARY_ORDER } from '../model/Diary'
import { configureReminder, reminderTime } from '../common/DiaryReminder'

@Component
export struct DiaryPreferences {
  @StorageProp('diaryPalette') colors: DiaryPalette = new DiaryPalette()
  @State hints: string[] = DEFAULT_HINTS.slice()
  @State time: string = '21:00'
  @State reminder: string = '正在读取提醒…'
  @State busy: boolean = false
  @State message: string = ''
  onUpdate: (hints: string[]) => void = () => {}
  onBack: () => void = () => {}

  aboutToAppear(): void {
    reminderTime().then((time: string) => {
      if (time) this.time = time
      this.reminder = time ? '每日 ' + time + ' 提醒' : '提醒已关闭'
    }).catch(() => { this.reminder = '暂时无法读取系统提醒' })
  }

  async schedule(enable: boolean): Promise<void> {
    this.busy = true
    try {
      const time = this.time
      await configureReminder(getContext(this) as common.UIAbilityContext, enable ? time : '')
      this.reminder = enable ? '每日 ' + time + ' 提醒' : '提醒已关闭'
    } catch (_) {
      this.reminder = '操作失败，请检查时间格式和通知权限'
    } finally {
      this.busy = false
    }
  }

  async apply(): Promise<void> {
    this.busy = true
    try {
      this.hints = await savePrompts(this.hints)
      this.onUpdate(this.hints.slice())
      this.message = '已保存'
    } catch (_) {
      this.message = '保存失败，请重试'
    } finally {
      this.busy = false
    }
  }

  build() {
    Scroll() {
      Column({ space: 12 }) {
        Button('返回设置').onClick(this.onBack)
        Text('每日提醒').fontSize(20).fontColor(this.colors.ink)
        Text(this.reminder).fontColor(this.colors.muted)
        TextInput({ text: this.time, placeholder: '21:00' }).maxLength(5)
          .onChange((value: string) => { this.time = value })
        Row({ space: 12 }) {
          Button('启用或更新').onClick(() => { this.schedule(true) })
          Button('关闭提醒').onClick(() => { this.schedule(false) })
        }
        Divider()
        Text('日记模板').fontSize(20).fontColor(this.colors.ink)
        Text('仅在栏目为空时显示提示，不会写入正文。留空使用默认提示。').fontColor(this.colors.muted)
        ForEach(DIARY_ORDER, (index: number) => {
          Text(DIARY_SECTIONS[index]).fontColor(this.colors.ink)
          TextArea({ text: this.hints[index], placeholder: DEFAULT_HINTS[index] })
            .maxLength(300).constraintSize({ minHeight: 70 }).onChange((value: string) => {
              this.hints[index] = value
              this.message = ''
            })
        })
        Text(this.message).fontColor(this.colors.muted)
        Row({ space: 10 }) {
          Button('恢复默认').onClick(() => { this.hints = DEFAULT_HINTS.slice(); this.message = '保存后生效' })
          Button('保存模板').onClick(() => { this.apply() })
        }
      }.width('100%').padding(12).alignItems(HorizontalAlign.Start).enabled(!this.busy)
    }
  }
}
