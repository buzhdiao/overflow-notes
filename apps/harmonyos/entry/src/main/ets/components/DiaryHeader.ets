import { dayKey, localDay } from '../model/Diary'
import { DiaryPalette } from '../model/DiaryPalette'

@Component
export struct DiaryHeader {
  @StorageProp('diaryPalette') colors: DiaryPalette = new DiaryPalette()
  @Prop heading: string
  @Prop day: string
  @Prop today: string
  @Prop status: string
  @Prop pending: boolean
  @Prop busy: boolean
  @Prop editingWeather: boolean
  @Prop listening: number
  @Prop weatherHint: string
  @Prop placeHint: string
  @Prop scheduleHint: string
  navigate: (target: string) => void = () => {}
  flush: () => void = () => {}
  editWeather: () => void = () => {}
  fetchWeather: () => void = () => {}
  stay: () => void = () => {}
  selectDay: (day: string) => void = () => {}
  pickDay: () => void = () => {}

  build() {
    Column({ space: 8 }) {
      Row() {
        Button('首页').fontSize(14).padding({ left: 10, right: 10 }).margin({ right: 8 })
          .backgroundColor(this.colors.soft).fontColor(this.colors.accent)
          .onClick(() => { this.navigate('home') })
        Column({ space: 2 }) {
          Text(this.heading + ' ▾').maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).fontSize(17).fontWeight(FontWeight.Bold).fontColor(this.colors.ink)
          Text(this.status).fontSize(12).fontColor(this.colors.muted).maxLines(2)
        }.layoutWeight(1).alignItems(HorizontalAlign.Start).accessibilityText('编辑模板 ' + this.heading)
          .onClick(() => {
            if (!this.busy && !this.editingWeather && this.listening < 0) this.navigate('cards')
          })
        if (!this.editingWeather) {
          Button('搜索').fontSize(14).padding({ left: 10, right: 10 })
            .backgroundColor(this.colors.soft).fontColor(this.colors.accent).enabled(!this.busy && this.listening < 0)
            .onClick(() => { this.navigate('search') })
          Button('设置').fontSize(14).padding({ left: 10, right: 10 }).margin({ left: 6 })
            .backgroundColor(this.colors.soft).fontColor(this.colors.accent).enabled(!this.busy && this.listening < 0)
            .onClick(() => { this.navigate('settings') })
        }
        Button('保存').fontSize(14).padding({ left: 12, right: 12 })
          .backgroundColor(this.colors.accent).fontColor(this.colors.onAccent).margin({ left: 8 })
          .enabled(!this.busy && !this.editingWeather)
          .onClick(() => { this.flush() })
      }.width('100%')
      if (this.pending) {
        Row({ space: 8 }) {
          Text('已跨日').fontColor(this.colors.ink)
          Button('继续补写').onClick(() => { this.stay() })
          Button('切到今天').onClick(() => { this.selectDay(this.today) })
        }.enabled(!this.busy && this.listening < 0 && !this.editingWeather)
      }
      Row({ space: 10 }) {
        Text(this.day + '  ▾').fontSize(18).fontWeight(FontWeight.Medium).fontColor(this.colors.ink)
          .layoutWeight(1).onClick(() => { this.pickDay() })
        Button('补写').backgroundColor(this.colors.soft).fontColor(this.colors.ink).onClick(() => { this.pickDay() })
        Button('今天').backgroundColor(this.colors.soft).fontColor(this.colors.ink)
          .onClick(() => { this.selectDay(dayKey(new Date())) })
      }.width('100%').enabled(!this.busy && this.listening < 0 && !this.editingWeather)
        .gesture(PanGesture({ direction: PanDirection.Horizontal, distance: 45 })
          .onActionEnd((event: GestureEvent) => {
            const date = localDay(this.day)
            date.setDate(date.getDate() + (event.offsetX < 0 ? 1 : -1))
            if (date.getFullYear() >= 1900) this.selectDay(dayKey(date))
          }))
      Column({ space: 4 }) {
        if (this.placeHint) {
          Text(this.placeHint).fontSize(14).fontColor(this.colors.ink)
        }
        Row({ space: 6 }) {
          Text(this.weatherHint).fontSize(14).fontColor(this.colors.accent).layoutWeight(1)
            .onClick(() => {
              if (!this.busy && this.day === dayKey(new Date())) this.fetchWeather()
            })
          Button('手动补录').fontSize(13).height(32).fontColor(this.colors.accent).backgroundColor(this.colors.soft)
            .enabled(!this.busy && this.listening < 0 && !this.editingWeather)
            .onClick(() => { this.editWeather() })
        }.width('100%')
        if (this.day === this.today) {
          Text(this.scheduleHint).fontSize(12).fontColor(this.colors.muted)
        }
      }.width('100%').alignItems(HorizontalAlign.Start)
    }.width('100%')
  }
}
