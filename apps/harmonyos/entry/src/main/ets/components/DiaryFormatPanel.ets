import { DiaryFormat, FONT_SIZES, LINE_HEIGHTS, PAPERS } from '../model/DiaryFormat'

import { DiaryPalette } from '../model/DiaryPalette'
import { ThemeConfig, ThemeManager, THEMES } from '../common/ThemeManager'

const MODES: string[] = ['跟随系统', '浅色', '深色']
const PAPER_NAMES: string[] = ['纯白', '米黄', '浅绿']

@Component
export struct DiaryFormatPanel {
  @State draft: DiaryFormat = new DiaryFormat()
  @StorageProp('diaryPalette') colors: DiaryPalette = new DiaryPalette()
  @State theme: number = ThemeManager.getIndex()
  @State mode: number = 0

  aboutToAppear(): void {
    this.mode = this.colors.mode
  }

  onApply: (value: DiaryFormat, mode: number, theme: number) => void = () => {}
  onCancel: () => void = () => {}

  @Builder
  option(label: string, selected: boolean, choose: () => void) {
    Button(label).fontSize(15).height(38).margin({ right: 6, bottom: 6 })
      .padding({ left: 13, right: 13 })
      .backgroundColor(selected ? this.colors.accent : this.colors.soft).fontColor(selected ? this.colors.onAccent : this.colors.accent)
      .onClick(() => { choose() })
  }

  build() {
    Column({ space: 12 }) {
      Text('字号与排版').fontSize(20).fontWeight(FontWeight.Bold).fontColor(this.colors.ink)
      Text('记录今天的收获。\n明天，从一个小改变开始。')
        .width('100%').padding(14).borderRadius(12).fontColor('#193F37')
        .backgroundColor(this.draft.paper).fontSize(this.draft.size)
        .fontWeight(this.draft.bold ? FontWeight.Bold : FontWeight.Normal)
        .lineHeight(Math.round(this.draft.size * this.draft.spacing) + 'fp')
      Text('正文字号').fontColor(this.colors.ink)
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(FONT_SIZES, (size: number) => {
          this.option(String(size), this.draft.size === size, () => { this.draft.size = size })
        }, (size: number) => String(size))
      }
      Text('行距').fontColor(this.colors.ink)
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(LINE_HEIGHTS, (spacing: number) => {
          this.option(spacing + ' 倍', this.draft.spacing === spacing, () => { this.draft.spacing = spacing })
        }, (spacing: number) => String(spacing))
      }
      Row() {
        Text('正文加粗').fontColor(this.colors.ink).layoutWeight(1)
        Toggle({ type: ToggleType.Switch, isOn: this.draft.bold }).selectedColor(this.colors.accent)
          .onChange((value: boolean) => { this.draft.bold = value })
      }.width('100%')
      Text('纸张颜色').fontColor(this.colors.ink)
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(PAPERS, (color: string, index: number) => {
          this.option(PAPER_NAMES[index], this.draft.paper === color, () => { this.draft.paper = color })
        }, (color: string) => color)
      }
      Text('应用于所有日记正文和导出的日记本').fontSize(13).fontColor(this.colors.muted)
      Text('外观').fontColor(this.colors.ink)
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(MODES, (label: string, index: number) => {
          this.option(label, this.mode === index, () => { this.mode = index })
        })
      }
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(THEMES, (theme: ThemeConfig, index: number) => {
          Row({ space: 4 }) {
            Circle().width(14).height(14).fill(theme.primary)
            Text(theme.name).fontSize(14).fontColor(this.theme === index ? this.colors.onAccent : this.colors.ink)
          }.padding(10).borderRadius(18).margin(3).backgroundColor(this.theme === index ? this.colors.accent : this.colors.soft)
            .onClick(() => { this.theme = index })
        })
      }
      Button('应用设置').fontColor(this.colors.onAccent).width('100%').backgroundColor(this.colors.accent).onClick(() => { this.onApply(this.draft.copy(), this.mode, this.theme) })
      Row() {
        Button('恢复默认').fontSize(15).backgroundColor(Color.Transparent).fontColor(this.colors.accent)
          .onClick(() => { this.draft = new DiaryFormat(); this.mode = 0; this.theme = 0 })
        Blank()
        Button('取消').fontSize(15).backgroundColor(Color.Transparent).fontColor(this.colors.ink)
          .onClick(() => { this.onCancel() })
      }.width('100%')
    }.width('100%').padding(16).backgroundColor(this.colors.paper).borderRadius(18).alignItems(HorizontalAlign.Start)
  }
}
