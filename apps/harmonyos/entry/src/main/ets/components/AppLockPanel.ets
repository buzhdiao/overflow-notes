import { common } from '@kit.AbilityKit'
import { AppLock } from '../database/AppLock'
import { DiaryPalette } from '../model/DiaryPalette'

@Component
export struct AppLockPanel {
  settings: boolean = false
  @StorageProp('diaryPalette') colors: DiaryPalette = new DiaryPalette()
  @StorageProp('appLockState') status: string = 'loading'
  @StorageProp('appFingerprint') biometric: boolean = false
  @StorageProp('appLockEpoch') @Watch('clear') epoch: number = 0
  @State editing: boolean = false
  @State useFingerprint: boolean = false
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
    this.editing = false
  }

  aboutToDisappear(): void {
    this.clear()
  }

  async submit(action: string): Promise<void> {
    if (this.busy) return
    const disable = action === 'disable'
    if (this.settings && !disable && (this.status === 'disabled' || this.next || this.repeat) &&
      (this.next.length < 8 || this.next !== this.repeat)) {
      this.message = '新密码需至少 8 位，且两次输入一致'
      return
    }
    if (this.status === 'enabled' && action !== 'fingerprint' && !this.password) {
      this.message = '请输入应用密码'
      return
    }
    const epoch = this.epoch
    this.busy = true
    try {
      if (this.settings) {
        await AppLock.configure(this.password, this.next, this.useFingerprint, disable)
        this.clear()
        this.message = disable ? '已关闭应用锁' : '已保存应用锁设置'
      } else {
        await AppLock.unlock(this.password, action === 'fingerprint')
      }
    } catch (_) {
      const seconds = await AppLock.retry().catch(() => 0)
      if (epoch !== this.epoch) return
      this.message = seconds ? '请在 ' + seconds + ' 秒后重试' :
        (action === 'fingerprint' ? '指纹验证失败，请输入应用密码' : '操作失败，请检查应用密码或指纹设置')
    } finally {
      this.password = ''
      this.busy = false
    }
  }

  @Builder
  currentPassword() {
    TextInput({ text: this.password, placeholder: '应用密码' }).type(InputType.Password).enableAutoFill(false)
      .onChange((value: string) => { this.password = value })
  }

  @Builder
  options() {
    Row({ space: 6 }) {
      Text(this.status === 'enabled' ? '应用锁已开启' : '应用锁已关闭').fontColor(this.colors.ink).layoutWeight(1)
      if (this.status === 'enabled' && !this.editing) {
        Button('立即锁定').backgroundColor(this.colors.soft).fontColor(this.colors.accent)
          .onClick(() => { AppLock.lock() })
      }
      Button(this.editing ? '取消' : '设置').backgroundColor(this.colors.soft).fontColor(this.colors.accent)
        .onClick(() => {
          if (this.editing) this.clear()
          else {
            this.useFingerprint = this.biometric
            this.editing = true
            this.message = ''
          }
        })
    }.width('100%')
    if (this.editing) {
      Text('启动、熄屏或退后台时锁定。应用密码独立于隐私日记及笔记本，遗失无法找回。')
        .fontSize(14).fontColor(this.colors.muted)
      if (this.status === 'enabled') {
        this.currentPassword()
      }
      TextInput({ text: this.next, placeholder: this.status === 'enabled' ? '新密码，留空则不更改' : '设置应用密码，至少 8 位' })
        .type(InputType.Password).enableAutoFill(false).onChange((value: string) => { this.next = value })
      TextInput({ text: this.repeat, placeholder: '重复新密码' }).type(InputType.Password).enableAutoFill(false)
        .onChange((value: string) => { this.repeat = value })
      Row() {
        Text('允许本机指纹解锁应用').fontColor(this.colors.ink).layoutWeight(1)
        Toggle({ type: ToggleType.Switch, isOn: this.useFingerprint }).selectedColor(this.colors.accent)
          .onChange((value: boolean) => { this.useFingerprint = value })
      }.width('100%')
      Button('保存设置').backgroundColor(this.colors.accent).fontColor(this.colors.onAccent)
        .onClick(() => { this.submit('configure') })
      if (this.status === 'enabled') {
        Button('关闭应用锁').backgroundColor(this.colors.soft).fontColor(this.colors.accent)
          .onClick(() => { this.submit('disable') })
      }
    }
    if (this.message) {
      Text(this.message).fontColor(this.colors.muted)
    }
  }

  build() {
    Column({ space: 12 }) {
      if (this.settings) {
        this.options()
      } else {
        Scroll() {
          Column({ space: 14 }) {
            Text('应用锁').fontSize(24).fontColor(this.colors.ink)
            if (this.status === 'error') {
              Text('无法读取应用锁设置').fontColor(this.colors.muted)
              Button('重新读取').onClick(() => { AppLock.initialize(getContext(this) as common.UIAbilityContext) })
            } else if (this.status === 'enabled') {
              this.currentPassword()
              if (this.message) {
                Text(this.message).fontColor(this.colors.muted)
              }
              Button('解锁').backgroundColor(this.colors.accent).fontColor(this.colors.onAccent)
                .onClick(() => { this.submit('password') })
              if (this.biometric) {
                Button('指纹解锁').backgroundColor(this.colors.soft).fontColor(this.colors.accent)
                  .onClick(() => { this.submit('fingerprint') })
              }
            } else {
              LoadingProgress()
            }
          }.width('100%').padding(20)
        }.layoutWeight(1)
      }
    }.enabled(!this.busy).width('100%').height(this.settings ? 'auto' : '100%').backgroundColor(this.colors.bg)
  }
}
