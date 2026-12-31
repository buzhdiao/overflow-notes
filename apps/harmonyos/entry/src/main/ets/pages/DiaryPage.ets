import { PrivacyGuard } from '../common/PrivacyGuard'
import { PrivateDiary } from '../database/PrivateDiary'
import { DatabaseHelper } from '../database/DatabaseHelper'
import { router } from '@kit.ArkUI'
import { NotebookStore } from '../database/NotebookStore'
import { transferDiary } from '../utils/DiaryBackup'
import { DiaryImage } from '../components/DiaryImage'
import { DiaryFormat } from '../model/DiaryFormat'
import { DiaryFormatPanel } from '../components/DiaryFormatPanel'
import { exportDiary } from '../utils/DiaryExport'
import { DiarySpeech } from '../common/DiarySpeech'
import { discardPhoto, migratePhotos, pickPhotos } from '../common/DiaryPhotos'
import { common } from '@kit.AbilityKit'
import { DiaryStore } from '../database/DiaryStore'
import { MAX_SCORE, validScore, DIARY_SECTIONS, JOURNAL_INDEX, Diary, DailyWeather, dayKey, localDay, nextOne } from '../model/Diary'
import { backgroundAllowed, clockText, collectToday } from '../common/DiaryWeather'
import { scheduleDaily } from '../common/DailySchedule'

const WEATHER_OPTIONS: string[] = ['晴', '多云', '阴', '小雨', '中雨', '大雨', '雷阵雨', '雪', '雨夹雪', '雾', '霾', '大风']
const INK = '#193F37'
const GREEN = '#216B56'
const HINTS: string[] = ['想完成什么？怎样算完成？', '实际做了什么？', '结果与预期有哪些差异？为什么？', '下一次要做出什么具体调整？',
  '今天心情怎么样？记下生活里的小事，或是突然冒出的想法。']

@Entry
@Component
struct DiaryPage {
  @State entry: Diary = new Diary(dayKey(new Date()))
  @State recent: string[] = []
  @State busy: boolean = false
  @State ready: boolean = false
  @State status: string = ''
  @State weatherHint: string = ''
  @State listening: number = -1
  @State preview: string = ''
  @State expanded: string = ''
  @State finishing: boolean = false
  private speech?: DiarySpeech
  private store: DiaryStore = new DiaryStore()
  private timer: number = -1
  private revision: number = 0
  private saved: number = 0
  private writing: Promise<boolean> | null = null
  @State placeHint: string = ''
  @State scheduleHint: string = ''
  @State format: DiaryFormat = new DiaryFormat()
  @State formatting: boolean = false
  @State choosingExport: boolean = false
  @State transferMode: string = ''
  @State password: string = ''
  @State confirmation: string = ''
  @State exportProgress: string = ''
  @State editingWeather: boolean = false
  @State choice: string = ''
  @State placeInput: string = ''
  @State timeInput: string = ''
  private observation: DailyWeather | null = null
  private weatherVersion: number = 0
  private scroller: Scroller = new Scroller()
  private dailyTimer: number = -1
  @State today: string = dayKey(new Date())
  private collecting: boolean = false
  private visible: boolean = true
  private guard?: PrivacyGuard
  private vault?: PrivateDiary
  private closing: boolean = false
  private privateTimer: number = -1
  private privateRevision: number = 0
  private privateSaved: number = 0
  @State privateStage: string = ''
  @State privateDay: string = ''
  @State privatePassword: string = ''
  @State privateRepeat: string = ''
  @State privateText: string = ''
  @State privateMessage: string = ''
  @State checking: boolean = false

  aboutToAppear(): void {
    try {
      this.format = DiaryFormat.load(getContext(this))
    } catch (_) {
      console.warn('Using default diary format')
    }
    this.start()
  }

  onPageShow(): void {
    this.visible = true
    if (this.ready) this.refreshDay()
  }

  onPageHide(): void {
    this.visible = false
    this.lockPrivate()
    clearTimeout(this.dailyTimer)
    this.cancelSpeech()
    this.flush()
  }

  aboutToDisappear(): void {
    this.lockPrivate()
  }

  onBackPress(): boolean {
    if (this.vault) {
      this.lockPrivate()
      return true
    }
    if (this.formatting) {
      if (!this.busy) this.formatting = false
      return true
    }
    if (this.choosingExport) {
      if (!this.busy) {
        if (this.transferMode) this.resetTransfer()
        else this.choosingExport = false
      }
      return true
    }
    if (this.editingWeather) {
      this.editingWeather = false
      return true
    }
    if (this.listening >= 0) {
      this.cancelSpeech()
      return true
    }
    if (this.busy) return true
    if (this.revision === this.saved) return false
    this.flush()
    return true
  }

