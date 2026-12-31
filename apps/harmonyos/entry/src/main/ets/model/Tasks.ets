// 状态和原因保留在原计划中，备份、版本恢复和 Markdown 导出无需另存任务表。
export class PlanItem {
  sourceDay: string = ''
  line: number
  raw: string
  state: string
  text: string
  done: boolean
  count: number = 0
  due: string = ''
  reason: string = ''

  constructor(line: number, raw: string, state: string, text: string) {
    this.line = line
    this.raw = raw
    this.state = state.toLowerCase()
    this.done = this.state === 'x'
    this.text = text
    const reason = this.state === '-' ? / 〔放弃：(.+)〕$/.exec(this.text) : null
    if (reason) {
      this.reason = reason[1]
      this.text = this.text.slice(0, -reason[0].length)
    }
    const due = this.state === '>' ? / 〔延期至 (\d{4}-\d\d-\d\d)〕$/.exec(this.text) : null
    if (due) {
      this.due = due[1]
      this.text = this.text.slice(0, -due[0].length)
    }
    const count = / 〔延期(\d+)次〕$/.exec(this.text)
    if (count) {
      this.count = Number(count[1])
      this.text = this.text.slice(0, -count[0].length)
    }
  }

  detail(): string {
    return (this.count ? ' · 延期' + this.count + '次' : '') + (this.due ? '至 ' + this.due : '') +
      (this.state === '-' ? ' · 放弃 ' + this.reason : '')
  }
}

export function tasks(plan: string): PlanItem[] {
  const items: PlanItem[] = []
  plan.split('\n').forEach((line: string, index: number) => {
    const match = /^\s*- \[([ xX>-])\]\s+(.+?)\s*$/.exec(line)
    if (match && match[2].trim()) items.push(new PlanItem(index, line, match[1], match[2].trim()))
  })
  return items
}

// 兼容以纯文本逐行书写的旧周期计划，无需先改成清单。
export function goalChoices(plan: string): PlanItem[] {
  const result: PlanItem[] = []
  const items = new Map<number, PlanItem>()
  for (const item of tasks(plan)) items.set(item.line, item)
  plan.split('\n').forEach((line: string, index: number) => {
    const item = items.get(index)
    if (item) {
      if (item.state === ' ') result.push(item)
      return
    }
    const text = line.trim().replace(/^(?:[-*]|\d+[.、])\s+/, '')
    if (text && !text.startsWith('#')) result.push(new PlanItem(index, line, ' ', text))
  })
  return result
}

function counted(text: string, count: number): string {
  return text + (count > 0 ? ' 〔延期' + count + '次〕' : '')
}

// 弹窗返回时原计划可能已被编辑，行内容不一致时拒绝覆盖。
export function changeTask(plan: string, item: PlanItem, state: string, detail: string = ''): string {
  const lines = plan.split('\n')
  if (lines[item.line] !== item.raw || ![' ', 'x', '>', '-'].includes(state)) return plan
  if (state === '>' && !/^\d{4}-\d\d-\d\d$/.test(detail)) return plan
  if (state === '-' && (!detail.trim() || /[\r\n]/.test(detail))) return plan
  if (item.state !== '>' && item.state !== '-' && (state === ' ' || state === 'x')) {
    lines[item.line] = item.raw.replace(/\[[ xX]\]/, '[' + state + ']')
  } else {
    const count = Math.max(0, item.count - (item.state === '>' ? 1 : 0)) + (state === '>' ? 1 : 0)
    const suffix = state === '>' ? ' 〔延期至 ' + detail + '〕' : state === '-' ? ' 〔放弃：' + detail.trim() + '〕' : ''
    const prefix = item.raw.slice(0, item.raw.indexOf('['))
    lines[item.line] = prefix + '[' + state + '] ' + counted(item.text, count) + suffix
  }
  return lines.join('\n')
}

export function toggleTask(plan: string, index: number): string {
  const item = tasks(plan).find((row: PlanItem) => row.line === index)
  return item ? changeTask(plan, item, item.done ? ' ' : 'x') : plan
}

export function appendTask(plan: string, task: string, count: number = 0): string {
  const text = task.trim()
  if (!text || /[\r\n]/.test(text) || tasks(plan).some((item: PlanItem) => item.text === text)) return plan
  return plan + (plan && !plan.endsWith('\n') ? '\n' : '') + '- [ ] ' + counted(text, count)
}

export function carryTasks(plan: string, improve: string): string {
  const selected = new Set<string>(tasks(improve).map((item: PlanItem) => item.text))
  const lines: string[] = []
  for (const item of tasks(plan)) {
    if (item.state !== ' ' || selected.has(item.text)) continue
    selected.add(item.text)
    lines.push('- [ ] ' + counted(item.text, item.count))
  }
  return improve + (lines.length && improve && !improve.endsWith('\n') ? '\n' : '') + lines.join('\n')
}

export class TaskStats {
  done: number = 0
  pending: number = 0
  deferred: number = 0
  dropped: number = 0

  constructor(plan: string = '') {
    for (const item of tasks(plan)) {
      if (item.done) this.done++
      else if (item.state === '>') this.deferred++
      else if (item.state === '-') this.dropped++
      else this.pending++
    }
  }

  add(other: TaskStats): void {
    this.done += other.done
    this.pending += other.pending
    this.deferred += other.deferred
    this.dropped += other.dropped
  }

  total(): number {
    return this.done + this.pending + this.deferred + this.dropped
  }

  rate(): string {
    return this.total() ? Math.round(this.done * 100 / this.total()) + '%' : '—'
  }

  label(): string {
    return '完成 ' + this.done + '  待办 ' + this.pending + '  延期 ' + this.deferred + '  放弃 ' + this.dropped
  }
}

// 以非空白 Unicode 码点为单位，避免表情按两个 UTF-16 码元计数。
export function diaryWords(fields: string[]): number {
  let count = 0
  for (const field of fields) {
    const text = field.replace(/\s/g, '')
    for (let i = 0; i < text.length; i++) {
      count++
      if ((text.codePointAt(i) ?? 0) > 65535) i++
    }
  }
  return count
}
