import { pasteboard } from '@kit.BasicServicesKit'
import { util } from '@kit.ArkTS'
import { DiaryPalette } from '../model/DiaryPalette'
import { CardDefinition } from './CardDefinition'
import { dayKey, localDay, DIARY_ORDER } from '../model/Diary'
import { CardBack, CardItem, CardTemplate, CardLibrary, CardRule, cardGroups, standardCards, defaultCards,
  copyTemplate, saveTemplate, deleteTemplate, addCardGroup, importTemplate, checkTemplate, cardTint,
  cardFrequency, moveCard, builtInCards, selectTemplate, CARD_KINDS, CARD_LABELS } from '../model/Cards'

@Component
export struct CardManager {
  @StorageProp('diaryPalette') colors: DiaryPalette = new DiaryPalette()
  day: string = ''
  source: CardLibrary = new CardLibrary()
  @Prop current: CardTemplate
  controller: CardBack = new CardBack()
  save: (value: CardLibrary) => Promise<boolean> = async () => false
  apply: (value: CardTemplate) => Promise<boolean> = async () => false
  leave: () => void = () => {}
  @State library: CardLibrary = new CardLibrary()
  @State draft: CardTemplate = standardCards()
  @State item: CardItem = new CardItem('', '')
  @State stage: string = '目录'
  @State undo: CardTemplate[] = []
  @State exchange: string = ''
  @State date: string = ''
  @State message: string = ''
  @State deleting: string = ''
  @State discard: boolean = false
  @State dragging: number = -1
  @State dropIndex: number = -1
  @State dragShift: number = 0
  private centers: Map<string, number> = new Map<string, number>()
  private heights: Map<string, number> = new Map<string, number>()
  private viewport: number = 0
  private startScroll: number = 0
  private dragDistance: number = 0
  private dragTimer: number = -1
  private origin: string = ''
  private scroll: Scroller = new Scroller()

  aboutToAppear(): void {
    this.library = this.source
    this.date = this.day
    this.controller.close = () => { this.back() }
  }

  aboutToDisappear(): void {
    clearInterval(this.dragTimer)
    this.controller.close = () => {}
  }

  show(stage: string): void {
    this.finishDrag(false)
    this.stage = stage
    this.deleting = ''
    this.message = ''
    this.discard = false
    this.scroll.scrollEdge(Edge.Top)
  }

  back(): void {
    if (this.dragging >= 0) {
      this.finishDrag(false)
      return
    }
    if (this.stage === '目录') {
      this.leave()
    } else if (this.stage === '编辑模板') {
      if (JSON.stringify(this.draft) !== this.origin && !this.discard) {
        this.message = '未保存的模板修改将丢失。再次返回可放弃修改。'
        this.discard = true
      } else this.show('目录')
    } else if (this.stage === '日期规则' || this.stage === '导入模板') {
      this.show('目录')
    } else this.show('编辑模板')
  }

  open(template: CardTemplate, duplicate: boolean = false): void {
    const draft = copyTemplate(template)
    if (duplicate) {
      draft.id = util.generateRandomUUID()
      draft.version = 1
      draft.name = draft.name.slice(0, 56) + ' 副本'
    }
    this.draft = draft
    this.origin = JSON.stringify(draft)
    this.undo = []
    this.show('编辑模板')
  }

  replace(next: CardTemplate): void {
    if (next.items.length > 64) {
      this.message = '每个模板最多 64 张卡片'
      return
    }
    this.undo = this.undo.slice(-19).concat([this.draft])
    this.draft = next
    this.message = ''
    this.discard = false
  }

  editItem(item: CardItem): void {
    const next = copyTemplate(this.draft)
    const index = next.items.findIndex((row: CardItem) => row.id === item.id)
    if (index === -1) next.items.push(item)
    else next.items[index] = item
    try {
      checkTemplate(new CardTemplate('check', '校验', [item]))
      this.show('编辑模板')
      this.replace(next)
    } catch (_) {
      this.message = '请检查标题和默认值。评分与进度为 0 至 100，习惯为 0 或 1。'
    }
  }

  // 每行高度随标题、组合操作栏而变化。拖动期间只做平移，松手后才写入一次撤销记录。
  measureRow(id: string, top: number, height: number): void {
    if (this.dragging >= 0 || !Number.isFinite(top + height) || height <= 0) return
    this.centers.set(id, top + height / 2)
    this.heights.set(id, height)
  }

