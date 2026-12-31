import { DiaryPalette } from '../model/DiaryPalette'
import { HistoryPanel } from '../components/HistoryPanel'
import { PhotoViewer } from '../components/PhotoViewer'
import { DiaryHistory } from '../database/DiaryHistory'
import { PrivateDiaryPanel } from '../components/PrivateDiaryPanel'
import { InsightsPanel, InsightsController } from '../components/InsightsPanel'
import { BackupPanel } from '../components/BackupPanel'
import { runAutoBackup } from '../utils/AutoBackup'
import { Checklist } from '../components/Checklist'
import { WeatherEditor } from '../components/WeatherEditor'
import { openDiary } from '../common/OpenDiary'
import { router } from '@kit.ArkUI'
import { DiaryImage } from '../components/DiaryImage'
import { DiaryFormat } from '../model/DiaryFormat'
import { DiaryFormatPanel } from '../components/DiaryFormatPanel'
import { DiarySpeech } from '../common/DiarySpeech'
import { pickPhotos } from '../common/DiaryPhotos'
import { common } from '@kit.AbilityKit'
import { DiaryStore } from '../database/DiaryStore'
import { MAX_SCORE, validScore, DIARY_SECTIONS, JOURNAL_INDEX, Diary, DailyWeather, dayKey, localDay, nextOne } from '../model/Diary'
import { backgroundAllowed, clockText, collectToday } from '../common/DiaryWeather'
import { scheduleDaily } from '../common/DailySchedule'

const HINTS: string[] = ['想完成什么？怎样算完成？', '实际做了什么？', '结果与预期有哪些差异？为什么？', '下一次要做出什么具体调整？',
  '今天心情怎么样？记下生活里的小事，或是突然冒出的想法。']

