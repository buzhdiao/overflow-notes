/**
 * 溢出笔记 — 笔记编辑器 NoteEditorPage v2.0
 * 架构: 编排层，组合 EditorToolbar + MarkdownEditor + MarkdownPreview
 * 重构: Dex 2026-06-17 — 拆分 3 个子组件，420 行瘦身至 ~130 行
 */

import { DesignTokens as DT } from '../common/DesignTokens'
import { ThemeTokens } from '../common/ThemeManager'
import { router, promptAction } from '@kit.ArkUI'
import { DatabaseHelper } from '../database/DatabaseHelper'
import { Note } from '../model/NoteModel'
import { parseMarkdown, MdToken } from '../common/MarkdownParser'
import { EditorToolbar } from '../components/EditorToolbar'
import { MarkdownEditor } from '../components/MarkdownEditor'
import { MarkdownPreview } from '../components/MarkdownPreview'
import { IconTokens as I } from '../common/IconTokens'
import { NavBar } from '../components/NavBar'

@Entry
@Component
struct NoteEditorPage {
  @StorageLink('themeTokens') tTokens: ThemeTokens = {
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
  @State title: string = ''
  @State content: string = ''
  @State noteId: number = -1
  @State showPreview: boolean = false
  @State tokens: MdToken[] = []
  @State isModified: boolean = false
  private db = DatabaseHelper.getInstance()

  aboutToAppear(): void {
    const params = router.getParams()
    console.info('[NoteEditor] raw params:', JSON.stringify(params))
    if (params !== null && params !== undefined) {
      const p = params as Record<string, Object>
      if (p['noteId'] !== undefined && p['noteId'] !== null) {
        this.noteId = Number(p['noteId'])
        console.info('[NoteEditor] parsed noteId:', this.noteId)
        if (this.noteId > 0) {
          this.loadNote()
        }
      }
    }
  }

  async loadNote(): Promise<void> {
    try {
      const note = await this.db.getNote(this.noteId)
      if (note) {
        this.title = note.title
        this.content = note.content
        this.updatePreview()
      }
    } catch (e) {
      console.error('[OverflowNotes] loadNote error:', JSON.stringify(e))
    }
  }

  updatePreview(): void {
    this.tokens = parseMarkdown(this.content)
  }

  onContentChange(value: string): void {
    this.content = value
    this.isModified = true
    this.updatePreview()
  }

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
      this.isModified = false
    } catch (e) {
      console.error('[OverflowNotes] saveNote error:', JSON.stringify(e))
    }
  }

  async deleteNote(): Promise<void> {
    try {
      if (this.noteId > 0) {
        await this.db.deleteNote(this.noteId)
      }
    } catch (e) {
      console.error('[OverflowNotes] deleteNote error:', JSON.stringify(e))
    }
    router.back()
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      // 内容区
      Column() {
        // 导航栏
        NavBar({
          title: this.noteId > 0 ? '编辑笔记' : '新建笔记',
          showBack: true,
          onBack: () => {
            if (this.isModified) {
              this.saveNote()
            }
            router.back()
          }
        })

        // 标题
        TextInput({ text: this.title, placeholder: '笔记标题...' })
          .fontSize(22)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.tTokens.textPrimary)
          .placeholderColor(this.tTokens.textMuted)
          .backgroundColor(Color.Transparent)
          .border({ width: 0 })
          .width('100%')
          .padding({ left: DT.SPACE_LG, right: DT.SPACE_LG, top: DT.SPACE_MD })
          .onChange((value: string) => {
            this.title = value
            this.isModified = true
          })

        Divider()
          .color(this.tTokens.surface)
          .width('90%')

        // 编辑 / 预览切换
        if (this.showPreview) {
          MarkdownPreview({ tokens: this.tokens })
        } else {
          MarkdownEditor({
            content: $content,
            onChange: (value: string) => {
              this.onContentChange(value)
            }
          })
        }
      }
      .width('100%')
      .height('100%')
      .padding({ bottom: 160 })
      .backgroundColor(this.tTokens.surface)

      // 底部栏（固定在底部）
      this.buildBottomBar()
    }
    .width('100%')
    .height('100%')
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    .backgroundColor(this.tTokens.surface)
  }

  @Builder
  buildBottomBar() {
    Column() {
      // 第一行：保存操作
      Row() {
        if (this.noteId > 0) {
          Text('删除')
            .fontSize(14)
            .fontColor(DT.ACCENT_DANGER)
            .onClick(() => {
              AlertDialog.show({
                title: '确认删除',
                message: '删除后无法恢复',
                primaryButton: {
                  value: '取消',
                  action: () => {}
                },
                secondaryButton: {
                  value: '删除',
                  fontColor: '#FF6B6B',
                  action: () => { this.deleteNote() }
                }
              })
            })
        }

        Blank()

        Button() {
          Text('保存')
            .fontSize(14)
            .fontColor('#FFFFFF')
        }
        .height(36)
        .padding({ left: 16, right: 16 })
        .borderRadius(DT.RADIUS_SM)
        .backgroundColor(this.tTokens.gradientEnd)
        .onClick(() => {
          this.saveNote()
          promptAction.showToast({ message: '已保存', duration: 1500 })
        })

        Blank().width(8)

        Button() {
          Text('保存并返回')
            .fontSize(14)
            .fontColor('#FFFFFF')
        }
        .height(36)
        .padding({ left: 16, right: 16 })
        .borderRadius(DT.RADIUS_SM)
        .backgroundColor(this.tTokens.secondary)
        .onClick(async () => {
          await this.saveNote()
          router.back()
        })
      }
      .width('100%')

      // 第二行：转为卡片
      Row() {
        Text('✨ 转为卡片')
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor('#FFFFFF')
      }
      .width('100%')
      .height(44)
      .justifyContent(FlexAlign.Center)
      .borderRadius(DT.RADIUS_MD)
      .linearGradient({
        direction: GradientDirection.Right,
        colors: [['#3bc4d4', 0.0], ['#c45a8a', 0.5], ['#a78bfa', 1.0]]
      })
      .margin({ top: 8 })
      .onClick(async () => {
        await this.saveNote()
        router.pushUrl({
          url: 'pages/CardStudioPage',
          params: { noteId: this.noteId }
        })
      })
    }
    .width('100%')
    .padding({ left: DT.SPACE_LG, right: DT.SPACE_LG, top: DT.SPACE_MD, bottom: DT.SPACE_LG })
    .backgroundColor(this.tTokens.surface)
  }
}
