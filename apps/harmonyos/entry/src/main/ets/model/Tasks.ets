export class PlanItem {
  line: number
  done: boolean
  text: string

  constructor(line: number, done: boolean, text: string) {
    this.line = line
    this.done = done
    this.text = text
  }
}

export function tasks(plan: string): PlanItem[] {
  const items: PlanItem[] = []
  plan.split('\n').forEach((line: string, index: number) => {
    const match = /^\s*- \[([ xX])\]\s+(.+)$/.exec(line)
    if (match && match[2].trim()) items.push(new PlanItem(index, match[1] !== ' ', match[2].trim()))
  })
  return items
}

export function toggleTask(plan: string, index: number): string {
  const lines = plan.split('\n')
  if (index >= 0 && index < lines.length) {
    const line = lines[index]
    lines[index] = line.replace(/\[[ xX]\]/, /^\s*- \[ \]/.test(line) ? '[x]' : '[ ]')
  }
  return lines.join('\n')
}

export function appendTask(plan: string, task: string): string {
  if (!task.trim() || tasks(plan).some((item: PlanItem) => item.text === task.trim())) return plan
  return plan + (plan && !plan.endsWith('\n') ? '\n' : '') + '- [ ] ' + task.trim()
}
