import { relationalStore } from '@kit.ArkData'
import { cryptoFramework } from '@kit.CryptoArchitectureKit'
import { util } from '@kit.ArkTS'
import { deriveKey, seal, unseal } from '../common/PasswordCrypto'
import { DatabaseHelper } from './DatabaseHelper'

export class PrivateDiary {
  private db: relationalStore.RdbStore
  private day: string
  private salt: string = ''
  private proof: string = ''
  private key?: cryptoFramework.SymKey
  private closed: boolean = false
  private tail: Promise<void> = Promise.resolve()

  constructor(day: string, db: relationalStore.RdbStore = DatabaseHelper.getInstance().getStore()) {
    this.day = day
    this.db = db
  }

  static async initialize(db: relationalStore.RdbStore): Promise<void> {
    await db.executeSql(`CREATE TABLE IF NOT EXISTS private_diary (
      stamp TEXT PRIMARY KEY, salt TEXT NOT NULL, encrypted TEXT NOT NULL)`)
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
    const codec = new util.Base64Helper()
    const salt = setup ? (await cryptoFramework.createRandom().generateRandom(32)).data : codec.decodeSync(this.salt)
    const key = await deriveKey(password, salt)
    try {
      if (this.closed) throw new Error('Locked')
      if (setup) {
        const proof = await seal(key, 'private-diary/key', 'PDCA private diary')
        if (this.closed) throw new Error('Locked')
        await this.db.executeSql("INSERT INTO private_diary VALUES ('key', ?, ?)", [codec.encodeToStringSync(salt), proof])
      } else if (await unseal(key, 'private-diary/key', this.proof) !== 'PDCA private diary') {
        throw new Error('Locked')
      }
      if (this.closed) throw new Error('Locked')
      const rows = await this.db.querySql('SELECT encrypted FROM private_diary WHERE stamp = ?', [this.day])
      let text = ''
      try {
        if (rows.goToFirstRow()) text = await unseal(key, 'private-diary/' + this.day, rows.getString(0))
      } finally {
        rows.close()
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
      if (text.length === 0) {
        await this.db.executeSql('DELETE FROM private_diary WHERE stamp = ?', [this.day])
      } else {
        const data = await seal(key, 'private-diary/' + this.day, text)
        await this.db.executeSql("INSERT OR REPLACE INTO private_diary VALUES (?, '', ?)", [this.day, data])
      }
    })
    this.tail = write
    return write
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
