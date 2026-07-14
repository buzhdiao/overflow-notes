/**
 * 溢出笔记 — 创作中心 CreationCenterPage v2.0
 * 笔记创作主页面：导入 + 转为卡片
 *
 * v2.0 优化（2026-06-26 by lolo）：
 *   1. Emoji → IconTokens 字体图标
 *   2. 编辑器聚焦阴影动画
 *   3. 格式按钮按压缩放动画
 *   4. 快捷操作按钮卡片式布局 + 渐变背景
 *   5. 草稿卡片 fadeUp 交错入场动画
 *   6. 转为卡片按钮紫→青渐变
 *   7. 导入弹窗 slideUp 动画
 *   8. Toast 入场/退场动画
 *   9. 保存状态跳动圆点动画
 *   10. 整体视觉效果提升
 */

import { router } from '@kit.ArkUI'
import { DesignTokens as DT } from '../common/DesignTokens'
import { ThemeTokens } from '../common/ThemeManager'
import { IconTokens as I } from '../common/IconTokens'
import { DatabaseHelper } from '../database/DatabaseHelper'
import { Note, NoteListItem } from '../model/NoteModel'
import { ImportHelper } from '../utils/ImportHelper'
import { common } from '@kit.AbilityKit'
import { NavBar } from '../components/NavBar'

// ── 格式按钮配置 ──
interface FormatBtn {
  id: string
  label: string
  insert: string
  wrapEnd: string
  isWrap: boolean
}

const FORMAT_BUTTONS: FormatBtn[] = [
  { id: 'h1', label: 'H1', insert: '# ', wrapEnd: '', isWrap: false },
  { id: 'h2', label: 'H2', insert: '## ', wrapEnd: '', isWrap: false },
  { id: 'bold', label: 'B', insert: '**', wrapEnd: '**', isWrap: true },
  { id: 'italic', label: 'I', insert: '*', wrapEnd: '', isWrap: false },
  { id: 'checkbox', label: '☐', insert: '- [ ] ', wrapEnd: '', isWrap: false },
  { id: 'quote', label: '"', insert: '"', wrapEnd: '"', isWrap: true },
  { id: 'code', label: '< >', insert: '<', wrapEnd: '>', isWrap: true },
  { id: 'list', label: '—', insert: '- ', wrapEnd: '', isWrap: false }
]

// ── 保存状态 ──
const SAVE_SAVED: number = 0
const SAVE_SAVING: number = 1
const SAVE_UNSAVED: number = 2

@Entry
@Component
struct CreationCenterPage {
  @StorageLink('themeTokens') tokens: ThemeTokens = {
    bg: '#1A1A2E', surface: '#2D2B48',
    glass: 'rgba(196,181,253,0.22)', glassBorder: 'rgba(196,181,253,0.28)',
    glassLight: 'rgba(196,181,253,0.08)', gradientEnd: '#3d3a5c',
    secondary: '#67E8F9', secondaryGlass: '#b8d4e8',
    secondaryLight: 'rgba(103,232,249,0.06)',
    textPrimary: '#F0E6FF', textMuted: '#8A82A6',
    textSecondary: '#D0C5E8',
    primary: '#C4B5FD', primaryGlass: 'rgba(196,181,253,0.25)',
    primaryDark: '#6b5fa0', primaryLight: '#a89cc8',
    accentDark: '#8b5f7a',
    secondaryBg: '#4a3f5c'
  }
  // ── 核心状态 ──
  @State title: string = ''
  @State content: string = ''
  @State saveStatus: number = SAVE_SAVED
  @State noteId: number = -1

  // ── UI 状态 ──
  @State showImportDialog: boolean = false
  @State showDraftSheet: boolean = false
  @State importDialogVisible: boolean = false
  @State activeDraftId: number = -1
  @State toastMessage: string = ''
  @State showToast: boolean = false
  @State toastEntering: boolean = false
  @State editorFocused: boolean = false
  @State titleFocused: boolean = false

