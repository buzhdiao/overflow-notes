import { router } from '@kit.ArkUI'
import { Notebook, NotebookStore, BookNote } from '../database/NotebookStore'
import { MarkdownEditor } from '../components/MarkdownEditor'
import { MarkdownPreview } from '../components/MarkdownPreview'
import { parseMarkdown } from '../common/MarkdownParser'
import { ThemeTokens } from '../common/ThemeManager'

const GREEN = '#216B56'
const INK = '#193F37'

@Entry
@Component
struct NotebookPage {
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
  private session: number = 0
  private theme: ThemeTokens = AppStorage.get<ThemeTokens>('themeTokens')!

  aboutToAppear(): void {
    this.reload()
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
    this.store.lock()
    this.clearEditor()
    this.notes = []
    this.query = ''
    this.password = ''
    this.repeat = ''
    this.name = ''
    this.secure = false
    this.mode = 'shelf'
    this.message = ''
  }

  onPageHide(): void {
    this.password = ''
    this.repeat = ''
    if (this.mode === 'create' || this.mode === 'shelf') return
    if (!this.book.salt) {
      if (this.mode === 'edit' && !this.busy && this.changed()) this.save()
      return
    }
    // 立即清空视图。正在进行的保存继续使用原会话，完成后再释放密钥。
    if (this.mode === 'edit' && (this.pendingSave || (!this.busy && this.changed()))) {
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
    this.closeBook()
  }

  back(): void {
    if (this.busy) return
    if (this.mode === 'shelf') router.back()
    else if (this.mode === 'edit') this.save()
    else this.closeBook()
  }

  onBackPress(): boolean {
    this.back()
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

  async enter(): Promise<void> {
    const token = ++this.session
    this.busy = true
    this.message = ''
    try {
      await this.store.unlock(this.book, this.password)
      const list = await this.store.notes()
      if (token !== this.session) return
      this.notes = list
      this.mode = 'list'
    } catch (_) {
      this.store.lock()
      if (token === this.session) this.message = this.book.salt ? '密码错误或笔记本无法打开' : '无法读取笔记'
    } finally {
      this.password = ''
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
        await this.pendingSave
        if (token !== this.session) return
        this.notes = [note].concat(this.notes.filter((item: BookNote) => item.id !== note.id))
        this.query = ''
      }
      this.clearEditor()
      this.message = ''
      this.mode = 'list'
    } catch (_) {
      this.message = '保存失败，请重试'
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
      message: '删除后无法恢复。',
      primaryButton: { value: '取消', action: () => {} },
      secondaryButton: { value: '删除', action: () => {
        if (token === this.session && !this.busy) this.remove(deletingBook)
      } }
    })
  }

