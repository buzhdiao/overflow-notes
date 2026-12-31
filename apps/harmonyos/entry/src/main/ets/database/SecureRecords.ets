import { relationalStore } from '@kit.ArkData'
import { cryptoFramework } from '@kit.CryptoArchitectureKit'
import { util } from '@kit.ArkTS'
import { deriveKey, unseal, seal } from '../common/PasswordCrypto'

export async function secureTables(db: relationalStore.RdbStore): Promise<void> {
  await db.executeSql(`CREATE TABLE IF NOT EXISTS unlock_failures (
    scope TEXT PRIMARY KEY, attempts INTEGER NOT NULL, retry_at INTEGER NOT NULL)`)
  await db.executeSql(`CREATE TABLE IF NOT EXISTS locked_drafts (
    scope TEXT NOT NULL, item TEXT NOT NULL, cipher TEXT NOT NULL, PRIMARY KEY(scope,item))`)
}

export async function retrySeconds(db: relationalStore.RdbStore, scope: string): Promise<number> {
  const rows = await db.querySql('SELECT retry_at FROM unlock_failures WHERE scope=?', [scope])
  try {
    return rows.goToFirstRow() ? Math.max(0, Math.ceil((rows.getLong(0) - Date.now()) / 1000)) : 0
  } finally {
    rows.close()
  }
}

export async function verifyPassword(db: relationalStore.RdbStore, scope: string, salt: string,
  proof: string, password: string, expected: string): Promise<cryptoFramework.SymKey> {
  if (await retrySeconds(db, scope)) throw new Error('Waiting')
  const key = await deriveKey(password, new util.Base64Helper().decodeSync(salt))
  try {
    try {
      if (await unseal(key, scope, proof) !== expected) throw new Error('Locked')
    } catch (_) {
      // 第三次失败后等待 30 秒，其后每次翻倍，最多等待五分钟。
      await db.executeSql(`INSERT INTO unlock_failures VALUES (?,1,0) ON CONFLICT(scope) DO UPDATE SET
        attempts=attempts+1, retry_at=CASE WHEN attempts<2 THEN 0
        ELSE ? + min(300000, 30000 << min(4,attempts-2)) END`, [scope, Date.now()])
      throw new Error('Locked')
    }
    await db.executeSql('DELETE FROM unlock_failures WHERE scope=?', [scope])
    return key
  } catch (_) {
    key.clearMem()
    throw new Error('Locked')
  }
}

export async function atomic(db: relationalStore.RdbStore,
  update: (tx: relationalStore.Transaction) => Promise<void>): Promise<void> {
  const tx = await db.createTransaction()
  try {
    await update(tx)
    await tx.commit()
  } catch (_) {
    await tx.rollback()
    throw new Error('Write failed')
  }
}

// 写盘前仅缓存密文。磁盘写满时，本进程仍可在下次解锁后重试。
const unsaved = new WeakMap<relationalStore.RdbStore, Map<string, Map<string, string>>>()

export class LockedDrafts {
  private db: relationalStore.RdbStore
  private scope: string
  private memory: Map<string, string>

  constructor(db: relationalStore.RdbStore, scope: string) {
    this.db = db
    this.scope = scope
    const scopes = unsaved.get(db) || new Map<string, Map<string, string>>()
    unsaved.set(db, scopes)
    this.memory = scopes.get(scope) || new Map<string, string>()
    scopes.set(scope, this.memory)
  }

  async put(item: string, cipher: string): Promise<void> {
    this.memory.set(item, cipher)
    await this.db.executeSql('INSERT OR REPLACE INTO locked_drafts VALUES (?,?,?)', [this.scope, item, cipher])
  }

  async retryMemory(item: string, cipher: string): Promise<void> {
    if (!this.memory.has(item)) return
    if (this.memory.get(item) !== cipher) throw new Error('Newer draft')
    await this.put(item, cipher)
  }

  async all(): Promise<Map<string, string>> {
    const drafts = new Map<string, string>()
    const rows = await this.db.querySql('SELECT item,cipher FROM locked_drafts WHERE scope=?', [this.scope])
    try {
      while (rows.goToNextRow()) drafts.set(rows.getString(0), rows.getString(1))
    } finally {
      rows.close()
    }
    this.memory.forEach((cipher: string, item: string) => drafts.set(item, cipher))
    return drafts
  }

  async remove(tx: relationalStore.Transaction, item: string, cipher: string): Promise<void> {
    if (this.memory.has(item) && this.memory.get(item) !== cipher) throw new Error('Newer draft')
    await tx.execute('DELETE FROM locked_drafts WHERE scope=? AND item=? AND cipher=?', [this.scope, item, cipher])
  }

  // 在 commit 成功后调用，绝不能清除事务等待期间产生的新版本。
  committed(item: string, cipher: string): void {
    if (this.memory.get(item) === cipher) this.memory.delete(item)
  }
}

// 调用方提供固定 SQL，第一列为行标识，第二列为认证关联数据中的记录名，第三列为密文。
export async function rotateRecords(tx: relationalStore.Transaction, select: string, args: string[],
  update: string, prefix: string, oldKey: cryptoFramework.SymKey, newKey: cryptoFramework.SymKey): Promise<void> {
  const rows = await tx.querySql(select, args)
  try {
    while (rows.goToNextRow()) {
      const identity = prefix + rows.getString(1)
      const data = await seal(newKey, identity, await unseal(oldKey, identity, rows.getString(2)))
      await tx.execute(update, [data, rows.getString(0)])
    }
  } finally {
    rows.close()
  }
}
