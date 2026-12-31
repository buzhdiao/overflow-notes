import { DiaryFormat, FONT_SIZES, LINE_HEIGHTS, PAPERS } from '../model/DiaryFormat'

const INK = '#193F37'
const GREEN = '#216B56'
const PAPER_NAMES: string[] = ['纯白', '米黄', '浅绿']

@Component
export struct DiaryFormatPanel {
  @State draft: DiaryFormat = new DiaryFormat()
  onApply: (value: DiaryFormat) => void = () => {}
  onCancel: () => void = () => {}

  @Builder
  option(label: string, selected: boolean, choose: () => void) {
    Button(label).fontSize(15).height(38).margin({ right: 6, bottom: 6 })
      .padding({ left: 13, right: 13 })
      .backgroundColor(selected ? GREEN : '#EAF4ED').fontColor(selected ? Color.White : GREEN)
      .onClick(() => { choose() })
  }

  build() {
    Column({ space: 12 }) {
      Text('字号与排版').fontSize(20).fontWeight(FontWeight.Bold).fontColor(INK)
      Text('记录今天的收获。\n明天，从一个小改变开始。')
        .width('100%').padding(14).borderRadius(12).fontColor(INK)
        .backgroundColor(this.draft.paper).fontSize(this.draft.size)
        .fontWeight(this.draft.bold ? FontWeight.Bold : FontWeight.Normal)
        .lineHeight(Math.round(this.draft.size * this.draft.spacing) + 'fp')
      Text('正文字号').fontColor(INK)
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(FONT_SIZES, (size: number) => {
          this.option(String(size), this.draft.size === size, () => { this.draft.size = size })
        }, (size: number) => String(size))
      }
      Text('行距').fontColor(INK)
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(LINE_HEIGHTS, (spacing: number) => {
          this.option(spacing + ' 倍', this.draft.spacing === spacing, () => { this.draft.spacing = spacing })
        }, (spacing: number) => String(spacing))
      }
      Row() {
        Text('正文加粗').fontColor(INK).layoutWeight(1)
        Toggle({ type: ToggleType.Switch, isOn: this.draft.bold }).selectedColor(GREEN)
          .onChange((value: boolean) => { this.draft.bold = value })
      }.width('100%')
      Text('纸张颜色').fontColor(INK)
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(PAPERS, (color: string, index: number) => {
          this.option(PAPER_NAMES[index], this.draft.paper === color, () => { this.draft.paper = color })
        }, (color: string) => color)
      }
      Text('应用于所有日记正文和导出的日记本').fontSize(13).fontColor('#586D63')
      Button('应用设置').width('100%').backgroundColor(GREEN).onClick(() => { this.onApply(this.draft.copy()) })
      Row() {
        Button('恢复默认').fontSize(15).backgroundColor(Color.Transparent).fontColor(GREEN)
          .onClick(() => { this.draft = new DiaryFormat() })
        Blank()
        Button('取消').fontSize(15).backgroundColor(Color.Transparent).fontColor(INK)
          .onClick(() => { this.onCancel() })
      }.width('100%')
    }.width('100%').padding(16).backgroundColor('#F8FAF8').borderRadius(18).alignItems(HorizontalAlign.Start)
  }
}
