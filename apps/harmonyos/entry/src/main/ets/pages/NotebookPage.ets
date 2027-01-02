import { AppLock } from '../database/AppLock'
import { router } from '@kit.ArkUI'
import { Notebook, NotebookStore, BookNote } from '../database/NotebookStore'
import { MarkdownEditor } from '../components/MarkdownEditor'
import { MarkdownPreview } from '../components/MarkdownPreview'
import { parseMarkdown } from '../common/MarkdownParser'
import { ThemeTokens } from '../common/ThemeManager'
import { common } from '@kit.AbilityKit'
import { DiaryPalette } from '../model/DiaryPalette'
import { hasFingerprint } from '../common/NotebookFingerprint'
import { PrivacyGuard } from '../common/PrivacyGuard'

const NOTE_BATCH = 24

interface NoteRoute {
  bookId: string
  noteId: string
}

@Entry
@Component
struct NotebookPage {
  @StorageProp('diaryPalette') colors: DiaryPalette = new DiaryPalette()
  @StorageProp('appUnlocked') @Watch('gateChanged') appUnlocked: boolean = false
  @State idle: number = 5
  @State more: boolean = false
  @State moreTrash: boolean = false
  @State loading: boolean = false
  private idleTimer: number = -1
  private openingRoute: boolean = true
  @State next: string = ''
  @State biometric: boolean = false
  @State versions: BookNote[] = []
  private guard?: PrivacyGuard
  @State mode: string = 'shelf'
  @State books: Notebook[] = []
  @State book: Notebook = new Notebook()
  @State notes: BookNote[] = []
  @State query: string = ''
  @State name: string = ''
  @State password: string = ''
  @State repeat: string = ''
  @State secure: boolean = false
  @State busy: boolean = false
  @State title: string = ''
  @State content: string = ''
  @State preview: boolean = false
  @State message: string = ''
  private editing: BookNote = new BookNote()
  private store: NotebookStore = new NotebookStore()
  private pendingSave?: Promise<void>
  private deleting: boolean = false
  private session: number = 0
  private theme: ThemeTokens = AppStorage.get<ThemeTokens>('themeTokens')!

  aboutToAppear(): void {
    if (this.appUnlocked) this.openRoute()
  }

  gateChanged(): void {
    if (!this.appUnlocked) {
      this.onPageHide()
      router.back()
    } else if (this.openingRoute) this.openRoute()
  }

  touch(): void {
    clearTimeout(this.idleTimer)
    if (!this.guard || !this.idle || this.mode === 'shelf' || this.mode === 'unlock') return
    this.idleTimer = setTimeout(() => { this.onPageHide() }, this.idle * 60000)
  }

  async setIdle(minutes: number): Promise<void> {
    const token = this.session
    try {
      await this.store.setIdleMinutes(minutes)
      if (token !== this.session) return
      this.idle = minutes
      this.touch()
    } catch (_) {
      if (token === this.session) this.message = '无法保存闲置锁定设置'
    }
  }

  async openRoute(): Promise<void> {
    if (!this.appUnlocked) return
    this.openingRoute = false
    const route = router.getParams() as NoteRoute
    const token = this.session
    await this.reload()
    if (token !== this.session || !route || !route.noteId) return
    const book = this.books.find((item: Notebook) => item.id === route.bookId)
    if (!book || book.salt || book.proof) return
    this.book = book
    await this.enter()
    const note = this.notes.find((item: BookNote) => item.id === route.noteId)
    if (note && this.mode === 'list') this.edit(note)
  }

  async reload(): Promise<void> {
    try {
      this.books = await this.store.books()
    } catch (_) {
      this.message = '笔记本读取失败'
    }
  }

  clearEditor(): void {
    this.title = ''
    this.content = ''
    this.preview = false
    this.editing = new BookNote()
  }

  closeBook(): void {
    this.session++
    clearTimeout(this.idleTimer)
    this.more = false
    this.moreTrash = false
    this.loading = false
    this.store.lock()
    this.next = ''
    this.versions = []
    this.biometric = false
    this.clearEditor()
    this.notes = []
    this.query = ''
    this.password = ''
    this.repeat = ''
    this.name = ''
    this.secure = false
    this.mode = 'shelf'
    this.message = ''
    this.guard?.stop()
    this.guard = undefined
  }