  async start(): Promise<void> {
    this.busy = true
    try {
      this.status = '正在打开加密日记…'
      await this.store.open(getContext(this))
      this.status = '正在检查图片…'
      await migratePhotos(getContext(this))
      await new NotebookStore().initialize()
      await PrivateDiary.initialize(DatabaseHelper.getInstance().getStore())
      await this.store.ensureThrough(this.today)
      this.busy = false
      await this.selectDay(this.today)
      this.armClock()
      this.configureSchedule()
    } catch (_) {
      this.status = '加密库或图片迁移失败，请检查空间并重试'
      this.busy = false
    }
  }

  async selectDay(day: string): Promise<void> {
    if (this.vault || this.busy || this.choosingExport || this.editingWeather || this.listening >= 0 || day > dayKey(new Date())) return
    this.busy = true
    try {
      if (!await this.flush()) return
      await this.store.ensureDay(day)
      const observation = await this.store.observation(day)
      const next = await this.store.read(day)
      this.recent = await this.store.recent()
      this.expanded = ''
      this.entry = next
      this.ready = true
      this.status = next.hasContent() ? '已保存' : '输入后自动保存'
      this.showObservation(observation)
      if (day === dayKey(new Date()) && !next.weather && !observation?.summary) this.fetchWeather()
    } catch (_) {
      this.status = '读取失败，请重试'
    } finally {
      this.busy = false
    }
  }

  async configureSchedule(): Promise<void> {
    try {
      await scheduleDaily(getContext(this))
      this.scheduleHint = backgroundAllowed(getContext(this)) ? '每日 01:00 后尝试自动记录' :
        '后台记录需在系统设置中将位置设为“始终允许”'
    } catch (_) {
      this.scheduleHint = '后台任务未启用，打开应用时补建日记'
    }
  }

  armClock(): void {
    clearTimeout(this.dailyTimer)
    if (!this.visible) return
    const now = new Date()
    const midnight = new Date(now.getFullYear(), now.getMonth(), now.getDate() + 1)
    const due = Math.min(midnight.getTime(), nextOne(now).getTime())
    this.dailyTimer = setTimeout(() => { this.refreshDay() }, due - now.getTime() + 100)
  }

  async refreshDay(): Promise<void> {
    this.armClock()
    this.configureSchedule()
    const day = dayKey(new Date())
    try {
      await this.store.ensureThrough(day)
      const follow = this.entry.day === this.today && this.today !== day
      this.today = day
      if (follow && !this.busy && this.listening < 0) await this.selectDay(day)
      if (this.entry.day !== day || !this.entry.weather) await this.fetchWeather()
    } catch (_) {
      this.notify('每日记录更新失败，请稍后重试')
    }
  }

  showObservation(item: DailyWeather | null): void {
    this.observation = item
    this.placeHint = ''
    if (item) {
      const place = item.location()
      this.placeHint = (place ? place + ' · ' : '') + (item.source === '手动' ? '' : '定位 ') +
        clockText(new Date(item.captured))
    }
    if (item?.summary) {
      this.weatherHint = item.summary + ' · ' + item.source
    } else if (this.entry.weather) {
      this.weatherHint = this.entry.weather
    } else if (this.entry.day !== dayKey(new Date())) {
      this.weatherHint = '当日无天气记录'
    } else {
      this.weatherHint = new Date().getHours() < 1 ? '凌晨 01:00 后自动记录天气' : '天气不可用 · 重试'
    }
  }

  async fetchWeather(): Promise<void> {
    const day = dayKey(new Date())
    if (this.collecting || !this.visible || new Date().getHours() < 1) return
    if (day === this.entry.day && this.observation?.summary) return
    const version = this.weatherVersion
    this.collecting = true
    if (this.entry.day === day) this.weatherHint = '正在获取天气…'
    try {
      const item = await collectToday(this.store, day, getContext(this) as common.UIAbilityContext)
      if (this.entry.day !== day || version !== this.weatherVersion) return
      this.showObservation(item)
      if (!item) this.weatherHint = '需要大致位置权限 · 重试'
    } catch (_) {
      if (this.entry.day === day && version === this.weatherVersion) this.weatherHint = '天气不可用 · 重试'
    } finally {
      this.collecting = false
    }
  }

