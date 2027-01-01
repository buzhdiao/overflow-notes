import { readBlock } from '../common/BlockIO'
import { Inflate } from 'fflate'
import { fileIo } from '@kit.CoreFileKit'
import { util } from '@kit.ArkTS'

function crcTable(): Uint32Array {
  const table = new Uint32Array(256)
  for (let i = 0; i < table.length; i++) {
    let value = i
    for (let j = 0; j < 8; j++) value = (value >>> 1) ^ ((value & 1) ? 0xEDB88320 : 0)
    table[i] = value
  }
  return table
}
const CRC = crcTable()
const MAX_TEXT = 16 * 1024 * 1024

class Member {
  name: string = ''
  crc: number = 0
  offset: number = 0
  packed: number = 0
  size: number = 0
  flags: number = 0
  method: number = 0
}

async function readAt(fd: number, position: number, length: number): Promise<Uint8Array> {
  if (position < 0 || length <= 0 || length > MAX_TEXT) throw new Error('Invalid ZIP range')
  return readBlock(fd, length, position)
}

function decodeText(bytes: Uint8Array): string {
  return util.TextDecoder.create('utf-8').decodeToString(bytes)
}

// 只接受本应用生成的 ZIP32，无目录、扩展字段、加密卷或重名条目。
// 校验每个文件的偏移、名称、原始长度和 CRC，绝不按归档路径写入文件系统。
export class ArchiveZip {
  private fd: number
  private files: Map<string, Member> = new Map()

  constructor(fd: number) {
    this.fd = fd
  }

  async open(): Promise<boolean> {
    const length = (await fileIo.stat(this.fd)).size
    const end = new DataView((await readAt(this.fd, length - 22, 22)).buffer)
    const count = end.getUint16(10, true)
    const size = end.getUint32(12, true)
    const start = end.getUint32(16, true)
    if (!count || end.getUint32(0, true) !== 0x06054B50 || end.getUint32(4, true) !== 0 ||
      end.getUint16(8, true) !== count || end.getUint16(20, true) !== 0 ||
      start + size !== length - 22 || size > count * 160) throw new Error('Invalid ZIP end')
    const data = await readAt(this.fd, start, size)
    const view = new DataView(data.buffer)
    let cursor = 0
    let next = 0
    for (let i = 0; i < count; i++) {
      const nameLength = view.getUint16(cursor + 28, true)
      const member = new Member()
      member.flags = view.getUint16(cursor + 8, true)
      member.method = view.getUint16(cursor + 10, true)
      member.crc = view.getUint32(cursor + 16, true)
      member.packed = view.getUint32(cursor + 20, true)
      member.size = view.getUint32(cursor + 24, true)
      member.offset = view.getUint32(cursor + 42, true)
      if (view.getUint32(cursor, true) !== 0x02014B50 || view.getUint32(cursor + 30, true) !== 0 ||
        view.getUint16(cursor + 34, true) !== 0 || member.offset !== next || nameLength > 100 ||
        (member.flags & ~6) !== 8 || (member.method !== 8 && member.method !== 0) ||
        (!member.method && member.size !== member.packed) || !member.size ||
        member.size > member.packed * 200 + 1048576) throw new Error('Invalid ZIP directory')
      cursor += 46
      member.name = decodeText(data.slice(cursor, cursor + nameLength))
      if (!/^(manifest\.json|index\.html|diary\/\d{4}-\d{2}-\d{2}\.json|images\/\d{4}-\d{2}-\d{2}-[0-7]-\d+\.(jpeg|png|gif|bmp|avif|heic|webp))$/.test(member.name) ||
        this.files.has(member.name)) throw new Error('Invalid archive path')
      cursor += nameLength
      next += 30 + nameLength + member.packed + 16
      this.files.set(member.name, member)
    }
    if (cursor !== size || next !== start || !this.files.has('index.html')) throw new Error('Incomplete ZIP')
    return this.files.size === 1
  }

  async read(name: string, consume: (block: Uint8Array, final: boolean) => Promise<void>): Promise<void> {
    const member = this.files.get(name)
    if (!member) throw new Error('Missing ZIP member')
    this.files.delete(name)
    const head = await readAt(this.fd, member.offset, 30 + name.length)
    const local = new DataView(head.buffer)
    let position = member.offset + head.length
    const descriptor = new DataView((await readAt(this.fd, position + member.packed, 16)).buffer)
    if (local.getUint32(0, true) !== 0x04034B50 || local.getUint16(6, true) !== member.flags ||
      local.getUint16(8, true) !== member.method || local.getUint32(26, true) !== name.length ||
      decodeText(head.slice(30)) !== name || descriptor.getUint32(0, true) !== 0x08074B50 ||
      descriptor.getUint32(4, true) !== member.crc || descriptor.getUint32(8, true) !== member.packed ||
      descriptor.getUint32(12, true) !== member.size) throw new Error('Invalid ZIP header')
    let output: Uint8Array[] = []
    const inflate = new Inflate((bytes: Uint8Array) => { output.push(bytes) })
    let crc = -1
    let remaining = member.packed
    let total = 0
    while (remaining > 0) {
      const bytes = await readAt(this.fd, position, Math.min(member.method ? 8192 : 192 * 1024, remaining))
      position += bytes.length
      remaining -= bytes.length
      if (member.method === 8) inflate.push(bytes, remaining === 0)
      else output.push(bytes)
      for (let i = 0; i < output.length; i++) {
        const block = output[i]
        total += block.length
        if (total > member.size) throw new Error('Oversized ZIP entry')
        for (let j = 0; j < block.length; j++) crc = (crc >>> 8) ^ CRC[(crc ^ block[j]) & 255]
        await consume(block, !remaining && i === output.length - 1)
      }
      output = []
    }
    if (total !== member.size || (~crc >>> 0) !== member.crc) throw new Error('Invalid ZIP contents')
  }

  async text(name: string): Promise<string> {
    const member = this.files.get(name)
    if (!member || member.size > MAX_TEXT) throw new Error('Invalid ZIP metadata')
    const bytes = new Uint8Array(member.size)
    let offset = 0
    await this.read(name, async (block: Uint8Array) => {
      bytes.set(block, offset)
      offset += block.length
    })
    return decodeText(bytes)
  }

  finish(): void {
    if (this.files.size) throw new Error('Unexpected ZIP entry')
  }
}

export class DiaryManifest {
  format: string = 'pdca-diary'
  version: number = 2
  days: string[] = []
}
