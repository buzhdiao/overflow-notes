import { DiaryHome } from '../components/DiaryHome'
import { DiaryHeader } from '../components/DiaryHeader'
import { DiaryNavigation } from '../components/DiaryNavigation'
import { DiaryPalette } from '../model/DiaryPalette'
import { HistoryPanel } from '../components/HistoryPanel'
import { PhotoViewer } from '../components/PhotoViewer'
import { DiarySaveService } from '../services/DiarySaveService'
import { PrivateDiaryPanel } from '../components/PrivateDiaryPanel'
import { InsightsPanel, InsightsController } from '../components/InsightsPanel'
import { BackupPanel } from '../components/BackupPanel'
import { runAutoBackup } from '../utils/AutoBackup'
import { TaskProgress } from '../components/Checklist'
import { WeatherEditor } from '../components/WeatherEditor'
import { openDiary } from '../common/OpenDiary'
import { router } from '@kit.ArkUI'
import { DiarySection } from '../components/DiarySection'
import { DiaryMeta } from '../components/DiaryMeta'
import { DailyScore } from '../components/DailyScore'
import { DiaryPreferences } from '../components/DiaryPreferences'
import { AlbumPanel } from '../components/AlbumPanel'
import { AppLockPanel } from '../components/AppLockPanel'
import { AppLock } from '../database/AppLock'
import { queueBackup, prepareBackup } from '../common/BackupQueue'
import { DEFAULT_HINTS, loadPrompts } from '../model/DiaryPrompts'
import { diaryWords } from '../model/Tasks'
import { DiaryFormat } from '../model/DiaryFormat'
import { DiaryFormatPanel } from '../components/DiaryFormatPanel'
import { DiarySpeech } from '../common/DiarySpeech'
import { pickPhotos } from '../common/DiaryPhotos'
import { common } from '@kit.AbilityKit'
import { DiaryStore } from '../database/DiaryStore'
import { validScore, Diary, DailyWeather, dayKey, localDay, nextOne, DIARY_ORDER } from '../model/Diary'
import { backgroundAllowed, collectToday } from '../common/DiaryWeather'
import { scheduleDaily } from '../common/DailySchedule'

@Entry
@Component
struct DiaryPage {
  @StorageProp('appUnlocked') @Watch('gateChanged') appUnlocked: boolean = false
  @StorageProp('appLockEpoch') @Watch('resetDestination') lockEpoch: number = 0
  @State destination: string = ''
  @State openingBooks: boolean = false
  @State hints: string[] = DEFAULT_HINTS.slice()
  @State entry: Diary = new Diary(dayKey(new Date()))

  @State @Watch('resumeDaily') busy: boolean = false
  @State ready: boolean = false
  @State status: string = ''
  @State weatherHint: string = ''
  @State listening: number = -1
  @State preview: string = ''
  @State expanded: string = ''
  @State finishing: boolean = false
  private speech?: DiarySpeech
  private store: DiaryStore = new DiaryStore()
  private saves: DiarySaveService = new DiarySaveService(this.store)
  @State placeHint: string = ''
  @State scheduleHint: string = ''
  @State format: DiaryFormat = new DiaryFormat()
  @StorageProp('diaryPalette') colors: DiaryPalette = new DiaryPalette()
  @State @Watch('resumeDaily') panel: string = ''
  @State @Watch('resumeDaily') tab: string = ''
  @State @Watch('resumeDaily') privateOpen: boolean = false
  @State collapsed: number[] = []
  @State pending: boolean = false
  private insightsController: InsightsController = new InsightsController()
  private following: boolean = true
  private focused: boolean = false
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

  resetDestination(): void {
    this.destination = ''
  }

  async enterBooks(): Promise<void> {
    this.openingBooks = true
    try {
      await router.pushUrl({ url: 'pages/NotebookPage' })
    } catch (_) {
      AppLock.lock()
      this.notify('打开笔记本失败，请重试')
    } finally {
      this.openingBooks = false
    }
  }

