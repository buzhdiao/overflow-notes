import { relationalStore } from '@kit.ArkData'
import { cryptoFramework } from '@kit.CryptoArchitectureKit'
import { util } from '@kit.ArkTS'
import { deriveKey, seal, unseal } from '../common/PasswordCrypto'
import { DatabaseHelper } from './DatabaseHelper'
import { atomic, LockedDrafts, retrySeconds, rotateRecords, secureTables, verifyPassword } from './SecureRecords'

const PRIVATE_KEY = 'private-diary/key'
const PRIVATE_PROOF = 'PDCA private diary'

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

  save(text: string): Promise<void> {
    const key = this.key
    if (this.closed || !key) return Promise.reject(new Error('Locked'))
    const write = this.tail.catch(() => {}).then(async () => {
      await this.drafts.put(this.day, await seal(key, 'draft/' + this.day, JSON.stringify(text)))
      const data = text ? await seal(key, 'private-diary/' + this.day, text) : ''
      await atomic(this.db, async (tx: relationalStore.Transaction) => {
        if (data) {
          await tx.execute("INSERT OR REPLACE INTO private_diary VALUES (?, '', ?)", [this.day, data])
        } else {
          await tx.execute('DELETE FROM private_diary WHERE stamp = ?', [this.day])
        }
        await this.drafts.remove(tx, this.day)
      })
      this.recovered = false
    })
    this.tail = write
    return write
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
          if (this.closed) throw new Error('Locked')
          await tx.execute("UPDATE private_diary SET salt=?,encrypted=? WHERE stamp='key'", [encoded, proof])
        })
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
