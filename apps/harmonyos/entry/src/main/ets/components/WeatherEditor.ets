import { DiaryPalette } from '../model/DiaryPalette'
import { DailyWeather, localDay } from '../model/Diary'
import { DiaryStore } from '../database/DiaryStore'
import { clockText } from '../common/DiaryWeather'

const WEATHER_OPTIONS: string[] = ['晴', '多云', '阴', '小雨', '中雨', '大雨', '雷阵雨', '雪', '雨夹雪', '雾', '霾', '大风']

@Component
export struct WeatherEditor {
  day: string = ''
  observation: DailyWeather | null = null
  onSave: (item: DailyWeather) => void = () => {}
  onCancel: () => void = () => {}
  @StorageProp('diaryPalette') colors: DiaryPalette = new DiaryPalette()
  @State places: string[] = []
  @State choice: string = ''
  @State placeInput: string = ''
  @State timeInput: string = ''
  @State error: string = ''

  aboutToAppear(): void {
    this.choice = this.observation?.source === '手动' ? this.observation.summary : ''
    this.placeInput = this.observation?.location() || ''
    this.timeInput = this.observation ? clockText(new Date(this.observation.captured)) : '01:00'
    new DiaryStore().recentPlaces().then((places: string[]) => { this.places = places }).catch(() => { this.places = [] })
  }

  submit(): void {
    if (!/^([01]\d|2[0-3]):[0-5]\d$/.test(this.timeInput)) {
      this.error = '时间请使用 24 小时制，例如 08:30'
      return
    }
    const date = localDay(this.day)
    date.setHours(Number(this.timeInput.slice(0, 2)), Number(this.timeInput.slice(3)), 0, 0)
    const item = new DailyWeather(date, 0, 0)
    item.summary = this.choice
    item.place = this.placeInput.trim()
    item.source = '手动'
    if (item.day !== this.day || clockText(date) !== this.timeInput) {
      this.error = '该时间在本地时区不存在，请调整时间'
      return
    }
    this.onSave(item)
  }

  build() {
    Column({ space: 10 }) {
      Text(this.day + ' · 手动记录天气').fontWeight(FontWeight.Bold).fontColor(this.colors.ink)
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(WEATHER_OPTIONS, (option: string) => {
          Button(option).fontSize(14).height(34).margin(3)
            .backgroundColor(this.choice === option ? this.colors.accent : this.colors.soft)
            .fontColor(this.choice === option ? this.colors.onAccent : this.colors.accent)
            .onClick(() => { this.choice = option })
        }, (option: string) => option)
      }
      TextInput({ text: this.placeInput, placeholder: '地点（选填）' })
        .maxLength(60).onChange((value: string) => { this.placeInput = value })
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(this.places, (place: string) => {
          Button(place).fontSize(13).fontColor(this.colors.accent).backgroundColor(this.colors.soft).margin(2)
            .onClick(() => { this.placeInput = place })
        })
      }
      Row({ space: 10 }) {
        Text('当地时间').fontColor(this.colors.ink)
        TextInput({ text: this.timeInput, placeholder: '01:00' }).layoutWeight(1)
          .maxLength(5).onChange((value: string) => { this.timeInput = value })
      }
      if (this.error) {
        Text(this.error).fontColor(this.colors.ink)
      }
      Row({ space: 12 }) {
        Button('取消').fontColor(this.colors.accent).backgroundColor(this.colors.soft)
          .onClick(() => { this.onCancel() })
        Button('保存天气').backgroundColor(this.colors.accent).fontColor(this.colors.onAccent).enabled(this.choice.length > 0)
          .onClick(() => { this.submit() })
      }
    }.padding(14).borderRadius(18).backgroundColor(this.colors.paper).width('100%')
  }
}
