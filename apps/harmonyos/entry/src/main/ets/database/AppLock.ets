import { common } from '@kit.AbilityKit'
import { cryptoFramework } from '@kit.CryptoArchitectureKit'
import { relationalStore } from '@kit.ArkData'
import { util } from '@kit.ArkTS'
import { DatabaseHelper } from './DatabaseHelper'
import { retrySeconds, secureTables, verifyPassword } from './SecureRecords'
import { deriveKey, seal } from '../common/PasswordCrypto'
import { forgetFingerprint } from '../common/NotebookFingerprint'
import { PrivacyGuard } from '../common/PrivacyGuard'

const APP_KEY = 'application-lock/key'
const APP_PROOF = 'PDCA application'

class AppCredential {
  salt: string = ''
  proof: string = ''
  biometric: boolean = false

  alias(): string {
    return APP_KEY + '/' + this.salt
  }
}

// 这里只保留应用入口的校验值，不持有任何日记或笔记本的解密密钥。
export class AppLock {
  private static credential?: AppCredential
  private static guard?: PrivacyGuard
  private static context?: common.UIAbilityContext
  private static generation: number = 0

  private static store(): relationalStore.RdbStore {
    return DatabaseHelper.getInstance().getStore()
  }

  static lock(): void {
    AppLock.generation++
    AppStorage.setOrCreate('appUnlocked', false)
    AppStorage.setOrCreate('appLockEpoch', AppLock.generation)
  }

  private static async protect(): Promise<void> {
    if (AppLock.guard) return
    if (!AppLock.context) throw new Error('No application context')
    const guard = new PrivacyGuard(AppLock.context, () => { AppLock.lock() })
    try {
      await guard.start()
      AppLock.guard = guard
    } catch (_) {
      await guard.stop()
      throw new Error('No privacy guard')
    }
  }

  static async initialize(context: common.UIAbilityContext): Promise<void> {
    AppLock.lock()
    AppStorage.setOrCreate('appLockState', 'loading')
    try {
      if (AppLock.context !== context && AppLock.guard) {
        await AppLock.guard.stop()
        AppLock.guard = undefined
      }
      AppLock.context = context
      const db = AppLock.store()
      await secureTables(db)
      await db.executeSql(`CREATE TABLE IF NOT EXISTS application_lock (
        id INTEGER PRIMARY KEY, salt TEXT NOT NULL, proof TEXT NOT NULL, biometric INTEGER NOT NULL)`)
      const rows = await db.querySql('SELECT salt,proof,biometric FROM application_lock WHERE id=1')
      let credentials: AppCredential | undefined = undefined
      try {
        if (rows.goToFirstRow()) {
          credentials = new AppCredential()
          credentials.salt = rows.getString(0)
          credentials.proof = rows.getString(1)
          credentials.biometric = rows.getLong(2) === 1
          if (!credentials.salt || !credentials.proof) throw new Error('Invalid configuration')
        }
      } finally {
        rows.close()
      }
      await AppLock.protect()
      AppLock.credential = credentials
      AppLock.publish()
    } catch (_) {
      AppStorage.setOrCreate('appLockState', 'error')
    }
  }

  private static publish(): void {
    AppStorage.setOrCreate('appLockState', AppLock.credential ? 'enabled' : 'disabled')
  }

  static retry(): Promise<number> {
    return retrySeconds(AppLock.store(), APP_KEY)
  }

  static async unlock(password: string): Promise<void> {
    const record = AppLock.credential
    const token = AppLock.generation
    if (!record || AppStorage.get<string>('appLockState') !== 'enabled') throw new Error('Locked')
    const key = await verifyPassword(AppLock.store(), APP_KEY, record.salt, record.proof, password, APP_PROOF)
    key.clearMem()
    if (token !== AppLock.generation || record !== AppLock.credential) throw new Error('Locked')
    AppStorage.setOrCreate('appUnlocked', true)
  }

  static async configure(password: string, next: string): Promise<void> {
    const token = AppLock.generation
    const old = AppLock.credential
    const state = AppStorage.get<string>('appLockState')
    if (next.length < 8 || (old ? !AppStorage.get<boolean>('appUnlocked') || state !== 'enabled' :
      state !== 'disabled')) throw new Error('Invalid configuration')
    const db = AppLock.store()
    if (old) {
      const verified = await verifyPassword(db, APP_KEY, old.salt, old.proof, password, APP_PROOF)
      verified.clearMem()
    }
    const salt = (await cryptoFramework.createRandom().generateRandom(32)).data
    const key = await deriveKey(next, salt)
    const record = new AppCredential()
    record.salt = new util.Base64Helper().encodeToStringSync(salt)
    try {
      record.proof = await seal(key, APP_KEY, APP_PROOF)
      if (token !== AppLock.generation || old !== AppLock.credential) throw new Error('Locked')
      const sql = old ? 'UPDATE application_lock SET salt=?, proof=?, biometric=0 WHERE id=1' :
        'INSERT INTO application_lock VALUES (1,?,?,0)'
      await db.executeSql(sql, [record.salt, record.proof])
      AppLock.credential = record
      AppLock.publish()
      if (!old && token === AppLock.generation) AppStorage.setOrCreate('appUnlocked', true)
    } finally {
      key.clearMem()
    }
    if (old?.biometric) await forgetFingerprint(old.alias()).catch(() => {})
  }
}
