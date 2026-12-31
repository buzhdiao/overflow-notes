import { common } from '@kit.AbilityKit'
import { cryptoFramework } from '@kit.CryptoArchitectureKit'
import { relationalStore } from '@kit.ArkData'
import { util } from '@kit.ArkTS'
import { DatabaseHelper } from './DatabaseHelper'
import { retrySeconds, secureTables, verifyPassword } from './SecureRecords'
import { deriveKey, seal, unseal } from '../common/PasswordCrypto'
import { enableFingerprint, fingerprintKey, forgetFingerprint } from '../common/NotebookFingerprint'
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
      if (credentials) await AppLock.protect()
      AppLock.credential = credentials
      AppLock.publish()
      if (!credentials) AppStorage.setOrCreate('appUnlocked', true)
    } catch (_) {
      AppStorage.setOrCreate('appLockState', 'error')
    }
  }

  private static publish(): void {
    AppStorage.setOrCreate('appLockState', AppLock.credential ? 'enabled' : 'disabled')
    AppStorage.setOrCreate('appFingerprint', AppLock.credential?.biometric === true)
  }

  static retry(): Promise<number> {
    return retrySeconds(AppLock.store(), APP_KEY)
  }

  static async unlock(password: string, fingerprint: boolean): Promise<void> {
    const record = AppLock.credential
    const token = AppLock.generation
    if (!record || AppStorage.get<string>('appLockState') !== 'enabled' ||
      (fingerprint && !record.biometric)) throw new Error('Locked')
    const key = fingerprint ? await fingerprintKey(record.alias()) :
      await verifyPassword(AppLock.store(), APP_KEY, record.salt, record.proof, password, APP_PROOF)
    try {
      if (fingerprint && await unseal(key, APP_KEY, record.proof) !== APP_PROOF) throw new Error('Locked')
      if (token !== AppLock.generation || record !== AppLock.credential) throw new Error('Locked')
      AppStorage.setOrCreate('appUnlocked', true)
    } finally {
      key.clearMem()
    }
  }

  static async configure(password: string, next: string, biometric: boolean, disable: boolean): Promise<void> {
    const token = AppLock.generation
    const old = AppLock.credential
    if (!AppStorage.get<boolean>('appUnlocked') || (disable && !old) ||
      (!disable && (!old || next) && next.length < 8)) throw new Error('Invalid configuration')
    const db = AppLock.store()
    if (old) {
      const verified = await verifyPassword(db, APP_KEY, old.salt, old.proof, password, APP_PROOF)
      verified.clearMem()
    }
    if (disable) {
      if (token !== AppLock.generation) throw new Error('Locked')
      await db.executeSql('DELETE FROM application_lock WHERE id=1')
      AppLock.credential = undefined
      await AppLock.guard?.stop()
      AppLock.guard = undefined
      AppLock.publish()
      AppStorage.setOrCreate('appUnlocked', true)
    } else {
      const salt = (await cryptoFramework.createRandom().generateRandom(32)).data
      const key = await deriveKey(next || password, salt)
      const record = new AppCredential()
      record.salt = new util.Base64Helper().encodeToStringSync(salt)
      record.biometric = biometric
      try {
        record.proof = await seal(key, APP_KEY, APP_PROOF)
        await AppLock.protect()
        if (biometric) await enableFingerprint(record.alias(), key)
        if (token !== AppLock.generation) throw new Error('Locked')
        await db.executeSql('INSERT OR REPLACE INTO application_lock VALUES (1,?,?,?)',
          [record.salt, record.proof, biometric ? 1 : 0])
        AppLock.credential = record
        AppLock.publish()
      } catch (_) {
        if (biometric) await forgetFingerprint(record.alias()).catch(() => {})
        if (!old) {
          await AppLock.guard?.stop()
          AppLock.guard = undefined
          AppStorage.setOrCreate('appUnlocked', true)
        }
        throw new Error('Configuration failed')
      } finally {
        key.clearMem()
      }
    }
    // 新配置使用独立的随机别名，旧凭据无法打开新会话。
    if (old?.biometric) await forgetFingerprint(old.alias()).catch(() => {})
  }
}
