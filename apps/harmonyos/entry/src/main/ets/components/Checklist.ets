import { DiaryPalette } from '../model/DiaryPalette'
import { localDay, dayKey } from '../model/Diary'
import { shiftDays } from '../model/Insights'
import { PlanItem, TaskStats, tasks, appendTask, changeTask, carryTasks, goalChoices } from '../model/Tasks'
import { InsightsStore } from '../database/InsightsStore'

@Component
export struct TaskProgress {
  @StorageProp('diaryPalette') colors: DiaryPalette = new DiaryPalette()
  @Prop @Watch('refresh') plan: string
  @State stats: TaskStats = new TaskStats()

  aboutToAppear(): void {
    this.refresh()
  }

  refresh(): void {
    this.stats = new TaskStats(this.plan)
  }

  build() {
    Column({ space: 5 }) {
      if (this.stats.total()) {
        Row() {
          Text('计划完成率 ' + this.stats.rate()).fontColor(this.colors.accent).fontSize(14)
          Blank()
          Text('完成 ' + this.stats.done + '  未完成 ' + (this.stats.total() - this.stats.done))
            .fontColor(this.colors.muted).fontSize(13)
        }.width('100%')
        Progress({ value: this.stats.done, total: this.stats.total() }).width('100%')
          .backgroundColor(this.colors.soft).color(this.colors.accent)
      }
    }.width('100%')
  }
}

@Component
export struct Checklist {
  @StorageProp('diaryPalette') colors: DiaryPalette = new DiaryPalette()
  @Prop plan: string
  @Prop improve: string
  day: string = ''
  parentDay: string = ''
  onEditorFocus: (active: boolean) => void = () => {}
  kind: string = 'day'
  index: number = 0
  change: (index: number, text: string) => void = () => {}
  @State input: string = ''
  @State reason: string = ''
  @State dropping: string = ''
  @State choices: PlanItem[] = []
  @State message: string = ''
  @State draftError: boolean = false
  private store: InsightsStore = new InsightsStore()
  private active: boolean = false
  private focused: boolean = false
  private revision: number = 0
  private request: number = 0

  aboutToAppear(): void {
    this.active = true
    if (this.index === 0) this.restore()
  }

  focus(value: boolean): void {
    if (this.focused === value) return
    this.focused = value
    this.onEditorFocus(value)
  }

  aboutToDisappear(): void {
    this.active = false
    this.focus(false)
  }

  scope(): string {
    return this.kind + ':' + this.day
  }

  async restore(): Promise<void> {
    try {
      const draft = await this.store.draft(this.scope())
      if (this.active && this.revision === 0) this.input = draft
    } catch (_) {
      if (this.active) this.message = '读取草稿失败'
    }
  }

  async typeTask(text: string): Promise<void> {
    this.input = text
    const version = ++this.revision
    const ok = await this.store.saveDraft(this.scope(), text)
    if (this.active && version === this.revision) this.draftError = !ok
  }

  submit(): void {
    const updated = appendTask(this.plan, this.input)
    if (updated === this.plan) return
    this.change(0, updated)
    this.typeTask('')
  }

  async choose(delayed: boolean): Promise<void> {
    const version = ++this.request
    this.message = ''
    this.choices = []
    try {
      const source = await this.store.sourcePlan(this.kind, this.parentDay || this.day, delayed)
      if (!this.active || version !== this.request) return
      this.choices = goalChoices(source)
      if (!this.choices.length) this.message = delayed ? '当天没有延期转入的事项' : '上级计划暂无待办目标'
    } catch (_) {
      if (this.active && version === this.request) this.message = '读取失败，请重试'
    }
  }

  defer(item: PlanItem): void {
    const first = localDay(shiftDays(this.day, 1))
    this.focus(true)
    DatePickerDialog.show({
      onCancel: () => { this.focus(false) },
      start: first, selected: first, end: new Date(2100, 11, 31),
      onDateAccept: (date: Date) => {
        this.focus(false)
        if (!this.active || dayKey(date) <= this.day) return
        this.change(0, changeTask(this.plan, item, '>', dayKey(date)))
      }
    })
  }

  taskKey(item: PlanItem): string {
    return item.line + ':' + item.raw
  }