  editWeather(): void {
    this.choice = ''
    this.placeInput = this.observation?.location() || ''
    this.timeInput = this.observation ? clockText(new Date(this.observation.captured)) : '01:00'
    this.editingWeather = true
    this.scroller.scrollTo({ xOffset: 0, yOffset: 0 })
  }

  async saveWeather(): Promise<void> {
    if (this.busy || !this.choice) return
    if (!/^([01]\d|2[0-3]):[0-5]\d$/.test(this.timeInput)) {
      this.notify('时间请使用 24 小时制，例如 08:30')
      return
    }
    const date = localDay(this.entry.day)
    date.setHours(Number(this.timeInput.slice(0, 2)), Number(this.timeInput.slice(3)), 0, 0)
    const item = new DailyWeather(date, 0, 0)
    item.summary = this.choice
    item.place = this.placeInput.trim()
    item.source = '手动'
    this.busy = true
    try {
      await this.store.saveManual(item)
      this.weatherVersion++
      this.showObservation(item)
      this.editingWeather = false
    } catch (_) {
      this.notify('天气保存失败，请重试')
    } finally {
      this.busy = false
    }
  }

  change(index: number, text: string): void {
    if (this.busy || text === this.entry.fields[index]) return
    if (index === 0) this.entry.manualPlan = true
    const fields = this.entry.fields.slice()
    fields[index] = text
    this.entry.fields = fields
    this.scheduleSave()
  }

  changeScore(value: number): void {
    if (this.busy || !validScore(value) || value === this.entry.score) return
    this.entry.score = value
    this.scheduleSave()
  }

  scheduleSave(): void {
    this.revision++
    this.status = '待保存'
    clearTimeout(this.timer)
    this.timer = setTimeout(() => { this.flush() }, 600)
  }

  // 同一时间只允许一次写入，写入期间产生的编辑在下一轮保存。
  async writeChanges(): Promise<boolean> {
    try {
      while (this.saved !== this.revision) {
        const version = this.revision
        this.status = '保存中…'
        await this.store.save(this.entry)
        this.saved = version
      }
      this.status = this.entry.hasContent() ? '已保存' : '输入后自动保存'
      return true
    } catch (_) {
      this.status = '保存失败，请重试'
      return false
    } finally {
      this.writing = null
    }
  }

  async flush(): Promise<boolean> {
    clearTimeout(this.timer)
    if (this.writing) return this.writing
    if (this.saved === this.revision) return true
    this.writing = this.writeChanges()
    return this.writing
  }

