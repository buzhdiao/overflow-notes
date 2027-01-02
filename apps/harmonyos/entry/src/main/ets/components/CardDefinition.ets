import { CARD_WEEK, cardFrequency, toggleCardDay, CardItem, CARD_COLORS, CARD_KINDS, CARD_LABELS, cardTint, numericCard } from '../model/Cards'
import { DiaryPalette } from '../model/DiaryPalette'

@Component
export struct CardDefinition {
  @StorageProp('diaryPalette') colors: DiaryPalette = new DiaryPalette()
  source: CardItem = new CardItem('', '')
  groups: string[] = []
  add: boolean = false
  done: (item: CardItem) => void = () => {}
  @State item: CardItem = new CardItem('', '')

  aboutToAppear(): void {
    this.item = JSON.parse(JSON.stringify(this.source)) as CardItem
  }

  @Builder
  option(label: string, selected: boolean, action: () => void) {
    Button(label).fontSize(13).height(32).margin(3).padding({ left: 11, right: 11 })
      .fontColor(selected ? this.colors.onAccent : this.colors.ink)
      .backgroundColor(selected ? this.colors.accent : this.colors.soft).onClick(action)
  }

  @Builder
  label(value: string) {
    Text(value).fontSize(14).fontColor(this.colors.muted)
  }

  build() {
    Column({ space: 10 }) {
      this.label(this.add ? '卡片类型' : '类型 · ' + CARD_LABELS[CARD_KINDS.indexOf(this.item.kind)])
      if (this.add) {
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(CARD_KINDS, (kind: string, index: number) => {
            this.option(CARD_LABELS[index], this.item.kind === kind, () => {
              if (this.item.kind === kind) return
              this.item.kind = kind
              this.item.carry = ''
              this.item.seed = ''
              this.item.stats = numericCard(kind) || kind === 'habit' || kind === 'check'
            })
          }, (kind: string) => kind)
        }
      }
      Row({ space: 6 }) {
        TextInput({ text: this.item.icon, placeholder: '图标' }).width(75).maxLength(8)
          .onChange((value: string) => { this.item.icon = value })
        TextInput({ text: this.item.title, placeholder: '卡片标题' }).maxLength(60).layoutWeight(1)
          .onChange((value: string) => { this.item.title = value })
      }
      TextInput({ text: this.item.hint, placeholder: '输入提示或引导问题' })
        .onChange((value: string) => { this.item.hint = value })
      this.label('所属组合')
      TextInput({ text: this.item.group, placeholder: '输入组合名，留空表示独立卡片' })
        .onChange((value: string) => { this.item.group = value.trim() })
      if (this.groups.length) {
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(this.groups, (group: string) => {
            this.option(group, this.item.group === group, () => { this.item.group = group })
          }, (group: string) => group)
        }
      }
      if (this.item.id.startsWith('c-')) {
        if (numericCard(this.item.kind)) {
          TextInput({ text: this.item.unit, placeholder: '单位，例如 分钟' })
            .onChange((value: string) => { this.item.unit = value })
        }
        this.label('默认内容会随模板导出，请勿填入私人信息')
        TextArea({ text: this.item.seed, placeholder: this.item.kind === 'habit' ? '1 已完成，0 未完成，留空未记录' :
          this.item.kind === 'check' ? '每行一项，例如 - [ ] 阅读' : '留空表示不预填' }).constraintSize({ minHeight: 68 })
          .onChange((value: string) => { this.item.seed = value })
        this.label('昨日同一张卡片')
        Flex({ wrap: FlexWrap.Wrap }) {
          this.option('不继承', !this.item.carry, () => { this.item.carry = '' })
          this.option('复制', this.item.carry === 'copy', () => { this.item.carry = 'copy' })
          this.option('只读参考', this.item.carry === 'reference', () => { this.item.carry = 'reference' })
          if (this.item.kind === 'check') {
            this.option('仅未完成', this.item.carry === 'unfinished', () => { this.item.carry = 'unfinished' })
          }
        }
      }
      Text('每周显示 · ' + cardFrequency(this.item)).fontSize(14).fontColor(this.colors.muted)
      Row({ space: 4 }) {
        ForEach(CARD_WEEK, (label: string, index: number) => {
          Button(label).layoutWeight(1).fontSize(14).height(34).padding(0)
            .accessibilityText('周' + label)
            .fontColor(this.item.days?.includes(String(index + 1)) ? this.colors.onAccent : this.colors.ink)
            .backgroundColor(this.item.days?.includes(String(index + 1)) ? this.colors.accent : this.colors.soft)
            .onClick(() => { this.item.days = toggleCardDay(this.item.days || '', index + 1) })
        }, (label: string) => label)
      }.width('100%')
      Flex({ wrap: FlexWrap.Wrap }) {
        this.option('每天', !this.item.days || this.item.days === '1234567', () => { this.item.days = '' })
        this.option('周一至周五', this.item.days === '12345', () => { this.item.days = '12345' })
        this.option('周末', this.item.days === '67', () => { this.item.days = '67' })
      }
      Text('只影响自动套用模板的新日记。其他日期可在隐藏列表中恢复，手动应用时忽略星期。')
        .fontSize(12).fontColor(this.colors.muted)
      this.label('卡片颜色')
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(CARD_COLORS, (color: string, index: number) => {
          Button(['主题', '蓝', '绿', '橙', '紫'][index]).fontSize(13).height(32).margin(3)
            .padding({ left: 11, right: 11 }).fontColor(this.colors.onAccent)
            .backgroundColor(cardTint(color, this.colors.accent, this.colors.dark))
            .opacity((this.item.color || 'default') === color ? 1 : 0.55)
            .onClick(() => { this.item.color = color })
        }, (color: string) => color)
      }
      this.label('输入高度')
      Flex({ wrap: FlexWrap.Wrap }) {
        this.option('紧凑', this.item.height === 'compact', () => { this.item.height = 'compact' })
        this.option('标准', (this.item.height || 'normal') === 'normal', () => { this.item.height = 'normal' })
        this.option('加高', this.item.height === 'tall', () => { this.item.height = 'tall' })
      }
      Flex({ wrap: FlexWrap.Wrap }) {
        this.option(this.item.collapsed ? '默认折叠 ✓' : '默认折叠', !!this.item.collapsed,
          () => { this.item.collapsed = !this.item.collapsed })
        this.option(this.item.hidden ? '隐藏 ✓' : '隐藏', !!this.item.hidden,
          () => { this.item.hidden = !this.item.hidden })
        this.option(this.item.stats ? '参与统计 ✓' : '参与统计', !!this.item.stats,
          () => { this.item.stats = !this.item.stats })
      }
      Button('完成编辑').width('100%').fontColor(this.colors.onAccent).backgroundColor(this.colors.accent)
        .enabled(!!this.item.title.trim()).onClick(() => {
          this.item.title = this.item.title.trim()
          this.done(this.item)
        })
    }.width('100%').padding(14).alignItems(HorizontalAlign.Start).backgroundColor(this.colors.paper).borderRadius(16)
  }
}
