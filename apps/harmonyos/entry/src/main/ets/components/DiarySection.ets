import { DiaryPalette } from '../model/DiaryPalette'
import { DiaryFormat } from '../model/DiaryFormat'
import { DIARY_SECTIONS, JOURNAL_INDEX } from '../model/Diary'
import { clockText } from '../common/DiaryWeather'
import { DiaryImage } from './DiaryImage'
import { Checklist } from './Checklist'

@Component
export struct DiarySection {
  @StorageProp('diaryPalette') colors: DiaryPalette = new DiaryPalette()
  cardTitle: string = ''
  cardHeight: string = 'normal'
  cardTint: string = ''
  day: string = ''
  index: number = 0
  @Prop text: string
  @Prop plan: string
  @Prop improve: string
  @Prop photos: string[]
  @Prop manualPlan: boolean
  @Prop hint: string
  @Prop collapsed: boolean
  @Prop listening: number
  @Prop finishing: boolean
  @Prop preview: string
  format: DiaryFormat = new DiaryFormat()
  toggle: () => void = () => {}
  addPhotos: (index: number) => void = () => {}
  onPhoto: (name: string) => void = () => {}
  dictate: (index: number) => void = () => {}
  cancelSpeech: () => void = () => {}
  onEditorFocus: (focused: boolean) => void = () => {}
  change: (index: number, text: string) => void = () => {}

  build() {
    Column() { this.section(this.index) }.width('100%')
  }

  @Builder
  attachments(index: number) {
    Flex({ wrap: FlexWrap.Wrap }) {
      ForEach(this.photos.filter((name: string) => name.startsWith(index + '_')), (name: string) => {
        DiaryImage({ name: name }).width('33%').padding(3).enabled(this.listening < 0)
          .onClick(() => { this.onPhoto(name) })
      }, (name: string) => name)
    }.width('100%')
  }

  @Builder
  section(index: number) {
    Column({ space: 6 }) {
      Row({ space: 6 }) {
        Text((this.collapsed ? '▸ ' : '▾ ') + (this.cardTitle || DIARY_SECTIONS[index]))
          .fontSize(16).fontWeight(FontWeight.Bold).fontColor(this.cardTint || this.colors.accent).layoutWeight(1)
          .onClick(() => {
            if (this.listening < 0) this.toggle()
          })
        if (index === JOURNAL_INDEX) {
          Button('时间').fontSize(13).height(34).padding({ left: 8, right: 8 })
            .fontColor(this.colors.accent).backgroundColor(this.colors.soft).onClick(() => {
              const stamp = clockText(new Date())
              this.change(index, (this.text ? this.text + '\n' : '') + stamp + '  ')
            })
        }
        Button('＋ 图片').fontSize(14).height(34).fontColor(this.colors.accent).backgroundColor(this.colors.soft)
          .enabled(this.listening < 0).onClick(() => { this.addPhotos(index) })
        Button(this.listening === index ? (this.finishing ? '转写中' : '结束') : '语音输入')
          .fontSize(14).height(34).fontColor(this.listening === index ? this.colors.onAccent : this.colors.accent)
          .backgroundColor(this.listening === index ? this.colors.accent : this.colors.soft)
          .enabled(!this.finishing && (this.listening < 0 || this.listening === index))
          .onClick(() => { this.dictate(index) })
      }.width('100%')
      if (!this.collapsed) {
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
    if (index === 0 && !this.manualPlan && this.plan.length > 0) {
      Text('来自前一天的改进或延期事项，编辑后独立保存').fontSize(13).fontColor(this.colors.muted)
    }
    TextArea({ text: this.text, placeholder: this.hint })
      .width('100%').constraintSize({ minHeight: this.cardHeight === 'compact' ? 40 : this.cardHeight === 'tall' ? 180 : 88, maxHeight: '440vp' })
      .onFocus(() => { this.onEditorFocus(true) }).onBlur(() => { this.onEditorFocus(false) })
      .padding(0).backgroundColor(Color.Transparent)
      .fontSize(this.format.size).fontColor(this.colors.ink).placeholderColor(this.colors.muted)
      .lineHeight(Math.round(this.format.size * this.format.spacing) + 'fp')
      .fontWeight(this.format.bold ? FontWeight.Bold : FontWeight.Normal)
      .onChange((value: string) => { this.change(index, value) })
    if (index < JOURNAL_INDEX) {
      Checklist({ onEditorFocus: this.onEditorFocus, day: this.day, index: index, plan: this.plan, improve: this.improve,
        change: (field: number, text: string) => { this.change(field, text) } })
    }
    if (this.photos.length > 0) {
      this.attachments(index)
    }
  }
}
