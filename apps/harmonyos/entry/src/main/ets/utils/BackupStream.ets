import { deriveKey, cryptRecord } from '../common/PasswordCrypto'
import { cryptoFramework } from '@kit.CryptoArchitectureKit'
import { fileIo } from '@kit.CoreFileKit'
import { util } from '@kit.ArkTS'

// PDCA01：版本、随机盐、按序认证的数据块。每次备份使用独立的派生密钥。
const MAGIC = new util.TextEncoder().encodeInto('PDCA01')
const LIMIT = 16 * 1024 * 1024

export async function readExact(fd: number, length: number): Promise<Uint8Array> {
  if (length <= 0 || length > LIMIT + 16) throw new Error('Invalid block size')
  const buffer = new ArrayBuffer(length)
  const bytes = new Uint8Array(buffer)
  let offset = 0
  while (offset < length) {
    const part = offset === 0 ? buffer : new ArrayBuffer(length - offset)
    const count = await fileIo.read(fd, part)
    if (count <= 0) throw new Error('Incomplete file')
    if (offset > 0) bytes.set(new Uint8Array(part, 0, count), offset)
    offset += count
  }
  return bytes
}

async function writeAll(fd: number, bytes: Uint8Array): Promise<void> {
  let offset = 0
  while (offset < bytes.length) {
    const count = await fileIo.write(fd, bytes.buffer.slice(bytes.byteOffset + offset, bytes.byteOffset + bytes.length))
    if (count <= 0) throw new Error('Incomplete write')
    offset += count
  }
}

export class BackupStream {
  private fd: number
  private key: cryptoFramework.SymKey
  private counter: number = 0

  private constructor(fd: number, key: cryptoFramework.SymKey) {
    this.fd = fd
    this.key = key
  }

  static async open(fd: number, password: string, writing: boolean): Promise<BackupStream> {
    if (!password) throw new Error('Missing password')
    let salt: Uint8Array
    if (writing) {
      salt = (await cryptoFramework.createRandom().generateRandom(32)).data
      await writeAll(fd, MAGIC)
      await writeAll(fd, salt)
    } else {
      const version = await readExact(fd, MAGIC.length)
      if (version.join(',') !== MAGIC.join(',')) throw new Error('Unsupported backup')
      salt = await readExact(fd, 32)
    }
    return new BackupStream(fd, await deriveKey(password, salt))
  }

  private async transform(data: Uint8Array, writing: boolean): Promise<Uint8Array> {
    if (++this.counter > 0xFFFFFFFF) throw new Error('Too many records')
    const nonce = new Uint8Array(12)
    new DataView(nonce.buffer).setUint32(8, this.counter)
    return cryptRecord(this.key, nonce, MAGIC, data, writing)
  }

  async write(data: Uint8Array): Promise<void> {
    if (data.length === 0 || data.length > LIMIT) throw new Error('Invalid backup record')
    const encrypted = await this.transform(data, true)
    const size = new Uint8Array(4)
    new DataView(size.buffer).setUint32(0, encrypted.length)
    await writeAll(this.fd, size)
    await writeAll(this.fd, encrypted)
  }

  async read(): Promise<Uint8Array> {
    const length = new DataView((await readExact(this.fd, 4)).buffer).getUint32(0)
    if (length <= 16) throw new Error('Invalid backup record')
    return this.transform(await readExact(this.fd, length), false)
  }

  async writeText(value: string): Promise<void> {
    await this.write(new util.TextEncoder().encodeInto(value))
  }

  async readText(): Promise<string> {
    return util.TextDecoder.create('utf-8').decodeToString(await this.read())
  }

  close(): void {
    this.key.clearMem()
  }
}