  // ── 动画状态 ──
  @State pressedFormatId: string = ''
  @State pressedQuickAction: string = ''
  @State pressedConvert: boolean = false
  @State draftsAppeared: boolean = false
  @State pageEntered: boolean = false

  // ── 保存中动画 ──
  @State savingDotPhase: number = 0

  // ── 草稿列表 ──
  @State drafts: NoteListItem[] = []

  // ── 数据库 ──
  private db = DatabaseHelper.getInstance()

  // ── 自动保存定时器 ──
  private saveTimerId: number = -1
  private savingTimerId: number = -1
  private savingAnimTimer: number = -1
  private toastTimerId: number = -1

  aboutToAppear(): void {
    this.loadDrafts()
    // 页面入场动画
    setTimeout(() => {
      this.pageEntered = true
    }, 50)
    // 草稿交错入场
    setTimeout(() => {
      this.draftsAppeared = true
    }, 400)
  }

  aboutToDisappear(): void {
    if (this.saveStatus === SAVE_UNSAVED) {
      this.saveNote()
    }
    this.clearTimers()
  }

  // ── 加载草稿列表 ──
  async loadDrafts(): Promise<void> {
    try {
      const notes = await this.db.getAllNotes()
      this.drafts = notes.slice(0, 10).map((n: Note) => NoteListItem.fromNote(n))
    } catch (e) {
      console.error('[CreationCenter] loadDrafts error:', JSON.stringify(e))
    }
  }

  // ── 保存笔记 ──
  async saveNote(): Promise<void> {
    if (!this.title.trim() && !this.content.trim()) return
    try {
      if (this.noteId > 0) {
        await this.db.updateNote(this.noteId, {
          title: this.title.trim() || '无标题',
          content: this.content.trim()
        })
      } else {
        this.noteId = await this.db.createNote({
          title: this.title.trim() || '无标题',
          content: this.content.trim()
        })
      }
      this.saveStatus = SAVE_SAVED
      this.loadDrafts()
    } catch (e) {
      console.error('[CreationCenter] saveNote error:', JSON.stringify(e))
    }
  }

  // ── 触发自动保存（debounce 2 秒）──
  triggerAutoSave(): void {
    this.clearTimers()
    if (!this.title.trim() && !this.content.trim()) {
      this.saveStatus = SAVE_SAVED
      return
    }
    this.saveStatus = SAVE_UNSAVED
    this.saveTimerId = setTimeout(() => {
      this.saveStatus = SAVE_SAVING
      this.startSavingAnimation()
      this.savingTimerId = setTimeout(() => {
        this.saveNote()
        this.stopSavingAnimation()
      }, 500)
    }, 2000)
  }

  // ── 保存中跳动动画 ──
  startSavingAnimation(): void {
    this.savingDotPhase = 0
    this.savingAnimTimer = setInterval(() => {
      this.savingDotPhase = (this.savingDotPhase + 1) % 4
    }, 300)
  }

  stopSavingAnimation(): void {
    if (this.savingAnimTimer > 0) {
      clearInterval(this.savingAnimTimer)
      this.savingAnimTimer = -1
    }
  }

  clearTimers(): void {
    if (this.saveTimerId > 0) {
      clearTimeout(this.saveTimerId)
      this.saveTimerId = -1
    }
    if (this.savingTimerId > 0) {
      clearTimeout(this.savingTimerId)
      this.savingTimerId = -1
    }
    if (this.toastTimerId > 0) {
      clearTimeout(this.toastTimerId)
      this.toastTimerId = -1
    }
    this.stopSavingAnimation()
  }

  // ── 显示 Toast（带动画）──
  showToastMessage(msg: string): void {
    if (this.toastTimerId > 0) {
      clearTimeout(this.toastTimerId)
    }
    this.toastMessage = msg
    this.showToast = true
    this.toastEntering = true
    setTimeout(() => {
      this.toastEntering = false
    }, 1500)
    this.toastTimerId = setTimeout(() => {
      this.showToast = false
      this.toastEntering = false
    }, 2000)
  }

