import { common } from '@kit.AbilityKit'
import { AppLock } from '../database/AppLock'
import { DiaryPalette } from '../model/DiaryPalette'

@Component
export struct AppLockPanel {
  settings: boolean = false
  @StorageProp('diaryPalette') colors: DiaryPalette = new DiaryPalette()
  @StorageProp('appLockState') status: string = 'loading'
  @StorageProp('appLockEpoch') @Watch('clear') epoch: number = 0
  @StorageProp('appIdle') idle: number = 0
  @State busy: boolean = false
  @State password: string = ''
  @State next: string = ''
  @State repeat: string = ''
  @State message: string = ''

  clear(): void {
    this.password = ''
    this.next = ''
    this.repeat = ''
    this.message = ''
  }

  aboutToDisappear(): void {
    this.clear()
  }

  onCancel: () => void = () => {}

  async submit(): Promise<void> {
    if (this.busy) return
    const configure = this.settings || this.status === 'disabled'
    if (configure && (this.next.length < 8 || this.next !== this.repeat)) {
      this.message = '新密码需至少 8 位，且两次输入一致'
      return
    }
    if (this.status === 'enabled' && !this.password) {
      this.message = '请输入应用密码'
      return
    }
    const epoch = this.epoch
    this.busy = true
    try {
      if (configure) {
        await AppLock.configure(this.password, this.next)
        this.clear()
        this.message = '应用密码已保存'
      } else {
        await AppLock.unlock(this.password)
      }
    } catch (_) {
      const seconds = await AppLock.retry().catch(() => 0)
      if (epoch !== this.epoch) return
      this.message = seconds ? '请在 ' + seconds + ' 秒后重试' : '操作失败，请检查应用密码'
    } finally {
      this.password = ''
      this.busy = false
    }
  }

  @Builder
  form() {
    Text(this.settings ? '修改应用密码' : this.status === 'disabled' ? '首次使用 · 设置应用密码' : '输入应用密码')
      .fontSize(22).fontColor(this.colors.ink)
    if (this.status === 'enabled') {
      TextInput({ text: this.password, placeholder: this.settings ? '原应用密码' : '应用密码' })
        .type(InputType.Password).enableAutoFill(false).onChange((value: string) => { this.password = value })
    }
    if (this.settings || this.status === 'disabled') {
      TextInput({ text: this.next, placeholder: '新应用密码，至少 8 位' }).type(InputType.Password).enableAutoFill(false)
        .onChange((value: string) => { this.next = value })
      TextInput({ text: this.repeat, placeholder: '再次输入密码' }).type(InputType.Password).enableAutoFill(false)
        .onChange((value: string) => { this.repeat = value })
    }
    if (this.message) {
      Text(this.message).fontColor(this.colors.muted)
    }
    Button(this.settings ? '保存密码' : this.status === 'disabled' ? '设置并进入' : '解锁')
      .backgroundColor(this.colors.accent).fontColor(this.colors.onAccent)
      .enabled(!this.busy).onClick(() => { this.submit() })
  }

  build() {
    Column({ space: 12 }) {
      if (this.settings) {
        this.form()
        Divider()
        Text('应用闲置后返回首页').fontColor(this.colors.ink)
        Scroll() {
          Row({ space: 6 }) {
            ForEach([1, 5, 15, 30, 0], (minutes: number) => {
              Button(minutes ? String(minutes) + ' 分钟' : '关闭')
                .backgroundColor(this.idle === minutes ? this.colors.accent : this.colors.soft)
                .fontColor(this.idle === minutes ? this.colors.onAccent : this.colors.ink)
                .onClick(() => { AppLock.setIdle(minutes).catch(() => { this.message = '无法更新闲置设置' }) })
            })
          }
        }.scrollable(ScrollDirection.Horizontal).width('100%')
      } else {
        Button('返回首页').backgroundColor(this.colors.soft).fontColor(this.colors.accent)
          .onClick(() => { this.onCancel() })
        Scroll() {
          Column({ space: 14 }) {
            if (this.status === 'error') {
              Text('无法读取应用锁设置').fontColor(this.colors.muted)
              Button('重新读取').onClick(() => { AppLock.initialize(getContext(this) as common.UIAbilityContext) })
            } else if (this.status === 'loading') {
              LoadingProgress()
            } else {
              this.form()
            }
          }.width('100%').padding(20)
        }.layoutWeight(1)
      }
    }.width('100%').height(this.settings ? 'auto' : '100%').backgroundColor(this.colors.bg)
  }
}