  onPageHide(): void {
    this.password = ''
    this.repeat = ''
    this.next = ''
    if (this.mode === 'create') return
    if (this.mode === 'shelf') {
      this.session++
      this.guard?.stop()
      this.guard = undefined
      return
    }
    if (!this.book.salt && !this.book.proof) {
      if ((this.mode === 'edit' || this.mode === 'history') && !this.busy && this.changed()) this.save()
      return
    }
    // 立即清空视图。正在进行的保存继续使用原会话，完成后再释放密钥。
    if ((this.mode === 'edit' || this.mode === 'history') && (this.pendingSave || (!this.deleting && this.changed()))) {
      const previous = this.store
      const saving = this.pendingSave || previous.save(this.draft())
      this.store = new NotebookStore()
      this.busy = true
      saving.catch(() => {
        this.message = '后台保存失败，请重新解锁检查'
      }).finally(() => {
        previous.lock()
        this.busy = false
      })
    }
    this.closeBook()
  }

  aboutToDisappear(): void {
    if (this.mode === 'edit' || this.mode === 'history') this.onPageHide()
    this.closeBook()
  }

  back(): void {
    if (this.busy) return
    if (this.mode === 'shelf') router.back()
    else if (this.mode === 'edit') this.save()
    else if (this.mode === 'history') {
      this.versions = []
      this.mode = 'edit'
    } else if (this.mode === 'trash' || this.mode === 'change') {
      this.password = ''
      this.next = ''
      this.repeat = ''
      this.message = ''
      this.versions = []
      this.mode = 'list'
    } else this.closeBook()
  }

  onBackPress(): boolean {
    if (!this.appUnlocked) router.back()
    else this.back()
    return true
  }

  async create(): Promise<void> {
    if (!this.name.trim() || this.books.some((b: Notebook) => b.name === this.name.trim())) {
      this.message = '请填写未使用的笔记本名称'
      return
    }
    if (this.secure && (this.password.length < 8 || this.password !== this.repeat)) {
      this.message = '密码需至少 8 位，两次输入须一致'
      return
    }
    this.busy = true
    try {
      await this.store.create(this.name, this.secure ? this.password : '')
      this.closeBook()
      await this.reload()
    } catch (_) {
      this.message = '创建失败，请重试'
    } finally {
      this.busy = false
    }
  }

  async choose(book: Notebook): Promise<void> {
    this.book = book
    this.message = ''
    if (!book.salt && !book.proof) {
      await this.enter()
      return
    }
    const token = ++this.session
    this.busy = true
    try {
      this.guard = new PrivacyGuard(getContext(this) as common.UIAbilityContext, () => { this.onPageHide() })
      await this.guard.start()
      if (this.session !== token) return
      const enabled = await hasFingerprint(book.id)
      if (this.session !== token) return
      this.biometric = enabled
      this.mode = 'unlock'
    } catch (_) {
      this.closeBook()
      this.message = '无法启用隐私保护'
    } finally {
      this.busy = false
    }
  }

  async enter(fingerprint: boolean = false): Promise<void> {
    const token = ++this.session
    this.busy = true
    this.message = ''
    try {
      if ((this.book.salt || this.book.proof) && !this.guard) throw new Error('Privacy guard required')
      await this.store.unlock(this.book, this.password, fingerprint)
      const minutes = this.book.salt ? await this.store.idleMinutes() : 0
      const list = await this.store.notes(false, '', this.book.salt ? NOTE_BATCH : -1)
      if (token !== this.session) return
      this.notes = list
      this.more = !!this.book.salt && list.length === NOTE_BATCH
      this.idle = minutes
      this.mode = 'list'
      this.touch()
    } catch (_) {
      this.store.lock()
      const seconds = await this.store.retry(this.book).catch(() => 0)
      if (token === this.session) {
        this.message = fingerprint ? '指纹解锁失败，请输入密码' : (seconds ? '请在 ' + seconds + ' 秒后重试' :
          (this.book.salt ? '密码错误或笔记本无法打开' : '无法读取笔记'))
      }
    } finally {
      this.password = ''
      this.busy = false
    }
  }