  // ── 加载草稿到编辑区 ──
  loadDraft(draft: NoteListItem): void {
    this.noteId = draft.id
    this.title = draft.title
    this.db.getNote(draft.id).then((note: Note | null) => {
      if (note) {
        this.content = note.content
        this.saveStatus = SAVE_SAVED
        this.showToastMessage('已加载：' + draft.title)
      }
    })
    this.activeDraftId = draft.id
    setTimeout(() => {
      this.activeDraftId = -1
    }, 3000)
  }

  // ── 格式插入 ──
  handleFormatInsert(btn: FormatBtn): void {
    if (btn.isWrap) {
      this.content = this.content + btn.insert + btn.wrapEnd
    } else {
      this.content = this.content + btn.insert
    }
    this.saveStatus = SAVE_UNSAVED
  }

  // ── 转为卡片 ──
  handleConvert(): void {
    if (!this.title.trim() && !this.content.trim()) return
    this.saveNote().then(() => {
      router.pushUrl({
        url: 'pages/CardStudioPage',
        params: { noteId: this.noteId }
      })
    })
  }

  // ── 字数统计 ──
  getCharCount(): number {
    return this.content.replace(/\s/g, '').length
  }

  // ── 是否有内容 ──
  hasContent(): boolean {
    return this.title.trim().length > 0 || this.content.trim().length > 0
  }

  // ── 显示导入弹窗（带动画）──
  openImportDialog(): void {
    this.showImportDialog = true
    setTimeout(() => {
      this.importDialogVisible = true
    }, 50)
  }

  closeImportDialog(): void {
    this.importDialogVisible = false
    setTimeout(() => {
      this.showImportDialog = false
    }, 300)
  }