  beginDrag(index: number): void {
    if (!this.centers.has(this.draft.items[index].id)) return
    this.dragging = index
    this.dropIndex = index
    this.dragShift = 0
    this.dragDistance = 0
    if (this.viewport > 0) {
      this.startScroll = this.scroll.currentOffset().yOffset
      clearInterval(this.dragTimer)
      this.dragTimer = setInterval(() => { this.scrollDrag() }, 40)
    }
  }

  scrollDrag(): void {
    if (this.dragging < 0) return
    const from = this.centers.get(this.draft.items[this.dragging].id) ?? 0
    const y = from - this.startScroll + this.dragDistance
    if (y < 45) this.scroll.scrollBy(0, -12)
    else if (y > this.viewport - 45) this.scroll.scrollBy(0, 12)
    this.dragBy(this.dragDistance)
  }

  dragBy(distance: number): void {
    if (this.dragging < 0) return
    this.dragDistance = distance
    const scrolled = this.viewport > 0 ? this.scroll.currentOffset().yOffset - this.startScroll : 0
    this.dragShift = distance + scrolled
    const y = (this.centers.get(this.draft.items[this.dragging].id) ?? 0) + this.dragShift
    let nearest = this.dragging
    let best = Math.abs(this.dragShift)
    this.draft.items.forEach((row: CardItem, index: number) => {
      const center = this.centers.get(row.id)
      if (center !== undefined && Math.abs(center - y) < best) {
        nearest = index
        best = Math.abs(center - y)
      }
    })
    this.dropIndex = nearest
  }

  rowShift(index: number): number {
    if (this.dragging < 0) return 0
    if (index === this.dragging) return this.dragShift
    const gap = (this.heights.get(this.draft.items[this.dragging].id) ?? 0) + 10
    if (index > this.dragging && index <= this.dropIndex) return -gap
    if (index < this.dragging && index >= this.dropIndex) return gap
    return 0
  }

  finishDrag(commit: boolean): void {
    clearInterval(this.dragTimer)
    const from = this.dragging
    const to = this.dropIndex
    this.dragging = -1
    this.dropIndex = -1
    this.dragShift = 0
    if (commit && from >= 0 && to >= 0 && from !== to) this.move(from, to - from, false)
  }

  move(index: number, step: number, block: boolean): void {
    const next = copyTemplate(this.draft)
    next.items = moveCard(next.items, index, step, block)
    this.replace(next)
  }

  hide(index: number, block: boolean): void {
    const next = copyTemplate(this.draft)
    const selected = next.items[index]
    const target = !selected.hidden
    for (const row of next.items) {
      if (row.id === selected.id || (block && row.group === selected.group)) row.hidden = target
    }
    this.replace(next)
  }

  add(items: CardItem[], group: string): void {
    try {
      this.replace(addCardGroup(this.draft, items, group))
      this.show('编辑模板')
    } catch (_) {
      this.message = '超过 64 张卡片或相同 ID 类型冲突'
    }
  }

  async saveLibrary(value: CardLibrary): Promise<boolean> {
    if (!await this.save(value)) return false
    this.library = value
    return true
  }

  async commit(duplicate: boolean): Promise<void> {
    try {
      const next = copyTemplate(this.draft)
      if (duplicate) {
        next.id = util.generateRandomUUID()
        next.name = next.name.slice(0, 56) + ' 副本'
      }
      const updated = saveTemplate(this.library, next)
      if (!await this.saveLibrary(updated)) return
      this.open(updated.templates.find((row: CardTemplate) => row.id === next.id) ?? next)
      this.message = '已保存模板。已写日记仍用原版本，可点「应用到本日」切换。'
    } catch (_) {
      this.message = '请填写名称并检查默认值、卡片类型和数量。'
    }
  }

  async remove(id: string): Promise<void> {
    if (this.deleting !== id) {
      this.deleting = id
      this.message = '再次点击确认删除此模板及关联规则，已写日记不变。'
      return
    }
    if (await this.saveLibrary(deleteTemplate(this.library, id))) this.show('目录')
  }

  exportJson(): void {
    try {
      checkTemplate(this.draft)
      this.exchange = JSON.stringify(this.draft)
      this.show('导出模板')
    } catch (_) {
      this.message = '模板名称或预填内容不符合要求，无法导出'
    }
  }

