import { AppLock } from '../database/AppLock'
import { DIARY_SECTIONS, DIARY_ORDER, dayKey, localDay } from '../model/Diary'
import { saveSafetyBackup, setExtendedRetention, extendedRetention, localBackupLabel } from '../utils/AutoBackup'
import { common } from '@kit.AbilityKit'
import { queueBackup } from '../common/BackupQueue'
import { DiaryStore } from '../database/DiaryStore'
import { DiaryPalette } from '../model/DiaryPalette'
import { DiaryFormat } from '../model/DiaryFormat'
import { autoEnabled, autoStatus, localBackups, localSource, restoreLocal, runAutoBackup, setAutoEnabled } from '../utils/AutoBackup'
import { ArchiveSource, chooseArchive, saveBackup } from '../utils/DiaryBackup'
import { RestoreOptions } from '../utils/DiaryMerge'
import { exportDiary, DiaryExportOptions } from '../utils/DiaryExport'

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
  @State appPassword: string = ''
  @State extended: boolean = false
  @State customize: boolean = false
  @State selection: DiaryExportOptions = new DiaryExportOptions()
  @State included: boolean[] = DIARY_SECTIONS.map(() => true)
  @State progress: string = ''
  @State autoBackupEnabled: boolean = false
  @State files: string[] = []
  @State selected: string = ''
  @State autoInfo: string = ''
  @State preview: string = ''
  @State startDay: string = ''
  @State endDay: string = ''
  @State diaries: boolean = true
  @State notebooks: boolean = true
  @State reviews: boolean = true
  @State privateDiary: boolean = true
  @State bookName: string = ''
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
      this.extended = await extendedRetention()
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
    this.appPassword = ''
    this.selected = ''
    this.password = ''
    this.confirmation = ''
    this.preview = ''
    this.startDay = ''
    this.endDay = ''
    this.diaries = true
    this.notebooks = true
    this.reviews = true
    this.privateDiary = true
    this.bookName = ''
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
      if (this.startDay && this.endDay && this.startDay > this.endDay) {
        this.notify('结束日期不能早于开始日期')
        return ''
      }
      if (!this.diaries && !this.notebooks && !this.reviews && !this.privateDiary) {
        this.notify('请至少选择一种恢复内容')
        return ''
      }
      options.startDay = this.startDay
      options.endDay = this.endDay
      options.diaries = this.diaries
      options.notebooks = this.notebooks
      options.reviews = this.reviews
      options.privateDiary = this.privateDiary
      options.bookName = this.bookName.trim()
      options.restoreRemoved = this.restoreRemoved
      options.fillFields = this.fillFields
      options.fillPhotos = this.fillPhotos
      options.fillScore = this.fillScore
      options.fillMetadata = this.fillMetadata
    }
    const source = this.source
    if (!source) return ''
    if (!options.preview) {
      this.progress = '正在创建恢复前快照…'
      try {
        await saveSafetyBackup(context, this.store, this.mode === 'local' ? this.selected : '')
      } catch (_) {
        throw new Error('Safety backup failed')
      }
      if (!AppStorage.get<boolean>('appUnlocked')) return ''
    }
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
      if (mode === 'backup' || mode === 'export') {
        const password = this.appPassword
        this.appPassword = ''
        if (!password) {
          this.notify('请先输入应用密码')
          return
        }
        try {
          await AppLock.unlock(password, true)
        } catch (_) {
          const seconds = await AppLock.retry().catch(() => 0)
          this.notify(seconds ? '请在 ' + seconds + ' 秒后重试' : '应用密码错误或已锁定')
          return
        }
      }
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
        this.selection.sections = this.included.slice()
        message = await exportDiary(context, this.store, prefix, status, this.format, this.selection)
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
      if (String(error).includes('Unsupported EXIF')) {
        this.notify('清除 EXIF 仅支持完整 JPEG，请取消图片导出或更换图片')
      } else if (String(error).includes('Safety backup failed')) {
        this.notify('恢复前快照创建失败，请检查存储空间，尚未导入')
      } else if (String(error).includes('Protected conflict')) {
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

  chooseDay(start: boolean): void {
    DatePickerDialog.show({ start: new Date(1900, 0, 1), end: new Date(),
      selected: localDay((start ? this.startDay : this.endDay) || this.day),
      onDateAccept: (date: Date) => {
        if (start) this.startDay = dayKey(date)
        else this.endDay = dayKey(date)
      } })
  }

  @Builder
  choices() {
    Text(this.preview).fontColor(this.colors.accent)
    Text('确认时先生成本机加密快照。默认保留已有日记、复盘与笔记，仅补齐缺失天气。也可以选择以下操作。')
      .fontColor(this.colors.muted)
    if (this.mode !== 'zip') {
      this.option('普通日记、天气和图片', this.diaries, (v: boolean) => { this.diaries = v })
      this.option('隐私日记', this.privateDiary, (v: boolean) => { this.privateDiary = v })
      this.option('复盘', this.reviews, (v: boolean) => { this.reviews = v })
      this.option('笔记本', this.notebooks, (v: boolean) => { this.notebooks = v })
      if (this.notebooks) {
        TextInput({ text: this.bookName, placeholder: '指定笔记本全名（留空为全部）' })
          .onChange((value: string) => { this.bookName = value })
      }
    }
    if (this.diaries || this.privateDiary) {
      Text('日记日期范围（不限制复盘和笔记）').fontColor(this.colors.muted)
      Flex({ wrap: FlexWrap.Wrap }) {
        Button(this.startDay || '开始日期').onClick(() => { this.chooseDay(true) })
        Button(this.endDay || '结束日期').onClick(() => { this.chooseDay(false) })
        Button('全部').onClick(() => { this.startDay = ''; this.endDay = '' })
      }.width('100%')
    }
    if (this.diaries) {
      this.option('恢复本地已删除的日记', this.restoreRemoved, (value: boolean) => { this.restoreRemoved = value })
      this.option('补齐空栏目和缺失快照，保留手动清空的计划', this.fillFields, (value: boolean) => { this.fillFields = value })
      this.option('按栏目补齐缺图，相同原图只保留一次', this.fillPhotos, (value: boolean) => { this.fillPhotos = value })
      this.option('补齐未评分的日记', this.fillScore, (value: boolean) => { this.fillScore = value })
      this.option('补齐空白心情、合并标签和收藏', this.fillMetadata, (value: boolean) => { this.fillMetadata = value })
    }
    if (this.mode !== 'zip') {
      this.option('跳过密钥不同的加密区', this.skip, (value: boolean) => { this.skip = value })
    }
    this.action('确认合并', () => { this.run(this.mode) }, true)
    this.action('仅检查，返回', () => { this.reset() })
  }

  @Builder
  applicationPassword() {
    TextInput({ text: this.appPassword, placeholder: '导出前请验证应用密码' })
      .type(InputType.Password).enableAutoFill(false).fontColor(this.colors.ink).backgroundColor(this.colors.soft)
      .onChange((value: string) => { AppLock.touch(); this.appPassword = value })
  }

  @Builder
  filters() {
    this.option('原图（可能含拍摄地点）', this.selection.photos, (v: boolean) => { this.selection.photos = v })
    if (this.selection.photos) {
      this.option('清除 JPEG 的 EXIF 和注释', this.selection.stripExif, (v: boolean) => { this.selection.stripExif = v })
      if (this.selection.stripExif) {
        Text('仅支持 JPEG，其他格式将停止导出。去除方向信息可能影响图片显示。').fontColor(this.colors.muted)
      }
    }
    this.option('天气', this.selection.weather, (v: boolean) => { this.selection.weather = v })
    if (this.selection.weather) {
      this.option('地点与坐标', this.selection.location, (v: boolean) => { this.selection.location = v })
    }
    this.option('标签', this.selection.tags, (v: boolean) => { this.selection.tags = v })
    this.option('收藏', this.selection.favorite, (v: boolean) => { this.selection.favorite = v })
    this.option('心情', this.selection.mood, (v: boolean) => { this.selection.mood = v })
    this.option('每日评分', this.selection.score, (v: boolean) => { this.selection.score = v })
    this.option('模板和自定义卡片（含隐藏项）', this.selection.cards, (v: boolean) => { this.selection.cards = v })
    Text('内置栏目 · 排除改进时也会排除自动继承的计划').fontColor(this.colors.muted)
    ForEach(DIARY_ORDER, (i: number) => {
      this.option(DIARY_SECTIONS[i], this.included[i], (v: boolean) => { this.included[i] = v })
    })
  }

  @Builder
  transfer() {
    if (this.mode === 'backup') {
      this.applicationPassword()
      Text('包含日记、图片、天气、位置、复盘和笔记本。独立加密内容仍需原密码。请妥善保管备份密码，遗失无法找回。')
        .fontColor(this.colors.ink)
    } else {
      Text('先检查文件并预览可恢复内容，确认后才会合并。').fontColor(this.colors.ink)
    }
    if (this.mode === 'zip') {
      Text('仅支持本应用导出的 ZIP。旧版仅含阅读页，部分计划和天气信息无法还原。').fontColor(this.colors.muted)
    } else if (this.mode === 'local') {
      Text('本机备份 · ' + localBackupLabel(this.selected)).fontColor(this.colors.accent)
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
          this.action(this.customize ? '收起导出选项' : '选择导出内容', () => { this.customize = !this.customize })
          if (this.customize) {
            this.filters()
          }
          this.applicationPassword()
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
          Text('每天更新同一份备份，保留最近七份。恢复前快照单独保留两份。关闭后仍可恢复。卸载或换机前，请单独创建加密备份。')
            .fontSize(15).fontColor(this.colors.muted)
          if (this.autoBackupEnabled) {
            this.option('额外保留最近 4 周和 12 个月的备份', this.extended, (v: boolean) => {
              setExtendedRetention(v).then(() => { this.extended = v })
                .catch(() => { this.notify('无法设置备份保留期') })
            })
            this.action('立即更新备份', () => { this.run('update') })
          }
          ForEach(this.files, (name: string) => {
            this.action('检查或恢复 · ' + localBackupLabel(name), () => {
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
