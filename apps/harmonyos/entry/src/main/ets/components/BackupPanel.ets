import { common } from '@kit.AbilityKit'
import { DiaryStore } from '../database/DiaryStore'
import { DiaryPalette } from '../model/DiaryPalette'
import { DiaryFormat } from '../model/DiaryFormat'
import { autoEnabled, localBackups, restoreLocal, runAutoBackup, setAutoEnabled } from '../utils/AutoBackup'
import { transferDiary } from '../utils/DiaryBackup'
import { exportDiary } from '../utils/DiaryExport'

@Component
export struct BackupPanel {
  @StorageProp('diaryPalette') colors: DiaryPalette = new DiaryPalette()
  @Prop day: string = ''
  store: DiaryStore = new DiaryStore()
  format: DiaryFormat = new DiaryFormat()
  flush: () => Promise<boolean> = async () => false
  onClose: (refresh: boolean) => void = () => {}
  onBusy: (busy: boolean) => void = () => {}
  @State mode: string = ''
  @State password: string = ''
  @State confirmation: string = ''
  @State progress: string = ''
  @State enabled: boolean = false
  @State files: string[] = []
  @State selected: string = ''
  @State conflict: boolean = false
  @State skip: boolean = false

  aboutToAppear(): void {
    this.reload()
  }

  private async reload(): Promise<void> {
    try {
      this.enabled = await autoEnabled()
      this.files = await localBackups(getContext(this))
    } catch (_) {
      this.notify('无法读取本机备份设置')
    }
  }