  async copyJson(): Promise<void> {
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, JSON.stringify(this.draft))
      const property = data.getProperty()
      property.shareOption = pasteboard.ShareOption.LOCALDEVICE
      data.setProperty(property)
      await pasteboard.getSystemPasteboard().setData(data)
      this.message = '模板已复制到本机剪贴板'
    } catch (_) {
      this.message = '复制失败，请长按文本框全选复制'
    }
  }

  importJson(): void {
    try {
      const template = importTemplate(this.exchange)
      checkTemplate(template)
      this.open(template, this.library.templates.some((row: CardTemplate) => row.id === template.id))
      this.message = '导入预览，请检查后保存为本机模板。'
    } catch (_) {
      this.message = '请输入单个模板的 JSON，不能携带日记值或其他字段。'
    }
  }

  async rule(index: number, id: string): Promise<void> {
    const next = JSON.parse(JSON.stringify(this.library)) as CardLibrary
    if (index === 0) next.defaultId = id
    if (index === 1) next.weekday = id
    if (index === 2) next.weekend = id
    if (index === 3) next.monthEnd = id
    if (index === 4) {
      next.dates = next.dates.filter((item: CardRule) => item.day !== this.date)
      if (id) next.dates.push(new CardRule(this.date, id))
    }
    if (await this.saveLibrary(next)) this.message = '已保存日期规则'
  }

  ruleId(index: number): string {
    return [this.library.defaultId, this.library.weekday, this.library.weekend, this.library.monthEnd,
      this.library.dates.find((item: CardRule) => item.day === this.date)?.id ?? ''][index]
  }

  @Builder
  action(title: string, run: () => void, selected: boolean = false) {
    Button(title).fontSize(13).height(33).margin(3).padding({ left: 11, right: 11 })
      .fontColor(selected ? this.colors.onAccent : this.colors.ink)
      .backgroundColor(selected ? this.colors.accent : this.colors.soft).onClick(run)
  }

  @Builder
  heading(title: string) {
    Text(title).fontSize(16).fontWeight(FontWeight.Bold).fontColor(this.colors.ink)
  }

  @Builder
  rules() {
    Text('指定日期优先，其次为月末、周末或工作日、默认。只对空白日记生效。')
      .fontSize(14).fontColor(this.colors.muted)
    ForEach(['默认', '工作日 · 周一至周五', '周末', '月末', '指定日期'], (label: string, index: number) => {
      Column({ space: 8 }) {
        this.heading(label)
        if (index === 4) {
          this.action(this.date + ' ▾', () => {
            DatePickerDialog.show({ start: new Date(1900, 0, 1), end: new Date(2100, 11, 31),
              selected: localDay(this.date), onDateAccept: (date: Date) => { this.date = dayKey(date) } })
          })
        }
        Flex({ wrap: FlexWrap.Wrap }) {
          this.action(index === 0 ? '原始 PDCA' : '不指定', () => { this.rule(index, '') }, !this.ruleId(index))
          ForEach(this.library.templates, (row: CardTemplate) => {
            this.action(row.name, () => { this.rule(index, row.id) }, this.ruleId(index) === row.id)
          }, (row: CardTemplate) => row.id + this.date + ':' + this.ruleId(index))
        }
      }.width('100%').padding(12).alignItems(HorizontalAlign.Start).backgroundColor(this.colors.paper).borderRadius(14)
    }, (label: string) => label)
    ForEach(this.library.dates, (rule: CardRule) => {
      this.action(rule.day + ' · ' + selectTemplate(this.library, rule.day).name, () => { this.date = rule.day })
    }, (rule: CardRule) => rule.day + rule.id)
  }

  @Builder
  catalogue() {
    this.heading(this.day + ' · ' + this.current.name)
    Flex({ wrap: FlexWrap.Wrap }) {
      this.action('编辑本日布局', () => { this.open(this.current) }, true)
      this.action('日期规则', () => { this.show('日期规则') })
      this.action('新建模板', () => { this.open(new CardTemplate(util.generateRandomUUID(), '新模板')) })
      this.action('导入 JSON', () => { this.exchange = ''; this.show('导入模板') })
    }
    Text('隐藏只改变显示。敏感内容请使用独立隐私日记。模板库只保存在本机。')
      .fontSize(13).fontColor(this.colors.muted)
    ForEach(this.library.templates, (row: CardTemplate) => {
      Column({ space: 6 }) {
        this.heading(row.name + ' · v' + row.version + (this.library.defaultId === row.id ? ' · 默认' : ''))
        Text(row.items.filter((item: CardItem) => !item.hidden).map((item: CardItem) => item.title).join(' / ') || '空布局')
          .fontSize(14).fontColor(this.colors.muted).maxLines(3)
        Flex({ wrap: FlexWrap.Wrap }) {
          this.action('应用到本日', () => { this.apply(row) }, true)
          this.action('编辑', () => { this.open(row) })
          this.action('复制', () => { this.open(row, true) })
          this.action(this.deleting === row.id ? '确认删除' : '删除', () => { this.remove(row.id) })
        }
      }.padding(12).width('100%').alignItems(HorizontalAlign.Start).backgroundColor(this.colors.paper).borderRadius(16)
    }, (row: CardTemplate) => row.id + ':' + row.version + ':' + this.deleting)
    this.heading('从预设恢复副本')
    Flex({ wrap: FlexWrap.Wrap }) {
      ForEach(defaultCards().templates, (row: CardTemplate) => {
        this.action(row.name, () => { this.open(row, true) })
      }, (row: CardTemplate) => row.id)
    }
  }

  @Builder
  additions() {
    this.heading('添加卡片')
    Flex({ wrap: FlexWrap.Wrap }) {
      this.action('自定义卡片', () => {
        this.item = new CardItem('c-' + util.generateRandomUUID(), '')
        this.show('新建卡片')
      }, true)
      ForEach(builtInCards(DIARY_ORDER), (item: CardItem) => {
        this.action(item.title, () => { this.add([item], '') })
      }, (item: CardItem) => item.id)
    }
    this.heading('组合')
    Text('编辑卡片的「所属组合」即可创建组合。重复的卡片沿用原有内容。').fontSize(13).fontColor(this.colors.muted)
    Flex({ wrap: FlexWrap.Wrap }) {
      this.action('PDCA 四步', () => { this.add(builtInCards([0, 1, 2, 3]), 'PDCA') })
      this.action('回顾三问', () => { this.add(builtInCards([5, 6, 7]), '回顾') })
    }
    this.heading('复用其他模板的组合或卡片')
    ForEach(this.library.templates, (row: CardTemplate) => {
      Column({ space: 5 }) {
        Text(row.name).fontColor(this.colors.ink)
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(cardGroups(row), (group: string) => {
            this.action('整组 · ' + group, () => {
              this.add(row.items.filter((item: CardItem) => item.group === group), group)
            }, true)
          }, (group: string) => group)
          ForEach(row.items, (item: CardItem) => {
            this.action(item.title, () => { this.add([item], item.group || '') })
          }, (item: CardItem) => item.id)
        }
      }.width('100%').alignItems(HorizontalAlign.Start).padding(10).backgroundColor(this.colors.paper).borderRadius(14)
    }, (row: CardTemplate) => row.id)
  }

  @Builder
  itemRow(item: CardItem, index: number) {
    Column({ space: 5 }) {
      if (item.group && (index === 0 || this.draft.items[index - 1].group !== item.group)) {
        this.heading(item.group)
        Flex({ wrap: FlexWrap.Wrap }) {
          this.action('整组上移', () => { this.move(index, -1, true) })
          this.action('整组下移', () => { this.move(index, 1, true) })
          this.action(item.hidden ? '恢复整组' : '隐藏整组', () => { this.hide(index, true) })
        }
      }
      Row({ space: 8 }) {
        Text('☰').fontSize(20).width(42).height(42).textAlign(TextAlign.Center)
          .backgroundColor(this.colors.soft).borderRadius(10).fontColor(this.colors.accent)
          .accessibilityText('拖动排序 ' + item.title)
          .priorityGesture(PanGesture({ direction: PanDirection.Vertical, distance: 5 })
            .onActionStart(() => { this.beginDrag(index) })
            .onActionUpdate((event: GestureEvent) => { this.dragBy(event.offsetY) })
            .onActionEnd(() => { this.finishDrag(true) })
            .onActionCancel(() => { this.finishDrag(false) }))
        Column({ space: 3 }) {
          Text((item.icon || '') + item.title + (item.hidden ? ' · 隐藏' : ''))
            .fontColor(this.colors.ink).fontWeight(FontWeight.Medium)
          Text(CARD_LABELS[CARD_KINDS.indexOf(item.kind)] + ' · ' + cardFrequency(item))
            .fontColor(this.colors.muted).fontSize(13)
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        if (this.dragging === index) {
          Text('第 ' + (this.dropIndex + 1) + ' 位').fontColor(this.colors.accent).fontSize(13)
        }
      }.width('100%')
      Flex({ wrap: FlexWrap.Wrap }) {
        this.action('编辑', () => { this.item = item; this.show('编辑卡片') })
        this.action('↑', () => { this.move(index, -1, false) })
        this.action('↓', () => { this.move(index, 1, false) })
        this.action(item.hidden ? '恢复' : '隐藏', () => { this.hide(index, false) })
        this.action('移除', () => {
          const next = copyTemplate(this.draft)
          next.items.splice(index, 1)
          this.replace(next)
        })
      }
    }.width('100%').alignItems(HorizontalAlign.Start).backgroundColor(this.colors.paper).borderRadius(14).padding(12)
      .border({ width: 1, color: this.dragging === index ? this.colors.accent : Color.Transparent })
      .onAreaChange((_before: Area, area: Area) => { this.measureRow(item.id, Number(area.position.y), Number(area.height)) })
      .zIndex(this.dragging === index ? 1 : 0).translate({ y: this.rowShift(index) })
  }

  @Builder
  editor() {
    TextInput({ text: this.draft.name, placeholder: '模板名' }).maxLength(60)
      .onChange((value: string) => { this.draft.name = value; this.discard = false })
    Flex({ wrap: FlexWrap.Wrap }) {
      this.action('＋ 卡片或组合', () => { this.show('添加') }, true)
      this.action('预览', () => { this.show('预览') })
      this.action('导出 JSON', () => { this.exportJson() })
      if (this.undo.length) {
        this.action('撤销', () => {
          this.draft = this.undo[this.undo.length - 1]
          this.undo = this.undo.slice(0, -1)
        })
      }
    }
    Text('拖动 ☰ 或点箭头排序。移除不删除正文。保存模板会生成新版本，应用到本日只修改这一天。')
      .fontSize(13).fontColor(this.colors.muted)
    ForEach(this.draft.items, (item: CardItem, index: number) => {
      this.itemRow(item, index)
    }, (item: CardItem, index: number) => index + ':' + JSON.stringify(item))
  }

  @Builder
  preview() {
    this.heading(this.draft.name)
    ForEach(this.draft.items.filter((item: CardItem) => !item.hidden), (item: CardItem) => {
      Column({ space: 8 }) {
        Text((item.group ? item.group + ' · ' : '') + (item.icon || '') + item.title)
          .fontColor(cardTint(item.color || '', this.colors.accent, this.colors.dark)).fontWeight(FontWeight.Bold)
        if (!item.collapsed) {
          Text(item.seed || item.hint || CARD_LABELS[CARD_KINDS.indexOf(item.kind)])
            .fontColor(this.colors.muted).fontSize(14)
        }
      }.width('100%').alignItems(HorizontalAlign.Start).padding(14).backgroundColor(this.colors.paper).borderRadius(14)
    }, (item: CardItem) => item.id)
  }

  build() {
    Column({ space: 10 }) {
      Row() {
        this.action('返回', () => { this.back() })
        Blank()
        this.heading(this.stage === '目录' ? '卡片与模板' : this.stage)
      }.width('100%')
      if (this.message) {
        Text(this.message).fontColor(this.colors.accent).fontSize(14)
      }
      Scroll(this.scroll) {
        Column({ space: 10 }) {
          if (this.stage === '目录') {
            this.catalogue()
          } else if (this.stage === '日期规则') {
            this.rules()
          } else if (this.stage === '编辑模板') {
            this.editor()
          } else if (this.stage === '添加') {
            this.additions()
          } else if (this.stage === '预览') {
            this.preview()
          } else if (this.stage === '新建卡片' || this.stage === '编辑卡片') {
            CardDefinition({ source: this.item, groups: cardGroups(this.draft), add: this.stage === '新建卡片',
              done: (item: CardItem) => { this.editItem(item) } })
          } else {
            Text('仅交换模板定义和预填内容，不含日记值。长按文本框全选复制或粘贴。')
              .fontSize(14).fontColor(this.colors.muted)
            if (this.stage === '导入模板') {
              TextArea({ text: this.exchange, placeholder: '粘贴单个模板 JSON' }).constraintSize({ minHeight: 220 })
                .copyOption(CopyOptions.LocalDevice).onChange((value: string) => { this.exchange = value })
              this.action('检查并预览', () => { this.importJson() }, true)
            } else {
              this.action('复制模板 JSON', () => { this.copyJson() }, true)
              Text(this.exchange).fontSize(14).fontColor(this.colors.ink).copyOption(CopyOptions.LocalDevice)
            }
          }
        }.alignItems(HorizontalAlign.Start).width('100%').padding({ bottom: 30 })
      }.width('100%').layoutWeight(1)
        .onAreaChange((_before: Area, area: Area) => { this.viewport = Number(area.height) })
      if (this.stage === '编辑模板' || this.stage === '预览') {
        Flex({ wrap: FlexWrap.Wrap }) {
          this.action('保存模板', () => { this.commit(false) })
          this.action('另存副本', () => { this.commit(true) })
          this.action('应用到本日', () => {
            try {
              checkTemplate(this.draft)
              this.apply(this.draft)
            } catch (_) {
              this.message = '请检查模板名称、卡片格式和预填值'
            }
          }, true)
        }
      }
    }.width('100%').height('100%')
  }
}
