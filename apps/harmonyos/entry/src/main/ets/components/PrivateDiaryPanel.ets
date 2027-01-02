import { AppLock } from '../database/AppLock'
import { promptAction } from '@kit.ArkUI'
import { common } from '@kit.AbilityKit'
import { PrivacyGuard } from '../common/PrivacyGuard'
import { PrivateDiary, PrivateVersion } from '../database/PrivateDiary'
import { DiaryPalette } from '../model/DiaryPalette'
import { DiaryFormat } from '../model/DiaryFormat'

// 结构只在独立隐私密文内出现，普通模板和索引均不持有卡片名称。
interface SecretItem {
  title: string
  text: string
}
interface SecretPage {
  body: string
  items: SecretItem[]
}
const SECRET_HEADER = 'PDCA-PRIVATE-CARDS:1\n'

function readSecretPage(raw: string): SecretPage {
  if (raw.startsWith(SECRET_HEADER)) {
    try {
      const page = JSON.parse(raw.slice(SECRET_HEADER.length)) as SecretPage
      if (Object.keys(page).length === 2 && typeof page.body === 'string' && Array.isArray(page.items) &&
        page.items.every((item: SecretItem) => Object.keys(item).length === 2 &&
          typeof item.title === 'string' && typeof item.text === 'string')) {
        return page
      }
    } catch (_) {
      // 旧版自由文本也可能以同一行开头。
    }
  }
  return { body: raw, items: [] }
}

function secretPreview(raw: string): string {
  const page = readSecretPage(raw)
  return [page.body, ...page.items.map((item: SecretItem) => item.title + '\n' + item.text)].join('\n')
}

// 重新三击时，先等上一会话的最后一笔写入完成。
let finishing: Promise<void> = Promise.resolve()

@Component
export struct PrivateDiaryPanel {
  day: string = ''
  onExit: (message: string) => void = () => {}
  @StorageProp('diaryPalette') colors: DiaryPalette = new DiaryPalette()
  @State blockedImport: boolean = false
  @State versions: PrivateVersion[] = []
  @State stage: string = 'opening'
  @State text: string = ''
  @State secrets: SecretItem[] = []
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
  private writing: number = -1
  private pending?: Promise<void>
  private format: DiaryFormat = new DiaryFormat()

  loadSecret(raw: string): void {
    const page = readSecretPage(raw)
    this.text = page.body
    this.secrets = page.items
  }

  secretText(): string {
    if (!this.secrets.length && !this.text.startsWith(SECRET_HEADER)) return this.text
    const page: SecretPage = { body: this.text, items: this.secrets }
    return SECRET_HEADER + JSON.stringify(page)
  }

  changeSecret(): void {
    AppLock.touch()
    this.revision++
    this.message = '待保存'
    clearTimeout(this.timer)
    this.timer = setTimeout(() => { this.save() }, 400)
  }

  updateItem(index: number, title: string, text: string): void {
    if (this.stage !== 'editor' || !this.vault) return
    const item: SecretItem = { title: title, text: text }
    this.secrets[index] = item
    this.changeSecret()
  }

  moveItem(index: number, step: number): void {
    const items = this.secrets.slice()
    const item = items.splice(index, 1)[0]
    items.splice(index + step, 0, item)
    this.secrets = items
    this.changeSecret()
  }

