import { DatabaseHelper } from '../database/DatabaseHelper'

export const DEFAULT_HINTS: string[] = ['想完成什么？怎样算完成？', '实际做了什么？', '结果与预期有哪些差异？为什么？',
  '下一次要做出什么具体调整？', '今天心情怎么样？记下生活里的小事，或是突然冒出的想法。',
  '今天哪些事做得好？', '哪些地方没有达到预期？', '下次可以借鉴什么？']

export async function loadPrompts(): Promise<string[]> {
  const rows = await DatabaseHelper.getInstance().getStore().querySql('SELECT section,prompt FROM diary_prompts')
  const hints = DEFAULT_HINTS.slice()
  try {
    while (rows.goToNextRow()) hints[rows.getLong(0)] = rows.getString(1)
    return hints
  } finally {
    rows.close()
  }
}

export async function savePrompts(hints: string[]): Promise<string[]> {
  const tx = await DatabaseHelper.getInstance().getStore().createTransaction()
  const result = DEFAULT_HINTS.slice()
  try {
    await tx.execute('DELETE FROM diary_prompts')
    for (let index = 0; index < DEFAULT_HINTS.length; index++) {
      const hint = hints[index].trim()
      if (!hint || hint === DEFAULT_HINTS[index]) continue
      await tx.execute('INSERT INTO diary_prompts VALUES (?,?)', [index, hint])
      result[index] = hint
    }
    await tx.commit()
    return result
  } catch (_) {
    await tx.rollback()
    throw new Error('Prompt save failed')
  }
}
