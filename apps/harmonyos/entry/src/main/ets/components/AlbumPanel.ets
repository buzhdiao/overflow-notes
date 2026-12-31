import { AlbumDay, MediaStore, StorageUsage } from '../database/MediaStore'
import { DiaryPalette } from '../model/DiaryPalette'
import { DiaryImage } from './DiaryImage'
import { PhotoViewer } from './PhotoViewer'

@Component
export struct AlbumPanel {
  @StorageProp('diaryPalette') colors: DiaryPalette = new DiaryPalette()
  onBack: () => void = () => {}
  onDay: (day: string) => void = () => {}
  onBusy: (busy: boolean) => void = () => {}
  private store: MediaStore = new MediaStore()
  @State items: AlbumDay[] = []
  @State usage: StorageUsage = new StorageUsage()
  @State selected: string[] = []
  @State current: number = 0
  @State message: string = ''
  @State more: boolean = true
  @State busy: boolean = false

  aboutToAppear(): void {
    this.run('more')
  }

  async run(operation: string): Promise<void> {
    if (this.busy) return
    this.busy = true
    this.onBusy(true)
    this.message = ''
    try {
      if (operation === 'more') {
        const before = this.items.length ? this.items[this.items.length - 1].day : ''
        const next = await this.store.days(before)
        this.items = this.items.concat(next)
        this.more = next.length === 20
        if (before) return
      } else if (operation === 'cache') {
        await this.store.clearCache()
        this.message = '已清除缓存，浏览时将重新生成'
      } else if (operation === 'clean') {
        await this.store.removeOrphans()
        this.message = '已清理无引用图片'
      } else if (operation === 'check') {
        this.message = await this.store.check() ? '数据库快速检查及图片分块检查通过' : '发现数据库或图片异常，请保留现有备份'
      }
      this.usage = await this.store.usage()
    } catch (_) {
      this.message = '操作失败，请重试'
    } finally {
      this.busy = false
      this.onBusy(false)
    }
  }

  confirm(): void {
    AlertDialog.show({
      title: '清理无引用的原图？',
      message: '保留日记、历史版本与回收站引用的所有图片。其余原图删除后不可恢复。',
      primaryButton: { value: '取消', action: () => {} },
      secondaryButton: { value: '清理', action: () => { this.run('clean') } }
    })
  }

  build() {
    Column({ space: 10 }) {
      if (this.selected.length) {
        PhotoViewer({ names: this.selected, current: this.current, readOnly: true, onClose: () => { this.selected = [] } })
      } else {
        Row({ space: 14 }) {
          Button('返回').onClick(this.onBack)
          Text('相册与存储').fontSize(20).fontColor(this.colors.ink)
        }
        Text('原图 ' + this.usage.photos + ' 张 · ' + (this.usage.originalBytes / 1048576).toFixed(1) +
          ' MiB   缓存 ' + (this.usage.cacheBytes / 1048576).toFixed(1) + ' MiB').fontColor(this.colors.muted)
        Flex({ wrap: FlexWrap.Wrap }) {
          Button('检查数据库').margin(3).fontSize(13).onClick(() => { this.run('check') })
          Button('清除缓存').margin(3).fontSize(13).onClick(() => { this.run('cache') })
          Button('清理无引用图片 · ' + this.usage.orphanCount).margin(3).fontSize(13)
            .enabled(this.usage.orphanCount > 0).onClick(() => { this.confirm() })
        }
        Text(this.busy ? '正在处理…' : this.message).fontColor(this.colors.muted)
        List({ space: 12 }) {
          if (!this.items.length && !this.busy) {
            ListItem() { Text('还没有日记图片').fontColor(this.colors.muted) }
          }
          ForEach(this.items, (item: AlbumDay) => {
            ListItem() {
              Column({ space: 6 }) {
                Text(item.day + '   查看日记 ›').fontColor(this.colors.accent).onClick(() => { this.onDay(item.day) })
                Flex({ wrap: FlexWrap.Wrap }) {
                  ForEach(item.names, (name: string, index: number) => {
                    DiaryImage({ name: name }).width('33%').padding(2).onClick(() => {
                      this.current = index
                      this.selected = item.names
                    })
                  }, (name: string) => name)
                }
              }.alignItems(HorizontalAlign.Start).padding(10).backgroundColor(this.colors.paper).borderRadius(14)
            }
          }, (item: AlbumDay) => item.day)
          if (this.more) {
            ListItem() { Button('查看更多').onClick(() => { this.run('more') }) }
          }
        }.layoutWeight(1)
      }
    }.width('100%').height('100%').enabled(!this.busy)
  }
}