  notify(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message })
  }

  async addPhotos(index: number): Promise<void> {
    if (this.busy || this.listening >= 0) return
    this.busy = true
    try {
      const names = await pickPhotos(index)
      if (names.length === 0) return
      this.entry.photos = this.entry.photos.concat(names)
      this.revision++
      await this.flush()
    } catch (_) {
      this.notify('图片导入失败，请检查存储空间后重试')
    } finally {
      this.busy = false
    }
  }

  async removePhoto(name: string): Promise<void> {
    if (this.busy || !this.entry.photos.includes(name)) return
    this.busy = true
    const previous = this.entry.photos
    this.entry.photos = previous.filter((item: string) => item !== name)
    this.expanded = ''
    this.revision++
    if (await this.flush()) {
      try {
        await discardPhoto(name)
      } catch (_) {
        this.notify('图片已移除，清理存储失败')
      }
    } else {
      this.entry.photos = previous
      this.revision++
      this.notify('移除失败，已保留图片')
    }
    this.busy = false
  }

  cancelSpeech(): void {
    this.speech?.cancel()
    this.speech = undefined
    this.listening = -1
    this.finishing = false
    this.preview = ''
  }

  dictate(index: number): void {
    if (this.busy || this.finishing) return
    if (this.listening === index) {
      this.finishing = true
      this.speech?.finish()
      return
    }
    if (this.listening >= 0) return
    const day = this.entry.day
    this.listening = index
    this.preview = '准备麦克风…'
    this.speech = new DiarySpeech((text: string) => {
      this.preview = text
    }, (text: string, error: string) => {
      this.cancelSpeech()
      if (day !== this.entry.day) return
      if (text) {
        const previous = this.entry.fields[index]
        this.change(index, previous ? previous + '\n' + text : text)
        this.flush()
      }
      if (error) this.notify(error)
      else if (!text) this.notify('没有识别到语音')
    })
    this.speech.start(getContext(this) as common.UIAbilityContext)
  }

  async openPrivate(): Promise<void> {
    if (!this.visible || this.busy || this.vault || this.closing || this.listening >= 0) return
    const vault = new PrivateDiary(this.entry.day)
    this.vault = vault
    this.privateDay = this.entry.day
    const guard = new PrivacyGuard(getContext(this) as common.UIAbilityContext, () => { this.lockPrivate() })
    this.guard = guard
    this.privateStage = 'opening'
    try {
      await guard.start()
      if (this.vault !== vault) return
      const setup = await vault.needsPasswordSetup()
      if (this.vault === vault) this.privateStage = setup ? 'setup' : 'password'
    } catch (_) {
      if (this.vault === vault) {
        this.lockPrivate()
        this.notify('无法开启安全窗口，请重试')
      }
    }
  }

  async unlockPrivate(): Promise<void> {
    const vault = this.vault
    if (!vault || this.checking || !this.privatePassword) return
    const setup = this.privateStage === 'setup'
    if (setup && (this.privatePassword.length < 8 || this.privatePassword !== this.privateRepeat)) {
      this.privateMessage = '密码至少 8 位，两次输入须一致'
      return
    }
    this.checking = true
    this.privateMessage = ''
    const pending = vault.unlock(this.privatePassword, setup)
    this.privatePassword = ''
    this.privateRepeat = ''
    try {
      const text = await pending
      if (this.vault !== vault || !this.visible) return
      this.privateText = text
      this.privateStage = 'editor'
    } catch (_) {
      if (this.vault === vault) this.privateMessage = setup ? '设置失败，请退出后重试' : '密码错误或无法解锁'
    } finally {
      if (this.vault === vault) this.checking = false
    }
  }

  async savePrivate(): Promise<void> {
    clearTimeout(this.privateTimer)
    const vault = this.vault
    if (!vault || this.privateStage !== 'editor' || this.privateSaved === this.privateRevision) return
    const revision = this.privateRevision
    try {
      await vault.save(this.privateText)
      if (vault !== this.vault) return
      this.privateSaved = revision
      if (revision === this.privateRevision) this.privateMessage = '已保存'
    } catch (_) {
      if (vault === this.vault) this.privateMessage = '保存失败，请重试'
    }
  }

  lockPrivate(): void {
    const vault = this.vault
    if (!vault) return
    const guard = this.guard
    clearTimeout(this.privateTimer)
    if (this.privateStage === 'editor' && this.privateRevision !== this.privateSaved) {
      vault.save(this.privateText).catch(() => {})
    }
    this.closing = true
    this.vault = undefined
    this.guard = undefined
    this.privateStage = ''
    this.privateText = ''
    this.privatePassword = ''
    this.privateRepeat = ''
    this.privateMessage = ''
    this.privateDay = ''
    this.checking = false
    this.privateSaved = 0
    this.privateRevision = 0
    Promise.all([vault.close(), guard?.stop()]).catch(() => {
      this.notify('保存失败，请检查存储空间')
    }).finally(() => { this.closing = false })
  }

  async applyFormat(value: DiaryFormat): Promise<void> {
    if (this.busy) return
    this.busy = true
    try {
      await value.save(getContext(this))
      this.format = value
      this.formatting = false
    } catch (_) {
      this.notify('排版设置保存失败，请重试')
    } finally {
      this.busy = false
    }
  }

  resetTransfer(): void {
    this.password = ''
    this.confirmation = ''
    this.transferMode = ''
    this.exportProgress = ''
  }

  async transfer(): Promise<void> {
    if (this.busy) return
    const mode = this.transferMode
    if (mode === 'backup' && (this.password.length < 8 || this.password !== this.confirmation)) {
      this.notify('请设置至少 8 位密码，并确保两次输入一致')
      return
    }
    if (mode === 'restore' && !this.password) {
      this.notify('请输入备份密码')
      return
    }
    this.busy = true
    try {
      if (!await this.flush()) {
        this.notify('日记保存失败，请先重试保存')
        return
      }
      this.exportProgress = '请选择文件位置'
      const message = await transferDiary(getContext(this) as common.UIAbilityContext, this.store,
        mode, this.password, (status: string) => { this.exportProgress = status })
      if (!message) return
      this.notify(message)
      this.choosingExport = false
      if (mode !== 'backup') {
        this.busy = false
        await this.selectDay(this.entry.day)
      }
    } catch (_) {
      this.notify(mode === 'backup' ? '备份失败，请检查原图和存储空间' :
        (mode === 'zip' ? '导入失败，请选择完整的本应用 ZIP' : '恢复失败，请检查密码和备份文件'))
    } finally {
      this.busy = false
      this.resetTransfer()
    }
  }

  async saveBook(prefix: string): Promise<void> {
    if (this.busy) return
    this.busy = true
    try {
      if (!await this.flush()) {
        this.notify('请先保存日记，再导出')
        return
      }
      const message = await exportDiary(getContext(this) as common.UIAbilityContext, this.store,
        prefix, (status: string) => { this.exportProgress = status }, this.format)
      this.notify(message)
      this.choosingExport = false
    } catch (_) {
      this.notify('导出失败，请检查存储空间和保存位置')
    } finally {
      this.exportProgress = ''
      this.busy = false
    }
  }

  pickDay(): void {
    DatePickerDialog.show({
      start: new Date(1900, 0, 1),
      end: new Date(),
      selected: localDay(this.entry.day),
      onDateAccept: (date: Date) => { this.selectDay(dayKey(date)) }
    })
  }

  @Builder
  exportPanel() {
    Column({ space: 14 }) {
      Text('备份、导入与导出').fontWeight(FontWeight.Bold).fontSize(20).fontColor(INK)
      if (this.busy) {
        Text(this.exportProgress || '正在保存日记…').fontColor(GREEN)
      } else {
        if (this.transferMode) {
          if (this.transferMode === 'backup') {
            Text('备份包含日记、图片、天气、位置和笔记本。加密笔记本仍需原密码。请妥善保管密码，遗失无法找回。').fontColor(INK)
          } else {
            Text('保留已有日记和本地天气，重复笔记按编号跳过。').fontColor(INK)
          }
          if (this.transferMode === 'zip') {
            Text('仅支持本应用导出的 ZIP。计划和天气按导出时的文字导入。').fontColor('#586D63')
          } else {
            TextInput({ text: this.password, placeholder: this.transferMode === 'backup' ? '设置备份密码，至少 8 位' : '备份密码' })
              .type(InputType.Password).onChange((value: string) => { this.password = value })
            if (this.transferMode === 'backup') {
              TextInput({ text: this.confirmation, placeholder: '再次输入密码' })
                .type(InputType.Password).onChange((value: string) => { this.confirmation = value })
            }
          }
          Button(this.transferMode === 'backup' ? '保存加密备份' : '选择文件并导入').width('100%')
            .backgroundColor(GREEN).onClick(() => { this.transfer() })
          Button('返回').fontColor(INK).backgroundColor(Color.Transparent).onClick(() => { this.resetTransfer() })
        } else {
          Button('创建加密备份 · .pdca').width('100%').backgroundColor(GREEN)
            .onClick(() => { this.transferMode = 'backup' })
          Button('从加密备份恢复').width('100%').backgroundColor('#EAF4ED').fontColor(GREEN)
            .onClick(() => { this.transferMode = 'restore' })
          Button('导入日记 ZIP').width('100%').backgroundColor('#EAF4ED').fontColor(GREEN)
            .onClick(() => { this.transferMode = 'zip' })
          Divider()
          Text('导出阅读版 ZIP，解压后打开 index.html。包含原图、天气和地点，未加密。')
            .fontSize(15).lineHeight(23).fontColor('#586D63')
          Button('整本日记').width('100%').backgroundColor(GREEN)
            .onClick(() => { this.saveBook('') })
          Button('本月 · ' + this.entry.day.slice(0, 7)).width('100%').backgroundColor('#EAF4ED').fontColor(GREEN)
            .onClick(() => { this.saveBook(this.entry.day.slice(0, 7)) })
          Button('单日 · ' + this.entry.day).width('100%').backgroundColor('#EAF4ED').fontColor(GREEN)
            .onClick(() => { this.saveBook(this.entry.day) })
          Button('取消').fontColor(INK).backgroundColor(Color.Transparent)
            .onClick(() => { this.choosingExport = false })
        }
      }
    }.width('100%').padding(18).borderRadius(18).backgroundColor(Color.White)
  }

  @Builder
  weatherEditor() {
    Column({ space: 10 }) {
      Text(this.entry.day + ' · 手动记录天气').fontWeight(FontWeight.Bold).fontColor(INK)
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(WEATHER_OPTIONS, (option: string) => {
          Button(option).fontSize(14).height(34).margin(3)
            .backgroundColor(this.choice === option ? GREEN : '#EAF4ED')
            .fontColor(this.choice === option ? Color.White : GREEN)
            .onClick(() => { this.choice = option })
        }, (option: string) => option)
      }
      TextInput({ text: this.placeInput, placeholder: '地点（选填）' })
        .maxLength(60).onChange((value: string) => { this.placeInput = value })
      Row({ space: 10 }) {
        Text('当地时间').fontColor(INK)
        TextInput({ text: this.timeInput, placeholder: '01:00' }).layoutWeight(1)
          .maxLength(5).onChange((value: string) => { this.timeInput = value })
      }
      Row({ space: 12 }) {
        Button('取消').fontColor(GREEN).backgroundColor('#EAF4ED')
          .onClick(() => { this.editingWeather = false })
        Button('保存天气').backgroundColor(GREEN).enabled(this.choice.length > 0)
          .onClick(() => { this.saveWeather() })
      }
    }.padding(14).borderRadius(18).backgroundColor(Color.White).width('100%')
  }

  @Builder
  attachments(index: number) {
    Flex({ wrap: FlexWrap.Wrap }) {
      ForEach(this.entry.photos.filter((name: string) => name.startsWith(index + '_')), (name: string) => {
        Column({ space: 4 }) {
          DiaryImage({ name: name, expanded: this.expanded === name })
            .onClick(() => { this.expanded = this.expanded === name ? '' : name })
          if (this.expanded === name) {
            Button('移除图片').fontSize(14).fontColor('#913834').backgroundColor('#FFF0EE')
              .enabled(this.listening < 0).onClick(() => { this.removePhoto(name) })
          }
        }.width(this.expanded === name ? '100%' : '33%').padding(3)
      }, (name: string) => name)
    }.width('100%')
  }

  @Builder
  section(index: number) {
    Column({ space: 6 }) {
      Row({ space: 6 }) {
        Text(DIARY_SECTIONS[index]).fontSize(17).fontWeight(FontWeight.Bold).fontColor(GREEN).layoutWeight(1)
        Button('＋ 图片').fontSize(14).height(34).fontColor(GREEN).backgroundColor('#EAF4ED')
          .enabled(this.listening < 0).onClick(() => { this.addPhotos(index) })
        Button(this.listening === index ? (this.finishing ? '转写中' : '结束') : '语音输入')
          .fontSize(14).height(34).fontColor(this.listening === index ? Color.White : GREEN)
          .backgroundColor(this.listening === index ? GREEN : '#EAF4ED')
          .enabled(!this.finishing && (this.listening < 0 || this.listening === index))
          .onClick(() => { this.dictate(index) })
      }.width('100%')
      if (this.listening === index) {
        Row({ space: 8 }) {
          Text(this.preview).fontColor(GREEN).fontSize(14).maxLines(3).layoutWeight(1)
          Button('取消').fontSize(14).backgroundColor('#EAF4ED').fontColor(GREEN)
            .onClick(() => { this.cancelSpeech() })
        }.width('100%')
      }
      if (index === 0 && !this.entry.manualPlan && this.entry.fields[0].length > 0) {
        Text('来自前一天的改进，编辑后独立保存').fontSize(13).fontColor('#586D63')
      }
      TextArea({ text: this.entry.fields[index], placeholder: HINTS[index] })
        .width('100%').height(Math.max(90, Math.round(this.format.size * this.format.spacing) * 4) + 'fp')
        .padding(0).backgroundColor(Color.Transparent)
        .fontSize(this.format.size).fontColor(INK).placeholderColor('#64796F')
        .lineHeight(Math.round(this.format.size * this.format.spacing) + 'fp')
        .fontWeight(this.format.bold ? FontWeight.Bold : FontWeight.Normal)
        .onChange((value: string) => { this.change(index, value) })
      if (this.entry.photos.length > 0) {
        this.attachments(index)
      }
    }
    .width('100%').alignItems(HorizontalAlign.Start).padding(16)
    .backgroundColor(this.format.paper).borderRadius(18)
  }

  @Builder
  privatePanel() {
    Column({ space: 16 }) {
      Row() {
        Text(this.privateDay).fontSize(19).fontColor(INK).layoutWeight(1)
        Button('退出').backgroundColor('#DCECE3').fontColor(GREEN).onClick(() => { this.lockPrivate() })
      }.width('100%')
      if (this.privateStage === 'editor') {
        Row() {
          Text('隐私日记').fontColor(INK).fontSize(22).fontWeight(FontWeight.Bold).layoutWeight(1)
          Text(this.privateMessage).fontColor(GREEN).fontSize(13)
          Button('保存').margin({ left: 8 }).backgroundColor(GREEN).onClick(() => { this.savePrivate() })
        }.width('100%')
        TextArea({ text: this.privateText, placeholder: '写下只想留给自己的话…' })
          .backgroundColor(this.format.paper).fontColor(INK).fontSize(this.format.size)
          .fontWeight(this.format.bold ? FontWeight.Bold : FontWeight.Normal)
          .lineHeight(Math.round(this.format.size * this.format.spacing) + 'fp')
          .width('100%').layoutWeight(1).padding(16).copyOption(CopyOptions.None)
          .onChange((value: string) => {
            if (this.privateStage !== 'editor' || value === this.privateText) return
            this.privateText = value
            this.privateRevision++
            this.privateMessage = '待保存'
            clearTimeout(this.privateTimer)
            this.privateTimer = setTimeout(() => { this.savePrivate() }, 400)
          })
      } else if (this.privateStage !== 'opening') {
        Scroll() {
          Column({ space: 14 }) {
            Text(this.privateStage === 'setup' ? '设置隐私日记密码' : '输入密码')
              .fontColor(INK).fontSize(20).fontWeight(FontWeight.Bold)
            if (this.privateStage === 'setup') {
              Text('所有日期共用此密码。密码至少 8 位，遗失后无法找回。')
                .fontColor('#586D63').fontSize(14)
            }
            TextInput({ text: this.privatePassword, placeholder: '密码' }).type(InputType.Password)
              .enableAutoFill(false).onChange((value: string) => { this.privatePassword = value })
            if (this.privateStage === 'setup') {
              TextInput({ text: this.privateRepeat, placeholder: '再次输入密码' }).type(InputType.Password)
                .enableAutoFill(false).onChange((value: string) => { this.privateRepeat = value })
            }
            if (this.privateMessage) {
              Text(this.privateMessage).fontColor('#913834').fontSize(14)
            }
            Button(this.checking ? '验证中…' : (this.privateStage === 'setup' ? '设置并进入' : '解锁'))
              .backgroundColor(GREEN).width('100%').enabled(!this.checking && this.privatePassword.length > 0)
              .onClick(() => { this.unlockPrivate() })
          }.padding(20).width('100%').borderRadius(20).backgroundColor(Color.White)
        }.layoutWeight(1)
      }
    }.padding(16).width('100%').height('100%').backgroundColor('#F3F6F0')
  }

  build() {
    if (this.privateStage) {
      this.privatePanel()
    } else {
      this.diaryPanel()
    }
  }

  @Builder
  diaryPanel() {
    Column({ space: 12 }) {
      Row() {
        Column({ space: 2 }) {
          Text('PDCA 日记').fontSize(21).fontWeight(FontWeight.Bold).fontColor(INK)
          Text(this.status).fontSize(12).fontColor('#586D63').maxLines(2)
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        if (this.ready && !this.choosingExport && !this.editingWeather && !this.formatting) {
          Button('字号').fontSize(14).padding({ left: 12, right: 12 })
            .backgroundColor('#DCECE3').fontColor(GREEN).enabled(!this.busy && this.listening < 0)
            .onClick(() => { this.formatting = true })
          Button('数据').fontSize(14).padding({ left: 12, right: 12 }).margin({ left: 8 })
            .backgroundColor('#DCECE3').fontColor(GREEN).enabled(!this.busy && this.listening < 0)
            .onClick(() => { this.choosingExport = true })
        }
        Button(this.ready ? '保存' : '重试').fontSize(14).padding({ left: 12, right: 12 })
          .backgroundColor(GREEN).margin({ left: 8 })
          .enabled(!this.busy && !this.editingWeather && !this.choosingExport && !this.formatting)
          .onClick(() => {
            if (this.ready) this.flush()
            else this.start()
          })
      }.width('100%')
      if (this.formatting) {
        Scroll() {
          DiaryFormatPanel({
            draft: this.format.copy(),
            onApply: (value: DiaryFormat) => { this.applyFormat(value) },
            onCancel: () => { this.formatting = false }
          })
        }.layoutWeight(1).enabled(!this.busy)
      } else if (this.choosingExport) {
        Scroll() {
          this.exportPanel()
        }.layoutWeight(1)
      } else if (this.ready) {
        Row({ space: 10 }) {
          Text(this.entry.day + '  ▾').fontSize(20).fontWeight(FontWeight.Medium).fontColor(INK)
            .layoutWeight(1).onClick(() => { this.pickDay() })
          Button('补写').backgroundColor('#DCECE3').fontColor(INK).onClick(() => { this.pickDay() })
          Button('今天').backgroundColor('#DCECE3').fontColor(INK)
            .onClick(() => { this.selectDay(dayKey(new Date())) })
        }.width('100%').enabled(!this.busy && this.listening < 0 && !this.editingWeather)
        Column({ space: 4 }) {
          if (this.placeHint) {
            Text(this.placeHint).fontSize(14).fontColor(INK)
          }
          Row({ space: 6 }) {
            Text(this.weatherHint).fontSize(14).fontColor(GREEN).layoutWeight(1)
              .onClick(() => {
                if (!this.busy && this.entry.day === dayKey(new Date())) this.fetchWeather()
              })
            Button('手动补录').fontSize(13).height(32).fontColor(GREEN).backgroundColor('#DCECE3')
              .enabled(!this.busy && this.listening < 0 && !this.editingWeather)
              .onClick(() => { this.editWeather() })
          }.width('100%')
          if (this.entry.day === this.today) {
            Text(this.scheduleHint).fontSize(12).fontColor('#586D63')
          }
        }.width('100%').alignItems(HorizontalAlign.Start)
        Scroll(this.scroller) {
          Column({ space: 12 }) {
            if (this.editingWeather) {
              this.weatherEditor()
            } else {
              Row({ space: 6 }) {
                Text('每日分数').fontWeight(FontWeight.Medium).fontColor(INK).fontSize(15).height(40)
                  .gesture(TapGesture({ count: 3 }).onAction(() => { this.openPrivate() }))
                Button('−').width(34).height(34).padding(0).fontSize(20).backgroundColor('#DCECE3').fontColor(GREEN)
                  .accessibilityText('减一分').enabled(this.entry.score > 0)
                  .onClick(() => { this.changeScore(this.entry.score - 1) })
                Slider({ value: this.entry.score, min: 0, max: MAX_SCORE, step: 1 })
                  .layoutWeight(1).selectedColor(GREEN).trackColor('#DCECE3')
                  .accessibilityText('每日分数').onChange((value: number) => { this.changeScore(value) })
                Button('＋').width(34).height(34).padding(0).fontSize(18).backgroundColor('#DCECE3').fontColor(GREEN)
                  .accessibilityText('加一分').enabled(this.entry.score < MAX_SCORE)
                  .onClick(() => { this.changeScore(this.entry.score + 1) })
                Text(this.entry.score + ' 分').width(49).textAlign(TextAlign.End)
                  .fontSize(16).fontWeight(FontWeight.Bold).fontColor(GREEN).height(40)
                  .gesture(TapGesture({ count: 3 }).onAction(() => { this.openPrivate() }))
              }.width('100%').padding(12).backgroundColor(this.format.paper).borderRadius(18)
              this.section(JOURNAL_INDEX)
              this.section(0)
              this.section(1)
              this.section(2)
              this.section(3)
              if (this.recent.length > 0) {
                Text('最近日记').fontColor(INK).fontWeight(FontWeight.Bold).margin({ top: 10 })
                Flex({ wrap: FlexWrap.Wrap }) {
                  ForEach(this.recent, (day: string) => {
                    Button(day).fontSize(14).fontColor(INK).backgroundColor('#DCECE3')
                      .enabled(this.listening < 0).margin({ right: 8, bottom: 8 }).onClick(() => { this.selectDay(day) })
                  }, (day: string) => day)
                }
              }
            }
          }.width('100%').alignItems(HorizontalAlign.Start)
        }.layoutWeight(1).enabled(!this.busy)
        if (!this.editingWeather) {
          Row({ space: 8 }) {
            Text('日记').textAlign(TextAlign.Center).layoutWeight(1).fontWeight(FontWeight.Bold).fontColor(GREEN)
            Button('笔记本').layoutWeight(1).backgroundColor('#DCECE3').fontColor(INK)
              .enabled(!this.busy && this.listening < 0)
              .onClick(async () => {
                if (await this.flush()) await router.pushUrl({ url: 'pages/NotebookPage' })
              })
          }.width('100%')
        }
      }
    }.width('100%').height('100%').padding(16).backgroundColor('#F3F6F0')
  }
}