  gateChanged(): void {
    if (!this.ready) return
    if (this.appUnlocked) {
      const target = this.destination
      this.destination = ''
      if (target === 'calendar' || target === 'stats') this.tab = target
      if (target === 'books') this.enterBooks()
      else if (this.visible) this.refreshDay()
    } else {
      this.privateOpen = false
      this.expanded = ''
      this.cancelSpeech()
      this.flush()
      if (this.tab) this.insightsController.flush()
      this.tab = ''
      this.panel = ''
      this.editingWeather = false
    }
  }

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
    if (this.ready && this.appUnlocked) this.refreshDay()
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
    if (!this.appUnlocked) {
      if (!this.destination) return false
      AppLock.lock()
      return true
    }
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
    AppLock.lock()
    return true
  }

  async start(): Promise<void> {
    this.busy = true
    try {
      this.status = '正在打开加密日记…'
      await openDiary(getContext(this), this.store)
      await AppLock.initialize(getContext(this) as common.UIAbilityContext)
      prepareBackup(getContext(this))
      this.hints = await loadPrompts()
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
      this.saves.checkpoint()
      this.focused = false
      this.following = day === dayKey(new Date())
      this.pending = false
      if (this.ready && this.appUnlocked) this.scroller.scrollTo({ xOffset: 0, yOffset: 0 })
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
    if (!this.appUnlocked || !this.visible || !this.following || this.entry.day === day || day !== dayKey(new Date())) return
    this.pending = true
    if (this.busy || this.picker || this.panel || this.tab || this.expanded ||
      this.editingWeather || this.privateOpen || this.listening >= 0 || this.saves.saving()) {
      this.deferred = setTimeout(() => { this.followDate(day) }, 1500)
      return
    }
    // 正在输入或仍有未保存修改时由用户选择，避免下一次按键落在错误日期。
    if (!this.focused && this.saves.clean()) await this.selectDay(day)
  }

  private dailyPending: boolean = false

  resumeDaily(): void {
    if (!this.dailyPending || !this.visible || !this.appUnlocked || this.busy ||
      this.panel || this.tab || this.privateOpen) return
    this.dailyPending = false
    this.refreshDay()
  }

  async refreshDay(): Promise<void> {
    if (!this.visible || !this.appUnlocked) return
    this.armClock()
    this.configureSchedule()
    const day = dayKey(new Date())
    try {
      await this.store.ensureThrough(day)
      this.today = day
      await this.followDate(day)
      if (!this.visible || !this.appUnlocked) return
      this.dailyPending = this.busy || this.privateOpen || !!this.panel || !!this.tab
      if (this.dailyPending) return
      if (this.entry.day !== day || !this.entry.weather) await this.fetchWeather()
      if (!this.busy) this.autoBackup()
    } catch (_) {
      this.notify('每日记录更新失败，请稍后重试')
    }
  }

  async navigate(target: string): Promise<void> {
    if (target === 'home') {
      AppLock.lock()
      return
    }
    if (this.busy || this.listening >= 0) return
    this.busy = true
    try {
      if (!await this.flush() || !this.visible || !this.appUnlocked) return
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
        item.localClock() + ' ' + item.zone() + (item.status === 'legacy' ? '（时区估算）' : '')
    }
    if (item?.summary) {
      this.weatherHint = item.description() + ' · ' + item.source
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
    if (!this.appUnlocked || this.collecting || !this.visible || new Date().getHours() < 1) return
    if (day === this.entry.day && this.observation?.summary) return
    const version = this.weatherVersion
    this.collecting = true
    if (this.entry.day === day) this.weatherHint = '正在获取天气…'
    try {
      const item = await collectToday(this.store, day, getContext(this) as common.UIAbilityContext)
      if (this.entry.day !== day || version !== this.weatherVersion) return
      this.showObservation(item)
      if (item) queueBackup()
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
      queueBackup()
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
    this.status = '待保存'
    this.saves.schedule(() => { this.flush() })
  }

  flush(): Promise<boolean> {
    return this.saves.flush(this.entry, (value: string) => { this.status = value })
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
      this.saves.changed()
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
    this.saves.checkpoint()
    const previous = this.entry.photos
    this.entry.photos = previous.filter((item: string) => item !== name)
    this.expanded = ''
    this.saves.changed()
    if (!await this.flush()) {
      this.entry.photos = previous
      this.saves.changed()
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
  sections() {
    ForEach(DIARY_ORDER, (index: number) => {
      DiarySection({
        day: this.entry.day, index: index, text: this.entry.fields[index], hint: this.hints[index],
        plan: this.entry.fields[0], improve: this.entry.fields[3], photos: this.entry.photos,
        manualPlan: this.entry.manualPlan, format: this.format, collapsed: this.collapsed.includes(index),
        listening: this.listening, finishing: this.finishing, preview: this.preview,
        change: (i: number, text: string) => { this.change(i, text) },
        toggle: () => {
          this.collapsed = this.collapsed.includes(index) ?
            this.collapsed.filter((i: number) => i !== index) : this.collapsed.concat(index)
        },
        onEditorFocus: (focused: boolean) => { this.focused = focused },
        addPhotos: (i: number) => { this.addPhotos(i) },
        onPhoto: (name: string) => { this.expanded = name },
        dictate: (i: number) => { this.dictate(i) },
        cancelSpeech: () => { this.cancelSpeech() }
      })
    }, (index: number) => this.entry.day + '-' + index)
  }

  @Builder
  settings() {
    Column({ space: 14 }) {
      Text('设置与数据').fontColor(this.colors.ink).fontSize(22)
      Button('日记模板与每日提醒').onClick(() => { this.panel = 'prompts' })
      Button('相册与存储').onClick(() => { this.panel = 'album' })
      Button('应用锁').onClick(() => { this.panel = 'lock' })
      Button('字号、排版与主题').onClick(() => { this.panel = 'format' })
      Button('导出 ZIP、备份与导入').onClick(() => { this.panel = 'backup' })
      Button('历史版本与回收站').onClick(() => { this.panel = 'history' })
      Text(this.scheduleHint).fontSize(14).fontColor(this.colors.muted)
      Button('返回日记').backgroundColor(this.colors.soft).fontColor(this.colors.ink).onClick(() => { this.panel = '' })
    }.width('100%')
  }

  build() {
    Column() {
      if (!this.ready) {
        Text(this.status).fontColor(this.colors.ink)
        if (!this.busy) {
          Button('重试').onClick(() => { this.start() })
        }
      } else if (!this.appUnlocked) {
        if (this.destination) {
          AppLockPanel({ onCancel: () => { AppLock.lock() } })
        } else {
          DiaryHome({ choose: (target: string) => { this.destination = target } })
        }
      } else if (this.openingBooks) {
        LoadingProgress()
      } else if (this.privateOpen) {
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
      } else if (this.panel === 'lock') {
        Scroll() {
          Column({ space: 12 }) {
            Button('返回设置').onClick(() => { this.panel = 'settings' })
            AppLockPanel({ settings: true })
          }.width('100%')
        }
      } else if (this.panel === 'prompts') {
        DiaryPreferences({ hints: this.hints.slice(), onBack: () => { this.panel = 'settings' },
          onUpdate: (hints: string[]) => { this.hints = hints } })
      } else if (this.panel === 'album') {
        AlbumPanel({ onBack: () => { this.panel = 'settings' }, onBusy: (busy: boolean) => { this.busy = busy },
          onDay: (day: string) => { this.panel = ''; this.selectDay(day) } })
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
          onChange: (day: string) => { this.panel = ''; queueBackup(); this.selectDay(day) }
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
      DiaryHeader({ day: this.entry.day, today: this.today, status: this.status,
        pending: this.pending, busy: this.busy, editingWeather: this.editingWeather, listening: this.listening,
        weatherHint: this.weatherHint, placeHint: this.placeHint, scheduleHint: this.scheduleHint,
        navigate: (target: string) => { this.navigate(target) }, flush: () => { this.flush() },
        editWeather: () => { this.editingWeather = true; this.scroller.scrollTo({ xOffset: 0, yOffset: 0 }) },
        fetchWeather: () => { this.fetchWeather() }, stay: () => { this.following = false; this.pending = false },
        selectDay: (day: string) => { this.selectDay(day) }, pickDay: () => { this.pickDay() }
      })
      Scroll(this.scroller) {
        Column({ space: 12 }) {
          if (this.editingWeather) {
            WeatherEditor({ day: this.entry.day, observation: this.observation,
              onSave: (item: DailyWeather) => { this.saveWeather(item) },
              onCancel: () => { this.editingWeather = false } })
          } else {
            DailyScore({ score: this.entry.score, scored: this.entry.scored, paper: this.format.paper,
              onPrivate: () => { this.navigate('private') },
              changeScore: (value: number) => { this.changeScore(value) },
              clearScore: () => {
                this.entry.scored = false
                this.entry.score = 0
                this.scheduleSave()
              } })
            TaskProgress({ plan: this.entry.fields[0] })
            ForEach([this.entry.day], (day: string) => {
              DiaryMeta({ onEditorFocus: (value: boolean) => { this.focused = value }, mood: this.entry.mood, tags: this.entry.tags, favorite: this.entry.favorite,
                words: diaryWords(this.entry.fields),
                onMood: (mood: string) => { this.entry.mood = mood; this.scheduleSave() },
                onTags: (tags: string[]) => { this.entry.tags = tags; this.scheduleSave() },
                onFavorite: () => { this.entry.favorite = !this.entry.favorite; this.scheduleSave() } })
            }, (day: string) => day)
            this.sections()
          }
        }.width('100%').alignItems(HorizontalAlign.Start)
      }.layoutWeight(1).enabled(!this.busy)
      if (!this.editingWeather) {
        DiaryNavigation({ navigate: (target: string) => { this.navigate(target) } })
          .enabled(!this.busy && this.listening < 0)
      }
    }.width('100%').height('100%')
  }
}
