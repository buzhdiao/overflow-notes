import { promptAction } from '@kit.ArkUI'
import { common } from '@kit.AbilityKit'
import { PrivacyGuard } from '../common/PrivacyGuard'
import { PrivateDiary } from '../database/PrivateDiary'
import { DiaryPalette } from '../model/DiaryPalette'
import { DiaryFormat } from '../model/DiaryFormat'

// 重新三击时，先等上一会话的最后一笔写入完成。
let finishing: Promise<void> = Promise.resolve()

@Component
export struct PrivateDiaryPanel {
  day: string = ''
  onExit: (message: string) => void = () => {}
  @StorageProp('diaryPalette') colors: DiaryPalette = new DiaryPalette()
  @State stage: string = 'opening'
  @State text: string = ''
  @State password: string = ''
  @State next: string = ''
  @State repeat: string = ''
  @State message: string = ''
  @State busy: boolean = false
  private vault?: PrivateDiary
  private guard?: PrivacyGuard
  private timer: number = -1
  private revision: number = 0
  private saved: number = 0
  private format: DiaryFormat = new DiaryFormat()

  aboutToAppear(): void {
    this.start()
  }

  aboutToDisappear(): void {
    this.exit('', false)
  }

  async start(): Promise<void> {
    const vault = new PrivateDiary(this.day)
    this.vault = vault
    try {
      this.format = DiaryFormat.load(getContext(this))
      this.guard = new PrivacyGuard(getContext(this) as common.UIAbilityContext, () => { this.exit() })
      await this.guard.start()
      await finishing
      if (this.vault !== vault) return
      const setup = await vault.needsPasswordSetup()
      if (this.vault === vault) this.stage = setup ? 'setup' : 'password'
    } catch (_) {
      if (this.vault === vault) this.exit('无法安全打开，请重试')
    }
  }

  clearPasswords(): void {
    this.password = ''
    this.next = ''
    this.repeat = ''
  }

  exit(message: string = '', notify: boolean = true): void {
    const vault = this.vault
    if (!vault) return
    this.vault = undefined
    clearTimeout(this.timer)
    if (this.revision !== this.saved) vault.save(this.text).catch(() => {})
    this.text = ''
    this.clearPasswords()
    this.message = ''
    this.stage = 'closed'
    finishing = vault.close().catch(() => {
      try { promptAction.showToast({ message: '保存失败，请重新解锁检查草稿' }) } catch (_) {}
    })
    this.guard?.stop()
    this.guard = undefined
    if (notify) this.onExit(message)
  }

  async submit(): Promise<void> {
    const vault = this.vault
    if (!vault || this.busy || !this.password) return
    const setup = this.stage === 'setup'
    const change = this.stage === 'change'
    const chosen = change ? this.next : this.password
    if ((change || setup) && (chosen.length < 8 || chosen !== this.repeat)) {
      this.message = '密码至少 8 位，两次输入须一致'
      return
    }
    this.busy = true
    this.message = ''
    try {
      if (change) {
        await vault.changePassword(this.password, chosen)
        this.exit('密码已修改，请重新进入')
      } else {
        const text = await vault.unlock(this.password, setup)
        if (this.vault !== vault) return
        this.text = text
        this.stage = 'editor'
        if (vault.recovered) {
          this.revision++
          this.message = '已恢复待保存草稿'
        }
      }
    } catch (_) {
      const seconds = await vault.retry().catch(() => 0)
      if (this.vault !== vault) return
      this.message = seconds ? '请在 ' + seconds + ' 秒后重试' :
        (change ? '修改失败，请检查旧密码及其他日期的待保存草稿' : '密码错误或无法打开')
    } finally {
      this.clearPasswords()
      this.busy = false
    }
  }

