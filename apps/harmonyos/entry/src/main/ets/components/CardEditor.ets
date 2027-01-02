import { DiaryImage } from './DiaryImage'
import { CardItem, cardTint, numericCard } from '../model/Cards'
import { DiaryFormat } from '../model/DiaryFormat'
import { DiaryPalette } from '../model/DiaryPalette'
import { tasks, toggleTask, appendTask, PlanItem } from '../model/Tasks'
import { clockText } from '../common/DiaryWeather'

@Component
export struct CardEditor {
  @StorageProp('diaryPalette') colors: DiaryPalette = new DiaryPalette()
  item: CardItem = new CardItem('', '')
  format: DiaryFormat = new DiaryFormat()
  @Prop photos: string[]
  addPhotos: () => void = () => {}
  onPhoto: (name: string) => void = () => {}
  @Prop @Watch('syncText') text: string
  @Prop collapsed: boolean
  @Prop listening: boolean
  @Prop speaking: boolean
  @Prop preview: string
  reference: string = ''
  toggle: () => void = () => {}
  dictate: () => void = () => {}
  focus: (active: boolean) => void = () => {}
  change: (text: string) => boolean = () => false
  @State task: string = ''
  @State raw: string = ''
  @State warning: string = ''

  aboutToAppear(): void {
    this.raw = this.text
  }

  syncText(): void {
    if (numericCard(this.item.kind)) this.raw = this.text
    this.warning = ''
  }

  accent(): string {
    return cardTint(this.item.color ?? '', this.colors.accent, this.colors.dark)
  }

  submit(): void {
    const next = appendTask(this.text, this.task)
    if (next !== this.text && this.change(next)) this.task = ''
  }

  number(value: string): void {
    this.raw = value
    this.warning = ''
    if (value && (!/^-?\d+(\.\d+)?$/.test(value) || !Number.isFinite(Number(value)) ||
      (this.item.kind !== 'number' && (Number(value) < 0 || Number(value) > 100)))) {
      this.warning = this.item.kind === 'number' ? '请填写十进制数字，当前输入未保存' : '请填写 0 到 100，当前输入未保存'
      return
    }
    if (!this.change(value)) this.raw = this.text
  }

  @Builder
  chip(label: string, value: string) {
    Button(label).fontSize(14).height(34).margin(3).padding({ left: 12, right: 12 })
      .backgroundColor(this.text === value ? this.accent() : this.colors.soft)
      .fontColor(this.text === value ? this.colors.onAccent : this.colors.ink)
      .onClick(() => { this.change(this.text === value ? '' : value) })
  }

  @Builder
  numeric() {
    Row({ space: 8 }) {
      TextInput({ text: this.raw, placeholder: this.item.hint || (this.item.kind === 'number' ? '填写数值' : '0 至 100') })
        .fontColor(this.colors.ink).backgroundColor(this.colors.soft).layoutWeight(1)
        .onChange((value: string) => { this.number(value) })
        .onFocus(() => { this.focus(true) }).onBlur(() => { this.focus(false) })
      if (this.item.unit) {
        Text(this.item.unit).fontColor(this.colors.muted).fontSize(14).maxLines(1).constraintSize({ maxWidth: '35%' })
      }
    }
    if (this.warning) {
      Text(this.warning).fontColor(this.colors.muted).fontSize(13)
    }
    if (this.item.kind !== 'number') {
      Slider({ value: Number(this.text), min: 0, max: 100, step: 1 })
        .selectedColor(this.accent()).onChange((value: number) => { this.number(String(value)) })
    }
  }

  @Builder
  checklist() {
    ForEach(tasks(this.text), (item: PlanItem) => {
      Row({ space: 6 }) {
        Checkbox().select(item.done).selectedColor(this.accent()).onChange((checked: boolean) => {
          if (item.done !== checked) this.change(toggleTask(this.text, item.line))
        })
        Text(item.text).fontSize(this.format.size).fontColor(this.colors.ink).layoutWeight(1)
          .decoration({ type: item.done ? TextDecorationType.LineThrough : TextDecorationType.None })
      }.width('100%')
    }, (item: PlanItem) => item.line + ':' + item.raw)
    Row({ space: 6 }) {
      TextInput({ text: this.task, placeholder: '新增待办' }).layoutWeight(1)
        .onFocus(() => { this.focus(true) }).onBlur(() => { this.focus(false) })
        .onChange((text: string) => { this.task = text }).onSubmit(() => { this.submit() })
      Button('添加').height(34).fontSize(14).fontColor(this.colors.ink).backgroundColor(this.colors.soft)
        .onClick(() => { this.submit() })
    }
  }