  async changePassword(): Promise<void> {
    if (!this.password || this.next.length < 8 || this.next !== this.repeat) {
      this.message = '请输入旧密码，新密码至少 8 位且两次输入须一致'
      return
    }
    const token = this.session
    this.busy = true
    try {
      await this.store.changePassword(this.book, this.password, this.next)
      this.closeBook()
      await this.reload()
      this.message = '密码已修改，请重新解锁'
    } catch (_) {
      const seconds = await this.store.retry(this.book).catch(() => 0)
      if (token === this.session) this.message = seconds ? '请在 ' + seconds + ' 秒后重试' : '修改失败，请检查旧密码'
    } finally {
      this.password = ''
      this.next = ''
      this.repeat = ''
      this.busy = false
    }
  }

  async toggleFingerprint(): Promise<void> {
    const token = this.session
    this.busy = true
    try {
      await this.store.configureFingerprint(!this.biometric)
      if (token === this.session) {
        this.biometric = !this.biometric
        this.message = this.biometric ? '已开启本机指纹解锁' : '已关闭指纹解锁'
      }
    } catch (_) {
      if (token === this.session) this.message = '指纹设置失败，请检查系统指纹和锁屏密码'
    } finally {
      this.busy = false
    }
  }

  async loadMore(trash: boolean, searchAll: boolean = false): Promise<void> {
    if (this.loading || !this.appUnlocked || !(trash ? this.moreTrash : this.more)) return
    const token = this.session
    const mode = this.mode
    this.loading = true
    try {
      do {
        const current = trash ? this.versions : this.notes
        const items = await this.store.notes(trash, '', NOTE_BATCH, current.length)
        if (token !== this.session || this.mode !== mode) return
        if (trash) {
          this.versions = current.concat(items)
          this.moreTrash = items.length === NOTE_BATCH
        } else {
          this.notes = current.concat(items)
          this.more = items.length === NOTE_BATCH
        }
      } while (searchAll && this.more && this.query.trim())
    } catch (_) {
      if (token === this.session) this.message = '加载失败，请重试'
    } finally {
      if (token === this.session) this.loading = false
    }
  }

  async browse(trash: boolean): Promise<void> {
    const token = this.session
    this.busy = true
    try {
      const items = await this.store.notes(trash, trash ? '' : this.editing.id, NOTE_BATCH)
      if (token !== this.session) return
      this.versions = items
      this.moreTrash = trash && items.length === NOTE_BATCH
      this.mode = trash ? 'trash' : 'history'
      this.message = ''
    } catch (_) {
      if (token === this.session) this.message = '读取失败'
    } finally {
      this.busy = false
    }
  }

  async recover(note: BookNote): Promise<void> {
    if (this.mode === 'history') {
      this.title = note.title
      this.content = note.content
      this.preview = false
      this.message = '已载入旧版本，保存后生效'
      this.back()
      return
    }
    const token = this.session
    this.busy = true
    try {
      await this.store.restore(note.id)
      const list = await this.store.notes(false, '', this.book.salt ? NOTE_BATCH : -1)
      if (token !== this.session) return
      this.notes = list
      this.more = !!this.book.salt && list.length === NOTE_BATCH
      this.query = ''
      this.versions = []
      this.mode = 'list'
    } catch (_) {
      if (token === this.session) this.message = '恢复失败'
    } finally {
      this.busy = false
    }
  }

  edit(note: BookNote): void {
    this.editing = note
    this.title = note.title
    this.content = note.content
    this.message = ''
    this.mode = 'edit'
  }

  changed(): boolean {
    return this.title !== this.editing.title || this.content !== this.editing.content
  }

  draft(): BookNote {
    const note = new BookNote()
    note.id = this.editing.id
    note.title = this.title
    note.content = this.content
    note.pinned = this.editing.pinned
    return note
  }

  async save(): Promise<void> {
    const token = this.session
    this.busy = true
    try {
      if (this.changed()) {
        const note = this.draft()
        this.pendingSave = this.store.save(note)
        this.editing.id = note.id
        await this.pendingSave
        if (token !== this.session) return
        this.notes = [note].concat(this.notes.filter((item: BookNote) => item.id !== note.id))
        this.query = ''
      }
      this.clearEditor()
      this.message = ''
      this.mode = 'list'
    } catch (_) {
      if (token === this.session) {
        this.message = '保存失败，请重试'
      }
    } finally {
      this.pendingSave = undefined
      this.busy = false
    }
  }

