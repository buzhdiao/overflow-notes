/**
 * 轻量级 Markdown 解析器
 * 支持 6 种核心语法：H1/H2/H3 / 加粗 / 列表 / 代码块 / 引用 / 分隔线
 */
export enum MdTokenType { H1, H2, H3, BOLD, CODE_BLOCK, QUOTE, HR, PARAGRAPH, LIST_ITEM }

export class MdToken {
  type: MdTokenType
  text: string = ''
  constructor(type: MdTokenType, text: string = '') { this.type = type; this.text = text }
}

export function parseMarkdown(md: string): MdToken[] {
  const lines = md.split('\n')
  const tokens: MdToken[] = []
  let i = 0
  while (i < lines.length) {
    const line = lines[i]
    if (line.trimStart().startsWith('```')) {
      let codeText = ''
      i++
      while (i < lines.length && !lines[i].trimStart().startsWith('```')) {
        codeText += (codeText ? '\n' : '') + lines[i]; i++
      }
      i++
      tokens.push(new MdToken(MdTokenType.CODE_BLOCK, codeText))
      continue
    }
    if (line.trim() === '') { i++; continue }
    if (/^[-*_]{3,}\s*$/.test(line.trim())) { tokens.push(new MdToken(MdTokenType.HR)); i++; continue }
    if (line.startsWith('### ')) { tokens.push(new MdToken(MdTokenType.H3, line.substring(4))); i++; continue }
    if (line.startsWith('## ')) { tokens.push(new MdToken(MdTokenType.H2, line.substring(3))); i++; continue }
    if (line.startsWith('# ')) { tokens.push(new MdToken(MdTokenType.H1, line.substring(2))); i++; continue }
    if (line.startsWith('> ')) { tokens.push(new MdToken(MdTokenType.QUOTE, line.substring(2))); i++; continue }
    if (/^[\-\*]\s/.test(line)) { tokens.push(new MdToken(MdTokenType.LIST_ITEM, line.substring(2))); i++; continue }
    tokens.push(new MdToken(MdTokenType.PARAGRAPH, line)); i++
  }
  return tokens
}

export interface InlineSegment { text: string; bold: boolean; italic: boolean }

export function parseInline(text: string): InlineSegment[] {
  const segments: InlineSegment[] = []
  // 匹配顺序：粗体+斜体 > 粗体 > 斜体
  const regex = /\*\*\*(.+?)\*\*\*|\*\*(.+?)\*\*|\*(.+?)\*/g
  let lastIndex = 0; let match: RegExpExecArray | null
  while ((match = regex.exec(text)) !== null) {
    if (match.index > lastIndex) segments.push({ text: text.substring(lastIndex, match.index), bold: false, italic: false })
    if (match[1]) {
      // ***粗斜体***
      segments.push({ text: match[1], bold: true, italic: true })
    } else if (match[2]) {
      // **粗体**
      segments.push({ text: match[2], bold: true, italic: false })
    } else if (match[3]) {
      // *斜体*
      segments.push({ text: match[3], bold: false, italic: true })
    }
    lastIndex = regex.lastIndex
  }
  if (lastIndex < text.length) segments.push({ text: text.substring(lastIndex), bold: false, italic: false })
  return segments
}