  removeItem(index: number): void {
    const vault = this.vault
    AlertDialog.show({
      title: '删除这张私密卡片？',
      message: '删除后将同步保存当天的隐私日记。',
      primaryButton: { value: '取消', action: () => {} },
      secondaryButton: { value: '删除', action: () => {
        if (this.vault !== vault || this.stage !== 'editor') return
        this.secrets.splice(index, 1)
        this.changeSecret()
      } }
    })
  }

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
    if (this.revision !== this.saved && this.revision !== this.writing) {
      vault.save(this.secretText()).catch(() => {})
    }
    this.loadSecret('')
    this.versions = []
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
        this.loadSecret(text)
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
      if (this.writing !== revision || !this.pending) {
        this.writing = revision
        this.pending = vault.save(this.secretText())
      }
      await this.pending
      if (vault !== this.vault) return false
      this.saved = revision
      if (this.revision !== revision) return false
      this.message = '已保存'
      return true
    } catch (_) {
      if (vault === this.vault) this.message = '保存失败，请重试'
      return false
    } finally {
      if (this.writing === revision) {
        this.writing = -1
        this.pending = undefined
      }
    }
  }

  async browse(trash: boolean): Promise<void> {
    const vault = this.vault
    if (!vault || this.busy) return
    this.busy = true
    try {
      if (!await this.save()) return
      const entries = await vault.versions(trash)
      const blocked = trash && await vault.blocksImport()
      if (this.vault !== vault) return
      this.blockedImport = blocked
      this.versions = entries
      this.stage = trash ? 'trash' : 'history'
      this.message = ''
    } catch (_) {
      if (this.vault === vault) this.message = '历史读取失败'
    } finally {
      this.busy = false
    }
  }

  async apply(text: string, restoreId: number): Promise<void> {
    const vault = this.vault
    if (!vault || this.busy) return
    this.busy = true
    try {
      if (this.stage === 'editor' && !await this.save()) return
      await vault.save(text, restoreId)
      if (this.vault !== vault) return
      this.versions = []
      this.stage = 'editor'
      this.loadSecret(text)
      this.message = text ? '已恢复' : '已移至回收站'
    } catch (_) {
      if (this.vault === vault) this.message = '写入失败，请重试'
    } finally {
      this.busy = false
    }
  }

  confirmImport(): void {
    const vault = this.vault
    if (!vault || this.stage !== 'trash' || this.busy) return
    AlertDialog.show({
      title: '允许从备份恢复 ' + this.day + ' 的隐私日记？',
      message: '解除保护后，再导入同一密码凭据的旧备份即可恢复当天内容。其他日期不受影响。',
      primaryButton: { value: '取消', action: () => {} },
      secondaryButton: { value: '允许恢复', action: async () => {
        if (this.vault !== vault || this.stage !== 'trash' || this.busy) return
        this.busy = true
        try {
          await vault.allowImport()
          if (this.vault === vault) this.blockedImport = false
        } catch (_) {
          if (this.vault === vault) this.message = '操作失败，请重试'
        } finally {
          this.busy = false
        }
      } }
    })
  }

  confirmErase(): void {
    const vault = this.vault
    if (!vault || this.stage !== 'trash' || this.busy) return
    AlertDialog.show({
      title: '清除 ' + this.day + ' 的全部隐私记录？',
      message: '将永久删除本机当日隐私正文、草稿、历史和回收站内容。无法撤销。已有备份仍可能保留副本，本机会保留日期标记以阻止自动恢复。',
      primaryButton: { value: '取消', action: () => {} },
      secondaryButton: { value: '永久删除', action: () => {
        if (this.vault === vault && this.stage === 'trash' && !this.busy) this.eraseDay(vault)
      } }
    })
  }

  async eraseDay(vault: PrivateDiary): Promise<void> {
    this.busy = true
    try {
      await vault.eraseDay()
      if (this.vault === vault) {
        this.loadSecret('')
        this.versions = []
        this.stage = 'editor'
        this.message = '已清除当日隐私记录'
      }
    } catch (_) {
      if (this.vault === vault) this.message = '清除失败，请重试'
    } finally {
      this.busy = false
    }
  }

  confirmDelete(): void {
    AlertDialog.show({
      title: '移入当日回收站？',
      message: '可在 30 天内恢复本次删除的内容。',
      primaryButton: { value: '取消', action: () => {} },
      secondaryButton: { value: '删除', action: () => { this.apply('', 0) } }
    })
  }

  @Builder
  history() {
    Row() {
      Text(this.stage === 'trash' ? '当日回收站 · 30 天' : '当日历史 · 最近 20 版')
        .fontColor(this.colors.ink).layoutWeight(1)
      Button('返回').fontColor(this.colors.accent).backgroundColor(this.colors.soft)
        .onClick(() => { this.stage = 'editor'; this.versions = []; this.message = '' })
    }.width('100%')
    if (this.stage === 'trash') {
      if (this.blockedImport) {
        Text('本机已阻止旧备份恢复当天内容').fontColor(this.colors.muted)
        Button('允许从备份恢复当天内容').fontColor(this.colors.accent).backgroundColor(this.colors.soft)
          .onClick(() => { this.confirmImport() })
      }
      Button('永久清除当日全部隐私记录').fontColor(this.colors.ink).backgroundColor(this.colors.soft)
        .onClick(() => { this.confirmErase() })
    }
    if (!this.versions.length || this.message) {
      Text(this.message || '暂无记录').fontColor(this.colors.muted)
    }
    List({ space: 12 }) {
      ForEach(this.versions, (item: PrivateVersion) => {
        ListItem() {
          Column({ space: 10 }) {
            Text(new Date(item.recorded).toLocaleString()).fontColor(this.colors.muted)
            Text(secretPreview(item.text)).fontColor(this.colors.ink).fontSize(this.format.size).copyOption(CopyOptions.None)
            Button('恢复此版本').backgroundColor(this.colors.accent).fontColor(this.colors.onAccent)
              .onClick(() => { this.apply(item.text, this.stage === 'trash' ? item.id : 0) })
          }.alignItems(HorizontalAlign.Start).width('100%').padding(12).backgroundColor(this.colors.paper)
        }
      }, (item: PrivateVersion) => String(item.id))
    }.width('100%').layoutWeight(1)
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
    Row({ space: 8 }) {
      Button('历史').fontColor(this.colors.accent).backgroundColor(this.colors.soft)
        .onClick(() => { this.browse(false) })
      Button('回收站').fontColor(this.colors.accent).backgroundColor(this.colors.soft)
        .onClick(() => { this.browse(true) })
      if (this.text || this.secrets.length) {
        Button('删除').fontColor(this.colors.ink).backgroundColor(this.colors.soft)
          .onClick(() => { this.confirmDelete() })
      }
    }.width('100%')
    Scroll() {
      Column({ space: 12 }) {
        TextArea({ text: this.text, placeholder: '写下只想留给自己的话…' })
          .backgroundColor(this.colors.paper).fontColor(this.colors.ink).fontSize(this.format.size)
          .fontWeight(this.format.bold ? FontWeight.Bold : FontWeight.Normal)
          .lineHeight(Math.round(this.format.size * this.format.spacing) + 'fp')
          .width('100%').constraintSize({ minHeight: 160 }).padding(16).copyOption(CopyOptions.None)
          .onChange((value: string) => {
            if (this.stage !== 'editor' || value === this.text) return
            this.text = value
            this.changeSecret()
          })
        ForEach(this.secrets, (item: SecretItem, index: number) => {
          Column({ space: 8 }) {
            TextInput({ text: this.secrets[index].title, placeholder: '私密卡片标题' })
              .copyOption(CopyOptions.None).enableAutoFill(false)
              .onChange((title: string) => { this.updateItem(index, title, this.secrets[index].text) })
            TextArea({ text: this.secrets[index].text, placeholder: '仅在本隐私日记内显示' })
              .copyOption(CopyOptions.None).fontSize(this.format.size).constraintSize({ minHeight: 100 })
              .onChange((value: string) => { this.updateItem(index, this.secrets[index].title, value) })
            Row({ space: 8 }) {
              Button('上移').enabled(index > 0).onClick(() => { this.moveItem(index, -1) })
              Button('下移').enabled(index + 1 < this.secrets.length).onClick(() => { this.moveItem(index, 1) })
              Button('删除').onClick(() => { this.removeItem(index) })
            }
          }.padding(12).borderRadius(16).backgroundColor(this.colors.paper)
        }, (item: SecretItem, index: number) => String(index))
        Button('＋ 私密文本卡片').backgroundColor(this.colors.soft).fontColor(this.colors.accent)
          .onClick(() => { this.updateItem(this.secrets.length, '', '') })
      }.width('100%')
    }.layoutWeight(1)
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
      } else if (this.stage === 'trash' || this.stage === 'history') {
        this.history()
      } else if (this.stage !== 'opening' && this.stage !== 'closed') {
        this.form()
      }
    }.width('100%').height('100%').padding(16).backgroundColor(this.colors.bg).enabled(!this.busy)
  }
}