  confirmDelete(): void {
    const token = this.session
    const deletingBook = this.mode === 'list'
    AlertDialog.show({
      title: deletingBook ? '删除空笔记本？' : '删除这篇笔记？',
      message: deletingBook ? '删除空笔记本后无法恢复。' : '删除后可以在回收站恢复，保留 30 天。',
      primaryButton: { value: '取消', action: () => {} },
      secondaryButton: { value: '删除', action: () => {
        if (token === this.session && !this.busy) this.remove(deletingBook)
      } }
    })
  }

  async remove(deletingBook: boolean): Promise<void> {
    const token = this.session
    this.busy = true
    this.deleting = true
    try {
      if (deletingBook) {
        await this.store.removeEmptyBook()
        this.closeBook()
        await this.reload()
      } else {
        const id = this.editing.id
        this.pendingSave = this.changed() ? this.store.save(this.draft(), true) : this.store.remove(id)
        await this.pendingSave
        if (token !== this.session) return
        this.notes = this.notes.filter((note: BookNote) => note.id !== id)
        this.clearEditor()
        this.mode = 'list'
      }
    } catch (_) {
      this.message = deletingBook ? '请检查回收站，仍有笔记时无法删除' : '删除失败，请重试'
    } finally {
      this.pendingSave = undefined
      this.deleting = false
      this.busy = false
    }
  }

  matches(): BookNote[] {
    const term = this.query.trim().toLowerCase()
    return this.notes.filter((n: BookNote) => n.title.toLowerCase().includes(term) ||
      n.content.toLowerCase().includes(term))
  }

  @Builder
  shelf() {
    Button('新建笔记本').width('100%').backgroundColor(this.colors.accent).fontColor(this.colors.onAccent)
      .onClick(() => { this.message = ''; this.mode = 'create' })
    List({ space: 10 }) {
      ForEach(this.books, (item: Notebook) => {
        ListItem() {
          Row({ space: 10 }) {
            Text(item.name).fontSize(18).fontColor(this.colors.ink).layoutWeight(1).maxLines(2)
            Text(item.salt ? '加密 · 解锁' : '常规').fontColor(this.colors.accent).fontSize(14)
          }.width('100%').padding(18).backgroundColor(this.colors.paper).borderRadius(16)
            .onClick(() => {
              this.choose(item)
            })
        }
      }, (item: Notebook) => item.id + '-' + item.salt)
    }.width('100%').layoutWeight(1)
  }

  @Builder
  form() {
    Scroll() {
      Column({ space: 14 }) {
        if (this.mode === 'create') {
          TextInput({ text: this.name, placeholder: '笔记本名称' }).maxLength(48)
            .onChange((value: string) => { this.name = value })
          Row() {
            Text('加密笔记本').layoutWeight(1).fontColor(this.colors.ink)
            Toggle({ type: ToggleType.Switch, isOn: this.secure }).selectedColor(this.colors.accent)
              .onChange((value: boolean) => { this.secure = value; this.password = ''; this.repeat = '' })
          }.width('100%')
        }
        if (this.secure || this.mode === 'unlock' || this.mode === 'change') {
          TextInput({ text: this.password, placeholder: this.mode === 'change' ? '旧密码' : '笔记本密码' }).type(InputType.Password).enableAutoFill(false)
            .onChange((value: string) => { this.password = value })
          if (this.mode === 'change') {
            TextInput({ text: this.next, placeholder: '新密码' }).type(InputType.Password).enableAutoFill(false)
              .onChange((value: string) => { this.next = value })
            Text('修改密码后请重新配置指纹解锁。').fontColor(this.colors.muted)
          }
          if (this.mode === 'create' || this.mode === 'change') {
            TextInput({ text: this.repeat, placeholder: '再次输入密码' }).type(InputType.Password).enableAutoFill(false)
              .onChange((value: string) => { this.repeat = value })
            Text('名称公开显示，笔记标题和正文单独加密。密码至少 8 位，遗失无法找回。')
              .fontSize(14).fontColor(this.colors.ink)
          }
        }
        Button(this.mode === 'create' ? '创建' : (this.mode === 'change' ? '修改密码' : '解锁')).width('100%').backgroundColor(this.colors.accent).fontColor(this.colors.onAccent)
          .onClick(() => {
            if (this.mode === 'create') this.create()
            else if (this.mode === 'change') this.changePassword()
            else this.enter()
          })
        if (this.mode === 'unlock' && this.biometric) {
          Button('指纹解锁').width('100%').backgroundColor(this.colors.soft).fontColor(this.colors.accent)
            .onClick(() => { this.enter(true) })
        }
      }.width('100%').padding(16).backgroundColor(this.colors.paper).borderRadius(18)
    }.layoutWeight(1)
  }

