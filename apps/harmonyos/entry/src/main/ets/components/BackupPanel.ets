import { common } from '@kit.AbilityKit'
import { queueBackup } from '../common/BackupQueue'
import { DiaryStore } from '../database/DiaryStore'
import { DiaryPalette } from '../model/DiaryPalette'
import { DiaryFormat } from '../model/DiaryFormat'
import { autoEnabled, autoStatus, localBackups, localSource, restoreLocal, runAutoBackup, setAutoEnabled } from '../utils/AutoBackup'
import { ArchiveSource, chooseArchive, saveBackup } from '../utils/DiaryBackup'
import { RestoreOptions } from '../utils/DiaryMerge'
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
  @State autoBackupEnabled: boolean = false
  @State files: string[] = []
  @State selected: string = ''
  @State autoInfo: string = ''
  @State preview: string = ''
  @State skip: boolean = false
  @State restoreRemoved: boolean = false
  @State fillFields: boolean = false
  @State fillPhotos: boolean = false
  @State fillScore: boolean = false
  @State fillMetadata: boolean = false
  private source: ArchiveSource | null = null

  aboutToAppear(): void {
    this.reload()
  }

  aboutToDisappear(): void {
    this.reset()
  }

  private async reload(): Promise<void> {
    try {
      this.autoBackupEnabled = await autoEnabled()
      this.files = await localBackups(getContext(this))
      const state = await autoStatus()
      this.autoInfo = state.saved ? '最近备份 ' + new Date(state.saved).toLocaleString() : '暂无成功备份记录'
      if (this.autoBackupEnabled) this.autoInfo += state.pending ? ' · 待备份' : ' · 已更新'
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
    this.preview = ''
    this.source = null
    this.restoreRemoved = false
    this.fillFields = false
    this.fillPhotos = false
    this.fillScore = false
    this.fillMetadata = false
    this.skip = false
  }

  private async restore(context: common.UIAbilityContext, status: (text: string) => void): Promise<string> {
    const options = new RestoreOptions()
    options.preview = !this.preview
    if (options.preview) {
      this.source = this.mode === 'local' ? localSource(context, this.selected) :
        await chooseArchive(context, this.mode === 'zip')
    } else {
      options.restoreRemoved = this.restoreRemoved
      options.fillFields = this.fillFields
      options.fillPhotos = this.fillPhotos
      options.fillScore = this.fillScore
      options.fillMetadata = this.fillMetadata
    }
    const source = this.source
    if (!source) return ''
    const result = this.mode === 'local' ? await restoreLocal(source, this.store, status, this.skip, options) :
      await source.read(this.store, this.password, status, this.skip, options)
    if (options.preview) {
      this.preview = result
      return ''
    }
    return result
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
      if (mode === 'enable' || mode === 'disable' || mode === 'update') {
        this.progress = '正在更新本机备份…'
        if (mode !== 'update') await setAutoEnabled(mode === 'enable')
        if (mode !== 'disable') await runAutoBackup(context, this.store, mode === 'update')
        return
      }
      this.progress = '正在读取文件…'
      let message = ''
      if (mode === 'backup') {
        message = await saveBackup(context, this.store, this.password, status)
      } else if (mode === 'export') {
        message = await exportDiary(context, this.store, prefix, status, this.format)
      } else {
        message = await this.restore(context, status)
      }
      if (!message) return
      refresh = mode === 'restore' || mode === 'local' || mode === 'zip'
      this.reset()
      if (refresh) {
        AlertDialog.show({ title: '导入完成', message: message, primaryButton: { value: '知道了', action: () => {} } })
      } else {
        this.notify(message)
      }
    } catch (error) {
      if (String(error).includes('Protected conflict')) {
        this.notify('加密区密钥不同，已取消导入。可勾选跳过冲突区后再试。')
      } else if (String(error).includes('Archive changed')) {
        this.reset()
        this.notify('文件已更新，请重新检查')
      } else if (String(error).includes('Target exists')) {
        this.notify('目标文件已有内容，请另存为新文件')
      } else if (mode === 'zip') {
        this.notify('请检查本应用生成的完整 ZIP 和可用空间')
      } else if (mode === 'restore' || mode === 'local') {
        this.notify('恢复失败，请检查密码、备份文件和可用空间')
      } else {
        this.notify('操作失败，请检查原图、存储空间和文件读写权限')
      }
    } finally {
      if (!this.preview) this.password = ''
      this.confirmation = ''
      if (mode === 'enable' || mode === 'disable' || mode === 'update') await this.reload()
      this.progress = ''
      this.onBusy(false)
      if (refresh) {
        queueBackup()
        this.onClose(true)
      }
    }
  }

  @Builder
  action(label: string, callback: () => void, primary: boolean = false) {
    Button(label).width('100%').fontColor(primary ? this.colors.onAccent : this.colors.ink)
      .backgroundColor(primary ? this.colors.accent : this.colors.soft).onClick(callback)
  }

  @Builder
  option(label: string, selected: boolean, change: (value: boolean) => void) {
    Row() {
      Checkbox().select(selected).onChange(change)
      Text(label).layoutWeight(1).fontColor(this.colors.ink)
    }
  }

  @Builder
  choices() {
    Text(this.preview).fontColor(this.colors.accent)
    Text('尚未写入。默认保留已有日记、复盘与笔记，仅补齐缺失天气。也可以选择以下操作。')
      .fontColor(this.colors.muted)
    this.option('恢复本地已删除的日记', this.restoreRemoved, (value: boolean) => { this.restoreRemoved = value })
    this.option('补齐空栏目，保留手动清空的计划', this.fillFields, (value: boolean) => { this.fillFields = value })
    this.option('按栏目补齐缺图，相同原图只保留一次', this.fillPhotos, (value: boolean) => { this.fillPhotos = value })
    this.option('补齐未评分的日记', this.fillScore, (value: boolean) => { this.fillScore = value })
    this.option('补齐空白心情、合并标签和收藏', this.fillMetadata, (value: boolean) => { this.fillMetadata = value })
    if (this.mode !== 'zip') {
      this.option('跳过密钥不同的加密区', this.skip, (value: boolean) => { this.skip = value })
    }
    this.action('确认合并', () => { this.run(this.mode) }, true)
    this.action('仅检查，返回', () => { this.reset() })
  }

  @Builder
  transfer() {
    if (this.mode === 'backup') {
      Text('包含日记、图片、天气、位置、复盘和笔记本。独立加密内容仍需原密码。请妥善保管备份密码，遗失无法找回。')
        .fontColor(this.colors.ink)
    } else {
      Text('先检查文件并预览可恢复内容，确认后才会合并。').fontColor(this.colors.ink)
    }
    if (this.mode === 'zip') {
      Text('仅支持本应用导出的 ZIP。旧版仅含阅读页，部分计划和天气信息无法还原。').fontColor(this.colors.muted)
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
    this.action(this.mode === 'backup' ? '保存加密备份' : '检查并预览', () => { this.run(this.mode) }, true)
    this.action('返回', () => { this.reset() })
  }

  build() {
    Scroll() {
      Column({ space: 12 }) {
        Text('备份、导入与导出').fontWeight(FontWeight.Bold).fontSize(20).fontColor(this.colors.ink)
        if (this.progress) {
          Text(this.progress).fontColor(this.colors.accent)
        } else if (this.preview) {
          this.choices()
        } else if (this.mode) {
          this.transfer()
        } else {
          this.action('创建加密备份 · .pdca', () => { this.mode = 'backup' }, true)
          this.action('检查或恢复加密备份', () => { this.mode = 'restore' })
          this.action('检查或导入日记 ZIP', () => { this.mode = 'zip' })
          Divider()
          Text('阅读版 ZIP 未加密，包含普通日记、原图、天气和地点。解压后打开 index.html。')
            .fontSize(15).fontColor(this.colors.muted)
          this.action('导出整本日记', () => { this.run('export') }, true)
          this.action('本月 · ' + this.day.slice(0, 7), () => { this.run('export', this.day.slice(0, 7)) })
          this.action('单日 · ' + this.day, () => { this.run('export', this.day) })
          Divider()
          Row() {
            Text('本机自动备份').fontColor(this.colors.ink).layoutWeight(1)
            Toggle({ type: ToggleType.Switch, isOn: this.autoBackupEnabled }).selectedColor(this.colors.accent)
              .onChange((value: boolean) => { this.run(value ? 'enable' : 'disable') })
          }
          Text(this.autoInfo).fontColor(this.colors.accent)
          Text('每天更新同一份备份，保留最近七份。关闭后仍可恢复。卸载或换机前，请单独创建加密备份。')
            .fontSize(15).fontColor(this.colors.muted)
          if (this.autoBackupEnabled) {
            this.action('立即更新备份', () => { this.run('update') })
          }
          ForEach(this.files, (name: string) => {
            this.action('检查或恢复 · ' + name.slice(5, 15), () => {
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