  private notify(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message })
  }

  private reset(): void {
    this.mode = ''
    this.selected = ''
    this.password = ''
    this.confirmation = ''
    this.conflict = false
    this.skip = false
  }

  private async run(mode: string, prefix: string = ''): Promise<void> {
    if (this.progress) return
    if (mode === 'backup' && (this.password.length < 8 || this.password !== this.confirmation)) {
      this.notify('请设置至少 8 位密码，并确保两次输入一致')
      return
    }
    if (mode === 'restore' && !this.password) {
      this.notify('请输入备份密码')
      return
    }
    const context = getContext(this) as common.UIAbilityContext
    const status = (text: string): void => { this.progress = text }
    let refresh = false
    this.onBusy(true)
    this.progress = '正在保存日记…'
    try {
      if (mode !== 'disable' && !await this.flush()) {
        this.notify('日记保存失败，请先重试保存')
        return
      }
      if (mode === 'enable' || mode === 'disable') {
        this.progress = '正在更新本机备份…'
        await setAutoEnabled(mode === 'enable')
        if (mode === 'enable') await runAutoBackup(context, this.store)
        return
      }
      this.progress = '正在读取文件…'
      let message = ''
      if (mode === 'local') {
        message = await restoreLocal(context, this.store, this.selected, status, this.skip)
      } else if (mode === 'export') {
        message = await exportDiary(context, this.store, prefix, status, this.format)
      } else {
        message = await transferDiary(context, this.store, mode, this.password, status, this.skip)
      }
      if (!message) return
      refresh = mode === 'restore' || mode === 'local' || mode === 'zip'
      this.reset()
      this.notify(message)
    } catch (error) {
      if (String(error).includes('Protected conflict')) {
        this.conflict = true
        this.notify('加密区冲突，本次导入已撤销')
      } else if (String(error).includes('Target exists')) {
        this.notify('目标文件已有内容，请另存为新文件')
      } else if (mode === 'zip') {
        this.notify('导入失败，请选择本应用生成的完整 ZIP')
      } else if (mode === 'restore' || mode === 'local') {
        this.notify('恢复失败，请检查密码和备份文件')
      } else {
        this.notify('操作失败，请检查原图、存储空间和文件读写权限')
      }
    } finally {
      this.password = ''
      this.confirmation = ''
      if (mode === 'enable' || mode === 'disable') await this.reload()
      this.progress = ''
      this.onBusy(false)
      if (refresh) this.onClose(true)
    }
  }

  @Builder
  action(label: string, callback: () => void, primary: boolean = false) {
    Button(label).width('100%').fontColor(primary ? this.colors.onAccent : this.colors.ink)
      .backgroundColor(primary ? this.colors.accent : this.colors.soft).onClick(callback)
  }

  @Builder
  transfer() {
    if (this.mode === 'backup') {
      Text('包含日记、图片、天气、位置、复盘和笔记本。独立加密内容仍需原密码。请妥善保管备份密码，遗失无法找回。')
        .fontColor(this.colors.ink)
    } else {
      Text('按日期、复盘周期和笔记编号合并，保留本地已有内容。').fontColor(this.colors.ink)
    }
    if (this.mode === 'zip') {
      Text('仅支持本应用导出的 ZIP，计划和天气将按导出时的文字导入。').fontColor(this.colors.muted)
    } else if (this.mode === 'local') {
      Text('本机备份 · ' + this.selected.slice(5, 15)).fontColor(this.colors.accent)
    } else {
      TextInput({ text: this.password, placeholder: this.mode === 'backup' ? '设置备份密码，至少 8 位' : '备份密码' })
        .type(InputType.Password).enableAutoFill(false).backgroundColor(this.colors.soft).fontColor(this.colors.ink)
        .onChange((value: string) => { this.password = value })
      if (this.mode === 'backup') {
        TextInput({ text: this.confirmation, placeholder: '再次输入密码' })
          .type(InputType.Password).enableAutoFill(false).backgroundColor(this.colors.soft).fontColor(this.colors.ink)
          .onChange((value: string) => { this.confirmation = value })
      }
    }
    if (this.conflict) {
      Row() {
        Checkbox().select(this.skip).onChange((value: boolean) => { this.skip = value })
        Text('重试时跳过密钥冲突的加密区，其余内容正常导入。').layoutWeight(1).fontColor(this.colors.ink)
      }
    }
    this.action(this.mode === 'backup' ? '保存加密备份' : (this.mode === 'local' ? '合并恢复' : '选择文件并导入'),
      () => { this.run(this.mode) }, true)
    this.action('返回', () => { this.reset() })
  }

  build() {
    Scroll() {
      Column({ space: 12 }) {
        Text('备份、导入与导出').fontWeight(FontWeight.Bold).fontSize(20).fontColor(this.colors.ink)
        if (this.progress) {
          Text(this.progress).fontColor(this.colors.accent)
        } else if (this.mode) {
          this.transfer()
        } else {
          this.action('创建加密备份 · .pdca', () => { this.mode = 'backup' }, true)
          this.action('从加密备份恢复', () => { this.mode = 'restore' })
          this.action('导入日记 ZIP', () => { this.mode = 'zip' })
          Divider()
          Text('阅读版 ZIP 未加密，包含普通日记、原图、天气和地点。解压后打开 index.html。')
            .fontSize(15).fontColor(this.colors.muted)
          this.action('导出整本日记', () => { this.run('export') }, true)
          this.action('本月 · ' + this.day.slice(0, 7), () => { this.run('export', this.day.slice(0, 7)) })
          this.action('单日 · ' + this.day, () => { this.run('export', this.day) })
          Divider()
          Row() {
            Text('本机自动备份').fontColor(this.colors.ink).layoutWeight(1)
            Toggle({ type: ToggleType.Switch, isOn: this.enabled }).selectedColor(this.colors.accent)
              .onChange((value: boolean) => { this.run(value ? 'enable' : 'disable') })
          }
          Text('每天最多生成一份，仅保留最近七份。关闭后已有备份仍可恢复。卸载或换机前，请单独创建加密备份。')
            .fontSize(15).fontColor(this.colors.muted)
          ForEach(this.files, (name: string) => {
            this.action('恢复本机备份 · ' + name.slice(5, 15), () => {
              this.selected = name
              this.mode = 'local'
            })
          }, (name: string) => name)
          this.action('关闭', () => { this.onClose(false) })
        }
      }.width('100%').padding(18)
    }.width('100%').constraintSize({ maxHeight: '100%' }).borderRadius(18).backgroundColor(this.colors.paper)
  }
}