  @Builder
  noteList() {
    TextInput({ text: this.query, placeholder: '搜索当前笔记本' }).backgroundColor(this.colors.paper)
      .fontColor(this.colors.ink).placeholderColor(this.colors.muted)
      .onChange((value: string) => { this.query = value; this.touch() })
    Row({ space: 8 }) {
      Button('写笔记').backgroundColor(this.colors.accent).fontColor(this.colors.onAccent).layoutWeight(1).onClick(() => { this.edit(new BookNote()) })
      Button('回收站').backgroundColor(this.colors.soft).fontColor(this.colors.accent).onClick(() => { this.browse(true) })
    }.width('100%')
    if (this.book.salt) {
      Row({ space: 8 }) {
        Button('修改密码').backgroundColor(this.colors.soft).fontColor(this.colors.accent)
          .onClick(() => { this.mode = 'change'; this.message = '' })
        Button(this.biometric ? '关闭指纹' : '启用指纹').backgroundColor(this.colors.soft).fontColor(this.colors.accent)
          .onClick(() => { this.toggleFingerprint() })
      }
    }
    if (this.book.salt) {
      Row() {
        Text('闲置锁定').fontColor(this.colors.muted).layoutWeight(1)
        Select([{ value: '关闭' }, { value: '1 分钟' }, { value: '5 分钟' }, { value: '15 分钟' }, { value: '30 分钟' }])
          .value(this.idle ? this.idle + ' 分钟' : '关闭')
          .onSelect((index: number) => { this.setIdle([0, 1, 5, 15, 30][index]) })
      }.width('100%')
    }
    if (this.notes.length === 0) {
      Text('还没有笔记').fontColor(this.colors.ink)
      if (this.book.id !== 'default') {
        Button('删除空笔记本').backgroundColor(Color.Transparent).fontColor(this.colors.ink)
          .onClick(() => { this.confirmDelete() })
      }
    }
    List({ space: 10 }) {
      ForEach(this.matches(), (note: BookNote) => {
        ListItem() {
          Column({ space: 6 }) {
            Text(note.title || '无标题').fontColor(this.colors.ink).fontWeight(FontWeight.Bold).maxLines(1)
            Text(note.content.slice(0, 120)).fontColor(this.colors.muted).maxLines(2)
          }.width('100%').alignItems(HorizontalAlign.Start).padding(16).backgroundColor(this.colors.paper)
            .borderRadius(16).onClick(() => { this.edit(note) })
        }
      }, (note: BookNote) => note.id + '-' + note.updated)
      if (this.more) {
        ListItem() {
          Button(this.loading ? '加载中…' : (this.query.trim() ? '搜索其余加密笔记' : '加载更多'))
            .backgroundColor(this.colors.soft).fontColor(this.colors.accent).enabled(!this.loading)
            .onClick(() => { this.loadMore(false, !!this.query.trim()) })
        }
      }
    }.layoutWeight(1).width('100%')
  }

