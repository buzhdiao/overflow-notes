import { DiaryPalette } from '../model/DiaryPalette'
import { PlanItem, tasks, appendTask, toggleTask } from '../model/Tasks'

@Component
export struct Checklist {
  @StorageProp('diaryPalette') colors: DiaryPalette = new DiaryPalette()
  @Prop plan: string
  @Prop improve: string
  index: number = 0
  change: (index: number, text: string) => void = () => {}
  @State input: string = ''

  build() {
    Column({ space: 6 }) {
      if (this.index === 0) {
        Row({ space: 8 }) {
          TextInput({ text: this.input, placeholder: '添加一项计划' }).layoutWeight(1)
            .onChange((value: string) => { this.input = value })
          Button('添加').fontColor(this.colors.accent).backgroundColor(this.colors.soft)
            .enabled(appendTask(this.plan, this.input) !== this.plan)
            .onClick(() => {
              this.change(0, appendTask(this.plan, this.input))
              this.input = ''
            })
        }
      }
      if (this.plan.includes('- [')) {
        Text((this.index < 2 ? '计划进度' : '待完成') + '  ' +
          tasks(this.plan).filter((item: PlanItem) => item.done === (this.index < 2)).length +
          ' / ' + tasks(this.plan).length).fontSize(13).fontColor(this.colors.muted)
        ForEach(tasks(this.plan).filter((item: PlanItem) => this.index < 2 || !item.done), (item: PlanItem) => {
          Row({ space: 4 }) {
            if (this.index < 2) {
              Checkbox().select(item.done).selectedColor(this.colors.accent)
                .onChange((checked: boolean) => {
                  if (checked !== item.done) this.change(0, toggleTask(this.plan, item.line))
                })
            }
            Text(item.text).layoutWeight(1).fontColor(this.colors.ink)
              .decoration({ type: item.done ? TextDecorationType.LineThrough : TextDecorationType.None })
            if (this.index === 3) {
              Button(appendTask(this.improve, item.text) === this.improve ? '已加入' : '加入改进')
                .fontSize(13).fontColor(this.colors.accent).backgroundColor(this.colors.soft)
                .onClick(() => { this.change(3, appendTask(this.improve, item.text)) })
            }
          }.width('100%')
        }, (item: PlanItem) => item.line + ':' + item.done + ':' + item.text)
      }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
}
