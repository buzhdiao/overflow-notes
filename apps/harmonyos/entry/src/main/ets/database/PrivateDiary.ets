import { queueBackup } from '../common/BackupQueue'
import { relationalStore } from '@kit.ArkData'
import { cryptoFramework } from '@kit.CryptoArchitectureKit'
import { util } from '@kit.ArkTS'
import { deriveKey, seal, unseal } from '../common/PasswordCrypto'
import { DatabaseHelper } from './DatabaseHelper'
import { atomic, LockedDrafts, retrySeconds, rotateRecords, secureTables, verifyPassword } from './SecureRecords'

const PRIVATE_KEY = 'private-diary/key'
const PRIVATE_PROOF = 'PDCA private diary'

const TRASH_DAYS = 30 * 86400000

export class PrivateVersion {
  id: number = 0
  recorded: number = 0
  text: string = ''
}

export class PrivateDiary {
  private db: relationalStore.RdbStore
  private day: string
  private salt: string = ''
  private proof: string = ''
  private key?: cryptoFramework.SymKey
  private closed: boolean = false
  private tail: Promise<void> = Promise.resolve()
  private drafts: LockedDrafts
  recovered: boolean = false

  constructor(day: string, db: relationalStore.RdbStore = DatabaseHelper.getInstance().getStore()) {
    if (!/^\d{4}-\d{2}-\d{2}$/.test(day)) throw new Error('Invalid date')
    this.day = day
    this.db = db
    this.drafts = new LockedDrafts(db, PRIVATE_KEY)
  }

  static async initialize(db: relationalStore.RdbStore): Promise<void> {
    await db.executeSql(`CREATE TABLE IF NOT EXISTS private_diary (
      stamp TEXT PRIMARY KEY, salt TEXT NOT NULL, encrypted TEXT NOT NULL)`)
    await secureTables(db)
    await db.executeSql(`CREATE TABLE IF NOT EXISTS private_history (
      id INTEGER PRIMARY KEY AUTOINCREMENT, stamp TEXT NOT NULL, recorded INTEGER NOT NULL,
      removed INTEGER NOT NULL, encrypted TEXT NOT NULL)`)
    await db.executeSql('CREATE INDEX IF NOT EXISTS private_versions ON private_history(stamp,removed,id)')
    // 首次升级时，仅为仍有删除凭据且没有当前正文的日期补标记。后续启动尊重用户的恢复许可。
    const schema = await db.querySql("SELECT 1 FROM sqlite_master WHERE type='table' AND name='private_removed'")
    let initialized = false
    try {
      initialized = schema.goToFirstRow()
    } finally {
      schema.close()
    }
    if (!initialized) {
      await atomic(db, async (tx: relationalStore.Transaction) => {
        await tx.execute('CREATE TABLE IF NOT EXISTS private_removed (stamp TEXT PRIMARY KEY)')
        await tx.execute(`INSERT OR IGNORE INTO private_removed
          SELECT stamp FROM private_history WHERE removed=1 AND stamp NOT IN (SELECT stamp FROM private_diary)`)
      })
    }
    await db.executeSql('DELETE FROM private_history WHERE removed=1 AND recorded<=?', [Date.now() - TRASH_DAYS])
  }

  retry(): Promise<number> {
    return retrySeconds(this.db, PRIVATE_KEY)
  }

  async needsPasswordSetup(): Promise<boolean> {
    const rows = await this.db.querySql("SELECT salt, encrypted FROM private_diary WHERE stamp = 'key'")
    try {
      if (!rows.goToFirstRow()) return true
      this.salt = rows.getString(0)
      this.proof = rows.getString(1)
      if (!this.salt || !this.proof) throw new Error('Invalid private diary')
      return false
    } finally {
      rows.close()
    }
  }

  async unlock(password: string, setup: boolean): Promise<string> {
    if (this.closed || this.key || !password || (setup && password.length < 8)) throw new Error('Locked')
    if (!setup && await this.needsPasswordSetup()) throw new Error('Locked')
    const salt = setup ? (await cryptoFramework.createRandom().generateRandom(32)).data : new Uint8Array()
    const key = setup ? await deriveKey(password, salt) :
      await verifyPassword(this.db, PRIVATE_KEY, this.salt, this.proof, password, PRIVATE_PROOF)
    try {
      if (this.closed) throw new Error('Locked')
      if (setup) {
        this.salt = new util.Base64Helper().encodeToStringSync(salt)
        this.proof = await seal(key, PRIVATE_KEY, PRIVATE_PROOF)
        if (this.closed) throw new Error('Locked')
        await this.db.executeSql("INSERT INTO private_diary VALUES ('key', ?, ?)", [this.salt, this.proof])
        queueBackup()
      }
      const pending = (await this.drafts.all()).get(this.day)
      let text = ''
      if (pending) {
        text = JSON.parse(await unseal(key, 'draft/' + this.day, pending)) as string
        this.recovered = true
      } else {
        const rows = await this.db.querySql('SELECT encrypted FROM private_diary WHERE stamp = ?', [this.day])
        try {
          if (rows.goToFirstRow()) text = await unseal(key, 'private-diary/' + this.day, rows.getString(0))
        } finally {
          rows.close()
        }
      }
      if (this.closed) throw new Error('Locked')
      this.key = key
      return text
    } catch (_) {
      key.clearMem()
      throw new Error('Unable to unlock')
    }
  }

