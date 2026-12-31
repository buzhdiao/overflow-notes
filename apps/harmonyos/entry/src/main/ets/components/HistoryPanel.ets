import { DiaryHistory, Revision, RevisionDifference } from '../database/DiaryHistory'
import { DiaryPalette } from '../model/DiaryPalette'

@Component
export struct HistoryPanel {
  day: string = ''
  onBack: () => void = () => {}
  onChange: (day: string) => void = () => {}
  onBusy: (busy: boolean) => void = () => {}
  @StorageProp('diaryPalette') colors: DiaryPalette = new DiaryPalette()
  @State selected: number = -1
  @State changes: RevisionDifference[] = []
  @State trash: boolean = false
  @State entries: Revision[] = []
  @State more: boolean = false
  @State message: string = ''
  @State busy: boolean = false
  private history: DiaryHistory = new DiaryHistory()

  aboutToAppear(): void {
    this.load(false)
  }

  async preview(item: Revision): Promise<void> {
    this.busy = true
    this.message = ''
    try {
      this.changes = await this.history.compare(item)
      this.selected = item.id
    } catch (_) {
      this.message = '无法比较，版本可能已过期'
    } finally {
      this.busy = false
    }
  }

  async load(append: boolean): Promise<void> {
    this.busy = true
    this.message = ''
    try {
      const next = await this.history.list(this.day, this.trash, append ? this.entries[this.entries.length - 1].id : 0)
      this.entries = append ? this.entries.concat(next) : next
      this.more = next.length === 30
    } catch (_) {
      this.message = '历史读取失败'
    } finally {
      this.busy = false
    }
  }

  async apply(item?: Revision): Promise<void> {
    if (this.busy) return
    this.onBusy(true)
    this.busy = true
    try {
      if (item) await this.history.restore(item)
      else await this.history.remove(this.day)
    } catch (_) {
      this.message = '操作失败，请检查剩余空间或版本是否过期'
      return
    } finally {
      this.onBusy(false)
      this.busy = false
    }
    this.onChange(item ? item.day : this.day)
  }

  confirm(item?: Revision): void {
    AlertDialog.show({
      title: item ? '恢复 ' + item.day + ' 的日记？' : '清空 ' + this.day + ' 的日记？',
      message: item ? '当前内容会保留为历史版本。' : '正文、分数和图片将移入回收站，保留 30 天。天气记录不受影响。',
      primaryButton: { value: '取消', action: () => {} },
      secondaryButton: { value: item ? '恢复' : '移入回收站', action: () => { this.apply(item) } }
    })
  }

  build() {
    Column({ space: 12 }) {
      Row({ space: 8 }) {
        Button('返回').onClick(this.onBack)
        Button(this.trash ? '查看当日历史' : '回收站').onClick(() => {
          this.trash = !this.trash
          this.entries = []
          this.selected = -1
          this.changes = []
          this.load(false)
        })
      }
      Text(this.trash ? '所有已删除日记' : this.day + ' · 历史版本').fontSize(20).fontColor(this.colors.ink)
      Text(this.message || '仅保留最近 30 天的版本').fontColor(this.colors.muted)
      if (!this.trash) {
        Button('清空这一天').backgroundColor('#943B38').onClick(() => { this.confirm() })
      }
      List({ space: 10 }) {
        if (!this.busy && this.entries.length === 0) {
          ListItem() { Text('暂无记录').fontColor(this.colors.muted) }
        }
        ForEach(this.entries, (item: Revision) => {
          ListItem() {
            Column({ space: 6 }) {
              Text(item.day + (item.removed ? ' · 已删除' : '')).fontColor(this.colors.ink)
              Text(new Date(item.recorded).toLocaleString()).fontColor(this.colors.muted).fontSize(13)
              Text(item.snippet).maxLines(3).fontColor(this.colors.ink)
              if (this.selected === item.id) {
                if (!this.changes.length) {
                  Text('两个版本内容相同').fontColor(this.colors.muted)
                }
                ForEach(this.changes, (part: RevisionDifference) => {
                  Text(part.label).fontColor(this.colors.accent).fontWeight(FontWeight.Bold)
                  Text('当前 · ' + (part.current || '空')).fontColor(this.colors.muted)
                  Text('恢复后 · ' + (part.previous || '空')).fontColor(this.colors.ink)
                }, (part: RevisionDifference) => part.label)
                Button('恢复此版本').backgroundColor(this.colors.accent).fontColor(this.colors.onAccent)
                  .onClick(() => { this.confirm(item) })
              } else {
                Button('查看差异').onClick(() => { this.preview(item) })
              }
            }.width('100%').padding(12).backgroundColor(this.colors.paper).borderRadius(14)
          }
        }, (item: Revision) => String(item.id))
        if (this.more) {
          ListItem() { Button('加载更多').onClick(() => { this.load(true) }) }
        }
      }.layoutWeight(1)
    }.width('100%').enabled(!this.busy)
  }
}
