import { fileIo } from '@kit.CoreFileKit'

const WINDOW_BYTES = 192 * 1024

// 文件提供方可能只返回请求中的一部分。复用固定大小的缓冲区，避免每次复制整个剩余记录。
export async function readBlock(fd: number, length: number, position: number = -1): Promise<Uint8Array> {
  if (!Number.isSafeInteger(length) || length <= 0) throw new Error('Invalid block length')
  const result = new Uint8Array(length)
  let buffer = length <= WINDOW_BYTES ? result.buffer : new ArrayBuffer(WINDOW_BYTES)
  let offset = 0
  while (offset < length) {
    const remaining = length - offset
    if (buffer.byteLength > remaining) buffer = new ArrayBuffer(remaining)
    const count = position < 0 ? await fileIo.read(fd, buffer) :
      await fileIo.read(fd, buffer, { offset: position + offset })
    if (count <= 0 || count > buffer.byteLength) throw new Error('Incomplete read')
    if (buffer !== result.buffer) result.set(new Uint8Array(buffer, 0, count), offset)
    offset += count
    if (offset < length && count < buffer.byteLength) buffer = new ArrayBuffer(Math.min(count, length - offset))
  }
  return result
}

export async function writeBlock(fd: number, data: Uint8Array): Promise<void> {
  let offset = 0
  let windowBytes = WINDOW_BYTES
  while (offset < data.length) {
    const start = data.byteOffset + offset
    const size = Math.min(windowBytes, data.length - offset)
    const count = await fileIo.write(fd, data.buffer.slice(start, start + size))
    if (count <= 0 || count > size) throw new Error('Incomplete write')
    offset += count
    windowBytes = count
  }
}
