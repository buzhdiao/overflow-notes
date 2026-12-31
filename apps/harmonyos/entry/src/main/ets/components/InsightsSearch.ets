import { dayKey, localDay, DIARY_SECTIONS } from '../model/Diary'
import { DiaryPalette } from '../model/DiaryPalette'
import { SearchFilter, SearchResult } from '../model/Insights'
import { InsightsStore, PAGE_SIZE } from '../database/InsightsStore'

@Component
export struct InsightsSearch {
  @StorageProp('diaryPalette') colors: DiaryPalette = new DiaryPalette()
  onSelect: (day: string) => void = () => {}
  onNote: (book: string, note: string) => void = () => {}
  @State filter: SearchFilter = new SearchFilter()
  @State advanced: boolean = false
  @State matches: SearchResult[] = []
  @State busy: boolean = false
  @State more: boolean = false
  @State message: string = ''
  private store: InsightsStore = new InsightsStore()
  private submitted: SearchFilter = new SearchFilter()

  aboutToAppear(): void {
    this.search(false)
  }

  async search(append: boolean): Promise<void> {
    if (this.busy) return
    if (!append) {
      this.message = this.filter.validate()
      if (this.message) return
      this.submitted = JSON.parse(JSON.stringify(this.filter)) as SearchFilter
      this.matches = []
      this.more = false
      this.advanced = false
    }
    this.busy = true
    this.message = ''
    try {
      const batch = await this.store.search(this.submitted, this.matches.length)
      this.matches = this.matches.concat(batch)
      this.more = batch.length === PAGE_SIZE
      if (!this.matches.length) this.message = '没有匹配的日记或笔记'
    } catch (_) {
      this.message = '查询失败，请重试'
    } finally {
      this.busy = false
    }
  }

  chooseDate(start: boolean): void {
    DatePickerDialog.show({
      start: new Date(1900, 0, 1), end: new Date(),
      selected: localDay((start ? this.filter.start : this.filter.end) || dayKey(new Date())),
      onDateAccept: (date: Date) => {
        if (start) this.filter.start = dayKey(date)
        else this.filter.end = dayKey(date)
      }
    })
  }

  @Builder
  filters() {
    Column({ space: 8 }) {
      Row({ space: 6 }) {
        Button(this.filter.start || '起始日期').layoutWeight(1).backgroundColor(this.colors.soft)
          .fontColor(this.colors.ink).fontSize(13).onClick(() => { this.chooseDate(true) })
        Button(this.filter.end || '结束日期').layoutWeight(1).backgroundColor(this.colors.soft)
          .fontColor(this.colors.ink).fontSize(13).onClick(() => { this.chooseDate(false) })
      }.width('100%')
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(['全部'].concat(DIARY_SECTIONS), (title: string, index: number) => {
          Button(title).margin(3).fontSize(13).height(32)
            .backgroundColor(this.filter.section === index - 1 ? this.colors.accent : this.colors.soft)
            .fontColor(this.filter.section === index - 1 ? this.colors.onAccent : this.colors.ink)
            .onClick(() => { this.filter.section = index - 1 })
        }, (title: string) => title)
      }
      Row({ space: 8 }) {
        TextInput({ text: this.filter.min, placeholder: '最低分' }).type(InputType.Number).maxLength(3)
          .layoutWeight(1).onChange((text: string) => { this.filter.min = text })
        TextInput({ text: this.filter.max, placeholder: '最高分' }).type(InputType.Number).maxLength(3)
          .layoutWeight(1).onChange((text: string) => { this.filter.max = text })
      }
      Row({ space: 8 }) {
        TextInput({ text: this.filter.location, placeholder: '地点' }).layoutWeight(1)
          .onChange((text: string) => { this.filter.location = text })
        TextInput({ text: this.filter.weather, placeholder: '天气' }).layoutWeight(1)
          .onChange((text: string) => { this.filter.weather = text })
      }
      Row({ space: 8 }) {
        TextInput({ text: this.filter.tag, placeholder: '完整标签' }).layoutWeight(1)
          .onChange((text: string) => { this.filter.tag = text })
        TextInput({ text: this.filter.mood, placeholder: '心情' }).layoutWeight(1)
          .onChange((text: string) => { this.filter.mood = text })
      }
      Row() {
        Text('收藏').fontSize(14).fontColor(this.colors.ink)
        Toggle({ type: ToggleType.Switch, isOn: this.filter.favorite }).selectedColor(this.colors.accent)
          .onChange((value: boolean) => { this.filter.favorite = value })
        Text('有图').fontSize(14).fontColor(this.colors.ink)
        Toggle({ type: ToggleType.Switch, isOn: this.filter.photos }).selectedColor(this.colors.accent)
          .onChange((value: boolean) => { this.filter.photos = value })
        Blank()
        Button('重置').fontColor(this.colors.ink).backgroundColor(this.colors.soft).fontSize(14)
          .onClick(() => { this.filter = new SearchFilter(); this.search(false) })
      }.width('100%')
      Text('日期按日记日期或笔记修改日筛选，其余条件只筛选日记。')
        .fontSize(12).fontColor(this.colors.muted)
      Button('应用筛选').width('100%').backgroundColor(this.colors.accent).fontColor(this.colors.onAccent)
        .onClick(() => { this.search(false) })
    }.padding(12).backgroundColor(this.colors.paper).borderRadius(16)
  }

  build() {
    Column({ space: 10 }) {
      Row({ space: 6 }) {
        TextInput({ text: this.filter.term, placeholder: '搜日记和常规笔记' }).layoutWeight(1)
          .enterKeyType(EnterKeyType.Search).onChange((text: string) => { this.filter.term = text })
          .onSubmit(() => { this.search(false) })
        Button('筛选').fontSize(14).fontColor(this.colors.ink).backgroundColor(this.colors.soft)
          .onClick(() => { this.advanced = !this.advanced })
        Button('搜索').fontSize(14).fontColor(this.colors.onAccent).backgroundColor(this.colors.accent)
          .onClick(() => { this.search(false) })
      }.enabled(!this.busy)
      if (this.message) {
        Text(this.message).fontColor(this.colors.muted).fontSize(14)
      }
      List({ space: 8 }) {
        if (this.advanced) {
          ListItem() { this.filters() }
        }
        ForEach(this.matches, (item: SearchResult) => {
          ListItem() {
            Column({ space: 5 }) {
              Text(item.day + '   ' + (item.title || '日记')).fontColor(this.colors.accent)
                .fontSize(14).fontWeight(FontWeight.Medium).maxLines(2)
              Text(item.excerpt || '查看内容').fontColor(this.colors.ink).fontSize(15).maxLines(3)
            }.alignItems(HorizontalAlign.Start).padding(14).width('100%').borderRadius(14)
              .backgroundColor(this.colors.paper).onClick(() => {
                if (item.noteId) this.onNote(item.bookId, item.noteId)
                else this.onSelect(item.day)
              })
          }
        }, (item: SearchResult) => item.day + ':' + item.noteId)
        if (this.more || this.busy) {
          ListItem() {
            Button(this.busy ? '正在查询…' : '加载更多').width('100%').fontColor(this.colors.ink)
              .backgroundColor(this.colors.soft).enabled(!this.busy).onClick(() => { this.search(true) })
          }
        }
      }.width('100%').layoutWeight(1)
    }.width('100%').height('100%')
  }
}