@Entry
@Component
struct DiaryPage {
  @State entry: Diary = new Diary(dayKey(new Date()))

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
  @StorageProp('diaryPalette') colors: DiaryPalette = new DiaryPalette()
  @State panel: string = ''
  @State tab: string = ''
  @State privateOpen: boolean = false
  @State collapsed: number[] = []
  @State pending: boolean = false
  private insightsController: InsightsController = new InsightsController()
  private following: boolean = true
  private focused: boolean = false
  private lastSnapshot: number = 0
  private picker: boolean = false
  @State editingWeather: boolean = false
  private observation: DailyWeather | null = null
  private weatherVersion: number = 0
  private scroller: Scroller = new Scroller()
  private deferred: number = -1
  private dailyTimer: number = -1
  @State today: string = dayKey(new Date())
  private collecting: boolean = false
  private visible: boolean = true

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
    this.privateOpen = false
    if (this.tab) this.insightsController.flush()
    clearTimeout(this.dailyTimer)
    clearTimeout(this.deferred)
    this.cancelSpeech()
    this.flush()
  }

  aboutToDisappear(): void {
    this.onPageHide()
  }

  onBackPress(): boolean {
    if (this.privateOpen) {
      this.privateOpen = false
      return true
    }
    if (this.busy) return true
    if (this.expanded) {
      this.expanded = ''
      return true
    }
    if (this.tab) {
      this.insightsController.back()
      return true
    }
    if (this.panel) {
      this.panel = this.panel === 'settings' ? '' : 'settings'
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
    if (this.revision === this.saved) return false
    this.flush()
    return true
  }

  async start(): Promise<void> {
    this.busy = true
    try {
      this.status = '正在打开加密日记…'
      await openDiary(getContext(this), this.store)
      this.today = dayKey(new Date())
      await this.store.ensureThrough(this.today)
      this.busy = false
      await this.selectDay(this.today)
      this.armClock()
      this.configureSchedule()
      this.autoBackup()
    } catch (_) {
      this.status = '加密库或图片迁移失败，请检查空间并重试'
      this.busy = false
    }
  }

  async selectDay(day: string): Promise<void> {
    if (this.privateOpen || this.busy || this.panel || this.editingWeather || this.listening >= 0 || day > dayKey(new Date())) return
    this.busy = true
    try {
      if (!await this.flush()) return
      await this.store.ensureDay(day)
      const observation = await this.store.observation(day)
      const next = await this.store.read(day)

      this.expanded = ''
      this.entry = next
      this.lastSnapshot = 0
      this.focused = false
      this.following = day === dayKey(new Date())
      this.pending = false
      if (this.ready) this.scroller.scrollTo({ xOffset: 0, yOffset: 0 })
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

  async autoBackup(): Promise<void> {
    try {
      await runAutoBackup(getContext(this), this.store)
    } catch (_) {
      if (this.visible) this.notify('自动备份失败，请在数据设置中检查')
    }
  }

  async followDate(day: string): Promise<void> {
    clearTimeout(this.deferred)
    if (!this.visible || !this.following || this.entry.day === day || day !== dayKey(new Date())) return
    this.pending = true
    if (this.busy || this.picker || this.panel || this.tab || this.expanded ||
      this.editingWeather || this.privateOpen || this.listening >= 0 || this.writing) {
      this.deferred = setTimeout(() => { this.followDate(day) }, 1500)
      return
    }
    // 正在输入或仍有未保存修改时由用户选择，避免下一次按键落在错误日期。
    if (!this.focused && this.revision === this.saved) await this.selectDay(day)
  }

  async refreshDay(): Promise<void> {
    if (!this.visible) return
    this.armClock()
    this.configureSchedule()
    const day = dayKey(new Date())
    try {
      await this.store.ensureThrough(day)
      this.today = day
      await this.followDate(day)
      if (!this.visible || this.privateOpen || this.panel || this.tab) return
      if (this.entry.day !== day || !this.entry.weather) await this.fetchWeather()
      if (!this.busy) this.autoBackup()
    } catch (_) {
      this.notify('每日记录更新失败，请稍后重试')
    }
  }

  async navigate(target: string): Promise<void> {
    if (this.busy || this.listening >= 0) return
    this.busy = true
    try {
      if (!await this.flush() || !this.visible) return
      if (target === 'settings' || target === 'private') {
        this.privateOpen = target === 'private'
        this.panel = this.privateOpen ? '' : 'settings'
      } else if (target === 'books') {
        await router.pushUrl({ url: 'pages/NotebookPage' })
      } else {
        this.tab = target
      }
    } catch (_) {
      this.notify('打开失败，请重试')
    } finally {
      this.busy = false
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

  async saveWeather(item: DailyWeather): Promise<void> {
    if (this.busy || item.day !== this.entry.day) return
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
    if (this.busy || !validScore(value) || (value === this.entry.score && this.entry.scored)) return
    this.entry.scored = true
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
        if (Date.now() - this.lastSnapshot >= 300000) {
          await new DiaryHistory().snapshot(this.entry.day)
          this.lastSnapshot = Date.now()
        }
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
    this.collapsed = this.collapsed.filter((i: number) => i !== index)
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
    this.lastSnapshot = 0
    const previous = this.entry.photos
    this.entry.photos = previous.filter((item: string) => item !== name)
    this.expanded = ''
    this.revision++
    if (!await this.flush()) {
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
    this.collapsed = this.collapsed.filter((i: number) => i !== index)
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

  async applyFormat(value: DiaryFormat, mode: number, theme: number): Promise<void> {
    if (this.busy) return
    this.busy = true
    try {
      await value.save(getContext(this))
      this.format = value
      await DiaryPalette.apply(getContext(this) as common.UIAbilityContext, mode, theme)
      this.panel = 'settings'
    } catch (_) {
      this.notify('排版设置保存失败，请重试')
    } finally {
      this.busy = false
    }
  }

  pickDay(): void {
    this.picker = true
    DatePickerDialog.show({
      onCancel: () => { this.picker = false },
      start: new Date(1900, 0, 1),
      end: new Date(),
      selected: localDay(this.entry.day),
      onDateAccept: (date: Date) => { this.picker = false; this.selectDay(dayKey(date)) }
    })
  }

  @Builder
  attachments(index: number) {
    Flex({ wrap: FlexWrap.Wrap }) {
      ForEach(this.entry.photos.filter((name: string) => name.startsWith(index + '_')), (name: string) => {
        DiaryImage({ name: name }).width('33%').padding(3).enabled(this.listening < 0)
          .onClick(() => { this.expanded = name })
      }, (name: string) => name)
    }.width('100%')
  }

  @Builder
  section(index: number) {
    Column({ space: 6 }) {
      Row({ space: 6 }) {
        Text((this.collapsed.includes(index) ? '▸ ' : '▾ ') + DIARY_SECTIONS[index])
          .fontSize(16).fontWeight(FontWeight.Bold).fontColor(this.colors.accent).layoutWeight(1)
          .onClick(() => {
            if (this.listening < 0) this.collapsed = this.collapsed.includes(index) ?
              this.collapsed.filter((i: number) => i !== index) : this.collapsed.concat(index)
          })
        Button('＋ 图片').fontSize(14).height(34).fontColor(this.colors.accent).backgroundColor(this.colors.soft)
          .enabled(this.listening < 0).onClick(() => { this.addPhotos(index) })
        Button(this.listening === index ? (this.finishing ? '转写中' : '结束') : '语音输入')
          .fontSize(14).height(34).fontColor(this.listening === index ? this.colors.onAccent : this.colors.accent)
          .backgroundColor(this.listening === index ? this.colors.accent : this.colors.soft)
          .enabled(!this.finishing && (this.listening < 0 || this.listening === index))
          .onClick(() => { this.dictate(index) })
      }.width('100%')
      if (!this.collapsed.includes(index)) {
        this.sectionBody(index)
      }
    }.width('100%').alignItems(HorizontalAlign.Start).padding(14)
      .backgroundColor(this.colors.dark ? this.colors.paper : this.format.paper).borderRadius(18)
  }

  @Builder
  sectionBody(index: number) {
    if (this.listening === index) {
      Row({ space: 8 }) {
        Text(this.preview).fontColor(this.colors.accent).fontSize(14).maxLines(3).layoutWeight(1)
        Button('取消').fontSize(14).backgroundColor(this.colors.soft).fontColor(this.colors.accent)
          .onClick(() => { this.cancelSpeech() })
      }.width('100%')
    }
    if (index === 0 && !this.entry.manualPlan && this.entry.fields[0].length > 0) {
      Text('来自前一天的改进，编辑后独立保存').fontSize(13).fontColor(this.colors.muted)
    }
    TextArea({ text: this.entry.fields[index], placeholder: HINTS[index] })
      .width('100%').constraintSize({ minHeight: '88vp', maxHeight: '440vp' })
      .onFocus(() => { this.focused = true }).onBlur(() => { this.focused = false })
      .padding(0).backgroundColor(Color.Transparent)
      .fontSize(this.format.size).fontColor(this.colors.ink).placeholderColor(this.colors.muted)
      .lineHeight(Math.round(this.format.size * this.format.spacing) + 'fp')
      .fontWeight(this.format.bold ? FontWeight.Bold : FontWeight.Normal)
      .onChange((value: string) => { this.change(index, value) })
    if (index < JOURNAL_INDEX) {
      ForEach([this.entry.day], (day: string) => {
        Checklist({ index: index, plan: this.entry.fields[0], improve: this.entry.fields[3],
          change: (field: number, text: string) => { this.change(field, text) } })
      }, (day: string) => day)
    }
    if (this.entry.photos.length > 0) {
      this.attachments(index)
    }
  }

  @Builder
  settings() {
    Column({ space: 14 }) {
      Text('设置与数据').fontColor(this.colors.ink).fontSize(22)
      Button('字号、排版与主题').onClick(() => { this.panel = 'format' })
      Button('导出 ZIP、备份与导入').onClick(() => { this.panel = 'backup' })
      Button('历史版本与回收站').onClick(() => { this.panel = 'history' })
      Text(this.scheduleHint).fontSize(14).fontColor(this.colors.muted)
      Button('返回日记').backgroundColor(this.colors.soft).fontColor(this.colors.ink).onClick(() => { this.panel = '' })
    }.width('100%')
  }

  build() {
    Column() {
      if (this.privateOpen) {
        PrivateDiaryPanel({ day: this.entry.day, onExit: (message: string) => {
          this.privateOpen = false
          if (message) this.notify(message)
        } })
      } else if (this.expanded) {
        PhotoViewer({ names: this.entry.photos, current: this.entry.photos.indexOf(this.expanded),
          onClose: () => { this.expanded = '' }, onRemove: (name: string) => { this.removePhoto(name) } })
      } else if (this.tab) {
        InsightsPanel({ controller: this.insightsController, initialTab: this.tab, day: this.entry.day,
          onSelect: (day: string) => { this.tab = ''; this.selectDay(day) },
          onBack: () => { this.tab = '' },
          onNote: (bookId: string, noteId: string) => {
            router.pushUrl({ url: 'pages/NotebookPage', params: { bookId: bookId, noteId: noteId } })
              .catch(() => { this.notify('无法打开笔记') })
          }
        }).layoutWeight(1)
      } else if (this.panel === 'backup') {
        BackupPanel({ day: this.entry.day, store: this.store, format: this.format, flush: () => this.flush(),
          onBusy: (busy: boolean) => { this.busy = busy },
          onClose: (refresh: boolean) => {
            this.busy = false
            this.panel = refresh ? '' : 'settings'
            if (refresh) this.selectDay(this.entry.day)
          }
        }).layoutWeight(1)
      } else if (this.panel === 'history') {
        HistoryPanel({ day: this.entry.day, onBack: () => { this.panel = 'settings' },
          onBusy: (busy: boolean) => { this.busy = busy },
          onChange: (day: string) => { this.panel = ''; this.selectDay(day) }
        }).layoutWeight(1)
      } else if (this.panel === 'format') {
        Scroll() {
          DiaryFormatPanel({ draft: this.format.copy(),
            onApply: (value: DiaryFormat, mode: number, theme: number) => { this.applyFormat(value, mode, theme) },
            onCancel: () => { this.panel = 'settings' }
          })
        }.layoutWeight(1).enabled(!this.busy)
      } else if (this.panel) {
        Scroll() { this.settings() }
      } else {
        this.diaryPanel()
      }
    }.width('100%').height('100%').padding(this.expanded || this.privateOpen ? 0 : 12).backgroundColor(this.colors.bg)
  }

  @Builder
  diaryPanel() {
    Column({ space: 12 }) {
      Row() {
        Column({ space: 2 }) {
          Text('PDCA 日记').fontSize(21).fontWeight(FontWeight.Bold).fontColor(this.colors.ink)
          Text(this.status).fontSize(12).fontColor(this.colors.muted).maxLines(2)
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        if (this.ready && !this.editingWeather) {
          Button('搜索').fontSize(14).padding({ left: 10, right: 10 })
            .backgroundColor(this.colors.soft).fontColor(this.colors.accent).enabled(!this.busy && this.listening < 0)
            .onClick(() => { this.navigate('search') })
          Button('设置').fontSize(14).padding({ left: 10, right: 10 }).margin({ left: 6 })
            .backgroundColor(this.colors.soft).fontColor(this.colors.accent).enabled(!this.busy && this.listening < 0)
            .onClick(() => { this.navigate('settings') })
        }
        Button(this.ready ? '保存' : '重试').fontSize(14).padding({ left: 12, right: 12 })
          .backgroundColor(this.colors.accent).fontColor(this.colors.onAccent).margin({ left: 8 })
          .enabled(!this.busy && !this.editingWeather)
          .onClick(() => {
            if (this.ready) this.flush()
            else this.start()
          })
      }.width('100%')
      if (this.ready) {
        if (this.pending) {
          Row({ space: 8 }) {
            Text('已跨日').fontColor(this.colors.ink)
            Button('继续补写').onClick(() => { this.following = false; this.pending = false })
            Button('切到今天').onClick(() => { this.selectDay(this.today) })
          }.enabled(!this.busy && this.listening < 0 && !this.editingWeather)
        }
        Row({ space: 10 }) {
          Text(this.entry.day + '  ▾').fontSize(18).fontWeight(FontWeight.Medium).fontColor(this.colors.ink)
            .layoutWeight(1).onClick(() => { this.pickDay() })
          Button('补写').backgroundColor(this.colors.soft).fontColor(this.colors.ink).onClick(() => { this.pickDay() })
          Button('今天').backgroundColor(this.colors.soft).fontColor(this.colors.ink)
            .onClick(() => { this.selectDay(dayKey(new Date())) })
        }.width('100%').enabled(!this.busy && this.listening < 0 && !this.editingWeather)
          .gesture(PanGesture({ direction: PanDirection.Horizontal, distance: 45 })
            .onActionEnd((event: GestureEvent) => {
              const date = localDay(this.entry.day)
              date.setDate(date.getDate() + (event.offsetX < 0 ? 1 : -1))
              if (date.getFullYear() >= 1900) this.selectDay(dayKey(date))
            }))
        Column({ space: 4 }) {
          if (this.placeHint) {
            Text(this.placeHint).fontSize(14).fontColor(this.colors.ink)
          }
          Row({ space: 6 }) {
            Text(this.weatherHint).fontSize(14).fontColor(this.colors.accent).layoutWeight(1)
              .onClick(() => {
                if (!this.busy && this.entry.day === dayKey(new Date())) this.fetchWeather()
              })
            Button('手动补录').fontSize(13).height(32).fontColor(this.colors.accent).backgroundColor(this.colors.soft)
              .enabled(!this.busy && this.listening < 0 && !this.editingWeather)
              .onClick(() => { this.editingWeather = true; this.scroller.scrollTo({ xOffset: 0, yOffset: 0 }) })
          }.width('100%')
          if (this.entry.day === this.today) {
            Text(this.scheduleHint).fontSize(12).fontColor(this.colors.muted)
          }
        }.width('100%').alignItems(HorizontalAlign.Start)
        Scroll(this.scroller) {
          Column({ space: 12 }) {
            if (this.editingWeather) {
              WeatherEditor({ day: this.entry.day, observation: this.observation,
                onSave: (item: DailyWeather) => { this.saveWeather(item) },
                onCancel: () => { this.editingWeather = false } })
            } else {
              Row({ space: 6 }) {
                Text('每日分数').fontWeight(FontWeight.Medium).fontColor(this.colors.ink).fontSize(15).height(40)
                  .gesture(TapGesture({ count: 3 }).onAction(() => { this.navigate('private') }))
                Button('−').width(34).height(34).padding(0).fontSize(20).backgroundColor(this.colors.soft).fontColor(this.colors.accent)
                  .accessibilityText('减一分').enabled(this.entry.score > 0)
                  .onClick(() => { this.changeScore(this.entry.score - 1) })
                Slider({ value: this.entry.score, min: 0, max: MAX_SCORE, step: 1 })
                  .layoutWeight(1).selectedColor(this.colors.accent).trackColor(this.colors.soft)
                  .accessibilityText('每日分数').onChange((value: number) => { this.changeScore(value) })
                Button('＋').width(34).height(34).padding(0).fontSize(18).backgroundColor(this.colors.soft).fontColor(this.colors.accent)
                  .accessibilityText('加一分').enabled(this.entry.score < MAX_SCORE)
                  .onClick(() => { this.changeScore(this.entry.score + 1) })
                Text(this.entry.score + ' 分').width(49).textAlign(TextAlign.End)
                  .fontSize(16).fontWeight(FontWeight.Bold).fontColor(this.colors.accent).height(40)
                  .gesture(TapGesture({ count: 3 }).onAction(() => { this.navigate('private') }))
              }.width('100%').padding(12).backgroundColor(this.colors.dark ? this.colors.paper : this.format.paper).borderRadius(18)
              Text(this.entry.scored ? '已评分 · 撤销评分' : '尚未评分 · 记 0 分').fontSize(13).fontColor(this.colors.accent)
                .onClick(() => {
                  if (this.entry.scored) {
                    this.entry.scored = false
                    this.entry.score = 0
                    this.scheduleSave()
                  } else this.changeScore(0)
                })
              this.section(JOURNAL_INDEX)
              this.section(0)
              this.section(1)
              this.section(2)
              this.section(3)
            }
          }.width('100%').alignItems(HorizontalAlign.Start)
        }.layoutWeight(1).enabled(!this.busy)
        if (!this.editingWeather) {
          Row({ space: 6 }) {
            Text('日记').textAlign(TextAlign.Center).layoutWeight(1).fontWeight(FontWeight.Bold).fontColor(this.colors.accent)
            this.destination('日历', 'calendar')
            this.destination('统计', 'stats')
            this.destination('笔记本', 'books')
          }.width('100%').enabled(!this.busy && this.listening < 0)
        }
      }
    }.width('100%').height('100%')
  }

  @Builder
  destination(label: string, target: string) {
    Button(label).layoutWeight(1).padding(0).fontSize(15).backgroundColor(this.colors.soft).fontColor(this.colors.ink)
      .onClick(() => { this.navigate(target) })
  }
}
