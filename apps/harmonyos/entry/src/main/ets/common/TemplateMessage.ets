/**
 * 溢出笔记 — 模板消息解析工具
 * 解析 HTML 通过 console.log 发送的 __TEMPLATE__ 前缀消息
 */

export interface TemplateMessage {
  type: string;  // 'select' | 'free' | 'close'
  index: number; // 模板索引，free/close 时为 -1
}

export function parseTemplateMessage(raw: string): TemplateMessage | null {
  if (!raw.startsWith('__TEMPLATE__')) return null
  try {
    const json = raw.substring('__TEMPLATE__'.length)
    const obj = JSON.parse(json) as Record<string, Object>
    return { type: String(obj['type']), index: Number(obj['index']) }
  } catch (e) {
    return null
  }
}
