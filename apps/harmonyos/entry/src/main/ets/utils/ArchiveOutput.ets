import { fileIo } from '@kit.CoreFileKit'
import { cryptoFramework } from '@kit.CryptoArchitectureKit'
import { util } from '@kit.ArkTS'

export function archiveName(prefix: string, suffix: string): string {
  return prefix + '-' + util.generateRandomUUID().slice(0, 8) + suffix
}

// 在源端分块计算摘要。重新打开目标后回读校验，避免将短写或损坏误报为成功。
export class ArchiveOutput {
  readonly fd: number
  private length: number = 0
  private hash: cryptoFramework.Md = cryptoFramework.createMd('SHA256')

  constructor(fd: number) {
    this.fd = fd
  }

  async write(data: Uint8Array): Promise<void> {
    if (!data.length) return
    await this.hash.update({ data: data })
    let offset = 0
    while (offset < data.length) {
      const count = await fileIo.write(this.fd, data.buffer.slice(data.byteOffset + offset,
        data.byteOffset + data.length))
      if (count <= 0) throw new Error('Incomplete write')
      offset += count
    }
    this.length += data.length
  }

  async verify(path: string): Promise<void> {
    const file = await fileIo.open(path, fileIo.OpenMode.READ_ONLY)
    try {
      if (!this.length || (await fileIo.stat(file.fd)).size !== this.length) throw new Error('Invalid file size')
      const hash = cryptoFramework.createMd('SHA256')
      const buffer = new ArrayBuffer(192 * 1024)
      let read = 0
      while (read < this.length) {
        const count = await fileIo.read(file.fd, buffer)
        if (count <= 0) throw new Error('Incomplete file')
        await hash.update({ data: new Uint8Array(buffer.slice(0, count)) })
        read += count
      }
      if (read !== this.length || (await hash.digest()).data.join(',') !== (await this.hash.digest()).data.join(',')) {
        throw new Error('Verification failed')
      }
    } finally {
      await fileIo.close(file)
    }
  }
}

export async function saveArchive(path: string, create: boolean,
  write: (output: ArchiveOutput) => Promise<void>): Promise<void> {
  // 选择器已创建空文件。即使用户选择了旧备份，也不能以 TRUNC 打开。
  const mode = create ? fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.CREATE | fileIo.OpenMode.EXCL :
    fileIo.OpenMode.WRITE_ONLY
  const file = await fileIo.open(path, mode)
  let output: ArchiveOutput
  try {
    if ((await fileIo.stat(file.fd)).size !== 0) throw new Error('Target exists')
    output = new ArchiveOutput(file.fd)
    try {
      await write(output)
      await fileIo.fsync(file.fd)
    } catch (error) {
      // 只清理刚才确认过为空且仍由本次操作持有的文件，避免留下未完成的明文 ZIP。
      try { await fileIo.truncate(file.fd, 0) } catch (_) {}
      throw new Error(String(error))
    }
  } finally {
    await fileIo.close(file)
  }
  await output.verify(path)
}
