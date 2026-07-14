import { DesignTokens as DT } from '../common/DesignTokens'
import { ThemeTokens } from '../common/ThemeManager'
import { IconTokens as I } from '../common/IconTokens'
import { router, promptAction } from '@kit.ArkUI'
import { abilityAccessCtrl } from '@kit.AbilityKit'
import { DatabaseHelper } from '../database/DatabaseHelper'
import { Note } from '../model/NoteModel'
import { ExportHelper } from '../utils/ExportHelper'
import {
  CardRenderer,
  CARD_MODE_SCENE,
  LAYOUT_CENTERED
} from '../components/CardRenderer'

// 预览用默认场景图
const PREVIEW_SCENES: ResourceStr[] = [
  $rawfile('scenes/mountain-forest.png'),
  $rawfile('scenes/sunset-city.png'),
  $rawfile('scenes/ocean-dawn.png')
]

@Entry
@Component
struct CardPreviewPage {
  @StorageLink('themeTokens') tokens: ThemeTokens = { bg: '#1A1A2E', surface: '#2D2B48', glass: 'rgba(196,181,253,0.22)', glassBorder: 'rgba(196,181,253,0.28)', glassLight: 'rgba(196,181,253,0.08)', gradientEnd: '#3d3a5c', secondary: '#67E8F9', secondaryGlass: '#b8d4e8', secondaryLight: 'rgba(103,232,249,0.06)', textPrimary: '#F0E6FF', textMuted: '#8A82A6', primary: '#C4B5FD', primaryGlass: 'rgba(196,181,253,0.25)', primaryDark: '#6b5fa0', primaryLight: '#a89cc8',
    textSecondary: '#D0C5E8',
    accentDark: '#8b5f7a',
    secondaryBg: '#4a3f5c' }
  @State note: Note | null = null
  @State title: string = ''
  @State author: string = 'AI溢出'
  @State isLoading: boolean = true
  @State exportStatus: string = ''
  @State sceneIndex: number = 0
  private noteId: number = -1
  private db = DatabaseHelper.getInstance()

  aboutToAppear(): void {
    const params = router.getParams() as Record<string, Object>
    if (params && params['noteId']) {
      this.noteId = Number(params['noteId'])
      this.loadNote()
    }
  }

  async loadNote(): Promise<void> {
    try {
      const note = await this.db.getNote(this.noteId)
      if (note) {
        this.note = note
        this.title = note.title
      }
    } catch (e) {
      console.error('[OverflowNotes] loadNote error:', JSON.stringify(e))
    }
    this.isLoading = false
  }

  async requestPhotoPermission(): Promise<boolean> {
    try {
      const context = getContext()
      const atManager = abilityAccessCtrl.createAtManager()
      const result = await atManager.requestPermissionsFromUser(
        context,
        ['ohos.permission.WRITE_IMAGEVIDEO', 'ohos.permission.READ_IMAGEVIDEO']
      )
      return result.authResults[0] === 0
    } catch (e) {
      console.error('[CardPreview] permission request error:', JSON.stringify(e))
      return false
    }
  }

  async exportToGallery(): Promise<void> {
    const hasPermission = await this.requestPhotoPermission()
    if (!hasPermission) {
      promptAction.showToast({ message: '需要相册权限才能导出', duration: 2000 })
      return
    }

    this.exportStatus = '正在导出到相册...'
    try {
      await ExportHelper.exportToGallery('cardPreviewSnapshot', 3.0)
      this.exportStatus = ''
      promptAction.showToast({ message: '已保存到相册', duration: 2000 })
    } catch (e) {
      console.error('[CardPreview] export error:', JSON.stringify(e))
      this.exportStatus = ''
      promptAction.showToast({ message: '导出失败: ' + JSON.stringify(e), duration: 3000 })
    }
  }

  build() {
    Column() {
      this.buildHeader()

      if (this.isLoading) {
        this.buildLoading()
      } else if (!this.note) {
        this.buildError()
      } else {
        Scroll() {
          this.buildCardPreview()
        }
        .width('100%')
        .layoutWeight(1)
        .scrollBar(BarState.Off)

        this.buildBottomActions()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.tokens.bg)
  }

  @Builder
  buildHeader() {
    Row() {
      Button() {
        Text(I.ARROW_LEFT)
          .fontFamily(I.FONT_FAMILY)
          .fontSize(20)
          .fontColor(this.tokens.textMuted)
      }
      .backgroundColor(Color.Transparent)
      .onClick(() => { router.back() })

      Blank()

      Text('图文卡片预览')
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.tokens.textPrimary)
    }
    .width('100%')
    .padding({
      left: DT.SPACE_MD,
      right: DT.SPACE_MD,
      top: DT.SPACE_MD,
      bottom: DT.SPACE_SM
    })
    .border({ width: { bottom: 0.5 }, color: this.tokens.surface })
  }