  @Builder
  body() {
    if (this.item.carry === 'reference' && this.reference) {
      Text('昨日参考  ' + this.reference).fontSize(14).fontColor(this.colors.muted).copyOption(CopyOptions.LocalDevice)
    }
    if (numericCard(this.item.kind)) {
      this.numeric()
    } else if (this.item.kind === 'habit') {
      Row() {
        this.chip('已完成', '1')
        this.chip('未完成', '0')
        Text('再次点选可清空').fontColor(this.colors.muted).fontSize(12)
      }
    } else {
      if (this.item.kind === 'mood') {
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(['开心', '平静', '疲惫', '焦虑', '低落', '生气'], (mood: string) => {
            this.chip(mood, mood)
          }, (mood: string) => mood)
        }
      } else if (this.item.kind === 'check') {
        this.checklist()
      } else if (this.item.kind === 'time') {
        Button('填入当前时间').fontSize(13).fontColor(this.accent()).backgroundColor(this.colors.soft)
          .onClick(() => { this.change(clockText(new Date())) })
      } else if (this.item.kind === 'table') {
        Button('追加一行').fontSize(13).fontColor(this.accent()).backgroundColor(this.colors.soft)
          .onClick(() => { this.change(this.text + (this.text ? '\n' : '') + '|   |   |') })
      }
      if (this.speaking) {
        Text(this.preview).fontColor(this.accent()).fontSize(13)
      }
      TextArea({ text: this.text, placeholder: this.item.hint || (this.item.kind === 'photo' ? '为图片加一段说明' : this.item.kind === 'link' ? '粘贴链接或说明' : '写点什么…') })
        .width('100%').padding(0).backgroundColor(Color.Transparent).placeholderColor(this.colors.muted)
        .constraintSize({ minHeight: this.item.height === 'compact' ? 40 : this.item.height === 'tall' ? 180 : 88,
          maxHeight: 440 }).fontColor(this.colors.ink).fontSize(this.format.size)
        .fontWeight(this.format.bold ? FontWeight.Bold : FontWeight.Normal)
        .lineHeight(Math.round(this.format.size * this.format.spacing) + 'fp')
        .onFocus(() => { this.focus(true) }).onBlur(() => { this.focus(false) })
        .onChange((value: string) => { this.warning = this.change(value) ? '' : '本次修改未保存，请检查长度' })
      if (this.warning) {
        Text(this.warning).fontColor(this.colors.muted).fontSize(13)
      }
    }
  }

  build() {
    Column({ space: 8 }) {
      Row({ space: 6 }) {
        Text((this.collapsed ? '▸ ' : '▾ ') + (this.item.icon || '') + this.item.title).fontSize(16)
          .fontWeight(FontWeight.Bold).fontColor(this.accent()).layoutWeight(1).onClick(this.toggle)
        Button('＋ 图片').fontSize(13).height(34).padding({ left: 10, right: 10 })
          .fontColor(this.accent()).backgroundColor(this.colors.soft).enabled(!this.listening).onClick(this.addPhotos)
        if (!numericCard(this.item.kind) && this.item.kind !== 'habit') {
          Button(this.speaking ? '结束' : '语音输入').fontSize(14).height(34)
            .fontColor(this.accent()).backgroundColor(this.colors.soft)
            .enabled(!this.listening || this.speaking).onClick(this.dictate)
        }
      }.width('100%')
      if (!this.collapsed) {
        this.body()
        if (this.photos.length) {
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(this.photos, (name: string) => {
              DiaryImage({ name: name }).width('33%').enabled(!this.listening).padding(3)
                .onClick(() => { this.onPhoto(name) })
            }, (name: string) => name)
          }.width('100%')
        }
      }
    }.width('100%').padding(14).alignItems(HorizontalAlign.Start)
      .backgroundColor(this.colors.dark ? this.colors.paper : this.format.paper).borderRadius(18)
  }
}