  async versions(trash: boolean): Promise<PrivateVersion[]> {
    const key = this.key
    if (!key || this.closed) throw new Error('Locked')
    await this.tail
    if (this.closed) throw new Error('Locked')
    const rows = await this.db.querySql(`SELECT id,recorded,encrypted FROM private_history
      WHERE stamp=? AND removed=? AND recorded>? ORDER BY id DESC`,
      [this.day, trash ? 1 : 0, trash ? Date.now() - TRASH_DAYS : 0])
    const versions: PrivateVersion[] = []
    try {
      while (rows.goToNextRow()) {
        const item = new PrivateVersion()
        item.id = rows.getLong(0)
        item.recorded = rows.getLong(1)
        item.text = await unseal(key, 'private-diary/' + this.day, rows.getString(2))
        if (this.closed) throw new Error('Locked')
        versions.push(item)
      }
    } finally {
      rows.close()
    }
    return versions
  }

  save(text: string, restoreId: number = 0): Promise<void> {
    const key = this.key
    if (this.closed || !key) return Promise.reject(new Error('Locked'))
    const write = this.tail.catch(() => {}).then(async () => {
      const draft = await seal(key, 'draft/' + this.day, JSON.stringify(text))
      await this.drafts.put(this.day, draft)
      const data = text ? await seal(key, 'private-diary/' + this.day, text) : ''
      await atomic(this.db, async (tx: relationalStore.Transaction) => {
        // 复用原日期的认证密文，独立密码以外的流程无法读取标题或正文。
        const now = Date.now()
        await tx.execute(`INSERT INTO private_history(stamp,recorded,removed,encrypted)
          SELECT stamp,?,?,encrypted FROM private_diary WHERE stamp=?`, [now, data ? 0 : 1, this.day])
        await tx.execute(`DELETE FROM private_history WHERE stamp=? AND removed=0 AND id NOT IN
          (SELECT id FROM private_history WHERE stamp=? AND removed=0 ORDER BY id DESC LIMIT 20)`,
          [this.day, this.day])
        await tx.execute('DELETE FROM private_history WHERE removed=1 AND recorded<=?', [now - TRASH_DAYS])
        if (restoreId) {
          await tx.execute('DELETE FROM private_history WHERE stamp=? AND removed=1 AND id=?', [this.day, restoreId])
        }
        if (data) {
          await tx.execute('DELETE FROM private_removed WHERE stamp=?', [this.day])
          await tx.execute("INSERT OR REPLACE INTO private_diary VALUES (?, '', ?)", [this.day, data])
        } else {
          await tx.execute('INSERT OR IGNORE INTO private_removed VALUES (?)', [this.day])
          await tx.execute('DELETE FROM private_diary WHERE stamp = ?', [this.day])
        }
        await this.drafts.remove(tx, this.day, draft)
      })
      this.drafts.committed(this.day, draft)
      this.recovered = false
      queueBackup()
    })
    this.tail = write
    return write
  }

  async blocksImport(): Promise<boolean> {
    if (this.closed || !this.key) throw new Error('Locked')
    const rows = await this.db.querySql('SELECT 1 FROM private_removed WHERE stamp=?', [this.day])
    try {
      return rows.goToFirstRow()
    } finally {
      rows.close()
    }
  }

  async allowImport(): Promise<void> {
    if (this.closed || !this.key) throw new Error('Locked')
    await this.db.executeSql('DELETE FROM private_removed WHERE stamp=?', [this.day])
  }

  eraseDay(): Promise<void> {
    if (this.closed || !this.key) return Promise.reject(new Error('Locked'))
    const erase = this.tail.catch(() => {}).then(async () => {
      const draft = (await this.drafts.all()).get(this.day)
      await atomic(this.db, async (tx: relationalStore.Transaction) => {
        await tx.execute('INSERT OR IGNORE INTO private_removed VALUES (?)', [this.day])
        await tx.execute('DELETE FROM private_diary WHERE stamp=?', [this.day])
        await tx.execute('DELETE FROM private_history WHERE stamp=?', [this.day])
        if (draft) await this.drafts.remove(tx, this.day, draft)
      })
      if (draft) this.drafts.committed(this.day, draft)
      this.recovered = false
      queueBackup()
    })
    this.tail = erase
    return erase
  }

  async changePassword(password: string, next: string): Promise<void> {
    if (!this.key || this.closed || next.length < 8) throw new Error('Locked')
    await this.tail
    if ((await this.drafts.all()).size) throw new Error('Pending drafts')
    const old = await verifyPassword(this.db, PRIVATE_KEY, this.salt, this.proof, password, PRIVATE_PROOF)
    try {
      const salt = (await cryptoFramework.createRandom().generateRandom(32)).data
      const fresh = await deriveKey(next, salt)
      try {
        const proof = await seal(fresh, PRIVATE_KEY, PRIVATE_PROOF)
        const encoded = new util.Base64Helper().encodeToStringSync(salt)
        await atomic(this.db, async (tx: relationalStore.Transaction) => {
          await rotateRecords(tx, "SELECT stamp AS identity,stamp,encrypted FROM private_diary WHERE stamp!='key'", [],
            'UPDATE private_diary SET encrypted=? WHERE stamp=?', 'private-diary/', old, fresh)
          await rotateRecords(tx, 'SELECT CAST(id AS TEXT),stamp,encrypted FROM private_history', [],
            'UPDATE private_history SET encrypted=? WHERE id=?', 'private-diary/', old, fresh)
          if (this.closed) throw new Error('Locked')
          await tx.execute("UPDATE private_diary SET salt=?,encrypted=? WHERE stamp='key'", [encoded, proof])
        })
        queueBackup()
        await this.close()
      } finally {
        fresh.clearMem()
      }
    } finally {
      old.clearMem()
    }
  }

  async close(): Promise<void> {
    this.closed = true
    const key = this.key
    this.key = undefined
    try {
      await this.tail
    } finally {
      key?.clearMem()
    }
  }
}