  @Builder
  editor() {
    Row({ space: 8 }) {
      TextInput({ text: this.input, placeholder: this.kind === 'day' ? '添加一项计划' : '添加本期目标' })
        .layoutWeight(1).enterKeyType(EnterKeyType.Done)
        .onFocus(() => { this.focus(true) }).onBlur(() => { this.focus(false) })
        .onChange((value: string) => { this.typeTask(value) }).onSubmit(() => { this.submit() })
      Button('添加').fontColor(this.colors.accent).backgroundColor(this.colors.soft)
        .enabled(appendTask(this.plan, this.input) !== this.plan).onClick(() => { this.submit() })
    }
    if (this.draftError) {
      Text('草稿未保存，点击重试').fontColor(this.colors.accent).fontSize(13)
        .onClick(() => { this.typeTask(this.input) })
    }
    if (this.kind !== 'year') {
      Row({ space: 12 }) {
        Text(this.kind === 'day' ? '选择周目标' : this.kind === 'week' ? '选择月目标' : '选择年目标')
          .fontSize(14).fontColor(this.colors.accent).onClick(() => { this.choose(false) })
        if (this.kind === 'day') {
          Text('查看延期转入').fontSize(14).fontColor(this.colors.accent).onClick(() => { this.choose(true) })
        }
        if (this.choices.length || this.message) {
          Text('收起').fontColor(this.colors.muted).fontSize(13)
            .onClick(() => { this.choices = []; this.message = '' })
        }
      }.padding({ top: 6, bottom: 6 })
      if (this.message) {
        Text(this.message).fontColor(this.colors.muted).fontSize(13)
      }
      ForEach(this.choices, (item: PlanItem) => {
        Row() {
          Text(item.text + item.detail()).layoutWeight(1).fontColor(this.colors.ink).fontSize(14)
          Button(appendTask(this.plan, item.text) === this.plan ? '已加入' : '加入计划')
            .backgroundColor(this.colors.soft).fontColor(this.colors.accent).fontSize(13)
            .enabled(appendTask(this.plan, item.text) !== this.plan)
            .onClick(() => { this.change(0, appendTask(this.plan, item.text, item.count)) })
        }.width('100%')
      }, (item: PlanItem) => this.taskKey(item))
    }
  }

  @Builder
  controls(item: PlanItem) {
    if (item.state === ' ') {
      if (this.kind === 'day') {
        Button('延期').fontSize(13).fontColor(this.colors.accent).backgroundColor(this.colors.soft)
          .onClick(() => { this.defer(item) })
      }
      Button('放弃').fontSize(13).fontColor(this.colors.muted).backgroundColor(this.colors.soft)
        .onClick(() => { this.dropping = this.taskKey(item); this.reason = '' })
    } else if (!item.done) {
      Button('恢复待办').fontSize(13).fontColor(this.colors.accent).backgroundColor(this.colors.soft)
        .onClick(() => { this.change(0, changeTask(this.plan, item, ' ')) })
    }
  }

  @Builder
  row(item: PlanItem) {
    Row({ space: 4 }) {
      if (this.index < 2 && (item.done || item.state === ' ')) {
        Checkbox().select(item.done).selectedColor(this.colors.accent)
          .onChange((checked: boolean) => {
            if (checked !== item.done) this.change(0, changeTask(this.plan, item, checked ? 'x' : ' '))
          })
      }
      Text(item.text + item.detail()).layoutWeight(1).fontColor(this.colors.ink)
        .decoration({ type: item.done ? TextDecorationType.LineThrough : TextDecorationType.None })
      if (this.index === 0) {
        this.controls(item)
      }
    }.width('100%')
    if (this.index === 3) {
      Row({ space: 6 }) {
        if (item.state === ' ' && appendTask(this.improve, item.text) === this.improve) {
          Text('已结转到改进').fontSize(13).fontColor(this.colors.muted)
        } else {
          if (item.state === ' ') {
            Button('结转').fontSize(13).fontColor(this.colors.onAccent).backgroundColor(this.colors.accent)
              .onClick(() => { this.change(3, appendTask(this.improve, item.text, item.count)) })
          }
          this.controls(item)
        }
      }
    }
    if (this.dropping === this.taskKey(item)) {
      Row({ space: 4 }) {
        TextInput({ text: this.reason, placeholder: '请输入放弃原因' }).layoutWeight(1)
          .onFocus(() => { this.focus(true) }).onBlur(() => { this.focus(false) })
          .onChange((value: string) => { this.reason = value })
        Button('确认').fontSize(13).fontColor(this.colors.onAccent).backgroundColor(this.colors.accent)
          .enabled(this.reason.trim().length > 0).onClick(() => {
            this.change(0, changeTask(this.plan, item, '-', this.reason))
            this.dropping = ''
          })
        Button('取消').fontSize(13).fontColor(this.colors.muted).backgroundColor(this.colors.soft)
          .onClick(() => { this.dropping = '' })
      }
    }
  }

  build() {
    Column({ space: 6 }) {
      if (this.index === 0) {
        this.editor()
      }
      if (this.plan.includes('- [')) {
        Text(new TaskStats(this.plan).label()).fontSize(13).fontColor(this.colors.muted)
        if (this.index === 3) {
          Button('全部待办结转到改进').fontSize(13).fontColor(this.colors.accent).backgroundColor(this.colors.soft)
            .enabled(carryTasks(this.plan, this.improve) !== this.improve)
            .onClick(() => { this.change(3, carryTasks(this.plan, this.improve)) })
        }
        ForEach(tasks(this.plan).filter((item: PlanItem) => this.index < 2 || (this.index === 3 ? !item.done : item.state === ' ')), (item: PlanItem) => {
          this.row(item)
        }, (item: PlanItem) => this.taskKey(item))
      }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
}