  @Builder
  recoverList() {
    Text(this.mode === 'trash' ? '回收站 · 删除后保留 30 天' : '最近 20 个版本')
      .fontColor(this.colors.ink).fontSize(18)
    if (!this.versions.length) {
      Text('暂无记录').fontColor(this.colors.muted)
    }
    List({ space: 10 }) {
      ForEach(this.versions, (note: BookNote) => {
        ListItem() {
          Column({ space: 8 }) {
            Text(note.title || '无标题').fontColor(this.colors.ink).maxLines(2)
            Text(new Date(note.updated).toLocaleString()).fontColor(this.colors.muted).fontSize(13)
            Text(note.content.slice(0, 200)).fontColor(this.colors.muted).maxLines(5)
            Button(this.mode === 'trash' ? '恢复笔记' : '载入编辑器').backgroundColor(this.colors.accent).fontColor(this.colors.onAccent)
              .onClick(() => { this.recover(note) })
          }.width('100%').alignItems(HorizontalAlign.Start).padding(16).backgroundColor(this.colors.paper)
            .borderRadius(16)
        }
      }, (note: BookNote, index: number) => note.id + '-' + index)
      if (this.moreTrash) {
        ListItem() {
          Button(this.loading ? '加载中…' : '加载更多').enabled(!this.loading)
            .backgroundColor(this.colors.soft).fontColor(this.colors.accent)
            .onClick(() => { this.loadMore(true) })
        }
      }
    }.layoutWeight(1).width('100%')
  }

  @Builder
  editor() {
    TextInput({ text: this.title, placeholder: '笔记标题' }).backgroundColor(this.colors.paper)
      .fontColor(this.colors.ink).placeholderColor(this.colors.muted)
      .onChange((value: string) => { AppLock.touch(); this.title = value; this.touch() })
    Row({ space: 10 }) {
      Button(this.preview ? '编辑' : '预览').backgroundColor(this.colors.soft).fontColor(this.colors.accent)
        .onClick(() => { this.preview = !this.preview })
      if (this.editing.id) {
        Button('历史').backgroundColor(this.colors.soft).fontColor(this.colors.accent)
          .onClick(() => { this.browse(false) })
        Button('删除').fontColor(this.colors.ink).backgroundColor(Color.Transparent)
          .onClick(() => { this.confirmDelete() })
      }
      Blank()
      Button('保存').backgroundColor(this.colors.accent).fontColor(this.colors.onAccent).onClick(() => { this.save() })
    }.width('100%')
    Column() {
      if (this.preview) {
        MarkdownPreview({ tokens: parseMarkdown(this.content) })
      } else {
        MarkdownEditor({ content: $content, onChange: (value: string) => { AppLock.touch(); this.content = value; this.touch() } })
      }
    }.width('100%').layoutWeight(1).backgroundColor(this.theme.bg).borderRadius(16).clip(true)
  }

  build() {
    Column() {
      if (!this.appUnlocked) {
        Button('返回首页').onClick(() => { router.back() })
      } else {
        this.openBookPage()
      }
    }.width('100%').height('100%').backgroundColor(this.colors.bg)
  }

  @Builder
  openBookPage() {
    Column({ space: 14 }) {
      Row({ space: 10 }) {
        Button(this.mode === 'shelf' ? '日记' : (this.mode === 'list' && this.book.salt ? '锁定' : '返回'))
          .backgroundColor(this.colors.soft).fontColor(this.colors.accent).onClick(() => { this.back() })
        Text(this.mode === 'shelf' ? '笔记本' : (this.mode === 'create' ? '新建笔记本' : this.book.name))
          .fontSize(21).fontWeight(FontWeight.Bold).fontColor(this.colors.ink).layoutWeight(1).maxLines(1)
        if (this.mode === 'shelf') {
          Button('首页').backgroundColor(this.colors.soft).fontColor(this.colors.accent)
            .onClick(() => { AppLock.lock() })
        }
      }.width('100%')
      if (this.message) {
        Text(this.message).fontColor(this.colors.ink)
      }
      if (this.mode === 'shelf') {
        this.shelf()
      } else if (this.mode === 'create' || this.mode === 'unlock' || this.mode === 'change') {
        this.form()
      } else if (this.mode === 'trash' || this.mode === 'history') {
        this.recoverList()
      } else if (this.mode === 'list') {
        this.noteList()
      } else {
        this.editor()
      }
    }.width('100%').height('100%').padding(16).backgroundColor(this.colors.bg).enabled(!this.busy)
      .onTouch(() => { AppLock.touch(); this.touch() })
  }
}