  @Builder
  buildCardPreview() {
    Column() {
      // 卡片预览 — 使用 CardRenderer 统一渲染
      Column() {
        CardRenderer({
          mode: CARD_MODE_SCENE,
          sceneImage: PREVIEW_SCENES[this.sceneIndex],
          template: LAYOUT_CENTERED,
          title: this.title || '无标题',
          content: this.getSummary(),
          author: this.author,
          fontSize: 14,
          cardRatio: 3 / 4,
          snapshotId: 'cardRendererInner'
        })
      }
      .width('90%')
      .margin({ top: DT.SPACE_LG, bottom: DT.SPACE_SM })
      .id('cardPreviewSnapshot')

      // 场景切换
      Row({ space: 8 }) {
        Text('场景切换').fontSize(12).fontColor(this.tokens.textMuted)
        ForEach(PREVIEW_SCENES, (_: ResourceStr, i: number) => {
          Column()
            .width(28).height(28).borderRadius(14)
            .backgroundColor(this.sceneIndex === i ? this.tokens.secondary : this.tokens.surface)
            .border({
              width: this.sceneIndex === i ? 0 : 1,
              color: DT.BORDER_SUBTLE
            })
            .onClick(() => { this.sceneIndex = i })
        })
      }
      .width('90%')
      .margin({ bottom: DT.SPACE_SM })

      // 内容微调
      Column() {
        Text('内容微调')
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.tokens.textMuted)
          .width('100%')
          .margin({ bottom: DT.SPACE_SM })

        TextInput({ text: this.title, placeholder: '卡片标题' })
          .fontSize(15)
          .fontColor(this.tokens.textPrimary)
          .placeholderColor(this.tokens.textMuted)
          .backgroundColor(this.tokens.glass)
          .borderRadius(DT.RADIUS_SM)
          .padding(DT.SPACE_MD)
          .width('100%')
          .margin({ bottom: DT.SPACE_SM })
          .onChange((value: string) => { this.title = value })

        TextInput({ text: this.author, placeholder: '署名' })
          .fontSize(15)
          .fontColor(this.tokens.textPrimary)
          .placeholderColor(this.tokens.textMuted)
          .backgroundColor(this.tokens.glass)
          .borderRadius(DT.RADIUS_SM)
          .padding(DT.SPACE_MD)
          .width('100%')
          .onChange((value: string) => { this.author = value })
      }
      .width('90%')
      .margin({ bottom: DT.SPACE_LG })

      if (this.exportStatus) {
        Text(this.exportStatus)
          .fontSize(14)
          .fontColor(this.exportStatus.startsWith('✅') ? '#4ADE80' : this.tokens.textMuted)
          .margin({ bottom: DT.SPACE_MD })
      }
    }
    .width('100%')
  }

  @Builder
  buildBottomActions() {
    Row({ space: 12 }) {
      // 去工作室
      Button() {
        Text('去工作室定制')
          .fontSize(16)
          .fontColor(this.tokens.secondary)
          .fontWeight(FontWeight.Bold)
      }
      .height(48)
      .layoutWeight(1)
      .borderRadius(DT.RADIUS_MD)
      .backgroundColor(this.tokens.glass)
      .border({ width: 1, color: DT.BORDER_ACTIVE })
      .onClick(() => {
        router.pushUrl({
          url: 'pages/CardStudioPage',
          params: { noteId: this.noteId }
        })
      })

      // 导出到相册
      Button() {
        Text('导出到相册')
          .fontSize(16)
          .fontColor('#FFFFFF')
          .fontWeight(FontWeight.Bold)
      }
      .height(48)
      .layoutWeight(1)
      .borderRadius(DT.RADIUS_MD)
      .linearGradient({
        angle: 90,
        colors: [
          [this.tokens.secondary, 0],
          [this.tokens.secondary, 1.0]
        ]
      })
      .onClick(() => { this.exportToGallery() })
    }
    .width('100%')
    .padding({
      left: DT.SPACE_LG,
      right: DT.SPACE_LG,
      bottom: DT.SPACE_LG
    })
  }

  @Builder
  buildLoading() {
    Column() {
      LoadingProgress()
        .width(48)
        .height(48)
        .color(this.tokens.secondary)
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  buildError() {
    Column() {
      Text(I.NOTE)
        .fontFamily(I.FONT_FAMILY)
        .fontSize(64)
        .fontColor(this.tokens.textMuted)
        .opacity(0.5)
        .margin({ bottom: DT.SPACE_MD })
      Text('笔记未找到')
        .fontSize(16)
        .fontColor(this.tokens.textMuted)
      Button() {
        Text('返回')
          .fontSize(14)
          .fontColor(this.tokens.textMuted)
      }
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
  }

  private getSummary(): string {
    if (!this.note) return ''
    const plain = this.note.content.replace(/[#*`>\-\[\]()!_~]/g, '').trim()
    return plain.length > 200 ? plain.substring(0, 200) + '...' : plain
  }
}