  // ── 导入文档 ──
  async doImport(suffix: string): Promise<void> {
    try {
      const ctx = getContext(this) as common.UIAbilityContext
      const uri = await ImportHelper.pickDocument(ctx, suffix)
      if (!uri) return
      const title = await ImportHelper.importAsNote(ctx, uri)
      if (title) {
        this.showToastMessage('已导入：' + title)
      } else {
        this.showToastMessage('导入失败，请重试')
      }
    } catch (e) {
      const msg = String(e)
      if (msg.includes('FILE_TOO_LARGE')) {
        this.showToastMessage('文件过大，暂不支持 1MB 以上文件')
      } else if (msg.includes('DOCX_PARSE_ERROR')) {
        this.showToastMessage('Word 文档解析失败，请尝试另存为 .txt')
      } else if (msg.includes('READ_FAILED')) {
        this.showToastMessage('文件读取失败，请重试')
      } else if (msg.includes('EMPTY_CONTENT')) {
        this.showToastMessage('文件内容为空')
      } else {
        this.showToastMessage('导入失败，请重试')
      }
    }
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Scroll() {
        Column() {
          // ── MODULE 1: Header ──
          this.buildHeader()

          // ── MODULE 2: 标题输入 ──
          this.buildTitleInput()

          // ── MODULE 3: 编辑器 ──
          this.buildEditor()

          // ── MODULE 4: 快捷操作 ──
          this.buildQuickActions()

          // ── MODULE 5: 最近草稿 ──
          this.buildRecentDrafts()
        }
        .width('100%')
        .padding({ bottom: 80 })
      }
      .width('100%')
      .height('100%')
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .backgroundColor(this.tokens.bg)
      .translate({ y: this.pageEntered ? 0 : 30 })
      .opacity(this.pageEntered ? 1.0 : 0.0)
      .animation({ duration: 400, curve: Curve.EaseOut })

      // ── MODULE 6: 转为卡片按钮（固定底部）──
      this.buildConvertButton()

      // ── MODULE 7: 导入弹窗 ──
      if (this.showImportDialog) {
        this.buildImportDialog()
      }

      // ── Toast（带动画）──
      if (this.showToast) {
        Text(this.toastMessage)
          .fontSize(14)
          .fontColor(this.tokens.primaryDark)
          .backgroundColor(this.tokens.secondaryGlass)
          .borderRadius(20)
          .shadow({ radius: 12, color: 'rgba(0,0,0,0.1)', offsetY: 4 })
          .padding({ left: 24, right: 24, top: 10, bottom: 10 })
          .position({ x: '50%', y: '50%' })
          .translate({
            x: '-50%',
            y: this.toastEntering ? '-50%' : '-30%'
          })
          .opacity(this.toastEntering ? 1.0 : 0.0)
          .animation({ duration: 250, curve: Curve.EaseOut })
          .zIndex(999)
          .shadow({
            radius: 16,
            color: this.tokens.secondaryGlass,
            offsetY: 4
          })
      }
    }
    .width('100%')
    .height('100%')
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    .bindSheet($$this.showDraftSheet, this.draftListSheet, {
      height: 500,
      backgroundColor: this.tokens.bg,
      dragBar: true
    })
  }

  // ═══════════════════════════════════════
  // MODULE 1: Header
  // ═══════════════════════════════════════
  @Builder buildHeader() {
    NavBar({
      title: '创作中心',
      showBack: true,
      onBack: () => {
        if (this.saveStatus === SAVE_UNSAVED) {
          this.saveNote()
        }
        router.back()
      }
    })
  }

  @Builder buildSaveStatus() {
    Row({ space: 6 }) {
      if (this.saveStatus === SAVE_SAVING) {
        // 保存中：跳动圆点（三个圆点依次亮起）
        Row({ space: 4 }) {
          ForEach([0, 1, 2], (idx: number) => {
            Column()
              .width(5)
              .height(5)
              .borderRadius(3)
              .backgroundColor(
                this.savingDotPhase >= idx ? this.tokens.secondary : this.tokens.secondaryGlass
              )
              .scale({
                x: this.savingDotPhase === idx ? 1.3 : 1.0,
                y: this.savingDotPhase === idx ? 1.3 : 1.0
              })
              .animation({ duration: 200, curve: Curve.EaseOut })
          })
        }
      } else {
        // 已保存/未保存：带呼吸感的圆点
        Column()
          .width(7)
          .height(7)
          .borderRadius(4)
          .backgroundColor(this.saveStatus === SAVE_SAVED ? '#34C759' : DT.ACCENT_WARNING)
          .opacity(this.saveStatus === SAVE_SAVED ? 0.8 : 1.0)
          .shadow({
            radius: this.saveStatus === SAVE_SAVED ? 4 : 6,
            color: this.saveStatus === SAVE_SAVED ? 'rgba(52,199,89,0.4)' : 'rgba(251,191,36,0.4)',
            offsetY: 0
          })
          .animation({ duration: 300, curve: Curve.EaseInOut })
      }

      Text(this.saveStatus === SAVE_SAVED ? '已保存' : (this.saveStatus === SAVE_SAVING ? '保存中' : '未保存'))
        .fontSize(11)
        .fontColor(this.tokens.primaryLight)
    }
  }

  // ═══════════════════════════════════════
  // MODULE 2: 标题输入
  // ═══════════════════════════════════════
  @Builder buildTitleInput() {
    Column() {
      TextInput({ text: this.title, placeholder: '给笔记起个名字...' })
        .fontSize(24)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.tokens.primaryDark)
        .placeholderColor('rgba(45,43,72,0.35)')
        .backgroundColor(Color.Transparent)
        .border({ width: 0 })
        .width('100%')
        .onChange((value: string) => {
          this.title = value
          this.saveStatus = SAVE_UNSAVED
        })

      Divider()
        .color(this.titleFocused ? this.tokens.secondary : 'rgba(0,0,0,0.08)')
        .height(1.5)
        .width('100%')
        .animation({ duration: 250, curve: Curve.EaseOut })
    }
    .padding({ left: 24, right: 24, top: 24, bottom: 12 })
  }

  // ═══════════════════════════════════════
  // MODULE 3: 编辑器（聚焦阴影 + 格式按钮动画）
  // ═══════════════════════════════════════
  @Builder buildEditor() {
    Column() {
      // 格式工具栏（毛玻璃背景）
      Scroll() {
        Row({ space: 8 }) {
          ForEach(FORMAT_BUTTONS, (btn: FormatBtn) => {
            Text(btn.label)
              .fontSize(12)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.pressedFormatId === btn.id ? this.tokens.textPrimary : this.tokens.accentDark)
              .width(34)
              .height(34)
              .textAlign(TextAlign.Center)
              .borderRadius(10)
              .backgroundColor(
                this.pressedFormatId === btn.id
                  ? this.tokens.secondary
                  : this.tokens.secondaryGlass
              )
              .scale({
                x: this.pressedFormatId === btn.id ? 0.88 : 1.0,
                y: this.pressedFormatId === btn.id ? 0.88 : 1.0
              })
              .animation({ duration: 150, curve: Curve.EaseOut })
              .onClick(() => {
                this.handleFormatInsert(btn)
              })
              .onTouch((event: TouchEvent) => {
                if (event.type === TouchType.Down) {
                  this.pressedFormatId = btn.id
                } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
                  this.pressedFormatId = ''
                }
              })
          })
        }
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')
      .padding({ top: 8, bottom: 8, left: 10, right: 10 })
      .margin({ bottom: 16 })
      .borderRadius(12)
      .backgroundColor(this.tokens.secondaryGlass)

      // 编辑区
      TextArea({
        text: this.content,
        placeholder: '开始写你的笔记...\n\n支持 Markdown 语法：\n# 标题\n**加粗** *斜体*\n- 列表\n> 引用\n```代码块```'
      })
        .fontSize(15)
        .fontColor(this.tokens.primaryDark)
        .placeholderColor('#b8b0d0')
        .backgroundColor(Color.Transparent)
        .border({ width: 0 })
        .width('100%')
        .layoutWeight(1)
        .onChange((value: string) => {
          this.content = value
          this.saveStatus = SAVE_UNSAVED
        })
        .onFocus(() => {
          this.editorFocused = true
        })
        .onBlur(() => {
          this.editorFocused = false
        })

      // 字数统计
      Text(this.getCharCount().toString() + ' 字')
        .fontSize(11)
        .fontColor(this.tokens.primaryLight)
        .width('100%')
        .textAlign(TextAlign.End)
        .margin({ top: 8 })
    }
    .padding({ left: 20, right: 20, top: 20, bottom: 16 })
    .margin({ left: 16, right: 16, top: 12 })
    .borderRadius(20)
    .backgroundColor(this.tokens.secondaryGlass)
    .shadow({ radius: 8, color: 'rgba(0,0,0,0.1)', offsetY: 2 })
    .layoutWeight(1)
    .shadow({
      radius: this.editorFocused ? 24 : 8,
      color: this.editorFocused ? this.tokens.secondaryGlass : 'rgba(0,0,0,0.15)',
      offsetY: this.editorFocused ? 6 : 2
    })
    .border({
      width: 1,
      color: this.editorFocused ? 'rgba(196,181,253,0.4)' : 'rgba(0,0,0,0.06)'
    })
    .animation({ duration: 300, curve: Curve.EaseOut })
  }

  // ═══════════════════════════════════════
  // MODULE 4: 快捷操作（卡片式布局 + 渐变背景）
  // ═══════════════════════════════════════
  @Builder buildQuickActions() {
    Row({ space: 12 }) {
      // 导入
      this.buildActionButton(
        I.SHARE, '导入',
        ['#67e8f9', '#22d3ee'],
        'import',
        () => { this.openImportDialog() }
      )

      // 待办
      this.buildActionButton(
        I.NOTE, '待办',
        ['#f472b6', '#ec4899'],
        'todo',
        () => { this.handleFormatInsert(FORMAT_BUTTONS[4]) }
      )
    }
    .width('100%')
    .justifyContent(FlexAlign.Center)
    .padding({ left: 16, right: 16, top: 20 })
  }

  @Builder buildActionButton(
    icon: string, label: string, colors: string[], actionId: string, onClick: () => void
  ) {
    Column({ space: 8 }) {
      // 图标圆形背景
      Column() {
        Text(icon)
          .fontFamily(I.FONT_FAMILY)
          .fontSize(24)
          .fontColor(this.tokens.textPrimary)
      }
      .width(52)
      .height(52)
      .borderRadius(26)
      .linearGradient({
        direction: GradientDirection.Bottom,
        colors: [[colors[0], 0.0], [colors[1], 1.0]]
      })
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
      .shadow({
        radius: 16,
        color: colors[0] + '50',
        offsetY: 6
      })

      Text(label)
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.tokens.primaryLight)
    }
    .layoutWeight(1)
    .padding({ top: 20, bottom: 20 })
    .borderRadius(20)
    .backgroundColor(this.tokens.secondaryGlass)
    .opacity(this.pressedQuickAction === actionId ? 0.6 : 1.0)
    .scale({
      x: this.pressedQuickAction === actionId ? 0.94 : 1.0,
      y: this.pressedQuickAction === actionId ? 0.94 : 1.0
    })
    .shadow({
      radius: 8,
      color: 'rgba(0,0,0,0.08)',
      offsetY: 2
    })
    .alignItems(HorizontalAlign.Center)
    .animation({ duration: 150, curve: Curve.EaseOut })
    .onClick(onClick)
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) {
        this.pressedQuickAction = actionId
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.pressedQuickAction = ''
      }
    })
  }

  // ═══════════════════════════════════════
  // MODULE 5: 最近草稿（fadeUp 交错入场动画）
  // ═══════════════════════════════════════
  @Builder buildRecentDrafts() {
    if (this.drafts.length > 0) {
      Column() {
        Row() {
          Text('最近草稿')
            .fontSize(14)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.tokens.primaryDark)
          Blank()
          Text('查看全部')
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.tokens.secondary)
            .onClick(() => {
              this.showDraftSheet = true
            })
        }
        .width('100%')
        .margin({ bottom: 12 })

        Scroll() {
          Row({ space: 10 }) {
            ForEach(this.drafts, (draft: NoteListItem, idx: number) => {
              Column() {
                Text(draft.title)
                  .fontSize(13)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.tokens.primaryDark)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .width('100%')

                Text(draft.summary)
                  .fontSize(11)
                  .fontColor(this.tokens.primaryLight)
                  .maxLines(2)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .width('100%')
                  .margin({ top: 4 })

                Blank()

                Row() {
                  Text(draft.formatDate())
                    .fontSize(10)
                    .fontColor(this.tokens.primaryLight)

                  Blank()

                  // 活跃指示器
                  if (this.activeDraftId === draft.id) {
                    Column()
                      .width(6)
                      .height(6)
                      .borderRadius(3)
                      .backgroundColor(this.tokens.secondary)
                      .shadow({
                        radius: 6,
                        color: 'rgba(196,181,253,0.5)',
                        offsetY: 0
                      })
                  }
                }
                .width('100%')
              }
              .width(150)
              .height(100)
              .padding(14)
              .borderRadius(16)
              .backgroundColor(this.tokens.secondaryGlass)
              .shadow({
                radius: 8,
                color: 'rgba(0,0,0,0.1)',
                offsetY: 2
              })
              .border({
                width: this.activeDraftId === draft.id ? 1.5 : 1,
                color: this.activeDraftId === draft.id ? this.tokens.secondary : this.tokens.secondaryGlass
              })
              .justifyContent(FlexAlign.SpaceBetween)
              // fadeUp 交错入场动画
              .translate({
                y: this.draftsAppeared ? 0 : 20
              })
              .opacity(this.draftsAppeared ? 1.0 : 0.0)
              .animation({
                duration: 350,
                delay: idx * 80,
                curve: Curve.EaseOut
              })
              .onClick(() => {
                this.loadDraft(draft)
              })
            })
          }
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .width('100%')
      }
      .padding({ left: 16, right: 16, top: 16, bottom: 8 })
    }
  }

  // ── 全部草稿 Sheet ──
  @Builder draftListSheet() {
    Column() {
      Text('全部笔记')
        .fontSize(18)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.tokens.textPrimary)
        .margin({ top: 16, bottom: 16 })

      if (this.drafts.length === 0) {
        Text('暂无笔记')
          .fontSize(14)
          .fontColor(this.tokens.textMuted)
          .margin({ top: 40 })
      } else {
        List({ space: 8 }) {
          ForEach(this.drafts, (draft: NoteListItem) => {
            ListItem() {
              Row() {
                Column() {
                  Text(draft.title)
                    .fontSize(15)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.tokens.textPrimary)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text(draft.summary)
                    .fontSize(12)
                    .fontColor(this.tokens.textMuted)
                    .maxLines(2)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .margin({ top: 4 })
                }
                .layoutWeight(1)

                Text(draft.formatDate())
                  .fontSize(11)
                  .fontColor(this.tokens.textMuted)
              }
              .width('100%')
              .padding(12)
              .borderRadius(12)
              .backgroundColor(this.tokens.secondaryGlass)
              .onClick(() => {
                this.showDraftSheet = false
                this.loadDraft(draft)
              })
            }
          })
        }
        .width('100%')
        .layoutWeight(1)
        .scrollBar(BarState.Off)
      }
    }
    .width('100%')
    .height('100%')
    .padding({ left: 16, right: 16 })
  }

  // ═══════════════════════════════════════
  // MODULE 6: 转为卡片按钮（紫→青渐变）
  // ═══════════════════════════════════════
  @Builder buildConvertButton() {
    Column() {
      Divider()
        .color('rgba(255,255,255,0.1)')
        .width('100%')

      Row({ space: 8 }) {
        Text('✨')
          .fontSize(16)
          .fontColor(this.hasContent() ? this.tokens.textPrimary : this.tokens.accentDark)
        Text('转为卡片')
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.hasContent() ? this.tokens.textPrimary : this.tokens.accentDark)
      }
      .width('100%')
      .height(52)
      .borderRadius(26)
      .justifyContent(FlexAlign.Center)
      .linearGradient({
        direction: GradientDirection.Right,
        colors: this.hasContent()
          ? (this.pressedConvert
            ? [['#67e8f9', 0.0], ['#f472b6', 0.45], ['#a78bfa', 1.0]]
            : [['#3bc4d4', 0.0], ['#c45a8a', 0.45], ['#7c5abf', 1.0]])
          : [['rgba(255,255,255,0.06)', 0.0], ['rgba(255,255,255,0.03)', 1.0]]
      })
      .shadow(
        this.hasContent() ? {
          radius: this.pressedConvert ? 24 : 14,
          color: 'rgba(103,232,249,0.3)',
          offsetY: this.pressedConvert ? 8 : 4
        } : {
          radius: 4,
          color: 'rgba(0,0,0,0.1)',
          offsetY: 1
        }
      )
      .border({
        width: this.hasContent() ? 0 : 1,
        color: 'rgba(255,255,255,0.1)'
      })
      .scale({
        x: this.pressedConvert ? 1.03 : 1.0,
        y: this.pressedConvert ? 1.03 : 1.0
      })
      .animation({ duration: 200, curve: Curve.EaseOut })
      .margin({ left: 16, right: 16, top: 8, bottom: 16 })
      .onClick(() => {
        this.handleConvert()
      })
      .onTouch((event: TouchEvent) => {
        if (event.type === TouchType.Down) {
          this.pressedConvert = true
        } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
          this.pressedConvert = false
        }
      })
    }
    .width('100%')
    .backgroundColor(this.tokens.secondaryGlass)
    .backgroundBlurStyle(BlurStyle.BACKGROUND_ULTRA_THICK, { scale: 3.0 })
  }

  // ═══════════════════════════════════════
  // MODULE 7: 导入弹窗（slideUp 动画）
  // ═══════════════════════════════════════
  @Builder buildImportDialog() {
    Column() {
      Column() {
        // 顶部指示条
        Column()
          .width(36)
          .height(4)
          .borderRadius(2)
          .backgroundColor(this.tokens.secondaryGlass)
          .margin({ bottom: 16 })

        Text('导入文档')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.tokens.primaryDark)
          .width('100%')
          .margin({ bottom: 4 })

        Text('支持以下格式')
          .fontSize(13)
          .fontColor(this.tokens.primaryLight)
          .width('100%')
          .margin({ bottom: 20 })

        // .md
        this.buildFormatOption('Markdown', '.md 文件', I.NOTE, '#c4b5fd', () => {
          this.closeImportDialog()
          this.doImport('.md')
        })

        // .txt
        this.buildFormatOption('纯文本', '.txt 文件', I.PEN, '#67e8f9', () => {
          this.closeImportDialog()
          this.doImport('.txt')
        })

        // .docx
        this.buildFormatOption('Word 文档', '.docx 文件', I.CARD, '#f472b6', () => {
          this.closeImportDialog()
          this.doImport('.docx')
        })

        // 取消
        Button('取消')
          .width('100%')
          .height(44)
          .borderRadius(DT.RADIUS_MD)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.tokens.primaryLight)
          .backgroundColor(this.tokens.secondaryGlass)
          .margin({ top: 12 })
          .onClick(() => {
            this.closeImportDialog()
          })
      }
      .width('88%')
      .padding(28)
      .borderRadius(24)
      .backgroundColor(this.tokens.secondaryGlass)
      .shadow({
        radius: 24,
        color: this.tokens.secondaryGlass,
        offsetY: -4
      })
      // slideUp 入场动画
      .translate({ y: this.importDialogVisible ? 0 : 100 })
      .opacity(this.importDialogVisible ? 1.0 : 0.0)
      .animation({ duration: 300, curve: Curve.EaseOut })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.tokens.secondaryGlass)
    .justifyContent(FlexAlign.End)
    .alignItems(HorizontalAlign.Center)
    .onClick(() => {
      this.closeImportDialog()
    })
    .opacity(this.importDialogVisible ? 1.0 : 0.0)
    .animation({ duration: 200, curve: Curve.EaseOut })
  }

  @Builder buildFormatOption(
    name: string, desc: string, icon: string, iconColor: string, onClick: () => void
  ) {
    Row({ space: 14 }) {
      // 图标容器（渐变背景）
      Column() {
        Text(icon)
          .fontFamily(I.FONT_FAMILY)
          .fontSize(20)
          .fontColor(this.tokens.textPrimary)
      }
      .width(44)
      .height(44)
      .borderRadius(12)
      .linearGradient({
        direction: GradientDirection.Bottom,
        colors: [[iconColor, 0.0], [iconColor + '99', 1.0]]
      })
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)

      Column({ space: 3 }) {
        Text(name)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.tokens.primaryDark)
        Text(desc)
          .fontSize(12)
          .fontColor(this.tokens.primaryLight)
      }
      .alignItems(HorizontalAlign.Start)

      Blank()

      // 箭头
      Text(I.ARROW_LEFT)
        .fontFamily(I.FONT_FAMILY)
        .fontSize(16)
        .fontColor(this.tokens.primaryLight)
        .rotate({ angle: 180 })
    }
    .width('100%')
    .padding(12)
    .borderRadius(DT.RADIUS_LG)
    .backgroundColor(this.tokens.secondaryGlass)
    .margin({ bottom: 10 })
    .onClick(onClick)
  }
}
