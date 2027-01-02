// 按 JPEG 标记边界处理，最多暂存一个未读完的段。像素扫描数据原样复制，不做有损重编码。
// 仅支持常见的顺序和渐进式 Huffman JPEG。无法确认段边界或结束位置时拒绝导出。
export class JpegMetadata {
  private pending: Uint8Array = new Uint8Array(0)
  private started: boolean = false
  private frame: boolean = false
  private quantization: boolean = false
  private huffman: boolean = false
  private scan: boolean = false
  private entropy: boolean = false
  private ended: boolean = false

  private checkSegment(marker: number, data: Uint8Array, start: number, length: number): void {
    if (marker >= 0xE0 && marker <= 0xEF || marker === 0xFE) return
    if (marker === 0xDB && length >= 67) {
      this.quantization = true
      return
    }
    if (marker === 0xC4 && length >= 20) {
      this.huffman = true
      return
    }
    if (marker === 0xDD && length === 4) return
    if (marker >= 0xC0 && marker <= 0xC2) {
      if (this.frame || length < 11 || length !== 8 + 3 * data[start + 9] ||
        !(data[start + 5] || data[start + 6]) || !(data[start + 7] || data[start + 8])) {
        throw new Error('Unsupported EXIF')
      }
      this.frame = true
      return
    }
    if (marker === 0xDA && this.frame && this.huffman && this.quantization &&
      length >= 8 && length === 6 + 2 * data[start + 4]) {
      this.scan = true
      this.entropy = false
      return
    }
    throw new Error('Unsupported EXIF')
  }

  push(bytes: Uint8Array): Uint8Array {
    const data = new Uint8Array(this.pending.length + bytes.length)
    data.set(this.pending)
    data.set(bytes, this.pending.length)
    let offset = 0
    let keep = 0
    let written = 0
    const output = new Uint8Array(data.length)
    while (offset < data.length) {
      if (this.ended) throw new Error('Unsupported EXIF')
      if (this.scan) {
        const next = data.indexOf(0xFF, offset)
        const end = next < 0 ? data.length : next
        if (end > offset) this.entropy = true
        offset = end
        if (offset === data.length) break
      }
      if (data[offset] !== 0xFF) throw new Error('Unsupported EXIF')
      if (offset + 2 > data.length) break
      const marker = data[offset + 1]
      if (!this.started) {
        if (marker !== 0xD8) throw new Error('Unsupported EXIF')
        this.started = true
        offset += 2
        continue
      }
      if (marker === 0xFF) {
        offset++
        continue
      }
      if (this.scan && (marker === 0 || (marker >= 0xD0 && marker <= 0xD7))) {
        if (marker === 0) this.entropy = true
        offset += 2
        continue
      }
      if (this.scan && !this.entropy) throw new Error('Unsupported EXIF')
      this.scan = false
      if (marker === 0xD9) {
        if (!this.entropy) throw new Error('Unsupported EXIF')
        this.ended = true
        offset += 2
        continue
      }
      if (offset + 4 > data.length) break
      const length = data[offset + 2] * 256 + data[offset + 3]
      if (length < 2) throw new Error('Unsupported EXIF')
      if (offset + length + 2 > data.length) break
      this.checkSegment(marker, data, offset, length)
      if (marker === 0xE1 || marker === 0xED || marker === 0xFE) {
        output.set(data.subarray(keep, offset), written)
        written += offset - keep
        keep = offset + length + 2
      }
      offset += length + 2
    }
    this.pending = data.slice(offset)
    output.set(data.subarray(keep, offset), written)
    return output.subarray(0, written + offset - keep)
  }

  finish(): void {
    if (!this.ended || this.pending.length) throw new Error('Unsupported EXIF')
  }
}
