import { relationalStore } from '@kit.ArkData'
import { fileIo } from '@kit.CoreFileKit'

const NAME = 'OverflowNotes.db'

// 只对已存在且具有 SQLite 明文文件头的旧库执行迁移。密钥由系统生成和管理。
async function legacyDatabase(context: Context, name: string): Promise<boolean> {
  const path = context.databaseDir + '/rdb/' + name
  if (!await fileIo.access(path)) return false
  const file = await fileIo.open(path, fileIo.OpenMode.READ_ONLY)
  try {
    const header = new ArrayBuffer(16)
    if (await fileIo.read(file.fd, header) !== 16) return false
    const bytes = new Uint8Array(header)
    const magic = 'SQLite format 3\x00'
    for (let i = 0; i < magic.length; i++) {
      if (bytes[i] !== magic.charCodeAt(i)) return false
    }
    return true
  } finally {
    await fileIo.close(file)
  }
}

export async function openEncryptedStore(context: Context, name: string = NAME): Promise<relationalStore.RdbStore> {
  if (!/^[A-Za-z0-9_-]+\.db$/.test(name)) throw new Error('Invalid store name')
  if (await legacyDatabase(context, name)) {
    const old = await relationalStore.getRdbStore(context, {
      name: name, securityLevel: relationalStore.SecurityLevel.S1, encrypt: false
    })
    try {
      await old.rekeyEx({ encryptionKey: new Uint8Array() })
    } finally {
      await old.close()
    }
  }
  // 转换后必须重新以加密模式打开，失败时禁止继续写入。
  return relationalStore.getRdbStore(context, {
    name: name, securityLevel: relationalStore.SecurityLevel.S1, encrypt: true
  })
}