  async remove(deletingBook: boolean): Promise<void> {
    const token = this.session
    this.busy = true
    try {
      if (deletingBook) {
        await this.store.removeEmptyBook()
        this.closeBook()
        await this.reload()
      } else {
        const id = this.editing.id
        await this.store.remove(id)
        if (token !== this.session) return
        this.notes = this.notes.filter((note: BookNote) => note.id !== id)
        this.clearEditor()
        this.mode = 'list'
      }
    } catch (_) {
      this.message = '删除失败，请重试'
    } finally {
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
    Button('新建笔记本').width('100%').backgroundColor(GREEN)
      .onClick(() => { this.message = ''; this.mode = 'create' })
    List({ space: 10 }) {
      ForEach(this.books, (item: Notebook) => {
        ListItem() {
          Row({ space: 10 }) {
            Text(item.name).fontSize(18).fontColor(INK).layoutWeight(1).maxLines(2)
            Text(item.salt ? '加密 · 解锁' : '常规').fontColor(GREEN).fontSize(14)
          }.width('100%').padding(18).backgroundColor(Color.White).borderRadius(16)
            .onClick(() => {
              this.book = item
              this.message = ''
              if (item.salt) this.mode = 'unlock'
              else this.enter()
            })
        }
      }, (item: Notebook) => item.id)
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
            Text('加密笔记本').layoutWeight(1).fontColor(INK)
            Toggle({ type: ToggleType.Switch, isOn: this.secure }).selectedColor(GREEN)
              .onChange((value: boolean) => { this.secure = value; this.password = ''; this.repeat = '' })
          }.width('100%')
        }
        if (this.secure || this.mode === 'unlock') {
          TextInput({ text: this.password, placeholder: '笔记本密码' }).type(InputType.Password)
            .onChange((value: string) => { this.password = value })
          if (this.mode === 'create') {
            TextInput({ text: this.repeat, placeholder: '再次输入密码' }).type(InputType.Password)
              .onChange((value: string) => { this.repeat = value })
            Text('名称公开显示，笔记标题和正文单独加密。密码至少 8 位，遗失无法找回。')
              .fontSize(14).fontColor(INK)
          }
        }
        Button(this.mode === 'create' ? '创建' : '解锁').width('100%').backgroundColor(GREEN)
          .onClick(() => {
            if (this.mode === 'create') this.create()
            else this.enter()
          })
      }.width('100%').padding(16).backgroundColor(Color.White).borderRadius(18)
    }.layoutWeight(1)
  }

  @Builder
  noteList() {
    TextInput({ text: this.query, placeholder: '搜索当前笔记本' }).backgroundColor(Color.White)
      .onChange((value: string) => { this.query = value })
    Button('写笔记').width('100%').backgroundColor(GREEN).onClick(() => { this.edit(new BookNote()) })
    if (this.notes.length === 0) {
      Text('还没有笔记').fontColor(INK)
      if (this.book.id !== 'default') {
        Button('删除空笔记本').backgroundColor(Color.Transparent).fontColor('#913834')
          .onClick(() => { this.confirmDelete() })
      }
    }
    List({ space: 10 }) {
      ForEach(this.matches(), (note: BookNote) => {
        ListItem() {
          Column({ space: 6 }) {
            Text(note.title || '无标题').fontColor(INK).fontWeight(FontWeight.Bold).maxLines(1)
            Text(note.content.slice(0, 120)).fontColor('#586D63').maxLines(2)
          }.width('100%').alignItems(HorizontalAlign.Start).padding(16).backgroundColor(Color.White)
            .borderRadius(16).onClick(() => { this.edit(note) })
        }
      }, (note: BookNote) => note.id + '-' + note.updated)
    }.layoutWeight(1).width('100%')
  }

  @Builder
  editor() {
    TextInput({ text: this.title, placeholder: '笔记标题' }).backgroundColor(Color.White)
      .onChange((value: string) => { this.title = value })
    Row({ space: 10 }) {
      Button(this.preview ? '编辑' : '预览').backgroundColor('#DCECE3').fontColor(GREEN)
        .onClick(() => { this.preview = !this.preview })
      if (this.editing.id) {
        Button('删除').fontColor('#913834').backgroundColor(Color.Transparent)
          .onClick(() => { this.confirmDelete() })
      }
      Blank()
      Button('保存').backgroundColor(GREEN).onClick(() => { this.save() })
    }.width('100%')
    Column() {
      if (this.preview) {
        MarkdownPreview({ tokens: parseMarkdown(this.content) })
      } else {
        MarkdownEditor({ content: $content, onChange: (value: string) => { this.content = value } })
      }
    }.width('100%').layoutWeight(1).backgroundColor(this.theme.bg).borderRadius(16).clip(true)
  }

  build() {
    Column({ space: 14 }) {
      Row({ space: 10 }) {
        Button(this.mode === 'shelf' ? '日记' : (this.mode === 'list' && this.book.salt ? '锁定' : '返回'))
          .backgroundColor('#DCECE3').fontColor(GREEN).onClick(() => { this.back() })
        Text(this.mode === 'shelf' ? '笔记本' : (this.mode === 'create' ? '新建笔记本' : this.book.name))
          .fontSize(21).fontWeight(FontWeight.Bold).fontColor(INK).layoutWeight(1).maxLines(1)
      }.width('100%')
      if (this.message) {
        Text(this.message).fontColor('#913834')
      }
      if (this.mode === 'shelf') {
        this.shelf()
      } else if (this.mode === 'create' || this.mode === 'unlock') {
        this.form()
      } else if (this.mode === 'list') {
        this.noteList()
      } else {
        this.editor()
      }
    }.width('100%').height('100%').padding(16).backgroundColor('#F3F6F0').enabled(!this.busy)
  }
}
