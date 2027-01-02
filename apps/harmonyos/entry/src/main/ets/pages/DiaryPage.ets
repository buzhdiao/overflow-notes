import { CardManager } from '../components/CardManager'
import { CardEditor } from '../components/CardEditor'
import { CardEdit, CardUndo, emptyCardIds, builtInCards, attachPhotos, cardPhotos, CardBack, CardValue, CardItem, CardTemplate, CardSnapshot, CardLibrary, applyTemplate, cardData, cardText, cardTint, copyTemplate, defaultCards, encodeCards, openCards, readLibrary, setCardText, standardCards } from '../model/Cards'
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
import { discardPhoto, pickPhotos } from '../common/DiaryPhotos'
import { common } from '@kit.AbilityKit'
import { DiaryStore } from '../database/DiaryStore'
import { remapCardPhotos, validScore, Diary, DailyWeather, dayKey, localDay, nextOne, previousDay } from '../model/Diary'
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
  @State collapsed: string[] = []
  @State cards: CardSnapshot = new CardSnapshot(standardCards())
  @State library: CardLibrary = defaultCards()
  @State cardVersion: number = 0
  @State hiddenList: boolean = false
  @State undoTemplate: CardTemplate | null = null
  @State focusCard: string = ''
  @State customSpeech: string = ''
  private edits: CardUndo = new CardUndo()
  @State canUndo: boolean = false
  @State canRedo: boolean = false
  private cardBack: CardBack = new CardBack()
  private yesterday: CardSnapshot | null = null
  private positions: Map<string, number> = new Map<string, number>()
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
      if (target === 'calendar' || target === 'review' || target === 'stats') this.tab = target
      if (target === 'books') this.enterBooks()
      else if (this.visible) this.refreshDay()
    } else {
      this.clearEdits()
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
    if (this.panel === 'cards') {
      this.cardBack.close()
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
    if (this.focusCard) {
      this.focusCard = ''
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
      const library = readLibrary(await this.store.loadCardLibrary())
      const prior = await this.store.read(previousDay(day))
      const yesterday = prior.removed ? null : cardData(prior.cards)
      const snapshot = openCards(next, library, yesterday)
      this.library = library
      this.yesterday = yesterday
      this.undoTemplate = null
      this.resetCards(snapshot)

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
      } else if (target === 'cards') {
        this.panel = 'cards'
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

  clearEdits(): void {
    this.edits = new CardUndo()
    this.updateEdits()
  }

  updateEdits(): void {
    this.canUndo = this.edits.past.length > 0
    this.canRedo = this.edits.future.length > 0
  }

  editStep(redo: boolean): void {
    if (this.busy || this.listening >= 0 || !this.appUnlocked) return
    this.edits.step(redo, (edit: CardEdit, value: string) => {
      if (edit.id.startsWith('c-')) {
        if (!this.changeCard(edit.id, value, false)) return false
      } else {
        this.change(Number(edit.id), value, false)
        if (edit.id === '0') this.entry.manualPlan = redo || edit.manual
      }
      this.jumpCard(edit.id)
      return true
    })
    this.updateEdits()
  }

  async quickJournal(): Promise<void> {
    if (this.listening >= 0 || this.busy || !this.appUnlocked) return
    if (!this.visibleCards(false).some((item: CardItem) => item.id === '4')) {
      const template = copyTemplate(this.cards.template)
      const journal = template.items.find((item: CardItem) => item.id === '4')
      if (journal) journal.hidden = false
      else template.items.unshift(builtInCards([4])[0])
      if (!await this.applyCards(template) || !this.appUnlocked) return
    }
    this.focusOn('4')
  }

  emptyLabel(): string {
    const ids = emptyCardIds(this.cards, this.entry)
    return ids.length && ids.every((id: string) => this.collapsed.includes(id)) ? '展开空卡' : '折叠空卡'
  }

  foldEmpty(): void {
    const ids = emptyCardIds(this.cards, this.entry)
    if (!ids.length) {
      this.notify('没有空白卡片')
      return
    }
    const rest = this.collapsed.filter((id: string) => !ids.includes(id))
    this.collapsed = ids.every((id: string) => this.collapsed.includes(id)) ? rest : rest.concat(ids)
  }

  change(index: number, text: string, remember: boolean = true): void {
    if (this.busy || text === this.entry.fields[index]) return
    if (remember) {
      this.edits.remember(String(index), this.entry.fields[index], text, this.entry.manualPlan)
      this.updateEdits()
    }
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

  resetCards(snapshot: CardSnapshot): void {
    this.clearEdits()
    this.cards = snapshot
    this.focusCard = ''
    this.cardVersion++
    this.hiddenList = false
    this.positions.clear()
    this.collapsed = snapshot.template.items.filter((item: CardItem) => !!item.collapsed)
      .map((item: CardItem) => item.id)
  }

  bindCards(): void {
    if (!this.entry.cards) this.entry.cards = encodeCards(this.cards)
  }

  changeCard(id: string, value: string, remember: boolean = true): boolean {
    if (this.busy || !this.appUnlocked) return false
    if (value === cardText(this.cards, id)) return true
    try {
      const updated = setCardText(this.cards, id, value)
      this.entry.cards = encodeCards(updated)
      if (remember) {
        this.edits.remember(id, cardText(this.cards, id), value, false)
        this.updateEdits()
      }
      this.cards = updated
      this.scheduleSave()
      return true
    } catch (_) {
      this.notify('卡片格式错误或超过 256 Ki 字符，未保存修改')
      return false
    }
  }

  async saveLibrary(value: CardLibrary): Promise<boolean> {
    if (this.busy || !this.appUnlocked) return false
    this.busy = true
    try {
      const preview = this.entry.cards ? null : openCards(this.entry, value, this.yesterday)
      await this.store.saveCardLibrary(JSON.stringify(value))
      this.library = value
      if (preview) this.resetCards(preview)
      return true
    } catch (_) {
      this.notify('模板库保存失败，请检查格式和存储空间')
      return false
    } finally {
      this.busy = false
    }
  }

  async applyCards(template: CardTemplate, undo: boolean = false): Promise<boolean> {
    if (this.busy || !this.appUnlocked || this.listening >= 0) return false
    this.busy = true
    try {
      if (!await this.flush() || !this.appUnlocked) return false
      const next = applyTemplate(this.entry, this.cards, template, this.yesterday)
      const previous = this.entry.cards
      this.saves.checkpoint()
      this.entry.cards = encodeCards(next)
      this.saves.changed()
      if (!await this.flush()) {
        this.entry.cards = previous
        this.saves.changed()
        this.notify('切换失败，已保留原布局')
        return false
      }
      this.undoTemplate = undo ? null : copyTemplate(this.cards.template)
      this.resetCards(next)
      this.panel = ''
      return true
    } catch (_) {
      this.notify('无法应用模板，请检查卡片格式及数量。已有内容不会被删除。')
      return false
    } finally {
      this.busy = false
    }
  }

  showCard(id: string, hidden: boolean): void {
    const template = copyTemplate(this.cards.template)
    const item = template.items.find((row: CardItem) => row.id === id)
    if (!item) return
    item.hidden = hidden
    this.applyCards(template)
  }

  undoLayout(): void {
    const template = this.undoTemplate
    if (template) this.applyCards(template, true)
  }

  toggleCard(id: string): void {
    if (this.listening >= 0) return
    this.collapsed = this.collapsed.includes(id) ?
      this.collapsed.filter((key: string) => key !== id) : this.collapsed.concat(id)
  }

  focusOn(id: string): void {
    if (this.listening >= 0 || this.busy) return
    this.focusCard = id
    this.collapsed = this.collapsed.filter((key: string) => key !== id)
    this.scroller.scrollTo({ xOffset: 0, yOffset: 0 })
  }

  shownCards(): CardItem[] {
    const visible = this.visibleCards(false)
    return this.focusCard ? visible.filter((item: CardItem) => item.id === this.focusCard) : visible
  }

  jumpCard(id: string): void {
    if (this.focusCard) {
      this.focusOn(id)
      return
    }
    this.collapsed = this.collapsed.filter((key: string) => key !== id)
    this.scroller.scrollTo({ xOffset: 0, yOffset: this.positions.get(id) ?? 0 })
  }

  visibleCards(hidden: boolean): CardItem[] {
    return this.cards.template.items.filter((item: CardItem) => !!item.hidden === hidden)
  }

  groupStart(index: number): boolean {
    const items = this.visibleCards(false)
    return !!items[index]?.group && (index === 0 || items[index].group !== items[index - 1].group)
  }

  toggleGroup(group: string): void {
    if (this.listening >= 0) return
    const ids = this.visibleCards(false).filter((item: CardItem) => item.group === group)
      .map((item: CardItem) => item.id)
    const open = ids.some((id: string) => !this.collapsed.includes(id))
    const other = this.collapsed.filter((id: string) => !ids.includes(id))
    this.collapsed = open ? other.concat(ids) : other
  }

  scheduleSave(): void {
    AppLock.touch()
    this.bindCards()
    this.status = '待保存'
    this.saves.schedule(() => { this.flush() })
  }

  flush(): Promise<boolean> {
    return this.saves.flush(this.entry, (value: string) => { this.status = value })
  }

  notify(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message })
  }

  async addPhotos(index: number, owner: string = ''): Promise<void> {
    if (this.busy || this.listening >= 0) return
    this.busy = true
    this.collapsed = this.collapsed.filter((i: string) => i !== (owner || String(index)))
    const day = this.entry.day
    let imported: string[] = []
    try {
      imported = await pickPhotos(owner ? 4 : index)
      if (imported.length === 0) return
      if (this.entry.day !== day) throw new Error('日期已切换')
      if (owner) {
        const next = attachPhotos(this.cards, owner, this.entry.photos.length, imported.length)
        this.entry.cards = encodeCards(next)
        this.cards = next
      } else this.bindCards()
      this.entry.photos = this.entry.photos.concat(imported)
      imported = []
      this.saves.changed()
      await this.flush()
    } catch (_) {
      for (const name of imported) {
        try { await discardPhoto(name) } catch (_) { /* 孤立图片可从存储管理清理 */ }
      }
      this.notify('图片导入失败，请检查卡片大小及存储空间')
    } finally {
      this.busy = false
    }
  }

  async removePhoto(name: string): Promise<void> {
    if (this.busy || !this.entry.photos.includes(name)) return
    this.busy = true
    const previous = this.entry.photos
    const snapshot = this.cards
    const saved = this.entry.cards
    try {
      if (!await this.flush()) return
      this.saves.checkpoint()
      const keep: number[] = []
      previous.forEach((item: string, index: number) => {
        if (item !== name) keep.push(index)
      })
      const updated = saved ? remapCardPhotos(saved, keep) : ''
      const next = cardData(updated)
      this.entry.photos = keep.map((index: number) => previous[index])
      this.entry.cards = updated
      if (next) this.cards = next
      this.expanded = ''
      this.saves.changed()
      if (!await this.flush()) throw new Error('图片移除失败')
    } catch (_) {
      this.entry.photos = previous
      this.entry.cards = saved
      this.cards = snapshot
      this.saves.changed()
      this.notify('移除失败，已保留图片')
    } finally {
      this.busy = false
    }
  }

  cancelSpeech(): void {
    const previous = this.speech
    this.speech = undefined
    previous?.cancel()
    this.listening = -1
    this.customSpeech = ''
    this.finishing = false
    this.preview = ''
  }

  dictate(index: number, custom: string = ''): void {
    if (this.busy || this.finishing) return
    if (this.listening === index) {
      this.finishing = true
      this.speech?.finish()
      return
    }
    if (this.listening >= 0) return
    const day = this.entry.day
    this.customSpeech = custom
    this.collapsed = this.collapsed.filter((i: string) => i !== (custom || String(index)))
    this.listening = index
    this.preview = '准备麦克风…'
    const speech = new DiarySpeech((text: string) => {
      if (this.speech === speech) this.preview = text
    }, (text: string, error: string) => {
      if (this.speech !== speech) return
      this.cancelSpeech()
      if (day !== this.entry.day || !this.appUnlocked) return
      if (text) {
        const previous = custom ? cardText(this.cards, custom) : this.entry.fields[index]
        const result = previous ? previous + '\n' + text : text
        if (custom) this.changeCard(custom, result)
        else this.change(index, result)
        this.flush()
      }
      if (error) this.notify(error)
      else if (!text) this.notify('没有识别到语音')
    })
    this.speech = speech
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
  builtIn(item: CardItem, index: number) {
    DiarySection({
      cardTitle: (item.icon || '') + item.title, cardHeight: item.height || 'normal',
      cardTint: cardTint(item.color || '', this.colors.accent, this.colors.dark),
      day: this.entry.day, index: index, text: this.entry.fields[index], hint: item.hint || this.hints[index],
      plan: this.entry.fields[0], improve: this.entry.fields[3], photos: cardPhotos(this.cards, this.entry.photos, ''),
      manualPlan: this.entry.manualPlan, format: this.format, collapsed: this.collapsed.includes(item.id),
      listening: this.listening, finishing: this.finishing, preview: this.preview,
      change: (i: number, text: string) => { this.change(i, text) },
      toggle: () => { this.toggleCard(item.id) },
      onEditorFocus: (focused: boolean) => { this.focused = focused },
      addPhotos: (i: number) => { this.addPhotos(i) },
      onPhoto: (name: string) => { this.expanded = name },
      dictate: (i: number) => { this.dictate(i) },
      cancelSpeech: () => { this.cancelSpeech() }
    })
  }

  @Builder
  cardBar() {
    Row({ space: 8 }) {
      Text(this.cards.template.name + ' · v' + this.cards.template.version).fontSize(15).fontColor(this.colors.accent)
        .fontWeight(FontWeight.Medium).layoutWeight(1).maxLines(2).onClick(() => { this.navigate('cards') })
      if (this.undoTemplate) {
        Text('撤销布局').fontSize(13).fontColor(this.colors.accent).onClick(() => { this.undoLayout() })
      }
      if (this.visibleCards(true).length) {
        Text('隐藏 ' + this.visibleCards(true).length).fontSize(13).fontColor(this.colors.muted)
          .onClick(() => { this.hiddenList = !this.hiddenList })
      }
      if (this.visibleCards(false).length && !this.focusCard) {
        Text('专注').fontSize(14).fontColor(this.colors.accent)
          .onClick(() => { this.focusOn(this.visibleCards(false)[0].id) })
      }
      Button('编辑').height(32).fontSize(14).backgroundColor(this.colors.soft).fontColor(this.colors.accent)
        .onClick(() => { this.navigate('cards') })
    }.width('100%').enabled(this.listening < 0)
    if (this.hiddenList) {
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(this.visibleCards(true), (item: CardItem) => {
          Button('恢复 ' + item.title).fontSize(13).margin(3).fontColor(this.colors.ink)
            .backgroundColor(this.colors.soft).onClick(() => { this.showCard(item.id, false) })
        }, (item: CardItem) => item.id + this.cardVersion)
      }
    }
    Scroll() {
      Row({ space: 6 }) {
        ForEach(this.visibleCards(false), (item: CardItem) => {
          Button(item.title).height(32).fontSize(13)
            .fontColor(this.focusCard === item.id ? this.colors.onAccent : this.colors.ink)
            .backgroundColor(this.focusCard === item.id ? this.colors.accent : this.colors.paper)
            .onClick(() => { this.jumpCard(item.id) })
        }, (item: CardItem) => item.id + ':' + this.cardVersion)
      }
    }.scrollable(ScrollDirection.Horizontal).width('100%').scrollBar(BarState.Off)
  }

  @Builder
  sections() {
    this.cardBar()
    ForEach(this.shownCards(), (item: CardItem, index: number) => {
      Column({ space: 6 }) {
        if (!this.focusCard && this.groupStart(index)) {
          Text((item.group || '') + '  ▾').fontWeight(FontWeight.Bold).fontSize(15).fontColor(this.colors.accent)
            .onClick(() => { this.toggleGroup(item.group || '') })
        }
        if (item.id.startsWith('c-')) {
          CardEditor({ item: item, text: cardText(this.cards, item.id), reference: cardText(this.yesterday, item.id),
            photos: cardPhotos(this.cards, this.entry.photos, item.id),
            addPhotos: () => { this.addPhotos(4, item.id) }, onPhoto: (name: string) => { this.expanded = name },
            format: this.format, collapsed: this.collapsed.includes(item.id), listening: this.listening >= 0,
            speaking: this.customSpeech === item.id, preview: this.preview,
            dictate: () => { this.dictate(8, item.id) }, toggle: () => { this.toggleCard(item.id) },
            focus: (focused: boolean) => { this.focused = focused },
            change: (value: string) => this.changeCard(item.id, value) })
        } else {
          this.builtIn(item, Number(item.id))
        }
      }.width('100%').alignItems(HorizontalAlign.Start)
        .onAreaChange((_before: Area, area: Area) => {
          const position = Number(area.position.y)
          if (Number.isFinite(position)) this.positions.set(item.id, position)
        })
    }, (item: CardItem) => item.id + ':' + this.cardVersion)
  }

  @Builder
  settings() {
    Column({ space: 14 }) {
      Text('设置与数据').fontColor(this.colors.ink).fontSize(22)
      Button('卡片与模板').onClick(() => { this.panel = 'cards' })
      Button('写作提示与每日提醒').onClick(() => { this.panel = 'prompts' })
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
      } else if (this.panel === 'cards') {
        CardManager({ controller: this.cardBack, day: this.entry.day, source: this.library, current: this.cards.template,
          save: (value: CardLibrary) => this.saveLibrary(value),
          apply: (template: CardTemplate) => this.applyCards(template), leave: () => { this.panel = '' } })
          .enabled(!this.busy).layoutWeight(1)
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
      .onTouch(() => { AppLock.touch() })
  }

  @Builder
  writingTools() {
    Row({ space: 6 }) {
      Button('撤销').fontSize(13).height(30).padding(0).layoutWeight(1).enabled(this.canUndo)
        .fontColor(this.colors.ink).backgroundColor(this.colors.paper).onClick(() => { this.editStep(false) })
      Button('重做').fontSize(13).height(30).padding(0).layoutWeight(1).enabled(this.canRedo)
        .fontColor(this.colors.ink).backgroundColor(this.colors.paper).onClick(() => { this.editStep(true) })
      if (!this.focusCard) {
        Button(this.emptyLabel()).fontSize(13).height(30).padding(0).layoutWeight(1.35)
          .fontColor(this.colors.ink).backgroundColor(this.colors.paper).onClick(() => { this.foldEmpty() })
      }
      Button('快速随笔').fontSize(13).height(30).padding(0).layoutWeight(1.35)
        .fontColor(this.colors.accent).backgroundColor(this.colors.soft).onClick(() => { this.quickJournal() })
    }.width('100%').enabled(this.listening < 0 && !this.busy)
  }

  @Builder
  diaryPanel() {
    Column({ space: 12 }) {
      if (this.focusCard) {
        Row({ space: 8 }) {
          Button('退出专注').fontColor(this.colors.accent).backgroundColor(this.colors.soft).fontSize(14)
            .enabled(this.listening < 0).onClick(() => { this.focusOn('') })
          Column() {
            Text(this.entry.day).fontSize(16).fontColor(this.colors.ink)
            Text(this.status).fontSize(12).fontColor(this.colors.muted)
          }.layoutWeight(1)
          Button('保存').fontColor(this.colors.onAccent).backgroundColor(this.colors.accent).fontSize(14)
            .enabled(this.listening < 0).onClick(() => { this.flush() })
        }.width('100%')
      } else {
        DiaryHeader({ heading: this.cards.template.name, day: this.entry.day, today: this.today, status: this.status,
          pending: this.pending, busy: this.busy, editingWeather: this.editingWeather, listening: this.listening,
          weatherHint: this.weatherHint, placeHint: this.placeHint, scheduleHint: this.scheduleHint,
          navigate: (target: string) => { this.navigate(target) }, flush: () => { this.flush() },
          editWeather: () => { this.editingWeather = true; this.scroller.scrollTo({ xOffset: 0, yOffset: 0 }) },
          fetchWeather: () => { this.fetchWeather() }, stay: () => { this.following = false; this.pending = false },
          selectDay: (day: string) => { this.selectDay(day) }, pickDay: () => { this.pickDay() }
        })
      }
      if (!this.editingWeather) {
        this.writingTools()
      }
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
            if (!this.focusCard) {
              TaskProgress({ plan: this.entry.fields[0] })
              ForEach([this.entry.day], (day: string) => {
                DiaryMeta({ onEditorFocus: (value: boolean) => { this.focused = value }, mood: this.entry.mood, tags: this.entry.tags, favorite: this.entry.favorite,
                  words: diaryWords(this.entry.fields.concat(this.cards.values.map((item: CardValue) => item.text))),
                  onMood: (mood: string) => { this.entry.mood = mood; this.scheduleSave() },
                  onTags: (tags: string[]) => { this.entry.tags = tags; this.scheduleSave() },
                  onFavorite: () => { this.entry.favorite = !this.entry.favorite; this.scheduleSave() } })
              }, (day: string) => day)
            }
            this.sections()
          }
        }.width('100%').alignItems(HorizontalAlign.Start)
      }.layoutWeight(1).enabled(!this.busy)
      if (!this.editingWeather && !this.focusCard) {
        DiaryNavigation({ navigate: (target: string) => { this.navigate(target) } })
          .enabled(!this.busy && this.listening < 0)
      }
    }.width('100%').height('100%')
  }
}
