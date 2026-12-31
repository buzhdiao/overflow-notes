import { DiaryPalette } from '../model/DiaryPalette'

const MOODS: string[] = ['😊 开心', '😌 平静', '😴 疲惫', '😟 焦虑', '😞 低落', '😠 生气']

@Component
export struct DiaryMeta {
  @StorageProp('diaryPalette') colors: DiaryPalette = new DiaryPalette()
  @Prop mood: string
  @Prop tags: string[]
  @Prop favorite: boolean
  @Prop words: number
  @State editing: boolean = false
  @State input: string = ''
  onEditorFocus: (value: boolean) => void = () => {}
  onMood: (value: string) => void = () => {}
  onTags: (tags: string[]) => void = () => {}
  onFavorite: () => void = () => {}

  aboutToAppear(): void {
    this.input = this.tags.join('，')
  }

  build() {
    Column({ space: 6 }) {
      Row({ space: 6 }) {
        Button(this.mood || '＋ 心情').height(32).fontSize(13).fontColor(this.colors.accent)
          .backgroundColor(this.colors.soft).onClick(() => { this.editing = !this.editing })
        Text(this.tags.length ? '#' + this.tags.join('  #') : '＋ 标签').fontColor(this.colors.accent)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
          .onClick(() => { this.editing = !this.editing })
        Text(this.words + ' 字').fontSize(13).fontColor(this.colors.muted)
        Text(this.favorite ? '★' : '☆').fontSize(26).fontColor(this.colors.accent)
          .accessibilityText(this.favorite ? '取消收藏' : '收藏日记').onClick(this.onFavorite)
      }.width('100%')
      if (this.editing) {
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(MOODS, (mood: string) => {
            Button(mood).fontSize(13).margin(3).padding({ left: 10, right: 10 })
              .backgroundColor(this.mood === mood ? this.colors.accent : this.colors.soft)
              .fontColor(this.mood === mood ? this.colors.onAccent : this.colors.accent)
              .onClick(() => { this.onMood(this.mood === mood ? '' : mood) })
          })
        }
        TextInput({ text: this.input, placeholder: '工作，生活，学习（逗号分隔）' })
          .onFocus(() => { this.onEditorFocus(true) }).onBlur(() => { this.onEditorFocus(false) })
          .onChange((value: string) => {
            this.input = value
            const tags = new Set<string>()
            for (const tag of value.split(/[,，、]/)) {
              if (tag.trim()) tags.add(tag.trim())
            }
            this.onTags(Array.from(tags))
          })
      }
    }.width('100%')
  }
}
