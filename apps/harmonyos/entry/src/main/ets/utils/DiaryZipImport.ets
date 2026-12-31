import { DecodeUTF8, Inflate } from 'fflate'
import { fileIo } from '@kit.CoreFileKit'
import { util } from '@kit.ArkTS'
import { Diary, DIARY_SECTIONS, JOURNAL_INDEX } from '../model/Diary'
import { DiaryMerge } from './DiaryMerge'
import { readExact } from './BackupStream'

function unescapeDiary(text: string): string {
  return text.replace(/&#8212;/g, '—').replace(/&gt;/g, '>').replace(/&lt;/g, '<').replace(/&amp;/g, '&')
}

// 原图每 192 KiB 存一行。只暂存一个 Base64 块和解压器本轮产出，避免按整篇日记拼接。
const IMAGE_BLOCK = 256 * 1024

class DiaryReader {
  private merge: DiaryMerge
  private progress: (message: string) => void
  private buffer: string = ''
  private expected: number = 0
  private count: number = 0
  private entry: Diary = new Diary('')
  private sections: number[] = []
  private image: string = ''
  private part: number = 0
  private codec: util.Base64Helper = new util.Base64Helper()

  constructor(merge: DiaryMerge, progress: (message: string) => void) {
    this.merge = merge
    this.progress = progress
  }

  append(text: string): void {
    this.buffer += text
  }

  private header(): boolean {
    const article = this.buffer.indexOf('<article>')
    if (article < 0) return false
    const head = this.buffer.slice(0, article)
    const total = / · (\d+) 天<\/small>$/.exec(head)
    if (!head.startsWith('<!doctype html>') || !head.includes('<title>PDCA 日记</title>') || !total ||
      !Number.isSafeInteger(Number(total[1])) || Number(total[1]) <= 0) throw new Error('Invalid diary header')
    this.expected = Number(total[1])
    this.buffer = this.buffer.slice(article)
    return true
  }

  private async begin(): Promise<boolean> {
    const section = this.buffer.indexOf('<h3>')
    if (section < 0) return false
    const header = /^<article><h2>(\d{4}-\d{2}-\d{2})<\/h2><small>([^<]*)<\/small>(?:<p( data-scored="1")?>每日分数：(?:(\d{1,3}) 分|未评分)<\/p>)?$/.exec(this.buffer.slice(0, section))
    if (!header || this.count >= this.expected) throw new Error('Invalid diary article')
    this.entry = new Diary(header[1])
    this.entry.weather = unescapeDiary(header[2])
    this.entry.score = header[4] ? Number(header[4]) : 0
    this.entry.scored = !!header[3] || this.entry.score !== 0
    this.sections = []
    await this.merge.begin(this.entry)
    this.buffer = this.buffer.slice(section)
    return true
  }

  private section(): boolean {
    const end = this.buffer.indexOf('</p>')
    if (end < 0) return false
    const match = /^<h3>([^<]+)<\/h3>(<small>来自前一天的改进<\/small>)?<p>([^<]*)$/.exec(this.buffer.slice(0, end))
    if (!match) throw new Error('Invalid section')
    const index = DIARY_SECTIONS.indexOf(match[1])
    // 早期版本仅有四栏，随后随笔由末尾移至首位。
    const expected = this.sections.length - (this.sections[0] === JOURNAL_INDEX ? 1 : 0)
    if (index < 0 || this.sections.includes(index) ||
      (index !== expected && !(index === JOURNAL_INDEX && !this.sections.length))) throw new Error('Invalid order')
    this.sections.push(index)
    this.entry.fields[index] = match[3] === '—' ? '' : unescapeDiary(match[3])
    if (index === 0) this.entry.manualPlan = this.entry.fields[0].length > 0
    this.buffer = this.buffer.slice(end + 4)
    return true
  }

  private startImage(): boolean {
    const end = this.buffer.indexOf(',')
    if (end < 0) return false
    if (!this.sections.length || !/^<img [^>]*src="data:image\/[a-z0-9]+;base64$/.test(this.buffer.slice(0, end))) {
      throw new Error('Invalid photo tag')
    }
    this.image = this.sections[this.sections.length - 1] + '_' + util.generateRandomUUID()
    this.part = 0
    this.buffer = this.buffer.slice(end + 1)
    return true
  }

  private async imageBlock(): Promise<boolean> {
    const end = this.buffer.indexOf('"')
    const final = end >= 0 && end <= IMAGE_BLOCK
    if (final ? this.buffer.length < end + 2 : this.buffer.length <= IMAGE_BLOCK) return false
    const data = this.buffer.slice(0, final ? end : IMAGE_BLOCK)
    if (!data.length || data.length % 4 !== 0 || !/^[A-Za-z0-9+/]+={0,2}$/.test(data) ||
      (!final && data.endsWith('=')) || (final && this.buffer[end + 1] !== '>')) throw new Error('Invalid photo')
    const bytes = this.codec.decodeSync(data)
    if (this.codec.encodeToStringSync(bytes) !== data) throw new Error('Invalid base64')
    await this.merge.photoPart(this.image, this.part++, bytes)
    this.buffer = this.buffer.slice(data.length + (final ? 2 : 0))
    if (final) {
      this.entry.photos.push(this.image)
      this.image = ''
    }
    return true
  }

  private async next(): Promise<boolean> {
    if (!this.expected) return this.header()
    if (!this.entry.day) return this.begin()
    if (this.image) return this.imageBlock()
    if (this.buffer.startsWith('<h3>')) return this.section()
    if (this.buffer.startsWith('<img ')) return this.startImage()
    if (this.buffer.startsWith('<small>')) {
      const missing = /^<small>原图(不可用|为空)<\/small>/.exec(this.buffer)
      if (!missing) return false
      this.merge.missing++
      this.buffer = this.buffer.slice(missing[0].length)
      return true
    }
    if (!this.buffer.startsWith('</article>')) return false
    if (!this.sections.includes(3)) throw new Error('Missing section')
    await this.merge.finish(this.entry, null)
    this.progress('已读取 ' + (++this.count) + ' 天')
    this.entry = new Diary('')
    this.buffer = this.buffer.slice(10)
    return true
  }

  async drain(final: boolean): Promise<void> {
    while (this.buffer && await this.next()) {
      // 连续处理本轮解压得到的完整标签。
    }
    if (this.buffer.length > 16 * 1024 * 1024) throw new Error('Oversized field')
    if (final && (!this.count || this.count !== this.expected || this.entry.day ||
      this.buffer !== '</body></html>')) throw new Error('Incomplete diary')
  }
}

function crcTable(): Uint32Array {
  const table = new Uint32Array(256)
  for (let i = 0; i < table.length; i++) {
    let value = i
    for (let j = 0; j < 8; j++) value = (value >>> 1) ^ ((value & 1) ? 0xEDB88320 : 0)
    table[i] = value
  }
  return table
}

function isIndex(data: Uint8Array): boolean {
  return util.TextDecoder.create('utf-8').decodeToString(data) === 'index.html'
}

// 本应用只生成一个不带扩展字段、带数据描述符的 index.html。
// 校验本地头、数据描述符和中央目录，永远不按压缩包里的路径写文件。
export async function importZip(fd: number, merge: DiaryMerge, progress: (message: string) => void): Promise<void> {
  const size = (await fileIo.stat(fd)).size
  const compressed = size - 40 - 94
  const head = await readExact(fd, 40)
  const local = new DataView(head.buffer)
  if (compressed <= 0 || local.getUint32(0, true) !== 0x04034B50 || local.getUint16(8, true) !== 8 ||
    (local.getUint16(6, true) & 9) !== 8 || local.getUint32(26, true) !== 10 || !isIndex(head.slice(30))) {
    throw new Error('Unsupported ZIP')
  }

  const reader = new DiaryReader(merge, progress)
  const decode = new DecodeUTF8((text: string) => { reader.append(text) })
  const table = crcTable()
  let expanded = 0
  let crc = -1
  const inflate = new Inflate((bytes: Uint8Array, final: boolean) => {
    expanded += bytes.length
    if (expanded > 0xFFFFFFFF || expanded > size * 200 + 1048576) throw new Error('Oversized ZIP')
    for (let i = 0; i < bytes.length; i++) crc = (crc >>> 8) ^ table[(crc ^ bytes[i]) & 255]
    decode.push(bytes, final)
  })
  let remaining = compressed
  while (remaining > 0) {
    const bytes = await readExact(fd, Math.min(8192, remaining))
    remaining -= bytes.length
    inflate.push(bytes, remaining === 0)
    await reader.drain(remaining === 0)
  }

  const tail = await readExact(fd, 94)
  const end = new DataView(tail.buffer)
  const checksum = (~crc) >>> 0
  if (end.getUint32(0, true) !== 0x08074B50 || end.getUint32(4, true) !== checksum ||
    end.getUint32(8, true) !== compressed || end.getUint32(12, true) !== expanded ||
    end.getUint32(16, true) !== 0x02014B50 || end.getUint32(24, true) !== local.getUint32(6, true) ||
    end.getUint32(32, true) !== checksum || end.getUint32(36, true) !== compressed ||
    end.getUint32(40, true) !== expanded || end.getUint32(44, true) !== 10 || end.getUint32(48, true) !== 0 ||
    end.getUint32(58, true) !== 0 || !isIndex(tail.slice(62, 72)) || end.getUint32(72, true) !== 0x06054B50 ||
    end.getUint32(76, true) !== 0 || end.getUint32(80, true) !== 0x00010001 || end.getUint32(84, true) !== 56 ||
    end.getUint32(88, true) !== size - 78 || end.getUint16(92, true) !== 0) throw new Error('Invalid ZIP directory')
}