  async save(): Promise<boolean> {
    clearTimeout(this.timer)
    const vault = this.vault
    if (!vault || this.stage !== 'editor') return false
    const revision = this.revision
    if (revision === this.saved) return true
    try {
      await vault.save(this.text)
      if (vault !== this.vault) return false
      this.saved = revision
      if (this.revision !== revision) return false
      this.message = '已保存'
      return true
    } catch (_) {
      if (vault === this.vault) this.message = '保存失败，请重试'
      return false
    }
  }

  @Builder
  editor() {
    Row({ space: 8 }) {
      Button('修改密码').fontColor(this.colors.accent).backgroundColor(this.colors.soft)
        .onClick(async () => {
          if (await this.save() && this.vault) {
            this.stage = 'change'
            this.message = ''
          }
        })
      Text(this.message).fontColor(this.colors.muted).fontSize(13).layoutWeight(1)
      Button('保存').backgroundColor(this.colors.accent).fontColor(this.colors.onAccent).onClick(() => { this.save() })
    }.width('100%')
    TextArea({ text: this.text, placeholder: '写下只想留给自己的话…' })
      .backgroundColor(this.colors.paper).fontColor(this.colors.ink).fontSize(this.format.size)
      .fontWeight(this.format.bold ? FontWeight.Bold : FontWeight.Normal)
      .lineHeight(Math.round(this.format.size * this.format.spacing) + 'fp')
      .width('100%').layoutWeight(1).padding(16).copyOption(CopyOptions.None)
      .onChange((value: string) => {
        if (this.stage !== 'editor' || value === this.text) return
        this.text = value
        this.revision++
        this.message = '待保存'
        clearTimeout(this.timer)
        this.timer = setTimeout(() => { this.save() }, 400)
      })
  }

  @Builder
  form() {
    Scroll() {
      Column({ space: 14 }) {
        Text(this.stage === 'setup' ? '设置隐私日记密码' : (this.stage === 'change' ? '修改密码' : '输入密码'))
          .fontColor(this.colors.ink).fontSize(21)
        if (this.stage !== 'password') {
          Text('所有日期使用同一密码，至少 8 位，遗失无法找回。').fontColor(this.colors.muted).fontSize(14)
        }
        TextInput({ text: this.password, placeholder: this.stage === 'change' ? '旧密码' : '密码' })
          .type(InputType.Password).enableAutoFill(false).onChange((value: string) => { this.password = value })
        if (this.stage === 'change') {
          TextInput({ text: this.next, placeholder: '新密码' }).type(InputType.Password)
            .enableAutoFill(false).onChange((value: string) => { this.next = value })
        }
        if (this.stage !== 'password') {
          TextInput({ text: this.repeat, placeholder: '再次输入密码' }).type(InputType.Password)
            .enableAutoFill(false).onChange((value: string) => { this.repeat = value })
        }
        if (this.message) {
          Text(this.message).fontColor(this.colors.ink).fontSize(14)
        }
        Button(this.busy ? '处理中…' : (this.stage === 'change' ? '确认修改' : '进入'))
          .backgroundColor(this.colors.accent).fontColor(this.colors.onAccent).width('100%').enabled(!this.busy && this.password.length > 0)
          .onClick(() => { this.submit() })
        if (this.stage === 'change') {
          Button('取消').enabled(!this.busy).fontColor(this.colors.accent).backgroundColor(this.colors.soft)
            .onClick(() => { this.clearPasswords(); this.message = ''; this.stage = 'editor' })
        }
      }.width('100%').padding(16).backgroundColor(this.colors.paper).borderRadius(18)
    }.layoutWeight(1)
  }

  build() {
    Column({ space: 16 }) {
      Row() {
        Text(this.day).fontSize(19).fontColor(this.colors.ink).layoutWeight(1)
        Button('退出').backgroundColor(this.colors.soft).fontColor(this.colors.accent).onClick(() => { this.exit() })
      }.width('100%')
      if (this.stage === 'editor') {
        this.editor()
      } else if (this.stage !== 'opening' && this.stage !== 'closed') {
        this.form()
      }
    }.width('100%').height('100%').padding(16).backgroundColor(this.colors.bg)
  }
}
